# CachyWin v43 - dotfiles: la configurazione di WezTerm, Zed, Starship, GlazeWM, Smooth, PowerShell, RustyFiles, Filee e Claude Code.
#   -Status                        quali file sono originali, modificati o mancanti
#   -Apply [-Only wezterm,zed]     rimette quelli di CachyWin; prima salva una copia di cio' che cambia
#   -Restore [<copia>]             torna alla copia piu' recente (o a quella indicata); -List le elenca
#   -Export <cartella>             copia i file dell'utente, pronti per un repository git personale
#   -Import <cartella>             usa i file di una cartella fatta con -Export; prima salva una copia
# Copie: %LOCALAPPDATA%\CachyWin\dotfiles-backup\<data>. Ripetuto senza differenze non fa niente. Senza amministratore.
# Accessi, chiavi e cronologia (per esempio ~\.claude\.credentials.json, gh, ssh) non sono nell'elenco: non si copiano mai.
param([switch]$Status, [switch]$Apply, [string[]]$Only, [switch]$Restore, [Parameter(Position = 0)][string]$Name, [switch]$List, [string]$Export, [string]$Import)
$ErrorActionPreference = 'Stop'
$src = Join-Path $PSScriptRoot 'appconfig'
$root = $env:USERPROFILE
$copies = Join-Path $env:LOCALAPPDATA 'CachyWin\dotfiles-backup'
$map = @((Get-Content "$src\files.json" -Raw -Encoding UTF8 | ConvertFrom-Json).files)
$map += Get-ChildItem "$src\claude" -Recurse -File | ForEach-Object { $r = $_.FullName.Substring("$src\claude\".Length); [pscustomobject]@{ app = 'claude'; from = "claude\$r"; to = ".claude\$r" } }
if ($Only) {
  $Only = $Only -split ','; $unknown = $Only | Where-Object { $_ -notin $map.app }
  if ($unknown) { "ERRORE: '$unknown' non c'e'. Scegliere fra: $(($map.app | Select-Object -Unique) -join ', ')"; exit 1 }
  $map = @($map | Where-Object app -in $Only)
}
function Same([string]$a, [string]$b) { (Test-Path -LiteralPath $a) -and (Test-Path -LiteralPath $b) -and (Get-FileHash -LiteralPath $a).Hash -eq (Get-FileHash -LiteralPath $b).Hash }
function Put([string]$from, [string]$to) { $null = New-Item -ItemType Directory -Force (Split-Path $to); Copy-Item -LiteralPath $from $to -Force }
# Copia i file che stanno per cambiare. Quelli che non esistevano si annotano, cosi' il ritorno li toglie
function Save-Copy($files) {
  $dir = Join-Path $copies (Get-Date -Format 'yyyy-MM-dd_HHmmss'); $new = @()
  $null = New-Item -ItemType Directory -Force $dir
  foreach ($f in $files) { $p = Join-Path $root $f.to; if (Test-Path -LiteralPath $p) { Put $p (Join-Path "$dir\files" $f.to) } else { $new += $f.to } }
  [ordered]@{ at = (Get-Date).ToString('s'); added = $new } | ConvertTo-Json | Set-Content "$dir\copy.json" -Encoding UTF8
  Split-Path $dir -Leaf
}
# Il tema attivo riscrive i colori nei file appena rimessi, poi Smooth e GlazeWM rileggono
function Update-Theme { $t = Join-Path $env:LOCALAPPDATA 'CachyWin\theme.json'; if (Test-Path $t) { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\CachyWin-Theme.ps1" -Apply $t | Select-Object -Last 1 } }
function Use-Folder([string]$from, [scriptblock]$path) {
  $todo = @($map | Where-Object { $s = Join-Path $from (& $path $_); (Test-Path -LiteralPath $s) -and -not (Same $s (Join-Path $root $_.to)) })
  if (-not $todo) { return 'Niente da cambiare'; }
  $id = Save-Copy $todo
  foreach ($f in $todo) { Put (Join-Path $from (& $path $f)) (Join-Path $root $f.to) }
  Update-Theme
  "$($todo.Count) file aggiornati ($(($todo.app | Select-Object -Unique) -join ', ')); copia di prima: $id"
}
try {
  if ($Apply) { Use-Folder $src { $args[0].from }; exit 0 }
  if ($Import) { Use-Folder (Resolve-Path -LiteralPath $Import).ProviderPath { $args[0].to }; exit 0 }
  if ($Export) {
    $n = 0; $to = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Export)
    foreach ($f in $map) { $p = Join-Path $root $f.to; if (Test-Path -LiteralPath $p) { Put $p (Join-Path $to $f.to); $n++ } }
    "$n file copiati in $to"; exit 0
  }
  $have = @(Get-ChildItem $copies -Directory -EA SilentlyContinue | Where-Object { Test-Path "$($_.FullName)\copy.json" } | Sort-Object Name -Descending)
  if ($List) { $have | ForEach-Object { "  $($_.Name)  $(@(Get-ChildItem "$($_.FullName)\files" -Recurse -File -EA SilentlyContinue).Count) file" }; "$($have.Count) copie"; exit 0 }
  if ($Restore) {
    $c = if ($Name) { $have | Where-Object Name -eq $Name } else { $have | Select-Object -First 1 }
    if (-not $c) { throw 'nessuna copia da ripristinare' }
    $files = "$($c.FullName)\files"
    if (Test-Path $files) { Get-ChildItem $files -Recurse -File | ForEach-Object { Put $_.FullName (Join-Path $root $_.FullName.Substring($files.Length + 1)) } }
    foreach ($r in @((Get-Content "$($c.FullName)\copy.json" -Raw | ConvertFrom-Json).added)) { if ($r -and $r -in $map.to) { Remove-Item -LiteralPath (Join-Path $root $r) -Force -EA SilentlyContinue } }
    Remove-Item -LiteralPath $c.FullName -Recurse -Force
    Update-Theme
    "Ripristinata la copia $($c.Name)"; exit 0
  }
  $n = @{ originale = 0; modificato = 0; manca = 0 }
  foreach ($g in $map | Group-Object app) {
    $s = $g.Group | ForEach-Object { $p = Join-Path $root $_.to; $k = if (-not (Test-Path -LiteralPath $p)) { 'manca' } elseif (Same (Join-Path $src $_.from) $p) { 'originale' } else { 'modificato' }; $n[$k]++; $k }
    "  $($g.Name.PadRight(11)) $((($s | Group-Object | ForEach-Object { "$($_.Name) $($_.Count)" }) -join ', '))"
  }
  "Dotfiles: $($n.originale) originali, $($n.modificato) modificati (anche dal tema), $($n.manca) mancanti"
} catch { "ERRORE: $($_.Exception.Message)"; exit 1 }
