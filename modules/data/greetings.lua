--- Greets players on join
-- @data Greetings

local config = require 'config.join_messages' --- @dep config.join_messages
local Commands = require 'expcore.commands' ---@dep expcore.commands
local Mutes = require 'modules.control.mutes' --- @dep modules.control.mutes
require 'config.expcore.command_general_parse'

--- Stores the custom join message the player has set
local PlayerData = require 'expcore.player_data' --- @dep expcore.player_data
-- JoinMessage lives under PlayerData.Settings (a single string per player)
local CustomMessages = PlayerData.Settings:combine('JoinMessage')
PlayerData.keep_choice(CustomMessages)

local sanitize_chat_string = _C.sanitize_chat_string --- @dep expcore.common
local Event = require 'utils.event' --- @dep utils.event
local Global = require 'utils.global' --- @dep utils.global

--- Players greeted this session, since player data can load twice (the timed-out placeholder, then the real data):
--- 'custom' after a custom message, 'default' after the default welcome. A default welcome shown for the
--- placeholder can still be followed by the player's custom message, nothing else greets twice
local greeted = {}
Global.register(greeted, function(tbl)
    greeted = tbl
end)

Event.add(defines.events.on_player_joined_game, function(event)
    greeted[game.players[event.player_index].name] = nil
end)

--- When a player's data loads, show their join message: their custom one, falling back to a
--- per-player message from config.join_messages, then a default welcome if there is none at all.
CustomMessages:on_load(function(player_name, player_message)
    local player = game.players[player_name]
    if not player or not player.connected or greeted[player_name] == 'custom' then
        return
    end
    -- the stored message comes from the external data service: apply the /join-message rules again
    if type(player_message) == 'string' then
        player_message = _C.utf8_truncate(sanitize_chat_string(player_message), 255)
        if player_message == '' then player_message = nil end
    else
        player_message = nil
    end
    local custom_message = player_message or config[player_name]
    if custom_message then
        greeted[player_name] = 'custom'
        game.print(custom_message, {color = player.color}) -- broadcast to everyone, in the joining player's colour
    elseif not greeted[player_name] then
        greeted[player_name] = 'default'
        player.print{'join-message.greet', {'links.discord'}} -- no custom message: only they see the default welcome
    end
end)

--- Set your custom join message
-- @command join-message
-- @tparam string message The custom join message that will be used
Commands.new_command('join-message', {'expcom-join-message.description-msg'})
:add_param('message', false, 'string-max-length', 255)
:enable_auto_concat()
:register(function(player, message)
    if not player then return end
    if Mutes.is_muted(player) then return Commands.error{'expcore-commands.muted'} end
    message = sanitize_chat_string(message) -- strip chat tags so the message can't inject styled chat
    if not message:find('%S') then -- nothing left: no message
        CustomMessages:remove(player)
        return {'join-message.message-cleared'}
    end
    CustomMessages:set(player, message)
    return {'join-message.message-set'}
end)

--- Clear your custom join message (falls back to the default welcome on the next join)
Commands.new_command('join-message-clear', {'expcom-join-message.description-clr'})
:register(function(player)
    if not player then return end
    CustomMessages:remove(player)
    return {'join-message.message-cleared'}
end)
