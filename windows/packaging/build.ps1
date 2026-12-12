# Builds Dropdeck.exe (PyInstaller, one folder) and Dropdeck-Setup-<version>.exe (Inno Setup).
# Everything happens in %LOCALAPPDATA%\dropdeck-build (building from \\wsl.localhost is slow).
# Needs uv (https://docs.astral.sh/uv/) and Inno Setup 6 (winget install JRSoftware.InnoSetup).
#   powershell -ExecutionPolicy Bypass -File windows\packaging\build.ps1 [-ExeOnly]
param([switch]$ExeOnly)
$ErrorActionPreference = "Stop"

$here = $PSScriptRoot
$windows = Split-Path $here
$root = "$env:LOCALAPPDATA\dropdeck-build"
$src = "$root\src"
$venv = "$root\venv"
$py = "$venv\Scripts\python.exe"

$uv = (Get-Command uv -ErrorAction SilentlyContinue).Source
if (-not $uv) { $uv = "$env:USERPROFILE\.local\bin\uv.exe" }
if (-not (Test-Path $uv)) { throw "uv not found; install it first." }

New-Item -ItemType Directory -Force $root | Out-Null
robocopy $windows $src /MIR /XD __pycache__ packaging docs /XF *.ps1 README.md /NFL /NDL /NJH /NJS /NP | Out-Null

if (-not (Test-Path $py)) { & $uv venv --python 3.12 $venv; if ($LASTEXITCODE) { throw "uv venv failed" } }
& $uv pip install --python $py -r "$src\requirements.txt" "pyinstaller>=6.10"
if ($LASTEXITCODE) { throw "dependency install failed" }

$version = [regex]::Match((Get-Content "$src\dropdeck.py" -Raw), 'APP_VERSION = "([^"]+)"').Groups[1].Value
& $py "$here\make_icon.py" "$root\icon.ico"

$pyiArgs = @("--noconfirm", "--clean", "--windowed", "--name", "Dropdeck", "--icon", "$root\icon.ico",
    "--add-data", "$src\qml;qml", "--collect-submodules", "holidays", "--collect-data", "holidays",
    "--collect-submodules", "winrt", "--collect-submodules", "pycaw",
    "--distpath", "$root\dist", "--workpath", "$root\work", "--specpath", $root)
if (Test-Path "$src\fonts") { $pyiArgs += @("--add-data", "$src\fonts;fonts") }
& $py -m PyInstaller @pyiArgs "$src\dropdeck.py"
if ($LASTEXITCODE) { throw "PyInstaller failed" }

# Licenses shipped with the app: ours, the notices, the GPL/LGPL texts (Qt/PySide6 are LGPL-3.0)
# and each bundled package's own license file.
$lic = "$root\dist\Dropdeck\licenses"
New-Item -ItemType Directory -Force $lic | Out-Null
$repo = Split-Path $windows
Copy-Item "$repo\LICENSE" "$lic\Dropdeck-LICENSE.txt"
Copy-Item "$repo\THIRD-PARTY-NOTICES.md" "$lic\THIRD-PARTY-NOTICES.md"
Copy-Item "$here\licenses\*.txt" $lic
$site = "$venv\Lib\site-packages"
foreach ($pkg in "pyside6_essentials", "shiboken6", "psutil", "holidays", "python_dateutil", "tzdata", "winrt_runtime", "pycaw", "comtypes") {
    $info = Get-ChildItem $site -Directory -Filter "$pkg-*.dist-info" | Select-Object -First 1
    if (-not $info) { throw "no dist-info for $pkg" }
    Get-ChildItem $info.FullName -Recurse -File | Where-Object Name -match '^(LICEN[CS]E|COPYING|NOTICE)|LicenseRef' |
        ForEach-Object { Copy-Item $_.FullName "$lic\$pkg-$($_.Name)" }
}
$pyHome = & $py -c "import sys; print(sys.base_prefix)"
Copy-Item "$pyHome\LICENSE.txt" "$lic\Python-LICENSE.txt"

"Built $root\dist\Dropdeck\Dropdeck.exe (v$version)"
if ($ExeOnly) { return }

$iscc = @("$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe", "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
    "$env:ProgramFiles\Inno Setup 6\ISCC.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $iscc) { throw "Inno Setup 6 not found (winget install JRSoftware.InnoSetup)." }
& $iscc /Q "/DAppVersion=$version" "/DDistDir=$root\dist\Dropdeck" "/DIconFile=$root\icon.ico" "/O$root\out" "$here\installer.iss"
if ($LASTEXITCODE) { throw "Inno Setup failed" }
"Built $root\out\Dropdeck-Setup-$version.exe"
