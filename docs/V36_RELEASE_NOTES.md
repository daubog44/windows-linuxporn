# CachyWin v36 — Release Notes

Data: 2026-12-18/19 · Base: `_v35.iso` (stesso `install.swm` v34/v35, `sources/install.swm` 3767 MiB intatto)

## Cosa aggiunge v36

1. **Manutenzione zero-touch nel tempo**
   - `CachyWin-Maintenance.ps1` + task settimanale `CachyWin-Maintenance` (domenica 03:30, SYSTEM, idle,
     StartWhenAvailable): `dism /Online /Cleanup-Image /StartComponentCleanup`, pulizia
     `SoftwareDistribution\Download`, Temp, archivi CBS >14 gg, TRIM `C:`, cap log System/Application 8 MB,
     riapplica LGPO, **drift audit** contro `golden-state.json` (servizi running, task non-Microsoft,
     driver kernel, minifilter). Esito in `C:\ProgramData\CachyWin\maintenance-last.json`.
   - `CachyWin-SelfHeal.ps1` + task event-driven `CachyWin-SelfHeal-WU` (System log,
     `Microsoft-Windows-WindowsUpdateClient`, Event ID **19** e **43**): riapplica policy WU/EdgeUpdate/
     SystemRestore/WPBT/metadata, LGPO, profilo `Start` servizi e lock AutoLogger.
2. **Hardening anti-drift**
   - `ExcludeWUDriversInQualityUpdates=1`, `TargetReleaseVersion=1` + `ProductVersion=Windows 11` +
     `TargetReleaseVersionInfo=24H2`, `NoAutoUpdate=0` (Windows Update riattivato per le patch mensili,
     prima `NoAutoUpdate=1`), `UpdateNotificationLevel=2`.
   - `EdgeUpdate`: `DoNotUpdateToEdgeWithChromium=1`, `InstallDefault=0`, `UpdateDefault=0`; rimossi
     `MicrosoftEdgeUpdateTaskMachineCore/UA`.
   - System Restore off (`DisableSR=1` + `vssadmin delete shadows`), WPBT block
     (`DisableWpbtExecution=1`), `PreventDeviceMetadataFromNetwork=1`, `SearchOrderConfig=0`,
     `MaximumTunnelEntries=0`, `mftzone 2`, event log cap 8 MB.
3. **CachyWin Control v36 (Rust + GPUI 0.2.2, ricompilato da sorgente)**
   - Card Dashboard "Manutenzione Zero-Touch & Self-Healing (v36)": ultimo esito task settimanale
     (status, data/ora, MB recuperati, durata, drift vs golden, prossima esecuzione, ultimo self-heal WU
     con servizi ripristinati) + pulsanti **Esegui Manutenzione Ora** / **Esegui Self-Heal Ora**.
   - CLI `--verify` aggiornato a v36 con 4 nuovi check: task settimanale, task self-heal,
     ultimo audit drift vs golden, policy WU/EdgeUpdate/SystemRestore.
4. **Repository Git e pipeline di rilascio**
   - `C:\Users\daubog44\CachyWin` (mirror Proxmox `/root/cachywin-repo`, bare `/root/cachywin.git`).
   - `AGENTS.md` (regola: ogni update aggiorna anche la GPUI + verifier), `CHANGELOG.md`,
     `docs/BASELINE_VS_STANDARD.md`, `docs/EVALUATION_v35.md`, `docs/MAINTENANCE.md`,
     `releases/manifest.json`, `scripts/release.sh` (sync → build → verify → manifest SHA256 → commit/tag).
5. **Golden Image pipeline** (`golden/`): Audit Mode → `sysprep /generalize /oobe /shutdown` →
   `wimlib-imagex capture` → split `install.swm` → ISO golden; vedi `golden/README.md`.

## Artefatti v36

| File | Byte | SHA256 |
|---|---|---|
| `_v36.iso` | 12.827.711.488 | `de12d7d494e21846b4d3145f30d32dbdabdf26a8071e79bf9a3c3fb9190affb3` |
| `_v36_usb8g.img` | 6.442.450.944 | `261ea04388a110598ed6979f37c2d4b44fdddf7b0c6776f231bd53fbdec3c101` |
| `cachywin-control.exe` (v36) | 3.826.176 | `c74bebf9abdc6aec8e152b8eae691ff33ea4b0177bf2989798fe45a8637ce67a` |

## Verifica end-to-end v36 final (VM 9002, install pulita 100% offline)

- Convergenza: `2624 s (installazione 100% offline, provisioning automatico)`
- `cachywin-control.exe --verify` come DevUser: `PASS=41 WARN=0 FAIL=0 (RAM 1054/4028 MB con SSH attivo, 69 processi, 67 servizi, C: 14.85 GB)`
- Cartella OEM: `oem.ps1` in `C:\Windows\Setup\Scripts\oem.ps1` + `sources/oem/pkg/oem-provision.exe` (unico file, autocontenuto); esito `LicenseStatus=1`, dopo l'esito `C:\Windows\Temp\pkg` e task `OemActivatePostReboot` rimossi
- Servizi: `Spooler`/`vmms`/`WSLService` = `Automatic (Delayed Start)` `Running`; `cbdhsvc_*` intatto (`Running/Automatic`)
- RustyFiles v1.2.2: file manager predefinito per l'utente (`Folder\shell\open|explore`, `Directory\shell\open`, CLSID Win+E/This PC/Recycle Bin) + profilo Default; `explorer.exe` resta shell, `rustyfiles` non in esecuzione a riposo
- Disco: `EdgeCore` e `System32\Microsoft-Edge-WebView` assenti; runtime WebView2 in `EdgeWebView` presente
- Task `CachyWin-Maintenance`: `status=ok (14.2 s), reclaimed=-3.4 MB`, `dism=rc=0`, `trim=ok`, `lgpo=rc=0`, drift `+0 svc / +0 task / +0 drv / +0 flt`
- Task `CachyWin-SelfHeal-WU`: `status=ok`, `15/15 policy riapplicate`, `lgpoRc=0`, `restored=0`, AutoLogger ri-bloccati
- Dopo reboot: task e JSON persistono, `EdgeUpdateTasks=0`, `edgeupdate/edgeupdatem=Stopped/Disabled`, cartella `Microsoft\EdgeUpdate` rimossa
- `UsoSvc=Manual (DEMAND_START)`, `Spooler=Auto (Delayed) Running`, `PrintScreenKeyForSnippingEnabled=1`, `DoHPolicy=1`, `~/.cargo/config.toml` con sccache, profilo Default ereditato
- WSL2/Docker 100% offline: distro `CachyWin-Ubuntu` presente, `wsl -d CachyWin-Ubuntu -e docker run --rm hello-world` -> `Hello from Docker!`
- Nota: `--verify` via QGA (sessione SYSTEM) mostra 4 FAIL su check HKCU (Transparency, PrintScreen, Zed path, mouse) — fisiologico; come DevUser e' PASS=41.

## Modifiche rispetto alla ISO standard Windows 11 IoT Enterprise LTSC 2024

Riepilogo completo in `docs/BASELINE_VS_STANDARD.md`; lista completa voce per voce in
`docs/CHANGES_VS_BASE_ISO.md`.

## Chiusura audit v36 (v36 final)

Implementati gli 11 punti "da fare in v36" di `audit/requirements-audit.md`: GUID NVIDIA `11ce`,
NVIDIA Profile Inspector con import `.nip`, GPUI `set_power_mode` con GUID letto da `config.json`
e `cachywin-control.exe` ricompilato da sorgente, `UsoSvc` su Manual, Spooler Automatic (Delayed Start),
WSL2/Docker offline (wsl.msi + rootfs + Docker statico + hello-world import), profilo Default ereditato,
`PrintScreenKeyForSnippingEnabled=1`, `.cargo\config.toml` con sccache, DoH policy consentita,
changelog ISO/MasterPlan aggiornati. Verificatore: 41 check.