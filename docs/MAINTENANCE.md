# CachyWin v36 — Manutenzione zero-touch, self-healing e lotta al degrado

## Componenti installati dall'ISO (in `C:\Program Files\CachyWin\`)

| Componente | Ruolo |
|---|---|
| `CachyWin-Maintenance.ps1` | Task settimanale `CachyWin-Maintenance`: DISM StartComponentCleanup, pulizia `SoftwareDistribution\Download`, Temp, archivi CBS >14gg, TRIM `C:`, cap log System/Application 8 MB, riapplica LGPO, **drift audit** vs `golden-state.json`; scrive `C:\ProgramData\CachyWin\maintenance-last.json` + `maintenance-history.log` + `C:\Windows\Logs\CachyWin-Maintenance.log` |
| `CachyWin-SelfHeal.ps1` | Task event-driven `CachyWin-SelfHeal-WU` (System log, `Microsoft-Windows-WindowsUpdateClient` Event ID **19** e **43**): riapplica policy WU/EdgeUpdate/SystemRestore/telemetria, LGPO, profilo `Start` servizi, lock AutoLogger; scrive `selfheal-last.json` + `selfheal.log` |
| `golden-state.json` | Snapshot "golden" creato da `V36-PostBootFinalize.ps1`: servizi running, task non-Microsoft, driver kernel, minifilter. Usato per il drift audit |
| `orbit.exe` (fino alla v41 `cachywin-control.exe`) | Dashboard con esito ultimo task settimanale (stato, MB recuperati, durata, drift, prossima esecuzione, ultimo self-heal) e pulsanti **Esegui Manutenzione Ora** / **Esegui Self-Heal Ora**; CLI `--verify` con 4 check aggiuntivi |

## Task registrati (in `V36-PostBootFinalize.ps1`, step [10/11])

- `CachyWin-Maintenance` — Weekly Sunday 03:30, SYSTEM highest, `RunOnlyIfIdle` (10 min idle, wait 2 h),
  `StartWhenAvailable`, `MultipleInstances IgnoreNew`, time limit 2 h.
- `CachyWin-SelfHeal-WU` — evento WU 19/43, SYSTEM highest.
- `CachyWin-UpdateCheck` (v41) — mercoledì 12:30 + max 2 h casuali, SYSTEM: controlla gli aggiornamenti CachyWin (`docs/UPDATES.md`).
- `CachyWin-BackupFiles` (v41, solo se configurato) — ogni giorno 12:30, utente: copia dei file con restic (`docs/BACKUP.md`).
- `CachyWin-Backrest` (v41, solo con Backrest installato) — senza pianificazione: apre Backrest a richiesta senza privilegi elevati.

Dalla v41 il self-heal ricrea `CachyWin-UpdateCheck` se manca e riporta TCP da BBR2 a CUBIC; la manutenzione registra lo stato dei backup.

Dalla v42 la manutenzione ricontrolla anche gli otto componenti WinRust e le app predefinite, e comprime le cartelle delle nuove app. La
prima volta la compressione è lunga: 309 s e 2,1 GB recuperati su VM 9002; poi pochi secondi. Servizi e attività: `docs/SERVICES.md`.

Esecuzione manuale (Admin):
```
schtasks /Run /TN CachyWin-Maintenance
schtasks /Run /TN CachyWin-SelfHeal-WU
```
oppure dai pulsanti in Orbit. Dopo ~30-90 s premere "Riesegui Verifica": la card mostra
`status=ok`, i MB recuperati e `+0 svc/+0 task/+0 drv/+0 flt` (o le aggiunte impreviste).

## Policy anti-degrado introdotte in v36

- `HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate`:
  `ExcludeWUDriversInQualityUpdates=0` (+ alias `ExcludeWUDriversInQualityUpdate=0`; dalla v47 i driver arrivano da Windows Update),
  `TargetReleaseVersion=1`, `ProductVersion="Windows 11"`, `TargetReleaseVersionInfo="24H2"`,
  `UpdateNotificationLevel=2`; `...\WindowsUpdate\AU\NoAutoUpdate=0`.
- `HKLM\SOFTWARE\Microsoft\EdgeUpdate`: `DoNotUpdateToEdgeWithChromium=1`, `InstallDefault=0`,
  `UpdateDefault=0`; rimossi i task `MicrosoftEdgeUpdateTaskMachineCore/UA`.
- `SystemRestore`: `DisableSR=1` + `vssadmin delete shadows /all /quiet`.
- `Session Manager\DisableWpbtExecution=1` (blocca il bloatware iniettato dal firmware WPBT).
- `Device Metadata\PreventDeviceMetadataFromNetwork=1`, `DriverSearching\SearchOrderConfig=1` (v47).
- `FileSystem\MaximumTunnelEntries=0`, `fsutil behavior set mftzone 2`.
- `wevtutil sl System /ms:8388608`, `Application /ms:8388608`.

Tutte le voci (tranne `SearchOrderConfig`/`UpdateNotificationLevel` dove non supportato da LGPO text)
sono anche in `cachywin_lgpo.txt`, riapplicato dal task settimanale e dal self-heal.

## Perché NON sono stati fatti (scelte prudenti)

- **`bam.sys` disabilitato**: effetto trascurabile e rischi su cronologia attività; lasciato attivo.
- **`KnownDLLs` con `vcruntime/msvcp/ucrtbase`**: sono in `System32` ma non sempre prettamente
  immutabili per Wine/UCRT; rischio di incompatibilità maggiore del beneficio; lasciato invariato.
- **Rimozione `WinRE.wim`**: utile ma la rimozione richiede surgery sul WIM che invaliderebbe il
  golden/update; tenuto per la prossima iterazione sul WIM (documentato in `BASELINE_VS_STANDARD.md`).
- **Compattazione LZX di `chocolatey\lib`**: su CachyWin non c'è Chocolatey (tutto offline in ISO).
- **Disattivazione timer dinamici/`useplatformclock`**: già gestiti da v31/v35 (`disabledynamictick yes`,
  `tscsyncpolicy enhanced`, `GlobalTimerResolutionRequests=1`).
- **Rimozione selettiva CBS/Speech/TTS, feature legacy**: già rimossi 12 capability in v33; ulteriore
  chirurgia CBS rimandata per non rompere servicing (WinSxS integro).
