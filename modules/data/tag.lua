--[[-- Commands Module - Tag
    - Adds a command that allows players to have a custom tag after their name
    @data Tag
]]

local Commands = require 'expcore.commands' --- @dep expcore.commands
local Roles = require 'expcore.roles' --- @dep expcore.roles
require 'config.expcore.command_general_parse'
require 'config.expcore.command_role_parse'
require 'config.expcore.command_color_parse'

local sanitize_chat_string = _C.sanitize_chat_string --- @dep expcore.common
local format_chat_colour = _C.format_chat_colour --- @dep expcore.common
local Colours = require 'utils.color_presets' --- @dep utils.color_presets

--- Stores the tag for a player
local PlayerData = require 'expcore.player_data' --- @dep expcore.player_data
-- Both live under PlayerData.Settings: Tag holds the tag text, TagColor holds the tag's colour name
local PlayerTags = PlayerData.Settings:combine('Tag')
local PlayerTagColors = PlayerData.Settings:combine('TagColor')

--[[-- Apply a player's tag + colour to their in-game chat tag (shown after their name in chat).
@tparam LuaPlayer player the player whose tag to set
@tparam[opt] string tag the tag text; nil/'' clears the tag
@tparam[opt] string color the preset colour name; when given, the tag text is wrapped in a [color=r,g,b] tag
@usage-- set_tag(game.player, 'dev', 'red')
]]
local set_tag = function (player, tag, color)
    -- the tag may come from the external data service rather than the /tag command: apply the same rules
    -- (a string, no chat tags, at most 20 characters) before showing it to everyone
    if type(tag) ~= 'string' then tag = nil else tag = sanitize_chat_string(tag):sub(1, 20) end
    if type(color) ~= 'string' then color = nil end
    if tag == nil or tag == '' then
        player.tag = ''
    elseif color and Colours[color] then
        -- chat [color=...] only accepts r,g,b values or 14 fixed names, most preset names
        -- (firebrick, tomato, ...) are not among them, so resolve the preset to its RGB values
        player.tag = '- '..format_chat_colour(tag, Colours[color])
    else
        player.tag = '- '..tag
    end
end

--- on_update (tag changed): re-apply the combined tag + current colour
PlayerTags:on_update(function(player_name, player_tag)
    local player = game.players[player_name]
    if not player then return end -- data for a name that has never joined this map
    local player_tag_color = PlayerTagColors:get(player)

    set_tag(player, player_tag, player_tag_color)
end)

--- on_update (tag colour changed): re-apply the combined current tag + colour
PlayerTagColors:on_update(function(player_name, player_tag_color)
    local player = game.players[player_name]
    if not player then return end -- data for a name that has never joined this map
    local player_tag = PlayerTags:get(player)

    set_tag(player, player_tag, player_tag_color)
end)

--- Sets your player tag.
-- @command tag
-- @tparam string tag the tag that will be after the name, max 20 chars
Commands.new_command('tag', {'expcom-tag.description'}, 'Sets your player tag.')
:add_param('tag', false, 'string-max-length', 20)
:enable_auto_concat()
:register(function(player, tag)
    if not player then return Commands.error('This command can only be used by an in-game player') end -- rcon has no player
    PlayerTags:set(player, sanitize_chat_string(tag)) -- strip chat tags so the tag can't inject styled chat
end)

--- Sets your player tag colour (a preset colour name resolved by the 'color' parse).
-- @command tag-color
-- @tparam string color the preset colour name
Commands.new_command('tag-color', 'Sets your player tag color.')
:add_param('color', false, 'color')
:enable_auto_concat()
:register(function(player, color)
    if not player then return Commands.error('This command can only be used by an in-game player') end -- rcon has no player
    PlayerTagColors:set(player, color)
end)

--- Clears your own tag, or another player's tag if you hold the command/clear-tag/always permission.
-- @command tag-clear
-- @tparam[opt=self] LuaPlayer player the player to remove the tag from; defaults to the command user
Commands.new_command('tag-clear', {'expcom-tag.description-clear'}, 'Clears your tag. Or another player if you are admin.')
:add_param('player', true, 'player-role')
:set_defaults{player=function(player)
    return player -- default is the user using the command
end}
:register(function(player, action_player)
    if not action_player then
        -- rcon has no player, so a target must be given
        return Commands.error('A player must be given when run from the server console')
    elseif player and action_player.index == player.index then
        -- no player given so removes your tag
        PlayerTags:remove(action_player)

    elseif Roles.player_allowed(player, 'command/clear-tag/always') then
        -- player given and the user holds command/clear-tag/always so clears that player's tag
        PlayerTags:remove(action_player)

    else
        -- user is not allowed and tried to clear another user's tag
        return Commands.error{'expcore-commands.unauthorized'}
    end
end)
