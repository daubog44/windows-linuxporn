# CachyWin v47 - driver pack: report and offline install (docs/DRIVERS.md)
#  default    report only: devices without a driver, network adapters, packages found in -Source and which present device they match
#  -Install   adds and installs (pnputil /add-driver /install) the packages that match a present device; -All: every valid package
#  -DryRun    with -Install: says what it would do, changes nothing
# A package is skipped when its catalog signature is not valid or its INF has no section for this architecture. Nothing is ever
# removed, and there is no /force: Windows keeps the better ranked driver. Rollback: Device Manager, Roll Back Driver, or
# pnputil /delete-driver oemNN.inf /uninstall.
# State: C:\ProgramData\CachyWin\drivers-last.json. Exit: 0 ok, 1 at least one package failed, 2 -Install without admin rights.
param([string]$Source = 'C:\Drivers_Extra', [switch]$Install, [switch]$All, [switch]$DryRun,
      [string]$Out = 'C:\ProgramData\CachyWin\drivers-last.json')
$ErrorActionPreference = 'Continue'
$res = [ordered]@{
  version = '47.0'; at = (Get-Date).ToString('o'); mode = $(if (-not $Install) { 'report' } elseif ($DryRun) { 'dryrun' } else { 'install' })
  source = $Source; arch = $env:PROCESSOR_ARCHITECTURE.ToLowerInvariant(); packages = @(); installed = 0; failed = 0
  rebootNeeded = $false; network = @(); networkMissing = @(); problemDevices = @(); problemDevicesBefore = 0; notes = @()
}
$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if ($Install -and -not $DryRun -and -not $admin) { Write-Output 'Servono i diritti di amministratore per -Install.'; exit 2 }

function Get-Devices { @(Get-CimInstance Win32_PnPEntity -ErrorAction SilentlyContinue | Where-Object { $_.Present -ne $false }) }
# 28 = no driver, 1 = not configured, 31/39 = driver not loaded; 22 (disabled by the user) and 45 (absent) are not problems
function Get-Problems($devices) {
  @($devices | Where-Object { $_.ConfigManagerErrorCode -notin 0, 22, 45 } | ForEach-Object {
    [ordered]@{ name = [string]$_.Name; code = [int]$_.ConfigManagerErrorCode; hardwareId = [string](@($_.HardwareID)[0]) } })
}
# network controllers without a working driver: PCI class 02 (Ethernet, Wi-Fi), read from the compatible IDs
function Get-NetMissing($devices) {
  @($devices | Where-Object { $_.ConfigManagerErrorCode -notin 0, 22, 45 -and @(@($_.HardwareID) + @($_.CompatibleID) -match '^PCI\\.*CC_02').Count } | ForEach-Object { "$($_.Name) [$(@($_.HardwareID)[0])]" })
}
$dev = Get-Devices
$res.problemDevices = @(Get-Problems $dev)
$res.problemDevicesBefore = $res.problemDevices.Count
$ids = @{}   # hardware/compatible id -> device name
foreach ($d in $dev) { foreach ($h in @($d.HardwareID) + @($d.CompatibleID)) { if ($h) { $ids[$h.ToUpperInvariant()] = [string]$d.Name } } }

if (Test-Path -LiteralPath $Source) {
  foreach ($inf in @(Get-ChildItem -LiteralPath $Source -Recurse -File -Filter *.inf -ErrorAction SilentlyContinue | Sort-Object FullName)) {
    $p = [ordered]@{ inf = $inf.FullName.Substring((Get-Item -LiteralPath $Source).FullName.TrimEnd('\').Length + 1); class = ''; driverVer = ''
                     signature = 'no catalog'; archOk = $false; devices = @(); result = 'not installed' }
    try {
      $t = [IO.File]::ReadAllText($inf.FullName)
      $p.class = [regex]::Match($t, '(?im)^\s*Class\s*=\s*"?([^\s";]+)').Groups[1].Value
      $p.driverVer = [regex]::Match($t, '(?im)^\s*DriverVer\s*=\s*([^\r\n;]+)').Groups[1].Value.Trim()
      $p.archOk = [regex]::IsMatch($t, "(?i)\bNT$($res.arch)\b")
      $catName = [regex]::Match($t, '(?im)^\s*CatalogFile[^=\r\n]*=\s*"?([^\s";]+)').Groups[1].Value
      $cat = if ($catName) { Join-Path $inf.DirectoryName $catName } else { '' }
      if ($cat -and (Test-Path -LiteralPath $cat)) { $p.signature = [string](Get-AuthenticodeSignature -LiteralPath $cat).Status }
      $found = @{}
      foreach ($m in [regex]::Matches($t, '(?i)\b(?:PCI|USB|ACPI|HDAUDIO|SCSI|BTH|SDIO|HID)\\[A-Z0-9_&.\-]+')) {
        $n = $ids[$m.Value.ToUpperInvariant()]; if ($n) { $found[$n] = $true }
      }
      $p.devices = @($found.Keys | Sort-Object)
      if ($p.signature -ne 'Valid') { $p.result = 'skipped: signature' }
      elseif (-not $p.archOk) { $p.result = 'skipped: architecture' }
      elseif ($Install -and -not $All -and $p.devices.Count -eq 0) { $p.result = 'skipped: no matching device' }
      elseif ($Install -and $DryRun) { $p.result = 'would install' }
      elseif ($Install) {
        $o = (& pnputil.exe /add-driver $inf.FullName /install 2>&1 | Out-String).Trim(); $rc = $LASTEXITCODE
        # 259: package added, no device needed it (or a better driver is in use); 3010/1641: reboot required
        if ($rc -in 0, 259, 3010, 1641) { $p.result = "ok rc=$rc"; $res.installed++; if ($rc -in 3010, 1641) { $res.rebootNeeded = $true } }
        else { $p.result = "failed rc=$rc"; $res.failed++; $res.notes += "$($p.inf): $($o -replace '\s+', ' ')" }
      }
    } catch { $p.result = "error: $($_.Exception.Message)"; $res.failed++ }
    $res.packages += $p
  }
} else { $res.notes += "source not found: $Source" }

if ($res.installed -gt 0) { $dev = Get-Devices; $res.problemDevices = @(Get-Problems $dev) }
$res.networkMissing = @(Get-NetMissing $dev)
$res.network = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | ForEach-Object {
  [ordered]@{ name = [string]$_.InterfaceDescription; status = [string]$_.Status; driver = [string]$_.DriverVersionString; date = [string]$_.DriverDate; provider = [string]$_.DriverProvider; hardwareId = [string]$_.PnPDeviceID } })
try {
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Out) -ErrorAction Stop | Out-Null
  $res | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $Out -Encoding UTF8 -Force -ErrorAction Stop
} catch { Write-Output "Report non scritto: $($_.Exception.Message)" }
"Driver: $($res.packages.Count) pacchetti in $Source, $($res.installed) installati, $($res.failed) errori; dispositivi con problemi: $($res.problemDevices.Count) (prima $($res.problemDevicesBefore)); schede di rete: $($res.network.Count)"
foreach ($x in $res.packages) { "  [$($x.result)] $($x.inf) $($x.driverVer)$(if ($x.devices.Count) { ' -> ' + ($x.devices -join ', ') })" }
foreach ($x in $res.problemDevices) { "  [senza driver o in errore, codice $($x.code)] $($x.name) $($x.hardwareId)" }
exit $(if ($res.failed) { 1 } else { 0 })
