# CachyWin Golden Image - eseguito DENTRO la VM golden (Audit Mode, dopo convergenza e --verify FAIL=0).
# Pulisce, poi lancia sysprep /generalize /oobe /shutdown.
$ErrorActionPreference = 'Continue'
Write-Host "=== CachyWin golden capture: preparazione sysprep ==="
# Pulizia artefatti di build/test (mai dentro l'immagine golden)
foreach ($d in @('C:\build_gpui','C:\ReviOS','C:\Installers','C:\Drivers_Extra','C:\Licenses','C:\Dev','C:\Windows\Temp\pkg')) {
  if (Test-Path $d) { Remove-Item $d -Recurse -Force -ErrorAction SilentlyContinue }
}
Get-ChildItem 'C:\Windows\Temp' -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
Get-ChildItem 'C:\Users\Administrator\AppData\Local\Temp' -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item 'C:\Windows\Logs\V3*-AutoSetup.log','C:\Windows\Logs\V3*-PostBootFinalize.log' -Force -ErrorAction SilentlyContinue
# Il CachyWin Control Center deve esistere e passare il verify prima del generalize
$verify = 'C:\Program Files\CachyWin\cachywin-control.exe'
if (Test-Path $verify) { & $verify --verify; if ($LASTEXITCODE -ne 0) { Write-Warning 'verify FAIL!=0: il golden potrebbe non essere pulito' } }
# Sysprep generalize (rimuove SID/PnP; al prossimo boot OOBE/unattend dell'ISO riprende il controllo)
$sysprep = Join-Path $env:WINDIR 'System32\Sysprep\sysprep.exe'
if (-not (Test-Path $sysprep)) { $sysprep = 'C:\Windows\System32\Sysprep\sysprep.exe' }
Start-Process -FilePath $sysprep -ArgumentList '/generalize /oobe /shutdown /quiet' -Wait
Write-Host 'Sysprep avviato: la VM si spegne. Ora eseguire golden/capture-wim.sh su Proxmox.'
