# Scheda video e Vulkan

Vulkan serve a Upscayl e a molti giochi. Orbit, *GPU e Vulkan*, dice se c'è, quale scheda lo offre e prova Upscayl davvero.

## Cosa succede da solo

`CachyWin-GpuVulkan.ps1 -Setup` gira al primo avvio, ogni settimana e dopo gli aggiornamenti di Windows:

1. Se manca `vulkan-1.dll`, mette quello di LunarG. Uno già presente non si tocca.
2. Chiede a Vulkan quali dispositivi vede. Il registro non basta: i driver recenti non si annunciano in `Khronos\Vulkan\Drivers`.
3. Se nessuna scheda ha Vulkan, attiva **lavapipe** (Mesa), che lo calcola con il processore. Appena arriva un driver vero, lo spegne.

lavapipe fa funzionare i programmi, non li rende veloci.

| Prova | Risultato |
| --- | --- |
| VM senza GPU, 64x48 -> 256x192 con Upscayl | 12,4 s |
| VM senza GPU, 96x64 -> 384x256 con Upscayl | 15,1 s |
| HP 255 G8, AMD Radeon 1002:164C, driver del 2021-12-07 | Vulkan 1.2 già presente. Upscayl non provato qui |

## Programmi grafici sulla scheda più potente

Sui PC con due schede video, Windows può mettere un programma su quella integrata. Dalla v44 il primo avvio imposta *Prestazioni elevate*
(`HKCU\Software\Microsoft\DirectX\UserGpuPreferences`, `GpuPreference=2;`) per WezTerm, Zed, Helium, Smooth, Screenbox, Upscayl, Oculante,
PDFgear, RustyFiles, Filee, LosslessCut, Obsidian, RustDesk e Orbit, se installati.

- Vale per l'utente che lo esegue e dal prossimo avvio di ogni programma. Una scelta già fatta in *Impostazioni, Schermo, Grafica* resta.
- Con una scheda sola non cambia nulla. Su un portatile con due consuma più batteria: si spegne da Orbit, *Ottimizzazioni*.
- La preferenza riguarda DirectX. Vulkan e OpenGL scelgono la scheda con le regole del driver.
- Su VM 9002: 15 programmi su 15 impostati, poi tolti. **Non provato** su un PC con due schede.
- Chi aggiorna da una v43 la accende da Orbit: la manutenzione gira come SYSTEM e non può farlo per l'utente.

## Comandi

```powershell
.\CachyWin-GpuVulkan.ps1                     # stato
.\CachyWin-GpuVulkan.ps1 -Fallback auto      # auto, on, off
.\CachyWin-GpuVulkan.ps1 -Preference on      # on, off: scheda più potente per i programmi grafici
.\CachyWin-GpuVulkan.ps1 -TestUpscale        # ingrandisce un'immagine piccola
.\CachyWin-GpuVulkan.ps1 -FindDriver         # driver video in Windows Update; -InstallDriver lo installa
.\CachyWin-GpuVulkan.ps1 -OpenDriver         # pagina ufficiale AMD, NVIDIA o Intel
```

**Nessun driver si installa da solo.** La ricerca in Windows Update non è stata provata su un PC con un driver da aggiornare.

Lo stato è in `C:\ProgramData\CachyWin\gpu-last.json`; `vulkaninfo.exe` è in `C:\Program Files\Vulkan\runtime`.
