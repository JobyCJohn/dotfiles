local wezterm = require("wezterm")
local status = require("dotfiles.status")
local plugins = require("dotfiles.plugins")
local config = wezterm.config_builder()

-- Core behavior and GPU rendering
config.automatically_reload_config = true
config.front_end = "WebGpu"
config.webgpu_power_preference = "HighPerformance"
config.audible_bell = "Disabled"
config.scrollback_lines = 50000
config.window_close_confirmation = "NeverPrompt"

-- Shell selection
local function find_pwsh()
    local found_on_path, path_output = wezterm.run_child_process({ "where.exe", "pwsh.exe" })
    if found_on_path and path_output then
        for path in path_output:gmatch("[^\r\n]+") do
            return path
        end
    end

    local program_files = os.getenv("ProgramFiles")
    if program_files then
        local powershell = program_files:gsub("\\", "/") .. "/PowerShell/"
        local candidates = wezterm.glob(powershell .. "7/pwsh.exe") or {}
        if #candidates == 0 then
            candidates = wezterm.glob(powershell .. "*/pwsh.exe") or {}
        end
        if #candidates > 0 then
            return candidates[1]
        end
    end

    return "powershell.exe"
end

if wezterm.target_triple:find("windows") then
    config.default_prog = { find_pwsh(), "-NoLogo" }
    config.unix_domains = {
        { name = "persistent", socket_path = wezterm.home_dir .. "/.wezterm-persistent.sock" },
    }
    config.default_gui_startup_args = { "connect", "persistent" }
end

-- Appearance and hyperlinks
local extra_hyperlink_rules = {
    { regex = "\\((\\w+://\\S+)\\)", format = "$1", highlight = 1 },
    { regex = "\\[(\\w+://\\S+)\\]", format = "$1", highlight = 1 },
    { regex = "\\{(\\w+://\\S+)\\}", format = "$1", highlight = 1 },
    { regex = "<(\\w+://\\S+)>", format = "$1", highlight = 1 },
    { regex = "[^(]\\b(\\w+://\\S+[)/a-zA-Z0-9-]+)", format = "$1", highlight = 1 },
    { regex = "\\b\\w+@[\\w-]+(\\.[\\w-]+)+\\b", format = "mailto:$0" },
}

config.font = wezterm.font_with_fallback({
    "MesloLGL Nerd Font Mono",
    "Consolas",
})
config.font_size = 10.0
config.adjust_window_size_when_changing_font_size = false

config.color_scheme = "Catppuccin Mocha"
config.default_cursor_style = "SteadyBlock"
config.colors = {
    cursor_bg = "#f5e0dc",
    cursor_border = "#f5e0dc",
    cursor_fg = "#1e1e2e",
}

config.window_background_opacity = 1.0
config.window_decorations = "RESIZE"
config.window_padding = {
    left = 8,
    right = 8,
    top = 8,
    bottom = 8,
}
config.inactive_pane_hsb = {
    saturation = 0.85,
    brightness = 0.70,
}

config.enable_tab_bar = true
config.hide_tab_bar_if_only_one_tab = false
config.use_fancy_tab_bar = false
config.tab_bar_at_bottom = true
status.apply(config)

wezterm.on("gui-attached", function()
    local workspace = wezterm.mux.get_active_workspace()
    for _, window in ipairs(wezterm.mux.all_windows()) do
        if window:get_workspace() == workspace and window:gui_window() then
            window:gui_window():maximize()
        end
    end
end)

config.hyperlink_rules = wezterm.default_hyperlink_rules()
for _, rule in ipairs(extra_hyperlink_rules) do
    table.insert(config.hyperlink_rules, rule)
end

-- Pane and tab navigation
local panes = require("dotfiles.panes")

require("dotfiles.keys").apply(config, panes, plugins)
plugins.apply(config)
wezterm.on("update-status", panes.update_status)

return config
