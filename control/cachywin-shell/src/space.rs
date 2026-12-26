//! Keeps the strip of the bar free. Smooth asks the taskbar of Explorer for it, and without Explorer nobody answers: maximised
//! and tiled windows would go under the bar. So the work area is set here, from Smooth's own settings (config.toml).
use std::{env, fs, path::PathBuf, ptr::{null, null_mut}};
use windows_sys::Win32::{
    Foundation::{LPARAM, RECT},
    Graphics::Gdi::{EnumDisplayMonitors, GetMonitorInfoW, HDC, HMONITOR, MONITORINFO},
    UI::{HiDpi::{GetDpiForMonitor, SetThreadDpiAwarenessContext, DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2, MDT_EFFECTIVE_DPI}, WindowsAndMessaging::{SystemParametersInfoW, ARW_HIDE, MINIMIZEDMETRICS, SPI_GETMINIMIZEDMETRICS, SPI_SETMINIMIZEDMETRICS, MONITORINFOF_PRIMARY, SPIF_SENDCHANGE, SPI_SETWORKAREA}},
};

const STRIP: f32 = 58.0; // Smooth 0.5: layout::STRIP, in units of 1/96 inch

#[derive(Debug, PartialEq, Clone, Copy)]
pub struct Bar {
    height: f32, // 0: nothing reserved
    top: bool,
    all: bool,
}

/// Only the handful of keys needed here; what is missing has Smooth's default.
pub fn parse(text: &str) -> Bar {
    let (mut section, mut size, mut b, mut keep) = ("", 1.0, Bar { height: 0.0, top: false, all: true }, true);
    for l in text.lines().map(str::trim) {
        if l.starts_with('[') {
            section = l.trim_matches(['[', ']']);
            continue;
        }
        let Some((k, v)) = l.split_once('=') else { continue };
        match (section, k.trim(), v.split('#').next().unwrap_or_default().trim().trim_matches('"')) {
            ("general", "size", v) => size = match v { "small" => 0.88, "large" => 1.14, "larger" => 1.3, _ => 1.0 },
            ("general", "replace_taskbar", v) | ("bar", "reserve_space", v) => keep &= v != "false",
            ("bar", "hide", v) => keep &= v == "never",
            ("bar", "edge", v) => b.top = v == "top",
            ("bar", "all_screens", v) => b.all = v != "false",
            _ => {}
        }
    }
    b.height = if keep { STRIP * size } else { 0.0 };
    b
}

/// The rest of a monitor without the strip.
fn rest(m: &RECT, b: Bar, dpi: u32, main: bool) -> RECT {
    let h = if main || b.all { (b.height * dpi as f32 / 96.0).round() as i32 } else { 0 };
    if b.top { RECT { top: m.top + h, ..*m } } else { RECT { bottom: m.bottom - h, ..*m } }
}

unsafe extern "system" fn monitor(m: HMONITOR, _: HDC, _: *mut RECT, p: LPARAM) -> i32 {
    unsafe {
        let mut i: MONITORINFO = std::mem::zeroed();
        i.cbSize = size_of::<MONITORINFO>() as u32;
        let (mut dpi, mut dy) = (96, 96);
        GetDpiForMonitor(m, MDT_EFFECTIVE_DPI, &mut dpi, &mut dy);
        if GetMonitorInfoW(m, &mut i) != 0 {
            let mut r = rest(&i.rcMonitor, *(p as *const Bar), dpi, i.dwFlags & MONITORINFOF_PRIMARY != 0);
            let w = i.rcWork;
            if (r.left, r.top, r.right, r.bottom) != (w.left, w.top, w.right, w.bottom) {
                SystemParametersInfoW(SPI_SETWORKAREA, 0, (&mut r as *mut RECT).cast(), SPIF_SENDCHANGE);
            }
        }
    }
    1
}

/// Minimised windows disappear instead of becoming small title bars at the bottom of the screen: a shell has to ask for it.
pub fn hide_minimized() {
    unsafe {
        let mut m: MINIMIZEDMETRICS = std::mem::zeroed();
        m.cbSize = size_of::<MINIMIZEDMETRICS>() as u32;
        SystemParametersInfoW(SPI_GETMINIMIZEDMETRICS, m.cbSize, (&mut m as *mut MINIMIZEDMETRICS).cast(), 0);
        m.iArrange = ARW_HIDE;
        SystemParametersInfoW(SPI_SETMINIMIZEDMETRICS, m.cbSize, (&mut m as *mut MINIMIZEDMETRICS).cast(), 0);
    }
}

/// Called every few seconds: Windows forgets the area when the monitors change, and the user may change the bar.
pub fn keep() {
    let text = env::var_os("LOCALAPPDATA").and_then(|d| fs::read_to_string(PathBuf::from(d).join(r"Smooth\config.toml")).ok()).unwrap_or_default();
    let b = parse(&text);
    unsafe {
        SetThreadDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
        EnumDisplayMonitors(null_mut(), null(), Some(monitor), &b as *const Bar as LPARAM);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn follows_the_settings_of_smooth() {
        assert_eq!(parse(""), Bar { height: 58.0, top: false, all: true });
        assert_eq!(parse("[general]\nsize = \"large\"\n[bar]\nedge = \"top\" # x\nall_screens = false"), Bar { height: 58.0 * 1.14, top: true, all: false });
        for off in ["[bar]\nhide = \"always\"", "[bar]\nreserve_space = false", "[general]\nreplace_taskbar = false"] {
            assert_eq!(parse(off).height, 0.0);
        }
    }

    #[test]
    fn strip_on_the_right_monitors() {
        let m = RECT { left: 0, top: 0, right: 1920, bottom: 1080 };
        assert_eq!(rest(&m, parse(""), 144, true).bottom, 1080 - 87);
        assert_eq!(rest(&m, parse("[bar]\nall_screens = false"), 96, false).bottom, 1080);
        assert_eq!(rest(&m, parse("[bar]\nedge = \"top\""), 96, false).top, 58);
    }
}
