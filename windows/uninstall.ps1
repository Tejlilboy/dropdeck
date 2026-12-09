# Removes everything install.ps1 and the app created: the running app, the "Dropdeck" logon
# task, the toast app id, saved settings and %LOCALAPPDATA%\Dropdeck (app copy, venv, events).
# -KeepEvents leaves your calendar events (events.json) in place.
param([switch]$KeepEvents)

$root = "$env:LOCALAPPDATA\Dropdeck"
$py = "$root\venv\Scripts\python.exe"
if ((Test-Path $py) -and (Test-Path "$root\app\dropdeck.py")) {
    & $py "$root\app\dropdeck.py" --quit
    Start-Sleep -Milliseconds 800
}
# Anything still running from the app folder (e.g. a stuck instance).
Get-CimInstance Win32_Process -Filter "Name like 'python%'" |
    Where-Object { $_.CommandLine -like "*$root\app\dropdeck.py*" } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

Unregister-ScheduledTask -TaskName "Dropdeck" -Confirm:$false -ErrorAction SilentlyContinue
Remove-Item "$([Environment]::GetFolderPath('Startup'))\Dropdeck.lnk" -ErrorAction SilentlyContinue
Remove-Item "HKCU:\Software\Classes\AppUserModelId\Dropdeck" -Recurse -ErrorAction SilentlyContinue
Remove-Item "HKCU:\Software\Dropdeck" -Recurse -ErrorAction SilentlyContinue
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
