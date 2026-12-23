local wezterm = require("wezterm")
local action = wezterm.action

local function resize_and_repeat(direction)
    return action.Multiple({
        action.AdjustPaneSize({ direction, 5 }),
        action.ActivateKeyTable({
            name = "resize_pane",
            one_shot = false,
            prevent_fallback = true,
        }),
    })
end

local keys = {}

function keys.apply(config, panes, plugins)
    config.leader = {
        key = "a",
        mods = "CTRL",
        timeout_milliseconds = 1500,
    }

    config.keys = {
        -- Passthrough
        { key = "a", mods = "LEADER|CTRL", action = action.SendKey({ key = "a", mods = "CTRL" }) },

        -- Splits use Leader+\ and Leader+- instead of tmux's default Leader+% and Leader+".
        { key = "\\", mods = "LEADER", action = action.SplitHorizontal({ domain = "CurrentPaneDomain" }) },
        { key = "-", mods = "LEADER", action = action.SplitVertical({ domain = "CurrentPaneDomain" }) },
        { key = "z", mods = "LEADER", action = action.TogglePaneZoomState },
        { key = "o", mods = "LEADER", action = panes.activate_direction("Next") },
        {
            key = ";",
            mods = "LEADER",
            action = wezterm.action_callback(function(window)
                panes.focus_last(window)
            end),
        },
        { key = "q", mods = "LEADER", action = action.PaneSelect({ mode = "Activate" }) },
        {
            key = "!",
            mods = "LEADER|SHIFT",
            action = wezterm.action_callback(function(_, pane)
                pane:move_to_new_tab()
            end),
        },
        { key = "x", mods = "LEADER", action = action.CloseCurrentPane({ confirm = false }) },
        { key = "LeftArrow", mods = "LEADER", action = panes.activate_direction("Left") },
        { key = "RightArrow", mods = "LEADER", action = panes.activate_direction("Right") },
        { key = "UpArrow", mods = "LEADER", action = panes.activate_direction("Up") },
        { key = "DownArrow", mods = "LEADER", action = panes.activate_direction("Down") },
        { key = "h", mods = "LEADER", action = panes.activate_direction("Left") },
        { key = "j", mods = "LEADER", action = panes.activate_direction("Down") },
        { key = "k", mods = "LEADER", action = panes.activate_direction("Up") },
        { key = "l", mods = "LEADER", action = panes.activate_direction("Right") },
        { key = "{", mods = "LEADER|SHIFT", action = action.RotatePanes("CounterClockwise") },
        { key = "}", mods = "LEADER|SHIFT", action = action.RotatePanes("Clockwise") },
        { key = "<", mods = "LEADER|SHIFT", action = action.MoveTabRelative(-1) },
        { key = ">", mods = "LEADER|SHIFT", action = action.MoveTabRelative(1) },
        { key = "H", mods = "LEADER|SHIFT", action = resize_and_repeat("Left") },
        { key = "J", mods = "LEADER|SHIFT", action = resize_and_repeat("Down") },
        { key = "K", mods = "LEADER|SHIFT", action = resize_and_repeat("Up") },
        { key = "L", mods = "LEADER|SHIFT", action = resize_and_repeat("Right") },

        -- Leader+d detaches the mux domain; outside overlays, Ctrl+d goes to the shell.
        {
            key = "d",
            mods = "LEADER",
            action = wezterm.action_callback(function(window, pane)
                local tab = window:active_tab()
                local target = tab and tab:active_pane() or pane
                local domain = target:get_domain_name()
                if domain == "local" or domain == "TermWizTerminalDomain" then
                    window:toast_notification("WezTerm", "Local panes cannot detach; reopen in the persistent domain.", nil, 5000)
                    return
                end
                window:perform_action(action.DetachDomain("CurrentPaneDomain"), target)
            end),
        },
        { key = "c", mods = "LEADER", action = action.SpawnTab("CurrentPaneDomain") },
        { key = "n", mods = "LEADER", action = action.ActivateTabRelative(1) },
        { key = "p", mods = "LEADER", action = action.ActivateTabRelative(-1) },
        { key = "Tab", mods = "LEADER", action = action.ActivateLastTab },
        { key = "&", mods = "LEADER|SHIFT", action = action.CloseCurrentTab({ confirm = true }) },
        {
            key = ",",
            mods = "LEADER",
            action = action.PromptInputLine({
                description = "Rename tab",
                action = wezterm.action_callback(function(window, _, name)
                    if name and name ~= "" then
                        window:active_tab():set_title(name)
                    end
                end),
            }),
        },
        { key = "s", mods = "LEADER", action = plugins.session_menu },
        { key = "w", mods = "LEADER", action = plugins.session_menu },
        { key = "u", mods = "LEADER", action = plugins.session_menu },
        { key = "W", mods = "LEADER|SHIFT", action = plugins.workspace_switcher() },
        { key = "(", mods = "LEADER|SHIFT", action = action.SwitchWorkspaceRelative(-1) },
        { key = ")", mods = "LEADER|SHIFT", action = action.SwitchWorkspaceRelative(1) },
        {
            key = "$",
            mods = "LEADER|SHIFT",
            action = wezterm.action_callback(function(window, pane)
                local current = window:mux_window():get_workspace()
                window:perform_action(action.PromptInputLine({
                    description = "Rename workspace",
                    action = wezterm.action_callback(function(target, _, name)
                        if not name or name == "" or name == current then
                            return
                        end
                        for _, existing in ipairs(wezterm.mux.get_workspace_names()) do
                            if existing == name then
                                target:toast_notification("Workspace", "Workspace already exists: " .. name, nil, 3000)
                                return
                            end
                        end
                        wezterm.mux.rename_workspace(current, name)
                    end),
                }), pane)
            end),
        },
        {
            key = "N",
            mods = "LEADER|SHIFT",
            action = action.PromptInputLine({
                description = "Switch to or create workspace",
                action = wezterm.action_callback(function(window, pane, name)
                    if name and name ~= "" then
                        window:perform_action(action.SwitchToWorkspace({ name = name }), pane)
                    end
                end),
            }),
        },
        { key = "C", mods = "LEADER|SHIFT", action = plugins.session_menu },

        -- Copy mode, search, debug overlay, and command palette
        { key = "[", mods = "LEADER", action = action.ActivateCopyMode },
        { key = "Escape", mods = "LEADER", action = action.ActivateCopyMode },
        { key = "/", mods = "LEADER", action = action.Search({ CaseInSensitiveString = "" }) },
        { key = "Space", mods = "LEADER", action = action.DisableDefaultAssignment },
        -- Unlike tmux's shortcut list, Leader+? (Shift+/) opens the debug overlay.
        { key = "?", mods = "LEADER|SHIFT", action = action.ShowDebugOverlay },
        { key = "p", mods = "CTRL|SHIFT", action = action.ActivateCommandPalette },

        -- Clipboard, font zoom, and window maximize
        { key = "c", mods = "CTRL|SHIFT", action = action.CopyTo("Clipboard") },
        { key = "v", mods = "CTRL|SHIFT", action = action.PasteFrom("Clipboard") },
        { key = "0", mods = "CTRL", action = action.ResetFontSize },
        { key = "=", mods = "CTRL", action = action.IncreaseFontSize },
        { key = "-", mods = "CTRL", action = action.DecreaseFontSize },
        {
            key = "m",
            mods = "CTRL|SHIFT",
            action = wezterm.action_callback(function(window)
                window:maximize()
            end),
        },
    }

    for i = 1, 9 do
        table.insert(config.keys, { key = tostring(i), mods = "LEADER", action = action.ActivateTab(i - 1) })
    end
    table.insert(config.keys, { key = "0", mods = "LEADER", action = action.ActivateTab(9) })

    -- Prefer the leader shortcuts for pane focus, tabs, pane zoom and copy mode.
    for _, key in ipairs({ "LeftArrow", "RightArrow", "UpArrow", "DownArrow", "t", "w", "z", "x" }) do
        table.insert(config.keys, { key = key, mods = "CTRL|SHIFT", action = action.DisableDefaultAssignment })
    end
    for _, key in ipairs({ "t", "w" }) do
        table.insert(config.keys, { key = key, mods = "SUPER", action = action.DisableDefaultAssignment })
    end
    for i, shifted in ipairs({ "!", "@", "#", "$", "%", "^", "&", "*" }) do
        for _, mods in ipairs({ "CTRL|SHIFT", "SUPER" }) do
            table.insert(config.keys, { key = tostring(i), mods = mods, action = action.DisableDefaultAssignment })
        end
        for _, mods in ipairs({ "CTRL", "CTRL|SHIFT" }) do
            table.insert(config.keys, { key = shifted, mods = mods, action = action.DisableDefaultAssignment })
        end
    end

    config.key_tables = {
        resize_pane = {
            { key = "H", mods = "SHIFT", action = action.AdjustPaneSize({ "Left", 5 }) },
            { key = "J", mods = "SHIFT", action = action.AdjustPaneSize({ "Down", 5 }) },
            { key = "K", mods = "SHIFT", action = action.AdjustPaneSize({ "Up", 5 }) },
            { key = "L", mods = "SHIFT", action = action.AdjustPaneSize({ "Right", 5 }) },
            { key = "Escape", action = action.PopKeyTable },
            { key = "Enter", action = action.PopKeyTable },
            { key = "c", mods = "CTRL", action = action.PopKeyTable },
            {
                key = "a",
                mods = "CTRL",
                action = action.ActivateKeyTable({
                    name = "resize_prefix",
                    one_shot = true,
                    replace_current = true,
                    prevent_fallback = true,
                    timeout_milliseconds = config.leader.timeout_milliseconds,
                }),
            },
        },
        resize_prefix = {},
    }

    for _, binding in ipairs(config.keys) do
        local mods = ({ LEADER = "NONE", ["LEADER|SHIFT"] = "SHIFT", ["LEADER|CTRL"] = "CTRL" })[binding.mods]
        if mods then
            table.insert(config.key_tables.resize_prefix, { key = binding.key, mods = mods, action = binding.action })
        end
    end

    require("dotfiles.copy_mode").apply(config)
end

return keys
