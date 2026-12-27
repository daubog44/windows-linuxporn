# Note: Obsidian e Syncthing

Obsidian è installato e apre un vault di esempio in `Documenti\Note`: file Markdown normali, da tenere o cancellare. Funziona senza rete e
senza account.

## Stesse note su più dispositivi

Syncthing è installato ma **spento**. Copia le cartelle direttamente fra i tuoi dispositivi, senza un servizio in mezzo.

1. Orbit, *Avvio e servizi*, accendi **Syncthing**. La pagina è `http://127.0.0.1:8384`, visibile solo da questo PC.
2. Sull'altro dispositivo installa Syncthing (telefono, PC o NAS).
3. *Aggiungi dispositivo* su uno dei due, con il codice dell'altro (Azioni, Mostra ID). Conferma sull'altro.
4. *Aggiungi cartella*: `%USERPROFILE%\Documents\Note`, poi scheda *Condivisione*.

Il file `.stignore` del vault esclude la disposizione delle finestre, che cambia da un dispositivo all'altro.

**Con un NAS** (ZimaOS, Synology, TrueNAS e simili): installa Syncthing dal suo negozio di app, poi segui i passi sopra. Il NAS resta sempre
acceso, quindi telefono e PC si aggiornano anche se non sono accesi insieme. Nella ISO non ci sono indirizzi, codici o cartelle di rete.

## Da sapere

- Sincronizzare **non è fare una copia di sicurezza**: ciò che cancelli sparisce ovunque. Per le copie: Orbit, *Backup* ([BACKUP.md](BACKUP.md)).
- Se modifichi la stessa nota su due dispositivi scollegati, Syncthing tiene entrambe: cerca i file `sync-conflict`.
- Firewall: porte 22000 e 21027 aperte solo su reti private e di dominio.
- Per spegnerlo: stesso interruttore. Spento non occupa memoria.
