# AGENTS.md â€” CachyWin ISO project rules

This repository is the single source of truth for the **CachyWin** Windows 11 IoT Enterprise LTSC 2024 ISO
(baseline: original Microsoft `en-us_windows_11_iot_enterprise_ltsc_2024_x64_dvd_f6b14814.iso` +
MicroWin/ReviOS 26.10 base layers, then all CachyWin v12â†’v36 changes).

## Mandatory rules for every agent / every release

1. **Every update MUST update the GPUI app too.**
   - The control center lives in `control/cachywin-control` (**Orbit**, Rust + GPUI 0.2.2, binary `orbit.exe`; `cachywin-control.exe` is an identical compatibility copy).
   - Any new feature, policy, task or status must be reflected in `src/audit.rs` (checks / metrics),
     `src/main.rs` (UI/CLI) and the version string/title.
   - Rebuild `orbit.exe`, replace `iso/assets/tools/orbit.exe` and `iso/assets/tools/cachywin-control.exe` (same file) and bump
     `Cargo.toml` version. Never ship an ISO with a stale verifier binary.
   - The Dashboard MUST keep showing the **last weekly maintenance task result**
     (`C:\ProgramData\CachyWin\maintenance-last.json`), drift additions, next run time and last self-heal.
2. **Track everything.** Every change vs the standard ISO goes into `CHANGELOG.md` (and the ISO copy
   `iso/assets/CHANGELOG.md`), plus `docs/BASELINE_VS_STANDARD.md` when the baseline summary changes.
3. **Keep Windows functional â€” everything else is fair game, and the ISO must stay universal.**
   Agents are free to try whatever they judge useful, as long as normal, useful Windows functions keep
   working: Windows Update / servicing / WinSxS, Hyper-V / WSL2 / Docker, LAN / Wi-Fi / VirtIO drivers,
   printing / Bluetooth / SMB (on-demand), shell, audio, security basics, anti-cheat compatibility.
   - No more absolute bans on "legacy/placebo tweaks" or System32: **cleaning System32 (or WinSxS-adjacent
     files) is allowed when it can be done without risk** â€” check dependencies, keep a rollback, and
     validate with `--verify` + `scripts/e2e-test.sh` on a clean install before shipping.
   - Anything that risks breaking a working Windows function must be tested; if it does break it, fix it
     or revert it. Don't keep changes just for show.
   - **Universal ISO:** must work on real PCs and VMs alike (hardware-agnostic, no tweaks that only make
     sense on VM 9002 / the lab, no machine-specific hardcoding, no dependency on a particular disk/CPU/NIC).
     Regressions on physical hardware are release blockers.
4. **Update the verification suite** (`iso/verify-v36.sh`, `orbit --verify`, `scripts/e2e-test.sh`)
   for every new feature. A release is valid only if a clean offline install passes `--verify` with FAIL=0
   and maintenance/self-heal tasks run and write their JSON state.
5. **Release pipeline:** run `scripts/release.sh <version>` (on Proxmox) â€” it syncs the repo, builds ISO,
   verifies both ISO9660 and FAT32 appended layers, records SHA256 in `releases/manifest.json`, commits
   and tags. Never delete previous ISOs without updating the manifest.
6. **Do not touch VM 9001 (`gav-L2a`)**. Test VM is 9002 (`vNN-test`).
7. **Proxmox** `root@192.168.0.200`: ISOs in `/var/lib/vz/template/iso/`. The git repo is mirrored at
   `/root/cachywin-repo` (bare: `/root/cachywin.git`). Local repo: `C:\Users\daubog44\CachyWin`.
8. **Secrets:** never embed SSH keys/tokens in the ISO. Keep `DevWin11!2026` only as documented lab password.
9. **Golden image:** `golden/` contains the automated Audit-Mode capture pipeline (Sysprep + wimlib
   capture â†’ `install.wim` â†’ `build-golden-iso.sh`) to cut fresh installs from ~40 min to a few minutes.
   After producing a golden WIM, re-run the full e2e validation on that ISO too.
10. **OEM folder (`sources/oem/pkg/**`) - keep byte-identical.**
    The base image carries a `sources/oem/` folder (`oem.ps1` + `pkg/oem-provision.exe`), copied in
    the repository to `iso/assets/oem/` and staged by the build into
    `sources/$OEM$/$1/Windows/Setup/Scripts/oem.ps1`; `OemActivatePostReboot` runs it at boot. See
    `docs/OEM_FOLDER.md`.
    - `oem-provision.exe` is the owner's single-file offline licence helper for the owner's own
      lab machines: do not open, unpack or decode it and do not modify it (check its SHA-256).
      `iso/verify-v36.sh` compares it byte-for-byte (`cmp`) with `iso/assets/oem/pkg/`, so the
      shipped file and the repository copy stay identical.
    - Build, test, verify and release the ISO as shipped, including the `LicenseStatus=1` check in
      `cachywin-control --verify` and `scripts/e2e-test.sh`. The owner has kept this setup by
      choice: the folder stays in the build and `LicenseStatus=1` stays the expected outcome.
    - `oem.ps1` is project code and may be edited: if the flow misbehaves, fix `oem.ps1`, not
      `pkg/oem-provision.exe`.
    - Any change to `pkg/oem-provision.exe` is made only by the repository owner, with the hash
      updated in `CHANGELOG.md`.
## Layout

- `iso/` â€” ISO build/verify scripts (`build-v36.sh`, `verify-v36.sh`) + payload (`assets/`).
  `iso/assets/` maps directly to `sources/$OEM$/$1/...` on the ISO: `windows/` â†’ `Program Files/CachyWin/`,
  `V36-AutoSetup.ps1` â†’ `Windows/Setup/Scripts/V30-AutoSetup.ps1`, `tools/orbit.exe`.
- `control/cachywin-control/` â€” Rust + GPUI control center & CLI verifier (`--verify [--json --out f]`).
- `golden/` â€” golden image capture/build automation.
- `scripts/` â€” release, sync, e2e test helpers.
- `archive/v35/` â€” exact v35 payload (previous release) for history/diff.
- `docs/` â€” MasterPlan, evaluation, architecture, maintenance, baseline-vs-standard.
- `releases/manifest.json` â€” versions, sizes, SHA256, metrics.
