--- Stores if you use alt mode or not and auto applies it
-- @data Alt-View

local Event = require 'utils.event' ---@dep utils.event

--- Stores the visible state of alt mode (show entity info)
local PlayerData = require 'expcore.player_data' --- @dep expcore.player_data
-- UsesAlt lives under PlayerData.Settings; off is saved as well, since nothing saved means the view is left alone
local UsesAlt = PlayerData.Settings:combine('UsesAlt')
UsesAlt:set_default(false, true)
PlayerData.keep_choice(UsesAlt)
-- metadata.stringify is used by the playerdata GUI to render the stored boolean as text
UsesAlt:set_metadata{
    stringify = function(value) return value and 'Visible' or 'Hidden' end
}

--- When your data loads apply the saved alt-view state (show_entity_info on/off), if there is one
UsesAlt:on_load(function(player_name, uses_alt)
    -- the stored value comes from the external data service: anything but a boolean becomes the default
    if uses_alt ~= nil and type(uses_alt) ~= 'boolean' then uses_alt = false end
    local player = game.players[player_name]
    if player and uses_alt ~= nil then player.game_view_settings.show_entity_info = uses_alt end
    return uses_alt
end)

--- on_player_toggled_alt_mode: the player pressed the alt-mode key, so record the new
--- show_entity_info state
Event.add(defines.events.on_player_toggled_alt_mode, function(event)
    local player = game.players[event.player_index]
    UsesAlt:set(player, player.game_view_settings.show_entity_info)
end)