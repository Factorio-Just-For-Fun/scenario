--- When a player is reported, jail them automatically if enough other players (by online time)
--- are piling on: the reported player needs 2+ reports not yet acted on, and the online reporters'
--- combined online time must exceed twice the reported player's online time AND a 30-minute floor.
-- @addon report-jail

local Event = require 'utils.event' ---@dep utils.event
local Global = require 'utils.global' --- @dep utils.global
local Jail = require 'modules.control.jail' ---@dep modules.control.jail
local Reports = require 'modules.control.reports' --- @dep modules.control.reports
local format_chat_player_name = _C.format_chat_player_name --- @dep expcore.common


--- Reports that have already been acted on, so they do not count again once the player is out of jail:
--- handled[reported_name][reporter_name] = true. Reports stay listed for moderators (/get-reports).
local handled = {}
Global.register(handled, function(tbl)
    handled = tbl
end)

--[[-- A single reporter's contribution toward the "total reporter playtime".
@tparam string by_player_name the name of the reporter to measure
@treturn number the reporter's online_time (ticks played on this save, all sessions), or 0 if they are not connected
]]
local function reporter_playtime(by_player_name)
    local player = game.get_player(by_player_name)
    -- game.get_player also returns offline players, so check connected explicitly
    if player == nil or not player.connected then
        return 0 -- reporter is offline, contributes nothing
    end
    return player.online_time
end

--- on_player_reported (raised by modules/control/reports whenever a report is added):
--- check whether the reported player has now crossed the jail threshold
Event.add(Reports.events.on_player_reported, function(event)
    local player = game.get_player(event.player_index)
    local reports = Reports.get_reports(player)
    local done = handled[player.name] or {}

    -- Drop marks for reports that were removed since, then count only reports not yet acted on
    for by_player_name in pairs(done) do
        if not reports[by_player_name] then done[by_player_name] = nil end
    end
    local count, total_playtime = 0, 0
    for by_player_name in pairs(reports) do
        if not done[by_player_name] then
            count = count + 1
            total_playtime = total_playtime + reporter_playtime(by_player_name)
        end
    end

    -- Jail the reported player if more than one new report was filed and the combined playtime of the
    -- online reporters exceeds both twice the reported player's playtime and a 30 min floor (108000 ticks).
    -- player.online_time is total ticks played on this save, so both sides of the comparison are in ticks.
    if count > 1 and total_playtime > math.max(player.online_time * 2, 108000) then
        -- these reports have now been acted on (jailed now, or already in jail): they don't count after an unjail
        for by_player_name in pairs(reports) do done[by_player_name] = true end
        handled[player.name] = done

        local player_name_color = format_chat_player_name(player)
        -- jail_player returns nil if the player was already jailed, so only announce a new jailing
        if Jail.jail_player(player, '<reports>', 'reported too many times') then
            game.print{'report-jail.jail', player_name_color}
        end
    end
end)
