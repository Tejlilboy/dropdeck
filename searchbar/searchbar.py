#!/usr/bin/env python3
"""Bottom-center search bar for KDE Plasma (Wayland), powered by KRunner's search engine.

Stays running in the background (started at login). Toggle it with:
  * Alt+Meta  (registered as a KDE global shortcut; change it in System Settings > Shortcuts > "Search Bar")
  * qdbus6 local.searchbar / local.searchbar.toggle
Open with text prefilled:
  * qdbus6 local.searchbar / local.searchbar.query "firefox"

Also hosts the clock sheet (calendar + system stats) that drops from the top edge when the
Clock Hub pill in the panel is clicked, or with:
  * Meta+C  (KDE global shortcut "Toggle Clock Sheet", changeable in System Settings > Shortcuts)
  * qdbus6 local.searchbar / local.searchbar.toggleClock
"""
import json
import os
import re
import signal
import subprocess
import sys
from pathlib import Path

from PySide6.QtCore import SLOT, ClassInfo, Property, QObject, QProcess, QTimer, QUrl, Signal, Slot
from PySide6.QtDBus import QDBusConnection, QDBusInterface
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine

HERE = Path(__file__).resolve().parent
# Read by ~/Documents/projects/widget-check.sh: "OK", or the QML problems seen at startup.
STATUS_FILE = Path.home() / ".cache/searchbar-status.txt"
SERVICE = "local.searchbar"
COMPONENT = "searchbar"

# GitHub tab: one GraphQL request through the already-logged-in `gh` CLI, cached on disk.
GITHUB_CACHE = Path.home() / ".cache/clocksheet-github.json"
GITHUB_QUERY = """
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
"""
# Where to look for local clones of your repos (depth-limited, hidden dirs skipped).
LOCAL_SCAN_ROOT = Path.home()
LOCAL_SCAN_DEPTH = 4
SKIP_DIRS = {"node_modules", "venv", ".venv", "target", "build", "dist", "__pycache__"}

# Qt key codes. A modifier-only shortcut is stored as "<held modifier> | <released modifier key>",
# so register both orders: hold Alt + release Meta, and hold Meta + release Alt.
ALT, META = 0x08000000, 0x10000000
KEY_META, KEY_ALT, KEY_C = 0x01000022, 0x01000023, 0x43

# action name -> (friendly name, default keys)
SHORTCUTS = {
    "toggle": ("Toggle Search Bar", [ALT | KEY_META, META | KEY_ALT]),
    "toggleClock": ("Toggle Clock Sheet", [META | KEY_C]),
}

# KGlobalAccel::SetShortcutFlag
SET_PRESENT, IS_DEFAULT = 2, 8


def kglobalaccel(method: str, *args: str) -> None:
    subprocess.run(
        ["gdbus", "call", "--session", "-d", "org.kde.kglobalaccel", "-o", "/kglobalaccel",
         "-m", f"org.kde.KGlobalAccel.{method}", *args],
        capture_output=True, text=True, check=False,
    )


def register_shortcuts() -> None:
    for action, (friendly, default_keys) in SHORTCUTS.items():
        ids = str([COMPONENT, action, "Search Bar", friendly])  # a Python list of str is valid GVariant text
        keys = "[" + ", ".join(f"([{k}, 0, 0, 0],)" for k in default_keys) + "]"
        kglobalaccel("doRegister", ids)
        kglobalaccel("setShortcutKeys", ids, keys, str(IS_DEFAULT))
        # Autoloading: keeps the user's shortcut if they changed it in System Settings.
        kglobalaccel("setShortcutKeys", ids, keys, str(SET_PRESENT))


class GitHub(QObject):
    """Fetches contributions + recent repos via `gh api graphql` without blocking the UI."""
    dataReady = Signal(str)   # raw JSON
    failed = Signal(str)      # short error message

    def __init__(self, parent=None):
        super().__init__(parent)
        self._proc: QProcess | None = None

    @Slot(result=str)
    def cached(self) -> str:
        try:
            return GITHUB_CACHE.read_text()
        except OSError:
            return ""

    @Slot()
    def refresh(self) -> None:
        if self._proc is not None:
            return  # already fetching
        proc = QProcess(self)
        proc.finished.connect(lambda code, _status: self._done(proc, code))
        proc.errorOccurred.connect(lambda _err: self._done(proc, -1))
        self._proc = proc
        proc.start("gh", ["api", "graphql", "-f", f"query={GITHUB_QUERY}"])

    def _done(self, proc: QProcess, code: int) -> None:
        if self._proc is not proc:
            return
        self._proc = None
        out = bytes(proc.readAllStandardOutput()).decode(errors="replace")
        if code == 0 and out.strip():
            GITHUB_CACHE.write_text(out)
            self.dataReady.emit(out)
        else:
            err = bytes(proc.readAllStandardError()).decode(errors="replace").strip().splitlines()
            self.failed.emit(err[0] if err else "Couldn't reach GitHub (is `gh` logged in?)")
        proc.deleteLater()

    # ── Local clones: sync status + push ────────────────────────────────────
    localReady = Signal(str)          # JSON: {repoName: {path, changed, ahead, behind, branch}}
    pushDone = Signal(str, bool, str) # repoName, ok, message

    @Slot(str)
    def scanLocal(self, owner: str) -> None:
        """Find local clones whose origin is github.com/<owner>/<repo> and report their status."""
        found = {}
        pattern = re.compile(rf"github\.com[:/]{re.escape(owner)}/([^/]+?)(?:\.git)?/?$", re.I)
        root_depth = len(LOCAL_SCAN_ROOT.parts)
        for dirpath, dirnames, _files in os.walk(LOCAL_SCAN_ROOT):
            depth = len(Path(dirpath).parts) - root_depth
            if ".git" in dirnames:
                origin = self._git(dirpath, "remote", "get-url", "origin")
                m = pattern.search(origin or "")
                if m and m.group(1) not in found:
                    found[m.group(1)] = self._status(dirpath)
            dirnames[:] = [] if depth >= LOCAL_SCAN_DEPTH else [
                d for d in dirnames if not d.startswith(".") and d not in SKIP_DIRS]
        self.localReady.emit(json.dumps(found))

    @staticmethod
    def _git(path: str, *args: str) -> str | None:
        r = subprocess.run(["git", "-C", path, *args], capture_output=True, text=True, timeout=5, check=False)
        return r.stdout.strip() if r.returncode == 0 else None

    def _status(self, path: str) -> dict:
        out = self._git(path, "status", "--porcelain=v1", "-b") or ""
        lines = out.splitlines()
        head = lines[0] if lines else ""
        ahead = re.search(r"ahead (\d+)", head)
        behind = re.search(r"behind (\d+)", head)
        return {
            "path": path,
            "branch": head[3:].split("...")[0] if head.startswith("## ") else "",
            "changed": max(0, len(lines) - 1),
            "ahead": int(ahead.group(1)) if ahead else 0,
            "behind": int(behind.group(1)) if behind else 0,
        }

    @Slot(str, str)
    def push(self, name: str, path: str) -> None:
        proc = QProcess(self)

        def done(code, _status=None):
            err = bytes(proc.readAllStandardError()).decode(errors="replace").strip().splitlines()
            ok = code == 0
            self.pushDone.emit(name, ok, "Pushed" if ok else (err[-1] if err else "Push failed"))
            proc.deleteLater()

        proc.finished.connect(done)
        proc.errorOccurred.connect(lambda _e: done(-1))
        proc.start("git", ["-C", path, "push"])

    @Slot(str)
    def copyText(self, text: str) -> None:
        QGuiApplication.clipboard().setText(text)


@ClassInfo({"D-Bus Interface": SERVICE})
class Bridge(QObject):
    toggleRequested = Signal()
    queryRequested = Signal(str)
    toggleClockRequested = Signal()

    def __init__(self, parent=None):
        super().__init__(parent)
        self._github = GitHub(self)

    def _get_github(self) -> QObject:
        return self._github

    # Not a slot, so it isn't exported over D-Bus; QML reads it as bridge.github.
    github = Property(QObject, _get_github, constant=True)

    @Slot()
    def toggle(self) -> None:
        self.toggleRequested.emit()

    @Slot(str)
    def query(self, text: str) -> None:
        self.queryRequested.emit(text)

    clock_ok = False  # set once ClockSheet.qml has loaded

    @Slot(result=bool)
    def toggleClock(self) -> bool:
        """Returns False if the clock sheet isn't available, so the panel pill can fall back."""
        if self.clock_ok:
            self.toggleClockRequested.emit()
        return self.clock_ok

    @Slot(str, str, "qlonglong")
    def shortcutPressed(self, component: str, action: str, _timestamp: int) -> None:
        if component != COMPONENT:
            return
        if action == "toggle":
            self.toggleRequested.emit()
        elif action == "toggleClock":
            self.toggleClockRequested.emit()


def main() -> int:
    app = QGuiApplication(sys.argv)
    app.setApplicationName("searchbar")
    app.setOrganizationName("local")  # settings (e.g. last clock tab) go to ~/.config/local/searchbar.conf
    app.setQuitOnLastWindowClosed(False)
    # KRunner/KIO jobs use QEventLoopLocker; with quit-lock on, releasing the last one quits the app.
    app.setQuitLockEnabled(False)

    bus = QDBusConnection.sessionBus()
    if not bus.registerService(SERVICE):
        # Already running: just toggle that instance.
        QDBusInterface(SERVICE, "/", SERVICE, bus).call("toggle")
        return 0

    STATUS_FILE.unlink(missing_ok=True)  # never leave a stale "OK" from a previous run
    bridge = Bridge()
    bus.registerObject("/", bridge, QDBusConnection.ExportAllSlots)
    bus.connect("org.kde.kglobalaccel", f"/component/{COMPONENT}", "org.kde.kglobalaccel.Component",
                "globalShortcutPressed", bridge, SLOT("shortcutPressed(QString,QString,qlonglong)"))
    register_shortcuts()

    problems: list[str] = []
    engine = QQmlApplicationEngine()
    engine.warnings.connect(lambda errors: problems.extend(e.toString() for e in errors))
    engine.setInitialProperties({"bridge": bridge})
    engine.load(QUrl.fromLocalFile(str(HERE / "Main.qml")))
    if not engine.rootObjects():
        STATUS_FILE.write_text("Search bar failed to load:\n" + "\n".join(problems or ["unknown error"]))
        return 1
    # Clock sheet is optional: if it fails to load, the search bar still works and the
    # panel clock falls back to its normal popup.
    engine.load(QUrl.fromLocalFile(str(HERE / "ClockSheet.qml")))
    bridge.clock_ok = len(engine.rootObjects()) >= 2
    if not bridge.clock_ok:
        problems.insert(0, "Clock sheet failed to load (panel clock is using its fallback popup).")

    def write_status() -> None:
        STATUS_FILE.write_text("\n".join(problems) if problems else "OK")

    # Give startup a few seconds so early runtime errors are included too.
    QTimer.singleShot(5000, write_status)

    signal.signal(signal.SIGINT, signal.SIG_DFL)
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())
