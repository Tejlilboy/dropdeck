# Removes everything install.ps1 and the app created: the running app, the "Clock sheet" logon
# task, the toast app id, saved settings and %LOCALAPPDATA%\clocksheet (app copy, venv, events).
# -KeepEvents leaves your calendar events (events.json) in place.
param([switch]$KeepEvents)

$root = "$env:LOCALAPPDATA\clocksheet"
$py = "$root\venv\Scripts\python.exe"
if ((Test-Path $py) -and (Test-Path "$root\app\clocksheet.py")) {
    & $py "$root\app\clocksheet.py" --quit
    Start-Sleep -Milliseconds 800
}
# Anything still running from the app folder (e.g. a stuck instance).
Get-CimInstance Win32_Process -Filter "Name like 'python%'" |
    Where-Object { $_.CommandLine -like "*$root\app\clocksheet.py*" } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

Unregister-ScheduledTask -TaskName "Clock sheet" -Confirm:$false -ErrorAction SilentlyContinue
Remove-Item "$([Environment]::GetFolderPath('Startup'))\Clock sheet.lnk" -ErrorAction SilentlyContinue
Remove-Item "HKCU:\Software\Classes\AppUserModelId\local.clocksheet" -Recurse -ErrorAction SilentlyContinue
Remove-Item "HKCU:\Software\local\clocksheet" -Recurse -ErrorAction SilentlyContinue
$org = Get-Item "HKCU:\Software\local" -ErrorAction SilentlyContinue
if ($org -and $org.SubKeyCount -eq 0 -and $org.ValueCount -eq 0) { Remove-Item "HKCU:\Software\local" }

if (Test-Path $root) {
    if ($KeepEvents -and (Test-Path "$root\events.json")) {
        Get-ChildItem $root | Where-Object Name -ne "events.json" | Remove-Item -Recurse -Force
        "Removed. Your events are still in $root\events.json"
    } else {
        Remove-Item $root -Recurse -Force
        "Removed."
    }
} else {
    "Removed."
}
