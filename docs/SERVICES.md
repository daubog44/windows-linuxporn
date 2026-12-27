# Servizi e attività pianificate (v43)

Regola: si spegne solo ciò che su questa installazione non serve a nessuno, e mai ciò che serve a Windows Update, manutenzione dei
componenti, Hyper-V, WSL2, Docker, stampa, Bluetooth, condivisioni SMB, audio, rete o anti-cheat. Tutto si può riaccendere.

Li applica `CachyWin-MemoryProfile.ps1` al primo avvio; il self-heal (dopo Windows Update) e la manutenzione settimanale lo ripetono.

## Spenti nella v42

| Servizio | Cosa fa | Perché è spento |
| --- | --- | --- |
| `WpcMonSvc` | Controllo genitori | serve un account Microsoft per la famiglia; qui gli account sono locali |
| `NaturalAuthentication` | sblocco con segnali da altri dispositivi | nessun dispositivo associato, componente non usato |
| `AssignedAccessManagerSvc` | modalità chiosco | non usata |
| `SEMgrSvc` | pagamenti e NFC | nessuna app di pagamento |
| `PushToInstall` | installazioni ordinate dallo Store sul web | non c'è lo Store |

## Spenti già prima

| Servizi | Perché |
| --- | --- |
| `WalletService`, `PhoneSvc`, `SmsRouter`, `RetailDemo`, `perceptionsimulation`, `workfolderssvc`, `WSAIFabricSvc`, `McpManagementService` | funzioni assenti o mai usate su un PC da scrivania |
| `WSearch` | indicizza di continuo; al suo posto rust-search |
| `CDPSvc`, `WpnService`, `lfsvc`, `MapsBroker`, `dmwappushservice`, `wisvc` | sincronizzazione cloud, notifiche push, posizione, mappe, telemetria, Insider |
| `DPS`, `WdiServiceHost`, `WdiSystemHost`, `PcaSvc`, `DusmSvc`, `TrkWks` | diagnostica automatica e statistiche |
| `DoSvc` | scambio di aggiornamenti con altri PC; Windows Update scarica comunque |
| `SSDPSRV`, `upnphost`, `lmhosts`, `RemoteRegistry`, `RemoteAccess`, `NetTcpPortSharing`, `shpamsvc` | rete esposta e non necessaria |
| `edgeupdate`, `edgeupdatem`, `wscsvc` | Edge e Defender non ci sono |
| `AppVClient`, `UevAgentService`, `DialogBlockingService`, `MsKeyboardFilter` | spenti da Windows stesso |

## Accesi solo quando servono

| Servizio | Chi lo avvia |
| --- | --- |
| `vmms` | Orbit, *Avvio e servizi*, o `net start vmms`. WSL2 e Docker non ne hanno bisogno |
| `WSLService` | `wsl.exe` |
| `ssh-agent` | `Start-Service ssh-agent` |
| `ShellHWDetection` | solo AutoPlay: chiavette e dischi si montano comunque |
| `WlanSvc` | automatico se il PC ha il Wi-Fi |

## WSL si spegne da solo

Con Docker, WSL tiene occupato circa 1 GB anche quando nessuno lo usa. Il task `CachyWin-WslIdle` controlla ogni 5 minuti e lo spegne dopo
15 minuti di riposo. Non lo spegne se c'è un terminale WSL aperto o un programma Linux che non sia un servizio di base: container, database,
compilazioni. Nel dubbio lo lascia acceso.

| VM 9002, 4 GB | RAM usata |
| --- | --- |
| WSL acceso con Docker, nessun container | 2123 MB |
| dopo lo spegnimento | 1146 MB |

Tempi in Orbit, *Avvio e servizi*: 15 minuti, un'ora, mai. Subito: Orbit, *Sviluppo*, **Spegni WSL**. `autoMemoryReclaim=gradual` restituisce
una parte della memoria anche mentre WSL è acceso.

## Tenuti di proposito

| Servizi | Perché |
| --- | --- |
| `wuauserv`, `UsoSvc`, `BITS`, `TrustedInstaller`, `CryptSvc`, `sppsvc` | aggiornamenti, componenti, licenza |
| `HvHost`, `HNS`, `nvagent`, `SharedAccess`, `iphlpsvc`, `PolicyAgent` | reti di WSL2, Docker e Hyper-V |
| `Spooler`, `bthserv`, `LanmanServer`, `LanmanWorkstation` | stampa, Bluetooth, SMB. Stampa, Bluetooth e SMB si spengono da Orbit |
| `SysMain` | gestisce la compressione della memoria |
| `Audiosrv`, `AudioEndpointBuilder`, `Themes`, `FontCache`, `TextInputManagementService` | audio, aspetto, tastiera |
| `StateRepository`, `AppXSvc`, `ClipSVC`, `TokenBroker` | Screenbox, NanaZip, FluentWeather e Impostazioni |
| `BFE`, `mpssvc` | firewall |

## Attività pianificate

Sono disattivate, non cancellate, 45 attività: Family Safety, telemetria, ripristino dal cloud, Device Directory, Push to Install, scansioni
dello Store, protezione EDP, mappe, assistenza remota. L'elenco esatto è in `CachyWin-MemoryProfile.ps1`, sezione 5. Restano attive quelle
di Windows Update, ora, licenze, TPM, certificati, TRIM, WinRE, Wi-Fi e stampa.

Avvii automatici: `cachywin-shell` apre Smooth, GlazeWM e ciò che l'utente ha attivato. UniGetUI e Filee aggiungerebbero da soli una voce:
resta spenta. Si controllano da Orbit, *Avvio e servizi*.

## Tornare indietro

- Da Orbit: ogni voce ha *Annulla*.
- Un servizio: `Set-Service WpcMonSvc -StartupType Manual`. Il self-heal lo rispegne: per tenerlo acceso togliere il nome dall'elenco in
  `C:\Program Files\CachyWin\CachyWin-MemoryProfile.ps1`.
- Un'attività: `Enable-ScheduledTask -TaskPath '\Microsoft\Windows\Maps\' -TaskName MapsUpdateTask` (stessa nota).

Provato su VM 9002: i cinque servizi nuovi spenti, manutenzione e self-heal riusciti, `orbit --verify` senza errori.
