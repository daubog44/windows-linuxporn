//! WSL a riposo. Con systemd e Docker la macchina virtuale resta accesa (~1 GB) anche quando non la usa nessuno: il task
//! `CachyWin-WslIdle` chiama `orbit --wsl-idle` ogni 5 minuti e, dopo un po' che non serve, la spegne.
//! Conta come "in uso" un terminale o un editor aperto da Windows e qualsiasi programma Linux che non sia un servizio di base:
//! container, database, finestre, compilazioni. Minuti in HKCU\Software\CachyWin, WslIdleMinutes (assente = 15, 0 = mai).
use crate::actions::CREATE_NO_WINDOW;
use std::os::windows::process::CommandExt;
use std::path::PathBuf;
use std::process::Command;
use std::time::{Duration, SystemTime};
use winreg::{enums::HKEY_CURRENT_USER, RegKey};

pub const KEY: &str = r"Software\CachyWin";
pub const VALUE: &str = "WslIdleMinutes";
const DEFAULT: u32 = 15;

/// Cio' che gira da solo in una distribuzione ferma. Tutto il resto (un container, un database, una finestra Linux, una
/// compilazione) la tiene accesa: meglio 1 GB occupato che un lavoro interrotto. Il nucleo taglia i nomi a 15 lettere.
const QUIET: &[&str] = &["init", "dockerd", "containerd", "sh", "cat", "dbus-daemon", "dbus-broker", "agetty", "login", "cron", "crond", "(sd-pam)", "rsyslogd", "polkitd", "snapd", "networkd-dispat", "unattended-upgr", "chronyd"];

fn resident(comm: &str) -> bool {
    QUIET.contains(&comm) || ["init(", "Relay(", "SessionLeader", "systemd"].iter().any(|p| comm.starts_with(p))
}

fn wsl(args: &[&str]) -> Option<String> {
    let mut c = Command::new(r"C:\Windows\System32\wsl.exe").args(args).env("WSL_UTF8", "1").creation_flags(CREATE_NO_WINDOW).stdout(std::process::Stdio::piped()).stderr(std::process::Stdio::null()).stdin(std::process::Stdio::null()).spawn().ok()?;
    for _ in 0..200 {
        if c.try_wait().ok()?.is_some() {
            return c.wait_with_output().ok().map(|o| String::from_utf8_lossy(&o.stdout).into_owned());
        }
        std::thread::sleep(Duration::from_millis(100));
    }
    let _ = c.kill();
    None
}

/// Programmi di Windows collegati a una distribuzione. msrdc.exe e wslhost.exe restano accesi anche senza finestre aperte.
fn client(exe: &str) -> bool {
    matches!(exe.to_ascii_lowercase().as_str(), "wsl.exe" | "bash.exe" | "ubuntu.exe")
}

pub fn on() -> bool {
    crate::tweaks::service_running("WSLService")
}

fn minutes() -> u32 {
    RegKey::predef(HKEY_CURRENT_USER).open_subkey(KEY).and_then(|k| k.get_value(VALUE)).unwrap_or(DEFAULT)
}

fn note() -> PathBuf {
    crate::tweaks::data_dir().join("wsl-idle.txt")
}

/// Il motivo per cui e' in uso, oppure `None`. Un controllo non riuscito vale "in uso": nel dubbio non si spegne.
fn busy() -> Option<String> {
    if let Some(p) = crate::tools::processes().into_iter().find(|p| client(p)) {
        return Some(p);
    }
    let Some(list) = wsl(&["--list", "--running", "--quiet"]) else { return Some("wsl.exe non risponde".into()) };
    for d in list.lines().map(str::trim).filter(|d| !d.is_empty()) {
        match wsl(&["-d", d, "-u", "root", "--exec", "sh", "-c", "cat /proc/[0-9]*/comm"]) {
            Some(s) if s.trim().is_empty() => return Some(format!("{d}: controllo non riuscito")),
            Some(s) => {
                if let Some(p) = s.lines().map(str::trim).find(|p| !p.is_empty() && !resident(p)) {
                    return Some(format!("{d}: {p}"));
                }
            }
            None => return Some(format!("{d} non risponde")),
        }
    }
    None
}

#[derive(Debug, PartialEq)]
enum Step {
    Start,
    Wait,
    Stop,
}

/// `since`: da quanto e' a riposo. Una nota piu' vecchia di un giorno e' di un'altra accensione.
fn step(since: Option<Duration>, limit: u32) -> Step {
    match since {
        Some(d) if d < Duration::from_secs(86_400) => if d >= Duration::from_secs(u64::from(limit) * 60) { Step::Stop } else { Step::Wait },
        _ => Step::Start,
    }
}

/// `--wsl-idle [--now]`: `--now` non aspetta i minuti, ma controlla lo stesso che non sia in uso.
pub fn idle(now: bool) -> Result<String, String> {
    let n = note();
    let limit = minutes();
    if !on() || (limit == 0 && !now) {
        let _ = std::fs::remove_file(&n);
        return Ok(if limit == 0 { "Spegnimento automatico di WSL disattivato.".into() } else { "WSL è già spento.".into() });
    }
    if let Some(why) = busy() {
        let _ = std::fs::remove_file(&n);
        return Ok(format!("WSL è in uso ({why})."));
    }
    let since = std::fs::metadata(&n).and_then(|m| m.modified()).ok().and_then(|t| SystemTime::now().duration_since(t).ok());
    match if now { Step::Stop } else { step(since, limit) } {
        Step::Start => {
            let _ = std::fs::create_dir_all(n.parent().unwrap());
            std::fs::write(&n, "").map_err(|e| e.to_string())?;
            Ok(format!("WSL è a riposo: si spegne fra {limit} minuti."))
        }
        Step::Wait => Ok("WSL è a riposo.".into()),
        Step::Stop => shutdown(),
    }
}

pub fn shutdown() -> Result<String, String> {
    let _ = std::fs::remove_file(note());
    if !on() {
        return Ok("WSL è già spento.".into());
    }
    wsl(&["--shutdown"]).map(|_| "WSL spento: la sua memoria è tornata a Windows.".into()).ok_or_else(|| "wsl.exe non risponde".to_string())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn stops_only_after_the_limit() {
        let m = |m: u64| Some(Duration::from_secs(m * 60));
        assert_eq!(step(None, 15), Step::Start);
        assert_eq!(step(m(5), 15), Step::Wait);
        assert_eq!(step(m(15), 15), Step::Stop);
        assert_eq!(step(m(3000), 15), Step::Start);
    }

    #[test]
    fn who_uses_it() {
        assert!(client("WSL.exe"));
        assert!(!client("wslservice.exe") && !client("wslhost.exe") && !client("msrdc.exe") && !client("vmmemWSL"));
        for quiet in ["init(CachyWin-U", "Relay(10)", "dockerd", "systemd-journal"] {
            assert!(resident(quiet), "{quiet}");
        }
        for work in ["containerd-shim", "postgres", "node", "bash", "runc", "conmon"] {
            assert!(!resident(work), "{work}");
        }
    }
}
