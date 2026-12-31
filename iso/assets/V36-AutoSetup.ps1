$ErrorActionPreference = 'Continue'
New-Item -ItemType Directory -Force -Path 'C:\Windows\Logs' | Out-Null
$Log = 'C:\Windows\Logs\V36-AutoSetup.log'
Start-Transcript -Path $Log -Append -ErrorAction SilentlyContinue
function W($m) { Write-Host "[$(Get-Date -Format 'HH:mm:ss')] $m" }

$DeskLinks = [Collections.Generic.List[string]]::new()
function New-AppShortcut($name, $target, $argsStr = '', $onDesktop = $true, $runAsAdmin = $false, $icon = "$target,0") {
  if (-not (Test-Path $target)) { return }
  $wsh = New-Object -ComObject WScript.Shell
  $startMenu = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'
  $dirs = @($startMenu)
  if ($onDesktop) { $DeskLinks.Add($name); $dirs += [Environment]::GetFolderPath('Desktop') }
  foreach ($dir in $dirs) {
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $lnkPath = Join-Path $dir "$name.lnk"
    $lnk = $wsh.CreateShortcut($lnkPath)
    $lnk.TargetPath = $target
    if ($argsStr) { $lnk.Arguments = $argsStr }
    $lnk.IconLocation = $icon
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

W "=== V36-AutoSetup START (Rust GPUI Control, Adaptive Tuning, Dev Pack, 100% offline, zero popup) ==="

# Golden image: se presente il marcatore scritto da golden/capture-golden.ps1, il playbook ReviOS
# e' gia' applicato nel WIM. Si salta SOLO lo step [1/7] (il piu' lento); gli step [2]-[7] restano
# (riconfigurano l'utente fresco, riarmano i task post-reboot, sono idempotenti via Test-Path).
$Golden = Test-Path 'C:\ProgramData\CachyWin\golden-image.json'
if ($Golden) { W 'GOLDEN image rilevata: salto lo step [1/7] ReviOS playbook (gia applicato nel WIM).' }

# ---------------------------------------------------------------------------
# [1/7] Pre-install VC_redist v14 + RevisionTool + Run ReviOS 26.10 Playbook
# ---------------------------------------------------------------------------
if (-not $Golden) {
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
} # fine if (-not $Golden): step [1/7] ReviOS playbook (saltato su immagine golden)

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
  New-AppShortcut 'Helium' $heliumExe '' $false   # v46: desktop pulito, le app stanno nel menu Start e nei pin della barra Smooth
  # v48: il collegamento Start passa da cachywin-helium.exe (flag per la memoria). Prima di CachyWin-Smooth.ps1, che ne legge l'identita' per il pin
  $hs = 'C:\Program Files\CachyWin\CachyWin-Helium.ps1'
  if (Test-Path $hs) { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $hs -Setup | ForEach-Object { W "  $_" } }
  if (Test-Path 'C:\Windows\Setup\Scripts\Set-HeliumDefault.ps1') {
    & 'C:\Windows\Setup\Scripts\Set-HeliumDefault.ps1'
    # v38: Set-HeliumDefault rewrites DefaultAssociationsConfiguration -> CachyWin-FileAssoc runs right after it in the
    # same RunOnce command and merges the Helium entries with text/code/image/media defaults.
    $roCmd = 'powershell.exe -WindowStyle Hidden -NoProfile -ExecutionPolicy Bypass -Command "& ''C:\Windows\Setup\Scripts\Set-HeliumDefault.ps1''; & ''C:\Program Files\CachyWin\CachyWin-FileAssoc.ps1''"'
    & reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\RunOnce" /v "SetHeliumDefaultPostReboot" /t REG_SZ /d $roCmd /f | Out-Null
  }
}

# ---------------------------------------------------------------------------
# [3/7] Install DevTools, Rust App Suite, catalogue "builtin" apps & Orbit
# ---------------------------------------------------------------------------
W "[3/7] Installing DevTools, Rust App Suite, catalog apps, Dev Pack & Orbit..."
$devDir = 'C:\Installers\DevTools'
# v39: gli installer machine-wide scrivono in Program Files/HKLM, che sopravvivono a /generalize e
# sono gia' nel WIM golden: se il binario finale esiste gia' si salta l'installer (idempotente, no-op su
# install normale pulito dove nulla e' preinstallato -> stesso comportamento di prima). I collegamenti e
# le chiavi per-utente, azzerati dal nuovo profilo, restano fuori dal guard e vengono sempre riscritti.
if (Test-Path "$devDir\git.exe") {
  if (Test-Path 'C:\Program Files\Git\cmd\git.exe') { W "  Git gia' presente (WIM): salto installer" }
  else {
    $p = Start-Process "$devDir\git.exe" -ArgumentList '/VERYSILENT /NORESTART /NOCANCEL /SP- /CLOSEAPPLICATIONS' -Wait -PassThru -WindowStyle Hidden
    W "  Git rc=$($p.ExitCode)"
  }
}
if (Test-Path "$devDir\nodejs.msi") {
  if (Test-Path 'C:\Program Files\nodejs\node.exe') { W "  Node.js gia' presente (WIM): salto installer" }
  else {
    $p = Start-Process msiexec.exe -ArgumentList "/i `"$devDir\nodejs.msi`" /qn /norestart" -Wait -PassThru -WindowStyle Hidden
    W "  Node.js rc=$($p.ExitCode)"
  }
}
if (Test-Path "$devDir\python.exe") {
  if (Test-Path 'C:\Program Files\Python3*\python.exe') { W "  Python gia' presente (WIM): salto installer" }
  else {
    $p = Start-Process "$devDir\python.exe" -ArgumentList '/quiet InstallAllUsers=1 PrependPath=1 Include_test=0' -Wait -PassThru -WindowStyle Hidden
    W "  Python rc=$($p.ExitCode)"
  }
}
# v42: le app del catalogo firmato (Smooth, RustyFiles, Screenbox, PDFgear, NanaZip, Filee...) da C:\Installers\Apps
$asScript = 'C:\Program Files\CachyWin\CachyWin-AppStore.ps1'
if (Test-Path $asScript) {
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $asScript -Setup -From 'C:\Installers\Apps' | ForEach-Object { W "  $_" }
}

# Rust 1: Argus Task Manager (Rust + GPUI)
if (Test-Path "$devDir\Argus-setup.exe") {
  if (Test-Path 'C:\Program Files\Argus\argus.exe') { W "  Argus gia' presente (WIM): salto installer" }
  else {
    $p = Start-Process "$devDir\Argus-setup.exe" -ArgumentList '/S' -PassThru -WindowStyle Hidden
    if ($p) { $null = $p.WaitForExit(60000) }
    W "  Argus rc=$($p.ExitCode) exists=$(Test-Path 'C:\Program Files\Argus\argus.exe')"
  }
  New-AppShortcut 'Argus Task Manager' 'C:\Program Files\Argus\argus.exe' '' $false
}

# Rust 2: RustyFiles (dal catalogo)
$rfExe = 'C:\Program Files\RustyFiles\rustyfiles.exe'
if (Test-Path $rfExe) {
  New-AppShortcut 'RustyFiles' $rfExe '' $false
  # v36 final fixes 6: RustyFiles = default file manager (folders, Win+E, This PC, Recycle Bin). Same per-user keys as
  # RustyFiles' own "Set as default file manager" (rf-win default_fm::enable). Explorer stays the Windows shell.
  $rfCur = 'C:\Program Files\RustyFiles\current\rustyfiles.exe'
  if (Test-Path $rfCur) {
    try {
      $cls = 'HKCU:\Software\Classes'
      $rfCmd = '"' + $rfCur + '" "%1"'
      foreach ($sub in @('Folder\shell\open\command', 'Folder\shell\explore\command', 'Directory\shell\open\command')) {
        $k = Join-Path $cls $sub
        New-Item -Path $k -Force -ErrorAction SilentlyContinue | Out-Null
        Set-ItemProperty -Path $k -Name '(default)' -Value $rfCmd -Force
        Set-ItemProperty -Path $k -Name 'DelegateExecute' -Value '' -Force
      }
      Set-ItemProperty -Path (Join-Path $cls 'Directory\shell') -Name '(default)' -Value 'open' -Force
      $clsPairs = @(
        @('CLSID\{52205fd8-5dfb-447d-801a-d0b52f2e83e1}\shell\opennewwindow\command', ('"' + $rfCur + '"')),
        @('CLSID\{20D04FE0-3AEA-1069-A2D8-08002B30309D}\shell\open\command', ('"' + $rfCur + '" "shell:MyComputerFolder"')),
        @('CLSID\{645FF040-5081-101B-9F08-00AA002F954E}\shell\open\command', ('"' + $rfCur + '" "shell:RecycleBinFolder"'))
      )
      foreach ($pair in $clsPairs) {
        $k = Join-Path $cls $pair[0]
        New-Item -Path $k -Force -ErrorAction SilentlyContinue | Out-Null
        Set-ItemProperty -Path $k -Name '(default)' -Value $pair[1] -Force
        Set-ItemProperty -Path $k -Name 'DelegateExecute' -Value '' -Force
      }
      W "  RustyFiles default file manager registered (folders, Win+E, This PC, Recycle Bin)"
    } catch { W "  RustyFiles default FM ERR: $($_.Exception.Message)" }
  }
}

# Rust 3: DigUp Semantic Search (Tauri/Rust -> C:\Program Files\DigUp)
if (Test-Path "$devDir\DigUp-setup.exe") {
  if (Test-Path 'C:\Program Files\DigUp\DigUp.exe') { W "  DigUp gia' presente (WIM): salto installer" }
  else {
    $p = Start-Process "$devDir\DigUp-setup.exe" -ArgumentList '/S /D=C:\Program Files\DigUp' -PassThru -WindowStyle Hidden
    if ($p) { $null = $p.WaitForExit(60000) }
    W "  DigUp rc=$($p.ExitCode) exists=$(Test-Path 'C:\Program Files\DigUp\DigUp.exe')"
  }
  New-AppShortcut 'DigUp Search' 'C:\Program Files\DigUp\DigUp.exe' '' $false
}

# Rust 4: WezTerm (Rust GPU Terminal + context menu + config)
if (Test-Path "$devDir\WezTerm-setup.exe") {
  if (Test-Path 'C:\Program Files\WezTerm\wezterm-gui.exe') { W "  WezTerm gia' presente (WIM): salto installer" }
  else {
    $p = Start-Process "$devDir\WezTerm-setup.exe" -ArgumentList '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP-' -PassThru -WindowStyle Hidden
    if ($p) { $null = $p.WaitForExit(60000) }
    W "  WezTerm rc=$($p.ExitCode) exists=$(Test-Path 'C:\Program Files\WezTerm\wezterm-gui.exe')"
  }
  # v39: ~/.wezterm.lua comes from appconfig\wezterm.lua (CachyWin-AppConfig.ps1, below)
  New-AppShortcut 'WezTerm' 'C:\Program Files\WezTerm\wezterm-gui.exe' '' $false
  & reg.exe add "HKCU\Software\Classes\Directory\Background\shell\WezTerm" /ve /t REG_SZ /d "Open in WezTerm" /f | Out-Null
  & reg.exe add "HKCU\Software\Classes\Directory\Background\shell\WezTerm" /v Icon /t REG_SZ /d "C:\Program Files\WezTerm\wezterm-gui.exe,0" /f | Out-Null
  & reg.exe add "HKCU\Software\Classes\Directory\Background\shell\WezTerm\command" /ve /t REG_SZ /d "`"C:\Program Files\WezTerm\wezterm-gui.exe`" start --cwd `"%V`"" /f | Out-Null
  & reg.exe add "HKCU\Software\Classes\Directory\shell\WezTerm" /ve /t REG_SZ /d "Open in WezTerm" /f | Out-Null
  & reg.exe add "HKCU\Software\Classes\Directory\shell\WezTerm\command" /ve /t REG_SZ /d "`"C:\Program Files\WezTerm\wezterm-gui.exe`" start --cwd `"%1`"" /f | Out-Null
}

# Rust 5: Zed IDE (Rust + GPUI) - code files; everyday text goes to the WinRust Notepad (CachyWin-FileAssoc)
$zedExe = Join-Path $env:LOCALAPPDATA 'Programs\Zed\Zed.exe'
if (Test-Path "$devDir\Zed-setup.exe") {
  $p = Start-Process "$devDir\Zed-setup.exe" -ArgumentList '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP-' -PassThru -WindowStyle Hidden
  if ($p) { $null = $p.WaitForExit(90000) }
  W "  Zed rc=$($p.ExitCode) exists=$(Test-Path $zedExe)"
  New-AppShortcut 'Zed' $zedExe '' $false
  if (Test-Path $zedExe) {
    & reg.exe add "HKCU\Software\Classes\CachyWin.Zed\shell\open\command" /ve /t REG_SZ /d "`"$zedExe`" `"%1`"" /f | Out-Null
    & reg.exe add "HKCU\Software\Classes\CachyWin.Zed\DefaultIcon" /ve /t REG_SZ /d "`"$zedExe`",0" /f | Out-Null
    foreach ($ext in @('.md','.json','.toml','.yml','.yaml','.ps1','.rs','.py','.js','.ts','.sh')) {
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

# v39: remove the legacy Windows Media Player (MediaPlayback feature). Screenbox replaces it; Media Foundation
# (mfplat/mf/msmpeg2vdec, used by browsers, Zed, games) is a separate OS component and stays.
try {
  $mp = Get-WindowsOptionalFeature -Online -FeatureName MediaPlayback -EA Stop
  if ($mp.State -ne 'Disabled' -and $mp.State -ne 'DisabledWithPayloadRemoved') {
    $null = Disable-WindowsOptionalFeature -Online -FeatureName MediaPlayback -NoRestart -EA Stop
  }
  W "  MediaPlayback (WMP legacy): $((Get-WindowsOptionalFeature -Online -FeatureName MediaPlayback).State)"
} catch { W "  MediaPlayback ERR: $($_.Exception.Message)" }

# v39: preconfigured apps (Helium memory saver/zen/vertical tabs, Zed, WezTerm, Smooth, Starship) + GlazeWM tiling WM by default
$acScript = 'C:\Program Files\CachyWin\CachyWin-AppConfig.ps1'
if (Test-Path $acScript) {
  try {
    $ac = & $acScript -Install
    W "  AppConfig: heliumPolicy=$($ac.heliumPolicy) heliumPrefs=$($ac.heliumPrefs) glazewm=$($ac.glazewm) autostart=$($ac.glazewmAutostart) written=$($ac.filesWritten) kept=$($ac.filesKept)"
    foreach ($n in @($ac.notes)) { W "    $n" }
  } catch { W "  AppConfig ERR: $($_.Exception.Message)" }
}

# v42: strumenti WinRust (ricerca, impostazioni, Blocco note, disco...); la barra resta solo come riserva
$wrScript = 'C:\Program Files\CachyWin\CachyWin-WinRust.ps1'
if (Test-Path $wrScript) {
  try {
    $wr = & $wrScript -Install
    W "  WinRust $($wr.version): rc=$($wr.rc) installer=$($wr.installer) components=$($wr.components -join ',') missing=$($wr.missing -join ',') taskManager=$($wr.taskManager) barOff=$($wr.barOff)"
    foreach ($n in @($wr.notes)) { W "    $n" }
  } catch { W "  WinRust ERR: $($_.Exception.Message)" }
}

# v42: Smooth con cachywin-shell come shell dell'utente, dal prossimo accesso (docs/SHELL.md)
$smScript = 'C:\Program Files\CachyWin\CachyWin-Smooth.ps1'
if (Test-Path $smScript) { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $smScript -Mode hybrid | ForEach-Object { W "  $_" } }

# v46: scrivania pulita. Alcuni installer (es. Helium) creano un collegamento sul desktop da soli: qui si tolgono
# i collegamenti delle app dal desktop utente e dal desktop pubblico (le app restano nel menu Start e nei pin Smooth).
# Restano solo Dev e Backup (con lo sfondo). Gira una sola volta al primo accesso, quindi non tocca scelte future.
$deskForbidden = @('Helium', 'RustyFiles', 'WezTerm', 'Zed', 'Argus Task Manager', 'Argus', 'Orbit', 'DigUp Search', 'DigUp', 'Heronite', 'cachywin-control')
$deskDirs = @([Environment]::GetFolderPath('Desktop'), (Join-Path $env:PUBLIC 'Desktop'))
$deskRemoved = @()
foreach ($dd in $deskDirs) {
  foreach ($fn in $deskForbidden) {
    $lp = Join-Path $dd "$fn.lnk"
    if (Test-Path $lp) { Remove-Item $lp -Force -EA SilentlyContinue; if (-not (Test-Path $lp)) { $deskRemoved += $fn } }
  }
}
W "  Scrivania pulita: rimossi [$($deskRemoved -join ', ')] (restano Dev, Backup)"
# v44: scheda video piu' potente per i programmi grafici, dopo che sono stati installati tutti (docs/GPU_VULKAN.md)
$gpScript = 'C:\Program Files\CachyWin\CachyWin-GpuVulkan.ps1'
if (Test-Path $gpScript) { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $gpScript -Preference on | ForEach-Object { W "  $_" } }

# v45: Scoop per l'utente (offline dal bundle, niente amministratore), cosi' UniGetUI lo vede (docs/STORE.md)
$scScript = 'C:\Program Files\CachyWin\CachyWin-Scoop.ps1'
if (Test-Path $scScript) { try { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $scScript -Install | ForEach-Object { W "  Scoop: $_" } } catch { W "  Scoop ERR: $($_.Exception.Message)" } }

# app predefinite: dopo i programmi del catalogo e WinRust, che portano Screenbox, NanaZip, PDFgear e il Blocco note
$faScript = 'C:\Program Files\CachyWin\CachyWin-FileAssoc.ps1'
if (Test-Path $faScript) {
  try {
    $fa = & $faScript
    W "  FileAssoc: text=$($fa.text) code=$($fa.code) image=$($fa.image) media=$($fa.media) pdf=$($fa.pdf) archive=$($fa.archive) assoc=$($fa.associations)"
    foreach ($n in @($fa.notes)) { W "    $n" }
  } catch { W "  FileAssoc ERR: $($_.Exception.Message)" }
}

# v42: niente Strumento di cattura, Stamp apre quello di Smooth. La versione classica e' una capability di Windows
try { $null = Remove-WindowsCapability -Online -Name 'Microsoft.Windows.SnippingTool~~~~0.0.1.0' -EA Stop; W '  Snipping Tool: rimosso' } catch { W "  Snipping Tool: $($_.Exception.Message)" }

# Orbit: centro di controllo (Rust + GPUI), eseguito come amministratore
$ctrlExe = 'C:\Program Files\CachyWin\orbit.exe'
if (Test-Path $ctrlExe) {
  New-AppShortcut 'Orbit' $ctrlExe '' $false $true   # v46: Orbit sta nei pin della barra Smooth, non sul desktop
  New-AppShortcut 'Backup' $ctrlExe '--page backup' $true $true 'C:\Windows\System32\sdcpl.dll,0'   # Backup resta sul desktop (con Dev e lo sfondo)
  # tema predefinito: Fluent Dark + vetro (Smooth, GlazeWM, Windows, sfondo, WezTerm, Zed)
  $thScript = 'C:\Program Files\CachyWin\CachyWin-Theme.ps1'
  if (Test-Path $thScript) {
    # Il tema e' cosmetico e NON deve mai bloccare il provisioning: le sue sotto-chiamate possono lasciare
    # processi GUI che ereditano lo stdout e terrebbero aperta la pipe di "& ... | ForEach-Object"
    # all'infinito, impedendo di armare il finalizer [6/7]. Start-Process (nessuna pipe ereditata) + timeout,
    # stesso schema del task updater piu' sotto (WaitForExit).
    $tp = Start-Process powershell.exe -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', "`"$thScript`"", '-Apply', 'fluent-vetro' -WindowStyle Hidden -PassThru
    if ($tp.WaitForExit(120000)) { W "  Tema fluent-vetro rc=$($tp.ExitCode)" } else { try { $tp.Kill() } catch {}; W '  Tema fluent-vetro: timeout 120s, saltato' }
  }
}

# Collegamenti a pagine web sul desktop (docs/WINRUST.md)
$webLink = 'C:\Program Files\CachyWin\CachyWin-WebLink.ps1'
if (Test-Path $webLink) {
  New-AppShortcut 'Crea collegamento Web' 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe' "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$webLink`"" $false $false 'C:\Windows\System32\shell32.dll,14'
}

# Remove duplicate desktop shortcuts immediately
$deskPath = [Environment]::GetFolderPath('Desktop')
foreach ($dup in @(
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
# v46: static gaming optimisation (always on; no watcher, no dedicated page)
& reg.exe add "HKCU\Software\Microsoft\GameBar" /v AutoGameModeEnabled /t REG_DWORD /d 1 /f | Out-Null
& reg.exe add "HKCU\Software\Microsoft\GameBar" /v AllowAutoGameMode /t REG_DWORD /d 1 /f | Out-Null
& reg.exe add "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile" /v SystemResponsiveness /t REG_DWORD /d 10 /f | Out-Null
& reg.exe add "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile" /v NetworkThrottlingIndex /t REG_DWORD /d 0xffffffff /f | Out-Null
& reg.exe add "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games" /v "GPU Priority" /t REG_DWORD /d 8 /f | Out-Null
& reg.exe add "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games" /v "Priority" /t REG_DWORD /d 6 /f | Out-Null
& reg.exe add "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games" /v "Scheduling Category" /t REG_SZ /d "High" /f | Out-Null
& reg.exe add "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games" /v "SFIO Priority" /t REG_SZ /d "High" /f | Out-Null

# Balanced DWM Visuals + 1:1 Mouse + Flip Model + Audio Ducking Off (HKCU current user)
# trasparenza: la decide il tema (CachyWin-Theme.ps1)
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

# --- v36: Long-Term Maintenance, Update-Drift & Firmware-Bloat Policies ---
W "  v36: Applying WU release lock (drivers come from Windows Update since v47), EdgeUpdate lock, System Restore off, WPBT & metadata blocks..."
$wu = 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
& reg.exe add $wu /v ExcludeWUDriversInQualityUpdates /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add $wu /v ExcludeWUDriversInQualityUpdate /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add $wu /v TargetReleaseVersion /t REG_DWORD /d 1 /f | Out-Null
& reg.exe add $wu /v ProductVersion /t REG_SZ /d "Windows 11" /f | Out-Null
& reg.exe add $wu /v TargetReleaseVersionInfo /t REG_SZ /d "24H2" /f | Out-Null
& reg.exe add "$wu\AU" /v NoAutoUpdate /t REG_DWORD /d 0 /f | Out-Null
& reg.exe delete $wu /v DisableWindowsUpdateAccess /f 2>$null | Out-Null
$eu = 'HKLM\SOFTWARE\Microsoft\EdgeUpdate'
& reg.exe add $eu /v DoNotUpdateToEdgeWithChromium /t REG_DWORD /d 1 /f | Out-Null
& reg.exe add $eu /v InstallDefault /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add $eu /v UpdateDefault /t REG_DWORD /d 0 /f | Out-Null
Get-ScheduledTask -TaskName 'MicrosoftEdgeUpdateTaskMachine*' -EA SilentlyContinue | Unregister-ScheduledTask -Confirm:$false -EA SilentlyContinue
# v36 final: stop/disable EdgeUpdate services, drop recreated tasks and remove the updater client
# (EdgeUpdate self-updates and re-registers service+tasks otherwise; Edge is removed, WebView2 stays)
Get-ScheduledTask -EA SilentlyContinue | Where-Object { $_.TaskName -like 'MicrosoftEdgeUpdate*' -or (($_.Actions | ForEach-Object { $_.Execute }) -match 'Microsoft\\EdgeUpdate') } | ForEach-Object { Unregister-ScheduledTask -TaskName $_.TaskName -Confirm:$false -EA SilentlyContinue }
Stop-Process -Name MicrosoftEdgeUpdate,CopilotUpdate -Force -EA SilentlyContinue
foreach ($euSvc in @('edgeupdate','edgeupdatem')) {
  & sc.exe stop $euSvc 2>&1 | Out-Null
  & sc.exe config $euSvc start= disabled 2>&1 | Out-Null
  & reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\$euSvc" /v Start /t REG_DWORD /d 4 /f 2>$null | Out-Null
}
if (Test-Path 'C:\Program Files (x86)\Microsoft\EdgeUpdate') {
  Remove-Item 'C:\Program Files (x86)\Microsoft\EdgeUpdate' -Recurse -Force -EA SilentlyContinue
  W "  EdgeUpdate client removed: $(!(Test-Path 'C:\Program Files (x86)\Microsoft\EdgeUpdate'))"
}
& reg.exe add 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore' /v DisableSR /t REG_DWORD /d 1 /f | Out-Null
& vssadmin.exe delete shadows /all /quiet 2>&1 | Out-Null
& reg.exe add 'HKLM\SYSTEM\CurrentControlSet\Control\Session Manager' /v DisableWpbtExecution /t REG_DWORD /d 1 /f | Out-Null
& reg.exe add 'HKLM\SOFTWARE\Policies\Microsoft\Windows\Device Metadata' /v PreventDeviceMetadataFromNetwork /t REG_DWORD /d 1 /f | Out-Null
& reg.exe add 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\DriverSearching' /v SearchOrderConfig /t REG_DWORD /d 1 /f | Out-Null
& reg.exe add 'HKLM\SYSTEM\CurrentControlSet\Control\FileSystem' /v MaximumTunnelEntries /t REG_DWORD /d 0 /f | Out-Null
& fsutil.exe behavior set mftzone 2 2>&1 | Out-Null
# v46: no idle Windows Automatic Maintenance (CachyWin-Maintenance weekly covers TRIM/debloat), WER stays silent,
# faster service shutdown (2 s), pagefile not cleared at shutdown (it never was: explicit 0).
& reg.exe add 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Schedule\Maintenance' /v MaintenanceDisabled /t REG_DWORD /d 1 /f | Out-Null
& reg.exe add 'HKLM\SOFTWARE\Microsoft\Windows\Windows Error Reporting' /v Disabled /t REG_DWORD /d 1 /f | Out-Null
& reg.exe add 'HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Error Reporting' /v Disabled /t REG_DWORD /d 1 /f | Out-Null
& reg.exe add 'HKLM\SYSTEM\CurrentControlSet\Control' /v WaitToKillServiceTimeout /t REG_SZ /d "2000" /f | Out-Null
& reg.exe add 'HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management' /v ClearPageFileAtShutdown /t REG_DWORD /d 0 /f | Out-Null
& wevtutil.exe sl System /ms:8388608 2>$null | Out-Null
& wevtutil.exe sl Application /ms:8388608 2>$null | Out-Null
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

# Save config.json v35 (dynamic AC/DC + SmartTrim + EcoQoS controllable live by Orbit)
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
# v38: the ISO ships the Rust build (control/cachywin-optimizer, ~0.2 MB exe, ~1 MB private vs ~15 MB for the
# .NET one). The C# source stays as fallback: compiled only when the prebuilt exe is missing.
if (Test-Path $optExe) {
  W "  CachyWin-Optimizer: prebuilt Rust exe ($((Get-Item $optExe).Length) bytes)"
} elseif ((Test-Path $csc) -and (Test-Path $optCs)) {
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
# v37: SysMain must run for the MMAgent cmdlets; one switch per call (a multi-switch Disable-MMAgent aborts on
# the first failing feature and left ApplicationPreLaunch=True). PostBootFinalize/SelfHeal re-apply via CachyWin-MemoryProfile.ps1.
& sc.exe config SysMain start= auto 2>&1 | Out-Null
Start-Service SysMain -ErrorAction SilentlyContinue
foreach ($mmOp in @({ Enable-MMAgent -MemoryCompression -EA Stop }, { Enable-MMAgent -PageCombining -EA Stop },
                    { Disable-MMAgent -ApplicationPreLaunch -EA Stop }, { Disable-MMAgent -ApplicationLaunchPrefetching -EA Stop },
                    { Disable-MMAgent -OperationAPI -EA Stop })) {
  try { & $mmOp } catch { W "  MMAgent: $($_.Exception.Message)" }
}
try {
  $wmiCs = Get-WmiObject Win32_ComputerSystem -EnableAllPrivileges -EA SilentlyContinue
  if ($wmiCs) { $wmiCs.AutomaticManagedPagefile = $false; $null = $wmiCs.Put() }
} catch {}
# v37: dynamic pagefile 1 GB -> RAM size (clamped 4-16 GB) instead of a fixed 4 GB file
$pfMaxMB = [int][math]::Min(16384, [math]::Max(4096, [math]::Round($cs.TotalPhysicalMemory / 1MB)))
Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management' -Name 'PagingFiles' -Value @("C:\pagefile.sys 1024 $pfMaxMB") -Type MultiString -Force -EA SilentlyContinue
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
# [5/7] %USERPROFILE%\Dev (link on the desktop) + WSL2 Docker Setup + Cargo Fast Config + .wslconfig
# ---------------------------------------------------------------------------
W "[5/7] Configuring Desktop\Dev, dynamic .wslconfig, Setup-WSL2-Docker.sh, and .gitconfig..."
$deskDev = Join-Path $env:USERPROFILE 'Dev'
New-Item -ItemType Directory -Path $deskDev -Force -ErrorAction SilentlyContinue | Out-Null
# sul desktop solo il collegamento: Orbit lo puo' puntare a un disco o a un NAS (docs/DEV_NAS.md)
$devLnk = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $deskPath 'Dev.lnk'))
$devLnk.TargetPath = $deskDev; $devLnk.IconLocation = 'C:\Windows\System32\imageres.dll,-3'; $devLnk.Save()

foreach ($f in @('Win11_LTSC_CachyWin_Changelog.md','Check-Hardware-UEFI.ps1','Setup-WSL2-Docker.sh','README-CachyWin-v36.txt')) {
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
guiApplications=true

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
    editor = \"`$LOCALAPPDATA/Programs/Zed/bin/zed.exe\" --wait
[init]
    defaultBranch = main
[fetch]
    prune = true
[push]
    autoSetupRemote = true
[pull]
    ff = only
[diff]
    algorithm = histogram
    colorMoved = default
[merge]
    conflictStyle = zdiff3
[rerere]
    enabled = true
[help]
    autocorrect = prompt
"@
Set-Content -Path (Join-Path $env:USERPROFILE '.gitconfig') -Value $gitCfg -Encoding ASCII -Force -ErrorAction SilentlyContinue
& reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v HideFileExt /t REG_DWORD /d 0 /f | Out-Null
& reg.exe add "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v Hidden /t REG_DWORD /d 1 /f | Out-Null

# v36 final: cargo config with sccache, PrintScreen left to Smooth, Default profile inheritance
$cargoCfg = "[build]`r`nrustc-wrapper = `"sccache`"`r`n"
try {
  $cargoDir = Join-Path $env:USERPROFILE '.cargo'
  New-Item -ItemType Directory -Force -Path $cargoDir | Out-Null
  Set-Content -Path (Join-Path $cargoDir 'config.toml') -Value $cargoCfg -Encoding ASCII -Force
  & reg.exe add "HKCU\Control Panel\Keyboard" /v PrintScreenKeyForSnippingEnabled /t REG_DWORD /d 0 /f | Out-Null
  $defProf = 'C:\Users\Default'
  Set-Content -Path (Join-Path $defProf '.wslconfig') -Value $wslCfg -Encoding ASCII -Force -ErrorAction SilentlyContinue
  Set-Content -Path (Join-Path $defProf '.gitconfig') -Value $gitCfg -Encoding ASCII -Force -ErrorAction SilentlyContinue
  New-Item -ItemType Directory -Force -Path (Join-Path $defProf '.cargo') | Out-Null
  Set-Content -Path (Join-Path $defProf '.cargo\config.toml') -Value $cargoCfg -Encoding ASCII -Force -ErrorAction SilentlyContinue
  & reg.exe load HKU\CachyWinDefault (Join-Path $defProf 'NTUSER.DAT') 2>&1 | Out-Null
  if ($LASTEXITCODE -eq 0) {
    & reg.exe add "HKU\CachyWinDefault\Control Panel\Keyboard" /v PrintScreenKeyForSnippingEnabled /t REG_DWORD /d 0 /f 2>$null | Out-Null
    & reg.exe add "HKU\CachyWinDefault\Software\Classes\Directory\Background\shell\WezTerm" /ve /t REG_SZ /d "Open in WezTerm" /f 2>$null | Out-Null
    & reg.exe add "HKU\CachyWinDefault\Software\Classes\Directory\Background\shell\WezTerm" /v Icon /t REG_SZ /d "C:\Program Files\WezTerm\wezterm-gui.exe,0" /f 2>$null | Out-Null
    & reg.exe add "HKU\CachyWinDefault\Software\Classes\Directory\Background\shell\WezTerm\command" /ve /t REG_SZ /d "`"C:\Program Files\WezTerm\wezterm-gui.exe`" start --cwd `"%V`"" /f 2>$null | Out-Null
    & reg.exe add "HKU\CachyWinDefault\Software\Classes\Directory\shell\WezTerm" /ve /t REG_SZ /d "Open in WezTerm" /f 2>$null | Out-Null
    & reg.exe add "HKU\CachyWinDefault\Software\Classes\Directory\shell\WezTerm\command" /ve /t REG_SZ /d "`"C:\Program Files\WezTerm\wezterm-gui.exe`" start --cwd `"%1`"" /f 2>$null | Out-Null
    & reg.exe unload HKU\CachyWinDefault 2>&1 | Out-Null
  }
  W "  cargo config + PrintScreen + Default profile inheritance written"
} catch { W "  cargo/Default profile ERR: $($_.Exception.Message)" }

# v36 final: WSL2 + Docker offline payload (wsl.msi + Ubuntu base rootfs + static Docker Engine + hello-world image)
try {
  $wslDir = 'C:\ProgramData\CachyWin\WSL'
  New-Item -ItemType Directory -Force -Path $wslDir | Out-Null
  $wslSrc = 'C:\Installers\WSL'
  if (Test-Path "$wslSrc\wsl.msi") {
    $p = Start-Process msiexec.exe -ArgumentList "/i `"$wslSrc\wsl.msi`" /qn /norestart" -Wait -PassThru -WindowStyle Hidden
    W "  WSL msi rc=$($p.ExitCode)"
  }
  foreach ($wf in @('rootfs.tar.gz','docker.tgz','hello-world.tar','setup-in-distro.sh')) {
    if (Test-Path "$wslSrc\$wf") { Copy-Item "$wslSrc\$wf" (Join-Path $wslDir $wf) -Force -ErrorAction SilentlyContinue }
  }
  if ((Test-Path (Join-Path $wslDir 'rootfs.tar.gz')) -and (Test-Path "$env:WINDIR\System32\wsl.exe")) {
    & wsl.exe --import CachyWin-Ubuntu (Join-Path $wslDir 'Ubuntu') (Join-Path $wslDir 'rootfs.tar.gz') 2>&1 | Out-Null
    W "  WSL offline distro import rc=$LASTEXITCODE"
    if (Test-Path (Join-Path $wslDir 'setup-in-distro.sh')) {
      # v36 final fixes 8: files written right after import could still end up 0-byte after the distro restarts.
      # So each try: run setup -> terminate (flush + full WSL shutdown) -> verify the WRAPPER real output; retry up to 4x.
      $okDocker = $false
      for ($try = 0; $try -lt 4 -and -not $okDocker; $try++) {
        & wsl.exe -d CachyWin-Ubuntu -u root --exec sh /mnt/c/ProgramData/CachyWin/WSL/setup-in-distro.sh 2>&1 | Out-Null
        $setupRc = $LASTEXITCODE
        & wsl.exe --terminate CachyWin-Ubuntu 2>&1 | Out-Null
        Start-Sleep -Seconds 4
        $dv = (& wsl.exe -d CachyWin-Ubuntu -e /usr/local/bin/docker --version 2>&1 | Out-String)
        $okDocker = ($dv -match 'Docker version')
        $sz = (& wsl.exe -d CachyWin-Ubuntu -u root --exec sh -c 'wc -c < /usr/local/bin/docker' 2>&1 | Out-String)
        W "  WSL distro docker setup try=$try rc=$setupRc wrapperOk=$okDocker size=$($sz.Trim())"
        if (-not $okDocker) { & wsl.exe --terminate CachyWin-Ubuntu 2>&1 | Out-Null; Start-Sleep -Seconds 3 }
      }
      if ($okDocker) { & wsl.exe --terminate CachyWin-Ubuntu 2>&1 | Out-Null; Start-Sleep -Seconds 2 }
    }
  }
} catch { W "  WSL offline ERR: $($_.Exception.Message)" }

# ---------------------------------------------------------------------------
# [6/7] Arm Post-Reboot Tasks (OemActivatePostReboot + V36-PostBootFinalize)
# ---------------------------------------------------------------------------
W "[6/7] Arming post-reboot SYSTEM tasks..."
try {
  $licSt = (Get-CimInstance SoftwareLicensingProduct -Filter 'PartialProductKey IS NOT NULL' -EA SilentlyContinue | Select-Object -First 1).LicenseStatus
  if ($licSt -ne 1 -and (Test-Path 'C:\Windows\Setup\Scripts\oem.ps1')) {
    if (-not (Test-Path 'C:\Windows\Temp\pkg') -or -not (Get-ChildItem 'C:\Windows\Temp\pkg' -Recurse -File -ErrorAction SilentlyContinue | Select-Object -First 1)) {
      $m = (Get-PSDrive -PSProvider FileSystem | Where-Object { (Test-Path -LiteralPath ($_.Root + 'sources\install.swm')) -or (Test-Path -LiteralPath ($_.Root + 'sources\install.esd')) } | Select-Object -First 1).Root
      if ($m -and (Test-Path ($m + 'sources\oem\pkg'))) {
        Copy-Item ($m + 'sources\oem\pkg') 'C:\Windows\Temp\pkg' -Recurse -Force -EA SilentlyContinue
      }
    }
    $tr = 'powershell.exe -WindowStyle Hidden -NoProfile -ExecutionPolicy Bypass -File "C:\Windows\Setup\Scripts\oem.ps1"'
    & schtasks.exe /Create /TN "OemActivatePostReboot" /TR $tr /SC ONSTART /RU SYSTEM /RL HIGHEST /F 2>&1 | Out-Null
    W "  Armed OemActivatePostReboot rc=$LASTEXITCODE"
  }
} catch {}

if (Test-Path 'C:\Windows\Setup\Scripts\V36-PostBootFinalize.ps1') {
  $finTr = 'powershell.exe -WindowStyle Hidden -NoProfile -ExecutionPolicy Bypass -File "C:\Windows\Setup\Scripts\V36-PostBootFinalize.ps1"'
  & schtasks.exe /Create /TN "V36-PostBootFinalize" /TR $finTr /SC ONSTART /RU SYSTEM /RL HIGHEST /F 2>&1 | Out-Null
  W "  Armed V36-PostBootFinalize rc=$LASTEXITCODE"
}

# ---------------------------------------------------------------------------
# [7/7] Complete Automatic Cleanup (zero staging/popup leftovers)
# ---------------------------------------------------------------------------
W "[7/7] Cleaning up all setup/staging/popup leftovers..."
Remove-Item 'C:\Windows\Setup\Scripts\ReviOS-PopUp.ps1' -Force -ErrorAction SilentlyContinue
Remove-Item 'C:\Users\Public\Desktop\Setup ReviOS.lnk' -Force -ErrorAction SilentlyContinue
Remove-Item 'C:\Users\Public\Desktop\Microsoft Edge.lnk' -Force -ErrorAction SilentlyContinue
Remove-Item 'C:\Users\Public\Desktop\Argus.lnk' -Force -ErrorAction SilentlyContinue
Remove-Item (Join-Path $deskPath 'Microsoft Edge.lnk') -Force -ErrorAction SilentlyContinue
Remove-Item (Join-Path $deskPath 'DigUp.lnk') -Force -ErrorAction SilentlyContinue
# Al primo accesso Windows svuota il desktop dai collegamenti mentre questo script lavora: si rimettono quelli spariti
$missing = @($DeskLinks | Where-Object { -not (Test-Path (Join-Path $deskPath "$_.lnk")) })
foreach ($n in $missing) { Copy-Item (Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs\$n.lnk") $deskPath -Force -ErrorAction SilentlyContinue }
W "  Desktop: $($DeskLinks.Count) collegamenti, $($missing.Count) rimessi"
Remove-Item (Join-Path ([Environment]::GetFolderPath('Startup')) 'ReviOS-PopUp.lnk') -Force -ErrorAction SilentlyContinue
cmd /c 'reg delete "HKCU\Software\Microsoft\Windows\CurrentVersion\RunOnce" /v "ReviOSPostSetup" /f >nul 2>&1'

foreach ($d in @('C:\ReviOS','C:\Installers','C:\Drivers_Extra','C:\Licenses','C:\Dev')) {
  Remove-Item $d -Recurse -Force -ErrorAction SilentlyContinue
}
Remove-Item 'C:\prep.log' -Force -ErrorAction SilentlyContinue

W "=== V36-AutoSetup COMPLETE ==="
Stop-Transcript -ErrorAction SilentlyContinue
