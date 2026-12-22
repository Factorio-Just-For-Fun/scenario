--- Writes moderation events (reports, jails, unjails) to ext/moderation.out, one JSON object per line,
-- for the external service to post to a staff channel
-- @addon Moderation-Feed

local Event = require 'utils.event' --- @dep utils.event
local Reports = require 'modules.control.reports' --- @dep modules.control.reports
local Jail = require 'modules.control.jail' --- @dep modules.control.jail

local filepath = 'ext/moderation.out'

--- Appends one event; player_index 0 writes on the server only
-- @tparam table entry the event: event, player, by and reason (left out for an unjail without one)
local function write_event(entry)
    entry.tick = game.tick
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
