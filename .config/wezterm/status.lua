local wezterm = require("wezterm")

local status = {}
local bar = "#181825"
local text = "#1e1e2e"
local light_text = "#cdd6f4"
local workspace_color = "#313244"
local mode_color = "#89b4fa"
local inactive_color = "#45475a"
local active_color = "#b4befe"
local slope = utf8.char(0xe0b8)
local divider = utf8.char(0xe0b9)

local function segment(items, background, foreground, value)
    table.insert(items, { Background = { Color = background } })
    table.insert(items, { Foreground = { Color = foreground } })
    table.insert(items, { Text = value })
end

function status.update(window)
    local workspace = window:mux_window():get_workspace():gsub("%c", " ")
    local mode = (window:leader_is_active() or window:active_key_table() == "resize_prefix") and "TMUX" or
        (window:active_key_table() == "resize_pane" and "RESIZE" or "NORMAL")
    local items = {}
    segment(items, workspace_color, light_text, " " .. wezterm.truncate_right(workspace, 20) .. " ")
    segment(items, mode_color, workspace_color, slope)
    segment(items, mode_color, text, " " .. mode .. " ")
    segment(items, bar, mode_color, slope)
    window:set_left_status(wezterm.format(items))
    window:set_right_status("")
end

function status.apply(config)
    config.tab_max_width = 32
    config.show_new_tab_button_in_tab_bar = false
    config.colors.tab_bar = { background = bar }

    wezterm.on("format-tab-title", function(tab, _, _, _, _, max_width)
        if max_width < 4 then
            return wezterm.truncate_right(tostring(tab.tab_index + 1), max_width)
        end
        local fill = tab.is_active and active_color or inactive_color
        local foreground = tab.is_active and text or light_text
        local title = tab.tab_title
        if not title or title == "" then
            title = tab.active_pane.title or ""
        end
        local prefix = " " .. (tab.tab_index + 1) .. " " .. divider .. " "
        local suffix = tab.active_pane.is_zoomed and " FULL " or " "
        local title_width = max_width - 2 - wezterm.column_width(prefix) - wezterm.column_width(suffix)
        local label
        if title_width >= 0 then
            label = prefix .. wezterm.truncate_right(title:gsub("%c", " "), title_width) .. suffix
        else
            label = wezterm.truncate_right(prefix .. suffix, max_width - 2)
        end
        local items = {}
        segment(items, fill, bar, slope)
        segment(items, fill, foreground, label)
        segment(items, bar, fill, slope)
        return items
    end)
end

return status
