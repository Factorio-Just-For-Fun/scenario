--- Watches the orders players give to robots, which permission groups can't fully control
-- @addon Orders

local Event = require 'utils.event' --- @dep utils.event

--- Whether a player's permission group lets them use the deconstruction planner. One order raises an event for every
-- entity in it, all in the same tick, so the last answer is kept for the rest of that tick
local last_check = { tick = -1 }
local function may_deconstruct(player_index, tick)
    if last_check.tick ~= tick or last_check.player_index ~= player_index then
        local group = game.players[player_index].permission_group
        last_check = {
            tick = tick, player_index = player_index,
            allowed = not group or group.allows_action(defines.input_action.deconstruct)
        }
    end
    return last_check.allowed
end

--- Building a blueprint over other entities ("super forced") marks what is in the way for deconstruction, and is allowed
-- by the action for building. Take the mark off when the player may not deconstruct, unless it is on something of
-- their own; trees and rocks belong to no force and stay marked, as with any blueprint placed over a forest
Event.add(defines.events.on_marked_for_deconstruction, function(event)
    if not event.player_index or may_deconstruct(event.player_index, event.tick) then return end
    local entity, player = event.entity, game.players[event.player_index]
    if not entity.valid or entity.force ~= player.force then return end
    local last_user = entity.last_user
    if last_user and last_user.index == player.index then return end
    entity.cancel_deconstruction(player.force, player)
end)
