--[[-- Control Module - Mutes
    - Remembers who was muted with Factorio's own /mute, which only stops the normal chat and can't be read from the
      game: commands that show a player's text to everyone have to ask here.
    @control Mutes
    @alias Mutes

    @usage
    local Mutes = require 'modules.control.mutes' --- @dep modules.control.mutes
    if Mutes.is_muted(player) then return end
]]

local Event = require 'utils.event' --- @dep utils.event
local Global = require 'utils.global' --- @dep utils.global

local Mutes = {}

-- muted[player_index] = true
local muted = {}
Global.register(muted, function(tbl)
    muted = tbl
end)

--- Whether a player is muted; a mute from before this map was started is not known
-- @tparam[opt] LuaPlayer player the player to check, nil for the server console
-- @treturn boolean true when the player was muted and not unmuted since
function Mutes.is_muted(player)
    return player ~= nil and muted[player.index] == true
end

Event.add(defines.events.on_player_muted, function(event)
    muted[event.player_index] = true
end)

Event.add(defines.events.on_player_unmuted, function(event)
    muted[event.player_index] = nil
end)

return Mutes
