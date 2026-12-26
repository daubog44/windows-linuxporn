# CachyWin v41 - App Store a richiesta: scarica dal sito ufficiale, verifica SHA256 e dimensione, installa in silenzio.
#   -List                     catalogo e stato
#   -Install <id> [-From d]   -From: cartella o condivisione con l'installer gia' scaricato (uso offline)
#   -Open <id>                sito ufficiale
# Catalogo: appstore-catalog.json accanto allo script, aggiornato dall'updater firmato. L'ultima riga e' il riassunto.
param([switch]$List, [string]$Install, [string]$Open, [string]$From)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$apps = (Get-Content (Join-Path $PSScriptRoot 'appstore-catalog.json') -Raw -Encoding UTF8 | ConvertFrom-Json).apps
function Test-Installed($a) { [bool](@($a.detect) | Where-Object { $_ -and (Test-Path ([Environment]::ExpandEnvironmentVariables($_))) }) }
function Get-App([string]$id) { $a = $apps | Where-Object id -eq $id; if (-not $a) { throw "'$id' non e' nel catalogo" }; $a }
function Stop-WithError([string]$m) { Write-Output "ERRORE: $m"; exit 1 }

try {
  if ($Open) { $u = (Get-App $Open).homepage; if ($u -notlike 'https://*') { throw 'indirizzo non valido' }; Start-Process $u; "Aperto $u"; exit 0 }
  if ($Install) {
    $a = Get-App $Install
    if ($a.docOnly) { throw "$($a.name): solo documentazione, vedi $($a.homepage)" }
    if (Test-Installed $a) { "$($a.name) e' gia' installato"; exit 0 }
    $me = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    if (-not $me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'serve un amministratore (Riavvia come Admin)' }
    # sotto Program Files: un utente normale non puo' cambiare l'installer fra la verifica e l'avvio
    $dir = Join-Path $PSScriptRoot 'downloads'
    New-Item -ItemType Directory -Force $dir | Out-Null
    $file = Join-Path $dir $a.file
    try {
      if ($From) { Copy-Item (Join-Path $From $a.file) $file -Force }
      else {
        "Download di $($a.name) ($([math]::Round($a.size / 1MB)) MB)..."
        & "$env:WINDIR\System32\curl.exe" -q -fsSL --proto '=https' --retry 3 --connect-timeout 15 --speed-limit 1000 --speed-time 60 -o $file -- $a.url
        if ($LASTEXITCODE -ne 0) { throw "download non riuscito (curl $LASTEXITCODE)" }
      }
      $h = (Get-FileHash $file -Algorithm SHA256).Hash
      if ((Get-Item $file).Length -ne $a.size -or $h -ne $a.sha256) { throw "SHA256 diverso dal catalogo ($h): il produttore ha cambiato il file o il download e' alterato. Non installato." }
      if ($a.install -eq 'msi') { $p = Start-Process msiexec.exe -ArgumentList "/i `"$file`" $($a.args)" -PassThru -WindowStyle Hidden }
      else { $p = Start-Process $file -ArgumentList $a.args -PassThru -WindowStyle Hidden }
      $null = $p.Handle   # senza, ExitCode resta vuoto
      if (-not $p.WaitForExit(1800000)) { throw 'installazione oltre 30 minuti: interrotta l''attesa' }
      $rc = $p.ExitCode
    } finally { Remove-Item $dir -Recurse -Force -EA SilentlyContinue }
    if (@($a.okCodes) -contains $rc) { "$($a.name) $($a.version) installato"; exit 0 }
    if (@($a.rebootCodes) -contains $rc) {
      if (Test-Installed $a) { "$($a.name) installato: riavviare il PC per completare"; exit 0 }
      "$($a.name): installati i prerequisiti, riavviare il PC e ripetere l'installazione"; exit 0
    }
    throw "l'installer ha restituito il codice $rc"
  }
  $apps | ForEach-Object { [pscustomobject]@{ Id = $_.id; Nome = $_.name; Versione = $_.version; Licenza = $_.license; Installato = (Test-Installed $_) } } | Format-Table -AutoSize | Out-String -Width 160
} catch { Stop-WithError $_.Exception.Message }
