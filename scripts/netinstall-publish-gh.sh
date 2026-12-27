#!/bin/bash
# CachyWin NETINSTALL - pubblicazione GLOBALE su GitHub Releases (account del proprietario: daubog44).
#
#   scripts/netinstall-publish-gh.sh [v40]
#
# Perche' serve: il mirror LAN (scripts/netinstall-mirror.sh) e' raggiungibile solo in rete locale. Per
# rendere il netinstall disponibile globalmente pubblichiamo su GitHub Releases i blob del mirror + la ISO/USB
# netinstall. GitHub Releases ha un limite di 2 GiB per asset, quindi i blob piu' grandi (install.swm ~3,7 GB,
# payload WSL) vengono DIVISI in parti < 2 GiB, con SHA256 per parte in un manifest firmato Ed25519.
#
# COSA VIENE PUBBLICATO (release tag netinstall-<ver> su daubog44/windows-linuxporn):
#   - manifest.json + manifest.sig    schema-1, IDENTICI al mirror LAN (e' cio' che il netget WinPE verifica:
#                                     la fiducia viene dalla firma Ed25519 con la chiave bakeata in boot.wim)
#   - gh-manifest.json + .sig         schema-2 firmato: mappa ogni blob nelle sue parti (<2 GiB) con size+sha256
#                                     per parte, piu' globalBaseUrl (primario) e lanFallback (fallback LAN)
#   - netinstall.pub                  chiave pubblica hex (comodita'; l'ancora di fiducia resta boot.wim)
#   - b-<sha256>[.NNN]                parti dei blob (content-addressed, ognuna < 2 GiB)
#   - _<ver>_net.iso, _<ver>_net_usb.img   supporti netinstall avviabili
#
# COME SI CONSUMA: su QUALSIASI macchina con Internet, scripts/netinstall-pull-gh.sh ricostruisce da GitHub un
# mirror LAN identico (verifica parti + hash pieno contro il manifest schema-1 firmato), poi
# scripts/netinstall-mirror.sh start lo serve in http:// e il netget WinPE INVARIATO installa come sempre.
# Cosi' la disponibilita' e' globale ma il percorso di download on-metal resta quello gia' validato in E2E.
#
# CREDENZIALI: se trova gh CLI autenticato (o GITHUB_TOKEN) crea/aggiorna la release e carica gli asset; altrimenti
# prepara tutti gli asset in $STAGE e stampa i comandi esatti da lanciare (modalita' PIANO), uscendo 0.
set -euo pipefail
VER="${VER:-${1:-v40}}"
REPO_SLUG="${GH_REPO:-daubog44/windows-linuxporn}"
TAG="${GH_TAG:-netinstall-$VER}"
ISO_DIR="${ISO_DIR:-/var/lib/vz/template/iso}"
MIRROR="${NET_MIRROR_ROOT:-/var/lib/vz/netinstall}/$VER"
KEY="${NET_KEY:-/root/cachywin-keys/netinstall_ed25519.pem}"
GLOBAL_BASE="${GH_GLOBAL_BASE:-https://github.com/$REPO_SLUG/releases/download/$TAG}"
LAN_FALLBACK="${GH_LAN_FALLBACK:-http://192.168.0.200:8099/$VER}"
LIMIT="${GH_PART_LIMIT:-1992294400}"   # 1900 MiB < 2 GiB (limite asset GitHub)
REPO="$(cd "$(dirname "$0")/.." && pwd)"
NET_ISO="$ISO_DIR/_${VER}_net.iso"
NET_USB="$ISO_DIR/_${VER}_net_usb.img"
STAGE="${GH_STAGE:-$MIRROR/gh}"

[ -f "$MIRROR/manifest.json" ] || { echo "ERRORE: mirror assente: $MIRROR/manifest.json (lancia prima iso/build-netinstall.sh)"; exit 1; }
[ -f "$KEY" ] || { echo "ERRORE: chiave di firma assente: $KEY"; exit 1; }
for f in "$NET_ISO" "$NET_USB"; do [ -f "$f" ] || { echo "ERRORE: supporto netinstall assente: $f"; exit 1; }; done

echo "=== Staging asset GitHub in $STAGE ==="
rm -rf "$STAGE"; mkdir -p "$STAGE"
PUB=$(openssl pkey -in "$KEY" -pubout -outform DER | tail -c 32 | od -An -tx1 | tr -d ' \n')
echo "$PUB" > "$STAGE/netinstall.pub"
cp -f "$MIRROR/manifest.json" "$MIRROR/manifest.sig" "$STAGE/"

# Split dei blob in parti < LIMIT + gh-manifest schema-2 (parti con sha256) -----------------------------------
python3 - "$MIRROR" "$STAGE" "$VER" "$LIMIT" "$GLOBAL_BASE" "$LAN_FALLBACK" "$(git -C "$REPO" rev-parse --short HEAD)" <<'PY'
import hashlib, json, os, sys
mirror, stage, ver, limit, gbase, lan, commit = sys.argv[1:8]
limit = int(limit)
man = json.load(open(os.path.join(mirror, "manifest.json")))
def sha(p):
    return hashlib.file_digest(open(p, "rb"), "sha256").hexdigest()
out_files = []
for f in man["files"]:
    s = f["sha256"]; blob = os.path.join(mirror, "blobs", s); size = os.path.getsize(blob)
    parts = []
    if size > limit:
        n = (size + limit - 1) // limit
        with open(blob, "rb") as src:
            for i in range(n):
                name = f"b-{s}.{i:03d}"; dst = os.path.join(stage, name); h = hashlib.sha256(); wrote = 0
                with open(dst, "wb") as o:
                    while wrote < limit:
                        chunk = src.read(min(1 << 20, limit - wrote))
                        if not chunk: break
                        o.write(chunk); h.update(chunk); wrote += len(chunk)
                parts.append({"name": name, "size": wrote, "sha256": h.hexdigest()})
    else:
        name = f"b-{s}"; dst = os.path.join(stage, name)
        if not (os.path.exists(dst) and os.path.getsize(dst) == size):
            import shutil; shutil.copyfile(blob, dst)
        parts.append({"name": name, "size": size, "sha256": s})
    out_files.append({"path": f["path"], "group": f.get("group", ""), "size": size, "sha256": s, "parts": parts})
ghm = {"schema": 2, "variant": "netinstall-gh", "version": ver, "commit": commit,
       "globalBaseUrl": gbase, "lanFallback": lan, "partLimit": limit, "files": out_files}
json.dump(ghm, open(os.path.join(stage, "gh-manifest.json"), "w"), indent=1)
nparts = sum(len(f["parts"]) for f in out_files)
print(f"  {len(out_files)} file -> {nparts} parti (<{limit} byte), {sum(f['size'] for f in out_files)} byte totali")
PY
openssl pkeyutl -sign -rawin -inkey "$KEY" -in "$STAGE/gh-manifest.json" | od -An -v -tx1 | tr -d ' \n' > "$STAGE/gh-manifest.sig"
cp -f "$NET_ISO" "$NET_USB" "$STAGE/"
echo "=== Asset pronti ($(du -sh "$STAGE" | cut -f1)) ==="
( cd "$STAGE" && ls -la )

# Verifica locale: gh-manifest firma valida + ogni parte reassemblata ricompone il blob originale ---------------
echo "=== Self-test: firma gh-manifest + reassembly delle parti ==="
python3 - "$STAGE" <<'PY'
import hashlib, json, os, sys
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey
stage = sys.argv[1]
body = open(os.path.join(stage, "gh-manifest.json"), "rb").read()
pub = open(os.path.join(stage, "netinstall.pub")).read().strip()
Ed25519PublicKey.from_public_bytes(bytes.fromhex(pub)).verify(bytes.fromhex(open(os.path.join(stage, "gh-manifest.sig")).read()), body)
m = json.loads(body); bad = 0
for f in m["files"]:
    h = hashlib.sha256()
    for p in f["parts"]:
        d = open(os.path.join(stage, p["name"]), "rb").read()
        if len(d) != p["size"] or hashlib.sha256(d).hexdigest() != p["sha256"]:
            print("  PART BAD", p["name"]); bad += 1
        h.update(d)
    if h.hexdigest() != f["sha256"]:
        print("  REASSEMBLY BAD", f["path"]); bad += 1
assert bad == 0, f"{bad} problemi"
print(f"  OK: firma valida, {len(m['files'])} blob reassemblati con hash corretto")
PY

# Pubblicazione se ci sono credenziali, altrimenti PIANO -------------------------------------------------------
HAVE_GH=0
if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then HAVE_GH=1; fi
if [ "$HAVE_GH" = 0 ] && [ -n "${GITHUB_TOKEN:-}" ] && command -v gh >/dev/null 2>&1; then HAVE_GH=1; fi

ASSETS=( "$STAGE"/manifest.json "$STAGE"/manifest.sig "$STAGE"/gh-manifest.json "$STAGE"/gh-manifest.sig \
         "$STAGE"/netinstall.pub "$STAGE"/b-* "$STAGE/_${VER}_net.iso" "$STAGE/_${VER}_net_usb.img" )

if [ "$HAVE_GH" = 1 ]; then
  echo "=== Credenziali GitHub presenti: pubblico su $REPO_SLUG ($TAG) ==="
  gh repo view "$REPO_SLUG" >/dev/null 2>&1 || gh repo create "$REPO_SLUG" --public --description "CachyWin netinstall (global mirror)" || true
  if gh release view "$TAG" -R "$REPO_SLUG" >/dev/null 2>&1; then
    gh release upload "$TAG" "${ASSETS[@]}" -R "$REPO_SLUG" --clobber
  else
    gh release create "$TAG" "${ASSETS[@]}" -R "$REPO_SLUG" \
      --title "CachyWin netinstall $VER" \
      --notes "Mirror netinstall globale $VER. Consumo: scripts/netinstall-pull-gh.sh (ricostruisce un mirror LAN verificato), poi scripts/netinstall-mirror.sh start. Dettagli: docs/NETINSTALL.md."
  fi
  echo "PUBLISH_DONE $GLOBAL_BASE"
else
  cat <<EOF

=== NESSUNA credenziale GitHub (gh non autenticato e GITHUB_TOKEN assente): modalita' PIANO ===
Asset pronti in: $STAGE
Per pubblicare, dopo "gh auth login" (o export GITHUB_TOKEN=<token con scope repo>):

  gh repo create $REPO_SLUG --public         # solo la prima volta
  gh release create $TAG \\
$(printf '    %q \\\n' "${ASSETS[@]}")    -R $REPO_SLUG --title "CachyWin netinstall $VER" \\
    --notes "Mirror netinstall globale $VER (vedi docs/NETINSTALL.md)"

Oppure rilancia questo script con le credenziali in ambiente: fara' tutto da solo.
PLAN_READY $GLOBAL_BASE
EOF
fi
