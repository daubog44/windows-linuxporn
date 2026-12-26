# CachyWin v41 - App Store a richiesta: scarica dal sito ufficiale, verifica SHA256 e dimensione, installa in silenzio.
#   -List                     catalogo e stato
#   -Install <id> [-From d]   -From: cartella o condivisione con i file gia' scaricati (uso offline)
#   -Remove <id>              solo per le app copiate da uno zip (le altre si tolgono da Impostazioni, App)
#   -Open <id>                sito ufficiale
# Catalogo: appstore-catalog.json accanto allo script, aggiornato dall'updater firmato. L'ultima riga e' il riassunto.
# Le app "zip" si copiano in "target"; <target>\<id>.version dice quale versione c'e', cosi' Installa fa anche da aggiornamento.
param([switch]$List, [string]$Install, [string]$Remove, [string]$Open, [string]$From)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$apps = (Get-Content (Join-Path $PSScriptRoot 'appstore-catalog.json') -Raw -Encoding UTF8 | ConvertFrom-Json).apps
function Expand-Path([string]$p) { [Environment]::ExpandEnvironmentVariables($p) }
function Test-Installed($a) { [bool](@($a.detect) | Where-Object { $_ -and (Test-Path (Expand-Path $_)) }) }
function Test-Current($a) { (Test-Installed $a) -and ($a.install -ne 'zip' -or (Get-Content (Join-Path (Expand-Path $a.target) "$($a.id).version") -EA SilentlyContinue) -eq $a.version) }
function Get-App([string]$id) { $a = $apps | Where-Object id -eq $id; if (-not $a) { throw "'$id' non e' nel catalogo" }; $a }
function Stop-WithError([string]$m) { Write-Output "ERRORE: $m"; exit 1 }
function Assert-Admin {
  $me = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
  if (-not $me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'serve un amministratore (Riavvia come Admin)' }
}
# Un file in uso non si puo' sostituire: Backrest si spegne solo se non sta lavorando
function Stop-App($a) {
  if (-not $a.stop -or -not (Get-Process $a.stop -EA SilentlyContinue)) { return }
  if ($a.stop -eq 'backrest') { Start-Process "$PSScriptRoot\cachywin-control.exe" -ArgumentList '--backrest-stop', '--quiet' -Wait -WindowStyle Hidden }
  if (Get-Process $a.stop -EA SilentlyContinue) { throw "$($a.name) e' in uso: chiuderlo o aspettare che finisca, poi riprovare" }
}
function Expand-App($a, [string]$zip) {
  Stop-App $a
  $target = Expand-Path $a.target
  New-Item -ItemType Directory -Force $target | Out-Null
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $z = [IO.Compression.ZipFile]::OpenRead($zip)
  try {
    # solo i file elencati nel catalogo, con il nome scelto qui
    foreach ($f in $a.files) {
      $e = $z.GetEntry($f.from); if (-not $e) { throw "nello zip manca $($f.from)" }
      [IO.Compression.ZipFileExtensions]::ExtractToFile($e, (Join-Path $target $f.to), $true)
    }
  } finally { $z.Dispose() }
  Set-Content (Join-Path $target "$($a.id).version") $a.version -Encoding Ascii
}
# Scarica (o copia), verifica, installa; restituisce il codice di uscita
function Install-App($a) {
  # sotto Program Files: un utente normale non puo' cambiare l'installer fra la verifica e l'avvio
  $dir = Join-Path $PSScriptRoot 'downloads'
  New-Item -ItemType Directory -Force $dir | Out-Null
  $file = Join-Path $dir $a.file
  try {
    if ($From) { Copy-Item (Join-Path $From $a.file) $file -Force }
    else {
      Write-Host "Download di $($a.name) ($([math]::Round($a.size / 1MB)) MB)..."
      & "$env:WINDIR\System32\curl.exe" -q -fsSL --proto '=https' --retry 3 --connect-timeout 15 --speed-limit 1000 --speed-time 60 -o $file -- $a.url
      if ($LASTEXITCODE -ne 0) { throw "download non riuscito (curl $LASTEXITCODE)" }
    }
    $h = (Get-FileHash $file -Algorithm SHA256).Hash
    if ((Get-Item $file).Length -ne $a.size -or $h -ne $a.sha256) { throw "SHA256 diverso dal catalogo ($h): il produttore ha cambiato il file o il download e' alterato. Non installato." }
    if ($a.install -eq 'zip') { Expand-App $a $file; return 0 }
    if ($a.install -eq 'msi') { $p = Start-Process msiexec.exe -ArgumentList "/i `"$file`" $($a.args)" -PassThru -WindowStyle Hidden }
    else { $p = Start-Process $file -ArgumentList $a.args -PassThru -WindowStyle Hidden }
    $null = $p.Handle   # senza, ExitCode resta vuoto
    if (-not $p.WaitForExit(1800000)) { throw 'installazione oltre 30 minuti: interrotta l''attesa' }
    $p.ExitCode
  } finally { Remove-Item $dir -Recurse -Force -EA SilentlyContinue }
}

try {
  if ($Open) { $u = (Get-App $Open).homepage; if ($u -notlike 'https://*') { throw 'indirizzo non valido' }; Start-Process $u; "Aperto $u"; exit 0 }
  if ($Remove) {
    $a = Get-App $Remove
    if ($a.install -ne 'zip') { throw "$($a.name) si disinstalla da Impostazioni, App" }
    Assert-Admin
    if ($a.id -eq 'restic' -and (Get-ScheduledTask 'CachyWin-BackupFiles' -EA SilentlyContinue)) { throw 'restic serve al backup giornaliero dei file: togliere prima il task CachyWin-BackupFiles' }
    Stop-App $a
    $target = Expand-Path $a.target
    @($a.files.to) + "$($a.id).version" | ForEach-Object { Remove-Item (Join-Path $target $_) -Force -EA SilentlyContinue }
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
    foreach ($id in @($a.requires | Where-Object { $_ })) { $r = Get-App $id; if (-not (Test-Current $r)) { $null = Install-App $r } }
    $rc = Install-App $a
    if ($a.install -eq 'zip') {
      if ($a.id -eq 'backrest') { & "$PSScriptRoot\CachyWin-Backup.ps1" -SetupBackrest | Out-Null; if ($LASTEXITCODE -ne 0) { throw 'collegamenti di Backrest non creati' } }
      "$($a.name) $($a.version) installato"; exit 0
    }
    if (@($a.okCodes) -contains $rc) { "$($a.name) $($a.version) installato"; exit 0 }
    if (@($a.rebootCodes) -contains $rc) {
      if (Test-Installed $a) { "$($a.name) installato: riavviare il PC per completare"; exit 0 }
      "$($a.name): installati i prerequisiti, riavviare il PC e ripetere l'installazione"; exit 0
    }
    throw "l'installer ha restituito il codice $rc"
  }
  $apps | ForEach-Object { [pscustomobject]@{ Id = $_.id; Nome = $_.name; Versione = $_.version; Licenza = $_.license; Installato = $(if ($_.docOnly) { '-' } elseif (Test-Current $_) { 'si' } elseif (Test-Installed $_) { 'da aggiornare' } else { 'no' }) } } | Format-Table -AutoSize | Out-String -Width 160
} catch { Stop-WithError $_.Exception.Message }
