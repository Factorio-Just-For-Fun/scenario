--[[-- Commands Module - Debug
    - Adds a command that opens the debug frame
    @commands Debug
]]

local DebugView = require 'modules.gui.debug.main_view' --- @dep modules.gui.debug.main_view
local Commands = require 'expcore.commands' --- @dep expcore.commands

--- Opens the debug panel (GUI) for viewing tables
-- @command debug
-- nb: no admin_only flag; gated only by the command/debug role permission
Commands.new_command('debug', {'expcom-debug.description'}, 'Opens the debug pannel for viewing tables.')
:register(function(player)
    if not player then return Commands.error('This command can only be used by an in-game player') end -- rcon has no player
    -- opens the debug view GUI for this player
    DebugView.open_debug(player)
end)
