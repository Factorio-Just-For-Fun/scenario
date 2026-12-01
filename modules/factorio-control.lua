--- Base Factorio free-play scenario: starting/respawn inventories, map charting, and the rocket-silo (use_silo_script) wiring

local Event = require 'utils.event' --- @dep utils.event
local Global = require 'utils.global' --- @dep utils.global

local util = require("util") -- Factorio's util helper
local silo_script = require("silo-script") -- the vanilla freeplay rocket-silo module (provided by the base scenario, not this repo)

-- Registered in the global table but unused by this file (the freeplay state lives in storage.* below)
local global = {}
Global.register(global, function(tbl)
    global = tbl
end)

-- The starting inventory given to a player when they are first created on the map
local created_items = function()
  return
  {
    ["iron-plate"] = 8,
    ["wood"] = 1,
    ["pistol"] = 1,
    ["firearm-magazine"] = 10,
    ["burner-mining-drill"] = 1,
    ["stone-furnace"] = 1
  }
end

-- The inventory given to a player when they respawn (after dying)
local respawn_items = function()
  return
  {
    ["pistol"] = 1,
    ["firearm-magazine"] = 10
  }
end

-- use_silo_script is a global provided by the vanilla freeplay base scenario; when true the
-- rocket-silo feature is active and all of its events are registered here
if use_silo_script then
  for k, v in pairs(silo_script.get_events()) do
      Event.add(k, v)
  end
end

-- on_player_created: a player is created on this map (first join)
Event.add(defines.events.on_player_created, function(event)
  local player = game.players[event.player_index]
  util.insert_safe(player, storage.created_items) -- insert the starting inventory (no error if the inventory is full)

  local r = storage.chart_distance or 200 -- reveal this radius of map around the player
  player.force.chart(player.surface, {{player.position.x - r, player.position.y - r}, {player.position.x + r, player.position.y + r}})

  if not storage.skip_intro then
    if game.is_multiplayer() then
      player.print({"msg-intro"}) -- multiplayer: show the intro as a chat message
    else
      game.show_message_dialog{text = {"msg-intro"}} -- singleplayer: show it as a dialog
    end
  end

  if use_silo_script then
    silo_script.on_event(event)
  end
end)

-- on_player_respawned: a player just respawned (after dying); give them the respawn inventory
Event.add(defines.events.on_player_respawned, function(event)
  local player = game.players[event.player_index]
  util.insert_safe(player, storage.respawn_items)
  if use_silo_script then
    silo_script.on_event(event)
  end
end)

if use_silo_script then
  Event.on_load(function()
    silo_script.on_load()
  end)
end

-- on_init: initialise the freeplay config in storage (runs on every map init, not just new maps)
Event.on_init(function()
  storage.created_items = created_items()
  storage.respawn_items = respawn_items()
  if use_silo_script then
    silo_script.on_init()
  end
end)

-- when the silo feature is active, expose its remote interface and console commands
if use_silo_script then
  silo_script.add_remote_interface()
  silo_script.add_commands()
end

-- The "freeplay" remote interface: lets other mods (and the vanilla freeplay API) read/override
-- this scenario's settings at runtime. Methods that don't apply to this fork are stubs.
remote.add_interface("freeplay",
{
  get_created_items = function()
    return storage.created_items
  end,
  set_created_items = function(map)
    storage.created_items = map
  end,
  get_respawn_items = function()
    return storage.respawn_items
  end,
  set_respawn_items = function(map)
    storage.respawn_items = map
  end,
  set_skip_intro = function(bool)
    storage.skip_intro = bool
  end,
  set_chart_distance = function(value)
    storage.chart_distance = tonumber(value)
  end,
  set_disable_crashsite = function() -- stub: this freeplay variant has no crash-site
  end,
  get_ship_items = function() -- stub: this freeplay variant has no ship
    return {}
  end,
  set_ship_items = function() -- stub: this freeplay variant has no ship
  return
  end,
  get_debris_items = function () -- stub: this freeplay variant has no debris
    return {}
  end,
  set_debris_items = function () -- stub: this freeplay variant has no debris
    return
  end
})
