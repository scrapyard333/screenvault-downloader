param([switch]$ShowMessage)

$ErrorActionPreference = "Continue"

# Stop Abbas Buddy (Windows). No terminal needed: Start Menu > Abbas Buddy
# > Stop Abbas Buddy. Only processes that provably belong to Abbas Buddy
# are stopped; other apps are left alone.

$repoRoot = Split-Path -Parent $PSScriptRoot
$runDir = Join-Path $HOME ".abbas-buddy\run"

function Test-AbbasBuddyProcess {
    param($Process)
    if (-not $Process -or -not $Process.CommandLine) { return $false }
    if ($Process.ProcessId -eq $PID) { return $false }
    if ($Process.Name -match "^(wscript|cscript)\.exe$") { return $false }
    $cmd = $Process.CommandLine
    if ($cmd -match "screenvault_helper\.main") { return $true }
    if ($cmd -match "screenvault-helper") { return $true }
    if (($Process.Name -match "^node(\.exe)?$") -and ($cmd -match "next") -and
        ($cmd.IndexOf($repoRoot, [StringComparison]::OrdinalIgnoreCase) -ge 0)) { return $true }
    if (($cmd -match "@screenvault/web") -or ($cmd -match "Start-AbbasBuddy")) { return $true }
    return $false
}

$targets = @{}

# 1. Processes this launcher started (recorded PIDs, identity-checked).
foreach ($name in @("engine.pid", "screen.pid")) {
    $pidFile = Join-Path $runDir $name
    if (Test-Path -LiteralPath $pidFile) {
        $recorded = (Get-Content -LiteralPath $pidFile -ErrorAction SilentlyContinue | Select-Object -First 1)
        if ($recorded -match "^\d+$") {
            $proc = Get-CimInstance Win32_Process -Filter "ProcessId = $recorded" -ErrorAction SilentlyContinue
            if (Test-AbbasBuddyProcess $proc) { $targets[[int]$proc.ProcessId] = $proc }
        }
        Remove-Item -LiteralPath $pidFile -Force -ErrorAction SilentlyContinue
    }
}

# 2. Whoever is listening on the Abbas Buddy ports - if it is ours.
foreach ($port in 8765, 3000) {
    $listeners = Get-NetTCPConnection -State Listen -LocalPort $port -ErrorAction SilentlyContinue
    foreach ($listener in $listeners) {
        $proc = Get-CimInstance Win32_Process -Filter "ProcessId = $($listener.OwningProcess)" -ErrorAction SilentlyContinue
        if (Test-AbbasBuddyProcess $proc) { $targets[[int]$proc.ProcessId] = $proc }
    }
}

# 3. Any other provably-Abbas-Buddy process (old visible windows etc.).
Get-CimInstance Win32_Process -ErrorAction SilentlyContinue |
    Where-Object { Test-AbbasBuddyProcess $_ } |
    ForEach-Object { $targets[[int]$_.ProcessId] = $_ }

foreach ($proc in $targets.Values) {
    Stop-Process -Id $proc.ProcessId -Force -ErrorAction SilentlyContinue
}

if ($ShowMessage) {
    try {
        Add-Type -AssemblyName System.Windows.Forms
        $text = if ($targets.Count -gt 0) {
            "Abbas Buddy is stopped. Double-click the Abbas Buddy desktop shortcut to open it again."
        } else {
            "Abbas Buddy was not running."
        }
        [void][System.Windows.Forms.MessageBox]::Show($text, "Abbas Buddy", "OK", "Information")
    } catch { }
}
elseif ($targets.Count -gt 0) {
    Write-Host "Abbas Buddy stopped. Double-click the Abbas Buddy shortcut to open it again." -ForegroundColor Green
}
else {
    Write-Host "Abbas Buddy is not running - nothing to stop."
}
