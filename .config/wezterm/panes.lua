local wezterm = require("wezterm")
local status = require("dotfiles.status")
local action = wezterm.action

local panes = {}
local last_pane_by_tab, observed_pane_by_tab = {}, {}

local function observe_pane(tab_id, pane_id)
    if not tab_id or not pane_id then
        return
    end
    local previous = observed_pane_by_tab[tab_id]
    if previous ~= pane_id then
        last_pane_by_tab[tab_id] = previous
        observed_pane_by_tab[tab_id] = pane_id
    end
end

function panes.activate_direction(direction)
    return wezterm.action_callback(function(window, pane)
        local tab = pane:tab()
        local active = tab and tab:active_pane()
        if active then
            observe_pane(tab:tab_id(), active:pane_id())
        end
        window:perform_action(action.ActivatePaneDirection(direction), pane)
        active = tab and tab:active_pane()
        if active then
            observe_pane(tab:tab_id(), active:pane_id())
        end
    end)
end

function panes.focus_last(window)
    local tab = window:active_tab()
    if not tab or not tab:active_pane() then
        return
    end
    local tab_id = tab:tab_id()
    local active = tab:active_pane()
    observe_pane(tab_id, active:pane_id())
    local target = last_pane_by_tab[tab_id]
    for _, pane in ipairs(tab:panes()) do
        if pane:pane_id() == target then
            pane:activate()
            local focused = tab:active_pane()
            if focused then
                observe_pane(tab_id, focused:pane_id())
            end
            return
        end
    end
end

function panes.update_status(window)
    local tab = window:active_tab()
    local pane = tab and tab:active_pane()
    if tab and pane then
        observe_pane(tab:tab_id(), pane:pane_id())
    end
    status.update(window)
end

return panes
