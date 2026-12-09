# Dropdeck (Windows 11)

A deck of pages that drops from the top edge of the screen (Calendar / System / GitHub, more to
come). Started as the Windows port of the Linux top-edge clock sheet in `../clock-hub`; see
`../PORTING-WINDOWS.md`. Called Clock Sheet up to v0.1.1; v0.2.0 moves its settings, events and
startup task over by itself.

- **Win+Alt+C** (changeable in settings) toggles the sheet (over anything, including fullscreen apps). Esc or clicking
  elsewhere closes it; Left/Right or Ctrl+Tab switch tabs; the last tab is remembered.
- A small black/grey clock pill sits at the top-center of the desktop; click it to open the
  sheet. It slides away after 10 s without the mouse near it and while the active window covers
  that spot (maximized or fullscreen apps); moving the mouse to the top-center brings it back.
- Kept light: the sheet is only created when opened and destroyed 30 s after closing; clocks tick
  once a minute; stats sample only while the System tab is visible; GitHub/WSL calls only while
  the GitHub tab is visible (cached 5 min, local scan 1 min).
- System tab on this PC: CPU, GPU (RX 7800 XT, via performance counters), VRAM, RAM. Wi-Fi and
  Battery pills only appear on machines that have them. CPU/GPU temperatures aren't readable
  on Windows without extra tools, so they're not shown.
- Calendar: ISO week numbers, Julian dates, public holidays for the chosen country, and your own
  events (click a day) with Windows reminder toasts.
- Settings (gear next to the tabs): hotkey, 12/24-hour clock, holiday country, GitHub tab
  show/hide, colours (presets or your own hex values), and Quit. Stored in
  `HKCU\Software\Dropdeck\Dropdeck`.
- GitHub: asks permission first; nothing touches GitHub CLI or your folders until you click
  Allow (Settings → Revoke takes it back and deletes the cached data). The tab then guides you
  through installing GitHub CLI and signing in with your browser. Uses `gh` on Windows if
  installed, otherwise the one inside WSL; local clones are found in `%USERPROFILE%` and the WSL
  home. `DROPDECK_IGNORE_WSL_GH=1` ignores WSL's gh (to test the setup guide).

## Setup

Needs a regular Windows CPython 3.11+ (not MSYS2's) with PySide6-Essentials, psutil and holidays. The venv lives
outside the repo, in `%LOCALAPPDATA%\Dropdeck\venv`:

```powershell
py -3.12 -m venv "$env:LOCALAPPDATA\Dropdeck\venv"
& "$env:LOCALAPPDATA\Dropdeck\venv\Scripts\python.exe" -m pip install -r windows\requirements.txt
```

## Install / run / control

Run it from a local copy, never from `\\wsl.localhost` (that keeps the WSL VM, ~1 GB, awake):

```powershell
powershell -ExecutionPolicy Bypass -File windows\install.ps1            # copy + (re)start; rerun after changes
powershell -ExecutionPolicy Bypass -File windows\install.ps1 -Startup   # also start at login (Task Scheduler: "Dropdeck")

$py = "$env:LOCALAPPDATA\clocksheet\venv\Scripts\pythonw.exe"
$app = "$env:LOCALAPPDATA\Dropdeck\app\dropdeck.py"
& $py $app --open 1   # open on a tab (0 Calendar, 1 System, 2 GitHub); also --toggle, --close
& $py $app --quit
```

Uninstall (quits it, removes the logon task, settings, toast id and `%LOCALAPPDATA%\Dropdeck`;
`-KeepEvents` keeps your events):

```powershell
powershell -ExecutionPolicy Bypass -File windows\uninstall.ps1
```

Startup problems are written to `%LOCALAPPDATA%\Dropdeck\status.txt` ("OK" when fine).
Fonts: drop `.ttf`/`.otf` files (e.g. Inter) into `windows/fonts/` to use them; otherwise
Segoe UI Variable is used.

## Installer (Dropdeck-Setup.exe)

`packaging\build.ps1` freezes the app with PyInstaller (no Python needed on the target PC) and
wraps it with Inno Setup 6 into `Dropdeck-Setup-<version>.exe`: per-user install to
`%LOCALAPPDATA%\Programs\Dropdeck` (no admin), Start menu entry, optional start with Windows
(the same logon task; also switchable in settings), and an Apps & Features uninstaller that asks
whether to keep your events. Bump `APP_VERSION` in `dropdeck.py` for a new version.

```powershell
powershell -ExecutionPolicy Bypass -File windows\packaging\build.ps1    # -ExeOnly skips the installer
```

Output goes to `%LOCALAPPDATA%\dropdeck-build\out`.
