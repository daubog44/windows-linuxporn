$ErrorActionPreference = 'Continue'
$Log = 'C:\Windows\Logs\V36-PostBootFinalize.log'
New-Item -ItemType Directory -Force -Path 'C:\Windows\Logs' | Out-Null
Start-Transcript -Path $Log -Append -ErrorAction SilentlyContinue
function W($m) { Write-Host "[$(Get-Date -Format 'HH:mm:ss')] $m" }

W "=== V36-PostBootFinalize START (Universal Hardware-Adaptive Finalizer + Maintenance/Self-Heal v36) ==="
# v39: su immagine golden gli assembly .NET sono gia' NGen'd nel WIM (native image cache a livello
# macchina, sopravvive a /generalize): al deploy si salta solo NGEN executequeueditems in [8] (ridondante,
# nessun effetto su disco/drift). DISM ResetBase resta eseguito anche su golden (vedi nota in [8]).
# Su install normale ($Golden=$false) il percorso e' invariato.
$Golden = Test-Path 'C:\ProgramData\CachyWin\golden-image.json'
if ($Golden) { W 'GOLDEN image rilevata: in [8] salto solo NGEN executequeueditems (gia nel WIM); ResetBase eseguito.' }
Start-Sleep -Seconds 15

# ---------------------------------------------------------------------------
# [1/10] Service Profile: Functional -> Manual, Legacy/Bloat -> Disabled
# ---------------------------------------------------------------------------
W "[1/10] Enforcing v36 service & driver profile..."
# v36 final: UsoSvc (Update Orchestrator) on Manual so Windows Update scans work with NoAutoUpdate=0
foreach ($s in @('bthserv','LanmanServer','BITS','wuauserv','UsoSvc','smphost','nvagent','wcifs')) {
  & sc.exe stop $s 2>&1 | Out-Null
  & sc.exe config $s start= demand 2>&1 | Out-Null
  & reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\$s" /v Start /t REG_DWORD /d 3 /f 2>$null | Out-Null
  & reg.exe delete "HKLM\SYSTEM\CurrentControlSet\Services\$s" /v DelayedAutostart /f 2>$null | Out-Null
}
# v36 final: Print Spooler on Automatic (Delayed Start) so printing works without manual toggling
& sc.exe stop Spooler 2>&1 | Out-Null
& sc.exe config Spooler start= delayed-auto 2>&1 | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\Spooler" /v Start /t REG_DWORD /d 2 /f 2>$null | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\Spooler" /v DelayedAutostart /t REG_DWORD /d 1 /f 2>$null | Out-Null
# v37: WSLService, vmms, ssh-agent and ShellHWDetection go Manual (on-demand) in CachyWin-MemoryProfile.ps1 [2/10]:
# wsl.exe COM-activates WSLService, WSL2/Docker use vmcompute (trigger-start), vmms starts from Orbit.
# Clipboard user service (cbdhsvc_*) is intentionally left untouched.
foreach ($s in @('DPS','WdiServiceHost','WdiSystemHost','WpnService','CDPSvc','WSearch','lmhosts','DiagTrack','dmwappushservice','DoSvc','WerSvc','edgeupdate','edgeupdatem','CldFlt','storqosflt','Ndu','GpuEnergyDrv','fdc','flpydisk','parport','scfilter')) {
  if (Test-Path "HKLM:\SYSTEM\CurrentControlSet\Services\$s") {
    & sc.exe stop $s 2>&1 | Out-Null
    & sc.exe config $s start= disabled 2>&1 | Out-Null
    & reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\$s" /v Start /t REG_DWORD /d 4 /f 2>$null | Out-Null
  }
}
# v36 final: stop/disable EdgeUpdate services, remove any task it recreated and delete the updater
# client folder (EdgeUpdate self-updates and otherwise re-registers service + tasks)
Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.TaskName -like 'MicrosoftEdgeUpdate*' -or (($_.Actions | ForEach-Object { $_.Execute }) -match 'Microsoft\\EdgeUpdate') } | ForEach-Object {
  Unregister-ScheduledTask -TaskName $_.TaskName -Confirm:$false -ErrorAction SilentlyContinue
}
Stop-Process -Name MicrosoftEdgeUpdate,CopilotUpdate -Force -ErrorAction SilentlyContinue
foreach ($euSvc in @('edgeupdate','edgeupdatem')) {
  if (Test-Path "HKLM:\SYSTEM\CurrentControlSet\Services\$euSvc") {
    & sc.exe stop $euSvc 2>&1 | Out-Null
    & sc.exe config $euSvc start= disabled 2>&1 | Out-Null
    & reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\$euSvc" /v Start /t REG_DWORD /d 4 /f 2>$null | Out-Null
  }
}
if (Test-Path 'C:\Program Files (x86)\Microsoft\EdgeUpdate') {
  Remove-Item 'C:\Program Files (x86)\Microsoft\EdgeUpdate' -Recurse -Force -ErrorAction SilentlyContinue
  W "  EdgeUpdate client removed: $(!(Test-Path 'C:\Program Files (x86)\Microsoft\EdgeUpdate'))"
}
# v36 final fixes 6: disk cleanup - Edge browser is removed, so drop its unused EdgeCore copy and the duplicate
# System32\Microsoft-Edge-WebView copy (~1.2 GB). Keep the registered WebView2 runtime under EdgeWebView (DigUp/Tauri need it).
$wvRuntime = @(Get-ChildItem 'C:\Program Files (x86)\Microsoft\EdgeWebView\Application\*\msedgewebview2.exe' -ErrorAction SilentlyContinue)
if ($wvRuntime.Count -gt 0) {
  foreach ($edDir in @('C:\Program Files (x86)\Microsoft\EdgeCore', 'C:\Windows\System32\Microsoft-Edge-WebView')) {
    if (Test-Path $edDir) {
      # System32 copy is owned by TrustedInstaller and read-only/system/hidden: take ownership, grant Administrators,
      # clear attributes, then delete with cmd rd (PowerShell Remove-Item fails with "Access denied" on these files)
      & takeown.exe /f $edDir /r /d y 2>&1 | Out-Null
      & icacls.exe $edDir /grant '*S-1-5-32-544:(OI)(CI)F' /t /c /q 2>&1 | Out-Null
      & attrib.exe -r -s -h "$edDir\*" /s /d 2>&1 | Out-Null
      & cmd.exe /c "rd /s /q `"$edDir`"" 2>&1 | Out-Null
      if (Test-Path $edDir) { Remove-Item $edDir -Recurse -Force -ErrorAction SilentlyContinue }
      W "  Disk: removed $edDir -> gone=$( !(Test-Path $edDir) )"
    }
  }
} else { W "  Disk: WebView2 runtime not found, Edge leftovers kept" }
# v37: sshd keeps running (lab/remote dev), but on physical hardware port 22 is reachable only on Private/Domain
# networks (the documented lab password must never be exposed on public Wi-Fi). VMs keep all profiles.
try {
  $csFw = Get-CimInstance Win32_ComputerSystem -EA SilentlyContinue
  $isVm = ("$($csFw.Manufacturer) $($csFw.Model)" -match 'QEMU|KVM|Red Hat|VMware|VirtualBox|innotek|Xen|Parallels|Standard PC|Virtual Machine')
  $sshRules = @(Get-NetFirewallRule -EA SilentlyContinue | Where-Object { $_.Name -like 'OpenSSH-Server-In-TCP*' -or $_.DisplayName -like 'OpenSSH SSH Server*' })
  if (-not $isVm -and $sshRules.Count) {
    $sshRules | Set-NetFirewallRule -Profile Private,Domain -EA SilentlyContinue
    W "  sshd firewall: physical hardware -> Private/Domain only ($($sshRules.Count) rule)"
  } else { W "  sshd firewall: VM=$isVm rules=$($sshRules.Count) -> unchanged" }
} catch { W "  sshd firewall ERR: $($_.Exception.Message)" }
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

# v37: SysMain stays Automatic on every disk type (it owns the Memory Compression store and the MMAgent
# cmdlets; v36 disabled it on SSD/NVMe, leaving compression off and ApplicationPreLaunch=True). Prefetch,
# MMAgent and the on-demand service set are applied by the shared CachyWin-MemoryProfile.ps1 below.
$memProfile = 'C:\Program Files\CachyWin\CachyWin-MemoryProfile.ps1'
if (Test-Path $memProfile) {
  $mp = & $memProfile -StopNow
  W ("  MemoryProfile: disk=[{0}] prefetcher={1} SysMain={2} Comp={3} Comb={4} PreLaunch={5} LaunchPF={6} changed={7} wlan={8} (RAM=${ramGB}GB -> DPE=$dpe)" -f $mp.systemDisk, $mp.prefetcher, $mp.sysMain, $mp.memoryCompression, $mp.pageCombining, $mp.preLaunch, $mp.launchPrefetch, ($mp.servicesChanged -join ','), $mp.wlan)
  if ($mp.notes.Count) { W ("  MemoryProfile notes: " + ($mp.notes -join ' | ')) }
} else { W "  MemoryProfile script missing: $memProfile" }

# v37: dynamic pagefile (1 GB initial, grows on demand up to RAM size clamped to 4-16 GB). The fixed 4 GB file
# inflated "C: used" by 3 GB on small installs; the commit limit still grows when needed.
$pfMax = [int][math]::Min(16384, [math]::Max(4096, [math]::Round($ramBytes / 1MB)))
& reg.exe add $mmKey /v PagingFiles /t REG_MULTI_SZ /d "C:\pagefile.sys 1024 $pfMax" /f | Out-Null
W "  Pagefile: C:\pagefile.sys 1024-$pfMax MB (dynamic, effective after reboot)"

& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\stornvme\Parameters\Device" /v IoQueueDepth /t REG_DWORD /d 256 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\stornvme\Parameters\Device" /v MaxTransferSize /t REG_DWORD /d 0x100000 /f | Out-Null
& fsutil.exe behavior set disableencryption 1 2>&1 | Out-Null
& fsutil.exe behavior set disablelastaccess 1 2>&1 | Out-Null
& fsutil.exe behavior set disable8dot3 1 2>&1 | Out-Null
& fsutil.exe behavior set memoryusage 2 2>&1 | Out-Null
& fsutil.exe behavior set DisableDeleteNotify 0 2>&1 | Out-Null

& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control" /v SvcHostSplitThresholdInKB /t REG_DWORD /d 67108864 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard" /v HyperVVirtualizationBasedSecurityOptout /t REG_DWORD /d 1 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard" /v EnableVirtualizationBasedSecurity /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\KeyGuard" /v Enabled /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\CredentialGuard" /v LsaCfgFlags /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\SystemGuard" /v Enabled /t REG_DWORD /d 0 /f | Out-Null

# ---------------------------------------------------------------------------
# [2b/10] v36 final: Default profile inheritance (new users) + PrintScreen single tool
# ---------------------------------------------------------------------------
W "[2b/10] Writing Default profile settings (.wslconfig, .wezterm.lua, .gitconfig, .cargo) + WezTerm menu + PrintScreen..."
try {
  $defProf = 'C:\Users\Default'
  $wslGB = [math]::Max(2, [math]::Floor($ramGB * 0.5))
  $defWsl = @"
[wsl2]
memory=${wslGB}GB
swap=2GB
networkingMode=mirrored
dnsTunneling=true
autoProxy=true
firewall=true
guiApplications=true

[experimental]
autoMemoryReclaim=gradual
sparseVhd=true
bestEffortDnsParsing=true
"@
  $defGit = @"
[core]
    longpaths = true
    autocrlf = input
[init]
    defaultBranch = main
"@
  $defCargo = "[build]`r`nrustc-wrapper = `"sccache`"`r`n"
  Set-Content -Path (Join-Path $defProf '.wslconfig') -Value $defWsl -Encoding ASCII -Force -ErrorAction SilentlyContinue
  Set-Content -Path (Join-Path $defProf '.gitconfig') -Value $defGit -Encoding ASCII -Force -ErrorAction SilentlyContinue
  # .wezterm.lua: only the full template (v41; a reduced copy used to overwrite it here for new users)
  $wezTpl = 'C:\Program Files\CachyWin\appconfig\wezterm.lua'
  if (Test-Path $wezTpl) { Copy-Item $wezTpl (Join-Path $defProf '.wezterm.lua') -Force -ErrorAction SilentlyContinue }
  New-Item -ItemType Directory -Force -Path (Join-Path $defProf '.cargo') | Out-Null
  Set-Content -Path (Join-Path $defProf '.cargo\config.toml') -Value $defCargo -Encoding ASCII -Force -ErrorAction SilentlyContinue
  if (Test-Path 'C:\Users\DevUser') {
    New-Item -ItemType Directory -Force -Path 'C:\Users\DevUser\.cargo' | Out-Null
    Set-Content -Path 'C:\Users\DevUser\.cargo\config.toml' -Value $defCargo -Encoding ASCII -Force -ErrorAction SilentlyContinue
  }
  & reg.exe load HKU\CachyWinDefault (Join-Path $defProf 'NTUSER.DAT') 2>&1 | Out-Null
  if ($LASTEXITCODE -eq 0) {
    # v39: native registry writes, no reg.exe add. PowerShell 5.1 drops empty arguments, so `reg add ... /d "" /f`
    # stored "/f" as data and lost the force switch: when the value already existed (golden image) reg.exe waited
    # forever on "Value exists, overwrite(Yes/No)?" and the finalizer never reached golden-state.json.
    function Set-DefaultHiveValue([string]$Sub, [string]$Name, $Value, [Microsoft.Win32.RegistryValueKind]$Kind = 'String') {
      $k = $null
      try {
        $k = [Microsoft.Win32.Registry]::Users.CreateSubKey("CachyWinDefault\$Sub")
        $k.SetValue($Name, $Value, $Kind)
      } catch { W "  Default hive write ERR ${Sub}: $($_.Exception.Message)" } finally { if ($k) { $k.Close() } }
    }
    $wezExe = 'C:\Program Files\WezTerm\wezterm-gui.exe'
    $cls = 'Software\Classes'
    Set-DefaultHiveValue 'Control Panel\Keyboard' 'PrintScreenKeyForSnippingEnabled' 0 'DWord'
    Set-DefaultHiveValue "$cls\Directory\Background\shell\WezTerm" '' 'Open in WezTerm'
    Set-DefaultHiveValue "$cls\Directory\Background\shell\WezTerm" 'Icon' "$wezExe,0"
    Set-DefaultHiveValue "$cls\Directory\Background\shell\WezTerm\command" '' "`"$wezExe`" start --cwd `"%V`""
    Set-DefaultHiveValue "$cls\Directory\shell\WezTerm" '' 'Open in WezTerm'
    Set-DefaultHiveValue "$cls\Directory\shell\WezTerm\command" '' "`"$wezExe`" start --cwd `"%1`""
    # v36 final fixes 6: RustyFiles as default file manager (folders, Win+E, This PC, Recycle Bin) - same per-user keys
    # RustyFiles' own "Set as default file manager" writes (rf-win default_fm::enable). Explorer stays the Windows shell.
    $rfCurExe = 'C:\Program Files\RustyFiles\current\rustyfiles.exe'
    if (Test-Path $rfCurExe) {
      $rfCmds = [ordered]@{
        "$cls\Folder\shell\open\command"    = "`"$rfCurExe`" `"%1`""
        "$cls\Folder\shell\explore\command" = "`"$rfCurExe`" `"%1`""
        "$cls\Directory\shell\open\command" = "`"$rfCurExe`" `"%1`""
        "$cls\CLSID\{52205fd8-5dfb-447d-801a-d0b52f2e83e1}\shell\opennewwindow\command" = "`"$rfCurExe`""
        "$cls\CLSID\{20D04FE0-3AEA-1069-A2D8-08002B30309D}\shell\open\command" = "`"$rfCurExe`" `"shell:MyComputerFolder`""
        "$cls\CLSID\{645FF040-5081-101B-9F08-00AA002F954E}\shell\open\command" = "`"$rfCurExe`" `"shell:RecycleBinFolder`""
      }
      foreach ($sub in $rfCmds.Keys) {
        Set-DefaultHiveValue $sub '' $rfCmds[$sub]
        Set-DefaultHiveValue $sub 'DelegateExecute' ''
      }
      Set-DefaultHiveValue "$cls\Directory\shell" '' 'open'
    }
    # Bounded unload: a leaked handle must never block the finalizer (the hive goes away at reboot).
    [gc]::Collect(); [gc]::WaitForPendingFinalizers()
    $unl = Start-Process -FilePath 'reg.exe' -ArgumentList 'unload','HKU\CachyWinDefault' -WindowStyle Hidden -PassThru
    if (-not $unl.WaitForExit(25000)) {
      Stop-Process -Id $unl.Id -Force -ErrorAction SilentlyContinue
      W "  Default hive unload bloccato >25s: reg.exe terminato, proseguo (unload differito al reboot)"
    } else { W "  Default profile hive unloaded rc=$($unl.ExitCode)" }
    W "  Default profile files + WezTerm context menu + PrintScreen + RustyFiles default FM written"
  } else { W "  Default NTUSER.DAT load failed rc=$LASTEXITCODE" }
} catch { W "  Default profile ERR: $($_.Exception.Message)" }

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
  "$env:SystemDrive\Program Files\CachyWin\orbit.exe",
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

Computer
SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate
ExcludeWUDriversInQualityUpdates
DWORD:0

Computer
SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate
TargetReleaseVersion
DWORD:1

Computer
SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate
ProductVersion
SZ:Windows 11

Computer
SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate
TargetReleaseVersionInfo
SZ:24H2

Computer
SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU
NoAutoUpdate
DWORD:0

Computer
SOFTWARE\Microsoft\EdgeUpdate
DoNotUpdateToEdgeWithChromium
DWORD:1

Computer
SOFTWARE\Microsoft\EdgeUpdate
InstallDefault
DWORD:0

Computer
SOFTWARE\Microsoft\EdgeUpdate
UpdateDefault
DWORD:0

Computer
SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore
DisableSR
DWORD:1

Computer
SYSTEM\CurrentControlSet\Control\Session Manager
DisableWpbtExecution
DWORD:1

Computer
SOFTWARE\Policies\Microsoft\Windows\Device Metadata
PreventDeviceMetadataFromNetwork
DWORD:1

Computer
SOFTWARE\Microsoft\Windows\CurrentVersion\DriverSearching
SearchOrderConfig
DWORD:1

Computer
SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate
UpdateNotificationLevel
DWORD:2

Computer
SOFTWARE\Policies\Microsoft\Windows NT\DNSClient
DoHPolicy
DWORD:1
"@
  # v41: the shipped cachywin_lgpo.txt is the source (same text, updated by the signed updater); this copy is only a fallback
  if (-not (Test-Path $lgpoTxt)) { Set-Content -Path $lgpoTxt -Value $lgpoContent -Encoding ASCII -Force }
  $lp = Start-Process -FilePath $lgpoExe -ArgumentList "/t `"$lgpoTxt`"" -Wait -PassThru -WindowStyle Hidden
  W "  LGPO.exe rc=$($lp.ExitCode)"
}

# ---------------------------------------------------------------------------
# [7/10] SearchHost check + IRQ, Network Hardware & NVIDIA v35 Tuning
# ---------------------------------------------------------------------------
W "[7/10] Running IRQ Affinity, Network Hardware (CUBIC/RSC/Unbind), and NVIDIA v35..."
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
if ($Golden) { W "  golden: NGEN executequeueditems saltato (native image cache gia' nel WIM; nessun effetto disco/drift)" }
foreach ($ngen in @(
  'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\ngen.exe',
  'C:\Windows\Microsoft.NET\Framework\v4.0.30319\ngen.exe'
)) {
  if ((Test-Path $ngen) -and -not $Golden) {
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

# v37: WU-safe residue removal before ResetBase (all are re-addable via WU/FoD; none is used by CachyWin):
#  - provisioned Microsoft.SecHealthUI (Windows Security app, would be re-provisioned for every new user)
#  - PowerShell 2.0 engine (deprecated, downgrade-attack surface) and Work Folders client
#  (Sense.Client is NOT removed: on LTSC 24H2 it is a permanent CBS package, Remove-WindowsCapability -> 0x800f0825)
try {
  Get-AppxProvisionedPackage -Online -EA SilentlyContinue | Where-Object DisplayName -eq 'Microsoft.SecHealthUI' | ForEach-Object {
    $null = Remove-AppxProvisionedPackage -Online -PackageName $_.PackageName -EA SilentlyContinue
    W "  Provisioned package removed: $($_.DisplayName)"
  }
  foreach ($feat in @('MicrosoftWindowsPowerShellV2Root', 'MicrosoftWindowsPowerShellV2', 'WorkFolders-Client')) {
    $f = Get-WindowsOptionalFeature -Online -FeatureName $feat -EA SilentlyContinue
    if ($f -and $f.State -eq 'Enabled') {
      $null = Disable-WindowsOptionalFeature -Online -FeatureName $feat -NoRestart -EA SilentlyContinue
      W "  Feature disabled: $feat"
    }
  }
} catch { W "  DISM residue cleanup ERR: $($_.Exception.Message)" }
# v37: the WSL distro is imported (its ext4.vhdx lives in ProgramData\CachyWin\WSL\Ubuntu and stays); the
# imported rootfs tarball is a 28.6 MB duplicate of what the ISO already carries. docker.tgz/hello-world.tar
# stay for Setup-WSL2-Docker.sh (offline re-setup of a new distro).
$wslRootfs = 'C:\ProgramData\CachyWin\WSL\rootfs.tar.gz'
if ((Test-Path $wslRootfs) -and (Test-Path 'C:\ProgramData\CachyWin\WSL\Ubuntu\ext4.vhdx')) {
  Remove-Item $wslRootfs -Force -EA SilentlyContinue
  W "  WSL staged rootfs removed: $(!(Test-Path $wslRootfs))"
}

# v39: DISM StartComponentCleanup/ResetBase resta eseguito ANCHE su golden. Saltarlo guadagnava ~48 s
# di convergenza ma lasciava il component store non ripulito: la prima manutenzione settimanale lo
# ripuliva (28 s -> 75 s) con TrustedInstaller attivo -> drift audit +1 svc (WARN) e C: +0,45 GB. Il
# guadagno non vale la regressione (misurato nell'E2E golden): qui si tiene lo store pulito a fine deploy.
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

# v46: Reserved Storage off (~7 GB on C:, 0 RAM), redundant native UIs hidden (resmon/perfmon/taskschd.msc/
# firewall.cpl/WF.msc/cleanmgr), dead LCU/log/WER/dump files removed. DriverStore duplicates: weekly maintenance.
$slimScript = 'C:\Program Files\CachyWin\CachyWin-SystemSlim.ps1'
if (Test-Path $slimScript) {
  try {
    $sl = & $slimScript -FirstBoot
    W "[8a] SystemSlim: reserved=$($sl.reservedStorage) uiHidden=$(@($sl.uiHiddenNow).Count) lcu=$($sl.lcuCacheMB)MB logs=$($sl.logsMB)MB"
  } catch { W "  SystemSlim ERR: $($_.Exception.Message)" }
}

# ---------------------------------------------------------------------------
# [8b] v40: LZX on static application folders (measured: -1.8 GB on C:), low priority, capped; maintenance does the rest
# ---------------------------------------------------------------------------
$dcScript = 'C:\Program Files\CachyWin\CachyWin-DiskCompact.ps1'
if (Test-Path $dcScript) {
  try { $dc = & $dcScript -MaxSeconds 240; W "[8b] DiskCompact: +$($dc.gainedMB) MB in $($dc.durationSec)s, folders $($dc.done)/$($dc.folders)" } catch { W "  DiskCompact ERR: $($_.Exception.Message)" }
}

# ---------------------------------------------------------------------------
# [9/10] Ghost Drive Letter Cleanup + Remove All Leftovers & Duplicate Shortcuts
# ---------------------------------------------------------------------------
W "[9/10] Cleaning ghost drive letters (RAW/0B), duplicates, and leftovers..."
try {
  Get-Volume -ErrorAction SilentlyContinue | Where-Object { $_.DriveLetter -and $_.DriveLetter -ne 'C' -and $_.DriveType -notin 'CD-ROM', 'Removable' } | ForEach-Object {
    $dl = $_.DriveLetter
    if ([string]::IsNullOrWhiteSpace($_.FileSystem) -or [int64]$_.Size -le 0 -or $_.DriveType -eq 'Unknown') {
      & mountvol.exe "${dl}:" /d 2>&1 | Out-Null
      W "  Removed ghost drive letter ${dl}:"
    }
  }
} catch {}

# Netinstall: rimuove la partizione temporanea CWNET (solo se sullo stesso disco di C:, subito dopo
# C: e col marcatore del launcher WinPE) e restituisce lo spazio a C:. Nessun effetto sulle altre ISO.
try {
  $cw = Get-Volume -FileSystemLabel 'CWNET' -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($cw) {
    $cwPart = $cw | Get-Partition -ErrorAction Stop
    $cPart = Get-Partition -DriveLetter C -ErrorAction Stop
    $marker = Test-Path -LiteralPath ($cw.Path + 'CWNET.marker')
    if ($marker -and $cwPart.DiskNumber -eq $cPart.DiskNumber -and $cwPart.PartitionNumber -eq ($cPart.PartitionNumber + 1)) {
      Copy-Item -LiteralPath ($cw.Path + 'netinstall.log') 'C:\ProgramData\CachyWin\netinstall.log' -Force -ErrorAction SilentlyContinue
      $cwPart | Remove-Partition -Confirm:$false -ErrorAction Stop
      $max = (Get-PartitionSupportedSize -DriveLetter C -ErrorAction Stop).SizeMax
      Resize-Partition -DriveLetter C -Size $max -ErrorAction Stop
      W "  Netinstall: CWNET rimossa, C: esteso a $([math]::Round($max/1GB,1)) GB"
    } else { W '  Netinstall: volume CWNET non riconosciuto, lasciato intatto' }
  }
} catch { W "  Netinstall CWNET ERR: $($_.Exception.Message)" }

# v47: driver report (devices without a driver, network adapters) while C:\Drivers_Extra still exists. Report only: Setup already installed it.
$drvScript = 'C:\Program Files\CachyWin\CachyWin-Drivers.ps1'
if (Test-Path $drvScript) {
  try { W "[8c] $(@(& $drvScript)[0])" } catch { W "  Drivers ERR: $($_.Exception.Message)" }
}

foreach ($dir in @('C:\ReviOS','C:\Installers','C:\Drivers_Extra','C:\Licenses','C:\Dev','C:\wimwork','C:\build_gpui')) {
  if (Test-Path $dir) { Remove-Item $dir -Recurse -Force -EA 0 }
}
Remove-Item 'C:\prep.log','C:\Windows\Temp\revios_cli.log' -Force -EA 0
Remove-Item 'C:\Users\Public\Desktop\Argus.lnk' -Force -EA 0
Get-ChildItem 'C:\Users\*\Desktop\DigUp.lnk' -EA SilentlyContinue | Remove-Item -Force -EA 0
# v35: Revision Tool (installed for the ReviOS playbook) stays in Start menu, but its Desktop
# icon duplicates Orbit and is removed.
Remove-Item 'C:\Users\Public\Desktop\Revision Tool.lnk' -Force -EA 0
Get-ChildItem 'C:\Users\*\Desktop\Revision Tool.lnk' -Force -EA SilentlyContinue | Remove-Item -Force -EA 0

# ---------------------------------------------------------------------------
# [10/11] v36: Zero-Touch Maintenance + Update-Drift Self-Healing + Golden Snapshot
# ---------------------------------------------------------------------------
W "[10/11] Registering CachyWin-Maintenance (weekly) & CachyWin-SelfHeal-WU (Event 19/43) + golden drift snapshot..."
$cw = 'C:\Program Files\CachyWin'
$maintScript = Join-Path $cw 'CachyWin-Maintenance.ps1'
$selfScript  = Join-Path $cw 'CachyWin-SelfHeal.ps1'
if (Test-Path $maintScript) {
  try {
    $mA = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\Program Files\CachyWin\CachyWin-Maintenance.ps1"'
    $mT = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Sunday -At 3:30am
    $mS = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Hours 2)
    $mP = New-ScheduledTaskPrincipal -UserId 'NT AUTHORITY\SYSTEM' -LogonType ServiceAccount -RunLevel Highest
    Register-ScheduledTask -TaskName 'CachyWin-Maintenance' -Action $mA -Trigger $mT -Settings $mS -Principal $mP -Description 'CachyWin weekly zero-touch maintenance, LGPO re-apply and drift audit' -Force | Out-Null
    W "  Task CachyWin-Maintenance registered"
  } catch { W "  CachyWin-Maintenance register ERR: $($_.Exception.Message)" }
}
if (Test-Path $selfScript) {
  # v36: register via task XML (schtasks /MO quoting of the event query is unreliable under PowerShell 5.1)
  $selfXmlPath = 'C:\Windows\Temp\cachywin-selfheal.xml'
  $selfXml = @'
<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.4" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo>
    <Description>CachyWin Self-Healing after Windows Update (Event ID 19/43)</Description>
  </RegistrationInfo>
  <Triggers>
    <EventTrigger>
      <Enabled>true</Enabled>
      <Subscription>&lt;QueryList&gt;&lt;Query Id="0" Path="System"&gt;&lt;Select Path="System"&gt;*[System[Provider[@Name='Microsoft-Windows-WindowsUpdateClient'] and (EventID=19 or EventID=43)]]&lt;/Select&gt;&lt;/Query&gt;&lt;/QueryList&gt;</Subscription>
    </EventTrigger>
  </Triggers>
  <Principals>
    <Principal id="Author">
      <UserId>S-1-5-18</UserId>
      <RunLevel>HighestAvailable</RunLevel>
    </Principal>
  </Principals>
  <Settings>
    <MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>
    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>
    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>
    <StartWhenAvailable>true</StartWhenAvailable>
    <RunOnlyIfIdle>false</RunOnlyIfIdle>
    <AllowStartOnDemand>true</AllowStartOnDemand>
    <Enabled>true</Enabled>
    <Hidden>false</Hidden>
    <ExecutionTimeLimit>PT30M</ExecutionTimeLimit>
  </Settings>
  <Actions Context="Author">
    <Exec>
      <Command>powershell.exe</Command>
      <Arguments>-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\Program Files\CachyWin\CachyWin-SelfHeal.ps1"</Arguments>
    </Exec>
  </Actions>
</Task>
'@
  Set-Content -Path $selfXmlPath -Value $selfXml -Encoding Unicode -Force
  & schtasks.exe /Create /TN "CachyWin-SelfHeal-WU" /XML $selfXmlPath /F 2>&1 | Out-Null
  W "  Task CachyWin-SelfHeal-WU registered rc=$LASTEXITCODE"
  Remove-Item $selfXmlPath -Force -EA 0
}
# v41: weekly update check (check only: applying is manual unless autoApply is set). Before the golden snapshot.
$ctl = Join-Path $cw 'orbit.exe'
if (Test-Path $ctl) {
  $ut = Start-Process $ctl -ArgumentList '--install-update-task' -PassThru -WindowStyle Hidden
  if ($ut.WaitForExit(120000)) { W "  Task CachyWin-UpdateCheck rc=$($ut.ExitCode)" } else { W '  Task CachyWin-UpdateCheck TIMEOUT' }
}
try {
  New-Item -ItemType Directory -Force -Path 'C:\ProgramData\CachyWin' | Out-Null
  # v36 final: start the delayed-auto Spooler before the golden snapshot so the drift baseline is stable
  try { Start-Service Spooler -ErrorAction SilentlyContinue; Start-Sleep -Seconds 2 } catch {}
  # v49: stampante PDF (INF fuori catalogo nell'immagine Microsoft 26100.1742, evento 359 / errore 587)
  $pp = 'C:\Program Files\CachyWin\CachyWin-PrintToPdf.ps1'
  if (Test-Path $pp) { W "  PrintToPdf: $(& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $pp -Setup | Select-Object -Last 1)" }
  $gsvc = @(Get-Service | Where-Object { $_.Status -eq 'Running' } | ForEach-Object { $_.Name })
  $gtask = @(Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.TaskPath -notlike '\Microsoft\*' -and $_.TaskName -notlike 'CachyWin-*' } | ForEach-Object { ($_.TaskPath + $_.TaskName) })
  $gdrv = @(& driverquery.exe /fo csv /nh 2>$null | ForEach-Object { ($_ -split ',')[0].Trim('"') } | Where-Object { $_ })
  $gfilt = @(& fltmc.exe filters 2>$null | Select-Object -Skip 1 | ForEach-Object { ($_ -split '\s+')[0] } | Where-Object { $_ -and $_ -notmatch '^(Filter|Legacy|Frame|---)' })
  $golden = [ordered]@{ capturedAt=(Get-Date).ToString('o'); version='36'; runningServices=$gsvc; nonMicrosoftTasks=$gtask; kernelDrivers=$gdrv; minifilters=$gfilt }
  $golden | ConvertTo-Json -Depth 4 | Set-Content -Path 'C:\ProgramData\CachyWin\golden-state.json' -Encoding UTF8 -Force
  W ("  Golden drift snapshot: svc={0} tasks={1} drv={2} filters={3}" -f $gsvc.Count,$gtask.Count,$gdrv.Count,$gfilt.Count)
} catch { W "  Golden snapshot ERR: $($_.Exception.Message)" }
try {
  $init = [ordered]@{ version='1.0'; task='CachyWin-Maintenance'; startedAt=$null; finishedAt=$null; status='never'; durationSec=0; freeBeforeMB=0; freeAfterMB=0; reclaimedMB=0; dismCleanup=''; cleanupDownload=''; cleanupTemp=''; cleanupCbsLogs=''; trim=''; logCaps=''; lgpoReapply=''; driftAuditOk=$false; driftNewServices=@(); driftNewTasks=@(); driftNewDrivers=@(); driftNewFilters=@(); notes=@('Prima esecuzione settimanale non ancora effettuata') }
  $init | ConvertTo-Json -Depth 4 | Set-Content -Path 'C:\ProgramData\CachyWin\maintenance-last.json' -Encoding UTF8 -Force
} catch {}

# ---------------------------------------------------------------------------
# v42 GOLDEN-ONLY: persistenza Shell di sessione + ri-arma autologon one-shot
# ---------------------------------------------------------------------------
# Solo su immagine golden: il generalize (sysprep) ricrea un profilo DevUser nuovo e consuma gli
# autologon residui dell'unattend (LogonCount) con i reboot extra (OEM activation + settle + finalizer).
# Quando il conteggio si esaurisce Windows azzera AutoAdminLogon e cancella DefaultPassword: al boot
# successivo DevUser non entra piu' in sessione, quindi cachywin-shell/Smooth non parte (check
# "session shell" FAIL). In piu', con i reboot forzati la Shell scritta in HKCU da CachyWin-Smooth non
# viene sempre scaricata su NTUSER.DAT del profilo generalizzato.
# Qui, SOLO su golden, riscriviamo in modo affidabile la Shell nel profilo ATTIVO di DevUser (live se
# l'hive e' caricato, altrimenti caricando NTUSER.DAT offline) e ri-armiamo un autologon temporaneo
# (one-shot, come da design dell'unattend) usando la password di laboratorio gia' presente nella
# risposta automatica dell'ISO. Su install normale ($Golden=$false) questo blocco e' interamente saltato.
if ($Golden) {
  W "[golden] Persistenza Shell DevUser + ri-arma autologon one-shot..."
  $shellv = '"C:\Program Files\CachyWin\cachywin-shell.exe"'
  try {
    $sid = (New-Object System.Security.Principal.NTAccount($env:COMPUTERNAME, 'DevUser')).Translate([System.Security.Principal.SecurityIdentifier]).Value
    $pil = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$sid"
    $prof = (Get-ItemProperty -Path $pil -Name ProfileImagePath -ErrorAction Stop).ProfileImagePath
    W "  DevUser SID=$sid profilo=$prof"
    $wlSub = 'Software\Microsoft\Windows NT\CurrentVersion\Winlogon'
    if (Test-Path "Registry::HKEY_USERS\$sid") {
      # hive gia' caricato (DevUser loggato): scrittura live + flush esplicito su NTUSER.DAT
      # (RegFlushKey) cosi' il valore sopravvive ai reboot forzati senza dipendere dal lazy-flush.
      $rk = [Microsoft.Win32.Registry]::Users.CreateSubKey("$sid\$wlSub")
      $rk.SetValue('Shell', $shellv, [Microsoft.Win32.RegistryValueKind]::String)
      $rk.Flush(); $rk.Close()
      W "  Shell impostata live+flush in HKU\$sid"
    } else {
      # hive non caricato: carica NTUSER.DAT offline, scrivi, scarica
      $dat = Join-Path $prof 'NTUSER.DAT'
      cmd /c "reg load HKU\CWFIX `"$dat`"" | Out-Null
      cmd /c "reg add `"HKU\CWFIX\$wlSub`" /v Shell /t REG_SZ /d $shellv /f" | Out-Null
      [gc]::Collect(); Start-Sleep -Milliseconds 500
      cmd /c 'reg unload HKU\CWFIX' | Out-Null
      W "  Shell impostata offline in $dat"
    }
  } catch { W "  Shell golden ERR: $($_.Exception.Message)" }
  try {
    $wl = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
    Set-ItemProperty -Path $wl -Name AutoAdminLogon   -Value '1'               -Type String -Force
    Set-ItemProperty -Path $wl -Name DefaultUserName  -Value 'DevUser'         -Type String -Force
    Set-ItemProperty -Path $wl -Name DefaultDomainName -Value $env:COMPUTERNAME -Type String -Force
    Set-ItemProperty -Path $wl -Name DefaultPassword  -Value 'DevWin11!2026'   -Type String -Force
    Set-ItemProperty -Path $wl -Name AutoLogonCount   -Value 2                 -Type DWord  -Force
    W "  Autologon one-shot ri-armato (DevUser, count=2)"
  } catch { W "  Autologon golden ERR: $($_.Exception.Message)" }
}

# ---------------------------------------------------------------------------
# [11/11] Start CachyWin-Optimizer and Self-Delete V36-PostBootFinalize
# ---------------------------------------------------------------------------
W "[11/11] Starting CachyWin-Optimizer & removing V36-PostBootFinalize..."
Start-ScheduledTask -TaskName 'CachyWin-Optimizer' -ErrorAction SilentlyContinue
cmd /c 'schtasks /Delete /TN V35-PostBootFinalize /F >nul 2>&1'
cmd /c 'schtasks /Delete /TN V36-PostBootFinalize /F >nul 2>&1'

W "=== V36-PostBootFinalize COMPLETE ==="
Stop-Transcript -ErrorAction SilentlyContinue
