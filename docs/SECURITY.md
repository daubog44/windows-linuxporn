# Sicurezza (CachyWin)

CachyWin usa il **motore firewall di Windows** (servizi `MpsSvc` + `BFE`), senza firewall di terze parti
residente: niente HVCI da spegnere, niente rischio di BSOD o di rotture con gli anti-cheat. La GUI moderna è
nella pagina **Sicurezza** di Orbit, che parla con `INetFwPolicy2` tramite `CachyWin-Firewall.ps1`.

## Pagina Sicurezza di Orbit

- **Stato**: firewall per profilo (dominio/privato/pubblico), motore `MpsSvc`/`BFE`, **Secure Boot**, **VBS**
  (sicurezza basata su virtualizzazione), antivirus registrati nel Centro sicurezza.
- **Firewall per profilo**: Accendi/Spegni per rete aziendale, privata, pubblica; mostra l'azione
  predefinita in ingresso/uscita.
- **Permetti un programma**: scegli un `.exe` e Orbit crea una regola in ingresso «CachyWin» (gruppo `CachyWin`).
- **Antivirus**: elenco di ciò che è registrato (Microsoft Defender è **assente** in CachyWin). Pulsante per
  installare **Bitdefender Free** (facoltativo) da UniGetUI o dal sito.
- **Esperti**: Sandboxie-Plus (isolamento), simplewall (regole dettagliate), opzionali da UniGetUI.

## CachyWin-Firewall.ps1

```powershell
.\CachyWin-Firewall.ps1 -Status [-Json]              # stato -> C:\ProgramData\CachyWin\security-last.json
.\CachyWin-Firewall.ps1 -Profile private -Set off    # domain|private|public|all ; on|off  (amministratore)
.\CachyWin-Firewall.ps1 -AllowApp "C:\...\app.exe"   # regola in ingresso per un programma (amministratore)
.\CachyWin-Firewall.ps1 -RemoveRule "CachyWin - app" # toglie una regola per nome (amministratore)
```

Il motore è `HNetCfg.FwPolicy2` (COM `INetFwPolicy2`): funziona su tutte le edizioni, anche senza il modulo
`NetSecurity`. Lo stato (lettura) non richiede amministratore; accendere/spegnere e aggiungere regole sì.

## Antivirus: Bitdefender Free (facoltativo)

Non è incluso nella ISO (nessun installer offline stabile da impacchettare). Si installa da **UniGetUI**
(`Bitdefender.Bitdefender` / Bitdefender Free) o dal sito. Costo misurato altrove: ~190 MB di RAM a riposo e
avvio un po' più lento; verifica che si registri nel Centro sicurezza di Windows. **ClamShield** (beta,
Electron) non è adatto come antivirus principale. **Sandboxie-Plus** è utile per isolare un programma (da
testare con gli anti-cheat).

## Secure Boot e certificato 2023 (rischio P0 da verificare)

Il certificato «Microsoft Windows Production PCA 2011» che firma il bootloader scade nel 2026. I PC aggiornati
ricevono la CA **«Windows UEFI CA 2023»** nel database Secure Boot (`db`); senza, un bootloader firmato con la
nuova CA non parte con Secure Boot attivo. Da verificare su hardware reale (p29/proprietario): che la ISO
avvii con Secure Boot attivo e che l'aggiornamento del `db` (KB5025885) sia applicato o applicabile.

## Da provare (p29 / proprietario)

- Firewall: spegni/accendi un profilo da Orbit, aggiungi un permesso programma, verifica con `netsh advfirewall`.
- WSL2/Docker, Hyper-V, stampa (Spooler), Bluetooth, SMB on-demand funzionano dopo le modifiche al firewall.
- Bitdefender Free installato da UniGetUI su VM con rete: registrazione nel Centro sicurezza, RAM a riposo.
- Secure Boot attivo su PC reale (HP 255 G8) con CA 2023.
