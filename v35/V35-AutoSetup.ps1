$ErrorActionPreference = 'Continue'
New-Item -ItemType Directory -Force -Path 'C:\Windows\Logs' | Out-Null
$Log = 'C:\Windows\Logs\V35-AutoSetup.log'
Start-Transcript -Path $Log -Append -ErrorAction SilentlyContinue
function W($m) { Write-Host "[$(Get-Date -Format 'HH:mm:ss')] $m" }

function New-AppShortcut($name, $target, $argsStr = '', $onDesktop = $true, $runAsAdmin = $false) {
  if (-not (Test-Path $target)) { return }
  $wsh = New-Object -ComObject WScript.Shell
  $startMenu = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'
  $dirs = @($startMenu)
  if ($onDesktop) { $dirs += [Environment]::GetFolderPath('Desktop') }
  foreach ($dir in $dirs) {
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $lnkPath = Join-Path $dir "$name.lnk"
    $lnk = $wsh.CreateShortcut($lnkPath)
    $lnk.TargetPath = $target
    if ($argsStr) { $lnk.Arguments = $argsStr }
    $lnk.IconLocation = "$target,0"
    $lnk.Save()
    if ($runAsAdmin -and (Test-Path $lnkPath)) {
      $bytes = [System.IO.File]::ReadAllBytes($lnkPath)
      if ($bytes.Length -gt 0x15) {
        $bytes[0x15] = $bytes[0x15] -bor 0x20
        [System.IO.File]::WriteAllBytes($lnkPath, $bytes)
      }
    }
  }
}

W "=== V35-AutoSetup START (Rust GPUI Control, Adaptive Tuning, Dev Pack, 100% offline, zero popup) ==="

# ---------------------------------------------------------------------------
# [1/7] Pre-install VC_redist v14 + RevisionTool + Run ReviOS 26.10 Playbook
# ---------------------------------------------------------------------------
$vcExe = 'C:\ReviOS\Playbook\Executables\vc_redist.x64.exe'
if (Test-Path $vcExe) {
  W "[1a/7] Installing VC_redist v14 offline..."
  $p = Start-Process -FilePath $vcExe -ArgumentList '/install /quiet /norestart' -Wait -PassThru -WindowStyle Hidden
  W "  vc_redist rc=$($p.ExitCode)"
}
$rtSetup = 'C:\ReviOS\Playbook\Executables\RevisionTool-Setup.exe'
if (Test-Path $rtSetup) {
  W "[1b/7] Installing RevisionTool offline..."
  $p = Start-Process -FilePath $rtSetup -ArgumentList '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP- /ALLUSERS' -Wait -PassThru -WindowStyle Hidden
  W "  RevisionTool rc=$($p.ExitCode)"
  $wdir = 'C:\Program Files\Revision Tool\packages\winsxs'
  New-Item -ItemType Directory -Force -Path $wdir | Out-Null
  if (Test-Path 'C:\ReviOS\WinSxS_CABs') {
    Copy-Item 'C:\ReviOS\WinSxS_CABs\*.cab' $wdir -Force -ErrorAction SilentlyContinue
  }
}

$cliExe = 'C:\ReviOS\CLI\TrustedUninstaller.CLI.exe'
$pbDir  = 'C:\ReviOS\Playbook'
if ((Test-Path $cliExe) -and (Test-Path $pbDir)) {
  W "[1c/7] Running TrustedUninstaller.CLI (ReviOS 26.10 offline)..."
  $opts = @(
    "`"$pbDir`"",
    'disable-defender',
    'disable-hibernate',
    'remove-edge',
    'remove-onedrive',
    'remove-winsxs-ai',
    'remove-teams',
    'remove-appx-photos',
    'remove-appx-devhome',
    'remove-appx-xbox',
    'remove-appx-yourphone',
    'configure-darkmode',
    'configure-lcm',
    'configure-te',
    'remove-pinned-items-startmenu'
  ) -join ' '
  $reviLog = 'C:\Windows\Temp\revios_cli.log'
  $p = Start-Process -FilePath 'cmd.exe' -ArgumentList "/c cd /d `"C:\ReviOS\CLI`" && TrustedUninstaller.CLI.exe $opts > `"$reviLog`" 2>&1" -PassThru -WindowStyle Hidden
  if (-not $p.WaitForExit(600000)) {
    W "WARN: TrustedUninstaller.CLI timeout after 600s, killing..."
    try { $p.Kill() } catch {}
  }
  W "TrustedUninstaller.CLI exit code=$($p.ExitCode)"
}

$revitool = 'C:\Program Files\Revision Tool\revitool.exe'
if (Test-Path $revitool) {
  foreach ($pkg in @('defender-removal', 'telemetry-removal', 'ai-removal', 'onedrive-removal', 'xbox-removal', 'system-components-removal')) {
    $rp = Start-Process -FilePath $revitool -ArgumentList "winpackage --install $pkg" -Wait -PassThru -WindowStyle Hidden -ErrorAction SilentlyContinue
    W "  revitool $pkg rc=$($rp.ExitCode)"
  }
}

# ---------------------------------------------------------------------------
# [2/7] Install Helium Browser OFFLINE & set as default browser
# ---------------------------------------------------------------------------
W "[2/7] Installing Helium Browser offline..."
$heliumInst = 'C:\Installers\helium-installer.exe'
$heliumExe  = Join-Path $env:LOCALAPPDATA 'imput\Helium\Application\chrome.exe'
if ((Test-Path $heliumInst) -and -not (Test-Path $heliumExe)) {
  $hp = Start-Process -FilePath $heliumInst -ArgumentList '--do-not-launch-chrome' -PassThru -WindowStyle Hidden
  if ($hp) { $null = $hp.WaitForExit(120000) }
  W "Helium installer rc=$($hp.ExitCode) exeExists=$(Test-Path $heliumExe)"
}
if (Test-Path $heliumExe) {
  New-AppShortcut 'Helium' $heliumExe '' $true
  if (Test-Path 'C:\Windows\Setup\Scripts\Set-HeliumDefault.ps1') {
    & 'C:\Windows\Setup\Scripts\Set-HeliumDefault.ps1'
    $roCmd = 'powershell.exe -WindowStyle Hidden -NoProfile -ExecutionPolicy Bypass -File "C:\Windows\Setup\Scripts\Set-HeliumDefault.ps1"'
    & reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\RunOnce" /v "SetHeliumDefaultPostReboot" /t REG_SZ /d $roCmd /f | Out-Null
  }
}

# ---------------------------------------------------------------------------
# [3/7] Install DevTools, Everything, Full Free Rust App Suite & Control Center
# ---------------------------------------------------------------------------
W "[3/7] Installing DevTools, Everything, Rust App Suite, Dev Pack & Control Center..."
$devDir = 'C:\Installers\DevTools'
if (Test-Path "$devDir\7zip.msi") {
  $p = Start-Process msiexec.exe -ArgumentList "/i `"$devDir\7zip.msi`" /qn /norestart" -Wait -PassThru -WindowStyle Hidden
  W "  7-Zip rc=$($p.ExitCode)"
}
if (Test-Path "$devDir\git.exe") {
  $p = Start-Process "$devDir\git.exe" -ArgumentList '/VERYSILENT /NORESTART /NOCANCEL /SP- /CLOSEAPPLICATIONS' -Wait -PassThru -WindowStyle Hidden
  W "  Git rc=$($p.ExitCode)"
}
if (Test-Path "$devDir\nodejs.msi") {
  $p = Start-Process msiexec.exe -ArgumentList "/i `"$devDir\nodejs.msi`" /qn /norestart" -Wait -PassThru -WindowStyle Hidden
  W "  Node.js rc=$($p.ExitCode)"
}
if (Test-Path "$devDir\python.exe") {
  $p = Start-Process "$devDir\python.exe" -ArgumentList '/quiet InstallAllUsers=1 PrependPath=1 Include_test=0' -Wait -PassThru -WindowStyle Hidden
  W "  Python rc=$($p.ExitCode)"
}
if (Test-Path "$devDir\Everything.msi") {
  $p = Start-Process msiexec.exe -ArgumentList "/i `"$devDir\Everything.msi`" /qn /norestart EVERYTHING_SERVICE=1 START_ON_STARTUP=0 DESKTOP_SHORTCUT=0" -Wait -PassThru -WindowStyle Hidden
  W "  Everything rc=$($p.ExitCode)"
  New-AppShortcut 'Everything' 'C:\Program Files\Everything\Everything.exe' '' $true
}

# Rust 1: Argus Task Manager (Rust + GPUI)
if (Test-Path "$devDir\Argus-setup.exe") {
  $p = Start-Process "$devDir\Argus-setup.exe" -ArgumentList '/S' -PassThru -WindowStyle Hidden
  if ($p) { $null = $p.WaitForExit(60000) }
  W "  Argus rc=$($p.ExitCode) exists=$(Test-Path 'C:\Program Files\Argus\argus.exe')"
  New-AppShortcut 'Argus Task Manager' 'C:\Program Files\Argus\argus.exe' '' $true
}

# Rust 2: RustyFiles File Manager (Portable -> Program Files)
if (Test-Path "$devDir\RustyFiles") {
  New-Item -ItemType Directory -Force -Path 'C:\Program Files\RustyFiles' | Out-Null
  Copy-Item "$devDir\RustyFiles\*" 'C:\Program Files\RustyFiles\' -Recurse -Force -ErrorAction SilentlyContinue
  $rfExe = 'C:\Program Files\RustyFiles\rustyfiles.exe'
  W "  RustyFiles staged exists=$(Test-Path $rfExe)"
  New-AppShortcut 'RustyFiles' $rfExe '' $true
}

# Rust 3: DigUp Semantic Search (Tauri/Rust -> C:\Program Files\DigUp)
if (Test-Path "$devDir\DigUp-setup.exe") {
  $p = Start-Process "$devDir\DigUp-setup.exe" -ArgumentList '/S /D=C:\Program Files\DigUp' -PassThru -WindowStyle Hidden
  if ($p) { $null = $p.WaitForExit(60000) }
  W "  DigUp rc=$($p.ExitCode) exists=$(Test-Path 'C:\Program Files\DigUp\DigUp.exe')"
  New-AppShortcut 'DigUp Search' 'C:\Program Files\DigUp\DigUp.exe' '' $true
}

# Rust 4: WezTerm (Rust GPU Terminal + context menu + config)
if (Test-Path "$devDir\WezTerm-setup.exe") {
  $p = Start-Process "$devDir\WezTerm-setup.exe" -ArgumentList '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP-' -PassThru -WindowStyle Hidden
  if ($p) { $null = $p.WaitForExit(60000) }
  W "  WezTerm rc=$($p.ExitCode) exists=$(Test-Path 'C:\Program Files\WezTerm\wezterm-gui.exe')"
  $wezCfg = @'
local wezterm = require 'wezterm'
local config = wezterm.config_builder()
config.default_prog = { 'powershell.exe', '-NoLogo' }
config.color_scheme = 'Catppuccin Mocha'
config.window_background_opacity = 0.96
config.enable_scroll_bar = false
config.use_fancy_tab_bar = false
config.hide_tab_bar_if_only_one_tab = true
config.font_size = 10.5
config.front_end = 'OpenGL'
return config
'@
  Set-Content -Path (Join-Path $env:USERPROFILE '.wezterm.lua') -Value $wezCfg -Encoding ASCII -Force
  New-AppShortcut 'WezTerm' 'C:\Program Files\WezTerm\wezterm-gui.exe' '' $true
  & reg.exe add "HKCU\Software\Classes\Directory\Background\shell\WezTerm" /ve /t REG_SZ /d "Open in WezTerm" /f | Out-Null
  & reg.exe add "HKCU\Software\Classes\Directory\Background\shell\WezTerm" /v Icon /t REG_SZ /d "C:\Program Files\WezTerm\wezterm-gui.exe,0" /f | Out-Null
  & reg.exe add "HKCU\Software\Classes\Directory\Background\shell\WezTerm\command" /ve /t REG_SZ /d "`"C:\Program Files\WezTerm\wezterm-gui.exe`" start --cwd `"%V`"" /f | Out-Null
  & reg.exe add "HKCU\Software\Classes\Directory\shell\WezTerm" /ve /t REG_SZ /d "Open in WezTerm" /f | Out-Null
  & reg.exe add "HKCU\Software\Classes\Directory\shell\WezTerm\command" /ve /t REG_SZ /d "`"C:\Program Files\WezTerm\wezterm-gui.exe`" start --cwd `"%1`"" /f | Out-Null
}

# Rust 5: Zed IDE (Rust + GPUI -> replace Notepad associations)
$zedExe = Join-Path $env:LOCALAPPDATA 'Programs\Zed\Zed.exe'
if (Test-Path "$devDir\Zed-setup.exe") {
  $p = Start-Process "$devDir\Zed-setup.exe" -ArgumentList '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP-' -PassThru -WindowStyle Hidden
  if ($p) { $null = $p.WaitForExit(90000) }
  W "  Zed rc=$($p.ExitCode) exists=$(Test-Path $zedExe)"
  New-AppShortcut 'Zed' $zedExe '' $true
  if (Test-Path $zedExe) {
    & reg.exe add "HKCU\Software\Classes\CachyWin.Zed\shell\open\command" /ve /t REG_SZ /d "`"$zedExe`" `"%1`"" /f | Out-Null
    & reg.exe add "HKCU\Software\Classes\CachyWin.Zed\DefaultIcon" /ve /t REG_SZ /d "`"$zedExe`",0" /f | Out-Null
    foreach ($ext in @('.txt','.md','.json','.toml','.yml','.yaml','.log','.ini','.ps1','.rs','.py','.js','.ts','.sh')) {
      & reg.exe add "HKCU\Software\Classes\$ext" /ve /t REG_SZ /d "CachyWin.Zed" /f | Out-Null
    }
  }
}

# Rust 6: Oculante Image Viewer (Rust egui -> default image viewer)
$ocExe = 'C:\Program Files\Oculante\oculante.exe'
if (Test-Path "$devDir\oculante.exe") {
  New-Item -ItemType Directory -Force -Path 'C:\Program Files\Oculante' | Out-Null
  Copy-Item "$devDir\oculante.exe" $ocExe -Force
  W "  Oculante staged exists=$(Test-Path $ocExe)"
  New-AppShortcut 'Oculante' $ocExe '' $false
  if (Test-Path $ocExe) {
    & reg.exe add "HKCU\Software\Classes\CachyWin.Oculante\shell\open\command" /ve /t REG_SZ /d "`"$ocExe`" `"%1`"" /f | Out-Null
    & reg.exe add "HKCU\Software\Classes\CachyWin.Oculante\DefaultIcon" /ve /t REG_SZ /d "`"$ocExe`",0" /f | Out-Null
    foreach ($ext in @('.png','.jpg','.jpeg','.bmp','.gif','.avif','.ico','.tiff')) {
      & reg.exe add "HKCU\Software\Classes\$ext" /ve /t REG_SZ /d "CachyWin.Oculante" /f | Out-Null
    }
  }
}

# Rust 7: Expanded Rust CLI Power Pack (rg, fd, bat, uv, uvx, sccache, eza, biome, npiperelay) + compact ordered PATH
if (Test-Path "$devDir\rust_cli") {
  $binDir = 'C:\Program Files\CachyWin\bin'
  New-Item -ItemType Directory -Force -Path $binDir | Out-Null
  Copy-Item "$devDir\rust_cli\*.exe" $binDir -Force -ErrorAction SilentlyContinue
  $curPath = [Environment]::GetEnvironmentVariable('Path', 'Machine')
  $parts = @($binDir)
  foreach ($seg in ($curPath -split ';')) {
    $t = $seg.Trim()
    if ($t -and ($parts -notcontains $t)) { $parts += $t }
  }
  [Environment]::SetEnvironmentVariable('Path', ($parts -join ';'), 'Machine')
  W "  Rust CLI Power Pack added first in Machine PATH ($((Get-ChildItem $binDir -Filter '*.exe').Count) tools)"
}

# Rust 8: CachyWin Control Center (Rust + GPUI) shortcut with RunAsAdmin flag
$ctrlExe = 'C:\Program Files\CachyWin\cachywin-control.exe'
if (Test-Path $ctrlExe) {
  New-AppShortcut 'CachyWin Control' $ctrlExe '' $true $true
  W "  CachyWin Control shortcut created (Admin=True)"
}

# Remove duplicate desktop shortcuts immediately
$deskPath = [Environment]::GetFolderPath('Desktop')
foreach ($dup in @(
  'C:\Users\Public\Desktop\Everything.lnk',
  'C:\Users\Public\Desktop\Argus.lnk',
  (Join-Path $deskPath 'DigUp.lnk')
)) {
  if (Test-Path $dup) { Remove-Item -LiteralPath $dup -Force -ErrorAction SilentlyContinue }
}

$cs = Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue
if (($cs.Manufacturer -match 'QEMU|Red Hat|KVM' -or $cs.Model -match 'QEMU|Standard PC') -and (Test-Path "$devDir\qemu-ga-x86_64.msi")) {
  $p = Start-Process msiexec.exe -ArgumentList "/i `"$devDir\qemu-ga-x86_64.msi`" /qn /norestart" -Wait -PassThru -WindowStyle Hidden
  W "  QEMU-GA rc=$($p.ExitCode)"
}

# ---------------------------------------------------------------------------
# [4/7] v35 Deep Optimizations (Boot, VBS Optout, SvcHost Merge, DWM, Power, Adaptive MM)
# ---------------------------------------------------------------------------
W "[4/7] Applying v35 deep kernel, VBS optout, SvcHost, hardware & AC/DC optimizations..."

& bcdedit.exe /set hypervisorlaunchtype auto 2>&1 | Out-Null
& bcdedit.exe /set vsmlaunchtype off 2>&1 | Out-Null
& bcdedit.exe /set loadoptions "DISABLE-VBS,DISABLE-LSA-ISO" 2>&1 | Out-Null
& bcdedit.exe /set disabledynamictick yes 2>&1 | Out-Null
& bcdedit.exe /set tscsyncpolicy enhanced 2>&1 | Out-Null
& bcdedit.exe /set bootux disabled 2>&1 | Out-Null
& bcdedit.exe /set quietboot yes 2>&1 | Out-Null
& bcdedit.exe /timeout 0 2>&1 | Out-Null
cmd /c 'bcdedit /deletevalue useplatformclock >nul 2>&1'

& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control" /v SvcHostSplitThresholdInKB /t REG_DWORD /d 67108864 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard" /v HyperVVirtualizationBasedSecurityOptout /t REG_DWORD /d 1 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard" /v EnableVirtualizationBasedSecurity /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard" /v RequirePlatformSecurityFeatures /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity" /v Enabled /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\KeyGuard" /v Enabled /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\CredentialGuard" /v LsaCfgFlags /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\SystemGuard" /v Enabled /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\Lsa" /v LsaCfgFlags /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management" /v FeatureSettingsOverride /t REG_DWORD /d 3 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management" /v FeatureSettingsOverrideMask /t REG_DWORD /d 3 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\Power\PowerThrottling" /v PowerThrottlingOff /t REG_DWORD /d 1 /f | Out-Null

# Scheduler, Threaded DPC, Timers, GPU TDR 10s, GameDVR OFF, MMCSS
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\PriorityControl" /v Win32PrioritySeparation /t REG_DWORD /d 38 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\PriorityControl" /v IRQ8Priority /t REG_DWORD /d 1 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\kernel" /v GlobalTimerResolutionRequests /t REG_DWORD /d 1 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\kernel" /v ThreadDpcEnable /t REG_DWORD /d 1 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\kernel" /v DistributeTimers /t REG_DWORD /d 1 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\GraphicsDrivers" /v HwSchMode /t REG_DWORD /d 2 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\GraphicsDrivers" /v TdrDelay /t REG_DWORD /d 10 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\GraphicsDrivers" /v TdrDdiDelay /t REG_DWORD /d 10 /f | Out-Null
& reg.exe add "HKLM\SOFTWARE\Policies\Microsoft\Windows\GameDVR" /v AllowGameDVR /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKCU\System\GameConfigStore" /v GameDVR_Enabled /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKCU\System\GameConfigStore" /v GameDVR_FSEBehaviorMode /t REG_DWORD /d 2 /f | Out-Null
& reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\GameDVR" /v AppCaptureEnabled /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile" /v SystemResponsiveness /t REG_DWORD /d 10 /f | Out-Null
& reg.exe add "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile" /v NetworkThrottlingIndex /t REG_DWORD /d 0xffffffff /f | Out-Null
& reg.exe add "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games" /v "GPU Priority" /t REG_DWORD /d 8 /f | Out-Null
& reg.exe add "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games" /v "Priority" /t REG_DWORD /d 6 /f | Out-Null
& reg.exe add "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games" /v "Scheduling Category" /t REG_SZ /d "High" /f | Out-Null
& reg.exe add "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games" /v "SFIO Priority" /t REG_SZ /d "High" /f | Out-Null

# Balanced DWM Visuals + 1:1 Mouse + Flip Model + Audio Ducking Off (HKCU current user)
& reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" /v EnableTransparency /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKCU\Control Panel\Desktop" /v FontSmoothing /t REG_SZ /d "2" /f | Out-Null
& reg.exe add "HKCU\Control Panel\Desktop" /v FontSmoothingType /t REG_DWORD /d 2 /f | Out-Null
& reg.exe add "HKCU\Control Panel\Desktop" /v DragFullWindows /t REG_SZ /d "1" /f | Out-Null
& reg.exe add "HKCU\Control Panel\Desktop\WindowMetrics" /v MinAnimate /t REG_SZ /d "0" /f | Out-Null
& reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects" /v VisualFXSetting /t REG_DWORD /d 3 /f | Out-Null
& reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v TaskbarAnimations /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v SnapAssist /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v IconsOnly /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKCU\Software\Microsoft\Windows\DWM" /v EnableAeroPeek /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKCU\Control Panel\Mouse" /v MouseSpeed /t REG_SZ /d "0" /f | Out-Null
& reg.exe add "HKCU\Control Panel\Mouse" /v MouseThreshold1 /t REG_SZ /d "0" /f | Out-Null
& reg.exe add "HKCU\Control Panel\Mouse" /v MouseThreshold2 /t REG_SZ /d "0" /f | Out-Null
& reg.exe add "HKCU\Control Panel\Mouse" /v MouseSensitivity /t REG_SZ /d "10" /f | Out-Null
& reg.exe add "HKCU\Software\Microsoft\DirectX\UserGpuPreferences" /v DirectXUserGlobalSettings /t REG_SZ /d "VRROptimizeEnable=0;SwapEffectUpgradeEnable=1;" /f | Out-Null
& reg.exe add "HKCU\Software\Microsoft\Multimedia\Audio" /v UserDuckingPreference /t REG_DWORD /d 3 /f | Out-Null

# Ultimate Performance + NVMe APST 0 ms + C-State C1E Cap + PERFEPP=0 + Thread Director + Dynamic AC/DC Config
& powercfg.exe /h off 2>&1 | Out-Null
$subDisk = '0012ee47-9041-4b5d-9b77-535fba8b1442'
$nvmeTo  = 'd639518a-e56d-4345-8af2-b9f32fb26109'
$nvmeNop = 'fc7372b6-ab2d-43ee-8797-15e9841f2cca'
$subCpu  = '54533251-82be-4824-96c1-47b60b740d00'
$idleMax = '9943e905-9a30-463f-b23a-4773e6f6e11b'
$perfEpp = '36687f9e-e3a5-4dbf-b1dc-15eb381c2863'
$hetPol  = '7f2f5cfa-f10c-4823-b5e1-e93ae85f46b5'
$hetThr  = '93b8b6dc-0698-4d1c-9ee4-0644e900c85d'
$hetSht  = 'bae08b81-2d5e-4688-ad6a-132433566544'
$shtThr  = '4b92d758-5a24-4851-a470-815d78aee119'

foreach ($pair in @(
  @($subDisk, $nvmeTo), @($subDisk, $nvmeNop),
  @($subCpu, $idleMax), @($subCpu, $perfEpp),
  @($subCpu, $hetPol), @($subCpu, $hetThr), @($subCpu, $hetSht), @($subCpu, $shtThr)
)) {
  & reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\Power\PowerSettings\$($pair[0])\$($pair[1])" /v Attributes /t REG_DWORD /d 2 /f 2>$null | Out-Null
}

$planGuid = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
$dupOut = (& powercfg.exe -duplicatescheme e9a42b02-d5df-448d-aa00-03f14749eb61 2>&1) | Out-String
if ($dupOut -match '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})') {
  $planGuid = $Matches[1]
  & powercfg.exe -setactive $planGuid 2>&1 | Out-Null
  & powercfg.exe -setacvalueindex $planGuid $subCpu CPMINCORES 100 2>&1 | Out-Null
  & powercfg.exe -setacvalueindex $planGuid $subCpu PROCTHROTTLEMIN 5 2>&1 | Out-Null
  & powercfg.exe -setacvalueindex $planGuid $subCpu $idleMax 1 2>&1 | Out-Null
  & powercfg.exe -setacvalueindex $planGuid $subCpu $perfEpp 0 2>&1 | Out-Null
  & powercfg.exe -setacvalueindex $planGuid $subDisk $nvmeTo 0 2>&1 | Out-Null
  & powercfg.exe -setacvalueindex $planGuid $subDisk $nvmeNop 0 2>&1 | Out-Null
  & powercfg.exe -setacvalueindex $planGuid $subCpu $hetPol 0 2>&1 | Out-Null
  & powercfg.exe -setacvalueindex $planGuid $subCpu $hetThr 2 2>&1 | Out-Null
  & powercfg.exe -setacvalueindex $planGuid $subCpu $hetSht 2 2>&1 | Out-Null
  & powercfg.exe -setacvalueindex $planGuid 2a737441-1930-4402-8d77-b2bebba308a3 48e6b7a6-50f5-4782-a5d4-53bb8f07e226 0 2>&1 | Out-Null
  & powercfg.exe -setacvalueindex $planGuid 501a4d13-42af-4429-9fd1-a8218c268e20 ee12f906-d277-404b-b6da-e5fa1a576df5 0 2>&1 | Out-Null
  & powercfg.exe -setactive $planGuid 2>&1 | Out-Null
  W "  Power plan AC: Ultimate Performance ($planGuid) with IDLESTATEMAX=1 PERFEPP=0"
}

# Save config.json v35 (dynamic AC/DC + SmartTrim + EcoQoS controllable live by CachyWin Control)
New-Item -ItemType Directory -Force -Path 'C:\Program Files\CachyWin' | Out-Null
$cfgJson = @"
{
  "powerMode": "auto",
  "smartTrimEnabled": true,
  "ecoQosEnabled": true,
  "timerResolution100ns": 5000,
  "standbyCheckSec": 30,
  "ultimatePlanGuid": "$planGuid",
  "balancedPlanGuid": "381b4222-f694-41f0-9685-ff5bb260df2e"
}
"@
Set-Content -Path 'C:\Program Files\CachyWin\config.json' -Value $cfgJson -Encoding ASCII -Force

$csc = 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$optCs  = 'C:\Program Files\CachyWin\CachyWin-Optimizer.cs'
$optExe = 'C:\Program Files\CachyWin\CachyWin-Optimizer.exe'
if ((Test-Path $csc) -and (Test-Path $optCs)) {
  & $csc /nologo /target:winexe /optimize+ "/out:$optExe" "$optCs" 2>&1 | Out-Null
  W "  csc CachyWin-Optimizer v35 rc=$LASTEXITCODE exists=$(Test-Path $optExe)"
}
if (Test-Path $optExe) {
  $act1 = New-ScheduledTaskAction -Execute $optExe
  $trg1 = New-ScheduledTaskTrigger -AtStartup
  $prn1 = New-ScheduledTaskPrincipal -UserId 'NT AUTHORITY\SYSTEM' -LogonType ServiceAccount -RunLevel Highest
  $set1 = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero)
  Register-ScheduledTask -TaskName 'CachyWin-Optimizer' -Action $act1 -Trigger $trg1 -Principal $prn1 -Settings $set1 -Force | Out-Null
  W "  Task CachyWin-Optimizer registered=$?"
}

# Memory Compression + Page Combining + Fixed Pagefile + Storage FS tweaks + CompactOS
Enable-MMAgent -MemoryCompression -ErrorAction SilentlyContinue
Enable-MMAgent -PageCombining -ErrorAction SilentlyContinue
Disable-MMAgent -ApplicationLaunchPrefetching -ApplicationPreLaunch -OperationAPI -ErrorAction SilentlyContinue
try {
  $wmiCs = Get-WmiObject Win32_ComputerSystem -EnableAllPrivileges -EA SilentlyContinue
  if ($wmiCs) { $wmiCs.AutomaticManagedPagefile = $false; $null = $wmiCs.Put() }
} catch {}
Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management' -Name 'PagingFiles' -Value @('C:\pagefile.sys 4096 4096') -Type MultiString -Force -EA SilentlyContinue
$totRAM_GB = [math]::Round(($cs.TotalPhysicalMemory / 1GB), 1)
$dpe = if ($totRAM_GB -ge 12) { 1 } else { 0 }
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management" /v DisablePagingExecutive /t REG_DWORD /d $dpe /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management" /v LargeSystemCache /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management" /v PoolUsageMaximum /t REG_DWORD /d 60 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\stornvme\Parameters\Device" /v IdlePowerMode /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\stornvme\Parameters\Device" /v IoLatencyCap /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\stornvme\Parameters\Device" /v IoQueueDepth /t REG_DWORD /d 256 /f | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\stornvme\Parameters\Device" /v MaxTransferSize /t REG_DWORD /d 0x100000 /f | Out-Null
& fsutil.exe behavior set disablelastaccess 1 2>&1 | Out-Null
& fsutil.exe behavior set disable8dot3 1 2>&1 | Out-Null
& fsutil.exe behavior set memoryusage 2 2>&1 | Out-Null
& fsutil.exe behavior set disableencryption 1 2>&1 | Out-Null
& fsutil.exe behavior set encryptpagingfile 0 2>&1 | Out-Null
& fsutil.exe behavior set DisableDeleteNotify 0 2>&1 | Out-Null

W "  Applying CompactOS (XPRESS4K transparent compression)..."
$cmp = Start-Process -FilePath 'compact.exe' -ArgumentList '/compactos:always' -Wait -PassThru -WindowStyle Hidden
W "  compact /compactos:always rc=$($cmp.ExitCode)"

if (Test-Path 'C:\Program Files\CachyWin\Enable-IrqTuning.ps1') {
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File 'C:\Program Files\CachyWin\Enable-IrqTuning.ps1'
}
if (Test-Path 'C:\Program Files\CachyWin\Tune-NetworkHardware.ps1') {
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File 'C:\Program Files\CachyWin\Tune-NetworkHardware.ps1'
}
if (Test-Path 'C:\Program Files\CachyWin\Tune-NvidiaGpu.ps1') {
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File 'C:\Program Files\CachyWin\Tune-NvidiaGpu.ps1'
}

# SearchHost rename + User policies + OpenSSH ensure
$sh = 'C:\Windows\SystemApps\MicrosoftWindows.Client.CBS_cw5n1h2txyewy\SearchHost.exe'
if (Test-Path $sh) {
  & takeown.exe /f $sh /a 2>&1 | Out-Null
  & icacls.exe $sh /grant 'Administrators:F' 'SYSTEM:F' 2>&1 | Out-Null
  Stop-Process -Name SearchHost -Force -ErrorAction SilentlyContinue
  Rename-Item -LiteralPath $sh -NewName 'SearchHost.exe.disabled' -Force -ErrorAction SilentlyContinue
}
& reg.exe add "HKCU\Software\Policies\Microsoft\Windows\Explorer" /v DisableSearchBoxSuggestions /t REG_DWORD /d 1 /f | Out-Null
& reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Search" /v BingSearchEnabled /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Search" /v AllowCortana /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Search" /v SearchboxTaskbarMode /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications" /v GlobalUserDisabled /t REG_DWORD /d 1 /f | Out-Null
& reg.exe add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock" /v AllowDevelopmentWithoutDevLicense /t REG_DWORD /d 1 /f | Out-Null
& reg.exe add "HKLM\SOFTWARE\Microsoft\PowerShell\1\ShellIds\Microsoft.PowerShell" /v ExecutionPolicy /t REG_SZ /d RemoteSigned /f | Out-Null
Set-Service -Name sshd -StartupType Automatic -ErrorAction SilentlyContinue
Start-Service -Name sshd -ErrorAction SilentlyContinue

# ---------------------------------------------------------------------------
# [5/7] Desktop\Dev Folder + WSL2 Docker Setup + Cargo Fast Config + .wslconfig
# ---------------------------------------------------------------------------
W "[5/7] Configuring Desktop\Dev, dynamic .wslconfig, Setup-WSL2-Docker.sh, and .gitconfig..."
$deskDev = Join-Path $deskPath 'Dev'
New-Item -ItemType Directory -Path $deskDev -Force -ErrorAction SilentlyContinue | Out-Null

foreach ($f in @('Win11_LTSC_CachyWin_Changelog.md','Check-Hardware-UEFI.ps1','Setup-WSL2-Docker.sh','README-CachyWin-v35.txt')) {
  if (Test-Path "C:\Program Files\CachyWin\$f") {
    Copy-Item "C:\Program Files\CachyWin\$f" (Join-Path $deskDev $f) -Force -ErrorAction SilentlyContinue
  }
}

$wslConfTemplate = @"
# Copia in /etc/wsl.conf dentro ogni distro Linux WSL2
[boot]
systemd=true

[automount]
enabled=true
options="metadata,umask=22,fmask=11"

[interop]
enabled=true
appendWindowsPath=true

[network]
generateResolvConf=true
"@
Set-Content -Path (Join-Path $deskDev 'wsl.conf.template') -Value $wslConfTemplate -Encoding ASCII -Force

$totGB = [math]::Round(($cs.TotalPhysicalMemory / 1GB))
$wslGB = [math]::Max(2, [math]::Floor($totGB * 0.5))
$wslCfg = @"
[wsl2]
memory=${wslGB}GB
swap=2GB
networkingMode=mirrored
dnsTunneling=true
autoProxy=true
firewall=true
hostAddressLoopback=true
guiApplications=true
pageReporting=true

[experimental]
autoMemoryReclaim=gradual
sparseVhd=true
bestEffortDnsParsing=true
"@
Set-Content -Path (Join-Path $env:USERPROFILE '.wslconfig') -Value $wslCfg -Encoding ASCII -Force -ErrorAction SilentlyContinue

$gitCfg = @"
[core]
    longpaths = true
    autocrlf = input
[init]
    defaultBranch = main
"@
Set-Content -Path (Join-Path $env:USERPROFILE '.gitconfig') -Value $gitCfg -Encoding ASCII -Force -ErrorAction SilentlyContinue
& reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v HideFileExt /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v Hidden /t REG_DWORD /d 1 /f | Out-Null

# ---------------------------------------------------------------------------
# [6/7] Arm Post-Reboot Tasks (OemActivatePostReboot + V35-PostBootFinalize)
# ---------------------------------------------------------------------------
W "[6/7] Arming post-reboot SYSTEM tasks..."
try {
  $licSt = (Get-CimInstance SoftwareLicensingProduct -Filter 'PartialProductKey IS NOT NULL' -EA SilentlyContinue | Select-Object -First 1).LicenseStatus
  if ($licSt -ne 1 -and (Test-Path 'C:\Windows\Setup\Scripts\oem.ps1')) {
    if (-not (Test-Path 'C:\Windows\Temp\pkg') -or -not (Get-ChildItem 'C:\Windows\Temp\pkg' -Recurse -File -ErrorAction SilentlyContinue | Select-Object -First 1)) {
      $m = (Get-PSDrive -PSProvider FileSystem | Where-Object { Test-Path -LiteralPath ($_.Root + 'sources\install.swm') } | Select-Object -First 1).Root
      if ($m -and (Test-Path ($m + 'sources\oem\pkg'))) {
        Copy-Item ($m + 'sources\oem\pkg') 'C:\Windows\Temp\pkg' -Recurse -Force -EA SilentlyContinue
      }
    }
    $tr = 'powershell.exe -WindowStyle Hidden -NoProfile -ExecutionPolicy Bypass -File "C:\Windows\Setup\Scripts\oem.ps1"'
    & schtasks.exe /Create /TN "OemActivatePostReboot" /TR $tr /SC ONSTART /RU SYSTEM /RL HIGHEST /F 2>&1 | Out-Null
    W "  Armed OemActivatePostReboot rc=$LASTEXITCODE"
  }
} catch {}

if (Test-Path 'C:\Windows\Setup\Scripts\V35-PostBootFinalize.ps1') {
  $finTr = 'powershell.exe -WindowStyle Hidden -NoProfile -ExecutionPolicy Bypass -File "C:\Windows\Setup\Scripts\V35-PostBootFinalize.ps1"'
  & schtasks.exe /Create /TN "V35-PostBootFinalize" /TR $finTr /SC ONSTART /RU SYSTEM /RL HIGHEST /F 2>&1 | Out-Null
  W "  Armed V35-PostBootFinalize rc=$LASTEXITCODE"
}

# ---------------------------------------------------------------------------
# [7/7] Complete Automatic Cleanup (zero staging/popup leftovers)
# ---------------------------------------------------------------------------
W "[7/7] Cleaning up all setup/staging/popup leftovers..."
Remove-Item 'C:\Windows\Setup\Scripts\ReviOS-PopUp.ps1' -Force -ErrorAction SilentlyContinue
Remove-Item 'C:\Users\Public\Desktop\Setup ReviOS.lnk' -Force -ErrorAction SilentlyContinue
Remove-Item 'C:\Users\Public\Desktop\Microsoft Edge.lnk' -Force -ErrorAction SilentlyContinue
Remove-Item 'C:\Users\Public\Desktop\Everything.lnk' -Force -ErrorAction SilentlyContinue
Remove-Item 'C:\Users\Public\Desktop\Argus.lnk' -Force -ErrorAction SilentlyContinue
Remove-Item (Join-Path $deskPath 'Microsoft Edge.lnk') -Force -ErrorAction SilentlyContinue
Remove-Item (Join-Path $deskPath 'DigUp.lnk') -Force -ErrorAction SilentlyContinue
Remove-Item (Join-Path ([Environment]::GetFolderPath('Startup')) 'ReviOS-PopUp.lnk') -Force -ErrorAction SilentlyContinue
cmd /c 'reg delete "HKCU\Software\Microsoft\Windows\CurrentVersion\RunOnce" /v "ReviOSPostSetup" /f >nul 2>&1'

foreach ($d in @('C:\ReviOS','C:\Installers','C:\Drivers_Extra','C:\Licenses','C:\Dev')) {
  Remove-Item $d -Recurse -Force -ErrorAction SilentlyContinue
}
Remove-Item 'C:\prep.log' -Force -ErrorAction SilentlyContinue

W "=== V35-AutoSetup COMPLETE ==="
Stop-Transcript -ErrorAction SilentlyContinue
