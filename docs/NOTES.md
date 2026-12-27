# Note: Obsidian

Obsidian è installato ma non configurato. Apre un vault di esempio in `Documenti\Note`: file Markdown normali, da tenere o cancellare.
Funziona senza rete e senza account.

## Vault sul NAS

Il NAS tiene l'originale e ogni PC apre la stessa cartella. Nella ISO non ci sono indirizzi, utenti o cartelle: si configura quando serve.

1. Sul NAS creare una cartella condivisa, per esempio `note`, con un utente dedicato. Su ZimaOS: *Files*, poi condividere la cartella.
2. Sul PC salvare l'accesso. La password viene chiesta e resta nel Gestore credenziali:
   `cmdkey /add:nas.local /user:nome /pass`
3. Assegnare una lettera: `net use N: \\nas.local\note /persistent:yes`
4. In Obsidian: *Apri cartella come vault*, poi `N:\`. Per partire dalle note di esempio, copiarle prima lì.

| | Cartella SMB | Volume iSCSI |
| --- | --- | --- |
| PC | più di uno | uno solo |
| Telefono | con un'app che legge SMB, o con Syncthing sul NAS | no |
| Senza rete | il vault non si apre | il vault non si apre |

I comandi per iSCSI sono in [DEV_NAS.md](DEV_NAS.md).

## Da sapere

- Non tenere la stessa nota aperta in modifica su due PC: vince l'ultimo che salva.
- Se due PC hanno schermi diversi, la disposizione delle finestre (`.obsidian/workspace.json`) cambia a ogni apertura. È normale.
- Per avere le note anche senza rete si può installare **Syncthing sul NAS** e sugli altri dispositivi. Non è incluso nella ISO.
- L'originale sul NAS non rientra nel backup del PC: farne una copia altrove ([BACKUP.md](BACKUP.md)).

Questi passi non sono stati provati con un NAS vero.
