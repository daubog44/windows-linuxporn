//! Interfaccia web di Backrest accesa solo quando serve (docs/BACKUP.md).
//!
//! `--backrest` avvia Backrest su una porta interna e risponde lui su 127.0.0.1:9898, inoltrando tutto: cosi' vede ogni
//! richiesta del browser. Dopo `IDLE_MINUTES` senza richieste spegne Backrest ed esce. Non lo spegne mai mentre lavora: figli
//! attivi (restic.exe, hook) o operazioni in corso secondo la sua API azzerano il conteggio. I backup pianificati non passano
//! di qui: li esegue restic.exe da CachyWin-Backup.ps1.
use crate::actions::{exec_silent, CREATE_NO_WINDOW};
use serde::{Deserialize, Serialize};
use std::fs;
use std::io::{Read, Write};
use std::net::{Shutdown, SocketAddr, TcpListener, TcpStream};
use std::os::windows::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering::Relaxed};
use std::sync::Arc;
use std::time::{Duration, Instant};
use windows_sys::Win32::Foundation::{CloseHandle, GetLastError, ERROR_ALREADY_EXISTS, HANDLE, INVALID_HANDLE_VALUE, WAIT_OBJECT_0, WAIT_TIMEOUT};
use windows_sys::Win32::System::Diagnostics::ToolHelp::*;
use windows_sys::Win32::System::Threading::*;

const DIR: &str = r"C:\Program Files\Backrest";
const PORT: u16 = 9898;
pub const URL: &str = "http://127.0.0.1:9898/";
const IDLE_MINUTES: u64 = 15;
/// Quiete richiesta prima di ogni spegnimento, anche quello chiesto dall'utente.
const SETTLE: Duration = Duration::from_secs(6);
const TASK: &str = "CachyWin-Backrest";
const MUTEX: &str = "Local\\CachyWinBackrest";
const STOP: &str = "Local\\CachyWinBackrestStop";

fn wide(s: &str) -> Vec<u16> {
    s.encode_utf16().chain([0]).collect()
}

fn exe() -> PathBuf {
    Path::new(DIR).join("backrest.exe")
}

pub fn installed() -> bool {
    exe().is_file() && Path::new(DIR).join("restic.exe").is_file()
}

// ---- stato --------------------------------------------------------------------------------------------------------

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", default)]
struct State {
    pid: u32,
    port: u16,
}

fn data_dir() -> PathBuf {
    PathBuf::from(std::env::var_os("LOCALAPPDATA").unwrap_or_default()).join("CachyWin")
}

fn log(msg: &str) {
    let p = data_dir().join("backrest-ui.log");
    let _ = fs::create_dir_all(data_dir());
    if fs::metadata(&p).is_ok_and(|m| m.len() > 200_000) {
        let _ = fs::remove_file(&p);
    }
    if let Ok(mut f) = fs::OpenOptions::new().create(true).append(true).open(p) {
        let _ = writeln!(f, "[{}] {msg}", crate::update::now());
    }
}

// ---- processi ----------------------------------------------------------------------------------------------------

/// (pid, pid del padre, nome minuscolo)
fn processes() -> Vec<(u32, u32, String)> {
    let mut v = Vec::new();
    unsafe {
        let snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
        if snap == INVALID_HANDLE_VALUE {
            return v;
        }
        let mut e: PROCESSENTRY32W = std::mem::zeroed();
        e.dwSize = std::mem::size_of::<PROCESSENTRY32W>() as u32;
        let mut ok = Process32FirstW(snap, &mut e);
        while ok != 0 {
            let n = e.szExeFile.iter().position(|&c| c == 0).unwrap_or(e.szExeFile.len());
            v.push((e.th32ProcessID, e.th32ParentProcessID, String::from_utf16_lossy(&e.szExeFile[..n]).to_lowercase()));
            ok = Process32NextW(snap, &mut e);
        }
        CloseHandle(snap);
    }
    v
}

/// Qualunque discendente vivo (restic, rustic, hook) e' lavoro in corso; conhost e' solo la sua console.
fn has_work(list: &[(u32, u32, String)], root: u32) -> bool {
    list.iter().any(|(pid, parent, name)| *parent == root && *pid != root && name != "conhost.exe")
}

/// `None`: nessun Backrest acceso. `Some(true)`: acceso e sorvegliato da qui.
pub fn running() -> Option<bool> {
    if !processes().iter().any(|(_, _, n)| n == "backrest.exe") {
        return None;
    }
    unsafe {
        let h = OpenMutexW(SYNCHRONIZATION_SYNCHRONIZE, 0, wide(MUTEX).as_ptr());
        if !h.is_null() {
            CloseHandle(h);
        }
        Some(!h.is_null())
    }
}

struct Server {
    process: HANDLE,
    pid: u32,
    port: u16,
}

impl Server {
    fn open(pid: u32, port: u16) -> Option<Server> {
        let h = unsafe { OpenProcess(PROCESS_TERMINATE | PROCESS_SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION, 0, pid) };
        (!h.is_null()).then_some(Server { process: h, pid, port })
    }
    fn alive(&self) -> bool {
        unsafe { WaitForSingleObject(self.process, 0) == WAIT_TIMEOUT }
    }
    /// In dubbio si considera occupato solo cio' che si vede: se l'API non risponde (accesso con password) restano i processi.
    fn busy(&self) -> bool {
        has_work(&processes(), self.pid)
            || api(self.port, "/v1.Backrest/GetOperations", r#"{"selector":{},"lastN":"100"}"#).is_some_and(|(_, b)| b.contains("STATUS_INPROGRESS"))
    }
    /// Su Windows Backrest non ha un comando di uscita: anche il suo menu "Quit" termina il processo. Il database e' transazionale.
    fn stop(&self) {
        unsafe {
            TerminateProcess(self.process, 0);
            WaitForSingleObject(self.process, 5000);
        }
    }
}

// ---- HTTP minimo verso Backrest ------------------------------------------------------------------------------------

fn local(port: u16) -> SocketAddr {
    SocketAddr::from(([127, 0, 0, 1], port))
}

fn api(port: u16, path: &str, body: &str) -> Option<(u16, String)> {
    let mut s = TcpStream::connect_timeout(&local(port), Duration::from_secs(2)).ok()?;
    s.set_read_timeout(Some(Duration::from_secs(5))).ok()?;
    let head = if body.is_empty() { format!("GET {path} HTTP/1.1\r\n") } else { format!("POST {path} HTTP/1.1\r\nContent-Type: application/json\r\nContent-Length: {}\r\n", body.len()) };
    write!(s, "{head}Host: 127.0.0.1\r\nConnection: close\r\n\r\n{body}").ok()?;
    let mut out = Vec::new();
    let _ = s.take(16 << 20).read_to_end(&mut out);
    let t = String::from_utf8_lossy(&out).into_owned();
    Some((t.split(' ').nth(1)?.parse().ok()?, t))
}

/// Nella cronologia di Backrest devono comparire anche le copie fatte dal task: si chiede di rileggere i repository.
fn index_snapshots(port: u16) {
    let path = PathBuf::from(std::env::var_os("APPDATA").unwrap_or_default()).join(r"backrest\config.json");
    let Some(v) = fs::read_to_string(path).ok().and_then(|s| serde_json::from_str::<serde_json::Value>(s.trim_start_matches('\u{feff}')).ok()) else { return };
    for r in v["repos"].as_array().into_iter().flatten() {
        if let Some(id) = r["id"].as_str() {
            let body = serde_json::json!({ "repoId": id, "task": "TASK_INDEX_SNAPSHOTS" }).to_string();
            api(port, "/v1.Backrest/DoRepoTask", &body);
        }
    }
}

// ---- inoltro -------------------------------------------------------------------------------------------------------

/// Richieste che la pagina ripete da sola: non sono attivita' dell'utente.
const PASSIVE: [&str; 5] = ["/GetSummaryDashboard", "/GetOperationEvents", "/GetStateEvents", "/GetRuntimeState", "/healthz"];

/// `None`: il blocco letto non comincia con una richiesta (seguito di un corpo). `Some(true)`: richiesta dell'utente.
fn request_by_user(chunk: &[u8]) -> Option<bool> {
    let line = &chunk[..chunk.iter().position(|&b| b == b'\r').unwrap_or(chunk.len()).min(400)];
    let line = String::from_utf8_lossy(line);
    let mut w = line.split(' ');
    let (method, path) = (w.next()?, w.next()?);
    (matches!(method, "GET" | "POST" | "PUT" | "DELETE") && path.starts_with('/')).then(|| !PASSIVE.iter().any(|p| path.ends_with(p)))
}

/// Solo il nostro indirizzo: una pagina web che facesse puntare un suo nome a 127.0.0.1 arriverebbe con il suo Host.
fn host_ok(head: &[u8]) -> bool {
    host(head).is_some_and(|h| h == format!("127.0.0.1:{PORT}") || h == format!("localhost:{PORT}"))
}

/// Inizio di una richiesta HTTP (non un pezzo di corpo) diretta a un altro nome.
fn foreign_request(data: &[u8]) -> bool {
    let line = data.split(|b| *b == b'\r').next().unwrap_or_default();
    line.windows(8).last().is_some_and(|w| w.starts_with(b"HTTP/1.")) && host(data).is_some() && !host_ok(data)
}

fn host(head: &[u8]) -> Option<String> {
    String::from_utf8_lossy(head)
        .split("\r\n")
        .skip(1)
        .find_map(|l| l.split_once(':').filter(|(k, _)| k.eq_ignore_ascii_case("host")).map(|(_, v)| v.trim().to_ascii_lowercase()))
}

struct Shared {
    start: Instant,
    last: AtomicU64, // ms dall'avvio
    closed: AtomicBool,
}

impl Shared {
    fn touch(&self) {
        self.last.store(self.start.elapsed().as_millis() as u64, Relaxed);
    }
    fn quiet(&self) -> Duration {
        self.start.elapsed().saturating_sub(Duration::from_millis(self.last.load(Relaxed)))
    }
}

fn forward(mut client: TcpStream, port: u16, sh: Arc<Shared>) -> Option<()> {
    let mut buf = vec![0u8; 16 << 10];
    client.set_read_timeout(Some(Duration::from_secs(20))).ok()?;
    let mut n = 0;
    while !buf[..n].windows(4).any(|w| w == b"\r\n\r\n") {
        let k = client.read(&mut buf[n..]).ok()?;
        if k == 0 {
            return None;
        }
        n += k;
    }
    if !host_ok(&buf[..n]) {
        let _ = client.write_all(b"HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");
        return None;
    }
    client.set_read_timeout(None).ok()?;
    let mut server = TcpStream::connect_timeout(&local(port), Duration::from_secs(5)).ok()?;
    let (mut s2, mut c2) = (server.try_clone().ok()?, client.try_clone().ok()?);
    // l'ultima richiesta di questa connessione l'ha fatta l'utente?
    let asked = Arc::new(AtomicBool::new(false));
    let (asked2, sh2) = (asked.clone(), sh.clone());
    std::thread::Builder::new()
        .stack_size(64 << 10)
        .spawn(move || {
            let mut b = vec![0u8; 16 << 10];
            while let Ok(k) = s2.read(&mut b) {
                if k == 0 || c2.write_all(&b[..k]).is_err() {
                    break;
                }
                // uno scaricamento lungo (file ripristinati) vale come attivita'
                if asked2.load(Relaxed) {
                    sh2.touch();
                }
            }
            let _ = c2.shutdown(Shutdown::Both);
            let _ = s2.shutdown(Shutdown::Both);
        })
        .ok()?;
    loop {
        if sh.closed.load(Relaxed) {
            break;
        }
        // anche le richieste successive sulla stessa connessione, con qualunque metodo
        if foreign_request(&buf[..n]) {
            break;
        }
        if let Some(user) = request_by_user(&buf[..n]) {
            asked.store(user, Relaxed);
            if user {
                sh.touch();
            }
        }
        if server.write_all(&buf[..n]).is_err() {
            break;
        }
        match client.read(&mut buf) {
            Ok(k) if k > 0 => n = k,
            _ => break,
        }
    }
    let _ = server.shutdown(Shutdown::Both);
    let _ = client.shutdown(Shutdown::Both);
    Some(())
}

fn serve(l: TcpListener, port: u16, sh: Arc<Shared>) {
    for c in l.incoming().flatten() {
        let sh = sh.clone();
        if sh.closed.load(Relaxed) {
            continue; // in spegnimento: connessione chiusa subito
        }
        let _ = std::thread::Builder::new().stack_size(128 << 10).spawn(move || forward(c, port, sh));
    }
}

// ---- comandi -------------------------------------------------------------------------------------------------------

fn message(text: &str, error: bool) {
    use windows_sys::Win32::UI::WindowsAndMessaging::*;
    let icon = if error { MB_ICONERROR } else { MB_ICONINFORMATION };
    unsafe { MessageBoxW(std::ptr::null_mut(), wide(text).as_ptr(), wide("Backrest").as_ptr(), icon | MB_SETFOREGROUND) };
}

fn open_browser() {
    use windows_sys::Win32::UI::{Shell::ShellExecuteW, WindowsAndMessaging::SW_SHOWNORMAL};
    unsafe { ShellExecuteW(std::ptr::null_mut(), std::ptr::null(), wide(URL).as_ptr(), std::ptr::null(), std::ptr::null(), SW_SHOWNORMAL) };
}

fn wait_ready(s: &Server) -> bool {
    let t = Instant::now();
    while t.elapsed() < Duration::from_secs(60) && s.alive() {
        if api(s.port, "/healthz", "").is_some_and(|(c, _)| c == 200) {
            return true;
        }
        std::thread::sleep(Duration::from_millis(200));
    }
    false
}

/// Un Backrest rimasto acceso senza sorvegliante (per esempio dopo la chiusura forzata di quest'ultimo) si riprende in carico.
fn adopt(state: &Path) -> Option<Server> {
    let st: State = serde_json::from_str(&fs::read_to_string(state).ok()?).ok()?;
    processes().iter().find(|(p, _, n)| *p == st.pid && n == "backrest.exe")?;
    let s = Server::open(st.pid, st.port)?;
    (api(s.port, "/healthz", "")?.0 == 200).then_some(s)
}

fn launch() -> Result<Server, String> {
    let port = TcpListener::bind(local(0)).and_then(|l| l.local_addr()).map_err(|e| e.to_string())?.port();
    let c = Command::new(exe())
        .args(["-windows-tray=false", "-bind-address", &format!("127.0.0.1:{port}"), "-restic-cmd", &format!(r"{DIR}\restic.exe")])
        .creation_flags(CREATE_NO_WINDOW)
        .spawn()
        .map_err(|e| format!("avvio di Backrest non riuscito: {e}"))?;
    Server::open(c.id(), port).ok_or_else(|| "Backrest si e' chiuso subito".into())
}

/// Con i privilegi elevati chiunque raggiunga la porta potrebbe far eseguire comandi come amministratore (gli hook di Backrest):
/// se il collegamento parte da un programma elevato si passa dal task registrato con privilegi normali.
fn relaunch_limited() -> bool {
    crate::audit::check_is_admin() && exec_silent("schtasks.exe", &["/Run", "/TN", TASK]).is_ok()
}

pub fn open(args: &[String]) -> i32 {
    let val = |n: &str| args.iter().position(|a| a == n).and_then(|i| args.get(i + 1));
    let quiet = args.iter().any(|a| a == "--no-browser");
    let idle = Duration::from_secs(60 * val("--idle-minutes").and_then(|v| v.parse().ok()).unwrap_or(IDLE_MINUTES).clamp(1, 600));
    if !installed() {
        message("Backrest non e' installato.\n\nApri CachyWin Control, pagina \"Backup & App Store\", e premi Installa.", true);
        return 1;
    }
    if !args.iter().any(|a| a == "--limited") && relaunch_limited() {
        return 0;
    }
    unsafe {
        CreateMutexW(std::ptr::null(), 0, wide(MUTEX).as_ptr());
        if GetLastError() == ERROR_ALREADY_EXISTS {
            if !quiet {
                open_browser();
            }
            return 0;
        }
    }
    match supervise(idle, quiet) {
        Ok(()) => 0,
        Err(e) => {
            log(&format!("errore: {e}"));
            message(&format!("Backrest non e' partito.\n\n{e}"), true);
            1
        }
    }
}

fn supervise(idle: Duration, quiet: bool) -> Result<(), String> {
    let stop = unsafe { CreateEventW(std::ptr::null(), 0, 0, wide(STOP).as_ptr()) };
    let state = data_dir().join("backrest-ui.json");
    let listener = TcpListener::bind(local(PORT)).map_err(|e| format!("la porta {PORT} e' occupata da un altro programma ({e})"))?;
    let srv = match adopt(&state) {
        Some(s) => s,
        None => launch()?,
    };
    let _ = fs::create_dir_all(data_dir());
    let _ = fs::write(&state, serde_json::to_string(&State { pid: srv.pid, port: srv.port }).unwrap_or_default());
    if !wait_ready(&srv) {
        srv.stop();
        return Err(format!("nessuna risposta entro 60 secondi. Registro: {}", r"%APPDATA%\backrest"));
    }
    log(&format!("acceso: pid {} porta interna {} timeout {} min", srv.pid, srv.port, idle.as_secs() / 60));
    let sh = Arc::new(Shared { start: Instant::now(), last: AtomicU64::new(0), closed: AtomicBool::new(false) });
    let (sh2, port) = (sh.clone(), srv.port);
    std::thread::spawn(move || serve(listener, port, sh2));
    index_snapshots(srv.port);
    if !quiet {
        open_browser();
    }
    let (mut asked, mut was_busy) = (false, false);
    while srv.alive() {
        if unsafe { WaitForSingleObject(stop, 3000) } == WAIT_OBJECT_0 {
            asked = true;
            log("spegnimento richiesto");
        }
        let busy = srv.busy();
        if busy != was_busy {
            log(if busy { "operazione in corso: resta acceso" } else { "operazione finita" });
            was_busy = busy;
        }
        if busy {
            sh.touch();
            continue;
        }
        if sh.quiet() < if asked { SETTLE } else { idle } {
            continue;
        }
        // si chiude la porta, poi si ricontrolla: una richiesta arrivata all'ultimo puo' aver avviato un lavoro
        sh.closed.store(true, Relaxed);
        std::thread::sleep(Duration::from_millis(1500));
        if srv.busy() {
            sh.closed.store(false, Relaxed);
            sh.touch();
            continue;
        }
        srv.stop();
        log(if asked { "spento su richiesta" } else { "spento per inattivita'" });
        break;
    }
    let _ = fs::remove_file(&state);
    Ok(())
}

pub fn stop(args: &[String]) -> i32 {
    let silent = args.iter().any(|a| a == "--quiet");
    let say = |t: &str| if !silent { message(t, false) };
    unsafe {
        let e = OpenEventW(EVENT_MODIFY_STATE, 0, wide(STOP).as_ptr());
        if e.is_null() {
            let orphan = running().is_some();
            say(if orphan { "Backrest e' acceso ma non e' stato avviato da CachyWin: apri \"Backrest Backup\" e riprova." } else { "Backrest e' gia' spento." });
            return i32::from(orphan);
        }
        SetEvent(e);
        CloseHandle(e);
    }
    let t = Instant::now();
    while t.elapsed() < Duration::from_secs(20) {
        std::thread::sleep(Duration::from_millis(500));
        if running().is_none() {
            say("Backrest e' spento.");
            return 0;
        }
    }
    say("Backrest sta lavorando (backup, ripristino o controllo).\n\nSi spegnera' da solo appena ha finito.");
    3
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_user_requests_count() {
        assert_eq!(request_by_user(b"GET / HTTP/1.1\r\nHost: x\r\n"), Some(true));
        assert_eq!(request_by_user(b"POST /v1.Backrest/ListSnapshotFiles HTTP/1.1\r\n"), Some(true));
        assert_eq!(request_by_user(b"POST /v1.Backrest/GetSummaryDashboard HTTP/1.1\r\n"), Some(false));
        assert_eq!(request_by_user(b"POST /v1.Backrest/GetOperationEvents HTTP/1.1\r\n"), Some(false));
        assert_eq!(request_by_user(b"{\"repoId\":\"GET / x\"}"), None);
        assert_eq!(request_by_user(b""), None);
    }

    #[test]
    fn foreign_hosts_are_refused() {
        assert!(host_ok(b"GET / HTTP/1.1\r\nhost: 127.0.0.1:9898\r\n\r\n"));
        assert!(host_ok(b"GET / HTTP/1.1\r\nHost: LOCALHOST:9898\r\n\r\n"));
        assert!(!host_ok(b"GET / HTTP/1.1\r\nHost: evil.example:9898\r\n\r\n"));
        assert!(!host_ok(b"GET / HTTP/1.1\r\nX: 127.0.0.1:9898\r\n\r\n"));
        for m in ["GET", "HEAD", "OPTIONS", "PUT"] {
            assert!(foreign_request(format!("{m} / HTTP/1.1\r\nHost: evil.example\r\n\r\n").as_bytes()));
            assert!(!foreign_request(format!("{m} / HTTP/1.1\r\nHost: 127.0.0.1:9898\r\n\r\n").as_bytes()));
        }
        assert!(!foreign_request(b"{\"a\":1}\r\nHost: evil.example\r\n"));
    }

    #[test]
    fn children_are_work() {
        let p = |a, b, n: &str| (a, b, n.to_string());
        assert!(has_work(&[p(5, 1, "backrest.exe"), p(6, 5, "restic.exe")], 5));
        assert!(!has_work(&[p(5, 1, "backrest.exe"), p(6, 5, "conhost.exe"), p(7, 1, "restic.exe")], 5));
    }
}
