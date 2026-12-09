# Builds ClockSheet.exe (PyInstaller, one folder) and ClockSheet-Setup-<version>.exe (Inno Setup).
# Everything happens in %LOCALAPPDATA%\clocksheet-build (building from \\wsl.localhost is slow).
# Needs uv (https://docs.astral.sh/uv/) and Inno Setup 6 (winget install JRSoftware.InnoSetup).
#   powershell -ExecutionPolicy Bypass -File windows\packaging\build.ps1 [-ExeOnly]
param([switch]$ExeOnly)
$ErrorActionPreference = "Stop"

$here = $PSScriptRoot
$windows = Split-Path $here
$root = "$env:LOCALAPPDATA\clocksheet-build"
$src = "$root\src"
$venv = "$root\venv"
$py = "$venv\Scripts\python.exe"

$uv = (Get-Command uv -ErrorAction SilentlyContinue).Source
if (-not $uv) { $uv = "$env:USERPROFILE\.local\bin\uv.exe" }
if (-not (Test-Path $uv)) { throw "uv not found; install it first." }

New-Item -ItemType Directory -Force $root | Out-Null
robocopy $windows $src /MIR /XD __pycache__ packaging /XF *.ps1 README.md /NFL /NDL /NJH /NJS /NP | Out-Null

if (-not (Test-Path $py)) { & $uv venv --python 3.12 $venv; if ($LASTEXITCODE) { throw "uv venv failed" } }
& $uv pip install --python $py -r "$src\requirements.txt" "pyinstaller>=6.10"
if ($LASTEXITCODE) { throw "dependency install failed" }

$version = [regex]::Match((Get-Content "$src\clocksheet.py" -Raw), 'APP_VERSION = "([^"]+)"').Groups[1].Value
& $py "$here\make_icon.py" "$root\icon.ico"

$pyiArgs = @("--noconfirm", "--clean", "--windowed", "--name", "ClockSheet", "--icon", "$root\icon.ico",
    "--add-data", "$src\qml;qml", "--collect-submodules", "holidays", "--collect-data", "holidays",
    "--distpath", "$root\dist", "--workpath", "$root\work", "--specpath", $root)
if (Test-Path "$src\fonts") { $pyiArgs += @("--add-data", "$src\fonts;fonts") }
& $py -m PyInstaller @pyiArgs "$src\clocksheet.py"
if ($LASTEXITCODE) { throw "PyInstaller failed" }
"Built $root\dist\ClockSheet\ClockSheet.exe (v$version)"
if ($ExeOnly) { return }

$iscc = @("$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe", "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
    "$env:ProgramFiles\Inno Setup 6\ISCC.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $iscc) { throw "Inno Setup 6 not found (winget install JRSoftware.InnoSetup)." }
& $iscc /Q "/DAppVersion=$version" "/DDistDir=$root\dist\ClockSheet" "/DIconFile=$root\icon.ico" "/O$root\out" "$here\installer.iss"
if ($LASTEXITCODE) { throw "Inno Setup failed" }
"Built $root\out\ClockSheet-Setup-$version.exe"
