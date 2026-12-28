#!/usr/bin/env python3
"""CI check for releases/manifest.json.

Validates structure and that every release entry for the 'latest' version has
well-formed iso/usbImg blocks (64-hex sha256, positive integer size). Fails the
build on any problem. No network, no secrets.
"""
import json
import re
import sys

HEX64 = re.compile(r"^[0-9a-f]{64}$")


def check_blob(where, blob, errors):
    if not isinstance(blob, dict):
        errors.append(f"{where}: not an object")
        return
    sha = blob.get("sha256", "")
    size = blob.get("size")
    if not (isinstance(sha, str) and HEX64.match(sha)):
        errors.append(f"{where}.sha256: not a 64-char lowercase hex string ({sha!r})")
    if not (isinstance(size, int) and size > 0):
        errors.append(f"{where}.size: not a positive integer ({size!r})")


def main():
    path = "releases/manifest.json"
    with open(path, encoding="utf-8-sig") as f:
        m = json.load(f)

    errors = []
    latest = m.get("latest")
    if not latest:
        errors.append("top-level 'latest' missing")
    releases = m.get("releases")
    if not isinstance(releases, list) or not releases:
        print("ERROR: 'releases' missing or empty", file=sys.stderr)
        sys.exit(1)

    latest_entries = [r for r in releases if r.get("version") == latest]
    if not latest_entries:
        errors.append(f"no release entry matches latest={latest!r}")

    for r in latest_entries:
        tag = f"{r.get('version')}/{r.get('variant', 'normal')}"
        for key in ("iso", "usbImg", "raw"):
            if key in r:
                check_blob(f"{tag}.{key}", r[key], errors)
        # at least one media blob expected (v45: raw .img is a first-class media blob)
        if "iso" not in r and "usbImg" not in r and "raw" not in r:
            errors.append(f"{tag}: neither iso nor usbImg nor raw present")

    if errors:
        print(f"manifest check FAILED for latest={latest}:", file=sys.stderr)
        for e in errors:
            print(f"  - {e}", file=sys.stderr)
        sys.exit(1)

    print(f"manifest OK: latest={latest}, {len(latest_entries)} entr{'y' if len(latest_entries)==1 else 'ies'} validated")


if __name__ == "__main__":
    main()
