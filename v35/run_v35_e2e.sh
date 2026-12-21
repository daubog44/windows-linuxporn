#!/bin/bash
# Clean 100% offline install of _v35.iso on VM 9002, wait for convergence,
# reboot once (persistence check), then collect logs via QGA (SYSTEM).
set -u
ISO=/var/lib/vz/template/iso/_v35.iso
test -f "$ISO" || { echo "NO ISO"; exit 1; }

qgaps() {  # run a PowerShell snippet via QGA and print its stdout
  qm guest exec 9002 --timeout 0 -- powershell -NoProfile -ExecutionPolicy Bypass -Command "$1" 2>/dev/null |
    python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('out-data','').strip()); e=d.get('err-data',''); print('ERR:'+e.strip()) if e.strip() else None" 2>/dev/null
}

echo "=== Recreate VM 9002 offline with _v35.iso at $(date) ==="
qm stop 9002 --skiplock 1 2>/dev/null || true
sleep 2
qm destroy 9002 --purge 1 2>/dev/null || true
qm create 9002 --name v35-test --memory 4096 --cores 4 --ostype win11 --machine q35 --bios ovmf \
  --scsihw virtio-scsi-pci --agent enabled=1 --serial0 socket --vga std --cpu host \
  --efidisk0 local-zfs:1,efitype=4m,pre-enrolled-keys=1 \
  --tpmstate0 local-zfs:4,version=v2.0 \
  --sata0 local-zfs:40 --sata1 local-zfs:10 \
  --net0 virtio=BC:24:11:F3:17:A9,bridge=vmbr0,link_down=1 \
  --boot order=sata0 \
  --args "-drive file=$ISO,if=none,id=us,format=raw,readonly=on -device usb-storage,drive=us,bootindex=0"
qm start 9002

STATUS_PS='$lic=(Get-CimInstance SoftwareLicensingProduct -Filter "PartialProductKey IS NOT NULL"|Select -First 1).LicenseStatus; $t1=[bool](Get-ScheduledTask -TaskName "*PostBootFinalize*" -EA 0); $t2=[bool](Get-ScheduledTask -TaskName "*Oem*" -EA 0); $pkg=(Test-Path "C:\Windows\Temp\pkg"); "LIC=$lic FIN=$t1 OEMT=$t2 PKG=$pkg"'

START_TS=$(date +%s); STREAK=0; OK=0
for i in $(seq 1 100); do
  sleep 30
  EL=$(( $(date +%s) - START_TS ))
  if qm guest cmd 9002 ping >/dev/null 2>&1; then
    RES=$(qgaps "$STATUS_PS")
    echo "[$i | ${EL}s] QGA=yes | $RES"
    if echo "$RES" | grep -q 'LIC=1 FIN=False OEMT=False PKG=False'; then
      STREAK=$((STREAK + 1)); [ $STREAK -ge 2 ] && { OK=1; echo "=== CONVERGED at ${EL}s ==="; break; }
    else STREAK=0; fi
  else
    echo "[$i | ${EL}s] QGA=no"; STREAK=0
  fi
done
[ $OK -eq 1 ] || { echo "=== NOT CONVERGED ==="; exit 2; }

echo "=== Reboot to check persistence ==="
qgaps 'shutdown.exe /r /t 5 /f' >/dev/null
sleep 60
for i in $(seq 1 30); do
  qm guest cmd 9002 ping >/dev/null 2>&1 && break
  sleep 10
done
sleep 90
echo "QGA after reboot: $(qm guest cmd 9002 ping >/dev/null 2>&1 && echo yes || echo no)"

echo "=== Collect (SYSTEM via QGA) ==="
qgaps '
"=== POSTBOOT_LOG"; Get-Content C:\Windows\Logs\V35-PostBootFinalize.log -EA 0 | Select-String "\[\d+/10\]|AUTOLOGGER|ngen|LGPO|DISM|COMPLETE|ERR" | % Line
"=== NET_LOG"; Get-Content C:\Windows\Logs\V35-NetHardware.log -EA 0 | Select-String "netsh" | % Line
"=== NETSH"; netsh int tcp show global | Select-String "Scaling|Coalescing|Timestamps|Initial RTO|ECN"
netsh int tcp show supplemental template=internet | Select-String "Congestion"
"=== AUTOLOGGERS Start=1"; (Get-ChildItem HKLM:\SYSTEM\CurrentControlSet\Control\WMI\Autologger | ? { (Get-ItemProperty $_.PSPath -EA 0).Start -eq 1 } | % PSChildName) -join ","
foreach ($n in "NetCore","ReadyBoot","SpoolerLogger") { "$n Start=$((Get-ItemProperty HKLM:\SYSTEM\CurrentControlSet\Control\WMI\Autologger\$n -EA 0).Start) Owner=$((Get-Acl HKLM:\SYSTEM\CurrentControlSet\Control\WMI\Autologger\$n).Owner)" }
"ETW running: " + ((logman query -ets | Select-String "Running" | % { ($_ -split "\s{2,}")[0] }) -join ",")
"=== DESKTOP"; "Public=" + ((Get-ChildItem C:\Users\Public\Desktop -EA 0 | ? Name -ne "desktop.ini" | % Name) -join ","); "DevUser=" + ((Get-ChildItem C:\Users\DevUser\Desktop -EA 0 | ? Name -ne "desktop.ini" | % Name) -join ",")
"RevisionStartMenu=" + (Test-Path "C:\ProgramData\Microsoft\Windows\Start Menu\Programs\Revision Tool.lnk")
"Scripts=" + ((Get-ChildItem C:\Windows\Setup\Scripts -EA 0 | % Name) -join ",")
"CachyWinDir=" + ((Get-ChildItem "C:\Program Files\CachyWin" -File -EA 0 | % Name) -join ",")
"=== NGEN"; (& C:\Windows\Microsoft.NET\Framework64\v4.0.30319\ngen.exe executequeueditems /nologo 2>&1 | Select-Object -Last 1); "rc=$LASTEXITCODE"
'

echo "=== Screendump ==="
qm sendkey 9002 shift >/dev/null 2>&1 || true
sleep 3
echo "screendump /tmp/v35_e2e_desktop.ppm" | qm monitor 9002 >/dev/null 2>&1 || true
ls -l /tmp/v35_e2e_desktop.ppm
echo "=== E2E_DONE ==="
