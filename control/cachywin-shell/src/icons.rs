//! The desktop icons, drawn on the wallpaper window: Explorer drew them, and WinRust's own desktop needs Explorer running.
//! They are the files of the user's Desktop folder and of the public one, in columns sorted by name on the main monitor.
//! Double click opens, right click has a menu, a drag moves an icon to another cell of the grid (docs/SHELL.md). Moved icons
//! are kept in %LOCALAPPDATA%\CachyWin\desktop-icons.txt (`column,row,name`); there is no drag and drop with other programs.
use std::{cell::RefCell, collections::{BTreeMap, HashSet}, env, fs, os::windows::{ffi::OsStrExt, fs::MetadataExt}, path::{Path, PathBuf}, process::Command, ptr::{null, null_mut}, time::Duration};
use windows_sys::{
    core::GUID,
    Win32::{
        Foundation::{HWND, POINT, RECT, SIZE},
        Graphics::Gdi::*,
        Storage::FileSystem::{FindFirstChangeNotificationW, FindNextChangeNotification, FILE_ATTRIBUTE_HIDDEN, FILE_NOTIFY_CHANGE_DIR_NAME, FILE_NOTIFY_CHANGE_FILE_NAME, FILE_NOTIFY_CHANGE_LAST_WRITE},
        System::{Com::{CoInitializeEx, CoTaskMemFree, COINIT_APARTMENTTHREADED}, Registry::{RegDeleteKeyValueW, RegSetKeyValueW, HKEY_CURRENT_USER, REG_SZ}, Threading::{WaitForMultipleObjects, INFINITE}},
        UI::{Controls::{ImageList_GetIcon, ILD_TRANSPARENT}, HiDpi::{GetDpiForMonitor, MDT_EFFECTIVE_DPI}, Input::KeyboardAndMouse::{ReleaseCapture, SetCapture, TrackMouseEvent, TME_LEAVE, TRACKMOUSEEVENT}, Shell::*, WindowsAndMessaging::*},
    },
};

/// Offers "hide icons"; the value exists only while they are hidden.
const HIDE: &str = r"Software\CachyWin\Shell";
pub const REFRESH: u32 = WM_APP + 1;
const IMAGE_LIST: GUID = GUID::from_u128(0x46eb5926_582e_4017_9fdf_e8998daa0950);

struct Item {
    path: PathBuf,
    label: Vec<u16>,
    icon: HICON,
}

struct Drag {
    item: usize,
    from: (i32, i32),
    over: Option<(i32, i32)>, // cell under the pointer, once it really moves
}

#[derive(Default)]
struct Desk {
    items: Vec<Item>,
    selected: Option<usize>,
    hover: Option<usize>,
    cells: Vec<(i32, i32)>,
    places: BTreeMap<String, (i32, i32)>,
    drag: Option<Drag>,
    hidden: bool,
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

fn name(p: &Path) -> String {
    p.file_name().map(|n| n.to_string_lossy().to_lowercase()).unwrap_or_default()
}

/// A cell for each name: the chosen one if it is on the grid and free, for the others the free ones, column by column.
fn arrange(names: &[String], places: &BTreeMap<String, (i32, i32)>, cols: i32, rows: i32) -> Vec<(i32, i32)> {
    let (cols, rows) = (cols.max(1), rows.max(1));
    let mut taken = HashSet::new();
    let kept: Vec<_> = names.iter().map(|n| places.get(n).copied().filter(|&(c, r)| (0..cols).contains(&c) && (0..rows).contains(&r) && taken.insert((c, r)))).collect();
    let mut free = (0..).map(|i| (i / rows, i % rows)).filter(|c| !taken.contains(c));
    kept.into_iter().map(|k| k.unwrap_or_else(|| free.next().unwrap_or_default())).collect()
}

fn places_file() -> Option<PathBuf> {
    env::var_os("LOCALAPPDATA").map(|d| PathBuf::from(d).join(r"CachyWin\desktop-icons.txt"))
}

fn parse_places(t: &str) -> BTreeMap<String, (i32, i32)> {
    t.lines().filter_map(|l| {
        let mut p = l.splitn(3, ',');
        let (c, r, n) = (p.next()?.parse().ok()?, p.next()?.parse().ok()?, p.next()?);
        Some((n.to_string(), (c, r)))
    }).collect()
}

fn hidden() -> bool {
    crate::autostart::user_value(HIDE, "HideIcons").is_some()
}

impl Desk {
    fn cell_size(&self) -> (i32, i32) {
        let dpi = self.area.map_or(96, |a| a.1);
        (92 * dpi / 96, 98 * dpi / 96)
    }
    fn margin(&self) -> i32 {
        8 * self.area.map_or(96, |a| a.1) / 96
    }
    fn grid(&self) -> (i32, i32) {
        let (Some((a, _)), (w, h), m) = (self.area, self.cell_size(), self.margin()) else { return (1, 1) };
        (((a.right - a.left - 2 * m) / w).max(1), ((a.bottom - a.top - 2 * m) / h).max(1))
    }
    fn cell_rect(&self, c: (i32, i32)) -> RECT {
        let (Some((a, _)), (w, h), m) = (self.area, self.cell_size(), self.margin()) else { return unsafe { std::mem::zeroed() } };
        let (left, top) = (a.left + m + c.0 * w, a.top + m + c.1 * h);
        RECT { left, top, right: left + w, bottom: top + h }
    }
    fn rect(&self, i: usize) -> RECT {
        self.cell_rect(self.cells.get(i).copied().unwrap_or((-9, -9)))
    }
    fn cell_at(&self, p: (i32, i32)) -> Option<(i32, i32)> {
        let ((a, _), (w, h), m, (cols, rows)) = (self.area?, self.cell_size(), self.margin(), self.grid());
        let c = ((p.0 - a.left - m).div_euclid(w), (p.1 - a.top - m).div_euclid(h));
        ((0..cols).contains(&c.0) && (0..rows).contains(&c.1)).then_some(c)
    }
    fn arrange(&mut self) {
        let names: Vec<_> = self.items.iter().map(|i| name(&i.path)).collect();
        let (cols, rows) = self.grid();
        self.cells = arrange(&names, &self.places, cols, rows);
    }
    /// The icon goes to that cell; the one that is there takes its place.
    fn put(&mut self, i: usize, c: (i32, i32)) {
        let old = self.cells[i];
        // everybody else stays where they are, also those that had only been sorted there
        for (k, it) in self.items.iter().enumerate() {
            self.places.insert(name(&it.path), if k == i { c } else if self.cells[k] == c { old } else { self.cells[k] });
        }
        self.arrange();
        if let Some(f) = places_file() {
            let _ = fs::write(f, self.places.iter().map(|(n, (c, r))| format!("{c},{r},{n}\n")).collect::<String>());
        }
    }
    fn at(&self, p: (i32, i32)) -> Option<usize> {
        if self.hidden {
            return None;
        }
        (0..self.items.len()).find(|&i| {
            let r = self.rect(i);
            (r.left..r.right).contains(&p.0) && (r.top..r.bottom).contains(&p.1)
        })
    }
    fn point(&mut self, h: HWND, new: Option<usize>) {
        if self.hover != new {
            for i in [self.hover, new].into_iter().flatten() {
                unsafe { InvalidateRect(h, &self.rect(i), 0) };
            }
            self.hover = new;
        }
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
        d.hover = None;
        d.drag = None;
        d.hidden = hidden();
        d.places = places_file().and_then(|f| fs::read_to_string(f).ok()).map(|t| parse_places(&t)).unwrap_or_default();
        d.arrange();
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
            DESK.with_borrow_mut(|d| {
                d.area = Some((r, dpi as i32));
                d.arrange();
            });
        }
    }
}

pub unsafe fn paint(dc: HDC, dirty: &RECT) {
    DESK.with_borrow(|d| unsafe {
        if d.hidden {
            return;
        }
        if let Some(c) = d.drag.as_ref().and_then(|g| g.over) {
            shade(dc, &d.cell_rect(c), 60);
        }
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
            if d.selected == Some(i) || d.hover == Some(i) {
                shade(dc, &r, if d.selected == Some(i) { 90 } else { 45 });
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

/// Half-transparent light rectangle under an icon.
unsafe fn shade(dc: HDC, r: &RECT, alpha: u8) {
    unsafe {
        let m = CreateCompatibleDC(dc);
        let b = CreateCompatibleBitmap(dc, 1, 1);
        let old = SelectObject(m, b);
        SetPixel(m, 0, 0, 0x00ff_d0a0);
        let f = BLENDFUNCTION { BlendOp: AC_SRC_OVER as u8, BlendFlags: 0, SourceConstantAlpha: alpha, AlphaFormat: 0 };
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

fn new_folder() {
    let Some(d) = folder(&FOLDERID_Desktop) else { return };
    let _ = (1..100).map(|n| d.join(if n == 1 { "Nuova cartella".to_string() } else { format!("Nuova cartella ({n})") })).find(|p| !p.exists()).map(fs::create_dir);
}

fn set_hidden(on: bool) {
    let (key, value, one) = (wide(HIDE), wide("HideIcons"), wide("1"));
    unsafe {
        if on {
            RegSetKeyValueW(HKEY_CURRENT_USER, key.as_ptr(), value.as_ptr(), REG_SZ, one.as_ptr().cast(), 4);
        } else {
            RegDeleteKeyValueW(HKEY_CURRENT_USER, key.as_ptr(), value.as_ptr());
        }
    }
}

fn program(rest: &str) -> PathBuf {
    PathBuf::from(env::var_os("ProgramFiles").unwrap_or_else(|| r"C:\Program Files".into())).join(rest)
}

fn orbit(page: &str) {
    let _ = Command::new(program(r"CachyWin\orbit.exe")).args(["--page", page]).spawn();
}

fn terminal(at: Option<PathBuf>) {
    let Some(at) = at else { return };
    if Command::new(program(r"WezTerm\wezterm-gui.exe")).args(["start", "--cwd"]).arg(&at).spawn().is_err() {
        let _ = Command::new("powershell.exe").current_dir(at).spawn();
    }
}

unsafe fn menu(h: HWND, item: Option<usize>) {
    let path = item.and_then(|i| DESK.with_borrow(|d| d.items.get(i).map(|x| x.path.clone())));
    let shown = !hidden();
    let entries: &[(usize, &str)] = match &path {
        Some(p) if p.is_dir() => &[(1, "Apri"), (12, "Apri nel terminale"), (0, ""), (3, "Elimina")],
        Some(_) => &[(1, "Apri"), (2, "Esegui come amministratore"), (0, ""), (3, "Elimina")],
        None => &[
            (7, "Nuova cartella"), (4, "Crea collegamento Web..."), (0, ""), (5, "Apri cartella Desktop"), (12, "Apri nel terminale"), (0, ""),
            (8, "Mostra icone"), (9, "Ordina per nome"), (6, "Aggiorna"), (0, ""), (10, "Temi e sfondo"), (11, "Impostazioni schermo"),
        ],
    };
    unsafe {
        let m = CreatePopupMenu();
        for (id, text) in entries {
            let kind = if *id == 0 { MF_SEPARATOR } else if *id == 8 && shown { MF_STRING | MF_CHECKED } else { MF_STRING };
            AppendMenuW(m, kind, *id, wide(text).as_ptr());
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
            (7, _) => new_folder(),
            (8, _) => {
                set_hidden(shown);
                refresh(h);
            }
            (9, _) => {
                places_file().into_iter().for_each(|f| drop(fs::remove_file(f)));
                refresh(h);
            }
            (10, _) => orbit("estetica"),
            (11, _) => crate::autostart::run("ms-settings:display"),
            (12, p) => terminal(p.or_else(|| folder(&FOLDERID_Desktop))),
            _ => {}
        }
    }
}

/// Mouse messages of the window. `at`: client coordinates.
pub unsafe fn mouse(h: HWND, msg: u32, at: (i32, i32)) {
    let hit = DESK.with_borrow(|d| d.at(at));
    match msg {
        WM_MOUSEMOVE => {
            let mut t = TRACKMOUSEEVENT { cbSize: size_of::<TRACKMOUSEEVENT>() as u32, dwFlags: TME_LEAVE, hwndTrack: h, dwHoverTime: 0 };
            unsafe { TrackMouseEvent(&mut t) };
            DESK.with_borrow_mut(|d| {
                d.point(h, hit);
                let target = d.cell_at(at);
                let Some(g) = &mut d.drag else { return };
                let limit = unsafe { GetSystemMetrics(SM_CXDRAG) }.max(4) * 2;
                if g.over.is_none() && (at.0 - g.from.0).abs() < limit && (at.1 - g.from.1).abs() < limit {
                    return;
                }
                let old = g.over;
                let new = target.or(old);
                g.over = new;
                if old != new {
                    for c in [old, new].into_iter().flatten() {
                        unsafe { InvalidateRect(h, &d.cell_rect(c), 0) };
                    }
                }
            });
        }
        WM_LBUTTONUP => {
            unsafe { ReleaseCapture() };
            DESK.with_borrow_mut(|d| {
                if let Some(Drag { item, over: Some(c), .. }) = d.drag.take() {
                    if item < d.items.len() {
                        d.put(item, c);
                    }
                    unsafe { InvalidateRect(h, null(), 0) };
                }
            });
        }
        _ => DESK.with_borrow_mut(|d| {
            d.select(h, hit);
            d.drag = hit.filter(|_| msg == WM_LBUTTONDOWN).map(|item| Drag { item, from: at, over: None });
            if d.drag.is_some() {
                unsafe { SetCapture(h) };
            }
        }),
    }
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

pub fn leave(h: HWND) {
    DESK.with_borrow_mut(|d| d.point(h, None));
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
    use super::*;

    #[test]
    fn chosen_cells_first_then_columns() {
        let n: Vec<String> = ["a", "b", "c", "d"].map(String::from).into();
        let none = BTreeMap::new();
        assert_eq!(arrange(&n, &none, 5, 3), [(0, 0), (0, 1), (0, 2), (1, 0)]);
        let p = BTreeMap::from([("c".to_string(), (0, 0)), ("d".to_string(), (9, 9)), ("b".to_string(), (0, 0))]);
        // b keeps the shared cell, c and d (off the grid) are sorted in
        assert_eq!(arrange(&n, &p, 5, 3), [(0, 1), (0, 0), (0, 2), (1, 0)]);
        assert_eq!(arrange(&n[..2], &none, 0, 0), [(0, 0), (1, 0)]); // never zero rows
    }

    #[test]
    fn places_survive_commas_in_names() {
        assert_eq!(parse_places("1,2,a, b.lnk\nbad\n"), BTreeMap::from([("a, b.lnk".to_string(), (1, 2))]));
    }
}
