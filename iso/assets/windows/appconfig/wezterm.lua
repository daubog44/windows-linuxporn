-- CachyWin v43 - WezTerm defaults (%USERPROFILE%\.wezterm.lua, live-reloaded on save)
-- Goals: light on resources, Windows-Terminal-like ergonomics, no clash with GlazeWM (Alt / Alt+Shift)
-- or with AltGr on European layouts (Ctrl+Alt+letter types @ # [ ] on Italian keyboards).
local wezterm = require 'wezterm'
local config = wezterm.config_builder()
local act = wezterm.action

-- Offline / first-boot safety and low idle cost
config.check_for_updates = false
config.warn_about_missing_glyphs = false
-- OpenGL is the lightest renderer, but without a real GPU driver (VM, first boot, remote session) it is too old and no
-- window opens: there, and only there, use WebGpu on Windows' software adapter.
config.max_fps = 120
config.front_end = 'OpenGL'
if wezterm.gui then
  local ok, gpus = pcall(wezterm.gui.enumerate_gpus)
  if ok and #gpus > 0 then
    local real = false
    for _, g in ipairs(gpus) do real = real or g.device_type ~= 'Cpu' end
    if not real then
      config.front_end = 'WebGpu'
      config.max_fps = 30
    end
  end
end
config.animation_fps = 1
config.cursor_blink_rate = 0
config.default_cursor_style = 'SteadyBar'
config.scrollback_lines = 10000

-- Shell: Windows PowerShell; launcher (Ctrl+Shift+L or right-click "+") also offers Claude Code, cmd and WSL
config.default_prog = { 'powershell.exe', '-NoLogo' }
config.launch_menu = {
  { label = 'PowerShell', args = { 'powershell.exe', '-NoLogo' } },
  { label = 'Claude Code', args = { 'claude.exe' }, cwd = wezterm.home_dir .. '\\Dev' },
  { label = 'Command Prompt', args = { 'cmd.exe' } },
  { label = 'WSL (CachyWin-Ubuntu)', args = { 'wsl.exe', '-d', 'CachyWin-Ubuntu' } },
}

-- Look
-- colours, opacity and backdrop: these four lines are rewritten by Orbit > Temi (CachyWin-Theme.ps1)
config.color_scheme = 'Catppuccin Mocha'
config.colors = { background = '#0f151c', cursor_bg = '#2dd4bf', cursor_border = '#2dd4bf' }
config.win32_system_backdrop = 'Acrylic'
config.font = wezterm.font_with_fallback { 'JetBrains Mono', 'Consolas' }  -- JetBrains Mono ships inside WezTerm
config.font_size = 10.5
config.window_background_opacity = 0.94
config.enable_scroll_bar = false
config.use_fancy_tab_bar = false
config.hide_tab_bar_if_only_one_tab = true
config.window_padding = { left = 6, right = 6, top = 4, bottom = 4 }
config.initial_cols = 120
config.initial_rows = 32
config.adjust_window_size_when_changing_font_size = false  -- Ctrl+=/- zoom the text, not the window (tiling-friendly)

-- Behaviour
config.window_close_confirmation = 'NeverPrompt'
config.audible_bell = 'Disabled'

-- Keys: Windows conventions first. Ctrl+C copies when text is selected, otherwise sends ^C; Ctrl+V pastes.
-- WezTerm built-ins kept: Ctrl+Shift+F search, Ctrl+Shift+Space quick-select, Ctrl+Shift+P command palette.
config.keys = {
  { key = 'c', mods = 'CTRL', action = wezterm.action_callback(function(window, pane)
      if window:get_selection_text_for_pane(pane) ~= '' then
        window:perform_action(act.CopyTo 'Clipboard', pane)
        window:perform_action(act.ClearSelection, pane)
      else
        window:perform_action(act.SendKey { key = 'c', mods = 'CTRL' }, pane)
      end
    end) },
  { key = 'v', mods = 'CTRL', action = act.PasteFrom 'Clipboard' },
  { key = 'd', mods = 'CTRL|SHIFT', action = act.SplitHorizontal { domain = 'CurrentPaneDomain' } },  -- split right
  { key = 'e', mods = 'CTRL|SHIFT', action = act.SplitVertical { domain = 'CurrentPaneDomain' } },    -- split down
  { key = 'w', mods = 'CTRL|SHIFT', action = act.CloseCurrentPane { confirm = false } },
  { key = 't', mods = 'CTRL|SHIFT', action = act.SpawnTab 'CurrentPaneDomain' },
  { key = 'l', mods = 'CTRL|SHIFT', action = act.ShowLauncher },
  { key = 'z', mods = 'CTRL|SHIFT', action = act.TogglePaneZoomState },
  { key = 'LeftArrow', mods = 'CTRL|SHIFT', action = act.ActivatePaneDirection 'Left' },
  { key = 'RightArrow', mods = 'CTRL|SHIFT', action = act.ActivatePaneDirection 'Right' },
  { key = 'UpArrow', mods = 'CTRL|SHIFT', action = act.ActivatePaneDirection 'Up' },
  { key = 'DownArrow', mods = 'CTRL|SHIFT', action = act.ActivatePaneDirection 'Down' },
}

-- Mouse: right-click pastes (like Windows Terminal / conhost), Ctrl+click opens links
config.mouse_bindings = {
  { event = { Down = { streak = 1, button = 'Right' } }, mods = 'NONE', action = act.PasteFrom 'Clipboard' },
  { event = { Up = { streak = 1, button = 'Left' } }, mods = 'CTRL', action = act.OpenLinkAtMouseCursor },
}

return config
