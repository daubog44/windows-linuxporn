//! The desktop icons, drawn on the wallpaper window: Explorer drew them, and WinRust's own desktop needs Explorer running.
//! They are the files of the user's Desktop folder and of the public one, in columns sorted by name on the main monitor.
//! Double click opens, right click has a short menu; positions are not kept and there is no drag and drop (docs/WINRUST.md).
use std::{cell::RefCell, env, fs, os::windows::{ffi::OsStrExt, fs::MetadataExt}, path::{Path, PathBuf}, process::Command, ptr::{null, null_mut}, time::Duration};
use windows_sys::{
    core::GUID,
    Win32::{
        Foundation::{HWND, POINT, RECT, SIZE},
        Graphics::Gdi::*,
        Storage::FileSystem::{FindFirstChangeNotificationW, FindNextChangeNotification, FILE_ATTRIBUTE_HIDDEN, FILE_NOTIFY_CHANGE_DIR_NAME, FILE_NOTIFY_CHANGE_FILE_NAME, FILE_NOTIFY_CHANGE_LAST_WRITE},
        System::{Com::{CoInitializeEx, CoTaskMemFree, COINIT_APARTMENTTHREADED}, Threading::{WaitForMultipleObjects, INFINITE}},
        UI::{Controls::{ImageList_GetIcon, ILD_TRANSPARENT}, HiDpi::{GetDpiForMonitor, MDT_EFFECTIVE_DPI}, Shell::*, WindowsAndMessaging::*},
    },
};

pub const REFRESH: u32 = WM_APP + 1;
const IMAGE_LIST: GUID = GUID::from_u128(0x46eb5926_582e_4017_9fdf_e8998daa0950);

struct Item {
    path: PathBuf,
    label: Vec<u16>,
    icon: HICON,
}

#[derive(Default)]
struct Desk {
    items: Vec<Item>,
    selected: Option<usize>,
    area: Option<(RECT, i32)>, // work area of the main monitor in window coordinates, dpi
}

thread_local!(static DESK: RefCell<Desk> = RefCell::default());

fn wide(s: impl AsRef<std::ffi::OsStr>) -> Vec<u16> {
    s.as_ref().encode_wide().chain([0]).collect()
}

fn folder(id: &GUID) -> Option<PathBuf> {
    unsafe {
        let mut p = null_mut();
        let ok = SHGetKnownFolderPath(id, 0, null_mut(), &mut p) == 0;
        let r = ok.then(|| PathBuf::from(String::from_utf16_lossy(std::slice::from_raw_parts(p, (0..).take_while(|&i| *p.add(i) != 0).count()))));
        CoTaskMemFree(p.cast());
        r
    }
}

fn folders() -> Vec<PathBuf> {
    [&FOLDERID_Desktop, &FOLDERID_PublicDesktop].into_iter().filter_map(folder).collect()
}

/// Cell `i` of columns filled top to bottom, as (left, top) from the corner of an area `h` high.
fn cell(i: usize, h: i32, size: (i32, i32)) -> (i32, i32) {
    let rows = (h / size.1).max(1);
    (i as i32 / rows * size.0, i as i32 % rows * size.1)
}

impl Desk {
    fn cell_size(&self) -> (i32, i32) {
        let dpi = self.area.map_or(96, |a| a.1);
        (92 * dpi / 96, 98 * dpi / 96)
    }
    fn rect(&self, i: usize) -> RECT {
        let (Some((a, dpi)), size) = (self.area, self.cell_size()) else { return unsafe { std::mem::zeroed() } };
        let m = 8 * dpi / 96;
        let (x, y) = cell(i, a.bottom - a.top - 2 * m, size);
        let (left, top) = (a.left + m + x, a.top + m + y);
        RECT { left, top, right: left + size.0, bottom: top + size.1 }
    }
    fn at(&self, p: (i32, i32)) -> Option<usize> {
        (0..self.items.len()).find(|&i| {
            let r = self.rect(i);
            (r.left..r.right).contains(&p.0) && (r.top..r.bottom).contains(&p.1)
        })
    }
    fn select(&mut self, h: HWND, new: Option<usize>) {
        if self.selected != new {
            for i in [self.selected, new].into_iter().flatten() {
                unsafe { InvalidateRect(h, &self.rect(i), 0) };
            }
            self.selected = new;
        }
    }
}

unsafe fn load(path: &Path, list: isize) -> Option<Item> {
    unsafe {
        let mut f: SHFILEINFOW = std::mem::zeroed();
        if SHGetFileInfoW(wide(path).as_ptr(), 0, &mut f, size_of::<SHFILEINFOW>() as u32, SHGFI_SYSICONINDEX | SHGFI_DISPLAYNAME) == 0 {
            return None;
        }
        let label = f.szDisplayName.iter().copied().take_while(|&c| c != 0).collect();
        Some(Item { path: path.into(), label, icon: ImageList_GetIcon(list, f.iIcon, ILD_TRANSPARENT) })
    }
}

/// Reads the folders again.
pub fn refresh(h: HWND) {
    let mut paths: Vec<PathBuf> = folders()
        .iter()
        .filter_map(|d| fs::read_dir(d).ok())
        .flat_map(|d| d.flatten())
        .filter(|e| e.metadata().is_ok_and(|m| m.file_attributes() & FILE_ATTRIBUTE_HIDDEN == 0) && !e.file_name().eq_ignore_ascii_case("desktop.ini"))
        .map(|e| e.path())
        .collect();
    paths.sort_by_key(|p| p.file_name().map(|n| n.to_string_lossy().to_lowercase()));
    let items = unsafe {
        let mut list = null_mut();
        SHGetImageList(SHIL_EXTRALARGE as i32, &IMAGE_LIST, &mut list);
        paths.iter().filter_map(|p| load(p, list as isize)).collect()
    };
    DESK.with_borrow_mut(|d| {
        for i in d.items.drain(..) {
            unsafe { DestroyIcon(i.icon) };
        }
        d.items = items;
        d.selected = None;
    });
    unsafe { InvalidateRect(h, null(), 0) };
}

/// The monitors, their scale or the space taken by the bar changed. `origin`: screen position of the window.
pub fn layout(origin: (i32, i32)) {
    unsafe {
        let m = MonitorFromPoint(POINT { x: 0, y: 0 }, MONITOR_DEFAULTTOPRIMARY);
        let mut i: MONITORINFO = std::mem::zeroed();
        i.cbSize = size_of::<MONITORINFO>() as u32;
        let (mut dpi, mut dy) = (96, 96);
        GetDpiForMonitor(m, MDT_EFFECTIVE_DPI, &mut dpi, &mut dy);
        if GetMonitorInfoW(m, &mut i) != 0 {
            let r = i.rcWork;
            let r = RECT { left: r.left - origin.0, top: r.top - origin.1, right: r.right - origin.0, bottom: r.bottom - origin.1 };
            DESK.with_borrow_mut(|d| d.area = Some((r, dpi as i32)));
        }
    }
}

pub unsafe fn paint(dc: HDC, dirty: &RECT) {
    DESK.with_borrow(|d| unsafe {
        let dpi = d.area.map_or(96, |a| a.1);
        let px = |n: i32| n * dpi / 96;
        let font = CreateFontW(-px(12), 0, 0, 0, FW_NORMAL as i32, 0, 0, 0, DEFAULT_CHARSET as u32, 0, 0, CLEARTYPE_QUALITY as u32, 0, wide("Segoe UI").as_ptr());
        let old = SelectObject(dc, font);
        SetBkMode(dc, TRANSPARENT as i32);
        for (i, it) in d.items.iter().enumerate() {
            let (r, mut x) = (d.rect(i), std::mem::zeroed());
            if IntersectRect(&mut x, &r, dirty) == 0 {
                continue;
            }
            if d.selected == Some(i) {
                shade(dc, &r);
            }
            let s = px(48);
            DrawIconEx(dc, r.left + (r.right - r.left - s) / 2, r.top + px(6), it.icon, s, s, 0, null_mut(), DI_NORMAL);
            // a dark copy one pixel below keeps white text readable on any picture
            for (off, color) in [(px(1).max(1), 0x0000_0000), (0, 0x00ff_ffff)] {
                let mut t = RECT { left: r.left + px(2) + off, top: r.top + px(58) + off, right: r.right - px(2) + off, bottom: r.top + px(58) + off + px(34) };
                SetTextColor(dc, color);
                DrawTextW(dc, it.label.as_ptr(), it.label.len() as i32, &mut t, DT_CENTER | DT_WORDBREAK | DT_EDITCONTROL | DT_END_ELLIPSIS | DT_NOPREFIX);
            }
        }
        SelectObject(dc, old);
        DeleteObject(font);
    });
}

/// Half-transparent light rectangle under the selected icon.
unsafe fn shade(dc: HDC, r: &RECT) {
    unsafe {
        let m = CreateCompatibleDC(dc);
        let b = CreateCompatibleBitmap(dc, 1, 1);
        let old = SelectObject(m, b);
        SetPixel(m, 0, 0, 0x00ff_d0a0);
        let f = BLENDFUNCTION { BlendOp: AC_SRC_OVER as u8, BlendFlags: 0, SourceConstantAlpha: 90, AlphaFormat: 0 };
        let s = SIZE { cx: r.right - r.left, cy: r.bottom - r.top };
        AlphaBlend(dc, r.left, r.top, s.cx, s.cy, m, 0, 0, 1, 1, f);
        SelectObject(m, old);
        DeleteObject(b);
        DeleteDC(m);
    }
}

/// On a thread of its own: a slow program, a UAC prompt or a dead network path must not freeze the desktop.
fn open(path: PathBuf, verb: Option<&'static str>) {
    std::thread::spawn(move || unsafe {
        CoInitializeEx(null(), COINIT_APARTMENTTHREADED as u32);
        let v = verb.map(wide);
        ShellExecuteW(null_mut(), v.as_ref().map_or(null(), |v| v.as_ptr()), wide(&path).as_ptr(), null(), null(), SW_SHOWNORMAL);
    });
}

fn delete(path: PathBuf) {
    std::thread::spawn(move || unsafe {
        CoInitializeEx(null(), COINIT_APARTMENTTHREADED as u32);
        let mut from = wide(&path);
        from.push(0); // list of names, ended by an empty one
        let mut op: SHFILEOPSTRUCTW = std::mem::zeroed();
        op.wFunc = FO_DELETE;
        op.pFrom = from.as_ptr();
        op.fFlags = (FOF_ALLOWUNDO | FOF_WANTNUKEWARNING) as u16; // recycle bin, with the usual question
        SHFileOperationW(&mut op);
    });
}

/// "Create web shortcut" window (CachyWin-WebLink.ps1).
fn web_link() {
    let base = PathBuf::from(env::var_os("ProgramFiles").unwrap_or_else(|| r"C:\Program Files".into()));
    let _ = Command::new(crate::system32(r"WindowsPowerShell\v1.0\powershell.exe"))
        .args(["-NoProfile", "-WindowStyle", "Hidden", "-ExecutionPolicy", "Bypass", "-File"])
        .arg(base.join(r"CachyWin\CachyWin-WebLink.ps1"))
        .spawn();
}

unsafe fn menu(h: HWND, item: Option<usize>) {
    let path = item.and_then(|i| DESK.with_borrow(|d| d.items.get(i).map(|x| x.path.clone())));
    let entries: &[(usize, &str)] = match &path {
        Some(p) if p.is_dir() => &[(1, "Apri"), (3, "Elimina")],
        Some(_) => &[(1, "Apri"), (2, "Esegui come amministratore"), (3, "Elimina")],
        None => &[(4, "Crea collegamento Web..."), (5, "Apri cartella Desktop"), (6, "Aggiorna")],
    };
    unsafe {
        let m = CreatePopupMenu();
        for (id, text) in entries {
            AppendMenuW(m, MF_STRING, *id, wide(text).as_ptr());
        }
        let mut p = POINT { x: 0, y: 0 };
        GetCursorPos(&mut p);
        // The menu needs a foreground owner, or a click elsewhere would not close it. Not this window: it is as large as the
        // screen, and the bar hides itself when such a window is in front.
        let owner = CreateWindowExW(WS_EX_TOOLWINDOW, wide("Static").as_ptr(), null(), WS_POPUP | WS_VISIBLE, p.x, p.y, 0, 0, null_mut(), null_mut(), null_mut(), null());
        SetForegroundWindow(owner);
        let id = TrackPopupMenu(m, TPM_RETURNCMD | TPM_RIGHTBUTTON, p.x, p.y, 0, owner, null());
        DestroyWindow(owner);
        DestroyMenu(m);
        match (id, path) {
            (1, Some(p)) => open(p, None),
            (2, Some(p)) => open(p, Some("runas")),
            (3, Some(p)) => delete(p),
            (4, _) => web_link(),
            (5, _) => folder(&FOLDERID_Desktop).into_iter().for_each(|d| open(d, None)),
            (6, _) => refresh(h),
            _ => {}
        }
    }
}

/// Mouse messages of the window. `at`: client coordinates.
pub unsafe fn mouse(h: HWND, msg: u32, at: (i32, i32)) {
    let hit = DESK.with_borrow(|d| d.at(at));
    DESK.with_borrow_mut(|d| d.select(h, hit));
    match msg {
        WM_LBUTTONDBLCLK => {
            if let Some(p) = hit.and_then(|i| DESK.with_borrow(|d| d.items.get(i).map(|x| x.path.clone()))) {
                open(p, None);
            }
        }
        WM_RBUTTONUP => unsafe { menu(h, hit) },
        _ => {}
    }
}

/// Tells the window when something changes in the folders.
pub fn watch(h: HWND) {
    let h = h as isize;
    std::thread::spawn(move || unsafe {
        let what = FILE_NOTIFY_CHANGE_FILE_NAME | FILE_NOTIFY_CHANGE_DIR_NAME | FILE_NOTIFY_CHANGE_LAST_WRITE;
        let w: Vec<_> = folders().iter().map(|d| FindFirstChangeNotificationW(wide(d).as_ptr(), 0, what)).filter(|&n| n as isize != -1).collect();
        while !w.is_empty() {
            let i = WaitForMultipleObjects(w.len() as u32, w.as_ptr(), 0, INFINITE) as usize;
            if i >= w.len() {
                return;
            }
            std::thread::sleep(Duration::from_millis(400)); // a copy or an installer makes many changes in a row
            w.iter().for_each(|&n| {
                if windows_sys::Win32::System::Threading::WaitForSingleObject(n, 0) == 0 {
                    FindNextChangeNotification(n);
                }
            });
            PostMessageW(h as HWND, REFRESH, 0, 0);
        }
    });
}

#[cfg(test)]
mod tests {
    use super::cell;

    #[test]
    fn columns_top_to_bottom() {
        assert_eq!(cell(0, 700, (92, 98)), (0, 0));
        assert_eq!(cell(6, 700, (92, 98)), (0, 588));
        assert_eq!(cell(7, 700, (92, 98)), (92, 0));
        assert_eq!(cell(3, 50, (92, 98)), (276, 0)); // never zero rows
    }
}
