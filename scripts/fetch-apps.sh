#!/bin/bash
# CachyWin v42: scarica una volta sola le app "builtin" di iso/assets/windows/appstore-catalog.json (e le loro parti:
# motori di Filee, dati OCR, licenze) nella cache usata da iso/build-v36.sh. Ogni file entra in cache solo se dimensione e
# SHA-256 sono quelli del catalogo. I pacchetti (~2 GB) non stanno in git.
#   fetch-apps.sh            scarica cio' che manca, ricontrolla il resto, toglie dalla cache i file non piu' nel catalogo
#   fetch-apps.sh --check    nessun download: errore se manca qualcosa o se un hash non torna
#   fetch-apps.sh --list     percorsi relativi dei file (uno per riga)
#   fetch-apps.sh --check DIR   controlla una cartella qualsiasi (es. Installers/Apps della ISO montata)
# Cache: $APPS_CACHE (default /root/cachywin-apps).
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
MODE="${1:-fetch}"
DIR="${2:-${APPS_CACHE:-/root/cachywin-apps}}"
CATALOG="${CATALOG:-$REPO/iso/assets/windows/appstore-catalog.json}"
exec python3 -I - "$MODE" "$DIR" "$CATALOG" <<'PY'
import hashlib, json, os, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

mode, root, catalog = sys.argv[1:4]
files = {}
for a in json.load(open(catalog, encoding="utf-8-sig"))["apps"]:
    if not a.get("builtin"):
        continue
    for f in [a] + a.get("parts", []):
        name = f["file"]
        if name.startswith("/") or ".." in name.split("/") or "\\" in name:
            sys.exit(f"percorso non valido nel catalogo: {name}")
        if not f["url"].startswith("https://") or len(f["sha256"]) != 64:
            sys.exit(f"voce senza https o SHA-256: {name}")
        if name in files and files[name]["sha256"] != f["sha256"]:
            sys.exit(f"due voci diverse per lo stesso file: {name}")
        files[name] = f

if mode == "--list":
    print("\n".join(sorted(files)))
    sys.exit(0)
if mode not in ("fetch", "--check"):
    sys.exit("uso: fetch-apps.sh [--check|--list] [cartella]")

def good(path, f):
    if not os.path.isfile(path) or os.path.getsize(path) != f["size"]:
        return False
    h = hashlib.sha256()
    with open(path, "rb") as s:
        while b := s.read(1 << 20):
            h.update(b)
    return h.hexdigest() == f["sha256"]

def one(item):
    name, f = item
    path = os.path.join(root, *name.split("/"))
    if good(path, f):
        return name, "ok"
    if mode == "--check":
        return name, "ERRORE: manca o non corrisponde al catalogo"
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".part"
    r = subprocess.run(["curl", "-fsSL", "--proto", "=https", "--proto-redir", "=https", "--retry", "4", "--connect-timeout", "20",
                        "--speed-limit", "10000", "--speed-time", "60", "-o", tmp, "--", f["url"]], capture_output=True, text=True)
    if r.returncode == 0 and good(tmp, f):
        os.replace(tmp, path)
        return name, "scaricato"
    if os.path.exists(tmp):
        os.remove(tmp)
    return name, "ERRORE: " + (r.stderr.strip() or "SHA-256 o dimensione diversi dal catalogo")

with ThreadPoolExecutor(4) as pool:
    results = list(pool.map(one, sorted(files.items())))
bad = [r for r in results if r[1].startswith("ERRORE")]
for name, state in results:
    if state != "ok":
        print(f"  {name}: {state}")
if mode == "fetch" and not bad:
    for d, _, names in os.walk(root):
        for n in names:
            rel = os.path.relpath(os.path.join(d, n), root).replace(os.sep, "/")
            if rel not in files:
                print(f"  {rel}: non piu' nel catalogo, tolto dalla cache")
                os.remove(os.path.join(d, n))
print(f"APPS {'ERRORE' if bad else 'OK'}: {len(files) - len(bad)}/{len(files)} file, {sum(f['size'] for f in files.values()) >> 20} MiB in {root}")
sys.exit(1 if bad else 0)
PY
