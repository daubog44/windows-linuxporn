# LiberNT: cosa ci serve davvero

Esame di `C:\LiberNT` (commit `b0ffcdf1`, clone parziale, dicembre 2026). Lettura mirata di README, `ntos/`, `hal/`, `drivers/`,
`media/`, `image/data`, `submodules/`: non una revisione dei circa 46.000 file. I percorsi sotto sono relativi a quel clone.

## Verdetto

LiberNT e' un **sistema operativo alternativo** derivato da ReactOS, non un insieme di pezzi per Windows. Kernel, HAL e driver non si
possono montare in CachyWin. Ci servono **metodo e idee**; il codice e quasi tutti i dati no.

## Licenza

- LiberNT e' **GPL-3.0**; le parti ereditate sono in gran parte GPL-2.0 o successive (`README.md`, sezione License; `COPYING`).
- Il repository CachyWin **non ha un file LICENSE**. Copiarci file GPL, compresi INF, script e hive `.inf`, porterebbe gli obblighi
  della GPL sull'opera derivata. **Decisione: non copiare file**, riscrivere da documentazione pubblica cio' che serve.
- Mesa mantiene la propria licenza (`submodules/mesa-llvmpipe.md`): si prende da Mesa o da `build-mesa`, come gia' facciamo.
- Nome, logo e grafica sono riservati (`TRADEMARK.md`, `media/LICENSES.md`): niente sfondi o icone.

## Da adottare come idea

| Priorita' | Idea | Dove | In CachyWin |
|---|---|---|---|
| **P1** | Hash fissati per ogni pacchetto e architettura, build ferma se non tornano | `submodules/mesa-llvmpipe-payload.cmake:10-16` | gia' per le app; da v47 anche per i driver (`iso/drivers-pack.json`) |
| **P1** | Pacchetti "tutto o niente": mai componenti presi da versioni diverse | `submodules/mesa-llvmpipe-payload.cmake:5` | da applicare a loader Vulkan + lavapipe |
| **P2** | Rendering software anche per **OpenGL** e Direct3D, non solo Vulkan | `submodules/mesa-llvmpipe.md`, tabella dei driver | valutare Mesa llvmpipe come OpenGL di ripiego nelle VM |
| **P2** | Registrazione del driver OpenGL di sistema (`MSOGL`) | `submodules/mesa-llvmpipe-payload.inf:5-8` | solo come riferimento: su Windows `opengl32` ha regole proprie, meglio la DLL accanto all'app |
| **P2** | Rilevare i runtime Visual C++ per architettura con la chiave `Installed` | `base/setup/libernt/oobeapps.inf:41,53,168` | utile al catalogo app, indispensabile per ARM64 |
| **P3** | DLL ARM64X, usabili da app native e x64 emulate | `submodules/mesa-llvmpipe.md` | solo per un'eventuale ISO ARM64 |
| **P3** | Avvio di rete via HTTP con i driver UEFI di EDK2 | `media/boot/uefi_drivers/` | alternativa futura al WinPE della netinstall, progetto a parte |

## Controllato e scartato

| Area | Perche' no |
|---|---|
| `ntos/`, `hal/` | un altro kernel. Windows verifica la firma dei propri file di avvio: non sono sostituibili |
| `drivers/network/dd/` (`e1000e`, `netkvm`, `rtw8852bs`, `cyw43455`) | per Windows esistono i driver firmati dei produttori. `rtw8852bs` e' per SDIO, non per le schede PCIe dei portatili |
| `drivers/directx/` | GPU Raspberry Pi, Apple, Tegra e QEMU per il loro kernel |
| Elenchi ID negli INF | incompleti rispetto ai pacchetti ufficiali; abbiamo misurato la copertura sugli INF di Windows ([DRIVERS.md](DRIVERS.md)) |
| `image/data/hivesys.inf` (5.039 righe) | valori per far partire LiberNT. `Win32PrioritySeparation=2` (riga 3639) e' il valore classico, noi usiamo 38; la chiave Memory Management (riga 2103) e' vuota |
| `LargeStackSize` (`hivesys_amd64.inf:7`, `hivesys_arm64.inf:15`) | serve al loro kernel, nessun beneficio dimostrato su Windows |
| Gruppi `svchost` (`hivesft.inf:6379`) | stessa idea di `SvcHostSplitThresholdInKB`, che gia' usiamo |
| FEX per programmi x86/x64 su ARM (`sdk/cmake/config.cmake:221`, `hivesys_arm64.inf:9`) | Windows su ARM ha Prism, integrato e supportato |
| `media/boot/rpi*` | firmware per Raspberry Pi; Microsoft non elenca il Raspberry Pi fra i processori LTSC 2024 |

## RAM

Nel materiale letto non c'e' una misura della memoria a riposo. Anche se fosse bassa non sarebbe trasferibile: vedi [RAM.md](RAM.md).

## Uso consigliato

Tenerlo d'occhio come progetto e, volendo, provarlo in una VM separata: gli autori stessi dicono di non usarlo su un computer da cui si
dipende (`README.md`, riquadro iniziale).
