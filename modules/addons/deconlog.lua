--- Log certain actions into a file when events are triggered
-- @addon Deconlog

local Event = require 'utils.event' --- @dep utils.event
local Global = require 'utils.global' --- @dep utils.global
local Roles = require 'expcore.roles' --- @dep expcore.roles
local format_time = _C.format_time --- @dep expcore.common
local format_number = require('util').format_number --- @dep util
local config = require 'config.deconlog' --- @dep config.deconlog

local filepath = "log/decon.log" -- where all deconlog lines are appended

-- Lines waiting to be written. One drag of a blueprint or planner raises an event for every entity, all in one tick, and
-- each write opens the file, so a tick's lines are written together at the start of the next tick. Not kept in storage:
-- it only decides what is written to the file, and only the server writes it
local pending_lines = {}

-- Add one line to the log file
local function add_log(data)
    pending_lines[#pending_lines + 1] = data
end

Event.add(defines.events.on_tick, function()
    if #pending_lines == 0 then return end
    pending_lines[#pending_lines + 1] = '' -- ends the last line
    helpers.write_file(filepath, table.concat(pending_lines, '\n'), true, 0) -- append, on the server only
    pending_lines = {}
end)

-- Timestamp for a log line: in-game elapsed time (game.tick) as "h m s", not wall-clock
local function get_secs()
    return format_time(game.tick, { hours = true, minutes = true, seconds = true, string = true })
end

-- Format a position as "x,y"
local function pos_to_string(pos)
    return tostring(pos.x) .. "," .. tostring(pos.y)
end

-- Format a position for a chat GPS link as "[gps=x,y,surface]"
local function pos_to_gps_string(pos, surface)
    return '[gps=' .. string.format('%.1f', pos.x) .. ',' .. string.format('%.1f', pos.y) .. ',' .. surface.name .. ']'
end

local print_to_players = _C.print_to_players --- @dep expcore.common

-- Truncate/re-initialise the log file at the start of a map (append=false overwrites)
Event.on_init(function()
    helpers.write_file(filepath, "\n", false, 0) -- write data
end)

if config.decon_area then
    -- on_player_deconstructed_area: a player deconstructed an area with the deconstruction planner
    Event.add(defines.events.on_player_deconstructed_area, function(e)
        local player = game.get_player(e.player_index)

        -- Administrators and Moderators have the deconlog-bypass flag
        if Roles.player_has_flag(player, 'deconlog-bypass') then
            return
        end

        -- alt-selection cancels deconstruction: log it as such and never warn admins about it
        if e.alt then
            add_log(get_secs() .. ',' .. player.name .. ',cancel_decon_area,' .. e.surface.name .. ',' .. pos_to_string(e.area.left_top) .. ',' .. pos_to_string(e.area.right_bottom))
            return
        end

        -- Size the deconstruction by counting the force's entities in the area. Count (no table is built) and stop at
        -- the warning threshold, so a huge planner drag from map view can't make every peer scan the whole area.
        local warn_threshold = 250
        local count = e.surface.count_entities_filtered{area=e.area, force=player.force, limit=warn_threshold + 1}

        if count > warn_threshold then -- large deconstruction (over 250 entities): also warn admins in chat
            print_to_players(true, {'deconlog.decon', player.name, e.surface.name, pos_to_gps_string(e.area.left_top, e.surface), pos_to_gps_string(e.area.right_bottom, e.surface), format_number(warn_threshold) .. '+'})
        end

        add_log(get_secs() .. ',' .. player.name .. ',decon_area,' .. e.surface.name .. ',' .. pos_to_string(e.area.left_top) .. ',' .. pos_to_string(e.area.right_bottom))
    end)
end

-- Single entities are most of the log, so they are left out for more roles than areas and shots
local function skips_entities(player)
    return Roles.player_has_flag(player, 'deconlog-bypass') or Roles.player_has_flag(player, 'deconlog-bypass-entities')
end

if config.built_entity then
    -- on_built_entity: an entity was built; skip non-player builds (robots/scripts have no player_index)
    Event.add(defines.events.on_built_entity, function (e)
        if not e.player_index then return end
        local player = game.get_player(e.player_index)
        if skips_entities(player) then
            return
        end
        local ent = e.entity
        add_log(get_secs() .. "," .. player.name .. ",built_entity," .. ent.surface.name .. "," .. ent.name .. "," .. pos_to_string(ent.position) .. "," .. tostring(ent.direction) .. "," .. tostring(ent.orientation))
    end)
end

if config.mined_entity then
    -- on_player_mined_entity: a player mined an entity
    Event.add(defines.events.on_player_mined_entity, function (e)
        local player = game.get_player(e.player_index)
        if skips_entities(player) then
            return
        end
        local ent = e.entity
        add_log(get_secs() .. "," .. player.name .. ",mined_entity," .. ent.surface.name .. "," .. ent.name .. "," .. pos_to_string(ent.position) .. "," .. tostring(ent.direction) .. "," .. tostring(ent.orientation))
    end)
end

-- shot_tags: maps each enabled rocket-like ammo item name to the log tag to write when
-- it is fired (rocket / explosive-rocket / the nuke's "atomic-bomb" ammo).
local shot_tags = {}
if config.fired_rocket then shot_tags["rocket"] = "shot-rocket" end
if config.fired_explosive_rocket then shot_tags["explosive-rocket"] = "shot-explosive-rocket" end
if config.fired_nuke then shot_tags["atomic-bomb"] = "shot-nuke" end

-- Only register the shot handler if at least one rocket/nuke type is enabled
if next(shot_tags) ~= nil then
    -- The ammo each player had after the last change, player index -> gun index -> { name=, count= }. There is no event
    -- for a shot, so one is told from loading by the count going down by one round
    local last_ammo = {}
    Global.register(last_ammo, function(tbl)
        last_ammo = tbl
    end)

    -- Whether the change from old to new ammo in the selected gun was a shot. Taking a single round out by hand looks
    -- the same and is logged too: better one line too many than a missing nuke
    local function is_shot(player, old, new)
        if not old then return false end
        if not new then return old.count == 1 end
        if new.name ~= old.name then return false end
        if new.count == old.count - 1 then return true end
        -- the last round was fired and the gun reloaded from the inventory at once
        return old.count == 1 and new.count >= 1 and player.shooting_state.state ~= defines.shooting.not_shooting
    end

    -- on_player_ammo_inventory_changed: the player's ammo inventory changed (e.g. a rocket/nuke was consumed);
    -- compare the selected gun's ammo with what it was to work out which (if any) enabled rocket/nuke was just fired
    Event.add(defines.events.on_player_ammo_inventory_changed, function (e)
        local player = game.get_player(e.player_index)
        local character = player and player.character
        local ammo_inv = character and character.get_inventory(defines.inventory.character_ammo)
        if not ammo_inv then
            last_ammo[e.player_index] = nil
            return
        end

        -- remember every gun's rockets, switching guns raises no event
        local old_ammo, new_ammo = last_ammo[e.player_index] or {}, {}
        for index = 1, #ammo_inv do
            local item = ammo_inv[index]
            if item.valid_for_read and shot_tags[item.name] then
                new_ammo[index] = { name = item.name, count = item.count }
            end
        end
        last_ammo[e.player_index] = next(new_ammo) and new_ammo or nil

        if Roles.player_has_flag(player, "deconlog-bypass") then
            return
        end
        local index = character.selected_gun_index
        local old = old_ammo[index]
        if is_shot(player, old, new_ammo[index]) then -- log the shot at the player and muzzle positions
            add_log(get_secs() .. "," .. player.name .. "," .. shot_tags[old.name] .. "," .. player.physical_surface.name .. "," .. pos_to_string(player.physical_position) .. "," .. pos_to_string(player.shooting_state.position))
        end
    end)

    -- The rockets of a dead character are gone without having been fired
    Event.add(defines.events.on_player_died, function (e)
        last_ammo[e.player_index] = nil
    end)
end
