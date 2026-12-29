# Sistema snello: Reserved Storage, UI ridondanti, DriverStore, cache e log (v46)

Cosa fa: libera spazio su `C:` e toglie di mezzo le interfacce native che CachyWin ha gia' sostituito (Orbit, Argus,
RustySearch, ecc.). **Non riduce la RAM a riposo**: servizi e file gia' spenti/assenti occupano solo disco. Lo script
e' `iso/assets/windows/CachyWin-SystemSlim.ps1`, idempotente, con stato in `C:\ProgramData\CachyWin\system-slim-last.json`.

## Quando gira

| Momento | Chi lo chiama | Cosa fa |
| --- | --- | --- |
| Primo avvio / fine install | `V36-PostBootFinalize.ps1` (`-FirstBoot`) | Reserved Storage off, UI ridondanti nascoste, pulizia log/cache; `ResetBase` lo fa gia' il finalizer |
| Dopo un aggiornamento cumulativo | `CachyWin-SelfHeal.ps1` (`-UiOnly`) | riasserisce Reserved Storage off e rinascende le UI che Windows Update puo' aver ripristinato |
| Manutenzione settimanale | `CachyWin-Maintenance.ps1` | tutto: Reserved Storage, UI, DriverStore (doppioni vecchi), log/cache, `ResetBase` ogni ~75 giorni |

## 1. Reserved Storage off

`dism.exe /Online /Set-ReservedStorageState /State:Disabled` -> libera ~7 GB su `C:`, 0 MB di RAM.
Se Windows Update ha aggiornamenti in sospeso DISM puo' rifiutare: lo script lo annota e la manutenzione settimanale
riprova. Rimetterla: `DISM /Online /Set-ReservedStorageState /State:Enabled`.

## 2. UI native ridondanti

Rinominate in `C:\Windows\System32\<nome>.disabled` (piu' `SysWOW64\firewall.cpl.disabled`), non cancellate: si
ripristinano rinominando il file. Dopo una LCU il file originale puo' tornare: SelfHeal/manutenzione lo rinascendono.

| File | Sostituita da |
| --- | --- |
| `resmon.exe` | Argus / Orbit (Dashboard, Avvio e servizi) |
| `perfmon.exe`, `perfmon.msc` | Argus / Orbit |
| `taskschd.msc` | Orbit, *Avvio e servizi* (il servizio `Schedule` e `schtasks.exe` restano) |
| `WF.msc`, `firewall.cpl` | Orbit, *Sicurezza* (il motore `BFE`/`MpsSvc` resta) |
| `cleanmgr.exe` | FluentCleaner / Orbit, *Pulizia* |

In piu' `wscsvc` e `SecurityHealthService` sono disabilitati in `CachyWin-MemoryProfile.ps1` (Windows Security
Center: `SecHealthUI` era gia' rimossa; Defender non c'e'). Ripristinare un servizio: `Set-Service wscsvc -StartupType Automatic`
e togliere il nome dall'elenco in `CachyWin-MemoryProfile.ps1`.

## 3. DriverStore: doppioni vecchi

Dalla v47 due pacchetti sono doppioni solo se, oltre a nome INF, produttore e classe, hanno **gli stessi hardware ID**. Se gli ID non si
leggono il pacchetto resta (`unreadable` nel rapporto).

`Get-WindowsDriver -Online` elenca i pacchetti `oemNN.inf`; quelli con lo stesso INF originale + provider + classe
vengono raggruppati e, se ci sono piu' versioni, si tengono solo la piu' recente e la piu' recente per data. Le versioni
piu' vecchie vengono rimosse con `pnputil /delete-driver oemNN.inf` **senza `/force` e senza `/uninstall`**: se un
dispositivo usa ancora quel pacchetto `pnputil` rifiuta e il pacchetto resta. Nessun driver di sistema (inbox) viene toccato.
Solo in manutenzione settimanale (non a ogni avvio). Output: `driverStore = removed=N candidates=N keptInUse=N freed=..MB`.

## 4. WinSxS / cache LCU / log

- `C:\Windows\SoftwareDistribution\Download` (cache LCU/WU)
- `Logs\CBS\*.cab` piu' vecchi di 2 giorni (`CBS.log` corrente resta), `Logs\DISM\*.log` > 7 giorni,
  `Logs\MoSetup\*.log` > 7 giorni, `Logs\WindowsUpdate\*.etl` > 7 giorni, `Panther\*.log` > 7 giorni
- `LiveKernelReports`, `Minidump`, `ProgramData\Microsoft\Windows\WER\ReportArchive|ReportQueue|Temp`,
  cache DeliveryOptimization, voci di `Windows\Temp` piu' vecchie di 2 giorni
- `DISM /Online /Cleanup-Image /StartComponentCleanup /ResetBase` in manutenzione se sono passati ~75 giorni
  dall'ultimo (al primo avvio lo fa gia' il finalizer); `StartComponentCleanup` senza `ResetBase` resta settimanale

## 5. Cosa non cambia (per scelta)

- **Spooler** resta attivo, `Automatic (Delayed Start)`, mai on-demand (v46 lo riasserisce in `CachyWin-MemoryProfile.ps1`).
- **SysMain** resta Automatic: gestisce Memory Compression e page combining.
- Niente cancellazioni a mano in `WinSxS` o `System32`: solo DISM, rinomine reversibili e `pnputil`.

## Verifica

- JSON: `C:\ProgramData\CachyWin\system-slim-last.json` (campi `reservedStorage`, `uiHiddenNow`, `driverStore`,
  `lcuCacheMB`, `logsMB`, `freedMB`, `resetBase`).
- Manuale: `Test-Path C:\Windows\System32\perfmon.exe` -> False; `Test-Path C:\Windows\System32\perfmon.exe.disabled` -> True;
  `dism /Online /Get-ReservedStorageState` -> Disabled.
- Dry-run senza modifiche: `powershell -File CachyWin-SystemSlim.ps1 -DryRun`.
