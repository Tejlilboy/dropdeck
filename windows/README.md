# Clock sheet for Windows 11

Port of the Linux top-edge clock sheet (Calendar / System / GitHub). See `../PORTING-WINDOWS.md`.

- **Win+Alt+C** toggles the sheet (over anything, including fullscreen apps). Esc or clicking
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
- Calendar: ISO week numbers, Julian dates, US holidays (mauve dot = federal, teal = observance).
- GitHub: uses `gh` on Windows if installed, otherwise the logged-in `gh` inside WSL. Local
  clones are found in `%USERPROFILE%` and the WSL home.

## Setup

Needs a regular Windows CPython 3.11+ (not MSYS2's) with PySide6 and psutil. The venv lives
outside the repo, in `%LOCALAPPDATA%\clocksheet\venv`:

```powershell
py -3.12 -m venv "$env:LOCALAPPDATA\clocksheet\venv"
& "$env:LOCALAPPDATA\clocksheet\venv\Scripts\python.exe" -m pip install -r windows\requirements.txt
```

## Install / run / control

Run it from a local copy, never from `\\wsl.localhost` (that keeps the WSL VM, ~1 GB, awake):

```powershell
powershell -ExecutionPolicy Bypass -File windows\install.ps1            # copy + (re)start; rerun after changes
powershell -ExecutionPolicy Bypass -File windows\install.ps1 -Startup   # also start at login (Task Scheduler: "Clock sheet")

$py = "$env:LOCALAPPDATA\clocksheet\venv\Scripts\pythonw.exe"
$app = "$env:LOCALAPPDATA\clocksheet\app\clocksheet.py"
& $py $app --open 1   # open on a tab (0 Calendar, 1 System, 2 GitHub); also --toggle, --close
& $py $app --quit
```

Startup problems are written to `%LOCALAPPDATA%\clocksheet\status.txt` ("OK" when fine).
Fonts: drop `.ttf`/`.otf` files (e.g. Inter) into `windows/fonts/` to use them; otherwise
Segoe UI Variable is used.
