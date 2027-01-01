param(
    # Skip opening Abbas Buddy at the end (for automation/checks).
    [switch]$NoStart
)

$ErrorActionPreference = "Stop"

# Abbas Buddy one-time Windows setup (laptop standalone, no terminal).
# Run once from PowerShell:  powershell -ExecutionPolicy Bypass -File .\scripts\Install-AbbasBuddy.ps1
# After that: double-click the Abbas Buddy desktop shortcut - the browser
# opens already connected, no code to type.
# (Renamed from ScreenVault; same private product, same repository:
# scrapyard333/screenvault-downloader.)

$sourceRoot = Split-Path -Parent $PSScriptRoot
# Permanent per-user install location. After setup the downloaded zip and
# the extracted folder (e.g. in Documents) can be deleted safely: Abbas
# Buddy lives here, settings in ~\.abbas-buddy, videos in Downloads.
$installRoot = Join-Path $env:LOCALAPPDATA "AbbasBuddy\app"
$repoRoot = $sourceRoot
$helperDir = Join-Path $repoRoot "apps\helper"

# Log every setup run so any failure can be diagnosed exactly.
$setupLogDir = Join-Path $HOME ".abbas-buddy\logs"
New-Item -ItemType Directory -Force -Path $setupLogDir | Out-Null
$script:SetupLog = Join-Path $setupLogDir "setup.log"
try { Start-Transcript -Path $script:SetupLog -Force | Out-Null } catch {}

function Stop-Friendly {
    param([string]$Message)
    Write-Host ""
    Write-Host $Message -ForegroundColor Yellow
    Write-Host "Nothing is broken. Close this PowerShell window, open a new one"
    Write-Host "in the Abbas Buddy folder, and run the installer again:"
    Write-Host "  powershell -ExecutionPolicy Bypass -File .\scripts\Install-AbbasBuddy.ps1"
    Write-Host "Details were saved to: $script:SetupLog"
    try { Stop-Transcript | Out-Null } catch {}
    exit 1
}

function Refresh-Path {
    # Installers update the registry PATH, but this already-open PowerShell
    # keeps the old one. Reload Machine + User PATH so newly installed
    # Python / FFmpeg / Node.js are found without restarting the shell.
    $machine = [Environment]::GetEnvironmentVariable("Path", "Machine")
    $user = [Environment]::GetEnvironmentVariable("Path", "User")
    $parts = @()
    foreach ($chunk in @($machine, $user, $env:Path)) {
        if ($chunk) { $parts += ($chunk -split ";") }
    }
    $seen = @{}
    $unique = @()
    foreach ($part in $parts) {
        $trimmed = $part.Trim()
        if ($trimmed -and -not $seen.ContainsKey($trimmed.ToLowerInvariant())) {
            $seen[$trimmed.ToLowerInvariant()] = $true
            $unique += $trimmed
        }
    }
    $env:Path = ($unique -join ";")
}

function Invoke-Probe {
    # Run a candidate tool quietly; return its stdout lines, or $null when
    # it does not really run (for example the Microsoft Store python stub,
    # which exists as a command but only prints "Python was not found...").
    param([string]$Exe, [string[]]$Arguments)
    $previous = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $output = & $Exe @Arguments 2>$null
        if ($LASTEXITCODE -ne 0) { return $null }
        return @($output)
    }
    catch {
        return $null
    }
    finally {
        $ErrorActionPreference = $previous
    }
}

function Test-PythonCandidate {
    param([string]$Exe, [string[]]$PrefixArgs)
    if (-not $Exe) { return $null }
    # Reject the Microsoft Store app-execution-alias stub outright.
    if ($Exe -match "WindowsApps") { return $null }
    if (($Exe -match "\\") -and -not (Test-Path -LiteralPath $Exe)) { return $null }
    $probe = Invoke-Probe -Exe $Exe -Arguments ($PrefixArgs + @("-c", "import sys; print(sys.executable); print('%d.%d' % sys.version_info[:2])"))
    if (-not $probe -or $probe.Count -lt 2) { return $null }
    $realExe = ([string]$probe[0]).Trim()
    $versionText = ([string]$probe[1]).Trim()
    if (-not $realExe -or $realExe -match "WindowsApps") { return $null }
    if ($versionText -notmatch "^(\d+)\.(\d+)$") { return $null }
    $major = [int]$Matches[1]
    $minor = [int]$Matches[2]
    if ($major -lt 3 -or ($major -eq 3 -and $minor -lt 11)) { return $null }
    if (-not (Test-Path -LiteralPath $realExe)) { return $null }
    return @{ Exe = $realExe; Version = $versionText }
}

function Find-Python {
    # Try the Python launcher first, then PATH commands, then the usual
    # install locations. Every candidate must actually run and report
    # Python 3.11+; a Store stub never passes.
    $candidates = @(
        @{ Exe = "py"; Args = @("-3.12") },
        @{ Exe = "py"; Args = @("-3") },
        @{ Exe = "python"; Args = @() },
        @{ Exe = "python3"; Args = @() }
    )
    foreach ($version in @("312", "313", "311")) {
        $candidates += @{ Exe = (Join-Path $env:LOCALAPPDATA "Programs\Python\Python$version\python.exe"); Args = @() }
        $candidates += @{ Exe = (Join-Path $env:ProgramFiles "Python$version\python.exe"); Args = @() }
    }
    foreach ($candidate in $candidates) {
        $found = Test-PythonCandidate -Exe $candidate.Exe -PrefixArgs $candidate.Args
        if ($found) { return $found }
    }
    return $null
}

function Install-WithWinget {
    param([string]$WingetId, [string]$Label, [switch]$Optional)
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        if ($Optional) { Write-Host "$Label skipped (winget unavailable); fallback will be used." -ForegroundColor Yellow; return }
        Stop-Friendly "$Label is missing and winget is not available on this laptop. Install $Label, then run this installer again."
    }
    Write-Host "Installing $Label..." -ForegroundColor Yellow
    $previous = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        winget install --id $WingetId --exact --accept-source-agreements --accept-package-agreements
    }
    finally {
        $ErrorActionPreference = $previous
    }
    Refresh-Path
}

function Ensure-Python {
    $python = Find-Python
    if ($python) {
        Write-Host "Python $($python.Version) found." -ForegroundColor Green
        return $python
    }
    Write-Host "Python was not really installed yet (Windows sometimes shows a"
    Write-Host "Microsoft Store shortcut instead of real Python). Installing it now..."
    Install-WithWinget -WingetId "Python.Python.3.12" -Label "Python"
    $python = Find-Python
    if (-not $python) {
        Stop-Friendly "Python was installed, but this PowerShell window cannot see it yet."
    }
    Write-Host "Python $($python.Version) ready." -ForegroundColor Green
    return $python
}

function Ensure-Tool {
    param(
        [string]$Command,
        [string[]]$VersionArgs,
        [string]$WingetId,
        [string]$Label,
        [string[]]$KnownPaths = @(),
        [switch]$Optional
    )
    $check = {
        $cmd = Get-Command $Command -ErrorAction SilentlyContinue
        if ($cmd -and $cmd.Source -notmatch "WindowsApps") {
            if (Invoke-Probe -Exe $cmd.Source -Arguments $VersionArgs) { return $cmd.Source }
        }
        foreach ($path in $KnownPaths) {
            if ($path -and (Test-Path -LiteralPath $path)) {
                if (Invoke-Probe -Exe $path -Arguments $VersionArgs) { return $path }
            }
        }
        return $null
    }
    $found = & $check
    if ($found) {
        Write-Host "$Label found." -ForegroundColor Green
        return $found
    }
    Install-WithWinget -WingetId $WingetId -Label $Label -Optional:$Optional
    $found = & $check
    if (-not $found) {
        if ($Optional) { Write-Host "$Label could not be installed; fallback will be used." -ForegroundColor Yellow; return $null }
        Stop-Friendly "$Label was installed, but this PowerShell window cannot see it yet."
    }
    Write-Host "$Label ready." -ForegroundColor Green
    return $found
}


function Stop-RunningAbbasBuddy {
    # Safe to rerun the installer: stop any running Abbas Buddy first so
    # files are never locked mid-install (that caused npm ENOTEMPTY when
    # the installer was run again while Abbas Buddy/npm were active).
    # Only provably-Abbas-Buddy processes are stopped; other apps using
    # ports 3000/8765 are reported, never killed.
    $runDir = Join-Path $HOME ".abbas-buddy\run"
    $targets = @{}
    $isOurs = {
        param($Process)
        if (-not $Process -or -not $Process.CommandLine) { return $false }
        if ($Process.ProcessId -eq $PID) { return $false }
        if ($Process.Name -match "^(wscript|cscript)\.exe$") { return $false }
        $cmd = $Process.CommandLine
        if ($cmd -match "screenvault_helper\.main") { return $true }
        if ($cmd -match "screenvault-helper") { return $true }
        if (($Process.Name -match "^node(\.exe)?$") -and ($cmd -match "next") -and
            (($cmd.IndexOf($sourceRoot, [StringComparison]::OrdinalIgnoreCase) -ge 0) -or
             ($cmd.IndexOf($installRoot, [StringComparison]::OrdinalIgnoreCase) -ge 0) -or
             ($cmd -match "AbbasBuddy") -or ($cmd -match "abbas-buddy"))) { return $true }
        if (($cmd -match "@screenvault/web") -or ($cmd -match "Start-AbbasBuddy")) { return $true }
        return $false
    }
    foreach ($name in @("engine.pid", "screen.pid")) {
        $pidFile = Join-Path $runDir $name
        if (Test-Path -LiteralPath $pidFile) {
            $recorded = (Get-Content -LiteralPath $pidFile -ErrorAction SilentlyContinue | Select-Object -First 1)
            if ($recorded -match "^\d+$") {
                $proc = Get-CimInstance Win32_Process -Filter "ProcessId = $recorded" -ErrorAction SilentlyContinue
                if (& $isOurs $proc) { $targets[[int]$proc.ProcessId] = $proc }
            }
            Remove-Item -LiteralPath $pidFile -Force -ErrorAction SilentlyContinue
        }
    }
    foreach ($port in 8765, 3000) {
        $listeners = Get-NetTCPConnection -State Listen -LocalPort $port -ErrorAction SilentlyContinue
        foreach ($listener in $listeners) {
            $proc = Get-CimInstance Win32_Process -Filter "ProcessId = $($listener.OwningProcess)" -ErrorAction SilentlyContinue
            if (& $isOurs $proc) {
                $targets[[int]$proc.ProcessId] = $proc
            }
            elseif ($proc) {
                Write-Host "Port $port is used by another app ($($proc.Name)). Close it, then run this installer again." -ForegroundColor Yellow
                Stop-Friendly "Abbas Buddy needs port $port, but another app is using it."
            }
        }
    }
    Get-CimInstance Win32_Process -ErrorAction SilentlyContinue |
        Where-Object { & $isOurs $_ } |
        ForEach-Object { $targets[[int]$_.ProcessId] = $_ }
    if ($targets.Count -gt 0) {
        Write-Host "Stopping the running Abbas Buddy first (safe update)..." -ForegroundColor Yellow
        foreach ($proc in $targets.Values) {
            Stop-Process -Id $proc.ProcessId -Force -ErrorAction SilentlyContinue
        }
        Start-Sleep -Seconds 2
    }
}

Write-Host ""
Write-Host "Abbas Buddy setup (one time only)" -ForegroundColor Cyan
Write-Host "This prepares your private downloader on this laptop."
Write-Host "When it finishes, Abbas Buddy opens by itself, already connected."
Write-Host "After setup, just double-click the Abbas Buddy desktop shortcut."
Write-Host "No terminal, no code, nothing else to open."
Stop-RunningAbbasBuddy
if ($sourceRoot -ine $installRoot) {
    Write-Host "Installing Abbas Buddy to its permanent home:" -ForegroundColor Cyan
    Write-Host "  $installRoot"
    New-Item -ItemType Directory -Force -Path $installRoot | Out-Null
    # Copy the app only. Existing node_modules/.venv in the install home
    # are kept for fast updates; user data is never touched.
    & robocopy $sourceRoot $installRoot /E /XD node_modules .venv .next .git options __pycache__ /XF *.zip *.pyc /NFL /NDL /NJH /NJS /NP | Out-Null
    if ($LASTEXITCODE -ge 8) { Stop-Friendly "Copying Abbas Buddy to its permanent home did not finish." }
    $global:LASTEXITCODE = 0
    # Upgrade safety: stale bytecode / Next build cache from the old
    # version must never survive into the new one.
    Get-ChildItem -LiteralPath $installRoot -Directory -Recurse -Force -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -eq "__pycache__" } |
        ForEach-Object { Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction SilentlyContinue }
    $staleNext = Join-Path $installRoot "apps\web\.next"
    if (Test-Path -LiteralPath $staleNext) { Remove-Item -LiteralPath $staleNext -Recurse -Force -ErrorAction SilentlyContinue }
    $repoRoot = $installRoot
    $helperDir = Join-Path $repoRoot "apps\helper"
    Write-Host "After setup you may delete the downloaded zip and extracted folder." -ForegroundColor Green
}
Write-Host ""

$python = Ensure-Python
$ffmpegExe = Ensure-Tool -Command "ffmpeg" -VersionArgs @("-version") -WingetId "Gyan.FFmpeg" -Label "FFmpeg"
# ffprobe is mandatory: every download is probed for TV-safe audio before
# it may complete. It ships beside ffmpeg; verify it really runs.
$ffprobeExe = Join-Path (Split-Path -Parent $ffmpegExe) "ffprobe.exe"
if (-not (Test-Path -LiteralPath $ffprobeExe) -or -not (Invoke-Probe -Exe $ffprobeExe -Arguments @("-version"))) {
    $ffprobeExe = Ensure-Tool -Command "ffprobe" -VersionArgs @("-version") -WingetId "Gyan.FFmpeg" -Label "FFprobe"
}
Write-Host "FFmpeg + FFprobe verified (TV-safe audio check ready)." -ForegroundColor Green
$nodeExe = Ensure-Tool -Command "node" -VersionArgs @("--version") -WingetId "OpenJS.NodeJS.LTS" -Label "Node.js" `
    -KnownPaths @((Join-Path $env:ProgramFiles "nodejs\node.exe"))
# Deno is YouTube's preferred JavaScript runtime for the download engine.
# Best-effort: Node.js (installed below) is the fallback, so a Deno hiccup
# must never stop setup.
try {
    $denoExe = Ensure-Tool -Command "deno" -VersionArgs @("--version") -WingetId "DenoLand.Deno" -Label "Deno" `
        -KnownPaths @((Join-Path $HOME ".deno\bin\deno.exe")) -Optional
    if ($denoExe) { & $denoExe --version | Select-Object -First 1 | ForEach-Object { Write-Host "Deno verified: $_" -ForegroundColor Green } }
}
catch {
    Write-Host "Deno could not be installed; Abbas Buddy will use Node.js instead." -ForegroundColor Yellow
}
$npmCmd = Ensure-Tool -Command "npm" -VersionArgs @("--version") -WingetId "OpenJS.NodeJS.LTS" -Label "npm" `
    -KnownPaths @((Join-Path $env:ProgramFiles "nodejs\npm.cmd"))
# npm needs node beside it / on PATH for its child processes.
$nodeDir = Split-Path -Parent $nodeExe
if ($env:Path -notlike "*$nodeDir*") { $env:Path = "$nodeDir;$env:Path" }

Write-Host "Preparing the private helper..." -ForegroundColor Cyan
$venvDir = Join-Path $helperDir ".venv"
$venvPython = Join-Path $venvDir "Scripts\python.exe"
$venvOk = $false
if (Test-Path -LiteralPath $venvPython) {
    $venvOk = [bool](Test-PythonCandidate -Exe $venvPython -PrefixArgs @())
}
if (-not $venvOk) {
    if (Test-Path -LiteralPath $venvDir) {
        # A half-created environment from an earlier failed install.
        # Only ever delete the .venv inside this project's helper folder.
        $resolvedHelper = (Resolve-Path -LiteralPath $helperDir).Path
        $resolvedVenv = (Resolve-Path -LiteralPath $venvDir).Path
        if ($resolvedVenv -eq (Join-Path $resolvedHelper ".venv")) {
            Write-Host "Removing the incomplete earlier setup and starting it cleanly..."
            Remove-Item -LiteralPath $venvDir -Recurse -Force
        }
    }
    & $python.Exe -m venv "$venvDir"
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $venvPython)) {
        Stop-Friendly "Abbas Buddy could not prepare its private Python space (.venv)."
    }
}
& $venvPython -m pip install --upgrade pip
if ($LASTEXITCODE -ne 0) { Stop-Friendly "Installing Abbas Buddy's Python packages did not finish (pip upgrade)." }
Push-Location $helperDir
try {
    & $venvPython -m pip install -e .
    if ($LASTEXITCODE -ne 0) { Stop-Friendly "Installing Abbas Buddy's Python packages did not finish." }
}
finally {
    Pop-Location
}
# Always bring the download engine to the latest release: YouTube changes
# often, and an old engine is the usual cause of refused downloads.
Write-Host "Updating the download engine to the latest version..." -ForegroundColor Cyan
& $venvPython -m pip install -U "yt-dlp[default,curl-cffi]" bgutil-ytdlp-pot-provider
if ($LASTEXITCODE -ne 0) {
    Write-Host "Engine update did not finish; the bundled engine will be used." -ForegroundColor Yellow
}

# PO-token provider (invisible): some YouTube formats need a proof-of-origin
# token or they return 403. Prepare its script once, best-effort only.
try {
    $potRoot = Join-Path $HOME ".abbas-buddy\bgutil-ytdlp-pot-provider"
    $potServer = Join-Path $potRoot "server"
    $potBuilt = Join-Path $potServer "build\generate_once.js"
    $potMain = Join-Path $potServer "build\main.js"
    if (-not (Test-Path -LiteralPath $potBuilt)) {
        Write-Host "Preparing the YouTube access helper (one time)..." -ForegroundColor Cyan
        $potZip = Join-Path $env:TEMP "bgutil-ytdlp-pot-provider-2.0.2.zip"
        Invoke-WebRequest -Uri "https://codeload.github.com/Brainicism/bgutil-ytdlp-pot-provider/zip/refs/tags/2.0.2" -OutFile $potZip -UseBasicParsing
        $potExtract = Join-Path $env:TEMP "abbas-buddy-pot"
        if (Test-Path -LiteralPath $potExtract) { Remove-Item -LiteralPath $potExtract -Recurse -Force }
        Expand-Archive -LiteralPath $potZip -DestinationPath $potExtract -Force
        $potSource = Get-ChildItem -LiteralPath $potExtract -Directory | Select-Object -First 1
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $potRoot) | Out-Null
        if (Test-Path -LiteralPath $potRoot) { Remove-Item -LiteralPath $potRoot -Recurse -Force }
        Move-Item -LiteralPath $potSource.FullName -Destination $potRoot
    }
    if (-not (Test-Path -LiteralPath $potBuilt) -and -not (Test-Path -LiteralPath $potMain)) {
        Push-Location $potServer
        try {
            & $npmCmd ci --ignore-scripts
            if ($LASTEXITCODE -ne 0) {
                Write-Host "Retrying YouTube access helper with npm install..." -ForegroundColor Yellow
                & $npmCmd install --ignore-scripts
            }
            if ($LASTEXITCODE -eq 0) { & $npmCmd exec -- tsc }
            if (-not (Test-Path -LiteralPath $potBuilt) -and -not (Test-Path -LiteralPath $potMain)) {
                & $npmCmd install --ignore-scripts
                & $npmCmd exec -- tsc
            }
        }
        finally {
            Pop-Location
        }
    }
    if ((Test-Path -LiteralPath $potBuilt) -or (Test-Path -LiteralPath $potMain)) {
        Write-Host "YouTube access helper ready." -ForegroundColor Green
    }
    else {
        Write-Host "YouTube access helper skipped; downloads will use other methods." -ForegroundColor Yellow
    }
}
catch {
    Write-Host "YouTube access helper skipped; downloads will use other methods." -ForegroundColor Yellow
}

Write-Host "Preparing the Abbas Buddy screen..." -ForegroundColor Cyan
Push-Location $repoRoot
try {
    # Rerun-safe: skip npm ci when packages already match package-lock.json
    # (reinstalling over a live node_modules caused npm ENOTEMPTY). Only a
    # changed lock file triggers a fresh install, with one clean retry.
    $lockFile = Join-Path $repoRoot "package-lock.json"
    $lockHash = (Get-FileHash -LiteralPath $lockFile -Algorithm SHA256).Hash
    $markerFile = Join-Path $repoRoot "node_modules\.abbas-buddy-lock-hash"
    $nextBin = Join-Path $repoRoot "node_modules\next\dist\bin\next"
    $packagesCurrent = (Test-Path -LiteralPath $nextBin) -and
        (Test-Path -LiteralPath $markerFile) -and
        ((Get-Content -LiteralPath $markerFile -Raw -ErrorAction SilentlyContinue).Trim() -eq $lockHash)
    if ($packagesCurrent) {
        Write-Host "Screen packages are already up to date - skipping reinstall."
    }
    else {
        & $npmCmd ci
        if ($LASTEXITCODE -ne 0) {
            Write-Host "Package install hit a conflict; cleaning node_modules and retrying once..." -ForegroundColor Yellow
            $nodeModules = Join-Path $repoRoot "node_modules"
            if (Test-Path -LiteralPath $nodeModules) {
                $resolvedRoot = (Resolve-Path -LiteralPath $repoRoot).Path
                $resolvedModules = (Resolve-Path -LiteralPath $nodeModules).Path
                if ($resolvedModules -eq (Join-Path $resolvedRoot "node_modules")) {
                    Remove-Item -LiteralPath $nodeModules -Recurse -Force -ErrorAction SilentlyContinue
                }
            }
            & $npmCmd ci
            if ($LASTEXITCODE -ne 0) { Stop-Friendly "Installing Abbas Buddy's screen packages did not finish (npm ci). Close other terminals, then run this installer once more." }
        }
        Set-Content -LiteralPath $markerFile -Value $lockHash -Encoding ASCII
    }
    & $npmCmd run build:web
    if ($LASTEXITCODE -ne 0) { Stop-Friendly "Building the Abbas Buddy screen did not finish." }
}
finally {
    Pop-Location
}


# Final engine self-check: prove the pieces actually run, not just exist.
Write-Host "Checking the download engine..." -ForegroundColor Cyan
& $venvPython -c "import yt_dlp, curl_cffi; print('Download engine ready: yt-dlp ' + yt_dlp.version.__version__)"
if ($LASTEXITCODE -ne 0) { Write-Host "Engine check warning: yt-dlp import failed; Update download engine in Settings." -ForegroundColor Yellow }
else { Write-Host "Engine ready." -ForegroundColor Green }
# Prove the TV-safe audio pipeline on this laptop before finishing:
# make a deliberately TV-hostile file (Opus audio) and run the real
# normalise+probe code over it. Setup fails loudly if this fails.
Write-Host "Checking TV-safe sound conversion..." -ForegroundColor Cyan
& $venvPython -c "import tempfile, subprocess, pathlib; from screenvault_helper.downloads import ensure_tv_compatible, probe_streams, tv_compatible, _find_tool; d=pathlib.Path(tempfile.mkdtemp()); f=d/'check.mp4'; subprocess.run([_find_tool('ffmpeg'),'-y','-v','error','-f','lavfi','-i','testsrc=duration=1:size=320x240:rate=10','-f','lavfi','-i','sine=frequency=440:duration=1','-shortest','-c:v','libx264','-c:a','libopus',str(f)],check=True); out=ensure_tv_compatible(f); assert tv_compatible(probe_streams(out)), 'TV check failed'; print('TV-safe sound check passed: H.264 + AAC-LC verified.')"
if ($LASTEXITCODE -ne 0) { Stop-Friendly "The TV-safe sound check did not pass on this laptop. Please take a screenshot of this window." }

$downloadDir = Join-Path $HOME "Downloads\Abbas Buddy"
New-Item -ItemType Directory -Force -Path $downloadDir | Out-Null

try {
    $desktop = [Environment]::GetFolderPath("Desktop")
    $shell = New-Object -ComObject WScript.Shell
    $iconPath = Join-Path $repoRoot "scripts\AbbasBuddy.ico"
    $vbsPath = Join-Path $repoRoot "scripts\AbbasBuddy.vbs"
    $wscript = Join-Path $env:SystemRoot "System32\wscript.exe"

    # Exactly ONE desktop shortcut: "Abbas Buddy" with its own icon.
    # It runs the hidden launcher - no terminal window ever appears.
    foreach ($oldName in @("ScreenVault.lnk", "Stop Abbas Buddy.lnk", "Abbas Buddy Helper.lnk")) {
        $oldPath = Join-Path $desktop $oldName
        if (Test-Path -LiteralPath $oldPath) { Remove-Item -LiteralPath $oldPath -Force }
    }
    $shortcutPath = Join-Path $desktop "Abbas Buddy.lnk"
    $shortcut = $shell.CreateShortcut($shortcutPath)
    $shortcut.TargetPath = $wscript
    $shortcut.Arguments = "`"$vbsPath`""
    $shortcut.WorkingDirectory = $repoRoot
    $shortcut.IconLocation = "$iconPath,0"
    $shortcut.WindowStyle = 7
    $shortcut.Description = "Open Abbas Buddy - paste a link and download"
    $shortcut.Save()
    Write-Host "Desktop shortcut created: Abbas Buddy (with icon, no terminal)" -ForegroundColor Green

    # Stop lives in the Start Menu, also hidden - desktop stays one icon.
    $programs = [Environment]::GetFolderPath("Programs")
    $menuDir = Join-Path $programs "Abbas Buddy"
    New-Item -ItemType Directory -Force -Path $menuDir | Out-Null
    $stopShortcut = $shell.CreateShortcut((Join-Path $menuDir "Stop Abbas Buddy.lnk"))
    $stopShortcut.TargetPath = $wscript
    $stopShortcut.Arguments = "`"$(Join-Path $repoRoot 'scripts\Stop-AbbasBuddy.vbs')`""
    $stopShortcut.WorkingDirectory = $repoRoot
    $stopShortcut.IconLocation = "$iconPath,0"
    $stopShortcut.WindowStyle = 7
    $stopShortcut.Description = "Stop Abbas Buddy"
    $stopShortcut.Save()
    $openShortcut = $shell.CreateShortcut((Join-Path $menuDir "Abbas Buddy.lnk"))
    $openShortcut.TargetPath = $wscript
    $openShortcut.Arguments = "`"$vbsPath`""
    $openShortcut.WorkingDirectory = $repoRoot
    $openShortcut.IconLocation = "$iconPath,0"
    $openShortcut.WindowStyle = 7
    $openShortcut.Description = "Open Abbas Buddy - paste a link and download"
    $openShortcut.Save()
    $uninstallShortcut = $shell.CreateShortcut((Join-Path $menuDir "Uninstall Abbas Buddy.lnk"))
    $uninstallShortcut.TargetPath = Join-Path $env:SystemRoot "System32\WindowsPowerShell\v1.0\powershell.exe"
    $uninstallShortcut.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $repoRoot 'scripts\Uninstall-AbbasBuddy.ps1')`""
    $uninstallShortcut.WorkingDirectory = $repoRoot
    $uninstallShortcut.IconLocation = "$iconPath,0"
    $uninstallShortcut.Description = "Uninstall Abbas Buddy (keeps downloads and settings by default)"
    $uninstallShortcut.Save()
}
catch {
    Write-Host "Setup finished, but the desktop shortcut could not be created." -ForegroundColor Yellow
    Write-Host "You can still start Abbas Buddy by double-clicking scripts\AbbasBuddy.vbs" -ForegroundColor Yellow
}

Write-Host ""
Write-Host "Downloads will go to: $downloadDir"
Write-Host ""
Write-Host "That is all. From now on:"
Write-Host "  Double-click the Abbas Buddy icon on your desktop."
Write-Host "  No terminal opens. Your browser opens Abbas Buddy directly,"
Write-Host "  already connected: 1. Paste a link  2. Choose quality  3. Download"
Write-Host ""
Write-Host "To stop Abbas Buddy: Start Menu > Abbas Buddy > Stop Abbas Buddy."
Write-Host "You may now delete the downloaded zip and extracted folder safely."
Write-Host "Abbas Buddy lives in $installRoot; your videos stay in Downloads."
Write-Host "Mobile will be its own separate Abbas Buddy app later; this laptop"
Write-Host "version needs no phone, no QR code and no Wi-Fi connection to a phone."
Write-Host ""
Write-Host "Notes for upgraders: settings/history move automatically from"
Write-Host "~\.screenvault to ~\.abbas-buddy. Old files in Downloads\ScreenVault are"
Write-Host "left untouched; new downloads go to Downloads\Abbas Buddy."
Write-Host ""

if ($NoStart) {
    Write-Host "Done. Double-click the Abbas Buddy desktop shortcut when you are ready." -ForegroundColor Green
}
else {
    Write-Host "Done. Abbas Buddy is opening - paste a link and download." -ForegroundColor Green
    Start-Process -FilePath (Join-Path $env:SystemRoot "System32\wscript.exe") -ArgumentList "`"$(Join-Path $repoRoot 'scripts\AbbasBuddy.vbs')`"" -WorkingDirectory $repoRoot
}
try { Stop-Transcript | Out-Null } catch {}
