--- When a player triggers protection multiple times they are automatically jailed
-- @addon protection-jail

local Event = require 'utils.event' ---@dep utils.event
local Global = require 'utils.global' ---@dep utils.global
local Jail = require 'modules.control.jail' ---@dep modules.control.jail
local Protection = require 'modules.control.protection' --- @dep modules.control.protection
local format_chat_player_name = _C.format_chat_player_name --- @dep expcore.common

--- Per-player count of on_repeat_violation events, keyed by player index. A player is
--- jailed once this reaches 3. Registered in the global table so it survives map loads.
local repeat_count = {}
Global.register(repeat_count, function(tbl)
    repeat_count = tbl
end)

--- on_repeat_violation (raised by modules/control/protection when a player repeatedly
--- removes protected entities): bump this player's counter and jail them on the 3rd one
Event.add(Protection.events.on_repeat_violation, function(event)
    local player = game.get_player(event.player_index)

    -- Increment the counter
    if repeat_count[player.index] then
        repeat_count[player.index] = repeat_count[player.index] + 1
    else
        repeat_count[player.index] = 1
    end

    -- Jail if needed (jail on the third repeat violation)
    if repeat_count[player.index] < 3 then
        return
    end

    local player_name_color = format_chat_player_name(player)
    -- jail_player returns nil if the player was already jailed, so only announce a new jailing
    if Jail.jail_player(player, '<protection>', 'Removed too many protected entities, please wait for a moderator.') then
        game.print{'protection-jail.jail', player_name_color}
    end
end)

--- on_player_left_game: drop this player's repeat-violation counter so it doesn't carry over to a later session
Event.add(defines.events.on_player_left_game, function(event)
    repeat_count[event.player_index] = nil
end)