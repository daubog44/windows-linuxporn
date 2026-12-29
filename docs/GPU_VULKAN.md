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

## Cosa è automatico e cosa no

| | Automatico | A mano |
| --- | --- | --- |
| Loader Vulkan e ripiego software | sì, anche dopo un driver nuovo | `-Fallback` |
| Scheda più potente per i programmi grafici | sì, al primo avvio | Orbit, *Ottimizzazioni* |
| HAGS | acceso; ha effetto solo se scheda e driver lo supportano | Orbit, *Ottimizzazioni* |
| MPO | valore di Windows | Orbit, solo se lo schermo sfarfalla |
| Driver video | sì, da Windows Update | Orbit, *GPU e Vulkan*: Apri Windows Update, Sito del produttore |

## Accelerazione nei programmi

I contatori `GPU Engine` di Windows dicono quali programmi usano davvero la scheda. HP 255 G8, Radeon 1002:164C, driver 30.0.13044.0 del
2021-12-07, 27 dicembre 2026:

| Programma | Motori usati |
| --- | --- |
| Helium | 3D, copia, decodifica video |
| Zed | 3D |

Da provare su un PC vero: WezTerm, Smooth, Screenbox, Upscayl, Obsidian, RustyFiles, un PC con due schede, HAGS e MPO accesi e spenti,
installazione di un driver nuovo. VM 9002 ha solo *Microsoft Basic Display Adapter*: lì HAGS e MPO non si possono misurare.

```powershell
(Get-Counter '\GPU Engine(*)\Running Time').CounterSamples | ? CookedValue -gt 0 | % {
  if ($_.InstanceName -match 'pid_(\d+).*engtype_(.+)$') { "$((Get-Process -Id $Matches[1] -EA 0).ProcessName) $($Matches[2])" } } | sort -Unique
```

## Comandi

```powershell
.\CachyWin-GpuVulkan.ps1                     # stato
.\CachyWin-GpuVulkan.ps1 -Fallback auto      # auto, on, off
.\CachyWin-GpuVulkan.ps1 -Preference on      # on, off: scheda più potente per i programmi grafici
.\CachyWin-GpuVulkan.ps1 -TestUpscale        # ingrandisce un'immagine piccola
.\CachyWin-GpuVulkan.ps1 -OpenDriver         # pagina ufficiale: OEM HP sui PC HP, altrimenti AMD/NVIDIA/Intel
```

## Driver video (v47)

Li gestisce Windows. Fino alla v46 CachyWin li escludeva da Windows Update e aveva comandi propri per cercarli, installarli e
ripristinarli: era un doppione ed è stato tolto.

- **Aggiornamento**: Windows Update, anche in automatico. Versioni facoltative in *Aggiornamenti facoltativi*.
- **Ritorno al precedente**: *Gestione dispositivi*, scheda video, *Driver*, *Ripristina driver*.
- **Versioni più nuove**: *Sito del produttore* in Orbit (HP SoftPaq sui PC HP, altrimenti AMD, NVIDIA o Intel).
- `CachyWin-GpuVulkan.ps1` rileva la scheda e il suo driver, controlla Vulkan e gestisce il ripiego software. Loader e lavapipe si
  attivano solo se i file corrispondono agli SHA-256 del catalogo (`pinned`): o tutti, o niente.

L'arrivo di un driver video da Windows Update non è ancora stato provato su un PC con questa configurazione.

Lo stato è in `C:\ProgramData\CachyWin\gpu-last.json`; `vulkaninfo.exe` è in `C:\Program Files\Vulkan\runtime`.
