--[[-- Commands Module - Enemy
    - Adds a command of handling enemy
    @commands Enemy
]]

local Commands = require 'expcore.commands' --- @dep expcore.commands
require 'config.expcore.command_general_parse'

--- Kills every unit owned by the 'enemy' force, on all surfaces
-- @command kill-biters
-- nb: admin only (admin_only flag) and requires the command/kill-biters role permission
Commands.new_command('kill-biters', {'expcom-enemy.description-kill'}, 'Kill all biters only')
:set_flag('admin_only')
:register(function(_, _)
    -- force-level kill, so it is not limited to the caller's surface
    game.forces['enemy'].kill_all_units()
    return Commands.success
end)

--- Destroys every 'enemy' force unit on one surface and disables enemy-base spawning there
-- @command remove-biters
-- @tparam[opt=caller's surface] LuaSurface surface the surface to clear (defaults to the caller's surface)
-- nb: admin only (admin_only flag) and requires the command/remove-biters role permission
Commands.new_command('remove-biters', {'expcom-enemy.description-remove'}, 'Remove biters and prevent generation')
:set_flag('admin_only')
:add_param('surface', true, 'surface')
:set_defaults{surface=function(player)
    return player.surface
end}
:register(function(_, surface)
    for _, entity in pairs(surface.find_entities_filtered({force='enemy'})) do
        entity.destroy()
    end

    -- autoplace_controls is per-surface map gen settings, so this only stops new bases on this surface
    surface.map_gen_settings.autoplace_controls['enemy-base'].size = 'none'
    return Commands.success
end)
