//! Keeps %LOCALAPPDATA%\CachyWin\wallpaper.bmp equal to the wallpaper chosen in Windows (any format GDI+ reads), scaled down
//! to what the largest monitor needs. `desktop` paints that file, so no decoder stays in memory.
use crate::autostart::{expand, user_value};
use std::{env, fs, path::{Path, PathBuf}, ptr::{null, null_mut}};
use windows_sys::{core::GUID, Win32::{Foundation::{HWND, LPARAM, RECT}, Graphics::{Gdi::{EnumDisplayMonitors, HDC, HMONITOR}, GdiPlus::*}, UI::WindowsAndMessaging::{PostMessageW, WM_APP}}};

pub const READY: u32 = WM_APP + 2;
const BMP: GUID = GUID::from_u128(0x557cf400_1a04_11d3_9a73_0000f81ef32e);
const RGB24: i32 = 0x0002_1808;

fn wide(p: &Path) -> Vec<u16> {
    use std::os::windows::ffi::OsStrExt;
    p.as_os_str().encode_wide().chain([0]).collect()
}

unsafe extern "system" fn largest(_: HMONITOR, _: HDC, r: *mut RECT, p: LPARAM) -> i32 {
    let (r, m) = unsafe { (&*r, &mut *(p as *mut (i32, i32))) };
    *m = (m.0.max(r.right - r.left), m.1.max(r.bottom - r.top));
    1
}

/// Size that still covers a `m` monitor; never larger than the picture.
pub fn fit(w: u32, h: u32, m: (i32, i32)) -> (i32, i32) {
    let k = (f64::from(m.0) / f64::from(w)).max(f64::from(m.1) / f64::from(h)).min(1.0);
    (((f64::from(w) * k).ceil() as i32).max(1), ((f64::from(h) * k).ceil() as i32).max(1))
}

unsafe fn convert(from: &Path, to: &Path) -> bool {
    unsafe {
        let mut m = (0, 0);
        EnumDisplayMonitors(null_mut(), null(), Some(largest), &mut m as *mut _ as LPARAM);
        let (mut token, input) = (0usize, GdiplusStartupInput { GdiplusVersion: 1, DebugEventCallback: 0, SuppressBackgroundThread: 0, SuppressExternalCodecs: 0 });
        if m.0 == 0 || GdiplusStartup(&mut token, &input, null_mut()) != 0 {
            return false;
        }
        let mut ok = false;
        let mut src: *mut GpBitmap = null_mut();
        if GdipCreateBitmapFromFile(wide(from).as_ptr(), &mut src) == 0 {
            let (mut w, mut h) = (0u32, 0u32);
            GdipGetImageWidth(src.cast(), &mut w);
            GdipGetImageHeight(src.cast(), &mut h);
            if w > 0 && h > 0 {
                let (tw, th) = fit(w, h, m);
                let (mut dst, mut g): (*mut GpBitmap, *mut GpGraphics) = (null_mut(), null_mut());
                if GdipCreateBitmapFromScan0(tw, th, 0, RGB24, null(), &mut dst) == 0 {
                    if GdipGetImageGraphicsContext(dst.cast(), &mut g) == 0 {
                        GdipSetInterpolationMode(g, InterpolationModeHighQualityBicubic);
                        GdipDrawImageRectI(g, src.cast(), 0, 0, tw, th);
                        GdipDeleteGraphics(g);
                        ok = GdipSaveImageToFile(dst.cast(), wide(to).as_ptr(), &BMP, null()) == 0;
                    }
                    GdipDisposeImage(dst.cast());
                }
            }
            GdipDisposeImage(src.cast());
        }
        GdiplusShutdown(token);
        ok
    }
}

/// On a thread of its own; `READY` is posted to `h` when the picture changed.
pub fn sync(h: HWND) {
    let h = h as isize;
    std::thread::spawn(move || {
        let (Some(from), Some(dir)) = (user_value(r"Control Panel\Desktop", "Wallpaper").map(|p| PathBuf::from(expand(&p))), env::var_os("LOCALAPPDATA").map(|d| PathBuf::from(d).join("CachyWin"))) else { return };
        let Some(stamp) = fs::metadata(&from).ok().map(|m| format!("{}|{}|{:?}", from.display(), m.len(), m.modified().ok())) else { return };
        let (bmp, note, tmp) = (dir.join("wallpaper.bmp"), dir.join("wallpaper.txt"), dir.join("wallpaper.new"));
        if bmp.is_file() && fs::read_to_string(&note).is_ok_and(|s| s == stamp) {
            return;
        }
        let _ = fs::create_dir_all(&dir);
        if unsafe { convert(&from, &tmp) } && fs::rename(&tmp, &bmp).is_ok() {
            let _ = fs::write(&note, stamp);
            unsafe { PostMessageW(h as HWND, READY, 0, 0) };
        }
    });
}

#[cfg(test)]
mod tests {
    use super::fit;

    #[test]
    fn covers_without_enlarging() {
        assert_eq!(fit(3840, 2400, (1920, 1080)), (1920, 1200));
        assert_eq!(fit(1280, 800, (1920, 1080)), (1280, 800));
        assert_eq!(fit(4000, 1000, (1920, 1080)), (4000, 1000));
    }
}
