//! CachyWin: avvia Helium con i flag per la memoria (docs/BROWSER.md) e finisce subito.
//! I flag valgono solo per il primo processo di Helium, quindi link, menu Start, barra e Alt+B passano tutti da qui.
//! Cio' che segue il nome del programma arriva a Helium identico: "--single-argument %1" vuole l'indirizzo senza virgolette.
//!   cachywin-helium --cachywin-print [...]   scrive il comando su stdout invece di eseguirlo (prove)
//!   cachywin-helium --cachywin-repair        solo il controllo del collegamento Start (chiave Run, a ogni accesso)
//! Gli aggiornamenti ufficiali di Helium riscrivono il collegamento Start: a ogni avvio si controlla e, se serve, si ripara.
#![cfg_attr(not(test), windows_subsystem = "windows")]
use std::os::windows::process::CommandExt;
use std::path::{Path, PathBuf};
use std::ptr::{null, null_mut};
use windows_sys::Win32::Foundation::CloseHandle;
use windows_sys::Win32::System::Environment::GetCommandLineW;
use windows_sys::Win32::System::SystemInformation::{GlobalMemoryStatusEx, MEMORYSTATUSEX};
use windows_sys::Win32::System::Threading::{CreateProcessW, PROCESS_INFORMATION, STARTUPINFOW};
use windows_sys::Win32::UI::WindowsAndMessaging::{AllowSetForegroundWindow, MessageBoxW, MB_ICONERROR};

const LOW_RAM: u64 = 8 << 30;
const CREATE_NO_WINDOW: u32 = 0x0800_0000;

/// Cio' che segue il primo argomento, senza toccarlo.
fn tail(cmd: &str) -> &str {
    let rest = match cmd.strip_prefix('"') {
        Some(r) => r.find('"').map_or("", |i| &r[i + 1..]),
        None => cmd.find([' ', '\t']).map_or("", |i| &cmd[i..]),
    };
    rest.trim_start()
}

/// I flag da aggiungere. `sleeper`: cartella dell'estensione. `custom`: build CachyWin, che ha gia' tutto nel codice.
fn flags(ram: u64, sleeper: Option<&Path>, custom: bool) -> String {
    if custom {
        return String::new();
    }
    let mut f = String::from("--enable-features=BackForwardCacheSize:cache_size/1");
    if ram <= LOW_RAM {
        f += " --renderer-process-limit=4";
    }
    if let Some(s) = sleeper {
        f += &format!(" --load-extension=\"{}\"", s.display());
    }
    f
}

fn command(exe: &Path, flags: &str, tail: &str) -> String {
    [&format!("\"{}\"", exe.display()), flags, tail].into_iter().filter(|s| !s.is_empty()).collect::<Vec<_>>().join(" ")
}

fn helium() -> Option<PathBuf> {
    ["LOCALAPPDATA", "ProgramFiles"].into_iter().filter_map(std::env::var_os).map(|d| PathBuf::from(d).join(r"imput\Helium\Application\chrome.exe")).find(|p| p.is_file())
}

/// `cachywin.json` sta nella cartella della versione: un aggiornamento ufficiale ne crea un'altra e il segno sparisce da solo.
fn is_custom(exe: &Path) -> bool {
    let newest = exe.parent().and_then(|d| std::fs::read_dir(d).ok()).into_iter().flatten().flatten().filter_map(|e| {
        let v: Vec<u32> = e.file_name().to_str()?.split('.').map(|n| n.parse().ok()).collect::<Option<_>>()?;
        (v.len() == 4 && e.path().join("chrome.dll").is_file()).then(|| (v, e.path()))
    });
    newest.max().is_some_and(|(_, p)| p.join("cachywin.json").is_file())
}

/// Il collegamento nomina il launcher? Dentro un .lnk il percorso sta in ANSI, in UTF-16 o in entrambi.
fn is_ours(lnk: &[u8]) -> bool {
    let low = lnk.to_ascii_lowercase();
    let ansi = b"cachywin-helium.exe".to_vec();
    let utf16: Vec<u8> = ansi.iter().flat_map(|&b| [b, 0]).collect();
    [ansi, utf16].iter().any(|n| low.windows(n.len()).any(|w| w == &n[..]))
}

/// Legge un file da 2 KB. PowerShell parte solo se un aggiornamento di Helium ha rimesso il suo collegamento.
fn repair_link() {
    let Some(lnk) = std::env::var_os("APPDATA").map(|d| PathBuf::from(d).join(r"Microsoft\Windows\Start Menu\Programs\Helium.lnk")) else { return };
    let Some(script) = std::env::current_exe().ok().and_then(|p| Some(p.parent()?.join("CachyWin-Helium.ps1"))).filter(|p| p.is_file()) else { return };
    // assente: tolto dall'utente, non si rimette
    if std::fs::read(&lnk).map_or(true, |b| is_ours(&b)) {
        return;
    }
    let ps = PathBuf::from(std::env::var_os("SystemRoot").unwrap_or_else(|| r"C:\Windows".into())).join(r"System32\WindowsPowerShell\v1.0\powershell.exe");
    let _ = std::process::Command::new(ps).args(["-NoProfile", "-ExecutionPolicy", "Bypass", "-File"]).arg(script).arg("-Links").creation_flags(CREATE_NO_WINDOW).spawn();
}

fn ram() -> u64 {
    unsafe {
        let mut m: MEMORYSTATUSEX = std::mem::zeroed();
        m.dwLength = std::mem::size_of::<MEMORYSTATUSEX>() as u32;
        if GlobalMemoryStatusEx(&mut m) == 0 { u64::MAX } else { m.ullTotalPhys }
    }
}

fn wide(s: &str) -> Vec<u16> {
    s.encode_utf16().chain([0]).collect()
}

fn fail(text: &str) -> ! {
    unsafe { MessageBoxW(null_mut(), wide(text).as_ptr(), wide("Helium").as_ptr(), MB_ICONERROR) };
    std::process::exit(1)
}

fn main() {
    let cmd = unsafe {
        let p = GetCommandLineW();
        let n = (0..).take_while(|&i| *p.add(i) != 0).count();
        String::from_utf16_lossy(std::slice::from_raw_parts(p, n))
    };
    if tail(&cmd) == "--cachywin-repair" {
        return repair_link();
    }
    let Some(exe) = helium() else { fail("Helium non è installato per questo utente.\nOrbit, Aggiornamenti, Ripristina.") };
    let sleeper = std::env::current_exe().ok().and_then(|p| Some(p.parent()?.join(r"appconfig\helium-tab-sleeper"))).filter(|p| p.join("manifest.json").is_file());
    let f = flags(ram(), sleeper.as_deref(), is_custom(&exe));
    let t = tail(&cmd);
    if let Some(t) = t.strip_prefix("--cachywin-print") {
        use std::io::Write;
        let _ = writeln!(std::io::stdout(), "{}", command(&exe, &f, t.trim_start()));
        return;
    }
    unsafe {
        let mut line = wide(&command(&exe, &f, t));
        let mut si: STARTUPINFOW = std::mem::zeroed();
        si.cb = std::mem::size_of::<STARTUPINFOW>() as u32;
        let mut pi: PROCESS_INFORMATION = std::mem::zeroed();
        if CreateProcessW(wide(&exe.to_string_lossy()).as_ptr(), line.as_mut_ptr(), null(), null(), 0, 0, null(), null(), &si, &mut pi) == 0 {
            fail(&format!("Helium non si avvia: {}", std::io::Error::last_os_error()));
        }
        AllowSetForegroundWindow(pi.dwProcessId);
        CloseHandle(pi.hThread);
        CloseHandle(pi.hProcess);
    }
    repair_link();
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn the_rest_of_the_line_is_untouched() {
        assert_eq!(tail(r#""C:\Program Files\CachyWin\cachywin-helium.exe" --single-argument https://a.b/?q="x y"&z=1"#), r#"--single-argument https://a.b/?q="x y"&z=1"#);
        assert_eq!(tail(r"cachywin-helium.exe  C:\a b.html"), r"C:\a b.html");
        assert_eq!((tail(r#""C:\x.exe""#), tail("x.exe"), tail(r#""broken"#)), ("", "", ""));
    }
    #[test]
    fn a_link_rewritten_by_helium_is_recognised() {
        let utf16 = |s: &str| s.encode_utf16().flat_map(u16::to_le_bytes).collect::<Vec<u8>>();
        assert!(is_ours(&utf16(r"C:\Program Files\CachyWin\CachyWin-Helium.exe")));
        assert!(is_ours(br"xx C:\Program Files\CachyWin\cachywin-helium.exe xx"));
        assert!(!is_ours(&utf16(r"C:\Users\a\AppData\Local\imput\Helium\Application\chrome.exe")));
        assert!(!is_ours(b""));
    }
    #[test]
    fn renderer_limit_only_up_to_8_gb() {
        assert!(flags(7667720 << 10, None, false).contains("--renderer-process-limit=4"));
        assert!(flags(8 << 30, None, false).contains("--renderer-process-limit=4"));
        assert!(!flags((8 << 30) + 1, None, false).contains("renderer"));
    }
    #[test]
    fn our_flags_come_before_single_argument() {
        let f = flags(16 << 30, Some(Path::new(r"C:\Program Files\CachyWin\s")), false);
        assert_eq!(command(Path::new(r"C:\h\chrome.exe"), &f, "--single-argument https://a/"),
            r#""C:\h\chrome.exe" --enable-features=BackForwardCacheSize:cache_size/1 --load-extension="C:\Program Files\CachyWin\s" --single-argument https://a/"#);
        assert_eq!(command(Path::new(r"C:\h\chrome.exe"), &flags(0, None, true), ""), r#""C:\h\chrome.exe""#);
    }
    #[test]
    fn the_mark_counts_only_on_the_newest_version() {
        let d = std::env::temp_dir().join(format!("cw-helium-test-{}", std::process::id()));
        for v in ["0.23.4.1", "0.23.10.1"] {
            std::fs::create_dir_all(d.join(v)).unwrap();
            std::fs::write(d.join(v).join("chrome.dll"), "").unwrap();
        }
        let exe = d.join("chrome.exe");
        std::fs::write(d.join(r"0.23.4.1\cachywin.json"), "").unwrap();
        assert!(!is_custom(&exe));
        std::fs::write(d.join(r"0.23.10.1\cachywin.json"), "").unwrap();
        assert!(is_custom(&exe));
        std::fs::remove_dir_all(&d).unwrap();
    }
}
