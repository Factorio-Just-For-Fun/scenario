--[[-- Commands Module - Clear Inventory
    - Adds a command that allows admins to clear people's inventorys
    @commands Clear-Inventory
]]

local Commands = require 'expcore.commands' --- @dep expcore.commands
local move_items_stack = _C.move_items_stack --- @dep expcore.common
require 'config.expcore.command_role_parse'

--- Moves a players inventory items into chests next to them, leaving anything that could not be placed
-- @command clear-inventory
-- @tparam LuaPlayer player the player to clear the inventory of
-- nb: no admin_only flag; target must be a lower role than the caller and not report-immune (player-role parse)
Commands.new_command('clear-inventory', {'expcom-clr-inv.description'}, 'Moves the players inventory items into chests next to them, then clears the inventory')
:add_param('player', false, 'player-role-nonimmune')
:add_alias('clear-inv', 'move-inventory', 'move-inv')
:register(function(_, player)
  local inv = player.get_main_inventory()
  if not inv then
    -- nil when the target has no character (ghost/spectator)
    return Commands.error('clear-inventory: could not get the players inventory')
  end
  -- moves the stacks into nearby chests; move_items_stack removes what it moved from the inventory itself
  local _, moved_all = move_items_stack(inv, player.physical_surface, player.physical_position)
  if not moved_all then
    -- items that could not be placed stay in the inventory rather than being destroyed
    return Commands.error('clear-inventory: not every item could be moved into a chest, the rest were left in the inventory')
  end
end)
