# Prova su PC reale (v49)

Riferimento: **HP 255 G8** (Ryzen 5 5500U, grafica AMD, 8 GB, Wi-Fi RTL8852AE). La VM non ha scheda video, Wi-Fi, Bluetooth, batteria o stampante: qui si
prova ciò che manca. **L'installazione cancella il disco scelto.**

## 1. Prima di iniziare

- [ ] Immagine del disco con Veeam su NAS o disco esterno, e **Recovery Media avviata almeno una volta** su questo PC
- [ ] Copia a parte di: chiavi SSH, profilo di Helium (`%LOCALAPPDATA%\imput\Helium\User Data`), cartelle di lavoro
- [ ] Chiave BitLocker salvata, se il disco è cifrato
- [ ] Alimentatore collegato. Dischi USB esterni staccati, tranne la chiavetta
- [ ] Foto delle schermate del BIOS (F10): Secure Boot, ordine di avvio
- [ ] La v49 e' uscita il 2026-01-02: voci in `releases/manifest.json` con gli SHA-256 (`_v49.img` `ee4a2c0d`, `CachyWin-v49-net.iso` `7ef6dbf1`). Mirror `/v49` attivo sull'host

## 2. Chiavetta: una delle due strade

| | A. Immagine completa | B. Netinstall |
| --- | --- | --- |
| File | `_v49.img` (circa 8 GB) | `CachyWin-v49-net.iso` (circa 0,8 GB) |
| Chiavetta | 32 GB, scritta per intero | Ventoy: si copia il file |
| Rete durante l'installazione | no | **cavo** verso il mirror |
| Quando | prima prova, consigliata | per provare il netinstall |

**A.** Rufus in modalità *Immagine DD*, oppure balenaEtcher. Prima controllare: `Get-FileHash _v49.img` uguale al manifest.

**B.** Sull'host `bash scripts/netinstall-mirror.sh start` (non sopravvive al riavvio). Dal PC, prima di riavviare:
`curl.exe -I http://192.168.0.200:8099/v49/manifest.json` deve dare **200**. Con 404 il mirror v49 non è pronto. Finché il mirror non risponde il disco non viene toccato.
Con Secure Boot, Ventoy chiede una volta di registrare la sua chiave.

Avvio sull'HP: **F9**, scegliere la chiavetta in modalità UEFI, Secure Boot **acceso**.

## 3. Primo giro, 15 minuti

Terminale da amministratore.

- [ ] `orbit --verify`: **FAIL=0**
- [ ] `devmgmt.msc`: nessun triangolo giallo
- [ ] Secure Boot e CA 2023:

```powershell
Confirm-SecureBootUEFI
[Text.Encoding]::ASCII.GetString((Get-SecureBootUEFI db).bytes) -match 'Windows UEFI CA 2023'
```

  Il primo deve dire `True`. Il secondo dice se il firmware ha il certificato nuovo: con `False` annotarlo, aggiornare il BIOS HP e Windows, poi ripetere.
- [ ] Windows Update: cercare finché non c'è altro, riavviare. Deve arrivare il **driver AMD**: `Get-CimInstance Win32_VideoController | Select Name, DriverVersion, DriverDate`.
      «Microsoft Basic Display Adapter» = non arrivato: *Opzioni avanzate, Aggiornamenti facoltativi*
- [ ] `vulkaninfo --summary`: il nome della scheda AMD, non `llvmpipe`
- [ ] Riavviare e ripetere `orbit --verify`

## 4. Hardware

- [ ] **Wi-Fi**: si collega, regge un download da 1 GB, torna dopo la sospensione
- [ ] **Bluetooth**: cuffie (audio e microfono), mouse
- [ ] **Stampante** vera, USB o di rete. Con la v49 provare anche «Microsoft Print to PDF»
- [ ] Audio, microfono, webcam, tasti volume e luminosità
- [ ] Sospensione e ripresa, coperchio, batteria
- [ ] Secondo monitor: ogni voce di Win+P, barra Smooth su entrambi, scala 125% e 150%
- [ ] Cartella SMB, `wsl`, poi `docker run --rm hello-world`
- [ ] Un gioco con anti-cheat e uno Vulkan

**Grafica**

- [ ] **HAGS**: Impostazioni, Schermo, Grafica. Se la voce manca, scheda o driver non lo supportano: non è un errore
- [ ] **MPO**: video a schermo intero in Helium, poi una finestra sopra. Con sfarfallii o schermo nero: Orbit, *Ottimizzazioni*, spegnere MPO e riavviare
- [ ] **HDR**: solo con un monitor HDR esterno. Win+Alt+B può non rispondere senza Game Bar: usare Impostazioni

**PC Intel dall'11a generazione (non l'HP): VMD.** Mai provato su hardware vero.

- [ ] VMD **acceso** nel BIOS: Setup vede il disco, primo avvio, WinRE (`reagentc /info`), aggiornamento cumulativo
- [ ] `logman query IntelRST -ets` deve dire che la sessione non esiste, anche dopo un aggiornamento del driver
- [ ] Se Setup non vede il disco: **non** cambiare VMD su un Windows già installato, non si avvierebbe più. Foto dell'errore e fermarsi

## 5. Helium

- [ ] Aprirlo da: menu Start, pin di Smooth, Alt+B, un link in un'altra app. Ogni volta `helium://version` mostra `BackForwardCacheSize`, `--load-extension` e, con 8 GB, `--renderer-process-limit=4`
- [ ] Dieci schede vere, attendere 20 minuti: quelle ferme si ricaricano al clic; restano sveglie le fissate, con audio o con testo scritto
- [ ] **Dopo un aggiornamento di Helium** (menu, Informazioni): dalla v49 basta aprire un link o rifare l'accesso, poi Start apre di nuovo con i flag. Nella v48 si sistema la domenica
- [ ] DRM: un film su un servizio in abbonamento con Helium ufficiale. Annotare la qualità

## 6. Backup e RAM

- [ ] Veeam da Orbit: backup dell'immagine sul NAS, Recovery Media, ripristino di **un file**
- [ ] Riavviare, accedere, non toccare nulla per 10 minuti, poi leggere la RAM

**Quanta RAM aspettarsi.** Gli 841 MB sono di una VM da 4 GB. Qui ci sono 8 GB (circa 41 MB in più di database PFN), il driver AMD, Wi-Fi e Bluetooth: può superare 1 GB
senza che sia un errore. Nessuno l'ha ancora misurato: il numero serve proprio a questo ([RAM.md](RAM.md)).

## 7. Problemi noti

| Problema | Cosa fare |
| --- | --- |
| «Microsoft Print to PDF» non c'è (evento 359, errore 587) | v47 e v48. Risolto nella v49 ([PRINT_TO_PDF.md](PRINT_TO_PDF.md)); prima, salvare in PDF da Helium |
| Build di Helium del canale `cachy` | non esiste ancora. Non sarà firmata: avvisi SmartScreen e DRM ridotto. Tenere quella ufficiale |
| VMD | non provato su Intel vero |
| Bluetooth, audio | in VM provato solo l'avvio dei servizi |
| Setup fermo sul netinstall | cavo e mirror: `curl` del punto 2. Il Wi-Fi in WinPE non basta |

## 8. Cosa raccogliere

Con `cachywin-memprobe.exe` del repository copiato in `C:\ProgramData\CachyWin`, da amministratore:

```powershell
$d = "$env:USERPROFILE\Desktop\cachywin-test"; $null = mkdir $d -Force
& 'C:\Program Files\CachyWin\orbit.exe' --verify --json --out "$d\verify.json"
& 'C:\Program Files\CachyWin\CachyWin-System32Audit.ps1' -Quick
Copy-Item C:\ProgramData\CachyWin\*.json, C:\ProgramData\CachyWin\*.md, C:\Windows\Logs\CachyWin-*.log $d -EA SilentlyContinue
Get-Process | Sort-Object PM -Descending | Select-Object -First 60 Name, Id, @{n='PrivMB';e={[int]($_.PM/1MB)}}, @{n='WSMB';e={[int]($_.WS/1MB)}} | Export-Csv "$d\idle-top60.csv" -NoTypeInformation
& C:\ProgramData\CachyWin\cachywin-memprobe.exe --pfn --json > "$d\memprobe.json"
Get-CimInstance Win32_PnPEntity | Where-Object ConfigManagerErrorCode -ne 0 | Select-Object Name, DeviceID, ConfigManagerErrorCode | Export-Csv "$d\dispositivi-con-errori.csv" -NoTypeInformation
```

Leggere la RAM **prima** del resto: PowerShell e l'audit la alzano. Prima di spedire la cartella guardare i file: contengono nome del PC, utente e programmi.

## 9. Se qualcosa va storto

- **Barra assente**: Ctrl+Maiusc+Esc, nuova attività, `explorer.exe`; poi, da amministratore, `CachyWin-Smooth.ps1 -Mode hybrid` e nuovo accesso.
- **Schermo nero dopo un driver**: modalità provvisoria, Gestione dispositivi, *Ripristina driver*.
- **Non si avvia**: Recovery Media di Veeam e ripristino dell'immagine del punto 1.
- Orbit, *Diagnostica*, prepara un rapporto da allegare.

Resta anche da provare con un account vero: **Claude Code** (menu Start, accesso, `rtk gain` dopo una giornata, [CLAUDE_CODE.md](CLAUDE_CODE.md)).
