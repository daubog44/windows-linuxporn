# «Microsoft Print to PDF»: errore 587 (risolto nella v49)

**Sintomo** (v47, v48): la stampante PDF non c'è e a ogni avvio compare l'evento 359 di `Microsoft-Windows-PrintService/Admin`, errore Win32 587.
La funzionalità di Windows `Printing-PrintToPDFServices-Features` risulta comunque `Enabled`.

## Causa

È un difetto dell'immagine Microsoft 26100.1742, non del debloat: i file nel WIM di partenza sono identici a quelli del PC installato.

- In `System32\spool\tools\Microsoft Print To PDF` il catalogo firmato `prnms009.cat` è della build **26100.1591**, `prnms009.inf` è rimasto alla
  **26100.1** (`DriverVer = 06/21/2006,10.0.26100.1`). Gli altri cinque file corrispondono al catalogo.
- Lo spooler importa il pacchetto a ogni avvio e Windows lo rifiuta. In `C:\Windows\INF\setupapi.dev.log`:
  `Driver package INF file hash is not present in catalog file. Filename = prnms009.Inf, Error = 0xE000024B`.
- 0xE000024B è «hash del file non nel catalogo». L'evento ne mostra solo i 16 bit bassi, 0x24B = **587**, che come errore Win32 parla d'altro: il testo
  dell'evento («richiede l'intervento dell'utente») porta fuori strada.

Lo stesso errore è segnalato su Windows 11 24H2 non modificato
([Winhelponline](https://www.winhelponline.com/blog/build-26100-4061-ms-print-to-pdf-0x800f0922/), [BornCity](https://borncity.com/win/?p=38517)).

## Correzione: `CachyWin-PrintToPdf.ps1 -Setup`

1. Agisce solo se Windows ha l'installazione in sospeso (chiave `...\Windows NT\CurrentVersion\Print\OfflinePrinters\Microsoft Print To PDF`).
2. Se l'INF non è nel catalogo, copia il pacchetto in una cartella temporanea e mette in `DriverVer` la versione del componente in WinSxS.
   Con `10.0.26100.1591` lo SHA-1 dell'INF è esattamente quello del catalogo Microsoft. Se nessuna versione corrisponde si ferma con un errore.
3. `pnputil /add-driver` ricontrolla firma e hash: nessun controllo viene spento e nessun file Microsoft è ridistribuito.
4. Crea driver e stampante sulla porta `PORTPROMPT:` e toglie la chiave in sospeso, così lo spooler non riprova.

WinSxS e `System32\spool` restano com'erano. Non serve riavviare. Chi toglie la stampante o spegne la funzionalità non se la ritrova: senza chiave in
sospeso lo script non fa nulla.

Lo chiamano il finalizer del primo avvio, il self-heal dopo Windows Update e la manutenzione settimanale: i PC aggiornati da v47/v48 si sistemano da soli.
`-Status` mostra lo stato: `ok`, `pending`, `removed`, `off`.

## Prove (VM 9002, v48 installata, 2 gennaio 2027)

| Prova | Esito |
| --- | --- |
| Stato iniziale | nessuna stampante, `pending`, tre eventi 359 in tre avvii |
| `-Setup` | `fixed (DriverVer 10.0.26100.1591)` in 3 secondi; seconda esecuzione `ok` |
| Driver, porta | `Microsoft Print To PDF` versione 4, `PORTPROMPT:` |
| Stampa di una pagina su file | 84.203 byte, intestazione `%PDF-1.7` |
| Riavvio dello spooler | nessun evento 359 |
| v48 intatta + file v49, self-heal vero | `printToPdf: fixed`, stato `ok` |
| Sei riavvii della VM dopo la correzione | stampante presente, zero eventi 359 in ogni avvio |
| Manutenzione settimanale | `ok`, stampante già presente |
| Controllo E2E nuovo, lanciato da solo sulla VM | PASS, PDF di 80.437 byte |
| Orbit `--verify` come DevUser | 89 PASS, 1 WARN (file copiati a mano), 0 FAIL |

**Provato anche da installazione pulita**: E2E v49 raw e netinstall PASS (stampante presente, PDF di 80.437 byte, `EV359=0`). **Non ancora provato**: Windows Update che sostituisce il componente.

Controlli: `verify-v36.sh`; E2E *v49 print to pdf* (stampa un PDF, riavvia lo spooler, conta gli eventi 359 dall'avvio); Orbit «Microsoft Print to PDF».
