--[[-- Core Module - PlayerData
- A module used to store player data in a central datastore to minimize data requests and saves.
@core PlayerData

@usage-- Adding a colour setting for players
local PlayerData = require 'expcore.player_data'
local PlayerColors = PlayerData.Settings:combine('Color')

-- Set the players color when their data is loaded
PlayerColors:on_load(function(player_name, color)
    local player = game.players[player_name]
    player.color = color
end)

-- Overwrite the saved color with the players current color
PlayerColors:on_save(function(player_name, _)
    local player = game.players[player_name]
    return player.color -- overwrite existing data with the current color
end)

@usage-- Add a playtime statistic for players
local Event = require 'utils.event'
local PlayerData = require 'expcore.player_data'
local Playtime = PlayerData.Statistics:combine('Playtime')

-- When playtime reaches an hour interval tell the player and say thanks
Playtime:on_update(function(player_name, playtime)
    if playtime % 60 == 0 then
        local hours = playtime / 60
        local player = game.players[player_name]
        player.print('Thanks for playing on our servers, you have played for '..hours..' hours!')
    end
end)

-- Update playtime for players, data is only loaded for online players so update_all can be used
Event.on_nth_tick(3600, function()
    Playtime:update_all(function(player_name, playtime)
        return playtime + 1
    end)
end)

]]

local Event = require 'utils.event' --- @dep utils.event
local Async = require 'expcore.async' --- @dep expcore.async
local Datastore = require 'expcore.datastore' --- @dep expcore.datastore
local Commands = require 'expcore.commands' --- @dep expcore.commands
require 'config.expcore.command_general_parse' --- @dep config.expcore.command_general_parse

--- Common player data that acts as the root store for player data
local PlayerData = Datastore.connect('PlayerData', true) -- saveToDisk
PlayerData:set_serializer(Datastore.name_serializer) -- use player name

--- Use an answer only while the player's data has not loaded: a second answer in the same session (a repeated
-- request, or the bot reading its file again) holds older data than what the player has collected since.
-- An answer for a player who has left is of no use either, the next join requests the data again.
-- Requests are tagged with the tick of the join, so a late answer to a request from an earlier session, which
-- is older than the save made when that session ended, is ignored too (a reply without a tag is trusted)
PlayerData:set_accept(function(player_name, _, tag)
    local player = game.players[player_name]
    if not player or not player.connected then return false end
    local join_ticks = storage.player_data_join_ticks
    if tag and join_ticks and tonumber(tag) ~= join_ticks[player.index] then return false end
    local held_data = PlayerData:raw_get(player_name)
    return not (held_data and held_data.valid == true)
end)

--- Store and enum for the data saving preference (which data groups get written to disk)
local DataSavingPreference = PlayerData:combine('DataSavingPreference')
-- Doubly mapped: index -> name and name -> index; lower index saves more (see on_save)
local PreferenceEnum = { 'All', 'Statistics', 'Settings', 'Required' }
for k,v in ipairs(PreferenceEnum) do PreferenceEnum[v] = k end
--- Returns the name of a stored preference: its name in any case, or its index; nil if it is neither
local function parse_preference(value)
    if type(value) == 'number' then return PreferenceEnum[value] end
    if type(value) ~= 'string' then return end
    for _, name in ipairs(PreferenceEnum) do
        if name:lower() == value:lower() then return name end
    end
end
DataSavingPreference:set_default('All', true) -- stored even when it is the default, so that choosing it is remembered
DataSavingPreference:set_metadata{
    name = {'expcore-data.preference'},
    tooltip = {'expcore-data.preference-tooltip'},
    value_tooltip ={'expcore-data.preference-value-tooltip'}
}

--- Sets your data saving preference; saved at once, so that it does not depend on how the session ends.
-- Saving replaces the stored data, so this also removes what the preference does not cover. The local copy stays
-- complete until the player leaves, so going back to a higher preference before then restores it
-- @command set-preference
Commands.new_command('set-preference', 'Allows you to set your data saving preference')
:set_flag('player_only') -- refused from the server console (rcon has no player)
:add_param('option', false, 'string-options', PreferenceEnum)
:register(function(player, option)
    DataSavingPreference:set(player, option)
    local player_data = PlayerData:raw_get(player.name)
    -- not loaded yet: DataSavingPreference:on_load keeps the choice when the data arrives
    if not player_data or player_data.valid ~= true then return {'expcore-data.set-preference-pending', option} end
    PlayerData:save(player)
    if option == 'All' then return {'expcore-data.set-preference', option} end
    return {'expcore-data.set-preference-lower', option}
end)

--- Gets your data saving preference
-- @command preference
Commands.new_command('preference', 'Shows you what your current data saving preference is')
:set_flag('player_only') -- refused from the server console (rcon has no player)
:register(function(player)
    return {'expcore-data.get-preference', DataSavingPreference:get(player)}
end)

--- Gets your data and writes it to a file
-- @command save-data
Commands.new_command('save-data', 'Writes all your player data to a file on your computer')
:set_flag('player_only') -- refused from the server console (rcon has no player)
:register(function(player)
    player.print{'expcore-data.get-data'}
    -- false = overwrite; player.index routes the file to that player's local directory
    helpers.write_file('expgaming_player_data.json', helpers.table_to_json(PlayerData:get(player, {})), false, player.index)
end)

--- True only while check_data_loaded ingests its placeholder, so that an on_load handler can tell it from
-- the player's real data. Set and cleared within one call, so it never needs to be saved
local loading_placeholder = false
local function is_placeholder_load()
    return loading_placeholder
end

--- Make a setting keep what the player chose before their data loaded, which is newer than the stored value; call it
-- before adding other on_load handlers, so that they are given the kept value. Only for a datastore that holds
-- nothing before the load but what was chosen
local function keep_choice(datastore)
    datastore:on_load(function(_, _, chosen_value)
        return chosen_value
    end)
end

--- How often the data is requested again while it has not loaded, in seconds: the first retries are close
-- together to get over a short fault, then once a minute for as long as the player stays
local retry_delay, retry_delay_long, short_retries = 10, 60, 6

--- Convert real seconds to ticks at the current game speed: the external service answers in real time, so a
-- fixed number of ticks would be too short to wait when the game runs fast (see /game-speed)
local function seconds_to_ticks(seconds)
    return math.max(1, math.ceil(seconds * 60 * game.speed))
end

--- True while player is still in the session that started on join_tick and their data has not loaded.
-- Timeouts are never cancelled, so each checks this: the player may have left, or left and rejoined since
-- (a newer join recorded a different tick)
local function is_waiting_for_data(player, join_tick)
    if not player.valid or not player.connected then return false end
    local join_ticks = storage.player_data_join_ticks
    if not join_ticks or join_ticks[player.index] ~= join_tick then return false end
    local player_data = PlayerData:raw_get(player.name)
    return not (player_data and player_data.valid)
end

--- Async function that requests a player's data again, and queues itself until it has loaded; without this a
-- single fault in the external service would lose the whole session
local retry_request
retry_request = Async.register(function(player, join_tick, attempt)
    if not is_waiting_for_data(player, join_tick) then return end
    PlayerData:request(player, join_tick)
    local delay = attempt < short_retries and retry_delay or retry_delay_long
    Async.wait(seconds_to_ticks(delay), retry_request, player, join_tick, attempt + 1)
end)

--- Async function called 5 seconds after a join with no player data loaded;
-- tells the player the load failed, ingests a {"valid":false} placeholder as if it were the external data, so a
-- later successful load can detect it and announce the restore, and starts requesting the data again
-- join_tick is the tick of the join that queued this check
local check_data_loaded = Async.register(function(player, join_tick)
    if not is_waiting_for_data(player, join_tick) then return end
    player.print{'expcore-data.data-failed'}
    Async.wait(seconds_to_ticks(retry_delay), retry_request, player, join_tick, 1)
    loading_placeholder = true
    local success, err = pcall(Datastore.ingest, 'request', 'PlayerData', player.name, '{"valid":false}')
    loading_placeholder = false
    if not success then error(err, 0) end
end)

--- When player data loads (via Datastore.ingest) mark it valid and tell the player if
-- the previous attempt had timed out; existing_data is the locally stored old value
PlayerData:on_load(function(player_name, player_data, existing_data)
    if not player_data then return end
    -- Keep the timed-out placeholder as-is (do not mark it valid) so the failure state stays detectable. A stored
    -- document that says valid = false is still an answer: treating it as a failure would request it for ever
    if is_placeholder_load() then
        return player_data
    end
    if existing_data and existing_data.valid == false then
        local player = game.players[player_name]
        if player then
            player.print{'expcore-data.data-restore'}
        end
    end
    player_data.valid = true
    return player_data
end)

--- Remove data that the player doesnt want to have stored, based on the saving preference:
-- All saves everything, Statistics saves statistics + settings + required, Settings saves
-- settings + required, Required saves only the required group; the valid flag is never saved
PlayerData:on_save(function(player_name, player_data)
    local dataPreference = DataSavingPreference:get(player_name)
    dataPreference = PreferenceEnum[dataPreference]
    -- on_load only lets valid names through; raising here means nothing is saved, rather than everything
    if type(dataPreference) ~= 'number' then error('Unknown data saving preference for '..player_name) end
    if dataPreference == PreferenceEnum.All then
        player_data.valid = nil
        return player_data
    end

    -- keys match the child datastores combined below (Required, Settings, Statistics)
    local saved_player_data = { Required = player_data.Required, DataSavingPreference = PreferenceEnum[dataPreference] }
    if dataPreference <= PreferenceEnum.Settings then saved_player_data.Settings = player_data.Settings end
    if dataPreference <= PreferenceEnum.Statistics then saved_player_data.Statistics = player_data.Statistics end

    return saved_player_data
end)

--- Check your data preference when your data loads, and display it.
-- An unknown value becomes the default: a lower one would remove saved data that can't be brought back.
-- A preference chosen before the data loaded is newer than the stored one and is kept
DataSavingPreference:on_load(function(player_name, dataPreference, chosen_preference)
    if is_placeholder_load() then return chosen_preference end -- the stored preference is not known yet
    if chosen_preference ~= nil then dataPreference = chosen_preference end
    local preference = parse_preference(dataPreference) or DataSavingPreference.default
    if dataPreference ~= nil and preference ~= dataPreference then
        log('Player data: read the saving preference "'..tostring(dataPreference)..'" of '..player_name..' as '..preference)
    end
    local player = game.players[player_name]
    if player then player.print{'expcore-data.get-preference', preference} end
    return dataPreference ~= nil and preference or nil
end)

--- Clear the local data of a player, but keep the statistics and the chosen saving preference of a session whose
-- data never loaded: nothing of it was saved, and the next load adds the statistics to the real ones (see
-- Statistics:on_load) and keeps the preference. Settings are dropped, the player was told they would not be saved
local function clear_player_data(player_name)
    local held_data = PlayerData:raw_get(player_name)
    if held_data and held_data.valid ~= true then
        PlayerData:raw_set(player_name, {
            Statistics = held_data.Statistics,
            DataSavingPreference = held_data.DataSavingPreference
        })
    else
        PlayerData:raw_set(player_name)
    end
end

--- Load player data when they join
Event.add(defines.events.on_player_joined_game, function(event)
    local player = game.players[event.player_index]
    -- Record this session's join tick (created lazily: this handler runs on every peer, so the write is deterministic)
    local join_ticks = storage.player_data_join_ticks or {}
    storage.player_data_join_ticks = join_ticks
    join_ticks[player.index] = game.tick
    -- If the data has not loaded within 5 seconds, check_data_loaded reports the failure
    Async.wait(seconds_to_ticks(5), check_data_loaded, player, game.tick)
    -- Drop any locally stored data from a previous session so it is not mistaken for loaded data
    clear_player_data(player.name)
    -- Write a 'request' line to ext/datastore.out; the external datastore pipe answers it
    -- by calling Datastore.ingest('request', 'PlayerData', name, json, tag), which triggers on_load
    PlayerData:request(player, game.tick)
end)

--- Unload player data when they leave; this is the last save of the session, see the saves during it below
Event.add(defines.events.on_player_left_game, function(event)
    local player = game.players[event.player_index]
    local player_data = PlayerData:get(player)
    -- Only persist to the external source if the data actually loaded (valid == true);
    -- otherwise clear the local copy (e.g. the timed-out placeholder) without saving
    if player_data and player_data.valid == true then
        PlayerData:unload(player)
    else clear_player_data(player.name) end
end)

--- Save a player whose data has loaded, without unloading it; returns if it was saved
local function save_player_data(player)
    local player_data = PlayerData:raw_get(player.name)
    if not player_data or player_data.valid ~= true then return false end
    PlayerData:save(player)
    return true
end

--- Save every connected player about every 5 minutes, since a server that crashes or is killed raises no leave
-- event and would lose their whole session. The players are spread over 30 slots of 10 seconds by their index,
-- so that they are not all saved in one tick
local save_slots, save_slot_ticks = 30, 600
Event.on_nth_tick(save_slot_ticks, function(event)
    local slot = event.tick / save_slot_ticks % save_slots
    for _, player in pairs(game.connected_players) do
        if player.index % save_slots == slot then save_player_data(player) end
    end
end)

--- Saves the data of every connected player now; run it before the server is stopped or the map is changed
-- @command save-players
Commands.new_command('save-players', 'Saves the data of all online players, use before stopping the server')
:set_flag('admin_only')
:register(function()
    local saved, total = 0, 0
    for _, player in pairs(game.connected_players) do
        total = total + 1
        if save_player_data(player) then saved = saved + 1 end
    end
    return {'expcore-data.save-players', saved, total}
end)

----- Module Return -----
return {
    All = PlayerData, -- Root for all of a players data
    Statistics = PlayerData:combine('Statistics'), -- Common place for stats
    Settings = PlayerData:combine('Settings'), -- Common place for settings
    Required = PlayerData:combine('Required'), -- Common place for required data
    DataSavingPreference = DataSavingPreference, -- Stores what data groups will be saved
    keep_choice = keep_choice, -- Makes a setting keep what was chosen before the data loaded
    is_placeholder_load = is_placeholder_load, -- True when on_load is raised because the data failed to load
    PreferenceEnum = PreferenceEnum -- Enum for the allowed options for data saving preference
}