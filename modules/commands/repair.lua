--[[-- Commands Module - Repair
    - Adds a command that allows an admin to repair and revive a large area
    @commands Repair
]]

local Commands = require 'expcore.commands' --- @dep expcore.commands
local config = require 'config.repair' --- @dep config.repair
require 'config.expcore.command_general_parse'

--- Revives destroyed ghosts and heals damaged entities of the caller's force within range
-- @command repair
-- @tparam number range the radius to work in, 1 to config.max_range (enforced by the parser)
-- nb: no admin_only flag; requires the command/repair role permission
Commands.new_command('repair', {'expcom-repair.description'})
:set_flag('player_only') -- refused from the server console (rcon has no player)
:add_param('range', false, 'integer-range', 1, config.max_range)
:register(function(player, range)
    local revive_count = 0
    local heal_count = 0
    local surface = player.physical_surface
    local center = player.physical_position
    if config.allow_ghost_revive then
        local ghosts = surface.find_entities_filtered{position=center, radius=range, type='entity-ghost', force=player.force}
        for _, ghost in pairs(ghosts) do
            -- 2.x ghosts carry no marker telling a destroyed entity from a placed blueprint
            -- (time_to_live is not readable on ghosts), so every ghost in range is revived
            if ghost.valid and not config.disallow[ghost.ghost_name] then
                -- no entity is returned when it could not be revived, e.g. when something is in the way
                local _, entity = ghost.revive()
                if entity then revive_count = revive_count+1 end
            end
        end
    end
    if config.allow_heal_entities then
        local entities = surface.find_entities_filtered{position=center, radius=range, force=player.force}
        for _, entity in pairs(entities) do
            if entity.valid and entity.health and entity.get_health_ratio() ~= 1 then
                heal_count = heal_count+1
                entity.health = entity.max_health
            end
        end
    end
    return Commands.success{'expcom-repair.result', revive_count, heal_count}
end)
