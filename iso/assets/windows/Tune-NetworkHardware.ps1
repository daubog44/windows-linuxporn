$ErrorActionPreference = 'SilentlyContinue'
New-Item -ItemType Directory -Force -Path 'C:\Windows\Logs' | Out-Null
$LogFile = 'C:\Windows\Logs\V35-NetHardware.log'
function W($m) { "$([datetime]::Now.ToString('yyyy-MM-dd HH:mm:ss')) $m" | Out-File -FilePath $LogFile -Append -Encoding ASCII }

W '=== Tune-NetworkHardware v35 START ==='

# Global TCP stack + CUBIC congestion provider + Ephemeral Ports.
# v41: CUBIC (the Windows default) replaces BBR2. On 24H2 BBR2 + loopback large MTU stalls
# request/response traffic on 127.0.0.1 (measured: 200 KB messages stop after 0.4 MB; CUBIC
# moves 100 MB in 0.35 s), which hung e.g. the Veeam service at start.
# v35: one netsh call per parameter. In v34 a single combined call carried
# 'loopbackfastpath=enabled', which netsh on LTSC 2024 (24H2) rejects as an invalid
# argument, so the WHOLE line failed (RSC, timestamps... silently not applied).
# Loopback Fast-Path no longer exists on this build; initialRto is left at the
# 24H2 default (1000 ms), lower than the old 2000 ms value.
$tcpGlobal = [ordered]@{
  rss                  = 'enabled'
  autotuninglevel      = 'normal'
  timestamps           = 'disabled'
  ecncapability        = 'disabled'
  nonsackrttresiliency = 'disabled'
  rsc                  = 'disabled'
}
foreach ($k in $tcpGlobal.Keys) {
  $out = (& netsh.exe int tcp set global "$k=$($tcpGlobal[$k])" 2>&1 | Out-String).Trim()
  W "netsh tcp global $k=$($tcpGlobal[$k]) rc=$LASTEXITCODE $(if ($out -match '^Ok\.?$') { 'Ok' } else { ($out -split "`n")[0] })"
}
& netsh.exe int tcp set heuristics disabled 2>&1 | Out-Null
W "netsh heuristics disabled rc=$LASTEXITCODE"
& netsh.exe int tcp set supplemental template=internet congestionprovider=cubic 2>&1 | Out-Null
W "netsh supplemental internet congestionprovider=cubic rc=$LASTEXITCODE"
& netsh.exe int ipv4 set dynamicport tcp start=10000 num=55535 2>&1 | Out-Null
W "netsh ipv4 dynamicport 10000..65535 rc=$LASTEXITCODE"

# Unbind superfluous filter protocols (keep ms_server and ms_tcpip6 intact & toggleable via GPUI)
foreach ($comp in @('ms_lltdio', 'ms_rspndr', 'ms_pacer')) {
  Disable-NetAdapterBinding -Name '*' -ComponentID $comp -NoRestart -ErrorAction SilentlyContinue | Out-Null
  W "Unbound $comp on all NICs"
}
Disable-NetAdapterRsc -Name '*' -ErrorAction SilentlyContinue | Out-Null
Enable-NetAdapterRss -Name '*' -ErrorAction SilentlyContinue | Out-Null

# Per-interface Nagle OFF + NetBIOS over TCP/IP OFF (NetbiosOptions = 2)
Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces' -EA 0 | ForEach-Object {
  Set-ItemProperty -Path $_.PSPath -Name 'TcpAckFrequency' -Value 1 -Type DWord -Force -EA 0
  Set-ItemProperty -Path $_.PSPath -Name 'TCPNoDelay'      -Value 1 -Type DWord -Force -EA 0
  Set-ItemProperty -Path $_.PSPath -Name 'TcpDelAckTicks'  -Value 0 -Type DWord -Force -EA 0
  Set-ItemProperty -Path $_.PSPath -Name 'NetbiosOptions'  -Value 2 -Type DWord -Force -EA 0
}

# Hardware/Driver NIC Advanced Properties (only applies keywords present on each adapter)
$disableKeywords = @(
  '*FlowControl','FlowControl',
  '*EEE','EEELinkAdvertisement','EnableGreenEthernet','GreenEthernet',
  '*PowerSavingMode','PowerSavingMode','EnablePME','WakeOnMagicPacket','WakeOnPattern',
  '*InterruptModeration','InterruptModeration'
)
$enableKeywords = @('*RSS','RSS')

Get-NetAdapter -EA 0 | Where-Object { $_.HardwareInterface -eq $true -or $_.InterfaceDescription -match 'VirtIO|Intel|Realtek|Killer|MediaTek|Qualcomm|Broadcom|Marvell' } | ForEach-Object {
  $nic = $_
  $adv = Get-NetAdapterAdvancedProperty -Name $nic.Name -EA 0
  if ($adv) {
    foreach ($kw in $disableKeywords) {
      if ($adv.RegistryKeyword -contains $kw) {
        Set-NetAdapterAdvancedProperty -Name $nic.Name -RegistryKeyword $kw -RegistryValue '0' -NoRestart -EA 0
        W "NIC $($nic.Name): $kw -> 0 (Disabled)"
      }
    }
    foreach ($kw in $enableKeywords) {
      if ($adv.RegistryKeyword -contains $kw) {
        Set-NetAdapterAdvancedProperty -Name $nic.Name -RegistryKeyword $kw -RegistryValue '1' -NoRestart -EA 0
        W "NIC $($nic.Name): $kw -> 1 (Enabled)"
      }
    }
  } else {
    W "NIC $($nic.Name): Nagle OFF + NetbiosOptions=2 applied"
  }
}

# Disable PnP Power Management ("Allow computer to turn off this device to save power") on NIC & USB controllers
try {
  $pwrObjs = Get-CimInstance -Namespace 'root\wmi' -ClassName MSPower_DeviceEnable -ErrorAction SilentlyContinue |
    Where-Object { $_.InstanceName -match 'PCI\\|USB\\|BTH|NET' }
  $cnt = 0
  foreach ($obj in $pwrObjs) {
    if ($obj.Enable -eq $true) {
      $obj | Set-CimInstance -Property @{ Enable = $false } -ErrorAction SilentlyContinue
      $cnt++
    }
  }
  W "Disabled PnP power saving on $cnt NIC/USB devices"
} catch {}

W '=== Tune-NetworkHardware v35 END ==='
