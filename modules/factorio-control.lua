--- Base Factorio free-play scenario: starting/respawn inventories, and map charting

local Event = require 'utils.event' --- @dep utils.event
local Global = require 'utils.global' --- @dep utils.global

local util = require("util") -- Factorio's util helper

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

-- on_player_created: a player is created on this map (first join)
Event.add(defines.events.on_player_created, function(event)
  local player = game.players[event.player_index]
  util.insert_safe(player, storage.created_items) -- insert the starting inventory (no error if the inventory is full)

  local r = storage.chart_distance or 200 -- reveal this radius of map around the player
  player.force.chart(player.surface, {{player.position.x - r, player.position.y - r}, {player.position.x + r, player.position.y + r}})

  if not storage.skip_intro then
    -- keys live in locale/*/freeplay.cfg; Space Age has its own intro, as in base freeplay
    local intro = script.active_mods["space-age"] and {"msg-intro-space-age"} or {"msg-intro"}
    if game.is_multiplayer() then
      player.print(intro) -- multiplayer: show the intro as a chat message
    else
      game.show_message_dialog{text = intro} -- singleplayer: show it as a dialog
    end
  end
end)

-- on_player_respawned: a player just respawned (after dying); give them the respawn inventory
Event.add(defines.events.on_player_respawned, function(event)
  local player = game.players[event.player_index]
  util.insert_safe(player, storage.respawn_items)
end)

-- on_init: initialise the freeplay config in storage (runs on every map init, not just new maps)
Event.on_init(function()
  storage.created_items = created_items()
  storage.respawn_items = respawn_items()
end)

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
