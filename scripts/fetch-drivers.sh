#!/bin/bash
# CachyWin v47: scarica i driver aggiuntivi di iso/drivers-pack.json (Microsoft Update Catalog) e li estrae in cartelle pronte
# per Drivers_Extra (docs/DRIVERS.md). Un pacchetto entra in cache solo se dimensione e SHA-256 sono quelli del manifest.
#   fetch-drivers.sh           scarica cio' che manca, ricontrolla il resto, estrae in $DRIVERS_CACHE/pack
#   fetch-drivers.sh --check   nessun download: errore se manca un pacchetto o un hash non torna
# Cache: $DRIVERS_CACHE (default /root/cachywin-drivers). Serve cabextract oppure 7z. I simboli .pdb non si estraggono.
# La firma dei cataloghi la controlla Windows (CachyWin-Drivers.ps1 e pnputil): qui fa fede lo SHA-256.
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
MODE="${1:-fetch}"
case "$MODE" in fetch|--check) ;; *) echo "uso: fetch-drivers.sh [--check]"; exit 2;; esac
exec python3 -I - "$MODE" "${DRIVERS_CACHE:-/root/cachywin-drivers}" "${DRIVERS_MANIFEST:-$REPO/iso/drivers-pack.json}" <<'PY'
import hashlib, json, os, re, shutil, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

mode, root, manifest = sys.argv[1:4]
pk = json.load(open(manifest, encoding="utf-8"))["packages"]
for p in pk:
    if not re.fullmatch(r"[a-z0-9-]+/[a-z0-9-]+", p["dir"]) or not re.fullmatch(r"[0-9a-f]{64}", p["sha256"]):
        sys.exit(f"voce non valida: {p.get('dir')}")
    if not re.match(r"https://(catalog\.[a-z]+\.download|download)\.windowsupdate\.com/", p["url"]):
        sys.exit(f"sorgente non ammessa: {p['url']}")
cabs = os.path.join(root, "cab")
os.makedirs(cabs, exist_ok=True)
path = lambda p: os.path.join(cabs, p["sha256"] + ".cab")

def good(f, p):
    return os.path.isfile(f) and os.path.getsize(f) == p["size"] and hashlib.sha256(open(f, "rb").read()).hexdigest() == p["sha256"]

def get(p):
    f = path(p)
    if good(f, p): return None
    if mode == "--check": return f"{p['dir']}: manca o hash diverso"
    r = subprocess.run(["curl", "-fsSL", "--retry", "3", "-m", "300", "-o", f + ".tmp", p["url"]])
    if r.returncode or not good(f + ".tmp", p):
        if os.path.exists(f + ".tmp"): os.remove(f + ".tmp")
        return f"{p['dir']}: download fallito o hash diverso"
    os.replace(f + ".tmp", f)

with ThreadPoolExecutor(4) as ex: err = [e for e in ex.map(get, pk) if e]
if err: sys.exit("ERRORE:\n  " + "\n  ".join(err))
if mode == "--check": print(f"driver: {len(pk)} pacchetti ok"); sys.exit()

new = os.path.join(root, "pack.new"); shutil.rmtree(new, ignore_errors=True)
for p in pk:
    d = os.path.join(new, p["dir"]); os.makedirs(d)
    if shutil.which("cabextract"): cmd = ["cabextract", "-q", "-d", d, path(p)]
    else: cmd = ["7z", "x", "-y", "-bso0", "-bsp0", "-o" + d, path(p)]
    subprocess.run(cmd, check=True)
    names = [os.path.join(a, n) for a, _, fs in os.walk(d) for n in fs]
    for n in names:
        if n.lower().endswith(".pdb"): os.remove(n)
    if not any(n.lower().endswith(".inf") for n in names): sys.exit(f"ERRORE: {p['dir']}: nessun INF nel pacchetto")
dst = os.path.join(root, "pack"); shutil.rmtree(dst, ignore_errors=True); os.replace(new, dst)
tot = sum(os.path.getsize(os.path.join(a, n)) for a, _, fs in os.walk(dst) for n in fs)
print(f"driver: {len(pk)} pacchetti, {tot/1e6:.1f} MB estratti in {dst}")
PY
