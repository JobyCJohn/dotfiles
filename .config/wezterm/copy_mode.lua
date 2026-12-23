local wezterm = require("wezterm")
local action = wezterm.action

local copy_mode = {}

local function active_pane(window, fallback)
    local tab = window:active_tab()
    return tab and tab:active_pane() or fallback
end

local function upsert_key_binding(key_table, new_binding)
    local target_mods = new_binding.mods or "NONE"
    for idx, existing in ipairs(key_table) do
        local existing_mods = existing.mods or "NONE"
        if existing.key == new_binding.key and existing_mods == target_mods then
            key_table[idx] = new_binding
            return
        end
    end
    table.insert(key_table, new_binding)
end

function copy_mode.apply(config)
    if not wezterm.gui then
        return
    end

    local defaults = wezterm.gui.default_key_tables()
    local editing_copy_search = {}

    local function clear_copy_search_state(pane_id)
        editing_copy_search[pane_id] = nil
    end

    local start_copy_search = wezterm.action_callback(function(window, pane)
        editing_copy_search[pane:pane_id()] = true
        window:perform_action(action.Multiple({
            action.CopyMode("ClearPattern"),
            action.CopyMode("EditPattern"),
        }), pane)
    end)

    local bindings = defaults.copy_mode
    for _, binding in ipairs({
        { key = "d", action = action.CopyMode({ MoveByPage = 0.5 }) },
        { key = "u", action = action.CopyMode({ MoveByPage = -0.5 }) },
    }) do
        upsert_key_binding(bindings, binding)
    end

    local function move_to_prompt(direction)
        return wezterm.action_callback(function(window, pane)
            local target = active_pane(window, pane)
            if #target:get_semantic_zones("Prompt") == 0 then
                window:toast_notification("WezTerm", "Prompt markers are unavailable in this pane or domain.", nil, 5000)
                return
            end
            local move = direction == "previous" and "MoveBackwardZoneOfType" or "MoveForwardZoneOfType"
            window:perform_action(action.CopyMode({ [move] = "Prompt" }), pane)
        end)
    end
    upsert_key_binding(bindings, { key = "[", action = move_to_prompt("previous") })
    upsert_key_binding(bindings, { key = "]", action = move_to_prompt("next") })

    local edit_scrollback = wezterm.action_callback(function(window, pane)
        local target = active_pane(window, pane)
        local text = target:get_logical_lines_as_text(target:get_dimensions().scrollback_rows)
        local ok, path = pcall(os.tmpname)
        if not ok then
            window:toast_notification("WezTerm", "Could not create a scrollback file.", nil, 5000)
            return
        end
        local file = io.open(path, "wb")
        if not file then
            os.remove(path)
            window:toast_notification("WezTerm", "Could not write the scrollback file.", nil, 5000)
            return
        end
        local written = file:write(text)
        local closed = file:close()
        if not written or not closed then
            os.remove(path)
            window:toast_notification("WezTerm", "Could not write the scrollback file.", nil, 5000)
            return
        end

        local args
        if wezterm.target_triple:find("windows") then
            local pwsh = (config.default_prog and config.default_prog[1]) or "pwsh.exe"
            args = {
                pwsh, "-NoLogo", "-NoProfile", "-Command",
                "try { & nvim -- $env:WEZTERM_SCROLLBACK_FILE } finally { Remove-Item -LiteralPath $env:WEZTERM_SCROLLBACK_FILE -Force -ErrorAction SilentlyContinue }",
            }
        else
            args = { "sh", "-c", 'trap \'rm -f -- "$WEZTERM_SCROLLBACK_FILE"\' EXIT; nvim -- "$WEZTERM_SCROLLBACK_FILE"' }
        end
        clear_copy_search_state(pane:pane_id())
        window:perform_action(action.CopyMode("Close"), pane)
        window:perform_action(action.SpawnCommandInNewTab({
            domain = { DomainName = "local" },
            args = args,
            set_environment_variables = { WEZTERM_SCROLLBACK_FILE = path },
        }), target)
    end)
    for _, key in ipairs({ "v", "e" }) do
        upsert_key_binding(bindings, { key = key, action = edit_scrollback })
    end
    -- Both searches use WezTerm's overlay, not tmux's cursor-anchored search.
    upsert_key_binding(bindings, { key = "/", mods = "NONE", action = start_copy_search })
    upsert_key_binding(bindings, { key = "?", mods = "SHIFT", action = start_copy_search })
    upsert_key_binding(bindings, { key = "n", mods = "NONE", action = action.CopyMode("NextMatch") })
    upsert_key_binding(bindings, { key = "N", mods = "SHIFT", action = action.CopyMode("PriorMatch") })
    upsert_key_binding(bindings, {
        key = "y",
        mods = "NONE",
        action = wezterm.action_callback(function(window, pane)
            clear_copy_search_state(pane:pane_id())
            window:perform_action(action.Multiple({
                action.CopyTo("Clipboard"),
                action.ClearSelection,
                action.CopyMode("ClearSelectionMode"),
                action.CopyMode("Close"),
            }), pane)
        end),
    })
    local exit_copy = wezterm.action_callback(function(window, pane)
        clear_copy_search_state(pane:pane_id())
        window:perform_action(action.Multiple({
            action.CopyMode("MoveToScrollbackBottom"),
            action.CopyMode("Close"),
        }), pane)
    end)
    for _, binding in ipairs({
        { key = "q", action = exit_copy },
        { key = "Escape", action = exit_copy },
        { key = "c", mods = "CTRL", action = exit_copy },
        { key = "g", mods = "CTRL", action = exit_copy },
    }) do
        upsert_key_binding(bindings, binding)
    end
    config.key_tables.copy_mode = bindings

    local search_mode = defaults.search_mode
    for _, binding in ipairs(search_mode) do
        if (binding.key == "Enter" or binding.key == "mapped:\r")
            and (not binding.mods or binding.mods == "NONE") then
            binding.key = "Enter"
            binding.action = wezterm.action_callback(function(window, pane)
                local id = pane:pane_id()
                local mode = editing_copy_search[id] and "AcceptPattern" or "PriorMatch"
                editing_copy_search[id] = nil
                window:perform_action(action.CopyMode(mode), pane)
            end)
        elseif (binding.key == "Escape" or binding.key == "mapped:\x1b")
            and (not binding.mods or binding.mods == "NONE") then
            binding.key = "Escape"
            binding.action = wezterm.action_callback(function(window, pane)
                local id = pane:pane_id()
                if editing_copy_search[id] then
                    clear_copy_search_state(id)
                    window:perform_action(action.Multiple({
                        action.CopyMode("ClearPattern"),
                        action.CopyMode("AcceptPattern"),
                    }), pane)
                else
                    clear_copy_search_state(id)
                    window:perform_action(action.CopyMode("Close"), pane)
                end
            end)
        end
    end
    config.key_tables.search_mode = search_mode
end

return copy_mode
