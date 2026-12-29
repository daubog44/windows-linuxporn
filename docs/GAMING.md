# Giochi (CachyWin)

CachyWin punta alla reattività senza rompere l'anti-cheat né Windows. Le ottimizzazioni per i giochi sono
**statiche e sempre attive**: applicate all'installazione e riasserite dal self-heal, senza alcun interruttore,
senza watcher e **senza una pagina «Game Mode»** in Orbit. Niente tweak ciechi che fanno guadagnare qualche
fotogramma al prezzo della stabilità o della compatibilità online.

## Ottimizzazioni gaming statiche (sempre attive)

Applicate da `V36-AutoSetup.ps1` al primo avvio; le chiavi di macchina sono riasserite da
`CachyWin-SelfHeal.ps1` dopo gli aggiornamenti di Windows.

| Impostazione | Chiave | Valore |
|------|--------|--------|
| Modalità gioco di Windows | `HKCU\Software\Microsoft\GameBar\AutoGameModeEnabled` / `AllowAutoGameMode` | 1 (sempre) |
| Cattura in background (Game DVR) off | `HKCU\System\GameConfigStore\GameDVR_Enabled`, `HKCU\…\GameDVR\AppCaptureEnabled`, `HKLM\SOFTWARE\Policies\Microsoft\Windows\GameDVR\AllowGameDVR` | 0 |
| Reattività di sistema | `HKLM\…\Multimedia\SystemProfile\SystemResponsiveness` | 10 |
| Throttling di rete off | `HKLM\…\Multimedia\SystemProfile\NetworkThrottlingIndex` | 0xffffffff |
| Priorità GPU/CPU dei giochi | `HKLM\…\Multimedia\SystemProfile\Tasks\Games` | GPU 8, Priority 6, High |
| Scheduler, timer, power throttling, ecc. | vedi `docs/BASELINE_VS_STANDARD.md` | statici |

Le voci regolabili che restano in Orbit stanno in **Ottimizzazioni** (e nella pagina **GPU e Vulkan**):
preferenza GPU «Prestazioni elevate» (`gpupref`), Pianificazione GPU hardware (**HAGS**), Piani video
sovrapposti (**MPO**). Si annullano dal pulsante *Predefinito/Annulla*.

## Cosa CachyWin NON tocca (di proposito)

- **Integrità della memoria (HVCI/VBS)**: VBS/HVCI sono già off nell'immagine per prestazioni; non aggiungiamo
  altri interruttori «per i giochi». (Nota sicurezza: su PC con dati importanti valutare di riattivarli.)
- **Timer del kernel** oltre a quelli già impostati (`disabledynamictick`), **TCP/offload di rete**,
  **mitigazioni Spectre/Meltdown**: non si toccano per guadagnare fotogrammi.

## Launcher: Heronite (incluso)

- **Heronite** (Rust/GPUI, GPL-3.0 — Steam/Epic/GOG/Xbox-Game Pass): **unica app gaming, inclusa offline**
  nella ISO e installata al primo avvio. Installer Inno per-utente in `%LOCALAPPDATA%\Programs\Heronite`
  (SHA-256 dal `SHA256SUMS` ufficiale del release v2.5.0). Si apre dal **menu Start** e dal **pin della barra
  Smooth**; si aggiorna con l'updater firmato / UniGetUI. Niente Xbox/Steam opzionali.
- **App Xbox / Game Pass**: non inclusa (richiede account Microsoft e Microsoft Store, qui assente). I giochi
  del Game Pass si avviano da Heronite o dall'app Xbox installata a parte dall'utente.
- **Librerie runtime** (Visual C++ Redistributable, DirectX legacy): da UniGetUI (`Microsoft.VCRedist…`,
  `Microsoft.DirectX`), se un gioco le richiede.

## GPU e decodifica hardware

I programmi grafici (Smooth, WezTerm, Zed, Helium, Screenbox, Upscayl, Heronite…) ricevono la **preferenza GPU
«Prestazioni elevate»** dal primo avvio (`CachyWin-GpuVulkan.ps1 -Preference on`, vedi `docs/GPU_VULKAN.md`).
Per Vulkan e l'aggiornamento guidato dei driver, vedi la pagina **GPU e Vulkan** di Orbit.

## Da provare su PC reale (VM 9002 / proprietario)

- Avvio di Heronite dal pin Smooth e dal menu Start; libreria giochi.
- Game DVR off su un gioco vero; misura FPS/1% low (atteso: piccolo guadagno).
- HAGS/MPO su GPU reale (HP 255 G8 AMD): verifica che non compaiano scatti/sfarfallii.
- Anti-cheat (EAC/BattlEye): deve restare compatibile.
