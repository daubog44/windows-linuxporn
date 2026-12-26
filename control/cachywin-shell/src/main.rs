//! CachyWin session shell (HKCU Winlogon\Shell), used instead of explorer.exe when Smooth is installed ("hybrid" mode).
//!
//! It draws the wallpaper and the desktop icons, answers the Windows-key combinations that belonged to Explorer, starts
//! Smooth (taskbar, Start, Alt+Tab, quick settings, clipboard) and watches it. If Smooth is missing or keeps dying, the
//! user gets the Windows desktop back: HKCU Shell is set to explorer.exe and Explorer is started, so a broken bar can
//! never leave a session without a shell. Other users are not touched (their shell stays the HKLM one).
//!
//! State for the verifier: %LOCALAPPDATA%\CachyWin\shell-state.txt (`mode=smooth|explorer`, `reason=`, `at=`).
#![windows_subsystem = "windows"]
mod apps;
mod autostart;
mod desktop;
mod hotkeys;
mod icons;
mod shot;
mod space;
mod wallpaper;
use std::{
    env, fs,
    os::windows::process::CommandExt,
    path::{Path, PathBuf},
    process::Command,
    thread::sleep,
    time::{Duration, Instant},
};
use windows_sys::Win32::{
    System::{
        Registry::{RegSetKeyValueW, HKEY_CURRENT_USER, REG_SZ},
        SystemInformation::GetLocalTime,
        Threading::CreateMutexW,
    },
    UI::{
        Shell::{SHAppBarMessage, ABM_SETSTATE, ABS_ALWAYSONTOP, APPBARDATA},
        WindowsAndMessaging::{FindWindowW, ShowWindow, SW_SHOWNOACTIVATE},
    },
};

const NO_WINDOW: u32 = 0x0800_0000;
const START_WAIT: Duration = Duration::from_secs(40); // first bar after sign-in, slow disks included
const RESTART_WAIT: Duration = Duration::from_secs(20);
const CHECK: Duration = Duration::from_millis(1500);
const MAX_RESTARTS: u32 = 3;
const SETTLE: Duration = Duration::from_secs(5); // Smooth's own guard restarts it after a crash: a second copy would open its settings
const STABLE: Duration = Duration::from_secs(120); // a bar this old was fine: its next crash starts a new count

fn wide(s: &str) -> Vec<u16> {
    s.encode_utf16().chain([0]).collect()
}

fn bar_up() -> bool {
    unsafe { !FindWindowW(wide("SmoothShellHost").as_ptr(), std::ptr::null()).is_null() }
}

fn wait_bar(max: Duration) -> bool {
    let t = Instant::now();
    while t.elapsed() < max {
        if bar_up() {
            return true;
        }
        sleep(Duration::from_millis(250));
    }
    bar_up()
}

fn system32(exe: &str) -> PathBuf {
    PathBuf::from(env::var_os("SystemRoot").unwrap_or_else(|| r"C:\Windows".into())).join("System32").join(exe)
}

/// With the rights of the user, not elevated: programs opened from the bar inherit them.
fn start(exe: &Path) {
    let _ = Command::new(exe).spawn();
}

fn now() -> String {
    unsafe {
        let mut t = std::mem::zeroed();
        GetLocalTime(&mut t);
        format!("{:04}-{:02}-{:02}T{:02}:{:02}:{:02}", t.wYear, t.wMonth, t.wDay, t.wHour, t.wMinute, t.wSecond)
    }
}

fn state(mode: &str, reason: &str) {
    if let Some(d) = env::var_os("LOCALAPPDATA").map(|d| PathBuf::from(d).join("CachyWin")) {
        let _ = fs::create_dir_all(&d);
        let _ = fs::write(d.join("shell-state.txt"), format!("mode={mode}\r\nreason={reason}\r\nat={}\r\n", now()));
    }
}

fn end(exe: &str) {
    let _ = Command::new(system32("taskkill.exe")).args(["/f", "/im", exe]).creation_flags(NO_WINDOW).status();
}

/// Explorer becomes the shell only when Winlogon\Shell names it: the value first, then the process.
fn explorer(reason: &str) {
    let v = wide("explorer.exe");
    unsafe {
        RegSetKeyValueW(
            HKEY_CURRENT_USER,
            wide(r"Software\Microsoft\Windows NT\CurrentVersion\Winlogon").as_ptr(),
            wide("Shell").as_ptr(),
            REG_SZ,
            v.as_ptr().cast(),
            (v.len() * 2) as u32,
        );
    }
    state("explorer", reason);
    desktop::hide();
    end("ShellAppRuntime.exe"); // it holds the shell window: gone before Explorer can be the shell again (see `apps`)
    sleep(Duration::from_millis(500));
    let win = PathBuf::from(env::var_os("SystemRoot").unwrap_or_else(|| r"C:\Windows".into()));
    let _ = Command::new(win.join("explorer.exe")).spawn();
    show_taskbar();
}

/// The bar hides the Windows taskbar and may have died without undoing it (or its exe is gone, so `--restore` cannot).
fn show_taskbar() {
    let t = Instant::now();
    while t.elapsed() < START_WAIT {
        sleep(Duration::from_millis(500));
        unsafe {
            let tray = FindWindowW(wide("Shell_TrayWnd").as_ptr(), std::ptr::null());
            if !tray.is_null() {
                sleep(Duration::from_secs(2)); // Explorer applies its saved auto-hide state while starting
                let mut d: APPBARDATA = std::mem::zeroed();
                d.cbSize = size_of::<APPBARDATA>() as u32;
                d.hWnd = tray;
                d.lParam = ABS_ALWAYSONTOP as isize;
                SHAppBarMessage(ABM_SETSTATE, &mut d);
                ShowWindow(tray, SW_SHOWNOACTIVATE);
                return;
            }
        }
    }
}

/// Whether one more start is allowed after the bar went away. `alive`: how long it had been up.
fn retry(restarts: &mut u32, alive: Duration) -> bool {
    if alive >= STABLE {
        *restarts = 0;
    }
    *restarts += 1;
    *restarts <= MAX_RESTARTS
}

fn main() {
    unsafe {
        CreateMutexW(std::ptr::null(), 0, wide("Local\\cachywin-shell").as_ptr());
        if windows_sys::Win32::Foundation::GetLastError() == windows_sys::Win32::Foundation::ERROR_ALREADY_EXISTS {
            return;
        }
    }
    let bar = PathBuf::from(env::var_os("ProgramFiles").unwrap_or_else(|| r"C:\Program Files".into())).join(r"Smooth\smooth.exe");
    if !bar.is_file() {
        explorer("smooth.exe missing");
    } else {
        space::hide_minimized();
        desktop::show();
        hotkeys::listen();
        apps::listen(system32("ShellAppRuntime.exe"));
        start(&bar);
        let mut restarts = 0;
        let mut hosted = false;
        let mut up = wait_bar(START_WAIT);
        loop {
            if !up && !bar.is_file() {
                explorer("smooth.exe missing");
                break;
            }
            if up {
                state("smooth", "ok");
                space::keep(); // before the programs of the autostart open
                autostart::all(); // after the bar: tray icons need it; a no-op when done already
                let since = Instant::now();
                let mut n = 0u32;
                while bar_up() {
                    if n % 2 == 0 {
                        space::keep();
                    }
                    n += 1;
                    hosted = hosted || apps::poll();
                    sleep(CHECK);
                }
                if !retry(&mut restarts, since.elapsed()) {
                    explorer("smooth kept closing");
                    break;
                }
                if wait_bar(SETTLE) {
                    up = true; // its guard was faster
                    continue;
                }
                if !bar.is_file() {
                    up = false;
                    continue;
                }
            } else if !retry(&mut restarts, Duration::ZERO) {
                explorer("smooth did not start");
                break;
            }
            start(&bar);
            up = wait_bar(RESTART_WAIT);
        }
    }
    // Winlogon takes the end of the shell process for the end of the shell: stay, asleep, until sign-out.
    loop {
        sleep(Duration::from_secs(3600));
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn gives_up_after_three_quick_deaths() {
        let mut r = 0;
        for _ in 0..MAX_RESTARTS {
            assert!(retry(&mut r, Duration::from_secs(5)));
        }
        assert!(!retry(&mut r, Duration::from_secs(5)));
    }

    #[test]
    fn a_stable_run_resets_the_count() {
        let mut r = MAX_RESTARTS;
        assert!(retry(&mut r, STABLE));
        assert_eq!(r, 1);
    }
}
