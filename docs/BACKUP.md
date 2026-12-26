# Backup e ripristino (v41)

Due livelli, perche' rispondono a due guasti diversi:

| | Livello 1: immagine di sistema | Livello 2: file |
|---|---|---|
| Serve quando | il disco si rompe, Windows non parte, si cambia PC | un file e' stato cancellato, rovinato o cifrato |
| Strumento | **Veeam Agent for Windows Free** | **restic**, con **Backrest** come interfaccia |
| Destinazione | disco USB, secondo disco, NAS (SMB) | le stesse, piu' SFTP, S3, B2 e altri cloud |
| Frequenza consigliata | settimanale | giornaliera (12:30, o appena il PC e' acceso) |
| Ripristina Windows da zero | si' | **no** |

Nessuno dei due e' nella ISO: si installano a richiesta da CachyWin Control, pagina **Backup & App Store** (URL ufficiali, SHA256
verificato, nessun account). Finche' non si configurano, `--verify` li segnala come "non configurato", senza errore.

## Preparazione

1. **Immagine**: Backup & App Store -> Livello 1 -> **Configura**. Si apre la procedura di Veeam:
   - disco USB o NAS: *Entire computer*;
   - NAS: indicare `\\nas\condivisione\cartella` con utente e password; la cartella deve gia' esistere;
   - secondo disco **interno**: Veeam rifiuta *Entire computer*; scegliere *Volume level backup* e spuntare *Operating system*;
   - il disco di destinazione non puo' essere exFAT.
2. **Esegui ora** per la prima immagine.
3. **Crea ISO di ripristino**, scriverla su una chiavetta con Rufus e **avviarci il PC una volta**. Se il backup sta su un NAS,
   controllare in quell'occasione che la rete funzioni (icona in basso a destra).
4. **File**: Livello 2 -> **Configura**: destinazione e password. **Senza la password il backup non si legge**: conservarla fuori dal PC.

Da riga di comando: `CachyWin-Backup.ps1 -SetupImage | -RunImage | -RecoveryMedia [-Out file.iso] | -SetupFiles [-Destination cartella] |
-RunFiles | -CheckFiles | -RestoreFiles -To cartella [-Snapshot id] | -Status`.

restic copia il profilo utente ed esclude cio' che si rigenera: `AppData\Local`, cache, `node_modules`, `.venv`, `target` di cargo,
registry di cargo/npm/nuget, `*.vhdx`, OneDrive. Conserva 10 copie recenti, 14 giornaliere, 8 settimanali, 12 mensili, 2 annuali;
ogni settimana recupera lo spazio (`prune`), ogni mese rilegge un campione dei dati (`check`). **Dischi WSL e macchine virtuali sono
esclusi**: li copre solo l'immagine.

## Backrest: acceso solo quando serve

Backrest e' l'interfaccia web di restic: cronologia, ripristino dei file, piani, password. **Non resta acceso**: i backup giornalieri li fa
`restic.exe` dal task `CachyWin-BackupFiles`, che legge lo stesso file di Backrest (`%APPDATA%\backrest\config.json`). Cio' che si cambia
in Backrest (cartelle, esclusioni, conservazione, repository) vale quindi anche per il task, tranne l'orario, che sta nel task.

- **Backrest Backup** (desktop e Start): accende il server, apre `http://127.0.0.1:9898/` nel browser.
- Si spegne **da solo dopo 15 minuti** senza richieste (la pagina lasciata aperta non conta) oppure con **Backrest Stop** (Start o CachyWin Control).
- **Non si spegne mai durante un backup, un ripristino, un prune o un check**, nemmeno con il browser chiuso o dopo Backrest Stop: aspetta la
  fine, poi il conto riparte. Controlla sia i processi figli di Backrest sia le operazioni in corso nella sua API.
- Gira senza privilegi elevati e risponde solo a questo PC. Diario: `%LOCALAPPDATA%\CachyWin\backrest-ui.log`.
- **Lasciare disattivata la pianificazione dentro Backrest**: funzionerebbe solo mentre e' acceso.
- Il task gira elevato (serve a VSS), quindi rifiuta le opzioni che farebbero eseguire altri programmi (`--password-command`, `-o`, hook,
  `rclone:`). Questi casi si usano solo da Backrest.
- Backrest 1.15.1 richiede restic 0.20.0: l'App Store li installa e li aggiorna insieme in `C:\Program Files\Backrest`. Backrest e' GPL-3.0
  (licenza copiata accanto all'eseguibile), restic BSD-2-Clause; vengono scaricati dai siti ufficiali, non sono nella ISO.
- La password del repository e' in chiaro in `config.json`, leggibile dall'utente e dagli amministratori: e' il funzionamento di Backrest.

Misure su VM 9002 (4 GB, 2026-12-26), memoria come working set / privata:

| Situazione | Backrest | Sorvegliante (`cachywin-control`) | restic |
|---|---|---|---|
| A riposo (Backrest spento) | 0 processi | 0 processi | 0 processi |
| Acceso, pagina ferma | 27 / 10-13 MB, CPU 0,16% in tutto | 19 / 1-2 MB | - |
| Backup lanciato da Backrest | 33 / 14 MB | come sopra | 115 / 99 MB |
| Ripristino lanciato da Backrest | come sopra | come sopra | 57 / 42 MB |
| Task giornaliero (18-29 s) | spento | - | picco 156-233 MB privati, piu' ~80 MB di PowerShell |

Backrest risponde 2 secondi dopo il clic. Il browser non e' compreso.

## Ripristinare il PC da zero

1. Collegare il disco del backup e avviare dalla chiavetta di ripristino.
2. **Bare Metal Recovery**. La copia piu' recente sui dischi locali viene trovata da sola; per un NAS: *Network storage*.
3. Scegliere la data, poi *Entire computer* (o *System volumes only* se i dischi dati sono sani).
4. Controllare il riepilogo: **i volumi elencati vengono sovrascritti**. *Restore*.
5. Alla fine togliere la chiavetta e riavviare.
6. Se nel frattempo sono cambiati dei documenti, recuperare le versioni piu' recenti con Backrest.

## Recuperare un file

- **Backrest Backup** -> piano `documenti` -> copia -> *Snapshot Browser* -> file -> Restore. Oppure `-RestoreFiles -To C:\Recupero`: tutto in una cartella nuova,
  senza mai sovrascrivere gli originali.
- Da un PC nuovo: installare Backrest dall'App Store, poi **Configura** con la stessa destinazione e la stessa password: riconosce il
  repository esistente. Senza CachyWin basta `restic.exe -r <cartella> restore latest --target <cartella>`.

## Provare il ripristino

Una volta ogni tre mesi: `-RestoreFiles -To C:\ProvaRipristino`, aprire due o tre file, cancellare la cartella. Dopo ogni cambio
di hardware importante: rifare la ISO di ripristino e riavviarci il PC. Un backup mai ripristinato e' solo una speranza.

## Limiti da conoscere

- **KB4885 di Veeam**: i supporti creati su Windows 26100/26200 con build da .8655 a .9444 (giugno-agosto 2026) non riescono a
  ripristinare. Lo script si rifiuta di crearli: aggiornare Windows e rifare la ISO.
- **Driver**: il supporto contiene quelli del PC su cui e' stato creato. Se manca la scheda di rete o il controller del disco, *Load driver*.
- **Hardware diverso**: Veeam lo prevede, ma Windows puo' chiedere di nuovo la licenza.
- **Secure Boot / BitLocker**: tenere a portata la chiave di ripristino BitLocker; dopo il ripristino il volume torna non cifrato.
- **Un solo job** con Veeam Free, creabile solo dalla sua finestra.
- Lo stesso disco di Windows non e' una destinazione: lo script la rifiuta.
- Un disco sempre collegato non protegge da un ransomware: tenere una copia scollegata o su un NAS con snapshot.
- Costo di Veeam: circa 730 MB su disco e 100 MB di RAM (servizio e icona). restic e Backrest non restano in memoria.
- **File bloccati in esclusiva**: restic 0.20.0 crea lo snapshot VSS ma, nelle prove, li ha letti comunque dal disco vivo: sono stati
  saltati e segnalati (stato "warning" con il nome). Riguarda per esempio database o archivi di posta aperti; li copre l'immagine Veeam.
- **NAS spento o disco scollegato**: il backup risulta "failed" con il motivo e riprova il giorno dopo.

## Cosa e' stato provato

Su VM 9002 (UEFI, Secure Boot, `LicenseStatus=1` anche dopo il ripristino):
- **Veeam**: immagine su un secondo disco interno e ripristino dalla ISO sullo stesso disco (4 min 37 s).
- **Veeam su NAS**: *Entire computer* verso una condivisione SMB con utente e password (Samba 4.22): 9,1 GB in 5 min 20 s. La sottocartella
  indicata nel job deve gia' esistere. Il ripristino dalla rete **non** e' stato provato.
- **restic su secondo disco**: 265 file (150 MB), prima copia 29 s compresa la preparazione, successiva 12 s, ripristino 2 s con 150 file su 150
  identici; controllo di integrita' riuscito.
- **restic su NAS** con la stessa condivisione: 727 MB, poi il task pianificato, ripristino identico. Password del NAS o del repository
  sbagliata: rifiutata subito. NAS spento: "failed" con il motivo in pochi secondi.
- **Backrest non si spegne durante il lavoro**: con *Backrest Stop* a meta' backup e' rimasto acceso altri 80 s, fino alla fine. Con timeout di un
  minuto e un ripristino di quasi tre, e' rimasto acceso fino alla fine e si e' spento da solo 62 s dopo. Prune e check usano lo stesso
  controllo, ma non sono stati provati uno per uno.
- Installazione dall'App Store (5 s) e *Rimuovi*: copie e configurazione restano.

La Recovery ISO della VM **non aveva la rete** (driver VirtIO): **su un PC vero avviare dalla chiavetta e aprire la cartella del NAS con utente
e password prima di affidarsi al NAS**.
**Da provare**: ripristino Veeam dalla rete, disco vuoto, hardware diverso, chiavetta USB, BitLocker, NAS vero, repository SFTP/S3,
UrBackup e Hasleo.

## Piu' PC: Veeam Backup & Replication Community Edition

Su questo PC si usa **Veeam Agent Free**: stessa tecnologia di immagine e ripristino, nessun server. La **Community Edition** (VBR) e' la
versione centrale: ha senso con piu' PC, un NAS o VM Proxmox da proteggere da un'unica console.

| | Veeam Agent Free | VBR Community Edition |
|---|---|---|
| Dove gira | sul PC da proteggere | su un server o una VM a parte (Windows, oppure l'appliance Linux di Veeam) |
| Cosa protegge | quel PC, un solo job | fino a **10 workload**: VM (anche Proxmox VE), server, portatili, condivisioni (primi 500 GB di ciascuna gratis) |
| Gestione | finestra locale | distribuzione e gestione centrale degli agent |
| Account Veeam | non serve | richiesto per il download (e-mail da verificare) |
| Costo | gratis | gratis, anche in produzione per il **proprio** ambiente, non per terzi; una sola installazione; telemetria e e-mail commerciali |

- **Proxmox VE**: solo VM, non container LXC ne' template ne' dischi in passthrough, e solo su Proxmox installato dalla ISO ufficiale.
- Consiglio: VM dedicata con il repository su un disco diverso da quello delle VM protette; mai sul PC che deve proteggere.
- Percorso: installare VBR nella VM, aggiungere l'host Proxmox, creare un *protection group* con i PC: gli agent li distribuisce lui. Un PC
  con il job locale di Agent Free va prima liberato da quel job.
- Nell'App Store e' una scheda con il collegamento, non un'installazione: **non e' stata provata in questo progetto**. Versioni di
  Windows Server e risorse minime: controllarle sulla pagina dei requisiti Veeam. Non e' confermato se nella Community Edition tre PC
  contino come un workload, come nelle licenze a pagamento.

Fonti: [Community Edition](https://www.veeam.com/products/free/backup-recovery.html), [licenze](https://www.veeam.com/legal/licensing-policy.html),
[limiti con Proxmox VE](https://helpcenter.veeam.com/docs/vbr/userguide/pve_limitations.html).

## Perche' questi strumenti

| Strumento | Esito |
|---|---|
| **Veeam Agent Free** | scelto: ripristino bare-metal completo, anche su hardware diverso, gratis e senza account |
| **UrBackup** (AGPL) | nell'App Store come alternativa open source: richiede un server (NAS, Proxmox o Windows) |
| **Hasleo Free** | nell'App Store come opzione semplice, non consigliata: ripristino su hardware diverso solo a pagamento |
| Veeam Backup & Replication CE | per gestire piu' macchine da un server (sezione sopra): troppo pesante per un solo PC |
| Macrium, AOMEI, EaseUS, backup immagine di Windows | esclusi: niente piu' edizione gratuita adeguata, funzioni bloccate o abbandonato da Microsoft |
| **restic + Backrest** (BSD-2 / GPL-3.0) | scelti: cifrati, deduplicati, interfaccia web, repository leggibile anche con il solo restic |
| Kopia | alternativa valida, provata all'inizio della v41: interfaccia desktop invece che web. Non e' nell'App Store |
