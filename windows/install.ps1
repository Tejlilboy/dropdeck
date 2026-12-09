# Copies windows/ to %LOCALAPPDATA%\clocksheet\app and (re)starts it from there.
# Running from the \\wsl.localhost share would keep the WSL VM (~1 GB) alive all the time.
# Run again after every change. -Startup also adds a shortcut to the Startup folder.
param([switch]$Startup)

$root = "$env:LOCALAPPDATA\clocksheet"
$app = "$root\app"
$pyw = "$root\venv\Scripts\pythonw.exe"
if (-not (Test-Path $pyw)) { throw "Missing $pyw; create the venv first (see README.md)." }

if (Test-Path "$app\clocksheet.py") {
    & "$root\venv\Scripts\python.exe" "$app\clocksheet.py" --quit
    Start-Sleep -Milliseconds 800
}
robocopy $PSScriptRoot $app /MIR /XD __pycache__ /XF install.ps1 README.md requirements.txt /NFL /NDL /NJH /NJS /NP | Out-Null
Start-Process $pyw -ArgumentList "`"$app\clocksheet.py`""

if ($Startup) {
    $lnk = (New-Object -ComObject WScript.Shell).CreateShortcut("$([Environment]::GetFolderPath('Startup'))\Clock sheet.lnk")
    $lnk.TargetPath = $pyw
    $lnk.Arguments = "`"$app\clocksheet.py`""
    $lnk.WorkingDirectory = $app
    $lnk.Save()
}
"Installed to $app"
