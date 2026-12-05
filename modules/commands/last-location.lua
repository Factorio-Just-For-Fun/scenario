--[[-- Commands Module - Last location
    - Adds a command that will return the last location of a player
    @commands LastLocation
]]

local Commands = require 'expcore.commands' --- @dep expcore.commands
local format_chat_player_name = _C.format_chat_player_name --- @dep expcore.common
require 'config.expcore.command_general_parse'

--- Get the last location of a player.
-- @command last-location
-- @tparam LuaPlayer action_player the player that you want a location of
-- nb: no admin_only flag; requires the command/last-location role permission
Commands.new_command('last-location', {'expcom-lastlocation.description'}, 'Sends you the last location of a player')
:add_alias('location')
:add_param('player', false, 'player')
:register(function(_, action_player)
    local action_player_name_color = format_chat_player_name(action_player)
    -- returns the player's last known position and surface (works for offline players too), to 1 decimal place
    local position = action_player.physical_position
    return Commands.success{'expcom-lastlocation.response', action_player_name_color, string.format('%.1f', position.x), string.format('%.1f', position.y), action_player.physical_surface.name}
end)
