//! Win+E: Explorer owned it, and the WinRust bar takes it over only for its own file manager. Without Explorer as the
//! shell the combination is free, so it opens the user's default file manager (RustyFiles).
use crate::autostart;
use windows_sys::Win32::UI::{
    Input::KeyboardAndMouse::{RegisterHotKey, MOD_NOREPEAT, MOD_WIN},
    WindowsAndMessaging::{GetMessageW, MSG, WM_HOTKEY},
};

/// The command RustyFiles registers for "open a new window"; the value Explorer itself reads for Win+E.
const FILE_MANAGER: &str = r"Software\Classes\CLSID\{52205fd8-5dfb-447d-801a-d0b52f2e83e1}\shell\opennewwindow\command";

pub fn listen() {
    std::thread::spawn(|| unsafe {
        if RegisterHotKey(std::ptr::null_mut(), 1, MOD_WIN | MOD_NOREPEAT, u32::from(b'E')) == 0 {
            return; // someone else has it
        }
        let mut m: MSG = std::mem::zeroed();
        while GetMessageW(&mut m, std::ptr::null_mut(), 0, 0) > 0 {
            if m.message == WM_HOTKEY {
                autostart::run(&autostart::default_value(FILE_MANAGER).unwrap_or_else(|| "explorer.exe".into()));
            }
        }
    });
}
