# CachyWin Golden Image pipeline (v36)

Obiettivo: ridurre l'installazione pulita da ~40 minuti (ReviOS CLI + app + NGEN + DISM a ogni deploy)
a pochi minuti, mantenendo lo stesso output finale e gli stessi script di manutenzione/self-healing.

## Come funziona

1. **Reference VM in Audit Mode** — avvia `_vNN.iso` su una VM "golden" (VMID 9010 o 9002), con
   `/root/golden/start-audit.sh` (QEMU `sendkey ctrl-shift-f3` alla schermata OOBE) oppure aggiungendo
   `<settings pass="specialize">` con `Microsoft-Windows-Deployment\RunSynchronous` che esegue
   `C:\Windows\System32\Sysprep\sysprep.exe /audit /reboot`. In Audit Mode l'account Administrator
   built-in accede direttamente senza OOBE.
2. **Convergenza** — nella VM in Audit Mode esegui lo stesso bootstrap CachyWin (ReviOS, Helium, suite
   Rust, tuning): in pratica copia `C:\Windows\Setup\Scripts\V36-AutoSetup.ps1` → `V30-AutoSetup.ps1` e
   lancialo, poi `V36-PostBootFinalize.ps1` finché `cachywin-control.exe --verify` dà FAIL=0.
   Rimuovi artefatti temporanei (`C:\ReviOS`, `C:\Installers`, `C:\build_gpui`, profili utente di test).
3. **Generalizza** — `golden/capture-golden.ps1` (dentro la VM): pulizia temp/log, `sfc /scannow`
   opzionale, quindi `C:\Windows\System32\Sysprep\sysprep.exe /generalize /oobe /shutdown /quiet`.
4. **Cattura WIM** — `golden/capture-wim.sh` (su Proxmox): avvia la partizione Windows della VM golden
   in sola lettura (`losetup -r -P`, `ntfs3`) e `wimlib-imagex capture` in `install.wim`
   (LZX, 8 thread, nome immagine `Windows 11 IoT Enterprise LTSC 2024`).
5. **Split + iniezione nella ISO** — `golden/build-golden-iso.sh`:
   rimuove i vecchi `sources/install.swm`, copia `install.wim` (se > 3.8 GB: `wimlib-imagex split install.wim install.swm 3800`),
   rigenera ISO (`xorriso ... -graft-points`, `efisys_noprompt.bin`, append partizione FAT32)
   e `_usb8g.img` (copia `install*.swm` nella partizione FAT32).
6. **Validazione** — `scripts/e2e-test.sh` sulla ISO golden: install pulita offline, `--verify`,
   `CachyWin-Maintenance` e `CachyWin-SelfHeal-WU` devono passare come su ISO normale.

## Perché è più veloce

- `install.wim` contiene già OS + ReviOS 26.10 applicato + Helium + suite Rust + dev pack + tuning.
- Setup applica WIM con `apply-image` (pochi minuti su NVMe) e gli script `FirstLogon`/`PostBootFinalize`
  riconoscono ciò che è già presente (check `Test-Path`/`Get-Service`) e completano solo ciò che manca.
- Sysprep `/generalize` azzera SID/PnP così il golden è valido su hardware diverso (driver LAN/Wi-Fi
  restano nel DriverStore dell'immagine).

## Stato

- Pipeline scripts pronti in `golden/`.
- La generazione del WIM golden richiede ~20-30 min una volta (Audit Mode + sysprep + capture) e
  ~6-8 GB di spazio su Proxmox; non è stata eseguita in questa sessione per non compromettere la
  validazione v36. Eseguirla con `scripts/release.sh --golden` quando si vuole la ISO "istantanea".
