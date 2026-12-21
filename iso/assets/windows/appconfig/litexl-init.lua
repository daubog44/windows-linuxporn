-- CachyWin v39 - Lite XL as an everyday notepad (%USERPROFILE%\.config\lite-xl\init.lua)
-- Code goes to Zed; Lite XL is tuned to open .txt/.log/.ini & co. instantly with a plain, notepad-like UI.
local core = require "core"
local config = require "core.config"
local style = require "core.style"

core.reload_module("colors.onedark")         -- same palette as Zed's One Dark

-- Notepad-like: no file tree, toolbar, autocomplete or workspace restore
config.plugins.treeview = false
config.plugins.toolbarview = false
config.plugins.autocomplete = false
config.plugins.workspace = false
config.plugins.lineguide = false

-- Word wrap on by default (bundled linewrapping plugin)
config.plugins.linewrapping = { enable_by_default = true, mode = "word" }
config.plugins.trimwhitespace = { enabled = false }

config.fps = 60
config.transitions = false                     -- no scroll/fade animations
config.max_log_items = 50
config.line_limit = 120
config.indent_size = 4
config.tab_type = "soft"
style.code_font = renderer.font.load(DATADIR .. "/fonts/JetBrainsMono-Regular.ttf", 14 * SCALE)
