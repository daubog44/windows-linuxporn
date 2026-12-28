#!/bin/bash
# CachyWin - scarica una variante dalla Release GitHub, riassembla le parti e verifica lo SHA256.
#
#   bash scripts/download-release.sh <versione> <variante> [--out DIR] [--base URL] [--keep-parts]
#   bash scripts/download-release.sh --list <versione> [--base URL]
#
# Varianti v45: raw (immagine .img GPT+FAT32 per chiavetta/Ventoy), iso (ISO9660 per VM/DVD) e net (netinstall).
# Supporto storico: usb net-usb golden golden-usb
#
# Le immagini grandi sono pubblicate in parti "<nome>.part-aa", "<nome>.part-ab"... (limite 2 GiB/asset di GitHub).
# Questo script legge SHA256SUMS.txt della Release, scarica la parti (o il file intero se piccolo), verifica
# l'hash di OGNI parte e dell'immagine riassemblata. Non servono credenziali: le Release sono pubbliche.
set -euo pipefail

REPO_SLUG="${GH_REPO:-daubog44/windows-linuxporn}"
BASE=""; OUT="${REL_OUT:-.}"; KEEP=0; LIST=0; VER=""; VARIANT=""
args=()
while [ $# -gt 0 ]; do case "$1" in
  --list) LIST=1; shift;;
  --out) OUT="$2"; shift 2;;
  --base) BASE="$2"; shift 2;;
  --keep-parts) KEEP=1; shift;;
  -h|--help) sed -n '2,12p' "$0"; exit 0;;
  -*) echo "arg sconosciuto: $1"; exit 2;;
  *) args+=("$1"); shift;;
esac; done

VER="${args[0]:-}"; VARIANT="${args[1]:-}"
[ -n "$VER" ] || { sed -n '2,12p' "$0"; exit 2; }
BASE="${BASE:-https://github.com/$REPO_SLUG/releases/download/$VER}"; BASE="${BASE%/}"

case "$VARIANT" in
  iso)        BN="CachyWin-${VER}.iso";;
  raw)        BN="CachyWin-${VER}.img";;
  usb)        BN="CachyWin-${VER}-usb.img";;
  net)        BN="CachyWin-${VER}-net.iso";;
  net-usb)    BN="CachyWin-${VER}-net-usb.img";;
  golden)     BN="CachyWin-${VER}-golden.iso";;
  golden-usb) BN="CachyWin-${VER}-golden-usb.img";;
  "")         BN="";;
  *) echo "variante sconosciuta: $VARIANT (raw|iso|net; storiche: usb|net-usb|golden|golden-usb)"; exit 2;;
esac

mkdir -p "$OUT"
SUMS="$OUT/SHA256SUMS.txt"
echo "=== Scarico SHA256SUMS.txt da $BASE ==="
curl -fL --retry 6 --retry-delay 5 -o "$SUMS" "$BASE/SHA256SUMS.txt"

if [ "$LIST" = 1 ] || [ -z "$VARIANT" ]; then
  echo; echo "Immagini disponibili nella Release $VER:"
  grep -vE '\.part-[a-z][a-z]$' "$SUMS" | awk '{print "  " $2 "  (" $1 ")"}'
  echo; echo "Uso: bash scripts/download-release.sh $VER <raw|iso|net>   (storiche: usb, net-usb, golden, golden-usb)"
  exit 0
fi

whole_sha=$(awk -v n="$BN" '$2==n{print $1}' "$SUMS" | head -1)
[ -n "$whole_sha" ] || { echo "ERRORE: $BN non e' in SHA256SUMS.txt (controlla la variante/versione)"; exit 1; }
mapfile -t PARTS < <(awk -v p="$BN.part-" '$2 ~ "^"p {print $2}' "$SUMS" | sort)

# Scarica con aria2c (8 connessioni, ripresa, verifica SHA-256 integrata) se c'e', altrimenti curl.
# $1 URL, $2 file di destinazione, $3 (facoltativo) sha256 atteso.
ARIA2="$(command -v aria2c || true)"
dl() {
  local url="$1" dst="$2" sha="${3:-}"
  if [ -n "$ARIA2" ]; then
    local a=(-x8 -s8 -k1M -c --allow-overwrite=true --auto-file-renaming=false \
             --console-log-level=warn --summary-interval=0 \
             -d "$(dirname "$dst")" -o "$(basename "$dst")")
    [ -n "$sha" ] && a+=(--checksum=sha-256="$sha")
    if "$ARIA2" "${a[@]}" "$url"; then return 0; fi
    echo "  (aria2c non riuscito: riprovo con curl)" >&2
  fi
  curl -fL --retry 6 --retry-delay 5 -C - -o "$dst" "$url"
}
out="$OUT/$BN"
[ -n "$ARIA2" ] && echo "Downloader: aria2c (multi-connessione)" || echo "Downloader: curl (aria2c non trovato)"

if [ "${#PARTS[@]}" -eq 0 ]; then
  echo "=== Scarico $BN (file intero) ==="
  dl "$BASE/$BN" "$out" "$whole_sha"
else
  echo "=== Scarico ${#PARTS[@]} parti e riassemblo $BN ==="
  : > "$out"
  for p in "${PARTS[@]}"; do
    psha=$(awk -v n="$p" '$2==n{print $1}' "$SUMS" | head -1)
    pf="$OUT/$p"
    if ! { [ -f "$pf" ] && [ "$(sha256sum "$pf" | awk '{print $1}')" = "$psha" ]; }; then
      dl "$BASE/$p" "$pf" "$psha"
      got=$(sha256sum "$pf" | awk '{print $1}')
      [ "$got" = "$psha" ] || { echo "ERRORE: parte corrotta $p ($got != $psha)"; exit 1; }
    fi
    cat "$pf" >> "$out"
    echo "  + $p"
  done
fi

echo "=== Verifica SHA256 di $BN ==="
got=$(sha256sum "$out" | awk '{print $1}')
if [ "$got" = "$whole_sha" ]; then
  echo "OK  $BN  $got"
  if [ "${#PARTS[@]}" -gt 0 ] && [ "$KEEP" = 0 ]; then for p in "${PARTS[@]}"; do rm -f "$OUT/$p"; done; fi
  echo "FATTO: $out"
else
  echo "ERRORE: hash diverso ($got != $whole_sha). File incompleto o corrotto."; exit 1
fi
