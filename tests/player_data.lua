--- Tests for the player data path: join, load, play, save, leave.
-- Run from the repository root: lua tests/player_data.lua

package.path = './?.lua;'..package.path
local Harness = require 'tests.harness'
local test, equal = Harness.test, Harness.equal

local Datastore = require 'expcore.datastore'
local PlayerData = require 'expcore.player_data'
require 'modules.data.statistics'
require 'modules.data.greetings'
require 'modules.data.player-colours'
require 'modules.data.alt-view'
require 'modules.data.language'
require 'modules.commands.interface'
local Playtime = PlayerData.Statistics.Playtime

--- What the bot does with a request: answer with the player's document
local function answer(player, document)
    return Datastore.ingest('request', 'PlayerData', player.name, Harness.encode(document))
end

--- The documents saved for a player since the last reset
local function saves(player)
    local rtn = {}
    local prefix = 'save PlayerData '..player.name
    for _, line in ipairs(Harness.lines('ext/datastore.out', prefix)) do
        rtn[#rtn+1] = Harness.decode(line:sub(#prefix + 2))
    end
    return rtn
end

local function requests(player)
    return #Harness.lines('ext/datastore.out', 'request PlayerData '..player.name)
end

local next_id = 0
local function joined_player()
    next_id = next_id + 1
    local player = Harness.new_player('Player'..next_id)
    Harness.join(player)
    return player
end

test('a session is loaded, counted and saved at leave', function()
    local player = joined_player()
    equal(requests(player), 1, 'requests')
    answer(player, { Statistics = { Playtime = 100, MapsPlayed = 3 }, Settings = { JoinMessage = 'Hello' } })
    Playtime:increment(player)
    Harness.leave(player)
    local saved = saves(player)
    equal(#saved, 1, 'saves')
    equal(saved[1].Statistics.Playtime, 101, 'Playtime')
    equal(saved[1].Statistics.MapsPlayed, 4, 'MapsPlayed')
    equal(saved[1].Settings.JoinMessage, 'Hello', 'JoinMessage')
    equal(saved[1].valid, nil, 'valid flag')
end)

test('a lower preference saves only what it covers', function()
    local player = joined_player()
    answer(player, { DataSavingPreference = 'Settings', Statistics = { Playtime = 1 }, Settings = { JoinMessage = 'Hello' } })
    Harness.leave(player)
    local saved = saves(player)[1]
    equal(saved.Statistics, nil, 'Statistics')
    equal(saved.Settings.JoinMessage, 'Hello', 'JoinMessage')
    equal(saved.DataSavingPreference, 'Settings', 'preference')
end)

test('PD-011: an answer that is not a json object is refused and never saved', function()
    for _, json in ipairs{'{"Statistics":{"Playtime":6000}', '"text"', '12', 'null'} do
        Harness.reset()
        local player = joined_player()
        equal(pcall(Datastore.ingest, 'request', 'PlayerData', player.name, json), false, 'accepted '..json)
        equal(PlayerData.All:get(player.name, {}).valid, nil, 'valid')
        Harness.leave(player)
        equal(#saves(player), 0, 'saves')
    end
end)

test('PD-004: a second answer in one session is ignored', function()
    local player = joined_player()
    equal(answer(player, { Statistics = { Playtime = 100 } }), 'loaded', 'first answer')
    Playtime:increment(player)
    equal(answer(player, { Statistics = { Playtime = 100 } }), 'ignored', 'second answer')
    Harness.leave(player)
    equal(saves(player)[1].Statistics.Playtime, 101, 'Playtime')
end)

test('PD-005: an answer for a player who has left does not use up their new map', function()
    local player = joined_player()
    Harness.leave(player)
    equal(answer(player, { Statistics = { MapsPlayed = 3 } }), 'ignored', 'answer while offline')
    Harness.join(player)
    Harness.advance(400) -- the failed load must keep the flag as well
    answer(player, { Statistics = { MapsPlayed = 3 } })
    equal(PlayerData.Statistics.MapsPlayed:get(player), 4, 'MapsPlayed')
end)

test('PD-003: data that did not load is requested again until it does', function()
    local player = joined_player()
    Harness.advance(300)
    equal(requests(player), 1, 'requests before the failure')
    Harness.advance(660)
    equal(requests(player), 2, 'requests after 10 more seconds')
    Harness.advance(10 * 3600)
    local count = requests(player)
    equal(count > 10 and count < 20, true, 'requests stay few')
    Playtime:increment(player)
    equal(answer(player, { Statistics = { Playtime = 100 } }), 'loaded', 'late answer')
    Harness.advance(2 * 3600)
    equal(requests(player), count, 'requests after the load')
    Harness.leave(player)
    equal(saves(player)[1].Statistics.Playtime >= 101, true, 'Playtime')
end)

test('PD-003: an answer to a request from an earlier session is ignored', function()
    local player = joined_player()
    local old_tag = Harness.lines('ext/datastore.out', 'request PlayerData '..player.name)[1]:match('%d+$')
    Harness.leave(player)
    Harness.advance(10)
    Harness.join(player)
    equal(Datastore.ingest('request', 'PlayerData', player.name, '{}', old_tag), 'ignored', 'old answer')
    equal(Datastore.ingest('request', 'PlayerData', player.name, '{}', tostring(game.tick)), 'loaded', 'new answer')
end)

test('PD-002: statistics of a session that never loaded are added to the next one', function()
    local player = joined_player()
    Harness.advance(3600 * 5) -- five minutes, Playtime counts one per minute
    PlayerData.Settings.JoinMessage:set(player, 'Lost')
    Harness.leave(player)
    equal(#saves(player), 0, 'saves without loaded data')
    Harness.join(player)
    answer(player, { Statistics = { Playtime = 100, JoinCount = 1 } })
    Harness.leave(player)
    local saved = saves(player)[1]
    equal(saved.Statistics.Playtime, 105, 'Playtime')
    equal(saved.Statistics.JoinCount, 3, 'JoinCount')
    equal((saved.Settings or {}).JoinMessage, nil, 'JoinMessage')
    Harness.join(player)
    answer(player, saved)
    equal(Playtime:get(player), 105, 'Playtime is added only once')
end)

test('PD-007: the load timeout is 5 real seconds at any game speed', function()
    for _, speed in ipairs{0.2, 1, 8} do
        game.speed = speed
        local player = joined_player()
        Harness.advance(300 * speed - 1)
        equal(#player.printed, 0, 'messages before the timeout at speed '..speed)
        Harness.advance(1)
        equal(player.printed[1], 'expcore-data.data-failed', 'message at the timeout at speed '..speed)
        Harness.leave(player)
    end
    game.speed = 1
end)

test('PD-007: a late load shows the custom join message and greets only once', function()
    local player = joined_player()
    Harness.advance(300)
    equal(player.printed, { 'expcore-data.data-failed', 'join-message.greet' }, 'messages at the timeout')
    local color = player.color
    answer(player, { Settings = { JoinMessage = 'Hello' } })
    equal(Harness.printed, { 'Hello' }, 'broadcast')
    equal(player.color == color, true, 'colour kept')
    local plain = joined_player()
    Harness.advance(300)
    answer(plain, {})
    equal(plain.printed, { 'expcore-data.data-failed', 'join-message.greet', 'expcore-data.get-preference', 'expcore-data.data-restore' }, 'messages')
end)

test('PD-008: a stored preference is read by name or index, anything else is the default', function()
    for stored, expected in pairs{ settings = 'Settings', Required = 'Required', [2] = 'Statistics', Bogus = 'All', [9] = 'All' } do
        local player = joined_player()
        answer(player, { DataSavingPreference = stored, Statistics = { Playtime = 1 } })
        equal(PlayerData.DataSavingPreference:get(player), expected, 'preference for '..stored)
        Harness.leave(player)
        local saved = saves(player)[1]
        equal(saved.DataSavingPreference, expected, 'saved preference')
        equal(saved.Statistics ~= nil, expected == 'All' or expected == 'Statistics', 'Statistics saved for '..stored)
        equal(saved.valid, nil, 'valid flag')
    end
end)

test('PD-008: nothing is saved when the preference filter fails', function()
    local player = joined_player()
    answer(player, { Statistics = { Playtime = 1 } })
    PlayerData.DataSavingPreference:set(player, 'Bogus') -- only possible from the Lua console
    Harness.leave(player)
    equal(#saves(player), 0, 'saves')
end)

test('PD-017: a save with no data is not written', function()
    local store = Datastore.connect('SaveTest', true)
    store:combine('Child')
    store:set('key', {})
    store:save('key')
    equal(#Harness.lines('ext/datastore.out', 'save SaveTest'), 0, 'saves')
end)

test('PD-009: a preference chosen before the data loads is kept', function()
    for _, choice in ipairs{ 'Required', 'All' } do
        local stored = choice == 'All' and 'Required' or 'All'
        for _, rejoin in ipairs{ false, true } do
            local player = joined_player()
            Harness.command(player, 'set-preference', choice)
            equal(player.printed[1], 'expcore-data.set-preference-pending', 'reply')
            Harness.advance(300)
            if rejoin then
                Harness.leave(player)
                Harness.join(player)
            end
            answer(player, { DataSavingPreference = stored, Statistics = { Playtime = 1 } })
            Harness.leave(player)
            equal(#saves(player), 1, 'saves')
            equal(saves(player)[1].DataSavingPreference, choice, 'saved preference')
            equal(saves(player)[1].Statistics ~= nil, choice == 'All', 'Statistics saved')
        end
    end
end)

test('PD-009, PD-010: a chosen preference is saved at once and can be undone before leaving', function()
    local player = joined_player()
    answer(player, { Statistics = { Playtime = 7 } })
    Harness.command(player, 'set-preference', 'Required')
    equal(saves(player)[1].DataSavingPreference, 'Required', 'saved preference')
    equal(saves(player)[1].Statistics, nil, 'Statistics')
    Harness.command(player, 'set-preference', 'All')
    equal(saves(player)[2].DataSavingPreference, 'All', 'saved preference after undoing')
    equal(saves(player)[2].Statistics.Playtime, 7, 'Statistics after undoing')
end)

test('PD-012: malformed colour and alt mode values are replaced', function()
    for _, colour in ipairs{ 'red', 5, { 1, 2 }, { { 1, 2 }, { 1, 2, 3 } }, { {}, {} } } do
        local player = joined_player()
        answer(player, { Settings = { Colour = colour, UsesAlt = 'yes' } })
        equal(#Harness.logged, 0, 'handler errors')
        equal(player.game_view_settings.show_entity_info, false, 'alt mode')
        Harness.leave(player)
        local saved = saves(player)[1].Settings
        equal(type(saved.Colour[1][3]), 'number', 'saved colour')
        equal(saved.UsesAlt, false, 'saved alt mode')
    end
end)

test('PD-012: valid colour and alt mode values are applied and kept', function()
    local player = joined_player()
    answer(player, { Settings = { Colour = { { 1, 2, 3 }, { 4, 5, 6 } }, UsesAlt = true } })
    equal(player.color, { 1, 2, 3 }, 'colour')
    equal(player.chat_color, { 4, 5, 6 }, 'chat colour')
    equal(player.game_view_settings.show_entity_info, true, 'alt mode')
    Harness.leave(player)
    equal(saves(player)[1].Settings, { Colour = { { 1, 2, 3 }, { 4, 5, 6 } }, UsesAlt = true }, 'saved settings')
end)

test('BUG-017: alt mode is only set when there is a saved setting', function()
    local player = joined_player()
    player.game_view_settings.show_entity_info = true
    answer(player, {})
    equal(player.game_view_settings.show_entity_info, true, 'nothing saved')
    player.game_view_settings.show_entity_info = false
    Harness.raise('on_player_toggled_alt_mode', { player_index = player.index })
    Harness.leave(player)
    local saved = saves(player)[1]
    equal(saved.Settings.UsesAlt, false, 'saved setting')
    Harness.join(player)
    player.game_view_settings.show_entity_info = true
    answer(player, saved)
    equal(player.game_view_settings.show_entity_info, false, 'saved as off')
end)

test('BUG-016: a player without a saved colour keeps the first random one', function()
    for _, wait in ipairs{ 0, 300 } do -- 300: the data arrives after the load was given up
        local player = joined_player()
        Harness.advance(wait)
        local early = wait > 0 and player.color
        answer(player, {})
        if early then equal(player.color == early, true, 'colour kept by a late load') end
        local color, chat_color = player.color, player.chat_color
        Harness.leave(player)
        local saved = saves(player)[1]
        equal(saved.Settings.Colour[1], { color.r, color.g, color.b }, 'saved colour')
        Harness.join(player)
        answer(player, saved)
        equal(player.color, { color.r, color.g, color.b }, 'colour at the next join')
        equal(player.chat_color, { chat_color.r, chat_color.g, chat_color.b }, 'chat colour at the next join')
    end
end)

test('BUG-016: a preset colour is not saved, so the config can still change it', function()
    local player = joined_player()
    require('config.preset_player_colours').players[player.name] = { r = 1, g = 2, b = 3 }
    answer(player, {})
    equal(player.color.b, 3, 'colour')
    Harness.leave(player)
    equal((saves(player)[1].Settings or {}).Colour, nil, 'saved colour')
end)

test('PD-001: loaded data is saved every 5 minutes and survives a crash', function()
    local player, waiting = joined_player(), joined_player()
    answer(player, { Statistics = { Playtime = 100 } })
    Harness.advance(3600 * 10)
    equal(#saves(player), 2, 'saves in 10 minutes')
    equal(#saves(waiting), 0, 'saves of data that has not loaded')
    local saved = saves(player)[2]
    equal(saved.Statistics.Playtime >= 105, true, 'saved Playtime')
    equal(Playtime:get(player), 110, 'local Playtime')
    Harness.crash()
    Harness.join(player)
    answer(player, saved)
    equal(Playtime:get(player), saved.Statistics.Playtime, 'Playtime after the crash')
    Harness.crash()
end)

test('PD-001: /save-players saves every online player with loaded data', function()
    local first, second, waiting = joined_player(), joined_player(), joined_player()
    answer(first, {})
    answer(second, {})
    equal(Harness.command(nil, 'save-players'), 'expcore-commands.command-ran', 'reply')
    equal(Harness.replies[1], 'expcore-data.save-players', 'result')
    equal(#saves(first) + #saves(second), 2, 'saves')
    equal(#saves(waiting), 0, 'saves of data that has not loaded')
end)

test('PD-003: a stored valid flag does not make an answer a failed load', function()
    local player = joined_player()
    Harness.advance(300)
    answer(player, { valid = false, Statistics = { Playtime = 100 } })
    local count = requests(player)
    Harness.advance(7200)
    equal(requests(player), count, 'requests after the load')
    equal(Playtime:get(player), 102, 'Playtime')
end)

test('settings chosen before the data loads are kept', function()
    local Settings = PlayerData.Settings
    local stored = { Settings = { JoinMessage = 'old', UsesAlt = true, Colour = {{1, 1, 1}, {2, 2, 2}} } }
    for _, fails_first in ipairs{ false, true } do
        local player = joined_player()
        Settings.JoinMessage:set(player, 'new')
        Settings.UsesAlt:set(player, false)
        player.color, player.chat_color = { r = 1, g = 0, b = 0 }, { r = 0, g = 1, b = 0 }
        Harness.raise(defines.events.on_console_command, { command = 'color', parameters = 'red', player_index = player.index })
        if fails_first then Harness.advance(400) end
        answer(player, stored)
        Harness.leave(player)
        local saved = saves(player)[1].Settings
        equal(saved.JoinMessage, 'new', 'JoinMessage')
        equal(saved.UsesAlt, false, 'UsesAlt')
        equal(saved.Colour, {{255, 0, 0}, {0, 255, 0}}, 'Colour')
        Harness.reset()
    end
end)

test('a colour picked when the data failed to load does not replace the stored one', function()
    local player = joined_player()
    Harness.advance(400)
    answer(player, { Settings = { Colour = {{1, 1, 1}, {2, 2, 2}} } })
    Harness.leave(player)
    equal(saves(player)[1].Settings.Colour, {{1, 1, 1}, {2, 2, 2}}, 'Colour')
end)

Harness.finish()
