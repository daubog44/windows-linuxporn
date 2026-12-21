#!/bin/bash
ISO=/var/lib/vz/template/iso/_v34.iso
mkdir -p /mnt/v35_src /mnt/v35_p2
mount -o ro,loop "$ISO" /mnt/v35_src
echo "--- ISO9660 OEM"
ls -la "/mnt/v35_src/sources/\$OEM\$/\$1/Windows/Setup/Scripts/" "/mnt/v35_src/sources/\$OEM\$/\$1/Program Files/CachyWin/" 2>&1 | head -40
ls -la /mnt/v35_src/sources/oem/
umount /mnt/v35_src
P2=$(sgdisk -p "$ISO" | awk '$1=="2"{print $2}')
mount -o ro,loop,offset=$((P2*512)) "$ISO" /mnt/v35_p2
echo "--- PART2"
ls -la /mnt/v35_p2/sources/install* /mnt/v35_p2/sources/oem/
ls -la "/mnt/v35_p2/sources/\$OEM\$/\$1/Windows/Setup/Scripts/" "/mnt/v35_p2/sources/\$OEM\$/\$1/Program Files/CachyWin/"
df -h /mnt/v35_p2
umount /mnt/v35_p2
