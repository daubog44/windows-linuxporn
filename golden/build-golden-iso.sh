#!/bin/bash
# CachyWin Golden Image - costruisce la ISO golden da una ISO sorgente + install.wim golden.
# Riusa la struttura della ISO sorgente (graft-points) e sostituisce solo sources/install*.swm
# con il WIM golden (split automatico in parti da 3800 MiB per compatibilita' FAT32/Windows Setup).
#
# Uso: golden/build-golden-iso.sh <install.wim> [out-iso] [src-iso]
#   install.wim : WIM golden prodotto da golden/capture-wim.sh
#   out-iso     : default /var/lib/vz/template/iso/_v39_golden.iso
#   src-iso     : ISO sorgente da cui ereditare boot/$OEM$/payload
#                 (default: ${SRC_ISO:-/var/lib/vz/template/iso/_v36.iso})
# Dopo la build esegue la STESSA verifica di iso/verify-v36.sh sui due layer (ISO9660 + FAT32).
set -euo pipefail
WIM="${1:?install.wim golden}"
OUT_ISO="${2:-/var/lib/vz/template/iso/_v39_golden.iso}"
SRC_ISO="${3:-${SRC_ISO:-/var/lib/vz/template/iso/_v36.iso}}"
SRC_USB="${SRC_USB:-${SRC_ISO%.iso}_usb8g.img}"
OUT_USB="${OUT_ISO%.iso}_usb8g.img"
REPO="$(cd "$(dirname "$0")/.." && pwd)"
STAGE=/root/golden_stage; WORK=/root/golden_work; M=/mnt/golden_src
test -f "$WIM"     || { echo "WIM non trovato: $WIM"; exit 1; }
test -f "$SRC_ISO" || { echo "ISO sorgente non trovata: $SRC_ISO"; exit 1; }
test -f "$SRC_USB" || { echo "USB sorgente non trovata: $SRC_USB"; exit 1; }
echo "SRC_ISO=$SRC_ISO  SRC_USB=$SRC_USB"
echo "OUT_ISO=$OUT_ISO  OUT_USB=$OUT_USB"

rm -rf "$STAGE" "$WORK"; mkdir -p "$STAGE" "$WORK" "$M"
trap 'umount "$M" 2>/dev/null || true' EXIT

# --- stage della ISO sorgente senza i vecchi install*.swm --------------------
mount -o ro,loop "$SRC_ISO" "$M"
(cd "$M" && tar --exclude='sources/install*.swm' -cf - .) | (cd "$STAGE" && tar -xf -)
umount "$M"; chmod -R u+w "$STAGE"

# --- split del WIM golden in parti da 3800 MiB, con CACHE keyed sullo sha del WIM ---
# Perf (roadmap punto 2 D): lo split di ~5-6 GB e' costoso (lettura+repackage dell'intero WIM) e si
# ripete a ogni build golden. Quando cambiano SOLO gli script fuori dal WIM (layer ISO/oem) il WIM e'
# identico: riusiamo le parti gia' prodotte (cache SWM_CACHE keyed su sha256 del WIM) e grafтiamo/
# copiamo DIRETTAMENTE dalla cache (SWM_DIR=$SWM_CACHE), saltando sia lo split sia la copia in WORK.
# Nota: wimlib split e' single-stream e xorriso genera l'ISO single-thread (I/O-bound sul WIM da
# scrivere), quindi non parallelizzabili: il guadagno reale e' NON rifare lo split quando il WIM non
# cambia (e, a monte, NON ri-catturare il WIM: build-golden-iso riusa /root/golden/install.wim).
SWM_CACHE="${SWM_CACHE:-/root/golden/swm_cache}"
mkdir -p "$SWM_CACHE"
WIM_SHA=$(sha256sum "$WIM" | awk '{print $1}')
CACHE_STAMP="$SWM_CACHE/wim.sha256"
SWM_DIR="$WORK"
if [ -f "$CACHE_STAMP" ] && [ "$(cat "$CACHE_STAMP" 2>/dev/null)" = "$WIM_SHA" ] && ls "$SWM_CACHE"/install*.swm >/dev/null 2>&1; then
  echo "SWM cache HIT (wim sha ${WIM_SHA:0:16}): riuso le parti esistenti, salto lo split"
  SWM_DIR="$SWM_CACHE"
else
  echo "SWM cache MISS (wim sha ${WIM_SHA:0:16}): split del WIM in corso"
  t_split=$(date +%s)
  if [ "$(stat -c%s "$WIM")" -gt 4000000000 ]; then
    wimlib-imagex split "$WIM" "$WORK/install.swm" 3800
  else
    cp -f "$WIM" "$WORK/install.swm"
  fi
  echo "SPLIT_TIME=$(( $(date +%s) - t_split ))s"
  # popola la cache per i prossimi build con lo stesso WIM
  rm -f "$SWM_CACHE"/install*.swm
  cp -f "$WORK"/install*.swm "$SWM_CACHE"/ && echo "$WIM_SHA" > "$CACHE_STAMP"
fi
ls -lh "$SWM_DIR"/install*.swm
# graft di TUTTE le parti (install.swm, install2.swm, ...): in precedenza veniva iniettata solo la
# prima parte e l'immagine risultava incompleta/non installabile.
GRAFTS=()
for s in "$SWM_DIR"/install*.swm; do GRAFTS+=("sources/$(basename "$s")=$s"); done
echo "SWM grafts: ${GRAFTS[*]}"

# --- cartella OEM dal repo (come la ISO normale) -----------------------------
if [ -d "$REPO/iso/assets/oem" ]; then
  rm -rf "$STAGE/sources/oem"; mkdir -p "$STAGE/sources/oem"
  cp -a "$REPO/iso/assets/oem/." "$STAGE/sources/oem/"
  cp -f "$REPO/iso/assets/oem/oem.ps1" "$STAGE/sources/\$OEM\$/\$1/Windows/Setup/Scripts/oem.ps1" 2>/dev/null || true
fi

# --- CRITICO: inietta gli script oem del repo DENTRO boot.wim (image 2) -------
# Gli script che girano in WinPE (run.cmd -> prep.cmd, che assembla l'unattend concatenando
# tpl_1/2/3.part e lancia setup.exe /unattend) NON vengono letti dalla ISO/USB: WinPE carica
# boot.wim come X:, e 'X:\sources\oem\' e' la copia BAKATA in boot.wim image 2 ("Windows Setup").
# Ne' build-v36.sh ne' le copie sui layer ISO9660/FAT32 aggiornano questa copia -> i fix a
# iso/assets/oem/** (es. la guardia golden in tpl_3.part/FirstLogon.ps1) non raggiungono il deploy.
# Qui aggiorniamo boot.wim (image 2) con i SOLI file-script del repo (NON pkg: rule 10). Lo stesso
# boot.wim aggiornato viene poi copiato anche nel layer FAT32/part2 (vedi sotto).
# Patch GOLDEN-ONLY del blocco oobeSystem/<OOBE> di tpl_3.part: aggiunge SkipMachineOOBE/
# SkipUserOOBE (+ HideLocalAccountScreen) per SALTARE le pagine CloudExperienceHost (CXH).
# L'immagine golden e' generalizzata (sysprep /generalize /oobe /mode:vm) e debloatata: al redeploy
# offline CXH non renderizza e msoobe va in deadlock DOPO l'install di WinRE (AutoLogon mai applicato,
# nessuna sessione creata -> FirstLogon/autologon DevUser non partono). I soli Hide* bastano a una
# install FRESCA ma NON alla generalizzata. Skip* bypassa CXH e va dritto all'autologon DevUser.
# IMPORTANTE (regola 3, ISO universale): la patch vive SOLO nella copia di tpl_3.part iniettata nel
# boot.wim GOLDEN. Il template condiviso iso/assets/oem/tpl_3.part NON e' toccato -> la ISO normale
# resta byte-identica e non va ri-testata per questo. verify-v36.sh non confronta tpl_3.part col repo.
make_golden_tpl3() {  # stampa il path di una copia patchata di tpl_3.part (o quella repo se gia' patchata)
  local src="$REPO/iso/assets/oem/tpl_3.part"
  local out="$WORK/golden_tpl_3.part"
  if grep -q 'SkipMachineOOBE' "$src"; then cp -f "$src" "$out"; echo "$out"; return 0; fi
  sed 's#</OOBE>#<HideLocalAccountScreen>true</HideLocalAccountScreen><SkipMachineOOBE>true</SkipMachineOOBE><SkipUserOOBE>true</SkipUserOOBE></OOBE>#' "$src" > "$out"
  # validazione: deve restare un solo </OOBE> e comparire i tre tag
  if [ "$(grep -c '</OOBE>' "$out")" -ne 1 ] || ! grep -q 'SkipMachineOOBE' "$out"; then
    echo "ERRORE patch golden tpl_3.part" >&2; return 1; fi
  echo "$out"
}
inject_oem_bootwim() {  # $1 = path a boot.wim
  local bw="$1"; [ -f "$bw" ] || { echo "  (boot.wim assente: $bw)"; return 0; }
  local upd; upd=$(mktemp)
  local s src gtpl3
  gtpl3=$(make_golden_tpl3) || return 1
  for s in tpl_1.part tpl_2.part tpl_3.part run.cmd prep.cmd prep.ps1 prep_disk.ps1 autounattend.tpl oem.ps1 oem_act.ps1; do
    src="$REPO/iso/assets/oem/$s"
    [ "$s" = "tpl_3.part" ] && src="$gtpl3"      # usa la copia golden patchata (Skip* -> bypass CXH)
    if [ -f "$src" ]; then
      echo "delete --force /sources/oem/$s"         >> "$upd"
      echo "add \"$src\" /sources/oem/$s"           >> "$upd"
    fi
  done
  echo "  boot.wim($bw) image 2 /sources/oem <- repo (script, no pkg; tpl_3.part=golden Skip*)"
  wimlib-imagex update "$bw" 2 --rebuild < "$upd"
  bash "$REPO/scripts/fetch-drivers.sh" && ( source "$REPO/iso/driver-pack.sh"; driver_pack_bootwim "$bw" )   # v47: X:\drivers per DriverPaths
  rm -f "$upd"
}
echo "=== Inietto gli script oem del repo in boot.wim (ISO9660 layer) ==="
inject_oem_bootwim "$STAGE/sources/boot.wim"

# --- partizione FAT32 golden RIDIMENSIONATA sugli swm reali -------------------
# Il WIM golden (immagine convergente) e' piu' grande del base: gli swq possono superare la FAT
# della USB sorgente (6 GB), che darebbe "No space left". Si ricostruisce una FAT32 dimensionata
# sui file di boot (dalla FAT sorgente, meno i vecchi swm) + i nuovi swm + margine.
SRC_P1S=$(sgdisk -p "$SRC_USB" | awk '$1=="1"{print $2}')
SRC_P1E=$(sgdisk -p "$SRC_USB" | awk '$1=="1"{print $3}')
SRC_P1N=$((SRC_P1E - SRC_P1S + 1))
SM=$(mktemp -d /mnt/golden_srcfat.XXXXXX)
SL=$(losetup -f --show -r -o $((SRC_P1S*512)) --sizelimit $((SRC_P1N*512)) "$SRC_USB")
mount -o ro "$SL" "$SM"
BOOTSZ=$(du -sb --exclude='sources/install*.swm' "$SM" 2>/dev/null | awk '{print $1}')
SWMSZ=$(du -cb "$SWM_DIR"/install*.swm | tail -1 | awk '{print $1}')
FATSZ=$(( (BOOTSZ + SWMSZ) * 112 / 100 ))                 # +12% headroom
FATSZ=$(( (FATSZ/1048576 + 96) * 1048576 ))               # arrotonda a MiB + slack
echo "FAT golden: boot=${BOOTSZ}B swm=${SWMSZ}B -> FAT=${FATSZ}B ($(numfmt --to=iec "$FATSZ" 2>/dev/null))"
truncate -s "$FATSZ" "$WORK/part2.img"
mkfs.vfat -F32 -n WIN11U "$WORK/part2.img" >/dev/null
PM=$(mktemp -d /mnt/golden_newfat.XXXXXX); PL=$(losetup -f --show "$WORK/part2.img"); mount "$PL" "$PM"
# copia i soli file di boot (esclude i vecchi swm, che vengono rimpiazzati)
(cd "$SM" && tar --exclude='sources/install*.swm' --exclude='sources/install*.wim' -cf - .) | (cd "$PM" && tar -xf -)
mkdir -p "$PM/sources"; cp -f "$SWM_DIR"/install*.swm "$PM/sources/"
# CRITICO: aggiorna sources/oem (e $OEM$ oem.ps1) nel layer FAT32 con la versione del REPO.
# Il tar sopra ha copiato la copia della USB SORGENTE (_v36.iso), potenzialmente STALE. Al boot
# WinPE legge X:\sources\oem da QUESTO layer FAT32 (la VM/USB bootano la partizione FAT32 appesa):
# run.cmd -> prep.cmd assembla l'unattend concatenando tpl_1/2/3.part e lancia setup.exe /unattend.
# Senza questo, ogni fix a iso/assets/oem/** (es. la guardia golden in FirstLogon/tpl_3.part) NON
# raggiunge il deploy golden. build-v36.sh fa lo stesso con apply_payload su entrambi i layer.
if [ -d "$REPO/iso/assets/oem" ]; then
  rm -rf "$PM/sources/oem"; cp -a "$REPO/iso/assets/oem/." "$PM/sources/oem/"
  cp -f "$REPO/iso/assets/oem/oem.ps1" "$PM/sources/\$OEM\$/\$1/Windows/Setup/Scripts/oem.ps1" 2>/dev/null || true
fi
# CRITICO: il boot.wim che la VM/USB carica come X: e' quello del layer FAT32/part2. Sostituiamolo
# con quello dell'ISO9660 (gia' aggiornato con gli script oem del repo da inject_oem_bootwim): e'
# da QUI che WinPE legge X:\sources\oem (prep.cmd + tpl_*.part con la guardia golden).
if [ -f "$STAGE/sources/boot.wim" ] && [ -f "$PM/sources/boot.wim" ]; then
  echo "  copio boot.wim aggiornato nel layer FAT32/part2"
  cp -f "$STAGE/sources/boot.wim" "$PM/sources/boot.wim"
fi
sync; umount "$PM"; losetup -d "$PL"; rmdir "$PM"
umount "$SM"; losetup -d "$SL"; rmdir "$SM"

# --- USB img golden standalone: GPT con la FAT ridimensionata come partizione 1 -
USBSZ=$(( FATSZ + 3*1048576 ))
rm -f "$OUT_USB"; truncate -s "$USBSZ" "$OUT_USB"
sgdisk -Z "$OUT_USB" >/dev/null 2>&1 || true
sgdisk -a 2048 -n 1:2048:0 -t 1:0700 -c 1:WIN11U "$OUT_USB" >/dev/null
dd if="$WORK/part2.img" of="$OUT_USB" bs=1M seek=1 conv=notrunc status=none

# --- build ISO golden (boot BIOS+UEFI, partizione FAT32 appesa come GPT) ------
xorriso -as mkisofs -iso-level 3 -full-iso9660-filenames -J -joliet-long -r -V WIN11U \
  -b boot/etfsboot.com -no-emul-boot -boot-load-size 8 -boot-info-table \
  -eltorito-alt-boot -e efi/microsoft/boot/efisys_noprompt.bin -no-emul-boot \
  -isohybrid-mbr /usr/lib/ISOLINUX/isohdpfx.bin \
  -append_partition 2 a2a0d0ebe5b9334487c068b6b72699c7 "$WORK/part2.img" \
  -appended_part_as_gpt -o "$OUT_ISO" -graft-points "$STAGE" "${GRAFTS[@]}" && echo XOK
rm -rf "$STAGE" "$WORK"
ls -lh "$OUT_ISO" "$OUT_USB"
# perf: hash dei due artefatti (17 GB + 9 GB) in parallelo
{ sha256sum "$OUT_ISO" > "$WORK.iso.sha" 2>/dev/null; } &
{ sha256sum "$OUT_USB" > "$WORK.usb.sha" 2>/dev/null; } &
wait
cat "$WORK.iso.sha" "$WORK.usb.sha" 2>/dev/null; rm -f "$WORK.iso.sha" "$WORK.usb.sha"

# --- stessa verifica di iso/verify-v36.sh sui due layer della ISO golden ------
echo "=== Verifica golden (riuso iso/verify-v36.sh sui due layer) ==="
OUT_ISO="$OUT_ISO" OUT_USB="$OUT_USB" bash "$REPO/iso/verify-v36.sh"
echo "GOLDEN_ISO_DONE: $OUT_ISO"
