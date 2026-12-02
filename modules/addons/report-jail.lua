--- When a player is reported, jail them automatically if enough other players (by online time)
--- are piling on: the reported player needs 2+ reports, and the reporters' combined online time
--- must exceed twice the reported player's online time AND a 30-minute floor.
-- @addon report-jail

local Event = require 'utils.event' ---@dep utils.event
local Jail = require 'modules.control.jail' ---@dep modules.control.jail
local Reports = require 'modules.control.reports' --- @dep modules.control.reports
local format_chat_player_name = _C.format_chat_player_name --- @dep expcore.common

--[[-- Count-callback for Reports.count_reports(player, reporter_playtime): returns a single
reporter's contribution toward the "total reporter playtime".
@tparam[opt] any _ the reported player (unused; first arg of the count callback)
@tparam string by_player_name the name of the reporter to measure
@tparam[opt] any _ the report reason (unused; third arg of the count callback)
@treturn number the reporter's online_time (per-session ticks), or 0 if they're not connected
]]
local function reporter_playtime(_, by_player_name, _)
    local player = game.get_player(by_player_name)
    if player == nil then
        return 0 -- reporter is offline, contributes nothing
    end
    return player.online_time
end

--- on_player_reported (raised by modules/control/reports whenever a report is added):
--- check whether the reported player has now crossed the jail threshold
Event.add(Reports.events.on_player_reported, function(event)
    local player = game.get_player(event.player_index)
    local total_playtime = Reports.count_reports(player, reporter_playtime) -- sum of connected reporters' online_time (ticks)

    -- Jail the reported player if more than one report was filed and the combined
    -- reporter playtime exceeds both twice the reported player's playtime and a 30 min floor (108000 ticks).
    -- player.online_time is per-session ticks, so both sides of the comparison are in ticks.
    if (Reports.count_reports(player) > 1) and (total_playtime > math.max(player.online_time * 2, 108000)) then
        local player_name_color = format_chat_player_name(player)
        -- jail_player returns nil if the player was already jailed, so only announce a new jailing
        if Jail.jail_player(player, '<reports>', 'Reported by too many players, please wait for a moderator.') then
            game.print{'report-jail.jail', player_name_color}
        end
    end
end)
