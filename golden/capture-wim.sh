#!/bin/bash
# CachyWin Golden Image - cattura WIM da VM golden spenta (sysprep /generalize completato).
#
# Cattura DIRETTAMENTE dal block device NTFS tramite il backend NTFS-3G integrato in wimlib
# (NON da una cartella montata col driver kernel ntfs3: quella perde nomi 8.3, descrittori di
#  sicurezza e reparse point, producendo un WIM non adatto al deploy). La partizione Windows
# viene rilevata DINAMICAMENTE (winload.efi + \Windows\System32\config, label tipo WIN11),
# senza assumere "p3". Guardia esplicita su VM 9001.
#
# Uso: golden/capture-wim.sh <VMID> <output-install.wim> [label] [compress]
#   compress: LZX   (default, immagine piu' piccola, cattura piu' lenta)
#             XPRESS (cattura piu' veloce, immagine piu' grande, apply piu' veloce)
#             both   (cattura entrambe e stampa un confronto dimensione/tempo; OUT resta LZX,
#                     la variante XPRESS e' scritta accanto come <output>.xpress.wim)
# Variabili: THREADS (default 8).
# Esempio: golden/capture-wim.sh 9002 /root/golden/install.wim "Windows 11 IoT Enterprise LTSC 2024" LZX
set -euo pipefail
VMID="${1:?VMID golden}"; OUT="${2:?output install.wim}"
LABEL="${3:-Windows 11 IoT Enterprise LTSC 2024}"; COMPRESS="${4:-LZX}"
THREADS="${THREADS:-8}"

# --- guardie -----------------------------------------------------------------
case "$VMID" in 9001) echo "VM 9001 (gav-L2a) protetta: non usarla mai come golden"; exit 1;; esac
command -v qm            >/dev/null || { echo "qm non trovato: eseguire su Proxmox"; exit 1; }
command -v wimlib-imagex >/dev/null || { echo "wimlib-imagex non installato (apt install wimtools)"; exit 1; }
st=$(qm status "$VMID" 2>/dev/null | awk '{print $2}')
[ "$st" = "stopped" ] || { echo "La VM $VMID deve essere SPENTA (stato attuale: ${st:-sconosciuto})"; exit 1; }

# --- risoluzione block device sata0 -> zvol ----------------------------------
DISK=$(qm config "$VMID" | awk '/^sata0:/{print $2}' | cut -d, -f1)
[ -n "$DISK" ] || { echo "sata0 non trovato nella config di VM $VMID"; exit 1; }
VOL="${DISK#*:}"                               # es. vm-9002-disk-1
ZVOL="/dev/zvol/rpool/data/$VOL"
[ -e "$ZVOL" ] || { echo "zvol non trovato: $ZVOL"; exit 1; }
ZVOL=$(readlink -f "$ZVOL")
echo "VM $VMID -> disco $DISK -> $ZVOL"

LOOP=""; MNT=""
cleanup(){ [ -n "$MNT" ] && umount "$MNT" 2>/dev/null || true
           [ -n "$LOOP" ] && losetup -d "$LOOP" 2>/dev/null || true
           [ -n "$MNT" ] && rmdir "$MNT" 2>/dev/null || true; }
trap cleanup EXIT

LOOP=$(losetup -f --show -r -P "$ZVOL")         # sola lettura, con scansione partizioni
echo "Loop (ro): $LOOP"; sleep 1
MNT=$(mktemp -d /mnt/golden_win.XXXXXX)

# --- detection dinamica della partizione Windows -----------------------------
WINPART=""; WINLBL=""
for p in "${LOOP}"p*; do
  [ -b "$p" ] || continue
  umount "$MNT" 2>/dev/null || true
  if mount -t ntfs3 -o ro "$p" "$MNT" 2>/dev/null || mount -t ntfs-3g -o ro "$p" "$MNT" 2>/dev/null; then
    if [ -f "$MNT/Windows/System32/winload.efi" ] && [ -d "$MNT/Windows/System32/config" ]; then
      WINPART="$p"; WINLBL=$(ntfslabel "$p" 2>/dev/null | tr -d '\n' || true)
      echo "Partizione Windows: $p  label='${WINLBL:-<nessuna>}'"
      umount "$MNT" 2>/dev/null || true
      break
    fi
    umount "$MNT" 2>/dev/null || true
  fi
done
[ -n "$WINPART" ] || { echo "ERRORE: nessuna partizione Windows (winload.efi) trovata su $LOOP"; lsblk "$LOOP" || true; exit 1; }

# IMPORTANTE: da qui in poi NON montiamo la partizione: wimlib legge il block device NTFS
# direttamente col proprio backend NTFS-3G (preserva ACL, short name, reparse point).
umount "$MNT" 2>/dev/null || true
mkdir -p "$(dirname "$OUT")"

fix_metadata(){ # $1=wimfile  imposta i metadati di edizione che Windows Setup usa per i termini di
  # licenza. wimlib catturando da un'immagine generalizzata NON li deduce (arch=x86, niente FLAGS):
  # Setup darebbe "Windows cannot find the Microsoft Software License Terms". Valori fissi per la
  # famiglia Windows 11 IoT Enterprise LTSC 2024 (26100); sovrascrivibili via env EDITIONID/WBUILD.
  local of="$1"
  local EDITIONID="${EDITIONID:-IoTEnterpriseS}" WBUILD="${WBUILD:-26100}" WSPBUILD="${WSPBUILD:-1742}"
  echo "=== wimlib set edition metadata ($EDITIONID, arch x64) su $of ==="
  wimlib-imagex info "$of" 1 \
    --image-property FLAGS="$EDITIONID" \
    --image-property DISPLAYNAME="Windows 11 IoT Enterprise LTSC" \
    --image-property DISPLAYDESCRIPTION="Windows 11 IoT Enterprise LTSC" \
    --image-property WINDOWS/ARCH=9 \
    --image-property WINDOWS/PRODUCTNAME="Microsoft Windows Operating System" \
    --image-property WINDOWS/EDITIONID="$EDITIONID" \
    --image-property WINDOWS/INSTALLATIONTYPE=Client \
    --image-property WINDOWS/PRODUCTTYPE=WinNT \
    --image-property WINDOWS/PRODUCTSUITE="Terminal Server" \
    --image-property WINDOWS/SYSTEMROOT=WINDOWS \
    --image-property WINDOWS/LANGUAGES/LANGUAGE=en-US \
    --image-property WINDOWS/LANGUAGES/DEFAULT=en-US \
    --image-property WINDOWS/VERSION/MAJOR=10 \
    --image-property WINDOWS/VERSION/MINOR=0 \
    --image-property WINDOWS/VERSION/BUILD="$WBUILD" \
    --image-property WINDOWS/VERSION/SPBUILD="$WSPBUILD" \
    --image-property WINDOWS/VERSION/SPLEVEL=0 \
    --image-property WINDOWS/VERSION/BRANCH="${WBRANCH:-ge_release}" \
    --image-property WINDOWS/SERVICINGDATA/GDRDUREVISION="${WGDRDU:-20240906}" \
    --image-property "WINDOWS/SERVICINGDATA/PKEYCONFIGVERSION=${WPKEYCFG:-10.0.26100.1;2016-01-01T00:00:00Z}" \
    --image-property WINDOWS/SERVICINGDATA/IMAGESTATE="${WIMGSTATE:-IMAGE_STATE_GENERALIZE_RESEAL_TO_OOBE}" >/dev/null
  # SERVICINGDATA/PKEYCONFIGVERSION e' indispensabile: senza, Windows Setup non risolve
  # ProductKey->edizione->EULA e si ferma con "Windows cannot find the Microsoft Software
  # License Terms". IMAGESTATE=...RESEAL_TO_OOBE segnala a Setup un'immagine generalizzata.
}

capture_one(){ # $1=compress  $2=outfile
  local c="$1" of="$2" t0 t1 sz
  if [ -e "$of" ]; then echo "  (sovrascrivo $of)"; rm -f "$of"; fi
  echo "=== wimlib capture ($c) dal block device $WINPART -> $of ==="
  t0=$(date +%s)
  wimlib-imagex capture "$WINPART" "$of" "$LABEL" "CachyWin golden ($c)" \
    --compress="$c" --threads="$THREADS" --check
  fix_metadata "$of"
  t1=$(date +%s); sz=$(stat -c%s "$of")
  echo "CAPTURE_${c}: time=$((t1-t0))s size=${sz}B ($(numfmt --to=iec "$sz" 2>/dev/null || echo "$sz"))"
  echo "=== wimlib verify ($c) ==="
  wimlib-imagex verify "$of"
  wimlib-imagex info "$of" 1 | grep -iE 'Name|Architecture|Edition ID|Flags|Installation Type' | sed -n '1,12p'
}

case "${COMPRESS^^}" in
  BOTH)
    XOUT="${OUT%.wim}.xpress.wim"
    capture_one LZX    "$OUT"
    capture_one XPRESS "$XOUT"
    lz=$(stat -c%s "$OUT"); xp=$(stat -c%s "$XOUT")
    echo "==================== CONFRONTO COMPRESSIONE ===================="
    printf "  LZX   : %sB (%s)\n" "$lz" "$(numfmt --to=iec "$lz" 2>/dev/null || echo "$lz")"
    printf "  XPRESS: %sB (%s)\n" "$xp" "$(numfmt --to=iec "$xp" 2>/dev/null || echo "$xp")"
    printf "  Delta : XPRESS %+d B vs LZX\n" "$((xp-lz))"
    echo "  (OUT canonico = LZX: $OUT ; variante XPRESS: $XOUT)"
    ;;
  LZX|XPRESS)
    capture_one "${COMPRESS^^}" "$OUT"
    ;;
  *) echo "compress non valido: $COMPRESS (usa LZX|XPRESS|both)"; exit 1;;
esac

ls -lh "$OUT"; sha256sum "$OUT"
echo "GOLDEN_WIM_OK: $OUT"
