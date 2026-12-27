//! The wallpaper. Without Explorer nobody owns a desktop window and the screen behind the programs stays black, so this
//! one sits below everything and paints %LOCALAPPDATA%\CachyWin\wallpaper.bmp (kept up to date by `wallpaper`), filling each
//! monitor and cropping what does not fit. The picture is read only while painting; without it the background is black.
//! The icons on top of it are in `icons`.
use crate::{icons, wallpaper, watch};
use std::{env, path::PathBuf, ptr::{null, null_mut}, sync::atomic::{AtomicIsize, Ordering::Relaxed}};
use windows_sys::Win32::{
    Foundation::{HWND, LPARAM, LRESULT, RECT, WPARAM},
    Graphics::Gdi::*,
    System::{Com::{CoInitializeEx, COINIT_APARTMENTTHREADED}, LibraryLoader::{GetProcAddress, LoadLibraryExW, LOAD_LIBRARY_SEARCH_SYSTEM32}},
    UI::{Controls::WM_MOUSELEAVE, HiDpi::{SetThreadDpiAwarenessContext, DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2}, WindowsAndMessaging::*},
};

static WINDOW: AtomicIsize = AtomicIsize::new(0);

fn wide(s: &str) -> Vec<u16> {
    s.encode_utf16().chain([0]).collect()
}

fn file() -> Option<PathBuf> {
    env::var_os("LOCALAPPDATA").map(|d| PathBuf::from(d).join(r"CachyWin\wallpaper.bmp")).filter(|p| p.is_file())
}

/// The part of a `w` x `h` picture that fills a `mw` x `mh` monitor without distortion: (x, y, width, height).
pub fn cover(w: i32, h: i32, mw: i32, mh: i32) -> (i32, i32, i32, i32) {
    let (w64, h64, mw, mh) = (i64::from(w), i64::from(h), i64::from(mw.max(1)), i64::from(mh.max(1)));
    if w64 * mh > h64 * mw {
        let cw = (h64 * mw / mh) as i32;
        ((w - cw) / 2, 0, cw, h)
    } else {
        let ch = (w64 * mh / mw) as i32;
        (0, (h - ch) / 2, w, ch)
    }
}

struct Paint {
    dst: HDC,
    src: HDC,
    size: (i32, i32),
    origin: (i32, i32),
}

unsafe extern "system" fn monitor(_: HMONITOR, _: HDC, r: *mut RECT, p: LPARAM) -> i32 {
    let (r, p) = unsafe { (&*r, &*(p as *const Paint)) };
    let (mw, mh) = (r.right - r.left, r.bottom - r.top);
    let (x, y, w, h) = cover(p.size.0, p.size.1, mw, mh);
    unsafe { StretchBlt(p.dst, r.left - p.origin.0, r.top - p.origin.1, mw, mh, p.src, x, y, w, h, SRCCOPY) };
    1
}

unsafe fn paint(hwnd: HWND) {
    unsafe {
        let mut ps: PAINTSTRUCT = std::mem::zeroed();
        let screen = BeginPaint(hwnd, &mut ps);
        // picture and icons are composed aside and copied once: no flicker on selection
        let r = ps.rcPaint;
        let (w, h) = (r.right - r.left, r.bottom - r.top);
        let dc = CreateCompatibleDC(screen);
        let page = CreateCompatibleBitmap(screen, w.max(1), h.max(1));
        let first = SelectObject(dc, page);
        SetViewportOrgEx(dc, -r.left, -r.top, null_mut());
        FillRect(dc, &r, GetStockObject(BLACK_BRUSH));
        if let Some(p) = file() {
            let bmp = LoadImageW(null_mut(), wide(&p.to_string_lossy()).as_ptr(), IMAGE_BITMAP, 0, 0, LR_LOADFROMFILE | LR_CREATEDIBSECTION);
            if !bmp.is_null() {
                let mut b: BITMAP = std::mem::zeroed();
                GetObjectW(bmp, size_of::<BITMAP>() as i32, (&mut b as *mut BITMAP).cast());
                let src = CreateCompatibleDC(dc);
                let old = SelectObject(src, bmp);
                SetStretchBltMode(dc, HALFTONE);
                SetBrushOrgEx(dc, 0, 0, null_mut());
                let origin = (GetSystemMetrics(SM_XVIRTUALSCREEN), GetSystemMetrics(SM_YVIRTUALSCREEN));
                let job = Paint { dst: dc, src, size: (b.bmWidth, b.bmHeight), origin };
                EnumDisplayMonitors(null_mut(), null(), Some(monitor), &job as *const Paint as LPARAM);
                SelectObject(src, old);
                DeleteDC(src);
                DeleteObject(bmp);
            }
        }
        icons::paint(dc, &r);
        BitBlt(screen, r.left, r.top, w, h, dc, r.left, r.top, SRCCOPY);
        SelectObject(dc, first);
        DeleteObject(page);
        DeleteDC(dc);
        EndPaint(hwnd, &ps);
    }
}

unsafe extern "system" fn wndproc(h: HWND, m: u32, w: WPARAM, l: LPARAM) -> LRESULT {
    unsafe {
        match m {
            WM_PAINT => paint(h),
            WM_ERASEBKGND => return 1,
            WM_MOUSEACTIVATE => return MA_NOACTIVATE as LRESULT,
            WM_DISPLAYCHANGE | WM_DPICHANGED => {
                place(h);
                watch::moved();
            }
            WM_SETTINGCHANGE if w as u32 == SPI_SETDESKWALLPAPER => wallpaper::sync(h),
            wallpaper::READY => {
                InvalidateRect(h, null(), 0);
            }
            WM_SETTINGCHANGE if w as u32 == SPI_SETWORKAREA => { // the bar took or gave back its space, or Windows forgot it
                place(h);
                watch::moved();
            }
            icons::REFRESH => icons::refresh(h),
            WM_LBUTTONDOWN | WM_LBUTTONUP | WM_MOUSEMOVE | WM_RBUTTONDOWN | WM_RBUTTONUP | WM_LBUTTONDBLCLK => icons::mouse(h, m, ((l & 0xffff) as i16 as i32, (l >> 16 & 0xffff) as i16 as i32)),
            WM_MOUSELEAVE => icons::leave(h),
            // never above another window, whoever asks
            WM_WINDOWPOSCHANGING => (*(l as *mut WINDOWPOS)).hwndInsertAfter = HWND_BOTTOM,
            WM_CLOSE => {
                taskman(null_mut());
                DestroyWindow(h);
            }
            WM_DESTROY => PostQuitMessage(0),
            _ => return DefWindowProcW(h, m, w, l),
        }
    }
    0
}

unsafe fn place(h: HWND) {
    unsafe {
        let (x, y) = (GetSystemMetrics(SM_XVIRTUALSCREEN), GetSystemMetrics(SM_YVIRTUALSCREEN));
        let (w, t) = (GetSystemMetrics(SM_CXVIRTUALSCREEN), GetSystemMetrics(SM_CYVIRTUALSCREEN));
        icons::layout((x, y));
        SetWindowPos(h, HWND_BOTTOM, x, y, w, t, SWP_NOACTIVATE | SWP_SHOWWINDOW);
        InvalidateRect(h, null(), 0);
    }
}

/// Menus follow the dark or light mode of Windows, as in Explorer (uxtheme ordinal 135, SetPreferredAppMode: 1 = allow).
unsafe fn dark_menus() {
    unsafe {
        let lib = LoadLibraryExW(wide("uxtheme.dll").as_ptr(), null_mut(), LOAD_LIBRARY_SEARCH_SYSTEM32);
        if let Some(f) = GetProcAddress(lib, 135 as *const u8) {
            std::mem::transmute::<unsafe extern "system" fn() -> isize, unsafe extern "system" fn(i32) -> i32>(f)(1);
        }
    }
}

/// Not in the headers, but what every shell calls: with a task manager window registered Windows really hides what is
/// minimised (ARW_HIDE), instead of leaving a small title bar on the desktop.
unsafe fn taskman(h: HWND) {
    unsafe {
        let lib = LoadLibraryExW(wide("user32.dll").as_ptr(), null_mut(), LOAD_LIBRARY_SEARCH_SYSTEM32);
        if let Some(f) = GetProcAddress(lib, c"SetTaskmanWindow".as_ptr().cast()) {
            std::mem::transmute::<unsafe extern "system" fn() -> isize, unsafe extern "system" fn(HWND) -> i32>(f)(h);
        }
    }
}

pub fn show() {
    std::thread::spawn(|| unsafe {
        // real pixels: otherwise Windows would stretch picture and text on scaled screens
        SetThreadDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
        CoInitializeEx(null(), COINIT_APARTMENTTHREADED as u32); // icons come from shell extensions
        dark_menus();
        let class = wide("CachyWinDesktop");
        let mut wc: WNDCLASSW = std::mem::zeroed();
        wc.style = CS_DBLCLKS;
        wc.lpfnWndProc = Some(wndproc);
        wc.lpszClassName = class.as_ptr();
        wc.hCursor = LoadCursorW(null_mut(), IDC_ARROW);
        RegisterClassW(&wc);
        let h = CreateWindowExW(WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE, class.as_ptr(), null(), WS_POPUP, 0, 0, 1, 1, null_mut(), null_mut(), null_mut(), null());
        if h.is_null() {
            return;
        }
        WINDOW.store(h as isize, Relaxed);
        taskman(h);
        place(h);
        icons::refresh(h);
        icons::watch(h);
        wallpaper::sync(h);
        let mut m: MSG = std::mem::zeroed();
        while GetMessageW(&mut m, null_mut(), 0, 0) > 0 {
            DispatchMessageW(&m);
        }
    });
}

/// Before Explorer takes the desktop back.
pub fn hide() {
    let h = WINDOW.swap(0, Relaxed);
    if h != 0 {
        unsafe { PostMessageW(h as HWND, WM_CLOSE, 0, 0) };
    }
}

#[cfg(test)]
mod tests {
    use super::cover;

    #[test]
    fn crops_the_long_side_only() {
        assert_eq!(cover(1920, 1200, 1280, 800), (0, 0, 1920, 1200));
        assert_eq!(cover(1920, 1200, 1920, 1080), (0, 60, 1920, 1080));
        assert_eq!(cover(1920, 1200, 1080, 1920), (622, 0, 675, 1200));
    }
}
