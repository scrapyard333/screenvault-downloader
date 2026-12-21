param([switch]$FromTemp)

$ErrorActionPreference = "Continue"

# Uninstall Abbas Buddy. Removes the app and shortcuts.
# Downloads and settings are KEPT by default.

$installRoot = Join-Path $env:LOCALAPPDATA "AbbasBuddy\app"
$appHome = Join-Path $env:LOCALAPPDATA "AbbasBuddy"

# If running from inside the install folder, relaunch a temp copy so the
# folder can be removed cleanly.
if (-not $FromTemp -and $PSScriptRoot -like "$installRoot*") {
    $tempCopy = Join-Path $env:TEMP "Uninstall-AbbasBuddy.ps1"
    Copy-Item -LiteralPath $PSCommandPath -Destination $tempCopy -Force
    Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$tempCopy`" -FromTemp"
    exit 0
}

Write-Host ""
Write-Host "Uninstall Abbas Buddy" -ForegroundColor Cyan
$answer = Read-Host "Remove Abbas Buddy from this laptop? Your downloaded videos and settings are kept. (Y/N)"
if ($answer -notmatch "^[Yy]") {
    Write-Host "Cancelled. Nothing was removed."
    Read-Host "Press Enter to close"
    exit 0
}

# Stop running Abbas Buddy (only its own processes).
$runDir = Join-Path $HOME ".abbas-buddy\run"
foreach ($name in @("engine.pid", "screen.pid")) {
    $pidFile = Join-Path $runDir $name
    if (Test-Path -LiteralPath $pidFile) {
        $recorded = (Get-Content -LiteralPath $pidFile -ErrorAction SilentlyContinue | Select-Object -First 1)
        if ($recorded -match "^\d+$") {
            Stop-Process -Id ([int]$recorded) -Force -ErrorAction SilentlyContinue
        }
    }
}
Get-CimInstance Win32_Process -ErrorAction SilentlyContinue |
    Where-Object {
        $_.ProcessId -ne $PID -and $_.CommandLine -and
        (($_.CommandLine -match "screenvault_helper\.main") -or
         (($_.Name -match "^node(\.exe)?$") -and ($_.CommandLine -match "next") -and
          (($_.CommandLine -match "AbbasBuddy") -or ($_.CommandLine -match "abbas-buddy"))))
    } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Sleep -Seconds 2

# Shortcuts.
$desktop = [Environment]::GetFolderPath("Desktop")
$programs = [Environment]::GetFolderPath("Programs")
Remove-Item -LiteralPath (Join-Path $desktop "Abbas Buddy.lnk") -Force -ErrorAction SilentlyContinue
$menuDir = Join-Path $programs "Abbas Buddy"
if (Test-Path -LiteralPath $menuDir) { Remove-Item -LiteralPath $menuDir -Recurse -Force -ErrorAction SilentlyContinue }

# App files (never user data).
if (Test-Path -LiteralPath $appHome) {
    $resolved = (Resolve-Path -LiteralPath $appHome).Path
    if ($resolved -eq $appHome) {
        Remove-Item -LiteralPath $appHome -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Write-Host ""
Write-Host "Abbas Buddy removed. Your videos in Downloads\Abbas Buddy and" -ForegroundColor Green
Write-Host "your settings were kept, so reinstalling later restores everything."
$wipe = Read-Host "Also delete settings and downloaded videos forever? (Y/N)"
if ($wipe -match "^[Yy]") {
    $confirm = Read-Host "Type DELETE to confirm permanent deletion"
    if ($confirm -eq "DELETE") {
        Remove-Item -LiteralPath (Join-Path $HOME ".abbas-buddy") -Recurse -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath (Join-Path $HOME "Downloads\Abbas Buddy") -Recurse -Force -ErrorAction SilentlyContinue
        Write-Host "Settings and downloaded videos deleted."
    }
    else {
        Write-Host "Kept. Nothing else was deleted."
    }
}
Read-Host "Press Enter to close"
