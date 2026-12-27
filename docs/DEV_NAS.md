# Cartella Dev e NAS

Il desktop ha un collegamento **Dev**. All'inizio punta a `%USERPROFILE%\Dev`, sul disco del PC. Si può spostare su un altro disco o su un
NAS senza cambiare abitudini:

- Orbit, pagina *Sviluppo*, **Collega Dev al NAS**: scrivere un percorso completo e confermare;
- oppure `orbit --dev-link \\nas\dev`, `orbit --dev-link D:\dev`, e `orbit --dev-link local` per tornare indietro.

Cambia solo il collegamento: nessun file viene copiato o cancellato. Nella ISO non c'è alcun indirizzo di NAS.

## Il NAS come copia principale

| Cosa | Dove sta l'originale | Sul PC |
| --- | --- | --- |
| Codice | repository git sul NAS (Forgejo o un repository `--bare` in una cartella) | copia di lavoro, con `git push` a fine lavoro |
| Codice, un solo PC | volume iSCSI | niente: si lavora sul volume |
| Note di Obsidian | cartella condivisa del NAS ([NOTES.md](NOTES.md)) | niente: il vault si apre da lì |
| Compilazioni, pacchetti scaricati | si rigenerano | disco locale |

Per il codice è meglio git di una cartella SMB aperta direttamente: funziona anche senza rete e conserva la storia.
Il NAS diventa l'unico originale, quindi **va copiato altrove**.

```powershell
git init --bare \\nas.local\dev\progetto.git          # una volta sola
git remote add nas \\nas.local\dev\progetto.git; git push -u nas main
```

Se git risponde `dubious ownership`, seguire il comando `safe.directory` che propone, solo per quella cartella.

## Quale collegamento scegliere

| | SMB (`\\nas\dev`) | iSCSI (il NAS appare come un disco) |
| --- | --- | --- |
| Usato da | più PC insieme | un solo PC alla volta |
| Molti file piccoli (git, `node_modules`) | lento | quasi come un disco locale |
| Compilazioni, file osservati in tempo reale | spesso problemi | bene |
| Backup sul NAS | file per file | l'intero volume |

Per sviluppare da un solo PC: iSCSI. Per condividere: SMB, con le parti pesanti sul disco locale (sotto).

## iSCSI

Creare sul NAS un target e un LUN con autenticazione CHAP, poi in PowerShell come amministratore:

```powershell
Set-Service MSiSCSI -StartupType Automatic; Start-Service MSiSCSI
New-IscsiTargetPortal -TargetPortalAddress nas.local
Get-IscsiTarget                                   # copiare il NodeAddress
$c = Get-Credential                               # utente e password CHAP
Connect-IscsiTarget -NodeAddress <NodeAddress> -AuthenticationType ONEWAYCHAP -ChapUsername $c.UserName `
  -ChapSecret $c.GetNetworkCredential().Password -IsPersistent $true
```

Solo la prima volta, inizializzare il disco nuovo da *Gestione disco*, controllando bene la dimensione: l'operazione lo cancella.
Poi `orbit --dev-link E:\dev`. Mai lo stesso LUN da due PC insieme: i dati si rovinano.

## SMB

```powershell
cmdkey /add:nas.local /user:nome /pass      # chiede la password e la salva nel Gestore credenziali
orbit --dev-link \\nas.local\dev
```

Non scrivere la password negli script.

## Tenere in locale ciò che si rigenera

Compilazioni e pacchetti scaricati sono milioni di file piccoli: tenerli sul disco del PC.

```powershell
[Environment]::SetEnvironmentVariable('CARGO_TARGET_DIR', "$env:LOCALAPPDATA\cargo-target", 'User')
npm config set cache "$env:LOCALAPPDATA\npm-cache"
```

- `node_modules` non si può spostare con una variabile. Tenere il progetto Node in locale e sul NAS il repository git, oppure usare iSCSI.
- Progetti Linux: nel disco di WSL (`~/progetti`), non sotto `/mnt`.

## Esempio: un NAS con ZimaOS

I nomi sono d'esempio.

- **Condivisione**: in *Files* creare la cartella `dev`, condividerla, creare un utente dedicato.
- **iSCSI**: se la versione installata non lo offre fra le impostazioni, usare SMB oppure un contenitore che pubblichi un target.
- **Servizi utili per chi sviluppa**, come app Docker, ognuno con i dati in una cartella del NAS compresa nei backup:
  - **Forgejo**: repository git. `git remote add nas http://nas.local:3000/utente/progetto.git`;
  - **Watchtower**: aggiorna da solo i contenitori. Meglio in modalità di solo avviso, per non trovarsi una versione nuova a sorpresa;
  - **Syncthing**, solo se serve anche al telefono: gira sul NAS, la ISO non ha un client. Mai sincronizzare la cartella `.git` di un progetto aperto su due PC.
- **Backup**: la cartella Dev sul NAS non rientra nel backup del PC. Farne una copia altrove.

## Provato

Su VM 9002: collegamento locale, percorso assoluto, percorso non valido (rifiutato). **Non provati** un NAS vero, iSCSI e i comandi per ZimaOS.
