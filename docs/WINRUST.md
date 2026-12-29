# WinRust (v46)

Dalla v42 la barra è Smooth ([SHELL.md](SHELL.md)). Di WinRust 0.8.9 restano sei componenti:

| Componente | Uso | Cartella in `C:\Program Files` |
| --- | --- | --- |
| rust-search | Alt+Spazio e Win+R: file (indice NTFS) e comandi | `rs-search` |
| wintools | **Blocco note**, predefinito per i file di testo; Alt+N | `wintools` |
| rust-settings | impostazioni rapide di sistema | `rust-settings` |
| wiztree | spazio su disco | `winrust-disk` |
| debloat, purge | rimozione di componenti e disinstallazione completa di programmi, solo a mano | `debloat`, `purge` |

Non si installano: `topbar` (la barra è Smooth; nelle immagini fino alla v43 c'era, spenta), `rtaskmgr-win32` (il gestore delle attività è Argus), `rust-shortcuts` (le scorciatoie le danno GlazeWM, Smooth e
`cachywin-shell`), `rust-explorer` (il gestore dei file è RustyFiles e quel componente cambia servizi di Windows).
Dalla **v46** non si installa più `photoview`: era un visualizzatore immagini di riserva, cioè un doppione di
Oculante (il visore predefinito), quindi è stato tolto (niente app di riserva). Un eventuale residuo da immagini
precedenti viene disinstallato da `CachyWin-WinRust.ps1 -Install`.

`C:\Program Files\CachyWin\bin\notepad.exe` è un collegamento fisico a `wintools.exe`: `notepad` funziona da Win+R e dal terminale.

## Installare, togliere, aggiornare

- Primo accesso: `V36-AutoSetup.ps1` esegue `CachyWin-WinRust.ps1 -Install`, offline da `C:\Installers\Apps`.
- `CachyWin-WinRust.ps1 -Remove` (elevato, dalla sessione dell'utente) toglie tutti i componenti.
- L'aggiornamento automatico di WinRust è spento e la manutenzione settimanale lo ricontrolla.
- Versione nuova: confrontare l'hash con `manifest.txt` della release, mettere il file in
  `iso/assets/Installers/Apps/WinRust-<versione>.exe`, aggiornare versione e SHA-256 in `CachyWin-WinRust.ps1` e `iso/verify-v36.sh`.
- Esito: `C:\ProgramData\CachyWin\winrust-last.json`; registro in `C:\ProgramData\plugin-launcher\install.log`.
