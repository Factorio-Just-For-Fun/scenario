--[[-- Commands Module - Me
    - Adds a command that adds * around your message in the chat
    @commands Me
]]

local Commands = require 'expcore.commands' --- @dep expcore.commands
local Mutes = require 'modules.control.mutes' --- @dep modules.control.mutes
local sanitize_chat_string = _C.sanitize_chat_string --- @dep expcore.common

--- Sends an action message in the chat
-- @command me
-- @tparam string action the action that follows your name in chat
-- nb: no admin_only flag; requires the command/me role permission
Commands.new_command('me', {'expcom-me.description'})
:add_param('action', false)
:enable_auto_concat()
:register(function(player, action)
    if Mutes.is_muted(player) then return Commands.error{'expcore-commands.muted'} end
    local player_name = _C.get_actor_name(player) --- @dep expcore.common
    game.print(string.format('* %s %s *', player_name, sanitize_chat_string(action)), {color = player and player.chat_color or nil})
end)
