# CachyWin - Roadmap di ottimizzazione continua (da v38)

Approccio "come se fosse Windows 12": ogni componente dell'OS viene misurato, poi o reso **on-demand**, o
**sostituito da un'alternativa nativa più leggera**, o **lasciato com'è con un motivo scritto**. Ogni modifica
passa da verifier GPUI (`--verify`), self-heal/maintenance e test sulla VM 9002 (mai la 9001).

Regole di misura: si confronta la **memoria privata** (il working set conta più volte le pagine condivise), alla
stessa distanza dal boot (10 e 60 min, KPI uptime del verifier), escludendo il processo di misura.

---

## 1. Fatto finora

| Versione | Intervento | Effetto misurato (VM 9002, 4 GB) |
|---|---|---|
| v37 | Drift MMAgent/SysMain corretto, PreLaunch OFF, compressione attiva su ogni disco | PreLaunch True→False, store Memory Compression attivo |
| v37 | vmms / WSLService / ssh-agent / ShellHWDetection on-demand | WSL+Docker partono a freddo in 22 s |
| v37 | Pagefile dinamico, residui OS rimossi, metrica "C: dati netti" | C: usato 14,92 → 11,89 GB (netti 10,64) |
| v38 | **CachyWin-Optimizer riscritto in Rust** (stesso config.json/log/mutex) | **15,4 → 0,94 MB privati**, 217 → 74 handle, timer 0,5 ms e piano Ultimate invariati |
| v38 | 45 task pianificati inutili disattivati (Family Safety, telemetria, cloud restore, Store push, EDP, Device Directory…) | task attivi **141 → 103** |
| v38 | Associazioni file riparate (Notepad e WMP legacy assenti), policy unica che include Helium | `.txt`/immagini aprono di nuovo con un doppio clic |

## 2. Decisioni prese

### PowerShell: resta solo la 5.1
- **Windows PowerShell 5.1 non si può togliere né aggiornare**: è un componente dell'OS (lo usano Setup, DISM/CBS,
  Windows Update, i moduli di sistema e tutti gli script CachyWin, che girano come SYSTEM prima di ogni altra installazione).
- **PowerShell 7 non viene aggiunto**: sarebbero due runtime (+113 MB di ISO, ~250 MB su C:) per la sola shell
  interattiva. Non esiste un'implementazione di PowerShell in Rust. L'alternativa Rust "vera" è **Nushell**, che però
  è un linguaggio diverso e quindi non sostituisce PowerShell per gli script: resta un'opzione per il terminale
  interattivo (WezTerm), non inclusa di default.
- La feature PowerShell 2.0 è già disabilitata (v37).

### Shell e compositor
`explorer.exe` e `dwm.exe` restano (vedi CHANGELOG v37): DWM non è rimovibile, ed explorer usa meno memoria privata
delle shell alternative misurate.

## 3. App native → alternative

| Funzione | Oggi | Alternativa | Stato |
|---|---|---|---|
| Editor di testo semplice | **mancante** (notepad.exe rimosso; fallback Zed) | **Lite XL 2.1.8** (C+Lua, 9 MB privati, 0% CPU a riposo); FerrisPad scartato (CPU a riposo + porta MCP) | **fatto in v39**, config stile blocco note |
| Editor di codice | Zed (Rust/GPUI) | — | resta |
| Audio/video | **MPC-HC** 2.8.7 (v38) | — | incluso, 8,7 MB privati in riproduzione |
| Immagini | Oculante (Rust) + Photo Viewer legacy | — | resta; Photo Viewer legacy da rimuovere (P2) |
| Terminale | WezTerm (Rust) | — | resta |
| Task manager | Argus (Rust/GPUI) | — | resta |
| File manager | RustyFiles (Rust) | — | resta, explorer come shell |
| Ricerca | Everything (+ DigUp) | — | resta |
| Browser/PDF | Helium | — | resta |
| Paint / Snipping Tool | capability Microsoft | nessuna alternativa nativa più leggera e matura | restano |
| Calcolatrice | `calc.exe` presente | — | resta |

Il payload va in `iso/assets/Installers/Apps/` (copiato in `C:\Installers\Apps`). `CachyWin-FileAssoc.ps1 -Install`
installa ciò che trova (Lite XL, MPC-HC), registra i ProgId in HKLM e unisce le associazioni con quelle di Helium nella policy
`DefaultAssociationsConfiguration`. Dalla v39 nessun `notepad` viene installato o simulato. `CachyWin-AppConfig.ps1 -Install`
installa GlazeWM e distribuisce le configurazioni delle app (`iso/assets/windows/appconfig/`).

## 4. Mappa dei sottosistemi

| Sottosistema | Stato | Prossima azione | Priorità |
|---|---|---|---|
| Memoria (compressione, page combining, standby) | ottimizzato v37/v38 | misurare RAM con desktop a 10/60 min su VM 4 GB e PC reale 8 GB | P0 |
| Servizi | on-demand v37 | rivedere `iphlpsvc`, `PolicyAgent`, `LanmanServer` con test WSL mirrored e condivisione SMB | P2 |
| Task pianificati | 141 → 103 (v38) | rivedere i restanti 103 uno a uno (NGEN .NET, Data Integrity Scan ReFS, Storage Tiers) | P1 |
| ETW AutoLogger | ≤ 8 attivi (v36) | campionare quali scrivono ancora su disco (`logman query -ets`) | P2 |
| Driver/minifilter | CldFlt/storqosflt/Ndu off | elenco `fltmc` e driver caricati, con confronto VM vs PC reale | P2 |
| Shell | explorer + taskbar alleggerita | — | — |
| Input (ctfmon, TextInputHost) | resta | necessari per IME, tastiera touch ed emoji | — |
| Font | 121 MB, hardlink WinSxS | nessuna azione (cancellare non libera nulla) | — |
| Runtime app (WebView2 122, VCLibs, WindowsAppRuntime) | WebView2 serve a DigUp | aggiornare WebView2 runtime offline (122 è vecchio) oppure DigUp opzionale | P1 |
| .NET Framework 4.8 | serve a componenti di sistema | l'Optimizer non lo usa più: verificare che nessun processo CachyWin carichi più il CLR | P1 |
| Hyper-V / WSL2 | on-demand | rimuovere `Program Files\WSL\wslsettings` (−229 MB, un repair dell'MSI lo ripristina) | P2 |
| SystemApps residue (ContentDeliveryManager, PeopleExperienceHost, ParentalControls, SecureAssessmentBrowser, XboxGameCallableUI, NarratorQuickStart, Client.AIX) | presenti, 0 RAM a riposo | rimozione con test di WU (gli aggiornamenti cumulativi le ripristinano) | P3 |
| Servicing / WU | intatto | resta intatto (regola 3) | — |
| Sicurezza | Defender rimosso, firewall attivo, sshd solo Private su HW reale | valutare una policy WDAC solo-audit come alternativa leggera | P3 |
| Boot | — | misurare il tempo di boot (`Get-WinEvent Diagnostics-Performance` id 100) e ritardare gli avvii non critici | P1 |

### Soffitto RAM (aggiornato)
- VM 4 GB, senza desktop: ~880 MB misurati (v37), più ~14 MB recuperati dall'Optimizer Rust in v38.
- Con desktop: stima ~0,95 GB, da misurare (serve un login dalla console).
- Sotto ~0,85 GB solo spegnendo l'hypervisor o la shell: esclusi, perché rompono WSL2/Docker e la regola 3.

## 5. Golden image (installazione in pochi minuti)

La pipeline è in `golden/` (Audit Mode → convergenza → sysprep `/generalize` → `wimlib` capture → ISO). Stato:
1. **Fatto** — `golden/start-audit.sh`: Audit Mode deterministico (modo `reseal` iniettando `sysprep /audit /reboot`
   in `specialize`; fallback `sendkey`), guardie su VM 9001, attesa login Administrator.
2. **Fatto** — `scripts/release.sh --golden`: orchestra build → E2E → Audit → convergenza (QGA) → `capture-golden`
   → `capture-wim` → `build-golden-iso` → E2E golden → entry manifest `variant: golden`.
3. **Fatto** — Idempotenza: `capture-golden.ps1` scrive il marcatore `golden-image.json` e azzera
   `golden-state.json`/drift/log prima del sysprep; `V36-AutoSetup` col marcatore salta lo step [1/7] ReviOS.
   Limite noto: le app/impostazioni per-utente (Helium/Zed LOCALAPPDATA, WSL, HKCU) non sopravvivono a
   `/generalize` senza CopyProfile → reinstallate al primo logon dal payload offline in `Installers`.
4. **BLOCCATO (deploy OOBE)** — l'E2E sulla ISO golden resta a `LIC=5 GS=False`: il deploy dell'immagine
   generalizzata si ferma in OOBE alla pagina **"Why did my PC restart?"** (`IMAGE_STATE_UNDEPLOYABLE`,
   `windeploy.exe`), che offline richiede rete/WU e non la trova → nessun autologon DevUser → AutoSetup/OEM
   non partono. Verificato (Dec 2026, VM 9002):
   - lo **specialize del deploy riesce** (`→ SPECIALIZE_RESEAL_TO_OOBE`, `InstallWindows exit 0x0`,
     `GeneralizationState=7`, script CachyWin Specialize/DefaultUser/DriversExtra OK); e' la **fase OOBE** a
     non raggiungere mai `IMAGE_STATE_COMPLETE`;
   - **non** e' il pending-reboot (ipotesi iniziale smentita: catturando da VM `IMAGE_STATE_COMPLETE` pulita
     il deploy fallisce identico ed e' il deploy stesso a reimpostare `RebootPending`);
   - nessun errore fatale nei log (`setuperr`: solo "System disks found"; `SysprepCorrupt` vuoto; SystemApp OOBE
     CloudExperienceHost/ShellExperienceHost/AccountsControl/AAD presenti).
   - Diagnosi: nota **incompatibilita' di `sysprep /generalize` + OOBE con immagini fortemente debloatate
     (ReviOS/MicroWin)**: la pagina windeploy "needs an update" e' incompatibile con l'install 100% offline.
   - **Opzioni di sblocco da valutare** (ognuna ~70 min/iterazione su VM 9002):
     1. **Isolare il componente mancante**: bisezione del debloat ReviOS per trovare cosa l'OOBE reseal richiede
        (candidati: `immersivecontrolpanel`/Settings — risultato MISSING — o pacchetti FoD/provisioned rimossi),
        poi preservarlo/ripristinarlo prima del generalize.
     2. **Base golden meno debloatata**: catturare un'immagine golden con un profilo ReviOS piu' conservativo
        solo per la variante golden, tenendo il debloat pieno sulla ISO normale.
     3. **Deploy senza OOBE reseal**: `dism /apply-image` del WIM + unattend offline + gestione SID/PnP senza la
        pagina windeploy (perde parte della generalizzazione "pura"; valutare portabilita' HW).
     4. **Rinunciare al golden** se l'incompatibilita' col base ReviOS e' strutturale: la ISO normale resta il
        default (convergenza ~47 min).
   - Migliorie fatte agli script (restano, utili): fase **settle reboot-until-clean** in `release.sh`, gate
     pending corretto in `capture-golden.ps1` (blocca sul **valore** `SessionsPending\Pending`/sessioni
     incomplete, non sull'esistenza della chiave benigna), nuovo `release.sh --golden-only`.

La ISO golden include la cartella OEM come la ISO normale: **`scripts/release.sh --golden` esegue build, cattura ed E2E con lo stesso flusso**
tenendo `sources/oem/` e `LicenseStatus=1` come nella ISO normale.

## 6. Netinstall (proposta)

Una ISO piccola (WinPE ~500 MB) che scarica `install.wim` da un server della LAN (HTTP o SMB su Proxmox) e lo applica.
Pro: ISO minuscola, aggiornare l'immagine non richiede di riscrivere la chiavetta. Contro: va contro il default
"100% offline" e richiede LAN e driver di rete in WinPE. Proposta: **seconda ISO opzionale**, con la ISO offline che
resta quella principale. Passi: WinPE da ADK, `startnet.cmd` → `wpeutil InitializeNetwork` → `net use` / `curl` → `dism /Apply-Image`
→ stesso `autounattend` e stessi `$OEM$`.

## 7. Backlog prioritizzato

- **P0** Misura RAM con desktop + GlazeWM attivo · E2E clean install v39 · prova di GlazeWM in una sessione desktop.
- **P1** Revisione dei 103 task rimanenti · WebView2 runtime aggiornato · tempo di boot · verifica che il CLR non si carichi più.
- **P2** `wslsettings` · servizi rimanenti con test · AutoLogger/minifilter · rimozione Photo Viewer legacy.
- **P3** SystemApps residue · WDAC audit · netinstall · Nushell opzionale.
