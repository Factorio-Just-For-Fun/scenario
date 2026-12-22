--- When a player triggers protection multiple times, or removes something as important as a rocket silo or a nuclear
-- reactor once, they are automatically jailed
-- @addon protection-jail

local Event = require 'utils.event' ---@dep utils.event
local Global = require 'utils.global' ---@dep utils.global
local Jail = require 'modules.control.jail' ---@dep modules.control.jail
local Protection = require 'modules.control.protection' --- @dep modules.control.protection
local config = require 'config.protection' --- @dep config.protection
local format_chat_player_name = _C.format_chat_player_name --- @dep expcore.common

--- The strikes (on_repeat_violation events) of each player, by player index: { count, last = tick of the last one }.
--- Registered in the global table so it survives map loads.
local strikes = {}
Global.register(strikes, function(tbl)
    strikes = tbl
end)

--- on_repeat_violation (raised by modules/control/protection when a player repeatedly
--- removes protected entities): add a strike and jail them if it is the last one or the entity was important
Event.add(Protection.events.on_repeat_violation, function(event)
    local player = game.get_player(event.player_index)

    local player_strikes = strikes[player.index]
    if not player_strikes or game.tick - player_strikes.last > config.strike_lifetime then
        player_strikes = { count = 0 }
        strikes[player.index] = player_strikes
    end
    player_strikes.count, player_strikes.last = player_strikes.count + 1, game.tick
    if not event.severe and player_strikes.count < config.strikes_until_jail then return end

    -- The violations have been acted on: start counting again from zero (after an unjail).
    -- The strikes are deliberately kept when the player leaves, so reconnecting can't reset them.
    strikes[player.index] = nil

    local player_name_color = format_chat_player_name(player)
    -- jail_player returns nil if the player was already jailed, so only announce a new jailing
    if Jail.jail_player(player, '<protection>', 'removed too many protected entities') then
        game.print{'protection-jail.jail', player_name_color}
    end
end)
