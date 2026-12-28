# CachyWin v45 - Scoop per utente (niente amministratore), offline da un bundle o, se manca, online. docs/STORE.md
#   -Install [-From <dir>]   installa Scoop + i bucket main ed extras per l'utente corrente
#   -Status  [-Json]         stato: installato, bucket, quanti manifest (app) disponibili
# Scoop vive in %USERPROFILE%\scoop (nessun file di sistema, nessuna elevazione). UniGetUI lo vede da solo
# quando "scoop" e' nel PATH. Installare un'app con Scoop richiede comunque la rete (come ogni gestore).
param([switch]$Install, [switch]$Status, [string]$From = "$env:ProgramFiles\CachyWin\scoop", [switch]$Json)
$ErrorActionPreference = 'Stop'
$scoop = Join-Path $env:USERPROFILE 'scoop'
$core = Join-Path $scoop 'apps\scoop\current'
$shims = Join-Path $scoop 'shims'

function Test-ScoopInstalled { Test-Path (Join-Path $core 'bin\scoop.ps1') }

# Estrae un archivio GitHub (<repo>-master/...) dentro $dest, togliendo la cartella radice
function Expand-Into([string]$zip, [string]$dest) {
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $tmp = Join-Path $env:TEMP ('scoop-' + [guid]::NewGuid().ToString('N'))
  [System.IO.Compression.ZipFile]::ExtractToDirectory($zip, $tmp)
  $root = Get-ChildItem $tmp -Directory | Select-Object -First 1
  $null = New-Item -ItemType Directory -Force (Split-Path $dest)
  if (Test-Path $dest) { Remove-Item $dest -Recurse -Force }
  Move-Item $root.FullName $dest
  Remove-Item $tmp -Recurse -Force -EA SilentlyContinue
}

function Add-UserPath([string]$dir) {
  $p = [Environment]::GetEnvironmentVariable('Path', 'User')
  if (($p -split ';') -notcontains $dir) { [Environment]::SetEnvironmentVariable('Path', $(if ($p) { "$p;$dir" } else { $dir }), 'User') }
  if (($env:Path -split ';') -notcontains $dir) { $env:Path = "$env:Path;$dir" }
}

# scoop.cmd + scoop.ps1 nei shims, come li crea l'installer ufficiale (puntano al core)
function New-ScoopShim {
  $null = New-Item -ItemType Directory -Force $shims
  Set-Content -LiteralPath (Join-Path $shims 'scoop.cmd') -Encoding Ascii -Value @('@echo off', 'powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\apps\scoop\current\bin\scoop.ps1" %*')
  Set-Content -LiteralPath (Join-Path $shims 'scoop.ps1') -Encoding UTF8 -Value '& "$PSScriptRoot\..\apps\scoop\current\bin\scoop.ps1" @args'
}

function Install-Offline {
  $c = Join-Path $From 'scoop-core.zip'
  if (-not (Test-Path $c)) { return $false }
  Expand-Into $c $core
  foreach ($b in @(@{ z = 'scoop-main.zip'; n = 'main' }, @{ z = 'scoop-extras.zip'; n = 'extras' })) {
    $zp = Join-Path $From $b.z
    if (Test-Path $zp) { Expand-Into $zp (Join-Path $scoop "buckets\$($b.n)") }
  }
  New-ScoopShim
  $true
}

function Install-Online {
  # ripiego: installer ufficiale (serve rete), mai come amministratore
  $env:SCOOP = $scoop
  Invoke-RestMethod -Uri 'https://get.scoop.sh' | Invoke-Expression
  foreach ($b in 'main', 'extras') { try { & (Join-Path $shims 'scoop.ps1') bucket add $b } catch { } }
}

try {
  if ($Install) {
    if (-not (Test-ScoopInstalled)) {
      [Environment]::SetEnvironmentVariable('SCOOP', $scoop, 'User'); $env:SCOOP = $scoop
      if (-not (Install-Offline)) { Install-Online }
    }
    Add-UserPath $shims
    if (-not (Test-ScoopInstalled)) { throw 'Scoop non risulta installato dopo il tentativo (offline: bundle assente; online: rete assente?)' }
    $bk = @(Get-ChildItem (Join-Path $scoop 'buckets') -Directory -EA SilentlyContinue | ForEach-Object Name)
    "Scoop pronto in $scoop (bucket: $($bk -join ', ')). Apri un nuovo terminale e prova: scoop search 7zip"
    exit 0
  }
  $bk = @(Get-ChildItem (Join-Path $scoop 'buckets') -Directory -EA SilentlyContinue | ForEach-Object Name)
  $man = @(Get-ChildItem (Join-Path $scoop 'buckets') -Recurse -Filter *.json -EA SilentlyContinue).Count
  $s = [ordered]@{ installed = [bool](Test-ScoopInstalled); dir = $scoop; buckets = $bk; manifests = $man; inPath = (($env:Path -split ';') -contains $shims) }
  if ($Json) { $s | ConvertTo-Json; exit 0 }
  "Scoop: $(if ($s.installed) { 'installato' } else { 'non installato' }); bucket: $($bk -join ', '); manifest: $man"
  exit 0
} catch { "ERRORE: $($_.Exception.Message)"; exit 1 }
