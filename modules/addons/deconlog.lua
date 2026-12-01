--- Log certain actions into a file when events are triggered
-- @addon Deconlog

local Event = require 'utils.event' --- @dep utils.event
local Roles = require 'expcore.roles' --- @dep expcore.roles
local format_time = _C.format_time --- @dep expcore.common
local format_number = require('util').format_number --- @dep util
local config = require 'config.deconlog' --- @dep config.deconlog

local filepath = "log/decon.log"

local function add_log(data)
	helpers.write_file(filepath, data .. "\n", true, 0) -- write data
end

local function get_secs()
	return format_time(game.tick, { hours = true, minutes = true, seconds = true, string = true })
end

local function pos_to_string(pos)
	return tostring(pos.x) .. "," .. tostring(pos.y)
end

local function pos_to_gps_string(pos, surface)
	return '[gps=' .. string.format('%.1f', pos.x) .. ',' .. string.format('%.1f', pos.y) .. ',' .. surface.name .. ']'
end

local print_to_players = _C.print_to_players --- @dep expcore.common

Event.on_init(function()
	helpers.write_file(filepath, "\n", false, 0) -- write data
end)

if config.decon_area then
	Event.add(defines.events.on_player_deconstructed_area, function(e)
		if e.alt then
			return
		end

		local player = game.get_player(e.player_index)

		if Roles.player_has_flag(player, 'deconlog-bypass') then
			return
		end

		local items = e.surface.find_entities_filtered{area=e.area, force=player.force}

		if #items > 250 then
			print_to_players(true, {'deconlog.decon', player.name, e.surface.name, pos_to_gps_string(e.area.left_top, e.surface), pos_to_gps_string(e.area.right_bottom, e.surface), format_number(#items)})
		end

		add_log(get_secs() .. ',' .. player.name .. ',decon_area,' .. e.surface.name .. ',' .. pos_to_string(e.area.left_top) .. ',' .. pos_to_string(e.area.right_bottom))
	end)
end

if config.built_entity then
	Event.add(defines.events.on_built_entity, function (e)
		if not e.player_index then return end
		local player = game.get_player(e.player_index)
		if Roles.player_has_flag(player, "deconlog-bypass") then
			return
		end
		local ent = e.entity
		add_log(get_secs() .. "," .. player.name .. ",built_entity," .. ent.name .. "," .. pos_to_string(ent.position) .. "," .. tostring(ent.direction) .. "," .. tostring(ent.orientation))
	end)
end

if config.mined_entity then
	Event.add(defines.events.on_player_mined_entity, function (e)
		local player = game.get_player(e.player_index)
		if Roles.player_has_flag(player, "deconlog-bypass") then
			return
		end
		local ent = e.entity
		add_log(get_secs() .. "," .. player.name .. ",mined_entity," .. ent.name .. "," .. pos_to_string(ent.position) .. "," .. tostring(ent.direction) .. "," .. tostring(ent.orientation))
	end)
end

-- Log the shot of the enabled rocket-like items (rocket / explosive rocket / nuke)
local shot_tags = {}
if config.fired_rocket then shot_tags["rocket"] = "shot-rocket" end
if config.fired_explosive_rocket then shot_tags["explosive-rocket"] = "shot-explosive-rocket" end
if config.fired_nuke then shot_tags["atomic-bomb"] = "shot-nuke" end

if next(shot_tags) ~= nil then
	Event.add(defines.events.on_player_ammo_inventory_changed, function (e)
		local player = game.get_player(e.player_index)
		if not player or not player.character then
			return
		end
		if Roles.player_has_flag(player, "deconlog-bypass") then
			return
		end
		local ammo_inv = player.get_inventory(defines.inventory.character_ammo)
		local item = ammo_inv[player.character.selected_gun_index]
		if not item or not item.valid or not item.valid_for_read then
			return
		end
		local tag = shot_tags[item.name]
		if tag then
			add_log(get_secs() .. "," .. player.name .. "," .. tag .. "," .. pos_to_string(player.position) .. "," .. pos_to_string(player.shooting_state.position))
		end
	end)
end
