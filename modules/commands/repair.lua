--[[-- Commands Module - Repair
    - Adds a command that allows an admin to repair and revive a large area
    @commands Repair
]]

local Commands = require 'expcore.commands' --- @dep expcore.commands
local config = require 'config.repair' --- @dep config.repair
require 'config.expcore.command_general_parse'

-- uint32 max; used both as the "infinite TTL" marker for blueprint ghosts and as the value that sets an entity to full health
local max_time_to_live = 4294967295
--- Revives destroyed ghosts and heals damaged entities of the caller's force within range
-- @command repair
-- @tparam number range the radius to work in, 1 to config.max_range (enforced by the parser)
-- nb: no admin_only flag; requires the command/repair role permission
Commands.new_command('repair', {'expcom-repair.description'}, 'Repairs entities on your force around you')
:add_param('range', false, 'integer-range', 1, config.max_range)
:register(function(player, range)
    if not player then return Commands.error('This command can only be used by an in-game player') end -- rcon has no player
    local revive_count = 0
    local heal_count = 0
    local range2 = range^2 -- squared radius, for the circular distance check below
    local surface = player.physical_surface
    local center = player.physical_position
    -- square bounding box for find_entities_filtered; each entity is then checked against the true circular range
    local area = {{x=center.x-range, y=center.y-range}, {x=center.x+range, y=center.y+range}}
    if config.allow_ghost_revive then
        local ghosts = surface.find_entities_filtered({area=area, type='entity-ghost', force=player.force})
        for _, ghost in pairs(ghosts) do
            if ghost.valid then
                local x = ghost.position.x-center.x
                local y = ghost.position.y-center.y
                if x^2+y^2 <= range2 then
                    -- skip blueprint ghosts (infinite TTL) unless blueprint repair is allowed
                    if config.allow_blueprint_repair or ghost.time_to_live ~= max_time_to_live then
                        revive_count = revive_count+1
                        if not config.disallow[ghost.ghost_name] then ghost.revive() end
                    end
                end
            end
        end
    end
    if config.allow_heal_entities then
        local entities = surface.find_entities_filtered({area=area, force=player.force})
        for _, entity in pairs(entities) do
            if entity.valid then
                local x = entity.position.x-center.x
                local y = entity.position.y-center.y
                if entity.health and entity.get_health_ratio() ~= 1 and x^2+y^2 <= range2 then
                    heal_count = heal_count+1
                    -- setting health past max_health clamps to full
                    entity.health = max_time_to_live
                end
            end
        end
    end
    return Commands.success{'expcom-repair.result', revive_count, heal_count}
end)
