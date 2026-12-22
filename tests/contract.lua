--- The scenario's half of the check that this repo and the Control bot agree on the formats they share; the other
-- half, which runs this script, is test/contract.test.js in Control. Run from the repository root:
--   lua tests/contract.lua lines            prints JSON with every kind of line the scenario writes for the bot
--   lua tests/contract.lua answer < command prints JSON with what running the bot's answer command stored

package.path = './?.lua;'..package.path
local Harness = require 'tests.harness'

-- the moderation feed only needs the events of these, and they need the role system
local Reports = { events = { on_player_reported = 'on_player_reported' } }
local Jail = { events = { on_player_jailed = 'on_player_jailed', on_player_unjailed = 'on_player_unjailed' } }
package.preload['modules.control.reports'] = function() return Reports end
package.preload['modules.control.jail'] = function() return Jail end

local Datastore = require 'expcore.datastore'
local PlayerData = require 'expcore.player_data'
require 'modules.data.statistics'
require 'modules.data.greetings'
require 'modules.commands.interface'
require 'modules.addons.moderation-feed'

local player = Harness.new_player('Test_Player-1')
Harness.join(player)

if arg[1] == 'lines' then
    local rtn = { statistics = require('config.statistics').display_order, saves = {} }
    rtn.request = Harness.lines('ext/datastore.out', 'request')[1]

    Datastore.ingest('request', 'PlayerData', player.name, '{"Statistics":{"Playtime":90},"Settings":{"JoinMessage":"Hi"}}')
    for _, preference in ipairs(PlayerData.PreferenceEnum) do
        Harness.reset()
        PlayerData.DataSavingPreference:set(player, preference)
        PlayerData.All:save(player)
        rtn.saves[#rtn.saves+1] = Harness.lines('ext/datastore.out', 'save')[1]
    end

    Harness.reset()
    local event = { player_index = player.index, by_player_name = 'Other_Player', reason = 'a "quoted" reason' }
    Harness.raise('on_player_reported', event)
    Harness.raise('on_player_jailed', event)
    Harness.raise('on_player_unjailed', event)
    rtn.moderation = Harness.lines('ext/moderation.out', '')
    Harness.reset()
    require('utils.error_log').report('an event handler', '__level__/a_b.lua:1: "went" wrong\nstack traceback:\n\tmore')
    rtn.script_error = Harness.lines('ext/moderation.out', '')[1]
    print(Harness.encode(rtn))
elseif arg[1] == 'answer' then
    local name, parameter = io.read('a'):match('^/(%S+) (.+)$')
    Harness.command(nil, name, parameter)
    print(Harness.encode{ replies = Harness.replies, stored = PlayerData.All:get(player, {}) })
else
    error('usage: lua tests/contract.lua lines|answer')
end
