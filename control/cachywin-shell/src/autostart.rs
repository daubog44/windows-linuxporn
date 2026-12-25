//! What explorer.exe does once per sign-in besides drawing: Run keys, RunOnce, Startup folders (entries switched off in
//! Task Manager / Settings are skipped) and the wallpaper.
use std::{env, ffi::OsStr, fs, os::windows::{ffi::OsStrExt, process::CommandExt}, path::PathBuf, process::Command, ptr::{null, null_mut}};
use windows_sys::Win32::{
    Foundation::{CloseHandle, ERROR_SUCCESS},
    System::{
        Environment::ExpandEnvironmentStringsW,
        Registry::*,
        RemoteDesktop::ProcessIdToSessionId,
        Threading::{CreateProcessW, PROCESS_INFORMATION, STARTUPINFOW},
    },
    UI::{Shell::ShellExecuteW, WindowsAndMessaging::{SystemParametersInfoW, SPI_SETDESKWALLPAPER, SW_SHOWNORMAL}},
};

const CV: &str = r"Software\Microsoft\Windows\CurrentVersion";

fn wide(s: impl AsRef<OsStr>) -> Vec<u16> {
    s.as_ref().encode_wide().chain([0]).collect()
}

struct Key(HKEY);
impl Key {
    fn open(root: HKEY, path: &str, access: u32) -> Option<Key> {
        let mut h = null_mut();
        (unsafe { RegOpenKeyExW(root, wide(path).as_ptr(), 0, access, &mut h) } == ERROR_SUCCESS).then_some(Key(h))
    }
    fn values(&self) -> Vec<(String, u32, Vec<u8>)> {
        let mut out = vec![];
        for i in 0.. {
            let (mut name, mut nlen) = (vec![0u16; 16384], 16384u32);
            let (mut data, mut dlen, mut kind) = (vec![0u8; 65536], 65536u32, 0u32);
            let rc = unsafe { RegEnumValueW(self.0, i, name.as_mut_ptr(), &mut nlen, null(), &mut kind, data.as_mut_ptr(), &mut dlen) };
            if rc != ERROR_SUCCESS {
                break;
            }
            data.truncate(dlen as usize);
            out.push((String::from_utf16_lossy(&name[..nlen as usize]), kind, data));
        }
        out
    }
}
impl Drop for Key {
    fn drop(&mut self) {
        unsafe { RegCloseKey(self.0) };
    }
}

pub fn text(kind: u32, data: &[u8]) -> Option<String> {
    if kind != REG_SZ && kind != REG_EXPAND_SZ {
        return None;
    }
    let u: Vec<u16> = data.chunks_exact(2).map(|b| u16::from_le_bytes([b[0], b[1]])).take_while(|&c| c != 0).collect();
    let s = String::from_utf16_lossy(&u).trim().to_string();
    (!s.is_empty()).then_some(s)
}

/// StartupApproved: a binary value per entry, an odd first byte means "switched off by the user".
pub fn is_off(data: &[u8]) -> bool {
    data.first().is_some_and(|b| b & 1 == 1)
}

fn off_names(root: HKEY, sub: &str) -> Vec<String> {
    Key::open(root, &format!(r"{CV}\Explorer\StartupApproved\{sub}"), KEY_READ)
        .map(|k| k.values().into_iter().filter(|(_, _, d)| is_off(d)).map(|(n, _, _)| n.to_lowercase()).collect())
        .unwrap_or_default()
}

fn expand(s: &str) -> String {
    let (src, mut buf) = (wide(s), vec![0u16; 32768]);
    let n = unsafe { ExpandEnvironmentStringsW(src.as_ptr(), buf.as_mut_ptr(), buf.len() as u32) } as usize;
    if n == 0 || n > buf.len() { s.to_string() } else { String::from_utf16_lossy(&buf[..n - 1]) }
}

/// A command line as Explorer runs it: a program first, then (scripts, documents, elevation needed) the shell's open verb.
fn run(cmd: &str) {
    let cmd = expand(cmd);
    let mut line = wide(&cmd);
    unsafe {
        let mut si: STARTUPINFOW = std::mem::zeroed();
        si.cb = size_of::<STARTUPINFOW>() as u32;
        let mut pi: PROCESS_INFORMATION = std::mem::zeroed();
        if CreateProcessW(null(), line.as_mut_ptr(), null(), null(), 0, 0, null(), null(), &si, &mut pi) != 0 {
            CloseHandle(pi.hThread);
            CloseHandle(pi.hProcess);
            return;
        }
        let (file, args) = split(&cmd);
        ShellExecuteW(null_mut(), null(), wide(file).as_ptr(), wide(args).as_ptr(), null(), SW_SHOWNORMAL);
    }
}

pub fn split(cmd: &str) -> (&str, &str) {
    let c = cmd.trim();
    if let Some((f, a)) = c.strip_prefix('"').and_then(|r| r.split_once('"')) {
        return (f, a.trim());
    }
    if PathBuf::from(c).exists() {
        return (c, "");
    }
    c.split_once(' ').map_or((c, ""), |(f, a)| (f, a.trim()))
}

/// Run keys and Startup folders, once per session.
pub fn all() {
    let done = session_keys();
    if done.iter().any(|k| Key::open(HKEY_CURRENT_USER, k, KEY_READ).is_some()) {
        return;
    }
    mark(&done); // before the pass, like Explorer: if it is started later in this session it does not run them again
    // machine RunOnce needs administrator rights: Explorer hands it to runonce.exe too
    if Key::open(HKEY_LOCAL_MACHINE, &format!(r"{CV}\RunOnce"), KEY_READ).is_some_and(|k| !k.values().is_empty()) {
        let sys = PathBuf::from(env::var_os("SystemRoot").unwrap_or_else(|| r"C:\Windows".into()));
        let _ = Command::new(sys.join(r"System32\runonce.exe")).raw_arg("/Explorer").status();
    }
    for (root, view, sub) in [(HKEY_LOCAL_MACHINE, KEY_WOW64_64KEY, "Run"), (HKEY_LOCAL_MACHINE, KEY_WOW64_32KEY, "Run32"), (HKEY_CURRENT_USER, 0, "Run")] {
        let off = off_names(root, sub);
        if let Some(k) = Key::open(root, &format!(r"{CV}\Run"), KEY_READ | view) {
            for (name, kind, data) in k.values() {
                if !off.contains(&name.to_lowercase()) {
                    if let Some(c) = text(kind, &data) {
                        run(&c);
                    }
                }
            }
        }
    }
    for (root, var, dir) in [(HKEY_LOCAL_MACHINE, "ProgramData", r"Microsoft\Windows\Start Menu\Programs\StartUp"), (HKEY_CURRENT_USER, "APPDATA", r"Microsoft\Windows\Start Menu\Programs\Startup")] {
        let off = off_names(root, "StartupFolder");
        let Some(base) = env::var_os(var) else { continue };
        for e in fs::read_dir(PathBuf::from(base).join(dir)).into_iter().flatten().flatten() {
            let name = e.file_name().to_string_lossy().to_lowercase();
            if name != "desktop.ini" && !off.contains(&name) {
                unsafe { ShellExecuteW(null_mut(), null(), wide(e.path()).as_ptr(), null(), null(), SW_SHOWNORMAL) };
            }
        }
    }
    // user RunOnce last; the value goes before its command runs, so a crash cannot repeat it
    if let Some(k) = Key::open(HKEY_CURRENT_USER, &format!(r"{CV}\RunOnce"), KEY_READ | KEY_SET_VALUE) {
        for (name, kind, data) in k.values() {
            if unsafe { RegDeleteValueW(k.0, wide(&name).as_ptr()) } == ERROR_SUCCESS {
                if let Some(c) = text(kind, &data) {
                    run(&c);
                }
            }
        }
    }
}

fn session_keys() -> [String; 2] {
    let mut sid = 0;
    unsafe { ProcessIdToSessionId(std::process::id(), &mut sid) };
    ["RunStuffHasBeenRun", "StartupHasBeenRun"].map(|n| format!(r"{CV}\Explorer\SessionInfo\{sid}\{n}"))
}

/// Volatile keys: gone with the session.
fn mark(keys: &[String]) {
    for k in keys {
        let mut h = null_mut();
        unsafe {
            if RegCreateKeyExW(HKEY_CURRENT_USER, wide(k).as_ptr(), 0, null(), REG_OPTION_VOLATILE, KEY_WRITE, null(), &mut h, null_mut()) == ERROR_SUCCESS {
                RegCloseKey(h);
            }
        }
    }
}

/// Without Explorer the system itself paints the desktop, and it only reads BMP files: CachyWin-WinRust.ps1 converts the
/// user's picture to this one. No file: plain background. The user's saved wallpaper setting is not changed.
pub fn wallpaper() {
    if let Some(p) = env::var_os("LOCALAPPDATA").map(|d| PathBuf::from(d).join(r"CachyWin\wallpaper.bmp")).filter(|p| p.is_file()) {
        unsafe { SystemParametersInfoW(SPI_SETDESKWALLPAPER, 0, wide(p).as_mut_ptr().cast(), 0) };
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn approved_flags() {
        assert!(is_off(&[3, 0, 0, 0]));
        assert!(!is_off(&[2, 0, 0, 0]));
        assert!(!is_off(&[]));
    }

    #[test]
    fn commands_split_into_file_and_arguments() {
        assert_eq!(split(r#""C:\a b\x.exe" --tray "q r""#), (r"C:\a b\x.exe", r#"--tray "q r""#));
        assert_eq!(split("x.exe /s"), ("x.exe", "/s"));
        assert_eq!(split("x.exe"), ("x.exe", ""));
    }

    #[test]
    fn registry_text() {
        let d: Vec<u8> = "ab\0".encode_utf16().flat_map(u16::to_le_bytes).collect();
        assert_eq!(text(REG_SZ, &d).as_deref(), Some("ab"));
        assert_eq!(text(REG_DWORD, &d), None);
        assert_eq!(text(REG_SZ, &[0, 0]), None);
    }
}
