# CachyWin v45 - scheda video e Vulkan (docs/GPU_VULKAN.md). Vulkan serve a Upscayl e a diversi giochi e programmi.
#   (niente)          stato: schede, driver, loader, dispositivi Vulkan; scrive C:\ProgramData\CachyWin\gpu-last.json
#   -Setup            mette il loader se manca e decide il ripiego software (primo avvio, manutenzione, dopo un driver nuovo)
#   -Fallback auto|on|off   ripiego software (Mesa lavapipe): auto = solo se nessuna scheda ha Vulkan
#   -Preference on|off      Windows assegna ai programmi grafici la scheda piu' potente (solo per l'utente che lo esegue)
#   -TestUpscale      ingrandisce davvero un'immagine piccola con il motore di Upscayl
#   -FindDriver [-InstallDriver]   cerca (e installa) il driver video in Windows Update (prima fa un backup dei driver)
#   -OpenDriver       pagina ufficiale dei driver del produttore (OEM HP se il PC e' HP, altrimenti AMD/NVIDIA/Intel)
#   -BackupDrivers    esporta i driver di terze parti (pnputil /export-driver) in C:\ProgramData\CachyWin\driver-backup\<data>
#   -RollbackDriver   rimuove il piu' recente driver video di terze parti (pnputil /delete-driver /uninstall): torna al precedente
# I driver recenti registrano Vulkan nella chiave della scheda (VulkanDriverName), non in Khronos\Vulkan\Drivers: per questo qui
# si chiede a Vulkan quali dispositivi vede, invece di guardare solo il registro. L'ultima riga e' il riassunto.
param([switch]$Setup, [ValidateSet('auto', 'on', 'off')][string]$Fallback, [ValidateSet('on', 'off')][string]$Preference, [switch]$TestUpscale, [switch]$FindDriver, [switch]$InstallDriver, [switch]$OpenDriver, [switch]$BackupDrivers, [switch]$RollbackDriver, [switch]$Json)
$ErrorActionPreference = 'Stop'
$state = 'C:\ProgramData\CachyWin\gpu-last.json'
$drvBackup = 'C:\ProgramData\CachyWin\driver-backup'
$icds = 'HKLM:\SOFTWARE\Khronos\Vulkan\Drivers'
$lvp = "$env:ProgramFiles\Vulkan\lavapipe\lvp_icd.x86_64.json"
$loader = "$env:WINDIR\System32\vulkan-1.dll"
$ourLoader = "$env:ProgramFiles\Vulkan\runtime\vulkan-1.dll"
$old = try { Get-Content $state -Raw -Encoding UTF8 -EA Stop | ConvertFrom-Json } catch { $null }

function Assert-Admin { if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'serve un amministratore (Riavvia come amministratore)' } }

# Chiede al loader i dispositivi, in un processo a parte: un driver difettoso non deve fermare chi chiama
$probe = @'
$ProgressPreference = 'SilentlyContinue'
Add-Type -TypeDefinition @"
using System; using System.Runtime.InteropServices; using System.Text;
public static class Vk {
  [DllImport("vulkan-1.dll")] static extern int vkCreateInstance(IntPtr info, IntPtr alloc, out IntPtr instance);
  [DllImport("vulkan-1.dll")] static extern int vkEnumeratePhysicalDevices(IntPtr i, ref uint n, [Out] IntPtr[] d);
  [DllImport("vulkan-1.dll")] static extern void vkGetPhysicalDeviceProperties(IntPtr d, byte[] p);
  public static string List() {
    IntPtr ci = Marshal.AllocHGlobal(64), inst; for (int i = 0; i < 64; i++) Marshal.WriteByte(ci, i, 0); Marshal.WriteInt32(ci, 1);
    int r = vkCreateInstance(ci, IntPtr.Zero, out inst); if (r != 0) return "ERR " + r;
    uint n = 0; r = vkEnumeratePhysicalDevices(inst, ref n, null); if (r != 0) return "ERR " + r;
    var d = new IntPtr[n]; if (n > 0) vkEnumeratePhysicalDevices(inst, ref n, d);
    var s = new StringBuilder("OK\n");
    foreach (var x in d) { var p = new byte[4096]; vkGetPhysicalDeviceProperties(x, p); uint a = BitConverter.ToUInt32(p, 0);
      int e = Array.IndexOf(p, (byte)0, 20); s.Append(BitConverter.ToInt32(p, 16) + "|" + (a >> 22 & 127) + "." + (a >> 12 & 1023) + "|" + Encoding.UTF8.GetString(p, 20, Math.Max(0, Math.Min(256, e - 20))) + "\n"); }
    return s.ToString();
  }
}
"@
[Vk]::List()
'@
function Get-Devices {
  if (-not (Test-Path $loader)) { return [pscustomobject]@{ ok = $false; error = 'vulkan-1.dll assente'; list = @() } }
  $si = New-Object Diagnostics.ProcessStartInfo "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe", "-NoProfile -NonInteractive -EncodedCommand $([Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($probe)))"
  $si.UseShellExecute = $false; $si.RedirectStandardOutput = $true; $si.CreateNoWindow = $true
  $p = [Diagnostics.Process]::Start($si); $read = $p.StandardOutput.ReadToEndAsync()
  if (-not $p.WaitForExit(40000)) { $p.Kill(); return [pscustomobject]@{ ok = $false; error = 'il driver Vulkan non risponde'; list = @() } }
  $l = @($read.Result -split "`r?`n" | Where-Object { $_ })
  $types = 'altro', 'integrata', 'dedicata', 'virtuale', 'software'
  $list = @($l | Where-Object { $_ -match '^\d\|' } | ForEach-Object { $f = $_ -split '\|', 3; [pscustomobject]@{ name = $f[2]; type = $types[[int]$f[0]]; api = $f[1] } })
  $why = if ($l -and $l[0] -eq 'OK') { '' } elseif ($l -match '^ERR -9') { 'nessun driver Vulkan' } elseif ($l) { "Vulkan: $($l[0])" } else { "il driver Vulkan si chiude (codice $($p.ExitCode))" }
  [pscustomobject]@{ ok = -not $why; error = $why; list = $list }
}
function Get-Cards {
  foreach ($v in Get-CimInstance Win32_VideoController) {
    if ("$($v.PNPDeviceID)" -notmatch '^PCI\\') { continue }   # schermi virtuali e desktop remoto
    $id = if ($v.PNPDeviceID -match 'VEN_([0-9A-F]{4})&DEV_([0-9A-F]{4})') { "$($Matches[1]):$($Matches[2])" } else { '' }
    $vendor = switch ($id.Split(':')[0]) { '1002' { 'AMD' } '1022' { 'AMD' } '10DE' { 'NVIDIA' } '8086' { 'Intel' } default { 'altro' } }
    [pscustomobject]@{ name = $v.Name; vendor = $vendor; pci = $id; driver = "$($v.DriverVersion)"; date = $(if ($v.DriverDate) { $v.DriverDate.ToString('yyyy-MM-dd') } else { '' }); basic = [bool]($v.Name -match 'Basic Display|di base') }
  }
}
function Test-Fallback { [bool]((Test-Path $icds) -and ((Get-Item $icds).Property -contains $lvp)) }
function Set-Fallback([bool]$on) {
  if ($on -eq (Test-Fallback)) { return }
  Assert-Admin
  if ($on) {
    if (-not (Test-Path $lvp)) { throw 'manca il ripiego software (Mesa lavapipe)' }
    if (-not (Test-Path $icds)) { $null = New-Item $icds -Force }
    $null = New-ItemProperty $icds -Name $lvp -Value 0 -PropertyType DWord -Force
  } else { Remove-ItemProperty $icds -Name $lvp }
}
# Preferenza "Prestazioni elevate" di Impostazioni, Schermo, Grafica: conta solo con due schede. Nome = percorso del programma.
$gpuPref = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
$heavy = 'WezTerm\wezterm-gui.exe', 'Oculante\oculante.exe', 'Smooth\smooth.exe', 'RustyFiles\current\rustyfiles.exe', 'Upscayl\Upscayl.exe',
  'Upscayl\resources\bin\upscayl-bin.exe', 'LosslessCut\LosslessCut.exe', 'PDFgear\PDFgear.exe', 'Filee\Filee.exe', 'Obsidian\Obsidian.exe', 'RustDesk\rustdesk.exe', 'CachyWin\orbit.exe'
function Get-Heavy {
  $l = @($heavy | ForEach-Object { "$env:ProgramFiles\$_" }) + "$env:LOCALAPPDATA\Programs\Zed\zed.exe"
  foreach ($r in $env:ProgramFiles, $env:LOCALAPPDATA) { $l += "$r\imput\Helium\Application\chrome.exe" }
  $l | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique
  $p = Get-AppxPackage -Name '*Starpine.Screenbox' -EA SilentlyContinue
  if ($p) { "$($p.PackageFamilyName)!App" }
}
function Get-Preference { $k = Get-Item $gpuPref -EA SilentlyContinue; $a = @(Get-Heavy); [ordered]@{ set = @($a | Where-Object { $k -and "$($k.GetValue($_))" -match 'GpuPreference=2;' }).Count; total = $a.Count } }
function Set-Preference([string]$v) {
  if (-not (Test-Path $gpuPref)) { $null = New-Item $gpuPref -Force }
  $k = Get-Item $gpuPref
  foreach ($a in Get-Heavy) {
    $now = "$($k.GetValue($a))"
    # una scelta gia' fatta dall'utente resta; "off" toglie solo il nostro valore
    if ($v -eq 'on' -and $now -notmatch 'GpuPreference=') { $null = New-ItemProperty $gpuPref -Name $a -Value "${now}GpuPreference=2;" -PropertyType String -Force }
    elseif ($v -eq 'off' -and $now -eq 'GpuPreference=2;') { Remove-ItemProperty -LiteralPath $gpuPref -Name $a }
  }
}
function Get-Verdict($s) {
  $real = @($s.vulkan | Where-Object type -ne 'software')
  if ($real) { $c = @($real | Where-Object type -eq 'dedicata') + $real | Select-Object -First 1; "Vulkan $($c.api) su $($c.name)" }
  elseif ($s.vulkan) { "Vulkan software ($($s.vulkan[0].name)): funziona ma e' lento" }
  else { "Vulkan non disponibile: $($s.error)" }
}
function Find-Drivers {
  $w = (New-Object -ComObject Microsoft.Update.Session).CreateUpdateSearcher()
  $w.ServerSelection = 2   # Windows Update, anche se le policy tolgono i driver dagli aggiornamenti mensili
  @($w.Search("IsInstalled=0 and Type='Driver'").Updates | Where-Object { $_.DriverClass -eq 'Display' })
}
# Backup di tutti i driver di terze parti (per il rollback e per un ripristino manuale con pnputil /add-driver)
function Backup-Drivers {
  Assert-Admin
  $dir = Join-Path $drvBackup (Get-Date -Format 'yyyyMMdd-HHmmss')
  $null = New-Item -ItemType Directory -Force $dir
  $null = & pnputil.exe /export-driver * $dir 2>&1
  [pscustomobject]@{ dir = $dir; count = @(Get-ChildItem $dir -Directory -EA SilentlyContinue).Count }
}
# Pacchetti driver video di terze parti (oemNN.inf), dal piu' recente; identificazione per classe indipendente dalla lingua
function Get-DisplayOemDrivers {
  @(Get-CimInstance Win32_PnPSignedDriver -Filter "DeviceClass='DISPLAY'" -EA SilentlyContinue |
    Where-Object { $_.InfName -match '^oem\d+\.inf$' } |
    Sort-Object { "$($_.DriverDate)" } -Descending |
    Select-Object InfName, DriverDate, DriverVersion, DeviceName -Unique)
}

try {
  if ($BackupDrivers) {
    $b = Backup-Drivers
    "Driver di terze parti salvati in $($b.dir) ($($b.count) pacchetti). Si rimettono con pnputil /add-driver <inf> /install."; exit 0
  }
  if ($RollbackDriver) {
    Assert-Admin
    $d = Get-DisplayOemDrivers
    if (-not $d) { 'Nessun driver video di terze parti installato: Windows usa gia'' il suo (niente da ripristinare)'; exit 0 }
    $top = $d[0]
    Backup-Drivers | Out-Null
    $o = (& pnputil.exe /delete-driver $top.InfName /uninstall /force 2>&1 | Out-String)
    if ($LASTEXITCODE -ne 0) { throw "pnputil non ha rimosso $($top.InfName): $($o.Trim())" }
    & $PSCommandPath -Setup | Out-Null
    "Rimosso $($top.InfName) ($($top.DeviceName)). Windows torna al driver precedente o a quello di base; riavviare se la grafica resta instabile."; exit 0
  }
  if ($OpenDriver) {
    $c = @(Get-Cards | Where-Object vendor -ne 'altro')[0]
    if (-not $c) { throw 'nessuna scheda AMD, NVIDIA o Intel' }
    $mfg = "$((Get-CimInstance Win32_ComputerSystem -EA SilentlyContinue).Manufacturer)"
    # Sui PC OEM (es. HP) il driver provato e' quello del produttore (SoftPaq), non quello generico del chip
    if ($mfg -match 'HP|Hewlett') { Start-Process 'https://support.hp.com/us-en/drivers'; "Aperta la pagina dei driver HP (SoftPaq) per $($c.name)"; exit 0 }
    $u = @{ AMD = 'https://www.amd.com/en/support/download/drivers.html'; NVIDIA = 'https://www.nvidia.com/en-us/drivers/'; Intel = 'https://www.intel.com/content/www/us/en/download-center/home.html' }[$c.vendor]
    Start-Process $u; "Aperta la pagina dei driver $($c.vendor) per $($c.name)"; exit 0
  }
  if ($FindDriver -or $InstallDriver) {
    $d = Find-Drivers
    if (-not $d) { 'Windows Update non ha un driver video piu'' recente'; exit 0 }
    $d | ForEach-Object { "  $($_.Title) ($($_.DriverVerDate.ToString('yyyy-MM-dd')))" }
    if (-not $InstallDriver) { "$($d.Count) driver video in Windows Update"; exit 0 }
    Assert-Admin
    Backup-Drivers | Out-Null   # prima di toccare i driver, un backup per il rollback
    $best = $d | Sort-Object DriverVerDate -Descending | Select-Object -First 1
    $col = New-Object -ComObject Microsoft.Update.UpdateColl; if (-not $best.EulaAccepted) { $best.AcceptEula() }; $null = $col.Add($best)
    $ses = New-Object -ComObject Microsoft.Update.Session
    $dl = $ses.CreateUpdateDownloader(); $dl.Updates = $col; if ($dl.Download().ResultCode -ne 2) { throw 'download del driver non riuscito' }
    $in = $ses.CreateUpdateInstaller(); $in.Updates = $col; $r = $in.Install()
    if ($r.ResultCode -ne 2) { throw "driver non installato (codice $($r.ResultCode))" }
    if (-not $r.RebootRequired) { & $PSCommandPath -Setup | Out-Null }
    "Installato: $($best.Title)$(if ($r.RebootRequired) { '. Riavviare il PC' })"; exit 0
  }

  if ($Preference) {
    Set-Preference $Preference; $n = Get-Preference
    "Scheda piu' potente per $($n.set) programmi su $($n.total). Vale dal prossimo avvio di ognuno."; exit 0
  }

  $mode = if ($Fallback) { $Fallback } elseif ($old.fallbackMode) { $old.fallbackMode } else { 'auto' }
  if ($Setup -and -not (Test-Path $loader) -and (Test-Path $ourLoader)) { Assert-Admin; Copy-Item $ourLoader $loader }
  $dev = Get-Devices
  if ($Setup -or $Fallback) {
    $real = [bool]@($dev.list | Where-Object type -ne 'software')
    $want = switch ($mode) { 'on' { $true } 'off' { $false } default { -not $real } }
    if ($want -ne (Test-Fallback)) { Set-Fallback $want; $dev = Get-Devices }
  }
  $s = [ordered]@{ version = '44.0'; at = (Get-Date).ToString('s'); cards = @(Get-Cards); loader = $(if (Test-Path $loader) { (Get-Item $loader).VersionInfo.FileVersion } else { '' })
    vulkan = @($dev.list); error = $dev.error; fallback = Test-Fallback; fallbackMode = $mode; upscale = $old.upscale }
  if ($TestUpscale) {
    $r = "$env:ProgramFiles\Upscayl\resources"; $dir = Join-Path $env:TEMP "cw-upscale-$PID"
    if (-not (Test-Path "$r\bin\upscayl-bin.exe")) { throw 'Upscayl non e'' installato' }
    $null = New-Item -ItemType Directory -Force $dir
    try {
      Add-Type -AssemblyName System.Drawing
      $b = New-Object Drawing.Bitmap 64, 48; $g = [Drawing.Graphics]::FromImage($b); $g.Clear('Navy'); $g.FillEllipse([Drawing.Brushes]::Orange, 12, 6, 36, 36); $g.Dispose(); $b.Save("$dir\in.png"); $b.Dispose()
      $t = Get-Date
      $p = Start-Process "$r\bin\upscayl-bin.exe" -ArgumentList "-i `"$dir\in.png`" -o `"$dir\out.png`" -s 4 -m `"$r\models`" -n upscayl-lite-4x" -PassThru -WindowStyle Hidden -RedirectStandardError "$dir\err.txt"
      $null = $p.Handle; if (-not $p.WaitForExit(90000)) { $p.Kill(); throw 'oltre 90 secondi: troppo lento per essere usato' }
      if (-not (Test-Path "$dir\out.png")) { throw "nessuna immagine (codice $($p.ExitCode)): $((Get-Content "$dir\err.txt" -EA 0 | Select-Object -Last 1))" }
      $o = [Drawing.Image]::FromFile("$dir\out.png"); $size = "$($o.Width)x$($o.Height)"; $o.Dispose()
      $s.upscale = [ordered]@{ ok = $size -eq '256x192'; size = $size; seconds = [math]::Round(((Get-Date) - $t).TotalSeconds, 1); at = (Get-Date).ToString('s'); error = '' }
    } catch { $s.upscale = [ordered]@{ ok = $false; size = ''; seconds = 0; at = (Get-Date).ToString('s'); error = $_.Exception.Message } }
    finally { Remove-Item $dir -Recurse -Force -EA SilentlyContinue }
  }
  try { $null = New-Item -ItemType Directory -Force (Split-Path $state); $s | ConvertTo-Json -Depth 4 | Set-Content $state -Encoding UTF8 } catch { if ($Setup) { throw } }   # un utente normale legge soltanto
  if ($Json) { $s | ConvertTo-Json -Depth 4; exit 0 }
  foreach ($c in $s.cards) { "  Scheda: $($c.name) [$($c.pci)] driver $($c.driver) del $($c.date)" }
  foreach ($d in $s.vulkan) { "  Vulkan: $($d.name), $($d.type), $($d.api)" }
  "  Loader $($s.loader), ripiego software: $(if ($s.fallback) { 'attivo' } else { 'spento' }) ($mode)"
  if ($TestUpscale) { if ($s.upscale.ok) { "Upscayl funziona: $($s.upscale.size) in $($s.upscale.seconds) s"; exit 0 }; throw "Upscayl: $($s.upscale.error)" }
  Get-Verdict $s
  exit 0
} catch { "ERRORE: $($_.Exception.Message)"; exit 1 }
