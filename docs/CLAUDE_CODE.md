# Claude Code

Installato nella ISO, senza rete, in `C:\Program Files\ClaudeCode\claude.exe` (2.1.358, SHA-256 nel catalogo, firma di Anthropic).
**Nessun accesso è incluso**: serve un account Claude a pagamento o una chiave della Console.

## Primo avvio

1. Menu Start, **Claude Code**: si apre in WezTerm nella cartella Dev. In un terminale qualsiasi basta `claude`.
2. Segui l'accesso nel browser. Le credenziali restano in `%USERPROFILE%\.claude`, fuori da backup dei dotfiles e ISO.
3. Controlla con `claude doctor`. È normale che segnali che non si trova in `~/.local/bin`: qui lo installa e lo aggiorna Orbit.

| Comando | A cosa serve |
| --- | --- |
| `/usage` | quanto resta del piano |
| `/context` | cosa occupa la memoria della conversazione |
| `/model` | cambia modello |
| `/output-style` | `Conciso`: risposte più brevi. Spento finché non lo scegli |
| `/clear` | ricomincia: è il modo più efficace di risparmiare quando cambi argomento |
| `/batch` | divide un lavoro grande e ripetitivo fra molti agenti paralleli (5-30, ognuno nel suo worktree). Consuma molto |

## Cosa è già configurato

In `%USERPROFILE%\.claude`, solo se non avevi già impostazioni tue:

- `settings.json`
  - aggiornamenti interni spenti: la versione arriva da Orbit, *Aggiornamenti*, con lo SHA-256 verificato
  - traffico non essenziale spento
  - i sotto-agenti usano `sonnet`, più economico. **Il modello principale non è impostato**: resta quello del tuo account
  - `git status`, `diff`, `log` e `show` non chiedono conferma; `.env` e `~/.ssh` non si leggono
- `CLAUDE.md`: poche righe, perché si paga a ogni messaggio
- quattro plugin ufficiali, senza rete: `frontend-design`, `code-simplifier`, `commit-commands`, `feature-dev`. A riposo costano fra 47 e
  194 token l'uno (non misurato per `commit-commands`)

## RTK

`rtk` accorcia l'output dei comandi prima che Claude lo legga. Un hook trasforma da solo `git status` in `rtk git status`; se RTK non
riconosce il comando, passa com'è. Statistiche raccolte solo sul PC, telemetria spenta.

Misure su questo repository (byte dell'output):

| Comando | Normale | Con RTK |
| --- | --- | --- |
| `git log -20` | 10643 | 5029 |
| `git status` | 228 | 29 |
| `ls -la docs` | 1786 | 704 |

`rtk gain` mostra il risparmio accumulato. Quanto si risparmia in una sessione intera **non è stato misurato**: serve un accesso.
Per spegnerlo, togli il blocco `hooks` da `settings.json`. Il servizio `rtk-proxy` non è attivo.

## Scelte

- **Code mode della comunità**: valutati claude-codemode, claude-code-accelerator e claude-supertool. Pochi utenti, fermi o senza licenza
  chiara: nessuno incluso. `/batch` è ufficiale e copre lo stesso bisogno.
- **Nessun server MCP** di serie: ognuno occupa contesto e un processo.

## Se qualcosa non va

- `claude` non trovato: apri un terminale nuovo; se manca davvero, Orbit, *Aggiornamenti*, **Ripristina**.
- Tornare alla configurazione di partenza: `CachyWin-Dotfiles.ps1 -Apply -Only claude` (prima salva la tua).

Rust non è incluso: Orbit, *Sviluppo*, **Installa Rust** lo mette con rustup. `sccache` c'è già ed è impostato in `~\.cargo\config.toml`.
GitHub: `gh auth login`.
