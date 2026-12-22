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

local Commands = require 'expcore.commands'
local Groups = require 'expcore.permission_groups'
require 'config.expcore.permission_groups'
require 'config.expcore.roles'
local Roles = require 'expcore.roles'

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

Harness.finish()
