# Sincronizzare

Obsidian funziona senza rete e senza account. Per avere le stesse note su telefono, NAS o un altro PC c'è **Syncthing**, già
installato ma spento.

1. Orbit, *Avvio e servizi*: accendi Syncthing. La sua pagina è `http://127.0.0.1:8384`.
2. Aggiungi l'altro dispositivo con il suo codice e condividi questa cartella.
3. Il file `.stignore` di questa cartella lascia fuori la disposizione delle finestre, che è diversa su ogni dispositivo.

Syncthing **sincronizza, non fa copie di sicurezza**: una nota cancellata qui sparisce anche altrove. Per le copie c'è Orbit, *Backup*.

Torna a [[Benvenuto]].
