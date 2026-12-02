--[[-- Commands Module - Teleport
    - Adds a command that allows players to teleport to other players
    @commands Teleport
]]

local Commands = require 'expcore.commands' --- @dep expcore.commands
require 'config.expcore.command_general_parse'

--- Teleports one player (or the vehicle they are in) to another player's position
-- @tparam LuaPlayer from_player the player to move
-- @tparam LuaPlayer to_player the player to move to (their position and surface are the target)
-- @treturn boolean true when a spot was found and a teleport was attempted, false when no spot was found
local function teleport(from_player, to_player)
    local surface = to_player.surface
    -- snap the target position to somewhere a character can actually stand (radius 32, one attempt)
    local position = surface.find_non_colliding_position('character', to_player.position, 32, 1)

    -- return false if no new position
    if not position then
        return false
    end

    if from_player.vehicle then
        -- Teleport the entity
        local entity = from_player.vehicle
        local goto_position = surface.find_non_colliding_position(entity.name, position, 32, 1)

        -- entity.teleport(pos, surface) (cross-surface) is only allowed for cars; other vehicles
        -- can only be teleported on their own surface via entity.teleport(pos)
        if entity.type == "car" then
            entity.teleport(goto_position, surface)
        elseif surface.index == entity.surface.index then
            -- Try teleport the entity
            if not entity.teleport(goto_position) then
                from_player.driving = false
                from_player.teleport(position, surface)
            end
        else
            -- a non-car vehicle can't be moved cross-surface: leave it on its own surface
            -- and teleport the driver, same as the same-surface failure fallback
            from_player.driving = false
            from_player.teleport(position, surface)
        end
    else
        -- Teleport the player
        from_player.teleport(position, surface)
    end
    return true
end

--- Teleports a player to another player.
-- @command teleport
-- @tparam LuaPlayer from_player the player that will be teleported, must be alive
-- @tparam LuaPlayer to_player the player to teleport to, must be online (if dead goes to where they died)
-- nb: admin only (admin_only flag) and requires the command/teleport role permission
Commands.new_command('teleport', {'expcom-tp.description-tp'}, 'Teleports a player to another player.')
:add_param('from_player', false, 'player-alive')
:add_param('to_player', false, 'player-online')
:add_alias('tp')
:set_flag('admin_only')
:register(function(_, from_player, to_player)
    if from_player.index == to_player.index then
        -- return if attempting to teleport to self
        return Commands.error{'expcom-tp.to-self'}
    end
    if not teleport(from_player, to_player) then
        -- return if the teleport failed
        return Commands.error{'expcom-tp.no-position-found'}
    end
end)

--- Teleports a player to you.
-- @command bring
-- @tparam LuaPlayer player the player that will be teleported, must be alive
-- nb: admin only (admin_only flag) and requires the command/bring role permission
Commands.new_command('bring', {'expcom-tp.description-bring'}, 'Teleports a player to you.')
:add_param('player', false, 'player-alive')
:set_flag('admin_only')
:register(function(player, from_player)
    if from_player.index == player.index then
        -- return if attempting to teleport to self
        return Commands.error{'expcom-tp.to-self'}
    end
    if not teleport(from_player, player) then
        -- return if the teleport failed
        return Commands.error{'expcom-tp.no-position-found'}
    end
    from_player.print('Come here my friend')
end)
