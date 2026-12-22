--[[-- Commands Module - Enemy
    - Adds a command of handling enemy
    @commands Enemy
]]

local Commands = require 'expcore.commands' --- @dep expcore.commands
local Event = require 'utils.event' --- @dep utils.event
local Global = require 'utils.global' --- @dep utils.global
require 'config.expcore.command_general_parse'

--- Kills every unit owned by the 'enemy' force, on all surfaces
-- @command kill-biters
-- nb: admin only (admin_only flag) and requires the command/kill-biters role permission
Commands.new_command('kill-biters', {'expcom-enemy.description-kill'})
:set_flag('admin_only')
:register(function(_, _)
    -- force-level kill, so it is not limited to the caller's surface
    game.forces['enemy'].kill_all_units()
    return Commands.success
end)

--- The enemies /remove-biters still has to remove, the last of the list first. A map can have tens of thousands, too
-- many to destroy in one tick
local removals = {}
Global.register(removals, function(tbl)
    removals = tbl
end)
local removals_per_tick = 100

Event.add(defines.events.on_tick, function()
    for index = #removals, math.max(1, #removals - removals_per_tick + 1), -1 do
        local entity = removals[index]
        removals[index] = nil
        if entity.valid then entity.destroy() end
    end
end)

--- Destroys everything of the 'enemy' force on one surface, over the next ticks,
-- and disables enemy-base spawning there
-- @command remove-biters
-- @tparam[opt=caller's surface] LuaSurface surface the surface to clear (defaults to the surface the caller stands on)
-- nb: admin only (admin_only flag) and requires the command/remove-biters role permission
Commands.new_command('remove-biters', {'expcom-enemy.description-remove'})
:set_flag('admin_only')
:add_param('surface', true, 'surface')
:set_defaults{surface=function(player)
    -- rcon has no player, so a surface must be given
    return player and player.physical_surface -- where they stand, not what they look at in remote view
end}
:register(function(_, surface)
    if not surface then return Commands.error{'expcore-commands.reject-surface'} end
    -- the spawners are added last so that they go first, before they make more
    local enemies, spawners = surface.find_entities_filtered{force='enemy'}, {}
    for _, entity in pairs(enemies) do
        local list = entity.type == 'unit-spawner' and spawners or removals
        list[#list + 1] = entity
    end
    for _, entity in ipairs(spawners) do removals[#removals + 1] = entity end
    local removed_count = #enemies

    -- autoplace_controls is per-surface map gen settings, so this only stops new bases on this surface;
    -- map_gen_settings returns a copy, so modify it and assign it back. Surfaces without one of these
    -- controls (e.g. Fulgora, Aquilo, space platforms) have nothing to disable.
    local map_gen_settings = surface.map_gen_settings
    local autoplace_controls = map_gen_settings.autoplace_controls or {}
    local disabled = false
    for _, name in ipairs{'enemy-base', 'gleba_enemy_base'} do
        if autoplace_controls[name] then
            autoplace_controls[name].size = 'none'
            disabled = true
        end
    end
    if disabled then
        surface.map_gen_settings = map_gen_settings
        return Commands.success{'expcom-enemy.removed-disabled', removed_count, surface.name}
    end
    return Commands.success{'expcom-enemy.removed', removed_count, surface.name}
end)
