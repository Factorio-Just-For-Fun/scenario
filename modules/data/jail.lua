--- Keeps players who were jailed by staff in jail on later maps, until somebody uses /unjail; the automatic jails (report
-- jail, protection jail) end with the map. There is no time limit, the game does not know the date
-- @data Jail

local Event = require 'utils.event' --- @dep utils.event
local Global = require 'utils.global' --- @dep utils.global
local Async = require 'expcore.async' --- @dep expcore.async
local Jail = require 'modules.control.jail' --- @dep modules.control.jail
local format_chat_player_name = _C.format_chat_player_name --- @dep expcore.common
local sanitize_chat_string = _C.sanitize_chat_string --- @dep expcore.common

--- Stores who jailed the player and why, as { by = string, reason = string }
local PlayerData = require 'expcore.player_data' --- @dep expcore.player_data
-- In Required, which is saved with every data saving preference
local SavedJail = PlayerData.Required:combine('Jail')

--- The names that Jail.jail_player is given for automatic jails
local automatic = { ['<reports>'] = true, ['<protection>'] = true }

--- Changes made while the player's data was not loaded, e.g. when offline, by player name: the jail to save, or false
--- after an unjail. Used when the data loads
local pending = {}
Global.register(pending, function(tbl)
    pending = tbl
end)

--- Save a jail, or remove the saved one when it is nil; written at once, as a killed server saves nothing at the end
local function save_jail(player, jail)
    local player_data = PlayerData.All:raw_get(player.name)
    if not player_data or player_data.valid ~= true then
        pending[player.name] = jail or false
        return
    end
    if not jail and not SavedJail:get(player) then return end
    if jail then SavedJail:set(player, jail) else SavedJail:remove(player) end
    PlayerData.All:save(player)
end

Event.add(Jail.events.on_player_jailed, function(event)
    if automatic[event.by_player_name] then return end
    local player = game.get_player(event.player_index)
    if SavedJail:get(player) then return end -- raised by the jail_again below
    save_jail(player, { by = event.by_player_name, reason = event.reason })
end)

Event.add(Jail.events.on_player_unjailed, function(event)
    save_jail(game.get_player(event.player_index), nil)
end)

--- Jail a player whose data says so. Later than the load, so that all of their data is in place first
local jail_again = Async.register(function(player)
    local jail = player.valid and player.connected and SavedJail:get(player)
    if not jail then return end -- left, or unjailed in the meantime
    local player_name_color = format_chat_player_name(player)
    -- nil if they are in jail already, as when they come back to the map they were jailed on
    if Jail.jail_player(player, jail.by, 'Still jailed from an earlier map: '..jail.reason) then
        game.print{'saved-jail.jail', player_name_color, jail.by, jail.reason}
    end
end)

--- Read a stored jail; the value comes from the external data service, so anything unexpected in it is replaced
local function read_jail(jail)
    if type(jail) ~= 'table' then return end
    local function text(value, default)
        value = type(value) == 'string' and _C.utf8_truncate(sanitize_chat_string(value), 255) or ''
        return value:find('%S') and value or default
    end
    return { by = text(jail.by, '<Server>'), reason = text(jail.reason, 'No reason given') }
end

--- A handler of Required and not of SavedJail, since a handler can't return nothing to remove a value
PlayerData.Required:on_load(function(player_name, required)
    if PlayerData.is_placeholder_load() then return end
    local change = pending[player_name]
    pending[player_name] = nil
    if change ~= nil then required.Jail = change or nil end
    required.Jail = read_jail(required.Jail)
    if required.Jail then Async(jail_again, game.players[player_name]) end
end)
