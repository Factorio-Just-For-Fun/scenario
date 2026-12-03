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

--[[-- Reposition the label to the top-right corner, below the UPS and clock
@tparam LuaPlayer player the player whose label to place
]]
-- 1920x1080: x=1455, y=30 (ui scale 100%)
local function place_label(player, label)
    local res = player.display_resolution
    local uis = player.display_scale
    -- below ups and clock
    -- label.location = {x=res.width-423*uis, y=50*uis}
    label.location = {x=res.width-363*uis, y=31*uis}
end

--[[-- Get the player's label, drawing it (hidden) if it does not exist: players created before this module
was added to a save never got one from on_player_created
@tparam LuaPlayer player the player to get the label for
@treturn LuaGuiElement the label
]]
local function get_label(player)
    local label = player.gui.screen[server_ups.name]
    if not label then
        label = server_ups(player.gui.screen)
        label.visible = false
        place_label(player, label)
    end
    return label
end

--[[-- Apply the saved visibility when the player's data loads; force hidden if the external service is not providing server UPS
@tparam string player_name the player to apply the setting for
@tparam boolean visible the saved preference
]]
UsesServerUps:on_load(function(player_name, visible)
    local player = game.players[player_name]
    if not player then return end
    local label = get_label(player)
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
    if not player then return Commands.error('This command can only be used by an in-game player') end -- rcon has no player
    local label = get_label(player)
    -- Without an external UPS source there is nothing to show, so force it hidden
    -- Same check as on_load, so a missing server_ups value does not show a stale caption
    if not External.valid() or not storage.ext.var.server_ups then
        label.visible = false
        return Commands.error{'expcom-server-ups.no-ext'}
    end
    label.visible = not label.visible
    UsesServerUps:set(player, label.visible)
end)

-- Re-place the label when the display changes
local function set_location(event)
    local player = game.players[event.player_index]
    place_label(player, get_label(player))
end

-- Draw the label (hidden) when the player joins and place it
Event.add(defines.events.on_player_created, function(event)
    get_label(game.players[event.player_index])
end)

-- Update the caption for all online players
-- percentage of game speed (ups / 60 tps * 100 = ups * 5/3)
Event.on_nth_tick(60, function()
    -- pcall: get_server_ups asserts if the external payload lacks 'server_ups'
    local ok, ups = pcall(External.get_server_ups)
    if ok then
        local caption = ups .. ' (' .. string.format('%.1f', ups * 5 / 3) .. '%)'
        for _, player in pairs(game.connected_players) do
            get_label(player).caption = caption
        end
    end
end)

-- Update when res or ui scale changes
Event.add(defines.events.on_player_display_resolution_changed, set_location)
Event.add(defines.events.on_player_display_scale_changed, set_location)