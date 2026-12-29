# Driver in CachyWin: stato reale (v46) e piano v47

Misure del 2026-12-29 sulla **ISO v46 reale**: contenuto di `_v46.iso` e del mirror netinstall v46, INF di `Drivers_Extra`,
DriverStore di `install_base.esd` (l'`install.esd` della v46) e INF di `boot.wim`. "Coperto" vuol dire che l'hardware ID compare
in un INF dell'immagine: **non** vuol dire provato su quel dispositivo.

## 1. In breve

- La ISO porta gia' driver Wi-Fi, Bluetooth e LAN oltre a quelli di Windows, **installati offline durante il setup**.
- I pacchetti fisici in `Drivers_Extra` sono 6, ma **solo 3 sono Wi-Fi**. `Qualcomm_WiFi5_QCA61x4A` e `Qualcomm_WiFi7_WCN785x`
  contengono **soltanto il driver Bluetooth**, malgrado il nome della cartella.
- Intel Wi-Fi e' gia' a posto: l'immagine contiene il pacchetto **24.90.0.3** (ottobre 2026), da AX201 a BE201.
- Il buco piu' grave non e' il Wi-Fi: manca **Intel VMD** sia nell'immagine sia in WinPE. Su un portatile Intel di 11a
  generazione o successiva con VMD attivo nel BIOS, il setup **non vede il disco**.
- Mancano poi MediaTek MT7921/MT7922, Realtek 8852BE/8851BE/8852CE, il Wi-Fi 7 Qualcomm e la LAN Intel I226. Coprire tutto costa
  **27 MB** di download: `iso/drivers-pack.json`.
- Nella ISO ci sono **86 MB di simboli di debug** (`.pdb`) dei driver VirtIO: si possono togliere senza perdere nulla.

## 2. Cosa c'e' oggi

### 2.1 `C:\Drivers_Extra`, hardware fisico (64,4 MB)

Cataloghi verificati con `Get-AuthenticodeSignature`: tutti **Valid**, firmati *Microsoft Windows Hardware Compatibility Publisher*.

| Cartella | INF | Classe | Versione | Dispositivi | MB |
|---|---|---|---|---|---|
| `MediaTek_WiFi7_MT7925` | `mtkwecx.inf` | **Wi-Fi** | 26.40.3.71 (23/10/2026) | 14C3: 7925, 7927, 6639, 0717, 0738, 7928, 7935 | 29,9 |
| `Qualcomm_WiFi6E_WCN685x` | `qcwlan64.inf` | **Wi-Fi** | 2.0.0.1400 (23/07/2026) | 17CB:1103 | 14,1 |
| `Realtek_WiFi5_8821CE_8822CE` | `netrtwlane.inf` | **Wi-Fi** | 2024.10.145.1 (24/12/2025) | 10EC: C821, B821, C822, B822, C82B, C82F, D723 | 13,2 |
| `Realtek_LAN` | `rt640x64.inf` | **LAN** | 10.65.421.2023 (21/04/2023) | 10EC: 8168, 8161, 8125, 8126, 8136 e altri | 5,7 |
| `Qualcomm_WiFi5_QCA61x4A` | `atheros_bth.inf` | **Bluetooth** | 10.0.0.1272 (05/03/2023) | USB 0CF3:E300, E500, E007 e altri | 0,8 |
| `Qualcomm_WiFi7_WCN785x` | `BtFilter.inf` | **Bluetooth** | 3.1.0.1794 (13/07/2026) | USB 0489:E0F3, 0CF3:E700 e altri | 0,7 |

Il Wi-Fi di QCA6174/QCA9377 funziona lo stesso, con il driver di Windows `netathr10x.inf`. Quello di **WCN785x (17CB:1107) no**.

### 2.2 `C:\Drivers_Extra`, macchine virtuali (90,9 MB)

Quattordici cartelle VirtIO/QEMU: Balloon, fwcfg, NetKVM, pvpanic, qxldod, smbus, viofs, viogpudo, vioinput, viorng, vioscsi,
vioserial, viosock, viostor. 86,1 MB sono file `.pdb`.

### 2.3 Dentro l'immagine Windows

L'ESD contiene 729 pacchetti nel DriverStore, 26 di terze parti (`oem0`-`oem25`). Comprendono i driver delle 20 cartelle qui sopra
(confronto SHA-1) e, dalla base:

| INF | Versione | Copre |
|---|---|---|
| `netwtw6e.inf` | 24.90.0.3 | Intel AX210, AX211, BE200, BE201 |
| `netwtw08.inf` | 24.90.0.3 | Intel 9260, 9560, AX201, AX211 |
| `netrtwlane6.inf` | 6001.10.354.0 | Realtek RTL8852AE |
| `mtkwl6ex.inf` | 22/09/2025 | **solo** MediaTek 14C3:7920 |

Quindi la voce v30 del changelog ("iniettati in `install.wim`") e' corretta per `install.wim`. Per `boot.wim` no: WinPE ha soltanto
`netkvm`, `vioscsi`, `vioser` e `viostor`, piu' i driver di Microsoft.

### 2.4 Come si installano

1. Setup copia `sources\$OEM$\$1\Drivers_Extra` in `C:\Drivers_Extra`. Nella netinstall la cartella arriva dal mirror.
2. L'answer file esegue `pnputil /add-driver "C:\Drivers_Extra\*.inf" /subdirs /install`
   (`iso/assets/oem/tpl_3.part:287`, `autounattend.tpl:310`), registro `C:\Windows\Setup\Scripts\DriversExtra.log`.
3. `V36-AutoSetup.ps1` e `V36-PostBootFinalize.ps1` cancellano `C:\Drivers_Extra` a fine lavoro: i driver restano nel DriverStore.

## 3. Copertura misurata

| Famiglia | Coperto | Manca |
|---|---|---|
| Wi-Fi Intel | 4965, 5100, 6200, 6205, 7260, 7265, 3165, 8260, 8265, 9260, 9560, AX200, AX201, AX210, AX211, BE200, BE201 | nessuno fra quelli cercati |
| Wi-Fi Realtek | 8188EE, 8723BE, 8812AE, 8821AE, 8821CE, 8822BE, 8822CE, 8723DE, 8852AE | **8852BE, 8851BE, 8852CE, 8922AE** |
| Wi-Fi MediaTek/Ralink | RT2860-RT5592, MT7630, MT7650, MT7920, MT7925, MT7927 | **MT7921, MT7922 (RZ616), MT7902**, MT7663 |
| Wi-Fi Qualcomm/Atheros | AR928x, AR9485, QCA9565, QCA6174, QCA9377, QCA6390, WCN685x | **WCN785x** |
| Wi-Fi Broadcom | BCM4312, 4313, 43142, 4352 | 4331, 4350, 4360, 43602 (quasi solo Mac) |
| LAN Intel | I210, I211, I219 fino a Meteor Lake, I225-V | **I226-V**, I219 Arrow Lake |
| LAN altri | Realtek 8111/8125/8126/8127, Broadcom 57xx, Killer E2500, Atheros AR81xx | Marvell/Aquantia AQC107/113 (10G) |
| Storage | NVMe e AHCI standard, Intel RST RAID (2822, 282A) | **Intel VMD (9A0B, 467F, A77F, 7D0B, AD0B)**, AMD RAID |

**Limite importante del Wi-Fi.** Negli INF Wi-Fi vendor gli ID comprendono quasi sempre il `SUBSYS` del produttore del PC: il pacchetto
WCN685x, per esempio, elenca 41 combinazioni e nessuna generica. Lo stesso chip su un portatile non elencato resta senza driver.
Nessun pacchetto Wi-Fi si puo' quindi definire universale. Gli ID di VMD, I226 e AQC113 sono invece generici.

**PC vecchi.** Windows 11 24H2 richiede una CPU con SSE4.2 e POPCNT; senza, non si avvia
([Tom's Hardware](https://www.tomshardware.com/software/windows/microsoft-updates-windows-11-24h2-requirements-cpu-must-support-sse42-or-the-os-will-not-boot)).
In pratica Intel Core di prima generazione (Nehalem) o AMD Bulldozer/Jaguar. Per i PC del 2009-2019 i driver Microsoft bastano quasi sempre.

**Riscontro parziale.** L'HP 255 G8 del proprietario funziona con LAN 10.65.421.2023 e Wi-Fi RTL8852AE 6001.10.354.0, le stesse versioni
presenti nella ISO. Pero' e' il PC di sviluppo, non un'installazione CachyWin: la prova sulla ISO resta da fare.

## 4. GPU

CachyWin **non** preinstalla driver GPU dei produttori: pesano centinaia di MB ciascuno e cambiano spesso.

1. **Subito**: *Microsoft Basic Display Adapter*. Schermo funzionante, nessuna accelerazione.
2. **Con la rete**: dalla v47 il driver video arriva da Windows Update. Fino alla v46 i driver erano esclusi.
3. **Dal produttore**: `-OpenDriver` apre la pagina giusta: HP SoftPaq sui PC HP, altrimenti AMD, NVIDIA o Intel.
4. **Vulkan**: installa il loader LunarG se manca, poi interroga Vulkan per sapere se una GPU risponde davvero. Se nessuna risponde
   attiva **Mesa lavapipe** (Vulkan su CPU) e lo spegne quando arriva un driver vero.
5. **Ritorno indietro**: *Gestione dispositivi*, *Ripristina driver*.

Senza rete non arriva nessun driver GPU: per questo la priorita' e' LAN e Wi-Fi. Dettagli in [GPU_VULKAN.md](GPU_VULKAN.md).

## 5. Driver pack v47

Pacchetti scelti dal Microsoft Update Catalog, **scaricati ed esaminati** il 2026-12-29: catalogo Valid e firma WHCP, sezione amd64,
hardware ID presente. URL e SHA-256 in `iso/drivers-pack.json`. **Nessuno e' ancora stato installato o provato su un PC.**

| Priorita' | Pacchetto | Versione | Download |
|---|---|---|---|
| **P0, avvio** | Intel VMD `iaStorVD` (dall'11a gen. ad Arrow Lake) | 20.3.2.1007 | 1,4 MB |
| **P0** | Intel I225/I226 `e2fn` | 2.1.5.12 | 0,4 MB |
| **P0** | Intel I219 recenti `e1dn` | 20.0.3.35 | 0,5 MB |
| **P0** | MediaTek MT7921/MT7922/MT7902 `mtkwl6ex` | 3.6.0.1441 | 7,2 MB |
| **P0** | Realtek RTL8852BE | 6001.15.165.3 | 2,5 MB |
| **P0** | Realtek RTL8851BE | 6101.19.139.0 | 3,3 MB |
| P1 | Realtek RTL8852CE | 6001.16.177.1 | 2,7 MB |
| P1 | Qualcomm WCN785x (Wi-Fi 7) | 3.1.0.1794 | 4,7 MB |
| P1 | Realtek RTL8922AE (Wi-Fi 7) | 6102.24.149.0 | 4,4 MB |
| P2 | Marvell/Aquantia AQC 10G | 3.1.10.0 | 0,1 MB |

Totale **27,1 MB** compressi, circa 85 MB estratti. Togliendo i `.pdb` VirtIO il supporto resta delle stesse dimensioni.

Fuori dal pack:
- **Broadcom BCM43xx per Mac**: il pacchetto trovato (7.77.119.0) e' firmato da Broadcom e non da WHCP. Da provare con Secure Boot attivo.
- **AMD RAID**: solo per chi ha creato un array RAID nel BIOS. Il pacchetto del Catalog esiste (9.5.0.201) ma non e' stato esaminato.
- **Chipset, audio, USB4**: non servono per andare in rete, li fornisce Windows Update.
- **Snappy Driver Installer** e simili: raccolte da molti GB, utili al massimo per cercare un ID.

### Iniezione

- **Rete**: basta copiare le cartelle in `sources\$OEM$\$1\Drivers_Extra`: il comando del punto 2.4 le installa gia'.
- **Intel VMD** serve prima, in due momenti:
  1. in WinPE, `drvload iaStorVD.inf` **prima** che `prep.cmd` cerchi il disco;
  2. nel sistema installato, come driver di avvio: `DriverPaths` in `Microsoft-Windows-PnpCustomizationsWinPE` (passata
     `windowsPE`), cosi' Setup lo mette anche nell'immagine. Copiarlo solo in `Drivers_Extra` non basta: il primo avvio fallirebbe.
- `wimlib` su Linux copia file ma non registra driver in una WIM: per quello serve DISM su Windows.

### Rischi

- **VMD**: la 20.2.6.1025 arrivata da Windows Update ha reso non avviabili alcuni PC
  ([forum Intel](https://community.intel.com/t5/Rapid-Storage-Technology/Windows-Update-Intel-RST-VMD-20-2-6-1025-broke-boot-WinRE-Setup/m-p/1751606)).
  La 20.3.2.1007 e' offerta dal Catalog per la 25H2, mentre l'INF accetta build 19041 e successive. Va provata su hardware prima della
  release. Ripiego documentabile: mettere il controller in AHCI/NVMe nel BIOS prima di installare.
- **Doppioni in SystemSlim** (corretto in v47): `qcwlan64.inf` (WCN685x e WCN785x) e `mtkwl6ex.inf` (7920 e 792x) sono **chip diversi con
  lo stesso nome**. Ora un pacchetto e' un doppione solo se ha anche gli stessi hardware ID; se l'INF non si legge resta. Provato in
  simulazione con i due `qcwlan64.inf` veri.
- **Licenze**: i driver restano dei produttori. Il pacchetto Intel scaricato da intel.com ha una licenza che limita la
  ridistribuzione. Prima di mettere driver in un'immagine pubblica vanno lette le condizioni di ciascuno. Alternativa senza
  ridistribuzione: lo script li scarica dal Catalog sul PC di chi costruisce la ISO.

## 6. Strumenti v47

`iso/assets/windows/CachyWin-Drivers.ps1`:

```powershell
.\CachyWin-Drivers.ps1                                    # solo report
.\CachyWin-Drivers.ps1 -Source D:\driver -Install -DryRun # cosa farebbe
.\CachyWin-Drivers.ps1 -Source D:\driver -Install         # installa cio' che serve a questo PC (amministratore)
```

- Elenca dispositivi senza driver, schede di rete con versione e pacchetti trovati; scrive `C:\ProgramData\CachyWin\drivers-last.json`.
- Salta i pacchetti con firma non valida o per un'altra architettura. Non rimuove niente e non usa `/force`.
- Il finalizer lo esegue in sola lettura al primo avvio, prima di cancellare `C:\Drivers_Extra`.
- **Provato** sull'HP 255 G8 in report, `-DryRun`, firma assente e mancanza di privilegi. **Non provati**: installazione reale,
  esecuzione dal finalizer, VM.

`scripts/fetch-drivers.sh [--check]` scarica i pacchetti del manifest, controlla dimensione e SHA-256, li estrae senza `.pdb`. **Eseguito sull'host il
2026-12-29**: 10 pacchetti su 10, 88,9 MB estratti.

`iso/driver-pack.sh`, chiamato dalla build:

- LAN e Wi-Fi in `Drivers_Extra\lan` e `Drivers_Extra\wifi`; via i `.pdb`; `Qualcomm_BT_QCA61x4A` e `Qualcomm_BT_WCN785x` al posto dei nomi "WiFi".
- Intel VMD in `X:\drivers` di `boot.wim`, con `prep.cmd` (`drvload`) e `tpl_1.part` (`DriverPaths`).
- I binari **non sono in git**: li scarica dal Catalog chi costruisce, con hash fisso. Vedi *Licenze* qui sopra.
- Provato su copie della v46: `Drivers_Extra` finale 29 INF e 148 MB, `boot.wim` valido. **Nessun avvio provato.**

## 7. Test prima della release

1. VM 9002: installazione con il pack, `orbit --verify` a FAIL=0, `DriversExtra.log` senza errori.
2. HP 255 G8: nessuna regressione su Wi-Fi, LAN e Bluetooth.
3. **Un portatile Intel con VMD attivo**: setup vede il disco, primo avvio, WinRE, aggiornamento cumulativo. Senza questo test il
   VMD non va dichiarato supportato.
4. Un PC con MT7921/MT7922 e uno con 8852BE, installazione senza cavo di rete.

Fonti: [Microsoft Update Catalog](https://www.catalog.update.microsoft.com/) ·
[Intel Wi-Fi 24.90.0](https://www.intel.com/content/www/us/en/download/19351/intel-wireless-wi-fi-drivers-for-windows-10-and-windows-11.html) ·
[Dell: disco non trovato, Intel 11a-14a gen.](https://www.dell.com/support/kbdoc/en-us/000188116)
