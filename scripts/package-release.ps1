param(
    # Optional explicit version, e.g. -Version 1.2.0 -> abbas-buddy-v1.2.0.zip
    # Defaults to the version in package.json.
    [string]$Version
)

$ErrorActionPreference = "Stop"

# Package a clean Abbas Buddy release zip: abbas-buddy-v<version>.zip
# Excludes dependencies, build output, virtual environments, old zips,
# downloaded media, secrets (.env, tokens) and local state
# (~/.abbas-buddy / ~/.screenvault style folders, state/pairing JSON, logs).

$repoRoot = Split-Path -Parent $PSScriptRoot
if (-not $Version) {
    $Version = (Get-Content (Join-Path $repoRoot "package.json") -Raw | ConvertFrom-Json).version
}
$version = $Version -replace '^v', ''
if ($version -notmatch '^[0-9]+\.[0-9]+\.[0-9]+([-.+][0-9A-Za-z.-]+)?$') {
    throw "Version '$Version' does not look like a version (expected e.g. 1.2.0)."
}
$stage = Join-Path $env:TEMP "abbas-buddy-release-$version"
$zip = Join-Path $repoRoot "abbas-buddy-v$version.zip"

if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Force -Path $stage | Out-Null

$excludeDirs = @(
    "node_modules", ".next", ".venv", ".git", "__pycache__", ".pytest_cache",
    "downloads", "Downloads", ".abbas-buddy", ".screenvault", "Abbas Buddy", "ScreenVault", "android-ui-preview"
)
$excludeExtensions = @(
    ".zip", ".mp4", ".mkv", ".webm", ".mp3", ".m4a", ".part", ".tsbuildinfo",
    ".log", ".db", ".sqlite", ".sqlite3", ".pem", ".key"
)

$count = 0
Get-ChildItem $repoRoot -Recurse -File | Where-Object {
    $relative = $_.FullName.Substring($repoRoot.Length + 1)
    -not ($excludeDirs | Where-Object { $relative -match "(^|\\)$([regex]::Escape($_))(\\|$)" }) -and
    $_.Name -notmatch '^\.env($|\.(?!example$))' -and
    $_.Name -notmatch '(?i)(token|secret|credential)' -and
    $_.Name -notmatch '(?i)^(state|pairing|settings|history|queue|downloads).*\.json$' -and
    $_.Extension -notin $excludeExtensions
} | ForEach-Object {
    $relative = $_.FullName.Substring($repoRoot.Length + 1)
    $target = Join-Path $stage $relative
    New-Item -ItemType Directory -Force -Path (Split-Path $target) | Out-Null
    Copy-Item $_.FullName $target
    $count++
}

if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path (Join-Path $stage "*") -DestinationPath $zip
Write-Host "Created $zip with $count files"
