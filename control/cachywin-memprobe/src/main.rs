//! cachywin-memprobe: fotografia della RAM a riposo senza WMI ne' PowerShell.
//!
//!   cachywin-memprobe [--json] [--pfn] [--out FILE] [--top N]
//!
//! WmiPrvSE e powershell.exe pesano decine di MB: misurando con loro si misura anche la sonda. Qui i totali
//! si leggono per primi, prima di allocare qualsiasi buffer, e i processi arrivano tutti da una sola
//! NtQuerySystemInformation (nessun handle aperto, nessuna DLL in piu').
//! --pfn conta le pagine fisiche per tipo d'uso (come "Use Counts" di RAMMap); richiede SYSTEM o admin elevato.
#![allow(non_snake_case)]
use std::ffi::c_void;
use std::fmt::Write as _;

type Ptr = *mut c_void;

#[link(name = "ntdll")]
extern "system" {
    fn NtQuerySystemInformation(class: u32, buf: Ptr, len: u32, ret: *mut u32) -> i32;
}
#[link(name = "kernel32")]
extern "system" {
    fn K32GetPerformanceInfo(p: *mut PerfInfo, cb: u32) -> i32;
    fn GetCurrentProcess() -> Ptr;
    fn GetCurrentProcessId() -> u32;
    fn GetTickCount64() -> u64;
    fn CloseHandle(h: Ptr) -> i32;
}
#[link(name = "advapi32")]
extern "system" {
    fn OpenProcessToken(h: Ptr, access: u32, tok: *mut Ptr) -> i32;
    fn LookupPrivilegeValueW(sys: *const u16, name: *const u16, luid: *mut i64) -> i32;
    fn AdjustTokenPrivileges(tok: Ptr, dis: i32, np: *const TokenPriv, len: u32, prev: Ptr, ret: Ptr) -> i32;
    fn OpenSCManagerW(m: *const u16, d: *const u16, access: u32) -> Ptr;
    fn CloseServiceHandle(h: Ptr) -> i32;
    fn EnumServicesStatusExW(h: Ptr, lvl: i32, ty: u32, st: u32, buf: *mut u8, len: u32, need: *mut u32,
        n: *mut u32, resume: *mut u32, grp: *const u16) -> i32;
    fn QueryAllTracesW(arr: *const *mut u8, max: u32, n: *mut u32) -> u32;
}

#[repr(C, packed(4))]
struct TokenPriv { count: u32, luid: i64, attr: u32 }

#[repr(C)]
#[derive(Default)]
struct PerfInfo {
    cb: u32, commit: usize, commit_limit: usize, commit_peak: usize, phys_total: usize, phys_avail: usize,
    sys_cache: usize, k_total: usize, k_paged: usize, k_nonpaged: usize, page: usize,
    handles: u32, processes: u32, threads: u32,
}

const PAGE: f64 = 4096.0;
const MB: f64 = 1048576.0;
fn pg(n: u64) -> f64 { n as f64 * PAGE / MB }
fn mb(n: u64) -> f64 { n as f64 / MB }

unsafe fn rd<T: Copy>(b: *const u8, off: usize) -> T { std::ptr::read_unaligned(b.add(off) as *const T) }
fn wide(s: &str) -> Vec<u16> { s.encode_utf16().chain([0]).collect() }
unsafe fn from_wide(mut p: *const u16) -> String {
    let mut v = vec![];
    while !p.is_null() && *p != 0 { v.push(*p); p = p.add(1); }
    String::from_utf16_lossy(&v)
}

fn enable_priv(name: &str) -> bool {
    unsafe {
        let mut tok = std::ptr::null_mut();
        if OpenProcessToken(GetCurrentProcess(), 0x28, &mut tok) == 0 { return false; }
        let mut tp = TokenPriv { count: 1, luid: 0, attr: 2 };
        let mut luid = 0i64;
        let ok = LookupPrivilegeValueW(std::ptr::null(), wide(name).as_ptr(), &mut luid) != 0 && {
            tp.luid = luid;
            AdjustTokenPrivileges(tok, 0, &tp, 0, std::ptr::null_mut(), std::ptr::null_mut()) != 0
                && std::io::Error::last_os_error().raw_os_error() == Some(0)
        };
        CloseHandle(tok);
        ok
    }
}

/// Buffer allineato a 8 che cresce finche' la classe ci sta.
fn query(class: u32) -> Option<Vec<u64>> {
    let mut words = 32 * 1024;
    for _ in 0..10 {
        let mut v = vec![0u64; words];
        let mut ret = 0u32;
        let st = unsafe { NtQuerySystemInformation(class, v.as_mut_ptr() as Ptr, (words * 8) as u32, &mut ret) };
        if st >= 0 { return Some(v); }
        if st != 0xC0000004u32 as i32 && st != 0xC0000023u32 as i32 { return None; }
        words = (words * 2).max(ret as usize / 8 + 4096);
    }
    None
}

struct Proc { pid: u32, name: String, session: u32, threads: u32, ws_priv: u64, ws: u64, commit: u64, cpu_ms: u64, svcs: Vec<String> }

fn processes() -> Vec<Proc> {
    let Some(buf) = query(5) else { return vec![] };
    let b = buf.as_ptr() as *const u8;
    let (mut off, mut out) = (0usize, vec![]);
    unsafe {
        loop {
            let p = b.add(off);
            let len: u16 = rd(p, 56);
            let np: *const u16 = rd(p, 64);
            let pid: usize = rd(p, 80);
            let name = if np.is_null() || len == 0 { if pid == 0 { "Idle".into() } else { "?".into() } }
                else { String::from_utf16_lossy(std::slice::from_raw_parts(np, len as usize / 2)) };
            out.push(Proc {
                pid: pid as u32, name, session: rd(p, 100), threads: rd(p, 4), ws_priv: rd(p, 8), ws: rd(p, 144),
                commit: rd(p, 200), cpu_ms: (rd::<u64>(p, 40) + rd::<u64>(p, 48)) / 10_000, svcs: vec![],
            });
            let next: u32 = rd(p, 0);
            if next == 0 { break; }
            off += next as usize;
        }
    }
    out
}

fn services() -> Vec<(u32, String)> {
    let mut out = vec![];
    unsafe {
        let h = OpenSCManagerW(std::ptr::null(), std::ptr::null(), 4);
        if h.is_null() { return out; }
        let mut buf = vec![0u64; 32 * 1024];
        let (mut need, mut n, mut res) = (0, 0, 0);
        if EnumServicesStatusExW(h, 0, 0x30, 1, buf.as_mut_ptr() as *mut u8, (buf.len() * 8) as u32, &mut need, &mut n, &mut res, std::ptr::null()) != 0 {
            for i in 0..n as usize {
                let e = (buf.as_ptr() as *const u8).add(i * 56);
                out.push((rd::<u32>(e, 44), from_wide(rd(e, 0))));
            }
        }
        CloseServiceHandle(h);
    }
    out
}

struct Etw { name: String, kb: u32, bufs: u32, max: u32, mode: u32, lost: u32 }
fn etw() -> Vec<Etw> {
    const N: usize = 64;
    const SZ: usize = 120 + 2 * 2048;
    let mut store = vec![0u64; N * SZ / 8];
    let base = store.as_mut_ptr() as *mut u8;
    let mut out = vec![];
    unsafe {
        let ptrs: Vec<*mut u8> = (0..N).map(|i| {
            let p = base.add(i * SZ);
            (p as *mut u32).write(SZ as u32);
            (p.add(112) as *mut u32).write(120 + 2048);
            (p.add(116) as *mut u32).write(120);
            p
        }).collect();
        let mut n = 0;
        let rc = QueryAllTracesW(ptrs.as_ptr(), N as u32, &mut n);
        if rc != 0 && rc != 234 { return out; }
        for p in ptrs.iter().take(n as usize) {
            out.push(Etw { name: from_wide(p.add(120) as *const u16), kb: rd(*p, 48), max: rd(*p, 56), mode: rd(*p, 64), bufs: rd(*p, 80), lost: rd(*p, 88) });
        }
    }
    out
}

fn pool_tags() -> Vec<(String, u64, u64)> {
    let Some(buf) = query(22) else { return vec![] };
    let b = buf.as_ptr() as *const u8;
    unsafe {
        let n: u32 = rd(b, 0);
        (0..n as usize).map(|i| {
            let e = b.add(8 + i * 40);
            let t: [u8; 4] = rd(e, 0);
            (t.iter().map(|&c| if (32..127).contains(&c) { c as char } else { '.' }).collect(), rd(e, 16), rd(e, 32))
        }).collect()
    }
}

// --- PFN (SystemSuperfetchInformation = 79) ------------------------------------------------------------------
#[repr(C)]
struct Superfetch { version: u32, magic: u32, class: u32, data: Ptr, len: u32 }
fn superfetch(class: u32, data: Ptr, len: usize) -> i32 {
    let mut s = Superfetch { version: 45, magic: 0x6B756843, class, data, len: len as u32 };
    let mut ret = 0;
    unsafe { NtQuerySystemInformation(79, &mut s as *mut _ as Ptr, std::mem::size_of::<Superfetch>() as u32, &mut ret) }
}
const USES: [&str; 16] = ["ProcessPrivate", "MappedFile", "PagefileShared", "PageTable", "PagedPool", "NonPagedPool", "SystemPte",
    "SessionPrivate", "Metafile", "Awe", "DriverLocked", "KernelStack", "Use12", "Use13", "Use14", "Use15"];
const LISTS: [&str; 8] = ["Zero", "Free", "Standby", "Modified", "ModifiedNoWrite", "Bad", "Active", "Transition"];

/// Pagine per [uso][lista]. Err = NTSTATUS del passo fallito.
fn pfn() -> Result<[[u64; 8]; 16], String> {
    // PF_MEMORY_RANGE_INFO_V2 { Version=2, Flags, RangeCount, Ranges[] { BasePfn, PageCount } }
    let mut r = vec![0u64; 2048];
    unsafe { (r.as_mut_ptr() as *mut u32).write(2) };
    let st = superfetch(17, r.as_mut_ptr() as Ptr, r.len() * 8);
    if st < 0 { return Err(format!("ranges 0x{st:08X}")); }
    let n = unsafe { rd::<u32>(r.as_ptr() as *const u8, 8) } as usize;
    let mut c = [[0u64; 8]; 16];
    // PF_PFN_PRIO_REQUEST { Version, RequestFlags, PfnCount, MemInfo[22], PageData[] { u1, Pfn, u2 } }
    const CHUNK: usize = 16384;
    const HDR: usize = 2 + 22;
    let mut b = vec![0u64; HDR + CHUNK * 3];
    for i in 0..n {
        let (mut base, mut left) = (r[2 + i * 2], r[3 + i * 2]);
        while left > 0 {
            let k = left.min(CHUNK as u64) as usize;
            b[0] = 1 | (1 << 32);
            b[1] = k as u64;
            for j in 0..k { b[HDR + j * 3] = 0; b[HDR + j * 3 + 1] = base + j as u64; b[HDR + j * 3 + 2] = 0; }
            let st = superfetch(6, b.as_mut_ptr() as Ptr, (HDR + k * 3) * 8);
            if st < 0 { return Err(format!("pfn 0x{st:08X}")); }
            for j in 0..k { let u = b[HDR + j * 3]; c[(u & 15) as usize][((u >> 4) & 7) as usize] += 1; }
            base += k as u64;
            left -= k as u64;
        }
    }
    Ok(c)
}

fn esc(s: &str) -> String { s.chars().flat_map(|c| match c { '"' => vec!['\\', '"'], '\\' => vec!['\\', '\\'], c if (c as u32) < 32 => vec![' '], c => vec![c] }).collect() }

fn main() {
    // 1) Totali: per primi, senza heap.
    let mut pi = PerfInfo::default();
    let mut sp = [0u64; 128];
    let mut ml = [0u64; 32];
    let mut ret = 0u32;
    let (ok_pi, ok_sp) = unsafe {
        (K32GetPerformanceInfo(&mut pi, std::mem::size_of::<PerfInfo>() as u32) != 0,
         NtQuerySystemInformation(2, sp.as_mut_ptr() as Ptr, 1024, &mut ret) >= 0)
    };
    let uptime = unsafe { GetTickCount64() } / 1000;
    if !ok_pi || !ok_sp { eprintln!("GetPerformanceInfo/SystemPerformanceInformation non riuscita"); std::process::exit(1); }

    let args: Vec<String> = std::env::args().skip(1).collect();
    let has = |f: &str| args.iter().any(|a| a == f);
    let val = |f: &str| args.iter().position(|a| a == f).and_then(|i| args.get(i + 1)).cloned();
    let top: usize = val("--top").and_then(|v| v.parse().ok()).unwrap_or(25);
    enable_priv("SeProfileSingleProcessPrivilege");
    enable_priv("SeDebugPrivilege");
    enable_priv("SeSystemProfilePrivilege");

    // Liste: serve SeProfileSingleProcessPrivilege; senza, restano null.
    let ml_ok = [176u32, 256].iter().any(|&l| unsafe { NtQuerySystemInformation(80, ml.as_mut_ptr() as Ptr, l, &mut ret) } >= 0);
    let s = sp.as_ptr() as *const u8;
    let su = |o: usize| unsafe { rd::<u32>(s, o) as u64 };

    let mut ps = processes();
    let svcs = services();
    for (pid, n) in &svcs { if let Some(p) = ps.iter_mut().find(|p| p.pid == *pid) { p.svcs.push(n.clone()); } }
    let me = unsafe { GetCurrentProcessId() };
    let own = ps.iter().find(|p| p.pid == me).map(|p| p.ws_priv).unwrap_or(0);
    let comp = ps.iter().find(|p| p.name == "Memory Compression").map(|p| p.ws).unwrap_or(0);
    ps.retain(|p| p.pid != 0 && p.pid != me);
    ps.sort_by(|a, b| b.ws_priv.cmp(&a.ws_priv));
    let priv_sum: u64 = ps.iter().filter(|p| p.name != "Memory Compression").map(|p| p.ws_priv).sum();
    let etw = etw();
    let etw_kb: u64 = etw.iter().map(|e| e.kb as u64 * e.bufs as u64).sum();
    let mut tags = pool_tags();
    let pf = if has("--pfn") { Some(pfn()) } else { None };

    let used = pi.phys_total as u64 - pi.phys_avail as u64;
    let totals: Vec<(&str, f64)> = vec![
        ("uptimeSec", uptime as f64), ("totalMB", pg(pi.phys_total as u64)), ("usedMB", pg(used)), ("availableMB", pg(pi.phys_avail as u64)),
        ("commitMB", pg(pi.commit as u64)), ("commitLimitMB", pg(pi.commit_limit as u64)),
        ("pagedPoolMB", pg(pi.k_paged as u64)), ("pagedPoolResidentMB", pg(su(168))), ("nonPagedPoolMB", pg(pi.k_nonpaged as u64)),
        ("systemCacheResidentMB", pg(su(164))), ("driverResidentMB", pg(su(172))), ("kernelCodeResidentMB", pg(su(140))),
        ("modifiedMB", if ml_ok { pg(ml[2] + ml[3]) } else { -1.0 }), ("standbyMB", if ml_ok { pg(ml[5..13].iter().sum()) } else { -1.0 }),
        ("freeZeroMB", if ml_ok { pg(ml[0] + ml[1]) } else { -1.0 }),
        ("compressionStoreMB", mb(comp)), ("privateWsSumMB", mb(priv_sum)), ("etwBuffersMB", etw_kb as f64 / 1024.0),
        ("processes", ps.len() as f64), ("threads", ps.iter().map(|p| p.threads as u64).sum::<u64>() as f64),
        ("services", svcs.len() as f64), ("handles", pi.handles as f64), ("probePrivateMB", mb(own)),
    ];

    let mut o = String::with_capacity(64 * 1024);
    if has("--json") {
        o.push_str("{\"probe\":\"cachywin-memprobe ");
        o.push_str(env!("CARGO_PKG_VERSION"));
        o.push('"');
        for (k, v) in &totals { let _ = write!(o, ",\"{k}\":{:.1}", v); }
        o.push_str(",\"proc\":[");
        for (i, p) in ps.iter().enumerate() {
            let _ = write!(o, "{}{{\"name\":\"{}\",\"pid\":{},\"session\":{},\"threads\":{},\"privMB\":{:.1},\"wsMB\":{:.1},\"commitMB\":{:.1},\"cpuMs\":{},\"services\":\"{}\"}}",
                if i > 0 { "," } else { "" }, esc(&p.name), p.pid, p.session, p.threads, mb(p.ws_priv), mb(p.ws), mb(p.commit), p.cpu_ms, esc(&p.svcs.join(" ")));
        }
        o.push_str("],\"etw\":[");
        for (i, e) in etw.iter().enumerate() {
            let _ = write!(o, "{}{{\"name\":\"{}\",\"bufferKB\":{},\"buffers\":{},\"maxBuffers\":{},\"mode\":\"0x{:X}\",\"lost\":{}}}",
                if i > 0 { "," } else { "" }, esc(&e.name), e.kb, e.bufs, e.max, e.mode, e.lost);
        }
        o.push_str("],\"poolTags\":[");
        tags.sort_by(|a, b| (b.1 + b.2).cmp(&(a.1 + a.2)));
        for (i, t) in tags.iter().take(60).enumerate() {
            let _ = write!(o, "{}{{\"tag\":\"{}\",\"pagedMB\":{:.2},\"nonPagedMB\":{:.2}}}", if i > 0 { "," } else { "" }, esc(&t.0), mb(t.1), mb(t.2));
        }
        o.push(']');
        match &pf {
            Some(Ok(c)) => {
                o.push_str(",\"pfnMB\":{");
                let mut first = true;
                for (u, row) in c.iter().enumerate() {
                    if row.iter().all(|&x| x == 0) { continue; }
                    let _ = write!(o, "{}\"{}\":{{", if first { "" } else { "," }, USES[u]);
                    first = false;
                    for (l, x) in row.iter().enumerate() { let _ = write!(o, "{}\"{}\":{:.1}", if l > 0 { "," } else { "" }, LISTS[l], pg(*x)); }
                    o.push('}');
                }
                o.push('}');
            }
            Some(Err(e)) => { let _ = write!(o, ",\"pfnError\":\"{}\"", esc(e)); }
            None => {}
        }
        o.push_str("}\n");
    } else {
        for (k, v) in &totals { let _ = writeln!(o, "{k:24}{v:>10.1}"); }
        let _ = writeln!(o, "\n{:>7} {:>7} {:>7} {:>4}  processo (pid) servizi", "privMB", "wsMB", "commMB", "thr");
        for p in ps.iter().take(top) {
            let _ = writeln!(o, "{:7.1} {:7.1} {:7.1} {:4}  {} ({}) {}", mb(p.ws_priv), mb(p.ws), mb(p.commit), p.threads, p.name, p.pid, p.svcs.join(" "));
        }
        let _ = writeln!(o, "\nsessioni ETW (buffer KB x numero)");
        let mut e2: Vec<&Etw> = etw.iter().collect();
        e2.sort_by_key(|e| std::cmp::Reverse(e.kb as u64 * e.bufs as u64));
        for e in e2 { let _ = writeln!(o, "{:7.2} MB  {:4} x {:<4} (max {}) mode=0x{:X} {}", e.kb as f64 * e.bufs as f64 / 1024.0, e.kb, e.bufs, e.max, e.mode, e.name); }
        for (title, np) in [("pool non paginato", true), ("pool paginato", false)] {
            tags.sort_by_key(|t| std::cmp::Reverse(if np { t.2 } else { t.1 }));
            let _ = write!(o, "\n{title}, primi tag:");
            for t in tags.iter().take(16) { let _ = write!(o, " {}={:.1}", t.0, mb(if np { t.2 } else { t.1 })); }
            o.push('\n');
        }
        match &pf {
            Some(Ok(c)) => {
                let _ = write!(o, "\nMB per uso{:6}", "");
                for l in LISTS { let _ = write!(o, "{l:>16}"); }
                for (u, row) in c.iter().enumerate() {
                    if row.iter().all(|&x| x == 0) { continue; }
                    let _ = write!(o, "\n{:16}", USES[u]);
                    for x in row { let _ = write!(o, "{:16.1}", pg(*x)); }
                }
                o.push('\n');
            }
            Some(Err(e)) => { let _ = writeln!(o, "\nPFN non disponibili: {e} (serve SYSTEM o admin elevato)"); }
            None => {}
        }
    }
    match val("--out") {
        Some(f) => if let Err(e) = std::fs::write(&f, &o) { eprintln!("{f}: {e}"); std::process::exit(1) },
        None => print!("{o}"),
    }
}
