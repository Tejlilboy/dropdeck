# Clock sheet for Windows 11

Port of the Linux top-edge clock sheet (Calendar / System / GitHub). See `../PORTING-WINDOWS.md`.

- **Win+Alt+C** toggles the sheet (over anything, including fullscreen apps). Esc or clicking
  elsewhere closes it; Left/Right or Ctrl+Tab switch tabs; the last tab is remembered.
- A small clock pill sits at the top-center of the desktop; click it to open the sheet. It hides
  while the active window covers that spot (maximized or fullscreen apps).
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

## Run / control

```powershell
$py = "$env:LOCALAPPDATA\clocksheet\venv\Scripts\pythonw.exe"
& $py windows\clocksheet.py            # start (a second start just toggles the sheet)
& $py windows\clocksheet.py --open 1   # open on a tab (0 Calendar, 1 System, 2 GitHub)
& $py windows\clocksheet.py --quit
```

Startup problems are written to `%LOCALAPPDATA%\clocksheet\status.txt` ("OK" when fine).
Fonts: drop `.ttf`/`.otf` files (e.g. Inter) into `windows/fonts/` to use them; otherwise
Segoe UI Variable is used.
