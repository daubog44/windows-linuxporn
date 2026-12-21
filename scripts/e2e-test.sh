#!/bin/bash
# CachyWin v36 - Clean 100% offline install of _v36.iso on VM 9002, wait for convergence,
# run --verify, run CachyWin-Maintenance + CachyWin-SelfHeal-WU, reboot persistence check, collect results.
set -u
ISO=/var/lib/vz/template/iso/_v36.iso
test -f "$ISO" || { echo "NO ISO"; exit 1; }
LOG=/root/e2e_v36.log
: > "$LOG"
exec > >(tee -a "$LOG") 2>&1

qgaps() {  # run a PowerShell snippet via QGA and print its stdout
  qm guest exec 9002 --timeout 0 -- powershell -NoProfile -ExecutionPolicy Bypass -Command "$1" 2>/dev/null |
    python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('out-data','').strip()); e=d.get('err-data',''); print('ERR:'+e.strip()) if e.strip() else None" 2>/dev/null
}

echo "=== [$(date)] Recreate VM 9002 offline with _v36.iso ==="
qm stop 9002 --skiplock 1 2>/dev/null || true
sleep 2
qm destroy 9002 --purge 1 2>/dev/null || true
qm create 9002 --name v36-test --memory 4096 --cores 4 --ostype win11 --machine q35 --bios ovmf \
  --scsihw virtio-scsi-pci --agent enabled=1 --serial0 socket --vga std --cpu host \
  --efidisk0 local-zfs:1,efitype=4m,pre-enrolled-keys=1 \
  --tpmstate0 local-zfs:4,version=v2.0 \
  --sata0 local-zfs:40 --sata1 local-zfs:10 \
  --net0 virtio=BC:24:11:F3:17:A9,bridge=vmbr0,link_down=1 \
  --boot order=sata0 \
  --args "-drive file=$ISO,if=none,id=us,format=raw,readonly=on -device usb-storage,drive=us,bootindex=0"
qm start 9002

STATUS_PS='$lic=(Get-CimInstance SoftwareLicensingProduct -Filter "PartialProductKey IS NOT NULL"|Select -First 1).LicenseStatus; $t1=[bool](Get-ScheduledTask -TaskName "*PostBootFinalize*" -EA 0); $t2=[bool](Get-ScheduledTask -TaskName "*Oem*" -EA 0); $pkg=(Test-Path "C:\Windows\Temp\pkg"); $m1=[bool](Get-ScheduledTask -TaskName "CachyWin-Maintenance" -EA 0); $m2=[bool](Get-ScheduledTask -TaskName "CachyWin-SelfHeal-WU" -EA 0); $gs=(Test-Path "C:\ProgramData\CachyWin\golden-state.json"); "LIC=$lic FIN=$t1 OEMT=$t2 PKG=$pkg MAINT=$m1 SELF=$m2 GS=$gs"'

START_TS=$(date +%s); STREAK=0; OK=0
for i in $(seq 1 120); do
  sleep 30
  EL=$(( $(date +%s) - START_TS ))
  if qm guest cmd 9002 ping >/dev/null 2>&1; then
    RES=$(qgaps "$STATUS_PS")
    echo "[$i | ${EL}s] QGA=yes | $RES"
    if echo "$RES" | grep -q 'LIC=1 FIN=False OEMT=False PKG=False MAINT=True SELF=True GS=True'; then
      STREAK=$((STREAK + 1)); [ $STREAK -ge 2 ] && { OK=1; echo "=== CONVERGED at ${EL}s ==="; break; }
    else STREAK=0; fi
  else
    echo "[$i | ${EL}s] QGA=no"; STREAK=0
  fi
done
[ $OK -eq 1 ] || { echo "=== NOT CONVERGED ==="; exit 2; }

echo "=== Enable network (link_down=0) for DevUser SSH verify; maintenance/self-heal still run as SYSTEM via QGA ==="
qm set 9002 --net0 virtio=BC:24:11:F3:17:A9,bridge=vmbr0 >/dev/null
sleep 35
ip neigh | grep -i bc:24:11:f3:17:a9 | head -2
echo "=== v36 RUN MAINTENANCE TASK (manual trigger) ==="
qgaps 'Start-ScheduledTask -TaskName "CachyWin-Maintenance"; Start-Sleep -Seconds 5; (Get-ScheduledTask -TaskName "CachyWin-Maintenance").State'
for i in $(seq 1 40); do
  sleep 10
  ST=$(qgaps '(Get-ScheduledTask -TaskName "CachyWin-Maintenance" -EA 0).State')
  echo "  maintenance state: $ST"
  [ "$ST" != "Running" ] && break
done
qgaps '"=== maintenance-last.json ==="; Get-Content "C:\ProgramData\CachyWin\maintenance-last.json" -Raw -EA 0; "=== Tasks ==="; Get-ScheduledTask | ? TaskName -like "CachyWin-*" | % { "$($_.TaskName) = $($_.State)" } | Out-String'

echo "=== v36 RUN SELF-HEAL TASK (manual trigger) ==="
qgaps 'Start-ScheduledTask -TaskName "CachyWin-SelfHeal-WU"; Start-Sleep -Seconds 8; "=== selfheal-last.json ==="; Get-Content "C:\ProgramData\CachyWin\selfheal-last.json" -Raw -EA 0'

echo "=== Reboot to check persistence ==="
qgaps 'shutdown.exe /r /t 5 /f' >/dev/null
sleep 60
for i in $(seq 1 30); do qm guest cmd 9002 ping >/dev/null 2>&1 && break; sleep 10; done
sleep 90
echo "QGA after reboot: $(qm guest cmd 9002 ping >/dev/null 2>&1 && echo yes || echo no)"
qgaps '"=== AFTER REBOOT: tasks ==="; Get-ScheduledTask | ? TaskName -like "CachyWin-*" | % { "$($_.TaskName) = $($_.State) Next=$($_.NextRunTime)" } | Out-String; "=== maintenance ==="; Get-Content "C:\ProgramData\CachyWin\maintenance-last.json" -Raw -EA 0 | ConvertFrom-Json | Select status,reclaimedMB,driftNewServices,driftNewTasks,driftNewDrivers,driftNewFilters | Out-String; "=== verify ==="; & "C:\Program Files\CachyWin\cachywin-control.exe" --verify 2>&1 | Select-Object -First 3 | Out-String -Width 300; "=== policies ==="; $w="HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate"; Get-ItemProperty $w | Select ExcludeWUDriversInQualityUpdates,TargetReleaseVersion,ProductVersion,TargetReleaseVersionInfo | Format-List | Out-String; "DisableSR=" + (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore" -EA 0).DisableSR; "NoAutoUpdate=" + (Get-ItemProperty "$w\AU" -EA 0).NoAutoUpdate; "EdgeUpdateTasks=" + ((Get-ScheduledTask -TaskName "MicrosoftEdgeUpdate*" -EA 0 | Measure-Object).Count)'

echo "=== v37 memory profile + RAM at >=10 min uptime (probe processes excluded) ==="
for i in $(seq 1 24); do
  UP=$(qgaps '[int]((Get-Date)-(Get-CimInstance Win32_OperatingSystem).LastBootUpTime).TotalMinutes' | head -1 | tr -dc '0-9')
  [[ "$UP" =~ ^[0-9]+$ ]] && [ "$UP" -ge 10 ] && break
  sleep 30
done
qgaps '$mm=Get-MMAgent; "MMAgent Comp=$($mm.MemoryCompression) Comb=$($mm.PageCombining) PreLaunch=$($mm.ApplicationPreLaunch) LaunchPF=$($mm.ApplicationLaunchPrefetching)"; "SysMain=" + ((Get-Service SysMain | % { "$($_.Status)/$($_.StartType)" })) + " Store=" + [bool](Get-Process -Name "Memory Compression" -EA 0); foreach($s in "vmms","WSLService","ssh-agent","ShellHWDetection","WlanSvc"){ $o=Get-Service $s -EA 0; "{0}={1}/{2}" -f $s,$o.Status,$o.StartType }; "memprofile notes: " + ((Get-Content C:\ProgramData\CachyWin\memprofile-last.json -Raw -EA 0 | ConvertFrom-Json).notes -join " | "); $os=Get-CimInstance Win32_OperatingSystem; $probe=(Get-Process | ? { $_.Id -eq $PID -or $_.ProcessName -in "WmiPrvSE","conhost" } | Measure WorkingSet64 -Sum).Sum; "UPTIME_MIN=" + [int]((Get-Date)-$os.LastBootUpTime).TotalMinutes + " RAM_USED_MB=" + [math]::Round(($os.TotalVisibleMemorySize-$os.FreePhysicalMemory)/1KB) + " PROBE_WS_MB=" + [math]::Round($probe/1MB) + " explorer=" + [bool](Get-Process explorer -EA 0); "PROCS=" + (Get-Process).Count + " SVCS=" + (Get-Service | ? Status -eq Running).Count'
echo "=== v38 Rust optimizer + background tasks + file associations ==="
qgaps '$p=Get-Process CachyWin-Optimizer -EA SilentlyContinue; "optimizer count=$(@($p).Count) privMB=$([math]::Round($p.PrivateMemorySize64/1MB,2)) exeKB=$([int]((Get-Item "C:\Program Files\CachyWin\CachyWin-Optimizer.exe").Length/1KB))"; $j=Get-Content C:\ProgramData\CachyWin\memprofile-last.json -Raw | ConvertFrom-Json; "tasksDisabled=$($j.tasksDisabled) orphan=$($j.tasksOrphan) enabledTotal=$($j.tasksEnabledTotal)"; $f=Get-Content C:\ProgramData\CachyWin\fileassoc-last.json -Raw -EA SilentlyContinue | ConvertFrom-Json; "fileassoc text=$($f.text) image=$($f.image) media=$($f.media) assoc=$($f.associations) notepadShim=$($f.notepadShim)"'
echo "=== v39 app configs + GlazeWM + Lite XL + WMP legacy removed ==="
qgaps '$j=Get-Content C:\ProgramData\CachyWin\appconfig-last.json -Raw | ConvertFrom-Json; "appconfig heliumPolicy=$($j.heliumPolicy) heliumPrefs=$($j.heliumPrefs) glazewm=$($j.glazewm) autostart=$($j.glazewmAutostart) written=$($j.filesWritten)"; "MediaPlayback=" + (Get-WindowsOptionalFeature -Online -FeatureName MediaPlayback).State; "notepad=" + (Test-Path C:\Windows\System32\notepad.exe) + "/" + (Test-Path C:\Windows\notepad.exe); "litexl=" + (Test-Path "C:\Program Files\LiteXL\lite-xl.exe")'
# v37: the WSL cold-start check (WSLService Manual -> `wsl -d CachyWin-Ubuntu -e docker run --rm hello-world`)
# must run as DevUser over SSH: WSL distros are per-user, so QGA (SYSTEM) cannot see CachyWin-Ubuntu.

echo "=== Screendump ==="
qm sendkey 9002 shift >/dev/null 2>&1 || true
sleep 3
echo "screendump /tmp/v36_e2e_desktop.ppm" | qm monitor 9002 >/dev/null 2>&1 || true
ls -l /tmp/v36_e2e_desktop.ppm
echo "=== E2E_DONE ==="
