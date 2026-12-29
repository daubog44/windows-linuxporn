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
`dwm.exe` resta: non è rimovibile. **Dalla v40 (decisione del proprietario) la shell è WinRust topbar**, con Explorer di riserva:
vedi `docs/WINRUST.md`. Supera la scelta della v37 di tenere Explorer. **Dalla v42 la barra è Smooth** (`docs/SHELL.md`).

## 3. App native → alternative

Dalla v42 l'elenco delle app, una per funzione, è in `docs/APPS.md`. Decisioni che restano valide:

- FerrisPad scartato (CPU a riposo e una porta di rete aperta); Lite XL, Everything, 7-Zip e MPC-HC sostituiti nella v42;
- Paint e Calcolatrice restano: nessuna alternativa nativa più leggera e matura;
- Photo Viewer legacy da rimuovere (P2).

## 4. Mappa dei sottosistemi

| Sottosistema | Stato | Prossima azione | Priorità |
|---|---|---|---|
| Memoria (compressione, page combining, standby) | ottimizzato v37/v38 | misurare RAM con desktop a 10/60 min su VM 4 GB e PC reale 8 GB | P0 |
| Servizi | on-demand v37 | rivedere `iphlpsvc`, `PolicyAgent`, `LanmanServer` con test WSL mirrored e condivisione SMB | P2 |
| Task pianificati | 141 → 103 (v38) | rivedere i restanti 103 uno a uno (NGEN .NET, Data Integrity Scan ReFS, Storage Tiers) | P1 |
| ETW AutoLogger | ≤ 8 attivi (v36) | campionare quali scrivono ancora su disco (`logman query -ets`) | P2 |
| Driver/minifilter | CldFlt/storqosflt/Ndu off | elenco `fltmc` e driver caricati, con confronto VM vs PC reale | P2 |
| Shell | Smooth + `cachywin-shell` (v42), Explorer di riserva | E2E da installazione pulita ✅ (normale/golden/netinstall, *session shell* PASS); restano PC reale, multi-monitor | P0 |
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
- **v40, misurato con desktop a 10 min (VM 4 GB): 928 -> 851 MB** con la shell WinRust; C: 11,79 -> 10,34 GB con LZX. Sostituisce la stima di ~0,95 GB qui sotto.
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
4. **✅ PUNTO 2 CHIUSO (Dec 2026) — golden VM-optimized nel manifest, E2E completa PASS (regola 9).**
   Dopo la causa radice provata (LA57/`c0000428`) e il blocco secondario (FirstLogon riavviante sotto OOBE),
   **entrambi i bug sono corretti** e la golden converge. **Esito E2E golden (VM 9002, `_v39_golden.iso`):
   `E2E_RESULT=PASS`, FAILS=0.** Sequenza osservata: handoff OOBE superato → QGA a 1163 s → `LIC=1` a 1276 s
   → AutoSetup (skip ReviOS) + reboot → finalizer `FIN=True` a 1859 s → **`GS=True` (golden-state.json)** a
   2034 s → finalizer auto-rimosso `FIN=False` a 2068 s → **CONVERGED 2098 s** (~35 min, vs 2785 s ISO
   normale). Manutenzione ok 28,3 s drift 0, self-heal ok 16,9 s 15/15, `--verify` DevUser PASS=55 FAIL=0 /
   SYSTEM 51/0/4, `LicenseStatus=1`. La golden è stata **ricostruita dal WIM esistente** (`70c4cffe…`, nessuna
   ri-cattura: il fix vive nei first-boot script dell'ISO, ereditati da `SRC=_v39.iso`); build golden 936 s
   (split WIM 85 s, cache MISS). La ISO/USB **normale** resta il default universale; la golden è variante
   opzionale **VM-optimized** (`/mode:vm`). Dettagli ed evidenze in `docs/GOLDEN_OOBE_DIAGNOSIS.md`.
   - **Perf (punto 2 D):** fix `CachyWin-MemoryProfile` (2 enumerazioni) → manutenzione 137,9→29,3 s e
     self-heal 128,9→16,9 s nell'E2E; cache dello split WIM in `build-golden-iso.sh` (HIT salta 85 s);
     hash paralleli; poll E2E a 20 s. `wimlib split`/`xorriso` single-thread I/O-bound (non parallelizzabili):
     il guadagno è non rifare split/cattura quando il WIM non cambia. Collo di bottiglia residuo verso i
     ~10 min: la sequenza seriale di primo boot (AutoSetup CompactOS/NGEN + 2 reboot con attesa OOBE).
   - **Perf (punto 2 D, round v39 — primo boot più snello): convergenza 2098→1975 s (−123 s, E2E golden
     PASS, commit `ab6276a`).** `V36-AutoSetup` salta gli installer machine-wide (7-Zip/Git/Node/Python/
     Everything/Argus/WezTerm/DigUp) se il binario finale è già nel WIM golden (Program Files/HKLM
     sopravvivono a `/generalize`); collegamenti/chiavi per-utente sempre riscritti; idempotente → install
     normale pulito invariato. `V36-PostBootFinalize` su golden salta solo NGEN `executequeueditems` (native
     image cache già nel WIM). **`DISM ResetBase` resta eseguito anche su golden**: una variante che lo
     saltava dava 1908 s (−190 s) ma spostava il cleanup del component store alla prima manutenzione
     (28→75 s), con drift audit +1 svc (WARN) e `C:` +0,45 GB → scartata (regressione > guadagno). Audit
     golden pulito: DevUser 55/0/0, drift 0, manutenzione 27,6 s. **Pavimento invariato**: `0→QGA` ~1201 s
     (apply WIM LZX 5,6 GB + OOBE) e `LIC=1` ~1270 s sono fuori dagli step CachyWin → i ~10 min restano
     possibili solo con WIM più veloce da applicare (es. XPRESS) o meno OOBE (lavoro futuro, Opzione A).

   *Storia della diagnosi (risolta, tenuta per riferimento).* Il blocco storico: il deploy dell'immagine
   `/generalize` full-HW si fermava in OOBE alla pagina **"Why did my PC restart?"** (`windeploy.exe`,
   offline serve rete/WU) → nessun autologon DevUser → AutoSetup/OEM non partono.
   - **Decisione (Opzione B, VM-optimized):** `golden/capture-golden.ps1` usa ora
     `sysprep /generalize /oobe /mode:vm /shutdown` (default; override con `-SysprepArgs` /
     `CACHYWIN_SYSPREP_ARGS`). `/mode:vm` resetta il SID ma **salta la ri-rilevazione hardware** al
     deploy — incluso il reseal del kernel LA57 che falliva con `c0000428`.
   - **Esito E2E golden `/mode:vm` (Dec 2026, VM 9002) — PROGRESSO REALE ma punto 2 ANCORA APERTO.**
     L'intera pipeline e' girata (gate E2E normale PASS 2856s, settle, cattura WIM LZX 370s/5,64 GB,
     build ISO golden OK). Al deploy golden:
     - **Causa primaria RISOLTA (provato):** `/mode:vm` ha eliminato il reseal kernel LA57. Sul deploy
       **niente `pending.xml`, `poqexec.log` vuoto, nessun `c0000428`, CBS finalizza pulito**; il primo
       OOBE raggiunge per la prima volta **`IMAGE_STATE_COMPLETE`, `OOBEInProgress=0`**.
     - **Blocco SECONDARIO emerso:** subito dopo, `FirstLogon.ps1` (WinUtil/ReviOS) **rimuove
       `C:\Windows\Panther\unattend.xml` e riavvia il PC DURANTE l'OOBE** (eseguito come `defaultuser0`,
       prima dell'autologon DevUser). Sul deploy generalizzato questo lascia l'OOBE non finalizzato →
       al reboot `windeploy` rimarca **`IMAGE_STATE_UNDEPLOYABLE`** e **ricompare "Why did my PC
       restart?"** — stavolta **senza** servicing pendente (pending.xml=False, poqexec vuoto): non e'
       piu' LA57, e' l'handoff OOBE/FirstLogon. Autologon non armato (`AutoAdminLogon` vuoto), RunOnce
       `oem.ps1` non parte → `LicenseStatus=5`, `golden-state.json` assente → E2E golden FAIL.
     - **Next step (prossimo giro):** rendere `FirstLogon.ps1` **non-riavviante durante l'OOBE** sul
       golden (o far completare l'OOBE/autologon DevUser prima del restart WinUtil), oppure catturare
       senza ri-eseguire l'OOBE. In alternativa l'Opzione A. Richiede un altro ciclo completo (~2,5h) e
       tocca il flusso FirstLogon ReviOS (sensibile): non e' un semplice "retry" di sysprep args.
     - **FIX APPLICATO (Dec 2026):** guardia golden in `FirstLogon.ps1`. **La sorgente attiva è
       `iso/assets/oem/tpl_3.part`** (il deploy usa `prep.cmd`→`tpl_1/2/3.part`, non
       `autounattend.tpl`/`prep.ps1`, legacy): `$CachyGolden = Test-Path 'C:\ProgramData\CachyWin\golden-image.json'`.
       Sul golden FirstLogon **non** rimuove `Panther\unattend.xml` e **non** riavvia (`return` prima del
       `Restart-Computer`); `V30-AutoSetup` arma comunque i task ONSTART/SYSTEM `OemActivatePostReboot`+
       `V36-PostBootFinalize`. L'OOBE completa → reboot → autologon DevUser → i task ONSTART danno
       `GS=True`/`LIC=1`.
       Sull'installazione normale (marcatore assente) comportamento identico. Il fix e' nel first-boot
       script dell'ISO, non nel WIM → la ISO golden si ricostruisce dal WIM esistente (`70c4cff…`) senza
       ri-cattura; l'E2E completa sulla ISO golden copre la regola 9. Dettagli ed esito in
       `docs/GOLDEN_OOBE_DIAGNOSIS.md`.
   - La ISO golden resta **variante opzionale per VM** (stesso profilo HW virtuale Proxmox), **non
     universale/real-PC**; la ISO/USB **normale** (full generalize) resta il **default universale** e
     non regredisce. **Golden AGGIUNTO al manifest** (`variant: golden`, regola 9 soddisfatta: E2E golden
     PASS FAILS=0, `LicenseStatus=1`, `--verify FAIL=0`). VM 9002 stopped, VM 9001 mai toccata. L'entry
     marca la variante con `variant: golden`, `variantNote`, `sysprepMode`, hash ISO/USB/WIM e tempi reali.
     Evidenze/screenshot: `root@192.168.0.200:/root/golden_diag/`.
   - **Catena reale**: `sysprep /generalize` de-seleziona le varianti kernel CPU-specifiche; la CPU host
     (i7-8565U) **non supporta LA57** (paginazione a 5 livelli), quindi al deploy `windeploy` marca per
     rimozione il kernel **LA57** (`reboot reason: STATICMARKING_BOOTCRITICAL`). La rimozione boot-critical
     va in `pending.xml`; al boot `poqexec … ValidateQueuedOps(864): **c0000428**`
     (`STATUS_INVALID_IMAGE_HASH`) → l'hash del file kernel LA57 non combacia col manifesto CBS → la
     transazione non si finalizza → `windeploy` mostra la pagina "serve un update" (fatale offline).
     Stato finale `ImageState=IMAGE_STATE_UNDEPLOYABLE`, `OOBEInProgress=1`, `CmdLine=oobe\windeploy.exe`.
   - **Il loop e' auto-rigenerante al deploy**: azzerare `pending.xml`/`SetupExecute`/flag CBS e riavviare
     NON sblocca (test fatto: `windeploy` ricrea identico il reseal LA57). Il fix deve stare **a monte**
     (pre-sysprep). La fase "settle reboot-until-clean" di `release.sh` non aiuta: il reseal LA57 e'
     generato ex-novo dal generalize al deploy, non e' un pending preesistente da assestare.
   - **Non e' un componente mancante** (ipotesi Opzione 1 del worker precedente **smentita**): LA57 non e'
     una capability/feature rimovibile (solo 4 pacchetti CBS kernel). `sfc`/CBS mostrano molte incoerenze
     "Found satellite package that does not match" dalla rimozione FoD di ReviOS → **incompatibilita'
     strutturale fra component store debloatato e `generalize`+`windeploy` (reseal kernel boot-critical
     con validazione integrita')**.
   - **Opzioni di sblocco (riviste, vedi diag doc)** — la scelta tocca una garanzia core (generalize
     full-HW ↔ portabilita' real-PC, regola 3). **Scelta del proprietario: B.**
     1. **A — Riparare l'integrita' del component store prima del sysprep** (`DISM RestoreHealth` con la
        `install.wim` pulita di `_v36.iso` come sorgente, cablata nella VM di cattura, +
        `StartComponentCleanup`). UNICA opzione che preserva la portabilita' full-HW. Confidenza media,
        complessita' pipeline offline. ~3h/iterazione. (Non scelta: tenuta come percorso futuro per un
        golden universale.)
     2. **B ✅ SCELTA — Golden "VM-optimized": `sysprep /generalize /oobe /mode:vm`**: salta la
        ri-rilevazione hardware (incluso il reseal kernel che fallisce), resetta il SID. **Implementata**
        in `capture-golden.ps1` (default `/mode:vm`). **Esito: risolve la causa primaria LA57/c0000428
        (deploy raggiunge IMAGE_STATE_COMPLETE la prima volta) ma espone un blocco secondario** —
        `FirstLogon.ps1` riavvia durante l'OOBE del deploy generalizzato → "Why did my PC restart?"
        ritorna (senza servicing pendente). **Punto 2 ancora aperto** (vedi "Esito E2E golden" sopra).
        NON garantita su hardware fisico → variante VM; la ISO normale resta il default universale.
     3. **C — Golden meno debloatato** solo per la variante golden (profilo ReviOS conservativo). Incerto.
     4. **D — Rinunciare al golden**: la ISO normale resta il default (convergenza ~47 min). Nessun rischio.
   - Migliorie fatte agli script (restano, utili): fase **settle reboot-until-clean** in `release.sh`, gate
     pending corretto in `capture-golden.ps1` (blocca sul **valore** `SessionsPending\Pending`/sessioni
     incomplete, non sull'esistenza della chiave benigna), nuovo `release.sh --golden-only`.

La ISO golden include la cartella OEM come la ISO normale: **`scripts/release.sh --golden` esegue build, cattura ed E2E con lo stesso flusso**
tenendo `sources/oem/` e `LicenseStatus=1` come nella ISO normale.

## 6. Netinstall (variante opzionale)

Implementato: `iso/build-netinstall.sh` + mirror firmato + `cachywin-netget`; design, uso e limiti in `docs/NETINSTALL.md`.
ISO ~821 MB (offline 12,86 GB), USB ~988 MB, mirror 5,53 GB, build ~1 min. **E2E PASS su VM 9002 (FAILS=0)** con rete.
La variante include l'**helper di licenza offline del proprietario** come la ISO offline: `sources/oem` (oem.ps1 + pkg,
~90 KB) resta sul supporto, viene ricopiato su `CWNET` al deploy e il FirstLogon lo esegue → **`LicenseStatus=1`**,
criterio di release insieme a `--verify FAIL=0` come per le altre varianti.

Aperto:
- taglio della copia FAT32 dalla ISO offline (circa -6,4 GB): fattibile, ma prima va ripristinato l'`efisys_noprompt.bin`
  Microsoft per l'avvio da CD, e `_v39.iso` non sarebbe piu' scrivibile con `dd` su USB;
- mirror persistente al riavvio dell'host, backup della chiave di firma, prova su PC fisico.

## 7. Updater, backup e audit app (v41 — RILASCIATA)

Dettagli in `docs/UPDATES.md`, `docs/BACKUP.md`, `docs/APP_CONFIG_AUDIT.md`.

**✅ ISO v41 rilasciata (2026-12-26)**: tre varianti (normale universale, golden VM-optimized dal WIM esistente,
netinstall con mirror LAN v41 firmato), costruite e con **E2E complete su VM 9002, tutte `E2E_RESULT=PASS` (FAILS=0),
`LicenseStatus=1`, `--verify` DevUser 63/0/0**. Convergenze: normale 3058 s, golden 2270 s, netinstall 2663 s. CachyWin
Control 0.42.0 / cachywin-shell 0.2.0. Hash in `releases/manifest.json`; changelog e tag `v41`. Il bump `mirror.txt`→`/v41`
e' parte di questa release. Per spazio sul pool sono stati rimossi i file ISO/USB di v39 golden/netinstall (entry manifest
mantenute).

Aperto, in ordine:
1. **Prima pubblicazione** su GitHub Releases: servono credenziali `gh`/token sull'host (assenti). Script pronti in
   modalita' PIANO: `scripts/netinstall-publish-gh.sh v41` (mirror globale) e `scripts/update-publish.sh publish`
   (update-manifest firmato). Finche' non si pubblica, `--check-updates` risponde 404 (gestito).
2. Copia offline della chiave di firma `update_ed25519.pem`.
3. Prove su PC reale: Recovery Media su chiavetta e **ripristino Veeam dal NAS** (il backup su SMB con password e' provato sulla VM),
   WezTerm con GPU, velocita' di rete con CUBIC, icone del desktop con piu' monitor e scala oltre il 100%.
4. restic non legge dallo snapshot VSS i file bloccati in esclusiva (li salta e li segnala): ricontrollare con le prossime versioni.
5. Facoltativo: Veeam Backup & Replication Community Edition su una VM dedicata, se i PC da proteggere aumentano (`docs/BACKUP.md`).

## 8. Smooth, Orbit e nuove app (v42 — RILASCIATA)

Fatto e provato su VM 9002: `docs/SHELL.md`, `docs/APPS.md`, `docs/SERVICES.md`, `docs/DEV_NAS.md`, `CHANGELOG.md`.

**✅ ISO v42 rilasciata (2026-12-27)**: tre varianti (normale universale, golden VM-optimized dal WIM esistente con cache SWM HIT,
netinstall con mirror LAN v42 Ed25519), costruite e con **E2E complete su VM 9002, tutte `E2E_RESULT=PASS` (FAILS=0), LicenseStatus=1,
`orbit --verify` DevUser PASS=71/0/0**, check *session shell* (Smooth+cachywin-shell, no Explorer) e *catalog apps* 19/19 verdi. Orbit 0.43.0 /
cachywin-shell 0.4.1 / Smooth 0.5.0. Hash in `releases/manifest.json`; changelog x3 e tag `v42`. `mirror.txt`→`/v42`. Fix golden-only del finalizer
(persistenza Shell DevUser + autologon one-shot) per far passare *session shell* sull'immagine generalizzata; varianti normale/netinstall invariate.

Aperto, in ordine:
1. PC reale: Upscayl con una GPU, più monitor e Win+P, scala oltre il 100%, anti-cheat.
2. NAS vero: `--dev-link` su SMB e iSCSI.
3. La USB passa da 6,7 a ~8,6 GB: serve una chiavetta da 16 GB. Per restare sotto gli 8 GB, spostare sull'App Store le app più pesanti
   (Filee con i motori 298 MB, Upscayl 249, Obsidian 239).
4. **Prima pubblicazione su GitHub** di netinstall v42 e update-manifest (credenziali assenti, pronto in modalita' PIANO come nella v41):
   `scripts/netinstall-publish-gh.sh v42` e `scripts/update-publish.sh build && scripts/update-publish.sh publish`.

## 9. Claude Code, dotfiles, UniGetUI (v43 — RILASCIATA)

Elenco completo in `CHANGELOG.md`. **ISO v43 rilasciata (2026-12-27)**: tre varianti (normale universale, golden VM-optimized dal WIM
esistente con cache SWM HIT, netinstall con mirror LAN v43 Ed25519), costruite e con **E2E complete su VM 9002, tutte `E2E_RESULT=PASS`
(FAILS=0), LicenseStatus=1, `orbit --verify` DevUser 79/0/0** (SYSTEM 70/6/3, HKCU per design). Convergenza 3557s/3117s/3048s,
RAM a riposo 968/962/970 MB. Orbit 0.44.0, cachywin-shell 0.4.2. Hash in `releases/manifest.json`; changelog x3 e tag `v43`. `mirror.txt`→`/v43`.

Controlli E2E verdi su tutte e tre le varianti: *v43 dev tools* (Claude Code 2.1.358, RTK, GitHub CLI offline senza accesso, Pandoc, WSL idle,
niente Microsoft Store), *upscayl vulkan* (Mesa lavapipe, ~14 s), *catalog apps* 24/24, *session shell* (Smooth + cachywin-shell, niente
Explorer/barra WinRust), updater (indice 9 componenti; 404 atteso, credenziali GitHub assenti), icone desktop.

Aperto / da fare dopo la release:
- **Pubblicazione su GitHub** di netinstall v43 e update-manifest (credenziali assenti → modalita' PIANO): `scripts/netinstall-publish-gh.sh v43`
  e `scripts/update-publish.sh build && scripts/update-publish.sh publish`.
- Prova su **PC reale** (`docs/PHYSICAL_PC_TEST.md`): UAC, multi-monitor, Wi-Fi/BT/stampa, anti-cheat, GPU/Vulkan Upscayl su iGPU reale, Veeam da NAS.
- Risparmio di RTK in una sessione vera (serve un accesso a Claude).
- **Nota di build:** evitare di lanciare altre build pesanti (es. netinstall) mentre un E2E sta facendo `qm start` della VM 9002: la contesa
  di I/O puo' far fallire l'avvio con «start failed: got timeout» (un primo E2E golden e' fallito cosi', poi ripassato eseguito da solo).

### Confronto delle shell per la v44

VM 9002, 4 GB, un riavvio per ogni shell, misura fra 3 e 5 minuti dopo l'avvio. Una sola misura ciascuna: differenze di 20-30 MB non contano.

| | Smooth + cachywin-shell | RustyFiles 1.3.4 | WinRust 0.8.9 |
| --- | --- | --- | --- |
| RAM in uso | **960 MB** | 1080 MB | 1073 MB (1) |
| Processi totali | 61 | 62 | 66 |
| Processi dell'utente, memoria riservata | **44 MB** (2) | 115 MB | 78 MB |
| CPU a riposo, 40 s | 0 ms | 0 ms | 0 ms |
| Start e ricerca di un'app | sì | sì, con azioni e impostazioni | sì |
| Impostazioni di Windows | sì | sì | sì |
| Icone sul desktop | sì | sì, con Cestino | sì, con Cestino |
| Dopo un arresto forzato | 2,2 s | **0,4 s** | 4-6 s |
| GlazeWM | parte da solo | va avviato a parte | non provato |

(1) Dopo aver chiuso una finestra di RustyFiles comparsa all'accesso; con quella aperta 1112 MB. (2) Comprende GlazeWM, che nelle altre due non era avviato.

RustyFiles e WinRust tengono accesi anche `StartMenuExperienceHost` e `ShellAppRuntime` di Windows. WinRust disattiva Explorer per tutti e
cambia servizi di Windows (DoSvc, InventorySvc). Non provati: ricerca di un file, più monitor, uso prolungato.

**Deciso per la v44:** Smooth è l'unica shell. RustyFiles resta il gestore dei file; i suoi autori chiamano la modalità shell ancora sperimentale.

## 10. Una sola shell, GPU-first, Starship ovunque (v44 — RILASCIATA)

Elenco completo in `CHANGELOG.md`. **v44 rilasciata (2026-12-28)**: **due sole immagini** (ISO completa universale + netinstall con mirror LAN v44 Ed25519); niente variante golden né USB pubblicati. Costruite e con **E2E complete su VM 9002, entrambe `E2E_RESULT=PASS` (FAILS=0), LicenseStatus=1, `orbit --verify` DevUser 80/0/0** (SYSTEM 71/6/3, HKCU per design). Convergenza 3561s (ISO) / 3064s (netinstall), RAM a riposo 961/970 MB. Orbit 0.44.2, cachywin-shell 0.4.2. Hash in `releases/manifest.json`; changelog x3 e tag `v44`. `mirror.txt`→`/v44`.

Novità verificate: Smooth è l'**unica shell** (tolti i modi explore/rollback e la barra WinRust → WinRust 7/7 componenti); **FluentInfo** nel catalogo offline (24/24 app); **GPU-first** (scheda più potente ai programmi grafici via Orbit); **Starship** in ogni console. Controlli E2E verdi su entrambe le varianti: *session shell* (Smooth, niente Explorer/topbar), *catalog apps* 24/24, *dev tools* (Claude Code 2.1.358/RTK/gh/Vulkan/Pandoc/WSL idle), *upscayl vulkan* (~17–19 s), updater (indice 9), icone desktop.

Nota di build/test (nuova): il check *reboot-persist* può dare un **falso negativo** se il canale virtio-serial di QGA si blocca lato host dopo il riavvio in-guest (la VM è avviata e la shell Smooth attiva; QGA torna in ~20 s con `qm stop/start`). Non va "risolto" con un fallback `qm stop/start` nell'E2E: l'autologon dell'unattend è `LogonCount=2` e un terzo avvio perderebbe l'autologon (SMOOTH=0 → falso FAIL di *session shell*). Rimedio: **ri-eseguire** la variante (è una race). Vedi anche la nota v43 sulla contesa di I/O con `qm start`.

## 11. Sicurezza, giochi, store, immagini leggere (v45 — IN SVILUPPO)

Elenco completo in `CHANGELOG.md`. **Sviluppo locale (p28); build/E2E/release restano a p29 su VM 9002.** Orbit sale a **0.45.0**
(13 pagine: aggiunte **Sicurezza** e **Giochi**). Novità, una per obiettivo:

1. **Immagini leggere senza doppio payload** (`docs/IMAGES.md`): tre artefatti — `raw` (`.img` GPT+FAT32, payload unico), `iso`
   (ISO9660 standard, nessuna FAT32 appesa, `ISO_APPEND=0`), `net` (netinstall). `scripts/make-esd.sh` produce un `install.esd`
   solido LZMS. **Misura reale**: il WIM golden LZX 5.639 GB → ESD solido LZMS 4.394 GB (−22%, 22m47s); il golden (app incluse)
   **supera 4 GiB FAT32**, la base universale è più piccola — p29 deve misurarla.
2. **Sicurezza** (`docs/SECURITY.md`): `CachyWin-Firewall.ps1` (INetFwPolicy2) + pagina Orbit: stato/toggle firewall per profilo,
   app consentite, antivirus, Secure Boot/VBS; Bitdefender/Sandboxie/simplewall opzionali via UniGetUI. **P0 aperto**: Secure Boot CA 2023.
3. **Store** (`docs/STORE.md`): Scoop offline per-utente (`CachyWin-Scoop.ps1`, core+main+extras, niente admin), più UniGetUI.
4. **aria2**: `aria2c.exe` (SHA-256 verificato) usato da `download-release.sh` e dall'updater di Orbit, con fallback a curl.
5. **Driver con rilevamento** (`docs/GPU_VULKAN.md`): backup/rollback via pnputil, rilevamento OEM/HP, pulsanti nella pagina GPU.
6. **Giochi** (`docs/GAMING.md`): Game Mode, Game DVR off, HAGS/MPO, preferenza GPU; Heronite via UniGetUI; opzione Xbox online.
7. **Processi a riposo** (`docs/IDLE_PROCESSES.md`): lista "programmi che usano più memoria adesso" in Orbit; tagli ai servizi valutati
   **senza toccare** BFE/RPC/CryptSvc/AppXSvc/WU/WinRE/pagefile/Memory Compression.

**Da fare a p29**: build dei tre artefatti, misura ESD della base universale, E2E su VM 9002 (firewall `-Status` JSON, Scoop idle,
aria2, Game Mode), poi tag/manifest/release. Possibile aggiunta di check `--verify` live per i nuovi componenti (ora coperti a livello di payload in `verify-v36.sh`).

## 12. Heronite, barra Smooth, SystemSlim, niente Game Mode (v46 — IN SVILUPPO)

Sviluppo p30 sul ramo `v46`. Regole ferree: nessuna app opzionale/fallback/doppione; nessun antivirus di
terze parti (Bitdefender non esiste); nessun riferimento «Game Mode» (ottimizzazione statica sempre attiva);
RAM a riposo < 1 GB; Spooler attivo (Automatic Delayed), SysMain/Memory Compression invariati; ISO universale.

1. **SystemSlim** (`CachyWin-SystemSlim.ps1`, `docs/SYSTEM_SLIM.md`): Reserved Storage off, UI native ridondanti
   nascoste (`*.disabled`), DriverStore doppi, cache LCU/log/WER, `ResetBase` periodico. Da finalize/self-heal/manutenzione.
2. **Heronite 2.5.0** (unica app gaming): inclusa offline nel catalogo (`builtin`, `perUser`), Setup Inno per-utente,
   SHA-256 dal `SHA256SUMS` ufficiale; voce Start + pin nella barra Smooth. Niente Xbox/Steam opzionali.
3. **Barra Smooth con pin** (RustyFiles, WezTerm, Zed, Helium, Heronite, Orbit, Impostazioni) e **scrivania pulita**
   (solo `Dev` e `Backup`). Stamp/PrintScreen = cattura di Smooth.
4. **Orbit 0.46**: rimossa la pagina «Giochi» e ogni riferimento «Game Mode» (le ottimizzazioni gaming sono statiche
   e sempre attive, riasserite da SelfHeal); Sicurezza senza Bitdefender/Sandboxie; scorciatoie Windows Update / App
   predefinite; nuovi check `--verify` (Heronite, pin, scrivania, SystemSlim). Rebuild `orbit.exe`+`cachywin-control.exe`.
5. **Release GitHub = solo netinstall** (`scripts/github-release.sh`): raw/iso completi fuori da GitHub
   (Internet Archive) e in `releases/manifest.json`.

**Ancora da fare in v46**: Camera/Orologio/Registratore vocale (pacchetti Store CDN offline — serve una macchina con
winget/Store); WezTerm terminale predefinito via shim COM Rust `cachywin-console-handoff` (sperimentale, da testare su
VM); rimozione completa di WSearch (DISM/pacchetti + self-heal, solo se i test passano); porting Rust-first del runtime
(firewall/GPU/driver/processi); audit System32 reale su VM 9002; top 60 processi a riposo reale; eventuale ImageGlass
al posto di Oculante. Poi build 3 immagini, E2E (ISO+net+raw) ed E2E `--verify` FAIL=0 su VM 9002, release.

## 13. Backlog prioritizzato

- **P1, v44** passaggio da una v43 con la barra WinRust · PC con due schede video · HAGS e MPO su PC vero (installazione pulita ed E2E: ✔ fatte in release).
- **P1** Revisione dei 103 task rimanenti · WebView2 runtime aggiornato · tempo di boot · verifica che il CLR non si carichi più.
- **P2** `wslsettings` · servizi rimanenti con test · AutoLogger/minifilter · rimozione Photo Viewer legacy.
- **P3** SystemApps residue · WDAC audit · Nushell opzionale.
