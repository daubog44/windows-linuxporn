# Scheda video e Vulkan

Vulkan serve a Upscayl e a molti giochi. Orbit, *Scheda video*, dice se c'è, quale scheda lo offre e prova Upscayl davvero.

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

## Comandi

```powershell
.\CachyWin-GpuVulkan.ps1                     # stato
.\CachyWin-GpuVulkan.ps1 -Fallback auto      # auto, on, off
.\CachyWin-GpuVulkan.ps1 -TestUpscale        # ingrandisce un'immagine piccola
.\CachyWin-GpuVulkan.ps1 -FindDriver         # driver video in Windows Update; -InstallDriver lo installa
.\CachyWin-GpuVulkan.ps1 -OpenDriver         # pagina ufficiale AMD, NVIDIA o Intel
```

**Nessun driver si installa da solo.** La ricerca in Windows Update non è stata provata su un PC con un driver da aggiornare.

Lo stato è in `C:\ProgramData\CachyWin\gpu-last.json`; `vulkaninfo.exe` è in `C:\Program Files\Vulkan\runtime`.
