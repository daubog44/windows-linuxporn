//! Windows Settings and Store apps need the immersive shell that Explorer hosted; without it their activation fails with
//! 0x80040900. ShellAppRuntime.exe is the Windows component that hosts it for other shells, but it costs ~80 MB (with the
//! Start menu process it brings along), so it is not started at sign-in: Windows logs every failed activation (TWinUI
//! event 5961), and the first one starts the runtime and opens the same app again. The event comes only after ~45 s of
//! waiting, so Settings, by far the most used, is recognised sooner by its process (`poll`).
use std::{path::PathBuf, process::Command, ptr::null_mut, sync::{mpsc::{channel, Sender}, OnceLock}, thread::sleep, time::Duration};
use windows_sys::Win32::{
    Foundation::{CloseHandle, INVALID_HANDLE_VALUE},
    System::{
        Diagnostics::ToolHelp::{CreateToolhelp32Snapshot, Process32FirstW, Process32NextW, PROCESSENTRY32W, TH32CS_SNAPPROCESS},
        EventLog::{EvtRender, EvtRenderEventXml, EvtSubscribe, EvtSubscribeActionDeliver, EvtSubscribeToFutureEvents, EVT_HANDLE, EVT_SUBSCRIBE_NOTIFY_ACTION},
    },
};

const NO_SHELL: &str = "-2147219200"; // 0x80040900
const SETTINGS: &str = "windows.immersivecontrolpanel_cw5n1h2txyewy!microsoft.windows.immersivecontrolpanel";

static REQUESTS: OnceLock<Sender<String>> = OnceLock::new();

fn wide(s: &str) -> Vec<u16> {
    s.encode_utf16().chain([0]).collect()
}

/// One `<Data Name='...'>` of the event. The app id goes on a command line: only characters such ids are made of.
fn data<'a>(xml: &'a str, name: &str) -> Option<&'a str> {
    let at = xml.find(&format!("Name='{name}'>"))? + name.len() + 8;
    let v = &xml[at..at + xml[at..].find('<')?];
    (!v.is_empty() && v.chars().all(|c| c.is_ascii_alphanumeric() || "._-!".contains(c))).then_some(v)
}

/// The app whose activation failed for want of an immersive shell.
pub fn failed_app(xml: &str) -> Option<&str> {
    (data(xml, "ErrorCode") == Some(NO_SHELL)).then(|| data(xml, "AppId")).flatten()
}

unsafe extern "system" fn on_event(action: EVT_SUBSCRIBE_NOTIFY_ACTION, tx: *const core::ffi::c_void, ev: EVT_HANDLE) -> u32 {
    if action == EvtSubscribeActionDeliver {
        let (mut buf, mut used, mut props) = (vec![0u16; 8192], 0u32, 0u32);
        if unsafe { EvtRender(0, ev, EvtRenderEventXml, (buf.len() * 2) as u32, buf.as_mut_ptr().cast(), &mut used, &mut props) } != 0 {
            let xml = String::from_utf16_lossy(&buf[..(used as usize / 2).saturating_sub(1)]);
            if let Some(app) = failed_app(&xml) {
                let _ = unsafe { &*(tx as *const Sender<String>) }.send(app.to_string());
            }
        }
    }
    0
}

pub fn listen(runtime: PathBuf) {
    if !runtime.is_file() {
        return;
    }
    std::thread::spawn(move || {
        let (tx, rx) = channel::<String>();
        let tx = REQUESTS.get_or_init(|| tx); // lives as long as the process, like the subscription
        let h = unsafe {
            EvtSubscribe(0, null_mut(), wide("Microsoft-Windows-TWinUI/Operational").as_ptr(), wide("*[System[(EventID=5961)]]").as_ptr(), 0,
                (tx as *const Sender<String>).cast(), Some(on_event), EvtSubscribeToFutureEvents)
        };
        let _ = h; // without the subscription Settings is still handled by `poll`
        // once: with the runtime up a failure has another cause, and opening the app again would loop
        if let Ok(app) = rx.recv() {
            if app == SETTINGS {
                crate::end("SystemSettings.exe"); // the one that hangs without a window
            }
            if Command::new(&runtime).spawn().is_ok() {
                sleep(Duration::from_secs(3));
                let _ = Command::new("explorer.exe").arg(format!(r"shell:AppsFolder\{app}")).spawn();
            }
        }
    });
}

/// Called with the bar check, every few seconds. True once Settings was seen: no need to look again.
pub fn poll() -> bool {
    let Some(tx) = REQUESTS.get() else { return false };
    unsafe {
        let snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
        if snap == INVALID_HANDLE_VALUE {
            return false;
        }
        let name = wide("SystemSettings.exe");
        let mut e: PROCESSENTRY32W = std::mem::zeroed();
        e.dwSize = size_of::<PROCESSENTRY32W>() as u32;
        let mut more = Process32FirstW(snap, &mut e) != 0;
        let mut found = false;
        while more && !found {
            found = e.szExeFile[..name.len()] == name[..];
            more = Process32NextW(snap, &mut e) != 0;
        }
        CloseHandle(snap);
        found && tx.send(SETTINGS.into()).is_ok()
    }
}

#[cfg(test)]
mod tests {
    use super::failed_app;

    fn xml(app: &str, code: &str) -> String {
        format!("<Event><EventData><Data Name='AppId'>{app}</Data><Data Name='ErrorCode'>{code}</Data><Data Name='PhaseFlags'>33</Data></EventData></Event>")
    }

    #[test]
    fn only_a_missing_shell_counts() {
        let a = "windows.immersivecontrolpanel_cw5n1h2txyewy!microsoft.windows.immersivecontrolpanel";
        assert_eq!(failed_app(&xml(a, "-2147219200")), Some(a));
        assert_eq!(failed_app(&xml(a, "-2147024894")), None);
        assert_eq!(failed_app(&xml("x\" /select", "-2147219200")), None);
        assert_eq!(failed_app(""), None);
    }
}
