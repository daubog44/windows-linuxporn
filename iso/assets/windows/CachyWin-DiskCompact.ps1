# CachyWin v40 - LZX compression (compact /exe:lzx, WOF) of static application folders. Files stay normal files: Windows
# expands them on read, and a program that updates itself simply writes its new files uncompressed (compressed again by the
# weekly maintenance). Never touched: Windows\ and WinSxS (CompactOS + servicing own them), ProgramData, user documents,
# databases, virtual disks. C:\Windows\Installer was measured too: ratio 1.0, not worth it.
#   -MaxSeconds  stop waiting after this long (what is left is done by the next run)
#   -Undo        expand everything again (golden/capture-golden.ps1: a WIM must hold plain files)
param([int]$MaxSeconds = 240, [switch]$Undo)
$ErrorActionPreference = 'Continue'
$start = Get-Date
# the browser-based apps and the converters go last: many files, less urgent
$dirs = @('WSL', 'WezTerm', 'Oculante', 'DigUp', 'CachyWin', 'topbar', 'rs-search', 'rust-settings', 'winrust-disk', 'photoview', 'wintools', 'debloat', 'purge',
  'Argus', 'RustyFiles', 'Smooth', 'Starship', 'Syncthing', 'Krokiet', 'FluentCleaner', 'Text-Grab', 'LocalSend', 'RustDesk', 'UniGetUI', 'PDFgear',
  'LosslessCut', 'Filee', 'Obsidian', 'Upscayl' | ForEach-Object { "C:\Program Files\$_" })
foreach ($u in Get-ChildItem 'C:\Users' -Directory -EA SilentlyContinue) {
  $dirs += (Join-Path $u.FullName 'AppData\Local\Programs\Zed'), (Join-Path $u.FullName 'AppData\Local\imput\Helium\Application')
}
$dirs += 'C:\Program Files (x86)\Microsoft\EdgeWebView'   # biggest number of files: last
$dirs = @($dirs | Where-Object { Test-Path $_ })
$free0 = (Get-PSDrive C).Free
$queue = [Collections.Queue]::new($dirs)
$running = @(); $done = 0; $slots = [math]::Max(1, [math]::Min(4, [Environment]::ProcessorCount - 1))
$deadline = $start.AddSeconds($MaxSeconds)
while (($queue.Count -or $running.Count) -and (Get-Date) -lt $deadline) {
  while ($queue.Count -and $running.Count -lt $slots) {
    $verb = if ($Undo) { '/u' } else { '/c' }
    $p = Start-Process compact.exe -ArgumentList "$verb /s:`"$($queue.Dequeue())`" /a /i /q /exe:lzx" -PassThru -WindowStyle Hidden
    try { $p.PriorityClass = 'BelowNormal' } catch {}
    $running += $p
  }
  Start-Sleep -Milliseconds 500
  $done += @($running | Where-Object HasExited).Count
  $running = @($running | Where-Object { -not $_.HasExited })
}
# interrupted in the middle of a folder: safe, compact replaces one file at a time
$left = $queue.Count + $running.Count
$running | ForEach-Object { try { $_.Kill() } catch {} }
$res = [pscustomobject][ordered]@{
  version = '40.0'; at = (Get-Date).ToString('o'); mode = $(if ($Undo) { 'undo' } else { 'compress' })
  folders = $dirs.Count; done = $done; left = $left
  gainedMB = [math]::Round(((Get-PSDrive C).Free - $free0) / 1MB); durationSec = [int]((Get-Date) - $start).TotalSeconds
}
New-Item -ItemType Directory -Force 'C:\ProgramData\CachyWin' | Out-Null
$res | ConvertTo-Json | Set-Content 'C:\ProgramData\CachyWin\diskcompact-last.json' -Encoding UTF8
$res
