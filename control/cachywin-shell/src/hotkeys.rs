//! Combinations that Explorer owned. Smooth takes Win, Win+1..9, Win+A/B/S/Q/V and Alt+Tab; what is left of the everyday
//! ones is here. A combination somebody else has registered stays theirs.
use crate::{autostart, shot, system32};
use std::{cell::RefCell, path::Path, process::Command, ptr::null_mut};
use windows_sys::Win32::{
    Foundation::{HWND, LPARAM},
    Graphics::Dwm::{DwmGetWindowAttribute, DWMWA_CLOAKED},
    System::Diagnostics::Debug::MessageBeep,
    UI::{
        Input::KeyboardAndMouse::*,
        WindowsAndMessaging::*,
    },
};

/// The command RustyFiles registers for "open a new window"; the value Explorer itself reads for Win+E.
const FILE_MANAGER: &str = r"Software\Classes\CLSID\{52205fd8-5dfb-447d-801a-d0b52f2e83e1}\shell\opennewwindow\command";
const TEXT_GRAB: &str = r"C:\Program Files\Text-Grab\Text-Grab.exe";
const SEARCH: &str = r"C:\Program Files\rs-search\rs-launcher.exe";

thread_local!(static AWAY: RefCell<Vec<isize>> = const { RefCell::new(vec![]) });

fn class(h: HWND) -> String {
    let mut b = [0u16; 128];
    let n = unsafe { GetClassNameW(h, b.as_mut_ptr(), b.len() as i32) };
    String::from_utf16_lossy(&b[..n.max(0) as usize])
}

/// Windows of the shell itself: never moved, never pinned.
pub fn ours(class: &str) -> bool {
    class.starts_with("SmoothShell") || class.starts_with("CachyWin") || matches!(class, "Shell_TrayWnd" | "Progman" | "WorkerW")
}

unsafe extern "system" fn collect(h: HWND, p: LPARAM) -> i32 {
    unsafe {
        let ex = GetWindowLongPtrW(h, GWL_EXSTYLE) as u32;
        let mut cloaked = 0u32;
        DwmGetWindowAttribute(h, DWMWA_CLOAKED as u32, (&mut cloaked as *mut u32).cast(), 4);
        if IsWindowVisible(h) != 0 && IsIconic(h) == 0 && cloaked == 0 && GetWindow(h, GW_OWNER).is_null() && ex & (WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE) == 0 && !ours(&class(h)) {
            (*(p as *mut Vec<isize>)).push(h as isize);
        }
    }
    1
}

/// Win+D: everything away; again, everything back.
fn desktop() {
    unsafe {
        let open = || {
            let mut open: Vec<isize> = vec![];
            EnumWindows(Some(collect), &mut open as *mut _ as LPARAM);
            open
        };
        AWAY.with_borrow_mut(|away| {
            let first = open();
            if first.is_empty() {
                for h in away.drain(..).rev().map(|h| h as HWND) {
                    if IsWindow(h) != 0 && IsIconic(h) != 0 {
                        ShowWindowAsync(h, SW_RESTORE);
                    }
                }
                return;
            }
            away.clear();
            // a window manager may bring the next one forward while the first is leaving
            let mut now = first;
            for _ in 0..4 {
                now.iter().for_each(|&h| {
                    ShowWindowAsync(h as HWND, SW_SHOWMINNOACTIVE);
                });
                away.extend(now.iter().filter(|h| !away.contains(h)).copied().collect::<Vec<_>>());
                std::thread::sleep(std::time::Duration::from_millis(120));
                now = open();
                if now.is_empty() {
                    break;
                }
            }
        });
    }
}

/// Win+Ctrl+T: keep the window in front above the others, or stop doing it.
fn on_top() {
    unsafe {
        let h = GetForegroundWindow();
        if h.is_null() || ours(&class(h)) {
            return;
        }
        let is = GetWindowLongPtrW(h, GWL_EXSTYLE) as u32 & WS_EX_TOPMOST != 0;
        if SetWindowPos(h, if is { HWND_NOTOPMOST } else { HWND_TOPMOST }, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_ASYNCWINDOWPOS) != 0 {
            MessageBeep(if is { MB_OK } else { MB_ICONASTERISK });
        }
    }
}

pub fn listen() {
    std::thread::spawn(|| unsafe {
        let win = MOD_WIN | MOD_NOREPEAT;
        let keys = [
            (1, win, u32::from(b'E')),
            (2, win, u32::from(b'D')),
            (3, win, u32::from(b'P')),
            (4, win, u32::from(b'R')),
            (5, win, u32::from(b'I')),
            (6, win | MOD_CONTROL, u32::from(b'T')),
            (7, win | MOD_SHIFT, u32::from(b'S')),
            (8, MOD_NOREPEAT, u32::from(VK_SNAPSHOT)),
            (9, win | MOD_SHIFT, u32::from(b'T')),
        ];
        for (id, m, k) in keys {
            RegisterHotKey(null_mut(), id, m, k);
        }
        let mut m: MSG = std::mem::zeroed();
        while GetMessageW(&mut m, null_mut(), 0, 0) > 0 {
            if m.message != WM_HOTKEY {
                continue;
            }
            match m.wParam {
                1 => autostart::run(&autostart::default_value(FILE_MANAGER).unwrap_or_else(|| "explorer.exe".into())),
                2 => desktop(),
                3 => drop(Command::new(system32("DisplaySwitch.exe")).spawn()),
                4 if Path::new(SEARCH).is_file() => drop(Command::new(SEARCH).spawn()),
                5 => autostart::run("ms-settings:"),
                6 => on_top(),
                7 | 8 => shot::take(),
                9 => drop(Command::new(TEXT_GRAB).arg("Fullscreen").spawn()),
                _ => {}
            }
        }
    });
}

#[cfg(test)]
mod tests {
    use super::ours;

    #[test]
    fn the_shell_is_left_alone() {
        assert!(ours("SmoothShellHost") && ours("CachyWinDesktop") && ours("Shell_TrayWnd"));
        assert!(!ours("Chrome_WidgetWin_1") && !ours("CASCADIA_HOSTING_WINDOW_CLASS"));
    }
}
