//! CachyWin-Optimizer (v38, Rust port of CachyWin-Optimizer.cs v34/v35).
//!
//! Same contract as the C# daemon: started at boot by the SYSTEM task `CachyWin-Optimizer`, reads
//! `config.json` next to the exe (reloaded when it changes), writes `optimizer.log`, single instance
//! via `Global\CachyWinOptimizerSingleton`.
//! - AC: Ultimate plan + 0.5 ms timer request; battery: Balanced + timer released (powerMode auto).
//! - Under memory pressure: EcoQoS on background shell hosts, EmptyWorkingSet on big non-protected
//!   processes (never the foreground one), standby-list purge when free RAM is below the threshold.
//! The CLR is gone: ~1 MB private instead of ~15 MB.
#![windows_subsystem = "windows"]

use std::ffi::c_void;
use std::fs;
use std::io::Write;
use std::os::windows::process::CommandExt;
use std::path::PathBuf;
use std::process::Command;
use std::time::{Duration, Instant, SystemTime};

use windows_sys::Win32::Foundation::*;
use windows_sys::Win32::Security::*;
use windows_sys::Win32::System::Diagnostics::ToolHelp::*;
use windows_sys::Win32::System::Power::*;
use windows_sys::Win32::System::ProcessStatus::*;
use windows_sys::Win32::System::SystemInformation::*;
use windows_sys::Win32::System::Threading::*;
use windows_sys::Win32::UI::WindowsAndMessaging::*;

#[link(name = "ntdll")]
extern "system" {
    fn NtSetTimerResolution(desired: u32, set: u8, current: *mut u32) -> i32;
    fn NtSetSystemInformation(class: i32, info: *mut c_void, len: u32) -> i32;
}

const SYSTEM_MEMORY_LIST_INFORMATION: i32 = 80;
const MEMORY_PURGE_STANDBY_LIST: i32 = 4;
const CREATE_NO_WINDOW: u32 = 0x0800_0000;

const TRIM_PROTECTED: &[&str] = &[
    "idle", "system", "registry", "smss", "csrss", "wininit", "services", "lsass", "lsm", "svchost",
    "fontdrvhost", "dwm", "explorer", "sihost", "cachywin-optimizer", "cachywin-control", "everything",
    "sshd", "ssh-agent", "qemu-ga", "vmmem", "vmmemwsl", "wsl", "wslhost", "wslservice", "vmwp",
    "vmcompute", "vmms", "argus", "zed", "wezterm-gui", "rustyfiles", "digup", "chrome", "audiodg",
];

const ECO_TARGET: &[&str] = &[
    "runtimebroker", "startmenuexperiencehost", "shellexperiencehost", "textinputhost",
    "backgroundtaskhost", "widgetservice", "searchhost", "ctfmon", "applicationframehost",
    "smartscreen", "microsoftedgeupdate", "onedrive",
];

struct Cfg {
    timer100ns: u32,
    check_sec: u64,
    free_threshold_mb: u64,
    power_mode: String,
    smart_trim: bool,
    eco_qos: bool,
    ultimate_guid: String,
    balanced_guid: String,
}

fn find_value<'a>(json: &'a str, key: &str) -> Option<&'a str> {
    let lower = json.to_ascii_lowercase();
    let pat = format!("\"{}\"", key.to_ascii_lowercase());
    let idx = lower.find(&pat)?;
    let rest = &json[idx + pat.len()..];
    let colon = rest.find(':')?;
    Some(rest[colon + 1..].trim_start())
}

fn cfg_int(json: &str, key: &str) -> Option<u64> {
    let v = find_value(json, key)?.trim_start_matches('"');
    let digits: String = v.chars().take_while(|c| c.is_ascii_digit()).collect();
    digits.parse().ok()
}

fn cfg_bool(json: &str, key: &str) -> Option<bool> {
    let v = find_value(json, key)?.to_ascii_lowercase();
    if v.starts_with("true") {
        Some(true)
    } else if v.starts_with("false") {
        Some(false)
    } else {
        None
    }
}

fn cfg_str(json: &str, key: &str) -> Option<String> {
    let v = find_value(json, key)?;
    let v = v.strip_prefix('"')?;
    let end = v.find('"')?;
    let s = v[..end].trim();
    if s.is_empty() { None } else { Some(s.to_string()) }
}

impl Cfg {
    fn apply(&mut self, json: &str) {
        if let Some(t) = cfg_int(json, "timerResolution100ns").or_else(|| cfg_int(json, "timer100ns")) {
            if (5000..=156250).contains(&t) {
                self.timer100ns = t as u32;
            }
        }
        if let Some(s) = cfg_int(json, "standbyCheckSec") {
            if (5..=600).contains(&s) {
                self.check_sec = s;
            }
        }
        if let Some(f) = cfg_int(json, "freeThresholdMB") {
            if (256..=32768).contains(&f) {
                self.free_threshold_mb = f;
            }
        }
        if let Some(m) = cfg_str(json, "powerMode") {
            self.power_mode = m.to_ascii_lowercase();
        }
        if let Some(b) = cfg_bool(json, "smartTrimEnabled") {
            self.smart_trim = b;
        }
        if let Some(b) = cfg_bool(json, "ecoQosEnabled") {
            self.eco_qos = b;
        }
        if let Some(g) = cfg_str(json, "ultimatePlanGuid") {
            self.ultimate_guid = g;
        }
        if let Some(g) = cfg_str(json, "balancedPlanGuid") {
            self.balanced_guid = g;
        }
    }
}

fn wide(s: &str) -> Vec<u16> {
    s.encode_utf16().chain(std::iter::once(0)).collect()
}

fn enable_privilege(name: &str) -> bool {
    unsafe {
        let mut tok: HANDLE = std::ptr::null_mut();
        if OpenProcessToken(GetCurrentProcess(), TOKEN_ADJUST_PRIVILEGES | TOKEN_QUERY, &mut tok) == 0 {
            return false;
        }
        let mut tp: TOKEN_PRIVILEGES = std::mem::zeroed();
        tp.PrivilegeCount = 1;
        tp.Privileges[0].Attributes = SE_PRIVILEGE_ENABLED;
        let n = wide(name);
        let ok = LookupPrivilegeValueW(std::ptr::null(), n.as_ptr(), &mut tp.Privileges[0].Luid) != 0
            && AdjustTokenPrivileges(tok, 0, &tp, 0, std::ptr::null_mut(), std::ptr::null_mut()) != 0
            && GetLastError() == ERROR_SUCCESS;
        CloseHandle(tok);
        ok
    }
}

fn on_battery() -> bool {
    unsafe {
        let mut sps: SYSTEM_POWER_STATUS = std::mem::zeroed();
        GetSystemPowerStatus(&mut sps) != 0 && sps.BatteryFlag != 128 && sps.ACLineStatus == 0
    }
}

fn mem_status() -> Option<MEMORYSTATUSEX> {
    unsafe {
        let mut ms: MEMORYSTATUSEX = std::mem::zeroed();
        ms.dwLength = std::mem::size_of::<MEMORYSTATUSEX>() as u32;
        if GlobalMemoryStatusEx(&mut ms) != 0 { Some(ms) } else { None }
    }
}

fn powercfg(args: &[&str]) {
    if let Ok(mut c) = Command::new("powercfg.exe").args(args).creation_flags(CREATE_NO_WINDOW).spawn() {
        let start = Instant::now();
        while start.elapsed() < Duration::from_secs(4) {
            if let Ok(Some(_)) = c.try_wait() {
                return;
            }
            std::thread::sleep(Duration::from_millis(50));
        }
        let _ = c.kill();
    }
}

fn apply_power(ultimate: bool, cfg: &Cfg) -> u32 {
    let mut cur = 0u32;
    unsafe {
        if ultimate {
            if !cfg.ultimate_guid.is_empty() {
                powercfg(&["-setactive", &cfg.ultimate_guid]);
            }
            NtSetTimerResolution(cfg.timer100ns, 1, &mut cur);
        } else {
            NtSetTimerResolution(cfg.timer100ns, 0, &mut cur);
            powercfg(&["-setactive", &cfg.balanced_guid]);
        }
    }
    cur
}

fn trim_self() {
    unsafe {
        SetProcessWorkingSetSize(GetCurrentProcess(), usize::MAX, usize::MAX);
    }
}

fn exe_name_lower(e: &PROCESSENTRY32W) -> String {
    let len = e.szExeFile.iter().position(|&c| c == 0).unwrap_or(e.szExeFile.len());
    let mut s = String::from_utf16_lossy(&e.szExeFile[..len]).to_ascii_lowercase();
    if let Some(stripped) = s.strip_suffix(".exe") {
        s = stripped.to_string();
    }
    s
}

fn smart_trim_and_eco(do_trim: bool, do_eco: bool) {
    unsafe {
        let mut fg_pid = 0u32;
        let fg = GetForegroundWindow();
        if !fg.is_null() {
            GetWindowThreadProcessId(fg, &mut fg_pid);
        }
        let snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
        if snap == INVALID_HANDLE_VALUE {
            return;
        }
        let mut e: PROCESSENTRY32W = std::mem::zeroed();
        e.dwSize = std::mem::size_of::<PROCESSENTRY32W>() as u32;
        let mut more = Process32FirstW(snap, &mut e) != 0;
        while more {
            let pid = e.th32ProcessID;
            if pid > 4 && pid != fg_pid {
                let name = exe_name_lower(&e);
                if do_eco && ECO_TARGET.contains(&name.as_str()) {
                    let h = OpenProcess(PROCESS_SET_INFORMATION | PROCESS_QUERY_LIMITED_INFORMATION, 0, pid);
                    if !h.is_null() {
                        let st = PROCESS_POWER_THROTTLING_STATE {
                            Version: PROCESS_POWER_THROTTLING_CURRENT_VERSION,
                            ControlMask: PROCESS_POWER_THROTTLING_EXECUTION_SPEED,
                            StateMask: PROCESS_POWER_THROTTLING_EXECUTION_SPEED,
                        };
                        SetProcessInformation(
                            h,
                            ProcessPowerThrottling,
                            &st as *const _ as *const c_void,
                            std::mem::size_of::<PROCESS_POWER_THROTTLING_STATE>() as u32,
                        );
                        CloseHandle(h);
                    }
                }
                if do_trim && !TRIM_PROTECTED.contains(&name.as_str()) {
                    let h = OpenProcess(PROCESS_SET_QUOTA | PROCESS_QUERY_LIMITED_INFORMATION, 0, pid);
                    if !h.is_null() {
                        let mut pmc: PROCESS_MEMORY_COUNTERS = std::mem::zeroed();
                        let cb = std::mem::size_of::<PROCESS_MEMORY_COUNTERS>() as u32;
                        if K32GetProcessMemoryInfo(h, &mut pmc, cb) != 0 && pmc.WorkingSetSize > 25 * 1024 * 1024 {
                            K32EmptyWorkingSet(h);
                        }
                        CloseHandle(h);
                    }
                }
            }
            more = Process32NextW(snap, &mut e) != 0;
        }
        CloseHandle(snap);
    }
}

fn now_str() -> String {
    unsafe {
        let mut st: SYSTEMTIME = std::mem::zeroed();
        GetLocalTime(&mut st);
        format!(
            "{:04}-{:02}-{:02} {:02}:{:02}:{:02}",
            st.wYear, st.wMonth, st.wDay, st.wHour, st.wMinute, st.wSecond
        )
    }
}

fn log_line(path: &PathBuf, line: &str, truncate: bool) {
    let f = if truncate {
        fs::File::create(path)
    } else {
        fs::OpenOptions::new().append(true).create(true).open(path)
    };
    if let Ok(mut f) = f {
        let _ = writeln!(f, "{} {}", now_str(), line);
    }
}

fn main() {
    let mutex_name = wide("Global\\CachyWinOptimizerSingleton");
    let mutex = unsafe { CreateMutexW(std::ptr::null(), 1, mutex_name.as_ptr()) };
    if mutex.is_null() || unsafe { GetLastError() } == ERROR_ALREADY_EXISTS {
        return;
    }

    let base = std::env::current_exe()
        .ok()
        .and_then(|p| p.parent().map(|d| d.to_path_buf()))
        .unwrap_or_else(|| PathBuf::from(r"C:\Program Files\CachyWin"));
    let cfg_path = base.join("config.json");
    let log_path = base.join("optimizer.log");

    let mut cfg = Cfg {
        timer100ns: 5000,
        check_sec: 30,
        free_threshold_mb: 1024,
        power_mode: "auto".into(),
        smart_trim: true,
        eco_qos: true,
        ultimate_guid: String::new(),
        balanced_guid: "381b4222-f694-41f0-9685-ff5bb260df2e".into(),
    };
    if let Some(ms) = mem_status() {
        let total_mb = ms.ullTotalPhys / (1024 * 1024);
        if total_mb <= 6144 {
            cfg.free_threshold_mb = (total_mb / 5).max(512);
        }
    }

    let mut last_cfg_write: Option<SystemTime> = None;
    let mut reload = |cfg: &mut Cfg| {
        if let Ok(meta) = fs::metadata(&cfg_path) {
            let wt = meta.modified().ok();
            if wt.is_some() && wt == last_cfg_write {
                return;
            }
            last_cfg_write = wt;
            if let Ok(s) = fs::read_to_string(&cfg_path) {
                cfg.apply(s.trim_start_matches('\u{feff}'));
            }
        }
    };
    reload(&mut cfg);

    let can_purge = enable_privilege("SeProfileSingleProcessPrivilege");
    enable_privilege("SeDebugPrivilege");
    let mut battery = on_battery();
    let mut ultimate = cfg.power_mode == "ultimate" || (cfg.power_mode == "auto" && !battery);
    let cur_res = apply_power(ultimate, &cfg);

    log_line(
        &log_path,
        &format!(
            "Started v38-rust PID={} TimerReq={} TimerCur={} ThresholdMB={} PurgePriv={} Mode={} SmartTrim={} EcoQoS={}",
            std::process::id(),
            cfg.timer100ns,
            cur_res,
            cfg.free_threshold_mb,
            can_purge,
            if ultimate { "Ultimate(0.5ms)" } else { "Balanced" },
            cfg.smart_trim,
            cfg.eco_qos
        ),
        true,
    );
    trim_self();

    let mut last_purge: Option<Instant> = None;
    let mut last_trim: Option<Instant> = None;
    let mut elapsed = 0u64;
    let due = |t: &Option<Instant>| t.map_or(true, |i| i.elapsed() >= Duration::from_secs(60));

    loop {
        std::thread::sleep(Duration::from_secs(5));
        elapsed += 5;
        reload(&mut cfg);

        let now_batt = on_battery();
        let want_ultimate = cfg.power_mode == "ultimate" || (cfg.power_mode == "auto" && !now_batt);
        if want_ultimate != ultimate || now_batt != battery {
            battery = now_batt;
            ultimate = want_ultimate;
            apply_power(ultimate, &cfg);
            log_line(
                &log_path,
                &format!("PowerSwitch -> {}", if ultimate { "Ultimate(0.5ms)" } else { "Balanced" }),
                false,
            );
        }

        if elapsed < cfg.check_sec {
            continue;
        }
        elapsed = 0;

        if let Some(ms) = mem_status() {
            let avail_mb = ms.ullAvailPhys / (1024 * 1024);
            let pressure = ms.dwMemoryLoad >= 55 || avail_mb < cfg.free_threshold_mb;
            if (cfg.smart_trim || cfg.eco_qos) && due(&last_trim) && pressure {
                smart_trim_and_eco(cfg.smart_trim, cfg.eco_qos);
                last_trim = Some(Instant::now());
                trim_self();
            }
            if can_purge && due(&last_purge) && avail_mb < cfg.free_threshold_mb {
                let mut cmd = MEMORY_PURGE_STANDBY_LIST;
                unsafe {
                    NtSetSystemInformation(
                        SYSTEM_MEMORY_LIST_INFORMATION,
                        &mut cmd as *mut i32 as *mut c_void,
                        std::mem::size_of::<i32>() as u32,
                    );
                }
                last_purge = Some(Instant::now());
            }
        }
    }
}
