# RAM a riposo: numeri veri, tagli e limite

## In breve

- **I 932 MB della v47 erano gonfiati dalla sonda.** Sulla stessa VM, nello stesso minuto, la sonda nativa legge **836 MB**; la query
  WMI via PowerShell legge 881 MB alla prima richiesta e **950 MB** dopo aver letto i contatori dei processi.
- **Base corretta della v47**: desktop con sessione aperta, VM 9002 da 4 GB: **851 MB** a 5 minuti (mediana di 3 avvii: 850, 851, 871).
- **Taglio v48**: sessione di traccia `IntelRST`, circa **10 MB** di pool non paginato. Mediana a 5 minuti: **841 MB** (844, 841, 841).
- **Taglio v49, solo nelle VM con rete VirtIO**: buffer di ricezione più piccoli, **62 MB** di pool non paginato in meno. A 5 minuti **781 MB** (782, 781, 780).
  Su un PC fisico non cambia nulla: vedi [sezione 3](#3-tagli).
- **Il numero dipende dalla RAM installata.** La stessa installazione, con 2 GB, scende da sola a **620-643 MB**: Windows rilascia
  pagine di DLL che con 4 GB tiene in memoria perche' c'e' posto. Nessuna funzione tolta.
- **500 MB no**, su una 4 GB e con tutte le funzioni: vedi [sezione 4](#4-dove-si-ferma).

Non confrontare questi valori con quelli delle versioni precedenti (917-970 MB): il metodo era diverso.

## 1. Misure (VM 9002, 2026-12-30)

VM da 4 GB, 4 core, hypervisor di Windows acceso, installazione v47 (netinstall, E2E PASS). Riavvio completo per ogni prova, desktop di
DevUser aperto con Smooth, nessuna app. MB.

| Prova | Minuti | Usata | Commit | Pool non pag. | Pool pag. residente | Modificate | Somma privata | Processi | Thread |
|---|---|---|---|---|---|---|---|---|---|
| base, avvio 1 | 5 | 851 | 677 | 118 | 50 | 31 | 143 | 57 | 548 |
| | 10 | 868 | 684 | 119 | 52 | 28 | 152 | 58 | 542 |
| | 15 | 865 | 682 | 120 | 54 | 28 | 154 | 59 | 501 |
| | 20 (WU cerca aggiornamenti) | 919 | 716 | 122 | 60 | 27 | 176 | 58 | 531 |
| base, avvio 2 | 5 | 850 | 672 | 118 | 48 | 32 | 140 | 57 | 547 |
| base, avvio 3 | 5 | 871 | 692 | 118 | 51 | 30 | 150 | 58 | 591 |
| senza `IntelRST`, avvio 1 | 5 | 844 | 668 | 108 | 50 | 31 | 140 | 57 | 557 |
| senza `IntelRST`, avvio 2 | 5 | 841 | 666 | 108 | 49 | 31 | 140 | 57 | 552 |
| senza `IntelRST`, avvio 3 | 5 | 841 | 664 | 108 | 49 | 32 | 140 | 57 | 552 |
| | 10 | 836 | 665 | 108 | 50 | 29 | 144 | 57 | 529 |
| script v48 applicato davvero | 5 | 844 | 665 | 107 | 48 | 31 | 140 | 57 | 553 |
| | 10 | 837 | 663 | 108 | 50 | 28 | 143 | 57 | 523 |
| VM con **2 GB**, avvio 1 | 5 | 643 | 618 | 112 | 32 | 74 | 147 | 57 | 528 |
| VM con **2 GB**, avvio 2 | 5 | 623 | 602 | 111 | 30 | 65 | 153 | 57 | 519 |
| | 10 | 620 | 601 | 111 | 32 | 62 | 152 | 57 | 499 |

- Memoria compressa: 0 MB in tutte le prove, non c'e' pressione. Lo store esiste ed e' attivo.
- Tra un avvio e l'altro il totale oscilla di circa 20 MB; il pool non paginato invece e' identico. Per questo il taglio si giudica sul pool.
- **La sessione deve essere aperta.** Alla schermata di accesso, senza Smooth ne' shell, si leggono 829 MB: non e' il valore del desktop.
- Il salto al minuto 20 e' Windows Update (`wuauserv` +11 MB, `AppXSvc`, `MoUsoCoreWorker`). Passa da solo e non si tocca.

Le tabelle delle sezioni 1 e 2 sono della v47/v48, prima del taglio VirtIO.

## 2. Dove sta la memoria

Pagine fisiche per uso, base a 10 minuti (868 MB usati). La somma dei privati da sola non spiega il totale:

| Voce | MB | Riducibile? |
|---|---|---|
| File mappati attivi: DLL, EXE, hive del registro | 246 | si' ma solo da Windows, quando serve posto: con 2 GB scende a 78-87 |
| Memoria privata dei processi | 152 | poco; i processi CachyWin sono circa 14 MB |
| Pool non paginato | 135 | `IntelRST` -10; il resto e' kernel e driver |
| di cui tag `HalD` (buffer DMA dei driver) | 67 | **trovato nella v49**: 64 MB sono la coda di ricezione VirtIO; scende a 6,5 |
| PTE di sistema (qui dovrebbe stare anche il database PFN) | 99 | 57 con 2 GB |
| Pool paginato | 49 | poco |
| Pagine bloccate dai driver | 42 | 17 senza hypervisor |
| Page table, stack del kernel, cache dei metadati, altro | 71 | no |
| Pagine modificate, in attesa di scrittura | 28 | da sole |
| Non attribuite dalla sonda | circa 46 | - |

## 3. Tagli

### Adottato: traccia di avvio `IntelRST`

Il driver Intel VMD aggiunto nella v47 registra una sessione ETW che parte a ogni avvio **su qualunque PC**, anche senza VMD
(`iaStorVD.inf`, sezione `[etw_rst_addreg]`: `Start=1`, `BufferSize=5000` KB, due buffer). Resta solo in memoria e serve a chi analizza
un dump del kernel. La v47 dichiarava "0 MB in RAM" per il driver pack: era sbagliato.

| | Prima | Dopo |
|---|---|---|
| Buffer ETW totali | 11,3 MB | 1,5 MB |
| Pool non paginato | 118 MB | 108 MB |
| RAM usata a 5 minuti, mediana di 3 | 851 MB | 841 MB |

`CachyWin-MemoryProfile.ps1` mette `Start=0`; self-heal e manutenzione lo ripetono, perche' un aggiornamento del driver riscrive la chiave.
Il driver resta installato. Per tornare indietro: `Start=1` in `HKLM\SYSTEM\CurrentControlSet\Control\WMI\Autologger\IntelRST` e riavvio,
dopo aver tolto il blocco dallo script. **Non provato su un PC con VMD reale.**

### Adottato nella v49: buffer di ricezione VirtIO (tag `HalD`)

`HalD` è il tag che l'HAL mette ai buffer DMA comuni chiesti dai driver (`HalpAllocateCommonBufferDmaThin` chiama `MmAllocateContiguousMemoryEx` con
quel tag: letto nel codice di `ntoskrnl` 26100.1742 con i simboli pubblici). Il tag dice «un driver», non quale.

Chi li chiede nella VM, letto con `NtQuerySystemInformation(SystemBigPoolInformation)`: 1024 blocchi da 64 KB, quanti `Init.MaxRxBuffers` di `netkvm`.

| Prova sulla stessa VM accesa | `HalD` |
|---|---|
| così com'è | 67,1 MB |
| scheda di rete disattivata | 0,4 MB |
| scheda riattivata | 67,1 MB |
| «Mergeable Rx Buffers» attivo, 1024 buffer | **6,5 MB** |
| attivo, 256 buffer | 3,5 MB |
| spento, 256 buffer | 18,6 MB |

Ecco perché non cambiava con la RAM o l'hypervisor: dipende solo dalla scheda. Senza quell'opzione ogni buffer deve contenere il pacchetto più grande
possibile (64 KB); con l'opzione il pacchetto si divide su più pagine da 4 KB. È un'opzione ufficiale del driver, **spenta di fabbrica** nella versione
100.103.104.30200: Red Hat la descrive come [da valutare](https://issues.redhat.com/browse/RHEL-20220).

| Riavvii alternati, 5 minuti, desktop aperto | Spenta | Attiva |
|---|---|---|
| RAM usata | 850, 918, 873 | 782, 781, 780 |
| Commit | 672, 734, 695 | 605, 615, 608 |
| Pool non paginato | 108, 112, 109 | 46, 47, 46 |

La base oscilla per attività di fondo (il secondo avvio aveva 63 processi): il taglio certo sono i **62 MB di pool**, non la differenza tra le mediane.

Con l'opzione attiva: ricezione 240-495 MB/s contro 250-440; tre copie di 300 MB casuali con SHA-256 identico; zero scarti ed errori su 2 milioni di
pacchetti per prova; ricerca di Windows Update, lettura SMB locale, HTTPS, Hyper-V e WSL2 funzionanti. Non provati: trasferimenti lunghi sotto carico, più schede,
host diversi da Proxmox.

`CachyWin-MemoryProfile.ps1` scrive `MergeableBuffers=1` solo sulle schede PCI VirtIO che hanno l'opzione; vale dal riavvio successivo e la rete non si
interrompe. I 256 buffer non sono adottati: altri 3 MB non valgono una coda più corta.

Per tornare indietro: Gestione dispositivi, scheda VirtIO, Avanzate, «Mergeable Rx Buffers» = Disabled, dopo aver tolto il blocco dallo script (self-heal
e manutenzione lo riscrivono).

**Sui PC fisici** `HalD` c'è lo stesso, ma dipende dai loro driver: sul PC di sviluppo (8 GB) sono 118 MB, 117 in un solo blocco. Quel driver non è stato
identificato e CachyWin non lo tocca.

### Misurati e non adottati

| Candidato | Effetto | Perche' no |
|---|---|---|
| Hypervisor spento (`hypervisorlaunchtype off`) | -28 MB (816 a 5 minuti, un avvio) | senza riavvio non partono Hyper-V, WSL2 e Docker |
| Dispositivo balloon della VM | 0 | esiste solo in VM |
| `RadioMgr` (ETW) | 1 MB | sotto soglia |

### Gia' fatti nelle versioni precedenti

- Raggruppamento dei `svchost`: `SvcHostSplitThresholdInKB` a 64 GB.
- Servizi per utente `OneSyncSvc`, `PimIndexMaintenanceSvc`, `UserDataSvc`, `UnistoreSvc`, `MessagingService`, `BcastDVRUserService`,
  `CDPUserSvc`, `WpnUserService`: tutti `Start=4`. Restano attivi `cbdhsvc` (appunti, 1,6 MB) e `NPSMSvc` (controlli multimediali, 0,9 MB).
- `vmms`, `WSLService`, `ssh-agent` su richiesta; VBS spento; 15 autologger spenti.

### Da non toccare

Memory Compression e SysMain, file di paging, `BFE`/`mpssvc`, `RpcSs`, `CryptSvc`, `AppXSvc`, Windows Update, `lsass`, `dwm`, `Spooler`.
Svuotare i working set o lo standby non e' un risparmio: le pagine tornano dal disco appena servono.

## 4. Dove si ferma

| Obiettivo, VM da 4 GB | Verdetto |
|---|---|
| 850 MB | raggiunto con la v48 |
| 800 MB | raggiunto con la v49 **solo nelle VM con rete VirtIO** (781). Su un PC fisico il taglio non esiste |
| circa 750 MB | stima, non misurata: in più l'hypervisor spento, quindi senza Hyper-V, WSL2 e Docker |
| 500 MB | no: vedi sotto |

Perche' 500 MB non tornano, con 4 GB: pool, PTE di sistema, pagine dei driver, page table e stack valgono da soli circa 375 MB (circa 315 dopo il taglio v49), prima di qualunque
processo. Sommando i 140 MB privati dei processi si supera 500 senza contare una sola DLL. Anche con 2 GB, dove Windows stringe tutto
cio' che puo', ci si ferma a 620-643 MB. Per scendere servirebbe togliere compositore, rete, audio, Windows Update o app.

**L'obiettivo vale per una VM da 4 GB, non per ogni PC.** Su hardware reale cambiano driver GPU, RAM installata e database PFN (48 byte per
pagina: circa 48 MB ogni 4 GB). Nessuna misura su PC fisico finora.

Cosa conta per chi ha poca RAM: a 4 GB restano circa 3190 MB disponibili. A 2 GB (1980 visibili) ne restano 1340-1360 MB: poco per un browser con
molte schede.

Da LiberNT si prende solo il metodo, pochi servizi avviati a richiesta. Nessun codice: vedi [LIBERNT.md](LIBERNT.md).

## 5. Come misurare

`control/cachywin-memprobe` e' un eseguibile Rust da 281 KB senza dipendenze, 0,7 MB privati. Legge i totali prima di allocare
memoria, poi processi, servizi, sessioni ETW e tag dei pool con le API native. Con `--pfn` conta le pagine fisiche per uso (serve SYSTEM o
un amministratore elevato). Non e' nella ISO.

```text
cachywin-memprobe.exe --pfn              tabella
cachywin-memprobe.exe --pfn --json       tutto, per gli script
scripts/ram-probe.sh prova 5 8 10        su Proxmox: riavvia la VM 9002 e misura a 5, 8 e 10 minuti
```

Regole:

1. un cambiamento alla volta, avvii alternati con e senza, almeno tre per parte, stesso minuto;
2. desktop aperto: `ram-probe.sh` stampa `session=desktop` o `session=logon`. Dopo l'E2E l'autologon e' esaurito e va riattivato sulla VM di prova;
3. si adotta solo da circa 10 MB in su, **con commit o pool in calo**. Se cala solo il working set non vale;
4. `orbit --verify` a FAIL=0, con Windows Update, stampa, SMB, WSL e audio funzionanti.

`Get-CimInstance`, `Get-Counter` e simili vanno bene per curiosare, non per il totale: `WmiPrvSE` arriva a 31 MB privati e `powershell` a 23.
