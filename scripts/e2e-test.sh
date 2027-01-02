#!/bin/bash
# CachyWin E2E - Clean 100% offline install of _v36.iso on VM 9002 (names stay v36 for continuity),
# verify ISO hash/size vs releases/manifest.json, wait for convergence, run --verify (SYSTEM via QGA
# AND DevUser via SSH), run CachyWin-Maintenance, run CachyWin-SelfHeal-WU and WAIT for it to finish
# before the reboot, check persistence after reboot, then print a readable PASS/FAIL summary.
# Exit code: 0 only if every release-gating result is PASS. NEVER touches VM 9001.
set -u
# ISO e hash attesi sovrascrivibili via env: cosi' lo stesso E2E valida sia la ISO normale
# (default, confronto vs manifest latest) sia la ISO golden (E2E_ISO + E2E_EXPECT_SHA/SIZE).
ISO="${E2E_ISO:-/var/lib/vz/template/iso/_v36.iso}"
REPO="$(cd "$(dirname "$0")/.." && pwd)"
MANIFEST="$REPO/releases/manifest.json"
test -f "$ISO" || { echo "NO ISO"; exit 1; }
# E2E_VARIANT=netinstall: ISO montata come CD-ROM (o E2E_MEDIA=usb), rete attiva da subito. Include l'helper di
# licenza offline del proprietario come la ISO offline: LicenseStatus=1 e' atteso ed e' criterio di esito (gate uguale).
VARIANT="${E2E_VARIANT:-full}"
MEDIA="${E2E_MEDIA:-cdrom}"
LOG="${E2E_LOG:-/root/e2e_v36.log}"
: > "$LOG"
exec > >(tee -a "$LOG") 2>&1

# --- helpers ---------------------------------------------------------------
qgaps() {  # run a short PowerShell snippet via QGA and print its stdout
  qm guest exec 9002 --timeout 0 -- powershell -NoProfile -ExecutionPolicy Bypass -Command "$1" 2>/dev/null |
    python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('out-data','').strip()); e=d.get('err-data',''); print('ERR:'+e.strip()) if e.strip() else None" 2>/dev/null
}
qga_enc() {  # run a multi-line PowerShell script from stdin via EncodedCommand (robust quoting)
  local enc; enc=$(iconv -f UTF-8 -t UTF-16LE | base64 -w0)
  qm guest exec 9002 --timeout 0 -- powershell.exe -NoProfile -ExecutionPolicy Bypass -EncodedCommand "$enc" 2>/dev/null |
    python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('out-data','').strip()); e=d.get('err-data',''); print('ERR:'+e.strip()) if e.strip() else None" 2>/dev/null
}
get_ip() {  # first routable IPv4 of VM 9002 (skip loopback / APIPA)
  qm guest cmd 9002 network-get-interfaces 2>/dev/null | python3 -c '
import sys,json
try: d=json.load(sys.stdin)
except Exception: sys.exit(0)
for i in d:
    for a in i.get("ip-addresses",[]):
        ip=a.get("ip-address","")
        if a.get("ip-address-type")=="ipv4" and not ip.startswith("127.") and not ip.startswith("169.254."):
            print(ip); sys.exit(0)
' 2>/dev/null
}
kv()        { echo "$1" | grep -oE "$2=[^ ]+" | head -1 | cut -d= -f2-; }
fail_of()   { echo "$1" | grep -oE 'FAIL=[0-9]+' | head -1 | grep -oE '[0-9]+'; }
summary_of(){ echo "$1" | grep -oE 'PASS=[0-9]+ WARN=[0-9]+ FAIL=[0-9]+' | head -1; }

RESULTS=()
FAILS=0
record() {  # record <name> <PASS|FAIL|INFO> <detail>
  RESULTS+=("$1|$2|$3")
  [ "$2" = "FAIL" ] && FAILS=$((FAILS+1))
  echo "RESULT: [$2] $1 -- $3"
}
finish() {  # print summary and exit with coherent code
  echo ""
  echo "======================= E2E SUMMARY ======================="
  local r n s d
  for r in "${RESULTS[@]:-}"; do
    [ -z "$r" ] && continue
    IFS='|' read -r n s d <<<"$r"
    printf '  [%-4s] %-26s %s\n' "$s" "$n" "$d"
  done
  echo "-----------------------------------------------------------"
  echo "FAILS=$FAILS"
  if [ "$FAILS" -eq 0 ]; then echo "E2E_RESULT=PASS"; echo "=== E2E_DONE ==="; exit 0
  else echo "E2E_RESULT=FAIL"; echo "=== E2E_DONE ==="; exit 1; fi
}

# --- [0] ISO hash/size vs manifest -----------------------------------------
echo "=== [$(date)] Verify ISO in use vs releases/manifest.json ==="
GOT_SHA=$(sha256sum "$ISO" | awk '{print $1}'); GOT_SIZE=$(stat -c%s "$ISO")
echo "ISO in use: $ISO size=$GOT_SIZE sha256=$GOT_SHA"
if [ -n "${E2E_EXPECT_SHA:-}" ]; then
  echo "Expected (variant) ISO: size=${E2E_EXPECT_SIZE:-?} sha256=$E2E_EXPECT_SHA"
  if [ "$GOT_SHA" = "$E2E_EXPECT_SHA" ] && { [ -z "${E2E_EXPECT_SIZE:-}" ] || [ "$GOT_SIZE" = "$E2E_EXPECT_SIZE" ]; }; then
    record "iso-manifest" PASS "sha256 match expected variant (${E2E_LABEL:-golden})"
  else
    record "iso-manifest" FAIL "ISO differs from expected variant (expected $E2E_EXPECT_SHA)"
  fi
elif [ -f "$MANIFEST" ]; then
  read -r WANT_SHA WANT_SIZE < <(python3 - "$MANIFEST" <<'PY'
import json,sys
m=json.load(open(sys.argv[1]))
latest=m.get("latest")
rel=next((r for r in m.get("releases",[]) if r.get("version")==latest),{})
iso=rel.get("iso",{})
print(iso.get("sha256",""), iso.get("size",""))
PY
)
  echo "Manifest latest ISO: size=$WANT_SIZE sha256=$WANT_SHA"
  if [ -n "$WANT_SHA" ] && [ "$GOT_SHA" = "$WANT_SHA" ] && [ "$GOT_SIZE" = "$WANT_SIZE" ]; then
    record "iso-manifest" PASS "sha256+size match manifest latest"
  else
    record "iso-manifest" FAIL "ISO differs from manifest latest (expected $WANT_SHA/$WANT_SIZE)"
  fi
else
  record "iso-manifest" FAIL "manifest not found: $MANIFEST"
fi

# --- [1] Recreate VM 9002 offline ------------------------------------------
echo "=== [$(date)] Recreate VM 9002 offline with _v36.iso ==="
qm stop 9002 --skiplock 1 2>/dev/null || true
sleep 2
qm destroy 9002 --purge 1 2>/dev/null || true
if [ "$VARIANT" = netinstall ]; then
  NIC="virtio=BC:24:11:F3:17:A9,bridge=vmbr0"
else NIC="virtio=BC:24:11:F3:17:A9,bridge=vmbr0,link_down=1"; fi
# v45: la ISO9660 pulita (ISO_APPEND=0) NON ha MBR isohybrid ne' FAT32 appesa, quindi avvia solo come
# CD-ROM (El Torito), non come disco USB raw. L'immagine raw .img (GPT+FAT32) invece avvia come usb-storage.
# Quindi: MEDIA=cdrom -> attacco CD (ISO9660 e netinstall); MEDIA=usb -> usb-storage (raw .img o ISO ibrida).
if [ "$MEDIA" = cdrom ]; then
  NETBOOT=(--net0 "$NIC" --ide2 "$ISO,media=cdrom" --boot "order=sata0;ide2")
else
  NETBOOT=(--net0 "$NIC" --boot order=sata0
    --args "-drive file=$ISO,if=none,id=us,format=raw,readonly=on -device usb-storage,drive=us,bootindex=0")
fi
# Secure Boot: pre-enrolled-keys=1 (default) enrolla le chiavi Microsoft (su questo Proxmox: db 2023k ->
# test Secure Boot CA 2023). E2E_SECUREBOOT=0 crea l'efidisk senza chiavi (Secure Boot non applicato):
# utile per isolare problemi di NVRAM/OVMF del supporto (es. multi-reboot da CD) dal contenuto dell'immagine.
SECUREBOOT="${E2E_SECUREBOOT:-1}"
qm create 9002 --name v36-test --memory 4096 --cores 4 --ostype win11 --machine q35 --bios ovmf \
  --scsihw virtio-scsi-pci --agent enabled=1 --serial0 socket --vga std --cpu host \
  --efidisk0 "local-zfs:1,efitype=4m,pre-enrolled-keys=$SECUREBOOT" \
  --tpmstate0 local-zfs:4,version=v2.0 \
  --sata0 local-zfs:40 --sata1 local-zfs:10 \
  "${NETBOOT[@]}"
qm start 9002

STATUS_PS='$lic=(Get-CimInstance SoftwareLicensingProduct -Filter "PartialProductKey IS NOT NULL"|Select -First 1).LicenseStatus; $t1=[bool](Get-ScheduledTask -TaskName "*PostBootFinalize*" -EA 0); $t2=[bool](Get-ScheduledTask -TaskName "*Oem*" -EA 0); $pkg=(Test-Path "C:\Windows\Temp\pkg"); $m1=[bool](Get-ScheduledTask -TaskName "CachyWin-Maintenance" -EA 0); $m2=[bool](Get-ScheduledTask -TaskName "CachyWin-SelfHeal-WU" -EA 0); $gs=(Test-Path "C:\ProgramData\CachyWin\golden-state.json"); "LIC=$lic FIN=$t1 OEMT=$t2 PKG=$pkg MAINT=$m1 SELF=$m2 GS=$gs"'

# netinstall usa lo stesso criterio dell'offline, LIC=1 incluso: la variante include l'helper di licenza del
# proprietario (sources/oem ricopiato su CWNET) -> attivazione offline come la ISO offline.
CONV_RE='LIC=1 FIN=False OEMT=False PKG=False MAINT=True SELF=True GS=True'
START_TS=$(date +%s); STREAK=0; OK=0; CONV_SEC=0
# perf (roadmap 2 D): poll piu' fine (20s invece di 30s) per rilevare la convergenza appena i
# marker compaiono. v45: tetto alzato a 300*20s=6000s perche' l'apply di install.esd (solid LZMS)
# e' piu' lento del vecchio LZX split; una build buona esce comunque appena converge (2-streak).
for i in $(seq 1 300); do
  sleep 20
  EL=$(( $(date +%s) - START_TS ))
  if qm guest cmd 9002 ping >/dev/null 2>&1; then
    RES=$(qgaps "$STATUS_PS")
    echo "[$i | ${EL}s] QGA=yes | $RES"
    if echo "$RES" | grep -qE "$CONV_RE"; then
      STREAK=$((STREAK + 1)); [ $STREAK -ge 2 ] && { OK=1; CONV_SEC=$EL; echo "=== CONVERGED at ${EL}s ==="; break; }
    else STREAK=0; fi
  else
    echo "[$i | ${EL}s] QGA=no"; STREAK=0
  fi
done
if [ $OK -eq 1 ]; then
  record "convergence" PASS "${CONV_SEC}s (finalizers cleared, tasks armed)"
  record "license-status" PASS "LicenseStatus=1 (offline)"
  if [ "$VARIANT" = netinstall ]; then
    NP=$(qgaps '$c=Get-Partition -DriveLetter C; "CWNET=$([bool](Get-Volume -FileSystemLabel CWNET -EA 0)) LOG=$(Test-Path C:\ProgramData\CachyWin\netinstall.log) CGB=$([math]::Round($c.Size/1GB,1)) DISKGB=$([math]::Round((Get-Disk $c.DiskNumber).Size/1GB,1))"')
    if echo "$NP" | grep -q "CWNET=False LOG=True"; then record "netinstall-cleanup" PASS "$NP"; else record "netinstall-cleanup" FAIL "$NP"; fi
  fi
else
  record "convergence" FAIL "NOT CONVERGED within timeout"
  finish
fi

# --- [2] Enable network for DevUser SSH ------------------------------------
echo "=== Enable network (link_down=0); maintenance/self-heal still run as SYSTEM via QGA ==="
qm set 9002 --net0 virtio=BC:24:11:F3:17:A9,bridge=vmbr0 >/dev/null
sleep 20
ip neigh | grep -i bc:24:11:f3:17:a9 | head -2 || true

# --- [3] Maintenance task (trigger + wait) ---------------------------------
echo "=== RUN MAINTENANCE TASK (manual trigger) ==="
qgaps 'Start-ScheduledTask -TaskName "CachyWin-Maintenance"; Start-Sleep -Seconds 5; (Get-ScheduledTask -TaskName "CachyWin-Maintenance").State'
for i in $(seq 1 72); do   # up to 12 min: DISM e DiskCompact possono essere lenti
  sleep 10
  ST=$(qgaps '(Get-ScheduledTask -TaskName "CachyWin-Maintenance" -EA 0).State')
  echo "  [${i}] maintenance state: ${ST:-?}"
  if [ -n "$ST" ] && [ "$ST" != "Running" ]; then
    # Sotto carico QGA puo' rispondere vuoto: non fermarsi al primo vuoto, confermare prima di uscire
    sleep 3
    ST2=$(qgaps '(Get-ScheduledTask -TaskName "CachyWin-Maintenance" -EA 0).State')
    [ "$ST2" != "Running" ] && break
  fi
done
sleep 2
MAINT=$(qgaps '$j=Get-Content "C:\ProgramData\CachyWin\maintenance-last.json" -Raw -EA 0 | ConvertFrom-Json; $d=@($j.driftNewServices).Count+@($j.driftNewTasks).Count+@($j.driftNewDrivers).Count+@($j.driftNewFilters).Count; "STATUS=$($j.status) DUR=$($j.durationSec) RECL=$($j.reclaimedMB) DRIFT=$d"')
echo "  maintenance: $MAINT"
M_STATUS=$(kv "$MAINT" STATUS)
if [ "$M_STATUS" = "ok" ]; then
  record "maintenance" PASS "status=ok dur=$(kv "$MAINT" DUR)s reclaimed=$(kv "$MAINT" RECL)MB drift=$(kv "$MAINT" DRIFT)"
else
  record "maintenance" FAIL "status=${M_STATUS:-unknown} ($MAINT)"
fi
qgaps '"=== Tasks ==="; Get-ScheduledTask | ? TaskName -like "CachyWin-*" | % { "$($_.TaskName) = $($_.State)" } | Out-String'

# --- [4] Self-heal task (trigger + WAIT for completion BEFORE reboot) -------
echo "=== RUN SELF-HEAL TASK (manual trigger) and WAIT for completion ==="
SH_PS='$t=(Get-ScheduledTask -TaskName "CachyWin-SelfHeal-WU" -EA 0).State; $f=Get-Item "C:\ProgramData\CachyWin\selfheal-last.json" -EA 0; $j=$null; if($f){ $j=Get-Content $f.FullName -Raw -EA 0 | ConvertFrom-Json }; "STATE=$t TICKS=$($f.LastWriteTimeUtc.Ticks) STATUS=$($j.status) DUR=$($j.durationSec) POL=$($j.policiesCount)"'
PREV_TICKS=$(kv "$(qgaps "$SH_PS")" TICKS)
qgaps 'Start-ScheduledTask -TaskName "CachyWin-SelfHeal-WU"' >/dev/null
SH_STATUS=""; SH_LINE=""
for i in $(seq 1 48); do   # up to ~480s
  sleep 10
  SH_LINE=$(qgaps "$SH_PS")
  echo "  [${i}] selfheal: $SH_LINE"
  ST=$(kv "$SH_LINE" STATE); TK=$(kv "$SH_LINE" TICKS); SH_STATUS=$(kv "$SH_LINE" STATUS)
  if [ "$ST" != "Running" ] && [ -n "$TK" ] && [ "$TK" != "$PREV_TICKS" ]; then break; fi
done
echo "  selfheal final: $SH_LINE"
if [ "$SH_STATUS" = "ok" ]; then
  record "selfheal" PASS "status=ok dur=$(kv "$SH_LINE" DUR)s policies=$(kv "$SH_LINE" POL)/15"
else
  record "selfheal" FAIL "status=${SH_STATUS:-timeout} ($SH_LINE)"
fi
qgaps '"=== selfheal-last.json ==="; Get-Content "C:\ProgramData\CachyWin\selfheal-last.json" -Raw -EA 0'

# --- [5] Reboot and check persistence --------------------------------------
echo "=== Reboot to check persistence ==="
qgaps 'shutdown.exe /r /t 5 /f' >/dev/null
sleep 45
for i in $(seq 1 30); do qm guest cmd 9002 ping >/dev/null 2>&1 && break; sleep 10; done
sleep 60
if qm guest cmd 9002 ping >/dev/null 2>&1; then
  record "reboot-persist" PASS "QGA responsive after reboot"
else
  record "reboot-persist" FAIL "QGA not responsive after reboot"
  finish
fi
qgaps '"=== AFTER REBOOT: tasks ==="; Get-ScheduledTask | ? TaskName -like "CachyWin-*" | % { "$($_.TaskName) = $($_.State) Next=$($_.NextRunTime)" } | Out-String; "=== maintenance ==="; Get-Content "C:\ProgramData\CachyWin\maintenance-last.json" -Raw -EA 0 | ConvertFrom-Json | Select status,reclaimedMB,driftNewServices,driftNewTasks,driftNewDrivers,driftNewFilters | Out-String; "=== policies ==="; $w="HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate"; Get-ItemProperty $w | Select ExcludeWUDriversInQualityUpdates,TargetReleaseVersion,ProductVersion,TargetReleaseVersionInfo | Format-List | Out-String; "DisableSR=" + (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore" -EA 0).DisableSR; "NoAutoUpdate=" + (Get-ItemProperty "$w\AU" -EA 0).NoAutoUpdate; "EdgeUpdateTasks=" + ((Get-ScheduledTask -TaskName "MicrosoftEdgeUpdate*" -EA 0 | Measure-Object).Count)'

# --- [6] --verify as SYSTEM (QGA) and as DevUser (SSH) ---------------------
echo "=== --verify as SYSTEM (QGA) ==="
SYS_VERIFY=$(qgaps '& "C:\Program Files\CachyWin\orbit.exe" --verify 2>&1 | Select-Object -First 1')
echo "  SYSTEM: $SYS_VERIFY"
SYS_SUM=$(summary_of "$SYS_VERIFY")
# SYSTEM runs without a user hive: the HKCU/user-profile checks FAIL by design -> informational only.
record "verify-system" INFO "${SYS_SUM:-no summary} (HKCU checks FAIL by design as SYSTEM)"

echo "=== --verify as DevUser (SSH) ==="
VM_IP=$(get_ip)
echo "  VM IP: ${VM_IP:-<none>}"
if [ -n "${VM_IP:-}" ]; then
  # Authorize the Proxmox host key for admin SSH on the VM (test-time only; no key is shipped in the ISO).
  PUBKEY=$(cat /root/.ssh/id_rsa.pub 2>/dev/null)
  if [ -n "$PUBKEY" ]; then
    qga_enc <<EOF
\$pub = @'
$PUBKEY
'@.Trim()
\$d = 'C:\ProgramData\ssh'
New-Item -ItemType Directory -Force -Path \$d | Out-Null
\$ak = Join-Path \$d 'administrators_authorized_keys'
\$cur = if (Test-Path \$ak) { Get-Content \$ak -Raw } else { '' }
if (\$cur -notmatch [regex]::Escape(\$pub)) { Add-Content -Path \$ak -Value \$pub -Encoding Ascii }
icacls \$ak /inheritance:r /grant 'Administrators:F' /grant 'SYSTEM:F' | Out-Null
Set-Service sshd -StartupType Automatic -ErrorAction SilentlyContinue
Start-Service sshd -ErrorAction SilentlyContinue
Restart-Service sshd -ErrorAction SilentlyContinue
"sshd=" + (Get-Service sshd -EA 0).Status
EOF
  fi
  SSH_OPTS="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=20 -o BatchMode=yes -i /root/.ssh/id_rsa"
  # orbit.exe is a GUI-subsystem app: launched over SSH it has no console and prints
  # nothing to the pipe. Use its --out file (written before any stdout use) and read it back,
  # via powershell -EncodedCommand to avoid cmd/ssh quoting issues with the "Program Files" path.
  DEV_PS='$ErrorActionPreference="SilentlyContinue"; $o="$env:USERPROFILE\dv_verify.txt"; Remove-Item $o -EA 0; & "C:\Program Files\CachyWin\orbit.exe" --verify --out $o | Out-Null; Start-Sleep -Milliseconds 400; if(Test-Path $o){ Get-Content $o -Raw } else { "NO_OUT_FILE" }'
  DEV_ENC=$(printf '%s' "$DEV_PS" | iconv -f UTF-8 -t UTF-16LE | base64 -w0)
  DEV_VERIFY=""
  for try in 1 2 3; do
    DEV_VERIFY=$(ssh $SSH_OPTS DevUser@"$VM_IP" "powershell -NoProfile -ExecutionPolicy Bypass -EncodedCommand $DEV_ENC" 2>/dev/null | tr -d '\r')
    [ -n "$(summary_of "$DEV_VERIFY")" ] && break
    sleep 8
  done
  echo "  DevUser: $(summary_of "$DEV_VERIFY")"
  DEV_SUM=$(summary_of "$DEV_VERIFY")
  DEV_FAIL=$(fail_of "$DEV_VERIFY")
  # netinstall include l'helper di licenza del proprietario come la ISO offline: il check licenza deve passare
  # (LicenseStatus=1), quindi il gate e' lo stesso dell'offline (PASS=55 FAIL=0). Nessuna esclusione.
  echo "$DEV_VERIFY" | grep FAIL | head -10
  if [ -n "$DEV_SUM" ] && [ "${DEV_FAIL:-1}" = "0" ]; then
    record "verify-devuser" PASS "$DEV_SUM"
  elif [ -n "$DEV_SUM" ]; then
    record "verify-devuser" FAIL "$DEV_SUM (FAIL must be 0)"
  else
    record "verify-devuser" FAIL "SSH --verify produced no summary (SSH/sshd issue?)"
  fi
else
  record "verify-devuser" FAIL "could not obtain VM IPv4 for DevUser SSH probe"
fi

# --- [7] v37/v38/v39 informational probes ----------------------------------
echo "=== v37 memory profile + RAM at >=10 min uptime (probe processes excluded) ==="
for i in $(seq 1 24); do
  UP=$(qgaps '[int]((Get-Date)-(Get-CimInstance Win32_OperatingSystem).LastBootUpTime).TotalMinutes' | head -1 | tr -dc '0-9')
  [[ "$UP" =~ ^[0-9]+$ ]] && [ "$UP" -ge 10 ] && break
  sleep 30
done
qgaps '$mm=Get-MMAgent; "MMAgent Comp=$($mm.MemoryCompression) Comb=$($mm.PageCombining) PreLaunch=$($mm.ApplicationPreLaunch) LaunchPF=$($mm.ApplicationLaunchPrefetching)"; "SysMain=" + ((Get-Service SysMain | % { "$($_.Status)/$($_.StartType)" })) + " Store=" + [bool](Get-Process -Name "Memory Compression" -EA 0); foreach($s in "vmms","WSLService","ssh-agent","ShellHWDetection","WlanSvc"){ $o=Get-Service $s -EA 0; "{0}={1}/{2}" -f $s,$o.Status,$o.StartType }; "memprofile notes: " + ((Get-Content C:\ProgramData\CachyWin\memprofile-last.json -Raw -EA 0 | ConvertFrom-Json).notes -join " | "); $os=Get-CimInstance Win32_OperatingSystem; $probe=(Get-Process | ? { $_.Id -eq $PID -or $_.ProcessName -in "WmiPrvSE","conhost" } | Measure WorkingSet64 -Sum).Sum; "UPTIME_MIN=" + [int]((Get-Date)-$os.LastBootUpTime).TotalMinutes + " RAM_USED_MB=" + [math]::Round(($os.TotalVisibleMemorySize-$os.FreePhysicalMemory)/1KB) + " PROBE_WS_MB=" + [math]::Round($probe/1MB) + " explorer=" + [bool](Get-Process explorer -EA 0); "PROCS=" + (Get-Process).Count + " SVCS=" + (Get-Service | ? Status -eq Running).Count'
echo "=== v38 Rust optimizer + background tasks + file associations ==="
qgaps '$p=Get-Process CachyWin-Optimizer -EA SilentlyContinue; "optimizer count=$(@($p).Count) privMB=$([math]::Round($p.PrivateMemorySize64/1MB,2)) exeKB=$([int]((Get-Item "C:\Program Files\CachyWin\CachyWin-Optimizer.exe").Length/1KB))"; $j=Get-Content C:\ProgramData\CachyWin\memprofile-last.json -Raw | ConvertFrom-Json; "tasksDisabled=$($j.tasksDisabled) orphan=$($j.tasksOrphan) enabledTotal=$($j.tasksEnabledTotal)"; $f=Get-Content C:\ProgramData\CachyWin\fileassoc-last.json -Raw -EA SilentlyContinue | ConvertFrom-Json; "fileassoc text=$($f.text) image=$($f.image) media=$($f.media) assoc=$($f.associations) notepadShim=$($f.notepadShim)"'
echo "=== v39 app configs + GlazeWM + WMP legacy removed ==="
qgaps '$j=Get-Content C:\ProgramData\CachyWin\appconfig-last.json -Raw | ConvertFrom-Json; "appconfig heliumPolicy=$($j.heliumPolicy) heliumPrefs=$($j.heliumPrefs) glazewm=$($j.glazewm) autostart=$($j.glazewmAutostart) written=$($j.filesWritten)"; "MediaPlayback=" + (Get-WindowsOptionalFeature -Online -FeatureName MediaPlayback).State; "notepad=" + (Test-Path C:\Windows\System32\notepad.exe) + "/" + (Test-Path C:\Windows\notepad.exe)'
# v37: the WSL cold-start check (WSLService Manual -> `wsl -d CachyWin-Ubuntu -e docker run --rm hello-world`)
# must run as DevUser over SSH: WSL distros are per-user, so QGA (SYSTEM) cannot see CachyWin-Ubuntu.
echo "=== v40/v42 WinRust components + LZX ==="
qgaps '$j=Get-Content C:\ProgramData\CachyWin\winrust-last.json -Raw | ConvertFrom-Json; "winrust rc=$($j.rc) installer=$($j.installer) components=$(@($j.components).Count)/6 autoUpdateOff=$($j.autoUpdateOff) notes=$($j.notes -join ";")"; $d=Get-Content C:\ProgramData\CachyWin\diskcompact-last.json -Raw | ConvertFrom-Json; "lzx $($d.mode) $($d.done)/$($d.folders) gainedMB=$($d.gainedMB) sec=$($d.durationSec)"'

echo "=== v42 session shell (Smooth + cachywin-shell, no Explorer, no WinRust bar) ==="
SHL=$(qgaps '$n={param($p) @(Get-Process $p -EA 0).Count}; "SMOOTH=$([int]((&$n smooth) -ge 1)) GUARD=$(&$n cachywin-shell) EXPLORER=$(&$n explorer) TOPBAR=$(&$n topbar) CFG=$(Test-Path C:\Users\*\AppData\Local\Smooth\config.toml) THEME=$(Test-Path C:\Users\*\AppData\Local\CachyWin\theme.json) STARSHIP=$(Test-Path "C:\Program Files\Starship\starship.exe")"')
echo "  shell: $SHL"
if echo "$SHL" | grep -q 'SMOOTH=1 GUARD=1 EXPLORER=0 TOPBAR=0 CFG=True THEME=True STARSHIP=True'; then record "session shell" PASS "$SHL"; else record "session shell" FAIL "$SHL"; fi

echo "=== v42 offline catalog apps ==="
APPS=$(qgaps '$c=@((Get-Content "C:\Program Files\CachyWin\appstore-catalog.json" -Raw | ConvertFrom-Json).apps | ? builtin); $j=Get-Content C:\ProgramData\CachyWin\apps-last.json -Raw -EA 0 | ConvertFrom-Json; $bad=@($c.id | ? { $id=$_; -not (@($j.apps) | ? { $_.id -eq $id -and $_.ok }) }); "APPS=$($c.Count-$bad.Count)/$($c.Count) BAD=[$($bad -join ",")] LEFTOVER=$(Test-Path C:\Installers)"')
echo "  apps: $APPS"
if echo "$APPS" | grep -qE 'APPS=([0-9]+)/\1 BAD=\[\] LEFTOVER=False'; then record "catalog apps" PASS "$APPS"; else record "catalog apps" FAIL "$APPS"; fi

echo "=== v43 Claude Code + RTK + gh, Vulkan, Filee pandoc, WSL idle task, no Store ==="
V43=$(qgaps '$pf="C:\Program Files"; $c="$env:TEMP\cc"; New-Item -ItemType Directory -Force $c | Out-Null; $env:CLAUDE_CONFIG_DIR=$c; $env:RTK_TELEMETRY_DISABLED="1"; $cv="$(& "$pf\ClaudeCode\claude.exe" --version)" -replace " .*",""; $h="{`"hook_event_name`":`"PreToolUse`",`"tool_name`":`"Bash`",`"tool_input`":{`"command`":`"git status`"}}" | & "$pf\RTK\rtk.exe" hook claude; $rk=[bool]("$h" -match "rtk git status"); $gh=[bool]("$(& "$pf\GitHub CLI\gh.exe" --version)" -match "gh version"); $g=Get-Content C:\ProgramData\CachyWin\gpu-last.json -Raw -EA 0 | ConvertFrom-Json; $t=[bool](Get-ScheduledTask CachyWin-WslIdle -EA 0); $s=@(Get-AppxPackage -AllUsers Microsoft.WindowsStore -EA 0).Count; $x="$env:TEMP\p.md"; Set-Content $x "# Prova"; $p=(Get-ChildItem "$pf\Filee\engines\pandoc" -Recurse -Filter pandoc.exe -EA 0 | Select-Object -First 1).FullName; if ($p) { & $p $x -o "$env:TEMP\p.docx" }; "CLAUDE=$cv RTK=$rk GH=$gh VULKAN=$(@($g.vulkan).Count) PANDOC=$(Test-Path "$env:TEMP\p.docx") WSLIDLE=$t STORE=$s"')
echo "  v43: $V43"
if echo "$V43" | grep -qE 'CLAUDE=[0-9.]+ RTK=True GH=True VULKAN=[1-9] PANDOC=True WSLIDLE=True STORE=0'; then record "v43 dev tools" PASS "$V43"; else record "v43 dev tools" FAIL "$V43"; fi
UPS=$(qgaps '& powershell.exe -NoProfile -ExecutionPolicy Bypass -File "C:\Program Files\CachyWin\CachyWin-GpuVulkan.ps1" -TestUpscale | Select-Object -Last 1')
if echo "$UPS" | grep -q 'Upscayl funziona'; then record "upscayl vulkan" PASS "$UPS"; else record "upscayl vulkan" FAIL "$UPS"; fi

echo "=== v47 driver: criteri di Windows Update, rapporto, pacchetti ==="
DRV=$(qgaps '$w="HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate"; $j=Get-Content C:\ProgramData\CachyWin\drivers-last.json -Raw -EA 0 | ConvertFrom-Json; $l="C:\Windows\Setup\Scripts\DriversExtra.log"; $inf=@(Get-WindowsDriver -Online | % { Split-Path -Leaf $_.OriginalFileName }); $need="e2fn.inf","mtkwl6ex.inf","netrtwlane601.inf","netrtwlane613.inf","iaStorVD.inf"; "EXCLUDE=$([int](Get-ItemProperty $w -EA 0).ExcludeWUDriversInQualityUpdates) SEARCH=$((Get-ItemProperty HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DriverSearching).SearchOrderConfig) REPORT=$([bool]$j.at) FAILED=$([int]$j.failed) NETMISSING=$(@($j.networkMissing | ? { $_ }).Count) LOG=$(Test-Path $l) MISSING=[$(($need | ? { $_ -notin $inf }) -join ",")]"')
echo "  driver: $DRV"
if echo "$DRV" | grep -q 'EXCLUDE=0 SEARCH=1 REPORT=True FAILED=0 NETMISSING=0 LOG=True MISSING=\[\]'; then record "driver pack" PASS "$DRV"; else record "driver pack" FAIL "$DRV"; fi

echo "=== v41 updater (offline check, dry-run, apply + rollback from a signed test folder are in docs/UPDATES.md) ==="
UPD=$(qgaps '$o="$env:TEMP\cwupd.txt"; $t=[bool](Get-ScheduledTask -TaskName "CachyWin-UpdateCheck" -EA 0); $p=Start-Process "C:\Program Files\CachyWin\orbit.exe" -ArgumentList "--check-updates","--scheduled","--json","--out",$o -PassThru; $null=$p.Handle; $x=$p.WaitForExit(180000); $j=Get-Content $o -Raw -EA 0 | ConvertFrom-Json; $n=@((Get-Content "C:\Program Files\CachyWin\components.json" -Raw -EA 0 | ConvertFrom-Json).components).Count; "TASK=$t RC=$($p.ExitCode) INDEX=$n CHECKOK=$($j.ok) STATE=$(Test-Path C:\ProgramData\CachyWin\updates\updates-last.json) ERR=$($j.error)"')
echo "  updater: $UPD"
if echo "$UPD" | grep -qE 'TASK=True RC=0 INDEX=[1-9][0-9]* .*STATE=True'; then record "updater" PASS "$UPD"; else record "updater" FAIL "$UPD"; fi
qgaps '& powershell.exe -NoProfile -ExecutionPolicy Bypass -File "C:\Program Files\CachyWin\CachyWin-Backup.ps1" -Status | Out-Null; "backup-last=" + (Test-Path C:\ProgramData\CachyWin\backup-last.json); & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "C:\Program Files\CachyWin\CachyWin-AppStore.ps1" -List | Out-String'

echo "=== v46 scrivania pulita (solo Dev e Backup) + Backrest off at rest ==="
DESK=$(qgaps '$d=@(Get-ChildItem C:\Users\*\Desktop\*.lnk -EA 0 | ForEach-Object BaseName | Select-Object -Unique); $need="Dev","Backup"; $forbidden="Helium","RustyFiles","WezTerm","Zed","Argus Task Manager","Orbit","DigUp Search"; "MISSING=[" + (($need | Where-Object { $_ -notin $d }) -join ",") + "] EXTRA=[" + (($forbidden | Where-Object { $_ -in $d }) -join ",") + "] BACKREST=" + @(Get-Process backrest -EA 0).Count')
echo "  desktop: $DESK"
if echo "$DESK" | grep -q 'MISSING=\[\] EXTRA=\[\] BACKREST=0'; then record "scrivania pulita" PASS "$DESK"; else record "scrivania pulita" FAIL "$DESK"; fi

echo "=== v46 Heronite + pin barra Smooth + SystemSlim ==="
V46=$(qgaps '$her=Test-Path "C:\Users\*\AppData\Local\Programs\Heronite\heronite-rs.exe"; $cfg=@(Get-ChildItem C:\Users\*\AppData\Local\Smooth\config.toml -EA 0 | Select-Object -First 1); $pins=if ($cfg) { [bool]((Get-Content $cfg[0].FullName -Raw) -match "(?m)^\s*pins\s*=\s*\[[^\]]") } else { $false }; $s=Get-Content C:\ProgramData\CachyWin\system-slim-last.json -Raw -EA 0 | ConvertFrom-Json; $ui=@("resmon.exe","perfmon.exe","taskschd.msc","wf.msc","firewall.cpl","cleanmgr.exe"); $uiOrig=@($ui | ? { Test-Path "$env:WINDIR\System32\$_" }).Count; $uiDis=@($ui | ? { Test-Path "$env:WINDIR\System32\$_.disabled" }).Count; "HERONITE=$([int][bool]$her) PINS=$([int]$pins) SLIM_RESERVED=$($s.reservedStorage) UI_ORIG=$uiOrig UI_DISABLED=$uiDis"')
echo "  v46: $V46"
# Reserved Storage puo' essere riprovato in manutenzione se il servicing e' in sospeso: non blocca l'E2E (resta informativo).
if echo "$V46" | grep -qE 'HERONITE=1 PINS=1 .*UI_ORIG=0 UI_DISABLED=[1-9]'; then record "v46 heronite/pins/slim" PASS "$V46"; else record "v46 heronite/pins/slim" FAIL "$V46"; fi

echo "=== v48 traccia di avvio Intel RST spenta (10 MB di pool non paginato) ==="
RST=$(qgaps '$k="HKLM:\SYSTEM\CurrentControlSet\Control\WMI\Autologger\IntelRST"; $st=if (Test-Path $k) { (Get-ItemProperty $k).Start } else { "absent" }; & logman.exe query IntelRST -ets 2>&1 | Out-Null; "START=$st RUNNING=$([int]($LASTEXITCODE -eq 0))"')
echo "  IntelRST: $RST"
if echo "$RST" | grep -qE 'START=(0|absent) RUNNING=0'; then record "intel rst trace" PASS "$RST"; else record "intel rst trace" FAIL "$RST"; fi

echo "=== v48 Helium con i flag per la memoria ==="
# Configurazione, letta come SYSTEM: ProgID, scelta dell'utente per https, collegamento Start, estensione, invito a diventare predefinito.
HEL=$(qgaps '$l="C:\Program Files\CachyWin\cachywin-helium.exe"; $cmd=(Get-Item "Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Classes\CachyWin.Helium\shell\open\command" -EA 0); $prog=[bool]($cmd -and $cmd.GetValue("") -like "*cachywin-helium.exe*--single-argument %1"); $uc=@(Get-ChildItem Registry::HKEY_USERS -EA 0 | ForEach-Object { (Get-ItemProperty ("Registry::" + $_.Name + "\SOFTWARE\Microsoft\Windows\Shell\Associations\UrlAssociations\https\UserChoice") -EA 0).ProgId } | Where-Object { $_ }); $sh=New-Object -ComObject WScript.Shell; $lnk=@(Get-ChildItem "C:\Users\*\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Helium.lnk" -EA 0 | ForEach-Object { $sh.CreateShortcut($_.FullName).TargetPath }); $bad=@($lnk | Where-Object { $_ -ne $l }).Count; "LAUNCHER=$([int](Test-Path $l)) PROGID=$([int]$prog) HTTPS=$($uc -join ",") START=$($lnk.Count)/$bad EXT=$([int](Test-Path "C:\Program Files\CachyWin\appconfig\helium-tab-sleeper\manifest.json")) PROMPT=$((Get-ItemProperty HKLM:\SOFTWARE\Policies\Helium -EA 0).DefaultBrowserSettingEnabled) REPAIR=$([int]("$((Get-ItemProperty HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run -EA 0).CachyWinHelium)" -like "*cachywin-helium.exe*--cachywin-repair"))"')
echo "  helium: $HEL"
if echo "$HEL" | grep -qE 'LAUNCHER=1 PROGID=1 HTTPS=CachyWin\.Helium START=[1-9][0-9]*/0 EXT=1 PROMPT=0 REPAIR=1'; then record "v48 helium" PASS "$HEL"; else record "v48 helium" FAIL "$HEL"; fi

echo "=== v49 Microsoft Print to PDF (evento 359, errore 587) ==="
# Stampa vera su file, poi riavvio dello spooler: l'evento 359 non deve tornare. Dopo il reboot dell'E2E conta anche l'ultimo avvio.
PDF=$(qgaps '$n="Microsoft Print to PDF"; $p=Get-Printer -Name $n -EA 0; $d=Get-PrinterDriver -Name $n -EA 0; $f="C:\Windows\Temp\cachywin-e2e.pdf"; Remove-Item $f -EA 0; $len=0; $head=""; if ($p) { Add-Type -AssemblyName System.Drawing; $doc=New-Object Drawing.Printing.PrintDocument; $doc.PrinterSettings.PrinterName=$n; $doc.PrinterSettings.PrintToFile=$true; $doc.PrinterSettings.PrintFileName=$f; $doc.PrintController=New-Object Drawing.Printing.StandardPrintController; $doc.add_PrintPage({ param($s,$e) $e.Graphics.DrawString("CachyWin E2E",(New-Object Drawing.Font "Arial",24),[Drawing.Brushes]::Black,100,100) }); $doc.Print(); for ($i=0; $i -lt 15 -and $len -eq 0; $i++) { Start-Sleep 1; $len=[int](Get-Item $f -EA 0).Length }; Start-Sleep 1; $b=[IO.File]::ReadAllBytes($f); $len=$b.Length; $head=[Text.Encoding]::ASCII.GetString($b,0,5); Remove-Item $f -EA 0 }; Restart-Service Spooler -Force; Start-Sleep 6; $boot=(Get-CimInstance Win32_OperatingSystem).LastBootUpTime; $ev=@(Get-WinEvent -FilterHashtable @{LogName="Microsoft-Windows-PrintService/Admin";Id=359;StartTime=$boot} -EA 0).Count; "PRINTER=$([int][bool]$p) DRIVER=$([int][bool]$d) PORT=$($p.PortName) PDF=$head BYTES=$len EV359=$ev"')
echo "  pdf: $PDF"
if echo "$PDF" | grep -qE 'PRINTER=1 DRIVER=1 PORT=PORTPROMPT: PDF=%PDF- BYTES=[1-9][0-9]{2,} EV359=0'; then record "v49 print to pdf" PASS "$PDF"; else record "v49 print to pdf" FAIL "$PDF"; fi

echo "=== v49 buffer di ricezione VirtIO (HalD) ==="
VRX=$(qgaps '$a=@(Get-NetAdapter -EA 0 | Where-Object InterfaceDescription -like "*VirtIO*"); $v=@($a | ForEach-Object { (Get-NetAdapterAdvancedProperty -Name $_.Name -RegistryKeyword MergeableBuffers -EA 0).RegistryValue }); "CARDS=$($a.Count) MERGEABLE=$($v -join ",") NONPAGED_MB=$([int]((Get-Counter "\Memory\Pool Nonpaged Bytes").CounterSamples[0].CookedValue/1MB))"')
echo "  virtio: $VRX"
if echo "$VRX" | grep -qE 'CARDS=0 |MERGEABLE=1( |$)'; then record "v49 virtio rx" PASS "$VRX"; else record "v49 virtio rx" FAIL "$VRX"; fi

echo "=== Screendump ==="
qm sendkey 9002 shift >/dev/null 2>&1 || true
sleep 3
echo "screendump /tmp/v36_e2e_desktop.ppm" | qm monitor 9002 >/dev/null 2>&1 || true
ls -l /tmp/v36_e2e_desktop.ppm 2>/dev/null || true

finish
