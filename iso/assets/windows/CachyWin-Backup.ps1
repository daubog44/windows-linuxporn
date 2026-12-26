# CachyWin v41 - backup a due livelli (docs/BACKUP.md)
#   Livello 1, immagine di sistema (Veeam Agent Free):  -SetupImage  -RunImage  -RecoveryMedia [-Out file.iso]
#   Livello 2, file e documenti (restic + Backrest):    -SetupFiles [-Destination cartella]  -RunFiles  -CheckFiles
#                                                       -RestoreFiles -To cartella [-Snapshot id]
#   -Status          aggiorna C:\ProgramData\CachyWin\backup-last.json (letto da CachyWin Control)
#   -SetupBackrest   collegamenti e task di Backrest (lo chiama l'App Store dopo averlo installato)
# Repository, password, cartelle, esclusioni e conservazione stanno solo in %APPDATA%\backrest\config.json, lo stesso file di
# Backrest: cio' che si cambia nella sua interfaccia vale anche qui. I backup li fa restic.exe dal task giornaliero, quindi
# Backrest puo' restare spento. -SetupFiles gira nell'account che possiede i file. Senza domande:
# -Destination e la variabile RESTIC_PASSWORD, piu' NAS_USER e NAS_PASSWORD se la condivisione le richiede.
param([switch]$Status, [switch]$SetupImage, [switch]$RunImage, [switch]$RecoveryMedia, [string]$Out = "$env:PUBLIC\CachyWin-Recovery.iso",
  [switch]$SetupFiles, [string]$Destination, [switch]$RunFiles, [switch]$CheckFiles, [switch]$RestoreFiles, [string]$To, [string]$Snapshot,
  [switch]$SetupBackrest, [switch]$AllowSameDisk, [switch]$Pause)
$ErrorActionPreference = 'Stop'
$root = 'C:\ProgramData\CachyWin'
$stateFile = "$root\backup-last.json"
$veeam = "$env:ProgramFiles\Veeam\Endpoint Backup\Veeam.EndPoint.Manager.exe"
$taskFiles = 'CachyWin-BackupFiles'
$restic = "$env:ProgramFiles\Backrest\restic.exe"
$config = "$env:APPDATA\backrest\config.json"
$control = "$PSScriptRoot\cachywin-control.exe"
$repoId = 'cachywin'
$planId = 'documenti'

# Le cartelle con CACHEDIR.TAG (cargo target, cache di uv...) le salta gia' restic con --exclude-caches.
function Get-Excludes {
  $u = $env:USERPROFILE -replace '\\', '/'
  @('AppData/Local', 'AppData/LocalLow', 'NTUSER.DAT*', 'ntuser.*', '.cargo/registry', '.cargo/git', '.rustup', '.cache', '.npm', '.nuget/packages',
    '.gradle/caches', 'OneDrive', 'AppData/Roaming/**/Cache', 'AppData/Roaming/**/GPUCache', 'AppData/Roaming/**/Code Cache',
    'AppData/Roaming/npm-cache', 'AppData/Roaming/backrest/data') | ForEach-Object { "$u/$_" }
  'node_modules', '.venv', '__pycache__', '.next', '.turbo', '*.vhdx', '*.tmp', 'Thumbs.db'
}
function Confirm-App([string]$id, [string]$name) {
  if (-not [Environment]::UserInteractive -or -not $Pause) { throw "$name non e' installato (CachyWin Control, Backup & App Store)" }
  if ((Read-Host "$name non e' installato. Scaricarlo e installarlo ora? [S/n]") -match '^[nN]') { throw 'annullato' }
  & "$PSScriptRoot\CachyWin-AppStore.ps1" -Install $id | Out-Host
  if ($LASTEXITCODE -ne 0) { throw "installazione di $name non riuscita" }
}

# ---- stato ----
function New-Level([string]$tool, [double]$max) { [ordered]@{ tool = $tool; installed = $false; configured = $false; destination = ''; freeGb = $null; lastRun = ''; lastStatus = ''; lastError = ''; maxAgeDays = $max; lastPrune = ''; lastCheck = '' } }
function Read-State {
  $s = [ordered]@{ version = 1; at = ''; image = (New-Level 'Veeam Agent' 35); files = (New-Level 'restic' 4) }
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
  $l.installed = Test-Path $restic
  if ($l.destination) { $l.freeGb = Get-FreeGB $l.destination }
  if (-not (Get-ScheduledTask -TaskName $taskFiles -EA SilentlyContinue)) { $l.configured = $false }
}

# ---- livello 2 ----
function Test-SystemDisk([string]$path) {
  if ($path -like '\\*') { return $false }
  try { (Get-Partition -DriveLetter $path[0]).DiskNumber -eq (Get-Partition -DriveLetter $env:SystemDrive[0]).DiskNumber } catch { $path[0] -eq $env:SystemDrive[0] }
}
function Read-Config { if (Test-Path $config) { [IO.File]::ReadAllText($config) | ConvertFrom-Json } }
# Backrest espande ${VAR} e ${file:percorso} in password, indirizzi e opzioni; "$${" e' un "${" letterale
function Expand-Secret([string]$s) {
  [regex]::Replace($s, '\$\$\{|\$\{(file:)?([^}]*)\}', { param($m)
      if ($m.Value -eq '$${') { return '${' }
      if ($m.Groups[1].Success) { return [IO.File]::ReadAllText($m.Groups[2].Value).TrimEnd("`r", "`n") }
      [Environment]::GetEnvironmentVariable($m.Groups[2].Value) })
}
# Il task gira elevato e il file di configurazione e' scrivibile dall'utente: niente che faccia eseguire altri programmi.
$safeFlag = '^--(no-cache|limit-(upload|download)[= ]\d+|compression[= ](auto|off|max|fastest|better)|pack-size[= ]\d+|cacert[= ].+|read-concurrency[= ]\d+|exclude-larger-than[= ]\w+|one-file-system|exclude-caches|use-fs-snapshot|retry-lock[= ]\w+)$'
$safeEnv = '^(AWS_|B2_|AZURE_|GOOGLE_|OS_|ST_|RESTIC_REST_|RESTIC_COMPRESSION$|RESTIC_PACK_SIZE$)'
function Get-Flags($list, [string]$where) {
  foreach ($f in @($list | Where-Object { $_ })) {
    $f = (Expand-Secret $f).Trim()
    if ($f -notmatch $safeFlag) { throw "opzione '$f' di $where non ammessa nel backup pianificato (docs/BACKUP.md)" }
    if ($f -match '^(--[\w-]+) (.+)$') { "$($Matches[1])=$($Matches[2])" } else { $f }
  }
}
# stderr di restic contiene anche avvisi: conta il codice di uscita (3 = file illeggibili saltati, 10 repository assente, 11 bloccato, 12 password)
function Invoke-Restic($repo, [string[]]$argv) {
  $uri = Expand-Secret $repo.uri
  if ($uri -like 'rclone:*') { throw 'i repository rclone si usano solo da Backrest: il task elevato non avvia rclone' }
  $set = @{ RESTIC_REPOSITORY = $uri; RESTIC_PASSWORD = (Expand-Secret $repo.password); RESTIC_PASSWORD_COMMAND = $null; RESTIC_PROGRESS_FPS = '0.01'
    PATH = [Environment]::GetEnvironmentVariable('PATH', 'Machine') }
  foreach ($e in @($repo.env | Where-Object { $_ })) {
    $k, $v = $e -split '=', 2
    if ($k -notmatch $safeEnv) { throw "variabile '$k' del repository $($repo.id) non ammessa nel backup pianificato (docs/BACKUP.md)" }
    $set[$k] = Expand-Secret $v
  }
  $flags = @(Get-Flags $repo.flags "repository $($repo.id)")
  try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}   # restic scrive i nomi dei file in UTF-8
  $saved = @{}; $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  try {
    foreach ($k in $set.Keys) { $saved[$k] = [Environment]::GetEnvironmentVariable($k); [Environment]::SetEnvironmentVariable($k, $set[$k]) }
    $all = @($argv[0]) + $flags + @($argv | Select-Object -Skip 1)   # dopo "--" sarebbero percorsi
    $o = & $restic @all 2>&1 | ForEach-Object { "$_" }
    $code = $LASTEXITCODE
  } finally {
    foreach ($k in $saved.Keys) { [Environment]::SetEnvironmentVariable($k, $saved[$k]) }
    $ErrorActionPreference = $old
  }
  [pscustomobject]@{ rc = $code; lines = @($o | Where-Object { $_ -and $_.Trim() }) }
}
function Get-ResticError($r) {
  switch ($r.rc) {
    10 { return 'repository non trovato: disco scollegato o NAS non raggiungibile?' }
    11 { return 'repository occupato da un''altra operazione' }
    12 { return 'password del repository sbagliata' }
  }
  $l = "$($r.lines | Select-Object -Last 1)"
  try { $j = $l | ConvertFrom-Json; if ($j.message) { $l = $j.message } elseif ($j.error.message) { $l = $j.error.message } } catch {}
  ($l -replace '\s+', ' ').Trim()
}
function Assert-Restic($r, [string]$what) { if ($r.rc -ne 0) { throw "$what`: $(Get-ResticError $r)" } }
function Assert-Repo($repo) {
  if (-not $repo.password) { throw "il repository $($repo.id) non ha una password in Backrest" }
  # restic ritenta per molti minuti in silenzio: su dischi e NAS si controlla prima
  $uri = Expand-Secret $repo.uri
  if ($uri -match '^(\\\\|[A-Za-z]:[\\/])' -and -not (Test-Path -LiteralPath (Join-Path $uri 'config'))) { throw "$uri non raggiungibile: disco scollegato, NAS spento o credenziali rifiutate" }
}

function Save-Config($c) {
  New-Item -ItemType Directory -Force (Split-Path $config) | Out-Null
  $tmp = "$config.cachywin"
  [IO.File]::WriteAllText($tmp, ($c | ConvertTo-Json -Depth 20), [Text.UTF8Encoding]::new($false))
  if (Test-Path $config) { [IO.File]::Replace($tmp, $config, "$config.prima-di-cachywin") } else { [IO.File]::Move($tmp, $config) }
}
# Dopo un accesso rifiutato Windows ignora per un po' le credenziali aggiunte con cmdkey: la mappatura le usa e le verifica subito,
# cmdkey le conserva per il task
function Connect-Nas([string]$dest) {
  $server, $share = $dest.Split('\')[2, 3]
  $user = $env:NAS_USER; $pw = $env:NAS_PASSWORD
  if (-not $pw) {
    Write-Host "Accesso a $server`: le credenziali restano nel Gestore credenziali di Windows."
    $user = Read-Host 'Utente del NAS'
    $pw = [Net.NetworkCredential]::new('', (Read-Host 'Password del NAS' -AsSecureString)).Password
  }
  try { New-SmbMapping -RemotePath "\\$server\$share" -UserName $user -Password $pw -ErrorAction Stop | Out-Null } catch { throw "accesso a \\$server\$share non riuscito: $("$($_.Exception.Message)".Trim())" }
  & cmdkey.exe "/add:$server" "/user:$user" ("/pass:" + $pw.Replace('"', '\"')) | Out-Null
}
function Initialize-Files {
  if (-not (Test-Path $restic)) { Confirm-App 'backrest' 'Backrest' }
  if (Get-Process backrest -EA SilentlyContinue) {
    & $control --backrest-stop --quiet | Out-Null
    for ($i = 0; $i -lt 30 -and (Get-Process backrest -EA SilentlyContinue); $i++) { Start-Sleep 1 }
    if (Get-Process backrest -EA SilentlyContinue) { throw 'Backrest e'' acceso e sta lavorando: riprovare quando ha finito' }
  }
  $c = Read-Config
  $dest = $Destination
  $keep = $false
  if (@($c.plans | Where-Object { $_ }).Count -and -not $dest) {
    $list = @($c.repos | ForEach-Object { Hide-Login $_.uri }) -join ', '
    "Backrest ha gia' un piano di backup verso $list."
    $keep = -not $Pause -or (Read-Host 'Usarlo cosi'' com''e''? [S/n]') -notmatch '^[nN]'
  }
  if (-not $keep) {
    if (-not $dest) {
      ''; 'Dove salvare le copie? Esempi:  \\NAS\backup\pc   oppure   E:\Backup'
      '(per SFTP, S3, B2 o altri servizi: creare repository e piano in Backrest, poi rilanciare questa procedura)'
      $dest = (Read-Host 'Destinazione').Trim('" ')
    }
    if ($dest -notmatch '^(\\\\[^\\]+\\[^\\]+|[A-Za-z]:\\)') { throw 'indicare una condivisione \\server\cartella o un percorso completo come E:\Backup' }
    if ((Test-SystemDisk $dest) -and -not $AllowSameDisk) { throw 'la destinazione e'' sullo stesso disco di Windows: se il disco si rompe si perde anche il backup. Usare un altro disco o un NAS.' }
    if ($dest -like '\\*' -and ($Pause -or $env:NAS_PASSWORD) -and -not (Test-Path (($dest.Split('\')[0..3]) -join '\'))) { Connect-Nas $dest }
    New-Item -ItemType Directory -Force $dest -EA SilentlyContinue | Out-Null
    if (-not (Test-Path $dest)) { throw "destinazione non raggiungibile: $dest" }
    $new = -not (Test-Path (Join-Path $dest 'config'))
    if ($new -and (Get-ChildItem $dest -Force | Select-Object -First 1)) { throw "$dest contiene gia' altri file: indicare una cartella vuota o nuova" }
    $pw = $env:RESTIC_PASSWORD
    if (-not $pw) {
      if ($new) { ''; 'Scegli la password che cifra il backup. SENZA QUESTA PASSWORD IL BACKUP NON SI PUO'' LEGGERE: conservala fuori da questo PC.' }
      $pw = [Net.NetworkCredential]::new('', (Read-Host 'Password' -AsSecureString)).Password
      if ($new -and [Net.NetworkCredential]::new('', (Read-Host 'Ripeti la password' -AsSecureString)).Password -cne $pw) { throw 'le due password sono diverse' }
    }
    if ($new -and $pw.Length -lt 8) { throw 'password troppo corta (almeno 8 caratteri)' }
    $off = @{ disabled = $true }
    $repo = [pscustomobject]@{ id = $repoId; uri = $dest.Replace('${', '$${'); guid = ''; password = $pw.Replace('${', '$${'); autoUnlock = $true
      prunePolicy = @{ schedule = $off; maxUnusedPercent = 25 }; checkPolicy = @{ schedule = $off; readDataSubsetPercent = 5 } }
    if ($new) { Assert-Restic (Invoke-Restic $repo @('init')) 'creazione del repository' }
    $r = Invoke-Restic $repo @('cat', 'config', '--quiet'); Assert-Restic $r 'apertura del repository'
    $repo.guid = (($r.lines -join "`n") | ConvertFrom-Json).id
    $plan = [pscustomobject]@{ id = $planId; repo = $repoId; paths = @($env:USERPROFILE); iexcludes = @(Get-Excludes); schedule = $off
      retention = @{ policyTimeBucketed = @{ keepLastN = 10; daily = 14; weekly = 8; monthly = 12; yearly = 2 } } }
    if (-not $c) { $c = [pscustomobject]@{ version = 7; modno = 0; instance = ($env:COMPUTERNAME -replace '[^A-Za-z0-9_.-]', '-'); auth = @{ disabled = $true } } }
    $c | Add-Member -Force repos @(@($c.repos | Where-Object { $_ -and $_.id -ne $repoId }) + $repo)
    $c | Add-Member -Force plans @(@($c.plans | Where-Object { $_ -and $_.id -ne $planId }) + $plan)
    $c | Add-Member -Force modno ([int]$c.modno + 1)
    Save-Config $c
  }
  $a = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$PSCommandPath`" -RunFiles"
  $t = New-ScheduledTaskTrigger -Daily -At 12:30pm
  $set = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Hours 12) -Priority 7
  $who = New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Highest
  Register-ScheduledTask -TaskName $taskFiles -Action $a -Trigger $t -Settings $set -Principal $who -Description 'CachyWin: copia giornaliera dei file con restic (docs/BACKUP.md)' -Force | Out-Null
  $s = Read-State
  $s.files.configured = $true; $s.files.lastPrune = ''; $s.files.lastCheck = (Get-Date).ToString('s')
  Set-Destination $s $c; Update-Files $s; Save-State $s
  "Backup dei file configurato verso $($s.files.destination), ogni giorno alle 12:30 (o appena possibile)."
}
function Hide-Login([string]$uri) { $uri -replace '//[^/@]+@', '//' }
function Set-Destination($s, $c) { $s.files.destination = @($c.plans | ForEach-Object { $_.repo } | Select-Object -Unique | ForEach-Object { $id = $_; ($c.repos | Where-Object id -eq $id).uri } | ForEach-Object { Hide-Login $_ }) -join ', ' }
function Test-Due([string]$last, [int]$days) { try { ((Get-Date) - [datetime]$last).TotalDays -ge $days } catch { $true } }
# Un piano: copia, poi scarto delle versioni vecchie secondo la sua conservazione
function Backup-Plan($c, $plan) {
  $repo = $c.repos | Where-Object id -eq $plan.repo
  if (-not $repo) { throw "il piano $($plan.id) usa un repository che non esiste piu'" }
  Assert-Repo $repo
  if ($repo.autoUnlock) { $null = Invoke-Restic $repo @('unlock') }   # toglie solo i blocchi di processi morti
  $argv = @('backup', '--json', '--use-fs-snapshot', '--exclude-caches', '--retry-lock=10m', "--tag=plan:$($plan.id)", "--tag=created-by:$($c.instance)")
  $argv += @($plan.excludes | Where-Object { $_ } | ForEach-Object { "--exclude=$_" }) + @($plan.iexcludes | Where-Object { $_ } | ForEach-Object { "--iexclude=$_" })
  $argv += @(Get-Flags $plan.backup_flags "piano $($plan.id)" | Where-Object { $_ -ne '--use-fs-snapshot' })
  if ($plan.skipIfUnchanged) { $argv += '--skip-if-unchanged' }
  $r = Invoke-Restic $repo ($argv + '--' + @($plan.paths))
  if ($r.rc -notin 0, 3) { throw (Get-ResticError $r) }
  $j = @($r.lines | Where-Object { $_ -like '{*' } | ForEach-Object { try { $_ | ConvertFrom-Json } catch {} })
  $sum = $j | Where-Object message_type -eq 'summary' | Select-Object -Last 1
  $k = $plan.retention.policyTimeBucketed
  $keep = @(if ($plan.retention.policyKeepLastN) { "--keep-last=$($plan.retention.policyKeepLastN)" }
    if ($k) { foreach ($p in @(, ('keepLastN', 'last')) + @('hourly', 'daily', 'weekly', 'monthly', 'yearly' | ForEach-Object { , ($_, $_) })) { if ($k.($p[0]) -gt 0) { "--keep-$($p[1])=$($k.($p[0]))" } } })
  if ($keep) { Assert-Restic (Invoke-Restic $repo (@('forget', '--retry-lock=10m', '--group-by=', "--tag=plan:$($plan.id),created-by:$($c.instance)") + $keep)) 'pulizia delle versioni vecchie' }
  $bad = @($j | Where-Object message_type -eq 'error')
  [pscustomobject]@{ skipped = $(if ($r.rc -eq 3) { [math]::Max(1, $bad.Count) } else { 0 }); first = $(if ($bad[0].item) { $bad[0].item } elseif ($bad) { $bad[0].error.message } else { ($r.lines | Where-Object { $_ -notlike '{*' } | Select-Object -First 1) }); added = [double]$sum.data_added; files = [int]$sum.total_files_processed }
}
function Start-Files {
  if (-not (Test-Path $restic)) { throw 'restic non e'' installato' }
  $c = Read-Config
  $plans = @($c.plans | Where-Object { $_ })
  if (-not $plans) { throw 'nessun piano di backup: premere Configura' }
  $s = Read-State
  $err = @(); $skipped = 0; $first = ''; $added = 0; $files = 0
  foreach ($p in $plans) {
    try { $x = Backup-Plan $c $p; $skipped += $x.skipped; $added += $x.added; $files += $x.files; if (-not $first) { $first = $x.first } } catch { $err += "$($p.id): $($_.Exception.Message)" }
  }
  # spazio recuperato ogni settimana, integrita' controllata ogni mese (il 5% dei dati riletto a rotazione casuale)
  foreach ($job in @(@{ k = 'lastPrune'; d = 7; a = @('prune', '--max-unused=25%'); w = 'recupero spazio' }, @{ k = 'lastCheck'; d = 30; a = @('check', '--read-data-subset=5%'); w = 'controllo integrita''' })) {
    if ($err -or -not (Test-Due $s.files[$job.k] $job.d)) { continue }
    try {
      foreach ($id in @($plans.repo | Select-Object -Unique)) { Assert-Restic (Invoke-Restic ($c.repos | Where-Object id -eq $id) ($job.a + '--retry-lock=10m')) $job.w }
      $s.files[$job.k] = (Get-Date).ToString('s')
    } catch { $err += $_.Exception.Message }
  }
  $s.files.lastRun = (Get-Date).ToString('s')
  $s.files.lastStatus = if ($err) { 'failed' } elseif ($skipped) { 'warning' } else { 'ok' }
  $s.files.lastError = if ($err) { $err -join '; ' } elseif ($skipped) { "$skipped file saltati, per esempio $first" } else { '' }
  Set-Destination $s $c; Update-Files $s; Save-State $s
  if ($err) { throw "backup dei file non riuscito: $($s.files.lastError)" }
  "Backup dei file completato: $files file, $([math]::Round($added / 1MB, 1)) MB nuovi$(if ($skipped) { ", $skipped file saltati" })."
}
function Get-Plan {
  $c = Read-Config
  $p = @($c.plans | Where-Object id -eq $planId) + @($c.plans) | Where-Object { $_ } | Select-Object -First 1
  if (-not $p) { throw 'nessun piano di backup: premere Configura' }
  $p, ($c.repos | Where-Object id -eq $p.repo), $c.instance
}
function Restore-Files {
  if (-not $To) { throw 'indicare -To <cartella vuota>' }
  if ((Test-Path $To) -and (Get-ChildItem $To -Force | Select-Object -First 1)) { throw "$To non e' vuota: scegliere una cartella nuova, poi copiare i file che servono" }
  $plan, $repo, $instance = Get-Plan
  Assert-Repo $repo
  $id = if ($Snapshot) { $Snapshot } else { 'latest' }
  # con una sola cartella nel piano si ripristina il suo contenuto, non C\Users\...
  $src = if (@($plan.paths).Count -eq 1) { "$id`:/" + (@($plan.paths)[0] -replace '^([A-Za-z]):', '$1' -replace '\\', '/').TrimEnd('/') } else { $id }
  $argv = @('restore', $src, "--target=$To") + $(if (-not $Snapshot) { "--tag=plan:$($plan.id),created-by:$instance" })
  Assert-Restic (Invoke-Restic $repo $argv) 'ripristino'
  "Copia $id ripristinata in $To."
}
function Test-Files {
  $plan, $repo, $null = Get-Plan
  Assert-Repo $repo
  Assert-Restic (Invoke-Restic $repo @('check', '--read-data', '--retry-lock=10m')) 'controllo integrita'''
  $s = Read-State; $s.files.lastCheck = (Get-Date).ToString('s'); Update-Files $s; Save-State $s
  "Repository integro: riletti tutti i dati di $(Hide-Login $repo.uri)."
}
# Backrest acceso a richiesta. Il task senza privilegi serve quando il collegamento parte da un programma elevato.
function Register-Backrest {
  $a = New-ScheduledTaskAction -Execute $control -Argument '--backrest --limited'
  $set = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances Parallel -ExecutionTimeLimit ([TimeSpan]::Zero) -Priority 7
  $who = New-ScheduledTaskPrincipal -GroupId 'S-1-5-32-545' -RunLevel Limited
  Register-ScheduledTask -TaskName 'CachyWin-Backrest' -Action $a -Settings $set -Principal $who -Description 'CachyWin: apre Backrest a richiesta, senza privilegi elevati (docs/BACKUP.md)' -Force | Out-Null
  $sh = New-Object -ComObject WScript.Shell
  $menu = [Environment]::GetFolderPath('CommonPrograms'); $desk = [Environment]::GetFolderPath('CommonDesktopDirectory')
  foreach ($x in @(@("$desk\Backrest Backup.lnk", '--backrest'), @("$menu\Backrest Backup.lnk", '--backrest'), @("$menu\Backrest Stop.lnk", '--backrest-stop'))) {
    $l = $sh.CreateShortcut($x[0]); $l.TargetPath = $control; $l.Arguments = $x[1]; $l.IconLocation = "$env:SystemRoot\System32\sdcpl.dll,0"
    $l.Description = 'Copie dei file: si accende solo quando serve'; $l.Save()
  }
  'Collegamenti "Backrest Backup" e "Backrest Stop" creati.'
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
  elseif ($CheckFiles) { Test-Files }
  elseif ($RestoreFiles) { Restore-Files }
  elseif ($SetupBackrest) { Register-Backrest }
  elseif ($SetupImage) { Initialize-Image }
  elseif ($RunImage) { Start-Image }
  elseif ($RecoveryMedia) { New-RecoveryMedia }
  else { $s = Read-State; Update-Image $s; Update-Files $s; Save-State $s; $s | ConvertTo-Json -Depth 4 }
} catch { "ERRORE: $($_.Exception.Message)"; $rc = 1 }
if ($Pause) { $null = Read-Host 'Premi Invio per chiudere' }
exit $rc
