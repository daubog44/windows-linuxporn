use serde::Serialize;
use std::os::windows::process::CommandExt;
use std::path::Path;
use std::process::Command;
use winreg::enums::*;
use winreg::{RegKey, HKEY};

pub const CREATE_NO_WINDOW: u32 = 0x08000000;

#[derive(Clone, Debug, Serialize, PartialEq, Eq)]
pub enum CheckStatus {
    Pass,
    Warn,
    Fail,
}

#[derive(Clone, Debug, Serialize)]
pub struct CheckItem {
    pub category: String,
    pub name: String,
    pub expected: String,
    pub actual: String,
    pub status: CheckStatus,
    /// true quando l'esito dipende dalla hive HKCU / dal profilo dell'utente che esegue il verifier.
    /// Come SYSTEM (QGA) o come Administrator built-in (Audit Mode) questi check falliscono per design:
    /// il gate golden (--ignore-user) li esclude dal codice di uscita.
    #[serde(default)]
    pub user_scoped: bool,
}

#[derive(Clone, Debug, Default, Serialize)]
pub struct SystemMetrics {
    pub ram_used_mb: u64,
    pub ram_total_mb: u64,
    pub total_ram_gb: u64,
    pub is_ac_power: bool,
    pub cpu_procs: usize,
    pub svchost_procs: usize,
    pub running_services: usize,
    pub c_used_gb: String,
    /// v37: C: used minus pagefile.sys / swapfile.sys / hiberfil.sys (real data on disk)
    pub c_net_gb: String,
    pub c_sysfiles_gb: String,
    pub c_free_gb: String,
    /// v37: minutes since boot, so RAM figures can be compared at the same point (10 / 60 min after logon)
    pub uptime_min: i64,
    pub vbs_status: String,
    pub compact_os: String,
    pub power_scheme: String,
    pub active_autologgers: usize,
    pub is_admin: bool,
}

#[derive(Clone, Debug, Default, Serialize)]
pub struct MaintenanceInfo {
    pub last_run: String,
    pub status: String,
    pub reclaimed_mb: f64,
    pub duration_sec: f64,
    pub drift_additions: usize,
    pub drift_summary: String,
    pub weekly_task: String,
    pub weekly_present: bool,
    pub selfheal_task: String,
    pub selfheal_present: bool,
    pub selfheal_last: String,
    pub selfheal_restored: usize,
    pub next_run: String,
}

#[derive(Clone, Debug, Default, Serialize)]
pub struct AuditReport {
    pub pass_count: usize,
    pub warn_count: usize,
    pub fail_count: usize,
    pub metrics: SystemMetrics,
    pub maintenance: MaintenanceInfo,
    pub updates: crate::update::Summary,
    pub backup: crate::backup::BackupInfo,
    pub checks: Vec<CheckItem>,
    pub residuals_found: Vec<String>,
    pub uefi_summary: Vec<(String, String)>,
}

impl AuditReport {
    /// Cio' che si legge subito, per disegnare la finestra mentre l'audit completo gira. Senza controlli in `checks`.
    pub fn quick() -> Self {
        Self {
            metrics: SystemMetrics { is_admin: check_is_admin(), ..Default::default() },
            maintenance: MaintenanceInfo { status: "lettura in corso".into(), ..Default::default() },
            updates: crate::update::summary(&crate::update::Env::system()),
            backup: crate::backup::read_info(),
            ..Default::default()
        }
    }
}

pub fn run_silent(prog: &str, args: &[&str]) -> String {
    Command::new(prog)
        .args(args)
        .creation_flags(CREATE_NO_WINDOW)
        .output()
        .map(|o| {
            let mut s = String::from_utf8_lossy(&o.stdout).into_owned();
            if s.trim().is_empty() {
                s = String::from_utf8_lossy(&o.stderr).into_owned();
            }
            s.trim().to_string()
        })
        .unwrap_or_default()
}

fn reg_dword(root: HKEY, path: &str, name: &str) -> Option<u32> {
    let rk = RegKey::predef(root);
    let sub = rk.open_subkey_with_flags(path, KEY_READ).ok()?;
    sub.get_value::<u32, _>(name).ok()
}

fn reg_str(root: HKEY, path: &str, name: &str) -> Option<String> {
    let rk = RegKey::predef(root);
    let sub = rk.open_subkey_with_flags(path, KEY_READ).ok()?;
    sub.get_value::<String, _>(name).ok()
}

/// Token elevato. (`net session`, usato prima, dipende dal servizio Server, qui su richiesta.)
pub fn check_is_admin() -> bool {
    use windows_sys::Win32::Foundation::{CloseHandle, HANDLE};
    use windows_sys::Win32::Security::{GetTokenInformation, TokenElevation, TOKEN_ELEVATION, TOKEN_QUERY};
    use windows_sys::Win32::System::Threading::{GetCurrentProcess, OpenProcessToken};
    unsafe {
        let mut token: HANDLE = std::mem::zeroed();
        if OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &mut token) == 0 {
            return false;
        }
        let mut e = TOKEN_ELEVATION { TokenIsElevated: 0 };
        let mut n = 0u32;
        let ok = GetTokenInformation(token, TokenElevation, (&mut e as *mut TOKEN_ELEVATION).cast(), std::mem::size_of::<TOKEN_ELEVATION>() as u32, &mut n);
        CloseHandle(token);
        ok != 0 && e.TokenIsElevated != 0
    }
}

pub fn query_memory_and_power() -> (u64, u64, u64, bool) {
    use windows_sys::Win32::System::Power::{GetSystemPowerStatus, SYSTEM_POWER_STATUS};
    use windows_sys::Win32::System::SystemInformation::{GlobalMemoryStatusEx, MEMORYSTATUSEX};

    let mut ms = MEMORYSTATUSEX {
        dwLength: std::mem::size_of::<MEMORYSTATUSEX>() as u32,
        dwMemoryLoad: 0,
        ullTotalPhys: 0,
        ullAvailPhys: 0,
        ullTotalPageFile: 0,
        ullAvailPageFile: 0,
        ullTotalVirtual: 0,
        ullAvailVirtual: 0,
        ullAvailExtendedVirtual: 0,
    };
    let mut ps = SYSTEM_POWER_STATUS {
        ACLineStatus: 1,
        BatteryFlag: 0,
        BatteryLifePercent: 255,
        SystemStatusFlag: 0,
        BatteryLifeTime: 0,
        BatteryFullLifeTime: 0,
    };
    unsafe {
        GlobalMemoryStatusEx(&mut ms);
        GetSystemPowerStatus(&mut ps);
    }
    let total_mb = ms.ullTotalPhys / (1024 * 1024);
    let avail_mb = ms.ullAvailPhys / (1024 * 1024);
    let used_mb = total_mb.saturating_sub(avail_mb);
    let total_gb = (ms.ullTotalPhys + (512 * 1024 * 1024)) / (1024 * 1024 * 1024);
    let is_ac = ps.ACLineStatus != 0;
    (used_mb, total_mb, total_gb, is_ac)
}

fn add_check(
    checks: &mut Vec<CheckItem>,
    cat: &str,
    name: &str,
    expected: &str,
    actual: String,
    ok: bool,
    warn_only: bool,
) {
    let status = if ok {
        CheckStatus::Pass
    } else if warn_only {
        CheckStatus::Warn
    } else {
        CheckStatus::Fail
    };
    checks.push(CheckItem {
        category: cat.to_string(),
        name: name.to_string(),
        expected: expected.to_string(),
        actual,
        status,
        user_scoped: false,
    });
}

/// Nomi dei check che leggono HKCU / il profilo dell'utente corrente: il loro esito dipende da
/// CHI esegue il verifier (DevUser vs SYSTEM vs Administrator in Audit Mode). Marcati user_scoped
/// cosi' il gate golden (--ignore-user) non blocca su di essi.
pub const USER_SCOPED_CHECKS: [&str; 14] = [
    "Programmi grafici sulla scheda piu' potente",
    "WSL rende la memoria a Windows",
    "TDR=10s & trasparenza del tema",
    "Mouse 1:1 & gestore attivita' Argus",
    "Stamp libero per la cattura di Smooth",
    "Cargo config con sccache",
    "Shell di sessione",
    "Tema di Orbit applicato",
    "App predefinite dell'utente",
    "Avvii automatici indesiderati spenti",
    "Cartella Dev sul desktop",
    "Heronite incluso e installato",
    "Pin della barra Smooth",
    "Scrivania pulita",
];

fn task_query(name: &str) -> (bool, String) {
    let out = run_silent("schtasks.exe", &["/Query", "/TN", name, "/FO", "LIST"]);
    let lower = out.to_lowercase();
    let present = !out.trim().is_empty() && !lower.contains("error") && !lower.contains("errore");
    let mut next = String::new();
    for line in out.lines() {
        let l = line.trim();
        let low = l.to_lowercase();
        if low.starts_with("next run time") || low.starts_with("prossima esecuzione") {
            if let Some(pos) = l.find(':') {
                let val = l[pos + 1..].trim();
                if !val.is_empty() {
                    next = val.to_string();
                }
            }
        }
    }
    (present, next)
}

pub fn read_maintenance_info() -> MaintenanceInfo {
    let z = |v: &serde_json::Value, k: &str| -> String {
        match v.get(k) {
            Some(serde_json::Value::String(s)) => s.clone(),
            Some(serde_json::Value::Null) | None => String::new(),
            Some(other) => other.to_string(),
        }
    };
    let zf = |v: &serde_json::Value, k: &str| -> f64 { v.get(k).and_then(|x| x.as_f64()).unwrap_or(0.0) };
    let za = |v: &serde_json::Value, k: &str| -> usize {
        v.get(k).and_then(|x| x.as_array()).map(|a| a.len()).unwrap_or(0)
    };

    let mut last_run = "mai".to_string();
    let mut status = "never".to_string();
    let mut reclaimed_mb = 0.0;
    let mut duration_sec = 0.0;
    let mut drift_additions = 0usize;
    let mut drift_summary = "nessun dato".to_string();

    if let Ok(raw) = std::fs::read_to_string(r"C:\ProgramData\CachyWin\maintenance-last.json") {
        let txt = raw.trim_start_matches('\u{feff}');
        if let Ok(v) = serde_json::from_str::<serde_json::Value>(txt) {
            let fin = z(&v, "finishedAt");
            if !fin.is_empty() {
                last_run = fin.chars().take(19).collect::<String>().replace('T', " ");
            }
            let st = z(&v, "status");
            if !st.is_empty() {
                status = st;
            }
            reclaimed_mb = zf(&v, "reclaimedMB");
            duration_sec = zf(&v, "durationSec");
            if let Some(arr) = v.get("driftNewServices").and_then(|x| x.as_array()) {
                drift_additions += arr.len();
            }
            if let Some(arr) = v.get("driftNewTasks").and_then(|x| x.as_array()) {
                drift_additions += arr.len();
            }
            if let Some(arr) = v.get("driftNewDrivers").and_then(|x| x.as_array()) {
                drift_additions += arr.len();
            }
            if let Some(arr) = v.get("driftNewFilters").and_then(|x| x.as_array()) {
                drift_additions += arr.len();
            }
            drift_summary = format!(
                "+{} svc / +{} task / +{} drv / +{} flt",
                za(&v, "driftNewServices"),
                za(&v, "driftNewTasks"),
                za(&v, "driftNewDrivers"),
                za(&v, "driftNewFilters")
            );
        }
    }

    let (weekly_present, mut next_run) = task_query("CachyWin-Maintenance");
    let (selfheal_present, _) = task_query("CachyWin-SelfHeal-WU");
    if !weekly_present {
        next_run.clear();
    }

    let mut selfheal_last = "mai".to_string();
    let mut selfheal_restored = 0usize;
    if let Ok(raw) = std::fs::read_to_string(r"C:\ProgramData\CachyWin\selfheal-last.json") {
        let txt = raw.trim_start_matches('\u{feff}');
        if let Ok(v) = serde_json::from_str::<serde_json::Value>(txt) {
            let fin = z(&v, "finishedAt");
            if !fin.is_empty() {
                selfheal_last = fin.chars().take(19).collect::<String>().replace('T', " ");
            }
            selfheal_restored = za(&v, "servicesRestored");
        }
    }

    MaintenanceInfo {
        last_run,
        status,
        reclaimed_mb,
        duration_sec,
        drift_additions,
        drift_summary,
        weekly_task: if weekly_present { "Registrato".into() } else { "Assente".into() },
        weekly_present,
        selfheal_task: if selfheal_present { "Registrato".into() } else { "Assente".into() },
        selfheal_present,
        selfheal_last,
        selfheal_restored,
        next_run,
    }
}

pub fn run_full_audit() -> AuditReport {
    let mut checks = Vec::new();
    let (ram_used_mb, ram_total_mb, total_ram_gb, is_ac_power) = query_memory_and_power();

    // Batch snapshot via 1 fast PowerShell CIM/service/disk query (no window)
    let ps_cmd = r#"
$ErrorActionPreference='SilentlyContinue'
$lic = Get-CimInstance SoftwareLicensingProduct -Filter 'PartialProductKey IS NOT NULL' | Select -First 1
$dg = Get-CimInstance -Namespace root\Microsoft\Windows\DeviceGuard -ClassName Win32_DeviceGuard
$d = Get-PSDrive C
$procs = Get-Process
$svch = ($procs | ? ProcessName -eq 'svchost').Count
$rsvcs = (Get-Service | ? Status -eq 'Running').Count
$sh = ($procs | ? ProcessName -eq 'SearchHost').Count
$ss = ($procs | ? ProcessName -eq 'Secure System').Count
$opt = ($procs | ? ProcessName -eq 'CachyWin-Optimizer').Count
$optPriv = [math]::Round((($procs | ? ProcessName -eq 'CachyWin-Optimizer' | Select -First 1).PrivateMemorySize64)/1MB, 1)
$bgTasks = @('\Microsoft\Windows\Shell\FamilySafetyMonitor','\Microsoft\Windows\Sustainability\SustainabilityTelemetry','\Microsoft\Windows\CloudRestore\Backup','\Microsoft\Windows\PushToInstall\Registration','\Microsoft\Windows\Flighting\OneSettings\RefreshCache','\Microsoft\Windows\AppListBackup\Backup')
$bgOn = 0; $bgSeen = 0
foreach ($t in $bgTasks) { $i = $t.LastIndexOf('\'); $st = Get-ScheduledTask -TaskPath $t.Substring(0, $i + 1) -TaskName $t.Substring($i + 1); if ($st) { $bgSeen++; if ($st.State -ne 'Disabled') { $bgOn++ } } }
$tasksOn = @(Get-ScheduledTask | ? State -ne 'Disabled').Count
$assocPol = "$((Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System' -Name DefaultAssociationsConfiguration -EA SilentlyContinue).DefaultAssociationsConfiguration)"
function ProgCmd($id) { "$((Get-ItemProperty "Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Classes\$id\shell\open\command" -EA SilentlyContinue).'(default)')" }
function CmdOk($c) { if (-not $c) { return $false }; $exe = if ($c -match '^"([^"]+)"') { $Matches[1] } else { ($c -split ' ')[0] }; Test-Path ([Environment]::ExpandEnvironmentVariables($exe)) }
$txtCmd = ProgCmd 'CachyWin.Text'; $imgCmd = ProgCmd 'CachyWin.Image'
$fa = Get-Content 'C:\ProgramData\CachyWin\fileassoc-last.json' -Raw -EA SilentlyContinue | ConvertFrom-Json
function UserApp($e) { "$((Get-ItemProperty "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\$e\UserChoice" -EA SilentlyContinue).ProgId)" }
$exts = [ordered]@{ '.txt' = 'CachyWin.Text'; '.jpg' = 'CachyWin.Image'; '.mp4' = 'AppX71y36gaa5n2r7mepf9vcke8wexgppp8s'; '.pdf' = 'PdfGear.App.1'; '.zip' = 'AppX6a16cakne8sw1am354gskv4cqb6cygff' }
$extBad = @($exts.Keys | ? { (UserApp $_) -ne $exts[$_] }) -join ' '
$mm = Get-MMAgent
$sysB = [int64](Get-ChildItem C:\ -Force -File | ? { $_.Name -in 'pagefile.sys','swapfile.sys','hiberfil.sys' } | Measure-Object Length -Sum).Sum
$os = Get-CimInstance Win32_OperatingSystem
$wifi = @(Get-NetAdapter -Physical | ? { $_.NdisPhysicalMedium -eq 9 -or $_.PhysicalMediaType -match '802\.11|Wireless' }).Count
function FeatState($n) { try { $f = Get-WindowsOptionalFeature -Online -FeatureName $n -EA Stop; if ($f) { "$($f.State)" } else { 'Absent' } } catch { 'NoAdmin' } }
$psv2 = FeatState 'MicrosoftWindowsPowerShellV2Root'
$wmp = FeatState 'MediaPlayback'
$gone = @('C:\Program Files\Lite XL','C:\Program Files\LiteXL','C:\Program Files\Everything','C:\Program Files\7-Zip','C:\Program Files\MPC-HC','C:\Program Files\MPC-HC64','C:\Program Files\Kopia','C:\Program Files\EarTrumpet','C:\Program Files\EcoPaste','C:\Program Files\Notepad++','C:\Windows\System32\SnippingTool.exe','C:\Program Files\rtaskmgr\rtaskmgr-win32.exe') | ? { Test-Path $_ }
if (Get-Service Everything -EA SilentlyContinue) { $gone += 'servizio Everything' }
$gone += @(Get-ChildItem "$env:USERPROFILE\Desktop", 'C:\Users\Public\Desktop' -Filter *.lnk -EA SilentlyContinue | ? { $_.BaseName -in 'Lite XL', 'Everything', 'CachyWin Control' } | % Name)
$helKey = 'HKLM:\SOFTWARE\Policies\Helium'
$helSav = [int](Get-ItemProperty $helKey -Name MemorySaverModeSavings -EA SilentlyContinue).MemorySaverModeSavings
$helHe = [int](Get-ItemProperty $helKey -Name HighEfficiencyModeEnabled -EA SilentlyContinue).HighEfficiencyModeEnabled
$helBg = (Get-ItemProperty $helKey -Name BackgroundModeEnabled -EA SilentlyContinue).BackgroundModeEnabled
$helLaunch = (Test-Path 'C:\Program Files\CachyWin\cachywin-helium.exe') -and ("$((Get-ItemProperty 'HKLM:\SOFTWARE\Classes\CachyWin.Helium\shell\open\command' -EA SilentlyContinue).'(default)')" -like '*cachywin-helium.exe*')
$helRepair = "$((Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run' -Name CachyWinHelium -EA SilentlyContinue).CachyWinHelium)" -like '*cachywin-helium.exe*--cachywin-repair'
# v49: stampante PDF; "pending" = Windows non riesce a installarla (evento 359, errore 587)
$pdfPrn = if (Get-Printer -Name "Microsoft Print to PDF" -EA SilentlyContinue) { "ok" } elseif (Test-Path "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Print\OfflinePrinters\Microsoft Print To PDF") { "pending" } else { "assente (tolta o funzionalita' spenta)" }
$helSleep = Test-Path 'C:\Program Files\CachyWin\appconfig\helium-tab-sleeper\manifest.json'
$helWeb = "$((Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\Shell\Associations\UrlAssociations\https\UserChoice' -EA SilentlyContinue).ProgId)"
$gwExe = Test-Path 'C:\Program Files\glzr.io\GlazeWM\glazewm.exe'
$gwRun = "$((Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run' -Name GlazeWM -EA SilentlyContinue).GlazeWM)"
$gwProc = ($procs | ? ProcessName -eq 'glazewm').Count
$wrFiles = 'rs-search\rs.exe','rust-settings\rust-settings.exe','winrust-disk\wiztree.exe','wintools\wintools.exe','debloat\debloat.exe','purge\purge.exe','CachyWin\cachywin-shell.exe' | % { "C:\Program Files\$_" }
$wrMissing = @($wrFiles | ? { -not (Test-Path $_) } | % { Split-Path $_ -Leaf }) -join ','
$wrTask = Get-ScheduledTask -TaskName 'WinRust-update' -EA SilentlyContinue
$dcSt = Get-Content 'C:\ProgramData\CachyWin\diskcompact-last.json' -Raw -EA SilentlyContinue | ConvertFrom-Json
$barTasks = @(Get-ScheduledTask -TaskName 'topbar','reshell' -EA SilentlyContinue | ? State -ne 'Disabled').Count
$smCfg = "$(Get-Content "$env:LOCALAPPDATA\Smooth\config.toml" -Raw -EA SilentlyContinue)"
$smUpd = $smCfg -match '(?m)^(check_)?updates?(_check)?\s*=\s*(false|"off")'
$sa = Get-Item 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run' -EA SilentlyContinue
$autoBad = foreach ($k in 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run','HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run') { foreach ($n in (Get-Item $k -EA SilentlyContinue).Property) { if ($n -match 'WingetUI|UniGetUI|Filee|RustDesk|Obsidian|LocalSend|Text-?Grab|PDFgear|Upscayl') { $b = if ($sa) { $sa.GetValue($n) }; if (-not ($b -and ($b[0] -band 1))) { $n } } } }
if ((Get-Service RustDesk -EA SilentlyContinue).StartType -eq 'Automatic') { $autoBad = @($autoBad) + 'servizio RustDesk' }
$thm = Get-Content "$env:LOCALAPPDATA\CachyWin\theme.json" -Raw -EA SilentlyContinue | ConvertFrom-Json
$thmBar = $smCfg -match '(?m)^accent\s*=\s*"([^"]+)"' -and $thm -and $Matches[1] -eq $thm.accent
$gwCfg = "$(Get-Content "$env:USERPROFILE\.glzr\glazewm\config.yaml" -Raw -EA SilentlyContinue)"
$thmGw = $thm -and $gwCfg -match [regex]::Escape($thm.accent)
$devL = "$env:USERPROFILE\Desktop\Dev.lnk"; $devT = if (Test-Path $devL) { (New-Object -ComObject WScript.Shell).CreateShortcut($devL).TargetPath }
$lsFw = @(Get-NetFirewallRule -DisplayName 'LocalSend TCP','LocalSend UDP' -EA SilentlyContinue | ? Enabled -eq 'True').Count
$sameExe = try { (Get-FileHash 'C:\Program Files\CachyWin\orbit.exe' -EA Stop).Hash -eq (Get-FileHash 'C:\Program Files\CachyWin\cachywin-control.exe' -EA Stop).Hash } catch { $false }
# v46: SystemSlim (Reserved Storage off, UI native nascoste), Heronite, pin barra Smooth, scrivania pulita
$slim = Get-Content 'C:\ProgramData\CachyWin\system-slim-last.json' -Raw -EA SilentlyContinue | ConvertFrom-Json
$uiNames = 'resmon.exe','perfmon.exe','perfmon.msc','taskschd.msc','wf.msc','firewall.cpl','cleanmgr.exe'
$uiOrig = @($uiNames | ? { Test-Path "$env:WINDIR\System32\$_" })
$uiDis = @($uiNames | ? { Test-Path "$env:WINDIR\System32\$_.disabled" }).Count
$heronite = Test-Path (Join-Path $env:LOCALAPPDATA 'Programs\Heronite\heronite-rs.exe')
$smPins = [bool]($smCfg -match '(?m)^\s*pins\s*=\s*\[[^\]]')
$deskExtra = @(Get-ChildItem "$env:USERPROFILE\Desktop",'C:\Users\Public\Desktop' -Filter *.lnk -EA SilentlyContinue | ? { $_.BaseName -notin 'Dev','Backup' } | % BaseName) | Select-Object -Unique
$wrShell = "$((Get-ItemProperty 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Winlogon' -Name Shell -EA SilentlyContinue).Shell)"
$wf = FeatState 'WorkFolders-Client'
$shui = try { if (Get-AppxProvisionedPackage -Online -EA Stop | ? DisplayName -eq 'Microsoft.SecHealthUI') { 'Provisioned' } else { 'Absent' } } catch { 'NoAdmin' }
$vols = (Get-Volume | ? { $_.DriveType -eq 'Fixed' -and $_.FileSystem -eq '' -and $_.Size -eq 0 -and $_.DriveLetter } | % { $_.DriveLetter }) -join ','
$dism = (Invoke-Expression 'compact /compactos:query') -join ' '
$tcp = (Invoke-Expression 'netsh int tcp show supplemental') -join ' '
$glog = (Invoke-Expression 'netsh int tcp show global') -join ' '
$pd = (Get-PhysicalDisk | Select -First 1).MediaType
$priv = (whoami /priv) | Select-String 'SeLockMemoryPrivilege'
$bios = Get-CimInstance Win32_ComputerSystem
$cpu = Get-CimInstance Win32_Processor | Select -First 1
$byp = (fsutil bypassio state c:\) -join ' | '
$wuKey = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
$wuDrv = [int](Get-ItemProperty -Path $wuKey -Name ExcludeWUDriversInQualityUpdates -EA SilentlyContinue).ExcludeWUDriversInQualityUpdates
$wuSearch = [int](Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DriverSearching' -Name SearchOrderConfig -EA SilentlyContinue).SearchOrderConfig
$drvRep = Get-Content 'C:\ProgramData\CachyWin\drivers-last.json' -Raw -Encoding UTF8 -EA SilentlyContinue | ConvertFrom-Json
$wuTrv = [int](Get-ItemProperty -Path $wuKey -Name TargetReleaseVersion -EA SilentlyContinue).TargetReleaseVersion
$wuProd = "$((Get-ItemProperty -Path $wuKey -Name ProductVersion -EA SilentlyContinue).ProductVersion)"
$wuInfo = "$((Get-ItemProperty -Path $wuKey -Name TargetReleaseVersionInfo -EA SilentlyContinue).TargetReleaseVersionInfo)"
$wuNoAuto = [int](Get-ItemProperty -Path "$wuKey\AU" -Name NoAutoUpdate -EA SilentlyContinue).NoAutoUpdate
$edgeInst = [int](Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\EdgeUpdate' -Name InstallDefault -EA SilentlyContinue).InstallDefault
$edgeUpd = [int](Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\EdgeUpdate' -Name UpdateDefault -EA SilentlyContinue).UpdateDefault
$disSR = [int](Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore' -Name DisableSR -EA SilentlyContinue).DisableSR
$mPath = [Environment]::GetEnvironmentVariable('Path','Machine') -split ';'
$devMiss = @('ClaudeCode\claude.exe','RTK\rtk.exe','GitHub CLI\gh.exe' | ? { -not (Test-Path "C:\Program Files\$_") -or $mPath -notcontains "C:\Program Files\$(Split-Path $_)" } | % { Split-Path $_ -Leaf })
$clCfg = Get-Content 'C:\Users\Default\.claude\settings.json' -Raw -EA SilentlyContinue | ConvertFrom-Json
if ("$($clCfg.hooks.PreToolUse.hooks.command)" -notmatch 'rtk hook claude' -or $clCfg.env.DISABLE_UPDATES -ne '1') { $devMiss += 'impostazioni del profilo Default' }
if (@(Get-ChildItem 'C:\Users\Default\.claude\skills' -Directory -EA SilentlyContinue).Count -lt 4) { $devMiss += 'plugin' }
$store = @(Get-AppxPackage Microsoft.WindowsStore -EA SilentlyContinue).Count
$ugMiss = @('UniGetUI.exe','pinget.exe' | ? { -not (Test-Path "C:\Program Files\UniGetUI\$_") })
$gpuPref = @((Get-Item 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences' -EA SilentlyContinue) | ? { $_ } | % { $k = $_; $k.Property | ? { "$($k.GetValue($_))" -match 'GpuPreference=2;' } }).Count
$gpu = Get-Content 'C:\ProgramData\CachyWin\gpu-last.json' -Raw -Encoding UTF8 -EA SilentlyContinue | ConvertFrom-Json
$engMiss = @('pandoc','ghostscript','ffmpeg' | ? { -not (Test-Path "C:\Program Files\Filee\engines\$_\*") })
$wslCfg = "$(Get-Content "$env:USERPROFILE\.wslconfig" -Raw -EA SilentlyContinue)" -match '(?mi)^\s*autoMemoryReclaim\s*=\s*(gradual|dropCache)'
$wslTask = (Get-ScheduledTask -TaskName 'CachyWin-WslIdle' -EA SilentlyContinue).State -in 'Ready','Running'
$ours = $procs | ? { $_.ProcessName -in 'smooth','cachywin-shell','CachyWin-Optimizer','glazewm' }
$oursMB = [math]::Round(($ours | Measure-Object PrivateMemorySize64 -Sum).Sum / 1MB, 1)
$svcs = @{}
foreach ($s in 'HvHost','vmms','vmcompute','HNS','WSLService','sshd','Spooler','bthserv','LanmanServer','SysMain','WSearch','BITS','wuauserv','UsoSvc','ssh-agent','ShellHWDetection','WlanSvc') {
  $o = Get-Service $s
  $svcs[$s] = if ($o) { "$($o.Status)/$($o.StartType)" } else { 'MISSING' }
}
[PSCustomObject]@{
  licStatus = [int]$lic.LicenseStatus
  devMiss = ($devMiss -join ', ')
  store = $store
  ugMiss = ($ugMiss -join ', ')
  gpuVk = "$(@($gpu.vulkan)[0].name)"
  gpuSoft = [bool]$gpu.fallback
  gpuErr = "$($gpu.error)"
  gpuCard = "$(@($gpu.cards)[0].name)"
  gpuPref = $gpuPref
  engMiss = ($engMiss -join ', ')
  wslCfg = [bool]$wslCfg
  wslTask = [bool]$wslTask
  oursMB = $oursMB
  oursN = @($ours).Count
  vbs = [int]$dg.VirtualizationBasedSecurityStatus
  cUsed = [math]::Round($d.Used/1GB, 2)
  cNet = [math]::Round(($d.Used - $sysB)/1GB, 2)
  cSys = [math]::Round($sysB/1GB, 2)
  cFree = [math]::Round($d.Free/1GB, 2)
  uptimeMin = [int]((Get-Date) - $os.LastBootUpTime).TotalMinutes
  preLaunch = [bool]$mm.ApplicationPreLaunch
  launchPf = [bool]$mm.ApplicationLaunchPrefetching
  memCompProc = [bool]($procs | ? ProcessName -eq 'Memory Compression')
  wifi = $wifi
  psv2 = $psv2
  wmp = $wmp
  gone = ($gone -join ', ')
  extBad = $extBad
  assocNotes = (@($fa.notes) -join '; ')
  barTasks = $barTasks
  smInstalled = (Test-Path 'C:\Program Files\Smooth\smooth.exe')
  smRunning = [bool]($procs | ? ProcessName -eq 'smooth')
  smCfg = [bool]$smCfg
  smUpd = [bool]$smUpd
  explorer = [bool]($procs | ? ProcessName -eq 'explorer')
  autoBad = (@($autoBad) -join ', ')
  theme = "$($thm.id)"
  themeOk = [bool]($thmBar -and $thmGw)
  themeTransparent = [bool]$thm.transparency
  devTarget = "$devT"
  fwRules = $lsFw
  orbitAlias = [bool]$sameExe
  slimReserved = "$($slim.reservedStorage)"
  slimAt = "$($slim.at)"
  slimUiOrig = ($uiOrig -join ',')
  slimUiDisabled = $uiDis
  heronite = [bool]$heronite
  smPins = $smPins
  deskExtra = (@($deskExtra) -join ',')
  starship = [bool]((Test-Path 'C:\Program Files\Starship\starship.exe') -and (Test-Path 'C:\Users\Default\.config\starship.toml'))
  heliumSavings = $helSav
  heliumHighEff = $helHe
  heliumBgOff = ($helBg -eq 0)
  heliumLauncher = $helLaunch
  heliumSleeper = $helSleep
  heliumRepair = $helRepair
  pdfPrinter = "$pdfPrn"
  heliumWeb = $helWeb
  glazeInstalled = $gwExe
  glazeAutostart = ($gwRun -match 'glazewm\.exe')
  glazeRunning = ($gwProc -gt 0)
  appCfgState = (Test-Path 'C:\ProgramData\CachyWin\appconfig-last.json')
  wrMissing = $wrMissing
  lzxMode = "$($dcSt.mode)"
  lzxDone = [int]$dcSt.done
  lzxFolders = [int]$dcSt.folders
  wrUpdateOff = ((-not $wrTask) -or ("$($wrTask.State)" -eq 'Disabled'))
  wrShell = $wrShell
  wrBar = [bool]($procs | ? ProcessName -eq 'topbar')
  workFolders = $wf
  secHealthUi = $shui
  procs = $procs.Count
  svchost = $svch
  rsvcs = $rsvcs
  searchHost = $sh
  secureSystem = $ss
  optRunning = ($opt -gt 0)
  optPrivMB = $optPriv
  bgTasksOn = $bgOn
  bgTasksSeen = $bgSeen
  tasksOn = $tasksOn
  assocPolicy = $assocPol
  txtOk = (CmdOk $txtCmd)
  imgOk = (CmdOk $imgCmd)
  txtApp = $(if ($txtCmd -match 'wintools') { 'Blocco note WinRust' } elseif ($txtCmd -match 'Zed') { 'Zed' } else { 'none' })
  memComp = [bool]$mm.MemoryCompression
  pageComb = [bool]$mm.PageCombining
  ghostVols = $vols
  compactActive = ($dism -match 'Compact state|compresso')
  bbr2 = ($tcp -match 'bbr2')
  loopback = ($glog -match 'cing State +: d')  # v35: RSC disabled (Loopback Fast-Path removed from netsh on 24H2)
  mediaType = "$pd"
  lockMem = "$priv".Trim()
  sysModel = "$($bios.Model)"
  cpuName = "$($cpu.Name)".Trim()
  virtFw = "$($cpu.VirtualizationFirmwareEnabled)"
  bypassIo = $byp
  wuDrv = $wuDrv
  wuSearch = $wuSearch
  drvAt = "$($drvRep.at)"
  drvFail = [int]$drvRep.failed
  drvProb = @($drvRep.problemDevices | ? { $_ }).Count
  drvNet = (@($drvRep.networkMissing | ? { $_ }) -join ', ')
  wuTrv = $wuTrv
  wuProd = $wuProd
  wuInfo = $wuInfo
  wuNoAuto = $wuNoAuto
  edgeInst = $edgeInst
  edgeUpd = $edgeUpd
  disSR = $disSR
  printScreen = [int](Get-ItemProperty -Path 'HKCU:\Control Panel\Keyboard' -Name PrintScreenKeyForSnippingEnabled -EA SilentlyContinue).PrintScreenKeyForSnippingEnabled
  cargoCfg = [bool]((Test-Path (Join-Path $env:USERPROFILE '.cargo\config.toml')) -and ((Get-Content (Join-Path $env:USERPROFILE '.cargo\config.toml') -Raw -EA SilentlyContinue) -match 'sccache'))
  defProfile = [bool]((Test-Path 'C:\Users\Default\.wslconfig') -and (Test-Path 'C:\Users\Default\.wezterm.lua') -and (Test-Path 'C:\Users\Default\.gitconfig') -and (Test-Path 'C:\Users\Default\.cargo\config.toml'))
  dohPolicy = [int](Get-ItemProperty -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient' -Name DoHPolicy -EA SilentlyContinue).DoHPolicy
  svcs = $svcs
} | ConvertTo-Json -Compress
"#;
    let raw_json = run_silent("powershell.exe", &["-NoProfile", "-ExecutionPolicy", "Bypass", "-Command", ps_cmd]);
    let val: serde_json::Value = serde_json::from_str(&raw_json).unwrap_or(serde_json::Value::Null);

    let get_i = |k: &str| val.get(k).and_then(|v| v.as_i64()).unwrap_or(-1);
    let get_b = |k: &str| val.get(k).and_then(|v| v.as_bool()).unwrap_or(false);
    let get_s = |k: &str| val.get(k).and_then(|v| v.as_str()).unwrap_or("").to_string();
    let get_svc = |k: &str| {
        val.get("svcs")
            .and_then(|m| m.get(k))
            .and_then(|v| v.as_str())
            .unwrap_or("UNKNOWN")
            .to_string()
    };

    // Core provisioning & security overhead
    let lic_status = get_i("licStatus");
    add_check(&mut checks, "Sistema & Provisioning", "Provisioning OEM Windows IoT LTSC", "Status=1", format!("Status={}", lic_status), lic_status == 1, false);

    let vbs = get_i("vbs");
    add_check(&mut checks, "Sistema & Provisioning", "VBS / Secure System (VTL1)", "VBS=0, Procs=0", format!("VBS={}, SecSys={}", vbs, get_i("secureSystem")), vbs == 0 && get_i("secureSystem") == 0, false);

    let edge_abs = !Path::new(r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe").exists();
    add_check(&mut checks, "Sistema & Provisioning", "Edge Browser & Defender Rimossi", "msedge.exe=False, MpCmdRun=False", format!("EdgeAssente={}, SearchHost={}", edge_abs, get_i("searchHost")), edge_abs && get_i("searchHost") == 0, false);

    // Virtualization & Core Dev
    for svc in ["HvHost", "sshd"] {
        let st = get_svc(svc);
        let ok = st.starts_with("Running");
        add_check(&mut checks, "Hyper-V / WSL2 / Core", &format!("Servizio {}", svc), "Running", st, ok, false);
    }
    // v37: on-demand (0 MB at idle). wsl.exe COM-activates WSLService, WSL2/Docker trigger vmcompute/HNS,
    // vmms starts from the "Avvia Hyper-V" toggle. Only Disabled/missing is a failure.
    for svc in ["vmms", "vmcompute", "HNS", "WSLService"] {
        let st = get_svc(svc);
        let ok = !st.contains("Disabled") && st != "MISSING" && st != "UNKNOWN";
        add_check(&mut checks, "Hyper-V / WSL2 / Core", &format!("Servizio {} (on-demand)", svc), "Manual/Auto, non Disabled", st, ok, false);
    }

    // Functional services (Manual on-demand, Spooler Automatic Delayed)
    for svc in ["Spooler", "bthserv", "LanmanServer"] {
        let st = get_svc(svc);
        let ok = st.contains("Manual") || st.contains("Running") || (svc == "Spooler" && st.contains("Auto"));
        add_check(&mut checks, "Servizi Funzionali (On-Demand)", &format!("{} (Plug&Play)", svc), if svc == "Spooler" { "Auto (Delayed) o Running" } else { "Manual o Running (no Disabled)" }, st, ok, true);
    }
    let usosvc = get_svc("UsoSvc");
    add_check(&mut checks, "Servizi Funzionali (On-Demand)", "UsoSvc (Update Orchestrator)", "Manual o Running", usosvc.clone(), usosvc.contains("Manual") || usosvc.contains("Running"), false);
    // v37: ssh-agent / ShellHWDetection on Manual (RAM at idle)
    let agent = get_svc("ssh-agent");
    let shwd = get_svc("ShellHWDetection");
    add_check(&mut checks, "Servizi Funzionali (On-Demand)", "ssh-agent & ShellHWDetection (RAM idle)", "Manual (non Automatic)", format!("ssh-agent={} ShellHW={}", agent, shwd), !agent.contains("Automatic") && !shwd.contains("Automatic"), true);
    // v37: WlanSvc has no start trigger: with a Wi-Fi adapter it must be Automatic, or a laptop boots offline
    let wifi = get_i("wifi").max(0);
    let wlan = get_svc("WlanSvc");
    let wlan_ok = wifi == 0 || wlan.contains("Automatic");
    add_check(&mut checks, "Servizi Funzionali (On-Demand)", "WlanSvc (Wi-Fi al boot)", "Automatic se esiste un adattatore Wi-Fi", format!("adattatori Wi-Fi={} WlanSvc={}", wifi, wlan), wlan_ok, false);

    // Kernel, Registry & Memory
    let split = reg_dword(HKEY_LOCAL_MACHINE, r"SYSTEM\CurrentControlSet\Control", "SvcHostSplitThresholdInKB").unwrap_or(0);
    add_check(&mut checks, "Kernel & Memoria", "SvcHostSplitThresholdInKB", "0x04000000 (64GB)", format!("0x{:08X}", split), split == 0x04000000, false);

    let prio = reg_dword(HKEY_LOCAL_MACHINE, r"SYSTEM\CurrentControlSet\Control\PriorityControl", "Win32PrioritySeparation").unwrap_or(0);
    add_check(&mut checks, "Kernel & Memoria", "Scheduler Win32PrioritySeparation", "38 (0x26)", format!("{}", prio), prio == 38, false);

    let lsc = reg_dword(HKEY_LOCAL_MACHINE, r"SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management", "LargeSystemCache").unwrap_or(99);
    let pool_max = reg_dword(HKEY_LOCAL_MACHINE, r"SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management", "PoolUsageMaximum").unwrap_or(0);
    add_check(&mut checks, "Kernel & Memoria", "LargeSystemCache & PoolUsageMaximum", "0 & 60", format!("LSC={} PoolMax={}", lsc, pool_max), lsc == 0 && pool_max == 60, false);

    let dpe = reg_dword(HKEY_LOCAL_MACHINE, r"SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management", "DisablePagingExecutive").unwrap_or(0);
    let dpe_exp = if total_ram_gb >= 12 { 1 } else { 0 };
    add_check(&mut checks, "Kernel & Memoria", "DisablePagingExecutive (Adattivo >=12GB)", &format!("{}", dpe_exp), format!("{} ({} GB RAM)", dpe, total_ram_gb), dpe == dpe_exp, false);

    let ipl = reg_dword(HKEY_LOCAL_MACHINE, r"SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management", "IoPageLockLimit").unwrap_or(0);
    let ipl_ok = if total_ram_gb >= 32 { ipl == 0x40000000 } else if total_ram_gb >= 16 { ipl == 0x20000000 } else { true };
    add_check(&mut checks, "Kernel & Memoria", "IoPageLockLimit (Adattivo >=16GB)", "Scalato su RAM", format!("0x{:X} ({} GB RAM)", ipl, total_ram_gb), ipl_ok, true);

    let mem_c = get_b("memComp");
    let page_c = get_b("pageComb");
    let pre_launch = get_b("preLaunch");
    let launch_pf = get_b("launchPf");
    add_check(&mut checks, "Kernel & Memoria", "MMAgent (zram/KSM equivalente)", "Comp=True Comb=True PreLaunch=False LaunchPF=False", format!("Comp={} Comb={} PreLaunch={} LaunchPF={}", mem_c, page_c, pre_launch, launch_pf), mem_c && page_c && !pre_launch && !launch_pf, false);
    // v37: SysMain owns the compression store and the MMAgent cmdlets: Automatic on every disk type
    let sysmain = get_svc("SysMain");
    let store = get_b("memCompProc");
    add_check(&mut checks, "Kernel & Memoria", "SysMain + store Memory Compression", "Running/Automatic + processo attivo", format!("SysMain={} Store={}", sysmain, store), sysmain.starts_with("Running") && sysmain.contains("Automatic") && store, false);

    let opt_run = get_b("optRunning");
    add_check(&mut checks, "Kernel & Memoria", "CachyWin-Optimizer (0.5ms / SmartTrim / AC-DC)", "Running", if opt_run { "Running".into() } else { "STOPPED".into() }, opt_run, false);
    // v38: Rust build of the optimizer (~1 MB private); the old .NET build used ~15 MB
    let opt_priv = val.get("optPrivMB").and_then(|v| v.as_f64()).unwrap_or(0.0);
    add_check(&mut checks, "Kernel & Memoria", "CachyWin-Optimizer build Rust (RAM privata)", "< 5 MB", format!("{:.1} MB", opt_priv), !opt_run || opt_priv < 5.0, true);
    // v38: background scheduled tasks for removed/unused features disabled by CachyWin-MemoryProfile
    let bg_on = get_i("bgTasksOn");
    let bg_seen = get_i("bgTasksSeen");
    add_check(&mut checks, "Kernel & Memoria", "Task in background inutili disattivati", "0 attivi (campione di 6)", format!("attivi={} / presenti={} (task attivi totali={})", bg_on, bg_seen, get_i("tasksOn")), bg_on == 0, true);

    // Kernel drivers & ETW
    for (drv, exp_start) in [("CldFlt", 4u32), ("storqosflt", 4), ("Ndu", 4), ("wcifs", 3)] {
        let st = reg_dword(HKEY_LOCAL_MACHINE, &format!(r"SYSTEM\CurrentControlSet\Services\{}", drv), "Start").unwrap_or(99);
        add_check(&mut checks, "Driver Kernel & Minifilter", &format!("Driver {}", drv), &format!("Start={}", exp_start), format!("Start={}", st), st == exp_start || st == 99, true);
    }

    let mut active_al = 0usize;
    let mut readable_al = 0usize;
    if let Ok(al_root) = RegKey::predef(HKEY_LOCAL_MACHINE).open_subkey_with_flags(r"SYSTEM\CurrentControlSet\Control\WMI\Autologger", KEY_READ) {
        for sub_name in al_root.enum_keys().flatten() {
            if let Ok(sub) = al_root.open_subkey_with_flags(&sub_name, KEY_READ) {
                readable_al += 1;
                if sub.get_value::<u32, _>("Start").unwrap_or(0) == 1 {
                    active_al += 1;
                }
            }
        }
    }
    let admin_now = check_is_admin();
    let al_str = if readable_al == 0 && !admin_now {
        "Richiede Admin".to_string()
    } else {
        format!("{}", active_al)
    };
    add_check(&mut checks, "Driver Kernel & Minifilter", "AutoLogger ETW Attivi (Start=1)", "<= 8", al_str, readable_al == 0 || active_al <= 8, true);

    // Storage & Network
    let compact = get_b("compactActive");
    add_check(&mut checks, "Storage & Rete", "CompactOS (XPRESS4K)", "Active", format!("{}", compact), compact, false);

    // v37: dynamic pagefile (initial 1024 MB < maximum) instead of the fixed 4096/4096 MB file
    let paging: Vec<String> = RegKey::predef(HKEY_LOCAL_MACHINE)
        .open_subkey_with_flags(r"SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management", KEY_READ)
        .ok()
        .and_then(|k| k.get_value::<Vec<String>, _>("PagingFiles").ok())
        .unwrap_or_default();
    let pf_first = paging.first().cloned().unwrap_or_default();
    let pf_parts: Vec<u64> = pf_first.split_whitespace().skip(1).filter_map(|t| t.parse::<u64>().ok()).collect();
    let pf_ok = pf_parts.len() == 2 && pf_parts[0] <= 1024 && pf_parts[1] > pf_parts[0];
    add_check(&mut checks, "Storage & Rete", "Pagefile dinamico", "C:\\pagefile.sys 1024 <max>", if pf_first.is_empty() { "n/d".into() } else { pf_first.clone() }, pf_ok, true);

    // v38: machine-wide lightweight default apps (LTSC/ReviOS removed notepad.exe and legacy WMP)
    let pol = get_s("assocPolicy");
    let txt_ok = get_b("txtOk");
    let img_ok = get_b("imgOk");
    add_check(&mut checks, "Storage & Rete", "Associazioni file (testo/immagini)", "policy CachyWin + handler esistenti", format!("testo={}({}) immagini={} policy={}", get_s("txtApp"), txt_ok, img_ok, if pol.is_empty() { "n/d".to_string() } else { pol.clone() }), txt_ok && img_ok && pol.to_ascii_lowercase().ends_with(r"cachywin\defaultassoc.xml"), false);
    let ext_bad = get_s("extBad");
    add_check(&mut checks, "App", "App predefinite dell'utente", "testo WinRust, immagini Oculante, video Screenbox, pdf PDFgear, archivi NanaZip", if ext_bad.is_empty() { "tutte".into() } else { format!("diverse per: {ext_bad}") }, ext_bad.is_empty(), true);
    // v42: le app del catalogo spedite con la ISO (v46: le app per-utente, es. Heronite, hanno un check a parte)
    let cat = crate::backup::catalog();
    let builtin: Vec<_> = cat.iter().filter(|c| c.builtin && !c.per_user).collect();
    let list = |f: &dyn Fn(&crate::backup::CatalogItem) -> bool| builtin.iter().filter(|c| f(c)).map(|c| c.name.as_str()).collect::<Vec<_>>().join(", ");
    let (absent, old) = (list(&|c| !c.installed), list(&|c| c.outdated));
    add_check(&mut checks, "App", "App incluse nella ISO", "tutte installate", format!("{} su {}{}{}", builtin.iter().filter(|c| c.installed).count(), builtin.len(), if absent.is_empty() { String::new() } else { format!(", mancano: {absent}") }, if old.is_empty() { String::new() } else { format!(", da aggiornare: {old}") }), !builtin.is_empty() && absent.is_empty(), false);
    // v46: Heronite, unica app gaming, inclusa e installata per l'utente (Setup Inno in %LOCALAPPDATA%\Programs\Heronite)
    add_check(&mut checks, "App", "Heronite incluso e installato", "heronite-rs.exe nel profilo utente", format!("{}", get_b("heronite")), get_b("heronite"), true);
    let auto_bad = get_s("autoBad");
    add_check(&mut checks, "App", "Avvii automatici indesiderati spenti", "nessuna app residente non richiesta", if auto_bad.is_empty() { "nessuno".into() } else { auto_bad.clone() }, auto_bad.is_empty(), true);
    add_check(&mut checks, "App", "Firewall per LocalSend", "2 regole, reti private e di dominio", format!("{} regole", get_i("fwRules")), get_i("fwRules") >= 2, true);

    // v43
    let none = |s: &str| if s.is_empty() { "niente".to_string() } else { s.to_string() };
    let dev_miss = get_s("devMiss");
    add_check(&mut checks, "Suite Rust & Dev Pack", "Claude Code, RTK e GitHub CLI", "installati, nel PATH, configurazione pronta per i nuovi utenti", format!("manca: {}", none(&dev_miss)), dev_miss.is_empty(), false);
    let (store, ug_miss) = (get_i("store"), get_s("ugMiss"));
    add_check(&mut checks, "App", "UniGetUI al posto del Microsoft Store", "Store assente, UniGetUI con winget (pinget)", format!("store={store} manca: {}", none(&ug_miss)), store == 0 && ug_miss.is_empty(), false);
    let eng_miss = get_s("engMiss");
    add_check(&mut checks, "App", "Motori di Filee per tutti gli utenti", "pandoc, ghostscript, ffmpeg", format!("manca: {}", none(&eng_miss)), eng_miss.is_empty(), false);
    let (vk, vk_err) = (get_s("gpuVk"), get_s("gpuErr"));
    add_check(&mut checks, "GPU & Input", "Vulkan", "almeno un dispositivo (anche software)", if vk.is_empty() { format!("nessuno: {}", if vk_err.is_empty() { "CachyWin-GpuVulkan.ps1 mai eseguito" } else { &vk_err }) } else { format!("{vk}{} (scheda: {})", if get_b("gpuSoft") { ", ripiego software" } else { "" }, get_s("gpuCard")) }, !vk.is_empty(), true);
    let (drv_at, drv_net) = (get_s("drvAt"), get_s("drvNet"));
    add_check(&mut checks, "GPU & Input", "Driver dei dispositivi", "rapporto presente, nessuna scheda di rete senza driver", if drv_at.is_empty() { "CachyWin-Drivers.ps1 mai eseguito".into() } else { format!("rete senza driver: {}; dispositivi con problemi: {}; pacchetti in errore: {}", none(&drv_net), get_i("drvProb"), get_i("drvFail")) }, !drv_at.is_empty() && drv_net.is_empty() && get_i("drvFail") == 0, true);
    add_check(&mut checks, "GPU & Input", "Programmi grafici sulla scheda piu' potente", "preferenza impostata per l'utente", format!("{} programmi", get_i("gpuPref")), get_i("gpuPref") > 0, true);
    add_check(&mut checks, "Kernel & Memoria", "Task che spegne WSL a riposo", "CachyWin-WslIdle attivo", format!("{}", get_b("wslTask")), get_b("wslTask"), false);
    add_check(&mut checks, "Kernel & Memoria", "WSL rende la memoria a Windows", "autoMemoryReclaim in .wslconfig", format!("{}", get_b("wslCfg")), get_b("wslCfg"), true);
    let ours = val.get("oursMB").and_then(|v| v.as_f64()).unwrap_or(0.0);
    add_check(&mut checks, "Kernel & Memoria", "Memoria della scrivania CachyWin", "< 80 MB (Smooth, shell, GlazeWM, Optimizer)", format!("{ours:.1} MB in {} processi", get_i("oursN")), ours < 80.0, true);
    let count = |d: &str, ext: &str| std::fs::read_dir(format!(r"C:\Program Files\CachyWin\{d}")).map_or(0, |r| r.flatten().filter(|f| f.path().extension().is_some_and(|e| e == ext)).count());
    let (th, wl, dot) = (count("themes", "json"), count("wallpapers", "jpg"), Path::new(r"C:\Program Files\CachyWin\CachyWin-Dotfiles.ps1").exists() && Path::new(r"C:\Program Files\CachyWin\appconfig\files.json").exists());
    add_check(&mut checks, "Barra e scrivania", "Temi, sfondi e dotfiles", "10 temi, 14 sfondi, script dei dotfiles", format!("temi={th} sfondi={wl} dotfiles={dot}"), th >= 10 && wl >= 14 && dot, false);

    // v39: legacy WMP removed, no Notepad of any kind, Helium memory saver at max, GlazeWM tiling by default
    let wmp = get_s("wmp");
    add_check(&mut checks, "Pulizia Residui", "Windows Media Player legacy rimosso", "MediaPlayback Disabled", wmp.clone(), wmp.starts_with("Disabled"), true);
    let gone = get_s("gone");
    add_check(&mut checks, "Pulizia Residui", "App sostituite assenti", "niente Lite XL, Everything, 7-Zip, MPC-HC, Kopia, Strumento di cattura", if gone.is_empty() { "nessuna".into() } else { gone.clone() }, gone.is_empty(), false);
    let hel_sav = val.get("heliumSavings").and_then(|v| v.as_i64()).unwrap_or(0);
    let hel_he = val.get("heliumHighEff").and_then(|v| v.as_i64()).unwrap_or(0);
    let hel_bg = get_b("heliumBgOff");
    add_check(&mut checks, "Kernel & Memoria", "Helium Memory Saver massimo (policy)", "HighEfficiency=1 Savings=2 Background=0", format!("HighEfficiency={} Savings={} BackgroundOff={}", hel_he, hel_sav, hel_bg), hel_he == 1 && hel_sav == 2 && hel_bg, false);
    // v48: link e collegamenti passano da cachywin-helium.exe. Il browser predefinito e' una scelta dell'utente: si mostra, non fa fallire
    let (hel_l, hel_s) = (get_b("heliumLauncher"), get_b("heliumSleeper"));
    add_check(&mut checks, "Kernel & Memoria", "Helium avviato con i flag per la memoria", "ProgID CachyWin.Helium + estensione", format!("launcher={hel_l} estensione={hel_s} https={}", get_s("heliumWeb")), hel_l && hel_s, false);
    // v49: Helium ufficiale si aggiorna da solo e rimette il suo collegamento Start; WARN finche' -Setup non e' passato (PC aggiornati da v48)
    let hel_r = get_b("heliumRepair");
    add_check(&mut checks, "Kernel & Memoria", "Helium: flag ripristinati dopo un aggiornamento", "Run CachyWinHelium = cachywin-helium.exe --cachywin-repair", format!("repair={hel_r}"), hel_r, true);
    // v49: INF di Print to PDF fuori catalogo nell'immagine Microsoft 26100.1742. Se l'utente ha tolto la stampante non e' un errore
    let pdf = get_s("pdfPrinter");
    add_check(&mut checks, "Servizi Funzionali (On-Demand)", "Microsoft Print to PDF", "stampante presente (CachyWin-PrintToPdf.ps1)", pdf.clone(), !pdf.is_empty() && pdf != "pending", true);
    let gw_inst = get_b("glazeInstalled");
    let gw_auto = get_b("glazeAutostart");
    add_check(&mut checks, "Suite Rust & Dev Pack", "GlazeWM tiling WM (autostart)", "installato + Run HKLM", format!("installato={} autostart={} attivo={} appconfig={}", gw_inst, gw_auto, get_b("glazeRunning"), get_b("appCfgState")), gw_inst && gw_auto, true);

    // v42: Smooth e' la barra, cachywin-shell la scrivania; se Smooth non parte cachywin-shell apre Explorer
    let wr_missing = get_s("wrMissing");
    let wr_off = get_b("wrUpdateOff");
    add_check(&mut checks, "Barra e scrivania", "Strumenti WinRust", "componenti presenti, auto-update off", format!("mancanti={} autoUpdateOff={}", if wr_missing.is_empty() { "nessuno" } else { &wr_missing }, wr_off), wr_missing.is_empty() && wr_off, false);
    let sm_ok = get_b("smInstalled") && get_b("smCfg");
    add_check(&mut checks, "Barra e scrivania", "Smooth installato e configurato", "smooth.exe, config.toml, controllo aggiornamenti interno spento", format!("installato={} config={} controlloSpento={}", get_b("smInstalled"), get_b("smCfg"), get_b("smUpd")), sm_ok && get_b("smUpd"), !get_b("smInstalled") || sm_ok);
    let (lzx_done, lzx_all) = (val.get("lzxDone").and_then(|v| v.as_i64()).unwrap_or(0), val.get("lzxFolders").and_then(|v| v.as_i64()).unwrap_or(0));
    add_check(&mut checks, "Storage & Rete", "Compressione LZX cartelle app", "tutte le cartelle", format!("{} {}/{}", get_s("lzxMode"), lzx_done, lzx_all), get_s("lzxMode") == "compress" && lzx_all > 0 && lzx_done >= lzx_all, true);
    let wr_shell = get_s("wrShell").to_ascii_lowercase();
    let mode = if wr_shell.contains("cachywin-shell.exe") { "hybrid" } else { "explorer" };
    let (sm, bar, exp) = (get_b("smRunning"), get_b("wrBar") || get_i("barTasks") > 0, get_b("explorer"));
    // la barra WinRust puo' esserci ancora sui PC aggiornati da una v43. Gli altri account usano Explorer
    let mode_ok = match mode {
        "hybrid" => sm && !bar,
        _ => exp,
    };
    add_check(&mut checks, "Barra e scrivania", "Shell di sessione", "hybrid: Smooth attivo, nessuna barra WinRust, Explorer non residente", format!("modo={mode} smooth={sm} barraWinRust={bar} explorer={exp}"), mode_ok && !(mode == "hybrid" && exp), true);
    let fallback = Path::new(r"C:\Windows\explorer.exe").exists();
    add_check(&mut checks, "Barra e scrivania", "Explorer pronto se Smooth non parte", "explorer.exe", format!("{fallback}"), fallback, false);
    let theme = get_s("theme");
    add_check(&mut checks, "Barra e scrivania", "Tema di Orbit applicato", "stesso accento in Smooth e GlazeWM", format!("tema={} coerente={}", if theme.is_empty() { "nessuno" } else { &theme }, get_b("themeOk")), !theme.is_empty() && get_b("themeOk"), true);
    add_check(&mut checks, "Barra e scrivania", "Prompt Starship", "starship.exe e configurazione nel profilo Default", format!("{}", get_b("starship")), get_b("starship"), false);
    add_check(&mut checks, "Barra e scrivania", "Orbit e nome precedente identici", "orbit.exe = cachywin-control.exe", format!("{}", get_b("orbitAlias")), get_b("orbitAlias"), false);
    let dev = get_s("devTarget");
    add_check(&mut checks, "Barra e scrivania", "Cartella Dev sul desktop", "collegamento presente", if dev.is_empty() { "assente".into() } else { dev.clone() }, !dev.is_empty(), true);
    // v46: pin della barra Smooth e scrivania pulita (solo Dev e Backup)
    add_check(&mut checks, "Barra e scrivania", "Pin della barra Smooth", "[bar] pins in config.toml (RustyFiles, WezTerm, Zed, Helium, Heronite, Orbit, Impostazioni)", format!("pins={}", get_b("smPins")), get_b("smPins"), true);
    let desk_extra = get_s("deskExtra");
    add_check(&mut checks, "Barra e scrivania", "Scrivania pulita", "sul desktop solo Dev e Backup, nessuna scorciatoia app", if desk_extra.is_empty() { "pulita".into() } else { format!("di troppo: {desk_extra}") }, desk_extra.is_empty(), true);

    // v46: SystemSlim (docs/SYSTEM_SLIM.md) - Reserved Storage off, UI native ridondanti nascoste, rapporto scritto
    let slim_res = get_s("slimReserved");
    let slim_res_ok = slim_res.starts_with("rc=0") || slim_res.contains("Disabled") || slim_res.contains("Disabilitat");
    add_check(&mut checks, "Sistema sottile", "Reserved Storage disattivata", "DISM ReservedStorage Disabled (~7 GB su C:)", if slim_res.is_empty() { "mai eseguito".into() } else { slim_res.clone() }, slim_res_ok, true);
    let slim_ui_orig = get_s("slimUiOrig");
    add_check(&mut checks, "Sistema sottile", "UI native ridondanti nascoste", "resmon/perfmon/taskschd.msc/wf.msc/firewall.cpl/cleanmgr rinominati .disabled", format!("originali presenti: {} | nascosti: {}", if slim_ui_orig.is_empty() { "nessuno" } else { &slim_ui_orig }, get_i("slimUiDisabled")), slim_ui_orig.is_empty() && get_i("slimUiDisabled") >= 6, true);
    add_check(&mut checks, "Sistema sottile", "Rapporto SystemSlim scritto", "system-slim-last.json valido", if get_s("slimAt").is_empty() { "assente".into() } else { get_s("slimAt") }, !get_s("slimAt").is_empty(), false);

    // v37: OS residues removed by the finalizer (SecHealthUI provisioned, PowerShell 2.0, Work Folders)
    let psv2 = get_s("psv2");
    let wfold = get_s("workFolders");
    let shui = get_s("secHealthUi");
    let no_admin = psv2 == "NoAdmin" || wfold == "NoAdmin" || shui == "NoAdmin";
    let feat_off = |s: &str| s != "Enabled" && !s.is_empty();
    let res_ok = no_admin || (feat_off(&psv2) && feat_off(&wfold) && shui == "Absent");
    let res_txt = if no_admin { "Richiede Admin".to_string() } else { format!("PSv2={} WorkFolders={} SecHealthUI={}", psv2, wfold, shui) };
    add_check(&mut checks, "Storage & Rete", "Residui OS rimossi (PSv2/WorkFolders/SecHealthUI)", "Disabled/Absent", res_txt, res_ok, true);

    let bbr2 = get_b("bbr2");
    let lb = get_b("loopback");
    add_check(&mut checks, "Storage & Rete", "TCP CUBIC & Segment Coalescing", "CUBIC (BBR2 blocca localhost su 24H2), RSC=disabled", format!("Congestione={} RSC-off={}", if bbr2 { "BBR2" } else { "CUBIC" }, lb), !bbr2 && lb, true);

    let afd_s = reg_dword(HKEY_LOCAL_MACHINE, r"SYSTEM\CurrentControlSet\Services\AFD\Parameters", "FastSendDatagramThreshold").unwrap_or(0);
    add_check(&mut checks, "Storage & Rete", "AFD UDP FastSendDatagramThreshold", "65536", format!("{}", afd_s), afd_s == 65536, false);

    let llmnr = reg_dword(HKEY_LOCAL_MACHINE, r"SOFTWARE\Policies\Microsoft\Windows NT\DNSClient", "EnableMulticast").unwrap_or(1);
    let bg_apps = reg_dword(HKEY_LOCAL_MACHINE, r"SOFTWARE\Policies\Microsoft\Windows\AppPrivacy", "LetAppsRunInBackground").unwrap_or(0);
    add_check(&mut checks, "Policy & LGPO", "LLMNR Off & Background UWP Bloccato", "Multicast=0, BgApps=2", format!("Multicast={} BgApps={}", llmnr, bg_apps), llmnr == 0 && bg_apps == 2, false);

    let doh = get_i("dohPolicy");
    add_check(&mut checks, "Policy & LGPO", "DoH consentito (non obbligatorio)", "DoHPolicy=1", format!("DoHPolicy={}", doh), doh == 1, true);

    let tdr = reg_dword(HKEY_LOCAL_MACHINE, r"SYSTEM\CurrentControlSet\Control\GraphicsDrivers", "TdrDelay").unwrap_or(0);
    let trans = reg_dword(HKEY_CURRENT_USER, r"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "EnableTransparency").unwrap_or(1);
    // la trasparenza e' una scelta del tema (o dell'utente, da Orbit)
    let want = get_b("themeTransparent") as u32;
    add_check(&mut checks, "GPU & Input", "TDR=10s & trasparenza del tema", &format!("Tdr=10, trasparenza={want}"), format!("Tdr={} trasparenza={}", tdr, trans), tdr == 10 && trans == want, tdr == 10);

    let m_spd = reg_str(HKEY_CURRENT_USER, r"Control Panel\Mouse", "MouseSpeed").unwrap_or_default();
    let taskmgr_dbg = reg_str(HKEY_LOCAL_MACHINE, r"SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\taskmgr.exe", "Debugger").unwrap_or_default();
    add_check(&mut checks, "GPU & Input", "Mouse 1:1 & gestore attivita' Argus", "MouseSpeed=0, Debugger=argus.exe", format!("Mouse={} Tmgr={}", m_spd, taskmgr_dbg), m_spd == "0" && taskmgr_dbg.to_ascii_lowercase().contains("argus.exe"), true);

    let print_screen = get_i("printScreen");
    add_check(&mut checks, "GPU & Input", "Stamp libero per la cattura di Smooth", "PrintScreenKeyForSnippingEnabled=0", format!("PrintScreenKeyForSnippingEnabled={}", print_screen), print_screen == 0, false);

    // Rust Suite & Dev Pack
    let local_app = std::env::var("LOCALAPPDATA").unwrap_or_else(|_| r"C:\Users\DevUser\AppData\Local".into());
    let zed_user = format!(r"{}\Programs\Zed\Zed.exe", local_app);
    let zed_ok = Path::new(&zed_user).exists() || Path::new(r"C:\Program Files\Zed\Zed.exe").exists();
    let tool_paths = [
        ("Argus", r"C:\Program Files\Argus\argus.exe"),
        ("RustyFiles", r"C:\Program Files\RustyFiles\rustyfiles.exe"),
        ("DigUp", r"C:\Program Files\DigUp\DigUp.exe"),
        ("WezTerm", r"C:\Program Files\WezTerm\wezterm-gui.exe"),
        ("Oculante", r"C:\Program Files\Oculante\oculante.exe"),
        ("rg", r"C:\Program Files\CachyWin\bin\rg.exe"),
        ("fd", r"C:\Program Files\CachyWin\bin\fd.exe"),
        ("bat", r"C:\Program Files\CachyWin\bin\bat.exe"),
        ("uv", r"C:\Program Files\CachyWin\bin\uv.exe"),
        ("sccache", r"C:\Program Files\CachyWin\bin\sccache.exe"),
        ("eza", r"C:\Program Files\CachyWin\bin\eza.exe"),
        ("biome", r"C:\Program Files\CachyWin\bin\biome.exe"),
        ("npiperelay", r"C:\Program Files\CachyWin\bin\npiperelay.exe"),
    ];
    let mut missing_tools = Vec::new();
    if !zed_ok {
        missing_tools.push("Zed");
    }
    for (n, p) in tool_paths {
        if !Path::new(p).exists() {
            missing_tools.push(n);
        }
    }
    add_check(&mut checks, "Suite Rust & Dev Pack", "App GUI & CLI Rust Offline", "14/14 presenti", if missing_tools.is_empty() { "14/14 OK".into() } else { format!("Mancanti: {}", missing_tools.join(", ")) }, missing_tools.is_empty(), false);

    let cargo_cfg = get_b("cargoCfg");
    add_check(&mut checks, "Suite Rust & Dev Pack", "Cargo config con sccache", "~/.cargo/config.toml (sccache)", if cargo_cfg { "Presente (sccache)".to_string() } else { "Assente".to_string() }, cargo_cfg, false);
    let def_profile = get_b("defProfile");
    add_check(&mut checks, "Suite Rust & Dev Pack", "Profilo Default ereditato", ".wslconfig/.wezterm.lua/.gitconfig/.cargo", if def_profile { "Presente".to_string() } else { "Parziale/Assente".to_string() }, def_profile, false);

    // Residuals check
    let mut residuals_found = Vec::new();
    let user_prof = std::env::var("USERPROFILE").unwrap_or_else(|_| r"C:\Users\DevUser".into());
    let dup_digup = format!(r"{}\Desktop\DigUp.lnk", user_prof);
    for rp in [
        r"C:\Dev",
        r"C:\ReviOS",
        r"C:\Installers",
        r"C:\Drivers_Extra",
        r"C:\Licenses",
        r"C:\prep.log",
        r"C:\Windows\Temp\pkg",
        r"C:\Program Files\ImDisk",
        r"C:\Program Files\CachyWin\VramRamDisk-Manager.ps1",
        r"C:\Users\Public\Desktop\Argus.lnk",
        r"C:\ProgramData\CachyWin\WSL\rootfs.tar.gz",
        dup_digup.as_str(),
    ] {
        if Path::new(rp).exists() {
            residuals_found.push(rp.to_string());
        }
    }
    let ghost = get_s("ghostVols");
    if !ghost.is_empty() {
        residuals_found.push(format!("GhostDriveLetters: {}", ghost));
    }
    add_check(&mut checks, "Pulizia Residui", "Zero Residui & Zero Duplicati Desktop", "0 residui", if residuals_found.is_empty() { "Pulito (0 residui)".into() } else { residuals_found.join(", ") }, residuals_found.is_empty(), false);

    // v36: long-term maintenance, self-healing & update-drift policies
    let maintenance = read_maintenance_info();
    add_check(&mut checks, "Manutenzione & Self-Healing", "Task settimanale CachyWin-Maintenance", "Registrato", maintenance.weekly_task.clone(), maintenance.weekly_present, false);
    add_check(&mut checks, "Manutenzione & Self-Healing", "Task Self-Healing WU (Event 19/43)", "Registrato", maintenance.selfheal_task.clone(), maintenance.selfheal_present, false);
    let maint_ok = maintenance.status == "ok" && maintenance.drift_additions == 0;
    let maint_txt = if maintenance.status == "never" {
        "Mai eseguito (atteso alla prima domenica 03:30)".to_string()
    } else {
        format!("status={} reclaimed={:.1}MB drift={} ({})", maintenance.status, maintenance.reclaimed_mb, maintenance.drift_summary, maintenance.last_run)
    };
    add_check(&mut checks, "Manutenzione & Self-Healing", "Ultimo audit drift vs golden", "status=ok e 0 aggiunte", maint_txt, maint_ok, true);
    let (wu_drv, wu_search) = (get_i("wuDrv"), get_i("wuSearch"));
    let wu_trv = get_i("wuTrv");
    let wu_prod = get_s("wuProd");
    let wu_info = get_s("wuInfo");
    let wu_noauto = get_i("wuNoAuto");
    let edge_inst = get_i("edgeInst");
    let edge_upd = get_i("edgeUpd");
    let dis_sr = get_i("disSR");
    let pol_ok = wu_drv == 0 && wu_search == 1 && wu_trv == 1 && wu_prod == "Windows 11" && wu_info == "24H2" && wu_noauto == 0 && edge_inst == 0 && edge_upd == 0 && dis_sr == 1;
    add_check(&mut checks, "Manutenzione & Self-Healing", "Policy WU lock / EdgeUpdate / SystemRestore", "driver da Windows Update, 24H2, SR=off", format!("ExcludeDrivers={} SearchOrder={} TRV={} {}/{} NoAuto={} Edge={}/{} DisableSR={}", wu_drv, wu_search, wu_trv, wu_prod, wu_info, wu_noauto, edge_inst, edge_upd, dis_sr), pol_ok, false);

    // v41: updater (indice componenti, task, ultimo esito) e backup a due livelli
    let env = crate::update::Env::system();
    let updates = crate::update::summary(&env);
    let running = env!("CARGO_PKG_VERSION");
    add_check(&mut checks, "Aggiornamenti & Backup", "Updater: componenti installati e integri", "indice presente, file originali", format!("componenti={} modificati={} control={} (in uso {})", updates.indexed, if updates.altered.is_empty() { "nessuno".to_string() } else { updates.altered.join(",") }, updates.control_version, running), updates.indexed > 0 && updates.altered.is_empty(), updates.indexed > 0);
    let (upd_task, upd_next) = task_query(crate::update::TASK);
    add_check(&mut checks, "Aggiornamenti & Backup", "Task CachyWin-UpdateCheck", "Registrato", if upd_task { format!("Registrato (prossimo {upd_next})") } else { "Assente".into() }, upd_task, false);
    add_check(&mut checks, "Aggiornamenti & Backup", "Ultimo controllo/applicazione aggiornamenti", "nessuna applicazione fallita o interrotta", format!("controllo={} disponibili={} applicazione={}", updates.last_check, updates.pending, updates.last_apply), updates.healthy, true);
    // Il backup e' a richiesta: non averlo non e' un difetto dell'ISO, averlo fermo o fallito si'
    let backup = crate::backup::read_info();
    add_check(&mut checks, "Aggiornamenti & Backup", "Backup (immagine / file)", "se configurato: ultimo esito ok e recente", format!("immagine: {} | file: {}", backup.image.summary(), backup.files.summary()), !backup.needs_attention(), true);
    // L'interfaccia web deve essere spenta o sorvegliata (si spegne da sola): un Backrest lasciato acceso occupa RAM e una porta
    let (web, web_ok) = match crate::backrest::running() {
        None => ("spento", true),
        Some(true) => ("acceso a richiesta, spegnimento automatico", true),
        Some(false) => ("acceso senza controllo", false),
    };
    add_check(&mut checks, "Aggiornamenti & Backup", "Backrest acceso solo a richiesta", "spento quando non serve", web.into(), web_ok, true);

    let power_scheme = run_silent("powercfg.exe", &["/getactivescheme"]);
    let scheme_short = if power_scheme.contains("Ultimate") {
        "Ultimate Performance".to_string()
    } else if power_scheme.contains("Balanced") || power_scheme.contains("Bilanciato") {
        "Bilanciato".to_string()
    } else {
        power_scheme
    };

    // Marca i check che dipendono dalla hive/profilo dell'utente corrente.
    for c in checks.iter_mut() {
        if USER_SCOPED_CHECKS.contains(&c.name.as_str()) {
            c.user_scoped = true;
        }
    }

    let mut pass_count = 0;
    let mut warn_count = 0;
    let mut fail_count = 0;
    for c in &checks {
        match c.status {
            CheckStatus::Pass => pass_count += 1,
            CheckStatus::Warn => warn_count += 1,
            CheckStatus::Fail => fail_count += 1,
        }
    }

    let lock_mem = get_s("lockMem");
    let uefi_summary = vec![
        ("Sistema / Firmware".into(), get_s("sysModel")),
        ("Processore".into(), get_s("cpuName")),
        ("Virtualizzazione Firmware ESPOSTA".into(), get_s("virtFw")),
        ("Large Pages (SeLockMemoryPrivilege)".into(), if lock_mem.is_empty() { "Non attivo / Richiede Admin".into() } else { "Abilitato (2 MB)".into() }),
        ("Stato DirectStorage / BypassIO (C:\\)".into(), get_s("bypassIo")),
        ("Profilo Disco Primario".into(), get_s("mediaType")),
    ];

    AuditReport {
        pass_count,
        warn_count,
        fail_count,
        metrics: SystemMetrics {
            ram_used_mb,
            ram_total_mb,
            total_ram_gb,
            is_ac_power,
            cpu_procs: get_i("procs").max(0) as usize,
            svchost_procs: get_i("svchost").max(0) as usize,
            running_services: get_i("rsvcs").max(0) as usize,
            c_used_gb: format!("{:.2}", val.get("cUsed").and_then(|v| v.as_f64()).unwrap_or(0.0)),
            c_net_gb: format!("{:.2}", val.get("cNet").and_then(|v| v.as_f64()).unwrap_or(0.0)),
            c_sysfiles_gb: format!("{:.2}", val.get("cSys").and_then(|v| v.as_f64()).unwrap_or(0.0)),
            c_free_gb: format!("{:.2}", val.get("cFree").and_then(|v| v.as_f64()).unwrap_or(0.0)),
            uptime_min: get_i("uptimeMin"),
            vbs_status: format!("{}", vbs),
            compact_os: if compact { "XPRESS4K ON".into() } else { "OFF".into() },
            power_scheme: scheme_short,
            active_autologgers: active_al,
            is_admin: admin_now,
        },
        maintenance,
        updates,
        backup,
        checks,
        residuals_found,
        uefi_summary,
    }
}
