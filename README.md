# CachyWin — Windows 11 IoT Enterprise LTSC 2024 custom ISO (v36)

Repository Git unico per tutto il progetto CachyWin: pipeline ISO, payload Windows, app GPUI
(**Orbit**), golden image, validazione e pipeline di rilascio.

- **Repo locale (Windows):** `C:\Users\daubog44\CachyWin`
- **Mirror Proxmox:** `/root/cachywin-repo` + bare repo `/root/cachywin.git`
- **Ultima ISO:** `/var/lib/vz/template/iso/_v36.iso` (+ `_v36_usb8g.img`)
- **Changelog completo:** [`CHANGELOG.md`](CHANGELOG.md) — **Regole agenti:** [`AGENTS.md`](AGENTS.md)

## Struttura

| Percorso | Contenuto |
|---|---|
| `iso/build-v36.sh`, `iso/verify-v36.sh` | build + verifica ISO/USB (2 layer: ISO9660 + partizione FAT32 appesa) |
| `iso/assets/` | payload iniettato in `sources/$OEM$/$1/` (script PowerShell, `tools/orbit.exe`, README, changelog) |
| `control/cachywin-control/` | sorgente di **Orbit** (Rust + GPUI 0.2.2): centro di controllo e CLI `--verify` |
| `control/cachywin-shell/` | shell di sessione: sfondo, icone, scorciatoie, sorveglianza di Smooth |
| `golden/` | pipeline golden image (Audit Mode → sysprep → wimlib capture → ISO golden) |
| `scripts/release.sh` | pipeline rilascio: build → verify → manifest SHA256 → git commit/tag/push |
| `docs/` | valutazione v35, release notes v36, manutenzione, baseline vs ISO standard, provisioning OEM (`docs/OEM_FOLDER.md`) |
| `archive/v35/` | payload v35 congelato per confronto |
| `releases/manifest.json` | versioni, dimensioni, SHA256, metriche |

## Comandi principali

```powershell
# prima della build, sull'host: scarica e verifica le app incluse (~1,9 GB, fuori da git)
bash scripts/fetch-apps.sh

# locale (git portable in C:\Users\daubog44\.tools\MinGit\cmd\git.exe)
cd C:\Users\daubog44\CachyWin
git log --oneline

# build + verifica su Proxmox (dentro /root/cachywin-repo)
bash scripts/release.sh v36
```

## Verifica rapida nel sistema installato

```
orbit.exe --verify
schtasks /Run /TN CachyWin-Maintenance        # esegue subito il task settimanale (SYSTEM)
```

## Documentazione

[Barra e scrivania](docs/SHELL.md) · [App incluse](docs/APPS.md) · [Scorciatoie](docs/SHORTCUTS.md) · [Aggiornamenti](docs/UPDATES.md) ·
[Backup](docs/BACKUP.md) · [Servizi](docs/SERVICES.md) · [Manutenzione](docs/MAINTENANCE.md) · [Cartella Dev e NAS](docs/DEV_NAS.md) ·
[WinRust](docs/WINRUST.md) · [Claude Code](docs/CLAUDE_CODE.md) · [Note](docs/NOTES.md) · [GPU e Vulkan](docs/GPU_VULKAN.md) ·
[Dotfiles](dotfiles/README.md) · [Prova su PC reale](docs/PHYSICAL_PC_TEST.md) · [Differenze dalla ISO standard](docs/BASELINE_VS_STANDARD.md) · [Roadmap](docs/ROADMAP.md)

## Stato v36

Vedi [`docs/V36_RELEASE_NOTES.md`](docs/V36_RELEASE_NOTES.md) e `releases/manifest.json`.
