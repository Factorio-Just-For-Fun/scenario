--[[-- Commands Module - Set game speed
    - Adds a command that allows changing game speed
    @commands Set game speed
]]

local Commands = require 'expcore.commands' --- @dep expcore.commands
require 'config.expcore.command_general_parse'

--- Sets the global game speed
-- @command game-speed
-- @tparam number amount the new speed, 0.2 to 8 inclusive
-- nb: admin only (admin_only flag) and requires the command/game-speed role permission
Commands.new_command('game-speed', {'expcom-speed.description'}, 'Set game speed')
:add_param('amount', 'number-range', 0.2, 8)
:set_flag('admin_only')
:register(function(player, amount)
    game.speed = math.round(amount, 3)
    game.print{'expcom-speed.result', _C.get_actor_name(player), string.format('%.3f', amount)}
    return Commands.success
end)
