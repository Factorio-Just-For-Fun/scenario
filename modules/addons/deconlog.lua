--- Log certain actions into a file when events are triggered
-- @addon Deconlog

local Event = require 'utils.event' --- @dep utils.event
local Roles = require 'expcore.roles' --- @dep expcore.roles
local format_time = _C.format_time --- @dep expcore.common
local format_number = require('util').format_number --- @dep util
local config = require 'config.deconlog' --- @dep config.deconlog

local filepath = "log/decon.log" -- where all deconlog lines are appended

-- Append one line to the log file (helpers.write_file: append=true, player_index=0)
local function add_log(data)
	helpers.write_file(filepath, data .. "\n", true, 0) -- write data
end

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

		-- Trusted staff (Administrator/Moderator/Veteran) have the deconlog-bypass flag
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

if config.built_entity then
	-- on_built_entity: an entity was built; skip non-player builds (robots/scripts have no player_index)
	Event.add(defines.events.on_built_entity, function (e)
		if not e.player_index then return end
		local player = game.get_player(e.player_index)
		if Roles.player_has_flag(player, "deconlog-bypass") then -- trusted staff are exempt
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
		if Roles.player_has_flag(player, "deconlog-bypass") then -- trusted staff are exempt
			return
		end
		local ent = e.entity
		add_log(get_secs() .. "," .. player.name .. ",mined_entity," .. ent.surface.name .. "," .. ent.name .. "," .. pos_to_string(ent.position) .. "," .. tostring(ent.direction) .. "," .. tostring(ent.orientation))
	end)
end

-- shot_tags: maps each enabled rocket-like ammo item name to the log tag to write when
-- it is fired (rocket / explosive-rocket / the nuke's "atomic-bomb" ammo). A shot is
-- detected when the ammo inventory changes and the selected gun's ammo slot holds one
-- of these, so a single handler covers all three instead of three near-identical ones.
local shot_tags = {}
if config.fired_rocket then shot_tags["rocket"] = "shot-rocket" end
if config.fired_explosive_rocket then shot_tags["explosive-rocket"] = "shot-explosive-rocket" end
if config.fired_nuke then shot_tags["atomic-bomb"] = "shot-nuke" end

-- Only register the shot handler if at least one rocket/nuke type is enabled
if next(shot_tags) ~= nil then
	-- on_player_ammo_inventory_changed: the player's ammo inventory changed (e.g. a rocket/nuke was consumed);
	-- inspect the selected gun's ammo to work out which (if any) enabled rocket/nuke was just fired
	Event.add(defines.events.on_player_ammo_inventory_changed, function (e)
		local player = game.get_player(e.player_index)
		if not player or not player.character then
			return
		end
		if Roles.player_has_flag(player, "deconlog-bypass") then
			return
		end
		local ammo_inv = player.get_inventory(defines.inventory.character_ammo)
		local item = ammo_inv[player.character.selected_gun_index] -- the selected gun's current ammo
		if not item or not item.valid or not item.valid_for_read then
			return
		end
		local tag = shot_tags[item.name]
		if tag then -- selected ammo is an enabled rocket/nuke: log the shot at the player and muzzle positions
			add_log(get_secs() .. "," .. player.name .. "," .. tag .. "," .. player.physical_surface.name .. "," .. pos_to_string(player.physical_position) .. "," .. pos_to_string(player.shooting_state.position))
		end
	end)
end
