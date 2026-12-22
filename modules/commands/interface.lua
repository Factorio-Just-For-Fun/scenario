--[[-- Commands Module - Interface
    - Adds a command that acts as a direct link to the the active softmod, for debug use
    @commands Interface
]]

local Commands = require 'expcore.commands' --- @dep expcore.commands
local Global = require 'utils.global' --- @dep utils.global

-- names available to interface invocations; table values are used as-is,
-- string values are module paths that get required below (opt_require, so a missing file just stays nil)
local interface_modules = {
    ['Commands'] = Commands,
    ['output'] = _C.player_return,
    ['Group'] = 'expcore.permission_groups',
    ['Roles'] = 'expcore.roles',
    ['Gui'] = 'expcore.gui',
    ['Async'] = 'expcore.async',
    ['Datastore'] = 'expcore.datastore'
}

-- The modules are only built from the files and never saved: a change to one would last until the map is loaded again,
-- and a player who joins would load the map without it and desync. This stops an assignment to a module; it can't stop
-- a change made deeper down, such as Roles.get_role_by_name('Guest'):allow(...), which must not be used either
local function read_only(name, module)
    return setmetatable({}, {
        __index = module,
        __newindex = function(_, key)
            error('cannot change '..name..'.'..tostring(key)..': the change would not be saved with the map', 2)
        end,
        __pairs = function() return pairs(module) end,
        __call = function(_, ...) return module(...) end,
    })
end

-- resolves the string entries above to their modules once at load
for key, value in pairs(interface_modules) do
    if type(value) == 'string' then
        value = _C.opt_require(value)
    end
    interface_modules[key] = type(value) == 'table' and read_only(key, value) or value
end

-- persistent scratch space for invocations (survives /stop via Global); also the __newindex target of the sandbox
local interface_env = {}
-- dynamic values resolved once per invocation, e.g. the acting player or their surface
local interface_callbacks = {}
Global.register(interface_env, function(tbl)
    interface_env = tbl
end)

--- Adds a dynamic value that is calculated when the interface is used
-- @tparam string name The name that the value is assigned to
-- @tparam function callback The function that will be called to get the value, receives the acting player
local function add_interface_callback(name, callback)
    if type(callback) == 'function' then
        interface_callbacks[name] = callback
    end
end

--- __index fallback for the sandbox, consulted when a key is missing from the invocation env itself:
-- persistent env first, then the registered modules, then globals
-- nb: the _G fallthrough means invocations can read any scenario global (deliberate debug escape hatch)
local function get_index(_, key)
    if interface_env[key] then
        return interface_env[key]
    elseif interface_modules[key] then
        return interface_modules[key]
    elseif _G[key] then
        return _G[key]
    end
end

--- Returns the first non-serializable value type found in value (function, thread or table with a metatable), or nil
-- interface_env lives in storage, which can't save functions or coroutines (save would fail);
-- tables are checked recursively, LuaObjects (userdata) are fine
-- @tparam any value the value to check
-- @tparam[opt] table seen tables already checked, guards against cycles
-- @treturn string|nil the offending type name, or nil when the value can be saved
local function find_unserializable(value, seen)
    local value_type = type(value)
    if value_type == 'function' or value_type == 'thread' then return value_type end
    if value_type ~= 'table' then return end
    seen = seen or {}
    if seen[value] then return end
    seen[value] = true
    -- metatables are not saved (unless registered with script.register_metatable, which the sandbox can't do),
    -- so a later joiner would get the plain table while the server kept the metatable: a desync
    if getmetatable(value) ~= nil then return 'table with a metatable' end
    for k, v in pairs(value) do
        local bad = find_unserializable(k, seen) or find_unserializable(v, seen)
        if bad then return bad end
    end
end

--- __newindex for the sandbox: writes go to the persistent interface_env, but values that
-- storage can't save are rejected (raising inside the invocation, so it is reported as an error).
-- /interface runs on every peer, so rejecting is deterministic; keeping such values in a
-- non-persistent table instead would differ between the server and a client that joined later.
local function set_index(_, key, value)
    local bad = find_unserializable(value)
    if bad then
        error('cannot store a '..bad..' in the persistent interface env "'..tostring(key)..'"; use a local instead', 2)
    end
    interface_env[key] = value
end

--- Evaluates arbitrary Lua supplied via chat in a sandbox env and returns the result; the admin debug escape hatch
-- @command interface
-- @tparam string invocation the Lua chunk to compile and run (a bare expression gets an implicit `return`)
-- nb: admin only (admin_only flag) and requires the command/interface role permission (by design)
Commands.new_command('interface', {'expcom-interface.description'})
:add_param('invocation', false)
:enable_auto_concat()
:set_flag('admin_only')
:register(function(player, invocation)
    -- single bare expression (no whitespace, no "return") is treated as an expression to return a value
    if not invocation:find('%s') and not invocation:find('return') then
        invocation = 'return '..invocation
    end

    -- the sandbox _ENV: reads fall through get_index (env → modules → _G),
    -- writes land in the persistent interface_env (via set_index), so variables survive between invocations
    local _env = setmetatable({}, {
        __index = get_index,
        __newindex = set_index
    })

    -- If the command is ran by a player then load the dynamic values
    if player then
        for name, callback in pairs(interface_callbacks) do
            -- nb: if a callback errors, pcall returns the error string, so the env value becomes that string
            local _, rtn = pcall(callback, player)
            rawset(_env, name, rtn)
        end
    end

    -- compile the chat-supplied chunk with the sandbox as its environment
    local invocation_func, compile_error = load(invocation, 'interface', nil, _env)
    if compile_error then return Commands.error(compile_error) end

    -- Run the invocation
    local success, rtn = pcall(invocation_func)

    -- set_index only sees top-level writes; drop any stored value that was mutated afterwards to hold
    -- something unsaveable (e.g. t.f = function() end on a stored table) so the save can't break
    for key, value in pairs(interface_env) do
        if find_unserializable(value) then
            interface_env[key] = nil
            Commands.print('interface: removed "'..tostring(key)..'" from the persistent env, it held a function or coroutine')
        end
    end
    if not success then
        -- strip the absolute scenario path from runtime error messages before showing them
        local err = rtn:gsub('%.%.%..-/temp/currently%-playing', '')
        return Commands.error(err)
    end
    return Commands.success(rtn)
end)

-- Adds some basic callbacks for the interface
add_interface_callback('player', function(player) return player end)
add_interface_callback('surface', function(player) return player.surface end)
add_interface_callback('force', function(player) return player.force end)
add_interface_callback('position', function(player) return player.position end)
add_interface_callback('entity', function(player) return player.selected end)
add_interface_callback('tile', function(player) return player.surface.get_tile(player.position) end)
