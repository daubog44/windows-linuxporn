# CachyWin v46 - System32 & Windows footprint audit (READ-ONLY: never deletes or changes anything)
# Produces C:\ProgramData\CachyWin\system32-audit.json and system32-audit.md (copy the .md to docs/SYSTEM32_AUDIT.md).
# Inventory: largest files/folders, duplicate contents, DriverStore packages, known leftovers (Search/Edge/Defender/
# Store/OneDrive/WMP/IE/Xbox), hidden native UIs, WinSxS/cache/log sizes, optional features, capabilities, AppX.
# Usage: CachyWin-System32Audit.ps1 [-OutputDir C:\ProgramData\CachyWin] [-Quick]
param([string]$OutputDir = 'C:\ProgramData\CachyWin', [switch]$Quick)
$ErrorActionPreference = 'Continue'
$start = Get-Date
$win = $env:WINDIR
$sys = Join-Path $win 'System32'
New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

function Get-SizeMB([string]$path) {
  if (-not (Test-Path -LiteralPath $path)) { return $null }
  if ((Get-Item -LiteralPath $path -ErrorAction SilentlyContinue).PSIsContainer -eq $false) { return [math]::Round((Get-Item -LiteralPath $path).Length / 1MB, 1) }
  $sum = (Get-ChildItem -LiteralPath $path -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
  if ($null -eq $sum) { return 0 }
  [math]::Round($sum / 1MB, 1)
}
function Get-SubDirs([string]$path, [int]$top) {
  if (-not (Test-Path -LiteralPath $path)) { return @() }
  @(Get-ChildItem -LiteralPath $path -Directory -Force -ErrorAction SilentlyContinue | ForEach-Object {
    [pscustomobject]@{ name = $_.Name; mb = (Get-SizeMB $_.FullName) }
  } | Sort-Object mb -Descending | Select-Object -First $top)
}

$os = Get-CimInstance Win32_OperatingSystem
$cs = Get-CimInstance Win32_ComputerSystem
$res = [ordered]@{
  version = '46.0'; at = $start.ToString('o'); quick = [bool]$Quick
  system = [ordered]@{ computer = $cs.Name; model = "$($cs.Manufacturer) $($cs.Model)"; os = $os.Caption; build = $os.BuildNumber; ramMB = [math]::Round($os.TotalVisibleMemorySize / 1024) }
  sizesMB = [ordered]@{}
  largestFiles = @(); largestFolders = @(); duplicateContents = @(); driverStore = @()
  candidates = @(); hiddenUi = @(); optionalFeatures = [ordered]@{ enabled = @(); removed = @(); other = @() }
  capabilities = @(); provisionedAppx = @(); systemApps = @(); notes = @()
}

# --- 1) Footprint by folder -------------------------------------------------
foreach ($p in @(
  @('System32', (Join-Path $win 'System32')), @('SysWOW64', (Join-Path $win 'SysWOW64')),
  @('WinSxS', (Join-Path $win 'WinSxS')), @('WinSxS_Backup', (Join-Path $win 'WinSxS\Backup')), @('WinSxS_Temp', (Join-Path $win 'WinSxS\Temp')),
  @('DriverStore', (Join-Path $win 'System32\DriverStore')), @('DriverStore_FileRepository', (Join-Path $win 'System32\DriverStore\FileRepository')),
  @('Installer', (Join-Path $win 'Installer')), @('SoftwareDistribution', (Join-Path $win 'SoftwareDistribution')),
  @('SoftwareDistribution_Download', (Join-Path $win 'SoftwareDistribution\Download')), @('Logs', (Join-Path $win 'Logs')),
  @('Temp', (Join-Path $win 'Temp')), @('Prefetch', (Join-Path $win 'Prefetch')), @('SystemApps', (Join-Path $win 'SystemApps')),
  @('WindowsApps', (Join-Path $win 'Program Files\WindowsApps')), @('PackageCache', (Join-Path $env:ProgramData 'Package Cache')),
  @('ProgramFiles_x86_Edge', (Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge')),
  @('ProgramFiles_x86_EdgeWebView', (Join-Path ${env:ProgramFiles(x86)} 'Microsoft\EdgeWebView')),
  @('WindowsDefender', (Join-Path $env:ProgramFiles 'Windows Defender'))
)) {
  if ($Quick -and $p[0] -in @('WinSxS', 'WindowsApps', 'PackageCache', 'DriverStore_FileRepository')) { continue }
  $mb = Get-SizeMB $p[1]
  if ($null -ne $mb) { $res.sizesMB[$p[0]] = $mb }
}
foreach ($f in @('C:\hiberfil.sys', 'C:\pagefile.sys', 'C:\swapfile.sys')) {
  if (Test-Path -LiteralPath $f) { $res.sizesMB[(Split-Path $f -Leaf)] = [math]::Round((Get-Item -LiteralPath $f -Force).Length / 1MB, 1) }
}
$res.sizesMB['C_free'] = [math]::Round((Get-PSDrive C).Free / 1MB, 1)

# --- 2) Largest files (System32 root + tree without DriverStore/WinSxS) ------
$rootFiles = @(Get-ChildItem -LiteralPath $sys -File -Force -ErrorAction SilentlyContinue)
$res.largestFiles = @($rootFiles | Sort-Object Length -Descending | Select-Object -First 35 | ForEach-Object {
  [pscustomobject]@{ name = $_.Name; mb = [math]::Round($_.Length / 1MB, 1) }
})
if (-not $Quick) {
  $res.largestFolders = @(Get-SubDirs $sys 15)
  $drvRoot = Join-Path $sys 'DriverStore\FileRepository'
  $res.driverStore = @(Get-SubDirs $drvRoot 15)
  $res.systemApps = @(Get-SubDirs (Join-Path $win 'SystemApps') 20)
}
# duplicate contents among System32 root files >= 3 MB (same SHA-256)
try {
  $big = @($rootFiles | Where-Object { $_.Length -ge 3MB } | Sort-Object Length -Descending | Select-Object -First 80)
  $hashes = @{}
  foreach ($f in $big) {
    $h = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256 -ErrorAction SilentlyContinue).Hash
    if (-not $h) { continue }
    if (-not $hashes.ContainsKey($h)) { $hashes[$h] = @() }
    $hashes[$h] += $f.Name
  }
  $res.duplicateContents = @($hashes.GetEnumerator() | Where-Object { @($_.Value).Count -gt 1 } | ForEach-Object {
    [pscustomobject]@{ mb = [math]::Round((Get-Item -LiteralPath (Join-Path $sys (@($_.Value)[0]))).Length / 1MB, 1); files = @($_.Value) }
  })
} catch { $res.notes += "duplicate hash ERR: $($_.Exception.Message)" }

# --- 3) Known leftovers / candidates (factual presence + size) ---------------
$cand = @(
  @('Search: SearchIndexer.exe', "$sys\SearchIndexer.exe"), @('Search: SearchProtocolHost.exe', "$sys\SearchProtocolHost.exe"),
  @('Search: SearchFilterHost.exe', "$sys\SearchFilterHost.exe"), @('Search: SearchUI.exe', "$sys\SearchUI.exe"),
  @('Search: SearchHost.exe (CBS app)', "$win\SystemApps\MicrosoftWindows.Client.CBS_cw5n1h2txyewy\SearchHost.exe"),
  @('Search: SearchHost.exe.disabled', "$win\SystemApps\MicrosoftWindows.Client.CBS_cw5n1h2txyewy\SearchHost.exe.disabled"),
  @('Security: SecurityHealthService.exe', "$sys\SecurityHealthService.exe"), @('Security: SecurityHealthSystray.exe', "$sys\SecurityHealthSystray.exe"),
  @('Security: smartscreen.exe', "$sys\smartscreen.exe"), @('Security: Windows Defender folder', (Join-Path $env:ProgramFiles 'Windows Defender')),
  @('Edge: Microsoft\Edge folder', (Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge')), @('Edge: EdgeCore folder', (Join-Path ${env:ProgramFiles(x86)} 'Microsoft\EdgeCore')),
  @('Edge: EdgeUpdate folder', (Join-Path ${env:ProgramFiles(x86)} 'Microsoft\EdgeUpdate')), @('Edge: Microsoft-Edge-Webview (System32)', "$sys\Microsoft-Edge-Webview"),
  @('Edge: msedgewebview2.exe', "$sys\msedgewebview2.exe"), @('OneDrive: OneDriveSetup.exe', "$sys\OneDriveSetup.exe"),
  @('OneDrive: SysWOW64 OneDriveSetup.exe', "$win\SysWOW64\OneDriveSetup.exe"),
  @('Legacy: Windows Media Player folder', (Join-Path $env:ProgramFiles 'Windows Media Player')), @('Legacy: wmplayer.exe', "$sys\wmplayer.exe"),
  @('Legacy: Internet Explorer (x64)', (Join-Path $env:ProgramFiles 'Internet Explorer')), @('Legacy: Internet Explorer (x86)', (Join-Path ${env:ProgramFiles(x86)} 'Internet Explorer')),
  @('Legacy: WordPad (write.exe)', "$sys\write.exe"), @('Legacy: Paint (mspaint.exe)', "$sys\mspaint.exe"),
  @('Legacy: Windows Fax and Scan', "$sys\wfs.exe"), @('Legacy: XPS Viewer', (Join-Path $env:ProgramFiles 'Windows XPS Viewer')),
  @('Store: WindowsApps folder', (Join-Path $env:ProgramFiles 'WindowsApps')), @('Store: WinStore.Appx', "$sys\WinStore.Appx"),
  @('Recovery: WinRE (System32\Recovery)', "$sys\Recovery"), @('Fonts folder', "$win\Fonts"),
  @('Speech: Speech_OneCore folder', "$win\Speech_OneCore"), @('Speech: Speech folder', "$win\Speech"),
  @('IME: InputMethod folder', "$sys\InputMethod"), @('Globalization: en-GB/en-US etc. (Windows\Globalization)', "$win\Globalization")
)
$res.candidates = @($cand | ForEach-Object {
  $e = Test-Path -LiteralPath $_[1]
  [pscustomobject]@{ name = $_[0]; path = $_[1]; exists = [bool]$e; mb = $(if ($e) { Get-SizeMB $_[1] } else { $null }) }
})

# --- 4) Hidden native UIs (v46 SystemSlim) ----------------------------------
$res.hiddenUi = @('resmon.exe', 'perfmon.exe', 'perfmon.msc', 'taskschd.msc', 'wf.msc', 'firewall.cpl', 'cleanmgr.exe' | ForEach-Object {
  [pscustomobject]@{ name = $_; original = (Test-Path -LiteralPath "$sys\$_"); disabled = (Test-Path -LiteralPath "$sys\$_.disabled") }
})

# --- 5) Optional features / capabilities / AppX (DISM module, needs admin) --
try {
  foreach ($f in @(Get-WindowsOptionalFeature -Online -ErrorAction Stop)) {
    if ($f.State -eq 'Enabled') { $res.optionalFeatures.enabled += $f.FeatureName }
    elseif ($f.State -eq 'DisabledWithPayloadRemoved') { $res.optionalFeatures.removed += $f.FeatureName }
    else { $res.optionalFeatures.other += "$($f.FeatureName)=$($f.State)" }
  }
} catch { $res.notes += "optional features ERR: $($_.Exception.Message)" }
try {
  $res.capabilities = @(Get-WindowsCapability -Online -ErrorAction Stop | Where-Object { $_.State -eq 'Installed' } | ForEach-Object { $_.Name } | Sort-Object)
} catch { $res.notes += "capabilities ERR: $($_.Exception.Message)" }
try {
  $res.provisionedAppx = @(Get-AppxProvisionedPackage -Online -ErrorAction Stop | ForEach-Object { $_.DisplayName } | Sort-Object)
} catch { $res.notes += "provisioned AppX ERR: $($_.Exception.Message)" }

$end = Get-Date
$res['durationSec'] = [int][math]::Round(($end - $start).TotalSeconds)

# --- JSON -------------------------------------------------------------------
$jsonPath = Join-Path $OutputDir 'system32-audit.json'
$res | ConvertTo-Json -Depth 6 | Set-Content -Path $jsonPath -Encoding UTF8 -Force

# --- Markdown ---------------------------------------------------------------
$md = New-Object System.Collections.Generic.List[string]
$md.Add('# CachyWin - System32 & Windows footprint audit (v46)')
$md.Add('')
$md.Add("Generato: $($res.at) - $($res.system.computer) - $($res.system.model) - $($res.system.os) build $($res.system.build) - RAM $($res.system.ramMB) MB")
$md.Add('')
$md.Add('## Dimensioni (MB)')
$md.Add('')
$md.Add('| Voce | MB |')
$md.Add('| --- | ---: |')
foreach ($k in $res.sizesMB.Keys) { $md.Add("| ``$k`` | $($res.sizesMB[$k]) |") }
$md.Add('')
$md.Add('## File piu'' grandi in System32 (radice)')
$md.Add('')
$md.Add('| File | MB |')
$md.Add('| --- | ---: |')
foreach ($x in $res.largestFiles) { $md.Add("| ``$($x.name)`` | $($x.mb) |") }
if (@($res.largestFolders).Count) {
  $md.Add(''); $md.Add('## Cartelle piu'' grandi in System32'); $md.Add(''); $md.Add('| Cartella | MB |'); $md.Add('| --- | ---: |')
  foreach ($x in $res.largestFolders) { $md.Add("| ``$($x.name)`` | $($x.mb) |") }
}
if (@($res.driverStore).Count) {
  $md.Add(''); $md.Add('## DriverStore\FileRepository - pacchetti piu'' grandi'); $md.Add(''); $md.Add('| Pacchetto | MB |'); $md.Add('| --- | ---: |')
  foreach ($x in $res.driverStore) { $md.Add("| ``$($x.name)`` | $($x.mb) |") }
}
if (@($res.systemApps).Count) {
  $md.Add(''); $md.Add('## Windows\SystemApps piu'' pesanti'); $md.Add(''); $md.Add('| App | MB |'); $md.Add('| --- | ---: |')
  foreach ($x in $res.systemApps) { $md.Add("| ``$($x.name)`` | $($x.mb) |") }
}
$md.Add(''); $md.Add('## Contenuti duplicati in System32 (file radice >= 3 MB, SHA-256, primi 80)'); $md.Add('')
if (@($res.duplicateContents).Count) { foreach ($d in $res.duplicateContents) { $md.Add("- $($d.mb) MB: ``" + (@($d.files) -join '``, ``') + '``') } } else { $md.Add('Nessun duplicato trovato.') }
$md.Add(''); $md.Add('## Candidati / residui noti'); $md.Add(''); $md.Add('| Voce | Presente | MB | Percorso |'); $md.Add('| --- | --- | ---: | --- |')
foreach ($c in $res.candidates) { $mb = if ($null -eq $c.mb) { '' } else { $c.mb }; $md.Add("| $($c.name) | $(if ($c.exists) { 'si' } else { 'no' }) | $mb | ``$($c.path)`` |") }
$md.Add(''); $md.Add('## UI native (SystemSlim): originale / .disabled'); $md.Add(''); $md.Add('| File | Originale | .disabled |'); $md.Add('| --- | --- | --- |')
foreach ($u in $res.hiddenUi) { $md.Add("| ``$($u.name)`` | $(if ($u.original) { 'SI' } else { 'no' }) | $(if ($u.disabled) { 'si' } else { 'no' }) |") }
$md.Add(''); $md.Add('## Feature opzionali attive'); $md.Add('')
if (@($res.optionalFeatures.enabled).Count) { foreach ($x in $res.optionalFeatures.enabled) { $md.Add("- ``$x``") } } else { $md.Add('Nessuna.') }
$md.Add(''); $md.Add('## Feature opzionali rimosse con payload (DisabledWithPayloadRemoved)'); $md.Add('')
if (@($res.optionalFeatures.removed).Count) { foreach ($x in $res.optionalFeatures.removed) { $md.Add("- ``$x``") } } else { $md.Add('Nessuna.') }
$md.Add(''); $md.Add('## Capability installate (' + @($res.capabilities).Count + ')'); $md.Add('')
foreach ($x in $res.capabilities) { $md.Add("- ``$x``") }
$md.Add(''); $md.Add('## AppX provisionate (' + @($res.provisionedAppx).Count + ')'); $md.Add('')
foreach ($x in $res.provisionedAppx) { $md.Add("- ``$x``") }
if (@($res.notes).Count) { $md.Add(''); $md.Add('## Note'); foreach ($n in $res.notes) { $md.Add("- $n") } }
$mdPath = Join-Path $OutputDir 'system32-audit.md'
$md | Set-Content -Path $mdPath -Encoding UTF8 -Force
[pscustomobject]@{ json = $jsonPath; md = $mdPath; durationSec = $res.durationSec; totalSystem32MB = $res.sizesMB['System32']; notes = @($res.notes).Count }
