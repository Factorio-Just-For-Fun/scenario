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
    -- rcon has no player, so a surface must be given
    return player and player.surface
end}
:register(function(_, surface)
    if not surface then return Commands.error{'expcore-commands.reject-surface'} end
    for _, entity in pairs(surface.find_entities_filtered({force='enemy'})) do
        entity.destroy()
    end

    -- autoplace_controls is per-surface map gen settings, so this only stops new bases on this surface;
    -- map_gen_settings returns a copy, so modify it and assign it back. Surfaces without an enemy-base
    -- control (e.g. Fulgora, Aquilo, space platforms) have nothing to disable.
    local map_gen_settings = surface.map_gen_settings
    local autoplace_controls = map_gen_settings.autoplace_controls
    if autoplace_controls and autoplace_controls['enemy-base'] then
        autoplace_controls['enemy-base'].size = 'none'
        surface.map_gen_settings = map_gen_settings
    end
    return Commands.success
end)
