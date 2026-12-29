#!/bin/bash
# CachyWin v47: driver aggiuntivi nel supporto (docs/DRIVERS.md). Da includere con "source" (build-v36.sh, build-golden-iso.sh, verify-v36.sh).
# I pacchetti vengono da scripts/fetch-drivers.sh (SHA-256 in iso/drivers-pack.json), cartella $DRIVERS_CACHE/pack.
#   driver_pack_apply <radice>    lan/ e wifi/ in Drivers_Extra; via i .pdb; nomi giusti per i due pacchetti solo Bluetooth
#   driver_pack_bootwim <wim>     storage/ (Intel VMD) in X:\drivers di WinPE, con prep.cmd (drvload) e tpl_1.part (DriverPaths)
#   driver_pack_verify <radice>   controlla l'uno e l'altro
DRIVERS_CACHE="${DRIVERS_CACHE:-/root/cachywin-drivers}"; export DRIVERS_CACHE
_DP_REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
_DP_EXTRA='sources/$OEM$/$1/Drivers_Extra'

driver_pack_apply() {
  local D="$1/$_DP_EXTRA" k
  test -d "$DRIVERS_CACHE/pack/wifi" || { echo "ERRORE: driver pack assente, eseguire scripts/fetch-drivers.sh"; return 1; }
  mkdir -p "$D"
  find "$D" -type f -iname '*.pdb' -delete
  for k in 'Qualcomm_WiFi5_QCA61x4A Qualcomm_BT_QCA61x4A' 'Qualcomm_WiFi7_WCN785x Qualcomm_BT_WCN785x'; do
    if [ -d "$D/${k% *}" ]; then rm -rf "$D/${k#* }"; mv "$D/${k% *}" "$D/${k#* }"; fi
  done
  for k in lan wifi; do rm -rf "${D:?}/$k"; cp -r "$DRIVERS_CACHE/pack/$k" "$D/$k"; done
  echo "Drivers_Extra: $(find "$D" -iname '*.inf' | wc -l) INF, $(du -sm --apparent-size "$D" | cut -f1) MB"
}

driver_pack_bootwim() {
  local cmds; cmds=$(mktemp)
  test -s "$DRIVERS_CACHE/pack/storage/intel-vmd/iaStorVD.inf" || { echo "ERRORE: manca Intel VMD nel driver pack"; return 1; }
  # DriverPaths punta a X:\drivers: cartella, prep.cmd e tpl_1.part vanno sempre insieme
  cat > "$cmds" <<CMDS
delete --recursive --force /drivers
add '$DRIVERS_CACHE/pack/storage' /drivers
delete --force /sources/oem/prep.cmd
add '$_DP_REPO/iso/assets/oem/prep.cmd' /sources/oem/prep.cmd
delete --force /sources/oem/tpl_1.part
add '$_DP_REPO/iso/assets/oem/tpl_1.part' /sources/oem/tpl_1.part
CMDS
  wimlib-imagex update "$1" 2 --rebuild < "$cmds" >/dev/null || { rm -f "$cmds"; return 1; }
  rm -f "$cmds"
}

driver_pack_verify() {
  local D="$1/$_DP_EXTRA" t f
  t=$(mktemp -d)
  if [ -n "$(find "$D" -iname '*.pdb' -print -quit)" ]; then echo "FAIL: .pdb in Drivers_Extra"; return 1; fi
  for f in e2fn.inf e1dn.inf mtkwl6ex.inf netrtwlane601.inf netrtwlane613.inf; do
    [ -n "$(find "$D" -name "$f" -print -quit)" ] || { echo "FAIL: $f assente da Drivers_Extra"; return 1; }
  done
  wimlib-imagex extract "$1/sources/boot.wim" 2 /drivers /sources/oem/prep.cmd /sources/oem/tpl_1.part --dest-dir="$t" --no-acls >/dev/null || { echo "FAIL: Intel VMD assente da boot.wim"; return 1; }
  test -s "$t/drivers/intel-vmd/iaStorVD.sys" && grep -q drvload "$t/prep.cmd" && grep -qF 'X:\drivers' "$t/tpl_1.part" || { echo "FAIL: WinPE non carica Intel VMD"; return 1; }
  rm -rf "$t"
}
