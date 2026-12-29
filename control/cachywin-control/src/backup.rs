//! Backup a due livelli e App Store a richiesta. Il lavoro lo fanno CachyWin-Backup.ps1 e CachyWin-AppStore.ps1;
//! qui si leggono i loro file di stato e si lanciano (docs/BACKUP.md).
use crate::actions::exec_silent;
use serde::{Deserialize, Serialize};
use std::path::Path;
use std::process::Command;

const STATE: &str = r"C:\ProgramData\CachyWin\backup-last.json";
const CATALOG: &str = r"C:\Program Files\CachyWin\appstore-catalog.json";
const APPS: &str = r"C:\ProgramData\CachyWin\apps";
const SCRIPT: &str = r"C:\Program Files\CachyWin\CachyWin-Backup.ps1";
const WEBLINK: &str = r"C:\Program Files\CachyWin\CachyWin-WebLink.ps1";
const STORE: &str = r"C:\Program Files\CachyWin\CachyWin-AppStore.ps1";

#[derive(Clone, Debug, Default, Deserialize, Serialize)]
#[serde(rename_all = "camelCase", default)]
pub struct Level {
    pub tool: String,
    pub installed: bool,
    pub configured: bool,
    pub destination: String,
    pub free_gb: Option<f64>,
    /// ISO 8601, vuoto se mai eseguito
    pub last_run: String,
    /// ok | warning | failed | "" (mai)
    pub last_status: String,
    pub last_error: String,
    pub age_days: Option<f64>,
    pub max_age_days: f64,
}

#[derive(Clone, Debug, Default, Deserialize, Serialize)]
#[serde(default)]
pub struct BackupInfo {
    pub at: String,
    pub image: Level,
    pub files: Level,
}

#[derive(Clone, Debug, Default, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct CatalogItem {
    pub id: String,
    pub name: String,
    pub version: String,
    pub doc_only: bool,
    pub builtin: bool,
    /// v46: app installata per-utente (es. Heronite in %LOCALAPPDATA%): esclusa dal controllo
    /// "App incluse" di macchina perche' come SYSTEM/QGA non si vede nel profilo dell'utente.
    #[serde(default, rename = "perUser")]
    pub per_user: bool,
    pub category: String,
    detect: Vec<String>,
    /// exe | msi | msix | zip | file | archive; vedi CachyWin-AppStore.ps1
    install: String,
    target: String,
    #[serde(skip)]
    pub installed: bool,
    #[serde(skip)]
    pub outdated: bool,
}

#[derive(Default, Deserialize)]
struct Catalog {
    #[serde(default)]
    apps: Vec<CatalogItem>,
}

impl CatalogItem {
    /// Le app copiate da uno zip non compaiono in Impostazioni, App: si tolgono da qui.
    pub fn removable(&self) -> bool {
        matches!(self.install.as_str(), "zip" | "file" | "archive")
    }
}

fn read<T: for<'a> Deserialize<'a>>(p: &str) -> Option<T> {
    let s = std::fs::read_to_string(p).ok()?;
    serde_json::from_str(s.trim_start_matches('\u{feff}')).ok()
}

impl Level {
    fn age(&self) -> Option<f64> {
        self.age_days
    }
    fn stale(&self) -> bool {
        self.max_age_days > 0.0 && self.age().map_or(true, |a| a > self.max_age_days)
    }
    pub fn problem(&self) -> bool {
        self.configured && (self.last_status == "failed" || self.stale())
    }
    pub fn badge(&self) -> &'static str {
        match () {
            _ if self.problem() => "Da controllare",
            _ if self.configured => "Attivo",
            _ if self.installed => "Da configurare",
            _ => "Non installato",
        }
    }
    pub fn summary(&self) -> String {
        if !self.configured {
            return if self.installed { format!("{} da configurare", self.tool) } else { "non configurato".into() };
        }
        let free = self.free_gb.map(|g| format!(", {g:.0} GB liberi")).unwrap_or_default();
        match self.age() {
            None => format!("mai eseguito -> {}{free}", self.destination),
            Some(a) => {
                let ago = if a < 1.0 { "oggi".to_string() } else { format!("{a:.0} giorni fa") };
                let err = if self.last_error.is_empty() { String::new() } else { format!(" ({})", self.last_error) };
                format!("{} {ago}{err} -> {}{free}", self.last_status, self.destination)
            }
        }
    }
}

impl BackupInfo {
    pub fn needs_attention(&self) -> bool {
        self.image.problem() || self.files.problem()
    }
}

/// Stato salvato dallo script; l'eta' si ricalcola qui, cosi' un backup fermo si vede anche se lo script non gira piu'.
pub fn read_info() -> BackupInfo {
    let mut b: BackupInfo = read(STATE).unwrap_or_default();
    for l in [&mut b.image, &mut b.files] {
        l.age_days = age_days(&l.last_run);
    }
    b
}

fn age_days(iso: &str) -> Option<f64> {
    let n: Vec<i64> = iso.get(..19)?.split(['-', 'T', ':']).map(|x| x.parse().ok()).collect::<Option<_>>()?;
    let [y, m, d, h, mi, s] = n[..] else { return None };
    let t = unsafe {
        let mut t = std::mem::zeroed();
        windows_sys::Win32::System::SystemInformation::GetLocalTime(&mut t);
        t
    };
    let secs = |y: i64, m: i64, d: i64, h: i64, mi: i64, s: i64| {
        // giorni dal calendario civile (Howard Hinnant)
        let y = if m <= 2 { y - 1 } else { y };
        let era = y.div_euclid(400);
        let yoe = y - era * 400;
        let doy = (153 * (if m > 2 { m - 3 } else { m + 9 }) + 2) / 5 + d - 1;
        (era * 146097 + yoe * 365 + yoe / 4 - yoe / 100 + doy) * 86400 + h * 3600 + mi * 60 + s
    };
    let now = secs(t.wYear.into(), t.wMonth.into(), t.wDay.into(), t.wHour.into(), t.wMinute.into(), t.wSecond.into());
    Some(((now - secs(y, m, d, h, mi, s)) as f64 / 86400.0).max(0.0))
}

fn expand(p: &str) -> String {
    let mut s = p.to_string();
    for v in ["LOCALAPPDATA", "APPDATA", "ProgramFiles", "ProgramFiles(x86)"] {
        if let Ok(x) = std::env::var(v) {
            s = s.replace(&format!("%{v}%"), &x);
        }
    }
    s
}

pub fn catalog() -> Vec<CatalogItem> {
    let mut v = read::<Catalog>(CATALOG).unwrap_or_default().apps;
    for c in &mut v {
        c.installed = c.detect.iter().any(|p| Path::new(&expand(p)).exists());
        // come Test-Current nello script: senza nota, un'app con un suo installer si considera a posto
        let note = if c.removable() { Path::new(&expand(&c.target)).join(format!("{}.version", c.id)) } else { Path::new(APPS).join(format!("{}.version", c.id)) };
        let v = std::fs::read_to_string(note).unwrap_or_default();
        c.outdated = c.installed && v.trim() != c.version && (c.removable() || !v.trim().is_empty());
    }
    v
}

pub fn script(file: &str, args: &[&str]) -> Result<String, String> {
    if !Path::new(file).is_file() {
        return Err(format!("{file} non trovato"));
    }
    let mut a = vec!["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", file];
    a.extend(args);
    // l'ultima riga e' il riassunto per l'utente
    let last = |s: String| s.lines().rev().find(|l| !l.trim().is_empty()).unwrap_or("").trim().to_string();
    exec_silent("powershell.exe", &a).map(last).map_err(last)
}

pub fn run(action: &str) -> Result<String, String> {
    script(SCRIPT, &[action])
}

pub fn store(action: &str, id: &str) -> Result<String, String> {
    script(STORE, &[action, id][..if id.is_empty() { 1 } else { 2 }])
}

/// Backrest vive in un processo a parte, cosi' resta acceso anche chiudendo questa finestra.
pub fn backrest(action: &str) -> Result<String, String> {
    if action == "--backrest" && !crate::backrest::installed() {
        return Err("Backrest non e' installato: premere Configura o Installa qui sotto.".into());
    }
    let me = std::env::current_exe().map_err(|e| e.to_string())?;
    Command::new(me).arg(action).spawn().map_err(|e| e.to_string())?;
    Ok(if action == "--backrest" { format!("Backrest si apre nel browser ({}). Si spegne da solo dopo 15 minuti senza uso, mai durante un lavoro.", crate::backrest::URL) } else { "Backrest si spegne appena non ha lavori in corso.".into() })
}

pub fn web_link() -> Result<String, String> {
    script(WEBLINK, &[]).map(|_| "Finestra dei collegamenti chiusa.".into())
}

/// Le procedure guidate chiedono destinazione e password: finestra di console visibile.
pub fn open_guided(action: &str) -> Result<String, String> {
    Command::new(r"C:\Windows\System32\conhost.exe")
        .args(["powershell.exe", "-NoLogo", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", SCRIPT, action, "-Pause"])
        .spawn()
        .map(|_| "Procedura guidata aperta in una finestra a parte.".into())
        .map_err(|e| e.to_string())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_a_configured_backup_can_be_late() {
        let mut l = Level { max_age_days: 3.0, ..Default::default() };
        assert!(!l.problem());
        l.configured = true;
        assert!(l.problem()); // configurato e mai eseguito
        l.age_days = Some(1.0);
        l.last_status = "ok".into();
        assert!(!l.problem());
        l.age_days = Some(4.0);
        assert!(l.problem());
        l.age_days = Some(1.0);
        l.last_status = "failed".into();
        assert!(l.problem());
    }

    #[test]
    fn ages() {
        assert!(age_days("2020-02-29T00:00:00").unwrap() > 2000.0);
        assert!(age_days("").is_none() && age_days("ieri").is_none());
    }
}
