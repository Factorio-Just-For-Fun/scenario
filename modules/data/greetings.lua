--- Greets players on join
-- @data Greetings

local config = require 'config.join_messages' --- @dep config.join_messages
local Commands = require 'expcore.commands' ---@dep expcore.commands
require 'config.expcore.command_general_parse'

--- Stores the custom join message the player has set
local PlayerData = require 'expcore.player_data' --- @dep expcore.player_data
-- JoinMessage lives under PlayerData.Settings (a single string per player)
local CustomMessages = PlayerData.Settings:combine('JoinMessage')

local sanitize_chat_string = _C.sanitize_chat_string --- @dep expcore.common

--- When a player's data loads, show their join message: their custom one, falling back to a
--- per-player message from config.join_messages, then a default welcome if there is none at all.
CustomMessages:on_load(function(player_name, player_message)
    local player = game.players[player_name]
    if not player then
        return
    end
    local custom_message = player_message or config[player_name]
    if custom_message then
        game.print(custom_message, player.color) -- broadcast to everyone, in the joining player's colour
    else
        player.print{'join-message.greet', {'links.discord'}} -- no custom message: only they see the default welcome
    end
end)

--- Set your custom join message
-- @command join-message
-- @tparam string message The custom join message that will be used
Commands.new_command('join-message', {'expcom-join-message.description-msg'}, 'Sets your custom join message')
:add_param('message', false, 'string-max-length', 255)
:enable_auto_concat()
:register(function(player, message)
    if not player then return end
    CustomMessages:set(player, sanitize_chat_string(message)) -- strip chat tags so the message can't inject styled chat
    return {'join-message.message-set'}
end)

--- Clear your custom join message (falls back to the default welcome on the next join)
Commands.new_command('join-message-clear', {'expcom-join-message.description-clr'}, 'Clear your join message')
:register(function(player)
    if not player then return end
    CustomMessages:remove(player)
    return {'join-message.message-cleared'}
end)
