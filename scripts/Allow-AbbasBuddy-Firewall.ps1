param([switch]$Remove)

$ErrorActionPreference = "Stop"

# Optional: allow Abbas Buddy through Windows Firewall on PRIVATE networks
# only, so a phone on the same home Wi-Fi can reach the laptop (Mobile Mode).
# This script is never run automatically. Run it yourself, as administrator:
#   powershell -ExecutionPolicy Bypass -File .\scripts\Allow-AbbasBuddy-Firewall.ps1
# Remove the rules again with:
#   powershell -ExecutionPolicy Bypass -File .\scripts\Allow-AbbasBuddy-Firewall.ps1 -Remove

$rules = @(
    @{ Name = "Abbas Buddy Web (3000)";    Port = 3000; Description = "Abbas Buddy screen for phone on same private Wi-Fi" },
    @{ Name = "Abbas Buddy Helper (8765)"; Port = 8765; Description = "Abbas Buddy helper for phone on same private Wi-Fi" }
)

function Test-IsAdmin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not (Test-IsAdmin)) {
    Write-Host "This optional script changes Windows Firewall, so it needs administrator rights." -ForegroundColor Yellow
    Write-Host "Nothing has been changed yet."
    $answer = Read-Host "Type Y and press Enter to reopen it as administrator (Windows will ask you to confirm), or just press Enter to cancel"
    if ($answer -match '^[Yy]$') {
        $argList = "-ExecutionPolicy Bypass -File `"$PSCommandPath`""
        if ($Remove) { $argList += " -Remove" }
        Start-Process powershell -Verb RunAs -ArgumentList $argList
        Write-Host "A new administrator window was opened. Follow the instructions there."
    }
    else {
        Write-Host "Cancelled. No firewall rules were changed."
        Write-Host "Tip: first try Mobile Mode without this script - Windows often asks"
        Write-Host "by itself; if it does, tick Private networks only and click Allow."
    }
    exit 1
}

# Idempotent: always remove any existing rules with our exact names first,
# so re-running never creates duplicates.
foreach ($rule in $rules) {
    $existing = Get-NetFirewallRule -DisplayName $rule.Name -ErrorAction SilentlyContinue
    if ($existing) {
        $existing | Remove-NetFirewallRule
        Write-Host "Removed existing rule: $($rule.Name)" -ForegroundColor Yellow
    }
}

if ($Remove) {
    Write-Host ""
    Write-Host "Abbas Buddy firewall rules removed (if they existed)." -ForegroundColor Green
    Write-Host "Abbas Buddy still works on this laptop at http://localhost:3000;"
    Write-Host "the phone may no longer be able to connect until rules are added again."
    exit 0
}

foreach ($rule in $rules) {
    New-NetFirewallRule `
        -DisplayName $rule.Name `
        -Description $rule.Description `
        -Direction Inbound `
        -Action Allow `
        -Protocol TCP `
        -LocalPort $rule.Port `
        -Profile Private | Out-Null
    Write-Host "Added Private-network inbound rule: $($rule.Name)" -ForegroundColor Green
}

Write-Host ""
Write-Host "Done. These rules apply to PRIVATE networks only (your home Wi-Fi)."
Write-Host "They do not open Abbas Buddy to the internet. Never forward ports"
Write-Host "3000/8765 on your router, and do not allow Abbas Buddy on Public networks."
Write-Host ""
Write-Host "Check the rules any time with:"
Write-Host "  Get-NetFirewallRule -DisplayName 'Abbas Buddy*'"
Write-Host "Remove them any time with:"
Write-Host "  powershell -ExecutionPolicy Bypass -File .\scripts\Allow-AbbasBuddy-Firewall.ps1 -Remove"
Write-Host "or in Windows Security > Firewall > Advanced settings > Inbound Rules,"
Write-Host "delete the two 'Abbas Buddy ...' rules."
Write-Host ""
Write-Host "Now start Abbas Buddy and open the phone address it prints"
Write-Host "(for example http://192.168.1.20:3000) on a phone on the same Wi-Fi."
