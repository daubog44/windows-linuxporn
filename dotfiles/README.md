# Dotfiles di CachyWin

La configurazione dei programmi, coordinata con i temi di Orbit. I file stanno in un posto solo,
[`iso/assets/windows/appconfig/`](../iso/assets/windows/appconfig), da dove li prendono la ISO, l'updater e lo script; qui c'è la guida.

| Programma | Modello | Nel profilo dell'utente |
| --- | --- | --- |
| WezTerm | `wezterm.lua` | `.wezterm.lua` |
| Zed | `zed-settings.json`, `zed-themes/*.json` | `AppData\Roaming\Zed\` |
| Starship | `starship.toml` | `.config\starship.toml` |
| GlazeWM | `glazewm-config.yaml` | `.glzr\glazewm\config.yaml` |
| Smooth | `smooth-config.toml` | `AppData\Local\Smooth\config.toml` |
| PowerShell | `powershell-profile.ps1` | `Documents\WindowsPowerShell\profile.ps1` |
| RustyFiles, Filee | `rustyfiles-settings.toml`, `filee-settings.json` | `AppData\Roaming\` |
| Claude Code | `claude/` | `.claude\` ([guida](../docs/CLAUDE_CODE.md)) |

L'elenco esatto è `appconfig/files.json`. Temi e sfondi: `iso/assets/windows/themes`, `iso/assets/windows/wallpapers`.

## Uso

Da Orbit, *Aspetto*, oppure:

```powershell
cd 'C:\Program Files\CachyWin'
.\CachyWin-Dotfiles.ps1 -Status                   # originali, modificati, mancanti
.\CachyWin-Dotfiles.ps1 -Apply [-Only wezterm]    # rimette quelli di CachyWin, dopo una copia dei tuoi
.\CachyWin-Dotfiles.ps1 -Restore                  # torna alla copia piu' recente
.\CachyWin-Dotfiles.ps1 -Export C:\miei-dotfiles  # i tuoi file, pronti per un repository
.\CachyWin-Dotfiles.ps1 -Import C:\miei-dotfiles
.\CachyWin-Theme.ps1 -FromWallpaper               # colori dallo sfondo attuale
```

- `-Apply` ripetuto senza differenze non fa niente. La manutenzione settimanale non tocca i file che hai modificato.
- Accessi, chiavi e cronologia non sono nell'elenco e non vengono mai copiati.

## Crediti e licenze

| Progetto | Licenza | Cosa c'è qui |
| --- | --- | --- |
| [Catppuccin](https://github.com/catppuccin/catppuccin), [catppuccin/zed](https://github.com/catppuccin/zed) | MIT | colori dei temi Mocha e Macchiato; tema per Zed, copiato com'è |
| [Rosé Pine](https://github.com/rose-pine/rose-pine-theme), [rose-pine/zed](https://github.com/rose-pine/zed) | MIT | colori del tema Rosé Pine; temi per Zed, copiati come sono |
| [claude-plugins-official](https://github.com/anthropics/claude-plugins-official) | Apache-2.0 | quattro plugin per Claude Code, senza i README |
| [RTK](https://github.com/rtk-ai/rtk) | Apache-2.0 | testo di `RTK.md` e comando dell'hook |
| [HyDE](https://github.com/HyDE-Project/HyDE), [end-4/dots-hyprland](https://github.com/end-4/dots-hyprland) | GPL-3.0 | solo l'idea dei colori presi dallo sfondo; nessun codice |

Le licenze sono accanto ai file copiati. Gli sfondi sono originali: li disegna `scripts/make-wallpapers.ps1`.
