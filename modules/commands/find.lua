--[[-- Commands Module - Find
    - Adds a command that zooms in on the given player
    @commands Find
]]

local Commands = require 'expcore.commands' --- @dep expcore.commands
require 'config.expcore.command_general_parse'

--- Find a player on your map.
-- @command find-on-map
-- @tparam LuaPlayer action_player the player to find on the map
-- nb: no admin_only flag; requires the command/find-on-map role permission
Commands.new_command('find-on-map', {'expcom-find.description'})
:set_flag('player_only') -- refused from the server console (rcon has no player)
:add_param('player', false, 'player-online')
:add_alias('find', 'zoom-to')
:register(function(player, action_player)
    local position = action_player.physical_position
    local surface = action_player.physical_surface
    -- move the caller's remote view controller to the target's position/surface (zooms the map there)
    player.set_controller({type=defines.controllers.remote, position=position, surface=surface})
    -- say where they are: with several planets and platforms the map alone may not make it obvious
    local icon, location = _C.surface_location(surface)
    player.print{'expcom-find.location', _C.format_chat_player_name(action_player), icon, location}
    return Commands.defines.success -- already handled: prevents the command complete message from showing
end)
