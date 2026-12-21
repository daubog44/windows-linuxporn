# Valutazione `_v35.iso` (recuperata da Proxmox) — 2026-12-18

## Cosa era stato fatto (Claude / Antigravity) prima di v36

- Antigravity: pipeline ISO v12→v29 (unattended, OpenSSH, attivazione automatica ibrida,
  NetKVM in `Drivers_Extra`, GRUB/UEFI chainloader, `efisys_noprompt.bin`, difese anti-degrado).
- Claude: v30→v35 (ReviOS 26.10 CLI offline, rimozione Edge/Defender/OneDrive, Helium predefinito,
  driver VirtIO/LAN/Wi-Fi, Hyper-V/WSL2 pre-abilitati, Rust/GPUI `cachywin-control.exe` con 4 tab + CLI
  `--verify`, tuning kernel/memoria/storage/rete/GPU/audio, suite Rust offline, dev pack Rust in
  `C:\Program Files\CachyWin\bin`, LGPO, WSL2 mirrored, Dev Drive ReFS, audit hardware/UEFI).
- `_v35.iso` (12.350.535.680 byte, SHA256 `7b45c754…fa8ff5`) e `_v35_usb8g.img`
  (6.442.450.944 byte, SHA256 `73396ef4…7cf286`): iniettato payload in ISO9660 + partizione FAT32
  appesa + `_usb8g.img`; `install.swm` condiviso con v34.

## Punti verificati direttamente su VM 9002 (v35 installata, online)

- `cachywin-control.exe --verify`: **PASS=32 WARN=0 FAIL=0** — RAM 1084/4028 MB, 63 processi, 62 servizi,
  C: 12.96 GB; attivazione automatica (LicenseStatus=1); VBS=0; NetKVM running; Hyper-V/WSL2 attivi;
  CompactOS ON; BBR2 attivo + RSC off; AutoLogger ETW attivi = 6; suite Rust 14/14; zero residui.
- Rete virtio: driver NetKVM in `Drivers_Extra` + `drivers/vioser`, `vioscsi`, `viostor` funzionanti.
- Sorgenti GPUI v35: presenti in `scratch-workspaces/.../v36? no, v35/cachywin-control` (audit.rs,
  main.rs, actions.rs, Cargo.toml gpui 0.2.2).

## Gap / problemi trovati in v35 (=> risolti in v36)

| # | Problema in v35 | Verifica | Fix in v36 |
|---|---|---|---|
| 1 | **Nessun repository Git**: file sparsi tra scratch Claude, scratch Antigravity, `/root/` Proxmox | `find / -name .git` vuoto; nessun `.git` in profilo | Repo `C:\Users\daubog44\CachyWin` + mirror Proxmox `/root/cachywin-repo` + bare `/root/cachywin.git`; `AGENTS.md`, `CHANGELOG.md`, manifest release |
| 2 | **Nessuna manutenzione nel tempo**: nessun task settimanale, nessun self-healing post-Windows Update, nessun drift audit | `Get-ScheduledTask` mostrava solo `CachyWin-Optimizer` | `CachyWin-Maintenance.ps1` + task domenica 03:30 SYSTEM idle; `CachyWin-SelfHeal.ps1` + task evento WU 19/43; golden snapshot in `C:\ProgramData\CachyWin\golden-state.json` |
| 3 | **GPUI non mostra esito manutenzione** | UI v35 solo KPI + 32 check statici | `cachywin-control v36` ricompilato da sorgente: card "Manutenzione Zero-Touch & Self-Healing" con ultimo esito, MB recuperati, durata, drift, prossima esecuzione, self-heal + pulsanti Esegui Ora; nuovi check di audit |
| 4 | **Policy WU/Edge/SystemRestore incomplete**: `ExcludeWUDriversInQualityUpdate` (singolare, nome errato), niente `TargetReleaseVersion`, `NoAutoUpdate=1`, task `MicrosoftEdgeUpdateTaskMachineCore/UA` ancora presenti, `DisableSR` assente, log 20 MB | lettura registro VM 9002 | `ExcludeWUDriversInQualityUpdates=1` (più alias), `TargetReleaseVersion=1`, `Windows 11`/`24H2`, `NoAutoUpdate=0`, EdgeUpdate lock completo (InstallDefault=0, UpdateDefault=0) + task rimossi, `DisableSR=1`, `DisableWpbtExecution=1`, `SearchOrderConfig=0`, `MaximumTunnelEntries=0`, log 8 MB |
| 5 | **Nessuna golden image**: install pulita offline ~40 min (ReviOS CLI + app + NGEN + DISM) | e2e v35: convergenza 2419 s | `golden/` pipeline Audit-Mode → Sysprep → wimlib capture → ISO golden; vedi `golden/README.md` |
| 6 | **Changelog nell'ISO v35 obsoleto** (frase NGEN vecchia) e mojibake in alcune sezioni storiche | confronto file | `CHANGELOG.md` rigenerato per v36 come fonte di verità, copia in ISO |
| 7 | **Verifica non copriva manutenzione/policy** | audit.rs v35 | audit v36: 32 check + 4 check "Manutenzione & Self-Healing" (36 totali), `--verify` aggiornato |
| 8 | **Nessuna pipeline di rilascio** | build manuali in `/root` | `scripts/release.sh` (sync repo → build → verify → manifest SHA256 → git commit/tag) |

## Cosa di v35 è stato mantenuto tale e quale (valutato positivo)

- `install.swm` v34/v35 (stesso WIM, 3767 MiB): nessuna modifica distruttiva a WinSxS/Update.
- Tutti gli script di tuning v35 (`Tune-NetworkHardware-v35` corretto per `netsh` per-parametro,
  `Tune-NvidiaGpu`, `Enable-IrqTuning`, `Lock-AutoLogger`, `CachyWin-Optimizer` AC/DC + SmartTrim/EcoQoS,
  `Toggle-*`, `Check-Hardware-UEFI`, `Setup-WSL2-Docker.sh`) invariati.
- Hyper-V/WSL2/Docker, Spooler/Bluetooth/SMB on-demand, driver LAN/Wi-Fi/VirtIO preservati.

## Note / limiti noti rimasti

- `ReadyBoot` torna `Start=1` al boot ma la sessione ETW non è attiva a desktop (0 costo).
- `QEMU-GA` è installato da v35 (qemu-ga-x86_64.msi), quindi i test QGA funzionano.
- `bam.sys` NON disabilitato (scelta prudente: nessun impatto misurabile garantito e possibili effetti
  su cronologia attività); documentato.
- `latencymon`/benchmark sintetici non eseguiti in VM (misure reali su hardware fisico consigliate).
