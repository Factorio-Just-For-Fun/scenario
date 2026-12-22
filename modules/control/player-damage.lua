--[[-- Control Module - Player Damage
    - Passes on the damage events that involve a player's character, which is what the damage statistic and the
      damage popups need. on_entity_damaged is one of the most frequent events of all (every turret shot, every bite)
      and reading its cause is most of the work, so that is done once here instead of in each module.
    @control PlayerDamage
    @alias PlayerDamage

    @usage
    local PlayerDamage = require 'modules.control.player-damage' --- @dep modules.control.player-damage
    PlayerDamage.on_damage(function(event, entity, attacker)
        if attacker then game.print(entity.name..' was hit by a character') end
    end)
]]

local Event = require 'utils.event' --- @dep utils.event

local PlayerDamage = {}

local listeners = {}

--- The types of entity the event is raised for, set in the engine so that damage to anything else (walls, belts,
-- buildings, trees, asteroids) never reaches Lua. These are the character and everything an enemy can be
local damaged_types = {
    'character', 'unit', 'unit-spawner', 'turret', 'spider-unit', 'spider-leg', 'segmented-unit', 'segment',
}

--- Add a function called when a character is hit, or hits something of the types above; only while files are loading
-- @tparam function listener called with the event, the entity that was hit and the character which hit it, nil when it
-- was not a character
function PlayerDamage.on_damage(listener)
    if _LIFECYCLE ~= _STAGE.control then error('can only be called during the control stage', 2) end
    listeners[#listeners + 1] = listener
end

Event.add(defines.events.on_entity_damaged, function(event)
    local entity, cause = event.entity, event.cause
    local attacker = cause and cause.valid and cause.type == 'character' and cause or nil
    if not entity.valid or not attacker and entity.type ~= 'character' then return end
    for index = 1, #listeners do listeners[index](event, entity, attacker) end
end)

-- Has to come after the event was registered, and holds for every handler of the event
local filters = {}
for index, type_name in ipairs(damaged_types) do filters[index] = { filter = 'type', type = type_name } end
script.set_event_filter(defines.events.on_entity_damaged, filters)

return PlayerDamage
