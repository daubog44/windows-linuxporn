//! Combinations that Explorer owned. Smooth takes Win, Win+1..9, Win+A/B/S/Q/V and Alt+Tab; what is left of the everyday
//! ones is here. A combination somebody else has registered stays theirs.
use crate::{autostart, shot};
use std::{
    cell::RefCell,
    path::Path,
    process::Command,
    ptr::{null, null_mut},
    sync::atomic::{AtomicU32, Ordering::Relaxed},
};
use windows_sys::Win32::{
    Devices::Display::*,
    Foundation::{HWND, LPARAM, LRESULT, POINT, WPARAM},
    Graphics::Dwm::{DwmGetWindowAttribute, DWMWA_CLOAKED},
    Graphics::Gdi::{GetMonitorInfoW, MonitorFromPoint, MONITORINFO, MONITOR_DEFAULTTOPRIMARY},
    System::{Diagnostics::Debug::MessageBeep, LibraryLoader::GetModuleHandleW, Threading::{AttachThreadInput, GetCurrentThreadId}},
    UI::{
        Accessibility::{SetWinEventHook, HWINEVENTHOOK},
        Input::KeyboardAndMouse::*,
        WindowsAndMessaging::*,
    },
};

/// The command RustyFiles registers for "open a new window"; the value Explorer itself reads for Win+E.
const FILE_MANAGER: &str = r"Software\Classes\CLSID\{52205fd8-5dfb-447d-801a-d0b52f2e83e1}\shell\opennewwindow\command";
const TEXT_GRAB: &str = r"C:\Program Files\Text-Grab\Text-Grab.exe";
const SEARCH: &str = r"C:\Program Files\rs-search\rs-launcher.exe";

thread_local! {
    static AWAY: RefCell<Vec<isize>> = const { RefCell::new(vec![]) };
    static PINNED: RefCell<Vec<isize>> = const { RefCell::new(vec![]) };
}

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

unsafe fn topmost(h: HWND) -> bool {
    unsafe { GetWindowLongPtrW(h, GWL_EXSTYLE) as u32 & WS_EX_TOPMOST != 0 }
}

unsafe fn set_topmost(h: HWND, on: bool) -> bool {
    unsafe { SetWindowPos(h, if on { HWND_TOPMOST } else { HWND_NOTOPMOST }, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_ASYNCWINDOWPOS) != 0 }
}

/// Win+Ctrl+T: keep the window in front above the others, or stop doing it.
fn on_top() {
    unsafe {
        let h = GetForegroundWindow();
        if h.is_null() || ours(&class(h)) {
            return;
        }
        let is = topmost(h);
        if set_topmost(h, !is) {
            PINNED.with_borrow_mut(|p| {
                p.retain(|&x| x != h as isize && IsWindow(x as HWND) != 0);
                if !is {
                    p.push(h as isize);
                }
            });
            MessageBeep(if is { MB_OK } else { MB_ICONASTERISK });
        }
    }
}

/// GlazeWM puts every window back at the normal level when the focus moves, which is when a pinned window matters.
unsafe extern "system" fn focus_moved(_: HWINEVENTHOOK, _: u32, _: HWND, _: i32, _: i32, _: u32, _: u32) {
    if PINNED.with_borrow(|p| !p.is_empty()) {
        unsafe { SetTimer(null_mut(), 0, 200, Some(pin_again)) };
    }
}

unsafe extern "system" fn pin_again(_: HWND, _: u32, id: usize, _: u32) {
    unsafe {
        KillTimer(null_mut(), id);
        PINNED.with_borrow_mut(|p| {
            p.retain(|&h| IsWindow(h as HWND) != 0);
            p.iter().map(|&h| h as HWND).filter(|&h| !topmost(h)).for_each(|h| {
                set_topmost(h, true);
            });
        });
    }
}

/// Winlogon owns Win+P and starts DisplaySwitch.exe, whose panel never appears without Explorer. A hotkey cannot take it back, a
/// keyboard hook sees the key first. It has a thread of its own: a hook that waits delays every key.
fn take_win_p(listener: u32) {
    static LISTENER: AtomicU32 = AtomicU32::new(0);
    unsafe extern "system" fn hook(code: i32, w: WPARAM, l: LPARAM) -> LRESULT {
        unsafe {
            let k = &*(l as *const KBDLLHOOKSTRUCT);
            let held = |v: u16| GetAsyncKeyState(i32::from(v)) < 0;
            if code == HC_ACTION as i32 && k.vkCode == u32::from(b'P') && (held(VK_LWIN) || held(VK_RWIN)) && !held(VK_CONTROL) && !held(VK_SHIFT) && !held(VK_MENU) {
                if w as u32 == WM_KEYDOWN {
                    PostThreadMessageW(LISTENER.load(Relaxed), WM_HOTKEY, 3, 0);
                }
                return 1;
            }
            CallNextHookEx(null_mut(), code, w, l)
        }
    }
    LISTENER.store(listener, Relaxed);
    std::thread::spawn(|| unsafe {
        SetWindowsHookExW(WH_KEYBOARD_LL, Some(hook), GetModuleHandleW(null()), 0);
        let mut m: MSG = std::mem::zeroed();
        while GetMessageW(&mut m, null_mut(), 0, 0) > 0 {}
    });
}

/// Win+P: the four choices of the panel, as a menu in the middle of the screen.
fn project() {
    let choices = [
        ("Solo schermo del PC", SDC_TOPOLOGY_INTERNAL),
        ("Duplica", SDC_TOPOLOGY_CLONE),
        ("Estendi", SDC_TOPOLOGY_EXTEND),
        ("Solo secondo schermo", SDC_TOPOLOGY_EXTERNAL),
    ];
    let wide = |s: &str| s.encode_utf16().chain([0]).collect::<Vec<u16>>();
    unsafe {
        let mut now = 0i32;
        let (mut paths, mut modes) = (0u32, 0u32);
        // the current topology: only this query flag reports it, and it wants the buffers
        if GetDisplayConfigBufferSizes(QDC_DATABASE_CURRENT, &mut paths, &mut modes) == 0 {
            let mut p: Vec<DISPLAYCONFIG_PATH_INFO> = vec![std::mem::zeroed(); paths as usize];
            let mut m: Vec<DISPLAYCONFIG_MODE_INFO> = vec![std::mem::zeroed(); modes as usize];
            if QueryDisplayConfig(QDC_DATABASE_CURRENT, &mut paths, p.as_mut_ptr(), &mut modes, m.as_mut_ptr(), &mut now) != 0 {
                now = 0;
            }
        }
        let menu = CreatePopupMenu();
        for (i, (text, topology)) in choices.iter().enumerate() {
            AppendMenuW(menu, if now as u32 == *topology { MF_STRING | MF_CHECKED } else { MF_STRING }, i + 1, wide(text).as_ptr());
        }
        let mut mi: MONITORINFO = std::mem::zeroed();
        mi.cbSize = size_of::<MONITORINFO>() as u32;
        GetMonitorInfoW(MonitorFromPoint(POINT { x: 0, y: 0 }, MONITOR_DEFAULTTOPRIMARY), &mut mi);
        let (x, y) = ((mi.rcWork.left + mi.rcWork.right) / 2, (mi.rcWork.top + mi.rcWork.bottom) / 2);
        let owner = CreateWindowExW(WS_EX_TOOLWINDOW, wide("Static").as_ptr(), null(), WS_POPUP | WS_VISIBLE, x, y, 0, 0, null_mut(), null_mut(), null_mut(), null());
        // The key came through a hook, not a hotkey, so Windows does not let this thread take the focus by itself.
        let (me, front) = (GetCurrentThreadId(), GetWindowThreadProcessId(GetForegroundWindow(), null_mut()));
        AttachThreadInput(me, front, 1);
        SetForegroundWindow(owner);
        AttachThreadInput(me, front, 0);
        let id = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_CENTERALIGN | TPM_VCENTERALIGN, x, y, 0, owner, null());
        DestroyWindow(owner);
        DestroyMenu(menu);
        if let Some((_, topology)) = choices.get((id as usize).wrapping_sub(1)) {
            if SetDisplayConfig(0, null(), 0, null(), SDC_APPLY | topology) != 0 {
                MessageBeep(MB_ICONHAND);   // e.g. no second screen connected
            }
        }
    }
}

pub fn listen() {
    std::thread::spawn(|| unsafe {
        let win = MOD_WIN | MOD_NOREPEAT;
        let keys = [
            (1, win, u32::from(b'E')),
            (2, win, u32::from(b'D')),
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
        take_win_p(GetCurrentThreadId());
        SetWinEventHook(EVENT_SYSTEM_FOREGROUND, EVENT_SYSTEM_FOREGROUND, null_mut(), Some(focus_moved), 0, 0, WINEVENT_OUTOFCONTEXT);
        let mut m: MSG = std::mem::zeroed();
        while GetMessageW(&mut m, null_mut(), 0, 0) > 0 {
            if m.message != WM_HOTKEY {
                DispatchMessageW(&m);
                continue;
            }
            match m.wParam {
                1 => autostart::run(&autostart::default_value(FILE_MANAGER).unwrap_or_else(|| "explorer.exe".into())),
                2 => desktop(),
                3 => project(),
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
