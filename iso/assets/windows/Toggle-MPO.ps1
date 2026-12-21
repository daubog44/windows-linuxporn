param(
  [ValidateSet('Status','Disable','Enable')]
  [string]$Mode = 'Status'
)

$dwmPath = 'HKLM:\SOFTWARE\Microsoft\Windows\Dwm'
if (-not (Test-Path $dwmPath)) { New-Item -Path $dwmPath -Force | Out-Null }

switch ($Mode) {
  'Disable' {
    New-ItemProperty -Path $dwmPath -Name 'OverlayTestMode' -Value 5 -PropertyType DWord -Force | Out-Null
    Write-Output 'MPO (Multi-Plane Overlay) DISABLED (OverlayTestMode=5). Reboot to apply.'
  }
  'Enable' {
    Remove-ItemProperty -Path $dwmPath -Name 'OverlayTestMode' -Force -ErrorAction SilentlyContinue
    Write-Output 'MPO (Multi-Plane Overlay) ENABLED (default). Reboot to apply.'
  }
  'Status' {
    $v = (Get-ItemProperty -Path $dwmPath -Name 'OverlayTestMode' -ErrorAction SilentlyContinue).OverlayTestMode
    if ($v -eq 5) {
      Write-Output 'MPO Status: DISABLED (OverlayTestMode=5)'
    } else {
      Write-Output 'MPO Status: ENABLED (default Windows scanout)'
    }
  }
}
