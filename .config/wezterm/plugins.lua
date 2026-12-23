local wezterm = require("wezterm")
local action = wezterm.action

local is_windows = wezterm.target_triple:find("windows") ~= nil

local function safe_require(name)
    local ok, mod = pcall(require, name)
    if not ok then
        wezterm.log_warn("plugins.lua: optional module '" .. name .. "' unavailable: " .. tostring(mod))
        return nil
    end
    return mod
end

local function ensure_dir(path)
    if not path or path == "" then
        return false
    end
    local escaped = path:gsub("'", "''")
    local command = "$ErrorActionPreference='Stop'; [void][IO.Directory]::CreateDirectory('" .. escaped .. "')"
    local ok, _, stderr = wezterm.run_child_process({
        "powershell.exe", "-NoProfile", "-NonInteractive", "-Command", command,
    })
    if not ok then
        wezterm.log_error("plugins.lua: failed to create directory '" .. path .. "': " .. tostring(stderr))
        return false
    end
    return true
end

local function patch_wezterm_sessions()
    if not is_windows then
        return
    end

    local fs = safe_require("fs")
    if type(fs) == "table" then
        fs.is_windows = true
    end

    local session_window = safe_require("window")
    local session_tab = safe_require("tab")
    if type(session_window) ~= "table"
        or type(session_window.restore_window) ~= "function"
        or type(session_tab) ~= "table"
        or type(session_tab.restore_tab) ~= "function"
    then
        wezterm.log_warn("plugins.lua: skipping wezterm-sessions restore_window patch (API changed)")
        return
    end

    local original_restore_window = session_window.restore_window
    session_window.restore_window = function(window, data)
        if type(data) ~= "table" or type(data.tabs) ~= "table" or #data.tabs == 0 then
            return original_restore_window(window, data)
        end

        local initial_pane = window:active_pane()
        local active, last, mismatches = nil, nil, {}
        local ok, result = pcall(function()
            for _, saved_tab in ipairs(data.tabs) do
                local tab, found = session_tab.restore_tab(window, saved_tab)
                if not tab or not saved_tab.panes or #tab:panes() ~= #saved_tab.panes then
                    error("WezTerm Sessions could not restore a tab")
                end
                last = tab
                if saved_tab.is_active then
                    active = tab
                end
                for _, mismatch in ipairs(found or {}) do
                    table.insert(mismatches, mismatch)
                end
            end
            if initial_pane and last then
                initial_pane:activate()
                local focused = window:active_pane()
                if not focused or focused:pane_id() ~= initial_pane:pane_id() then
                    error("WezTerm Sessions could not focus the original pane")
                end
                window:perform_action(action.CloseCurrentPane({ confirm = false }), initial_pane)
            end
            local restored = active or last
            if restored then
                restored:activate()
            end
            return mismatches
        end)

        if not ok then
            wezterm.log_error("plugins.lua: custom restore_window failed, falling back: " .. tostring(result))
            return original_restore_window(window, data)
        end
        return result
    end
end

local function patch_workspace_manager_history()
    if not is_windows then
        return
    end

    local history = safe_require("history")
    if type(history) ~= "table" or type(history.save) ~= "function" then
        wezterm.log_warn("plugins.lua: skipping workspace-manager history patch (API changed)")
        return
    end

    local original_save = history.save
    history.save = function(data)
        if type(history.HISTORY_FILE) ~= "string" or history.HISTORY_FILE == "" then
            return original_save(data)
        end

        local ok_encode, encoded = pcall(wezterm.json_encode, data)
        if not ok_encode or not encoded then
            wezterm.log_error("plugins.lua: failed to encode workspace history, falling back")
            return original_save(data)
        end

        local function try_write()
            local file, err = io.open(history.HISTORY_FILE, "w")
            if not file then
                return false, err
            end
            local written, write_err = file:write(encoded)
            local closed, close_err = file:close()
            if not written or not closed then
                return false, write_err or close_err
            end
            return true
        end

        local ok_write, err = try_write()
        if ok_write then
            return
        end

        if type(history.HISTORY_DIR) == "string" and ensure_dir(history.HISTORY_DIR) then
            ok_write, err = try_write()
            if ok_write then
                return
            end
        end

        wezterm.log_error("plugins.lua: could not write workspace history (" .. tostring(err) .. "), falling back")
        return original_save(data)
    end
end

local sessions = wezterm.plugin.require("https://github.com/abidibo/wezterm-sessions")
patch_wezterm_sessions()

local ok_sessions, err_sessions = pcall(
    sessions.apply_to_config,
    { keys = {} },
    { save_state_dir = "default-user-owned" }
)
if not ok_sessions then
    wezterm.log_error("plugins.lua: wezterm-sessions apply_to_config failed: " .. tostring(err_sessions))
end

local manager = wezterm.plugin.require("https://github.com/ryanmsnyder/workspace-manager.wezterm")
patch_workspace_manager_history()

manager.session_enabled = false
manager.show_current_workspace_in_switcher = true
manager.switcher_keys = { delete = false }

local plugin_config = { keys = {}, key_tables = {} }
local ok_manager, err_manager = pcall(manager.apply_to_config, plugin_config)
if not ok_manager then
    wezterm.log_error("plugins.lua: workspace-manager apply_to_config failed: " .. tostring(err_manager))
end

local plugins = {}
plugins.workspace_switcher = manager.workspace_switcher

plugins.session_menu = action.InputSelector({
    title = "Sessions",
    description = "Choose a session action, or Esc to cancel",
    alphabet = "slrd",
    choices = {
        { id = "save_session", label = "Save current workspace" },
        { id = "load_session", label = "Browse saved sessions" },
        { id = "restore_session", label = "Restore current workspace" },
        { id = "delete_session", label = "Delete a saved session" },
    },
    action = wezterm.action_callback(function(window, pane, id)
        if id then
            window:perform_action(action.EmitEvent(id), pane)
        end
    end),
})

function plugins.apply(config)
    config.key_tables = config.key_tables or {}
    if type(plugin_config.key_tables) == "table" and plugin_config.key_tables.workspace_switcher_actions then
        config.key_tables.workspace_switcher_actions = plugin_config.key_tables.workspace_switcher_actions
    end
end

return plugins
