# Giochi (CachyWin)

CachyWin punta alla reattività senza rompere l'anti-cheat né Windows. La pagina **Giochi** di Orbit
raccoglie solo le impostazioni *sicure*: niente tweak ciechi che fanno guadagnare qualche fotogramma al
prezzo della stabilità o della compatibilità online.

## Cosa fa la pagina Giochi di Orbit

| Voce | Chiave | Predefinito | Note |
|------|--------|-------------|------|
| **Modalità gioco** | `HKCU\Software\Microsoft\GameBar\AutoGameModeEnabled` | Attiva | Windows dà priorità al gioco in primo piano, sospende aggiornamenti/notifiche. |
| **Registrazione in background** | `HKCU\System\GameConfigStore\GameDVR_Enabled`, `HKCU\…\GameDVR\AppCaptureEnabled`, `HKLM\SOFTWARE\Policies\Microsoft\Windows\GameDVR\AllowGameDVR` | Spenta | Toglie la cattura continua (Game DVR): un po' di CPU/GPU in meno. La cattura manuale resta. |
| **Scheda più potente ai programmi grafici** | `HKCU\Software\Microsoft\DirectX\UserGpuPreferences` | — | Stessa voce della pagina GPU/Ottimizzazioni (`gpupref`). Utile solo con due schede. |
| **Pianificazione GPU hardware (HAGS)** | `HKLM\…\GraphicsDrivers\HwSchMode` | Attiva | Raccolta qui per comodità (anche in Ottimizzazioni). Dopo il riavvio. |
| **Piani video sovrapposti (MPO)** | `HKLM\…\Dwm\OverlayTestMode` | Attiva | Da spegnere solo se lo schermo scatta/sfarfalla. |

Ogni voce si annulla (pulsante **Predefinito** o **Annulla** in basso).

## Cosa CachyWin NON tocca (di proposito)

- **Integrità della memoria (HVCI/VBS)**: resta attivabile; non lo spegniamo per i giochi. Spegnerlo
  rischia BSOD con alcuni driver e problemi con parte degli anti-cheat.
- **Timer del kernel** (`bcdedit useplatformclock/disabledynamictick`): nessun effetto misurato sicuro,
  rischio di regressioni di latenza/stabilità.
- **TCP e offload di rete**, **mitigazioni Spectre/Meltdown**: non si toccano.

## Launcher

- **Heronite** (Rust, open source — Steam/Epic/GOG/Game Pass): consigliato, **non incluso nella ISO**.
  Si scarica e si aggiorna da **UniGetUI** (o dalla pagina Giochi di Orbit → *Apri UniGetUI*). Quando il
  pacchetto con hash verificato sarà disponibile nel catalogo offline, l'updater firmato potrà gestirlo.
- **App Xbox / Game Pass**: non inclusa (richiede account Microsoft e Microsoft Store, qui assente). La
  versione «Xbox PC in Rust» è una preview Insider senza installer offline pubblico: non la includiamo.
  I giochi del Game Pass si avviano da Heronite o dall'app Xbox installata a parte dall'utente.
- **Librerie runtime** (Visual C++ Redistributable, DirectX legacy): si installano da UniGetUI
  (`Microsoft.VCRedist…`, `Microsoft.DirectX`).

## GPU e decodifica hardware

I programmi grafici (Smooth, WezTerm, Zed, Helium, Screenbox, Upscayl…) ricevono la **preferenza GPU
«Prestazioni elevate»** dal primo avvio (`CachyWin-GpuVulkan.ps1 -Preference on`, vedi `docs/GPU_VULKAN.md`).
Per Vulkan e l'aggiornamento guidato dei driver, vedi la pagina **GPU e Vulkan** di Orbit.

## Da provare su PC reale (p29 / proprietario)

- Game Mode e Game DVR off su un gioco vero; misura FPS/1% low prima e dopo (atteso: piccolo guadagno da DVR off).
- HAGS/MPO su GPU reale (HP 255 G8 AMD): verifica che non compaiano scatti/sfarfallii.
- Anti-cheat (EAC/BattlEye) con HVCI **attivo**: deve restare compatibile.
