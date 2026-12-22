--- Tests for the command framework, the commands and the moderation features, with the real roles and their config.
-- Run from the repository root: lua tests/commands.lua

package.path = './?.lua;'..package.path
local Harness = require 'tests.harness'
local test, equal = Harness.test, Harness.equal

-- the harness leaves these out, here the real ones are needed
package.preload['expcore.roles'] = nil
package.preload['expcore.permission_groups'] = nil
local next_action = 0
defines.input_action = setmetatable({}, { __index = function(actions, name)
    if name == 'removed_action' then return end
    next_action = next_action + 1
    actions[name] = next_action
    return next_action
end })
local group = { add_player = function() end, set_allows_action = function() end }
game.permissions = { get_group = function() return group end }

local Datastore = require 'expcore.datastore'
local Commands = require 'expcore.commands'
local Groups = require 'expcore.permission_groups'
require 'config.expcore.permission_groups'
require 'config.expcore.roles'
local Roles = require 'expcore.roles'
local PlayerData = require 'expcore.player_data'
require 'modules.data.tag'
require 'modules.data.greetings'
require 'modules.commands.roles'
require 'modules.commands.jail'
require 'modules.commands.home'
require 'modules.commands.teleport'
require 'modules.commands.rainbow'
require 'modules.addons.moderation-feed'
local Jail = require 'modules.control.jail'
require 'modules.addons.protection-jail'
require 'modules.addons.deconlog'

local function role_names(player)
    local names = {}
    for index, role in ipairs(Roles.get_player_roles(player)) do names[index] = role.name end
    table.sort(names)
    return names
end

--- Run a command that takes these parameters and return what its callback got
local function parse(auto_concat, parameters, text)
    local got
    local command = Commands.new_command('parse-'..#Harness.logged..tostring({}), '')
    for _, name in ipairs(parameters) do command:add_param(name, true, function(input) return input end) end
    if auto_concat then command:enable_auto_concat() end
    command:register(function(_, ...) got = { ... } end)
    Harness.command(nil, command.name, text)
    if got then got[#parameters + 1] = nil end -- the raw text
    return got
end

local next_id = 0
local function player_with(...)
    next_id = next_id + 1
    local player = Harness.new_player('Player'..next_id)
    Harness.join(player)
    Roles.assign_player(player, {...}, nil, nil, true)
    Harness.reset()
    player.printed = {}
    return player
end

test('BUG-001: names that a Factorio update took away are skipped', function()
    Groups.new_group('Test'):disallow{ 'removed_action', 'rotate_entity' }
    equal(#Harness.logged, 1, 'warnings')
    local added = {}
    local add_command = commands.add_command
    commands.add_command = function(name) added[#added+1] = name end
    commands.game_commands.builtin = 'now part of the game'
    Commands.new_command('builtin', ''):add_alias('still-free'):register(function() end)
    commands.add_command = add_command
    equal(added, { 'still-free' }, 'added commands')
    equal(#Harness.logged, 2, 'warnings')
end)

test('roles in the tests work', function()
    equal(Roles.get_player_highest_role(player_with('Moderator')).name, 'Moderator', 'highest role')
end)

test('BUG-002: an empty pair of quotes does not shift the ones after it', function()
    equal(parse(false, { 'a', 'b', 'c' }, '"" "x y" z'), { '', 'x y', 'z' }, 'parameters')
end)

test('BUG-002: a tag or join message with nothing left in it is removed', function()
    local player = player_with('Regular')
    for _, text in ipairs{ '""', '[b]' } do
        Harness.command(player, 'tag', 'mine')
        equal(PlayerData.Settings.Tag:get(player), 'mine', 'tag')
        Harness.command(player, 'tag', text)
        equal(PlayerData.Settings.Tag:get(player), nil, 'tag after '..text)
        Harness.command(player, 'join-message', 'hello')
        Harness.command(player, 'join-message', text)
        equal(PlayerData.Settings.JoinMessage:get(player), nil, 'message after '..text)
    end
end)

test('BUG-003: a short role name is only accepted when it is clear', function()
    local function role(input)
        local rejected
        local result = Commands.parse('role', input, nil, function(message) rejected = message[1]..' '..tostring(message[3]) end)
        return result and result.name or rejected
    end
    equal(role('a'), 'Administrator', 'a')
    equal(role('jail'), 'Jail', 'jail')
    equal(role('mod'), 'Moderator', 'mod')
    equal(role('reg'), 'Regular', 'reg')
    equal(role('dmin'), 'Administrator', 'dmin')
    equal(role('s'), 'expcore-commands.reject-ambiguous System, Supporter', 's')
    equal(role('i'), 'expcore-commands.reject-ambiguous Administrator, Jail', 'i')
    equal(role('nothing'), 'expcore-roles.reject-role nil', 'nothing')
end)

test('BUG-004: free text arrives as it was typed', function()
    equal(parse(true, { 'text' }, ' "hello world"  yes '), { '"hello world"  yes' }, 'quotes and spaces')
    equal(parse(true, { 'text' }, '"hello  world"'), { 'hello  world' }, 'one quoted phrase')
    equal(parse(true, { 'text' }, '"a" and "b"'), { '"a" and "b"' }, 'two quoted phrases')
    equal(parse(true, { 'name', 'text' }, 'Bob  "a" b'), { 'Bob', '"a" b' }, 'after another parameter')
    equal(parse(true, { 'name', 'text' }, 'Bob'), { 'Bob' }, 'left out')
end)

test('BUG-004: other parameters are split as before', function()
    equal(parse(false, { 'a', 'b', 'c' }, 'x"y z"w'), { 'x', 'y z', 'w' }, 'a phrase inside a word')
    equal(parse(false, { 'a', 'b' }, 'it"s fine'), { 'it"s', 'fine' }, 'a single quote mark')
    equal(parse(false, { 'a' }, 'one two'), nil, 'too many')
    equal(parse(false, { 'a' }, nil), {}, 'none')
end)

test('BUG-005: the role commands refuse Jail', function()
    local player = player_with('Regular')
    for _, command in ipairs{ 'assign-role', 'unassign-role' } do
        Harness.command(nil, command, player.name..' Jail')
        equal(Harness.replies[#Harness.replies], 'expcore-commands.command-fail', command)
    end
    equal(role_names(player), { 'Guest', 'Regular' }, 'roles')
    Harness.command(nil, 'assign-role', player.name..' vet')
    equal(role_names(player), { 'Guest', 'Regular', 'Veteran' }, 'roles after a normal role')
end)

test('BUG-005: unjail works after Jail was assigned a second time', function()
    local player = player_with('Regular')
    Jail.jail_player(player, 'Someone')
    equal(role_names(player), { 'Guest', 'Jail' }, 'roles in jail')
    Roles.assign_player(player, { 'Jail', 'Veteran' }, 'Someone')
    Jail.unjail_player(player, 'Someone')
    equal(role_names(player), { 'Guest', 'Regular', 'Veteran' }, 'roles after')
end)

test('BUG-006: /unjail takes a reason', function()
    for text, reason in pairs{ [''] = false, [' sorry, wrong person'] = 'sorry, wrong person' } do
        local player = player_with('Regular')
        Harness.command(nil, 'jail', player.name..' test')
        Harness.reset()
        Harness.command(nil, 'unjail', player.name..text)
        equal(role_names(player), { 'Guest', 'Regular' }, 'roles')
        equal(Harness.decode(Harness.lines('ext/moderation.out', '')[1]).reason or false, reason, 'reason in the feed')
    end
end)

test('BUG-008: only protected entities that were really removed count', function()
    local owner, player = player_with('Regular'), player_with()
    local event = { player_index = player.index, entity = {
        to_be_deconstructed = function() return false end,
        name = 'boiler', type = 'boiler', last_user = owner, surface = { name = 'nauvis' }, position = { x = 0, y = 0 }
    } }
    for _ = 1, 50 do Harness.raise(defines.events.on_pre_player_mined_item, event) end
    equal(role_names(player), { 'Guest' }, 'roles after 50 attempts')
    for _ = 1, 50 do Harness.raise(defines.events.on_player_mined_entity, event) end
    equal(role_names(player), { 'Guest', 'Jail' }, 'roles after 50 removals')
end)

test('BUG-009: rocket and nuke shots are logged, loading is not', function()
    Harness.advance(1) -- write what the tests before this one logged
    local player = player_with('Regular')
    local slots = { {}, {}, {} }
    player.character = { selected_gun_index = 2, get_inventory = function() return slots end }
    player.physical_surface, player.physical_position = { name = 'nauvis' }, { x = 0, y = 0 }
    player.shooting_state = { state = defines.shooting.not_shooting, position = { x = 5, y = 5 } }
    local function shots_after(index, name, count)
        slots[index] = { valid_for_read = count > 0, name = name, count = count }
        Harness.reset()
        Harness.raise(defines.events.on_player_ammo_inventory_changed, { player_index = player.index })
        Harness.advance(1) -- the log is written at the start of the next tick
        return #Harness.written
    end
    equal(shots_after(2, 'atomic-bomb', 1), 0, 'loading a nuke')
    equal(shots_after(1, 'firearm-magazine', 10), 0, 'loading another gun')
    equal(shots_after(2, nil, 0), 1, 'firing the only nuke')
    equal(Harness.written[1]:find('shot-nuke', 1, true) ~= nil, true, 'the tag')
    equal(shots_after(2, 'rocket', 5), 0, 'loading rockets')
    equal(shots_after(2, 'rocket', 9), 0, 'adding rockets')
    equal(shots_after(2, 'rocket', 8), 1, 'firing a rocket')
    equal(shots_after(2, 'rocket', 4), 0, 'taking half out')
    equal(shots_after(2, 'rocket', 1), 0, 'taking more out')
    equal(shots_after(2, 'rocket', 10), 0, 'topping up')
    shots_after(2, 'rocket', 1)
    player.shooting_state.state = defines.shooting.shooting_enemies
    equal(shots_after(2, 'rocket', 10), 1, 'firing the last one with an automatic reload')
    shots_after(2, 'rocket', 1)
    Harness.raise(defines.events.on_player_died, { player_index = player.index })
    equal(shots_after(2, nil, 0), 0, 'the empty gun after a respawn')
end)

test('BUG-010: text is counted, cut and coloured by character', function()
    equal(_C.utf8_len('aé你好'), 4, 'length')
    equal(_C.utf8_truncate('aé你好', 3), 'aé你', 'cut')
    equal(_C.utf8_truncate('aé', 3), 'aé', 'short enough')
    local player = player_with('Moderator')
    Harness.command(player, 'tag', ('你'):rep(20))
    equal(player.tag, '- '..('你'):rep(20), 'a tag of 20 characters')
    Harness.command(player, 'tag', ('你'):rep(21))
    equal(player.tag, '- '..('你'):rep(20), 'the tag after one that is too long')
    Harness.reset()
    Harness.command(player, 'rainbow', '你 好')
    local text = Harness.printed[1]:gsub('%[/?color[^%]]*%]', '|')
    equal(text:match(': |(.*)$'), '|你| |好|', 'coloured pieces')
end)

test('BUG-011: a teleport leaves remote view first, and says so when it can not', function()
    local surface = { name = 'nauvis', index = 1, find_non_colliding_position = function(_, position) return position end }
    game.get_surface = function() return surface end
    local steps = {}
    local function body(player, can_exit)
        player.physical_surface, player.physical_position = surface, { x = 1, y = 2 }
        player.controller_type = defines.controllers.remote
        player.exit_remote_view = function()
            steps[#steps+1] = 'exit'
            if can_exit then player.controller_type = defines.controllers.character end
        end
        player.teleport = function() steps[#steps+1] = 'teleport' return true end
    end
    local staff, target = player_with('Moderator'), player_with('Regular')
    body(staff, true)
    Harness.command(staff, 'home-set')
    Harness.command(staff, 'home')
    equal(steps, { 'exit', 'teleport' }, 'steps of /home')

    steps = {}
    body(target, false)
    local rejected
    Commands.parse('player-alive', target.name, staff, function(message) rejected = message[1] end)
    equal(rejected, 'expcore-commands.reject-player-no-character', 'no character')
    target.ticks_to_respawn = 60
    Commands.parse('player-alive', target.name, staff, function(message) rejected = message[1] end)
    equal(rejected, 'expcore-commands.reject-player-alive', 'waiting to respawn')
    target.character = { health = 100 }
    equal(Harness.command(staff, 'bring', target.name), 'expcore-commands.command-fail', 'on a platform')
    equal(steps, { 'exit' }, 'steps of /bring')
end)

test('BUG-014: the tag of an offline player stays cleared', function()
    local player = player_with('Regular')
    local function load(text) Datastore.ingest('request', 'PlayerData', player.name, text) end
    local stored = '{"Settings":{"Tag":"rude","JoinMessage":"hi"}}'
    load(stored)
    equal(player.tag, '- rude', 'the stored tag')
    Harness.leave(player)
    Harness.command(nil, 'tag-clear', player.name)
    equal(player.tag, '', 'the tag while offline')
    Harness.join(player)
    Harness.advance(300) -- the placeholder for a late answer
    load(stored)
    equal(player.tag, '', 'the tag after joining')
    equal(PlayerData.Settings.JoinMessage:get(player), 'hi', 'other settings')
    Harness.leave(player)
    Harness.join(player)
    load(stored)
    equal(player.tag, '- rude', 'a tag set again later')
end)

test('BUG-007: /jail refuses your own name', function()
    local player = player_with('Moderator')
    Harness.command(player, 'jail', player.name..' oops')
    equal(Roles.player_has_role(player, 'Jail'), false, 'jailed')
    local target = player_with('Regular')
    Harness.command(player, 'jail', target.name..' test')
    equal(Roles.player_has_role(target, 'Jail'), true, 'someone else is jailed')
end)

test('QL-003: script errors are sent to the staff channel, once per place', function()
    local ErrorLog = require 'utils.error_log'
    local function sent() return Harness.lines('ext/moderation.out', '') end
    local command = Commands.new_command('breaks', '')
    command:register(function() error('it broke') end)
    Harness.command(nil, command.name)
    equal(#sent(), 1, 'an error in a command')
    local entry = Harness.decode(sent()[1])
    equal({ entry.event, entry.where }, { 'script_error', 'the command /breaks' }, 'event')
    equal(entry.message:match('^tests/commands.lua:%d+: it broke$') ~= nil, true, 'message '..entry.message)
    Harness.command(nil, command.name)
    equal(#sent(), 1, 'the same error again')
    ErrorLog.report('a timeout', 'other.lua:5: '..('é'):rep(400)..'\nstack traceback:\n\tmore')
    equal(#sent(), 2, 'an error in another place')
    local long = Harness.decode(sent()[2]).message
    equal(#long <= 503 and utf8.len(long) ~= nil and not long:find('\n'), true, 'a long message is cut')
    Harness.advance(10*60*60)
    Harness.command(nil, command.name)
    equal(#sent(), 3, 'the same error 10 minutes later')
    ErrorLog.report('an event handler', nil)
    local saved_game = game
    game = nil -- as in on_load
    ErrorLog.report('an event handler', 'load.lua:1: early')
    game = saved_game
    equal(Harness.decode(sent()[5]).tick, nil, 'an error in on_load')
end)

test('RT-005: increment adds up, with and without somebody listening for the change', function()
    local plain, watched = Datastore.connect('IncrementPlain'), Datastore.connect('IncrementWatched')
    local seen = 0
    watched:on_update(function() seen = seen + 1 end)
    for _, root in ipairs{ plain, watched } do
        local child = root:combine('Stats'):combine('Count')
        equal(child:increment('Someone'), 1, 'the first')
        equal(child:increment('Someone', 5), 6, 'with an amount')
        equal(child:increment('Someone', -2), 4, 'down')
        equal(root:get('Someone').Stats.Count, 4, 'stored value')
    end
    equal(seen >= 3, true, 'updates seen')
end)

Harness.finish()
