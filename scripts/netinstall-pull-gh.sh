#!/bin/bash
# CachyWin NETINSTALL - ricostruisce un mirror LAN da GitHub Releases (consumo del publish globale).
#
#   scripts/netinstall-pull-gh.sh [--base URL] [--out DIR] [--pub FILE] [--media]
#
# Scarica da GitHub (HTTPS, curl) le parti dei blob + i manifest firmati, verifica tutto e ricostruisce in --out
# un mirror LAN IDENTICO a quello prodotto da iso/build-netinstall.sh (manifest.json schema-1 + manifest.sig +
# blobs/<sha256>). Poi: scripts/netinstall-mirror.sh start (puntando NET_MIRROR_ROOT su --out) lo serve in http://
# e il netget WinPE INVARIATO installa come sempre. Cosi' la netinstall e' disponibile globalmente senza
# cambiare il percorso di download on-metal gia' validato in E2E.
#
# Fiducia: la firma Ed25519 del manifest schema-1 e' l'ancora (la stessa chiave e' bakeata nel boot.wim della ISO
# netinstall). Con --pub si fissa la chiave attesa (consigliato); senza, usa netinstall.pub scaricato (TOFU) ma
# RIVERIFICA comunque ogni blob contro gli hash firmati del manifest schema-1.
set -euo pipefail
BASE=""; OUT="${NET_PULL_OUT:-/var/lib/vz/netinstall/pulled}"; PUBPIN=""; MEDIA=0
while [ $# -gt 0 ]; do case "$1" in
  --base) BASE="$2"; shift 2;; --out) OUT="$2"; shift 2;; --pub) PUBPIN="$2"; shift 2;;
  --media) MEDIA=1; shift;; *) echo "arg ignoto: $1"; exit 2;; esac; done
# Base di default: Release del proprietario (puo' essere sovrascritta con --base o GH_GLOBAL_BASE).
BASE="${BASE:-${GH_GLOBAL_BASE:-https://github.com/daubog44/windows-linuxporn/releases/download/netinstall-v43}}"
BASE="${BASE%/}"
dl() { curl -fL --retry 6 --retry-delay 5 -C - -o "$2" "$1"; }   # resume + retry
mkdir -p "$OUT/blobs"
echo "=== Scarico i manifest da $BASE ==="
for f in gh-manifest.json gh-manifest.sig manifest.json manifest.sig netinstall.pub; do
  curl -fL --retry 6 -o "$OUT/$f" "$BASE/$f"
done
PUB="${PUBPIN:-$OUT/netinstall.pub}"
[ -n "$PUBPIN" ] && echo "chiave pubblica FISSATA: $PUBPIN" || echo "ATTENZIONE: chiave pubblica presa da GitHub (TOFU). Per sicurezza passa --pub con la chiave di boot.wim."

echo "=== Verifico firme e scarico/reassemblo i blob ==="
python3 - "$OUT" "$BASE" "$PUB" <<'PY'
import hashlib, json, os, subprocess, sys
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey
out, base, pubf = sys.argv[1:4]
pub = Ed25519PublicKey.from_public_bytes(bytes.fromhex(open(pubf).read().strip()))
def verify(nm):
    body = open(os.path.join(out, nm), "rb").read()
    pub.verify(bytes.fromhex(open(os.path.join(out, nm.replace(".json", ".sig"))).read().strip()), body)
    return json.loads(body)
gh = verify("gh-manifest.json")                       # schema-2: mappa delle parti (firmato)
m1 = verify("manifest.json")                          # schema-1: lista file + hash pieni (ancora di fiducia)
want = {f["sha256"]: f for f in m1["files"]}
def curl(url, dst):
    subprocess.run(["curl", "-fL", "--retry", "6", "--retry-delay", "5", "-C", "-", "-o", dst, url], check=True)
done = 0
for f in gh["files"]:
    s = f["sha256"]; blob = os.path.join(out, "blobs", s)
    assert s in want and want[s]["size"] == f["size"], f"blob non nel manifest firmato: {f['path']}"
    if os.path.exists(blob) and os.path.getsize(blob) == f["size"] and hashlib.file_digest(open(blob, "rb"), "sha256").hexdigest() == s:
        done += 1; print(f"  gia' presente: {f['path']}"); continue
    h = hashlib.sha256(); tmp = blob + ".part"
    with open(tmp, "wb") as o:
        for p in f["parts"]:
            pp = os.path.join(out, "parts", p["name"]); os.makedirs(os.path.dirname(pp), exist_ok=True)
            if not (os.path.exists(pp) and os.path.getsize(pp) == p["size"] and hashlib.file_digest(open(pp, "rb"), "sha256").hexdigest() == p["sha256"]):
                curl(f"{base}/{p['name']}", pp)
                assert hashlib.file_digest(open(pp, "rb"), "sha256").hexdigest() == p["sha256"], f"parte corrotta: {p['name']}"
            d = open(pp, "rb").read(); o.write(d); h.update(d)
    assert h.hexdigest() == s, f"blob reassemblato != hash firmato: {f['path']}"
    os.replace(tmp, blob); done += 1
    for p in f["parts"]:
        try: os.remove(os.path.join(out, "parts", p["name"]))
        except OSError: pass
    print(f"  OK {f['path']} ({f['size']} byte, {len(f['parts'])} parti)")
try: os.rmdir(os.path.join(out, "parts"))
except OSError: pass
# Ultimo controllo: ogni blob del manifest firmato e' presente e integro
missing = [f["path"] for f in m1["files"] if not os.path.exists(os.path.join(out, "blobs", f["sha256"]))]
assert not missing, f"blob mancanti: {missing}"
os.remove(os.path.join(out, "gh-manifest.json")); os.remove(os.path.join(out, "gh-manifest.sig"))
print(f"MIRROR_RICOSTRUITO {done} blob in {out} (manifest.json schema-1 firmato valido)")
PY

if [ "$MEDIA" = 1 ]; then
  echo "=== Scarico i supporti netinstall avviabili ==="
  for f in _*_net.iso _*_net_usb.img; do :; done
  # i nomi reali vengono dal gh-manifest version; proviamo i pattern comuni
  V=$(python3 -c "import json;print(json.load(open('$OUT/manifest.json'))['version'])")
  for f in "_${V}_net.iso" "_${V}_net_usb.img"; do
    curl -fL --retry 6 -C - -o "$OUT/$f" "$BASE/$f" && echo "  $f OK" || echo "  $f non trovato su $BASE"
  done
fi
echo ""
echo "FATTO. Per servire il mirror ricostruito in LAN:"
echo "  NET_MIRROR_ROOT=$(dirname "$OUT") bash scripts/netinstall-mirror.sh start   # (rinomina $OUT in <versione> se serve)"
echo "e punta mirror.txt della chiavetta al suo http://<host>:8099/<versione>."
