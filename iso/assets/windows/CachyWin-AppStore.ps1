# CachyWin v43 - programmi inclusi: scarica dal sito ufficiale, verifica SHA256 e dimensione, installa in silenzio.
# Il negozio per tutto il resto e' UniGetUI: qui ci sono solo i programmi di CachyWin e quelli del backup.
#   -Setup -From d            primo accesso (AutoSetup), senza rete: tutte le app "builtin" del catalogo; esito in apps-last.json
#   -Update                   porta alla versione del catalogo le app gia' installate
#   -Restore                  riscarica e rimette i programmi inclusi che mancano
#   -List                     catalogo e stato
#   -Install <id> [-From d]   -From: cartella o condivisione con i file gia' scaricati (uso offline)
#   -Remove <id>              solo per le app copiate da uno zip (le altre si tolgono da Impostazioni, App)
#   -Open <id>                sito ufficiale
# Catalogo: appstore-catalog.json accanto allo script, aggiornato dall'updater firmato. L'ultima riga e' il riassunto.
# Tipi: exe, msi, msix, archive (tutto lo zip/7z), zip (solo i file elencati), file (un eseguibile). Le copie vanno in "target"
# con <id>.version; per gli altri la versione installata da qui e' in C:\ProgramData\CachyWin\apps\<id>.version.
param([switch]$List, [string]$Install, [string]$Remove, [string]$Open, [string]$From, [switch]$Setup, [switch]$Update, [switch]$Restore)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$apps = (Get-Content (Join-Path $PSScriptRoot 'appstore-catalog.json') -Raw -Encoding UTF8 | ConvertFrom-Json).apps
function Expand-Path([string]$p) { [Environment]::ExpandEnvironmentVariables($p) }
function Test-Installed($a) { [bool](@($a.detect) | Where-Object { $_ -and (Test-Path (Expand-Path $_)) }) }
$copied = 'zip', 'file', 'archive'   # senza un disinstallatore: le mette e le toglie questo script
$state = 'C:\ProgramData\CachyWin'
function Get-VersionFile($a) { if ($a.install -in $copied) { Join-Path (Expand-Path $a.target) "$($a.id).version" } else { "$state\apps\$($a.id).version" } }
# Un'app installata a mano, senza nota della versione, si considera a posto: si aggiorna da se'
function Test-Current($a) {
  if (-not (Test-Installed $a)) { return $false }
  $v = Get-Content (Get-VersionFile $a) -EA SilentlyContinue
  if ($a.install -in $copied) { $v -eq $a.version } else { -not $v -or $v -eq $a.version }
}
function Get-App([string]$id) { $a = $apps | Where-Object id -eq $id; if (-not $a) { throw "'$id' non e' nel catalogo" }; $a }
function Stop-WithError([string]$m) { Write-Output "ERRORE: $m"; exit 1 }
function Assert-Admin {
  $me = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
  if (-not $me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'serve un amministratore (Riavvia come Admin)' }
}
# Un file in uso non si puo' sostituire: Backrest si spegne solo se non sta lavorando
function Stop-App($a) {
  if (-not $a.stop -or -not (Get-Process $a.stop -EA SilentlyContinue)) { return }
  if ($a.stop -eq 'backrest') { Start-Process "$PSScriptRoot\orbit.exe" -ArgumentList '--backrest-stop', '--quiet' -Wait -WindowStyle Hidden }
  if (Get-Process $a.stop -EA SilentlyContinue) { throw "$($a.name) e' in uso: chiuderlo o aspettare che finisca, poi riprovare" }
}
function Expand-App($a, [string]$zip) {
  Stop-App $a
  $target = Expand-Path $a.target
  New-Item -ItemType Directory -Force $target | Out-Null
  if ($a.install -eq 'file') { Copy-Item $zip (Join-Path $target $a.files[0].to) -Force; return }
  if ($a.install -eq 'archive') {
    # tar di Windows legge anche i 7z; i percorsi assoluti e ".." li rifiuta da solo
    & "$env:WINDIR\System32\tar.exe" -xf $zip -C $target --strip-components ([int]$a.strip)
    if ($LASTEXITCODE -ne 0) { throw "estrazione non riuscita (tar $LASTEXITCODE)" }
    foreach ($r in @($a.remove)) { if ($r) { Remove-Item (Join-Path $target $r) -Recurse -Force -EA SilentlyContinue } }
    return
  }
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $z = [IO.Compression.ZipFile]::OpenRead($zip)
  try {
    # solo i file elencati nel catalogo, con il nome scelto qui
    foreach ($f in $a.files) {
      $e = $z.GetEntry($f.from); if (-not $e) { throw "nello zip manca $($f.from)" }
      [IO.Compression.ZipFileExtensions]::ExtractToFile($e, (Join-Path $target $f.to), $true)
    }
  } finally { $z.Dispose() }
}
# Pacchetti MSIX: per tutti gli utenti, con le dipendenze. Un certificato autofirmato vale solo durante l'installazione.
function Install-Msix($a, [string]$file, [string]$dir) {
  $pkg = $file; $deps = @(); $lic = $null; $cert = $null
  if ($a.bundle) { & "$env:WINDIR\System32\tar.exe" -xf $file -C $dir $a.bundle; $pkg = Join-Path $dir $a.bundle }
  foreach ($p in @($a.parts)) {
    if (-not $p) { continue }
    if ($p.role -eq 'license') { $lic = Join-Path $dir $p.file }
    if ($p.entry) { & "$env:WINDIR\System32\tar.exe" -xf (Join-Path $dir $p.file) -C $dir $p.entry; $deps += Join-Path $dir ($p.entry -replace '/', '\') }
  }
  try {
    if ($a.selfSigned) {
      $c = (Get-AuthenticodeSignature $pkg).SignerCertificate
      if (-not $c) { throw 'pacchetto senza firma' }
      if (-not (Test-Path "Cert:\LocalMachine\TrustedPeople\$($c.Thumbprint)")) {
        $cert = New-Object Security.Cryptography.X509Certificates.X509Store 'TrustedPeople', 'LocalMachine'
        $cert.Open('ReadWrite'); $cert.Add($c)
      }
    }
    $x = @{ Online = $true; PackagePath = $pkg }
    if ($deps) { $x.DependencyPackagePath = $deps }
    if ($lic) { $x.LicensePath = $lic } else { $x.SkipLicense = $true }
    $null = Add-AppxProvisionedPackage @x
  } finally { if ($cert) { $cert.Remove($c); $cert.Close() } }
}
# Filee: i motori di conversione dal file verificato, senza rete. Filee li mette nel profilo di chi installa: si spostano accanto
# al programma, dove li trova ogni utente (pandoc compreso). Il collegamento nel profilo serve all'elenco dei motori di Filee.
function Share-Engine([string]$n) {
  $own = Join-Path $env:LOCALAPPDATA "Filee\engines\$n"; $shared = Join-Path $env:ProgramFiles "Filee\engines\$n"
  if (-not (Test-Path $own) -or (Get-Item $own).LinkType) { return }
  Remove-Item $shared -Recurse -Force -EA SilentlyContinue
  $null = & robocopy.exe $own $shared /E /NFL /NDL /NJH /NJS /R:2 /W:1; if ($LASTEXITCODE -ge 8) { throw "motore $n non copiato (robocopy $LASTEXITCODE)" }
  Remove-Item $own -Recurse -Force
  $null = New-Item -ItemType Junction -Path $own -Target $shared
}
function Install-Engines($a, [string]$dir) {
  $e = @($a.parts | Where-Object { $_.role -eq 'engine' }); if (-not $e) { return }
  Get-Process Filee -EA SilentlyContinue | Stop-Process -Force
  foreach ($n in $e.engine | Select-Object -Unique) {
    $own = Join-Path $env:LOCALAPPDATA "Filee\engines\$n"
    if ((Get-Item $own -EA SilentlyContinue).LinkType) { & cmd.exe /c rmdir "$own" }
    $p = Start-Process (Expand-Path $a.detect[1]) -ArgumentList "engines install $n --from `"$dir\filee-engines\$n`" --quiet" -PassThru -Wait -WindowStyle Hidden
    if ($p.ExitCode -ne 0) { throw "motore $n non installato (codice $($p.ExitCode))" }
    if (-not (Test-Path $own)) { throw "motore ${n}: cartella non trovata" }
    Share-Engine $n; Share-Engine 'vcruntime'
  }
}
# Cartella nel PATH di sistema: si legge e si riscrive senza espandere le variabili
function Set-MachinePath([string]$dir, [bool]$on) {
  $k = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SYSTEM\CurrentControlSet\Control\Session Manager\Environment', $true)
  try {
    $now = "$($k.GetValue('Path', '', 'DoNotExpandEnvironmentNames'))"
    $l = @($now -split ';' | Where-Object { $_ -and $_.TrimEnd('\') -ne $dir }); if ($on) { $l += $dir }
    if (($l -join ';') -ne $now) { $k.SetValue('Path', ($l -join ';'), 'ExpandString'); [Environment]::SetEnvironmentVariable('CachyWinPath', $null, 'User') }   # avvisa i programmi aperti
  } finally { $k.Close() }
}
# Cio' che serve intorno all'app: porte nel firewall (solo reti private e di dominio), PATH, voce nel menu Start
function Complete-App($a) {
  foreach ($f in @($a.firewall)) {
    if (-not $f) { continue }
    Get-NetFirewallRule -DisplayName $f.name -EA SilentlyContinue | Remove-NetFirewallRule
    $null = New-NetFirewallRule -DisplayName $f.name -Direction Inbound -Action Allow -Profile Private, Domain -Program (Expand-Path $f.program) -Protocol $f.protocol -LocalPort ($f.port -split ',')
  }
  if ($a.shortcut) {
    $l = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path ([Environment]::GetFolderPath('CommonPrograms')) "$($a.shortcut.name).lnk"))
    $l.TargetPath = Expand-Path $a.shortcut.target; $l.WorkingDirectory = '%USERPROFILE%'
    if ($a.shortcut.args) { $l.Arguments = $a.shortcut.args }; if ($a.shortcut.icon) { $l.IconLocation = Expand-Path $a.shortcut.icon }; $l.Save()
  }
  if ($a.path) { Set-MachinePath (Expand-Path $a.path) $true }
  # comando dell'app stessa dopo l'installazione (RustDesk: niente servizio residente finche' non lo si chiede)
  if ($a.post) { $p = Start-Process (Expand-Path $a.detect[0]) -ArgumentList $a.post -PassThru -WindowStyle Hidden; if (-not $p.WaitForExit(30000)) { $p.Kill() } }
  # copie dell'installer che gli updater delle app tengono per se' (~250 MB l'una)
  foreach ($l in @($a.leftovers)) { if ($l) { Remove-Item (Join-Path (Expand-Path $l) 'installer.exe') -Force -EA SilentlyContinue } }
  $v = Get-VersionFile $a
  New-Item -ItemType Directory -Force (Split-Path $v) | Out-Null
  Set-Content $v $a.version -Encoding Ascii
}
# Scarica (o copia da -From) un file e lo accetta solo se e' quello del catalogo
function Get-Verified($f, [string]$name, [string]$dir) {
  $file = Join-Path $dir $f.file
  New-Item -ItemType Directory -Force (Split-Path $file) | Out-Null
  if ($From) { Copy-Item (Join-Path $From $f.file) $file -Force }
  elseif ($f.url -like "https://apps.microsoft.com/*") { throw "si scarica solo dal Microsoft Store: $($f.url)" }
  else {
    Write-Host "Download di $name ($([math]::Round($f.size / 1MB)) MB)..."
    & "$env:WINDIR\System32\curl.exe" -q -fsSL --proto '=https' --retry 3 --connect-timeout 15 --speed-limit 1000 --speed-time 60 -o $file -- $f.url
    if ($LASTEXITCODE -ne 0) { throw "download non riuscito (curl $LASTEXITCODE)" }
  }
  $h = (Get-FileHash $file -Algorithm SHA256).Hash
  if ((Get-Item $file).Length -ne $f.size -or $h -ne $f.sha256) { throw "$($f.file): SHA256 diverso dal catalogo ($h): il produttore ha cambiato il file o il download e' alterato. Non installato." }
  $file
}
# Verifica e installa; restituisce il codice di uscita
function Install-App($a) {
  # sotto Program Files: un utente normale non puo' cambiare l'installer fra la verifica e l'avvio
  $dir = Join-Path $PSScriptRoot 'downloads'
  New-Item -ItemType Directory -Force $dir | Out-Null
  try {
    $file = Get-Verified $a $a.name $dir
    foreach ($p in @($a.parts)) { if ($p) { $null = Get-Verified $p $a.name $dir } }
    if ($a.install -in $copied) {
      Expand-App $a $file
      foreach ($p in @($a.parts)) { if ($p.to) { $d = Join-Path (Expand-Path $a.target) $p.to; New-Item -ItemType Directory -Force (Split-Path $d) | Out-Null; Copy-Item (Join-Path $dir $p.file) $d -Force } }
      return 0
    }
    if ($a.install -eq 'msix') { Install-Msix $a $file $dir; return 0 }
    Stop-App $a
    if ($a.install -eq 'msi') { $p = Start-Process msiexec.exe -ArgumentList "/i `"$file`" $($a.args)" -PassThru -WindowStyle Hidden }
    else { $p = Start-Process $file -ArgumentList $a.args -PassThru -WindowStyle Hidden }
    $null = $p.Handle   # senza, ExitCode resta vuoto
    if (-not $p.WaitForExit(1800000)) { throw 'installazione oltre 30 minuti: interrotta l''attesa' }
    if ($p.ExitCode -eq 0) { Install-Engines $a $dir }
    $p.ExitCode
  } finally { Remove-Item $dir -Recurse -Force -EA SilentlyContinue }
}

# v42: app sostituite, presenti in un'immagine golden catturata prima o in un PC aggiornato dalla v41
function Remove-Replaced {
  $gone = @()
  $keys = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
  foreach ($a in @(@{ n = '7-Zip'; d = '7-Zip' }, @{ n = 'Everything'; d = 'Everything' }, @{ n = 'MPC-HC'; d = 'MPC-HC' }, @{ n = 'Lite XL'; d = 'LiteXL' })) {
    $dir = Join-Path $env:ProgramFiles $a.d
    $reg = @(Get-ItemProperty $keys -EA SilentlyContinue | Where-Object { $_.DisplayName -match "^$([regex]::Escape($a.n))( |$)" })
    if (-not (Test-Path $dir) -and -not $reg) { continue }
    Get-Process | Where-Object { $q = $_.Path; $q -and $q.StartsWith("$dir\", 'OrdinalIgnoreCase') } | Stop-Process -Force -EA SilentlyContinue
    foreach ($r in $reg) {
      # solo i pacchetti MSI si disinstallano in silenzio: l'uninstaller di MPC-HC resta in attesa di una risposta
      if ($r.PSChildName -match '^\{[0-9A-Fa-f-]{36}\}$' -and $r.WindowsInstaller -eq 1) {
        $p = Start-Process msiexec.exe -ArgumentList "/x $($r.PSChildName) /qn /norestart" -PassThru -WindowStyle Hidden; $null = $p.Handle
        $null = $p.WaitForExit(300000)
      } else { Remove-Item $r.PSPath -Recurse -Force -EA SilentlyContinue }
    }
    if ($a.n -eq 'Everything' -and (Get-Service Everything -EA SilentlyContinue)) { Stop-Service Everything -Force -EA SilentlyContinue; & sc.exe delete Everything | Out-Null }
    Remove-Item $dir -Recurse -Force -EA SilentlyContinue
    foreach ($f in 'CommonPrograms', 'CommonDesktopDirectory', 'Programs', 'DesktopDirectory') {
      $m = [Environment]::GetFolderPath($f); if (-not $m) { continue }
      Get-ChildItem $m -EA SilentlyContinue | Where-Object { $_.Name -match "^$([regex]::Escape($a.n))( x64)?(\.lnk)?$" -and ($_.PSIsContainer -eq $false -or $f -like '*Programs') } |
        Remove-Item -Recurse -Force -EA SilentlyContinue
    }
    $gone += $a.n + $(if (Test-Path $dir) { ' (cartella rimasta)' })
  }
  # il nome di Orbit fino alla v41
  foreach ($f in 'CommonPrograms', 'CommonDesktopDirectory', 'Programs', 'DesktopDirectory') { $m = [Environment]::GetFolderPath($f); if ($m) { Remove-Item (Join-Path $m 'CachyWin Control.lnk') -Force -EA SilentlyContinue } }
  if ($gone) { "Sostituite e tolte: $($gone -join ', ')" }
}

try {
  if ($Open) { $u = (Get-App $Open).homepage; if ($u -notlike 'https://*') { throw 'indirizzo non valido' }; Start-Process $u; "Aperto $u"; exit 0 }
  if ($Remove) {
    $a = Get-App $Remove
    if ($a.install -notin $copied) { throw "$($a.name) si disinstalla da Impostazioni, App" }
    Assert-Admin
    if ($a.id -eq 'restic' -and (Get-ScheduledTask 'CachyWin-BackupFiles' -EA SilentlyContinue)) { throw 'restic serve al backup giornaliero dei file: togliere prima il task CachyWin-BackupFiles' }
    Stop-App $a
    $target = Expand-Path $a.target
    if ($a.install -eq 'archive') { Remove-Item $target -Recurse -Force }
    foreach ($f in @($a.firewall)) { if ($f) { Get-NetFirewallRule -DisplayName $f.name -EA SilentlyContinue | Remove-NetFirewallRule } }
    if ($a.path) { Set-MachinePath (Expand-Path $a.path) $false }
    if ($a.shortcut) { Remove-Item (Join-Path ([Environment]::GetFolderPath('CommonPrograms')) "$($a.shortcut.name).lnk") -Force -EA SilentlyContinue }
    @(@($a.files.to) + @($a.parts.to) | Where-Object { $_ }) + "$($a.id).version" | ForEach-Object { Remove-Item (Join-Path $target $_) -Force -EA SilentlyContinue }
    if (-not (Get-ChildItem $target -Force -EA SilentlyContinue)) { Remove-Item $target -Force -EA SilentlyContinue }
    foreach ($l in @($a.shortcuts)) { foreach ($d in 'CommonPrograms', 'CommonDesktopDirectory') { if ($l) { Remove-Item (Join-Path ([Environment]::GetFolderPath($d)) "$l.lnk") -Force -EA SilentlyContinue } } }
    if ($a.id -eq 'backrest') { Unregister-ScheduledTask 'CachyWin-Backrest' -Confirm:$false -EA SilentlyContinue }
    "$($a.name) rimosso (le copie e la configurazione restano)"; exit 0
  }
  if ($Install) {
    $a = Get-App $Install
    if ($a.docOnly) { throw "$($a.name): solo documentazione, vedi $($a.homepage)" }
    if (Test-Current $a) { "$($a.name) e' gia' installato"; exit 0 }
    Assert-Admin
    foreach ($id in @($a.requires | Where-Object { $_ })) { $r = Get-App $id; if (-not (Test-Current $r)) { $null = Install-App $r; Complete-App $r } }
    $rc = Install-App $a
    if ($a.install -eq 'msix' -or $a.install -in $copied) {
      Complete-App $a
      if ($a.id -eq 'backrest') { & "$PSScriptRoot\CachyWin-Backup.ps1" -SetupBackrest | Out-Null; if ($LASTEXITCODE -ne 0) { throw 'collegamenti di Backrest non creati' } }
      "$($a.name) $($a.version) installato"; exit 0
    }
    if (@($a.okCodes) -contains $rc) { Complete-App $a; "$($a.name) $($a.version) installato"; exit 0 }
    if (@($a.rebootCodes) -contains $rc) {
      if (Test-Installed $a) { "$($a.name) installato: riavviare il PC per completare"; exit 0 }
      "$($a.name): installati i prerequisiti, riavviare il PC e ripetere l'installazione"; exit 0
    }
    throw "l'installer ha restituito il codice $rc"
  }
  if ($Setup -or $Update -or $Restore) {
    Assert-Admin
    # gli installer aggiungono avvii automatici e icone sul desktop: si tolgono quelli nuovi
    $runs = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'
    $desks = [Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('CommonDesktopDirectory')
    function Get-Auto { foreach ($r in $runs) { foreach ($n in @((Get-Item $r -EA SilentlyContinue).Property)) { if ($n) { "$r|$n" } } } }
    function Get-Icons { Get-ChildItem $desks -Filter *.lnk -EA SilentlyContinue | ForEach-Object FullName }
    $auto = @(Get-Auto); $icons = @(Get-Icons); $done = @()
    if ($Setup) { Remove-Replaced }
    foreach ($a in $apps | Where-Object { if ($Setup) { $_.builtin } elseif ($Restore) { $_.builtin -and -not (Test-Installed $_) } else { -not $_.docOnly -and (Test-Installed $_) -and -not (Test-Current $_) } }) {
      $t = Get-Date; $err = ''
      if (-not (Test-Current $a) -or -not (Test-Installed $a)) {
        try {
          $rc = Install-App $a
          if ($a.install -in 'exe', 'msi' -and (@($a.okCodes) + @($a.rebootCodes)) -notcontains $rc) { throw "codice $rc" }
          Complete-App $a
        } catch { $err = $_.Exception.Message }
      }
      $done += [pscustomobject]@{ id = $a.id; version = $a.version; ok = -not $err; error = $err; seconds = [math]::Round(((Get-Date) - $t).TotalSeconds, 1) }
    }
    # dalla v42: i motori di Filee erano solo nel profilo di chi aveva installato
    foreach ($n in 'pandoc', 'ghostscript', 'ffmpeg', 'vcruntime') { if (Test-Path "$env:ProgramFiles\Filee") { try { Share-Engine $n } catch { Write-Output "Filee: $($_.Exception.Message)" } } }
    $noAuto = @(Get-Auto | Where-Object { $_ -notin $auto }); foreach ($x in $noAuto) { $k, $n = $x -split '\|', 2; Remove-ItemProperty $k -Name $n -EA SilentlyContinue }
    Get-Icons | Where-Object { $_ -notin $icons } | ForEach-Object { Remove-Item -LiteralPath $_ -Force -EA SilentlyContinue }
    # alcune app partono da sole a fine installazione
    $dirs = @($done | ForEach-Object { $i = $_.id; $apps | Where-Object { $_.id -eq $i -and $_.install -in 'exe', 'msi' -and $_.detect } | ForEach-Object { (Split-Path (Expand-Path $_.detect[0])) + '\' } })
    if ($Setup) { Get-Process | Where-Object { $q = $_.Path; $q -and ($dirs | Where-Object { $q.StartsWith($_, 'OrdinalIgnoreCase') }) } | Stop-Process -Force -EA SilentlyContinue }
    $bad = @($done | Where-Object { -not $_.ok })
    New-Item -ItemType Directory -Force $state | Out-Null
    # un aggiornamento o un ripristino cambia solo le voci che ha toccato
    $old = @(); if (-not $Setup) { try { $old = @((Get-Content "$state\apps-last.json" -Raw -EA Stop | ConvertFrom-Json).apps | Where-Object { $_.id -and $_.id -notin @($done.id) }) } catch { } }
    [ordered]@{ at = (Get-Date).ToString('o'); mode = $(if ($Setup) { 'setup' } elseif ($Restore) { 'restore' } else { 'update' }); autostartRemoved = $noAuto; apps = @($old + $done) } | ConvertTo-Json -Depth 4 | Set-Content "$state\apps-last.json" -Encoding UTF8
    # loader e ripiego Vulkan dipendono dalla scheda di questo PC, non dall'immagine
    if ($Setup -or @($done.id) -like 'vulkan-*') { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\CachyWin-GpuVulkan.ps1" -Setup | Select-Object -Last 1 }
    foreach ($b in $bad) { "$($b.id): $($b.error)" }
    if ($Restore -and -not $done) { 'Non manca nessun programma'; exit 0 }
    "App: $($done.Count - $bad.Count) su $($done.Count) a posto"
    if ($bad) { exit 1 }; exit 0
  }
  $apps | ForEach-Object { [pscustomobject]@{ Id = $_.id; Nome = $_.name; Versione = $_.version; Licenza = $_.license; Installato = $(if ($_.docOnly) { '-' } elseif (Test-Current $_) { 'si' } elseif (Test-Installed $_) { 'da aggiornare' } else { 'no' }) } } | Format-Table -AutoSize | Out-String -Width 160
} catch { Stop-WithError $_.Exception.Message }
