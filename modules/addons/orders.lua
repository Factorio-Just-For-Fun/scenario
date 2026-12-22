--- Watches the orders players give to robots, which permission groups can't fully control
-- @addon Orders

local Event = require 'utils.event' --- @dep utils.event
local Global = require 'utils.global' --- @dep utils.global
local Jail = require 'modules.control.jail' --- @dep modules.control.jail

--- What each player had marked lately, by player index: a list, oldest first, of
-- { kind = 'deconstruct' or 'upgrade', tick, surface_index, left, top, right, bottom }, one for everything they marked in
-- a tick. Areas rather than entities, an order can have tens of thousands of those
local orders = {}
Global.register(orders, function(tbl)
    orders = tbl
end)
local max_orders = 100
local max_order_age = 30*3600 -- 30 minutes, by then robots are usually done and the area may be marked by others

local function remember_order(kind, event)
    local list = orders[event.player_index]
    if not list then
        list = {}
        orders[event.player_index] = list
    end
    local position, surface_index = event.entity.position, event.entity.surface_index
    local x, y, last = position.x, position.y, list[#list]
    if last and last.tick == event.tick and last.kind == kind and last.surface_index == surface_index then
        last.left, last.right = math.min(last.left, x), math.max(last.right, x)
        last.top, last.bottom = math.min(last.top, y), math.max(last.bottom, y)
    else
        if #list >= max_orders then table.remove(list, 1) end
        list[#list + 1] = {
            kind = kind, tick = event.tick, surface_index = surface_index, left = x, top = y, right = x, bottom = y
        }
    end
end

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
local function is_taken_back(event)
    if may_deconstruct(event.player_index, event.tick) then return false end
    local entity, player = event.entity, game.players[event.player_index]
    if entity.force ~= player.force then return false end
    local last_user = entity.last_user
    return not last_user or last_user.index ~= player.index
end

Event.add(defines.events.on_marked_for_deconstruction, function(event)
    if not event.player_index or not event.entity.valid then return end
    if is_taken_back(event) then
        local player = game.players[event.player_index]
        event.entity.cancel_deconstruction(player.force, player)
    else
        remember_order('deconstruct', event)
    end
end)

Event.add(defines.events.on_marked_for_upgrade, function(event)
    if event.player_index and event.entity.valid then remember_order('upgrade', event) end
end)

--- Robots would go on with the orders of a player who is in jail: cancel what they marked lately and is not done yet
Event.add(Jail.events.on_player_jailed, function(event)
    local player, list = game.players[event.player_index], orders[event.player_index]
    orders[event.player_index] = nil
    last_check.tick = -1 -- the rest of an order that led to the jail is taken back too
    for _, order in ipairs(list or {}) do
        local surface = game.get_surface(order.surface_index)
        if surface and game.tick - order.tick <= max_order_age then
            -- the corners are the centres of entities, so any margin includes them
            local area = { { order.left - 0.1, order.top - 0.1 }, { order.right + 0.1, order.bottom + 0.1 } }
            if order.kind == 'deconstruct' then
                surface.cancel_deconstruct_area{ area = area, force = player.force, player = player, skip_fog_of_war = false }
            else
                for _, entity in pairs(surface.find_entities_filtered{ area = area, force = player.force, to_be_upgraded = true }) do
                    entity.cancel_upgrade(player.force, player)
                end
            end
        end
    end
end)
