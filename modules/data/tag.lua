--[[-- Commands Module - Tag
    - Adds a command that allows players to have a custom tag after their name
    @data Tag
]]

local Commands = require 'expcore.commands' --- @dep expcore.commands
local Roles = require 'expcore.roles' --- @dep expcore.roles
local Event = require 'utils.event' --- @dep utils.event
local Global = require 'utils.global' --- @dep utils.global
local Mutes = require 'modules.control.mutes' --- @dep modules.control.mutes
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
PlayerData.keep_choice(PlayerTags)
PlayerData.keep_choice(PlayerTagColors)

--- Text a tag may only have when the player has this role or a higher one: the tag is shown after the name in chat, where
-- "- Moderator" looks like a title. Found anywhere in the letters of the tag
local reserved_text = {
    admin = 'Moderator', moderator = 'Moderator', staff = 'Moderator', supporter = 'Supporter', veteran = 'Veteran',
}
--- The same, but only as a whole word
local reserved_words = { mod = 'Moderator', mods = 'Moderator' }

local function is_reserved_tag(player, tag)
    local highest = Roles.get_player_highest_role(player)
    local function outranks(role_name) return Roles.get_role_by_name(role_name).index < highest.index end
    tag = tag:lower()
    local letters = tag:gsub('[^%a]', '')
    for text, role_name in pairs(reserved_text) do
        if letters:find(text, 1, true) and outranks(role_name) then return true end
    end
    for word in tag:gmatch('%a+') do
        if reserved_words[word] and outranks(reserved_words[word]) then return true end
    end
    return false
end

--[[-- Apply a player's tag + colour to their in-game chat tag (shown after their name in chat).
@tparam LuaPlayer player the player whose tag to set
@tparam[opt] string tag the tag text; nil/'' clears the tag
@tparam[opt] string color the preset colour name; when given, the tag text is wrapped in a [color=r,g,b] tag
@usage-- set_tag(game.player, 'dev', 'red')
]]
local set_tag = function (player, tag, color)
    -- the tag may come from the external data service rather than the /tag command: apply the same rules
    -- (a string, no chat tags, at most 20 characters) before showing it to everyone
    if type(tag) ~= 'string' then tag = nil else tag = _C.utf8_truncate(sanitize_chat_string(tag), 20) end
    if type(color) ~= 'string' then color = nil end
    if tag == nil or tag == '' or is_reserved_tag(player, tag) then
        player.tag = ''
    elseif color and Colours[color] then
        -- chat [color=...] only accepts r,g,b values or 14 fixed names, most preset names
        -- (firebrick, tomato, ...) are not among them, so resolve the preset to its RGB values
        player.tag = '- '..format_chat_colour(tag, Colours[color])
    else
        player.tag = '- '..tag
    end
end

--- Names whose tag was cleared while their data was not loaded, e.g. when offline: only the external data service has
--- the stored tag then, so it is dropped when the data loads and with the next save
local cleared_tags = {}
Global.register(cleared_tags, function(tbl)
    cleared_tags = tbl
end)

local function clear_tag(player)
    PlayerTags:remove(player)
    local player_data = PlayerData.All:raw_get(player.name)
    if not player_data or player_data.valid ~= true then cleared_tags[player.name] = true end
end

--- When the settings load, drop a tag that was cleared before. Done here since a handler of Tag can't return nothing
PlayerData.Settings:on_load(function(player_name, settings)
    if not cleared_tags[player_name] or PlayerData.is_placeholder_load() then return end
    cleared_tags[player_name] = nil
    settings.Tag = nil
end)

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

--- Which tags a player may have depends on their roles, which can change after the tag was set or loaded
local function on_role_change(event)
    local player = game.get_player(event.player_index)
    set_tag(player, PlayerTags:get(player), PlayerTagColors:get(player))
end
Event.add(Roles.events.on_role_assigned, on_role_change)
Event.add(Roles.events.on_role_unassigned, on_role_change)

--- Sets your player tag.
-- @command tag
-- @tparam string tag the tag that will be after the name, max 20 chars
Commands.new_command('tag', {'expcom-tag.description'})
:set_flag('player_only') -- refused from the server console (rcon has no player)
:add_param('tag', false, 'string-max-length', 20)
:enable_auto_concat()
:register(function(player, tag)
    if Mutes.is_muted(player) then return Commands.error{'expcore-commands.muted'} end
    tag = sanitize_chat_string(tag) -- strip chat tags so the tag can't inject styled chat
    if is_reserved_tag(player, tag) then return Commands.error{'expcom-tag.reserved'} end
    if tag:find('%S') then
        cleared_tags[player.name] = nil -- the new tag replaces the stored one, there is nothing left to drop
        PlayerTags:set(player, tag)
    else -- nothing left: no tag
        clear_tag(player)
    end
end)

--- Sets your player tag colour (a preset colour name resolved by the 'color' parse).
-- @command tag-color
-- @tparam string color the preset colour name
Commands.new_command('tag-color', 'Sets your player tag color.')
:set_flag('player_only') -- refused from the server console (rcon has no player)
:add_param('color', false, 'color')
:enable_auto_concat()
:register(function(player, color)
    PlayerTagColors:set(player, color)
end)

--- Clears your own tag, or another player's tag if you hold the command/clear-tag/always permission.
-- @command tag-clear
-- @tparam[opt=self] LuaPlayer player the player to remove the tag from; defaults to the command user
Commands.new_command('tag-clear', {'expcom-tag.description-clear'})
:add_param('player', true, 'player-role')
:set_defaults{player=function(player)
    return player -- default is the user using the command
end}
:register(function(player, action_player)
    if not action_player then
        -- rcon has no player, so a target must be given
        return Commands.error{'expcore-commands.console-needs-player'}
    elseif player and action_player.index == player.index then
        -- no player given so removes your tag
        clear_tag(action_player)

    elseif Roles.player_allowed(player, 'command/clear-tag/always') then
        -- player given and the user holds command/clear-tag/always so clears that player's tag
        clear_tag(action_player)

    else
        -- user is not allowed and tried to clear another user's tag
        return Commands.error{'expcore-commands.unauthorized'}
    end
end)
