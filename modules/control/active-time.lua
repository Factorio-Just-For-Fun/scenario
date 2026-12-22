--[[-- Control Module - Active Time
    - Counts how long each player has really played on this map. player.online_time also grows while somebody is idle,
      and the statistics Playtime and AfkTime are those of all maps together.
    @control ActiveTime
    @alias ActiveTime

    @usage
    local ActiveTime = require 'modules.control.active-time' --- @dep modules.control.active-time
    if ActiveTime.get_minutes(player) >= 60 then game.print(player.name..' has played for an hour') end
]]

local Event = require 'utils.event' --- @dep utils.event
local Global = require 'utils.global' --- @dep utils.global

local ActiveTime = {}

local max_idle_time = 5*3600 -- 5 minutes without doing anything, as for the statistic AfkTime

-- minutes[player_index] = number of minutes
local minutes = {}
Global.register(minutes, function(tbl)
    minutes = tbl
end)

--- How long a player has played on this map without being idle
-- @tparam LuaPlayer player the player to look up
-- @treturn number the time in minutes
function ActiveTime.get_minutes(player)
    return minutes[player.index] or 0
end

Event.on_nth_tick(3600, function()
    for _, player in pairs(game.connected_players) do
        if player.afk_time <= max_idle_time then
            minutes[player.index] = (minutes[player.index] or 0) + 1
        end
    end
end)

return ActiveTime
