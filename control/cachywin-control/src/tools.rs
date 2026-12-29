//! Strumenti di Orbit: schermo acceso, cartella Dev, programmi aperti senza privilegi, rapporto diagnostico, temi.
use crate::actions::{exec_silent, CREATE_NO_WINDOW};
use serde::Deserialize;
use std::os::windows::{ffi::OsStrExt, process::CommandExt};
use std::path::{Path, PathBuf};
use std::process::Command;
use std::ptr::{null, null_mut};
use windows_sys::Win32::Foundation::*;
use windows_sys::Win32::Security::*;
use windows_sys::Win32::System::Diagnostics::ToolHelp::*;
use windows_sys::Win32::System::Power::*;
use windows_sys::Win32::System::Threading::*;

pub fn wide(s: &str) -> Vec<u16> {
    std::ffi::OsStr::new(s).encode_wide().chain([0]).collect()
}

// ---- misure dal vivo --------------------------------------------------------------------------------------------

#[derive(Clone, Copy, Default)]
pub struct Live {
    pub ram_used: u64,
    pub ram_total: u64,
    pub cpu: u32,
    pub free_gb: f64,
    pub total_gb: f64,
    ticks: (u64, u64),
}

impl Live {
    pub fn sample(&mut self) {
        let n = |f: FILETIME| ((f.dwHighDateTime as u64) << 32) | f.dwLowDateTime as u64;
        unsafe {
            let (mut i, mut k, mut u): (FILETIME, FILETIME, FILETIME) = std::mem::zeroed();
            if GetSystemTimes(&mut i, &mut k, &mut u) != 0 {
                let (idle, all) = (n(i), n(k) + n(u)); // il tempo del kernel comprende quello inattivo
                let d = all.saturating_sub(self.ticks.1);
                if self.ticks.1 != 0 && d > 0 {
                    self.cpu = (100 - (idle.saturating_sub(self.ticks.0) * 100 / d).min(100)) as u32;
                }
                self.ticks = (idle, all);
            }
            let (mut free, mut total) = (0u64, 0u64);
            if windows_sys::Win32::Storage::FileSystem::GetDiskFreeSpaceExW(wide("C:\\").as_ptr(), null_mut(), &mut total, &mut free) != 0 {
                (self.free_gb, self.total_gb) = (free as f64 / 1073741824.0, total as f64 / 1073741824.0);
            }
        }
        (self.ram_used, self.ram_total, _, _) = crate::audit::query_memory_and_power();
    }
}

// ---- PC sveglio --------------------------------------------------------------------------------------------------

const AWAKE: &str = "Local\\OrbitAwakeStop";

/// Un piccolo processo a parte, cosi' la finestra si puo' chiudere. `--awake [minuti] [--display]`
pub fn awake_run(args: &[String]) -> i32 {
    let mins: u32 = args.iter().skip_while(|a| *a != "--awake").nth(1).and_then(|m| m.parse().ok()).unwrap_or(0);
    unsafe {
        let ev = CreateEventW(null(), 1, 0, wide(AWAKE).as_ptr());
        if ev.is_null() || GetLastError() == ERROR_ALREADY_EXISTS {
            return 0; // gia' attivo
        }
        let mut f = ES_CONTINUOUS | ES_SYSTEM_REQUIRED;
        if args.iter().any(|a| a == "--display") {
            f |= ES_DISPLAY_REQUIRED;
        }
        SetThreadExecutionState(f);
        WaitForSingleObject(ev, if mins == 0 { INFINITE } else { mins.min(40_000) * 60_000 });
        SetThreadExecutionState(ES_CONTINUOUS);
        CloseHandle(ev);
    }
    0
}

pub fn awake() -> bool {
    unsafe {
        let ev = OpenEventW(SYNCHRONIZATION_SYNCHRONIZE, 0, wide(AWAKE).as_ptr());
        if ev.is_null() {
            return GetLastError() == ERROR_ACCESS_DENIED;
        }
        CloseHandle(ev);
        true
    }
}

const SYNCHRONIZATION_SYNCHRONIZE: u32 = 0x0010_0000;

pub fn set_awake(on: bool, minutes: u32) -> Result<String, String> {
    if on {
        let me = std::env::current_exe().map_err(|e| e.to_string())?;
        run_as_user(&me.to_string_lossy(), &["--awake", &minutes.to_string(), "--display"])?;
        for _ in 0..30 {
            if awake() {
                return Ok(if minutes == 0 { "Il PC resta sveglio finché non lo spegni da qui.".into() } else { format!("Il PC resta sveglio per {minutes} minuti.") });
            }
            std::thread::sleep(std::time::Duration::from_millis(100));
        }
        return Err("il processo che tiene sveglio il PC non è partito".into());
    }
    unsafe {
        let ev = OpenEventW(EVENT_MODIFY_STATE, 0, wide(AWAKE).as_ptr());
        if !ev.is_null() {
            SetEvent(ev);
            CloseHandle(ev);
        } else if GetLastError() == ERROR_ACCESS_DENIED {
            return Err("avviato come amministratore: serve 'Riavvia come amministratore'".into());
        }
    }
    Ok("Il PC può di nuovo sospendersi.".into())
}

// ---- programmi dell'utente ---------------------------------------------------------------------------------------

fn quote(a: &str) -> String {
    if !a.is_empty() && !a.contains([' ', '\t', '"']) {
        return a.into();
    }
    let (mut s, mut slashes) = (String::from("\""), 0);
    for c in a.chars() {
        match c {
            '\\' => slashes += 1,
            '"' => {
                s.push_str(&"\\".repeat(slashes + 1)); // raddoppia le barre e protegge le virgolette
                slashes = 0;
            }
            _ => slashes = 0,
        }
        s.push(c);
    }
    s.push_str(&"\\".repeat(slashes));
    s.push('"');
    s
}

/// Nomi dei programmi in esecuzione.
pub fn processes() -> Vec<String> {
    let mut v = vec![];
    unsafe {
        let snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
        let mut e: PROCESSENTRY32W = std::mem::zeroed();
        e.dwSize = size_of::<PROCESSENTRY32W>() as u32;
        let mut more = Process32FirstW(snap, &mut e);
        while more != 0 {
            let n = e.szExeFile.iter().position(|&c| c == 0).unwrap_or(0);
            v.push(String::from_utf16_lossy(&e.szExeFile[..n]));
            more = Process32NextW(snap, &mut e);
        }
        CloseHandle(snap);
    }
    v
}

/// Token di un programma della scrivania senza privilegi (la shell, la barra, GlazeWM).
unsafe fn desktop_token() -> Option<HANDLE> {
    unsafe {
        let mut mine = 0u32;
        windows_sys::Win32::System::RemoteDesktop::ProcessIdToSessionId(GetCurrentProcessId(), &mut mine);
        let snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
        let mut e: PROCESSENTRY32W = std::mem::zeroed();
        e.dwSize = size_of::<PROCESSENTRY32W>() as u32;
        let (mut found, mut more) = (None, Process32FirstW(snap, &mut e));
        while more != 0 && found.is_none() {
            let n = e.szExeFile.iter().position(|&c| c == 0).unwrap_or(0);
            let name = String::from_utf16_lossy(&e.szExeFile[..n]).to_ascii_lowercase();
            let mut s = u32::MAX;
            windows_sys::Win32::System::RemoteDesktop::ProcessIdToSessionId(e.th32ProcessID, &mut s);
            if s == mine && matches!(name.as_str(), "cachywin-shell.exe" | "smooth.exe" | "explorer.exe" | "glazewm.exe") {
                let p = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, 0, e.th32ProcessID);
                let (mut t, mut dup, mut el, mut len) = (null_mut(), null_mut(), TOKEN_ELEVATION { TokenIsElevated: 1 }, 0u32);
                if OpenProcessToken(p, TOKEN_DUPLICATE | TOKEN_QUERY, &mut t) != 0 {
                    GetTokenInformation(t, TokenElevation, (&mut el as *mut TOKEN_ELEVATION).cast(), size_of::<TOKEN_ELEVATION>() as u32, &mut len);
                    if el.TokenIsElevated == 0 && DuplicateTokenEx(t, TOKEN_ALL_ACCESS, null(), SecurityImpersonation, TokenPrimary, &mut dup) != 0 {
                        found = Some(dup);
                    }
                    CloseHandle(t);
                }
                CloseHandle(p);
            }
            more = Process32NextW(snap, &mut e);
        }
        CloseHandle(snap);
        found
    }
}

/// Orbit gira spesso come amministratore: browser e app si aprono comunque con i permessi normali dell'utente.
pub fn run_as_user(exe: &str, args: &[&str]) -> Result<(), String> {
    if crate::audit::check_is_admin() {
        unsafe {
            if let Some(t) = desktop_token() {
                let mut cmd = wide(&std::iter::once(quote(exe)).chain(args.iter().map(|a| quote(a))).collect::<Vec<_>>().join(" "));
                let mut si: STARTUPINFOW = std::mem::zeroed();
                si.cb = size_of::<STARTUPINFOW>() as u32;
                let mut desk = wide("winsta0\\default");
                si.lpDesktop = desk.as_mut_ptr();
                let mut pi: PROCESS_INFORMATION = std::mem::zeroed();
                let ok = CreateProcessWithTokenW(t, LOGON_WITH_PROFILE, null(), cmd.as_mut_ptr(), 0, null(), null(), &si, &mut pi);
                CloseHandle(t);
                if ok != 0 {
                    CloseHandle(pi.hProcess);
                    CloseHandle(pi.hThread);
                    return Ok(());
                }
            }
        }
    }
    Command::new(exe).args(args).creation_flags(CREATE_NO_WINDOW).spawn().map(drop).map_err(|e| format!("{exe}: {e}"))
}

/// Pagina web, documento o cartella con il programma predefinito.
pub fn open(what: &str) -> Result<String, String> {
    run_as_user(r"C:\Windows\System32\rundll32.exe", &["url.dll,FileProtocolHandler", what]).map(|_| format!("Aperto {what}"))
}

pub fn open_app(exe: &str) -> Result<String, String> {
    let name = Path::new(exe).file_stem().unwrap_or_default().to_string_lossy().into_owned();
    if !Path::new(exe).is_file() {
        return Err(format!("{name} non è installato: Aggiornamenti, Ripristina"));
    }
    run_as_user(exe, &[]).map(|_| format!("Aperto {name}"))
}

/// Nella cartella Dev, in WezTerm.
pub fn open_claude() -> Result<String, String> {
    if !Path::new(r"C:\Program Files\ClaudeCode\claude.exe").is_file() {
        return Err("Claude Code non è installato: Aggiornamenti, Ripristina".into());
    }
    let dev = local_dev();
    let _ = std::fs::create_dir_all(&dev);
    let t = dev_target();
    let dir = if Path::new(&t).is_dir() { t } else { dev };
    run_as_user(r"C:\Program Files\WezTerm\wezterm-gui.exe", &["start", "--cwd", &dir, "--", r"C:\Program Files\ClaudeCode\claude.exe"]).map(|_| format!("Claude Code aperto in {dir}"))
}

/// rustup dal pacchetto firmato di winget (pinget, dentro UniGetUI), in una finestra visibile.
pub fn install_rust() -> Result<String, String> {
    if Command::new("rustup.exe").arg("--version").creation_flags(CREATE_NO_WINDOW).status().is_ok_and(|s| s.success()) {
        return Ok("Rust è già installato: rustup update lo aggiorna.".into());
    }
    let c = r"& 'C:\Program Files\UniGetUI\pinget.exe' install --id Rustlang.Rustup -e -s winget --accept-package-agreements; Write-Host 'Fine. Aprire un nuovo terminale e provare: cargo --version'";
    run_as_user(r"C:\Program Files\WezTerm\wezterm-gui.exe", &["start", "--", "powershell.exe", "-NoLogo", "-NoExit", "-Command", c]).map(|_| "L'installazione continua nel terminale.".into())
}

// ---- cartella Dev ------------------------------------------------------------------------------------------------

/// Dove punta il collegamento Dev del desktop.
const DEV_READ: &str = "$l=Join-Path ([Environment]::GetFolderPath('Desktop')) 'Dev.lnk'; if(Test-Path $l){(New-Object -ComObject WScript.Shell).CreateShortcut($l).TargetPath}";
const DEV_WRITE: &str = r#"$ErrorActionPreference='Stop'
$p = $env:ORBIT_DEV
if (-not (Test-Path -LiteralPath $p -PathType Container)) { [Console]::Out.Write("$p non si apre: controllare che il disco o la cartella di rete sia collegato"); exit 1 }
$t = Join-Path $p ('.orbit-' + [guid]::NewGuid().ToString('N')); $w = try { [IO.File]::WriteAllText($t, ''); Remove-Item -LiteralPath $t; $true } catch { $false }
$l = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path ([Environment]::GetFolderPath('Desktop')) 'Dev.lnk'))
$l.TargetPath = $p; $l.WorkingDirectory = $p; $l.IconLocation = "$env:WINDIR\System32\imageres.dll,3"; $l.Save()
[Console]::Out.Write("Dev apre $p" + $(if (-not $w) { ' (sola lettura)' }))"#;

pub fn dev_target() -> String {
    exec_silent("powershell.exe", &["-NoProfile", "-Command", DEV_READ]).ok().filter(|s| s != "OK").unwrap_or_default()
}

pub fn local_dev() -> String {
    format!(r"{}\Dev", std::env::var("USERPROFILE").unwrap_or_default())
}

/// `D:\dev`, `\\nas\dev`, o vuoto per tornare a `%USERPROFILE%\Dev`.
pub fn dev_link(path: &str) -> Result<String, String> {
    let p = match path.trim().trim_matches('"') {
        "" => {
            let l = local_dev();
            std::fs::create_dir_all(&l).map_err(|e| e.to_string())?;
            l
        }
        p => p.to_string(),
    };
    let b = p.as_bytes();
    let drive = b.len() >= 3 && b[0].is_ascii_alphabetic() && b[1] == b':' && b[2] == b'\\';
    let share = p.strip_prefix(r"\\").is_some_and(|r| r.split('\\').filter(|s| !s.is_empty()).count() >= 2 && !r.starts_with(['.', '?']));
    if !drive && !share {
        return Err(r"indicare una cartella completa, per esempio D:\dev oppure \\nas\dev".into());
    }
    let out = Command::new("powershell.exe").args(["-NoProfile", "-Command", DEV_WRITE]).env("ORBIT_DEV", &p).creation_flags(CREATE_NO_WINDOW).output().map_err(|e| e.to_string())?;
    let s = String::from_utf8_lossy(&out.stdout).trim().to_string();
    if out.status.success() { Ok(s) } else { Err(if s.is_empty() { String::from_utf8_lossy(&out.stderr).trim().to_string() } else { s }) }
}

// ---- temi --------------------------------------------------------------------------------------------------------

#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct Theme {
    pub id: String,
    pub name: String,
    pub description: String,
    pub dark: bool,
    pub accent: String,
    pub background: String,
    pub transparency: bool,
    #[serde(skip)]
    pub own: bool,
}

const THEMES: &str = r"C:\Program Files\CachyWin\themes";
const THEME_PS: &str = r"C:\Program Files\CachyWin\CachyWin-Theme.ps1";

fn read_theme(p: &Path) -> Option<Theme> {
    serde_json::from_str(std::fs::read_to_string(p).ok()?.trim_start_matches('\u{feff}')).ok()
}

pub fn own_themes() -> PathBuf {
    crate::tweaks::data_dir().join("themes")
}

pub fn themes() -> Vec<Theme> {
    let mut v = vec![];
    for (d, own) in [(PathBuf::from(THEMES), false), (own_themes(), true)] {
        for f in std::fs::read_dir(d).into_iter().flatten().flatten().map(|f| f.path()).filter(|p| p.extension().is_some_and(|e| e == "json")) {
            v.extend(read_theme(&f).map(|t| Theme { own, ..t }));
        }
    }
    v.sort_by_key(|t| (t.own, t.id != "fluent-vetro", t.name.clone()));
    v
}

pub fn active_theme() -> Option<Theme> {
    read_theme(&crate::tweaks::data_dir().join("theme.json"))
}

pub fn theme(args: &[&str]) -> Result<String, String> {
    crate::backup::script(THEME_PS, args)
}

pub fn dotfiles(args: &[&str]) -> Result<String, String> {
    crate::backup::script(r"C:\Program Files\CachyWin\CachyWin-Dotfiles.ps1", args)
}

// ---- scheda video -------------------------------------------------------------------------------------------------

#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct GpuCard {
    pub name: String,
    pub pci: String,
    pub driver: String,
    pub date: String,
    pub basic: bool,
}

#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct GpuDevice {
    pub name: String,
    #[serde(rename = "type")]
    pub kind: String,
    pub api: String,
}

#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct Upscale {
    pub ok: bool,
    pub seconds: f64,
    pub at: String,
    pub error: String,
}

/// gpu-last.json, scritto da CachyWin-GpuVulkan.ps1.
#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct Gpu {
    pub at: String,
    pub cards: Vec<GpuCard>,
    pub loader: String,
    pub vulkan: Vec<GpuDevice>,
    pub error: String,
    pub fallback: bool,
    #[serde(rename = "fallbackMode")]
    pub fallback_mode: String,
    pub upscale: Option<Upscale>,
}

pub fn gpu() -> Gpu {
    std::fs::read_to_string(r"C:\ProgramData\CachyWin\gpu-last.json").ok().and_then(|s| serde_json::from_str(s.trim_start_matches('\u{feff}')).ok()).unwrap_or_default()
}

/// Dispositivo senza driver o con un errore.
#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct ProblemDevice {
    pub name: String,
    pub code: i64,
    #[serde(rename = "hardwareId")]
    pub hardware_id: String,
}

/// drivers-last.json, scritto da CachyWin-Drivers.ps1.
#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct Drivers {
    pub at: String,
    pub failed: i64,
    #[serde(rename = "networkMissing")]
    pub network_missing: Vec<String>,
    #[serde(rename = "problemDevices")]
    pub problem_devices: Vec<ProblemDevice>,
}

fn parse_drivers(s: &str) -> Drivers {
    serde_json::from_str(s.trim_start_matches('\u{feff}')).unwrap_or_default()
}

pub fn drivers() -> Drivers {
    std::fs::read_to_string(r"C:\ProgramData\CachyWin\drivers-last.json").map(|s| parse_drivers(&s)).unwrap_or_default()
}

pub fn drivers_script() -> Result<String, String> {
    crate::backup::script(r"C:\Program Files\CachyWin\CachyWin-Drivers.ps1", &[])
}

#[cfg(test)]
mod driver_tests {
    #[test]
    fn reads_drivers_report() {
        let d = super::parse_drivers("\u{feff}{\"at\":\"2026-12-29T10:00:00\",\"failed\":0,\"networkMissing\":[\"Controller di rete [PCI\\\\VEN_14C3&DEV_0616]\"],\"problemDevices\":[{\"name\":\"Controller di rete\",\"code\":28,\"hardwareId\":\"PCI\\\\VEN_14C3&DEV_0616\"}],\"packages\":[]}");
        assert_eq!((d.network_missing.len(), d.problem_devices.len(), d.problem_devices[0].code), (1, 1, 28));
        assert!(super::parse_drivers("non json").at.is_empty());
    }
}

pub fn gpu_script(args: &[&str]) -> Result<String, String> {
    crate::backup::script(r"C:\Program Files\CachyWin\CachyWin-GpuVulkan.ps1", args)
}

// ---- sicurezza (firewall / AV / Secure Boot / VBS) ---------------------------------------------------------------

#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct FwProfile {
    pub name: String,
    pub firewall: bool,
    #[serde(rename = "defaultInbound")]
    pub default_inbound: String,
    #[serde(rename = "defaultOutbound")]
    pub default_outbound: String,
}

#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct FwEngine {
    #[serde(rename = "MpsSvc")]
    pub mps: String,
    #[serde(rename = "BFE")]
    pub bfe: String,
}

#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct AvProduct {
    pub name: String,
    pub enabled: bool,
}

/// security-last.json, scritto da CachyWin-Firewall.ps1.
#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct Security {
    pub at: String,
    pub profiles: Vec<FwProfile>,
    pub engine: FwEngine,
    #[serde(rename = "secureBoot")]
    pub secure_boot: String,
    pub vbs: i32,
    pub antivirus: Vec<AvProduct>,
    #[serde(rename = "allowAppsCount")]
    pub allow_apps_count: u32,
}

pub fn security() -> Security {
    std::fs::read_to_string(r"C:\ProgramData\CachyWin\security-last.json").ok().and_then(|s| serde_json::from_str(s.trim_start_matches('\u{feff}')).ok()).unwrap_or_default()
}

pub fn fw_script(args: &[&str]) -> Result<String, String> {
    crate::backup::script(r"C:\Program Files\CachyWin\CachyWin-Firewall.ps1", args)
}

// ---- processi (top per memoria) ---------------------------------------------------------------------------------

#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct ProcInfo {
    pub name: String,
    pub count: u32,
    #[serde(rename = "ramMB")]
    pub ram_mb: f64,
    #[serde(rename = "cpuSec")]
    pub cpu_sec: f64,
}

/// I programmi che usano più memoria, raggruppati per nome (memoria privata, numero di istanze, CPU totale).
pub fn top_processes() -> Vec<ProcInfo> {
    let ps = "$r=@(Get-Process | Group-Object ProcessName | ForEach-Object { [pscustomobject]@{ name=$_.Name; count=$_.Count; ramMB=[math]::Round(($_.Group|Measure-Object PrivateMemorySize64 -Sum).Sum/1MB,1); cpuSec=[math]::Round(($_.Group|Measure-Object CPU -Sum).Sum,0) } } | Sort-Object ramMB -Descending | Select-Object -First 20); $r | ConvertTo-Json -Depth 3";
    exec_silent("powershell.exe", &["-NoProfile", "-Command", ps]).ok().and_then(|s| serde_json::from_str(s.trim_start_matches('\u{feff}')).ok()).unwrap_or_default()
}

// ---- diagnostica -------------------------------------------------------------------------------------------------

/// Rapporto completo sul desktop: testo leggibile e JSON.
pub fn export_report(rep: &crate::audit::AuditReport) -> Result<String, String> {
    let desk = PathBuf::from(std::env::var("USERPROFILE").unwrap_or_default()).join("Desktop");
    let base = desk.join("Orbit - rapporto");
    let w = |ext: &str, s: String| std::fs::write(base.with_extension(ext), s).map_err(|e| e.to_string());
    w("txt", crate::verify_text(rep, None).replace('\n', "\r\n"))?;
    w("json", serde_json::to_string_pretty(rep).unwrap_or_default())?;
    Ok(format!("Rapporto salvato sul desktop: {}.txt e .json", base.file_name().unwrap().to_string_lossy()))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn quoting() {
        assert_eq!(quote("a"), "a");
        assert_eq!(quote(r"C:\Program Files\x.exe"), r#""C:\Program Files\x.exe""#);
        assert_eq!(quote(r"D:\a b\"), r#""D:\a b\\""#);
        assert_eq!(quote("x\"y"), "\"x\\\"y\"");
        assert_eq!(quote(""), "\"\"");
    }

    #[test]
    fn dev_paths() {
        for bad in ["dev", r"D:dev", r"\\nas", r"\\?\C:\x", r"\\.\pipe\x", "http://x/y", r"..\x"] {
            assert!(dev_link(bad).unwrap_err().starts_with("indicare"), "{bad}");
        }
    }

    #[test]
    fn guide_has_every_shortcut() {
        let guide = include_str!("../../../docs/SHORTCUTS.md");
        for (_, rows) in crate::pages::shortcuts() {
            for (k, d) in rows {
                assert!(guide.contains(&format!("| {k} | {d} |")), "manca in docs/SHORTCUTS.md: {k}");
            }
        }
    }
}
