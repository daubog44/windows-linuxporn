# CachyWin ARM64: fattibilita'

Ricerca del 2026-12-29. Nessuna build ARM64 e' stata fatta: qui c'e' cosa esiste, cosa manca e in che ordine provarci.

## Verdetto

**Fattibile come ISO separata e ridotta, non come variante della ISO x64.** Il sistema base e gran parte delle app esistono per ARM64.
Bloccano: i layer MicroWin/ReviOS, da rifare; circa meta' della shell, senza build ARM64 upstream; e soprattutto **la mancanza di un
PC ARM64 su cui provare**. Per la v47 conviene solo preparare il terreno, senza promettere una ISO.

## 1. La base Microsoft

| Domanda | Risposta |
|---|---|
| Windows 11 IoT Enterprise LTSC 2024 ARM64 esiste? | **Si'**: "available for both x64 and Arm64" ([FAQ Microsoft](https://learn.microsoft.com/windows/iot/iot-enterprise/arm64/armfaq)) |
| ISO scaricabile? | **Si', valutazione di 90 giorni**, inglese USA ([Evaluation Center](https://microsoft.com/evalcenter/download-windows-11-iot-enterprise-ltsc-eval)) |
| ISO completa? | Da distributori OEM o contratti a volume. La [guida ai contratti a volume](https://learn.microsoft.com/en-us/windows/iot/iot-enterprise/deployment/volume-license) cita solo il supporto x64 |
| Dalla valutazione alla completa? | Non documentato nelle pagine lette; la valutazione ha uno SKU proprio |
| Processori elencati | [Qualcomm](https://learn.microsoft.com/en-us/windows/iot/iot-enterprise/hardware/supported/winiot_qualcomm_processors_2024): QCS6490, QCM6490, IQ-X, Snapdragon 850, 7c, 8c, 8cx. [NXP](https://learn.microsoft.com/en-us/windows/iot/iot-enterprise/hardware/supported/winiot_nxp_processors_2024): i.MX 93 |
| Snapdragon X Elite/Plus | **Non nominati** nell'elenco LTSC 2024 |
| Requisiti | 4 GB di RAM preferiti, 2 GB minimo per dispositivi dedicati ([requisiti](https://learn.microsoft.com/en-us/windows/iot/iot-enterprise/Hardware/System_Requirements)) |

La licenza di un'immagine ARM64 va ottenuta dai canali Microsoft: e' un prerequisito, fuori da questo studio.

## 2. Emulazione

Windows 11 esegue programmi x86 e x64 su ARM con Prism, ma "emulation only supports user mode code and doesn't support drivers"
([Microsoft](https://learn.microsoft.com/windows/arm/apps-on-arm-x86-emulation)). Di conseguenza:

- tutto `Drivers_Extra` x64 e' inutilizzabile;
- gli anti-cheat con driver kernel solo x64 non funzionano;
- shell e servizi residenti dovrebbero essere nativi: emulati costano RAM e avvio, cioe' il contrario dello scopo di CachyWin.

## 3. Componenti

File controllati nelle release GitHub del 2026-12-29.

| Componente | ARM64 Windows | Note |
|---|---|---|
| GlazeWM 3.10.1 | **si'** | `standalone-glazewm-v3.10.1-arm64.msi` |
| Zed 1.33.0 | **si'** | `Zed-aarch64.exe` |
| Helium | **si'** | installer e zip `arm64` |
| RustyFiles 1.3.5 | **si'** | `rustyfiles-win-arm64-*` (la v46 include la 1.3.4) |
| Starship 1.28.1 | **si'** | `aarch64-pc-windows-msvc` |
| UniGetUI | **si'** | `UniGetUI.Installer.arm64.exe` |
| Claude Code 2.1.358 | **si'** | `win32-arm64` nel manifest |
| GitHub CLI, Git, RustDesk, LosslessCut, LocalSend, Filee, Text Grab | **si'** | asset ARM64 nelle release |
| Mesa lavapipe 26.3.3 | **si'** | `mesa-lavapipe-arm64` |
| Obsidian, Screenbox, NanaZip, FluentWeather | da verificare | installer unico o bundle: architetture interne non controllate |
| **Orbit** | da compilare | nessun codice legato a x64 nei sorgenti; Zed dimostra GPUI su ARM64, il crate `gpui 0.2.2` va provato |
| **cachywin-shell** | da compilare | solo `windows-sys`, nessun assembly: il porting piu' semplice |
| **CachyWin-Optimizer** | da compilare | non esaminato in dettaglio |
| **Smooth** | no | solo `smooth.exe`. Rust, GPL-3.0: compilabile, meglio proporlo all'autore |
| **WezTerm** | no | la release stabile ha solo x64; ripiego: Windows Terminal ARM64 |
| Oculante, RTK, Krokiet, Heronite | no | Rust: compilabili in teoria, intanto emulati |
| WinRust, Argus, DigUp | non trovato | nessun asset ARM64 individuato |
| Upscayl | no | emulato; l'uso della GPU da li' e' da verificare |

## 4. Immagine e installazione

- **Avvio**: solo UEFI. Spariscono `etfsboot.com`, la parte BIOS e il chainloader GRUB x64; serve `efi\boot\bootaa64.efi`.
- **Answer file**: ogni `processorArchitecture="amd64"` diventa `arm64`. Partizionamento e account restano uguali.
- **Base**: MicroWin/ReviOS non si riusano come immagine gia' pronta. Il debloat va rifatto su una base ARM64 pulita con DISM.
- **Script**: PowerShell si riusa quasi tutto. Da rivedere MSI mode, IRQ, `tscsyncpolicy`, NVIDIA e ogni percorso `x64`.
  `CachyWin-Drivers.ps1` controlla gia' l'architettura.
- **Aggiornamenti e verify**: indice dell'updater, catalogo e `verify-v36.sh` devono distinguere l'architettura.

## 5. Prove

| Ambiente | Giudizio |
|---|---|
| QEMU `aarch64` sull'host attuale (i7-8565U) | `qemu-system-aarch64` e' installato, manca il firmware AAVMF. Emulazione pura: utile per vedere se il setup parte, inutile per misurare |
| VM su Mac Apple Silicon o server ARM con KVM | adatta a setup, app e servizi; non a driver o GPU |
| PC Snapdragon | l'unica prova valida di Wi-Fi, GPU, sospensione e RAM; i driver sono specifici del modello |

Guida di riferimento: [Linaro, Windows ARM64 su QEMU](https://linaro.atlassian.net/wiki/spaces/WOAR/pages/28914909194/windows-arm64+VM+using+qemu-system)
(`-M virt -cpu max,pauth-impdef=on --accel tcg,thread=multi -device ramfb`).

## 6. Tappe

1. **v47**: aggiungere `aarch64-pc-windows-msvc` alla CI per `cachywin-shell`, poi Orbit. Costa poco e dice subito se GPUI compila.
2. Chiedere a Smooth una build ARM64 o contribuirla. **Senza barra nativa ci si ferma qui.**
3. Procurarsi un PC o una VM ARM con accelerazione e una base ARM64 con licenza regolare.
4. Prototipo "core": base ripulita, Smooth, shell, GlazeWM, Orbit, RustyFiles, Zed, Helium.
5. Solo dopo un E2E completo su hardware: ISO `CachyWin-vNN-arm64.iso`, separata, con voce propria nel manifest.
