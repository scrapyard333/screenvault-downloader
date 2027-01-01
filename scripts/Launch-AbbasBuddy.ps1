param([switch]$NoBrowser)

$ErrorActionPreference = "Continue"

# Abbas Buddy hidden launcher (Windows laptop, standalone).
# Double-click the ONE desktop shortcut: no terminal appears. This starts
# the download engine and screen hidden in the background (only what is
# missing - never duplicates), waits until Abbas Buddy answers, then opens
# the browser already connected. A message box appears ONLY on real failure.
# Everything is laptop-only (127.0.0.1): no phone, no QR, no Wi-Fi needed.

$repoRoot = Split-Path -Parent $PSScriptRoot
$stateDir = Join-Path $HOME ".abbas-buddy"
$logDir = Join-Path $stateDir "logs"
$runDir = Join-Path $stateDir "run"
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
New-Item -ItemType Directory -Force -Path $runDir | Out-Null
$logFile = Join-Path $logDir "launcher.log"

function Write-Log {
    param([string]$Message)
    try {
        $stamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        Add-Content -LiteralPath $logFile -Value "[$stamp] $Message" -Encoding ASCII
    } catch { }
}

function Show-Failure {
    param([string]$Message)
    Write-Log "FAILED: $Message"
    $full = "Abbas Buddy could not start.`r`n`r`n$Message`r`n`r`nDetails were saved to:`r`n$logFile"
    try {
        Add-Type -AssemblyName System.Windows.Forms
        [void][System.Windows.Forms.MessageBox]::Show($full, "Abbas Buddy", "OK", "Warning")
    } catch {
        try {
            $wshell = New-Object -ComObject WScript.Shell
            [void]$wshell.Popup($full, 0, "Abbas Buddy", 48)
        } catch { }
    }
}

function Test-AbbasUrl {
    param([string]$Url)
    try {
        $response = Invoke-WebRequest -UseBasicParsing -TimeoutSec 2 $Url
        return ($response.Content -match "Abbas Buddy")
    } catch { return $false }
}

function Test-PortBusy {
    param([int]$Port)
    try {
        return [bool](Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue)
    } catch { return $false }
}

function Refresh-Path {
    $machine = [Environment]::GetEnvironmentVariable("Path", "Machine")
    $user = [Environment]::GetEnvironmentVariable("Path", "User")
    $parts = @()
    foreach ($chunk in @($machine, $user, $env:Path)) {
        if ($chunk) { $parts += ($chunk -split ";") }
    }
    $seen = @{}; $unique = @()
    foreach ($part in $parts) {
        $trimmed = $part.Trim()
        if ($trimmed -and -not $seen.ContainsKey($trimmed.ToLowerInvariant())) {
            $seen[$trimmed.ToLowerInvariant()] = $true
            $unique += $trimmed
        }
    }
    $env:Path = ($unique -join ";")
}

function Open-Browser {
    if ($NoBrowser) { return }
    try { Start-Process "http://localhost:3000" } catch { Write-Log "Could not open browser: $($_.Exception.Message)" }
}

function Wait-Ready {
    param([int]$Seconds)
    $deadline = (Get-Date).AddSeconds($Seconds)
    while ((Get-Date) -lt $deadline) {
        if ((Test-AbbasUrl "http://127.0.0.1:8765/health") -and (Test-AbbasUrl "http://127.0.0.1:3000")) {
            return $true
        }
        Start-Sleep -Milliseconds 700
    }
    return $false
}

Write-Log "Launcher started."

# Single-instance: a second double-click while starting just waits, then
# opens the browser. It never starts duplicate engines/screens.
$mutex = New-Object System.Threading.Mutex($false, "Local\AbbasBuddyLauncher")
$acquired = $false
try { $acquired = $mutex.WaitOne(0) } catch { $acquired = $false }
if (-not $acquired) {
    Write-Log "Another launch is already in progress; waiting for it."
    if (Wait-Ready 90) { Open-Browser; exit 0 }
    Show-Failure "Abbas Buddy is still starting. Wait a moment, then double-click the Abbas Buddy shortcut again."
    exit 1
}

try {
    $helperOk = Test-AbbasUrl "http://127.0.0.1:8765/health"
    $webOk = Test-AbbasUrl "http://127.0.0.1:3000"
    if ($helperOk -and $webOk) {
        Write-Log "Already running; opening browser only."
        Open-Browser
        exit 0
    }

    $venvDir = Join-Path $repoRoot "apps\helper\.venv\Scripts"
    $pythonw = Join-Path $venvDir "pythonw.exe"
    $python = Join-Path $venvDir "python.exe"
    $nextBin = Join-Path $repoRoot "node_modules\next\dist\bin\next"
    $buildId = Join-Path $repoRoot "apps\web\.next\BUILD_ID"
    if (-not (Test-Path -LiteralPath $python) -or -not (Test-Path -LiteralPath $nextBin) -or -not (Test-Path -LiteralPath $buildId)) {
        Show-Failure "Abbas Buddy is not installed yet on this laptop. Run the one-time installer once (scripts\Install-AbbasBuddy.ps1), then use the desktop shortcut."
        exit 1
    }

    if (-not $helperOk -and (Test-PortBusy 8765)) {
        Show-Failure "Another app is using port 8765, so Abbas Buddy cannot start. Close that app (or restart the laptop), then double-click Abbas Buddy again."
        exit 1
    }
    if (-not $webOk -and (Test-PortBusy 3000)) {
        Show-Failure "Another app is using port 3000, so Abbas Buddy cannot start. Close that app (or restart the laptop), then double-click Abbas Buddy again."
        exit 1
    }

    Refresh-Path
    $env:ABBAS_BUDDY_HOST = "127.0.0.1"
    $env:ABBAS_BUDDY_HELPER_PORT = "8765"
    $env:PYTHONUTF8 = "1"

    if (-not $helperOk) {
        $helperExe = if (Test-Path -LiteralPath $pythonw) { $pythonw } else { $python }
        Write-Log "Starting engine hidden: $helperExe"
        $proc = Start-Process -FilePath $helperExe -ArgumentList @("-m", "screenvault_helper.main") `
            -WorkingDirectory (Join-Path $repoRoot "apps\helper") -WindowStyle Hidden -PassThru `
            -RedirectStandardOutput (Join-Path $logDir "engine.log") `
            -RedirectStandardError (Join-Path $logDir "engine-error.log")
        Set-Content -LiteralPath (Join-Path $runDir "engine.pid") -Value $proc.Id -Encoding ASCII
    }

    if (-not $webOk) {
        $nodeExe = $null
        $nodeCmd = Get-Command node -ErrorAction SilentlyContinue
        if ($nodeCmd -and $nodeCmd.Source -notmatch "WindowsApps") { $nodeExe = $nodeCmd.Source }
        if (-not $nodeExe) {
            $known = Join-Path $env:ProgramFiles "nodejs\node.exe"
            if (Test-Path -LiteralPath $known) { $nodeExe = $known }
        }
        if (-not $nodeExe) {
            Show-Failure "Node.js could not be found. Run the one-time installer once (scripts\Install-AbbasBuddy.ps1), then use the desktop shortcut."
            exit 1
        }
        Write-Log "Starting screen hidden: $nodeExe"
        $webDir = Join-Path $repoRoot "apps\web"
        $proc = Start-Process -FilePath $nodeExe `
            -ArgumentList @("`"$nextBin`"", "start", "`"$webDir`"", "-H", "127.0.0.1", "-p", "3000") `
            -WorkingDirectory $repoRoot -WindowStyle Hidden -PassThru `
            -RedirectStandardOutput (Join-Path $logDir "screen.log") `
            -RedirectStandardError (Join-Path $logDir "screen-error.log")
        Set-Content -LiteralPath (Join-Path $runDir "screen.pid") -Value $proc.Id -Encoding ASCII
    }

    if (Wait-Ready 60) {
        Write-Log "Ready; opening browser."
        Open-Browser
        exit 0
    }

    Show-Failure "Abbas Buddy did not finish starting. Try the desktop shortcut once more. If it keeps happening, restart the laptop and try again."
    exit 1
}
catch {
    Show-Failure $_.Exception.Message
    exit 1
}
finally {
    if ($acquired) { try { $mutex.ReleaseMutex() } catch { } }
    try { $mutex.Dispose() } catch { }
}
