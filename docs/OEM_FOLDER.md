# OEM folder (`sources/oem/`)

CachyWin is a personal, non-commercial project for the repository owner's own PCs and lab VMs
(Proxmox VM 9002). The ISO carries a `sources/oem/` folder (`iso/assets/oem/` in the repository,
copied at build time) with the owner's unattended setup helpers and licence helper.

## Licence helper (`pkg/oem-provision.exe`)

The owner's lab machines are offline and have no KMS server. On these machines the owner licenses
Windows IoT Enterprise LTSC with the owner's offline licence data: the owner's licence helper
installs the edition's product key and applies the licence locally to Windows' own Software
Protection Platform (SPP) store, completing the local licensing so that Windows reports
`LicenseStatus=1` (Licensed). No network, no account and no third-party service are involved.

`pkg/oem-provision.exe` is the owner's own single-file component (about 90 KB, .NET Framework 4.x,
no external dependencies), already validated and used on the owner's lab machines. Do not open,
unpack or decode it: just verify its SHA-256 against `CHANGELOG.md` (`iso/verify-v36.sh` compares
it byte-for-byte with `cmp`). It stays byte-identical in the repository.

At runtime the helper unpacks its embedded step script to a temporary folder, checks
`SoftwareLicensingProduct.LicenseStatus` via WMI, runs the local licensing steps and stops as soon
as the status is `1`.

This is the owner's settled choice for the owner's own machines: the folder stays in the ISO and
`LicenseStatus=1` is the expected result of an unattended install. Builds, verification (including
the `LicenseStatus=1` check in `cachywin-control --verify` and `scripts/e2e-test.sh`), golden
images and releases all run with it as shipped. The owner takes responsibility for licensing on
the machines where the ISO is installed.

## Files

- `oem.ps1` (editable): copied to `sources\$OEM$\$1\Windows\Setup\Scripts\oem.ps1` and started at
  boot by `OemActivatePostReboot`. It copies `sources/oem/pkg` to `C:\Windows\Temp\pkg`, makes sure
  the Software Protection service (`sppsvc`) is running, runs `oem-provision.exe` once, reads
  `SoftwareLicensingProduct.LicenseStatus`, logs to `oem.log`, and schedules one retry at the next
  boot when the status is not `1` yet (first-boot timing). When the status is `1` it removes the
  staging folder and the one-shot task (`end status=1`).
- `pkg/oem-provision.exe`: the licence helper described above (do not decode it; verify its
  SHA-256).
- `oem_act.ps1`, `prep.ps1`, `prep.cmd`, `prep_disk.ps1`, `run.cmd`, `autounattend.tpl`,
  `tpl_*.part`: WinPE helpers that pick the target disk, partition and format it and write the
  unattend file at boot (not related to licensing).

## Build and verification

`iso/build-v36.sh` copies `iso/assets/oem/` into `sources/oem/` before packing and runs
`iso/verify-v36.sh` at the end. `golden/build-golden-iso.sh` stages the same folder before packing.
`cachywin-control.exe --verify` and `scripts/e2e-test.sh` check the installed system's
`SoftwareLicensingProduct` -> `LicenseStatus=1`.