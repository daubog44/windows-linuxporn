# Audit di System32 e impronta Windows (CachyWin v46)

A che serve: sapere **cosa occupa spazio** in `System32`/WinSxS e quali componenti (Search, Edge, Defender,
Store, OneDrive, WMP, IE, Xbox, capability, feature, AppX, driver inbox) restano su una CachyWin pulita, per
decidere **tagli sicuri** (sempre con DISM/pacchetti + self-heal, mai `del` a mano in WinSxS).

Lo script `CachyWin-System32Audit.ps1` è **sola lettura**: non cancella e non modifica nulla. Produce
`C:\ProgramData\CachyWin\system32-audit.json` e `system32-audit.md`; il `.md` va copiato qui sotto.

## Come eseguirlo (su VM 9002 pulita)

Da amministratore, su un'installazione CachyWin v46 **appena fatta** (desktop Smooth, nessuna app aperta):

```powershell
& 'C:\Program Files\CachyWin\CachyWin-System32Audit.ps1'
# report completo in C:\ProgramData\CachyWin\system32-audit.md (e .json)
```

Tramite QEMU Guest Agent sulla VM 9002 (dal Proxmox, quando la VM è libera):

```bash
/root/qga.sh "& 'C:\\Program Files\\CachyWin\\CachyWin-System32Audit.ps1'"
# poi copiare C:\ProgramData\CachyWin\system32-audit.md nel blocco "Rapporto" qui sotto
```

## Rapporto

**Cattura reale (QGA, VM 9002, installazione netinstall v46 convergente — E2E v46 del 2026-12-29, commit `e89abc8`).**
Numeri misurati, non inventati. Audit di sola lettura via `/root/qga.sh` su System32/WinSxS.

- **System32**: **3,14 GB**, **14 399 file**.
- **WinSxS**: **6,76 GB** (store dei componenti — **non si tocca a mano**: solo DISM/StartComponentCleanup).

Sotto-cartelle di System32 più grandi (MB):

| MB | Cartella | Note |
|----|----------|------|
| 659 | `DriverStore` | driver inbox (vedi sotto) |
| 129 | `drivers` | driver caricati — **non toccare** |
| 126 | `config` | hive di registro — **non toccare** |
| 80 | `wbem` | WMI — **non toccare** |
| 56 | `winevt` | log eventi (si riducono da soli) |
| 46 | `en-US` | risorse MUI inglese (lingua di sistema) |
| 42 | `migwiz` | migrazione profili — candidato |
| 39 / 34 | `CatRoot` / `catroot2` | firme catalogo — **non toccare** |
| 29 | `spool` | stampa (Spooler resta) |
| 27 | `IME` | input CJK — candidato se non servono cinese/giapponese/coreano |
| 17 | `F12` | DevTools di Edge — candidato |

File singoli più grandi: `SOFTWARE`/`COMPONENTS`/`OBJECTS.DATA` (hive, non toccare), `netwfw*.dat`/`mtkwlan.dat`/`Netwfw10.dat`
(firmware Wi-Fi inbox), `vmfirmwarehcl.dll`/`vmms.exe` (Hyper-V, si tiene), `edgehtml.dll`/`mshtml.dll` (legacy IE/MSHTML),
`Windows.UI.Xaml.dll`.

### Candidati e decisione v46

Cartelle MUI di lingue non usate (circa **75** `xx-YY` oltre a `en-US`/`it-IT`: `af-ZA … zh-TW`), più `migwiz`, `IME`, `F12`,
e i legacy `edgehtml/mshtml`. **Decisione v46: rimozione NON eseguita.** Motivi: sono referenziati da WinSxS/servicing e la
regola 3 impone di validare ogni taglio di System32 con `--verify` + `scripts/e2e-test.sh` su un'installazione pulita, cioè un
altro ciclo build+E2E completo; a ridosso del rilascio il rischio (rompere Windows Update/servicing, ISO universale) supera il
guadagno (System32 è già a 3,14 GB e la RAM a riposo è < 1 GB). I candidati restano elencati qui per una pulizia mirata in v47,
sempre con DISM/pacchetti + self-heal, mai `del` a mano in WinSxS. Mai rimuovere Windows Update / WinRE / WinSxS.

> Nota: questa cattura è un audit manuale via QGA. Lo script `CachyWin-System32Audit.ps1` (incluso, sola lettura) produce un
> rapporto più strutturato (`system32-audit.{json,md}`) con capability/feature/AppX/driver: eseguirlo su una VM pulita quando
> serve il dettaglio completo prima di un eventuale taglio in v47.
