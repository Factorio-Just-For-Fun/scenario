--- Writes moderation events (reports, jails, unjails) and script errors to ext/moderation.out, one JSON object per line,
-- for the external service to post to a staff channel
-- @addon Moderation-Feed

local Event = require 'utils.event' --- @dep utils.event
local Reports = require 'modules.control.reports' --- @dep modules.control.reports
local Jail = require 'modules.control.jail' --- @dep modules.control.jail
local ErrorLog = require 'utils.error_log' --- @dep utils.error_log

local filepath = 'ext/moderation.out'

--- Appends one event; player_index 0 writes on the server only
-- @tparam table entry the event: event, player, by and reason (left out for an unjail without one), or for a
-- script_error: event, where and message
local function write_event(entry)
    entry.tick = game and game.tick -- there is no game in on_load
    helpers.write_file(filepath, helpers.table_to_json(entry)..'\n', true, 0)
end

Event.add(Reports.events.on_player_reported, function(event)
    local player = game.get_player(event.player_index)
    write_event{ event = 'report', player = player.name, by = event.by_player_name, reason = event.reason }
end)

Event.add(Jail.events.on_player_jailed, function(event)
    local player = game.get_player(event.player_index)
    write_event{ event = 'jail', player = player.name, by = event.by_player_name, reason = event.reason }
end)

Event.add(Jail.events.on_player_unjailed, function(event)
    local player = game.get_player(event.player_index)
    write_event{ event = 'unjail', player = player.name, by = event.by_player_name, reason = event.reason }
end)

-- An error in a tick handler comes 60 times a second, so each place in the code is reported once in this many ticks
local error_interval = 10*60*60
local max_message_length = 500

-- When each place was last reported. Not in storage: it only decides what is written to the file, never what
-- happens in the game, so it may differ between peers. A restart of the server reports an error again
local last_reported = {}

ErrorLog.on_error(function(where, err)
    local message = err:match('^[^\n]*') -- the traceback is in the log
    local place = message:match('^.-:%d+:') or where
    local tick = game and game.tick or 0
    if last_reported[place] and tick - last_reported[place] < error_interval then return end
    last_reported[place] = tick
    if #message > max_message_length then
        message = message:sub(1, max_message_length):gsub('[\192-\255][\128-\191]*$', '')..'...' -- no half characters
    end
    write_event{ event = 'script_error', where = where, message = message }
end)
