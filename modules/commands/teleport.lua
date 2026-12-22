--[[-- Commands Module - Teleport
    - Adds a command that allows players to teleport to other players
    @commands Teleport
]]

local Commands = require 'expcore.commands' --- @dep expcore.commands
require 'config.expcore.command_general_parse'
require 'config.expcore.command_role_parse'

--- Parses the player being moved: they must be alive and, unless it is the acting player
-- themselves, ranked below the acting player (rank-only 'player-role', so report-immune
-- players can still be moved by someone who outranks them). rcon acts with the root role.
local function moved_player_parse(input, player, reject)
    local input_player = Commands.parse('player', input, player, reject)
    if not input_player then return end -- nil check
    if not player or input_player.index ~= player.index then
        input_player = Commands.parse('player-role', input_player.name, player, reject)
        if not input_player then return end -- nil check
    end
    return Commands.parse('player-alive', input_player.name, player, reject)
end

--- Teleports one player (or the vehicle they are in) to another player's position
-- @tparam LuaPlayer from_player the player to move
-- @tparam LuaPlayer to_player the player to move to (their position and surface are the target)
-- @treturn boolean true when the player (or their vehicle) was teleported, false otherwise
local function teleport(from_player, to_player)
    -- physical_*: a player in remote view reports the viewed surface/position/vehicle otherwise
    local surface = to_player.physical_surface
    -- snap the target position to somewhere a character can actually stand (radius 32, one attempt)
    local position = surface.find_non_colliding_position('character', to_player.physical_position, 32, 1)

    -- return false if no new position
    if not position then
        return false
    end

    local entity = from_player.physical_vehicle
    if entity then
        -- only players, cars and spidertrons can be teleported cross-surface; other vehicles
        -- (trains, etc.) can only be teleported on their own surface
        local can_move = entity.type == 'car' or entity.type == 'spider-vehicle'
            or surface.index == entity.surface.index
        if can_move then
            local goto_position = surface.find_non_colliding_position(entity.name, position, 32, 1)
            if goto_position and entity.teleport(goto_position, surface) then
                return true
            end
        end
        -- the vehicle couldn't be moved: leave it behind and teleport the driver instead
        from_player.driving = false
    end

    -- Teleport the player
    return from_player.teleport(position, surface)
end

--- Teleports a player to another player.
-- @command teleport
-- @tparam LuaPlayer from_player the player that will be teleported, must be alive and ranked below you (or yourself)
-- @tparam LuaPlayer to_player the player to teleport to, must be online (if dead goes to where they died)
-- nb: admin only (admin_only flag) and requires the command/teleport role permission
Commands.new_command('teleport', {'expcom-tp.description-tp'})
:add_param('from_player', false, moved_player_parse)
:add_param('to_player', false, 'player-online')
:add_alias('tp')
:set_flag('admin_only')
:register(function(_, from_player, to_player)
    if from_player.index == to_player.index then
        -- return if attempting to teleport to self
        return Commands.error{'expcom-tp.to-self'}
    end
    if not _C.leave_remote_view(from_player) then return Commands.error{'expcom-tp.in-platform', from_player.name} end
    if not teleport(from_player, to_player) then
        -- return if the teleport failed
        return Commands.error{'expcom-tp.no-position-found'}
    end
end)

--- Teleports a player to you.
-- @command bring
-- @tparam LuaPlayer player the player that will be teleported, must be alive and ranked below you
-- nb: admin only (admin_only flag) and requires the command/bring role permission
Commands.new_command('bring', {'expcom-tp.description-bring'})
:set_flag('player_only') -- refused from the server console (rcon has no player)
:add_param('player', false, moved_player_parse)
:set_flag('admin_only')
:register(function(player, from_player)
    if from_player.index == player.index then
        -- return if attempting to teleport to self
        return Commands.error{'expcom-tp.to-self'}
    end
    if not _C.leave_remote_view(from_player) then return Commands.error{'expcom-tp.in-platform', from_player.name} end
    if not teleport(from_player, player) then
        -- return if the teleport failed
        return Commands.error{'expcom-tp.no-position-found'}
    end
    from_player.print('Come here my friend')
end)
