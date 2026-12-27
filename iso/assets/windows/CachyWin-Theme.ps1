# CachyWin v43 - temi della scrivania: un preset colora insieme Smooth, GlazeWM, Windows, sfondo, WezTerm, Zed e Orbit.
#   -Apply <id|file>            applica; -Only smooth,windows... per farlo solo su alcune parti
#   -List                       temi disponibili (quello attivo ha l'asterisco)
#   -FromWallpaper [immagine]   ricava i colori dallo sfondo attuale (o da un'immagine) e applica il tema "Dal mio sfondo"
#   -Save <nome>                salva come tema lo stato attuale (accento, sfondo, barra, bordi)
#   -Export <id> -To <file>     tema in un file solo, con lo sfondo dentro
#   -Import <file>              aggiunge un tema esportato
#   -Delete <id>                solo i temi dell'utente
# Temi del sistema: themes\ accanto allo script; dell'utente: %LOCALAPPDATA%\CachyWin\themes. Attivo: ...\CachyWin\theme.json.
# Cambia solo le chiavi del tema: il resto dei file di configurazione resta com'e'. Senza permessi di amministratore.
param([string]$Apply, [string[]]$Only, [switch]$List, [string]$Save, [string]$Export, [string]$To, [string]$Import, [string]$Delete, [switch]$FromWallpaper, [Parameter(Position = 0)][string]$Image)
$ErrorActionPreference = 'Stop'
$sys = Join-Path $PSScriptRoot 'themes'
$wall = Join-Path $PSScriptRoot 'wallpapers'
$own = Join-Path $env:LOCALAPPDATA 'CachyWin\themes'
$active = Join-Path $env:LOCALAPPDATA 'CachyWin\theme.json'
$parts = 'windows', 'wallpaper', 'smooth', 'glazewm', 'wezterm', 'zed', 'starship'
$f = @{
  smooth = Join-Path $env:LOCALAPPDATA 'Smooth\config.toml'; glazewm = Join-Path $env:USERPROFILE '.glzr\glazewm\config.yaml'
  wezterm = Join-Path $env:USERPROFILE '.wezterm.lua'; zed = Join-Path $env:APPDATA 'Zed\settings.json'; starship = Join-Path $env:USERPROFILE '.config\starship.toml'
}
function Read-Text($p) { [IO.File]::ReadAllText($p) }
function Write-Text($p, [string]$t) { [IO.File]::WriteAllText($p, $t, (New-Object Text.UTF8Encoding $false)) }
function Read-Theme([string]$p) {
  $t = Read-Text $p | ConvertFrom-Json
  # un tema puo' venire da un'altra persona: si accettano solo i valori previsti, perche' finiscono in file di configurazione
  if ("$($t.id)" -notmatch '^[a-z0-9][a-z0-9-]{0,40}$') { throw 'tema non valido: id' }
  if ("$($t.accent)" -notmatch '^#[0-9a-fA-F]{6}$') { throw 'tema non valido: accent' }
  foreach ($c in $t.background, $t.starship.first, $t.starship.second) { if ($c -and $c -notmatch '^#[0-9a-fA-F]{6}$') { throw "tema non valido: colore $c" } }
  foreach ($n in $t.wezterm.scheme, $t.zed.dark, $t.zed.light) { if ($n -and $n -notmatch '^[\w .()+-]{1,60}$') { throw "tema non valido: $n" } }
  if ($t.smooth.glass -and $t.smooth.glass -notin 'live', 'wallpaper', 'solid') { throw 'tema non valido: glass' }
  if ($t.wezterm.backdrop -and $t.wezterm.backdrop -notin 'Auto', 'Disable', 'Acrylic', 'Mica', 'Tabbed') { throw 'tema non valido: backdrop' }
  $t
}
function Find-Theme([string]$id) {
  foreach ($d in $own, $sys) { $p = Join-Path $d "$id.json"; if ($id -match '^[a-z0-9-]+$' -and (Test-Path $p)) { return $p } }
  if ($id -like '*.json' -and (Test-Path -LiteralPath $id)) { return $id }
  throw "tema '$id' non trovato"
}
function Get-Wallpaper($t) {
  if (-not $t.wallpaper) { return }
  foreach ($d in $own, $wall) { $p = Join-Path $d (Split-Path $t.wallpaper -Leaf); if (Test-Path -LiteralPath $p) { return $p } }
  if (Test-Path -LiteralPath $t.wallpaper) { $t.wallpaper }
}
function Num($v, [double]$lo, [double]$hi) { ([math]::Min($hi, [math]::Max($lo, [double]$v))).ToString([Globalization.CultureInfo]::InvariantCulture) }
# Sostituisce il valore di una riga "chiave = valore" gia' presente; se manca non aggiunge niente
function Set-Line([string]$text, [string]$pattern, [string]$value) { [regex]::Replace($text, "(?m)^($pattern)[^\r\n]*", { param($m) $m.Groups[1].Value + $value }.GetNewClosure()) }
function Edit-File([string]$path, [scriptblock]$edit) {
  if (-not (Test-Path $path)) { return $false }
  $a = Read-Text $path; $b = & $edit $a
  if ($b -ne $a) { Write-Text $path $b }
  $true
}
Add-Type -Namespace Cw -Name Ui -MemberDefinition @'
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern bool SystemParametersInfoW(uint a, uint b, string c, uint d);
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr SendMessageTimeoutW(IntPtr h, uint m, IntPtr w, string l, uint f, uint t, out IntPtr r);
'@
function Set-Windows($t) {
  $p = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'; $d = 'HKCU:\Software\Microsoft\Windows\DWM'
  $x = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent'
  foreach ($k in $p, $d, $x) { if (-not (Test-Path $k)) { $null = New-Item $k -Force } }
  $light = [int](-not $t.dark)
  Set-ItemProperty $p AppsUseLightTheme $light -Type DWord; Set-ItemProperty $p SystemUsesLightTheme $light -Type DWord
  Set-ItemProperty $p EnableTransparency ([int][bool]$t.transparency) -Type DWord; Set-ItemProperty $p ColorPrevalence 0 -Type DWord
  $rgb = 1, 3, 5 | ForEach-Object { [Convert]::ToInt32($t.accent.Substring($_, 2), 16) }
  $abgr = [BitConverter]::ToInt32([byte[]]($rgb[0], $rgb[1], $rgb[2], 255), 0); $argb = [BitConverter]::ToInt32([byte[]]($rgb[2], $rgb[1], $rgb[0], 196), 0)
  # tavolozza di Windows: tre toni chiari, l'accento, tre scuri, un complementare
  $pal = foreach ($m in 0.6, 0.4, 0.2, 0, -0.2, -0.4, -0.6, 0) { foreach ($c in $rgb) { [byte][math]::Round($(if ($m -ge 0) { $c + (255 - $c) * $m } else { $c * (1 + $m) })) }; [byte]255 }
  Set-ItemProperty $x AccentPalette ([byte[]]$pal) -Type Binary
  Set-ItemProperty $x AccentColorMenu $abgr -Type DWord; Set-ItemProperty $x StartColorMenu $abgr -Type DWord
  Set-ItemProperty $d AccentColor $abgr -Type DWord; Set-ItemProperty $d ColorizationColor $argb -Type DWord; Set-ItemProperty $d ColorizationAfterglow $argb -Type DWord
  $r = [IntPtr]::Zero; $null = [Cw.Ui]::SendMessageTimeoutW([IntPtr]0xffff, 0x1A, [IntPtr]::Zero, 'ImmersiveColorSet', 2, 2000, [ref]$r)
}
function Invoke-Part([string]$part, $t) {
  switch ($part) {
    'windows' { Set-Windows $t }
    'wallpaper' {
      $w = Get-Wallpaper $t; if (-not $w) { return 'nessuno sfondo' }
      Set-ItemProperty 'HKCU:\Control Panel\Desktop' WallpaperStyle '10'; Set-ItemProperty 'HKCU:\Control Panel\Desktop' TileWallpaper '0'
      if (-not [Cw.Ui]::SystemParametersInfoW(20, 0, (Resolve-Path -LiteralPath $w).ProviderPath, 3)) { throw 'sfondo rifiutato da Windows' }
    }
    'smooth' {
      $ok = Edit-File $f.smooth { param($s)
        $s = Set-Line $s 'theme\s*=\s*' $(if ($t.dark) { '"dark"' } else { '"light"' })
        $s = Set-Line $s 'accent\s*=\s*' "`"$($t.accent)`""
        if ($t.smooth.glass) { $s = Set-Line $s 'glass\s*=\s*' "`"$($t.smooth.glass)`"" }
        if ($null -ne $t.smooth.tint) { $s = Set-Line $s 'tint\s*=\s*' (Num $t.smooth.tint 0 0.95) }
        $s }
      if (-not $ok) { return 'non configurato' }
      # legge il file solo all'avvio: cachywin-shell lo fa ripartire subito
      $sm = Get-Process smooth -EA SilentlyContinue | Where-Object SessionId -eq (Get-Process -Id $PID).SessionId
      # la nota dice alla shell che non e' un crash: senza, qualche tema di fila la farebbe passare a Explorer
      if ($sm) { Write-Text (Join-Path $env:LOCALAPPDATA 'CachyWin\smooth-reload') ''; $sm | Stop-Process -Force; if (-not (Get-Process cachywin-shell -EA SilentlyContinue)) { Start-Process $sm[0].Path } }
    }
    'glazewm' {
      $ok = Edit-File $f.glazewm { param($s)
        $s = [regex]::Replace($s, "(focused_window:\s+border:\s+enabled: )\w+(\s+color: ')#[0-9a-fA-F]{6}", { param($m) $m.Groups[1].Value + $(if ($t.glazewm.border -eq $false) { 'false' } else { 'true' }) + $m.Groups[2].Value + $t.accent }.GetNewClosure())
        if ($null -ne $t.glazewm.gap) { $g = [int]$t.glazewm.gap; $s = Set-Line $s "\s+(?:inner_gap|top|right|bottom|left): " "'$([math]::Min(40, [math]::Max(0, $g)))px'" }
        $s }
      if (-not $ok) { return 'non configurato' }
      $cli = 'C:\Program Files\glzr.io\GlazeWM\cli\glazewm.exe'
      if ((Get-Process glazewm -EA SilentlyContinue) -and (Test-Path $cli)) {
        # Start-Process (non "& $cli") con timeout: la CLI glazewm puo' restare appesa a connettersi
        # all'IPC del WM se questo non e' ancora pronto (al primo avvio golden glazewm e' gia' attivo e
        # il reload non tornava, bloccando l'intero tema -> theme.json mai scritto a riga ~132 e AutoSetup
        # appeso sulla pipe del figlio -> finalizer mai armato). In piu' col call operator la CLI
        # erediterebbe lo stdout del tema (la pipe di AutoSetup), tenendola aperta finche' vive.
        $gp = Start-Process -FilePath $cli -ArgumentList 'command', 'wm-reload-config' -WindowStyle Hidden -PassThru
        if (-not $gp.WaitForExit(5000)) { try { $gp.Kill() } catch {} }
      }
    }
    'wezterm' {
      if (-not (Edit-File $f.wezterm { param($s)
        if ($t.wezterm.scheme) { $s = Set-Line $s 'config\.color_scheme = ' "'$($t.wezterm.scheme)'" }
        $s = Set-Line $s 'config\.colors = ' "{ background = '$($t.background)', cursor_bg = '$($t.accent)', cursor_border = '$($t.accent)' }"
        if ($t.wezterm.opacity) { $s = Set-Line $s 'config\.window_background_opacity = ' (Num $t.wezterm.opacity 0.3 1) }
        Set-Line $s 'config\.win32_system_backdrop = ' "'$(if ($t.wezterm.backdrop) { $t.wezterm.backdrop } else { 'Auto' })'" })) { return 'non configurato' }
    }
    'zed' {
      if (-not (Edit-File $f.zed { param($s)
        if ($t.zed.dark) { $s = [regex]::Replace($s, '("theme":\s*\{[^}]*"dark":\s*")[^"]*', { param($m) $m.Groups[1].Value + $t.zed.dark }.GetNewClosure()) }
        if ($t.zed.light) { $s = [regex]::Replace($s, '("theme":\s*\{[^}]*"light":\s*")[^"]*', { param($m) $m.Groups[1].Value + $t.zed.light }.GetNewClosure()) }
        $s })) { return 'non configurato' }
    }
    'starship' {
      if (-not (Edit-File $f.starship { param($s)
        $s = Set-Line $s 'teal\s*=\s*' "`"$(if ($t.starship.first) { $t.starship.first } else { $t.accent })`""
        if ($t.starship.second) { $s = Set-Line $s 'blue\s*=\s*' "`"$($t.starship.second)`"" }
        $s })) { return 'non configurato' }
    }
  }
}
function ConvertTo-Hex([double]$h, [double]$s, [double]$l) {   # HSL (0-360, 0-1, 0-1) -> #rrggbb
  $a = $s * [math]::Min($l, 1 - $l)
  '#' + ((0, 8, 4 | ForEach-Object { $k = ($_ + $h / 30) % 12; [int][math]::Round(255 * ($l - $a * [math]::Max(-1, [math]::Min([math]::Min($k - 3, 9 - $k), 1)))) } | ForEach-Object { $_.ToString('x2') }) -join '')
}
function Get-Luma([string]$c) { $v = 1, 3, 5 | ForEach-Object { $x = [Convert]::ToInt32($c.Substring($_, 2), 16) / 255; if ($x -le 0.03928) { $x / 12.92 } else { [math]::Pow(($x + 0.055) / 1.055, 2.4) } }; 0.2126 * $v[0] + 0.7152 * $v[1] + 0.0722 * $v[2] }
# Colori da un'immagine: la tinta che pesa di piu' (saturazione per area) diventa l'accento, schiarita finche' si legge bene sullo
# sfondo scuro (contrasto 5:1); la seconda tinta lontana almeno 40 gradi va al prompt. Si calcola una volta, senza processi accesi.
function Get-Palette([string]$file) {
  Add-Type -AssemblyName System.Drawing
  $img = [Drawing.Image]::FromFile($file); $b = New-Object Drawing.Bitmap 48, 27
  try { $g = [Drawing.Graphics]::FromImage($b); $g.InterpolationMode = 'HighQualityBilinear'; $g.DrawImage($img, 0, 0, 48, 27); $g.Dispose() } finally { $img.Dispose() }
  $w = New-Object 'double[]' 24; $sat = New-Object 'double[]' 24; $vx = New-Object 'double[]' 24; $vy = New-Object 'double[]' 24; $all = 0.0
  for ($y = 0; $y -lt 27; $y++) { for ($x = 0; $x -lt 48; $x++) {
    $c = $b.GetPixel($x, $y); $s = $c.GetSaturation(); $l = $c.GetBrightness(); $k = $s * (1 - [math]::Abs(2 * $l - 1)) + 0.0001
    $i = [int][math]::Floor($c.GetHue() / 15) % 24; $w[$i] += $k; $sat[$i] += $s * $k; $all += $k; $q = $c.GetHue() * [math]::PI / 180; $vx[$i] += $k * [math]::Cos($q); $vy[$i] += $k * [math]::Sin($q)
  } }
  $b.Dispose()
  # somma con le tinte vicine: una sfumatura non si divide in due
  $n = 0..23 | ForEach-Object { $w[$_] + 0.6 * ($w[($_ + 1) % 24] + $w[($_ + 23) % 24]) }
  $first = 0..23 | Sort-Object { - $n[$_] } | Select-Object -First 1
  $second = 0..23 | Where-Object { $d = [math]::Abs($_ - $first); [math]::Min($d, 24 - $d) -ge 3 } | Sort-Object { - $n[$_] } | Select-Object -First 1
  $gray = $all / (48 * 27) -lt 0.03   # immagine quasi in bianco e nero
  $hue = { param($i) $a = $i, (($i + 1) % 24), (($i + 23) % 24); $x = 0.0; $y = 0.0; foreach ($j in $a) { $x += $vx[$j]; $y += $vy[$j] }; ([math]::Atan2($y, $x) * 180 / [math]::PI + 360) % 360 }
  $h1 = & $hue $first; $h2 = if ($n[$second] -gt 0.08 * $all) { & $hue $second } else { ($h1 + 45) % 360 }
  $sa = if ($gray) { 0.0 } else { [math]::Max(0.6, [math]::Min(0.88, 1.15 * $sat[$first] / $w[$first])) }
  $bg = ConvertTo-Hex $h1 ([math]::Min(0.32, $sa * 0.5)) 0.085
  $up = { param($h, $s) $l = 0.62; do { $c = ConvertTo-Hex $h $s $l; $ok = ((Get-Luma $c) + 0.05) / ((Get-Luma $bg) + 0.05) -ge 5; $l += 0.03 } until ($ok -or $l -gt 0.9); $c }
  [pscustomobject]@{ background = $bg; first = & $up $h1 $sa; second = & $up $h2 $sa }
}
try {
  $null = New-Item -ItemType Directory -Force $own
  if ($FromWallpaper) {
    $w = if ($Image) { (Resolve-Path -LiteralPath $Image).ProviderPath } else { (Get-ItemProperty 'HKCU:\Control Panel\Desktop').WallPaper }
    if (-not $w -or -not (Test-Path -LiteralPath $w)) { throw 'nessuno sfondo da cui prendere i colori' }
    $ext = [IO.Path]::GetExtension($w).ToLowerInvariant(); if ($ext -notin '.jpg', '.jpeg', '.png', '.bmp') { throw 'lo sfondo deve essere jpg, png o bmp' }
    $c = Get-Palette $w
    $t = Read-Theme (Join-Path $sys 'fluent-vetro.json')
    $t.id = 'dal-mio-sfondo'; $t.name = 'Dal mio sfondo'; $t.description = 'Colori ricavati dallo sfondo'
    $t.accent = $c.first; $t.background = $c.background; $t.starship.first = $c.first; $t.starship.second = $c.second
    if ((Split-Path $w) -eq $wall) { $t.wallpaper = Split-Path $w -Leaf }
    else { $t.wallpaper = "dal-mio-sfondo$ext"; $dst = Join-Path $own $t.wallpaper; if ($w -ne $dst) { Copy-Item -LiteralPath $w $dst -Force } }
    Write-Text (Join-Path $own 'dal-mio-sfondo.json') ($t | ConvertTo-Json -Depth 5)
    $Apply = 'dal-mio-sfondo'
  }
  if ($Apply) {
    $t = Read-Theme (Find-Theme $Apply)
    $bad = @(); $notes = @()
    foreach ($p in $parts) {
      if ($Only -and $p -notin ($Only -split ',')) { continue }
      try { $n = Invoke-Part $p $t; if ($n) { $notes += "${p}: $n" } } catch { $bad += "${p}: $($_.Exception.Message)" }
    }
    Write-Text $active ($t | ConvertTo-Json -Depth 5)
    $notes + $bad | ForEach-Object { "  $_" }
    if ($bad) { "ERRORE: tema $($t.name) applicato solo in parte"; exit 1 }
    "Tema $($t.name) applicato"; exit 0
  }
  if ($Save) {
    $id = ($Save.ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-'); if (-not $id) { throw 'nome non valido' }
    if (Test-Path (Join-Path $sys "$id.json")) { throw "'$Save' e' un tema di sistema: scegliere un altro nome" }
    $t = Read-Theme $(if (Test-Path $active) { $active } else { Join-Path $sys 'fluent-vetro.json' })
    $t.id = $id; $t.name = $Save
    $t.description = 'Tema personale'
    $c = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\DWM' -EA SilentlyContinue).AccentColor
    if ($null -ne $c) { $b = [BitConverter]::GetBytes([int64]$c); $t.accent = '#{0:x2}{1:x2}{2:x2}' -f $b[0], $b[1], $b[2] }
    $pz = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -EA SilentlyContinue
    if ($pz) { $t.dark = $pz.AppsUseLightTheme -eq 0; $t.transparency = $pz.EnableTransparency -eq 1 }
    if (Test-Path $f.smooth) {
      $s = Read-Text $f.smooth
      if ($s -match '(?m)^glass\s*=\s*"(\w+)"') { $t.smooth.glass = $Matches[1] }; if ($s -match '(?m)^tint\s*=\s*([\d.]+)') { $t.smooth.tint = [double]::Parse($Matches[1], [Globalization.CultureInfo]::InvariantCulture) }
    }
    if ((Test-Path $f.glazewm) -and (Read-Text $f.glazewm) -match "inner_gap: '(\d+)px'") { $t.glazewm.gap = [int]$Matches[1] }
    $w = (Get-ItemProperty 'HKCU:\Control Panel\Desktop').WallPaper
    if ($w -and (Test-Path -LiteralPath $w)) {
      if ((Split-Path $w) -eq $wall) { $t.wallpaper = Split-Path $w -Leaf }
      else { $t.wallpaper = "$id$([IO.Path]::GetExtension($w))"; $dst = Join-Path $own $t.wallpaper; if ($w -ne $dst) { Copy-Item -LiteralPath $w $dst -Force } }
    }
    Write-Text (Join-Path $own "$id.json") ($t | ConvertTo-Json -Depth 5)
    "Tema $Save salvato"; exit 0
  }
  if ($Export) {
    if (-not $To) { throw 'indicare il file con -To' }
    $t = Read-Theme (Find-Theme $Export); $w = Get-Wallpaper $t
    if ($w) { $t | Add-Member -Force wallpaperData ([Convert]::ToBase64String([IO.File]::ReadAllBytes($w))) }
    Write-Text $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($To) ($t | ConvertTo-Json -Depth 5)
    "Tema $($t.name) esportato in $To"; exit 0
  }
  if ($Import) {
    $t = Read-Theme (Resolve-Path -LiteralPath $Import).ProviderPath
    if (Test-Path (Join-Path $sys "$($t.id).json")) { $t.id = "$($t.id)-importato" }
    if ($t.wallpaperData) {
      $ext = [IO.Path]::GetExtension("$($t.wallpaper)"); if ($ext -notin '.jpg', '.jpeg', '.png', '.bmp') { throw 'sfondo di tipo non ammesso' }
      $t.wallpaper = "$($t.id)$ext"
      [IO.File]::WriteAllBytes((Join-Path $own $t.wallpaper), [Convert]::FromBase64String($t.wallpaperData)); $t.PSObject.Properties.Remove('wallpaperData')
    } else { $t.wallpaper = Split-Path "$($t.wallpaper)" -Leaf }   # nessun percorso scelto da altri
    Write-Text (Join-Path $own "$($t.id).json") ($t | ConvertTo-Json -Depth 5)
    "Tema $($t.name) importato ($($t.id))"; exit 0
  }
  if ($Delete) {
    $p = Join-Path $own "$Delete.json"; if ($Delete -notmatch '^[a-z0-9-]+$' -or -not (Test-Path $p)) { throw 'si possono togliere solo i temi dell''utente' }
    $w = Join-Path $own (Split-Path "$((Read-Theme $p).wallpaper)" -Leaf); Remove-Item -LiteralPath $p; if ((Split-Path $w -Leaf) -like "$Delete.*" -and (Test-Path -LiteralPath $w)) { Remove-Item -LiteralPath $w }
    "Tema $Delete eliminato"; exit 0
  }
  $now = if (Test-Path $active) { (Read-Text $active | ConvertFrom-Json).id }
  foreach ($d in $sys, $own) { Get-ChildItem $d -Filter *.json -EA SilentlyContinue | ForEach-Object { try { $t = Read-Theme $_.FullName; "$(if ($t.id -eq $now) { '*' } else { ' ' }) $($t.id.PadRight(22)) $($t.name) - $($t.description)" } catch { "  $($_.Name): $($_.Exception.Message)" } } }
} catch { "ERRORE: $($_.Exception.Message)"; exit 1 }
