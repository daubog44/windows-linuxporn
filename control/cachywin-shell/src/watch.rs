//! What the main loop waits for instead of looking again and again: the end of Smooth, a change of its settings, a change of
//! the monitors or of the work area.
use std::{env, os::windows::ffi::OsStrExt, path::PathBuf, ptr::null, sync::atomic::{AtomicIsize, Ordering::Relaxed}, time::{Duration, Instant}};
use windows_sys::Win32::{
    Foundation::{CloseHandle, HANDLE, HWND, INVALID_HANDLE_VALUE, WAIT_FAILED, WAIT_OBJECT_0},
    Storage::FileSystem::{FindCloseChangeNotification, FindFirstChangeNotificationW, FindNextChangeNotification, FILE_NOTIFY_CHANGE_FILE_NAME, FILE_NOTIFY_CHANGE_LAST_WRITE},
    System::Threading::{CreateEventW, OpenProcess, SetEvent, WaitForMultipleObjects, PROCESS_SYNCHRONIZE},
    UI::WindowsAndMessaging::GetWindowThreadProcessId,
};

static MOVED: AtomicIsize = AtomicIsize::new(0);
const SAFETY: Duration = Duration::from_secs(30);

#[derive(Debug, PartialEq)]
pub enum Woke {
    BarGone,
    /// Monitors, work area or the settings of the bar.
    Moved,
    /// Nothing happened for a while: look at everything once, in case a signal was lost.
    Safety,
    Time,
}

/// From the desktop window: monitors or work area changed.
pub fn moved() {
    let e = MOVED.load(Relaxed);
    if e != 0 {
        unsafe { SetEvent(e as HANDLE) };
    }
}

pub struct Watch {
    bar: HANDLE,
    dir: HANDLE,
    moved: HANDLE,
    stamp: Option<std::time::SystemTime>,
    kept: Instant,
}

fn config() -> Option<PathBuf> {
    env::var_os("LOCALAPPDATA").map(|d| PathBuf::from(d).join(r"Smooth\config.toml"))
}

fn stamp() -> Option<std::time::SystemTime> {
    config()?.metadata().ok()?.modified().ok()
}

impl Watch {
    pub fn new(bar: HWND) -> Self {
        unsafe {
            if MOVED.load(Relaxed) == 0 {
                MOVED.store(CreateEventW(null(), 0, 0, null()) as isize, Relaxed);
            }
            let mut pid = 0;
            GetWindowThreadProcessId(bar, &mut pid);
            let dir: Vec<u16> = config().and_then(|c| c.parent().map(|d| d.as_os_str().encode_wide().chain([0]).collect())).unwrap_or_else(|| vec![0]);
            Watch {
                bar: if pid == 0 { std::ptr::null_mut() } else { OpenProcess(PROCESS_SYNCHRONIZE, 0, pid) },
                dir: FindFirstChangeNotificationW(dir.as_ptr(), 0, FILE_NOTIFY_CHANGE_LAST_WRITE | FILE_NOTIFY_CHANGE_FILE_NAME),
                moved: MOVED.load(Relaxed) as HANDLE,
                stamp: stamp(),
                kept: Instant::now(),
            }
        }
    }

    pub fn wait(&mut self, max: Duration) -> Woke {
        // without the handle of the bar its window has to be looked at often, as before
        let max = if self.bar.is_null() { max.min(crate::CHECK) } else { max };
        let end = Instant::now() + max;
        loop {
            let all = [self.bar, self.moved, self.dir];
            let ok = |h: &HANDLE| !h.is_null() && *h != INVALID_HANDLE_VALUE;
            let on: Vec<HANDLE> = all.iter().copied().filter(ok).collect();
            let left = end.saturating_duration_since(Instant::now()).as_millis() as u32;
            if on.is_empty() {
                std::thread::sleep(max);
                break;
            }
            let r = unsafe { WaitForMultipleObjects(on.len() as u32, on.as_ptr(), 0, left) };
            if r == WAIT_FAILED {
                std::thread::sleep(crate::CHECK); // never a busy loop
                break;
            }
            let Some(&h) = on.get(r.wrapping_sub(WAIT_OBJECT_0) as usize) else { break };
            if h == self.bar {
                std::thread::sleep(Duration::from_millis(50)); // its window goes right after
                return Woke::BarGone;
            }
            if h == self.dir {
                unsafe { FindNextChangeNotification(self.dir) };
                // Smooth keeps other files in that folder
                let now = stamp();
                if now == self.stamp {
                    if left == 0 {
                        break;
                    }
                    continue;
                }
                self.stamp = now;
            }
            self.kept = Instant::now();
            return Woke::Moved;
        }
        if self.kept.elapsed() >= SAFETY {
            self.kept = Instant::now();
            return Woke::Safety;
        }
        Woke::Time
    }
}

impl Drop for Watch {
    fn drop(&mut self) {
        unsafe {
            if !self.bar.is_null() {
                CloseHandle(self.bar);
            }
            if self.dir != INVALID_HANDLE_VALUE {
                FindCloseChangeNotification(self.dir);
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_signal_ends_the_wait() {
        let mut w = Watch::new(std::ptr::null_mut());
        moved();
        let t = Instant::now();
        assert_eq!(w.wait(Duration::from_secs(1)), Woke::Moved);
        assert!(t.elapsed() < Duration::from_millis(500));
        assert_eq!(w.wait(Duration::from_millis(20)), Woke::Time);
    }
}
