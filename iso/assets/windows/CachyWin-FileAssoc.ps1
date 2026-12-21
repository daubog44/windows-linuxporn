# CachyWin v39 - lightweight default apps + file associations (machine-wide, every user)
# Called by V30-AutoSetup (-Install, first logon) and CachyWin-Maintenance (weekly re-assert).
# Writes C:\ProgramData\CachyWin\fileassoc-last.json (read by cachywin-control).
#
# Why: LTSC + ReviOS removed notepad.exe and the legacy Windows Media Player, but .txt still pointed at the
# missing `txtfile` handler and .mp4/.mkv/.mp3/.flac at WMP11.AssocFile.* -> double-click did nothing.
#   text  : Lite XL (C + Lua, 2.4 MB, ~9 MB private, 0% CPU idle) tuned as an everyday notepad; Zed when missing.
#           No Notepad / Notepad++ of any kind is installed or shimmed (v39).
#   code  : Zed stays the default for source files (.rs .py .js .ts .toml .json .ps1 .sh .yml .md).
#   image : Oculante (Rust).     media: MPC-HC (native, LAV, no telemetry) when shipped.
#   web/pdf: Helium entries of the existing HeliumDefaultAssoc.xml are merged, not replaced.
# Associations are applied through the DefaultAssociationsConfiguration policy (the only supported way to
# set UserChoice for every user); ProgIds live in HKLM so they resolve for any account.
param([switch]$Install)
$ErrorActionPreference = 'Continue'
$root = 'C:\ProgramData\CachyWin'
New-Item -ItemType Directory -Force -Path $root | Out-Null
$res = [ordered]@{ version = '39.0'; at = (Get-Date).ToString('o'); text = ''; code = ''; image = ''; media = ''; policy = ''; associations = 0; notes = @() }
$apps = 'C:\Installers\Apps'

# 1) Offline installs (only when the payload is in the ISO)
if ($Install) {
  $lxzip = Get-ChildItem $apps -Filter 'lite-xl-*-windows-x86_64.zip' -EA SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 1
  if ($lxzip -and -not (Test-Path 'C:\Program Files\LiteXL\lite-xl.exe')) {
    try {
      $tmp = Join-Path $env:WINDIR 'Temp\cw-litexl'
      Remove-Item $tmp -Recurse -Force -EA SilentlyContinue
      Expand-Archive -Path $lxzip.FullName -DestinationPath $tmp -Force -EA Stop
      $inner = Get-ChildItem $tmp -Recurse -Filter 'lite-xl.exe' | Select-Object -First 1
      New-Item -ItemType Directory -Force -Path 'C:\Program Files\LiteXL' | Out-Null
      Copy-Item "$($inner.DirectoryName)\*" 'C:\Program Files\LiteXL\' -Recurse -Force
      Remove-Item $tmp -Recurse -Force -EA SilentlyContinue
    } catch { $res.notes += "Lite XL ERR: $($_.Exception.Message)" }
  }
  $mpc = Get-ChildItem $apps -Filter 'MPC-HC.*.x64.exe' -EA SilentlyContinue | Select-Object -First 1
  if ($mpc -and -not (Test-Path 'C:\Program Files\MPC-HC\mpc-hc64.exe')) {
    $p = Start-Process $mpc.FullName -ArgumentList '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP- /NOICONS' -PassThru -WindowStyle Hidden
    if ($p -and -not $p.WaitForExit(120000)) { try { $p.Kill() } catch {}; $res.notes += 'MPC-HC installer timeout' }
  }
}

$lxExe = 'C:\Program Files\LiteXL\lite-xl.exe'
$mpcExe = 'C:\Program Files\MPC-HC\mpc-hc64.exe'
$ocExe = 'C:\Program Files\Oculante\oculante.exe'
$zedExp = '%LOCALAPPDATA%\Programs\Zed\Zed.exe'
$zedAny = @(Get-ChildItem 'C:\Users\*\AppData\Local\Programs\Zed\Zed.exe' -EA SilentlyContinue).Count -gt 0

function Set-ProgId([string]$id, [string]$cmd, [string]$icon, [string]$friendly) {
  $k = "HKLM:\SOFTWARE\Classes\$id"
  New-Item -Path "$k\shell\open\command" -Force | Out-Null
  Set-ItemProperty -Path $k -Name '(default)' -Value $friendly
  New-ItemProperty -Path "$k\shell\open\command" -Name '(default)' -Value $cmd -PropertyType ExpandString -Force | Out-Null
  New-Item -Path "$k\DefaultIcon" -Force | Out-Null
  New-ItemProperty -Path "$k\DefaultIcon" -Name '(default)' -Value $icon -PropertyType ExpandString -Force | Out-Null
}

$map = [ordered]@{}
# 2) Text editor
$textExe = $null
if (Test-Path $lxExe) {
  $textExe = $lxExe
  Set-ProgId 'CachyWin.Text' "`"$lxExe`" `"%1`"" "`"$lxExe`",0" 'Text Document'
  $res.text = 'Lite XL'
  New-Item -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\lite-xl.exe' -Force | Out-Null
  Set-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\lite-xl.exe' -Name '(default)' -Value $lxExe
} elseif ($zedAny) {
  Set-ProgId 'CachyWin.Text' "`"$zedExp`" `"%1`"" "`"$zedExp`",0" 'Text Document'
  $res.text = 'Zed (Lite XL not shipped)'
}
if ($res.text) {
  foreach ($e in '.txt', '.log', '.ini', '.cfg', '.conf', '.csv', '.nfo', '.reg', '.inf', '.bat', '.cmd') { $map[$e] = 'CachyWin.Text' }
  # Repair the classic handlers so "Edit" verbs (.bat/.reg/.inf) and Open-With fallbacks work again.
  $tcmd = if ($textExe) { "`"$textExe`" `"%1`"" } else { "`"$zedExp`" `"%1`"" }
  foreach ($cls in 'txtfile\shell\open\command', 'batfile\shell\edit\command', 'cmdfile\shell\edit\command', 'regfile\shell\edit\command', 'inffile\shell\open\command') {
    $k = "HKLM:\SOFTWARE\Classes\$cls"
    New-Item -Path $k -Force | Out-Null
    New-ItemProperty -Path $k -Name '(default)' -Value $tcmd -PropertyType ExpandString -Force | Out-Null
  }
}
# 3) Code -> Zed
if ($zedAny) {
  Set-ProgId 'CachyWin.Code' "`"$zedExp`" `"%1`"" "`"$zedExp`",0" 'Source File'
  foreach ($e in '.md', '.json', '.toml', '.yml', '.yaml', '.ps1', '.psm1', '.rs', '.py', '.js', '.ts', '.sh', '.lua', '.xml', '.c', '.h', '.cpp', '.go') { $map[$e] = 'CachyWin.Code' }
  $res.code = 'Zed'
}
# 4) Images -> Oculante
if (Test-Path $ocExe) {
  Set-ProgId 'CachyWin.Image' "`"$ocExe`" `"%1`"" "`"$ocExe`",0" 'Image'
  foreach ($e in '.png', '.jpg', '.jpeg', '.bmp', '.gif', '.avif', '.ico', '.tif', '.tiff', '.heic', '.jxl', '.tga', '.qoi') { $map[$e] = 'CachyWin.Image' }
  $res.image = 'Oculante'
}
# 5) Audio/Video -> MPC-HC
if (Test-Path $mpcExe) {
  Set-ProgId 'CachyWin.Media' "`"$mpcExe`" `"%1`"" "`"$mpcExe`",0" 'Media File'
  foreach ($e in '.mp4', '.mkv', '.webm', '.avi', '.mov', '.wmv', '.m4v', '.ts', '.m2ts', '.flv', '.3gp', '.mpg', '.mpeg',
                 '.mp3', '.flac', '.wav', '.ogg', '.opus', '.m4a', '.aac', '.wma', '.alac', '.ape', '.m3u', '.m3u8') { $map[$e] = 'CachyWin.Media' }
  $res.media = 'MPC-HC'
} else { $res.notes += 'no media player shipped: media associations left unchanged' }

# 6) Merge with the Helium entries and point the policy at the merged XML
$polKey = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'
$cur = (Get-ItemProperty $polKey -EA SilentlyContinue).DefaultAssociationsConfiguration
$xmlOut = Join-Path $root 'DefaultAssoc.xml'
$entries = [ordered]@{}
foreach ($src in @($cur, 'C:\Windows\System32\HeliumDefaultAssoc.xml') | Select-Object -Unique) {
  if ($src -and (Test-Path $src) -and $src -ne $xmlOut) {
    try { foreach ($a in ([xml](Get-Content $src -Raw)).DefaultAssociations.Association) { $entries[$a.Identifier] = @($a.ProgId, $a.ApplicationName) } } catch { $res.notes += "xml $src : $($_.Exception.Message)" }
  }
}
if ((Test-Path $xmlOut) -and $cur -eq $xmlOut) {
  # keep foreign entries (e.g. Helium) that are already in our merged file
  try { foreach ($a in ([xml](Get-Content $xmlOut -Raw)).DefaultAssociations.Association) { if ($a.ProgId -notlike 'CachyWin.*' -and -not $entries.Contains($a.Identifier)) { $entries[$a.Identifier] = @($a.ProgId, $a.ApplicationName) } } } catch {}
}
foreach ($k in $map.Keys) { $entries[$k] = @($map[$k], 'CachyWin') }
# v39: machine-wide fallback (HKCR) for extensions with no handler at all (ReviOS stripped .txt & co.): used before
# the policy is applied at first logon and by 'assoc'/cmd start. Existing third-party handlers are left alone.
foreach ($k in $map.Keys) {
  $ek = "HKLM:\SOFTWARE\Classes\$k"
  $cur0 = (Get-ItemProperty $ek -EA SilentlyContinue).'(default)'
  if (-not $cur0 -or $cur0 -like 'CachyWin.*' -or -not (Test-Path "HKLM:\SOFTWARE\Classes\$cur0")) { New-Item -Path $ek -Force | Out-Null; Set-ItemProperty -Path $ek -Name '(default)' -Value $map[$k] }
}
$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine('<?xml version="1.0" encoding="UTF-8"?>')
[void]$sb.AppendLine('<DefaultAssociations>')
foreach ($k in $entries.Keys) {
  $v = $entries[$k]
  [void]$sb.AppendLine(('  <Association Identifier="{0}" ProgId="{1}" ApplicationName="{2}" />' -f [Security.SecurityElement]::Escape($k), [Security.SecurityElement]::Escape($v[0]), [Security.SecurityElement]::Escape($v[1])))
}
[void]$sb.AppendLine('</DefaultAssociations>')
Set-Content -Path $xmlOut -Value $sb.ToString() -Encoding UTF8 -Force
New-Item -Path $polKey -Force | Out-Null
Set-ItemProperty -Path $polKey -Name DefaultAssociationsConfiguration -Value $xmlOut -Type String -Force
$res.policy = $xmlOut; $res.associations = $entries.Count

try { $res | ConvertTo-Json -Depth 4 | Set-Content -Path (Join-Path $root 'fileassoc-last.json') -Encoding UTF8 -Force } catch {}
$res
