--[[-- Control Module - Reports
    - Adds a way to report players and store report messages.
    @control Reports
    @alias Reports

    @usage
    -- import the module from the control modules
    local Reports = require 'modules.control.reports' --- @dep modules.control.reports

    -- This will place a report on "MrBiter" (must be a valid player) the report will have been made
    -- by "Cooldude2606" (must be the player name) with the reason 'Liking biters too much'.
    Reports.report_player('MrBiter', 'Cooldude2606', 'Liking biters too much') -- true

    -- Get all the reports on a player, keyed by reporter name.
    Reports.get_reports('MrBiter') -- { Cooldude2606 = 'Liking biters too much' }

    -- This will remove the warning on 'MrBiter' (must be a valid player) which was made by 'Cooldude2606'.
    Reports.remove_report('MrBiter', 'Cooldude2606') -- true

    -- This will remove all the report that have been made against 'MrBiter'.
    Reports.remove_all('MrBiter') -- true

]]

local Game = require 'utils.game' --- @dep utils.game
local Global = require 'utils.global' --- @dep utils.global

local valid_player = Game.get_player_from_any

local Reports = {
    -- all user reports, keyed by reported-player name -> { reporter name -> reason }
    user_reports={}, -- stores all user reports, global table
    events = {
        --- When a player is reported
        -- @event on_player_reported
        -- @tparam number player_index the player index of the player who got reported
        -- @tparam string by_player_name the name of the player who made the report
        -- @tparam string reason the reason given for the report
        on_player_reported = script.generate_event_name(),
    }
}

-- keep both Reports.user_reports and the local alias in sync with the persisted global table
local user_reports = Reports.user_reports
Global.register(user_reports, function(tbl)
    Reports.user_reports = tbl
    user_reports = Reports.user_reports
end)

--- Getters.
-- Functions used to get information from reports
-- @section get-functions

--- Gets a list of all reports that a player has against them
-- @tparam LuaPlayer player the player to get the report for
-- @treturn table a list of all reports, key is by player name, value is reason
function Reports.get_reports(player)
    player = valid_player(player)
    if not player then return end

    return user_reports[player.name] or {}
end

--- Counts the number of reports that a player has aganist them
-- @tparam LuaPlayer player the player to count the reports for
-- @tparam[opt] function custom_count when given this function will be used to count the reports
-- @treturn number the number of reports that the user has
function Reports.count_reports(player, custom_count)
    player = valid_player(player)
    if not player then return end

    local reports = user_reports[player.name] or {}
    if custom_count then
        -- sum custom_count(player, by_player_name, reason) over each report instead of counting
        local ctn = 0
        for by_player_name, reason in pairs(reports) do
            ctn = ctn + custom_count(player, by_player_name, reason)
        end
        return ctn
    else
        return table_size(reports) -- number of distinct reporters
    end
end

--- Setters.
-- Functions used to get information from reports
-- @section set-functions

--- Adds a report to a player, each player can only report another player once
-- @tparam LuaPlayer player the player to add the report to
-- @tparam string by_player_name the name of the player that is making the report
-- @tparam[opt='Non given.'] string reason the reason that the player is being reported
-- @treturn boolean whether the report was added successfully
function Reports.report_player(player, by_player_name, reason)
    player = valid_player(player)
    if not player then return end
    local player_name = player.name

    if reason == nil or not reason:find("%S") then reason = 'No reason given' end

    local reports = user_reports[player_name]
    if not reports then
        reports = {}
        user_reports[player_name] = reports
    end

    if reports[by_player_name] then
        return false
    else
        reports[by_player_name] = reason
    end

    script.raise_event(Reports.events.on_player_reported, {
        name = Reports.events.on_player_reported,
        tick = game.tick,
        player_index = player.index,
        by_player_name = by_player_name,
        reason = reason
    })

    return true
end

--- Removes a report from a player
-- @tparam LuaPlayer player the player to remove the report from
-- @tparam string reported_by_name the name of the player that made the report
-- @treturn boolean whether the report was removed successfully
function Reports.remove_report(player, reported_by_name)
    player = valid_player(player)
    if not player then return end

    local reports = user_reports[player.name]
    if not reports then
        return false
    end

    local reason = reports[reported_by_name]
    if not reason then
        return false
    end

    reports[reported_by_name] = nil
    -- drop the empty table so the player no longer shows up in user_reports (e.g. /get-reports)
    if next(reports) == nil then
        user_reports[player.name] = nil
    end
    return true
end

--- Removes all reports from a player
-- @tparam LuaPlayer player the player to remove the reports from
-- @treturn boolean whether the reports were removed successfully
function Reports.remove_all(player)
    player = valid_player(player)
    if not player then return end

    local reports = user_reports[player.name]
    if not reports then
        return false
    end

    user_reports[player.name] = nil
    return true
end

return Reports
