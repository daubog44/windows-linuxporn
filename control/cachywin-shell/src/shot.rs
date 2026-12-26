//! Screenshots. Smooth only shows what a screenshot program puts on the clipboard, and the Snipping Tool is not installed:
//! Print Screen and Win+Shift+S freeze the picture, a drag chooses the part, a click takes the whole monitor, Esc or the
//! right button gives up. The result goes to the clipboard, and from there into Smooth's pill and its Win+V list.
use std::{ptr::{null, null_mut}, sync::atomic::{AtomicBool, Ordering::SeqCst}};
use windows_sys::Win32::{
    Foundation::{GlobalFree, HWND, LPARAM, LRESULT, POINT, RECT, WPARAM},
    Graphics::Gdi::*,
    System::{DataExchange::{CloseClipboard, EmptyClipboard, OpenClipboard, SetClipboardData}, Memory::{GlobalAlloc, GlobalLock, GlobalUnlock, GMEM_MOVEABLE}, Ole::CF_DIB},
    UI::{HiDpi::{SetThreadDpiAwarenessContext, DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2}, Input::KeyboardAndMouse::{ReleaseCapture, SetCapture, SetFocus, VK_ESCAPE}, WindowsAndMessaging::*},
};

static BUSY: AtomicBool = AtomicBool::new(false);

struct Shot {
    clear: HDC,
    dim: HDC,
    size: (i32, i32),
    from: Option<(i32, i32)>,
    to: (i32, i32),
    done: Option<RECT>,
}

fn wide(s: &str) -> Vec<u16> {
    s.encode_utf16().chain([0]).collect()
}

/// The rectangle between two corners, inside the picture.
pub fn area(a: (i32, i32), b: (i32, i32), size: (i32, i32)) -> RECT {
    let c = |v: i32, m: i32| v.clamp(0, m);
    RECT { left: c(a.0.min(b.0), size.0), top: c(a.1.min(b.1), size.1), right: c(a.0.max(b.0), size.0), bottom: c(a.1.max(b.1), size.1) }
}

fn point(l: LPARAM) -> (i32, i32) {
    ((l & 0xffff) as i16 as i32, (l >> 16 & 0xffff) as i16 as i32)
}

unsafe extern "system" fn proc(h: HWND, m: u32, w: WPARAM, l: LPARAM) -> LRESULT {
    unsafe {
        let s = GetWindowLongPtrW(h, GWLP_USERDATA) as *mut Shot;
        if s.is_null() {
            return DefWindowProcW(h, m, w, l);
        }
        let s = &mut *s;
        match m {
            WM_ERASEBKGND => return 1,
            WM_PAINT => {
                let mut ps: PAINTSTRUCT = std::mem::zeroed();
                let screen = BeginPaint(h, &mut ps);
                let r = ps.rcPaint;
                let (pw, ph) = ((r.right - r.left).max(1), (r.bottom - r.top).max(1));
                let dc = CreateCompatibleDC(screen);
                let page = CreateCompatibleBitmap(screen, pw, ph);
                let old = SelectObject(dc, page);
                BitBlt(dc, 0, 0, pw, ph, s.dim, r.left, r.top, SRCCOPY);
                if let Some(f) = s.from {
                    let a = area(f, s.to, s.size);
                    BitBlt(dc, a.left - r.left, a.top - r.top, a.right - a.left, a.bottom - a.top, s.clear, a.left, a.top, SRCCOPY);
                    let b = CreateSolidBrush(0x00bf_d42d); // #2dd4bf
                    FrameRect(dc, &RECT { left: a.left - r.left - 1, top: a.top - r.top - 1, right: a.right - r.left + 1, bottom: a.bottom - r.top + 1 }, b);
                    DeleteObject(b);
                }
                BitBlt(screen, r.left, r.top, pw, ph, dc, 0, 0, SRCCOPY);
                SelectObject(dc, old);
                DeleteObject(page);
                DeleteDC(dc);
                EndPaint(h, &ps);
            }
            WM_LBUTTONDOWN => {
                s.from = Some(point(l));
                s.to = point(l);
                SetCapture(h);
            }
            WM_MOUSEMOVE if s.from.is_some() => {
                let f = s.from.unwrap_or_default();
                let (a, b) = (area(f, s.to, s.size), area(f, point(l), s.size));
                s.to = point(l);
                let u = RECT { left: a.left.min(b.left) - 2, top: a.top.min(b.top) - 2, right: a.right.max(b.right) + 2, bottom: a.bottom.max(b.bottom) + 2 };
                InvalidateRect(h, &u, 0);
            }
            WM_LBUTTONUP if s.from.is_some() => {
                let a = area(s.from.unwrap_or_default(), point(l), s.size);
                s.done = Some(if a.right - a.left < 4 || a.bottom - a.top < 4 { monitor_at(h, point(l)) } else { a });
                ReleaseCapture();
                DestroyWindow(h);
            }
            WM_KEYDOWN if w as u16 == VK_ESCAPE => {
                DestroyWindow(h);
            }
            WM_RBUTTONUP | WM_DISPLAYCHANGE => {
                DestroyWindow(h);
            }
            WM_ACTIVATE if w & 0xffff == 0 && s.from.is_none() => {
                PostMessageW(h, WM_CLOSE, 0, 0);
            }
            WM_DESTROY => {
                SetWindowLongPtrW(h, GWLP_USERDATA, 0);
                PostQuitMessage(0);
            }
            _ => return DefWindowProcW(h, m, w, l),
        }
    }
    0
}

unsafe fn monitor_at(h: HWND, p: (i32, i32)) -> RECT {
    unsafe {
        let mut o = POINT { x: 0, y: 0 };
        ClientToScreen(h, &mut o);
        let mut i: MONITORINFO = std::mem::zeroed();
        i.cbSize = size_of::<MONITORINFO>() as u32;
        GetMonitorInfoW(MonitorFromPoint(POINT { x: p.0 + o.x, y: p.1 + o.y }, MONITOR_DEFAULTTONEAREST), &mut i);
        let r = i.rcMonitor;
        RECT { left: r.left - o.x, top: r.top - o.y, right: r.right - o.x, bottom: r.bottom - o.y }
    }
}

unsafe fn picture(screen: HDC, w: i32, h: i32) -> (HDC, HBITMAP, HGDIOBJ) {
    unsafe {
        let dc = CreateCompatibleDC(screen);
        let b = CreateCompatibleBitmap(screen, w, h);
        let old = SelectObject(dc, b);
        (dc, b, old)
    }
}

/// As a 32 bit DIB, without an owner window: Smooth then takes it for a screenshot.
unsafe fn copy(from: HDC, r: &RECT) {
    unsafe {
        let (w, h) = (r.right - r.left, r.bottom - r.top);
        let (dc, bmp, old) = picture(from, w, h);
        BitBlt(dc, 0, 0, w, h, from, r.left, r.top, SRCCOPY);
        SelectObject(dc, old);
        let head = size_of::<BITMAPINFOHEADER>();
        let mut i: BITMAPINFO = std::mem::zeroed();
        i.bmiHeader = BITMAPINFOHEADER { biSize: head as u32, biWidth: w, biHeight: h, biPlanes: 1, biBitCount: 32, biCompression: BI_RGB, biSizeImage: (w * h * 4) as u32, ..std::mem::zeroed() };
        let mem = GlobalAlloc(GMEM_MOVEABLE, head + (w * h * 4) as usize);
        let p = GlobalLock(mem).cast::<u8>();
        if !p.is_null() {
            GetDIBits(dc, bmp, 0, h as u32, p.add(head).cast(), &mut i, DIB_RGB_COLORS);
            p.cast::<BITMAPINFOHEADER>().write_unaligned(i.bmiHeader);
            GlobalUnlock(mem);
            let open = (0..20).any(|n| {
                if n > 0 {
                    std::thread::sleep(std::time::Duration::from_millis(25)); // someone else is reading it
                }
                OpenClipboard(null_mut()) != 0
            });
            let kept = open && EmptyClipboard() != 0 && !SetClipboardData(CF_DIB as u32, mem).is_null();
            if open {
                CloseClipboard();
            }
            if !kept {
                GlobalFree(mem);
            }
        }
        DeleteObject(bmp);
        DeleteDC(dc);
    }
}

pub fn take() {
    if BUSY.swap(true, SeqCst) {
        return;
    }
    std::thread::spawn(|| {
        unsafe { run() };
        BUSY.store(false, SeqCst);
    });
}

unsafe fn run() {
    unsafe {
        SetThreadDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
        let (x, y) = (GetSystemMetrics(SM_XVIRTUALSCREEN), GetSystemMetrics(SM_YVIRTUALSCREEN));
        let (w, t) = (GetSystemMetrics(SM_CXVIRTUALSCREEN), GetSystemMetrics(SM_CYVIRTUALSCREEN));
        let screen = GetDC(null_mut());
        let (clear, cb, co) = picture(screen, w, t);
        let (dim, db, dold) = picture(screen, w, t);
        BitBlt(clear, 0, 0, w, t, screen, x, y, SRCCOPY | CAPTUREBLT);
        let f = BLENDFUNCTION { BlendOp: AC_SRC_OVER as u8, BlendFlags: 0, SourceConstantAlpha: 140, AlphaFormat: 0 };
        PatBlt(dim, 0, 0, w, t, BLACKNESS);
        AlphaBlend(dim, 0, 0, w, t, clear, 0, 0, w, t, f);
        ReleaseDC(null_mut(), screen);
        let mut s = Shot { clear, dim, size: (w, t), from: None, to: (0, 0), done: None };
        let class = wide("CachyWinShot");
        let mut wc: WNDCLASSW = std::mem::zeroed();
        wc.lpfnWndProc = Some(proc);
        wc.lpszClassName = class.as_ptr();
        wc.hCursor = LoadCursorW(null_mut(), IDC_CROSS);
        RegisterClassW(&wc);
        let h = CreateWindowExW(WS_EX_TOOLWINDOW | WS_EX_TOPMOST, class.as_ptr(), null(), WS_POPUP, x, y, w, t, null_mut(), null_mut(), null_mut(), null());
        if !h.is_null() {
            SetWindowLongPtrW(h, GWLP_USERDATA, &mut s as *mut Shot as isize);
            ShowWindow(h, SW_SHOW);
            SetForegroundWindow(h);
            SetFocus(h);
            let mut m: MSG = std::mem::zeroed();
            while GetMessageW(&mut m, null_mut(), 0, 0) > 0 {
                DispatchMessageW(&m);
            }
            if let Some(r) = s.done {
                copy(clear, &r);
            }
        }
        for (dc, b, o) in [(clear, cb, co), (dim, db, dold)] {
            SelectObject(dc, o);
            DeleteObject(b);
            DeleteDC(dc);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::area;

    #[test]
    fn any_corner_first_and_never_outside() {
        let r = area((50, 60), (10, 20), (100, 100));
        assert_eq!((r.left, r.top, r.right, r.bottom), (10, 20, 50, 60));
        let r = area((90, 90), (400, -5), (100, 100));
        assert_eq!((r.left, r.top, r.right, r.bottom), (90, 0, 100, 90));
    }
}
