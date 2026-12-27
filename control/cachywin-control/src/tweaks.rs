//! Ottimizzazioni e servizi di Orbit: una tabella sola per finestra, riga di comando e annullamento.
//! Ogni voce dice cosa fa, com'e' adesso e qual e' il valore di CachyWin; ogni modifica si annota e si puo' annullare.
use crate::actions::{self, exec_silent};
use serde::{Deserialize, Serialize};
use std::path::{Path, PathBuf};
use winreg::enums::*;
use winreg::{RegKey, RegValue, HKEY};

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Page {
    Tuning,
    Services,
    Look,
}

pub enum Kind {
    /// DWORD: per ogni opzione il valore scritto; `None` toglie la voce.
    Dword(HKEY, &'static str, &'static str, &'static [Option<u32>]),
    /// Servizio di Windows; opzioni: auto, start, manual, disable
    Service(&'static str),
    Custom(fn() -> String, fn(&str) -> Result<String, String>),
}

pub struct Tweak {
    pub id: &'static str,
    pub page: Page,
    pub title: &'static str,
    pub desc: &'static str,
    /// (valore, etichetta); il primo e' quello di CachyWin
    pub options: &'static [(&'static str, &'static str)],
    pub admin: bool,
    kind: Kind,
}

const ON_OFF: &[(&str, &str)] = &[("on", "Attivo"), ("off", "Spento")];
const OFF_ON: &[(&str, &str)] = &[("off", "Spento"), ("on", "Attivo")];
const ADV: &str = r"Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced";

#[rustfmt::skip]
pub const TWEAKS: &[Tweak] = &[
    Tweak { id: "power", page: Page::Tuning, admin: true, title: "Profilo energetico", desc: "Automatico: prestazioni massime con la corrente, bilanciato a batteria.",
        options: &[("auto", "Automatico"), ("ultimate", "Sempre massimo"), ("balanced", "Sempre bilanciato")],
        kind: Kind::Custom(|| actions::load_config().power_mode, actions::set_power_mode) },
    Tweak { id: "smarttrim", page: Page::Tuning, admin: true, title: "Recupero della memoria", desc: "Comprime la memoria delle app ferme in background (SmartTrim).",
        options: ON_OFF, kind: Kind::Custom(|| on(actions::load_config().smart_trim_enabled), |v| actions::toggle_smart_trim(v == "on")) },
    Tweak { id: "ecoqos", page: Page::Tuning, admin: true, title: "Programmi secondari a basso consumo", desc: "Aggiornamenti e attività di servizio girano sui core lenti (EcoQoS).",
        options: ON_OFF, kind: Kind::Custom(|| on(actions::load_config().eco_qos_enabled), |v| actions::toggle_eco_qos(v == "on")) },
    Tweak { id: "hypervisor", page: Page::Tuning, admin: true, title: "Hypervisor", desc: "Serve a WSL2, Docker e Hyper-V. Spento, alcuni giochi guadagnano qualcosa. Dopo il riavvio.",
        options: ON_OFF, kind: Kind::Custom(hypervisor, |v| actions::toggle_hypervisor(v == "on")) },
    Tweak { id: "taskmgr", page: Page::Tuning, admin: true, title: "Gestore delle attività", desc: "Cosa si apre con Ctrl+Maiusc+Esc.",
        options: &[("argus", "Argus"), ("windows", "Windows")], kind: Kind::Custom(taskmgr, |v| actions::toggle_argus_taskmgr(v == "argus")) },
    Tweak { id: "hags", page: Page::Tuning, admin: true, title: "Pianificazione GPU hardware", desc: "La scheda video gestisce da sola la sua memoria (HAGS). Dopo il riavvio.",
        options: ON_OFF, kind: Kind::Dword(HKEY_LOCAL_MACHINE, r"SYSTEM\CurrentControlSet\Control\GraphicsDrivers", "HwSchMode", &[Some(2), Some(1)]) },
    Tweak { id: "mpo", page: Page::Tuning, admin: true, title: "Piani video sovrapposti", desc: "Da spegnere solo se lo schermo sfarfalla o scatta (MPO). Dopo il riavvio.",
        options: ON_OFF, kind: Kind::Dword(HKEY_LOCAL_MACHINE, r"SOFTWARE\Microsoft\Windows\Dwm", "OverlayTestMode", &[None, Some(5)]) },
    Tweak { id: "ipv6", page: Page::Tuning, admin: true, title: "IPv6", desc: "Alcuni operatori e Docker lo usano: conviene lasciarlo attivo.",
        options: ON_OFF, kind: Kind::Custom(ipv6, |v| actions::toggle_ipv6(v == "on")) },
    Tweak { id: "push", page: Page::Tuning, admin: true, title: "Notifiche push dal cloud", desc: "Servizio WpnUserService: serve solo alle app dello Store che ricevono avvisi. Dopo il riavvio.",
        options: OFF_ON, kind: Kind::Dword(HKEY_LOCAL_MACHINE, r"SYSTEM\CurrentControlSet\Services\WpnUserService", "Start", &[Some(4), Some(3)]) },
    Tweak { id: "mouse", page: Page::Tuning, admin: false, title: "Accelerazione del mouse", desc: "Spenta, il puntatore si muove quanto la mano. Dal prossimo accesso.",
        options: OFF_ON, kind: Kind::Custom(mouse, set_mouse) },
    Tweak { id: "extensions", page: Page::Tuning, admin: false, title: "Estensioni dei file", desc: "Mostra .exe, .pdf e le altre: aiuta a riconoscere i file ingannevoli.",
        options: &[("on", "Visibili"), ("off", "Nascoste")], kind: Kind::Dword(HKEY_CURRENT_USER, ADV, "HideFileExt", &[Some(0), Some(1)]) },
    Tweak { id: "hidden", page: Page::Tuning, admin: false, title: "File nascosti", desc: "Nelle finestre di Esplora file e di apertura dei programmi.",
        options: &[("on", "Visibili"), ("off", "Nascosti")], kind: Kind::Dword(HKEY_CURRENT_USER, ADV, "Hidden", &[Some(1), Some(2)]) },

    Tweak { id: "shell", page: Page::Look, admin: true, title: "Barra e scrivania", desc: "Smooth da solo è il più leggero. Con Explorer servono circa 160 MB in più. Dal prossimo accesso.",
        options: &[("hybrid", "Smooth"), ("explore", "Smooth con Explorer"), ("rollback", "Explorer classico")], kind: Kind::Custom(shell, set_shell) },
    Tweak { id: "transparency", page: Page::Look, admin: false, title: "Trasparenza delle finestre", desc: "Effetto vetro di Windows. Ogni tema la imposta da sé.",
        options: ON_OFF, kind: Kind::Dword(HKEY_CURRENT_USER, r"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "EnableTransparency", &[Some(1), Some(0)]) },

    Tweak { id: "printer", page: Page::Services, admin: true, title: "Stampa", desc: "Servizio Spooler. Su richiesta parte quando si stampa; disattivato non si stampa più.",
        options: &[("auto", "Sempre"), ("manual", "Su richiesta"), ("disable", "Disattivato")], kind: Kind::Service("Spooler") },
    Tweak { id: "bluetooth", page: Page::Services, admin: true, title: "Bluetooth", desc: "Su richiesta parte quando si collega un dispositivo.",
        options: &[("manual", "Su richiesta"), ("disable", "Disattivato")], kind: Kind::Service("bthserv") },
    Tweak { id: "smb", page: Page::Services, admin: true, title: "Condivisione di cartelle", desc: "Per mostrare le cartelle di questo PC in rete. Per aprire quelle degli altri non serve.",
        options: &[("manual", "Su richiesta"), ("disable", "Disattivato")], kind: Kind::Service("LanmanServer") },
    Tweak { id: "hyperv", page: Page::Services, admin: true, title: "Hyper-V", desc: "Da accendere prima di usare le macchine virtuali di Hyper-V. WSL2 e Docker non ne hanno bisogno.",
        options: &[("manual", "Su richiesta"), ("start", "Acceso")], kind: Kind::Service("vmms") },
    Tweak { id: "wslidle", page: Page::Services, admin: false, title: "Spegni WSL quando non serve", desc: "Senza container, terminali o programmi Linux aperti, WSL si spegne da solo e libera circa 1 GB. Riparte al primo uso.",
        options: &[("15", "Dopo 15 minuti"), ("60", "Dopo un'ora"), ("off", "Mai")], kind: Kind::Dword(HKEY_CURRENT_USER, crate::wsl::KEY, crate::wsl::VALUE, &[None, Some(60), Some(0)]) },
    Tweak { id: "syncthing", page: Page::Services, admin: false, title: "Syncthing", desc: "Tiene uguali le cartelle fra i tuoi dispositivi. Acceso, parte con l'accesso e si gestisce dal suo pannello web.",
        options: OFF_ON, kind: Kind::Custom(syncthing, set_syncthing) },
];

fn on(b: bool) -> String {
    if b { "on" } else { "off" }.into()
}

fn key(root: HKEY, path: &str) -> Option<RegKey> {
    RegKey::predef(root).open_subkey_with_flags(path, KEY_READ).ok()
}

fn hypervisor() -> String {
    // senza privilegi bcdedit non risponde: si guarda se l'hypervisor sta girando
    match exec_silent("bcdedit.exe", &["/enum", "{current}"]) {
        Ok(s) => on(!s.to_ascii_lowercase().lines().any(|l| l.starts_with("hypervisorlaunchtype") && l.trim_end().ends_with("off"))),
        Err(_) => on(service_running("HvHost")),
    }
}

fn taskmgr() -> String {
    let k = key(HKEY_LOCAL_MACHINE, r"SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\taskmgr.exe");
    let d = k.and_then(|k| k.get_value::<String, _>("Debugger").ok()).unwrap_or_default().to_ascii_lowercase();
    if d.contains("argus") { "argus" } else { "windows" }.into()
}

fn ipv6() -> String {
    // spento: una scheda che ha IPv4 non ha piu' IPv6 (i tunnel virtuali di Windows restano sempre collegati)
    let bind = |s: &str| key(HKEY_LOCAL_MACHINE, &format!(r"SYSTEM\CurrentControlSet\Services\{s}\Linkage")).and_then(|k| k.get_value::<Vec<String>, _>("Bind").ok()).unwrap_or_default();
    let v6 = bind("Tcpip6");
    on(bind("Tcpip").iter().all(|x| v6.contains(x)))
}

fn mouse() -> String {
    on(key(HKEY_CURRENT_USER, r"Control Panel\Mouse").and_then(|k| k.get_value::<String, _>("MouseSpeed").ok()).is_some_and(|v| v != "0"))
}

fn set_mouse(v: &str) -> Result<String, String> {
    let (k, _) = RegKey::predef(HKEY_CURRENT_USER).create_subkey(r"Control Panel\Mouse").map_err(|e| e.to_string())?;
    let vals = if v == "on" { ["1", "6", "10"] } else { ["0", "0", "0"] };
    for (n, x) in ["MouseSpeed", "MouseThreshold1", "MouseThreshold2"].iter().zip(vals) {
        k.set_value(n, &x).map_err(|e| e.to_string())?;
    }
    Ok("Accelerazione del mouse aggiornata: vale dal prossimo accesso.".into())
}

fn shell() -> String {
    let has = |path: &str, name: &str, what: &str| key(HKEY_CURRENT_USER, path).and_then(|k| k.get_value::<String, _>(name).ok()).is_some_and(|v| v.to_ascii_lowercase().contains(what));
    if has(r"Software\Microsoft\Windows NT\CurrentVersion\Winlogon", "Shell", "cachywin-shell.exe") {
        "hybrid"
    } else if has(r"Software\Microsoft\Windows\CurrentVersion\Run", "Smooth", "smooth.exe") {
        "explore"
    } else {
        "rollback"
    }
    .into()
}

fn set_shell(v: &str) -> Result<String, String> {
    crate::backup::script(r"C:\Program Files\CachyWin\CachyWin-Smooth.ps1", &["-Mode", v])
}

pub const SYNCTHING: &str = r"C:\Program Files\Syncthing\syncthing.exe";
const SYNC_TASK: &str = "CachyWin-Syncthing";

fn syncthing() -> String {
    on(exec_silent("schtasks.exe", &["/Query", "/TN", SYNC_TASK]).is_ok())
}

/// Un'attivita' dell'utente, senza privilegi: la sua configurazione sta nel profilo, non in quello di sistema.
fn set_syncthing(v: &str) -> Result<String, String> {
    if v == "off" {
        let ps = format!("Unregister-ScheduledTask '{SYNC_TASK}' -Confirm:$false -EA SilentlyContinue; Get-Process syncthing -EA SilentlyContinue | Stop-Process -Force");
        exec_silent("powershell.exe", &["-NoProfile", "-Command", &ps])?;
        return Ok("Syncthing spento. La configurazione resta.".into());
    }
    if !Path::new(SYNCTHING).is_file() {
        return Err("Syncthing non è installato: Orbit, Aggiornamenti, Ripristina.".into());
    }
    let ps = format!(
        r#"$ErrorActionPreference='Stop'
$me = [Security.Principal.WindowsIdentity]::GetCurrent().Name
$a = New-ScheduledTaskAction -Execute '{SYNCTHING}' -Argument 'serve --no-browser --no-console --no-upgrade'
$t = New-ScheduledTaskTrigger -AtLogOn -User $me
$s = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew -Hidden
$p = New-ScheduledTaskPrincipal -UserId $me -LogonType Interactive -RunLevel Limited
Register-ScheduledTask -TaskName '{SYNC_TASK}' -Action $a -Trigger $t -Settings $s -Principal $p -Description 'Orbit: Syncthing con l''accesso' -Force | Out-Null
Start-ScheduledTask -TaskName '{SYNC_TASK}'"#
    );
    exec_silent("powershell.exe", &["-NoProfile", "-Command", &ps]).map(|_| "Syncthing acceso: il pannello è su http://127.0.0.1:8384".into())
}

pub fn service_running(name: &str) -> bool {
    exec_silent("sc.exe", &["query", name]).is_ok_and(|s| s.contains("RUNNING"))
}

fn read_service(name: &str) -> String {
    match key(HKEY_LOCAL_MACHINE, &format!(r"SYSTEM\CurrentControlSet\Services\{name}")).and_then(|k| k.get_value::<u32, _>("Start").ok()) {
        None => "missing",
        Some(2) => "auto",
        Some(4) => "disable",
        _ if service_running(name) => "start",
        _ => "manual",
    }
    .into()
}

pub fn find(id: &str) -> Option<&'static Tweak> {
    TWEAKS.iter().find(|t| t.id == id)
}

impl Tweak {
    pub fn default(&self) -> &'static str {
        self.options[0].0
    }
    pub fn read(&self) -> String {
        match self.kind {
            Kind::Custom(read, _) => read(),
            Kind::Service(n) => {
                let s = read_service(n);
                // "acceso" e "su richiesta" sono lo stesso avvio: se la voce non li distingue conta il piu' vicino
                if self.options.iter().any(|o| o.0 == s) { s } else if s == "start" || s == "auto" { self.options.iter().find(|o| matches!(o.0, "start" | "manual")).map_or(s, |o| o.0.into()) } else { s }
            }
            Kind::Dword(root, path, name, vals) => {
                let now = key(root, path).and_then(|k| k.get_value::<u32, _>(name).ok());
                let i = vals.iter().position(|v| *v == now).or_else(|| if now.is_none() { None } else { vals.iter().position(|v| v.is_none()) });
                i.map_or_else(|| "?".into(), |i| self.options[i].0.into())
            }
        }
    }
    pub fn label(&self, value: &str) -> String {
        match value {
            "missing" => "Non presente".into(),
            "?" => "Valore di Windows".into(),
            v => self.options.iter().find(|o| o.0 == v).map_or_else(|| v.to_string(), |o| o.1.to_string()),
        }
    }
    fn write(&self, value: &str) -> Result<String, String> {
        let i = self.options.iter().position(|o| o.0 == value).ok_or_else(|| format!("valore '{value}' non valido per {}: {}", self.id, self.options.iter().map(|o| o.0).collect::<Vec<_>>().join(", ")))?;
        match self.kind {
            Kind::Custom(_, apply) => apply(value),
            Kind::Service(n) => actions::toggle_service(n, value),
            Kind::Dword(root, path, name, vals) => {
                let denied = |e: std::io::Error| if e.kind() == std::io::ErrorKind::PermissionDenied { "serve 'Riavvia come amministratore'".to_string() } else { e.to_string() };
                let (k, _) = RegKey::predef(root).create_subkey(path).map_err(denied)?;
                match vals[i] {
                    Some(v) => k.set_value(name, &v).map_err(denied)?,
                    None => match k.delete_value(name) {
                        Err(e) if e.kind() != std::io::ErrorKind::NotFound => return Err(denied(e)),
                        _ => {}
                    },
                }
                Ok(format!("{}: {}.", self.title, self.options[i].1.to_lowercase()))
            }
        }
    }
}

// ---- annullamento ------------------------------------------------------------------------------------------------

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq)]
pub struct Change {
    pub id: String,
    pub from: String,
    pub to: String,
}

pub fn data_dir() -> PathBuf {
    PathBuf::from(std::env::var_os("LOCALAPPDATA").unwrap_or_default()).join("CachyWin")
}

fn journal() -> PathBuf {
    data_dir().join("orbit-changes.json")
}

pub fn history() -> Vec<Change> {
    std::fs::read_to_string(journal()).ok().and_then(|s| serde_json::from_str(&s).ok()).unwrap_or_default()
}

fn save_history(h: &[Change]) {
    let _ = std::fs::create_dir_all(data_dir());
    let _ = std::fs::write(journal(), serde_json::to_string_pretty(&h[h.len().saturating_sub(50)..]).unwrap_or_default());
}

pub fn apply(id: &str, value: &str) -> Result<String, String> {
    let t = find(id).ok_or_else(|| format!("'{id}' non esiste"))?;
    let from = t.read();
    let msg = t.write(value)?;
    // si puo' annullare solo verso un valore che la tabella conosce
    if from != value && t.options.iter().any(|o| o.0 == from) {
        let mut h = history();
        h.push(Change { id: id.into(), from, to: value.into() });
        save_history(&h);
    }
    Ok(msg)
}

pub fn undo() -> Result<String, String> {
    let mut h = history();
    let c = h.pop().ok_or("Niente da annullare.")?;
    let t = find(&c.id).ok_or("la modifica riguarda una voce che non esiste più")?;
    t.write(&c.from)?;
    save_history(&h);
    Ok(format!("{}: di nuovo {}.", t.title, t.label(&c.from).to_lowercase()))
}

// ---- programmi all'accesso ---------------------------------------------------------------------------------------

#[derive(Clone, Debug, PartialEq)]
pub struct Autostart {
    pub name: String,
    pub command: String,
    pub machine: bool,
    pub enabled: bool,
    approved: &'static str,
}

const CV: &str = r"Software\Microsoft\Windows\CurrentVersion";

/// Le voci di Impostazioni, App, Avvio: chiavi Run e cartelle Esecuzione automatica.
pub fn autostart() -> Vec<Autostart> {
    let mut v = vec![];
    let approved = |root: HKEY, sub: &str, name: &str| {
        key(root, &format!(r"{CV}\Explorer\StartupApproved\{sub}")).and_then(|k| k.get_raw_value(name).ok()).is_some_and(|r| r.bytes.first().is_some_and(|b| b & 1 == 1))
    };
    for (root, path, sub) in [
        (HKEY_CURRENT_USER, format!(r"{CV}\Run"), "Run"),
        (HKEY_LOCAL_MACHINE, format!(r"{CV}\Run"), "Run"),
        (HKEY_LOCAL_MACHINE, r"SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run".into(), "Run32"),
    ] {
        let Some(k) = key(root, &path) else { continue };
        for (name, _) in k.enum_values().flatten() {
            let command: String = k.get_value(&name).unwrap_or_default();
            if !command.is_empty() {
                v.push(Autostart { enabled: !approved(root, sub, &name), name, command, machine: root == HKEY_LOCAL_MACHINE, approved: sub });
            }
        }
    }
    for (var, machine) in [("APPDATA", false), ("ProgramData", true)] {
        let d = PathBuf::from(std::env::var_os(var).unwrap_or_default()).join(r"Microsoft\Windows\Start Menu\Programs\Startup");
        for f in std::fs::read_dir(d).into_iter().flatten().flatten() {
            let name = f.file_name().to_string_lossy().into_owned();
            if !name.eq_ignore_ascii_case("desktop.ini") {
                let root = if machine { HKEY_LOCAL_MACHINE } else { HKEY_CURRENT_USER };
                v.push(Autostart { enabled: !approved(root, "StartupFolder", &name), command: f.path().to_string_lossy().into_owned(), name, machine, approved: "StartupFolder" });
            }
        }
    }
    v
}

pub fn set_autostart(a: &Autostart, enable: bool) -> Result<String, String> {
    let root = if a.machine { HKEY_LOCAL_MACHINE } else { HKEY_CURRENT_USER };
    let (k, _) = RegKey::predef(root).create_subkey(format!(r"{CV}\Explorer\StartupApproved\{}", a.approved)).map_err(|_| "serve 'Riavvia come amministratore'")?;
    let mut bytes = vec![0u8; 12];
    bytes[0] = if enable { 2 } else { 3 };
    k.set_raw_value(&a.name, &RegValue { vtype: REG_BINARY, bytes }).map_err(|e| e.to_string())?;
    Ok(format!("{} {} con l'accesso.", a.name, if enable { "parte" } else { "non parte più" }))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn table_is_consistent() {
        let mut ids = std::collections::HashSet::new();
        for t in TWEAKS {
            assert!(ids.insert(t.id) && t.options.len() >= 2 && t.desc.ends_with('.'), "{}", t.id);
            if let Kind::Dword(_, _, _, v) = t.kind {
                assert_eq!(v.len(), t.options.len(), "{}", t.id);
            }
            assert!(t.write("inesistente").is_err());
        }
        assert!(find("power").is_some() && find("x").is_none() && apply("x", "on").is_err());
    }
}
