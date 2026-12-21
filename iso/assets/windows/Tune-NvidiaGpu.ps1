$ErrorActionPreference = 'SilentlyContinue'
$BaseDir = 'C:\Program Files\CachyWin'
$LogFile = 'C:\Windows\Logs\V34-NvidiaTuning.log'
New-Item -ItemType Directory -Force -Path $BaseDir,'C:\Windows\Logs' | Out-Null

function W($m) { "$([datetime]::Now.ToString('yyyy-MM-dd HH:mm:ss')) $m" | Out-File -FilePath $LogFile -Append -Encoding ASCII }

# NIP profile for NVIDIA Profile Inspector: Force P2 Off, Max Pre-rendered Frames = 1, ReBAR hints (per-app power, zero global idle voltage waste)
$nipContent = @'
<?xml version="1.0" encoding="utf-16"?>
<ArrayOfProfile>
  <Profile>
    <ProfileName>Base Profile</ProfileName>
    <Executeables />
    <Settings>
      <ProfileSetting>
        <SettingNameInfo>CUDA - Force P2 State</SettingNameInfo>
        <SettingID>1343646814</SettingID>
        <SettingValue>0</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>Power management mode</SettingNameInfo>
        <SettingID>274197361</SettingID>
        <SettingValue>2</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>Maximum pre-rendered frames</SettingNameInfo>
        <SettingID>8102046</SettingID>
        <SettingValue>1</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>rBAR - Enable</SettingNameInfo>
        <SettingID>983226</SettingID>
        <SettingValue>1</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>rBAR - Options</SettingNameInfo>
        <SettingID>983227</SettingID>
        <SettingValue>1</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>rBAR - Size Limit</SettingNameInfo>
        <SettingID>983295</SettingID>
        <SettingValue>1073741824</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
    </Settings>
  </Profile>
</ArrayOfProfile>
'@
$nipPath = Join-Path $BaseDir 'CachyWin-NVIDIA-Profile.nip'
Set-Content -Path $nipPath -Value $nipContent -Encoding Unicode -Force

$nvPci = Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Enum\PCI' -EA 0 | Where-Object { $_.PSChildName -match 'VEN_10DE' }
if (-not $nvPci) {
  W 'No NVIDIA GPU (VEN_10DE) detected; skipped (0 overhead).'
  exit 0
}

W 'NVIDIA GPU detected! Applying driver-level low-latency, HDCP-off & telemetry tweaks...'
foreach ($svc in @('NvTelemetryContainer')) {
  Stop-Service -Name $svc -Force -EA 0
  & reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\$svc" /v Start /t REG_DWORD /d 4 /f 2>$null | Out-Null
}
$dispCls = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
Get-ChildItem $dispCls -EA 0 | Where-Object { $_.PSChildName -match '^\d{4}$' } | ForEach-Object {
  $p = Get-ItemProperty $_.PSPath -EA 0
  if ($p.ProviderName -match 'NVIDIA' -or $p.DriverDesc -match 'NVIDIA') {
    New-ItemProperty -Path $_.PSPath -Name 'DisableDynamicPstate' -Value 1 -PropertyType DWord -Force | Out-Null
    New-ItemProperty -Path $_.PSPath -Name 'RMHdcpKeyglobZero' -Value 1 -PropertyType DWord -Force | Out-Null
    New-ItemProperty -Path $_.PSPath -Name 'EnableMidGfxPreemption' -Value 0 -PropertyType DWord -Force | Out-Null
    New-ItemProperty -Path $_.PSPath -Name 'EnableMidBufferPreemption' -Value 0 -PropertyType DWord -Force | Out-Null
    W "Tuned NVIDIA Class subkey $($_.PSChildName) ($($p.DriverDesc))"
  }
}
# v36 final: import the .nip profile with NVIDIA Profile Inspector (silent) only when an NVIDIA GPU is present
$npiExe = Join-Path $BaseDir 'bin\nvidiaProfileInspector.exe'
if (Test-Path $npiExe) {
  try {
    $npi = Start-Process -FilePath $npiExe -ArgumentList "-silentImport `"$nipPath`"" -PassThru -WindowStyle Hidden
    if (-not $npi.WaitForExit(60000)) { try { $npi.Kill() } catch {}; W 'NPI import timeout' }
    W "NPI silentImport rc=$($npi.ExitCode) profile=$nipPath"
  } catch { W "NPI import ERR: $($_.Exception.Message)" }
} else {
  W 'NPI binary not found (bin\nvidiaProfileInspector.exe); profile .nip written only.'
}
W 'NVIDIA v34/v36 tuning complete.'
