#!/bin/bash
# CachyWin - pubblicazione degli aggiornamenti (docs/UPDATES.md). Gira sull'host che ha la chiave di firma.
#
#   scripts/update-publish.sh index [--check]
#       rigenera iso/assets/windows/components.json (cosa installa la ISO); --check: fallisce se non e' aggiornato
#   scripts/update-publish.sh build [--channel stable|beta] [--notes "testo"] [--out DIR] [--version X]
#       prepara in DIR i file dei componenti + update-manifest.json/.sig e li ricontrolla. Nessun upload.
#   scripts/update-publish.sh publish [stesse opzioni]
#       build + upload su GitHub Releases (tag updates-<canale>); senza credenziali stampa i comandi e si ferma
#
# Env: UPDATE_KEY (/root/cachywin-keys/update_ed25519.pem), GH_REPO (daubog44/CachyWin)
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
CMD="${1:-}"; shift || true
CHANNEL=stable; NOTES=""; OUT=""; VERSION=""; CHECK=0
while [ $# -gt 0 ]; do case "$1" in
  --channel) CHANNEL="$2"; shift 2;; --notes) NOTES="$2"; shift 2;; --out) OUT="$2"; shift 2;;
  --version) VERSION="$2"; shift 2;; --check) CHECK=1; shift;; *) echo "opzione sconosciuta: $1"; exit 2;; esac; done
case "$CHANNEL" in stable|beta) ;; *) echo "canale: stable o beta"; exit 2;; esac
KEY="${UPDATE_KEY:-/root/cachywin-keys/update_ed25519.pem}"
SLUG="${GH_REPO:-daubog44/CachyWin}"; TAG="updates-$CHANNEL"
OUT="${OUT:-/root/cachywin-updates/$CHANNEL}"

run_py() { python3 - "$REPO" "$@" <<'PY'
import fnmatch, hashlib, json, os, re, shutil, sys, time, zipfile
repo, cmd = sys.argv[1:3]
idx = json.load(open(os.path.join(repo, "scripts/update-components.json")))
A = os.path.join(repo, "iso/assets")
sha = lambda p: hashlib.sha256(open(p, "rb").read()).hexdigest()
def version(c):
    if "cargo" in c:
        return re.search(r'^version = "([^"]+)"', open(os.path.join(repo, c["cargo"])).read(), re.M).group(1)
    return c.get("version", idx["payloadVersion"])
def files(c):  # [(percorso installato relativo a Program Files\CachyWin, file nel repo)]
    base = c["target"].replace("{CachyWin}", "").strip("\\")
    if c["kind"] != "zip":
        out = [(base, os.path.join(repo, c["source"]))]
    else:
        root = os.path.join(repo, c["root"]); out = []
        for d, _, names in os.walk(root):
            for n in names:
                rel = os.path.relpath(os.path.join(d, n), root).replace(os.sep, "/")
                if any(rel.count("/") == g.count("/") and fnmatch.fnmatchcase(rel, g) for g in c["include"]):
                    out.append((rel.replace("/", "\\"), os.path.join(root, rel)))
        out.sort()
    for rel, p in out:
        if os.path.abspath(p).startswith(os.path.join(A, "oem")) or re.search(r"(^|[^a-z0-9])oem", rel.lower()):
            sys.exit(f"ERRORE: {rel}: la parte licenza/OEM non si pubblica")
        if p.endswith((".ps1", ".sh", ".txt", ".lua", ".json", ".yaml")) and b"\r" in open(p, "rb").read():
            sys.exit(f"ERRORE: {rel}: fine riga CRLF, la build lo cambierebbe (sed -i 's/\\r$//')")
    if not out: sys.exit(f"ERRORE: {c['id']} senza file")
    return out
if cmd == "index":
    text = json.dumps({"components": [{"id": c["id"], "version": version(c), "files": [{"path": r, "sha256": sha(p)} for r, p in files(c)]} for c in idx["components"]]}, indent=1) + "\n"
    dst = os.path.join(A, "windows/components.json")
    if sys.argv[3] == "1":
        if not os.path.isfile(dst) or open(dst).read() != text:
            sys.exit("ERRORE: components.json non aggiornato: scripts/update-publish.sh index, poi commit")
        print("components.json aggiornato")
    else:
        open(dst, "w", newline="\n").write(text); print("scritto", dst)
    sys.exit()
out, channel, notes, ver, slug, tag = sys.argv[3:9]
os.makedirs(out, exist_ok=True)
comps = []
for c in idx["components"]:
    v, fl = version(c), files(c)
    if c["kind"] == "zip":
        name = f"{c['id']}-{v}.zip"; dst = os.path.join(out, name)
        with zipfile.ZipFile(dst, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
            for rel, p in fl:
                z.writestr(zipfile.ZipInfo(rel.replace("\\", "/"), (2020, 1, 1, 0, 0, 0)), open(p, "rb").read(), zipfile.ZIP_DEFLATED)
    else:
        name = f"{c['id']}-{v}{os.path.splitext(c['source'])[1]}"; dst = os.path.join(out, name); shutil.copyfile(fl[0][1], dst)
    e = {"id": c["id"], "name": c["name"], "version": v, "kind": c["kind"], "url": f"https://github.com/{slug}/releases/download/{tag}/{name}",
         "sha256": sha(dst), "size": os.path.getsize(dst), "target": c["target"], "minVersion": c.get("minVersion", ""), "postAction": c.get("postAction", "")}
    if c["kind"] == "zip": e["files"] = [{"path": r, "sha256": sha(p)} for r, p in fl]
    comps.append(e)
now = time.time()
m = {"schemaVersion": 1, "channel": channel, "version": ver or idx["payloadVersion"], "sequence": int(now),
     "releasedAt": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(now)), "notes": notes, "components": comps}
json.dump(m, open(os.path.join(out, "update-manifest.json"), "w"), indent=1, ensure_ascii=False)
for c in comps: print(f"  {c['id']:<20} {c['version']:<10} {c['size']:>9} {c['sha256'][:16]}")
PY
}

build() {
  [ -f "$KEY" ] || { echo "ERRORE: chiave di firma assente: $KEY"; exit 1; }
  case "$(basename "$OUT")" in stable|beta|test*) ;; *) echo "ERRORE: --out deve finire in stable, beta o test*"; exit 1;; esac
  mkdir -p "$OUT"; find "$OUT" -maxdepth 1 -type f \( -name '*.zip' -o -name '*.exe' -o -name '*.txt' -o -name '*.json' -o -name '*.sig' \) -delete
  run_py build "$OUT" "$CHANNEL" "$NOTES" "$VERSION" "$SLUG" "$TAG"
  openssl pkeyutl -sign -rawin -inkey "$KEY" -in "$OUT/update-manifest.json" | od -An -v -tx1 | tr -d ' \n' > "$OUT/update-manifest.sig"
  # ricontrollo con la chiave pubblica incorporata nell'app: una chiave sbagliata qui bloccherebbe tutti gli utenti
  python3 - "$OUT" "$REPO/control/cachywin-control/src/update.rs" <<'PY'
import hashlib, json, os, re, sys
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey
out, rs = sys.argv[1:3]
pub = re.search(r'PUBLIC_KEY: &str = "([0-9a-f]{64})"', open(rs).read()).group(1)
body = open(f"{out}/update-manifest.json", "rb").read()
Ed25519PublicKey.from_public_bytes(bytes.fromhex(pub)).verify(bytes.fromhex(open(f"{out}/update-manifest.sig").read()), body)
for c in json.loads(body)["components"]:
    p = os.path.join(out, c["url"].rsplit("/", 1)[1])
    assert os.path.getsize(p) == c["size"] and hashlib.sha256(open(p, "rb").read()).hexdigest() == c["sha256"], p
print("Verifica OK: firma valida per la chiave dell'app, file e hash coerenti")
PY
}

case "$CMD" in
  index) run_py index "$CHECK";;
  build) build; echo "BUILD_DONE $OUT";;
  publish)
    build
    # i componenti prima, manifest e firma per ultimi: chi controlla nel frattempo non vede file mancanti
    mapfile -t FILES < <(find "$OUT" -maxdepth 1 -type f ! -name 'update-manifest.*' | sort)
    if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
      gh release view "$TAG" -R "$SLUG" >/dev/null 2>&1 || gh release create "$TAG" -R "$SLUG" --title "CachyWin aggiornamenti ($CHANNEL)" --notes "Usato da CachyWin Control. Vedi docs/UPDATES.md."
      gh release upload "$TAG" "${FILES[@]}" -R "$SLUG" --clobber
      gh release upload "$TAG" "$OUT/update-manifest.json" "$OUT/update-manifest.sig" -R "$SLUG" --clobber
      echo "PUBLISH_DONE https://github.com/$SLUG/releases/tag/$TAG"
    else
      echo; echo "Nessuna credenziale GitHub: niente e' stato caricato. File pronti in $OUT. Dopo 'gh auth login':"
      echo "  gh release create $TAG -R $SLUG --title 'CachyWin aggiornamenti ($CHANNEL)' --notes 'Usato da CachyWin Control.'   # solo la prima volta"
      printf '  gh release upload %s -R %s --clobber' "$TAG" "$SLUG"; printf ' %q' "${FILES[@]}"; echo
      echo "  gh release upload $TAG -R $SLUG --clobber $OUT/update-manifest.json $OUT/update-manifest.sig"
      echo "PLAN_READY"
    fi;;
  *) sed -n 2,14p "$0"; exit 2;;
esac
