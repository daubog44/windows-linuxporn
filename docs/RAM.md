# RAM a riposo: dove siamo, 1 GB e 500 MB

## In breve

- **Sotto 1 GB ci siamo gia'**: **932 MB** dieci minuti dopo un riavvio pulito (v47, VM 9002 da 4 GB, E2E 2026-12-29,
  commit `8e01c3d`), in linea con 961-970 MB di v44/v45 e ~917 MB di v46.
- **500 MB non sono realistici** su Windows 11 completo. Bisognerebbe togliere funzioni che la regola 3 di `AGENTS.md` impone di tenere.
- L'obiettivo **900-930 MB** per la v47 e' sostanzialmente raggiunto (932 MB a riposo); il driver pack v47 non pesa a riposo
  (DriverStore 738 MB a disco, 0 MB in RAM).
- **Dato per processo catturato** (v47): somma RAM privata **239,6 MB**, 66 processi, 65 servizi; i nostri sommano ~15 MB
  (Smooth 9, cachywin-shell 2,1, GlazeWM 2,2). Dettaglio in [`IDLE_PROCESSES.md`](IDLE_PROCESSES.md).
- 1 GB **usato** non significa un PC con 1 GB. Microsoft indica 4 GB, con 2 GB come minimo per dispositivi dedicati
  ([requisiti](https://learn.microsoft.com/en-us/windows/iot/iot-enterprise/Hardware/System_Requirements)); CachyWin consiglia 8.

## 1. Cosa sappiamo

| Voce | Valore | Origine |
|---|---|---|
| Totale a riposo | 961-970 MB, circa 60 processi e 60 servizi | manifest v44/v45 |
| Nostri processi | circa 40-45 MB: Smooth 25, rust-search 10-12, GlazeWM 4, shell 1-2 | misure v44-v46 |
| `dwm` | 49 MB di working set, 18 privati | VM 9002, changelog |
| `svchost` | 24 processi, 441,9 MB sommando i working set | misura **vecchia**, con totale 1266 MB |
| Resto | kernel, pool, driver, registro, `lsass`, sessione | **mai misurato separatamente** |

Attenzione: sommare i working set conta piu' volte le pagine condivise. Quei 441,9 MB non sono memoria che si libera spegnendo i servizi.

Confronto indicativo: una [prova informale](https://www.itechtics.com/windows-11-ltsc-vs-pro/) riporta circa 1.870 MB per LTSC 2024
non modificata e 2.280 MB per Pro 25H2, dopo 5 minuti. Hardware e metodo sono diversi dai nostri.

## 2. Perche' 500 MB non tornano

I nostri processi valgono 45 MB: anche azzerandoli si resta sopra i 900. Per scendere a 500 servirebbe togliere altri 400 MB a
Windows, cioe' compositore, rete, audio, Windows Update, installazione di app e pool dei driver.

Esistono dimostrazioni con [184 MB](https://winfuture.de/news,147933.html), ma con un sistema ridotto e non utilizzabile ogni giorno.
Tiny11 Core scende rinunciando agli aggiornamenti: qui e' escluso.

Forzare la RAM verso il basso svuotando i working set abbassa il numero e **aumenta** la lentezza: le pagine tornano dal disco o
dalla compressione. L'obiettivo utile e' avere piu' memoria *disponibile* e nessun paging, non un contatore piccolo.

## 3. LiberNT come confronto

LiberNT e' un altro sistema operativo, con kernel e servizi propri. Il suo consumo non dice quanto puo' scendere Windows. Nel
repository non ho trovato una misura della RAM a riposo, quindi nessun numero da citare. La sua lezione e' solo di metodo: pochi servizi, avviati a richiesta.

## 4. Da non toccare

Memory Compression e SysMain, file di paging, `BFE`/`MpsSvc`, `RpcSs`, `CryptSvc`, `AppXSvc`, Windows Update, `lsass`, `dwm`.
Spegnere la compressione farebbe crescere la memoria usata.

## 5. Candidati, da misurare uno alla volta

| Candidato | Stima | Rischio |
|---|---|---|
| `rust-search`: indice caricato alla prima ricerca | 5-12 MB | prima ricerca piu' lenta |
| Servizi WSL/Hyper-V avviati solo quando servono (verificare che nessuno resti acceso) | 0-20 MB | primo avvio di WSL piu' lento |
| `Spooler` avviato a richiesta | pochi MB | il proprietario ha deciso di tenerlo: **non proporlo di nuovo** |
| `sshd` attivo solo se richiesto | pochi MB | serve per E2E e VM: interruttore, non rimozione |
| QEMU Guest Agent assente sui PC fisici | 0 | gia' cosi' |
| Driver VirtIO non caricati sui PC fisici | circa 0 | nel DriverStore occupano disco, non RAM |
| Smooth: provare la 0.6.0 | ignoto | regressioni della barra |

Le stime vengono dalle dimensioni note dei processi, non da prove di spegnimento. Sommate restano ben sotto i 100 MB.

## 6. Come misurare

VM 9002, installazione pulita, 10 minuti dopo l'accesso, nessuna app aperta, tre riavvii, valore mediano. Prima la fotografia del sistema:

```powershell
$os = Get-CimInstance Win32_OperatingSystem
$m  = Get-CimInstance Win32_PerfRawData_PerfOS_Memory
[pscustomobject]@{
  UsataMB        = [math]::Round(($os.TotalVisibleMemorySize - $os.FreePhysicalMemory) / 1KB)
  PoolNonPagedMB = [math]::Round($m.PoolNonpagedBytes / 1MB)
  PoolPagedMB    = [math]::Round($m.PoolPagedResidentBytes / 1MB)
  DriverMB       = [math]::Round($m.SystemDriverResidentBytes / 1MB)
  ModificataMB   = [math]::Round($m.ModifiedPageListBytes / 1MB)
}
```

Poi i processi, con il working set **privato** (query in [IDLE_PROCESSES.md](IDLE_PROCESSES.md)). Un taglio si adotta solo se:

1. fa risparmiare almeno 5 MB nella mediana di tre avvii;
2. `orbit --verify` resta a FAIL=0, con Windows Update, stampa, Bluetooth, WSL e audio funzionanti;
3. non aumentano i *Page Reads/sec* aprendo Helium, Zed e RustyFiles.

## 7. Memoria piccola

Per PC con 4 GB conta piu' il carico reale che il riposo: risparmio memoria di Helium attivo, `.wslconfig` con limite esplicito, una sola
app Electron alla volta, file di paging automatico su SSD. Prova utile: VM 9002 a 4 GB e poi a 2 GB, con Helium a 5 schede e Zed aperto.
