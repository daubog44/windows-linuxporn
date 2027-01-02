# CachyWin - RAM delle app incluse quando sono aperte (docs/APP_RAM.md). Sola lettura: apre l'app, aspetta, somma i processi, la chiude.
#   app-ram.ps1                       tutte le app note che trova installate
#   app-ram.ps1 -Exe C:\x\app.exe     una sola; -Arguments per provare un flag
#   -Seconds 25                       attesa prima della lettura
# Un'app gia' aperta si salta: chiuderla potrebbe far perdere lavoro. "privata" = memoria che l'app toglie agli altri; il working set conta due volte le DLL.
param([string]$Exe, [string]$Arguments = '', [int]$Seconds = 25, [string]$Out = '')
$pf = $env:ProgramFiles; $la = $env:LOCALAPPDATA
$list = if ($Exe) { @($Exe) } else {
  "$pf\Obsidian\Obsidian.exe", "$pf\LosslessCut\LosslessCut.exe", "$pf\Upscayl\Upscayl.exe", "$pf\UniGetUI\UniGetUI.exe", "$la\Programs\Zed\Zed.exe", "$pf\WezTerm\wezterm-gui.exe",
  "$pf\RustyFiles\rustyfiles.exe", "$pf\Oculante\oculante.exe", "$pf\PDFgear\PDFLauncher.exe", "$pf\Filee\Filee.exe", "$pf\LocalSend\localsend_app.exe", "$pf\RustDesk\rustdesk.exe", "$pf\Text-Grab\Text-Grab.exe"
}
function Get-Tree([int]$root) {
  $all = Get-CimInstance Win32_Process -Property ProcessId, ParentProcessId, PrivatePageCount, WorkingSetSize, Name
  $ids = @($root); do { $n = $ids.Count; $ids = @($ids) + @($all | Where-Object { $_.ParentProcessId -in $ids -and $_.ProcessId -notin $ids } | ForEach-Object ProcessId) } while ($ids.Count -gt $n)
  @($all | Where-Object { $_.ProcessId -in $ids })
}
$rows = foreach ($f in $list) {
  if (-not (Test-Path $f)) { if ($Exe) { throw "manca $f" }; continue }
  $name = [IO.Path]::GetFileNameWithoutExtension($f)
  if (Get-Process $name -EA SilentlyContinue) { Write-Warning "$name e' gia' aperto: saltato"; continue }
  $a = @{ FilePath = $f; PassThru = $true }; if ($Arguments) { $a.ArgumentList = $Arguments }
  $p = Start-Process @a; Start-Sleep $Seconds
  $t = @(Get-Tree $p.Id)
  [pscustomobject]@{ app = $name; processi = $t.Count; privataMB = [math]::Round(($t | Measure-Object PrivatePageCount -Sum).Sum / 1MB); workingSetMB = [math]::Round(($t | Measure-Object WorkingSetSize -Sum).Sum / 1MB)
    nota = $(if ($p.HasExited) { 'il primo processo e'' uscito: valore parziale' } else { $Arguments }) }
  $null = $p.CloseMainWindow(); if (-not $p.WaitForExit(5000)) { foreach ($x in $t) { Stop-Process -Id $x.ProcessId -Force -EA SilentlyContinue } }
}
$rows | Format-Table -AutoSize
if ($Out) { $rows | ConvertTo-Json | Set-Content $Out -Encoding UTF8 }
