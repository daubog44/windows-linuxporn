$ErrorActionPreference = 'SilentlyContinue'
Write-Output '===================================================================='
Write-Output ' CachyWin v33 - Audit Hardware / Firmware UEFI & BIOS Checklist'
Write-Output '===================================================================='
$fw = $env:firmware_type
$cs = Get-CimInstance Win32_ComputerSystem
$cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
$ram = Get-CimInstance Win32_PhysicalMemory
$dg = Get-CimInstance -ClassName Win32_DeviceGuard -Namespace root\Microsoft\Windows\DeviceGuard -EA 0

Write-Output ("Sistema       : $($cs.Manufacturer) $($cs.Model)")
Write-Output ("Firmware      : $fw")
Write-Output ("CPU           : $($cpu.Name) ($($cpu.NumberOfCores)C / $($cpu.NumberOfLogicalProcessors)T)")
Write-Output ("Virt Firmware : $($cpu.VirtualizationFirmwareEnabled)")
Write-Output ("VBS Status    : $($dg.VirtualizationBasedSecurityStatus) (0 = Spento / 0 overhead, Hyper-V attivo)")
if ($ram) {
  $speeds = ($ram | Select-Object -ExpandProperty ConfiguredClockSpeed -Unique) -join ', '
  Write-Output ("RAM Clock     : $speeds MHz")
}
Write-Output ''
Write-Output '--- Large Pages (SeLockMemoryPrivilege) ---'
& whoami.exe /priv | Select-String 'SeLockMemoryPrivilege'
Write-Output ''
Write-Output '--- Stato BypassIO su C:\ ---'
& fsutil.exe bypassio state c:\
Write-Output ''
Write-Output '--- Checklist UEFI / BIOS consigliata su PC fisico (impostabile solo dal BIOS) ---'
Write-Output ' 1. Above 4G Decoding + Resizable BAR (ReBAR) : ENABLED'
Write-Output ' 2. RAM XMP / EXPO / DOCP                      : ENABLED (frequenza massima supportata)'
Write-Output ' 3. Intel VT-x + VT-d / AMD SVM + IOMMU        : ENABLED (richiesto per WSL 2 & Docker)'
Write-Output ' 4. PCIe ASPM (Active State Power Management)  : DISABLED su Desktop (latenza minima NVMe/GPU)'
Write-Output ' 5. Fast Boot / CSM                            : CSM DISABLED (UEFI puro)'
