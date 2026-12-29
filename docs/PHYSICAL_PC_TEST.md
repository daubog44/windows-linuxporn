# Prova su PC reale (v46)

La VM non ha una scheda video, più monitor, Bluetooth o una stampante. Questa lista copre ciò che resta da provare su un PC vero
(riferimento: HP 255 G8, iGPU AMD, 8 GB, Win11 IoT LTSC 26100).
Prima di iniziare: backup fatto e chiavetta di ripristino pronta. **L'installazione cancella il disco scelto.**

## Subito dopo l'installazione

| Cosa | Come | Atteso |
| --- | --- | --- |
| Controllo generale | da amministratore: `orbit --verify` | FAIL=0 (versione **0.47**) |
| Dispositivi | `devmgmt.msc` | nessun triangolo giallo |
| Vulkan | Orbit, *GPU e Vulkan*, prova Upscayl | il nome della scheda, non `llvmpipe` |
| Driver video | Orbit, *GPU e Vulkan*, Apri Windows Update | Windows propone o installa il driver della scheda |
| **Intel VMD (test aperto)** | portatile Intel 11a gen. o successiva, VMD attivo nel BIOS | Setup vede il disco, primo avvio, WinRE, aggiornamento cumulativo. In VM non si puo' provare |
| Windows Update | Impostazioni, cerca aggiornamenti | si installano, il PC riparte con la barra Smooth |
| RAM a riposo | Orbit, *Home*, dopo qualche minuto di idle | < 1 GB |

## Uso normale

- Più monitor: Win+P con ogni voce, barra e sfondo su ogni schermo, scala al 125% e al 150%.
- Sospensione e ripresa, coperchio, batteria, luminosità, tasti volume.
- Wi-Fi, Bluetooth (cuffie comprese), webcam, microfono, stampante, cartella SMB.
- Un gioco con anti-cheat e uno Vulkan.
- `wsl`, poi `docker run --rm hello-world`. Dopo un po' di inattività `wsl -l -v` deve dire *Stopped*.
- WezTerm e Zed: aperti con la scheda video vera, senza sfarfallio.

## Novità v46 da verificare

- **Scrivania pulita:** sul desktop solo `Dev` e `Backup` (nessuna scorciatoia app); le app sono nel menu Start e nei pin
  della barra. Stamp/PrintScreen apre la cattura di Smooth.
- **Pin della barra Smooth:** RustyFiles, WezTerm, Zed, Helium, Heronite, Orbit e Impostazioni compaiono nei pin al primo accesso.
- **Heronite** (unica app gaming): Menu Start → *Heronite*, si apre con la GPU vera.
- **Nessuna pagina «Giochi»/«Game Mode» in Orbit:** le ottimizzazioni gaming sono statiche (sempre attive).
- **WSearch (opzionale):** solo se si vuole provare la rimozione componente, da amministratore `CachyWin-WSearch.ps1 -Remove`
  su una macchina sacrificabile, poi verificare Impostazioni/UWP/Start/WU; annullabile con `-Restore` (la parte DISM no).

## Claude Code

Serve un account, quindi sulla VM l'accesso non è stato provato.

1. Menu Start, **Claude Code**, e accesso dal browser.
2. In un repository, chiedere lo stato di git; poi `rtk gain`: il contatore deve salire.
3. Dopo una giornata, annotare il risparmio di `rtk gain`: è la misura che manca in [CLAUDE_CODE.md](CLAUDE_CODE.md).

## Backup

- Recovery Media di Veeam su chiavetta, avvio e lettura del backup dal NAS.
- Ripristino di un file con Backrest.

## Se qualcosa non va

- Barra assente: Ctrl+Maiusc+Esc, nuova attività, `explorer.exe`. Poi, da amministratore, `CachyWin-Smooth.ps1 -Mode hybrid` e nuovo accesso.
- Schermo nero dopo un driver: modalità provvisoria, Gestione dispositivi, *Ripristina driver*.
- Orbit, *Diagnostica*, prepara un rapporto da allegare.
