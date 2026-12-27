//! Windows Settings and Store apps need the immersive shell that Explorer hosted; without it their activation hangs for
//! ~45 s and fails. ShellAppRuntime.exe is the Windows component that hosts it for other shells, but it brings the Start
//! menu process along (~35 MB private in all), so it is not started at sign-in: the first Store app that starts (a process
//! with a package identity in an app container) starts it. The activation that was waiting goes through as soon as the
//! runtime is up, with its file or address; an app that still has no window after that is opened again.
//! An app opened by its id (Start, search) fails at once instead, before any process exists: Windows writes that in the
//! TWinUI log, and that event starts the runtime too.
use std::{path::PathBuf, process::Command, sync::{atomic::{AtomicBool, Ordering}, Mutex, OnceLock}, thread::sleep, time::Duration};
use windows_sys::Win32::{
    Foundation::{CloseHandle, HANDLE, HWND, LPARAM},
    Security::{GetTokenInformation, TokenIsAppContainer, TOKEN_QUERY},
    Storage::Packaging::Appx::GetApplicationUserModelId,
    System::{
        EventLog::{EvtRender, EvtRenderEventXml, EvtSubscribe, EvtSubscribeActionDeliver, EvtSubscribeToFutureEvents, EVT_HANDLE, EVT_SUBSCRIBE_NOTIFY_ACTION},
        ProcessStatus::EnumProcesses,
        RemoteDesktop::ProcessIdToSessionId,
        Threading::{OpenProcess, OpenProcessToken, QueryFullProcessImageNameW, PROCESS_QUERY_LIMITED_INFORMATION},
    },
    UI::WindowsAndMessaging::{EnumWindows, GetClassNameW, GetShellWindow, IsWindowVisible},
};

static RUNTIME: OnceLock<PathBuf> = OnceLock::new();
static STARTED: AtomicBool = AtomicBool::new(false);
static SEEN: Mutex<Vec<u32>> = Mutex::new(vec![]); // sorted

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

/// The app id and the program of a Store app that needs the immersive shell.
unsafe fn store_app(pid: u32) -> Option<(String, String)> {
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
        let (mut path, mut len) = ([0u16; 520], 520u32);
        let exe = if named && QueryFullProcessImageNameW(p, 0, path.as_mut_ptr(), &mut len) != 0 { String::from_utf16_lossy(&path[..len as usize]) } else { String::new() };
        let exe = exe.rsplit('\\').next().unwrap_or_default().to_string();
        CloseHandle(p);
        let id = String::from_utf16_lossy(&id[..(n as usize).saturating_sub(1).min(259)]);
        (named && (boxed != 0 || id.starts_with("windows.immersivecontrolpanel")) && valid(&id) && !part_of_windows(&exe)).then_some((id, exe))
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

/// What is in `now` and not in `old`, both sorted.
fn new_ones<'a>(old: &'a [u32], now: &'a [u32]) -> impl Iterator<Item = u32> + 'a {
    now.iter().copied().filter(move |p| old.binary_search(p).is_err())
}

/// Only the numbers of the processes are read each time; the details, of the new ones alone.
unsafe fn new_app() -> Option<(String, String)> {
    unsafe {
        let mut seen = SEEN.lock().ok()?;
        let mut now = vec![0u32; (seen.len() + 256).max(512)];
        let mut bytes = 0;
        if EnumProcesses(now.as_mut_ptr(), (now.len() * 4) as u32, &mut bytes) == 0 {
            return None;
        }
        now.truncate(bytes as usize / 4);
        now.sort_unstable();
        let mut mine = 0;
        ProcessIdToSessionId(std::process::id(), &mut mine);
        let found = new_ones(&seen, &now).find_map(|pid| {
            let mut s = u32::MAX;
            (ProcessIdToSessionId(pid, &mut s) != 0 && s == mine).then(|| store_app(pid)).flatten()
        });
        *seen = now;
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
    fn only_new_processes_are_looked_at() {
        assert_eq!(new_ones(&[4, 8, 12], &[4, 10, 12, 16]).collect::<Vec<_>>(), [10, 16]);
        assert_eq!(new_ones(&[], &[4]).count(), 1);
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
