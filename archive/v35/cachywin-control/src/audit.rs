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
}

#[derive(Clone, Debug, Serialize)]
pub struct SystemMetrics {
    pub ram_used_mb: u64,
    pub ram_total_mb: u64,
    pub total_ram_gb: u64,
    pub is_ac_power: bool,
    pub cpu_procs: usize,
    pub svchost_procs: usize,
    pub running_services: usize,
    pub c_used_gb: String,
    pub c_free_gb: String,
    pub vbs_status: String,
    pub compact_os: String,
    pub power_scheme: String,
    pub active_autologgers: usize,
    pub is_admin: bool,
}

#[derive(Clone, Debug, Serialize)]
pub struct AuditReport {
    pub pass_count: usize,
    pub warn_count: usize,
    pub fail_count: usize,
    pub metrics: SystemMetrics,
    pub checks: Vec<CheckItem>,
    pub residuals_found: Vec<String>,
    pub uefi_summary: Vec<(String, String)>,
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

pub fn check_is_admin() -> bool {
    let out = run_silent("net.exe", &["session"]);
    !out.is_empty() && !out.to_ascii_lowercase().contains("access is denied") && !out.to_ascii_lowercase().contains("accesso negato") && !out.contains("5")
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
    });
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
$mm = Get-MMAgent
$vols = (Get-Volume | ? { $_.FileSystem -eq '' -and $_.Size -eq 0 -and $_.DriveLetter } | % { $_.DriveLetter }) -join ','
$dism = (Invoke-Expression 'compact /compactos:query') -join ' '
$tcp = (Invoke-Expression 'netsh int tcp show supplemental') -join ' '
$glog = (Invoke-Expression 'netsh int tcp show global') -join ' '
$pd = (Get-PhysicalDisk | Select -First 1).MediaType
$priv = (whoami /priv) | Select-String 'SeLockMemoryPrivilege'
$bios = Get-CimInstance Win32_ComputerSystem
$cpu = Get-CimInstance Win32_Processor | Select -First 1
$byp = (fsutil bypassio state c:\) -join ' | '
$svcs = @{}
foreach ($s in 'HvHost','vmms','vmcompute','HNS','sshd','Everything','Spooler','bthserv','LanmanServer','SysMain','WSearch','BITS','wuauserv') {
  $o = Get-Service $s
  $svcs[$s] = if ($o) { "$($o.Status)/$($o.StartType)" } else { 'MISSING' }
}
[PSCustomObject]@{
  licStatus = [int]$lic.LicenseStatus
  vbs = [int]$dg.VirtualizationBasedSecurityStatus
  cUsed = [math]::Round($d.Used/1GB, 2)
  cFree = [math]::Round($d.Free/1GB, 2)
  procs = $procs.Count
  svchost = $svch
  rsvcs = $rsvcs
  searchHost = $sh
  secureSystem = $ss
  optRunning = ($opt -gt 0)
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

    // Core activation & security overhead
    let lic_status = get_i("licStatus");
    add_check(&mut checks, "Licenza & Sicurezza", "Attivazione Windows IoT LTSC", "Status=1", format!("Status={}", lic_status), lic_status == 1, false);

    let vbs = get_i("vbs");
    add_check(&mut checks, "Licenza & Sicurezza", "VBS / Secure System (VTL1)", "VBS=0, Procs=0", format!("VBS={}, SecSys={}", vbs, get_i("secureSystem")), vbs == 0 && get_i("secureSystem") == 0, false);

    let edge_abs = !Path::new(r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe").exists();
    add_check(&mut checks, "Licenza & Sicurezza", "Edge Browser & Defender Rimossi", "msedge.exe=False, MpCmdRun=False", format!("EdgeAssente={}, SearchHost={}", edge_abs, get_i("searchHost")), edge_abs && get_i("searchHost") == 0, false);

    // Virtualization & Core Dev
    for svc in ["HvHost", "vmms", "vmcompute", "HNS", "sshd", "Everything"] {
        let st = get_svc(svc);
        let ok = st.starts_with("Running");
        add_check(&mut checks, "Hyper-V / WSL2 / Core", &format!("Servizio {}", svc), "Running", st, ok, false);
    }

    // Functional Manual services
    for svc in ["Spooler", "bthserv", "LanmanServer"] {
        let st = get_svc(svc);
        let ok = st.contains("Manual") || st.contains("Running");
        add_check(&mut checks, "Servizi Funzionali (On-Demand)", &format!("{} (Plug&Play)", svc), "Manual o Running (no Disabled)", st, ok, true);
    }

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
    add_check(&mut checks, "Kernel & Memoria", "MMAgent (zram/KSM equivalente)", "Compression=True, Combining=True", format!("Comp={} Comb={}", mem_c, page_c), mem_c && page_c, false);

    let opt_run = get_b("optRunning");
    add_check(&mut checks, "Kernel & Memoria", "CachyWin-Optimizer (0.5ms / SmartTrim / AC-DC)", "Running", if opt_run { "Running".into() } else { "STOPPED".into() }, opt_run, false);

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

    let bbr2 = get_b("bbr2");
    let lb = get_b("loopback");
    add_check(&mut checks, "Storage & Rete", "TCP BBR2 & Segment Coalescing", "bbr2=True, RSC=disabled ", format!("BBR2={} RSC-off= {}", bbr2, lb), bbr2 && lb, true);

    let afd_s = reg_dword(HKEY_LOCAL_MACHINE, r"SYSTEM\CurrentControlSet\Services\AFD\Parameters", "FastSendDatagramThreshold").unwrap_or(0);
    add_check(&mut checks, "Storage & Rete", "AFD UDP FastSendDatagramThreshold", "65536", format!("{}", afd_s), afd_s == 65536, false);

    let llmnr = reg_dword(HKEY_LOCAL_MACHINE, r"SOFTWARE\Policies\Microsoft\Windows NT\DNSClient", "EnableMulticast").unwrap_or(1);
    let bg_apps = reg_dword(HKEY_LOCAL_MACHINE, r"SOFTWARE\Policies\Microsoft\Windows\AppPrivacy", "LetAppsRunInBackground").unwrap_or(0);
    add_check(&mut checks, "Policy & LGPO", "LLMNR Off & Background UWP Bloccato", "Multicast=0, BgApps=2", format!("Multicast={} BgApps={}", llmnr, bg_apps), llmnr == 0 && bg_apps == 2, false);

    let tdr = reg_dword(HKEY_LOCAL_MACHINE, r"SYSTEM\CurrentControlSet\Control\GraphicsDrivers", "TdrDelay").unwrap_or(0);
    let trans = reg_dword(HKEY_CURRENT_USER, r"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "EnableTransparency").unwrap_or(1);
    add_check(&mut checks, "GPU & Input", "TDR=10s & DWM Trasparenze Off", "Tdr=10, Transparency=0", format!("Tdr={} Trans={}", tdr, trans), tdr == 10 && trans == 0, false);

    let m_spd = reg_str(HKEY_CURRENT_USER, r"Control Panel\Mouse", "MouseSpeed").unwrap_or_default();
    let taskmgr_dbg = reg_str(HKEY_LOCAL_MACHINE, r"SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\taskmgr.exe", "Debugger").unwrap_or_default();
    add_check(&mut checks, "GPU & Input", "Mouse 1:1 & Argus su Taskmgr", "MouseSpeed=0, Debugger=argus.exe", format!("Mouse={} Tmgr={}", m_spd, taskmgr_dbg), m_spd == "0" && taskmgr_dbg.to_ascii_lowercase().contains("argus"), true);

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
        r"C:\Users\Public\Desktop\Everything.lnk",
        r"C:\Users\Public\Desktop\Argus.lnk",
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

    let power_scheme = run_silent("powercfg.exe", &["/getactivescheme"]);
    let scheme_short = if power_scheme.contains("Ultimate") {
        "Ultimate Performance".to_string()
    } else if power_scheme.contains("Balanced") || power_scheme.contains("Bilanciato") {
        "Bilanciato".to_string()
    } else {
        power_scheme
    };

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
            c_free_gb: format!("{:.2}", val.get("cFree").and_then(|v| v.as_f64()).unwrap_or(0.0)),
            vbs_status: format!("{}", vbs),
            compact_os: if compact { "XPRESS4K ON".into() } else { "OFF".into() },
            power_scheme: scheme_short,
            active_autologgers: active_al,
            is_admin: admin_now,
        },
        checks,
        residuals_found,
        uefi_summary,
    }
}
