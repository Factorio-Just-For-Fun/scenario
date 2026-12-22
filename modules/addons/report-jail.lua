--- When a player who is online is reported, jail them automatically if two players who are online and have played for a
--- while (Regular or above) reported them. Supporters and above are never jailed this way.
-- @addon report-jail

local Event = require 'utils.event' ---@dep utils.event
local Global = require 'utils.global' --- @dep utils.global
local Jail = require 'modules.control.jail' ---@dep modules.control.jail
local Roles = require 'expcore.roles' --- @dep expcore.roles
local Reports = require 'modules.control.reports' --- @dep modules.control.reports
local format_chat_player_name = _C.format_chat_player_name --- @dep expcore.common


--- Reports that have already been acted on, so they do not count again once the player is out of jail:
--- handled[reported_name][reporter_name] = true. Reports stay listed for moderators (/get-reports).
local handled = {}
Global.register(handled, function(tbl)
    handled = tbl
end)

local reports_needed = 2

--- Whether a player has this role or a higher one; a jailed player has neither
local function is_at_least(player, role_name)
    return Roles.get_player_highest_role(player).index <= Roles.get_role_by_name(role_name).index
end

--- Check whether a player has crossed the jail threshold, and jail them if so
local function check_reports(event)
    local player = game.get_player(event.player_index)
    if not player.connected or is_at_least(player, 'Supporter') then return end
    local reports = Reports.get_reports(player)
    local done = handled[player.name] or {}

    -- Drop marks for reports that were removed since, then count only reports not yet acted on
    for by_player_name in pairs(done) do
        if not reports[by_player_name] then done[by_player_name] = nil end
    end
    local count = 0
    for by_player_name in pairs(reports) do
        local reporter = game.get_player(by_player_name) -- also returns offline players; nil for the server console
        if not done[by_player_name] and reporter and reporter.connected and is_at_least(reporter, 'Regular') then
            count = count + 1
        end
    end

    if count >= reports_needed then
        -- these reports have now been acted on (jailed now, or already in jail): they don't count after an unjail
        for by_player_name in pairs(reports) do done[by_player_name] = true end
        handled[player.name] = done

        local player_name_color = format_chat_player_name(player)
        -- jail_player returns nil if the player was already jailed, so only announce a new jailing
        if Jail.jail_player(player, '<reports>', 'reported too many times') then
            game.print{'report-jail.jail', player_name_color}
        end
    end
end

--- on_player_reported is raised by modules/control/reports whenever a report is added. A player can also be reported just
--- after they left, that is checked when they return
Event.add(Reports.events.on_player_reported, check_reports)
Event.add(defines.events.on_player_joined_game, check_reports)
