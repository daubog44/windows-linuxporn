$ErrorActionPreference = 'Continue'
$Log = 'C:\Windows\Logs\V35-PostBootFinalize.log'
New-Item -ItemType Directory -Force -Path 'C:\Windows\Logs' | Out-Null
Start-Transcript -Path $Log -Append -ErrorAction SilentlyContinue
function W($m) { Write-Host "[$(Get-Date -Format 'HH:mm:ss')] $m" }

W "=== V35-PostBootFinalize START (Universal Hardware-Adaptive Finalizer) ==="
Start-Sleep -Seconds 15

# ---------------------------------------------------------------------------
# [1/10] Service Profile: Functional -> Manual, Legacy/Bloat -> Disabled
# ---------------------------------------------------------------------------
W "[1/10] Enforcing v35 service & driver profile..."
foreach ($s in @('Spooler','bthserv','LanmanServer','BITS','wuauserv','smphost','nvagent','wcifs')) {
  & sc.exe stop $s 2>&1 | Out-Null
  & sc.exe config $s start= demand 2>&1 | Out-Null
  & reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\$s" /v Start /t REG_DWORD /d 3 /f 2>$null | Out-Null
  & reg.exe delete "HKLM\SYSTEM\CurrentControlSet\Services\$s" /v DelayedAutostart /f 2>$null | Out-Null
}
foreach ($s in @('DPS','WdiServiceHost','WdiSystemHost','UsoSvc','WpnService','CDPSvc','WSearch','lmhosts','DiagTrack','dmwappushservice','DoSvc','WerSvc','CldFlt','storqosflt','Ndu','GpuEnergyDrv','fdc','flpydisk','parport','scfilter')) {
  if (Test-Path "HKLM:\SYSTEM\CurrentControlSet\Services\$s") {
    & sc.exe stop $s 2>&1 | Out-Null
    & sc.exe config $s start= disabled 2>&1 | Out-Null
    & reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\$s" /v Start /t REG_DWORD /d 4 /f 2>$null | Out-Null
  }
}
foreach ($usvc in @('CDPUserSvc','WpnUserService','OneSyncSvc','PimIndexMaintenanceSvc','UnistoreSvc','UserDataSvc','BcastDVRUserService','MessagingService','CaptureService')) {
  if (Test-Path "HKLM:\SYSTEM\CurrentControlSet\Services\$usvc") {
    & reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\$usvc" /v Start /t REG_DWORD /d 4 /f 2>$null | Out-Null
    & reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\$usvc" /v UserServiceFlags /t REG_DWORD /d 0 /f 2>$null | Out-Null
  }
  Get-Service -Name "${usvc}_*" -EA SilentlyContinue | ForEach-Object {
    & sc.exe stop $_.Name 2>&1 | Out-Null
    & reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\$($_.Name)" /v Start /t REG_DWORD /d 4 /f 2>$null | Out-Null
  }
}

# ---------------------------------------------------------------------------
# [2/10] Hardware-Adaptive RAM & Storage Tuning + MMAgent + SvcHost + VBS Optout
# ---------------------------------------------------------------------------
W "[2/10] Applying hardware-adaptive RAM & storage tuning..."
$cs = Get-CimInstance Win32_ComputerSystem -EA SilentlyContinue
$ramBytes = [int64]$cs.TotalPhysicalMemory
$ramGB = [math]::Round($ramBytes / 1GB, 1)
$dpe = if ($ramGB -ge 12) { 1 } else { 0 }
$ioLock = if ($ramGB -ge 32) { 0x40000000 } elseif ($ramGB -ge 16) { 0x20000000 } else { 0 }

$mmKey = 'HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'
& reg.exe add $mmKey /v DisablePagingExecutive /t REG_DWORD /d $dpe /f | Out-Null
& reg.exe add $mmKey /v LargeSystemCache /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add $mmKey /v PoolUsageMaximum /t REG_DWORD /d 60 /f | Out-Null
if ($ioLock -gt 0) {
  & reg.exe add $mmKey /v IoPageLockLimit /t REG_DWORD /d $ioLock /f | Out-Null
} else {
  & reg.exe delete $mmKey /v IoPageLockLimit /f 2>$null | Out-Null
}
& reg.exe add 'HKLM\SYSTEM\CurrentControlSet\Control\CrashControl' /v CrashDumpEnabled /t REG_DWORD /d 0 /f | Out-Null

$pd = Get-PhysicalDisk -EA SilentlyContinue | Select-Object -First 1
$isSlowHdd = ($pd -and $pd.MediaType -eq 'HDD' -and $pd.BusType -notin @('NVMe','SCSI','SAS','Virtual'))
if ($isSlowHdd) {
  & sc.exe config SysMain start= auto 2>&1 | Out-Null
  & reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management\PrefetchParameters" /v EnablePrefetcher /t REG_DWORD /d 2 /f | Out-Null
  W "  Storage detected HDD ($($pd.BusType)): SysMain=Auto, EnablePrefetcher=2"
} else {
  & sc.exe stop SysMain 2>&1 | Out-Null
  & sc.exe config SysMain start= disabled 2>&1 | Out-Null
  & reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\SysMain" /v Start /t REG_DWORD /d 4 /f 2>$null | Out-Null
  & reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management\PrefetchParameters" /v EnablePrefetcher /t REG_DWORD /d 0 /f | Out-Null
  W "  Storage detected SSD/NVMe/Virtual ($($pd.MediaType)/$($pd.BusType)): SysMain=Disabled, EnablePrefetcher=0 (RAM=${ramGB}GB -> DPE=$dpe)"
}

& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\stornvme\Parameters\Device" /v IoQueueDepth /t REG_DWORD /d 256 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\stornvme\Parameters\Device" /v MaxTransferSize /t REG_DWORD /d 0x100000 /f | Out-Null
& fsutil.exe behavior set disableencryption 1 2>&1 | Out-Null
& fsutil.exe behavior set disablelastaccess 1 2>&1 | Out-Null
& fsutil.exe behavior set disable8dot3 1 2>&1 | Out-Null
& fsutil.exe behavior set memoryusage 2 2>&1 | Out-Null
& fsutil.exe behavior set DisableDeleteNotify 0 2>&1 | Out-Null

try {
  Enable-MMAgent -MemoryCompression -ErrorAction SilentlyContinue
  Enable-MMAgent -PageCombining -ErrorAction SilentlyContinue
  Disable-MMAgent -ApplicationLaunchPrefetching -ApplicationPreLaunch -OperationAPI -ErrorAction SilentlyContinue
} catch {}

& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control" /v SvcHostSplitThresholdInKB /t REG_DWORD /d 67108864 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard" /v HyperVVirtualizationBasedSecurityOptout /t REG_DWORD /d 1 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard" /v EnableVirtualizationBasedSecurity /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\KeyGuard" /v Enabled /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\CredentialGuard" /v LsaCfgFlags /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\SystemGuard" /v Enabled /t REG_DWORD /d 0 /f | Out-Null

# ---------------------------------------------------------------------------
# [3/10] PowerThrottling Disable + Selective CFG Disable on Compilers/Dev Tools
# ---------------------------------------------------------------------------
W "[3/10] Disabling PowerThrottling & CFG on DevTools..."
$devBins = @(
  "$env:SystemDrive\Program Files\WezTerm\wezterm-gui.exe",
  "$env:SystemDrive\Program Files\Git\cmd\git.exe",
  "$env:SystemDrive\Program Files\nodejs\node.exe",
  "$env:SystemDrive\Program Files\Python314\python.exe",
  "$env:SystemDrive\Program Files\Argus\argus.exe",
  "$env:SystemDrive\Program Files\CachyWin\cachywin-control.exe",
  "$env:SystemDrive\Program Files\CachyWin\bin\uv.exe",
  "$env:SystemDrive\Program Files\CachyWin\bin\sccache.exe",
  "$env:SystemDrive\Program Files\CachyWin\bin\biome.exe",
  "$env:SystemDrive\Program Files\CachyWin\bin\rg.exe"
)
foreach ($b in $devBins) {
  if (Test-Path $b) { & powercfg.exe /powerthrottling disable /path "$b" 2>&1 | Out-Null }
}
foreach ($z in (Get-ChildItem 'C:\Users\*\AppData\Local\Programs\Zed\Zed.exe' -EA SilentlyContinue)) {
  & powercfg.exe /powerthrottling disable /path "$($z.FullName)" 2>&1 | Out-Null
}
foreach ($cfgBin in @('rustc.exe','cargo.exe','cl.exe','clang.exe','lld-link.exe','node.exe','python.exe','uv.exe','sccache.exe','biome.exe')) {
  try { Set-ProcessMitigation -Name $cfgBin -Disable CFG -ErrorAction SilentlyContinue } catch {}
}

# ---------------------------------------------------------------------------
# [4/10] Grant Large Pages (SeLockMemoryPrivilege)
# ---------------------------------------------------------------------------
W "[4/10] Granting SeLockMemoryPrivilege (Large Pages 2MB)..."
try {
  $secInf = 'C:\Windows\Temp\v35_sec.inf'
  $secSdb = 'C:\Windows\Temp\v35_sec.sdb'
  & secedit.exe /export /cfg $secInf /areas USER_RIGHTS 2>&1 | Out-Null
  if (Test-Path $secInf) {
    $lines = Get-Content $secInf -Encoding Unicode
    $hasLock = $false
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($ln in $lines) {
      if ($ln -match '^\s*SeLockMemoryPrivilege\s*=') {
        $hasLock = $true
        if ($ln -notmatch 'S-1-5-32-544') { $ln = "$ln,*S-1-5-32-544" }
      }
      $out.Add($ln)
      if (-not $hasLock -and $ln -match '^\[Privilege Rights\]') {
        $out.Add('SeLockMemoryPrivilege = *S-1-5-32-544')
        $hasLock = $true
      }
    }
    Set-Content -Path $secInf -Value $out -Encoding Unicode -Force
    & secedit.exe /configure /db $secSdb /cfg $secInf /areas USER_RIGHTS 2>&1 | Out-Null
    W "  secedit SeLockMemoryPrivilege rc=$LASTEXITCODE"
  }
  Remove-Item $secInf,$secSdb,'C:\Windows\Temp\v35_sec.jfm' -Force -EA 0
} catch { W "LargePages ERR: $($_.Exception.Message)" }

# ---------------------------------------------------------------------------
# [5/10] ETW AutoLoggers + Scheduled Tasks Cleanup
# ---------------------------------------------------------------------------
W "[5/10] Locking ETW AutoLoggers & disabling telemetry scheduled tasks..."
$noisyLoggers = @(
  'Circular Kernel Context Logger','DiagLog','FilterMgr-Logger','LwtNetLog',
  'Microsoft-Windows-Rdp-Graphics-RdpIdd-Trace','NetCore','NtfsLog','ReadyBoot',
  'ReFSLog','SpoolerLogger','WdiContextLog','WiFiSession','CimFSUnionFS-Filter',
  'DefenderApiLogger','DefenderAuditLogger','CloudExperienceHostOobe'
)
foreach ($al in $noisyLoggers) {
  & logman.exe stop "$al" -ets 2>&1 | Out-Null
  $alReg = "HKLM:\SYSTEM\CurrentControlSet\Control\WMI\Autologger\$al"
  New-Item -Path $alReg -Force -EA 0 | Out-Null
  Set-ItemProperty -Path $alReg -Name 'Start'   -Value 0 -Type DWord -Force -EA 0
  Set-ItemProperty -Path $alReg -Name 'Enabled' -Value 0 -Type DWord -Force -EA 0
  Set-ItemProperty -Path $alReg -Name 'Status'  -Value 0 -Type DWord -Force -EA 0
}
# v35: NetCore (and on some builds ReadyBoot/SpoolerLogger) is owned by TrustedInstaller,
# so plain Set-ItemProperty/Set-Acl were denied in v34 and Start stayed 1.
# Lock-AutoLogger.ps1 enables SeTakeOwnership/SeRestore, takes ownership and writes Start=0.
$lockAl = 'C:\Program Files\CachyWin\Lock-AutoLogger.ps1'
if (Test-Path $lockAl) {
  # In-process call: with 'powershell -File' a comma list arrives as ONE string.
  & $lockAl -Names @('NetCore','ReadyBoot','SpoolerLogger') 2>&1 | ForEach-Object { W "  $_" }
}

$disTasks = 0
$taskPaths = @(
  '\Microsoft\Windows\Application Experience\',
  '\Microsoft\Windows\Autochk\',
  '\Microsoft\Windows\Customer Experience Improvement Program\',
  '\Microsoft\Windows\Diagnosis\',
  '\Microsoft\Windows\DiskDiagnostic\',
  '\Microsoft\Windows\Feedback\Siuf\',
  '\Microsoft\Windows\Maps\',
  '\Microsoft\Windows\Power Efficiency Diagnostics\',
  '\Microsoft\Windows\Speech\',
  '\Microsoft\Windows\Windows Error Reporting\',
  '\Microsoft\Windows\CloudExperienceHost\',
  '\Microsoft\Windows\MemoryDiagnostic\',
  '\Microsoft\Windows\PI\',
  '\Microsoft\Windows\Maintenance\',
  '\Microsoft\Windows\Chkdsk\'
)
foreach ($tp in $taskPaths) {
  Get-ScheduledTask -TaskPath $tp -ErrorAction SilentlyContinue | Where-Object { $_.State -ne 'Disabled' } | ForEach-Object {
    Disable-ScheduledTask -TaskName $_.TaskName -TaskPath $_.TaskPath -ErrorAction SilentlyContinue | Out-Null
    $disTasks++
  }
}
W "  Disabled $disTasks noisy telemetry/diag scheduled tasks"

# ---------------------------------------------------------------------------
# [6/10] Apply Persistent Group Policy via LGPO.exe
# ---------------------------------------------------------------------------
W "[6/10] Applying persistent LGPO policies..."
$lgpoExe = 'C:\Program Files\CachyWin\tools\LGPO.exe'
$lgpoTxt = 'C:\Program Files\CachyWin\cachywin_lgpo.txt'
if (Test-Path $lgpoExe) {
  $lgpoContent = @"
Computer
SOFTWARE\Policies\Microsoft\Windows\AppPrivacy
LetAppsRunInBackground
DWORD:2

Computer
SOFTWARE\Policies\Microsoft\Windows\System
EnableSmartScreen
DWORD:0

Computer
SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization
DODownloadMode
DWORD:0

Computer
SOFTWARE\Policies\Microsoft\Windows NT\DNSClient
EnableMulticast
DWORD:0

Computer
SOFTWARE\Policies\Microsoft\Windows\DataCollection
AllowTelemetry
DWORD:0

Computer
SOFTWARE\Policies\Microsoft\Windows\GameDVR
AllowGameDVR
DWORD:0

Computer
SOFTWARE\Policies\Google\Chrome
BackgroundModeEnabled
DWORD:0

Computer
SOFTWARE\Policies\Google\Chrome
HighEfficiencyModeEnabled
DWORD:1

Computer
SOFTWARE\Policies\Chromium
BackgroundModeEnabled
DWORD:0

Computer
SOFTWARE\Policies\Chromium
HighEfficiencyModeEnabled
DWORD:1
"@
  Set-Content -Path $lgpoTxt -Value $lgpoContent -Encoding ASCII -Force
  $lp = Start-Process -FilePath $lgpoExe -ArgumentList "/t `"$lgpoTxt`"" -Wait -PassThru -WindowStyle Hidden
  W "  LGPO.exe rc=$($lp.ExitCode)"
}

# ---------------------------------------------------------------------------
# [7/10] SearchHost check + IRQ, Network Hardware & NVIDIA v35 Tuning
# ---------------------------------------------------------------------------
W "[7/10] Running IRQ Affinity, Network Hardware (BBR2/Loopback/Unbind), and NVIDIA v35..."
$sh = 'C:\Windows\SystemApps\MicrosoftWindows.Client.CBS_cw5n1h2txyewy\SearchHost.exe'
if (Test-Path $sh) {
  & takeown.exe /f $sh /a 2>&1 | Out-Null
  & icacls.exe $sh /grant 'Administrators:F' 'SYSTEM:F' 2>&1 | Out-Null
  Stop-Process -Name SearchHost -Force -EA 0
  Rename-Item -LiteralPath $sh -NewName 'SearchHost.exe.disabled' -Force -EA 0
}
foreach ($scr in @('Enable-IrqTuning.ps1','Tune-NetworkHardware.ps1','Tune-NvidiaGpu.ps1')) {
  $fp = "C:\Program Files\CachyWin\$scr"
  if (Test-Path $fp) { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $fp }
}

# ---------------------------------------------------------------------------
# [8/10] Pre-compile .NET NGEN & Run DISM ResetBase + Confirm CompactOS
# ---------------------------------------------------------------------------
W "[8/10] Pre-compiling .NET NGEN queued items & running DISM ResetBase..."
foreach ($ngen in @(
  'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\ngen.exe',
  'C:\Windows\Microsoft.NET\Framework\v4.0.30319\ngen.exe'
)) {
  if (Test-Path $ngen) {
    # v35: synchronous call. v34 read ExitCode from a Start-Process object without a
    # cached handle, which reports -1 even on success.
    $nOut = & $ngen executequeueditems /nologo 2>&1
    $nRc = $LASTEXITCODE
    $nLast = ($nOut | Where-Object { "$_".Trim() } | Select-Object -Last 1)
    W "  $ngen rc=$nRc :: $nLast"
    # The queue is compiled in full; the final 0x80070002 comes after the last assembly
    # (the NGEN optimization service was removed by the debloat). A second pass confirms.
    $nOut2 = & $ngen executequeueditems /nologo 2>&1
    $nRc2 = $LASTEXITCODE
    W "  $ngen confirm rc=$nRc2 :: $(($nOut2 | Where-Object { "$_".Trim() } | Select-Object -Last 1))"
  }
}

$dismP = Start-Process -FilePath 'dism.exe' -ArgumentList '/Online /Cleanup-Image /StartComponentCleanup /ResetBase /Quiet' -PassThru -WindowStyle Hidden
if ($dismP) {
  $null = $dismP.WaitForExit(300000)
  W "  DISM ResetBase rc=$($dismP.ExitCode)"
}
$cmpState = (& compact.exe /compactos:query 2>&1) | Out-String
if ($cmpState -notmatch 'in the Compact state') {
  $cmpP = Start-Process -FilePath 'compact.exe' -ArgumentList '/compactos:always' -PassThru -WindowStyle Hidden
  if ($cmpP) { $null = $cmpP.WaitForExit(300000) }
}

# ---------------------------------------------------------------------------
# [9/10] Ghost Drive Letter Cleanup + Remove All Leftovers & Duplicate Shortcuts
# ---------------------------------------------------------------------------
W "[9/10] Cleaning ghost drive letters (RAW/0B), duplicates, and leftovers..."
try {
  Get-Volume -ErrorAction SilentlyContinue | Where-Object { $_.DriveLetter -and $_.DriveLetter -ne 'C' } | ForEach-Object {
    $dl = $_.DriveLetter
    if ([string]::IsNullOrWhiteSpace($_.FileSystem) -or [int64]$_.Size -le 0 -or $_.DriveType -eq 'Unknown') {
      & mountvol.exe "${dl}:" /d 2>&1 | Out-Null
      W "  Removed ghost drive letter ${dl}:"
    }
  }
} catch {}

foreach ($dir in @('C:\ReviOS','C:\Installers','C:\Drivers_Extra','C:\Licenses','C:\Dev','C:\wimwork','C:\build_gpui')) {
  if (Test-Path $dir) { Remove-Item $dir -Recurse -Force -EA 0 }
}
Remove-Item 'C:\prep.log','C:\Windows\Temp\revios_cli.log' -Force -EA 0
Remove-Item 'C:\Users\Public\Desktop\Everything.lnk','C:\Users\Public\Desktop\Argus.lnk' -Force -EA 0
Get-ChildItem 'C:\Users\*\Desktop\DigUp.lnk' -EA SilentlyContinue | Remove-Item -Force -EA 0
# v35: Revision Tool (installed for the ReviOS playbook) stays in Start menu, but its Desktop
# icon duplicates CachyWin Control and is removed.
Remove-Item 'C:\Users\Public\Desktop\Revision Tool.lnk' -Force -EA 0
Get-ChildItem 'C:\Users\*\Desktop\Revision Tool.lnk' -Force -EA SilentlyContinue | Remove-Item -Force -EA 0

# ---------------------------------------------------------------------------
# [10/10] Start CachyWin-Optimizer and Self-Delete V35-PostBootFinalize
# ---------------------------------------------------------------------------
W "[10/10] Starting CachyWin-Optimizer & removing V35-PostBootFinalize..."
Start-ScheduledTask -TaskName 'CachyWin-Optimizer' -ErrorAction SilentlyContinue
cmd /c 'schtasks /Delete /TN V35-PostBootFinalize /F >nul 2>&1'

W "=== V35-PostBootFinalize COMPLETE ==="
Stop-Transcript -ErrorAction SilentlyContinue
