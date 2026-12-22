--[[-- Commands Module - Reports
    - Adds a commands that allow players to report other players
    @commands Reports
]]

local Roles = require 'expcore.roles' --- @dep expcore.roles
local Commands = require 'expcore.commands' --- @dep expcore.commands
local Reports = require 'modules.control.reports' --- @dep modules.control.reports
local Global = require 'utils.global' --- @dep utils.global
local format_chat_player_name = _C.format_chat_player_name--- @dep expcore.common
require 'config.expcore.command_general_parse'

local get_actor_name = _C.get_actor_name --- @dep expcore.common
local sanitize_chat_string = _C.sanitize_chat_string --- @dep expcore.common

--- The tick of each player's last report, by player index
local last_report = {}
Global.register(last_report, function(tbl)
    last_report = tbl
end)

local report_cooldown = 3600 -- 1 minute between two reports by the same player
local max_offline_time = 10*3600 -- 10 minutes, a report is about something that is going on or just happened

--- Reports a player. Everyone is told that they were reported, the reason is only for those who can act on it: it is
-- free text from anyone, about somebody who may not have done anything
-- @command report
-- @tparam LuaPlayer action_player the player to report
-- @tparam string reason the reason the player is being reported
-- nb: no admin_only flag; requires the command/report role permission
-- nb: the custom player parser rejects report-immune targets and self-reports
Commands.new_command('report', {'expcom-report.description-report'})
:add_param('player', false, function(input, player, reject)
    input = Commands.parse('player', input, player, reject)
    if not input then return end
    if Roles.player_has_flag(input, 'report-immune') then
        return reject{'expcom-report.player-immune'}
    elseif player == input then
        return reject{'expcom-report.self-report'}
    elseif not input.connected and game.tick - input.last_online > max_offline_time then
        return reject{'expcom-report.offline'}
    else
        return input
    end
end)
:add_param('reason', false)
:add_alias('report-player')
:enable_auto_concat()
:register(function(player, action_player, reason)
    local last_tick = player and last_report[player.index]
    if last_tick and game.tick - last_tick < report_cooldown then return Commands.error{'expcom-report.cooldown'} end
    reason = sanitize_chat_string(reason)
    local action_player_name_color = format_chat_player_name(action_player)
    local by_player_name = get_actor_name(player)
    local by_player_name_color = format_chat_player_name(player)
    if Reports.report_player(action_player, by_player_name, reason) then
        if player then last_report[player.index] = game.tick end
        for _, next_player in pairs(game.connected_players) do
            if next_player.admin then
                next_player.print{'expcom-report.admin', action_player_name_color, by_player_name_color, reason}
            elseif Roles.player_allowed(next_player, 'command/jail') then
                next_player.print{'expcom-report.non-admin', action_player_name_color, reason}
            else
                next_player.print{'expcom-report.filed', action_player_name_color}
            end
        end
    else
        return Commands.error{'expcom-report.already-reported'}
    end
end)

--- Gets a list of all reports that a player has on them. If no player then lists all players and the number of reports on them.
-- @command get-reports
-- @tparam[opt] LuaPlayer player the player to list the reports for; omit to list every player with a report count
-- nb: no admin_only flag; requires the command/get-reports role permission
Commands.new_command('get-reports', {'expcom-report.description-get-reports'})
:add_param('player', true, 'player')
:add_alias('reports', 'list-reports')
:register(function(_, player)
    if player then
        local reports = Reports.get_reports(player)
        local player_name_color = format_chat_player_name(player)
        Commands.print{'expcom-report.player-report-title', player_name_color}
        for player_name, reason in pairs(reports) do
            local by_player_name_color = format_chat_player_name(player_name)
            Commands.print{'expcom-report.list', by_player_name_color, reason}
        end
    else
        local user_reports = Reports.user_reports
        Commands.print{'expcom-report.player-count-title'}
        for player_name in pairs(user_reports) do
            local player_name_color = format_chat_player_name(player_name)
            local report_count = Reports.count_reports(player_name)
            Commands.print{'expcom-report.list', player_name_color, report_count}
        end
    end
end)

--- Clears all reports from a player or just the report from one player.
-- @command clear-reports
-- @tparam LuaPlayer action_player the player to clear the report(s) from
-- @tparam[opt] LuaPlayer from_player when given, only that reporter's report is removed (otherwise all are removed)
-- nb: no admin_only flag; requires the command/clear-reports role permission
Commands.new_command('clear-reports', {'expcom-report.description-clear-reports'})
:add_param('player', false, 'player')
:add_param('from-player', true, 'player')
:register(function(player, action_player, from_player)
    if from_player then
        if not Reports.remove_report(action_player, from_player.name) then
            return Commands.error{'expcom-report.not-reported'}
        end
    else
        if not Reports.remove_all(action_player) then
            return Commands.error{'expcom-report.not-reported'}
        end
    end
    local action_player_name_color = format_chat_player_name(action_player)
    local by_player_name_color = format_chat_player_name(player)
    game.print{'expcom-report.removed', action_player_name_color, by_player_name_color}
end)
