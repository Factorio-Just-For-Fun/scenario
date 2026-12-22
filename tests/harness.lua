--- Plain-Lua test harness: stubs the parts of the Factorio API that the player data code uses, then loads the
-- real framework and data modules on top. Lets the join, load, save and leave paths be tested without a game
-- client (the smoke test never has a player). Run the tests from the repository root, see tests/player_data.lua.
-- nb: this is not Factorio's Lua (5.2, with deterministic pairs) nor its JSON; it checks logic, not the engine
-- @module tests.harness

local Harness = { written = {}, logged = {}, printed = {}, replies = {} }

----- JSON: enough for the shapes in player data, keys sorted so output can be compared -----

local escapes = { ['"'] = '\\"', ['\\'] = '\\\\', ['\n'] = '\\n', ['\r'] = '\\r', ['\t'] = '\\t' }
local function encode(value)
    if type(value) == 'string' then
        return '"'..value:gsub('[%c"\\]', function(c) return escapes[c] or string.format('\\u%04x', c:byte()) end)..'"'
    elseif type(value) ~= 'table' then
        return tostring(value)
    end
    local parts = {}
    if #value > 0 then
        for _, v in ipairs(value) do parts[#parts+1] = encode(v) end
        return '['..table.concat(parts, ',')..']'
    end
    local keys = {}
    for key in pairs(value) do keys[#keys+1] = tostring(key) end
    table.sort(keys)
    for _, key in ipairs(keys) do parts[#parts+1] = encode(key)..':'..encode(value[key]) end
    return '{'..table.concat(parts, ',')..'}'
end

local unescapes = { b = '\b', f = '\f', n = '\n', r = '\r', t = '\t' }
local literals = { ['true'] = true, ['false'] = false }
local function decode(text)
    local pos = 1
    local decode_value
    local function peek()
        pos = text:find('%S', pos) or #text + 1
        return text:sub(pos, pos)
    end
    local function take(expected)
        assert(peek() == expected, 'invalid json')
        pos = pos + 1
    end
    local function decode_string()
        take('"')
        local out = {}
        while true do
            local c = text:sub(pos, pos)
            assert(c ~= '', 'invalid json')
            pos = pos + 1
            if c == '"' then return table.concat(out) end
            if c == '\\' then
                c = text:sub(pos, pos)
                pos = pos + 1
                if c == 'u' then
                    c = utf8.char(tonumber(text:sub(pos, pos + 3), 16))
                    pos = pos + 4
                else
                    c = unescapes[c] or c
                end
            end
            out[#out+1] = c
        end
    end
    local function decode_list(close, read_item)
        local rtn = {}
        pos = pos + 1
        if peek() == close then pos = pos + 1 return rtn end
        while true do
            read_item(rtn)
            if peek() == close then pos = pos + 1 return rtn end
            take(',')
        end
    end
    function decode_value()
        local c = peek()
        if c == '{' then
            return decode_list('}', function(rtn)
                local key = decode_string()
                take(':')
                rtn[key] = decode_value()
            end)
        elseif c == '[' then
            return decode_list(']', function(rtn) rtn[#rtn+1] = decode_value() end)
        elseif c == '"' then
            return decode_string()
        end
        local word = text:match('^[%w%.%+%-]+', pos)
        assert(word, 'invalid json')
        pos = pos + #word
        if word == 'null' then return nil end
        if literals[word] ~= nil then return literals[word] end
        return assert(tonumber(word), 'invalid json')
    end
    local value = decode_value()
    assert(peek() == '', 'invalid json')
    return value
end
Harness.encode, Harness.decode = encode, decode

----- Engine globals -----

storage = {}
_STAGE = { control = 1, init = 2, load = 4, runtime = 8 }
_LIFECYCLE = _STAGE.control
defines = {
    events = setmetatable({}, { __index = function(_, key) return key end }),
    colour = {},
    controllers = { character = 1, remote = 2 },
    inventory = { character_ammo = 'ammo' },
    shooting = { not_shooting = 0, shooting_enemies = 1 },
}
helpers = {
    write_file = function(file, text) Harness.written[#Harness.written+1] = file..' '..text:gsub('\n$', '') end,
    table_to_json = encode,
    json_to_table = decode,
}
rcon = { print = function(message) Harness.replies[#Harness.replies+1] = type(message) == 'table' and message[1] or message end }
commands = { commands = {}, game_commands = {}, add_command = function() end }
script = {
    generate_event_name = function() return {} end,
    raise_event = function(id, event) Harness.raise(id, event) end,
}
table_size = function(tbl)
    local size = 0
    for _ in pairs(tbl) do size = size + 1 end
    return size
end
log = function(message) Harness.logged[#Harness.logged+1] = message end

local players = {}
game = {
    tick = 100, speed = 1, players = players, connected_players = {},
    get_player = function(key) return players[key] end,
    print = function(message) Harness.printed[#Harness.printed+1] = type(message) == 'table' and message[1] or message end,
}

----- Framework modules that need the engine -----

local handlers, nth_tick_handlers, waits = {}, {}, {}
package.preload['utils.event'] = function()
    return {
        add = function(id, handler)
            handlers[id] = handlers[id] or {}
            table.insert(handlers[id], handler)
        end,
        on_init = function() end,
        on_load = function() end,
        on_nth_tick = function(tick, handler) table.insert(nth_tick_handlers, { tick = tick, handler = handler }) end,
    }
end
package.preload['utils.global'] = function() return { register = function() end } end
package.preload['expcore.async'] = function()
    return setmetatable({
        register = function(callback) return callback end,
        wait = function(ticks, callback, ...)
            assert(ticks >= 1 and ticks % 1 == 0, 'a wait must be a whole number of ticks')
            waits[#waits+1] = { tick = game.tick + ticks, callback = callback, args = table.pack(...) }
        end,
    }, { __call = function(_, callback, ...) callback(...) end })
end

local function deep_copy(value)
    if type(value) ~= 'table' then return value end
    local rtn = {}
    for key, v in pairs(value) do rtn[key] = deep_copy(v) end
    return rtn
end
-- the real one tells a LuaPlayer from a table by type(), and the players here are tables
local Game = require 'utils.game'
Game.get_player_from_any = function(player) return type(player) == 'table' and player or players[player] end

package.preload['util'] = function()
    rawset(table, 'deepcopy', deep_copy)
    return { table = { deepcopy = deep_copy }, format_number = tostring }
end
require 'overrides.table'
require 'overrides.math'
_C = require 'expcore.common'

-- /interface offers these to invocations when they can be loaded; the tests do not need them
for _, path in ipairs{'expcore.roles', 'expcore.permission_groups', 'expcore.gui'} do
    package.preload[path] = function() return {} end
end

----- Actions -----

function Harness.raise(id, event)
    for _, handler in ipairs(handlers[id] or {}) do handler(event) end
end

--- Create a player who has never been on this map
function Harness.new_player(name)
    local player = {
        name = name, index = #players + 1, valid = true, connected = false, afk_time = 0, online_time = 0,
        game_view_settings = {}, color = { r = 1, g = 1, b = 1 }, chat_color = { r = 1, g = 1, b = 1 }, printed = {}, translations = 0,
    }
    player.print = function(message) player.printed[#player.printed+1] = type(message) == 'table' and message[1] or message end
    player.play_sound = function() end
    player.request_translation = function() player.translations = player.translations + 1 end
    players[player.index] = player
    players[name] = player
    Harness.raise(defines.events.on_player_created, { player_index = player.index })
    return player
end

local function update_connected()
    game.connected_players = {}
    for _, player in ipairs(players) do
        if player.connected then table.insert(game.connected_players, player) end
    end
end

function Harness.join(player)
    player.connected = true
    update_connected()
    Harness.raise(defines.events.on_player_joined_game, { player_index = player.index })
end

function Harness.leave(player)
    player.connected = false
    update_connected()
    Harness.raise(defines.events.on_player_left_game, { player_index = player.index })
end

--- The server stops without raising on_player_left_game, and the same save is loaded again
function Harness.crash()
    for _, player in ipairs(players) do player.connected = false end
    update_connected()
end

--- Advance the game one tick at a time, running due timeouts and on_nth_tick handlers
function Harness.advance(ticks)
    for _ = 1, ticks do
        game.tick = game.tick + 1
        local due = {}
        for i = #waits, 1, -1 do
            if waits[i].tick <= game.tick then table.insert(due, 1, table.remove(waits, i)) end
        end
        for _, wait in ipairs(due) do wait.callback(table.unpack(wait.args, 1, wait.args.n)) end
        for _, nth in ipairs(nth_tick_handlers) do
            if game.tick % nth.tick == 0 then nth.handler({ tick = game.tick, nth_tick = nth.tick }) end
        end
    end
end

--- Run a command as a player, or as the server console when player is nil; returns the last reply
function Harness.command(player, name, parameter)
    local Commands = require 'expcore.commands'
    game.player = player
    Commands.run_command{ name = name, player_index = player and player.index, parameter = parameter }
    game.player = nil
    local replies = player and player.printed or Harness.replies
    return replies[#replies]
end

--- Forget the lines written so far, so a test only sees its own
function Harness.reset()
    Harness.written, Harness.logged, Harness.printed, Harness.replies = {}, {}, {}, {}
end

--- The lines written to a file since the last reset that start with prefix
function Harness.lines(file, prefix)
    local rtn = {}
    for _, line in ipairs(Harness.written) do
        local text = line:sub(1, #file + 1) == file..' ' and line:sub(#file + 2)
        if text and text:sub(1, #prefix) == prefix then rtn[#rtn+1] = text end
    end
    return rtn
end

----- Test runner -----

local passed, failed = 0, 0
function Harness.test(name, callback)
    Harness.reset()
    local success, err = xpcall(callback, debug.traceback)
    if success then
        passed = passed + 1
    else
        failed = failed + 1
        print('FAIL '..name..'\n'..err)
    end
end

function Harness.equal(actual, expected, what)
    if type(actual) == 'table' then actual = encode(actual) end
    if type(expected) == 'table' then expected = encode(expected) end
    if actual ~= expected then
        error(string.format('%s: expected %s, got %s', what or 'value', tostring(expected), tostring(actual)), 2)
    end
end

function Harness.finish()
    print(string.format('%d passed, %d failed', passed, failed))
    os.exit(failed == 0 and 0 or 1)
end

return Harness
