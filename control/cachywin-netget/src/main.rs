//! cachywin-netget: downloader del netinstall, eseguito in WinPE (niente curl/PowerShell/TLS).
//!
//!   cachywin-netget check --mirrors mirror.txt --pub netinstall.pub
//!   cachywin-netget fetch --mirrors mirror.txt --pub netinstall.pub --dest N:\sources
//!
//! Il trasporto e' HTTP semplice: l'autenticita' viene dalla firma Ed25519 su manifest.json, che
//! elenca dimensione e SHA256 di ogni file. Un file entra al suo posto solo dopo la verifica.
//! Exit: 0 ok, 1 errore di rete/disco, 2 uso errato, 3 firma/manifest non validi.
use ed25519_dalek::{Signature, VerifyingKey};
use serde::Deserialize;
use sha2::{Digest, Sha256};
use std::fs::{self, File, OpenOptions};
use std::io::{Read, Write};
use std::path::{Component, Path, PathBuf};
use std::time::{Duration, Instant};

const ATTEMPTS: u32 = 6;
const MAX_MANIFEST: u64 = 4 << 20;

#[derive(Deserialize)]
struct Manifest {
    schema: u32,
    version: String,
    files: Vec<Entry>,
}

#[derive(Deserialize)]
struct Entry {
    path: String,
    size: u64,
    sha256: String,
}

enum Fail {
    Net(String),
    Trust(String),
}

fn hex(b: &[u8]) -> String {
    b.iter().map(|x| format!("{x:02x}")).collect()
}

fn unhex<const N: usize>(s: &str) -> Option<[u8; N]> {
    let s = s.trim();
    if s.len() != N * 2 || !s.is_ascii() {
        return None;
    }
    let mut out = [0u8; N];
    for (i, o) in out.iter_mut().enumerate() {
        *o = u8::from_str_radix(&s[i * 2..i * 2 + 2], 16).ok()?;
    }
    Some(out)
}

/// Solo percorsi relativi "normali": niente `..`, unita', radici o stream NTFS.
fn safe_rel(p: &str) -> Option<PathBuf> {
    if p.is_empty() || p.contains([':', '\\', '\0']) {
        return None;
    }
    let path = Path::new(p);
    path.components()
        .all(|c| matches!(c, Component::Normal(_)))
        .then(|| path.components().collect())
}

fn parse_mirrors(text: &str) -> Vec<String> {
    text.trim_start_matches('\u{feff}')
        .lines()
        .map(str::trim)
        .filter(|l| l.starts_with("http://"))
        .map(|l| l.trim_end_matches('/').to_string())
        .collect()
}

fn verify_manifest(body: &[u8], sig_hex: &str, key: &VerifyingKey) -> Result<Manifest, String> {
    let sig = unhex::<64>(sig_hex).ok_or("manifest.sig malformato")?;
    key.verify_strict(body, &Signature::from_bytes(&sig))
        .map_err(|_| "firma del manifest NON valida")?;
    let m: Manifest = serde_json::from_slice(body).map_err(|e| format!("manifest: {e}"))?;
    if m.schema != 1 || m.files.is_empty() {
        return Err("manifest vuoto o schema non supportato".into());
    }
    for f in &m.files {
        if safe_rel(&f.path).is_none() || unhex::<32>(&f.sha256).is_none() {
            return Err(format!("voce non valida nel manifest: {}", f.path));
        }
    }
    Ok(m)
}

fn get_small(agent: &ureq::Agent, url: &str) -> Result<Vec<u8>, String> {
    let r = agent.get(url).call().map_err(|e| e.to_string())?;
    let mut v = Vec::new();
    r.into_reader().take(MAX_MANIFEST).read_to_end(&mut v).map_err(|e| e.to_string())?;
    Ok(v)
}

/// Primo mirror che serve un manifest con firma valida; gli altri restano come fallback.
fn load_manifest(agent: &ureq::Agent, mirrors: &[String], key: &VerifyingKey) -> Result<Manifest, Fail> {
    let mut last = Fail::Net("nessun mirror http:// configurato".into());
    for m in mirrors {
        let got = get_small(agent, &format!("{m}/manifest.json"))
            .and_then(|b| get_small(agent, &format!("{m}/manifest.sig")).map(|s| (b, s)));
        match got {
            Err(e) => {
                println!("  {m}: {e}");
                last = Fail::Net(e);
            }
            Ok((body, sig)) => match verify_manifest(&body, &String::from_utf8_lossy(&sig), key) {
                Ok(man) => {
                    println!("  {m}: firma OK, versione {}", man.version);
                    return Ok(man);
                }
                Err(e) => {
                    println!("  {m}: {e}");
                    last = Fail::Trust(e);
                }
            },
        }
    }
    Err(last)
}

/// Hash dei primi `limit` byte gia' presenti; ritorna (hasher, byte letti).
fn hash_existing(p: &Path, limit: u64) -> std::io::Result<(Sha256, u64)> {
    let mut h = Sha256::new();
    let mut f = File::open(p)?.take(limit);
    let mut buf = vec![0u8; 1 << 20];
    let mut n = 0u64;
    loop {
        let r = f.read(&mut buf)?;
        if r == 0 {
            return Ok((h, n));
        }
        h.update(&buf[..r]);
        n += r as u64;
    }
}

fn is_complete(p: &Path, e: &Entry) -> bool {
    fs::metadata(p).map(|m| m.len() == e.size).unwrap_or(false)
        && hash_existing(p, u64::MAX).map(|(h, _)| hex(&h.finalize()) == e.sha256).unwrap_or(false)
}

fn download_once(agent: &ureq::Agent, url: &str, part: &Path, e: &Entry) -> Result<(), String> {
    let have = fs::metadata(part).map(|m| m.len()).unwrap_or(0);
    if have > e.size {
        let _ = fs::remove_file(part);
    }
    let (mut hasher, mut done) = if part.exists() {
        hash_existing(part, e.size).map_err(|x| x.to_string())?
    } else {
        (Sha256::new(), 0)
    };
    if done < e.size {
        let mut req = agent.get(url);
        if done > 0 {
            req = req.set("Range", &format!("bytes={done}-"));
        }
        let resp = req.call().map_err(|x| x.to_string())?;
        if done > 0 && resp.status() != 206 {
            // Il server ignora Range: si riparte da zero.
            hasher = Sha256::new();
            done = 0;
        }
        let mut out = OpenOptions::new()
            .create(true)
            .write(true)
            .append(done > 0)
            .truncate(done == 0)
            .open(part)
            .map_err(|x| x.to_string())?;
        let mut rd = resp.into_reader();
        let mut buf = vec![0u8; 1 << 20];
        let mut tick = Instant::now();
        while done < e.size {
            let want = buf.len().min((e.size - done) as usize);
            let n = rd.read(&mut buf[..want]).map_err(|x| x.to_string())?;
            if n == 0 {
                return Err(format!("connessione chiusa a {done}/{} byte", e.size));
            }
            out.write_all(&buf[..n]).map_err(|x| x.to_string())?;
            hasher.update(&buf[..n]);
            done += n as u64;
            if tick.elapsed() > Duration::from_secs(10) {
                println!("    {} / {} MB", done >> 20, e.size >> 20);
                tick = Instant::now();
            }
        }
        out.sync_all().map_err(|x| x.to_string())?;
    } else if e.size == 0 {
        File::create(part).map_err(|x| x.to_string())?;
    }
    if hex(&hasher.finalize()) != e.sha256 {
        let _ = fs::remove_file(part);
        return Err("SHA256 errato, file scartato".into());
    }
    Ok(())
}

fn fetch_one(agent: &ureq::Agent, mirrors: &[String], dest: &Path, e: &Entry) -> Result<(), String> {
    let target = dest.join(safe_rel(&e.path).ok_or("percorso non valido")?);
    if is_complete(&target, e) {
        return Ok(());
    }
    if let Some(d) = target.parent() {
        fs::create_dir_all(d).map_err(|x| x.to_string())?;
    }
    let mut part = target.clone().into_os_string();
    part.push(".part");
    let part = PathBuf::from(part);
    let mut last = String::new();
    for attempt in 0..ATTEMPTS {
        for m in mirrors {
            match download_once(agent, &format!("{m}/blobs/{}", e.sha256), &part, e) {
                Ok(()) => {
                    let _ = fs::remove_file(&target);
                    return fs::rename(&part, &target).map_err(|x| x.to_string());
                }
                Err(x) => {
                    println!("    {m}: {x} (tentativo {}/{ATTEMPTS})", attempt + 1);
                    last = x;
                }
            }
        }
        std::thread::sleep(Duration::from_secs(2 << attempt));
    }
    Err(last)
}

fn run(args: &[String]) -> i32 {
    let opt = |n: &str| args.iter().position(|a| a == n).and_then(|i| args.get(i + 1)).cloned();
    let cmd = args.first().map(String::as_str).unwrap_or("");
    let (Some(mf), Some(pf), true) = (opt("--mirrors"), opt("--pub"), matches!(cmd, "check" | "fetch")) else {
        println!("uso: cachywin-netget check|fetch --mirrors FILE --pub FILE [--dest DIR]");
        return 2;
    };
    let mirrors = parse_mirrors(&fs::read_to_string(&mf).unwrap_or_default());
    let key = fs::read_to_string(&pf)
        .ok()
        .and_then(|s| unhex::<32>(&s))
        .and_then(|b| VerifyingKey::from_bytes(&b).ok());
    let Some(key) = key else {
        println!("chiave pubblica illeggibile: {pf}");
        return 3;
    };
    let agent = ureq::AgentBuilder::new()
        .timeout_connect(Duration::from_secs(8))
        .timeout_read(Duration::from_secs(30))
        .build();
    let man = match load_manifest(&agent, &mirrors, &key) {
        Ok(m) => m,
        Err(Fail::Net(e)) => {
            println!("ERRORE rete: {e}");
            return 1;
        }
        Err(Fail::Trust(e)) => {
            println!("ERRORE fiducia: {e}");
            return 3;
        }
    };
    let total: u64 = man.files.iter().map(|f| f.size).sum();
    println!("manifest: {} file, {} MB", man.files.len(), total >> 20);
    if cmd == "check" {
        return 0;
    }
    let Some(dest) = opt("--dest") else {
        println!("manca --dest");
        return 2;
    };
    let t0 = Instant::now();
    for (i, e) in man.files.iter().enumerate() {
        println!("[{}/{}] {} ({} MB)", i + 1, man.files.len(), e.path, e.size >> 20);
        if let Err(x) = fetch_one(&agent, &mirrors, Path::new(&dest), e) {
            println!("ERRORE download {}: {x}", e.path);
            return 1;
        }
    }
    let s = t0.elapsed().as_secs_f64();
    println!("OK {} MB verificati in {s:.0} s ({:.0} MB/s)", total >> 20, (total >> 20) as f64 / s.max(0.1));
    0
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    std::process::exit(run(&args));
}

#[cfg(test)]
mod tests {
    use super::*;
    use ed25519_dalek::{Signer, SigningKey};

    #[test]
    fn paths() {
        assert!(safe_rel("$OEM$/$1/Installers/a.msi").is_some());
        for bad in ["", "../x", "a/../../x", "/x", "C:/x", "a\\b", "a:ads"] {
            assert!(safe_rel(bad).is_none(), "{bad}");
        }
    }

    #[test]
    fn empty_file() {
        let d = std::env::temp_dir().join(format!("netget-{}", std::process::id()));
        let e = Entry { path: "a/.portable".into(), size: 0, sha256: hex(&Sha256::digest(b"")) };
        assert!(fetch_one(&ureq::agent(), &["http://127.0.0.1:9".into()], &d, &e).is_ok());
        assert!(is_complete(&d.join("a/.portable"), &e));
        fs::remove_dir_all(d).unwrap();
    }

    #[test]
    fn mirrors() {
        assert_eq!(parse_mirrors("# c\r\nhttp://a/b/\r\n\r\nhttps://no\r\n"), ["http://a/b"]);
    }

    #[test]
    fn signature() {
        let sk = SigningKey::from_bytes(&[7; 32]);
        let good = format!(r#"{{"schema":1,"version":"t","files":[{{"path":"a","size":1,"sha256":"{}"}}]}}"#, "0".repeat(64));
        let sig = hex(&sk.sign(good.as_bytes()).to_bytes());
        assert!(verify_manifest(good.as_bytes(), &sig, &sk.verifying_key()).is_ok());
        assert!(verify_manifest(good.replace("\"t\"", "\"u\"").as_bytes(), &sig, &sk.verifying_key()).is_err());
        let evil = good.replace("\"a\"", "\"../a\"");
        let sig = hex(&sk.sign(evil.as_bytes()).to_bytes());
        assert!(verify_manifest(evil.as_bytes(), &sig, &sk.verifying_key()).is_err());
    }
}
