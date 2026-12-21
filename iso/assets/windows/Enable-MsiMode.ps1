$ErrorActionPreference = 'SilentlyContinue'
$LogDir  = 'C:\Windows\Logs'
$LogFile = Join-Path $LogDir 'V31-MsiMode.log'
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null

function W($m) { "$([datetime]::Now.ToString('yyyy-MM-dd HH:mm:ss')) $m" | Out-File -FilePath $LogFile -Append -Encoding ASCII }

# Target device ClassGUIDs: Display, SCSI/NVMe Storage, Network, USB
$TargetClasses = @(
  '{4d36e968-e325-11ce-bfc1-08002be10318}',
  '{4d36e97b-e325-11ce-bfc1-08002be10318}',
  '{4d36e972-e325-11ce-bfc1-08002be10318}',
  '{36fc9e60-c465-11cf-8056-444553540000}'
)
$HighPriorityClasses = @(
  '{4d36e968-e325-11ce-bfc1-08002be10318}',
  '{4d36e97b-e325-11ce-bfc1-08002be10318}'
)

W "=== Enable-MsiMode START ==="
$count = 0
$pciRoot = 'HKLM:\SYSTEM\CurrentControlSet\Enum\PCI'
Get-ChildItem -Path $pciRoot -EA 0 | ForEach-Object {
  Get-ChildItem -Path $_.PSPath -EA 0 | ForEach-Object {
    $devKey = $_
    $props = Get-ItemProperty -Path $devKey.PSPath -EA 0
    $cls = if ($props.ClassGUID) { $props.ClassGUID.ToString().ToLower() } else { '' }
    if ($TargetClasses -contains $cls) {
      $msiPath = Join-Path $devKey.PSPath 'Device Parameters\Interrupt Management\MessageSignaledInterruptProperties'
      if (Test-Path $msiPath) {
        $desc = $props.DeviceDesc
        if (-not $desc) { $desc = $devKey.PSChildName }
        New-ItemProperty -Path $msiPath -Name 'MSISupported' -Value 1 -PropertyType DWord -Force | Out-Null
        $prioNote = ''
        if ($HighPriorityClasses -contains $cls) {
          $affPath = Join-Path $devKey.PSPath 'Device Parameters\Interrupt Management\Affinity Policy'
          New-Item -Path $affPath -Force | Out-Null
          New-ItemProperty -Path $affPath -Name 'DevicePriority' -Value 3 -PropertyType DWord -Force | Out-Null
          $prioNote = ' Priority=High'
        }
        $count++
        W "MSI ON: $desc [$cls]$prioNote"
      }
    }
  }
}
W "=== Enable-MsiMode END (Updated=$count) ==="
