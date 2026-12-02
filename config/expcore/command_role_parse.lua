--[[-- Adds some parse functions that can be used with the role system
@config Commands-Parse-Roles
@usage Adds Parses:
    role
    player-role
    player-role-nonimmune
    player-role-online
    player-role-alive
]]

local Commands = require 'expcore.commands' --- @dep expcore.commands
local Roles = require 'expcore.roles' --- @dep expcore.roles
local auto_complete = _C.auto_complete --- @dep expcore.common
require 'config.expcore.command_general_parse'

-- luacheck:ignore 212/player
--- Completes the input against the role names and returns the role object
Commands.add_parse('role',function(input, player, reject)
    if not input then return end
    local roles = Roles.config.order
    -- reversed so lower-ranked roles win the first-match auto complete
    local rev_roles = {}
    for i=#roles, 1,-1 do
        table.insert(rev_roles, roles[i])
    end
    local role = auto_complete(rev_roles, input)
    role = Roles.get_role_by_name(role)
    if not role then
        return reject{'expcore-roles.reject-role'}
    else
        return role
    end
end)

--- Resolves a player that the acting player is ranked above (lower index = higher role)
-- The server console (player == nil) acts with the root role, so it can target anyone
Commands.add_parse('player-role',function(input, player, reject)
    local input_player = Commands.parse('player',input, player, reject)
    if not input_player then return end -- nil check
    local player_highest = Roles.get_player_highest_role(player)
    local input_player_highest = Roles.get_player_highest_role(input_player)
    if player_highest.index < input_player_highest.index then
        return input_player
    else
        return reject{'expcore-roles.reject-player-role'}
    end
end)

--- player-role plus: the target must not be report-immune (System/Administrator/Moderator)
-- Used by the punitive commands (jail, unjail, kill, clear-inventory); role management and tags use
-- plain player-role so admins can still promote/demote immune players. Acting on yourself and the
-- server console (player == nil) bypass the immunity check.
Commands.add_parse('player-role-nonimmune',function(input, player, reject)
    local input_player = Commands.parse('player-role',input, player, reject)
    if not input_player then return end -- nil check
    if player and input_player ~= player and Roles.player_has_flag(input_player, 'report-immune') then
        return reject{'expcore-roles.reject-immune'}
    end
    return input_player
end)

--- player-role-nonimmune plus: the target must be connected
Commands.add_parse('player-role-online',function(input, player, reject)
    local input_player = Commands.parse('player-role-nonimmune',input, player, reject)
    if not input_player then return end -- nil check
    return Commands.parse('player-online',input_player.name, player, reject)
end)

--- player-role-nonimmune plus: the target must be connected with a living character
Commands.add_parse('player-role-alive',function(input, player, reject)
    local input_player = Commands.parse('player-role-nonimmune',input, player, reject)
    if not input_player then return end -- nil check
    return Commands.parse('player-alive',input_player.name, player, reject)
end)
