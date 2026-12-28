#!/bin/bash
# CachyWin - pubblicazione della Release principale su GitHub (eseguito sull'host di build, Linux).
#
#   GH_TOKEN=$(cat /root/.config/cachywin/gh_token) bash scripts/github-release.sh v43 [variante ...]
#
# Carica le immagini ISO/USB di una versione come asset della Release GitHub. Per il limite di 2 GiB
# per asset, i file piu' grandi vengono DIVISI in parti < 1900 MiB chiamate "<nome>.part-aa", "<nome>.part-ab"...
# Le parti sono estratte con `dd` una alla volta (niente copia completa: serve al massimo lo spazio di UNA
# parte in piu'), con lo SHA256 di ogni parte e del file intero in SHA256SUMS.txt.
#
# Varianti pubblicate (default v45): raw (.img GPT+FAT32 per chiavetta), iso (ISO9660 per VM/DVD) e net (netinstall).
#   raw iso usb net net-usb golden golden-usb
#
# SICUREZZA: nessun token nello script. Serve GH_TOKEN in ambiente (o `gh auth login`).
# Idempotente: le parti gia' presenti sulla Release non vengono ricaricate (passa --clobber per forzare).
#
# Consumo: scripts/download-release.sh <ver> <variante>  (scarica, riassembla, verifica SHA256).
set -euo pipefail

VER=""; CLOBBER=0; declare -a WANT=()
for a in "$@"; do case "$a" in
  --clobber) CLOBBER=1;;
  v*) if [ -z "$VER" ]; then VER="$a"; else WANT+=("$a"); fi;;
  raw|iso|usb|net|net-usb|golden|golden-usb) WANT+=("$a");;
  *) echo "arg sconosciuto: $a"; exit 2;;
esac; done
[ -n "$VER" ] || { sed -n '2,12p' "$0"; exit 2; }

REPO_SLUG="${GH_REPO:-daubog44/windows-linuxporn}"
TAG="${GH_TAG:-$VER}"
ISO_DIR="${ISO_DIR:-/var/lib/vz/template/iso}"
LIMIT_MIB="${GH_PART_LIMIT_MIB:-1900}"      # < 2048 MiB (limite asset GitHub)
STAGE="${GH_STAGE:-/var/lib/vz/netinstall/_relstage_$VER}"
REPO="$(cd "$(dirname "$0")/.." && pwd)"

# variante -> file sorgente : nome base dell'asset  (ordine = priorita')
declare -A SRC=(
  [raw]="$ISO_DIR/_${VER}.img"
  [iso]="$ISO_DIR/_${VER}.iso"
  [usb]="$ISO_DIR/_${VER}_usb8g.img"
  [net]="$ISO_DIR/_${VER}_net.iso"
  [net-usb]="$ISO_DIR/_${VER}_net_usb.img"
  [golden]="$ISO_DIR/_${VER}_golden.iso"
  [golden-usb]="$ISO_DIR/_${VER}_golden_usb8g.img"
)
declare -A DST=(
  [raw]="CachyWin-${VER}.img"
  [iso]="CachyWin-${VER}.iso"
  [usb]="CachyWin-${VER}-usb.img"
  [net]="CachyWin-${VER}-net.iso"
  [net-usb]="CachyWin-${VER}-net-usb.img"
  [golden]="CachyWin-${VER}-golden.iso"
  [golden-usb]="CachyWin-${VER}-golden-usb.img"
)
ORDER=(raw iso net)
[ ${#WANT[@]} -gt 0 ] || WANT=("${ORDER[@]}")

command -v gh >/dev/null 2>&1 || { echo "ERRORE: gh non installato"; exit 1; }
if ! gh auth status >/dev/null 2>&1 && [ -z "${GH_TOKEN:-}" ]; then
  echo "ERRORE: nessuna credenziale GitHub (esporta GH_TOKEN=\$(cat /root/.config/cachywin/gh_token))"; exit 1
fi

mkdir -p "$STAGE"
SUMS="$STAGE/SHA256SUMS.txt"
# ripartiamo da uno SHA256SUMS pulito per questa esecuzione; i file interi (host) restano la fonte di verita'
: > "$SUMS"

echo "=== Release $TAG su $REPO_SLUG ==="
gh release view "$TAG" -R "$REPO_SLUG" >/dev/null 2>&1 || \
  gh release create "$TAG" -R "$REPO_SLUG" --title "CachyWin $VER" \
    --notes "Tre immagini di CachyWin $VER: raw .img (GPT+FAT32, chiavetta/Ventoy/Rufus), ISO9660 completa (VM/DVD) e netinstall. Le immagini grandi sono divise in parti .part-aa/.part-ab... per il limite di 2 GiB per asset di GitHub. Verifica: scripts/download-release.sh $VER <raw|iso|net>, oppure SHA256SUMS.txt (file interi + parti). Vedi README, releases/manifest.json e il mirror netinstall-v$VER."

# elenco asset gia' presenti (per idempotenza)
mapfile -t PRESENT < <(gh release view "$TAG" -R "$REPO_SLUG" --json assets --jq '.assets[].name' 2>/dev/null || true)
present() { local n="$1"; for a in "${PRESENT[@]:-}"; do [ "$a" = "$n" ] && return 0; done; return 1; }

upload() {  # upload <file> <assetname>
  local f="$1" n="$2"
  if present "$n" && [ "$CLOBBER" = 0 ]; then echo "    gia' presente, salto: $n"; return 0; fi
  gh release upload "$TAG" "$f" -R "$REPO_SLUG" --clobber >/dev/null
  echo "    caricato: $n"
}

for v in "${WANT[@]}"; do
  f="${SRC[$v]:-}"; base="${DST[$v]:-}"
  [ -n "$f" ] || { echo "variante ignota: $v"; continue; }
  if [ ! -f "$f" ]; then echo "  [$v] SALTATO: file assente ($f)"; continue; fi
  size=$(stat -c%s "$f")
  whole=$(sha256sum "$f" | awk '{print $1}')
  echo "  [$v] $f -> $base ($size byte, sha256 ${whole:0:12})"
  echo "$whole  $base" >> "$SUMS"
  lim=$((LIMIT_MIB * 1024 * 1024))
  if [ "$size" -le "$lim" ]; then
    # Il nome dell'asset su GitHub e' il NOME DEL FILE caricato (il suffisso #label imposta solo
    # l'etichetta, non il nome ne' l'URL di download). Per far combaciare l'asset con SHA256SUMS.txt
    # e con download-release.sh (che si aspetta "$base", es. CachyWin-vNN-net.iso) carichiamo un
    # hardlink/copia chiamato "$base" invece del file sorgente (_vNN_net.iso).
    wf="$STAGE/$base"; ln -f "$f" "$wf" 2>/dev/null || cp -f "$f" "$wf"
    upload "$wf" "$base"
    rm -f "$wf"
  else
    nparts=$(( (size + lim - 1) / lim ))
    echo "    $nparts parti da ${LIMIT_MIB} MiB"
    for ((i=0; i<nparts; i++)); do
      c1=$(printf "\\$(printf '%03o' $((97 + i/26)))"); c2=$(printf "\\$(printf '%03o' $((97 + i%26)))")
      pname="$base.part-$c1$c2"; ppath="$STAGE/$pname"
      if present "$pname" && [ "$CLOBBER" = 0 ]; then
        echo "    gia' presente, salto: $pname (hash non ricalcolato)"
        continue
      fi
      dd if="$f" of="$ppath" bs=1M skip=$((i * LIMIT_MIB)) count="$LIMIT_MIB" status=none
      psha=$(sha256sum "$ppath" | awk '{print $1}')
      echo "$psha  $pname" >> "$SUMS"
      upload "$ppath" "$pname"
      rm -f "$ppath"
    done
  fi
done

echo "=== SHA256SUMS.txt ==="
cat "$SUMS"
cp -f "$REPO/scripts/download-release.sh" "$STAGE/download-release.sh" 2>/dev/null || true
gh release upload "$TAG" "$SUMS" -R "$REPO_SLUG" --clobber >/dev/null && echo "caricato: SHA256SUMS.txt"
[ -f "$STAGE/download-release.sh" ] && gh release upload "$TAG" "$STAGE/download-release.sh" -R "$REPO_SLUG" --clobber >/dev/null && echo "caricato: download-release.sh"
echo "PUBLISH_DONE https://github.com/$REPO_SLUG/releases/tag/$TAG"
