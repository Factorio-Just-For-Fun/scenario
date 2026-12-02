--[[-- Commands Module - Bot queue
    - Adds a command that allows changing bot queue
    @commands Bot Queue
]]

local Commands = require 'expcore.commands' --- @dep expcore.commands
require 'config.expcore.command_general_parse'

--- Gets the player's force construction-queue bot attempt rates (success and failed attempts per tick)
-- @command bot-queue-get
-- nb: admin only (admin_only flag) and requires the command/bot-queue-get role permission
Commands.new_command('bot-queue-get', {'expcom-bot-queue.description-get'}, 'Get bot queue')
:set_flag('admin_only')
:register(function(player)
    if not player then return Commands.error('This command can only be used by an in-game player') end -- rcon has no player
    -- read the two force-level construction-queue settings for the caller's force
    local s = player.force.max_successful_attempts_per_tick_per_construction_queue
    local f = player.force.max_failed_attempts_per_tick_per_construction_queue
    return Commands.success{'expcom-bot-queue.result', player.name, s, f}
end)

--- Sets the player's force construction-queue bot attempt rates to a fixed 3:1 success:failure ratio
-- @command bot-queue-set
-- @tparam integer amount the queue magnitude (1-20); success attempts are set to 3×amount, failed to 1×amount
-- nb: admin only (admin_only flag) and requires the command/bot-queue-set role permission
Commands.new_command('bot-queue-set', {'expcom-bot-queue.description-set'}, 'Set bot queue')
:add_param('amount', 'integer-range', 1, 20)
:set_flag('admin_only')
:register(function(player, amount)
    if not player then return Commands.error('This command can only be used by an in-game player') end -- rcon has no player
    -- success attempts are always 3× the failed attempts, both scaled by amount
    player.force.max_successful_attempts_per_tick_per_construction_queue = 3 * amount
    player.force.max_failed_attempts_per_tick_per_construction_queue = 1 * amount
    game.print{'expcom-bot-queue.result', player.name, 3 * amount, 1 * amount}
    return Commands.success
end)
