$ErrorActionPreference = 'SilentlyContinue'
$LogDir  = 'C:\Windows\Logs'
$LogFile = Join-Path $LogDir 'V32-IrqTuning.log'
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null

function W($m) { "$([datetime]::Now.ToString('yyyy-MM-dd HH:mm:ss')) $m" | Out-File -FilePath $LogFile -Append -Encoding ASCII }

$lcpu = [Environment]::ProcessorCount
$pcores = (Get-CimInstance Win32_Processor -EA 0 | Measure-Object -Property NumberOfCores -Sum).Sum
if (-not $pcores -or $pcores -lt 1) { $pcores = $lcpu }
$stride = if ($lcpu -ge ($pcores * 2)) { 2 } else { 1 }

# Offload hardware interrupts away from Core 0 onto dedicated physical P-cores
if ($lcpu -le 1) {
  $gpuIdx = 0; $storIdx = 0; $nicIdx = 0
} elseif ($lcpu -eq 2) {
  $gpuIdx = 1; $storIdx = 1; $nicIdx = 1
} else {
  $gpuIdx  = [math]::Min($lcpu - 1, $stride)
  $storIdx = [math]::Min($lcpu - 1, $stride * 2)
  $nicIdx  = [math]::Min($lcpu - 1, $stride * 3)
  if ($storIdx -eq $gpuIdx -and ($lcpu -gt ($gpuIdx + 1))) { $storIdx = $gpuIdx + 1 }
  if ($nicIdx -eq $storIdx -and ($lcpu -gt ($storIdx + 1))) { $nicIdx = $storIdx + 1 }
}

$ClassGpu  = '{4d36e968-e325-11ce-bfc1-08002be10318}'
$ClassStor = '{4d36e97b-e325-11ce-bfc1-08002be10318}'
$ClassNic  = '{4d36e972-e325-11ce-bfc1-08002be10318}'
$ClassUsb  = '{36fc9e60-c465-11cf-8056-444553540000}'
$TargetClasses = @($ClassGpu, $ClassStor, $ClassNic, $ClassUsb)

W "=== Enable-IrqTuning START (LCPU=$lcpu PCores=$pcores Stride=$stride GPU_CPU=$gpuIdx STOR_CPU=$storIdx NIC_CPU=$nicIdx) ==="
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
        $desc = if ($props.DeviceDesc) { $props.DeviceDesc } else { $devKey.PSChildName }
        New-ItemProperty -Path $msiPath -Name 'MSISupported' -Value 1 -PropertyType DWord -Force | Out-Null

        $affPath = Join-Path $devKey.PSPath 'Device Parameters\Interrupt Management\Affinity Policy'
        New-Item -Path $affPath -Force | Out-Null

        $note = 'MSI=1'
        if ($cls -eq $ClassGpu -or $cls -eq $ClassStor) {
          New-ItemProperty -Path $affPath -Name 'DevicePriority' -Value 3 -PropertyType DWord -Force | Out-Null
          $note += ' Prio=High'
        }

        $targetCore = $null
        if ($cls -eq $ClassGpu)  { $targetCore = $gpuIdx }
        elseif ($cls -eq $ClassStor) { $targetCore = $storIdx }
        elseif ($cls -eq $ClassNic)  { $targetCore = $nicIdx }

        if ($null -ne $targetCore -and $lcpu -ge 2) {
          [uint64]$mask = ([uint64]1 -shl $targetCore)
          [byte[]]$maskBytes = [BitConverter]::GetBytes($mask)
          New-ItemProperty -Path $affPath -Name 'DevicePolicy' -Value 4 -PropertyType DWord -Force | Out-Null
          New-ItemProperty -Path $affPath -Name 'AssignmentSetOverride' -Value $maskBytes -PropertyType Binary -Force | Out-Null
          $note += (" Policy=4(Specified) Core=$targetCore Mask=0x{0:X}" -f $mask)
        } elseif ($cls -eq $ClassUsb) {
          New-ItemProperty -Path $affPath -Name 'DevicePolicy' -Value 5 -PropertyType DWord -Force | Out-Null
          $note += ' Policy=5(Spread)'
        }

        $count++
        W "IRQ TUNED: $desc [$cls] -> $note"
      }
    }
  }
}
W "=== Enable-IrqTuning END (Updated=$count) ==="
