# CachyWin v45 - sicurezza: firewall di Windows (motore MpsSvc/BFE) via INetFwPolicy2, stato AV/Secure Boot/VBS.
#   (niente) / -Status      stato in JSON; scrive anche C:\ProgramData\CachyWin\security-last.json (per Orbit)
#   -Profile <d|p|pub|all> -Set on|off   accende/spegne il firewall per profilo (serve amministratore)
#   -AllowApp <percorso.exe> [-Name n]    regola in ingresso che permette un programma (serve amministratore)
#   -RemoveRule <nome>                    toglie una regola per nome (serve amministratore)
# Niente firewall di terze parti residente: si usa il motore di Windows con una GUI moderna in Orbit.
param(
  [switch]$Status,
  [ValidateSet('domain', 'private', 'public', 'all')][string]$Profile,
  [ValidateSet('on', 'off')][string]$Set,
  [string]$AllowApp,
  [string]$Name,
  [string]$RemoveRule,
  [switch]$Json
)
$ErrorActionPreference = 'Stop'
$state = 'C:\ProgramData\CachyWin\security-last.json'

# costanti INetFwPolicy2
$P = @{ domain = 1; private = 2; public = 4; all = 0x7FFFFFFF }
$NET_FW_ACTION_ALLOW = 1
$NET_FW_RULE_DIR_IN = 1

function Assert-Admin {
  if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'serve un amministratore (Riavvia come amministratore)'
  }
}
function Get-Fw { New-Object -ComObject HNetCfg.FwPolicy2 }

function Get-SecureBoot {
  try { if (Confirm-SecureBootUEFI) { 'on' } else { 'off' } } catch { 'n/d' }   # BIOS/non-UEFI: non applicabile
}
function Get-Vbs {
  try { [int](Get-CimInstance -Namespace root\Microsoft\Windows\DeviceGuard -Class Win32_DeviceGuard -EA Stop).VirtualizationBasedSecurityStatus } catch { -1 }
}
function Get-Antivirus {
  # Security Center: elenco degli antivirus registrati (Defender e' assente in CachyWin)
  try {
    @(Get-CimInstance -Namespace root\SecurityCenter2 -Class AntiVirusProduct -EA Stop | ForEach-Object {
        $on = ($_.productState -band 0x1000) -ne 0   # bit "abilitato"
        [ordered]@{ name = $_.displayName; enabled = [bool]$on }
      })
  } catch { @() }
}

function Get-Status {
  $fw = Get-Fw
  $profiles = foreach ($k in 'domain', 'private', 'public') {
    [ordered]@{
      name           = $k
      firewall       = [bool]$fw.FirewallEnabled($P[$k])
      defaultInbound = if ($fw.DefaultInboundAction($P[$k]) -eq $NET_FW_ACTION_ALLOW) { 'allow' } else { 'block' }
      defaultOutbound = if ($fw.DefaultOutboundAction($P[$k]) -eq $NET_FW_ACTION_ALLOW) { 'allow' } else { 'block' }
    }
  }
  # regole "permetti programma" in ingresso, attive (le piu' utili da mostrare)
  $allow = @()
  foreach ($r in $fw.Rules) {
    if ($r.Enabled -and $r.Direction -eq $NET_FW_RULE_DIR_IN -and $r.Action -eq $NET_FW_ACTION_ALLOW -and $r.ApplicationName) {
      $allow += [ordered]@{ name = $r.Name; app = $r.ApplicationName }
    }
  }
  $svc = { param($n) try { (Get-Service $n -EA Stop).Status.ToString() } catch { 'MISSING' } }
  [ordered]@{
    at          = (Get-Date).ToString('s')
    profiles    = @($profiles)
    engine      = [ordered]@{ MpsSvc = (& $svc 'MpsSvc'); BFE = (& $svc 'BFE') }
    secureBoot  = Get-SecureBoot
    vbs         = Get-Vbs
    antivirus   = @(Get-Antivirus)
    allowAppsCount = $allow.Count
    allowApps   = @($allow | Select-Object -First 50)
  }
}

try {
  if ($AllowApp) {
    Assert-Admin
    if (-not (Test-Path -LiteralPath $AllowApp)) { throw "il programma non esiste: $AllowApp" }
    $full = (Resolve-Path -LiteralPath $AllowApp).Path
    $rn = if ($Name) { $Name } else { "CachyWin - $([IO.Path]::GetFileNameWithoutExtension($full))" }
    $fw = Get-Fw
    $rule = New-Object -ComObject HNetCfg.FWRule
    $rule.Name = $rn; $rule.ApplicationName = $full; $rule.Action = $NET_FW_ACTION_ALLOW
    $rule.Direction = $NET_FW_RULE_DIR_IN; $rule.Enabled = $true; $rule.Profiles = $P['all']; $rule.Grouping = 'CachyWin'
    $fw.Rules.Add($rule)
    "Permesso in ingresso: $rn ($full)"; exit 0
  }
  if ($RemoveRule) {
    Assert-Admin
    (Get-Fw).Rules.Remove($RemoveRule)
    "Regola rimossa: $RemoveRule"; exit 0
  }
  if ($Set) {
    Assert-Admin
    if (-not $Profile) { $Profile = 'all' }
    $on = $Set -eq 'on'
    $fw = Get-Fw
    $targets = if ($Profile -eq 'all') { 'domain', 'private', 'public' } else { , $Profile }
    foreach ($t in $targets) { $fw.FirewallEnabled($P[$t]) = $on }
    "Firewall $(if ($on) { 'acceso' } else { 'spento' }) per: $($targets -join ', ')"; exit 0
  }

  # stato (predefinito)
  $s = Get-Status
  try { $null = New-Item -ItemType Directory -Force (Split-Path $state); $s | ConvertTo-Json -Depth 5 | Set-Content $state -Encoding UTF8 } catch { }
  if ($Json) { $s | ConvertTo-Json -Depth 5; exit 0 }
  foreach ($p in $s.profiles) { "  $($p.name): firewall $(if ($p.firewall) { 'acceso' } else { 'SPENTO' }), ingresso $($p.defaultInbound), uscita $($p.defaultOutbound)" }
  "  Motore: MpsSvc $($s.engine.MpsSvc), BFE $($s.engine.BFE); Secure Boot $($s.secureBoot); VBS $($s.vbs)"
  $av = if ($s.antivirus.Count) { ($s.antivirus | ForEach-Object { "$($_.name)$(if ($_.enabled) { '' } else { ' (spento)' })" }) -join ', ' } else { 'nessun antivirus registrato' }
  "  Antivirus: $av; regole permetti-programma: $($s.allowAppsCount)"
  exit 0
} catch { "ERRORE: $($_.Exception.Message)"; exit 1 }
