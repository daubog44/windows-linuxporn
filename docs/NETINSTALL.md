# Netinstall (variante opzionale)

La ISO offline completa resta il default. Il netinstall è una ISO piccola che scarica il resto da un mirror HTTP
nella LAN. Richiede **rete cablata** (WinPE non gestisce il Wi-Fi).

## Licenza
Questa variante include l'**helper di licenza offline del proprietario** esattamente come la ISO offline: la cartella
`sources/oem/` (`oem.ps1` + `pkg/`, ~90 KB) resta sul supporto netinstall e il comando FirstLogon "OEM provisioning"
è presente nel `boot.wim`. Al deploy `run.cmd` ricopia `sources/oem` sulla partizione temporanea `CWNET` insieme agli
altri file di Setup; il comando FirstLogon esegue `oem.ps1` dalla stessa unità di `install.swm` (cioè `CWNET`), che
applica la licenza **in locale** tramite la Software Protection Platform (nessuna rete, nessun account). L'esito atteso
è `LicenseStatus=1`, come per la ISO offline: il check "Provisioning OEM Windows IoT LTSC" di `--verify` passa e
`LicenseStatus=1` è criterio di esito dell'E2E netinstall come per le altre varianti.
L'helper (`pkg/oem-provision.exe`) resta byte-identico al repo (`cmp` in `verify-netinstall.sh`, regola 10) e **non**
viene inserito dentro `boot.wim`: la WinPE resta snella (vive solo sul supporto, in `sources/oem`).

## Componenti
| Pezzo | Dove |
|---|---|
| Build / verifica | `iso/build-netinstall.sh`, `iso/verify-netinstall.sh` |
| Launcher WinPE | `iso/netinstall/run.cmd` (in `boot.wim`, `X:\sources\oem\run.cmd`) |
| Downloader | `control/cachywin-netget` (Rust, CRT statico) → `iso/netinstall/cachywin-netget.exe` |
| Elenco mirror | `iso/netinstall/mirror.txt` → `sources\netinstall\mirror.txt` sul supporto (modificabile su USB) |
| Server | `scripts/netinstall-mirror.sh start\|stop\|status` (porta 8099, sola lettura, con Range) |
| Contenuto mirror | `/var/lib/vz/netinstall/v39/` = `manifest.json`, `manifest.sig`, `blobs/<sha256>` |

## Flusso
1. WinPE avvia la rete e scarica il manifest. **Finché firma e mirror non sono validi il disco non viene toccato**: riprova ogni 15 s.
2. `prep.cmd` (lo stesso della ISO offline) sceglie e prepara il disco: **come la ISO offline, cancella il disco scelto**.
3. WIN11 viene ridotta di 8 GB e nasce la partizione temporanea `CWNET`, che fa da supporto locale per Setup.
4. `cachywin-netget fetch` scarica con ripresa (Range), 6 tentativi per file e fallback fra mirror; un file prende il
   nome definitivo solo dopo la verifica SHA256. Dopo un riavvio a metà download si riparte da lì.
5. Setup parte da `CWNET` con lo stesso unattend e gli stessi `$OEM$`.
6. Al primo avvio `V36-PostBootFinalize` elimina `CWNET` (controlla marcatore, disco e posizione) ed estende C:.
   Log in `C:\ProgramData\CachyWin\netinstall.log`.

## Sicurezza
Il trasporto è HTTP, l'autenticità viene dalla firma Ed25519 del manifest. Chiave privata solo sull'host
(`/root/cachywin-keys/netinstall_ed25519.pem`, 0600); la pubblica è in `boot.wim`. **Se la chiave si perde o cambia, le ISO
netinstall già fatte non accettano più i nuovi manifest**: fare un backup. Un manifest vecchio ma firmato resta accettato
(nessuna protezione dal rollback).

## Uso
```bash
bash iso/build-netinstall.sh            # da _v39.iso; ~2 min
bash scripts/netinstall-mirror.sh start # non sopravvive al riavvio dell'host
E2E_VARIANT=netinstall E2E_ISO=/var/lib/vz/template/iso/_v39_net.iso E2E_EXPECT_SHA=<sha> bash scripts/e2e-test.sh
```
- `_v39_net.iso`: CD/DVD, VM, Ventoy. Non ha la partizione FAT32: **scritta con `dd` su USB non si avvia**.
- `_v39_net_usb.img`: chiavetta UEFI (`dd` / Rufus in modalità DD).

## Partizione FAT32 duplicata
Nel netinstall è già tolta: i due supporti sono file separati. Nella ISO offline il taglio darebbe circa −6,4 GB
(12,86 → ~6,4 GB), ma `_v39.iso` scritta con `dd` non sarebbe più avviabile e da CD parte un GRUB che non trova la
configurazione: `efisys_noprompt.bin` di v35+ contiene lo shim+GRUB del Proxmox. Prima del taglio va quindi
ripristinato l'`efisys_noprompt.bin` Microsoft, come fa `build-netinstall.sh`.
