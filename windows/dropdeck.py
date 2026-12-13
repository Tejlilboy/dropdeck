"""Dropdeck for Windows 11: the panel that drops from the top screen edge.

Open/close: Win+Alt+C, or click the clock pill at the top-center of the desktop.
The pill hides while the active window covers it (maximized/fullscreen apps), unless Auto hide
is off: then it stays, stepping aside only for fullscreen apps.
From a shell, while it runs:  pythonw dropdeck.py --toggle | --open <tab> | --close | --quit
(a plain second start does nothing, so a duplicate autostart is harmless)
"""
import asyncio
import base64
import ctypes
import ctypes.wintypes as wt
import datetime as dt
import json
import os
import re
import shutil
import subprocess
import sys
import threading
import time
import uuid
import webbrowser
import winreg
from pathlib import Path

import psutil
from PySide6.QtCore import QAbstractNativeEventFilter, QObject, Property, QRect, QSettings, QTimer, QUrl, Signal, Slot
from PySide6.QtGui import QColor, QFont, QFontDatabase, QGuiApplication, QRegion, QWindow
from PySide6.QtNetwork import QLocalServer, QLocalSocket
from PySide6.QtQml import QQmlApplicationEngine

APP_VERSION = "0.6.0"
FROZEN = getattr(sys, "frozen", False)  # running as the installed Dropdeck.exe (PyInstaller)
HERE = Path(getattr(sys, "_MEIPASS", Path(__file__).resolve().parent))
PAGE_KEYS = ["dashboard", "media", "calendar", "system", "notes", "github"]
DATA_DIR = Path(os.environ.get("LOCALAPPDATA", Path.home())) / "Dropdeck"
LEGACY_DATA_DIR = DATA_DIR.with_name("clocksheet")  # before the rename to Dropdeck (v0.1.x)
STATUS_FILE = DATA_DIR / "status.txt"  # "OK", or the problems seen at startup
GITHUB_CACHE = DATA_DIR / "github.json"
EVENTS_FILE = DATA_DIR / "events.json"
SERVER_NAME = "Dropdeck"
AUMID = "Dropdeck"  # app id Windows shows reminder toasts under
NO_WINDOW = subprocess.CREATE_NO_WINDOW  # pythonw would otherwise flash a console per git/wsl call

user32 = ctypes.WinDLL("user32", use_last_error=True)
dwmapi = ctypes.WinDLL("dwmapi")

# ── Global hotkey (default Win+Alt+C; changeable in Settings) ───────────────
WM_HOTKEY = 0x0312
MOD_ALT, MOD_CTRL, MOD_SHIFT, MOD_WIN, MOD_NOREPEAT = 0x0001, 0x0002, 0x0004, 0x0008, 0x4000
MODIFIERS = {"Win": MOD_WIN, "Ctrl": MOD_CTRL, "Alt": MOD_ALT, "Shift": MOD_SHIFT}
HOTKEY_ID = 0xC10C
DEFAULT_HOTKEY = "Win+Alt+C"


def parse_hotkey(text: str) -> tuple[int, int] | None:
    """"Win+Alt+C" -> (modifier flags, virtual key). Needs a modifier plus A–Z, 0–9 or F1–F12."""
    *mods, key = text.split("+")
    if not mods or any(m not in MODIFIERS for m in mods):
        return None
    if len(key) == 1 and key.isascii() and key.isalnum():
        vk = ord(key.upper())
    elif re.fullmatch(r"F([1-9]|1[0-2])", key):
        vk = 0x6F + int(key[1:])  # VK_F1 = 0x70
    else:
        return None
    flags = MOD_NOREPEAT
    for m in mods:
        flags |= MODIFIERS[m]
    return flags, vk


class HotkeyFilter(QAbstractNativeEventFilter):
    def __init__(self, callback):
        super().__init__()
        self._callback = callback

    def nativeEventFilter(self, _event_type, message):
        msg = wt.MSG.from_address(int(message))
        if msg.message == WM_HOTKEY and msg.wParam == HOTKEY_ID:
            self._callback()
            return True, 0
        return False, 0


# ── Performance counters (GPU usage / VRAM; psutil has neither) ──────────────
class PdhValue(ctypes.Structure):
    _fields_ = [("status", wt.DWORD), ("value", ctypes.c_double)]


class PdhItem(ctypes.Structure):
    _fields_ = [("name", wt.LPWSTR), ("value", PdhValue)]


class Pdh:
    FMT = 0x0200 | 0x1000 | 0x8000  # double | no scale | no cap at 100
    MORE_DATA = 0x800007D2

    def __init__(self, counters: dict[str, str]):
        self._dll = ctypes.WinDLL("pdh")
        for f in ("PdhOpenQueryW", "PdhAddEnglishCounterW", "PdhCollectQueryData", "PdhGetFormattedCounterArrayW"):
            getattr(self._dll, f).restype = ctypes.c_uint32
        self._query = ctypes.c_void_p()
        self._dll.PdhOpenQueryW(None, None, ctypes.byref(self._query))
        self._counters = {}
        for key, path in counters.items():
            handle = ctypes.c_void_p()
            if self._dll.PdhAddEnglishCounterW(self._query, path, None, ctypes.byref(handle)) == 0:
                self._counters[key] = handle
        self.collect()

    def collect(self) -> None:
        self._dll.PdhCollectQueryData(self._query)

    def values(self, key: str) -> dict[str, float]:
        handle = self._counters.get(key)
        if handle is None:
            return {}
        size, count = wt.DWORD(0), wt.DWORD(0)
        get = self._dll.PdhGetFormattedCounterArrayW
        if get(handle, self.FMT, ctypes.byref(size), ctypes.byref(count), None) != self.MORE_DATA:
            return {}
        buf = ctypes.create_string_buffer(size.value)
        if get(handle, self.FMT, ctypes.byref(size), ctypes.byref(count), buf) != 0:
            return {}
        items = ctypes.cast(buf, ctypes.POINTER(PdhItem))
        return {items[i].name: items[i].value.value for i in range(count.value) if items[i].value.status <= 1}


LUID_RE = re.compile(r"luid_(0x[0-9a-f]+_0x[0-9a-f]+)", re.I)
ENGINE_RE = re.compile(r"engtype_(.*)$", re.I)


def gpu_adapter_info() -> tuple[str, int]:
    """Name and VRAM bytes of the adapter with the most dedicated memory (the discrete GPU)."""
    best = ("GPU", 0)
    key_path = r"SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}"
    try:
        with winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE, key_path) as cls:
            for i in range(winreg.QueryInfoKey(cls)[0]):
                try:
                    with winreg.OpenKey(cls, winreg.EnumKey(cls, i)) as sub:
                        size = winreg.QueryValueEx(sub, "HardwareInformation.qwMemorySize")[0]
                        name = winreg.QueryValueEx(sub, "DriverDesc")[0]
                except OSError:
                    continue
                if isinstance(size, bytes):
                    size = int.from_bytes(size, "little")
                if size > best[1]:
                    best = (name, size)
    except OSError:
        pass
    name = re.sub(r"^(AMD|NVIDIA|Intel\(R\))\s+(Radeon|GeForce)?\s*", "", best[0]).strip() or best[0]
    return name, best[1]


def fmt_bytes(n: float, rate: bool = False) -> str:
    units = ["B", "KiB", "MiB", "GiB", "TiB"]
    i = 0
    while n >= 1024 and i < len(units) - 1:
        n /= 1024
        i += 1
    return (f"{n:.0f}" if i == 0 else f"{n:.1f}") + " " + units[i] + ("/s" if rate else "")


def fmt_uptime(seconds: float) -> str:
    s = int(seconds)
    days, s = divmod(s, 86400)
    h, s = divmod(s, 3600)
    m, s = divmod(s, 60)
    return (f"{days}d " if days else "") + f"{h}:{m:02}:{s:02}"


def wifi_status() -> dict | None:
    try:
        out = subprocess.run(["netsh", "wlan", "show", "interfaces"], capture_output=True, text=True,
                             timeout=3, creationflags=NO_WINDOW).stdout
    except (OSError, subprocess.SubprocessError):
        return None
    ssid = re.search(r"^\s*SSID\s*:\s*(.+)$", out, re.M)
    signal = re.search(r"^\s*Signal\s*:\s*(\d+)%", out, re.M)
    if not signal:
        return None
    return {"signal": int(signal.group(1)), "ssid": ssid.group(1).strip() if ssid else "Disconnected"}


class Stats(QObject):
    """Samples once a second, only while a page that shows stats (Dashboard, System) is visible."""
    changed = Signal()

    def __init__(self, parent=None):
        super().__init__(parent)
        self._data: dict = {}
        self._timer = QTimer(self, interval=1000)
        self._timer.timeout.connect(self._tick)
        self._pdh: Pdh | None = None
        self._gpu_luid: str | None = None
        self._gpu_name, self._vram_total = gpu_adapter_info()
        self._net: tuple[float, int, int] | None = None
        self._wifi: dict | None = None
        self._wifi_checked = 0.0

    def _get_data(self) -> dict:
        return self._data

    data = Property("QVariantMap", _get_data, notify=changed)

    @Slot(bool)
    def setActive(self, on: bool) -> None:
        if not on:
            self._timer.stop()
            return
        if self._timer.isActive():
            return
        if self._pdh is None:
            self._pdh = Pdh({
                "engine": r"\GPU Engine(*)\Utilization Percentage",
                "vram": r"\GPU Adapter Memory(*)\Dedicated Usage",
            })
        psutil.cpu_percent(None)
        self._net = None
        self._tick()
        self._timer.start()

    def _gpu(self) -> tuple[float, float]:
        self._pdh.collect()
        vram = {}
        for name, v in self._pdh.values("vram").items():
            if m := LUID_RE.search(name):
                vram[m.group(1).lower()] = vram.get(m.group(1).lower(), 0) + v
        if not vram:
            return 0, 0
        if self._gpu_luid not in vram:
            self._gpu_luid = max(vram, key=vram.get)
        engines: dict[str, float] = {}
        for name, v in self._pdh.values("engine").items():
            if self._gpu_luid in name.lower():
                kind = m.group(1) if (m := ENGINE_RE.search(name)) else name
                engines[kind] = engines.get(kind, 0) + v
        # Like Task Manager: the busiest engine type (3D, copy, video decode, ...)
        return min(100.0, max(engines.values(), default=0)), vram[self._gpu_luid]

    def _tick(self) -> None:
        gpu, vram_used = self._gpu()
        mem = psutil.virtual_memory()
        swap = psutil.swap_memory()

        used = total = 0
        for part in psutil.disk_partitions(all=False):
            if "fixed" in part.opts:
                try:
                    usage = psutil.disk_usage(part.mountpoint)
                except OSError:
                    continue
                used, total = used + usage.used, total + usage.total

        now = time.monotonic()
        rx = tx = 0
        for nic, c in psutil.net_io_counters(pernic=True).items():
            if not nic.startswith(("Loopback", "vEthernet")):
                rx, tx = rx + c.bytes_recv, tx + c.bytes_sent
        down = up = 0.0
        if self._net:
            t0, rx0, tx0 = self._net
            down, up = max(0, rx - rx0) / (now - t0), max(0, tx - tx0) / (now - t0)
        self._net = (now, rx, tx)

        # netsh is a process launch: every 5 s while on Wi-Fi, every 30 s while it isn't connected
        if now - self._wifi_checked > (5 if self._wifi else 30):
            self._wifi, self._wifi_checked = wifi_status(), now
        battery = psutil.sensors_battery()

        self._data = {
            "cpu": psutil.cpu_percent(None),
            "gpu": gpu,
            "gpuName": self._gpu_name,
            "vramFraction": vram_used / self._vram_total if self._vram_total else 0,
            "vramText": f"{vram_used / 2**30:.1f} / {self._vram_total / 2**30:.1f} GiB",
            "ram": mem.percent,
            "ramText": f"{fmt_bytes(mem.used)} / {fmt_bytes(mem.total)}",
            "swap": swap.percent,
            "diskFraction": used / total if total else 0,
            "diskText": f"{fmt_bytes(used)} / {fmt_bytes(total)}",
            "netText": f"↓ {fmt_bytes(down, True)}  ↑ {fmt_bytes(up, True)}",
            "uptime": fmt_uptime(time.time() - psutil.boot_time()),
            "hasWifi": self._wifi is not None,
            "wifi": self._wifi["signal"] if self._wifi else 0,
            "wifiName": self._wifi["ssid"] if self._wifi else "",
            "hasBattery": battery is not None,
            "battery": battery.percent if battery else 0,
            "charging": bool(battery and battery.power_plugged and battery.percent < 100),
            "batteryText": ("" if battery is None else "Full" if battery.power_plugged and battery.percent >= 100
                            else "Charging" if battery.power_plugged else "On battery"),
        }
        self.changed.emit()


# ── Calendar: US holidays and observances ────────────────────────────────────
def _nth_weekday(year: int, month: int, weekday: int, n: int) -> dt.date:
    """n-th weekday (Mon=0) of a month; n=-1 is the last one."""
    if n > 0:
        first = dt.date(year, month, 1)
        return first + dt.timedelta(days=(weekday - first.weekday()) % 7 + 7 * (n - 1))
    last = (dt.date(year + month // 12, month % 12 + 1, 1) - dt.timedelta(days=1))
    return last - dt.timedelta(days=(last.weekday() - weekday) % 7)


def _easter(y: int) -> dt.date:
    a, b, c = y % 19, y // 100, y % 100
    d, e = b // 4, b % 4
    g = (8 * b + 13) // 25
    h = (19 * a + b - d - g + 15) % 30
    i, k = c // 4, c % 4
    l = (32 + 2 * e + 2 * i - h - k) % 7
    m = (a + 11 * h + 19 * l) // 433
    month = (h + l - 7 * m + 90) // 25
    return dt.date(y, month, (h + l - 7 * m + 33 * month + 19) % 32)


def us_holidays(y: int) -> list[tuple[dt.date, str, bool]]:
    """(date, name, is_federal)."""
    return [
        (dt.date(y, 1, 1), "New Year's Day", True),
        (_nth_weekday(y, 1, 0, 3), "Martin Luther King Jr. Day", True),
        (dt.date(y, 2, 14), "Valentine's Day", False),
        (_nth_weekday(y, 2, 0, 3), "Presidents' Day", True),
        (dt.date(y, 3, 17), "St. Patrick's Day", False),
        (_easter(y), "Easter", False),
        (_nth_weekday(y, 5, 6, 2), "Mother's Day", False),
        (_nth_weekday(y, 5, 0, -1), "Memorial Day", True),
        (_nth_weekday(y, 6, 6, 3), "Father's Day", False),
        (dt.date(y, 6, 19), "Juneteenth", True),
        (dt.date(y, 7, 4), "Independence Day", True),
        (_nth_weekday(y, 9, 0, 1), "Labor Day", True),
        (_nth_weekday(y, 10, 0, 2), "Columbus Day", True),
        (dt.date(y, 10, 31), "Halloween", False),
        (dt.date(y, 11, 11), "Veterans Day", True),
        (_nth_weekday(y, 11, 3, 4), "Thanksgiving", True),
        (dt.date(y, 12, 24), "Christmas Eve", False),
        (dt.date(y, 12, 25), "Christmas Day", True),
        (dt.date(y, 12, 31), "New Year's Eve", False),
    ]


COUNTRIES = [
    ("", "None"), ("US", "United States"), ("CA", "Canada"), ("GB", "United Kingdom"), ("IE", "Ireland"),
    ("AU", "Australia"), ("NZ", "New Zealand"), ("IN", "India"), ("PH", "Philippines"), ("SG", "Singapore"),
    ("ZA", "South Africa"), ("DE", "Germany"), ("FR", "France"), ("ES", "Spain"), ("IT", "Italy"),
    ("NL", "Netherlands"), ("BE", "Belgium"), ("PT", "Portugal"), ("PL", "Poland"), ("SE", "Sweden"),
    ("NO", "Norway"), ("DK", "Denmark"), ("FI", "Finland"), ("BR", "Brazil"), ("MX", "Mexico"),
    ("JP", "Japan"), ("KR", "South Korea"),
]


def country_holidays(code: str, year: int) -> list[tuple[dt.date, str, bool]]:
    """(date, name, is_official). US uses the list above (with observances); others the `holidays` package."""
    if code == "US":
        return us_holidays(year)
    if not code:
        return []
    try:
        import holidays  # imported lazily: only needed for non-US countries
        found = holidays.country_holidays(code, years=year, language="en_US")
    except Exception:  # unknown country or package problem: just no holidays
        return []
    return [(day, name, True) for day, name in sorted(found.items())]


# Test switch: act like a PC whose only gh could be a Windows one (to try the GitHub setup guide).
IGNORE_WSL_GH = os.environ.get("DROPDECK_IGNORE_WSL_GH") == "1"


def _registry_path() -> str:
    """PATH as stored now, so a gh installed after this app started is found too."""
    parts = []
    for root, sub in ((winreg.HKEY_LOCAL_MACHINE, r"SYSTEM\CurrentControlSet\Control\Session Manager\Environment"),
                      (winreg.HKEY_CURRENT_USER, "Environment")):
        try:
            with winreg.OpenKey(root, sub) as key:
                parts.append(os.path.expandvars(winreg.QueryValueEx(key, "Path")[0]))
        except OSError:
            pass
    return os.pathsep.join(parts)


def windows_gh() -> str | None:
    found = shutil.which("gh") or shutil.which("gh", path=_registry_path())
    if found:
        return found
    for p in (Path(os.environ.get("ProgramFiles", r"C:\Program Files")) / "GitHub CLI" / "gh.exe",
              Path(os.environ.get("LOCALAPPDATA", "")) / "Programs" / "GitHub CLI" / "gh.exe"):
        if p.exists():
            return str(p)
    return None


class AppSettings(QObject):
    """User settings, stored with QSettings (HKCU\\Software\\Dropdeck)."""
    changed = Signal()

    def __init__(self, parent=None):
        super().__init__(parent)
        self._s = QSettings()
        self._autostart: bool | None = None


    def _bool(self, key: str, default: bool) -> bool:
        v = self._s.value(key, default)
        return v if isinstance(v, bool) else str(v).lower() == "true"

    def _put(self, key: str, value) -> None:
        self._s.setValue(key, value)
        self.changed.emit()

    hotkey = Property(str, lambda self: str(self._s.value("hotkey", DEFAULT_HOTKEY)), notify=changed)
    use24h = Property(bool, lambda self: self._bool("use24h", False),
                      lambda self, v: self._put("use24h", bool(v)), notify=changed)
    country = Property(str, lambda self: str(self._s.value("country", "US")),
                       lambda self, v: self._put("country", str(v)), notify=changed)
    # Pages that are on, in the order the user switched them on or dragged them to (keys: dashboard, media, calendar,
    # system, notes, github); a page switched on goes to the end. Older settings (hiddenPages from
    # early 0.6 builds, showGitHub before that) become the default order minus what was off.
    def _shown(self) -> list[str]:
        v = self._s.value("pageOrder", None)
        if v is not None:
            keys = [x for x in (v if isinstance(v, list) else str(v).split(",")) if x in PAGE_KEYS]
            return list(dict.fromkeys(keys)) or PAGE_KEYS[:1]
        h = self._s.value("hiddenPages", None)
        if h is not None:
            hidden = [x for x in (h if isinstance(h, list) else str(h).split(",")) if x]
        else:
            hidden = [] if self._bool("showGitHub", True) else ["github"]
        return [k for k in PAGE_KEYS if k not in hidden] or PAGE_KEYS[:1]

    shownPages = Property("QStringList", _shown, notify=changed)
    hiddenPages = Property("QStringList", lambda self: [k for k in PAGE_KEYS if k not in self._shown()],
                           notify=changed)

    @Slot(str, bool)
    def setPageShown(self, key: str, shown: bool) -> None:
        if key not in PAGE_KEYS:
            return
        current = self._shown()
        if shown == (key in current):
            return  # already as asked; don't move a page that's on to the end
        order = [k for k in current if k != key] + ([key] if shown else [])
        if not order:
            return  # keep at least one page
        self._s.setValue("showGitHub", "github" in order)
        self._put("pageOrder", ",".join(order))

    @Slot(str, int)
    def movePage(self, key: str, index: int) -> None:
        """Dragging a tab in customize mode: put `key` at `index` among the pages that are on."""
        order = self._shown()
        if key not in order:
            return
        order.remove(key)
        order.insert(max(0, min(index, len(order))), key)
        self._put("pageOrder", ",".join(order))

    showGitHub = Property(bool, lambda self: "github" in self._shown(),
                          lambda self, v: self.setPageShown("github", bool(v)), notify=changed)
    countries = Property("QVariantList", lambda self: [{"code": c, "name": n} for c, n in COUNTRIES], constant=True)
    version = Property(str, lambda self: APP_VERSION, constant=True)
    # The clock pill. On: it slides away when idle or covered. Off: it stays, stepping aside only
    # while a fullscreen app is in front.
    autoHide = Property(bool, lambda self: self._bool("autoHide", True),
                        lambda self, v: self._put("autoHide", bool(v)), notify=changed)
    # Lyrics: off until allowed (sends the song's title/artist/album/length to lrclib.net).
    lyricsAllowed = Property(bool, lambda self: self._bool("lyricsAllowed", False),
                             lambda self, v: self._put("lyricsAllowed", bool(v)), notify=changed)
    lyricsAsked = Property(bool, lambda self: self._bool("lyricsAsked", False),
                           lambda self, v: self._put("lyricsAsked", bool(v)), notify=changed)
    githubAllowed = Property(bool, lambda self: self._bool("githubAllowed", False),
                             lambda self, v: self._put("githubAllowed", bool(v)), notify=changed)

    def _get_autostart(self) -> bool:
        if self._autostart is None:  # schtasks takes ~0.1 s, so only ask once
            self._autostart = autostart_enabled()
        return self._autostart

    def _set_autostart(self, on: bool) -> None:
        self._autostart = bool(on)
        self.changed.emit()

        def work():
            self._autostart = autostart_enabled() if not set_autostart(bool(on)) else bool(on)
            QTimer.singleShot(0, self, self.changed.emit)
        threading.Thread(target=work, daemon=True).start()

    startWithWindows = Property(bool, _get_autostart, _set_autostart, notify=changed)

    def store_hotkey(self, text: str) -> None:
        self._put("hotkey", text)

    def take_first_run(self) -> bool:
        """True exactly once per user profile."""
        first = not self._bool("welcomed", False)
        self._s.setValue("welcomed", True)
        return first


ALL_DAY_REMINDER_AT = dt.time(9, 0)  # all-day events remind relative to 9:00 AM that day
MISSED_REMINDER_GRACE = dt.timedelta(hours=1)  # reminders missed while off/asleep still fire if this recent
# Shows a Windows toast; text arrives via environment variables so nothing is ever spliced into code.
TOAST_PS = r"""
[Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
[Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime] | Out-Null
$t = [Security.SecurityElement]::Escape($env:CS_TITLE)
$b = [Security.SecurityElement]::Escape($env:CS_BODY)
$xml = New-Object Windows.Data.Xml.Dom.XmlDocument
$xml.LoadXml("<toast scenario='reminder'><visual><binding template='ToastGeneric'><text>$t</text><text>$b</text></binding></visual><actions><action content='Dismiss' arguments='dismiss' activationType='system'/></actions><audio src='ms-winsoundevent:Notification.Reminder'/></toast>")
[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($env:CS_AUMID).Show([Windows.UI.Notifications.ToastNotification]::new($xml))
"""


def register_toast_app() -> None:
    """Unpackaged apps need an AppUserModelID registered under HKCU for their toasts to show."""
    with winreg.CreateKey(winreg.HKEY_CURRENT_USER, rf"Software\Classes\AppUserModelId\{AUMID}") as key:
        winreg.SetValueEx(key, "DisplayName", 0, winreg.REG_SZ, "Dropdeck")


def show_toast(title: str, body: str) -> None:
    encoded = base64.b64encode(TOAST_PS.encode("utf-16-le")).decode()
    env = {**os.environ, "CS_TITLE": title, "CS_BODY": body, "CS_AUMID": AUMID}
    threading.Thread(target=lambda: subprocess.run(
        ["powershell.exe", "-NoProfile", "-NonInteractive", "-EncodedCommand", encoded],
        env=env, capture_output=True, creationflags=NO_WINDOW, check=False), daemon=True).start()


TASK_NAME = "Dropdeck"
LEGACY_TASK_NAME = "Clock sheet"


def launch_command() -> tuple[str, str]:
    """What the logon task runs: the exe when installed, else pythonw + this script."""
    if FROZEN:
        return sys.executable, ""
    pyw = Path(sys.executable).with_name("pythonw.exe")
    return str(pyw if pyw.exists() else sys.executable), f'"{Path(__file__).resolve()}"'


def autostart_enabled() -> bool:
    return subprocess.run(["schtasks.exe", "/query", "/tn", TASK_NAME], capture_output=True,
                          creationflags=NO_WINDOW, check=False).returncode == 0


def set_autostart(on: bool) -> bool:
    """Logon task (20 s delay, retries) rather than the Startup folder: it survives the app failing
    to start while the GPU driver is still settling after login."""
    exe, args = launch_command()
    if on:
        script = (
            "$t = New-ScheduledTaskTrigger -AtLogOn -User \"$env:USERDOMAIN\\$env:USERNAME\"; $t.Delay = 'PT20S'; "
            "$a = if ($env:CS_ARGS) { New-ScheduledTaskAction -Execute $env:CS_EXE -Argument $env:CS_ARGS "
            "-WorkingDirectory (Split-Path $env:CS_EXE) } else { New-ScheduledTaskAction -Execute $env:CS_EXE "
            "-WorkingDirectory (Split-Path $env:CS_EXE) }; "
            "$s = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable "
            "-ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 5 -RestartInterval (New-TimeSpan -Minutes 1) "
            "-MultipleInstances IgnoreNew; "
            f"Register-ScheduledTask -TaskName '{TASK_NAME}' -Trigger $t -Action $a -Settings $s -Force | Out-Null")
    else:
        script = f"Unregister-ScheduledTask -TaskName '{TASK_NAME}' -Confirm:$false -ErrorAction SilentlyContinue"
    script += f"; Unregister-ScheduledTask -TaskName '{LEGACY_TASK_NAME}' -Confirm:$false -ErrorAction SilentlyContinue"
    encoded = base64.b64encode(script.encode("utf-16-le")).decode()
    r = subprocess.run(["powershell.exe", "-NoProfile", "-NonInteractive", "-EncodedCommand", encoded],
                       env={**os.environ, "CS_EXE": exe, "CS_ARGS": args}, capture_output=True,
                       creationflags=NO_WINDOW, check=False)
    return r.returncode == 0 and autostart_enabled() == on


# ── Secrets: Windows DPAPI (encrypted for this Windows user; unreadable elsewhere) ────────────
class _Blob(ctypes.Structure):
    _fields_ = [("cbData", wt.DWORD), ("pbData", ctypes.POINTER(ctypes.c_char))]


def _dpapi(data: bytes, protect: bool) -> bytes:
    crypt32, kernel32 = ctypes.windll.crypt32, ctypes.windll.kernel32
    buf = ctypes.create_string_buffer(data, len(data))
    src = _Blob(len(data), ctypes.cast(buf, ctypes.POINTER(ctypes.c_char)))
    out = _Blob()
    fn = crypt32.CryptProtectData if protect else crypt32.CryptUnprotectData
    if not fn(ctypes.byref(src), None, None, None, None, 0x1, ctypes.byref(out)):  # 0x1: no UI
        raise OSError("DPAPI failed")
    try:
        return ctypes.string_at(out.pbData, out.cbData)
    finally:
        kernel32.LocalFree(out.pbData)


def protect_text(text: str) -> str:
    return base64.b64encode(_dpapi(text.encode("utf-8"), True)).decode()


def unprotect_text(blob: str) -> str:
    try:
        return _dpapi(base64.b64decode(blob), False).decode("utf-8") if blob else ""
    except (OSError, ValueError):
        return ""


# ── iCalendar (.ics) feeds: just what a school calendar uses ─────────────────────────────────
def _ics_text(v: str) -> str:
    return re.sub(r"\\([\\;,nN])", lambda m: "\n" if m.group(1) in "nN" else m.group(1), v).strip()


def _ics_when(value: str, params: dict) -> tuple[dt.date, str]:
    """-> (local date, "HH:MM" or "" for all-day)."""
    if params.get("VALUE") == "DATE" or re.fullmatch(r"\d{8}", value):
        return dt.datetime.strptime(value[:8], "%Y%m%d").date(), ""
    stamp = dt.datetime.strptime(value[:15], "%Y%m%dT%H%M%S")
    if value.endswith("Z"):
        stamp = stamp.replace(tzinfo=dt.timezone.utc)
    elif params.get("TZID"):
        try:
            from zoneinfo import ZoneInfo
            stamp = stamp.replace(tzinfo=ZoneInfo(params["TZID"].strip('"')))
        except Exception:
            pass  # unknown zone name: treat as local time
    if stamp.tzinfo is not None:
        stamp = stamp.astimezone().replace(tzinfo=None)
    return stamp.date(), stamp.strftime("%H:%M")


def parse_ics(text: str) -> list[dict]:
    """VEVENTs -> [{"uid", "title", "date", "time", "course", "url"}]. Unfolds lines, unescapes text,
    converts UTC / TZID times to local time."""
    lines = re.sub(r"\r?\n[ \t]", "", text).splitlines()
    out, ev = [], None
    for line in lines:
        if line == "BEGIN:VEVENT":
            ev = {}
        elif line == "END:VEVENT":
            if ev and "DTSTART" in ev:
                try:
                    day, time_ = _ics_when(*ev["DTSTART"])
                except ValueError:
                    ev = None
                    continue
                title = _ics_text(ev.get("SUMMARY", ("", {}))[0]) or "Untitled"
                out.append({
                    "uid": ev.get("UID", ("", {}))[0] or f"{title}|{day}",
                    "title": title,
                    "date": day.isoformat(),
                    "time": time_,
                    "course": _ics_text(ev.get("LOCATION", ("", {}))[0]),
                    "url": ev.get("URL", ("", {}))[0],
                })
            ev = None
        elif ev is not None and ":" in line:
            head, value = line.split(":", 1)
            name, *rest = head.split(";")
            params = dict(p.split("=", 1) for p in rest if "=" in p)
            ev[name.upper()] = (value, params)
    return out


SCHOOL_FILE = DATA_DIR / "school.json"
SCHOOL_REFRESH_MS = 60 * 60 * 1000   # hourly
SCHOOL_KEEP_PAST_DAYS = 120


class School(QObject):
    """Deadlines from a school calendar feed (Brightspace: Calendar -> Subscribe). The link is a
    secret, so it's stored DPAPI-encrypted; the feed is fetched at start and hourly, and the last
    good copy is kept in school.json (with which items the user ticked off) for offline use."""
    changed = Signal()

    def __init__(self, parent=None):
        super().__init__(parent)
        self._s = QSettings()
        self._net = None
        self._busy = False
        self._error = ""
        try:
            data = json.loads(SCHOOL_FILE.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            data = {}
        self._events: list[dict] = data.get("events", [])
        self._done: set[str] = set(data.get("done", []))
        self._synced: float = data.get("synced", 0.0)
        self._timer = QTimer(self, interval=SCHOOL_REFRESH_MS)
        self._timer.timeout.connect(self.refresh)
        if self.configured:
            self._timer.start()
            QTimer.singleShot(5000, self.refresh)  # after startup settles

    def _url(self) -> str:
        return unprotect_text(str(self._s.value("school/feed", "") or ""))

    configured = Property(bool, lambda self: bool(self._s.value("school/feed", "")), notify=changed)
    busy = Property(bool, lambda self: self._busy, notify=changed)
    error = Property(str, lambda self: self._error, notify=changed)
    count = Property(int, lambda self: sum(1 for e in self._events if e["date"] >= dt.date.today().isoformat()),
                     notify=changed)
    syncedAt = Property(float, lambda self: self._synced * 1000, notify=changed)  # ms, for QML Date

    def events_for_year(self, year: int) -> list[dict]:
        return [{**e, "kind": "school", "done": e["uid"] in self._done}
                for e in self._events if e["date"].startswith(f"{year}-")]

    @Slot(str, result=bool)
    def setFeed(self, url: str) -> bool:
        url = url.strip()
        if url.lower().startswith("webcal://"):
            url = "https://" + url[9:]
        if not re.match(r"^https?://\S+$", url, re.IGNORECASE):
            self._error = "That doesn't look like a link. Copy the whole address Brightspace shows under Subscribe."
            self.changed.emit()
            return False
        self._s.setValue("school/feed", protect_text(url))
        self._error = ""
        self._timer.start()
        self.refresh()
        return True

    @Slot()
    def removeFeed(self) -> None:
        self._s.remove("school/feed")
        self._timer.stop()
        self._events, self._done, self._synced, self._error = [], set(), 0.0, ""
        SCHOOL_FILE.unlink(missing_ok=True)
        self.changed.emit()

    @Slot(str, bool)
    def setDone(self, uid: str, done: bool) -> None:
        (self._done.add if done else self._done.discard)(uid)
        self._save()
        self.changed.emit()

    def _save(self) -> None:
        DATA_DIR.mkdir(parents=True, exist_ok=True)
        keep = {e["uid"] for e in self._events}
        self._done &= keep
        tmp = SCHOOL_FILE.with_suffix(".tmp")
        tmp.write_text(json.dumps({"events": self._events, "done": sorted(self._done), "synced": self._synced}),
                       encoding="utf-8")
        tmp.replace(SCHOOL_FILE)

    @Slot()
    def refresh(self) -> None:
        url = self._url()
        if not url or self._busy:
            return
        from PySide6.QtNetwork import QNetworkAccessManager, QNetworkReply, QNetworkRequest
        if self._net is None:
            self._net = QNetworkAccessManager(self)
        req = QNetworkRequest(QUrl(url))
        req.setRawHeader(b"User-Agent", f"Dropdeck/{APP_VERSION}".encode())
        req.setTransferTimeout(20000)
        req.setAttribute(QNetworkRequest.Attribute.RedirectPolicyAttribute,
                         QNetworkRequest.RedirectPolicy.NoLessSafeRedirectPolicy)
        self._busy = True
        self.changed.emit()
        reply = self._net.get(req)

        def done():
            reply.deleteLater()
            self._busy = False
            code = reply.attribute(QNetworkRequest.Attribute.HttpStatusCodeAttribute)
            body = bytes(reply.readAll()).decode("utf-8", "replace")
            if reply.error() != QNetworkReply.NetworkError.NoError and not code:
                self._error = "Couldn't connect. Showing the last copy." if self._events else "Couldn't connect."
            elif code != 200:
                self._error = f"Brightspace answered {code}. If you reset the link there, paste the new one."
            elif "BEGIN:VCALENDAR" not in body:
                self._error = "That link isn't a calendar feed. Use the link from Calendar → Subscribe."
            else:
                cutoff = (dt.date.today() - dt.timedelta(days=SCHOOL_KEEP_PAST_DAYS)).isoformat()
                self._events = sorted((e for e in parse_ics(body) if e["date"] >= cutoff),
                                      key=lambda e: (e["date"], e["time"] or "99"))
                self._synced = time.time()
                self._error = ""
                self._save()
            self.changed.emit()
        reply.finished.connect(done)


# ── Notes: quick text snippets (notes.json) ──────────────────────────────────────────────────
NOTES_FILE = DATA_DIR / "notes.json"
NOTES_IMG_DIR = DATA_DIR / "notes"     # pasted images, one file per note
NOTE_IMG_MAX = 2560                    # longest side; bigger images are scaled down when saved
IMAGE_EXTS = {".png", ".jpg", ".jpeg", ".gif", ".bmp", ".webp"}


class Notes(QObject):
    """Newest first. Each note: {"id", "text", "updated" (ms)}; image notes also have "image" (a
    file name in NOTES_IMG_DIR), "w" and "h"."""
    changed = Signal()

    def __init__(self, parent=None):
        super().__init__(parent)
        try:
            self._notes: list[dict] = json.loads(NOTES_FILE.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            self._notes = []

    def _items(self) -> list[dict]:
        return [{**n, "imageUrl": QUrl.fromLocalFile(str(NOTES_IMG_DIR / n["image"])).toString()}
                if n.get("image") else n for n in self._notes]

    items = Property("QVariantList", _items, notify=changed)

    def _save(self) -> None:
        DATA_DIR.mkdir(parents=True, exist_ok=True)
        tmp = NOTES_FILE.with_suffix(".tmp")
        tmp.write_text(json.dumps(self._notes, indent=1), encoding="utf-8")
        tmp.replace(NOTES_FILE)
        self.changed.emit()

    def _find(self, note_id: str) -> dict | None:
        return next((n for n in self._notes if n["id"] == note_id), None)

    @Slot(str, result=str)
    def add(self, text: str) -> str:
        if not text.strip():
            return ""
        note = {"id": uuid.uuid4().hex, "text": text.rstrip(), "updated": time.time() * 1000}
        self._notes.insert(0, note)
        self._save()
        return note["id"]

    def _add_image(self, img) -> str:
        """Saves a QImage as a note: PNG (screenshots stay sharp), or JPEG for big photos."""
        from PySide6.QtCore import Qt
        if img is None or img.isNull():
            return ""
        if max(img.width(), img.height()) > NOTE_IMG_MAX:
            img = img.scaled(NOTE_IMG_MAX, NOTE_IMG_MAX, Qt.AspectRatioMode.KeepAspectRatio,
                             Qt.TransformationMode.SmoothTransformation)
        note_id = uuid.uuid4().hex
        photo = not img.hasAlphaChannel() and img.width() * img.height() > 1_500_000
        name = note_id + (".jpg" if photo else ".png")
        NOTES_IMG_DIR.mkdir(parents=True, exist_ok=True)
        if not img.save(str(NOTES_IMG_DIR / name), "JPG" if photo else "PNG", 90 if photo else -1):
            return ""
        self._notes.insert(0, {"id": note_id, "text": "", "image": name, "w": img.width(), "h": img.height(),
                               "updated": time.time() * 1000})
        self._save()
        return note_id

    def _image_files(self, urls) -> list[str]:
        return [u.toLocalFile() for u in urls
                if u.isLocalFile() and Path(u.toLocalFile()).suffix.lower() in IMAGE_EXTS]

    @Slot(result=str)
    def addFromClipboard(self) -> str:
        """Image files copied in Explorer, then text, then a copied picture."""
        from PySide6.QtGui import QImage
        md = QGuiApplication.clipboard().mimeData()
        if md is None:
            return ""
        files = self._image_files(md.urls()) if md.hasUrls() else []
        if files:
            return [self._add_image(QImage(f)) for f in files][-1]
        if md.hasText() and md.text().strip():
            return self.add(md.text())
        if md.hasImage():
            return self._add_image(QGuiApplication.clipboard().image())
        return ""

    @Slot(result=str)
    def pasteImage(self) -> str:
        """Ctrl+V in the note box: keeps a copied picture as a note; "" leaves text to the box."""
        md = QGuiApplication.clipboard().mimeData()
        if md is None or (md.hasText() and md.text().strip() and not self._image_files(md.urls())):
            return ""
        return self.addFromClipboard() if (md.hasImage() or md.hasUrls()) else ""

    @Slot("QVariantList", result=int)
    def addFiles(self, urls) -> int:
        """Image files dropped on the page."""
        from PySide6.QtGui import QImage
        files = self._image_files([QUrl(u) if not isinstance(u, QUrl) else u for u in urls])
        return sum(1 for f in files if self._add_image(QImage(f)))

    @Slot(str, str)
    def update(self, note_id: str, text: str) -> None:
        n = self._find(note_id)
        if n and not n.get("image") and n["text"] != text:
            n["text"], n["updated"] = text, time.time() * 1000
            self._save()

    @Slot(str)
    def remove(self, note_id: str) -> None:
        n = self._find(note_id)
        if n and n.get("image"):
            (NOTES_IMG_DIR / n["image"]).unlink(missing_ok=True)
        self._notes = [x for x in self._notes if x["id"] != note_id]
        self._save()

    @Slot(str)
    def copy(self, text: str) -> None:
        QGuiApplication.clipboard().setText(text)

    @Slot(str)
    def copyImage(self, note_id: str) -> None:
        from PySide6.QtGui import QImage
        n = self._find(note_id)
        if n and n.get("image"):
            QGuiApplication.clipboard().setImage(QImage(str(NOTES_IMG_DIR / n["image"])))

    @Slot(str)
    def openImage(self, note_id: str) -> None:
        """Full size, in the default image viewer."""
        n = self._find(note_id)
        if n and n.get("image") and (NOTES_IMG_DIR / n["image"]).exists():
            os.startfile(str(NOTES_IMG_DIR / n["image"]))


# ── Weather (Open-Meteo, opt-in: nothing is fetched until a city is set) ─────────────────────
WEATHER_FILE = DATA_DIR / "weather.json"
WEATHER_STALE_S = 30 * 60              # re-fetched when the deck opens and the last copy is older
FAHRENHEIT_COUNTRIES = {"US", "LR", "MM", "BS", "BZ", "KY", "PW"}
# WMO weather codes -> (words, icon); night swaps sun icons for the moon.
WMO = [((0,), "Clear", "sun"), ((1,), "Mostly clear", "cloud-sun"), ((2,), "Partly cloudy", "cloud-sun"),
       ((3,), "Cloudy", "cloud"), ((45, 48), "Fog", "cloud-fog"), (tuple(range(51, 58)), "Drizzle", "cloud-rain"),
       (tuple(range(61, 68)), "Rain", "cloud-rain"), (tuple(range(71, 78)), "Snow", "cloud-snow"),
       ((80, 81, 82), "Showers", "cloud-rain"), ((85, 86), "Snow showers", "cloud-snow"),
       ((95, 96, 99), "Thunderstorm", "cloud-lightning")]


def wmo(code: int, day: bool = True) -> tuple[str, str]:
    text, icon = next(((t, i) for codes, t, i in WMO if code in codes), ("—", "cloud"))
    if not day and icon in ("sun", "cloud-sun"):
        icon = "moon" if icon == "sun" else "cloud"
    return text, icon


class Weather(QObject):
    """Current weather and the next hours for one place, from api.open-meteo.com (free, no key).
    Opt-in: only after the user types a city in Settings (looked up once with Open-Meteo's
    geocoding). Sends nothing but that place's coordinates, rounded to about 1 km. Fetched at
    launch and when the deck opens if the last copy is over 30 minutes old: no background timer."""
    changed = Signal()

    def __init__(self, settings: "AppSettings", parent=None):
        super().__init__(parent)
        self._settings = settings
        self._s = QSettings()
        self._net = None
        self._busy = False
        self._error = ""
        try:
            self._data: dict = json.loads(WEATHER_FILE.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            self._data = {}
        if self.configured:
            QTimer.singleShot(6000, self.refresh)

    # ---- properties ----
    configured = Property(bool, lambda self: self._s.value("weather/lat", None) is not None, notify=changed)
    place = Property(str, lambda self: str(self._s.value("weather/place", "")), notify=changed)
    busy = Property(bool, lambda self: self._busy, notify=changed)
    error = Property(str, lambda self: self._error, notify=changed)

    def _unit(self) -> str:
        v = self._s.value("weather/unit", None)
        if v in ("C", "F"):
            return v
        return "F" if self._settings.country in FAHRENHEIT_COUNTRIES else "C"

    unit = Property(str, _unit, notify=changed)
    updatedAt = Property(float, lambda self: self._data.get("fetched", 0.0) * 1000, notify=changed)

    def _now(self) -> dict:
        d = self._data
        if not self.configured or "current" not in d or d.get("unit") != self._unit():
            return {}
        cur, daily = d["current"], d.get("daily", {})
        text, icon = wmo(int(cur.get("weather_code", -1)), bool(cur.get("is_day", 1)))
        today = self._place_now().date().isoformat()
        i = (daily.get("time") or []).index(today) if today in (daily.get("time") or []) else 0
        pick = lambda key: (daily.get(key) or [None] * (i + 1))[i]  # noqa: E731
        return {"temp": round(cur.get("temperature_2m", 0)), "text": text, "icon": icon,
                "high": None if pick("temperature_2m_max") is None else round(pick("temperature_2m_max")),
                "low": None if pick("temperature_2m_min") is None else round(pick("temperature_2m_min")),
                "rain": pick("precipitation_probability_max")}

    now = Property("QVariantMap", _now, notify=changed)

    def _place_now(self) -> dt.datetime:
        """Wall-clock time at the forecast's place (Open-Meteo's times are in its time zone)."""
        off = self._data.get("utc_offset_seconds")
        if off is None:
            return dt.datetime.now()
        return dt.datetime.now(dt.timezone.utc).replace(tzinfo=None) + dt.timedelta(seconds=off)

    def _hours(self) -> list[dict]:
        """The next 12 hours, every 2 hours, starting with the coming hour."""
        h = self._data.get("hourly", {})
        if not self._now() or not h.get("time"):
            return []
        start = self._place_now().replace(minute=0, second=0, microsecond=0) + dt.timedelta(hours=1)
        out = []
        for i, t in enumerate(h["time"]):
            when = dt.datetime.fromisoformat(t)
            if when >= start and (when - start).seconds // 3600 % 2 == 0 and len(out) < 6:
                text, icon = wmo(int(h["weather_code"][i]), bool(h.get("is_day", [1] * len(h["time"]))[i]))
                out.append({"hour": when.hour, "temp": round(h["temperature_2m"][i]), "icon": icon, "text": text,
                            "rain": (h.get("precipitation_probability") or [None] * len(h["time"]))[i]})
        return out

    hours = Property("QVariantList", _hours, notify=changed)

    # ---- network ----
    def _get(self, url: str, done) -> None:
        from PySide6.QtNetwork import QNetworkAccessManager, QNetworkReply, QNetworkRequest
        if self._net is None:
            self._net = QNetworkAccessManager(self)
        req = QNetworkRequest(QUrl(url))
        req.setRawHeader(b"User-Agent", f"Dropdeck/{APP_VERSION} (https://github.com/Tejlilboy/dropdeck)".encode())
        req.setTransferTimeout(15000)
        self._busy = True
        self.changed.emit()
        reply = self._net.get(req)

        def finished():
            reply.deleteLater()
            self._busy = False
            body = None
            if reply.error() == QNetworkReply.NetworkError.NoError:
                try:
                    body = json.loads(bytes(reply.readAll()).decode("utf-8"))
                except ValueError:
                    body = None
            done(body)
            self.changed.emit()
        reply.finished.connect(finished)

    @Slot(str)
    def setCity(self, text: str) -> None:
        name = text.strip()
        if not name or self._busy:
            return
        from urllib.parse import quote

        def found(body):
            hits = (body or {}).get("results") or []
            if body is None:
                self._error = "Couldn't reach Open-Meteo. Check the connection and try again."
                return
            if not hits:
                self._error = f"Couldn't find \"{name}\". Try the city name, or add the country (Paris, France)."
                return
            h = hits[0]
            place = ", ".join(x for x in (h.get("name"), h.get("admin1") or h.get("country")) if x)
            self._s.setValue("weather/lat", round(float(h["latitude"]), 2))
            self._s.setValue("weather/lon", round(float(h["longitude"]), 2))
            self._s.setValue("weather/place", place)
            self._error = ""
            self._data = {}
            QTimer.singleShot(0, self.refresh)

        # "Paris, France": search the city, then prefer a match in that country/region
        city, _, hint = name.partition(",")
        url = f"https://geocoding-api.open-meteo.com/v1/search?name={quote(city.strip())}&count=10&language=en&format=json"

        def pick(body):
            if body and hint.strip() and body.get("results"):
                want = hint.strip().lower()
                body["results"].sort(key=lambda r: not any(want in str(r.get(k, "")).lower()
                                                           for k in ("country", "admin1", "country_code")))
            found(body)
        self._get(url, pick)

    @Slot()
    def refresh(self) -> None:
        if not self.configured or self._busy:
            return
        lat, lon, unit = self._s.value("weather/lat"), self._s.value("weather/lon"), self._unit()
        url = ("https://api.open-meteo.com/v1/forecast"
               f"?latitude={float(lat):.2f}&longitude={float(lon):.2f}"
               "&current=temperature_2m,weather_code,is_day"
               "&hourly=temperature_2m,weather_code,precipitation_probability,is_day"
               "&daily=temperature_2m_max,temperature_2m_min,precipitation_probability_max"
               "&forecast_days=2&timezone=auto" + ("&temperature_unit=fahrenheit" if unit == "F" else ""))

        def done(body):
            if not body or "current" not in body:
                self._error = "Couldn't update the weather." if self._data else "Couldn't reach Open-Meteo."
                return
            self._data = {k: body.get(k) for k in ("current", "hourly", "daily", "utc_offset_seconds")}
            self._data.update(fetched=time.time(), unit=unit)
            self._error = ""
            try:
                DATA_DIR.mkdir(parents=True, exist_ok=True)
                WEATHER_FILE.write_text(json.dumps(self._data), encoding="utf-8")
            except OSError:
                pass
        self._get(url, done)

    def maybe_refresh(self) -> None:
        """When the deck opens: fetch only if the last copy is stale (or in the wrong unit)."""
        if self.configured and (time.time() - self._data.get("fetched", 0) > WEATHER_STALE_S
                                or self._data.get("unit") != self._unit()):
            self.refresh()

    @Slot(str)
    def setUnit(self, unit: str) -> None:
        if unit in ("C", "F") and unit != self._unit():
            self._s.setValue("weather/unit", unit)
            self.changed.emit()
            self.refresh()

    @Slot()
    def remove(self) -> None:
        for k in ("lat", "lon", "place"):
            self._s.remove(f"weather/{k}")
        self._data, self._error = {}, ""
        WEATHER_FILE.unlink(missing_ok=True)
        self.changed.emit()


def time_text(hhmm: str, use24h: bool) -> str:
    return hhmm if use24h else dt.datetime.strptime(hhmm, "%H:%M").strftime("%I:%M %p").lstrip("0")


def remind_at(ev: dict) -> dt.datetime | None:
    if ev.get("reminder", -1) < 0:
        return None
    day = dt.date.fromisoformat(ev["date"])
    at = ALL_DAY_REMINDER_AT if ev["allDay"] else dt.time.fromisoformat(ev["start"])
    return dt.datetime.combine(day, at) - dt.timedelta(minutes=ev["reminder"])


class Calendar(QObject):
    """Holidays for the chosen country, school deadlines (School), and the user's own events
    (events.json) with their reminders."""
    changed = Signal()

    def __init__(self, settings: AppSettings, school: "School", parent=None):
        super().__init__(parent)
        self._settings = settings
        self._school = school
        school.changed.connect(self.changed)
        self._country = settings.country
        settings.changed.connect(self._settings_changed)
        try:
            self._events: list[dict] = json.loads(EVENTS_FILE.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            self._events = []
        self._timer = QTimer(self, singleShot=True)
        self._timer.timeout.connect(self._check_reminders)
        self._check_reminders()

    school = Property(QObject, lambda self: self._school, constant=True)

    def _settings_changed(self) -> None:
        if self._settings.country != self._country:
            self._country = self._settings.country
            self.changed.emit()

    def _save(self) -> None:
        tmp = EVENTS_FILE.with_suffix(".tmp")
        tmp.write_text(json.dumps(self._events, indent=1), encoding="utf-8")
        tmp.replace(EVENTS_FILE)

    @Slot(int, result="QVariantMap")
    def events(self, year: int) -> dict:
        """{"yyyy-MM-dd": [event]}: holidays first, then school deadlines, then own events (all-day
        first, then by time)."""
        out: dict[str, list] = {}
        for day, name, federal in country_holidays(self._country, year):
            out.setdefault(day.isoformat(), []).append({"title": name, "kind": "holiday", "federal": federal})
        for ev in self._school.events_for_year(year):
            out.setdefault(ev["date"], []).append(ev)
        for ev in sorted(self._events, key=lambda e: (e["date"], not e["allDay"], e["start"])):
            if ev["date"].startswith(f"{year}-"):
                out.setdefault(ev["date"], []).append({**ev, "kind": "user"})
        return out

    @Slot("QVariantMap")
    def saveEvent(self, data: dict) -> None:
        ev = {
            "id": data.get("id") or uuid.uuid4().hex,
            "date": dt.date.fromisoformat(str(data["date"])).isoformat(),
            "allDay": bool(data.get("allDay")),
            "start": dt.time.fromisoformat(str(data.get("start") or "09:00")).strftime("%H:%M"),
            "end": dt.time.fromisoformat(str(data["end"])).strftime("%H:%M") if data.get("end") else "",
            "title": str(data.get("title") or "").strip() or "Untitled",
            "description": str(data.get("description") or "").strip(),
            "reminder": int(data.get("reminder", -1)),
        }
        at = remind_at(ev)
        if at and at <= dt.datetime.now():
            ev["notified"] = True  # don't fire for a reminder time that was already past when saved
        self._events = [e for e in self._events if e["id"] != ev["id"]] + [ev]
        self._save()
        self.changed.emit()
        self._check_reminders()

    @Slot(str)
    def deleteEvent(self, event_id: str) -> None:
        self._events = [e for e in self._events if e["id"] != event_id]
        self._save()
        self.changed.emit()
        self._check_reminders()

    def _check_reminders(self) -> None:
        now = dt.datetime.now()
        upcoming = None
        dirty = False
        for ev in self._events:
            at = remind_at(ev)
            if at is None or ev.get("notified"):
                continue
            if at <= now:
                if now - at < MISSED_REMINDER_GRACE:
                    h24 = self._settings.use24h
                    when = "All day" if ev["allDay"] else time_text(ev["start"], h24) + \
                        (f" – {time_text(ev['end'], h24)}" if ev["end"] else "")
                    day = dt.date.fromisoformat(ev["date"])
                    if day != now.date():
                        when = f"{day:%a, %b} {day.day} · {when}"
                    show_toast(ev["title"], "\n".join(filter(None, [when, ev["description"]])))
                ev["notified"] = True
                dirty = True
            elif upcoming is None or at < upcoming:
                upcoming = at
        if dirty:
            self._save()
        if upcoming:
            # Re-check at least every minute so sleep/resume and clock changes can't skip a reminder.
            self._timer.start(int(min(60.0, max(1.0, (upcoming - now).total_seconds())) * 1000))
        else:
            self._timer.stop()


# ── GitHub: `gh` (Windows, else the one logged in inside WSL) + local clones ─
GITHUB_QUERY = " ".join("""
query {
  viewer {
    login
    repositories(first: 6, orderBy: {field: PUSHED_AT, direction: DESC}, ownerAffiliations: [OWNER]) {
      nodes {
        name isPrivate pushedAt url primaryLanguage { name color }
        defaultBranchRef { target { ... on Commit {
          history(first: 3) { nodes { messageHeadline committedDate abbreviatedOid url } }
        } } }
      }
    }
  }
}
""".split())
GH_MISSING = ("The GitHub tab needs the GitHub CLI: install it from cli.github.com, then run  gh auth login. "
              "You can hide this tab in Settings.")
SCAN_DEPTH = 4
SKIP_DIRS = {"node_modules", "venv", ".venv", "target", "build", "dist", "__pycache__", "AppData"}
# Same scan inside WSL, fed to bash on stdin: prints path, origin, status header, changed count.
WSL_SCAN = r"""
cd ~ || exit 0
find . -mindepth 1 -maxdepth 5 \( \( -name '.*' ! -name .git \) -o -name node_modules -o -name venv \
  -o -name target -o -name build -o -name dist \) -prune -o -type d -name .git -print -prune 2>/dev/null |
while IFS= read -r g; do
  d="$HOME/${g#./}"; d="${d%/.git}"
  o=$(git -C "$d" remote get-url origin 2>/dev/null) || continue
  s=$(git -C "$d" status --porcelain=v1 -b 2>/dev/null)
  printf '%s\t%s\t%s\t%s\n' "$d" "$o" "$(printf '%s\n' "$s" | head -n1)" "$(printf '%s\n' "$s" | tail -n +2 | grep -c .)"
done
"""


def run(argv: list[str], timeout: float = 30, stdin: bytes | None = None) -> subprocess.CompletedProcess:
    return subprocess.run(argv, input=stdin, capture_output=True, timeout=timeout, creationflags=NO_WINDOW)


def gh_argv(args: list[str]) -> list[str] | None:
    """How to run gh: Windows gh first, else the one inside WSL; None if neither can exist."""
    exe = windows_gh()
    if exe:
        return [exe, *args]
    if IGNORE_WSL_GH or not shutil.which("wsl.exe"):
        return None
    return ["wsl.exe", "-e", "bash", "-lc", 'exec gh "$@"', "gh", *args]


def gh_missing(r: subprocess.CompletedProcess) -> bool:
    err = r.stderr.decode("utf-8", "replace").replace("\x00", "")
    return r.returncode == 127 or "not found" in err or "not recognized" in err


def parse_status(path: str, head: str, changed: int) -> dict:
    ahead, behind = re.search(r"ahead (\d+)", head), re.search(r"behind (\d+)", head)
    return {
        "path": path,
        "branch": head[3:].split("...")[0] if head.startswith("## ") else "",
        "changed": changed,
        "ahead": int(ahead.group(1)) if ahead else 0,
        "behind": int(behind.group(1)) if behind else 0,
    }


class GitHub(QObject):
    dataReady = Signal(str)            # raw GraphQL JSON
    failed = Signal(str)
    localReady = Signal(str)           # JSON: {repoName: {path, branch, changed, ahead, behind}}
    pushDone = Signal(str, bool, str)  # repoName, ok, message
    setupChanged = Signal()
    _copyRequested = Signal(str)       # from worker threads; copied on the GUI thread

    CACHE_MAX_AGE = 300  # s; unforced refreshes are answered from the cache below this age
    SCAN_MAX_AGE = 60    # s; each WSL scan wakes the WSL VM, so reuse recent results

    def __init__(self, settings: "AppSettings", parent=None):
        super().__init__(parent)
        self._settings = settings
        self._fetching = False
        self._scanning = False
        self._last_scan: tuple[float, str, str] | None = None  # (time, owner, json)
        # Setup guide: "" (not checked yet), checking, missing, installing, signedOut, signingIn, ready
        self._setup = ""
        self._setup_msg = ""
        self._code = ""
        self._login: subprocess.Popen | None = None
        self._copyRequested.connect(self.copyText)

    def _set_setup(self, state: str, message: str = "", code: str = "") -> None:
        self._setup, self._setup_msg, self._code = state, message, code
        self.setupChanged.emit()

    # Nothing here touches GitHub CLI, its sign-in or your folders until the user allows it.
    def _allowed(self) -> bool:
        return self._settings.githubAllowed

    allowed = Property(bool, _allowed, notify=setupChanged)
    setupState = Property(str, lambda self: self._setup if self._allowed() else "consent", notify=setupChanged)

    @Slot(bool)
    def setAllowed(self, on: bool) -> None:
        """Allow, or take back access; taking it back also forgets the cached GitHub data."""
        self._settings.githubAllowed = bool(on)
        if not on:
            if self._login and self._login.poll() is None:
                self._login.kill()
            GITHUB_CACHE.unlink(missing_ok=True)
            self._last_scan = None
        self._set_setup("")
    setupMessage = Property(str, lambda self: self._setup_msg, notify=setupChanged)
    deviceCode = Property(str, lambda self: self._code, notify=setupChanged)

    def _probe(self) -> str:
        """missing / signedOut / ready, from `gh auth status`."""
        argv = gh_argv(["auth", "status", "--hostname", "github.com"])
        if argv is None:
            return "missing"
        try:
            r = run(argv, 30)
        except (OSError, subprocess.SubprocessError):
            return "missing"
        if gh_missing(r):
            return "missing"
        return "ready" if r.returncode == 0 else "signedOut"

    @Slot()
    def checkSetup(self) -> None:
        if not self._allowed() or self._setup in ("checking", "installing", "signingIn"):
            return
        self._set_setup("checking")
        self._thread(lambda: self._set_setup(self._probe()))

    @Slot()
    def installGh(self) -> None:
        """Installs GitHub CLI with winget (Windows may show a permission prompt)."""
        if not self._allowed() or self._setup == "installing":
            return
        winget = shutil.which("winget") or str(Path(os.environ.get("LOCALAPPDATA", "")) / "Microsoft" / "WindowsApps" / "winget.exe")
        if not Path(winget).exists():
            self._set_setup("missing", "winget isn't available on this PC. Use the download page instead.")
            return
        self._set_setup("installing")

        def work():
            try:
                r = run([winget, "install", "--id", "GitHub.cli", "-e", "--source", "winget", "--silent",
                         "--accept-package-agreements", "--accept-source-agreements", "--disable-interactivity"], 900)
                code = r.returncode
            except (OSError, subprocess.SubprocessError) as e:
                code = str(e)
            if windows_gh():
                state = self._probe()
                self._set_setup(state)
            else:
                self._set_setup("missing", f"The install didn't finish (winget: {code}). "
                                           "Try again, or use the download page.")
        self._thread(work)

    @Slot()
    def signIn(self) -> None:
        """`gh auth login --web`: shows a one-time code, the user approves it on github.com/login/device."""
        if not self._allowed() or self._setup == "signingIn":
            return
        argv = gh_argv(["auth", "login", "--web", "--hostname", "github.com", "--git-protocol", "https", "--skip-ssh-key"])
        if argv is None:
            self._set_setup("missing")
            return
        self._set_setup("signingIn", "Starting sign-in…")

        def work():
            try:
                self._login = proc = subprocess.Popen(argv, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                                      stderr=subprocess.STDOUT, creationflags=NO_WINDOW)
                for raw in proc.stdout:
                    m = re.search(r"\b([A-Z0-9]{4}-[A-Z0-9]{4})\b", raw.decode("utf-8", "replace"))
                    if m and not self._code:
                        self._set_setup("signingIn", "", m.group(1))
                        self._copyRequested.emit(m.group(1))
                        webbrowser.open("https://github.com/login/device")
                        show_toast("Sign in to GitHub", f"Paste code {m.group(1)} on the GitHub page "
                                                        "(it's already copied), then approve.")
                proc.wait()
                ok = proc.returncode == 0
            except (OSError, subprocess.SubprocessError):
                ok = False
            self._login = None
            if ok:
                self._set_setup("ready")
                show_toast("GitHub connected", "Your repositories are on the GitHub tab.")
            elif self._setup == "signingIn":
                self._set_setup("signedOut", "Sign-in didn't finish. Try again.")
        self._thread(work)

    @Slot()
    def cancelSignIn(self) -> None:
        proc = self._login
        self._set_setup("signedOut")
        if proc and proc.poll() is None:
            proc.kill()

    @staticmethod
    def _thread(fn) -> None:
        threading.Thread(target=fn, daemon=True).start()

    @Slot(result=str)
    def cached(self) -> str:
        if not self._allowed():
            return ""
        try:
            return GITHUB_CACHE.read_text(encoding="utf-8")
        except OSError:
            return ""

    @Slot(bool)
    def refresh(self, force: bool) -> None:
        if self._fetching or not self._allowed():
            return
        try:
            fresh = time.time() - GITHUB_CACHE.stat().st_mtime < self.CACHE_MAX_AGE
        except OSError:
            fresh = False
        if fresh and not force:
            self.dataReady.emit(self.cached())
            return
        self._fetching = True

        def work():
            try:
                argv = gh_argv(["api", "graphql", "-f", f"query={GITHUB_QUERY}"])
                if argv is None:
                    self._set_setup("missing")
                    self.failed.emit(GH_MISSING)
                    return
                r = run(argv)
                out = r.stdout.decode("utf-8", "replace")
                if r.returncode == 0 and out.strip():
                    GITHUB_CACHE.write_text(out, encoding="utf-8")
                    self.dataReady.emit(out)
                else:
                    err = r.stderr.decode("utf-8", "replace").replace("\x00", "").strip()
                    if gh_missing(r):
                        self._set_setup("missing")
                        self.failed.emit(GH_MISSING)
                    elif "auth login" in err:
                        self._set_setup("signedOut")
                        self.failed.emit("GitHub CLI isn't signed in.")
                    else:
                        self.failed.emit(err.splitlines()[0] if err else "Couldn't reach GitHub.")
            except (OSError, subprocess.SubprocessError):
                self.failed.emit(GH_MISSING)
            finally:
                self._fetching = False
        self._thread(work)

    # For the dashboard: what the GitHub page last saw, without running gh or waking WSL.
    @Slot(result=str)
    def cachedLocal(self) -> str:
        return self._last_scan[2] if self._last_scan and self._allowed() else ""

    @Slot(result=float)
    def cacheAge(self) -> float:
        """Seconds since the cached GitHub data was fetched (-1 if there is none)."""
        try:
            return time.time() - GITHUB_CACHE.stat().st_mtime if self._allowed() else -1.0
        except OSError:
            return -1.0

    @Slot(str)
    def scanLocal(self, owner: str) -> None:
        if self._scanning or not self._allowed():
            return
        if self._last_scan and self._last_scan[1] == owner and time.monotonic() - self._last_scan[0] < self.SCAN_MAX_AGE:
            self.localReady.emit(self._last_scan[2])
            return
        self._scanning = True
        pattern = re.compile(rf"github\.com[:/]{re.escape(owner)}/([^/]+?)(?:\.git)?/?$", re.I)

        def work():
            found: dict[str, dict] = {}
            try:
                for path, origin, head, changed in self._scan_wsl() + self._scan_windows():
                    m = pattern.search(origin)
                    if m and m.group(1) not in found:
                        found[m.group(1)] = parse_status(path, head, changed)
            finally:
                result = json.dumps(found)
                self._last_scan = (time.monotonic(), owner, result)
                self._scanning = False
                self.localReady.emit(result)
        self._thread(work)

    @staticmethod
    def _scan_windows() -> list[tuple[str, str, str, int]]:
        repos = []
        root = Path.home()
        base = len(root.parts)
        for dirpath, dirnames, _files in os.walk(root):
            depth = len(Path(dirpath).parts) - base
            if ".git" in dirnames:
                origin = run(["git", "-C", dirpath, "remote", "get-url", "origin"], 5)
                if origin.returncode == 0:
                    lines = run(["git", "-C", dirpath, "status", "--porcelain=v1", "-b"], 5).stdout \
                        .decode("utf-8", "replace").splitlines()
                    repos.append((dirpath, origin.stdout.decode().strip(), lines[0] if lines else "",
                                  max(0, len(lines) - 1)))
            dirnames[:] = [] if depth >= SCAN_DEPTH else [
                d for d in dirnames if not d.startswith(".") and d not in SKIP_DIRS]
        return repos

    @staticmethod
    def _scan_wsl() -> list[tuple[str, str, str, int]]:
        if not shutil.which("wsl.exe"):
            return []
        try:
            out = run(["wsl.exe", "-e", "bash", "-s"], 30, WSL_SCAN.encode()).stdout.decode("utf-8", "replace")
        except (OSError, subprocess.SubprocessError):
            return []
        repos = []
        for line in out.splitlines():
            parts = line.split("\t")
            if len(parts) == 4 and parts[3].isdigit():
                repos.append((parts[0], parts[1], parts[2], int(parts[3])))
        return repos

    @Slot(str, str)
    def push(self, name: str, path: str) -> None:
        if not self._allowed():
            return
        argv = ["wsl.exe", "-e", "git", "-C", path, "push"] if path.startswith("/") else ["git", "-C", path, "push"]

        self._last_scan = None  # status changes after a push

        def work():
            try:
                r = run(argv, 120)
                err = r.stderr.decode("utf-8", "replace").strip().splitlines()
                ok = r.returncode == 0
                self.pushDone.emit(name, ok, "Pushed" if ok else (err[-1] if err else "Push failed"))
            except (OSError, subprocess.SubprocessError) as e:
                self.pushDone.emit(name, False, str(e))
        self._thread(work)

    @Slot(str)
    def copyText(self, text: str) -> None:
        QGuiApplication.clipboard().setText(text)


# ── Desktop pill visibility ──────────────────────────────────────────────────
# Hidden while the active window covers the top-center, and after PILL_IDLE seconds without the
# mouse in that zone; moving the mouse there (or closing the sheet) brings it back.
# With Auto hide off it stays, hidden only while a fullscreen app is in front.
class Rect(ctypes.Structure):
    _fields_ = [("left", wt.LONG), ("top", wt.LONG), ("right", wt.LONG), ("bottom", wt.LONG)]


DESKTOP_CLASSES = {"Progman", "WorkerW", "Shell_TrayWnd", "Shell_SecondaryTrayWnd"}
PILL_ZONE_HALF_WIDTH, PILL_ZONE_HEIGHT = 160, 48  # physical px around the top-center of the primary screen
PILL_IDLE = 10.0
POLL_MS = 250


def window_rect(hwnd: int) -> Rect:
    r = Rect()
    if dwmapi.DwmGetWindowAttribute(wt.HWND(hwnd), 9, ctypes.byref(r), ctypes.sizeof(r)) != 0:  # extended frame
        user32.GetWindowRect(wt.HWND(hwnd), ctypes.byref(r))
    return r


def class_name(hwnd: int) -> str:
    buf = ctypes.create_unicode_buffer(256)
    user32.GetClassNameW(wt.HWND(hwnd), buf, 256)
    return buf.value


# ── Colours: five user-picked roles; every other shade is derived from them ─
MEDIA_POLL_MS = 1000
COVER_RECHECK_S = 8.0  # after a track change
MEDIA_GAP_S = 5.0      # a skip briefly drops the browser's session: show "switching", not "nothing playing"
# Media apps as Windows names them -> (display name, process whose volume we control)
MEDIA_APPS = [("chrome", "Chrome", "chrome.exe"), ("msedge", "Edge", "msedge.exe"), ("firefox", "Firefox", "firefox.exe"),
              ("308046b0af4a39cb", "Firefox", "firefox.exe"), ("brave", "Brave", "brave.exe"), ("opera", "Opera", "opera.exe"),
              ("spotify", "Spotify", "spotify.exe"), ("vlc", "VLC", "vlc.exe"), ("zunemusic", "Media Player", "Microsoft.Media.Player.exe")]


BROWSER_EXES = {"chrome.exe", "msedge.exe", "firefox.exe", "brave.exe", "opera.exe", "vivaldi.exe"}
YTM_HOME = "https://music.youtube.com/"  # restores the last song, paused
YTM_LIKED = "https://music.youtube.com/watch?list=LM"  # "Liked music", starts at the first song


def media_app(app_id: str) -> tuple[str, str]:
    """Friendly name and audio process name for a media session's app id ("Chrome", "Spotify.exe", ...)."""
    low = app_id.lower()
    for key, name, exe in MEDIA_APPS:
        if key in low:
            return name, exe
    base = re.split(r"[!\\/]", app_id)[-1]
    exe = base if base.lower().endswith(".exe") else ""
    return (base[:-4] if exe else base) or "Media", exe


class Media(QObject):
    """Now playing, via Windows' media controls (the same sessions the volume flyout shows): browsers
    (YouTube, YouTube Music...), Spotify and so on. Also system volume and the playing app's volume.
    Polls once a second, and only while a page that shows it is visible. The WinRT calls run on a
    private asyncio thread, so they never touch the Qt thread's COM apartment."""
    changed = Signal()
    _result = Signal(dict)   # from the asyncio thread

    def __init__(self, parent=None):
        super().__init__(parent)
        self._state: dict = {"hasSession": False, "sessions": []}
        self._volume: dict = {}
        self._selected = ""            # app id the user picked; "" = whatever Windows calls current
        self._cover_key = None
        self._cover = ""
        self._cover_recheck = 0.0      # re-read the cover until then: browsers send it after the title
        self._seen_exe = ""            # remembered player, so "Play" can reopen it once it's closed
        self._resume = None            # state while waiting to press play in a newly opened tab
        self._state_at = 0.0           # when _state was last read (monotonic)
        self._had_at = 0.0             # when a session was last seen (monotonic)
        self._gap_timer = QTimer(self, singleShot=True)
        self._gap_timer.timeout.connect(self.changed.emit)  # end of the "switching" grace period
        self._resume_timer = QTimer(self, interval=300)
        self._resume_timer.timeout.connect(self._resume_step)
        self._s = QSettings()
        self._busy = False
        self._loop: asyncio.AbstractEventLoop | None = None
        self._mgr = None
        self._timer = QTimer(self, interval=MEDIA_POLL_MS)
        self._timer.timeout.connect(self._tick)
        self._result.connect(self._apply)

    def _switching(self) -> bool:
        return not self._state.get("hasSession") and self._had_at > 0 \
            and time.monotonic() - self._had_at < MEDIA_GAP_S

    def _get_state(self) -> dict:
        return {**self._state, **self._volume, "cover": self._cover, "switching": self._switching()}

    state = Property("QVariantMap", _get_state, notify=changed)

    @Slot(bool)
    def setActive(self, on: bool) -> None:
        if not on:
            self._timer.stop()
            return
        if not self._timer.isActive():
            self._timer.start()
            self._tick()

    # ---- asyncio side -----------------------------------------------------------------------
    def _run(self, coro_fn, *args) -> None:
        if self._loop is None:
            self._loop = asyncio.new_event_loop()
            threading.Thread(target=self._loop.run_forever, daemon=True, name="media").start()
        asyncio.run_coroutine_threadsafe(coro_fn(*args), self._loop)

    async def _manager(self):
        if self._mgr is None:
            from winrt.windows.media.control import GlobalSystemMediaTransportControlsSessionManager as Manager
            self._mgr = await Manager.request_async()
        return self._mgr

    async def _session(self):
        mgr = await self._manager()
        sessions = list(mgr.get_sessions())
        pick = next((s for s in sessions if s.source_app_user_model_id == self._selected), None)
        return pick or mgr.get_current_session() or (sessions[0] if sessions else None), sessions

    async def _read(self) -> None:
        try:
            session, sessions = await self._session()
            out: dict = {"hasSession": session is not None,
                         "sessions": [{"id": s.source_app_user_model_id, "name": media_app(s.source_app_user_model_id)[0]}
                                      for s in sessions]}
            if session is not None:
                app_id = session.source_app_user_model_id
                props = await session.try_get_media_properties_async()
                info = session.get_playback_info()
                tl = session.get_timeline_properties()
                ctrl = info.controls
                name, exe = media_app(app_id)
                updated = tl.last_updated_time
                out.update({
                    "id": app_id, "source": name, "exe": exe,
                    "title": props.title or "", "artist": props.artist or "", "album": props.album_title or "",
                    "playing": int(info.playback_status) == 4,  # GlobalSystemMediaTransportControlsSessionPlaybackStatus.PLAYING
                    "canPlayPause": bool(ctrl.is_play_pause_toggle_enabled or ctrl.is_play_enabled or ctrl.is_pause_enabled),
                    "canNext": bool(ctrl.is_next_enabled), "canPrev": bool(ctrl.is_previous_enabled),
                    "canSeek": bool(ctrl.is_playback_position_enabled),
                    "position": tl.position.total_seconds(), "duration": max(0.0, (tl.end_time - tl.start_time).total_seconds()),
                    "updatedAt": updated.timestamp() * 1000 if updated and updated.year > 1601 else 0,
                    "rate": info.playback_rate or 1.0,
                })
                key = (app_id, out["title"], out["artist"], out["album"])
                now = time.monotonic()
                if key != self._cover_key or now < self._cover_recheck:
                    # The new title often arrives before the new artwork, so the first read can
                    # still be the previous song's cover: keep re-reading for a few seconds.
                    data = await self._thumbnail(props)
                    if key != self._cover_key:
                        self._cover_recheck = now + COVER_RECHECK_S
                    if key != self._cover_key or data != self._cover:
                        out["coverData"] = data
                        out["coverKey"] = key
            self._result.emit(out)
        except Exception as e:  # the API can fail while apps start/stop; try again next tick
            self._result.emit({"error": str(e)})

    @staticmethod
    async def _thumbnail(props) -> str:
        if not props.thumbnail:
            return ""
        from winrt.windows.storage.streams import Buffer, InputStreamOptions
        stream = await props.thumbnail.open_read_async()
        size = min(int(stream.size), 4 * 1024 * 1024)
        if size <= 0:
            return ""
        buf = Buffer(size)
        await stream.read_async(buf, size, InputStreamOptions.READ_AHEAD)
        data = bytes(buf)
        mime = "image/png" if data[:4] == b"\x89PNG" else "image/jpeg"
        return f"data:{mime};base64," + base64.b64encode(data).decode()

    async def _command(self, name: str, *args) -> None:
        try:
            session, _ = await self._session()
            if session is not None:
                await getattr(session, name)(*args)
        except Exception:
            pass
        await asyncio.sleep(0.15)  # let the app update its state, then show it right away
        await self._read()

    # ---- Qt side ------------------------------------------------------------------------------
    def _tick(self) -> None:
        self._read_volume()
        if not self._busy:
            self._busy = True
            self._run(self._read)

    def _apply(self, out: dict) -> None:
        self._busy = False
        if "error" in out:
            return
        self._state_at = time.monotonic()
        if out.get("exe") and out["exe"] != self._seen_exe:
            self._seen_exe = out["exe"]
            self._remember_player(out["exe"], out.get("source", ""))
        if "coverKey" in out:
            self._cover_key = out.pop("coverKey")
            self._cover = out.pop("coverData")
        self._state = out
        if out.get("hasSession"):
            self._had_at = self._state_at
            self._gap_timer.stop()
        elif self._switching() and not self._gap_timer.isActive():
            self._gap_timer.start(int((MEDIA_GAP_S - (self._state_at - self._had_at)) * 1000) + 50)
        self._read_volume(emit=False)
        self.changed.emit()

    def _audio_sessions(self, exe: str) -> list:
        from pycaw.pycaw import AudioUtilities  # imported here: comtypes joins the Qt thread's COM apartment
        return [s for s in AudioUtilities.GetAllSessions()
                if s.Process and s.Process.name().lower() == exe.lower()] if exe else []

    def _read_volume(self, emit: bool = True) -> None:
        try:
            from pycaw.pycaw import AudioUtilities
            ep = AudioUtilities.GetSpeakers().EndpointVolume
            vol = {"volume": float(ep.GetMasterVolumeLevelScalar()), "muted": bool(ep.GetMute())}
            apps = self._audio_sessions(self._state.get("exe", ""))
            vol["appVolume"] = float(apps[0].SimpleAudioVolume.GetMasterVolume()) if apps else -1.0
        except Exception:
            vol = {"volume": -1.0, "muted": False, "appVolume": -1.0}
        if vol != self._volume:
            self._volume = vol
            if emit:
                self.changed.emit()

    # ---- reopening a player when nothing is playing ---------------------------------------------
    def _remember_player(self, exe: str, name: str) -> None:
        """Store the full path of the browser (or app) that last played, once per change."""
        try:
            path = next((p.info["exe"] for p in psutil.process_iter(["name", "exe"])
                         if (p.info["name"] or "").lower() == exe.lower() and p.info["exe"]), "")
        except Exception:
            path = ""
        if not path:
            return
        kind = "browser" if exe.lower() in BROWSER_EXES else "app"
        self._s.setValue(f"media/{kind}Path", path)
        self._s.setValue(f"media/{kind}Name", name)
        self.changed.emit()

    def _get_launch(self) -> dict:
        out = {}
        for kind in ("browser", "app"):
            path = str(self._s.value(f"media/{kind}Path", "") or "")
            out[kind] = str(self._s.value(f"media/{kind}Name", "") or "") if path and os.path.exists(path) else ""
        return out

    launch = Property("QVariantMap", _get_launch, notify=changed)

    @Slot(bool)
    def openYouTubeMusic(self, liked: bool) -> None:
        """Open YouTube Music in the browser that last played media (you're signed in there),
        or the default browser, and start playing: liked=False resumes the song YouTube Music
        restores (paused) on its home page, liked=True starts the "Liked music" playlist."""
        url = YTM_LIKED if liked else YTM_HOME
        path = str(self._s.value("media/browserPath", "") or "")
        opened = False
        try:
            if path and os.path.exists(path):
                subprocess.Popen([path, url], creationflags=subprocess.CREATE_NO_WINDOW | subprocess.DETACHED_PROCESS)
                opened = True
        except OSError:
            pass
        if not opened:
            webbrowser.open(url)
        # Browsers only let a new tab make sound after a real key press or click in it, so press
        # play for the user, carefully (see _resume_step).
        exe = os.path.basename(path).lower() if opened else ""
        self._resume = {"exe": exe, "opened": time.monotonic(), "deadline": time.monotonic() + 25, "seen": 0.0, "pressed": 0.0, "presses": 0}
        self._resume_timer.start()

    def _resume_step(self) -> None:
        """Presses Space (YouTube Music's play/pause key) in the new tab until it plays.

        Only ever presses when a media read taken *after* the last relevant moment says nothing
        is playing, so it can't pause music that started by itself (autoplay) or from an earlier
        press. Every press needs the browser's YouTube Music window in front. The page needs a
        few seconds before the restored song can start, so: wait 3 s after the tab is in front,
        press, re-check 2 s later, at most 3 presses, give up after 25 s."""
        r = self._resume
        now = time.monotonic()
        if r is None or now > r["deadline"]:
            self._resume = None
            self._resume_timer.stop()
            return
        if not self._busy:                     # keep the playing state fresh while we wait
            self._busy = True
            self._run(self._read)
        playing = self._state.get("hasSession") and self._state.get("playing")
        if playing and self._state_at > r["opened"]:
            self._resume = None                # it plays: done (autoplay or our press)
            self._resume_timer.stop()
            return

        hwnd = user32.GetForegroundWindow()
        buf = ctypes.create_unicode_buffer(512)
        user32.GetWindowTextW(wt.HWND(hwnd), buf, 512)
        pid = wt.DWORD()
        user32.GetWindowThreadProcessId(wt.HWND(hwnd), ctypes.byref(pid))
        try:
            proc = psutil.Process(pid.value).name().lower()
        except Exception:
            proc = ""
        in_front = "YouTube Music" in buf.value and (proc == r["exe"] if r["exe"] else proc in BROWSER_EXES)
        if not in_front:
            if not r["presses"]:
                r["seen"] = 0.0                # before the first press it must stay in front
            return
        if not r["seen"]:
            r["seen"] = now
            return

        last = r["pressed"] or r["seen"]
        wait = 2.0 if r["presses"] else 3.0
        if now - last < wait or self._state_at < last + wait - 0.5:
            return                             # page still loading, or no read since then yet
        if r["presses"] >= 3:
            self._resume = None
            self._resume_timer.stop()
            return
        VK_SPACE, KEYUP = 0x20, 0x0002
        user32.keybd_event(VK_SPACE, 0, 0, 0)
        user32.keybd_event(VK_SPACE, 0, KEYUP, 0)
        r["presses"] += 1
        r["pressed"] = now

    @Slot()
    def openLastApp(self) -> None:
        """Start the non-browser player that last played (Spotify, VLC...)."""
        path = str(self._s.value("media/appPath", "") or "")
        if path and os.path.exists(path):
            try:
                subprocess.Popen([path], creationflags=subprocess.DETACHED_PROCESS)
            except OSError:
                pass

    @Slot()
    def playPause(self) -> None:
        self._run(self._command, "try_toggle_play_pause_async")

    @Slot()
    def next(self) -> None:
        self._run(self._command, "try_skip_next_async")

    @Slot()
    def previous(self) -> None:
        self._run(self._command, "try_skip_previous_async")

    @Slot(float)
    def seek(self, seconds: float) -> None:
        self._run(self._command, "try_change_playback_position_async", int(max(0.0, seconds) * 10_000_000))

    @Slot(str)
    def selectSession(self, app_id: str) -> None:
        self._selected = app_id
        self._run(self._read)

    @Slot(float)
    def setVolume(self, value: float) -> None:
        try:
            from pycaw.pycaw import AudioUtilities
            ep = AudioUtilities.GetSpeakers().EndpointVolume
            ep.SetMasterVolumeLevelScalar(max(0.0, min(1.0, value)), None)
            if value > 0 and ep.GetMute():
                ep.SetMute(0, None)
        except Exception:
            pass
        self._read_volume()

    @Slot()
    def toggleMute(self) -> None:
        try:
            from pycaw.pycaw import AudioUtilities
            ep = AudioUtilities.GetSpeakers().EndpointVolume
            ep.SetMute(0 if ep.GetMute() else 1, None)
        except Exception:
            pass
        self._read_volume()

    @Slot(float)
    def setAppVolume(self, value: float) -> None:
        try:
            for s in self._audio_sessions(self._state.get("exe", "")):
                s.SimpleAudioVolume.SetMasterVolume(max(0.0, min(1.0, value)), None)
        except Exception:
            pass
        self._read_volume()


# ── Lyrics: LRCLIB (lrclib.net), opt-in, cached in a small capped SQLite file ──────────────────
LYRICS_DB = DATA_DIR / "lyrics.db"
LYRICS_API = "https://lrclib.net/api"
LYRICS_MAX_SONGS = 1000            # least recently played go first
LYRICS_MAX_AGE = 30 * 86400        # not played for 30 days: removed
LYRICS_MISS_AGE = 7 * 86400        # "no lyrics found" is re-checked after a week (LRCLIB grows)
LYRICS_DELAY_MS = 1200             # skipping through tracks quickly doesn't send a request per track

_LRC_LINE = re.compile(r"\[(\d+):(\d+(?:\.\d+)?)\]")
_JUNK = re.compile(r"\s*[\(\[][^\)\]]*\b(official|video|audio|lyrics?|visuali[sz]er|hd|4k|mv|m/v|clip|explicit)\b[^\)\]]*[\)\]]",
                   re.IGNORECASE)
_FEAT = re.compile(r"\s*[\(\[]?\s*\b(feat\.?|ft\.?|featuring)\s.*$", re.IGNORECASE)


def parse_lrc(text: str) -> list[dict]:
    """'[01:02.30]line' -> [{"t": 62.3, "text": "line"}], sorted; a line can carry several stamps."""
    lines = []
    for raw in text.splitlines():
        stamps = _LRC_LINE.findall(raw)
        words = _LRC_LINE.sub("", raw).strip()
        for m, s in stamps:
            lines.append({"t": int(m) * 60 + float(s), "text": words})
    lines.sort(key=lambda x: x["t"])
    return lines


def lyrics_queries(title: str, artist: str) -> list[tuple[str, str]]:
    """Search candidates, best first. YouTube titles are often 'Artist - Song (Official Video)' on a
    channel called 'Artist - Topic' or 'ArtistVEVO'."""
    a = re.sub(r"\s*-\s*Topic$", "", artist.strip())
    a = re.sub(r"\s*VEVO$", "", a, flags=re.IGNORECASE).strip()
    t = _JUNK.sub("", title).strip()
    out = []
    if " - " in t:
        left, right = (x.strip() for x in t.split(" - ", 1))
        out.append((_FEAT.sub("", right).strip(), _FEAT.sub("", left).strip()))
    out.append((_FEAT.sub("", t).strip(), _FEAT.sub("", a).strip()))
    seen, uniq = set(), []
    for q in out:
        if q[0] and q not in seen:
            seen.add(q)
            uniq.append(q)
    return uniq


class Lyrics(QObject):
    """Lyrics for what the Media page shows. Off until the user allows it: then the track's title,
    artist, album and length go to lrclib.net, once per song. Results (found or not) are kept in
    lyrics.db: at most LYRICS_MAX_SONGS songs, nothing unplayed for 30 days."""
    changed = Signal()

    def __init__(self, settings: "AppSettings", media: "Media", parent=None):
        super().__init__(parent)
        self._settings = settings
        self._media = media
        self._key = None
        self._pending = None
        self._status = "off"     # off | idle | loading | synced | plain | instrumental | none | error
        self._lines: list = []
        self._plain = ""
        self._count = 0
        self._db = None
        self._net = None
        self._reply = None
        self._delay = QTimer(self, singleShot=True, interval=LYRICS_DELAY_MS)
        self._delay.timeout.connect(self._lookup)
        self._prune_timer = QTimer(self, interval=24 * 3600 * 1000)  # runs for days after logon
        self._prune_timer.timeout.connect(self._prune)
        media.changed.connect(self._on_media)
        settings.changed.connect(self._on_settings)
        if self.allowed:
            self._open()
            self._status = "idle"

    # ---- properties ---------------------------------------------------------------------------
    allowed = Property(bool, lambda self: self._settings.lyricsAllowed, notify=changed)
    status = Property(str, lambda self: self._status, notify=changed)
    lines = Property("QVariantList", lambda self: self._lines, notify=changed)
    plain = Property(str, lambda self: self._plain, notify=changed)
    cacheCount = Property(int, lambda self: self._count, notify=changed)

    @Slot(bool)
    def setAllowed(self, on: bool) -> None:
        self._settings.lyricsAllowed = on   # _on_settings does the rest

    @Slot()
    def clear(self) -> None:
        if self._db is None and LYRICS_DB.exists():
            self._open()
        if self._db is not None:
            self._db.execute("DELETE FROM lyrics")
            self._db.commit()
            self._db.execute("VACUUM")
        self._count = 0
        self._key = None            # look the current song up again (if allowed)
        self._on_media()
        self.changed.emit()

    # ---- cache --------------------------------------------------------------------------------
    def _open(self) -> None:
        if self._db is not None:
            return
        import sqlite3
        DATA_DIR.mkdir(parents=True, exist_ok=True)
        self._db = sqlite3.connect(str(LYRICS_DB))
        self._db.execute("CREATE TABLE IF NOT EXISTS lyrics (key TEXT PRIMARY KEY, played REAL, "
                         "synced TEXT, plain TEXT, instrumental INTEGER, found INTEGER)")
        self._prune()
        self._prune_timer.start()

    def _prune(self) -> None:
        if self._db is None:
            return
        now = time.time()
        self._db.execute("DELETE FROM lyrics WHERE played < ? OR (found = 0 AND played < ?)",
                         (now - LYRICS_MAX_AGE, now - LYRICS_MISS_AGE))
        self._db.execute("DELETE FROM lyrics WHERE key NOT IN "
                         "(SELECT key FROM lyrics ORDER BY played DESC LIMIT ?)", (LYRICS_MAX_SONGS,))
        self._db.commit()
        self._count = self._db.execute("SELECT COUNT(*) FROM lyrics").fetchone()[0]

    def _store(self, key: str, data: dict | None) -> None:
        if self._db is None:
            return
        found = data is not None
        data = data or {}
        self._db.execute("INSERT OR REPLACE INTO lyrics VALUES (?, ?, ?, ?, ?, ?)",
                         (key, time.time(), data.get("syncedLyrics") or "", data.get("plainLyrics") or "",
                          int(bool(data.get("instrumental"))), int(found)))
        self._db.commit()
        self._prune()

    # ---- track changes ------------------------------------------------------------------------
    def _on_settings(self) -> None:
        on = self._settings.lyricsAllowed
        if on and self._status == "off":
            self._open()
            self._key = None
            self._set("idle")
            self._on_media()
        elif not on and self._status != "off":
            self._delay.stop()
            if self._reply is not None:
                self._reply.abort()
            self._key = None
            self._set("off")

    def _on_media(self) -> None:
        if not self.allowed:
            return
        s = self._media._state
        if not s.get("hasSession") or not s.get("title"):
            if self._key is not None:
                self._key = None
                self._set("idle")
            return
        dur = round(float(s.get("duration") or 0))
        key = "|".join([s.get("artist", "").lower().strip(), s.get("title", "").lower().strip(), str(dur)])
        if key == self._key:
            return
        self._key = key
        self._pending = {"title": s.get("title", ""), "artist": s.get("artist", ""),
                         "album": s.get("album", ""), "duration": dur}
        row = self._db.execute("SELECT synced, plain, instrumental, found FROM lyrics WHERE key = ?",
                               (key,)).fetchone() if self._db else None
        if row is not None:
            self._db.execute("UPDATE lyrics SET played = ? WHERE key = ?", (time.time(), key))
            self._db.commit()
            self._show({"syncedLyrics": row[0], "plainLyrics": row[1], "instrumental": bool(row[2])} if row[3] else None)
            return
        if self._reply is not None:
            self._reply.abort()
        self._set("loading", [], "")
        self._delay.start()

    # ---- LRCLIB -------------------------------------------------------------------------------
    def _get(self, path: str, params: dict, done) -> None:
        from PySide6.QtCore import QUrlQuery
        from PySide6.QtNetwork import QNetworkAccessManager, QNetworkReply, QNetworkRequest
        if self._net is None:
            self._net = QNetworkAccessManager(self)
        url = QUrl(f"{LYRICS_API}/{path}")
        q = QUrlQuery()
        for k, v in params.items():
            q.addQueryItem(k, str(v))
        url.setQuery(q)
        req = QNetworkRequest(url)
        req.setRawHeader(b"User-Agent", f"Dropdeck/{APP_VERSION} (https://github.com/Tejlilboy/dropdeck)".encode())
        req.setTransferTimeout(10000)
        reply = self._net.get(req)
        self._reply = reply

        def finished():
            if self._reply is reply:
                self._reply = None
            reply.deleteLater()
            if reply.error() == QNetworkReply.NetworkError.OperationCanceledError:
                return
            code = reply.attribute(QNetworkRequest.Attribute.HttpStatusCodeAttribute)
            try:
                body = json.loads(bytes(reply.readAll()).decode("utf-8")) if code == 200 else None
            except ValueError:
                body = None
            done(code, body)
        reply.finished.connect(finished)

    def _lookup(self) -> None:
        if not self.allowed or self._pending is None:
            return
        key, p = self._key, self._pending
        queries = lyrics_queries(p["title"], p["artist"])

        def finish(data):
            if key != self._key:
                return          # the song changed meanwhile
            self._store(key, data)
            self._show(data)

        def search(i: int):
            if i >= len(queries):
                return finish(None)
            track, artist = queries[i]
            params = {"track_name": track}
            if artist:
                params["artist_name"] = artist

            def got(code, body):
                if key != self._key:
                    return
                if code is None or (code != 200 and code != 404):
                    return self._set("error")
                best = None
                for r in body or []:
                    gap = abs((r.get("duration") or 0) - p["duration"]) if p["duration"] else 0
                    if p["duration"] and gap > 4:
                        continue
                    score = (bool(r.get("syncedLyrics")), bool(r.get("plainLyrics")) or bool(r.get("instrumental")), -gap)
                    if best is None or score > best[0]:
                        best = (score, r)
                if best is not None:
                    finish(best[1])
                else:
                    search(i + 1)
            self._get("search", params, got)

        # Exact match first (needs all four fields), then searches.
        if p["album"] and p["duration"] and p["artist"]:
            def exact(code, body):
                if key != self._key:
                    return
                if code == 200 and body:
                    finish(body)
                elif code is None or code not in (200, 404):
                    self._set("error")
                else:
                    search(0)
            self._get("get", {"track_name": p["title"], "artist_name": p["artist"],
                              "album_name": p["album"], "duration": p["duration"]}, exact)
        else:
            search(0)

    def _show(self, data: dict | None) -> None:
        if data is None:
            return self._set("none", [], "")
        synced = parse_lrc(data.get("syncedLyrics") or "")
        if synced:
            return self._set("synced", synced, data.get("plainLyrics") or "")
        if data.get("plainLyrics"):
            return self._set("plain", [], data["plainLyrics"].strip())
        self._set("instrumental" if data.get("instrumental") else "none", [], "")

    def _set(self, status: str, lines: list | None = None, plain: str | None = None) -> None:
        self._status = status
        if lines is not None:
            self._lines = lines
        if plain is not None:
            self._plain = plain
        if status in ("off", "idle"):
            self._lines, self._plain = [], ""
        self.changed.emit()


THEME_ROLES = ["background", "card", "highlight", "text", "accent", "school"]
THEME_PRESETS = {
    "Neutral": ["#1c1c1c", "#242424", "#404040", "#dcdcdc", "#a8a8a8", "#e0a458"],
    "Black": ["#000000", "#0e0e0e", "#2e2e2e", "#e6e6e6", "#a8a8a8", "#e0a458"],
    "Light": ["#f3f3f3", "#ffffff", "#d4d4d4", "#1f1f1f", "#5a5a5a", "#e0a458"],
}


def mix(a: QColor, b: QColor, t: float) -> str:
    return QColor.fromRgbF(*(x + (y - x) * t for x, y in zip(a.getRgbF()[:3], b.getRgbF()[:3]))).name()


class Theme(QObject):
    """Exposed to QML as the context property `theme` (theme.mantle, theme.text, …).
    Names follow mocha.js so the colours map 1:1; the coloured accents (green, blue…) stay in mocha.js."""
    changed = Signal()

    def __init__(self, parent=None):
        super().__init__(parent)
        self._s = QSettings()
        self._c: dict[str, str] = {}
        # Colours from before "Custom" existed (e.g. the old Catppuccin preset) become the Custom set.
        if self._s.value("color/custom", None) is None and self._current() not in THEME_PRESETS.values():
            self._s.setValue("color/custom", ",".join(self._current()))
        self._derive()

    def _current(self) -> list[str]:
        return [self._role(r) for r in THEME_ROLES]

    def _custom(self) -> list[str]:
        v = str(self._s.value("color/custom", "") or "").split(",")
        return v if len(v) == len(THEME_ROLES) and all(QColor.isValidColorName(c) for c in v) else []

    def _role(self, role: str) -> str:
        return str(self._s.value(f"color/{role}", THEME_PRESETS["Neutral"][THEME_ROLES.index(role)]))

    def _derive(self) -> None:
        bg, card, hi, text = (QColor(self._role(r)) for r in THEME_ROLES[:4])
        self._c = {
            "crust": mix(bg, QColor("#000000"), 0.25 if bg.lightnessF() < 0.5 else 0.07), "mantle": bg.name(), "base": card.name(),
            "surface0": mix(card, hi, 0.55), "surface1": hi.name(), "surface2": mix(hi, text, 0.18),
            "overlay0": mix(text, bg, 0.52), "subtext0": mix(text, bg, 0.25), "subtext1": mix(text, bg, 0.12),
            "text": text.name(), "accent": QColor(self._role("accent")).name(),
            "school": QColor(self._role("school")).name(),
        }
        self.changed.emit()

    def _shade(name, notify):  # noqa: N805 (property factory used in the class body)
        return Property(str, lambda self: self._c[name], notify=notify)

    crust, mantle, base = _shade("crust", changed), _shade("mantle", changed), _shade("base", changed)
    surface0, surface1 = _shade("surface0", changed), _shade("surface1", changed)
    surface2, overlay0 = _shade("surface2", changed), _shade("overlay0", changed)
    subtext0, subtext1 = _shade("subtext0", changed), _shade("subtext1", changed)
    text, accent = _shade("text", changed), _shade("accent", changed)
    school = _shade("school", changed)
    del _shade

    roles = Property("QVariantList", lambda self: [{"role": r, "value": self._role(r)} for r in THEME_ROLES],
                     notify=changed)
    # "Custom" is the user's own last colours: every edit that doesn't match a preset saves them.
    presets = Property("QStringList", lambda self: ["Neutral", "Custom", "Black", "Light"], constant=True)
    preset = Property(str, lambda self: next((n for n, v in THEME_PRESETS.items() if v == self._current()), "Custom"),
                      notify=changed)
    hasCustom = Property(bool, lambda self: bool(self._custom()), notify=changed)

    @Slot(str, str, result=bool)
    def setColor(self, role: str, value: str) -> bool:
        if role not in THEME_ROLES or not QColor.isValidColorName(value.strip()):
            return False
        self._s.setValue(f"color/{role}", QColor(value.strip()).name())
        if self._current() not in THEME_PRESETS.values():
            self._s.setValue("color/custom", ",".join(self._current()))
        self._derive()
        return True

    @Slot(str)
    def applyPreset(self, name: str) -> None:
        values = self._custom() if name == "Custom" else THEME_PRESETS.get(name, [])
        for role, value in zip(THEME_ROLES, values):
            self._s.setValue(f"color/{role}", value)
        self._derive()


class Bridge(QObject):
    toggleRequested = Signal()
    openRequested = Signal(int)   # tab index, -1 = last used
    closeRequested = Signal()
    pillHiddenChanged = Signal()
    fullscreenChanged = Signal()
    sheetOpenChanged = Signal()
    hotkeyChanged = Signal()

    def __init__(self, screen_rect: QRect, parent=None):
        super().__init__(parent)
        self._screen_rect = screen_rect
        self._settings = AppSettings(self)
        self._theme = Theme(self)
        self._stats = Stats(self)
        self._media = Media(self)
        self._lyrics = Lyrics(self._settings, self._media, self)
        self._school = School(self)
        self._notes = Notes(self)
        self._weather = Weather(self._settings, self)
        self._calendar = Calendar(self._settings, self._school, self)
        self._github = GitHub(self._settings, self)
        self._hotkey_error = ""
        self._pill_hidden = False
        self._covered = False
        self._fullscreen = False
        self._sheet_open = False
        self._last_activity = time.monotonic()
        self._pid = os.getpid()
        self._watch = QTimer(self, interval=POLL_MS)
        self._watch.timeout.connect(self._poll)
        self._watch.start()

    settings = Property(QObject, lambda self: self._settings, constant=True)
    theme = Property(QObject, lambda self: self._theme, constant=True)
    hotkeyError = Property(str, lambda self: self._hotkey_error, notify=hotkeyChanged)

    def register_hotkey(self) -> None:
        """Registers the saved hotkey at startup (falls back to the default if it's invalid)."""
        text = self._settings.hotkey
        if parse_hotkey(text) is None:
            text = DEFAULT_HOTKEY
        self._hotkey_error = "" if user32.RegisterHotKey(None, HOTKEY_ID, *parse_hotkey(text)) else \
            f"{text} is taken by another app; pick another or use the desktop pill."
        self.hotkeyChanged.emit()

    @Slot(str, result=bool)
    def setHotkey(self, text: str) -> bool:
        """Switches to a new hotkey; keeps the old one if the new one is invalid or taken."""
        parsed = parse_hotkey(text)
        if parsed is None:
            self._hotkey_error = "Use at least one modifier plus a letter, digit or F1–F12."
            self.hotkeyChanged.emit()
            return False
        user32.UnregisterHotKey(None, HOTKEY_ID)
        if user32.RegisterHotKey(None, HOTKEY_ID, *parsed):
            self._settings.store_hotkey(text)
            self._hotkey_error = ""
            ok = True
        else:
            old = parse_hotkey(self._settings.hotkey) or parse_hotkey(DEFAULT_HOTKEY)
            user32.RegisterHotKey(None, HOTKEY_ID, *old)
            self._hotkey_error = f"{text} is taken by another app."
            ok = False
        self.hotkeyChanged.emit()
        return ok

    @Slot()
    def quit(self) -> None:
        QGuiApplication.quit()

    stats = Property(QObject, lambda self: self._stats, constant=True)
    media = Property(QObject, lambda self: self._media, constant=True)
    lyrics = Property(QObject, lambda self: self._lyrics, constant=True)
    school = Property(QObject, lambda self: self._school, constant=True)
    notes = Property(QObject, lambda self: self._notes, constant=True)
    weather = Property(QObject, lambda self: self._weather, constant=True)
    calendar = Property(QObject, lambda self: self._calendar, constant=True)
    github = Property(QObject, lambda self: self._github, constant=True)
    screenRect = Property(QRect, lambda self: self._screen_rect, constant=True)
    pillHidden = Property(bool, lambda self: self._pill_hidden, notify=pillHiddenChanged)
    # A fullscreen (or borderless fullscreen) app is in front on the primary screen.
    fullscreenActive = Property(bool, lambda self: self._fullscreen, notify=fullscreenChanged)

    @Slot(QObject, int, int, int, int)
    def setInputRegion(self, window: QObject, x: int, y: int, w: int, h: int) -> None:
        """Clip a window to one rectangle, so clicks on its transparent rest reach the apps below."""
        if isinstance(window, QWindow):
            window.setMask(QRegion(x, y, max(1, w), max(1, h)))

    def _get_sheet_open(self) -> bool:
        return self._sheet_open

    def _set_sheet_open(self, value: bool) -> None:
        if value != self._sheet_open:
            self._sheet_open = value
            self._last_activity = time.monotonic()  # pill stays up for a while after the sheet closes
            if value:
                self._weather.maybe_refresh()
            self.sheetOpenChanged.emit()

    sheetOpen = Property(bool, _get_sheet_open, _set_sheet_open, notify=sheetOpenChanged)

    @Slot()
    def toggle(self) -> None:
        self.toggleRequested.emit()

    def command(self, text: str) -> None:
        verb, _, arg = text.strip().partition(" ")
        if verb == "toggle":
            self.toggleRequested.emit()
        elif verb == "open":
            self.openRequested.emit(int(arg) if arg.lstrip("-").isdigit() else -1)
        elif verb == "close":
            self.closeRequested.emit()
        elif verb == "quit":
            QGuiApplication.quit()

    def _poll(self) -> None:
        cx = user32.GetSystemMetrics(0) // 2  # primary screen center (physical px; Qt is DPI-aware)
        now = time.monotonic()

        hwnd = user32.GetForegroundWindow()
        fullscreen = False
        pid = wt.DWORD()
        user32.GetWindowThreadProcessId(wt.HWND(hwnd), ctypes.byref(pid))
        if hwnd and pid.value != self._pid:  # our own sheet being active changes nothing
            self._covered = False
            if user32.IsWindowVisible(wt.HWND(hwnd)) and not user32.IsIconic(wt.HWND(hwnd)) \
                    and class_name(hwnd) not in DESKTOP_CLASSES:
                r = window_rect(hwnd)
                self._covered = (r.left < cx + PILL_ZONE_HALF_WIDTH and r.right > cx - PILL_ZONE_HALF_WIDTH
                                 and r.top < PILL_ZONE_HEIGHT and r.bottom > 0)
                fullscreen = (r.left <= 0 and r.top <= 0 and r.right >= user32.GetSystemMetrics(0)
                              and r.bottom >= user32.GetSystemMetrics(1))

        # Our own window in front means nothing fullscreen is in front (so clicking back into a
        # fullscreen game after opening the deck over it counts as entering fullscreen again).
        if hwnd and fullscreen != self._fullscreen:
            self._fullscreen = fullscreen
            self.fullscreenChanged.emit()

        pt = wt.POINT()
        user32.GetCursorPos(ctypes.byref(pt))
        if abs(pt.x - cx) < PILL_ZONE_HALF_WIDTH and 0 <= pt.y < PILL_ZONE_HEIGHT:
            self._last_activity = now

        if self._settings.autoHide:
            hidden = self._covered or now - self._last_activity > PILL_IDLE
        else:
            hidden = self._fullscreen
        if hidden != self._pill_hidden:
            self._pill_hidden = hidden
            self.pillHiddenChanged.emit()


def pick_font() -> QFont:
    for f in (HERE / "fonts").glob("*.[ot]tf"):
        QFontDatabase.addApplicationFont(str(f))
    families = set(QFontDatabase.families())
    family = next((f for f in ("Inter", "Segoe UI Variable Text", "Segoe UI") if f in families), "Segoe UI")
    font = QFont(family)
    font.setPixelSize(13)
    return font


def migrate_legacy() -> None:
    """One-time move from the Clock Sheet name (v0.1.x): data folder, settings, toast id, logon task.
    Cheap when there's nothing left to move, since every launch (also --toggle etc.) passes here."""
    old = QSettings("local", "clocksheet")
    keys = old.allKeys()
    if not keys and not LEGACY_DATA_DIR.exists():
        return
    if LEGACY_DATA_DIR.exists() and not DATA_DIR.exists():
        try:
            LEGACY_DATA_DIR.rename(DATA_DIR)
        except OSError:
            shutil.copytree(LEGACY_DATA_DIR, DATA_DIR, dirs_exist_ok=True)
            shutil.rmtree(LEGACY_DATA_DIR, ignore_errors=True)
    if keys:
        new = QSettings()
        if not new.allKeys():
            for k in keys:
                new.setValue("Deck/" + k.split("/", 1)[1] if k.startswith("ClockSheet/") else k, old.value(k))
            new.sync()
        old.clear()
        old.sync()
    for sub in (r"Software\local\clocksheet", r"Software\local", r"Software\Classes\AppUserModelId\local.clocksheet"):
        try:
            winreg.DeleteKey(winreg.HKEY_CURRENT_USER, sub)  # only succeeds once a key is empty
        except OSError:
            pass
    if subprocess.run(["schtasks.exe", "/query", "/tn", LEGACY_TASK_NAME], capture_output=True,
                      creationflags=NO_WINDOW, check=False).returncode == 0:
        set_autostart(True)  # re-register under the new name; this also removes the old task


def selftest(out: Path) -> int:
    """Writes JSON: can this build reach Windows' media sessions and the volume controls?"""
    report: dict = {"version": APP_VERSION, "frozen": bool(FROZEN)}

    async def media():
        from winrt.windows.media.control import GlobalSystemMediaTransportControlsSessionManager as Manager
        mgr = await Manager.request_async()
        return len(list(mgr.get_sessions()))
    try:
        report["mediaSessions"] = asyncio.run(media())
    except Exception as e:
        report["mediaError"] = repr(e)
    try:
        from pycaw.pycaw import AudioUtilities
        report["volume"] = round(float(AudioUtilities.GetSpeakers().EndpointVolume.GetMasterVolumeLevelScalar()), 2)
    except Exception as e:
        report["volumeError"] = repr(e)
    try:
        from PySide6.QtNetwork import QSslSocket
        report["tls"] = QSslSocket.availableBackends()  # lyrics need HTTPS
    except Exception as e:
        report["tlsError"] = repr(e)
    out.write_text(json.dumps(report), encoding="utf-8")
    return 0 if "mediaError" not in report and "volumeError" not in report else 1


def use_software_rendering() -> None:
    """Draw with the CPU (Qt Quick's software renderer) instead of Direct3D. The deck is small and
    mostly still, so it looks and feels the same, but it skips loading the GPU driver into the
    process: measured about 85 MB less memory, 1,650 fewer handles and 24 fewer threads.
    DROPDECK_GPU=1 switches back, for comparison."""
    if os.environ.get("DROPDECK_GPU") != "1":
        from PySide6.QtQuick import QQuickWindow, QSGRendererInterface
        QQuickWindow.setGraphicsApi(QSGRendererInterface.GraphicsApi.Software)


def main() -> int:
    use_software_rendering()
    app = QGuiApplication(sys.argv)
    app.setOrganizationName("Dropdeck")  # settings go to HKCU\Software\Dropdeck\Dropdeck
    app.setApplicationName("Dropdeck")
    migrate_legacy()
    app.setQuitOnLastWindowClosed(False)

    if sys.argv[1:2] == ["--selftest"] and len(sys.argv) > 2:  # checks the media/volume libraries load; no UI
        return selftest(Path(sys.argv[2]))
    if sys.argv[1:2] == ["--autostart"]:  # used by the installer / uninstaller
        return 0 if set_autostart(sys.argv[2:3] != ["off"]) else 1

    message = " ".join(a.lstrip("-") for a in sys.argv[1:])
    sock = QLocalSocket()
    sock.connectToServer(SERVER_NAME)
    if sock.waitForConnected(300):  # already running: hand the command over (a plain start does nothing)
        if message:
            sock.write(message.encode())
            sock.waitForBytesWritten(1000)
        sock.disconnectFromServer()
        return 0
    if message == "quit":
        return 0

    DATA_DIR.mkdir(parents=True, exist_ok=True)
    existing_install = STATUS_FILE.exists()
    STATUS_FILE.unlink(missing_ok=True)
    app.setFont(pick_font())
    register_toast_app()

    bridge = Bridge(app.primaryScreen().geometry())
    problems: list[str] = []
    engine = QQmlApplicationEngine()
    engine.warnings.connect(lambda errors: problems.extend(e.toString() for e in errors))
    engine.rootContext().setContextProperty("theme", bridge.theme)
    engine.rootContext().setContextProperty("appSettings", bridge.settings)
    engine.setInitialProperties({"bridge": bridge})
    engine.load(QUrl.fromLocalFile(str(HERE / "qml" / "Main.qml")))
    if not engine.rootObjects():
        STATUS_FILE.write_text("Failed to load:\n" + "\n".join(problems or ["unknown error"]), encoding="utf-8")
        return 1

    server = QLocalServer()
    QLocalServer.removeServer(SERVER_NAME)
    server.listen(SERVER_NAME)

    def on_connection():
        conn = server.nextPendingConnection()
        conn.readyRead.connect(lambda: bridge.command(bytes(conn.readAll()).decode(errors="replace")))
        conn.disconnected.connect(conn.deleteLater)
    server.newConnection.connect(on_connection)

    hotkeys = HotkeyFilter(bridge.toggle)
    app.installNativeEventFilter(hotkeys)
    bridge.register_hotkey()
    if bridge.hotkeyError:
        problems.insert(0, bridge.hotkeyError)

    if bridge.settings.take_first_run() and not existing_install:
        show_toast("Dropdeck is running",
                   f"Press {bridge.settings.hotkey} or click the clock at the top of your screen. "
                   "Settings are behind the gear icon.")

    if message:
        QTimer.singleShot(0, lambda: bridge.command(message))
    QTimer.singleShot(5000, lambda: STATUS_FILE.write_text("\n".join(problems) or "OK", encoding="utf-8"))
    code = app.exec()
    user32.UnregisterHotKey(None, HOTKEY_ID)
    return code


if __name__ == "__main__":
    sys.exit(main())
