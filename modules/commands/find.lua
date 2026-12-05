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
Commands.new_command('find-on-map', {'expcom-find.description'}, 'Find a player on your map.')
:add_param('player', false, 'player-online')
:add_alias('find', 'zoom-to')
:register(function(player, action_player)
    if not player then return Commands.error('This command can only be used by an in-game player') end -- rcon has no player
    local position = action_player.physical_position
    local surface = action_player.physical_surface
    -- move the caller's remote view controller to the target's position/surface (zooms the map there)
    player.set_controller({type=defines.controllers.remote, position=position, surface=surface})
    return Commands.defines.success -- already handled: prevents the command complete message from showing
end)
