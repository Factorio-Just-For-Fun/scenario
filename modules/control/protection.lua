--[[-- Control Module - Protection
    - Watches players removing protected entities (the always-protected names/types in config.protection)
      and raises on_repeat_violation when a player keeps doing it
    @control Protection
    @alias Protection
]]

local Global = require 'utils.global' --- @dep utils.global
local Event = require 'utils.event' --- @dep utils.event
local config = require 'config.protection' --- @dep config.protection
local EntityProtection = {
    events = {
        --- When a player repeatedly mines protected entities
        -- @event on_repeat_violation
        -- @tparam number player_index the player index of the player who got mined the entities
        -- @tparam LuaEntity entity the last entity which was mined
        -- @tparam boolean severe true when this entity alone is reason enough to act, see always_trigger_repeat_names
        on_repeat_violation = script.generate_event_name(),
    }
}

-- Convert the config arrays of names/types into {name=true} lookup sets for O(1) membership
-- checks (mutates the config table in place; ipairs keeps incrementing so every entry is covered).
for _, config_key in ipairs{'always_protected_names', 'always_protected_types', 'always_trigger_repeat_names', 'always_trigger_repeat_types'} do
    local tbl = config[config_key]
    for key, value in ipairs(tbl) do
        tbl[key] = nil
        tbl[value] = true
    end
end

-- Require roles if a permission is assigned in the config
local Roles
if config.ignore_permission or config.ignore_severe_permission then
    Roles = require 'expcore.roles' --- @dep expcore.roles
end

----- Global Variables -----
--- Variables stored in the global table

-- Per-player repeat-violation tracking, keyed by player name -> { last = tick, count = n }
local repeats = {} -- Stores repeat removals by players

Global.register(repeats, function(tbl)
    repeats = tbl
end)

-- Who built each protected entity: unit number -> player index. entity.last_user is not enough, it becomes whoever last
-- changed a setting, so a player could make an entity "theirs" and then remove it
local builders = {}
Global.register(builders, function(tbl)
    builders = tbl
end)

-- The types of entity a player can drive and destroy something with
local vehicle_types = { ['car'] = true, ['spider-vehicle'] = true, ['locomotive'] = true }

----- Local Functions -----

--- Check if an entity is protected (its name or type is in the always_protected config)
local function is_protected(entity)
    return config.always_protected_names[entity.name] or config.always_protected_types[entity.type] or false
end

--- Check if an entity always triggers repeat protection
local function check_always_trigger_repeat(entity)
    return config.always_trigger_repeat_names[entity.name] or config.always_trigger_repeat_types[entity.type] or false
end

--- Count the removal of an entity by a player if it is protected, and raise a repeat violation once the threshold is
--- crossed
local function count_removal(player, entity)
    -- Check if the player should be ignored
    if config.ignore_admins and player.admin then return end -- admins are exempt when ignore_admins is set
    if not is_protected(entity) then return end
    local severe = check_always_trigger_repeat(entity)
    local permission = severe and config.ignore_severe_permission or config.ignore_permission
    if permission and Roles.player_allowed(player, permission) then return end
    -- the builder is not known for what a script built, such as a ghost revived with /repair: its last user is used then
    local builder = builders[entity.unit_number] or entity.last_user and entity.last_user.index
    if not builder or builder == player.index then return end -- nobody's, or what you built yourself

    -- Update repeats
    local player_repeats = repeats[player.name]
    if not player_repeats then
        player_repeats = { last = game.tick, count = 0 }
        repeats[player.name] = player_repeats
    end
    player_repeats.last = game.tick -- when this player last hit a protected entity
    player_repeats.count = player_repeats.count + 1 -- protected entities hit in the current streak

    if severe or player_repeats.count >= config.repeat_count then
        player_repeats.count = 0 -- Reset to avoid spamming of events
        script.raise_event(EntityProtection.events.on_repeat_violation, { player_index = player.index, entity = entity, severe = severe })
    end
end

----- Events -----
--- All events registered by this module

--- on_player_mined_entity fires once a player has mined an entity, just before it is destroyed. on_pre_player_mined_item
--- is not used because it also fires when the entity stays, e.g. each time a player with a full inventory tries.
--- An entity that is marked for deconstruction was counted, if at all, for the player who marked it: mining it helps them.
Event.add(defines.events.on_player_mined_entity, function(event)
    local entity = event.entity
    if not is_protected(entity) or entity.to_be_deconstructed() then return end
    count_removal(game.get_player(event.player_index), entity)
end)

--- Marking an entity counts like removing it, unless modules/addons/orders.lua (loaded before this) took the mark off
Event.add(defines.events.on_marked_for_deconstruction, function(event)
    local entity = event.entity
    if not event.player_index or not entity.valid or not is_protected(entity) or not entity.to_be_deconstructed() then return end
    count_removal(game.get_player(event.player_index), entity)
end)

--- Destroying an entity of your own force counts like removing it, whether with a weapon or by driving into it.
Event.add(defines.events.on_entity_died, function(event)
    local entity, cause = event.entity, event.cause
    -- most deaths are those of enemies and most causes are turrets, so check the entity first
    if not entity.valid or not is_protected(entity) or not cause or not cause.valid then return end
    local character = cause
    if cause.type ~= 'character' then
        character = vehicle_types[cause.type] and cause.get_driver() or nil
    end
    -- the driver is a player instead of a character when they have none, e.g. in the map editor
    local player = character and (character.is_player() and character or character.player)
    if player and entity.force == player.force then count_removal(player, entity) end
end)

--- Remember who built a protected entity; for one built by a robot that is who placed the ghost
local function on_built(event)
    local entity = event.entity
    if not entity.valid or not is_protected(entity) then return end
    local player_index = event.player_index or entity.last_user and entity.last_user.index
    if not player_index then return end
    builders[entity.unit_number] = player_index
    script.register_on_object_destroyed(entity)
end
Event.add(defines.events.on_built_entity, on_built)
Event.add(defines.events.on_robot_built_entity, on_built)
Event.add(defines.events.on_space_platform_built_entity, on_built)

--- Raised after an entity registered above is gone, in whatever way
Event.add(defines.events.on_object_destroyed, function(event)
    if event.type == defines.target_type.entity then builders[event.useful_id] = nil end
end)

--- on_nth_tick: every refresh_rate, drop the repeat counter of players whose last protected
--- removal is older than repeat_lifetime (so the count doesn't accumulate across idle gaps)
Event.on_nth_tick(config.refresh_rate, function()
    local old = game.tick - config.repeat_lifetime
    for player_name, player_repeats in pairs(repeats) do
        if player_repeats.last <= old then
            repeats[player_name] = nil
        end
    end
end)

return EntityProtection
