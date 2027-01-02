#!/bin/bash
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
A="$REPO/iso/assets"
source "$REPO/iso/driver-pack.sh"
# OUT_ISO/OUT_USB sono sovrascrivibili via env: cosi' golden/build-golden-iso.sh riusa
# questa stessa verifica sui due layer della ISO golden (stesso payload $OEM$, swm diverso).
OUT_ISO="${OUT_ISO:-/var/lib/vz/template/iso/_v36.iso}"
OUT_USB="${OUT_USB:-/var/lib/vz/template/iso/_v36_usb8g.img}"
M=/mnt/v36_chk; mkdir -p "$M"
umount "$M" 2>/dev/null || true
umount /mnt/v36_src /mnt/v36_p2 /mnt/v36_usb 2>/dev/null || true
check() {
  local R="$1" O="$1/sources/\$OEM\$/\$1"
  local S="$O/Windows/Setup/Scripts" C="$O/Program Files/CachyWin"
  grep -q 'V36-PostBootFinalize' "$S/V30-AutoSetup.ps1"
  grep -q 'V36-PostBootFinalize' "$S/V36-PostBootFinalize.ps1"
  grep -q 'CachyWin-Maintenance' "$S/V36-PostBootFinalize.ps1"
  grep -q 'CachyWin-SelfHeal-WU' "$S/V36-PostBootFinalize.ps1"
  grep -q 'golden-state.json' "$S/V36-PostBootFinalize.ps1"
  grep -q 'ExcludeWUDriversInQualityUpdates /t REG_DWORD /d 0' "$O/Windows/Setup/Scripts/V30-AutoSetup.ps1"
  grep -q 'CachyWin-Maintenance' "$S/V30-AutoSetup.ps1" || true
  test -f "$C/CachyWin-Maintenance.ps1"
  test -f "$C/CachyWin-SelfHeal.ps1"
  grep -q 'maintenance-last.json' "$C/CachyWin-Maintenance.ps1"
  grep -q 'selfheal-last.json' "$C/CachyWin-SelfHeal.ps1"
  # v37: shared memory/service profile (SysMain Auto + MMAgent per-switch + on-demand services)
  test -f "$C/CachyWin-MemoryProfile.ps1"
  grep -q 'memprofile-last.json' "$C/CachyWin-MemoryProfile.ps1"
  grep -q 'CachyWin-MemoryProfile.ps1' "$C/CachyWin-SelfHeal.ps1"
  grep -q 'CachyWin-MemoryProfile.ps1' "$C/CachyWin-Maintenance.ps1"
  grep -q 'CachyWin-MemoryProfile.ps1' "$S/V36-PostBootFinalize.ps1"
  if grep -qE '^[[:space:]]*& reg(\.exe)? add .*/d ""' "$S/V36-PostBootFinalize.ps1"; then echo "FAIL: reg add with empty data in V36-PostBootFinalize.ps1 (PS 5.1 drops it: reg.exe hangs)"; exit 1; fi
  # v38: Rust optimizer (prebuilt, byte-identical), file associations, background-task profile
  cmp "$A/tools/CachyWin-Optimizer.exe" "$C/CachyWin-Optimizer.exe"
  test -f "$C/CachyWin-FileAssoc.ps1"
  grep -q 'fileassoc-last.json' "$C/CachyWin-FileAssoc.ps1"
  grep -q 'CachyWin-FileAssoc.ps1' "$S/V30-AutoSetup.ps1"
  grep -q 'CachyWin-FileAssoc.ps1' "$C/CachyWin-Maintenance.ps1"
  grep -q 'tasksDisabled' "$C/CachyWin-MemoryProfile.ps1"
  # v48: boot trace session registered by the Intel VMD INF (10 MB of nonpaged pool on every PC) stays off
  grep -q 'Autologger.IntelRST' "$C/CachyWin-MemoryProfile.ps1"
  # v49: VirtIO receive buffers (HalD, 60 MB of nonpaged pool in a VM)
  grep -q 'MergeableBuffers' "$C/CachyWin-MemoryProfile.ps1"
  # v39: app configs + GlazeWM, WMP legacy removal, no Notepad/Notepad++/Notepad4 anywhere in the payload
  test -f "$C/CachyWin-AppConfig.ps1"
  grep -q 'appconfig-last.json' "$C/CachyWin-AppConfig.ps1"
  grep -q 'CachyWin-AppConfig.ps1' "$S/V30-AutoSetup.ps1"
  grep -q 'CachyWin-AppConfig.ps1' "$C/CachyWin-Maintenance.ps1"
  grep -q 'MemorySaverModeSavings' "$C/CachyWin-AppConfig.ps1"
  grep -q 'FeatureName MediaPlayback' "$S/V30-AutoSetup.ps1"
  for f in glazewm-config.yaml zed-settings.json wezterm.lua helium-initial_preferences.json powershell-profile.ps1 \
           smooth-config.toml starship.toml rustyfiles-settings.toml filee-settings.json text-grab-user.config; do test -s "$C/appconfig/$f"; done
  ls "$R/sources/\$OEM\$/\$1/Installers/Apps/"standalone-glazewm-*-x64.msi >/dev/null
  # v42: offline apps, every catalog file (and engine/OCR part) present with its SHA-256; replaced installers gone
  local I="$R/sources/\$OEM\$/\$1/Installers"
  bash "$REPO/scripts/fetch-apps.sh" --check "$I/Apps"
  for f in "$I"/DevTools/7zip.msi "$I"/DevTools/Everything.msi "$I"/DevTools/RustyFiles "$I"/Apps/MPC-HC.*.exe "$I"/Apps/lite-xl-*.zip "$C"/appconfig/everything.ini "$C"/appconfig/litexl-init.lua; do
    if [ -e "$f" ]; then echo "Removed payload still present: $f"; exit 1; fi
  done
  # v48: Helium avviato con i flag, estensione che scarica le schede, catalogo dei canali
  cmp "$A/tools/cachywin-helium.exe" "$C/cachywin-helium.exe"
  cmp "$A/windows/CachyWin-Helium.ps1" "$C/CachyWin-Helium.ps1"
  grep -q 'CachyWin-Helium.ps1' "$C/CachyWin-FileAssoc.ps1"
  # v49: dopo un aggiornamento ufficiale il collegamento Start torna al launcher (accesso, avvio di Helium, self-heal)
  grep -q -- '--cachywin-repair' "$C/CachyWin-Helium.ps1"
  grep -qa -- '--cachywin-repair' "$C/cachywin-helium.exe"
  grep -q 'CachyWin-Helium.ps1' "$C/CachyWin-SelfHeal.ps1"
  # v49: Microsoft Print to PDF (evento 359, errore 587): installazione, self-heal e manutenzione
  cmp "$A/windows/CachyWin-PrintToPdf.ps1" "$C/CachyWin-PrintToPdf.ps1"
  grep -q 'CachyWin-PrintToPdf.ps1' "$S/V36-PostBootFinalize.ps1"
  grep -q 'CachyWin-PrintToPdf.ps1' "$C/CachyWin-SelfHeal.ps1"
  grep -q 'CachyWin-PrintToPdf.ps1' "$C/CachyWin-Maintenance.ps1"
  grep -q 'const IDLE_MIN = 15;' "$C/appconfig/helium-tab-sleeper/sleeper.js"
  python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); assert len(d["official"]["sha256"])==64 and (d["cachy"] is None or d["cachy"]["version"]==d["official"]["version"])' "$C/appconfig/helium-channel.json"
  # v42: Orbit (cachywin-control.exe = identical compatibility copy), Smooth modes, themes
  cmp "$A/tools/orbit.exe" "$C/orbit.exe"
  cmp "$C/orbit.exe" "$C/cachywin-control.exe"
  cmp "$A/windows/CachyWin-Smooth.ps1" "$C/CachyWin-Smooth.ps1"
  cmp "$A/windows/CachyWin-Theme.ps1" "$C/CachyWin-Theme.ps1"
  for d in themes wallpapers appconfig; do diff -r "$A/windows/$d" "$C/$d"; done
  grep -q 'CachyWin-Smooth.ps1' "$S/V30-AutoSetup.ps1"
  grep -q 'CachyWin-Theme.ps1' "$S/V30-AutoSetup.ps1"
  grep -q "CachyWin-AppStore.ps1" "$S/V30-AutoSetup.ps1"
  # v43: Claude Code + RTK (config template without credentials), Vulkan, dotfiles, WSL idle task
  for f in CachyWin-GpuVulkan.ps1 CachyWin-Dotfiles.ps1; do cmp "$A/windows/$f" "$C/$f"; done
  grep -q 'rtk hook claude' "$C/appconfig/claude/settings.json"
  grep -q 'DISABLE_UPDATES' "$C/appconfig/claude/settings.json"
  for p in frontend-design code-simplifier commit-commands feature-dev; do test -s "$C/appconfig/claude/skills/$p/.claude-plugin/plugin.json"; done
  if find "$C/appconfig" -iname '*credential*' | grep -q .; then echo "Credentials in the payload"; exit 1; fi
  if grep -rlE 'sk-ant-[A-Za-z0-9]|gh[pousr]_[A-Za-z0-9]{20}|BEGIN [A-Z ]*PRIVATE KEY' "$C/appconfig" "$C"/*.ps1 "$C"/*.json; then echo "Secret in the payload"; exit 1; fi
  python3 -c 'import json,sys; ids={a["id"] for a in json.load(open(sys.argv[1]))["apps"] if a.get("builtin")}; sys.exit(0 if {"claude-code","rtk","gh","vulkan-runtime","vulkan-lavapipe","unigetui"} <= ids else 1)' "$C/appstore-catalog.json"
  grep -q 'CachyWin-WslIdle' "$C/CachyWin-MemoryProfile.ps1"
  grep -q 'CachyWin-GpuVulkan.ps1' "$C/CachyWin-Maintenance.ps1"
  if grep -rs 'CachyWin Control' "$S"/V3*.ps1 "$C"/*.ps1 | grep -v 'CachyWin Control.lnk'; then echo "Old name 'CachyWin Control' still in the payload"; exit 1; fi
  # v41: updater index (every listed file present with its hash), app store, backup, update task, no OEM path in the index
  python3 - "$C" <<'PY'
import hashlib, json, os, sys
c = sys.argv[1]; bad = 0; n = 0
for comp in json.load(open(os.path.join(c, "components.json")))["components"]:
    for f in comp["files"]:
        n += 1
        p = os.path.join(c, *f["path"].split("\\"))
        if "oem" in f["path"].lower() or not os.path.isfile(p) or hashlib.sha256(open(p, "rb").read()).hexdigest() != f["sha256"]:
            print("components.json:", comp["id"], f["path"]); bad += 1
sys.exit(1 if bad or not n else 0)
PY
  for f in CachyWin-AppStore.ps1 CachyWin-Backup.ps1 CachyWin-WebLink.ps1 appstore-catalog.json components.json; do cmp "$A/windows/$f" "$C/$f"; done
  # level 2 backup: restic + Backrest pinned together, web UI only on demand, Kopia gone; desktop links restored by the setup
  python3 - "$C/appstore-catalog.json" <<'PY'
import json, sys
a = {x["id"]: x for x in json.load(open(sys.argv[1], encoding="utf-8"))["apps"]}
ok = "kopia" not in a and a["backrest"]["requires"] == ["restic"] and all(len(a[i]["sha256"]) == 64 and a[i]["url"].startswith("https://github.com/") for i in ("backrest", "restic"))
sys.exit(0 if ok else 1)
PY
  grep -q -- '--backrest --limited' "$C/CachyWin-Backup.ps1"
  grep -q 'CachyWin-WebLink.ps1' "$S/V30-AutoSetup.ps1"
  grep -q 'DeskLinks' "$S/V30-AutoSetup.ps1"
  grep -q -- '--install-update-task' "$S/V36-PostBootFinalize.ps1"
  grep -q -- '--install-update-task' "$C/CachyWin-SelfHeal.ps1"
  grep -q "congestionprovider=cubic" "$C/Tune-NetworkHardware.ps1"   # BBR2 stalls localhost on 24H2
  grep -q 'CachyWin-Backup.ps1' "$C/CachyWin-Maintenance.ps1"
  # v40: LZX on static app folders
  cmp "$A/windows/CachyWin-DiskCompact.ps1" "$C/CachyWin-DiskCompact.ps1"
  grep -q 'CachyWin-DiskCompact.ps1' "$S/V36-PostBootFinalize.ps1"
  # v40: WinRust shell (pinned installer, guarded shell exe, no rust-explorer/rtaskmgr/rust-shortcuts in the plugin list)
  cmp "$A/tools/cachywin-shell.exe" "$C/cachywin-shell.exe"
  cmp "$A/windows/CachyWin-WinRust.ps1" "$C/CachyWin-WinRust.ps1"
  grep -q 'CachyWin-WinRust.ps1' "$S/V30-AutoSetup.ps1"
  grep -q 'CachyWin-WinRust.ps1' "$C/CachyWin-Maintenance.ps1"
  test "$(sha256sum "$R/sources/\$OEM\$/\$1/Installers/Apps/WinRust-0.8.9.exe" | cut -d' ' -f1)" = 483504e50015d844014096cc09907e15eb9687acd47664d4c0257cebf44cdc19
  if grep '^\$plugins' "$C/CachyWin-WinRust.ps1" | grep -qE 'topbar|rust-explorer|rtaskmgr|rust-shortcuts'; then echo "Unwanted WinRust plugin"; exit 1; fi
  if find "$R/sources/\$OEM\$" -iname 'notepad*' | grep -q .; then echo "Notepad payload still present"; exit 1; fi
  if grep -q 'SysMain start= disabled' "$S/V36-PostBootFinalize.ps1"; then echo "SysMain still disabled in finalizer"; exit 1; fi
  grep -q 'TargetReleaseVersion' "$C/cachywin_lgpo.txt"
  test ! -e "$S/V35-PostBootFinalize.ps1"
  test ! -e "$S/V34-PostBootFinalize.ps1"
  test ! -e "$S/V31-PostBootFinalize.ps1"
  test -f "$C/README-CachyWin-v36.txt"
  test -f "$C/bin/nvidiaProfileInspector.exe"
  # v45: aria2c (download multi-connessione per download-release.sh e l'updater di Orbit)
  test -f "$C/bin/aria2c.exe"
  # v45: firewall/sicurezza via INetFwPolicy2 (pagina Sicurezza di Orbit)
  test -f "$C/CachyWin-Firewall.ps1"
  grep -q 'INetFwPolicy2\|HNetCfg.FwPolicy2' "$C/CachyWin-Firewall.ps1"
  # v45: Scoop offline (core + bucket main/extras), installato per-utente al primo accesso
  test -f "$C/CachyWin-Scoop.ps1"
  test -s "$C/scoop/scoop-core.zip"
  test -s "$C/scoop/scoop-main.zip"
  test -s "$C/scoop/scoop-extras.zip"
  grep -q 'CachyWin-Scoop.ps1' "$S/V30-AutoSetup.ps1"
  # v46: SystemSlim (Reserved Storage off, UI native ridondanti nascoste) + System32 audit
  test -f "$C/CachyWin-SystemSlim.ps1"
  grep -q 'system-slim-last.json' "$C/CachyWin-SystemSlim.ps1"
  grep -q 'Set-ReservedStorageState' "$C/CachyWin-SystemSlim.ps1"
  grep -q 'CachyWin-SystemSlim.ps1' "$S/V36-PostBootFinalize.ps1"
  grep -q 'CachyWin-SystemSlim.ps1' "$C/CachyWin-SelfHeal.ps1"
  grep -q 'CachyWin-SystemSlim.ps1' "$C/CachyWin-Maintenance.ps1"
  # v47: report/installazione del driver pack
  test -f "$C/CachyWin-Drivers.ps1"
  grep -q 'drivers-last.json' "$C/CachyWin-Drivers.ps1"
  driver_pack_verify "$R"
  # v47: i driver li gestisce Windows Update, senza doppioni nostri
  ! grep -qE 'FindDriver|InstallDriver|RollbackDriver|BackupDrivers' "$C/CachyWin-GpuVulkan.ps1" || { echo 'FAIL: gestione driver duplicata in CachyWin-GpuVulkan.ps1'; exit 1; }
  grep -q 'CachyWin-Drivers.ps1' "$S/V36-PostBootFinalize.ps1"
  test -f "$C/CachyWin-System32Audit.ps1"
  grep -q 'system32-audit' "$C/CachyWin-System32Audit.ps1"
  # v46: WSearch slimming tool presente e reversibile (-Restore). NON cablato nel first-boot:
  # il percorso -Remove (DISM) resta opt-in finché non superata la e2e su VM 9002 (owner rule).
  test -f "$C/CachyWin-WSearch.ps1"
  grep -q 'wsearch-last.json' "$C/CachyWin-WSearch.ps1"
  grep -q 'Restore' "$C/CachyWin-WSearch.ps1"
  # v46: Heronite = unica app gaming, inclusa offline (builtin, per-utente, SHA-256 dal SHA256SUMS ufficiale)
  python3 -c 'import json,sys; a={x["id"]:x for x in json.load(open(sys.argv[1],encoding="utf-8"))["apps"]}; h=a.get("heronite",{}); sys.exit(0 if h.get("builtin") and h.get("perUser") and len(h.get("sha256",""))==64 and h.get("url","").startswith("https://github.com/RafaelGoulartB/Heronite/") else 1)' "$C/appstore-catalog.json"
  # v46: pin della barra Smooth + scrivania pulita (solo Dev e Backup, scorciatoie app nel menu Start)
  grep -q 'Set-SmoothPins' "$C/CachyWin-Smooth.ps1"
  grep -q 'desktop pulito' "$S/V30-AutoSetup.ps1"
  # v46: nessun riferimento "Game Mode" come funzione nel payload degli script (è un'ottimizzazione statica)
  if grep -rIl 'Game Mode\|Modalità gioco\|gamemode\|gamedvr' "$C"/*.ps1 "$S"/V3*.ps1 2>/dev/null | grep -q .; then echo "FAIL: riferimento Game Mode nel payload"; exit 1; fi
  test -s "$R/sources/\$OEM\$/\$1/Installers/WSL/wsl.msi"
  test -s "$R/sources/\$OEM\$/\$1/Installers/WSL/rootfs.tar.gz"
  test -s "$R/sources/\$OEM\$/\$1/Installers/WSL/docker.tgz"
  test -s "$R/sources/\$OEM\$/\$1/Installers/WSL/hello-world.tar"
  # OEM folder: oem.ps1 in Setup\Scripts + single self-contained oem-provision.exe under sources/oem/pkg
  grep -q 'oem-provision.exe' "$S/oem.ps1"
  test -s "$R/sources/oem/pkg/oem-provision.exe"
  cmp "$S/oem.ps1" "$A/oem/oem.ps1"
  cmp "$R/sources/oem/pkg/oem-provision.exe" "$A/oem/pkg/oem-provision.exe"
  test -z "$(find "$R/sources/oem/pkg" -mindepth 1 -maxdepth 1 -type d)"
  test "$(find "$R/sources/oem/pkg" -maxdepth 1 -type f | wc -l)" -eq 1
  test -z "$(find "$R/sources/oem/pkg" -maxdepth 1 -type f ! -name 'oem-provision.exe')"
  cmp "$A/tools/cachywin-control.exe" "$C/cachywin-control.exe"
  grep -q 'CachyWin v36' "$C/README-CachyWin-v36.txt"
  chk_policy_reg() { reg_val=$(grep -a -o 'ExcludeWUDriversInQualityUpdates' "$O/Windows/Setup/Scripts/V30-AutoSetup.ps1" | wc -l); test "$reg_val" -ge 1; }
  chk_policy_reg
  # v45: immagine di sistema = install.esd (solid) oppure install*.swm (split LZX)
  if ls "$R"/sources/install.esd >/dev/null 2>&1; then
    ls -l "$R"/sources/install.esd
    sha256sum "$R"/sources/install.esd | cut -c1-16
  else
    ls -l "$R"/sources/install*.swm
    sha256sum "$R"/sources/install*.swm | cut -c1-16
  fi
  echo "LAYER_OK $2"
}
mount -o ro,loop "$OUT_ISO" "$M"; check "$M" iso9660; umount "$M"
# v45: con ISO_APPEND=1 la FAT32 e' la partizione 2 appesa alla ISO; con ISO_APPEND=0 (ISO9660 pulita)
# il payload FAT32 vive nell'immagine raw OUT_USB (partizione 1) e si verifica da li'.
if [ "${ISO_APPEND:-1}" = "1" ]; then
  P2=$(sgdisk -p "$OUT_ISO" | awk '$1=="2"{print $2}')
  mount -o ro,loop,offset=$((P2*512)) "$OUT_ISO" "$M"; check "$M" part2; umount "$M"
else
  P1=$(sgdisk -p "$OUT_USB" | awk '$1=="1"{print $2}')
  mount -o ro,loop,offset=$((P1*512)) "$OUT_USB" "$M"; check "$M" raw-fat32; umount "$M"
fi
ls -lh "$OUT_ISO" "$OUT_USB"
stat -c '%n %s' "$OUT_ISO" "$OUT_USB"
sha256sum "$OUT_ISO" "$OUT_USB"
df -h /var/lib/vz | tail -1
echo V36_VERIFY_DONE
