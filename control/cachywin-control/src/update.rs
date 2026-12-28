//! Updater dei componenti CachyWin (docs/UPDATES.md).
//!
//! La fiducia viene solo dalla firma Ed25519 staccata (`update-manifest.sig`, hex) sul manifest: trasporto, mirror e
//! cartelle locali non sono fidati. Il manifest puo' solo sostituire file sotto `C:\Program Files\CachyWin`: niente
//! comandi arbitrari, e la parte licenza/OEM e' fuori portata per costruzione (`safe_target`).
//! Ogni applicazione salva prima i file originali e un journal in `updates-last.json`: se un passo fallisce si torna
//! indietro da soli, se il PC si spegne a meta' lo fa `--rollback-updates`.
use crate::actions::exec_silent;
use ed25519_dalek::{Signature, VerifyingKey};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::cmp::Ordering;
use std::collections::BTreeMap;
use std::fs;
use std::io::Read;
use std::path::{Component as PathPart, Path, PathBuf};

const PUBLIC_KEY: &str = "4f91b5652425610ea295b5ec553c1d6364c811a068584329f66460ff3acf6e88";
const RELEASES: &str = "https://github.com/daubog44/windows-linuxporn/releases/download";
const MANIFEST: &str = "update-manifest.json";
const SIGNATURE: &str = "update-manifest.sig";
const MAX_MANIFEST: u64 = 4 << 20;
const MAX_COMPONENT: u64 = 1 << 30;
const SCHEMA: u32 = 1;
pub const TASK: &str = "CachyWin-UpdateCheck";
/// Backup tenuti: l'ultimo (quello del rollback) e il precedente.
const KEEP_BACKUPS: usize = 2;

#[derive(Clone, Debug, Deserialize, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Manifest {
    pub schema_version: u32,
    pub channel: String,
    pub version: String,
    /// Cresce a ogni pubblicazione: un manifest vecchio, anche se firmato, viene rifiutato.
    pub sequence: u64,
    pub released_at: String,
    #[serde(default)]
    pub notes: String,
    pub components: Vec<Component>,
}

#[derive(Clone, Debug, Deserialize, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Component {
    pub id: String,
    #[serde(default)]
    pub name: String,
    pub version: String,
    /// exe | ps1 | file (un solo file), zip (cartella). Altri tipi (msi, ...) vengono mostrati ma non applicati.
    pub kind: String,
    pub url: String,
    pub sha256: String,
    pub size: u64,
    /// `{CachyWin}` o `{CachyWin}\nome.exe`
    pub target: String,
    /// Versione minima di Orbit che sa applicarlo.
    #[serde(default)]
    pub min_version: String,
    /// "", "restart-optimizer", "reapply-policy"
    #[serde(default)]
    pub post_action: String,
    /// Solo zip: contenuto esatto dell'archivio.
    #[serde(default)]
    pub files: Vec<FileHash>,
}

#[derive(Clone, Debug, Deserialize, Serialize, PartialEq)]
pub struct FileHash {
    pub path: String,
    pub sha256: String,
}

/// `components.json` spedito con la ISO: cosa e' installato in origine.
#[derive(Clone, Debug, Default, Deserialize, Serialize)]
pub struct Index {
    pub components: Vec<Installed>,
}

#[derive(Clone, Debug, Default, Deserialize, Serialize)]
pub struct Installed {
    pub id: String,
    pub version: String,
    pub files: Vec<FileHash>,
}

#[derive(Clone, Debug, Deserialize, Serialize)]
#[serde(rename_all = "camelCase", default)]
pub struct Config {
    pub channel: String,
    /// Vuoto = GitHub Releases. Altrimenti URL http(s), cartella o condivisione di rete.
    pub source: String,
    pub auto_apply: bool,
}

impl Default for Config {
    fn default() -> Self {
        Self { channel: "stable".into(), source: String::new(), auto_apply: false }
    }
}

#[derive(Clone, Debug, Default, Deserialize, Serialize)]
#[serde(rename_all = "camelCase", default)]
pub struct State {
    pub last_check: Option<Check>,
    pub last_apply: Option<Transaction>,
    pub max_sequence: BTreeMap<String, u64>,
    /// Componenti gia' aggiornati: prevalgono su components.json.
    pub installed: BTreeMap<String, Installed>,
}

#[derive(Clone, Debug, Default, Deserialize, Serialize)]
#[serde(rename_all = "camelCase", default)]
pub struct Check {
    pub at: String,
    pub ok: bool,
    pub channel: String,
    pub source: String,
    pub version: String,
    pub released_at: String,
    pub notes: String,
    pub error: String,
    pub components: Vec<Row>,
}

#[derive(Clone, Debug, Default, Deserialize, Serialize)]
pub struct Row {
    pub id: String,
    pub name: String,
    pub current: String,
    pub available: String,
    pub size: u64,
    /// up-to-date | update | modified | newer | blocked | unsupported
    pub status: String,
}

#[derive(Clone, Debug, Default, Deserialize, Serialize)]
#[serde(rename_all = "camelCase", default)]
pub struct Transaction {
    pub id: String,
    pub started_at: String,
    pub finished_at: String,
    /// applying | ok | failed | rolled-back
    pub status: String,
    pub version: String,
    pub error: String,
    pub components: Vec<String>,
    pub steps: Vec<Step>,
    pub previous: BTreeMap<String, Option<Installed>>,
}

#[derive(Clone, Debug, Default, Deserialize, Serialize)]
pub struct Step {
    pub target: String,
    /// Vuoto se il file prima non esisteva: il rollback lo cancella.
    pub backup: String,
}

/// Percorsi iniettabili, per provare tutto in una cartella temporanea.
pub struct Env {
    pub install: PathBuf,
    pub data: PathBuf,
    pub key: String,
    /// false nei test: niente ACL ne' azioni di sistema.
    pub live: bool,
}

impl Env {
    pub fn system() -> Self {
        Self {
            install: r"C:\Program Files\CachyWin".into(),
            data: r"C:\ProgramData\CachyWin\updates".into(),
            key: PUBLIC_KEY.into(),
            live: true,
        }
    }
    fn state_file(&self) -> PathBuf {
        self.data.join("updates-last.json")
    }
    fn config_file(&self) -> PathBuf {
        self.data.join("update-config.json")
    }
}

// ---- utilita' ---------------------------------------------------------------------------------------------------

fn hex(b: &[u8]) -> String {
    b.iter().map(|x| format!("{x:02x}")).collect()
}

fn unhex<const N: usize>(s: &str) -> Option<[u8; N]> {
    let s = s.trim();
    if s.len() != N * 2 || !s.is_ascii() {
        return None;
    }
    let mut out = [0u8; N];
    for (i, o) in out.iter_mut().enumerate() {
        *o = u8::from_str_radix(&s[i * 2..i * 2 + 2], 16).ok()?;
    }
    Some(out)
}

pub fn sha256_file(p: &Path) -> Option<String> {
    let mut f = fs::File::open(p).ok()?;
    let mut h = Sha256::new();
    let mut buf = vec![0u8; 1 << 16];
    loop {
        match f.read(&mut buf).ok()? {
            0 => return Some(hex(&h.finalize())),
            n => h.update(&buf[..n]),
        }
    }
}

/// Numeri separati da punto; un suffisso `-beta.1` vale meno della stessa versione senza suffisso.
pub fn cmp_versions(a: &str, b: &str) -> Ordering {
    fn split(v: &str) -> (Vec<u64>, &str) {
        let v = v.trim().trim_start_matches(['v', 'V']);
        let (core, pre) = v.split_once('-').unwrap_or((v, ""));
        let mut n: Vec<u64> = core.split('.').map(|x| x.parse().unwrap_or(0)).collect();
        while n.last() == Some(&0) {
            n.pop();
        }
        (n, pre)
    }
    let ((na, pa), (nb, pb)) = (split(a), split(b));
    na.cmp(&nb).then_with(|| match (pa.is_empty(), pb.is_empty()) {
        (true, true) => Ordering::Equal,
        (true, false) => Ordering::Greater,
        (false, true) => Ordering::Less,
        _ => {
            let (mut x, mut y) = (pa.split('.'), pb.split('.'));
            loop {
                match (x.next(), y.next()) {
                    (None, None) => return Ordering::Equal,
                    (None, _) => return Ordering::Less,
                    (_, None) => return Ordering::Greater,
                    (Some(l), Some(r)) => {
                        let o = match (l.parse::<u64>(), r.parse::<u64>()) {
                            (Ok(l), Ok(r)) => l.cmp(&r),
                            _ => l.cmp(r),
                        };
                        if o != Ordering::Equal {
                            return o;
                        }
                    }
                }
            }
        }
    })
}

/// Percorso relativo "normale": niente `..`, radici, unita', stream NTFS.
fn safe_rel(p: &str) -> Option<PathBuf> {
    if p.is_empty() || p.contains([':', '\0', '*', '?']) {
        return None;
    }
    let path = PathBuf::from(p.replace('/', "\\"));
    path.components().all(|c| matches!(c, PathPart::Normal(_))).then_some(path)
}

/// Solo dentro la cartella CachyWin; "" = la cartella stessa. Rifiuta anche tutto cio' che riguarda licenza/OEM.
fn safe_target(target: &str) -> Option<PathBuf> {
    let rest = target.strip_prefix("{CachyWin}")?.trim_start_matches(['\\', '/']);
    if rest.is_empty() {
        return Some(PathBuf::new());
    }
    safe_rel(rest).filter(|_| !touches_license(rest))
}

fn touches_license(s: &str) -> bool {
    s.to_ascii_lowercase()
        .split(|c: char| !c.is_ascii_alphanumeric())
        .any(|w| w.starts_with("oem") || w == "slmgr" || w == "sppsvc")
}

fn read_json<T: for<'a> Deserialize<'a>>(p: &Path) -> Option<T> {
    let s = fs::read_to_string(p).ok()?;
    serde_json::from_str(s.trim_start_matches('\u{feff}')).ok()
}

/// Scrittura atomica: file temporaneo accanto e rinomina.
fn write_json<T: Serialize>(p: &Path, v: &T) -> Result<(), String> {
    let tmp = p.with_extension("tmp");
    let s = serde_json::to_string_pretty(v).map_err(|e| e.to_string())?;
    fs::write(&tmp, s).and_then(|_| fs::rename(&tmp, p)).map_err(|e| format!("{}: {e}", p.display()))
}

pub fn now() -> String {
    use windows_sys::Win32::System::SystemInformation::GetLocalTime;
    let t = unsafe {
        let mut t = std::mem::zeroed();
        GetLocalTime(&mut t);
        t
    };
    format!("{:04}-{:02}-{:02}T{:02}:{:02}:{:02}", t.wYear, t.wMonth, t.wDay, t.wHour, t.wMinute, t.wSecond)
}

fn log(env: &Env, msg: &str) {
    use std::io::Write;
    if let Ok(mut f) = fs::OpenOptions::new().create(true).append(true).open(env.data.join("updates.log")) {
        let _ = writeln!(f, "[{}] {msg}", now());
    }
}

/// ProgramData e' scrivibile dagli utenti normali: senza ACL chiuse un file verificato potrebbe essere cambiato prima
/// di essere installato. Cartella di SYSTEM e Administrators, sola lettura per gli altri; mai attraverso una giunzione.
fn prepare_data(env: &Env) -> Result<(), String> {
    if let Ok(m) = fs::symlink_metadata(&env.data) {
        if m.file_type().is_symlink() || !m.is_dir() {
            return Err(format!("{} non e' una cartella normale: rimuoverla e riprovare", env.data.display()));
        }
    }
    fs::create_dir_all(&env.data).map_err(|e| format!("{}: {e} (serve Admin)", env.data.display()))?;
    if env.live {
        let d = env.data.to_string_lossy().into_owned();
        exec_silent("icacls.exe", &[&d, "/setowner", "*S-1-5-32-544", "/T", "/C", "/L", "/Q"])
            .and_then(|_| exec_silent("icacls.exe", &[&d, "/inheritance:r", "/grant:r", "*S-1-5-18:(OI)(CI)F", "*S-1-5-32-544:(OI)(CI)F", "*S-1-5-32-545:(OI)(CI)RX", "/Q"]))
            .map_err(|e| format!("ACL di {d}: {e} (serve Admin)"))?;
    }
    Ok(())
}

// ---- manifest ---------------------------------------------------------------------------------------------------

pub fn parse_manifest(body: &[u8], sig_hex: &str, key_hex: &str) -> Result<Manifest, String> {
    let key = unhex::<32>(key_hex).and_then(|k| VerifyingKey::from_bytes(&k).ok()).ok_or("chiave pubblica non valida")?;
    let sig = unhex::<64>(sig_hex).ok_or("firma del manifest malformata")?;
    key.verify_strict(body, &Signature::from_bytes(&sig)).map_err(|_| "firma del manifest NON valida")?;
    let m: Manifest = serde_json::from_slice(body).map_err(|e| format!("manifest: {e}"))?;
    if m.schema_version != SCHEMA {
        return Err(format!("schema {} non supportato: aggiornare Orbit", m.schema_version));
    }
    let mut ids = std::collections::HashSet::new();
    for c in &m.components {
        let bad = |why: &str| Err(format!("componente '{}' rifiutato: {why}", c.id));
        if safe_rel(&c.id).map_or(true, |p| p.components().count() != 1) || !ids.insert(c.id.to_ascii_lowercase()) {
            return bad("id non valido o ripetuto");
        }
        if touches_license(&c.id) || touches_license(&c.target) || c.files.iter().any(|f| touches_license(&f.path)) {
            return bad("la parte licenza/OEM non si aggiorna da qui");
        }
        if unhex::<32>(&c.sha256).is_none() || c.size == 0 || c.size > MAX_COMPONENT {
            return bad("hash o dimensione non validi");
        }
        if !applicable(c) {
            continue; // tipo futuro: solo mostrato
        }
        let Some(target) = safe_target(&c.target) else { return bad("destinazione fuori da {CachyWin}") };
        if c.kind == "zip" {
            if c.files.is_empty() || c.files.iter().any(|f| safe_rel(&f.path).is_none() || unhex::<32>(&f.sha256).is_none()) {
                return bad("elenco file non valido");
            }
        } else if target.as_os_str().is_empty() {
            return bad("manca il nome del file");
        }
    }
    Ok(m)
}

fn applicable(c: &Component) -> bool {
    matches!(c.kind.as_str(), "exe" | "ps1" | "file" | "zip")
}

/// File finali del componente, relativi alla cartella CachyWin.
fn outputs(c: &Component) -> Vec<FileHash> {
    let base = safe_target(&c.target).unwrap_or_default();
    if c.kind == "zip" {
        c.files
            .iter()
            .filter_map(|f| Some(FileHash { path: base.join(safe_rel(&f.path)?).to_string_lossy().into_owned(), sha256: f.sha256.to_ascii_lowercase() }))
            .collect()
    } else {
        vec![FileHash { path: base.to_string_lossy().into_owned(), sha256: c.sha256.to_ascii_lowercase() }]
    }
}

// ---- sorgenti ---------------------------------------------------------------------------------------------------

fn is_url(s: &str) -> bool {
    s.starts_with("https://") || s.starts_with("http://")
}

fn source_for(cfg: &Config) -> String {
    let s = cfg.source.trim().trim_end_matches(['/', '\\']);
    let s = s.strip_suffix(MANIFEST).unwrap_or(s).trim_end_matches(['/', '\\']);
    if s.is_empty() {
        format!("{RELEASES}/updates-{}", cfg.channel)
    } else {
        s.to_string()
    }
}

const ARIA2: &str = r"C:\Program Files\CachyWin\bin\aria2c.exe";

/// aria2c (multi-connessione, ripresa) per i file grossi se c'e', poi curl.exe di Windows come ripiego:
/// TLS e proxy di sistema, senza portarsi dietro uno stack TLS. Lo SHA-256 lo verifica comunque chi chiama.
fn fetch(from: &str, to: &Path, max: u64) -> Result<(), String> {
    let _ = fs::remove_file(to);
    if is_url(from) {
        let (max, to_s) = (max.to_string(), to.to_string_lossy().into_owned());
        // Per i binari dei componenti (> 256 KiB) aria2c scarica in parallelo; manifest/firma restano su curl.
        let aria_ok = max.parse::<u64>().unwrap_or(0) > 262_144
            && Path::new(ARIA2).is_file()
            && to.parent().zip(to.file_name()).is_some_and(|(d, n)| {
                exec_silent(ARIA2, &["-q", "-x4", "-s4", "-k1M", "--allow-overwrite=true", "--auto-file-renaming=false", "--check-certificate=true", "--connect-timeout=15", "--timeout=30", "--max-tries=2", "-d", &d.to_string_lossy(), "-o", &n.to_string_lossy(), "--", from]).is_ok()
            })
            && to.is_file();
        if !aria_ok {
            exec_silent(
                r"C:\Windows\System32\curl.exe",
                &["-q", "-fsSL", "--proto", "=http,https", "--retry", "2", "--connect-timeout", "15", "--speed-limit", "1000", "--speed-time", "30", "--max-filesize", &max, "-o", &to_s, "--", from],
            )
            .map_err(|e| format!("download {from}: {e}"))?;
        }
    } else {
        fs::copy(from, to).map_err(|e| format!("{from}: {e}"))?;
    }
    match fs::metadata(to) {
        Ok(m) if m.len() <= max => Ok(()),
        Ok(_) => Err(format!("{from}: piu' grande del previsto")),
        Err(e) => Err(format!("{from}: {e}")),
    }
}

fn join_source(src: &str, name: &str) -> String {
    format!("{src}{}{name}", if is_url(src) { "/" } else { "\\" })
}

/// Con una sorgente scelta dall'utente (mirror o cartella) il file si cerca prima li', poi all'URL del manifest.
fn fetch_component(cfg: &Config, c: &Component, to: &Path) -> Result<(), String> {
    let name = c.url.rsplit('/').next().unwrap_or("");
    let mut places = Vec::new();
    if (!cfg.source.trim().is_empty() || !is_url(&c.url)) && safe_rel(name).is_some() {
        places.push(join_source(&source_for(cfg), name));
    }
    if is_url(&c.url) {
        places.push(c.url.clone());
    }
    let mut errs = Vec::new();
    for p in places {
        match fetch(&p, to, c.size) {
            Ok(()) if sha256_file(to).as_deref() == Some(c.sha256.to_ascii_lowercase().as_str()) => return Ok(()),
            Ok(()) => errs.push(format!("{p}: SHA256 diverso dal manifest")),
            Err(e) => errs.push(e),
        }
    }
    let _ = fs::remove_file(to);
    Err(format!("{}: {}", c.id, if errs.is_empty() { "nessuna sorgente".into() } else { errs.join("; ") }))
}

fn load_manifest(env: &Env, cfg: &Config, dir: &Path, state: &State) -> Result<Manifest, String> {
    let src = source_for(cfg);
    let (mp, sp) = (dir.join(MANIFEST), dir.join(SIGNATURE));
    fetch(&join_source(&src, MANIFEST), &mp, MAX_MANIFEST)?;
    fetch(&join_source(&src, SIGNATURE), &sp, 1024)?;
    let body = fs::read(&mp).map_err(|e| e.to_string())?;
    let m = parse_manifest(&body, &fs::read_to_string(&sp).map_err(|e| e.to_string())?, &env.key)?;
    if m.channel != cfg.channel {
        return Err(format!("il manifest e' del canale '{}', non '{}'", m.channel, cfg.channel));
    }
    let seen = state.max_sequence.get(&m.channel).copied().unwrap_or(0);
    if m.sequence < seen {
        return Err(format!("manifest piu' vecchio di uno gia' visto ({} < {seen}): rifiutato", m.sequence));
    }
    Ok(m)
}

// ---- stato ------------------------------------------------------------------------------------------------------

pub fn load_config(env: &Env) -> Config {
    let mut c: Config = read_json(&env.config_file()).unwrap_or_default();
    if !matches!(c.channel.as_str(), "stable" | "beta") {
        c.channel = "stable".into();
    }
    c
}

pub fn save_config(env: &Env, c: &Config) -> Result<(), String> {
    prepare_data(env)?;
    write_json(&env.config_file(), c)
}

pub fn load_state(env: &Env) -> State {
    read_json(&env.state_file()).unwrap_or_default()
}

/// Componenti installati: indice della ISO + quelli gia' aggiornati.
pub fn installed(env: &Env, state: &State) -> BTreeMap<String, Installed> {
    let idx: Index = read_json(&env.install.join("components.json")).unwrap_or_default();
    let mut m: BTreeMap<String, Installed> = idx.components.into_iter().map(|c| (c.id.clone(), c)).collect();
    m.extend(state.installed.clone());
    m
}

fn intact(env: &Env, files: &[FileHash]) -> bool {
    files.iter().all(|f| sha256_file(&env.install.join(&f.path)).is_some_and(|h| h.eq_ignore_ascii_case(&f.sha256)))
}

fn row(env: &Env, c: &Component, inst: &BTreeMap<String, Installed>) -> Row {
    let current = inst.get(&c.id).map(|i| i.version.clone()).unwrap_or_default();
    let status = if !applicable(c) {
        "unsupported"
    } else if intact(env, &outputs(c)) {
        "up-to-date"
    } else if cmp_versions(&c.min_version, env!("CARGO_PKG_VERSION")) == Ordering::Greater {
        "blocked"
    } else {
        match cmp_versions(&c.version, &current) {
            Ordering::Greater => "update",
            Ordering::Equal => "modified",
            Ordering::Less => "newer",
        }
    };
    Row {
        id: c.id.clone(),
        name: if c.name.is_empty() { c.id.clone() } else { c.name.clone() },
        current: if status == "up-to-date" { c.version.clone() } else if current.is_empty() { "sconosciuta".into() } else { current },
        available: c.version.clone(),
        size: c.size,
        status: status.into(),
    }
}

// ---- operazioni -------------------------------------------------------------------------------------------------

fn check_inner(env: &Env, cfg: &Config, dir: &Path) -> (Check, Option<Manifest>) {
    let state = load_state(env);
    let mut ck = Check { at: now(), channel: cfg.channel.clone(), source: source_for(cfg), ..Default::default() };
    match load_manifest(env, cfg, dir, &state) {
        Ok(m) => {
            let inst = installed(env, &state);
            ck.ok = true;
            ck.version = m.version.clone();
            ck.released_at = m.released_at.clone();
            ck.notes = m.notes.clone();
            ck.components = m.components.iter().map(|c| row(env, c, &inst)).collect();
            (ck, Some(m))
        }
        Err(e) => {
            ck.error = e;
            (ck, None)
        }
    }
}

/// Controlla gli aggiornamenti. Senza diritti di amministratore il risultato si vede ma non viene salvato.
pub fn check(env: &Env, cfg: &Config) -> Check {
    let saved = prepare_data(env).is_ok();
    let dir = if saved { env.data.join("check") } else { std::env::temp_dir().join(format!("cachywin-check-{}", std::process::id())) };
    let _ = fs::remove_dir_all(&dir);
    let _ = fs::create_dir_all(&dir);
    let (ck, m) = check_inner(env, cfg, &dir);
    let _ = fs::remove_dir_all(&dir);
    if saved {
        let mut st = load_state(env);
        if let Some(m) = m {
            st.max_sequence.insert(m.channel, m.sequence);
        }
        st.last_check = Some(ck.clone());
        let _ = write_json(&env.state_file(), &st);
        log(env, &format!("check {} ok={} {} aggiornamenti={} {}", ck.source, ck.ok, ck.version, ck.pending(), ck.error));
    }
    ck
}

impl Check {
    pub fn pending(&self) -> usize {
        self.components.iter().filter(|r| r.status == "update").count()
    }
}

/// Estrae solo i file elencati nel manifest firmato, ognuno con il suo hash.
fn unpack(zip_path: &Path, c: &Component, dir: &Path) -> Result<(), String> {
    let f = fs::File::open(zip_path).map_err(|e| e.to_string())?;
    let mut z = zip::ZipArchive::new(f).map_err(|e| format!("{}: {e}", c.id))?;
    for fh in &c.files {
        let rel = safe_rel(&fh.path).ok_or("percorso non valido")?;
        let mut e = z.by_name(&fh.path.replace('\\', "/")).map_err(|e| format!("{}: {}: {e}", c.id, fh.path))?;
        let to = dir.join(rel);
        fs::create_dir_all(to.parent().unwrap_or(dir)).map_err(|e| e.to_string())?;
        let mut o = fs::File::create(&to).map_err(|e| e.to_string())?;
        std::io::copy(&mut (&mut e).take(MAX_COMPONENT), &mut o).map_err(|e| e.to_string())?;
        drop(o);
        if !sha256_file(&to).is_some_and(|h| h.eq_ignore_ascii_case(&fh.sha256)) {
            return Err(format!("{}: SHA256 di {} diverso dal manifest", c.id, fh.path));
        }
    }
    Ok(())
}

/// Un exe in esecuzione non si sovrascrive ma si puo' rinominare: il vecchio va da parte, il nuovo prende il suo nome.
fn swap_in(new: &Path, target: &Path) -> Result<(), String> {
    fs::create_dir_all(target.parent().ok_or("destinazione non valida")?).map_err(|e| e.to_string())?;
    let e = |e: std::io::Error| format!("{}: {e}", target.display());
    // copia sullo stesso volume e con le ACL della cartella di destinazione, poi due rinomine
    let tmp = side(target, "cwnew");
    fs::copy(new, &tmp).map_err(e)?;
    if target.exists() {
        let old = side(target, "cwold");
        if let Err(err) = fs::rename(target, &old) {
            let _ = fs::remove_file(&tmp);
            return Err(e(err));
        }
        if let Err(err) = fs::rename(&tmp, target) {
            let _ = fs::rename(&old, target);
            let _ = fs::remove_file(&tmp);
            return Err(e(err));
        }
        let _ = fs::remove_file(&old); // se e' in uso lo toglie `sweep` la prossima volta
        return Ok(());
    }
    fs::rename(&tmp, target).map_err(e)
}

fn side(p: &Path, ext: &str) -> PathBuf {
    let n = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_nanos()).unwrap_or(0);
    p.with_file_name(format!("{}.{n:x}.{ext}", p.file_name().unwrap_or_default().to_string_lossy()))
}

fn sweep(dir: &Path) {
    for e in fs::read_dir(dir).into_iter().flatten().flatten() {
        let n = e.file_name().to_string_lossy().into_owned();
        if n.ends_with(".cwold") || n.ends_with(".cwnew") {
            let _ = fs::remove_file(e.path());
        }
    }
}

fn undo(steps: &[Step]) -> Result<(), String> {
    let mut errs = Vec::new();
    for s in steps.iter().rev() {
        let t = Path::new(&s.target);
        let r = if s.backup.is_empty() {
            if t.exists() { fs::remove_file(t).map_err(|e| format!("{}: {e}", s.target)) } else { Ok(()) }
        } else if sha256_file(Path::new(&s.backup)) == sha256_file(t) {
            Ok(())
        } else {
            swap_in(Path::new(&s.backup), t)
        };
        if let Err(e) = r {
            errs.push(e);
        }
    }
    if errs.is_empty() { Ok(()) } else { Err(errs.join("; ")) }
}

fn post_actions(env: &Env, actions: &[&str]) {
    if !env.live {
        return;
    }
    for a in ["restart-optimizer", "reapply-policy"] {
        if !actions.contains(&a) {
            continue;
        }
        let r = if a == "restart-optimizer" {
            let _ = exec_silent("schtasks.exe", &["/End", "/TN", "CachyWin-Optimizer"]);
            exec_silent("schtasks.exe", &["/Run", "/TN", "CachyWin-Optimizer"])
        } else {
            exec_silent(r"C:\Program Files\CachyWin\tools\LGPO.exe", &["/t", r"C:\Program Files\CachyWin\cachywin_lgpo.txt"])
        };
        log(env, &format!("azione {a}: {}", if r.is_ok() { "ok" } else { "errore" }));
    }
}

pub struct ApplyOptions {
    pub dry_run: bool,
    /// Ripristina anche i componenti con versione uguale ma file modificati.
    pub repair: bool,
}

/// Scarica e verifica tutto prima di toccare un solo file installato.
pub fn apply(env: &Env, cfg: &Config, opt: &ApplyOptions) -> Result<Transaction, String> {
    prepare_data(env)?;
    let _lock = Lock::take(env)?;
    let mut st = load_state(env);
    if st.last_apply.as_ref().is_some_and(|t| t.status == "applying") {
        return Err("un aggiornamento precedente si e' interrotto: eseguire prima --rollback-updates".into());
    }
    let id = now().replace([':', '-'], "");
    let stage = env.data.join("staging");
    let _ = fs::remove_dir_all(&stage);
    fs::create_dir_all(&stage).map_err(|e| e.to_string())?;
    let done = |r| {
        let _ = fs::remove_dir_all(&stage);
        r
    };
    let (ck, m) = check_inner(env, cfg, &stage);
    let Some(m) = m else {
        st.last_check = Some(ck.clone());
        let _ = write_json(&env.state_file(), &st);
        return done(Err(ck.error));
    };
    st.max_sequence.insert(m.channel.clone(), m.sequence);
    st.last_check = Some(ck.clone());
    let todo: Vec<&Component> = m
        .components
        .iter()
        .zip(&ck.components)
        .filter(|(_, r)| r.status == "update" || (opt.repair && r.status == "modified"))
        .map(|(c, _)| c)
        .collect();
    let mut tx = Transaction {
        id: id.clone(),
        started_at: now(),
        version: m.version.clone(),
        components: todo.iter().map(|c| format!("{} {}", c.id, c.version)).collect(),
        ..Default::default()
    };
    // download + verifica
    for c in &todo {
        let r = (|| {
            let dl = stage.join(format!("{}.download", c.id));
            fetch_component(cfg, c, &dl)?;
            let dir = stage.join(&c.id);
            fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
            if c.kind == "zip" { unpack(&dl, c, &dir) } else { fs::rename(&dl, dir.join("payload")).map_err(|e| e.to_string()) }
        })();
        if let Err(e) = r {
            log(env, &format!("apply {id}: {e}"));
            return done(Err(e));
        }
    }
    if opt.dry_run || todo.is_empty() {
        write_json(&env.state_file(), &st)?;
        tx.status = if todo.is_empty() { "up-to-date".into() } else { "dry-run".into() };
        tx.finished_at = now();
        return done(Ok(tx));
    }
    // backup completo, poi journal, poi sostituzione
    let bdir = env.data.join("backup").join(&id);
    let mut moves = Vec::new();
    let backup = (|| -> Result<(), String> {
        for c in &todo {
            let base = safe_target(&c.target).ok_or("destinazione non valida")?;
            for (i, out) in outputs(c).iter().enumerate() {
                let new = if c.kind == "zip" { stage.join(&c.id).join(safe_rel(&c.files[i].path).unwrap_or_default()) } else { stage.join(&c.id).join("payload") };
                debug_assert!(Path::new(&out.path).starts_with(&base));
                let target = env.install.join(&out.path);
                let mut b = String::new();
                if target.exists() {
                    let bp = bdir.join(&out.path);
                    fs::create_dir_all(bp.parent().unwrap_or(&bdir)).map_err(|e| e.to_string())?;
                    fs::copy(&target, &bp).map_err(|e| format!("backup di {}: {e}", target.display()))?;
                    b = bp.to_string_lossy().into_owned();
                }
                tx.steps.push(Step { target: target.to_string_lossy().into_owned(), backup: b });
                moves.push((new, target));
            }
            tx.previous.insert(c.id.clone(), st.installed.get(&c.id).cloned());
        }
        Ok(())
    })();
    if let Err(e) = backup {
        return done(Err(e));
    }
    tx.status = "applying".into();
    st.last_apply = Some(tx.clone());
    if let Err(e) = write_json(&env.state_file(), &st) {
        return done(Err(e));
    }
    let mut res = Ok(());
    for (new, target) in &moves {
        res = swap_in(new, target);
        if res.is_err() {
            break;
        }
    }
    if res.is_ok() && !todo.iter().all(|c| intact(env, &outputs(c))) {
        res = Err("verifica dopo la copia fallita".into());
    }
    tx.finished_at = now();
    match res {
        Ok(()) => {
            tx.status = "ok".into();
            for c in &todo {
                st.installed.insert(c.id.clone(), Installed { id: c.id.clone(), version: c.version.clone(), files: outputs(c) });
            }
            post_actions(env, &todo.iter().map(|c| c.post_action.as_str()).collect::<Vec<_>>());
            // chi arriva da una versione senza updater riceve cosi' anche il controllo settimanale
            if env.live && exec_silent("schtasks.exe", &["/Query", "/TN", TASK]).is_err() {
                let r = install_task();
                log(env, &format!("task {TASK}: {}", r.unwrap_or_else(|e| e)));
            }
            prune_backups(env);
        }
        Err(e) => {
            tx.error = match undo(&tx.steps) {
                Ok(()) => format!("{e}. File originali ripristinati."),
                Err(u) => format!("{e}. Ripristino incompleto: {u}"),
            };
            tx.status = "failed".into();
        }
    }
    let ok_rows: Vec<Row> = m.components.iter().map(|c| row(env, c, &installed(env, &st))).collect();
    st.last_check = Some(Check { components: ok_rows, ..ck });
    st.last_apply = Some(tx.clone());
    write_json(&env.state_file(), &st)?;
    log(env, &format!("apply {id} {} [{}] {}", tx.status, tx.components.join(", "), tx.error));
    done(if tx.status == "ok" { Ok(tx) } else { Err(tx.error) })
}

fn prune_backups(env: &Env) {
    let mut v: Vec<PathBuf> = fs::read_dir(env.data.join("backup")).into_iter().flatten().flatten().map(|e| e.path()).collect();
    v.sort();
    while v.len() > KEEP_BACKUPS {
        let _ = fs::remove_dir_all(v.remove(0));
    }
}

/// Riporta i file all'ultima applicazione (riuscita o interrotta).
pub fn rollback(env: &Env) -> Result<Transaction, String> {
    prepare_data(env)?;
    let _lock = Lock::take(env)?;
    let mut st = load_state(env);
    let Some(mut tx) = st.last_apply.clone().filter(|t| matches!(t.status.as_str(), "ok" | "applying" | "failed")) else {
        return Err("nessun aggiornamento da annullare".into());
    };
    let lost: Vec<&str> = tx.steps.iter().filter(|s| !s.backup.is_empty() && !Path::new(&s.backup).is_file()).map(|s| s.target.as_str()).collect();
    if !lost.is_empty() {
        return Err(format!("backup mancante per: {}", lost.join(", ")));
    }
    undo(&tx.steps)?;
    for (id, prev) in &tx.previous {
        match prev {
            Some(p) => st.installed.insert(id.clone(), p.clone()),
            None => st.installed.remove(id),
        };
    }
    tx.status = "rolled-back".into();
    tx.finished_at = now();
    // il controllo salvato descriveva i file di prima del rollback
    if let Some(ck) = st.last_check.as_mut() {
        for r in ck.components.iter_mut().filter(|r| tx.previous.contains_key(&r.id)) {
            r.status = "update".into();
        }
    }
    st.last_apply = Some(tx.clone());
    write_json(&env.state_file(), &st)?;
    let mut actions = Vec::new();
    for s in &tx.steps {
        let t = s.target.to_ascii_lowercase();
        if t.ends_with("cachywin-optimizer.exe") {
            actions.push("restart-optimizer");
        } else if t.ends_with("cachywin_lgpo.txt") {
            actions.push("reapply-policy");
        }
    }
    post_actions(env, &actions);
    log(env, &format!("rollback {} [{}]", tx.id, tx.components.join(", ")));
    Ok(tx)
}

/// Un'applicazione alla volta (GUI, CLI e task).
struct Lock(#[allow(dead_code)] fs::File);
impl Lock {
    fn take(env: &Env) -> Result<Self, String> {
        use std::os::windows::fs::OpenOptionsExt;
        sweep(&env.install);
        fs::OpenOptions::new()
            .create(true)
            .write(true)
            .truncate(false)
            .share_mode(0)
            .open(env.data.join("updates.lock"))
            .map(Lock)
            .map_err(|e| format!("un altro aggiornamento e' in corso ({e})"))
    }
}

/// Controllo settimanale come SYSTEM. Applica da solo solo se `autoApply` e' attivo.
pub fn install_task() -> Result<String, String> {
    let ps = format!(
        r#"$ErrorActionPreference='Stop'
$a = New-ScheduledTaskAction -Execute 'C:\Program Files\CachyWin\orbit.exe' -Argument '--check-updates --scheduled'
$t = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Wednesday -At 12:30pm -RandomDelay (New-TimeSpan -Hours 2)
$s = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -RunOnlyIfNetworkAvailable -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 30)
$p = New-ScheduledTaskPrincipal -UserId 'NT AUTHORITY\SYSTEM' -LogonType ServiceAccount -RunLevel Highest
Register-ScheduledTask -TaskName '{TASK}' -Action $a -Trigger $t -Settings $s -Principal $p -Description 'CachyWin: controllo settimanale degli aggiornamenti (docs/UPDATES.md)' -Force | Out-Null"#
    );
    exec_silent("powershell.exe", &["-NoProfile", "-Command", &ps]).map(|_| format!("Task {TASK} registrato"))
}

/// Riepilogo per --verify e Dashboard.
#[derive(Clone, Debug, Default, Serialize)]
pub struct Summary {
    pub indexed: usize,
    pub altered: Vec<String>,
    pub control_version: String,
    pub last_check: String,
    pub pending: usize,
    pub last_apply: String,
    pub healthy: bool,
}

pub fn summary(env: &Env) -> Summary {
    let st = load_state(env);
    let inst = installed(env, &st);
    let altered = inst.values().filter(|c| !intact(env, &c.files)).map(|c| c.id.clone()).collect();
    let short = |s: &str| s.replace('T', " ");
    Summary {
        indexed: inst.len(),
        altered,
        control_version: inst.get("orbit").map(|c| c.version.clone()).unwrap_or_default(),
        last_check: match &st.last_check {
            None => "mai".into(),
            Some(c) if c.ok => format!("{} ok ({} {})", short(&c.at), c.channel, c.version),
            Some(c) => format!("{} non riuscito", short(&c.at)),
        },
        pending: st.last_check.as_ref().map_or(0, Check::pending),
        last_apply: match &st.last_apply {
            None => "mai".into(),
            Some(t) => format!("{} {} ({})", short(&t.finished_at), t.status, t.version),
        },
        healthy: !st.last_apply.as_ref().is_some_and(|t| matches!(t.status.as_str(), "applying" | "failed")),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use ed25519_dalek::{Signer, SigningKey};
    use std::io::Write;

    struct Lab {
        env: Env,
        src: PathBuf,
        sk: SigningKey,
    }

    fn sha(b: &[u8]) -> String {
        hex(&Sha256::digest(b))
    }

    impl Lab {
        fn new(name: &str) -> Self {
            let root = std::env::temp_dir().join(format!("cwupd-{name}-{}", std::process::id()));
            let _ = fs::remove_dir_all(&root);
            let (install, src) = (root.join("install"), root.join("src"));
            fs::create_dir_all(&install).unwrap();
            fs::create_dir_all(&src).unwrap();
            let sk = SigningKey::from_bytes(&[7u8; 32]);
            let env = Env { install, data: root.join("data"), key: hex(sk.verifying_key().as_bytes()), live: false };
            fs::write(env.install.join("app.exe"), b"v1").unwrap();
            let idx = Index { components: vec![Installed { id: "app".into(), version: "1.0".into(), files: vec![FileHash { path: "app.exe".into(), sha256: sha(b"v1") }] }] };
            fs::write(env.install.join("components.json"), serde_json::to_string(&idx).unwrap()).unwrap();
            Lab { env, src, sk }
        }
        fn exe(&self, version: &str, body: &[u8]) -> Component {
            fs::write(self.src.join("app-new.exe"), body).unwrap();
            serde_json::from_value(serde_json::json!({"id":"app","version":version,"kind":"exe","url":"https://example.invalid/app-new.exe","sha256":sha(body),"size":body.len(),"target":"{CachyWin}\\app.exe"})).unwrap()
        }
        fn zip(&self, files: &[(&str, &[u8])], listed: &[(&str, &[u8])]) -> Component {
            let p = self.src.join("scripts.zip");
            let mut z = zip::ZipWriter::new(fs::File::create(&p).unwrap());
            for (n, b) in files {
                z.start_file(*n, zip::write::SimpleFileOptions::default()).unwrap();
                z.write_all(b).unwrap();
            }
            z.finish().unwrap();
            let b = fs::read(&p).unwrap();
            let l: Vec<_> = listed.iter().map(|(n, b)| serde_json::json!({"path":n,"sha256":sha(b)})).collect();
            serde_json::from_value(serde_json::json!({"id":"scripts","version":"1.1","kind":"zip","url":"scripts.zip","sha256":sha(&b),"size":b.len(),"target":"{CachyWin}","files":l})).unwrap()
        }
        fn publish(&self, seq: u64, components: Vec<Component>) {
            let m = Manifest { schema_version: 1, channel: "stable".into(), version: "1.1".into(), sequence: seq, released_at: "2026-12-26".into(), notes: String::new(), components };
            let b = serde_json::to_vec(&m).unwrap();
            fs::write(self.src.join(SIGNATURE), hex(&self.sk.sign(&b).to_bytes())).unwrap();
            fs::write(self.src.join(MANIFEST), b).unwrap();
        }
        fn cfg(&self) -> Config {
            Config { source: self.src.to_string_lossy().into_owned(), ..Default::default() }
        }
        fn app(&self) -> Vec<u8> {
            fs::read(self.env.install.join("app.exe")).unwrap()
        }
    }

    const GO: ApplyOptions = ApplyOptions { dry_run: false, repair: false };

    #[test]
    fn versions() {
        for (a, b, o) in [("0.41.0", "0.40.0", Ordering::Greater), ("0.9", "0.10", Ordering::Less), ("1.0", "1", Ordering::Equal), ("v2.0", "2.0.0", Ordering::Equal), ("1.0-beta.2", "1.0", Ordering::Less), ("1.0-beta.10", "1.0-beta.2", Ordering::Greater), ("1.0", "", Ordering::Greater)] {
            assert_eq!(cmp_versions(a, b), o, "{a} {b}");
        }
    }

    #[test]
    fn signature_is_required() {
        let l = Lab::new("sig");
        l.publish(1, vec![l.exe("1.1", b"v2")]);
        let sig = fs::read_to_string(l.src.join(SIGNATURE)).unwrap();
        let mut body = fs::read(l.src.join(MANIFEST)).unwrap();
        assert!(parse_manifest(&body, &sig, &l.env.key).is_ok());
        assert!(parse_manifest(&body, &sig, PUBLIC_KEY).is_err());
        assert!(parse_manifest(&body, "00", &l.env.key).is_err());
        let i = body.iter().position(|b| *b == b'v').unwrap();
        body[i] = b'w';
        assert!(parse_manifest(&body, &sig, &l.env.key).unwrap_err().contains("NON valida"));
        fs::write(l.src.join(MANIFEST), &body).unwrap();
        assert!(!check(&l.env, &l.cfg()).ok);
        assert!(apply(&l.env, &l.cfg(), &GO).is_err());
        assert_eq!(l.app(), b"v1");
    }

    #[test]
    fn embedded_key_is_valid() {
        assert!(VerifyingKey::from_bytes(&unhex::<32>(PUBLIC_KEY).unwrap()).is_ok());
    }

    #[test]
    fn only_the_cachywin_folder() {
        for t in ["C:\\Windows\\a.exe", "{CachyWin}\\..\\a.exe", "{CachyWin}\\a:b", "{CachyWin}\\oem\\x.ps1", "{CachyWin}\\oem.ps1", "a.exe", "{Windows}\\a"] {
            assert!(safe_target(t).is_none(), "{t}");
        }
        assert!(safe_target("{CachyWin}\\bin\\rg.exe").is_some());
        let l = Lab::new("target");
        let mut c = l.exe("1.1", b"v2");
        c.target = "{CachyWin}\\..\\evil.exe".into();
        l.publish(1, vec![c]);
        assert!(check(&l.env, &l.cfg()).error.contains("rifiutato"));
    }

    #[test]
    fn dry_run_changes_nothing() {
        let l = Lab::new("dry");
        l.publish(1, vec![l.exe("1.1", b"v2")]);
        let t = apply(&l.env, &l.cfg(), &ApplyOptions { dry_run: true, repair: false }).unwrap();
        assert_eq!((t.status.as_str(), t.components.len()), ("dry-run", 1));
        assert_eq!(l.app(), b"v1");
        assert!(load_state(&l.env).last_apply.is_none());
        assert!(!l.env.data.join("staging").exists());
    }

    #[test]
    fn apply_then_rollback() {
        let l = Lab::new("apply");
        let files: &[(&str, &[u8])] = &[("a.ps1", b"A"), ("appconfig/b.lua", b"B")];
        l.publish(1, vec![l.exe("1.1", b"v2"), l.zip(files, files)]);
        assert_eq!(check(&l.env, &l.cfg()).pending(), 2);
        assert_eq!(apply(&l.env, &l.cfg(), &GO).unwrap().status, "ok");
        assert_eq!(l.app(), b"v2");
        assert_eq!(fs::read(l.env.install.join("appconfig").join("b.lua")).unwrap(), b"B");
        assert_eq!(check(&l.env, &l.cfg()).pending(), 0);
        assert!(summary(&l.env).altered.is_empty());
        assert_eq!(apply(&l.env, &l.cfg(), &GO).unwrap().status, "up-to-date");
        rollback(&l.env).unwrap();
        assert_eq!(l.app(), b"v1");
        assert!(!l.env.install.join("a.ps1").exists());
        assert!(summary(&l.env).altered.is_empty());
        assert_eq!(check(&l.env, &l.cfg()).pending(), 2);
        assert!(rollback(&l.env).is_err());
    }

    #[test]
    fn bad_payload_touches_nothing() {
        let l = Lab::new("bad");
        let c = l.exe("1.1", b"v2");
        fs::write(l.src.join("app-new.exe"), b"XX").unwrap();
        l.publish(1, vec![c]);
        assert!(apply(&l.env, &l.cfg(), &GO).unwrap_err().contains("SHA256"));
        // zip con un file diverso da quello firmato
        l.publish(2, vec![l.exe("1.1", b"v2"), l.zip(&[("a.ps1", b"EVIL")], &[("a.ps1", b"A")])]);
        assert!(apply(&l.env, &l.cfg(), &GO).is_err());
        assert_eq!(l.app(), b"v1");
    }

    #[test]
    fn failure_midway_restores() {
        let l = Lab::new("mid");
        fs::create_dir_all(l.env.install.join("a.ps1")).unwrap(); // una cartella al posto del file: la copia fallisce
        l.publish(1, vec![l.exe("1.1", b"v2"), l.zip(&[("a.ps1", b"A")], &[("a.ps1", b"A")])]);
        assert!(apply(&l.env, &l.cfg(), &GO).is_err());
        assert_eq!(l.app(), b"v1");
    }

    #[test]
    fn interrupted_apply_needs_rollback() {
        let l = Lab::new("intr");
        l.publish(1, vec![l.exe("1.1", b"v2")]);
        apply(&l.env, &l.cfg(), &GO).unwrap();
        let mut st = load_state(&l.env);
        st.last_apply.as_mut().unwrap().status = "applying".into();
        write_json(&l.env.state_file(), &st).unwrap();
        assert!(!summary(&l.env).healthy);
        assert!(apply(&l.env, &l.cfg(), &GO).unwrap_err().contains("rollback"));
        rollback(&l.env).unwrap();
        assert_eq!(l.app(), b"v1");
    }

    #[test]
    fn old_manifest_is_refused() {
        let l = Lab::new("replay");
        l.publish(5, vec![l.exe("1.1", b"v2")]);
        assert!(check(&l.env, &l.cfg()).ok);
        l.publish(4, vec![l.exe("1.2", b"v0")]);
        assert!(check(&l.env, &l.cfg()).error.contains("vecchio"));
    }

    #[test]
    fn statuses() {
        let l = Lab::new("stat");
        let mut msi = l.exe("9", b"m");
        msi.id = "winrust".into();
        msi.kind = "msi".into();
        let mut future = l.exe("1.1", b"v2");
        future.min_version = "99.0".into();
        l.publish(1, vec![future, msi]);
        let s: Vec<String> = check(&l.env, &l.cfg()).components.into_iter().map(|r| r.status).collect();
        assert_eq!(s, ["blocked", "unsupported"]);
        l.publish(2, vec![l.exe("1.0", b"v2")]); // stessa versione, file diverso
        assert_eq!(check(&l.env, &l.cfg()).components[0].status, "modified");
        assert_eq!(apply(&l.env, &l.cfg(), &GO).unwrap().status, "up-to-date");
        apply(&l.env, &l.cfg(), &ApplyOptions { dry_run: false, repair: true }).unwrap();
        assert_eq!(l.app(), b"v2");
        l.publish(3, vec![l.exe("0.9", b"v0")]);
        assert_eq!(check(&l.env, &l.cfg()).components[0].status, "newer");
    }
}
