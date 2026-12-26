# Backup e ripristino (v41)

Due livelli, perche' rispondono a due guasti diversi:

| | Livello 1: immagine di sistema | Livello 2: file |
|---|---|---|
| Serve quando | il disco si rompe, Windows non parte, si cambia PC | un file e' stato cancellato, rovinato o cifrato |
| Strumento | **Veeam Agent for Windows Free** | **Kopia** |
| Destinazione | disco USB, secondo disco, NAS (SMB) | le stesse, piu' SFTP, WebDAV, S3 e cloud |
| Frequenza consigliata | settimanale | giornaliera (12:30, o appena il PC e' acceso) |
| Ripristina Windows da zero | si' | **no** |

Nessuno dei due e' nella ISO: si installano a richiesta da CachyWin Control, pagina **Backup & App Store** (URL ufficiali, SHA256
verificato, nessun account). Finche' non si configurano, `--verify` li segnala come "non configurato", senza errore.

## Preparazione

1. **Immagine**: Backup & App Store -> Livello 1 -> **Configura**. Si apre la procedura di Veeam:
   - disco USB o NAS: *Entire computer*;
   - secondo disco **interno**: Veeam rifiuta *Entire computer*; scegliere *Volume level backup* e spuntare *Operating system*;
   - il disco di destinazione non puo' essere exFAT.
2. **Esegui ora** per la prima immagine.
3. **Crea ISO di ripristino**, scriverla su una chiavetta con Rufus e **avviarci il PC una volta**. Se il backup sta su un NAS,
   controllare in quell'occasione che la rete funzioni (icona in basso a destra).
4. **File**: Livello 2 -> **Configura**: destinazione e password. **Senza la password il backup non si legge**: conservarla fuori dal PC.

Da riga di comando: `CachyWin-Backup.ps1 -SetupImage | -RunImage | -RecoveryMedia [-Out file.iso] | -SetupFiles [-Destination cartella] |
-RunFiles | -RestoreFiles -To cartella [-Snapshot id] | -Status`.

Kopia copia il profilo utente ed esclude cio' che si rigenera: `AppData\Local`, cache, `node_modules`, `.venv`, `target` di cargo,
registry di cargo/npm/nuget, `*.vhdx`, OneDrive. I file aperti vengono letti tramite VSS. Conserva 10 copie recenti, 14 giornaliere,
8 settimanali, 12 mensili, 2 annuali. **Dischi WSL e macchine virtuali sono esclusi**: li copre solo l'immagine.

## Ripristinare il PC da zero

1. Collegare il disco del backup e avviare dalla chiavetta di ripristino.
2. **Bare Metal Recovery**. La copia piu' recente sui dischi locali viene trovata da sola; per un NAS: *Network storage*.
3. Scegliere la data, poi *Entire computer* (o *System volumes only* se i dischi dati sono sani).
4. Controllare il riepilogo: **i volumi elencati vengono sovrascritti**. *Restore*.
5. Alla fine togliere la chiavetta e riavviare.
6. Se nel frattempo sono cambiati dei documenti, recuperare le versioni piu' recenti con Kopia.

## Recuperare un file

- **KopiaUI**: Snapshots -> data -> file -> Download/Restore. Oppure `-RestoreFiles -To C:\Recupero`: tutto in una cartella nuova,
  senza mai sovrascrivere gli originali.
- Da un PC nuovo: installare Kopia, *Connect to repository* con la stessa cartella e la stessa password.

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
- Costo di Veeam: circa 730 MB su disco e 100 MB di RAM (servizio e icona). Kopia non resta in memoria.

## Cosa e' stato provato

Su VM 9002 (UEFI, Secure Boot): ciclo completo con Veeam, dall'immagine su un secondo disco interno al ripristino dalla ISO sullo stesso
disco (4 min 37 s), e copia/ripristino con Kopia, anche di un file aperto. La Recovery ISO della VM **non aveva la rete** (driver VirtIO):
su un PC controllarlo prima di affidarsi a un NAS. **Non provati**: NAS con credenziali, disco vuoto, hardware diverso, chiavetta USB,
BitLocker, UrBackup e Hasleo.

## Perche' questi strumenti

| Strumento | Esito |
|---|---|
| **Veeam Agent Free** | scelto: ripristino bare-metal completo, anche su hardware diverso, gratis e senza account |
| **UrBackup** (AGPL) | nell'App Store come alternativa open source: richiede un server (NAS, Proxmox o Windows) |
| **Hasleo Free** | nell'App Store come opzione semplice, non consigliata: ripristino su hardware diverso solo a pagamento |
| Veeam Backup & Replication CE | solo per chi gestisce piu' macchine da un server: troppo pesante per un PC |
| Macrium, AOMEI, EaseUS, backup immagine di Windows | esclusi: niente piu' edizione gratuita adeguata, funzioni bloccate o abbandonato da Microsoft |
| **Kopia** (Apache-2.0) | scelto: cifrato, deduplicato, legge i file aperti, un solo eseguibile |
| restic + Backrest | equivalente, comodo se si vuole un'interfaccia web sul server; non incluso per non avere due strumenti uguali |
