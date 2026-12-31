# Aggiornamenti di CachyWin (v43)

Orbit scarica e applica da solo le versioni nuove dei componenti CachyWin, senza reinstallare la ISO.
Non sostituisce Windows Update e **non tocca mai la parte licenza/OEM**: ogni percorso che le somiglia viene rifiutato
sia da chi pubblica (`update-publish.sh`) sia da chi installa (`src/update.rs`).

## Uso

Orbit: pagina **Aggiornamenti** (Controlla, Applica, Annulla l'ultimo). La pagina iniziale mostra se c'e' qualcosa in attesa.

```
orbit --check-updates                 0 = aggiornato, 10 = aggiornamenti disponibili, 1 = errore, 2 = uso errato
orbit --apply-updates [--dry-run] [--repair]
orbit --rollback-updates
orbit --set-updates --auto-apply on|off --channel stable|beta --source URL|cartella|default
orbit --install-update-task
```
Opzioni comuni: `--json`, `--out file`, `--channel`, `--source`. L'exe non ha una console: negli script usare `--out`.
Applicare e annullare richiedono l'amministratore. `--repair` ripristina anche i file modificati a mano; senza, vengono solo segnalati.

Il task `CachyWin-UpdateCheck` (SYSTEM, mercoledi' 12:30 + fino a 2 h casuali) **controlla soltanto**. Applica da solo
unicamente con `--set-updates --auto-apply on`. Lo registrano il finalizer, il self-heal e l'updater stesso se manca.

## Come funziona

1. Scarica `update-manifest.json` e `.sig` (canale `stable`: release GitHub `updates-stable` di `daubog44/windows-linuxporn`;
   oppure un altro URL o una cartella, per uso offline). Le ISO fino alla v43 incorporavano il repo di compatibilita'
   `daubog44/CachyWin`, dove la stessa release `updates-stable` viene ripubblicata: quelle installazioni continuano ad
   aggiornarsi senza modifiche.
2. Verifica la firma **Ed25519** con la chiave pubblica compilata nell'exe, e che `sequence` non sia piu' vecchio dell'ultimo visto.
3. Scarica i componenti in `C:\ProgramData\CachyWin\updates\staging`, controlla dimensione e SHA256 dell'archivio e di ogni file.
   Se qualcosa non torna si ferma: nessun file installato e' stato toccato.
4. Copia i file attuali in `updates\backup\<id>` (restano gli ultimi 2), scrive il diario, poi sostituisce con rename atomici
   (anche l'exe in esecuzione). Se una sostituzione fallisce rimette tutto com'era.
5. Riavvia l'Optimizer o riapplica le policy LGPO quando sono cambiate, anche nel rollback.

Se il PC si spegne a meta', il diario resta su `applying`: la volta dopo l'updater chiede `--rollback-updates`.

| File in `C:\ProgramData\CachyWin\updates` | Contenuto |
|---|---|
| `updates-last.json` | ultimo controllo, ultima applicazione, versioni installate |
| `update-config.json` | canale, origine, `autoApply` |
| `updates.log` | registro |

La cartella e' scrivibile solo da SYSTEM e Administrators.

## Componenti

L'indice e' `scripts/update-components.json`: Orbit, la sua copia
`cachywin-control.exe` (stesso file, per collegamenti e script vecchi), Shell, Optimizer, script, modelli di configurazione, temi e sfondi,
policy, catalogo dei programmi inclusi.
I driver non ci sono perche' il payload non ne contiene di versionati: basta aggiungere un componente `zip`.
Tipi come `msi` vengono solo mostrati, mai eseguiti.

`iso/assets/windows/components.json` descrive cio' che la ISO installa (versioni e hash). E' generato: dopo ogni modifica a
`iso/assets/windows` o agli exe eseguire `scripts/update-publish.sh index`; la build si ferma se non e' aggiornato.

## Helium

Dalla v48 il componente `cachywin-helium` porta il programma di avvio; script, estensione e catalogo dei canali (`helium-channel.json`) viaggiano con gli altri
file di CachyWin. La build ufficiale si aggiorna da sola; il canale `cachy` si aggiorna con `CachyWin-Helium.ps1 -Update`. Tutto in
[HELIUM_BUILD.md](HELIUM_BUILD.md).

## App e Smooth

Le app non passano dal manifest: ci passa il **catalogo firmato** (`appstore-catalog.json`), con versione, indirizzo ufficiale, dimensione e
SHA-256 di ognuna, Smooth compreso. Quando il catalogo cambia, Orbit mostra le app da aggiornare; l'installazione rifiuta un file diverso.

```
CachyWin-AppStore.ps1 -List                     stato di ogni app
CachyWin-AppStore.ps1 -Install <id>             installa o aggiorna una sola app
CachyWin-AppStore.ps1 -Update                   aggiorna quelle installate
CachyWin-AppStore.ps1 -Restore                  riscarica i programmi inclusi che mancano
CachyWin-AppStore.ps1 -Setup -From <cartella>   installazione offline (primo accesso)
```

## Da v41 a v42

L'updater della v41 installa Orbit, gli script, i temi e il catalogo nuovi. **Non** cambia la barra e non installa le app: si fanno da Orbit,
*Aggiornamenti* (Smooth, poi le altre) e poi *Barra e scrivania*. I file di configurazione mai modificati si rinnovano, gli altri restano.

## Da v42 a v43

L'updater installa Orbit, la shell, gli script, i temi e il catalogo. Poi Orbit, *Aggiornamenti*, **Ripristina** scarica i programmi nuovi (Claude
Code, RTK, gh, Vulkan). Il task che spegne WSL e il ripiego Vulkan si attivano alla prima manutenzione settimanale.

## Pubblicare

Sull'host, dopo aver alzato la versione (`Cargo.toml` per gli exe, `payloadVersion` per il resto):

```
scripts/update-publish.sh index                          # poi commit
scripts/update-publish.sh build   --notes "Cosa cambia"  # prepara, firma e ricontrolla in /root/cachywin-updates/stable
scripts/update-publish.sh publish --notes "Cosa cambia"  # build + upload; senza credenziali gh stampa i comandi
```

**Chiave di firma**: `/root/cachywin-keys/update_ed25519.pem` sull'host (0600), copia sul PC di sviluppo in
`%USERPROFILE%\.cachywin-keys\`. Mai nel repository ne' nella ISO. Chi la possiede puo' far eseguire codice come SYSTEM su
tutte le installazioni: conservarne una copia offline. Se si perde, serve un nuovo exe con una nuova chiave pubblica (`PUBLIC_KEY`),
installato a mano o con la ISO successiva.

## Stato

Provato su VM 9002 da cartella e da URL HTTP (v41). Nella v42, da cartella firmata: controllo, prova a vuoto, applicazione, annullamento,
`--repair` di uno script manomesso, rifiuto di una firma alterata, e passaggio da `cachywin-control.exe` 0.42.0 a Orbit 0.43.0.
 **La release GitHub non esiste ancora**: finche' non viene
pubblicata il controllo risponde con un errore 404 (exit 1) e non cambia nulla. Le installazioni v40 non hanno l'updater:
per loro serve copiare a mano `orbit.exe`, oppure reinstallare.
