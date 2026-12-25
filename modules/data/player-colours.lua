--- Gives players random colours when they join, also applies preset colours to those who have them
-- @data Player-Colours

local Event = require 'utils.event' --- @dep utils.event
local Colours = require 'utils.color_presets' --- @dep utils.color_presets
local Global = require 'utils.global' --- @dep utils.global
local config = require 'config.preset_player_colours' --- @dep config.preset_player_colours

--- Stores the colour that the player wants, as {[main r,g,b], [chat r,g,b]}
local PlayerData = require 'expcore.player_data' --- @dep expcore.player_data
-- Colour lives under PlayerData.Settings; value is a pair of {r,g,b} arrays (main + lightened chat colour)
local PlayerColours = PlayerData.Settings:combine('Colour')
-- metadata.stringify: the playerdata GUI formatter, shows the main colour as "Red/Green/Blue" ints
PlayerColours:set_metadata{
    stringify = function(value)
        if not value then return 'None set' end
        local c = value[1]
        return string.format('Red: %d Green: %d Blue: %d', c[1], c[2], c[3])
    end
}

-- Convert a 0..1 colour (as player.color is read back) to a compact {r,g,b} 0..255 array for storage
local floor = math.floor
local function compact(colour)
    return {
        floor(colour.r * 255),
        floor(colour.g * 255),
        floor(colour.b * 255)
    }
end

-- Blend a colour halfway toward white (255) to get a lighter version, used as the chat colour
local function lighten(c)
    return {r = 255 - (255 - c.r) * 0.5, g = 255 - (255 - c.g) * 0.5, b = 255 - (255 - c.b) * 0.5, a = 255}
end

-- Returns a stored colour as a {r,g,b} array, or nil if it is not a colour; also reads the {r=,g=,b=} form
local function read_colour(value)
    if type(value) ~= 'table' then return end
    local rtn = {}
    for i, key in ipairs{'r', 'g', 'b'} do
        local channel = value[i] or value[key]
        if type(channel) ~= 'number' then return end
        rtn[i] = channel
    end
    return rtn
end

--- Names of players who used /color this session: that colour is newer than a stored one that loads later. The held
--- colour alone doesn't tell, it may be one that was picked when the data failed to load
local chosen = {}
Global.register(chosen, function(tbl)
    chosen = tbl
end)

Event.add(defines.events.on_player_joined_game, function(event)
    chosen[game.players[event.player_index].name] = nil
end)

--- When a player's data loads, apply their saved colour; if none is saved pick their preset
--- colour, else a random one (re-rolling until it is not in the disallow list) which is then saved.
PlayerColours:on_load(function(player_name, stored_colour, held_colour)
    if chosen[player_name] and held_colour then stored_colour = held_colour end
    -- The stored value comes from the external data service: only use it if it holds two colours, and replace it
    -- with the picked colour otherwise, or it would fail again on every load
    local main = type(stored_colour) == 'table' and read_colour(stored_colour[1])
    local chat = type(stored_colour) == 'table' and read_colour(stored_colour[2])
    local player_colour = main and chat and {main, chat} or nil
    local picked = false -- a random colour is saved, so that the player keeps it; a preset stays up to the config
    if not player_colour then
        -- a colour was already picked if this follows a failed load, don't change it again mid session
        local held_data = PlayerData.All:raw_get(player_name)
        if stored_colour == nil and held_data and held_data.valid == false then
            return held_data.Settings and held_data.Settings.Colour -- nil for a preset
        end
        local preset = config.players[player_name]
        if preset then
            player_colour = {preset, lighten(preset)} -- [main colour, lightened chat colour]
        else
            local colour_name = 'white' -- sentinel: 'white' is disallowed, so this always re-rolls at least once
            while config.disallow[colour_name] do
                colour_name = table.get_random_dictionary_entry(Colours, true)
            end
            player_colour = {Colours[colour_name], lighten(Colours[colour_name])}
            picked = true
        end
    end

    local player = game.players[player_name]
    if not player then
        return
    end
    player.color = player_colour[1]
    player.chat_color = player_colour[2]
    if picked or stored_colour ~= nil then return {read_colour(player_colour[1]), read_colour(player_colour[2])} end
end)

--- on_console_command: a player ran /color with a value, so persist their chosen
--- main + chat colours (compacted to 0..255 ints) to their data
Event.add(defines.events.on_console_command, function(event)
    if event.command ~= 'color' then return end
    if event.parameters == '' then return end
    if not event.player_index then return end
    local player = game.players[event.player_index]
    if not player or not player.valid then return end
    chosen[player.name] = true
    PlayerColours:set(player, {compact(player.color), compact(player.chat_color)})
end)