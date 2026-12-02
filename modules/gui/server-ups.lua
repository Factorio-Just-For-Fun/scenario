--[[-- Gui Module - Server UPS
    - Adds a server ups counter in the top right and a command to toggle is
    @gui server-ups
    @alias server_ups
]]

local Gui = require 'expcore.gui' --- @dep expcore.gui
local Event = require 'utils.event' --- @dep utils.event
local Commands = require 'expcore.commands' --- @dep expcore.commands
local External = require 'expcore.external' --- @dep expcore.external

-- Per-player preference: whether the SUPS label is visible (persisted in the player data)
local PlayerData = require 'expcore.player_data' --- @dep expcore.player_data
local UsesServerUps = PlayerData.Settings:combine('UsesServerUps')
UsesServerUps:set_default(false)
UsesServerUps:set_metadata{
    -- Human-readable form for the data/debug views
    stringify = function(value) return value and 'Visible' or 'Hidden' end
}

--- Label to show the server ups
-- @element server_ups
local server_ups =
Gui.element{
    type = 'label',
    caption = 'SUPS = 60.0',
    name = Gui.unique_static_name
}
:style{
    font = 'default-game'
}

--[[-- Apply the saved visibility when the player's data loads; force hidden if the external service is not providing server UPS
@tparam string player_name the player to apply the setting for
@tparam boolean visible the saved preference
]]
UsesServerUps:on_load(function(player_name, visible)
    local player = game.players[player_name]
    if not player then return end
    local label = player.gui.screen[server_ups.name]
    if not label then return end
    -- External.valid() is false when storage.ext is nil, so the short-circuit also protects the storage.ext.var read below
    if not External.valid() or not storage.ext.var.server_ups then visible = false end
    -- visible is nil when the player has never saved this setting
    label.visible = visible == true
end)

-- Toggles if the server ups is visible
-- @command server-ups
Commands.new_command('server-ups', 'Toggle the server UPS display')
:add_alias('sups', 'ups')
:register(function(player)
    local label = player.gui.screen[server_ups.name]
    -- Without an external UPS source there is nothing to show, so force it hidden
    -- Same check as on_load, so a missing server_ups value does not show a stale caption
    if not External.valid() or not storage.ext.var.server_ups then
        label.visible = false
        return Commands.error{'expcom-server-ups.no-ext'}
    end
    label.visible = not label.visible
    UsesServerUps:set(player, label.visible)
end)

--[[-- Reposition the label to the top-right corner, below the UPS and clock
@tparam table event the event carrying player_index
]]
-- Set the location of the label
-- 1920x1080: x=1455, y=30 (ui scale 100%)
local function set_location(event)
    local player = game.players[event.player_index]
    local label = player.gui.screen[server_ups.name]
    local res = player.display_resolution
    local uis = player.display_scale
    -- below ups and clock
    -- label.location = {x=res.width-423*uis, y=50*uis}
    label.location = {x=res.width-363*uis, y=31*uis}
end

-- Draw the label (hidden) when the player joins and place it
Event.add(defines.events.on_player_created, function(event)
    local player = game.players[event.player_index]
    local label = server_ups(player.gui.screen)
    label.visible = false
    set_location(event)
end)

-- Update the caption for all online players
-- percentage of game speed (ups / 60 tps * 100 = ups * 5/3)
Event.on_nth_tick(60, function()
    -- pcall: get_server_ups asserts if the external payload lacks 'server_ups'
    local ok, ups = pcall(External.get_server_ups)
    if ok then
        local caption = ups .. ' (' .. string.format('%.1f', ups * 5 / 3) .. '%)'
        for _, player in pairs(game.connected_players) do
            player.gui.screen[server_ups.name].caption = caption
        end
    end
end)

-- Update when res or ui scale changes
Event.add(defines.events.on_player_display_resolution_changed, set_location)
Event.add(defines.events.on_player_display_scale_changed, set_location)