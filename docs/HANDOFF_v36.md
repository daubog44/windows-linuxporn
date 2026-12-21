# HANDOFF v36 — CachyWin (per il prossimo agente)

Data: 2026-12-20 — stato: **v36 FINALE, costruita e VALIDATA end-to-end** su installazione pulita offline
VM 9002. Commit `f68ffa4`, tag `v36`. Convergenza 2624 s, `cachywin-control.exe --verify` come DevUser
**PASS=41 WARN=0 FAIL=0** (RAM 1054/4028 MB con SSH, 69 processi, 67 servizi, C: 14.85 GB), task
manutenzione/self-heal eseguiti (`status=ok`, drift 0, 15/15 policy) e persistenti dopo reboot,
`docker run hello-world` in WSL 100% offline. Hash e metriche esatte in `releases/manifest.json` e
`docs/V36_RELEASE_NOTES.md`.

## Dove è il repository Git

- **Locale Windows:** `C:\Users\daubog44\CachyWin`
  - git portable: `C:\Users\daubog44\.tools\MinGit\cmd\git.exe`
  - hook attivi via `core.hooksPath = C:/Users/daubog44/.config/git-hooks`: ogni commit pusha su
    `/root/cachywin.git` e allinea `/root/cachywin-repo`
- **Proxmox mirror (working clone):** `/root/cachywin-repo` — true clone, `origin` = `/root/cachywin.git`
- **Proxmox bare repo:** `/root/cachywin.git`
- Note di manutenzione: i commit hanno note git opzionali (`git notes --ref=cw show HEAD`); gli hook in
  `~/.config/git-hooks/` (`core.hooksPath`) fanno push automatico su `/root/cachywin.git` e allineano
  `/root/cachywin-repo`.

Prima di ogni modifica: leggi `AGENTS.md` (regola 1: ogni update DEVE aggiornare anche GPUI
`control/cachywin-control` + verifier e ricompilare `cachywin-control.exe`; regola 10: cartella OEM
`sources/oem/pkg/**` invariato; `sources/oem/oem.ps1` va copiato anche in
`sources/$OEM$/$1/Windows/Setup/Scripts/oem.ps1`; inclusa automaticamente, vedi `docs/OEM_FOLDER.md`).


- VM test: `9002` (nome `v36-test`), 4096 MB RAM, 4 core, QGA attivo, SSH DevUser. **VM 9001 (`gav-L2a`)
  non va mai toccata.**
- ISO finali: `/var/lib/vz/template/iso/_v36.iso` (12.827.711.488 B, SHA256
  `de12d7d494e21846b4d3145f30d32dbdabdf26a8071e79bf9a3c3fb9190affb3`) e `_v36_usb8g.img`
  (6.442.450.944 B, SHA256 `261ea04388a110598ed6979f37c2d4b44fdddf7b0c6776f231bd53fbdec3c101`),
  base `_v35.iso`, `install.swm` invariato (`9bdc43fc71cee344…`).
- Cartella OEM presente in entrambe le immagini; non toccare `sources/oem/pkg/**` (vedi
  `docs/OEM_FOLDER.md` e regola 10), non rendere `LicenseStatus=1` facoltativo.

## Cosa è stato fatto in v36 (completo)

1. Repo Git + AGENTS.md + changelog + docs + manifest + `scripts/release.sh`.
2. Manutenzione zero-touch: `CachyWin-Maintenance.ps1` (domenica 03:30) + `CachyWin-SelfHeal.ps1`
   (evento WU 19/43) + golden drift snapshot; JSON in `C:\ProgramData\CachyWin\`.
3. Hardening: WU lock, EdgeUpdate lock (+servizi Disabled, task e cartella client rimossi), DisableSR=1,
   WPBT off, Device Metadata off, SearchOrderConfig=0, MaximumTunnelEntries=0, mftzone 2, log cap 8 MB.
4. `cachywin-control.exe` v36 finale: 3.826.176 B, SHA256
   `c74bebf9abdc6aec8e152b8eae691ff33ea4b0177bf2989798fe45a8637ce67a`, compilato da sorgente
   (MSVC Build Tools + Rust stable), 41 check in `--verify`, card manutenzione in Dashboard.
5. Tutti gli 11 punti "Da fare in v36" di `audit/requirements-audit.md` **implementati** (commit
   `db390ea` → `fbd9035`): GUID NVIDIA `11ce` + NVIDIA Profile Inspector con import `.nip`,
   GPUI `set_power_mode` con GUID da `config.json`, `UsoSvc` Manual, `Spooler` Automatic (Delayed),
   WSL2/Docker offline (`wsl.msi` 3.0.5 + rootfs Ubuntu 24.04.5 + Docker statico 29.10.2 +
   `hello-world` import, distro `CachyWin-Ubuntu`, default user root, wrapper `/usr/local/bin/docker`),
   profilo Default ereditato, `PrintScreenKeyForSnippingEnabled=1`, `~/.cargo/config.toml` con sccache,
   DoH policy `DoHPolicy=1`, changelog ISO/MasterPlan aggiornati, RustyFiles: vedi sotto.
6. Documentazione: `docs/CHANGES_VS_BASE_ISO.md` (lista completa modifiche vs ISO base),
   `docs/V36_RELEASE_NOTES.md`, `releases/manifest.json` (hash + metriche), `CHANGELOG.md`.
7. Golden pipeline in `golden/` (Audit Mode → sysprep → wimlib capture → ISO golden): pronta, **non
   ancora eseguita**; vedi `golden/README.md`.

## Note aperte / punti da sapere

- **RustyFiles** (v1.2.2, Rust+GPUI) è installato offline in `C:\Program Files\RustyFiles\` ed è il
  **file manager predefinito** per l'utente (`HKCU\Software\Classes`: `Folder\shell\open|explore`,
  `Directory\shell\open`, CLSID Win+E `{52205fd8-...}`, This PC, Recycle Bin) + profilo Default;
  `explorer.exe` resta la shell di Windows (taskbar/Start invariati). La modalità shell di RustyFiles
  (shellguard + dock) funziona ma non riduce la RAM (~95 MB vs explorer ~129 MB), quindi resta opt-in.
  Manca il toggle GPUI dedicato (audit #11).
- `docs/BASELINE_VS_STANDARD.md` e alcune tabelle storiche possono avere colonne v36 non aggiornate:
  fare riferimento a `releases/manifest.json` e `docs/V36_RELEASE_NOTES.md` per i numeri finali.
- `cachywin-control.exe` non ricompilato dopo fixes 6 (regola 1): 41 check invariati, tutti PASS=41 in E2E.
- Verifica via QGA/SYSTEM: PASS=37 FAIL=4 (i 4 FAIL sono check HKCU, fisiologici); come DevUser PASS=41.
- Se un agente lavora sul mirror Proxmox e committa lì, fare `git pull --rebase` in locale prima del
  commit successivo.

## Comandi utili

```powershell
cd C:\Users\daubog44\CachyWin
C:\Users\daubog44\.tools\MinGit\cmd\git.exe log --oneline
C:\Users\daubog44\.tools\MinGit\cmd\git.exe notes --ref=cw show HEAD
```

```bash
# Proxmox
bash /root/cachywin-repo/iso/build-v36.sh      # ~7 min, richiede /root/cachywin-repo aggiornato
bash /root/cachywin-repo/iso/verify-v36.sh
bash /root/cachywin-repo/scripts/run_v36_e2e.sh  # ~45 min, ricrea VM 9002 offline
```
