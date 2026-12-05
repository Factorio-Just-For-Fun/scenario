--[[-- Commands Module - Kill
    - Adds a command that allows players to kill them selfs and others
    @commands Kill
]]

local Commands = require 'expcore.commands' --- @dep expcore.commands
local Roles = require 'expcore.roles' --- @dep expcore.roles
require 'config.expcore.command_general_parse'
require 'config.expcore.command_role_parse'

--- Kills yourself or another player.
-- @command kill
-- @tparam[opt=self] LuaPlayer action_player the player to kill, must be alive to be valid
-- nb: no admin_only flag
-- nb: omitting the param targets the caller; killing another player requires the command/kill/always role permission
-- nb: a specified target is further gated by the player-role-alive parse (lower role than the caller, not report-immune, and alive)
Commands.new_command('kill', {'expcom-kill.description'}, 'Kills yourself or another player.')
:add_param('player', true, 'player-role-alive')
:set_defaults{player=function(player)
    -- no target given: the caller (nil from the server console)
    return player
end}
:register(function(player, action_player)
    -- rcon has no player, so a target must be given
    if not action_player then return Commands.error('A player must be given when run from the server console') end
    if player == action_player then
        local character = player.character
        if character and character.valid and character.health > 0 then
            character.die()
        elseif player.ticks_to_respawn then
            return Commands.error{'expcom-kill.already-dead'}
        else
            -- e.g. on a space platform or in the editor: alive, but there is no character to kill
            return Commands.error{'expcom-kill.no-character'}
        end

    elseif Roles.player_allowed(player, 'command/kill/always') then
        action_player.character.die()

    else
        return Commands.error{'expcore-commands.unauthorized'}
    end
end)
