<#
.SYNOPSIS
Checks (and optionally configures) Windows 11 Private-network firewall rules
for PC Remote Controller without exposing ports to Public networks.

.EXAMPLE
.\utils\setup_firewall.ps1
.\utils\setup_firewall.ps1 -Apply   # Run in Administrator PowerShell to add rules
#>
param(
    [int]$WsPort = 8765,
    [int]$DiscoveryPort = 47821,
    [switch]$Apply
)

$ErrorActionPreference = "Stop"

Write-Host "=== PC Remote Controller - Network & Firewall Check ===" -ForegroundColor Cyan
$profiles = Get-NetConnectionProfile -ErrorAction SilentlyContinue
foreach ($p in $profiles) {
    Write-Host ("Adapter: {0} | Category: {1}" -f $p.InterfaceAlias, $p.NetworkCategory)
    if ($p.NetworkCategory -eq "Public") {
        Write-Warning "Adapter '$($p.InterfaceAlias)' is Public. Set your home router Ethernet to Private in Windows Settings."
    }
}

$wsRuleName = "PC Remote Controller WS (Private)"
$udpRuleName = "PC Remote Controller Discovery (Private)"

$wsRule = Get-NetFirewallRule -DisplayName $wsRuleName -ErrorAction SilentlyContinue
$udpRule = Get-NetFirewallRule -DisplayName $udpRuleName -ErrorAction SilentlyContinue

Write-Host ("TCP {0} Private Rule : {1}" -f $WsPort, ($(if ($wsRule) { "Present" } else { "Missing" })))
Write-Host ("UDP {0} Private Rule : {1}" -f $DiscoveryPort, ($(if ($udpRule) { "Present" } else { "Missing" })))

if ($Apply) {
    $isAdmin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $isAdmin) {
        throw "Run PowerShell as Administrator when using -Apply."
    }
    if (-not $wsRule) {
        New-NetFirewallRule -DisplayName $wsRuleName -Direction Inbound -Protocol TCP -LocalPort $WsPort -Profile Private -Action Allow | Out-Null
        Write-Host "Created Private TCP $WsPort rule." -ForegroundColor Green
    }
    if (-not $udpRule) {
        New-NetFirewallRule -DisplayName $udpRuleName -Direction Inbound -Protocol UDP -LocalPort $DiscoveryPort -Profile Private -Action Allow | Out-Null
        Write-Host "Created Private UDP $DiscoveryPort rule." -ForegroundColor Green
    }
}
