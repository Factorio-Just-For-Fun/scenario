--[[-- Commands Module - Home
    - Adds a command that allows setting and teleporting to your home position
    @commands Home
]]

local Commands = require 'expcore.commands' --- @dep expcore.commands
local Global = require 'utils.global' --- @dep utils.global
require 'config.expcore.command_general_parse'

-- per-player home/return points, persisted via the global table;
-- homes[player.name] = { [1]=home position, [2]=return position }
-- (keyed by name, because player.index is reassigned by Factorio as players leave/join)
local homes = {}
Global.register(homes, function(tbl)
    -- runs in on_load: only re-bind here, game is unavailable and storage is read-only
    homes = tbl
end)

--- Returns the home entry for a player, migrating a legacy player.index-keyed entry on first use
-- Older saves keyed homes by player.index; only number-typed keys are legacy (a player whose name is
-- digits uses a string key). The move happens inside a command handler, which every peer runs, and
-- only depends on storage contents, so it is deterministic and idempotent.
-- @tparam LuaPlayer player the player whose home entry to get
-- @tparam[opt=false] boolean create when true, an empty entry is created if none exists
-- @treturn table|nil the home entry { [1]=home position, [2]=return position }
local function get_home(player, create)
    local home = homes[player.name]
    if home then return home end
    local legacy = homes[player.index]
    if legacy then
        homes[player.index] = nil
        homes[player.name] = legacy
        return legacy
    end
    if create then
        home = {}
        homes[player.name] = home
        return home
    end
end

--- Teleports a player to a position, falling back to the nearest non-colliding spot
-- @tparam LuaPlayer player the player to teleport
-- @tparam table position the target position {x=, y=}
-- @treturn boolean true if the teleport happened, false if no valid spot was found
local function teleport(player, position)
    local surface = player.surface
    local pos = surface.find_non_colliding_position('character', position, 32, 1)
    if not pos then return false end
    if player.driving then player.driving = false end -- kicks a player out a vehicle if in one
    player.teleport(pos, surface)
    return true
end

--- Floors a position to whole tiles so stored home/return points are tile coordinates
-- @tparam table position the position to floor {x=, y=}
-- @treturn table the floored position {x=, y=}
local function floor_pos(position)
    return {
        x=math.floor(position.x),
        y=math.floor(position.y)
    }
end

--- Teleports you to your home location
-- @command home
-- nb: no admin_only flag; requires the command/home role permission
-- nb: your current position is recorded first, so it becomes the /return point
Commands.new_command('home', {'expcom-home.description-home'}, 'Teleports you to your home location')
:register(function(player)
    local home = get_home(player)
    if not home or not home[1] then
        return Commands.error{'expcom-home.no-home'}
    end
    local rtn = floor_pos(player.position)
    teleport(player, home[1])
    home[2] = rtn
    Commands.print{'expcom-home.return-set', rtn.x, rtn.y}
end)

--- Sets your home location to your current position
-- @command home-set
-- nb: no admin_only flag; requires the command/home-set role permission
Commands.new_command('home-set', {'expcom-home.description-home-set'}, 'Sets your home location to your current position')
:register(function(player)
    local home = get_home(player, true)
    local pos = floor_pos(player.position)
    home[1] = pos
    Commands.print{'expcom-home.home-set', pos.x, pos.y}
end)

--- Returns your current home location
-- @command home-get
-- nb: no admin_only flag; requires the command/home-get role permission
Commands.new_command('home-get', {'expcom-home.description-home-get'}, 'Returns your current home location')
:register(function(player)
    local home = get_home(player)
    if not home or not home[1] then
        return Commands.error{'expcom-home.no-home'}
    end
    local pos = home[1]
    Commands.print{'expcom-home.home-get', pos.x, pos.y}
end)

--- Teleports you to previous location
-- @command return
-- nb: no admin_only flag; requires the command/return role permission
-- nb: your current position is recorded first, so it becomes the new /return point
Commands.new_command('return', {'expcom-home.description-return'}, 'Teleports you to previous location')
:register(function(player)
    local home = get_home(player)
    if not home or not home[2] then
        return Commands.error{'expcom-home.no-return'}
    end
    local rtn = floor_pos(player.position)
    teleport(player, home[2])
    home[2] = rtn
    Commands.print{'expcom-home.return-set', rtn.x, rtn.y}
end)
