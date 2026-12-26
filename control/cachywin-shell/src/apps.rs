//! Windows Settings and Store apps need the immersive shell that Explorer hosted; without it their activation hangs for
//! ~45 s and fails. ShellAppRuntime.exe is the Windows component that hosts it for other shells, but it brings the Start
//! menu process along (~35 MB private in all), so it is not started at sign-in: the first Store app that starts (a process
//! with a package identity in an app container) starts it. The activation that was waiting goes through as soon as the
//! runtime is up, with its file or address; an app that still has no window after that is opened again.
//! An app opened by its id (Start, search) fails at once instead, before any process exists: Windows writes that in the
//! TWinUI log, and that event starts the runtime too.
use std::{collections::HashSet, path::PathBuf, process::Command, sync::{atomic::{AtomicBool, Ordering}, Mutex, OnceLock}, thread::sleep, time::Duration};
use windows_sys::Win32::{
    Foundation::{CloseHandle, HANDLE, HWND, INVALID_HANDLE_VALUE, LPARAM},
    Security::{GetTokenInformation, TokenIsAppContainer, TOKEN_QUERY},
    Storage::Packaging::Appx::GetApplicationUserModelId,
    System::{
        EventLog::{EvtRender, EvtRenderEventXml, EvtSubscribe, EvtSubscribeActionDeliver, EvtSubscribeToFutureEvents, EVT_HANDLE, EVT_SUBSCRIBE_NOTIFY_ACTION},
        Diagnostics::ToolHelp::{CreateToolhelp32Snapshot, Process32FirstW, Process32NextW, PROCESSENTRY32W, TH32CS_SNAPPROCESS},
        RemoteDesktop::ProcessIdToSessionId,
        Threading::{OpenProcess, OpenProcessToken, PROCESS_QUERY_LIMITED_INFORMATION},
    },
    UI::WindowsAndMessaging::{EnumWindows, GetClassNameW, GetShellWindow, IsWindowVisible},
};

static RUNTIME: OnceLock<PathBuf> = OnceLock::new();
static STARTED: AtomicBool = AtomicBool::new(false);
static SEEN: Mutex<Option<HashSet<u32>>> = Mutex::new(None);

pub fn listen(runtime: PathBuf) {
    if runtime.is_file() {
        let _ = RUNTIME.set(runtime);
        let (log, query) = (crate::wide("Microsoft-Windows-TWinUI/Operational"), crate::wide("*[System[(EventID=1621)]][EventData[Data[@Name='Result']='-2147221164']]"));
        unsafe { EvtSubscribe(0, std::ptr::null_mut(), log.as_ptr(), query.as_ptr(), 0, std::ptr::null(), Some(refused), EvtSubscribeToFutureEvents) };
    }
}

/// Parts of Windows itself that run without the immersive shell or are started by it.
fn part_of_windows(exe: &str) -> bool {
    ["lockapp.exe", "textinputhost.exe", "shellexperiencehost.exe", "startmenuexperiencehost.exe", "searchhost.exe", "backgroundtaskhost.exe", "runtimebroker.exe"].contains(&exe.to_lowercase().as_str())
}

/// The id of a Store app; it goes on a command line, so only characters such ids are made of.
pub fn valid(id: &str) -> bool {
    id.contains('!') && id.chars().all(|c| c.is_ascii_alphanumeric() || "._-!".contains(c))
}

unsafe fn store_app(pid: u32) -> Option<String> {
    unsafe {
        let p = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, 0, pid);
        if p.is_null() {
            return None;
        }
        let (mut id, mut n) = ([0u16; 260], 260u32);
        let named = GetApplicationUserModelId(p, &mut n, id.as_mut_ptr()) == 0;
        let (mut token, mut boxed, mut len): (HANDLE, u32, u32) = (std::ptr::null_mut(), 0, 0);
        if named && OpenProcessToken(p, TOKEN_QUERY, &mut token) != 0 {
            GetTokenInformation(token, TokenIsAppContainer, (&mut boxed as *mut u32).cast(), 4, &mut len);
            CloseHandle(token);
        }
        CloseHandle(p);
        let id = String::from_utf16_lossy(&id[..(n as usize).saturating_sub(1).min(259)]);
        (named && (boxed != 0 || id.starts_with("windows.immersivecontrolpanel")) && valid(&id)).then_some(id)
    }
}

unsafe extern "system" fn frame(h: HWND, p: LPARAM) -> i32 {
    let mut b = [0u16; 64];
    let n = unsafe { GetClassNameW(h, b.as_mut_ptr(), 64) }.max(0) as usize;
    if unsafe { IsWindowVisible(h) } != 0 && String::from_utf16_lossy(&b[..n]) == "ApplicationFrameWindow" {
        unsafe { *(p as *mut bool) = true };
        return 0;
    }
    1
}

fn has_window() -> bool {
    let mut found = false;
    unsafe { EnumWindows(Some(frame), &mut found as *mut bool as LPARAM) };
    found
}

fn wait(times: u32, f: impl Fn() -> bool) -> bool {
    (0..times).any(|_| {
        sleep(Duration::from_millis(250));
        f()
    })
}

/// The app id in the event "Activation of app ... attempted".
fn refused_id(xml: &str) -> Option<&str> {
    let v = xml.split_once("ApplicationId'>").or_else(|| xml.split_once("ApplicationId\">"))?.1;
    v.split('<').next().filter(|id| valid(id))
}

unsafe extern "system" fn refused(action: EVT_SUBSCRIBE_NOTIFY_ACTION, _: *const core::ffi::c_void, event: EVT_HANDLE) -> u32 {
    let (mut b, mut used, mut props) = ([0u16; 4096], 0u32, 0u32);
    if action == EvtSubscribeActionDeliver && unsafe { EvtRender(0, event, EvtRenderEventXml, size_of_val(&b) as u32, b.as_mut_ptr().cast(), &mut used, &mut props) } != 0 {
        if let Some(id) = refused_id(&String::from_utf16_lossy(&b[..(used as usize / 2).min(b.len())])) {
            let id = id.to_string();
            std::thread::spawn(move || {
                if start() {
                    open(&id);
                }
            });
        }
    }
    0
}

/// Starts the runtime, once; true when this call did it and the immersive shell is there.
fn start() -> bool {
    let Some(runtime) = RUNTIME.get() else { return false };
    !STARTED.swap(true, Ordering::SeqCst) && Command::new(runtime).spawn().is_ok() && wait(32, || unsafe { !GetShellWindow().is_null() })
}

fn open(id: &str) {
    let _ = Command::new("explorer.exe").arg(format!(r"shell:AppsFolder\{id}")).spawn();
}

/// Called with the bar check. True once the runtime was started: no need to look again.
pub fn poll() -> bool {
    if RUNTIME.get().is_none() || STARTED.load(Ordering::SeqCst) {
        return true;
    }
    let Some((id, exe)) = (unsafe { new_app() }) else { return false };
    std::thread::spawn(move || {
        if start() && !wait(20, has_window) {
            crate::end(&exe); // the one that hangs without a window
            open(&id);
        }
    });
    true
}

unsafe fn new_app() -> Option<(String, String)> {
    unsafe {
        let snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
        if snap == INVALID_HANDLE_VALUE {
            return None;
        }
        let mut mine = 0;
        ProcessIdToSessionId(std::process::id(), &mut mine);
        let mut e: PROCESSENTRY32W = std::mem::zeroed();
        e.dwSize = size_of::<PROCESSENTRY32W>() as u32;
        let mut seen = SEEN.lock().ok()?;
        let old = seen.take().unwrap_or_default();
        let (mut now, mut found) = (HashSet::new(), None);
        let mut more = Process32FirstW(snap, &mut e) != 0;
        while more {
            let pid = e.th32ProcessID;
            now.insert(pid);
            if found.is_none() && !old.contains(&pid) {
                let exe = String::from_utf16_lossy(&e.szExeFile).trim_end_matches('\0').split('\0').next().unwrap_or_default().to_string();
                let mut s = u32::MAX;
                if ProcessIdToSessionId(pid, &mut s) != 0 && s == mine && !part_of_windows(&exe) {
                    found = store_app(pid).map(|id| (id, exe));
                }
            }
            more = Process32NextW(snap, &mut e) != 0;
        }
        CloseHandle(snap);
        *seen = Some(now);
        found
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_ids_of_apps() {
        assert!(valid("windows.immersivecontrolpanel_cw5n1h2txyewy!microsoft.windows.immersivecontrolpanel"));
        assert!(!valid("x\" /select!a") && !valid("notepad") && !valid(""));
    }

    #[test]
    fn id_in_the_event() {
        assert_eq!(refused_id("<Data Name='ApplicationId'>a.B_1x!App</Data><Data Name='Result'>-1</Data>"), Some("a.B_1x!App"));
        assert_eq!(refused_id("<Data Name='ApplicationId'>a b!&quot;</Data>"), None);
        assert_eq!(refused_id("<Data/>"), None);
    }

    #[test]
    fn windows_parts_do_not_count() {
        assert!(part_of_windows("StartMenuExperienceHost.exe"));
        assert!(!part_of_windows("SystemSettings.exe") && !part_of_windows("Screenbox.exe"));
    }
}
