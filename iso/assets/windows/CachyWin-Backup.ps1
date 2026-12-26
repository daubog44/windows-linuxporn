# CachyWin v41 - backup a due livelli (docs/BACKUP.md)
#   Livello 1, immagine di sistema (Veeam Agent Free):  -SetupImage  -RunImage  -RecoveryMedia [-Out file.iso]
#   Livello 2, file e documenti (Kopia):                -SetupFiles [-Destination cartella]  -RunFiles
#                                                       -RestoreFiles -To cartella [-Snapshot id]
#   -Status   aggiorna C:\ProgramData\CachyWin\backup-last.json (letto da CachyWin Control)
# -SetupFiles gira nell'account che possiede i file. Senza domande: -Destination e la variabile KOPIA_PASSWORD.
param([switch]$Status, [switch]$SetupImage, [switch]$RunImage, [switch]$RecoveryMedia, [string]$Out = "$env:PUBLIC\CachyWin-Recovery.iso",
  [switch]$SetupFiles, [string]$Destination, [switch]$RunFiles, [switch]$RestoreFiles, [string]$To, [string]$Snapshot, [switch]$AllowSameDisk, [switch]$Pause)
$ErrorActionPreference = 'Stop'
$root = 'C:\ProgramData\CachyWin'
$stateFile = "$root\backup-last.json"
$veeam = "$env:ProgramFiles\Veeam\Endpoint Backup\Veeam.EndPoint.Manager.exe"
$taskFiles = 'CachyWin-BackupFiles'

# Sotto %USERPROFILE%. Le cartelle di build con CACHEDIR.TAG (cargo target, cache di uv...) le salta gia' Kopia.
$ignore = @('/AppData/Local/', '/AppData/LocalLow/', '/NTUSER.DAT*', '/ntuser.*', 'node_modules/', '.venv/', '__pycache__/', '.next/', '.turbo/',
  '/.cargo/registry/', '/.cargo/git/', '/.rustup/', '/.cache/', '/.npm/', '/.nuget/packages/', '/.gradle/caches/', '/OneDrive/',
  '/AppData/Roaming/**/Cache/', '/AppData/Roaming/**/GPUCache/', '/AppData/Roaming/**/Code Cache/', '/AppData/Roaming/npm-cache/', '*.vhdx', '*.tmp', 'Thumbs.db')

function Get-Kopia {
  @("$env:ProgramFiles\KopiaUI\resources\server\kopia.exe", "$env:LOCALAPPDATA\Programs\KopiaUI\resources\server\kopia.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
}
# Kopia scrive l'avanzamento su stderr: conta solo il codice di uscita
function Invoke-Kopia([string[]]$argv) {
  $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  try { $o = & (Get-Kopia) @argv 2>&1 | ForEach-Object { "$_" } } finally { $ErrorActionPreference = $old }
  [pscustomobject]@{ rc = $LASTEXITCODE; text = ($o -join "`n") }
}
function Assert-Kopia($r, [string]$what) { if ($r.rc -ne 0) { throw "$what`: $((@($r.text -split "`n") | Where-Object { $_.Trim() } | Select-Object -Last 2) -join ' ')" } }
function Confirm-App([string]$id, [string]$name) {
  if (-not [Environment]::UserInteractive -or -not $Pause) { throw "$name non e' installato (CachyWin Control, Backup & App Store)" }
  if ((Read-Host "$name non e' installato. Scaricarlo e installarlo ora? [S/n]") -match '^[nN]') { throw 'annullato' }
  & "$PSScriptRoot\CachyWin-AppStore.ps1" -Install $id | Out-Host
  if ($LASTEXITCODE -ne 0) { throw "installazione di $name non riuscita" }
}

# ---- stato ----
function New-Level([string]$tool, [double]$max) { [ordered]@{ tool = $tool; installed = $false; configured = $false; destination = ''; freeGb = $null; lastRun = ''; lastStatus = ''; lastError = ''; maxAgeDays = $max } }
function Read-State {
  $s = [ordered]@{ version = 1; at = ''; image = (New-Level 'Veeam Agent' 35); files = (New-Level 'Kopia' 4) }
  try {
    $j = Get-Content $stateFile -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($l in 'image', 'files') { foreach ($k in @($s[$l].Keys)) { if ($null -ne $j.$l.$k) { $s[$l][$k] = $j.$l.$k } } }
  } catch {}
  $s
}
function Save-State($s) {
  $s.at = (Get-Date).ToString('s')
  New-Item -ItemType Directory -Force $root | Out-Null
  $s | ConvertTo-Json -Depth 4 | Set-Content $stateFile -Encoding UTF8
}
function Get-FreeGB([string]$path) {
  try {
    if ($path -like '\\*') {
      $r = (& fsutil.exe volume diskfree $path 2>$null | Select-String ':\s*([\d.,\s\u00a0]+)' | Select-Object -Last 1).Matches[0].Groups[1].Value -replace '\D'
      if ($r) { return [math]::Round([double]$r / 1GB, 1) }
    } else { return [math]::Round(([IO.DriveInfo]::new([IO.Path]::GetPathRoot($path))).AvailableFreeSpace / 1GB, 1) }
  } catch {}
  $null
}
function Update-Image($s) {
  $l = $s.image
  $l.installed = Test-Path $veeam
  if (-not $l.installed) { $l.configured = $false; return }
  # Registro eventi "Veeam Agent": 190 = sessione conclusa, con l'esito nel testo
  $e = Get-WinEvent -FilterHashtable @{ LogName = 'Veeam Agent'; Id = 190 } -MaxEvents 1 -EA SilentlyContinue
  if ($e) {
    $l.configured = $true
    $l.lastRun = $e.TimeCreated.ToString('s')
    $l.lastStatus = switch ($e.Level) { 4 { 'ok' } 3 { 'warning' } default { 'failed' } }
    $l.lastError = if ($l.lastStatus -eq 'ok') { '' } else { ("$($e.Message)" -replace '\s+', ' ').Trim() }
    if (-not $l.destination) { $l.destination = 'destinazione del job Veeam' }
  }
}
function Update-Files($s) {
  $l = $s.files
  $l.installed = [bool](Get-Kopia)
  if ($l.destination) { $l.freeGb = Get-FreeGB $l.destination }
  if (-not (Get-ScheduledTask -TaskName $taskFiles -EA SilentlyContinue)) { $l.configured = $false }
}

# ---- livello 2 ----
function Test-SystemDisk([string]$path) {
  if ($path -like '\\*') { return $false }
  try { (Get-Partition -DriveLetter $path[0]).DiskNumber -eq (Get-Partition -DriveLetter $env:SystemDrive[0]).DiskNumber } catch { $path[0] -eq $env:SystemDrive[0] }
}
function Initialize-Files {
  if (-not (Get-Kopia)) { Confirm-App 'kopia' 'Kopia' }
  $dest = $Destination
  $connected = (Invoke-Kopia @('repository', 'status')).rc -eq 0
  if ($connected -and -not $dest) {
    'Kopia e'' gia'' collegato a un repository (per esempio creato da KopiaUI su SFTP, S3 o WebDAV): uso quello.'
    $dest = 'repository di KopiaUI'
  } else {
    if (-not $dest) {
      ''; 'Dove salvare le copie? Esempi:  \\NAS\backup\pc-dario   oppure   E:\Backup'
      '(per SFTP, WebDAV, S3 o cloud: creare il repository in KopiaUI, poi rilanciare questa procedura)'
      $dest = (Read-Host 'Destinazione').Trim('" ')
    }
    if ($dest -notmatch '^(\\\\[^\\]+\\[^\\]+|[A-Za-z]:\\)') { throw 'indicare una condivisione \\server\cartella o un percorso completo come E:\Backup' }
    if ((Test-SystemDisk $dest) -and -not $AllowSameDisk) { throw 'la destinazione e'' sullo stesso disco di Windows: se il disco si rompe si perde anche il backup. Usare un altro disco o un NAS.' }
    if ($dest -like '\\*' -and -not (Test-Path $dest)) {
      $server = $dest.Split('\')[2]
      if ($Pause) {
        "Accesso a $server`: le credenziali restano nel Gestore credenziali di Windows."
        & cmdkey.exe "/add:$server" "/user:$(Read-Host 'Utente del NAS')" /pass
      }
    }
    New-Item -ItemType Directory -Force $dest -EA SilentlyContinue | Out-Null
    if (-not (Test-Path $dest)) { throw "destinazione non raggiungibile: $dest" }
    $new = -not (Test-Path (Join-Path $dest 'kopia.repository.f'))
    if (-not $env:KOPIA_PASSWORD) {
      if ($new) { ''; 'Scegli la password che cifra il backup. SENZA QUESTA PASSWORD IL BACKUP NON SI PUO'' LEGGERE: conservala fuori da questo PC.' }
      $p1 = Read-Host 'Password' -AsSecureString
      $env:KOPIA_PASSWORD = [Net.NetworkCredential]::new('', $p1).Password
      if ($new -and [Net.NetworkCredential]::new('', (Read-Host 'Ripeti la password' -AsSecureString)).Password -cne $env:KOPIA_PASSWORD) { throw 'le due password sono diverse' }
      if ($env:KOPIA_PASSWORD.Length -lt 8) { throw 'password troppo corta (almeno 8 caratteri)' }
    }
    $verb = if ($new) { 'create' } else { 'connect' }
    Assert-Kopia (Invoke-Kopia @('repository', $verb, 'filesystem', "--path=$dest")) "repository $verb"
  }
  # VSS nativo di Kopia: legge anche i file aperti quando gira elevato (il task lo e')
  Assert-Kopia (Invoke-Kopia @('policy', 'set', '--global', '--compression=zstd-fastest', '--keep-latest=10', '--keep-hourly=0', '--keep-daily=14',
      '--keep-weekly=8', '--keep-monthly=12', '--keep-annual=2', '--enable-volume-shadow-copy=when-available', '--ignore-file-errors=true', '--ignore-dir-errors=true')) 'policy'
  Assert-Kopia (Invoke-Kopia (@('policy', 'set', $env:USERPROFILE, '--clear-ignore') )) 'policy'
  Assert-Kopia (Invoke-Kopia (@('policy', 'set', $env:USERPROFILE) + @($ignore | ForEach-Object { "--add-ignore=$_" }))) 'esclusioni'
  $a = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$PSCommandPath`" -RunFiles"
  $t = New-ScheduledTaskTrigger -Daily -At 12:30pm
  $set = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Hours 12) -Priority 7
  $who = New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Highest
  Register-ScheduledTask -TaskName $taskFiles -Action $a -Trigger $t -Settings $set -Principal $who -Description 'CachyWin: copia giornaliera dei file con Kopia (docs/BACKUP.md)' -Force | Out-Null
  $s = Read-State
  $s.files.configured = $true; $s.files.destination = $dest
  Update-Files $s; Save-State $s
  "Backup dei file configurato: $env:USERPROFILE -> $dest, ogni giorno alle 12:30 (o appena possibile)."
}
function Start-Files {
  if (-not (Get-Kopia)) { throw 'Kopia non e'' installato' }
  $s = Read-State
  $r = Invoke-Kopia @('snapshot', 'create', $env:USERPROFILE, '--no-progress')
  $s.files.lastRun = (Get-Date).ToString('s')
  $skipped = @([regex]::Matches($r.text, '(?i)ignored (\d+) error') | ForEach-Object { $_.Groups[1].Value })[0]
  $s.files.lastStatus = if ($r.rc -ne 0) { 'failed' } elseif ($skipped) { 'warning' } else { 'ok' }
  $s.files.lastError = if ($r.rc -ne 0) { ((@($r.text -split "`n") | Where-Object { $_.Trim() } | Select-Object -Last 1) -replace '\s+', ' ') } elseif ($skipped) { "$skipped file saltati" } else { '' }
  Update-Files $s; Save-State $s
  if ($r.rc -ne 0) { throw "backup dei file non riuscito: $($s.files.lastError)" }
  "Backup dei file completato$(if ($skipped) { ", $skipped file saltati" })."
}
function Restore-Files {
  if (-not $To) { throw 'indicare -To <cartella vuota>' }
  if ((Test-Path $To) -and (Get-ChildItem $To -Force | Select-Object -First 1)) { throw "$To non e'' vuota: scegliere una cartella nuova, poi copiare i file che servono" }
  $id = $Snapshot
  if (-not $id) {
    $r = Invoke-Kopia @('snapshot', 'list', $env:USERPROFILE, '--json'); Assert-Kopia $r 'elenco'
    $id = (($r.text.Substring($r.text.IndexOf('['))) | ConvertFrom-Json | ForEach-Object { $_ } | Sort-Object startTime | Select-Object -Last 1).id
    if (-not $id) { throw 'nessuna copia trovata' }
  }
  Assert-Kopia (Invoke-Kopia @('snapshot', 'restore', $id, $To, '--no-progress')) 'ripristino'
  "Copia $id ripristinata in $To."
}

# ---- livello 1 ----
function Initialize-Image {
  if (-not (Test-Path $veeam)) { Confirm-App 'veeam-agent' 'Veeam Agent Free' }
  ''
  'Veeam Free non permette di creare il job da riga di comando: si apre la sua procedura guidata, bastano pochi clic.'
  '  1. Name: va bene il nome proposto.   (Se chiede la licenza: edizione gratuita, senza account.)'
  '  2. Backup Mode: "Entire computer" se salvi su disco USB o NAS.'
  '     Se salvi su un secondo disco INTERNO Veeam lo rifiuta: scegli "Volume level backup" e spunta "Operating system".'
  '  3. Destination: "Local storage" (disco USB o interno) oppure "Shared folder" (NAS, con utente e password).'
  '     In Advanced, Storage puoi attivare la cifratura: conserva la password fuori da questo PC.'
  '  4. Schedule: per esempio ogni domenica; lascia "Backup once powered on" per recuperare se il PC era spento.'
  '  5. Finish, poi "Esegui ora" in CachyWin Control per la prima copia.'
  '  6. Crea il supporto di ripristino (CachyWin Control, "Crea ISO di ripristino") e PROVALO una volta.'
  # con un job gia' creato Veeam Free ne permette solo uno: si apre il pannello per modificarlo
  $dir = Split-Path $veeam
  $ui = if (Get-WinEvent -FilterHashtable @{ LogName = 'Veeam Agent'; Id = 190 } -MaxEvents 1 -EA SilentlyContinue) { 'Veeam.Endpoint.Tray.exe' } else { 'Veeam.EndPoint.Backup.exe' }
  if (Test-Path "$dir\$ui") { Start-Process "$dir\$ui" }
}
function Start-Image {
  if (-not (Test-Path $veeam)) { throw 'Veeam Agent non e'' installato' }
  $p = Start-Process $veeam -ArgumentList '/backup' -PassThru -Wait -WindowStyle Hidden
  $s = Read-State; Update-Image $s; Save-State $s
  switch ($p.ExitCode) {
    0 { 'Backup immagine completato.' }
    5 { 'Un backup immagine e'' gia'' in corso.' }
    default { throw 'backup immagine non riuscito: creare prima il job in Veeam ("Configura"), poi controllare il suo registro' }
  }
}
function New-RecoveryMedia {
  if (-not (Test-Path $veeam)) { throw 'Veeam Agent non e'' installato. Hasleo: menu Tools, "Create Emergency Disk". UrBackup: ISO di ripristino dal suo sito.' }
  # KB4885: WinRE degli aggiornamenti giugno-agosto 2026 produce supporti che non riescono a ripristinare
  $v = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
  if ([int]$v.CurrentBuild -in 26100, 26200 -and $v.UBR -ge 8655 -and $v.UBR -lt 9445) {
    throw "questo Windows ($($v.CurrentBuild).$($v.UBR)) crea supporti difettosi (Veeam KB4885): installare prima gli aggiornamenti di Windows da settembre 2026 in poi"
  }
  if ((& reagentc.exe /info | Out-String) -notmatch 'Enabled|Abilitat|Attivat') { throw 'Windows RE non e'' attivo: eseguire "reagentc /enable" e riprovare' }
  if ($Out -match '\s' -or $Out -like '\\*') { throw 'il percorso della ISO non puo'' contenere spazi ne'' essere in rete' }
  New-Item -ItemType Directory -Force (Split-Path $Out) | Out-Null
  $p = Start-Process $veeam -ArgumentList '/createrecoverymediaiso', "/f:$Out" -PassThru -Wait -WindowStyle Hidden
  if ($p.ExitCode -ne 0 -or -not (Test-Path $Out)) { throw "creazione della ISO non riuscita (codice $($p.ExitCode))" }
  "ISO di ripristino pronta: $Out ($([math]::Round((Get-Item $Out).Length / 1MB)) MB). Scriverla su una chiavetta (Rufus) e provarla una volta."
}

$rc = 0
try {
  if ($SetupFiles) { Initialize-Files; 'Prima copia in corso...'; Start-Files }
  elseif ($RunFiles) { Start-Files }
  elseif ($RestoreFiles) { Restore-Files }
  elseif ($SetupImage) { Initialize-Image }
  elseif ($RunImage) { Start-Image }
  elseif ($RecoveryMedia) { New-RecoveryMedia }
  else { $s = Read-State; Update-Image $s; Update-Files $s; Save-State $s; $s | ConvertTo-Json -Depth 4 }
} catch { "ERRORE: $($_.Exception.Message)"; $rc = 1 }
if ($Pause) { $null = Read-Host 'Premi Invio per chiudere' }
exit $rc
