--[[-- Commands Module - Jail
    - Adds a commands that allow admins to jail and unjail
    @commands Jail
]]

local Commands = require 'expcore.commands' --- @dep expcore.commands
local Jail = require 'modules.control.jail' --- @dep modules.control.jail
local format_chat_player_name = _C.format_chat_player_name --- @dep expcore.common
local get_actor_name = _C.get_actor_name --- @dep expcore.common
local sanitize_chat_string = _C.sanitize_chat_string --- @dep expcore.common
require 'config.expcore.command_role_parse'

--- Puts a player into jail and removes all other roles.
-- @command jail
-- @tparam LuaPlayer action_player the player that will be jailed
-- @tparam[opt] string reason the reason why the player is being jailed
-- nb: no admin_only flag; target must be a lower role than the caller and not report-immune (player-role parse)
Commands.new_command('jail', {'expcom-jail.description-jail'})
:add_param('player', false, 'player-role-nonimmune')
:add_param('reason', true)
:enable_auto_concat()
:register(function(player, action_player, reason)
    -- the jail role can not use /unjail, so by mistake they would be stuck until someone else releases them
    if player and player.index == action_player.index then return Commands.error{'expcom-jail.self'} end
    reason = sanitize_chat_string(reason) or 'No reason given'
    local action_player_name_color = format_chat_player_name(action_player)
    local by_player_name_color = format_chat_player_name(player)
    local player_name = get_actor_name(player)
    if Jail.jail_player(action_player, player_name, reason) then
        game.print{'expcom-jail.give', action_player_name_color, by_player_name_color, reason}
    else
        return Commands.error{'expcom-jail.already-jailed', action_player_name_color}
    end
end)

--- Removes a player from jail.
-- @command unjail
-- @tparam LuaPlayer action_player the player that will be unjailed
-- @tparam[opt] string reason the reason why the player is being unjailed
-- nb: no admin_only flag; target must be a lower role than the caller and not report-immune (player-role parse)
-- nb: restores the roles removed at jail time (they were deferred while jailed)
Commands.new_command('unjail', {'expcom-jail.description-unjail'})
:add_param('player', false, 'player-role-nonimmune')
:add_param('reason', true)
:add_alias('clear-jail', 'remove-jail')
:enable_auto_concat()
:register(function(player, action_player, reason)
    local action_player_name_color = format_chat_player_name(action_player)
    local by_player_name_color = format_chat_player_name(player)
    local player_name = get_actor_name(player)
    reason = sanitize_chat_string(reason)
    if Jail.unjail_player(action_player, player_name, reason) then
        if reason then
            game.print{'expcom-jail.remove-reason', action_player_name_color, by_player_name_color, reason}
        else
            game.print{'expcom-jail.remove', action_player_name_color, by_player_name_color}
        end
    else
        return Commands.error{'expcom-jail.not-jailed', action_player_name_color}
    end
end)
