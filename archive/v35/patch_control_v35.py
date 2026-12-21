#!/usr/bin/env python3
"""Same-length string patch of cachywin-control.exe (v34 -> v35).

The GPUI build toolchain lived on the old VM 9002 and is gone, so the
audit fix is applied as an in-place literal patch. Every replacement has
the same byte length and must match exactly once; otherwise nothing is written.
The source tree (audit.rs / main.rs) is updated to the same text.
"""
import sys, hashlib

src, dst = sys.argv[1], sys.argv[2]
data = bytearray(open(src, "rb").read())

old_lb = b"($glog -match 'Loopback.*enabled')"
# "Receive Segment Coalescing State : disabled" ("Scaling State" ends in "ling", so no false match)
new_lb = b"($glog -match 'cing State +: d')"

patches = [
    # Loopback Fast-Path no longer exists on Win11 24H2/LTSC 2024 netsh -> check RSC=disabled instead
    (old_lb, new_lb),
    (b"TCP BBR2 & Loopback Fast-Path", b"TCP BBR2 & Segment Coalescing"),
    (b"bbr2=True, loopback=True", b"bbr2=True, RSC=disabled "),
    (b" Loopback=", b" RSC-off= "),
    (b"CachyWin Control Center v34", b"CachyWin Control Center v35"),
    (b"CachyWin v34 Audit:", b"CachyWin v35 Audit:"),
]

for old, new in patches:
    if len(new) < len(old):
        new = new + b" " * (len(old) - len(new))
    if len(new) != len(old):
        sys.exit(f"LENGTH MISMATCH {old!r} {len(old)} vs {new!r} {len(new)}")
    n = data.count(old)
    if n != 1:
        sys.exit(f"EXPECTED 1 MATCH, GOT {n}: {old!r}")
    i = data.find(old)
    data[i:i + len(old)] = new
    print(f"PATCHED @0x{i:x}: {old.decode()} -> {new.decode()}")

open(dst, "wb").write(data)
print("SHA256", hashlib.sha256(data).hexdigest())
