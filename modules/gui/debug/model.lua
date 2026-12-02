local Gui = require 'utils.gui' --- @dep utils.gui
local table = require 'overrides.table' --- @dep overrides.table

-- Optional element-name map (utils.gui does not currently define `names`, so this is nil and the raw name is used)
local gui_names = Gui.names
local type = type
local concat = table.concat
local inspect = table.inspect
local pcall = pcall

local Public = {}

-- Reusable format templates for Lua objects; the nil slots are filled per object before concat
local luaObject = {'{', nil, ", name = '", nil, "'}"}
local luaPlayer = {"{LuaPlayer, name = '", nil, "', index = ", nil, '}'}
local luaEntity = {"{LuaEntity, name = '", nil, "', unit_number = ", nil, '}'}
local luaGuiElement = {"{LuaGuiElement, name = '", nil, "'}"}

-- pcall-able property accessor (reading a property of an invalid object would otherwise error)
local function get(obj, prop)
    return obj[prop]
end

--[[-- Read the 'name' property without erroring (invalid objects or missing name)
@tparam any obj the object to read
@treturn string the name, or 'nil'
]]
local function get_name_safe(obj)
    local s, r = pcall(get, obj, 'name')
    if not s then
        return 'nil'
    else
        return r or 'nil'
    end
end

--[[-- Read the Lua object's type from its help() text (e.g. "LuaPlayer"); returns nil when the
-- object has no callable help() method (plain tables and objects without help)
@tparam any obj the object to read
@treturn string|nil the type name, or nil when this is not a help()-bearing LuaObject
]]
local function get_lua_object_type_safe(obj)
    local s, r = pcall(get, obj, 'help')
    if not s or type(r) ~= 'function' then
        return
    end

    local s2, help = pcall(r)
    if not s2 or type(help) ~= 'string' then
        return
    end

    return help:match('Lua%a+')
end

--[[-- Classify one value for the dump: scalars pass through; Lua objects become a short readable
-- form like {LuaPlayer, name='x', index=1}; plain tables (incl. data tables carrying a `valid`
-- field) are returned unchanged so inspect renders them normally
@tparam any item the value to classify
@treturn any the value itself, or a pre-rendered string
]]
local function inspect_process(item)
    if type(item) ~= 'table' and type(item) ~= 'userdata' then
        return item
    end

    -- valid == false marks a stale/invalid LuaObject reference (a plain table reads nil here)
    local suc, valid = pcall(get, item, 'valid')
    if suc and valid == false then
        return '{Invalid LuaObject}'
    end

    -- Only real LuaObjects expose a callable help(); plain tables have none
    local obj_type = get_lua_object_type_safe(item)
    if not obj_type then
        return item
    end

    if obj_type == 'LuaPlayer' then
        luaPlayer[2] = item.name or 'nil'
        luaPlayer[4] = item.index or 'nil'

        return concat(luaPlayer)
    elseif obj_type == 'LuaEntity' then
        luaEntity[2] = item.name or 'nil'
        luaEntity[4] = item.unit_number or 'nil'

        return concat(luaEntity)
    elseif obj_type == 'LuaGuiElement' then
        local name = item.name
        -- resolve the element name via Gui.names when available
        luaGuiElement[2] = gui_names and gui_names[name] or name or 'nil'

        return concat(luaGuiElement)
    else
        luaObject[2] = obj_type
        luaObject[4] = get_name_safe(item)

        return concat(luaObject)
    end
end

local inspect_options = {process = inspect_process}
--[[-- Dump a value to a string for the debug UI (Lua objects are rendered readably, see inspect_process)
@tparam any data the value to dump
@treturn string the dumped value
]]
function Public.dump(data)
    return inspect(data, inspect_options)
end
local dump = Public.dump

--[[-- Build a dumper like Public.dump that skips the values listed in the ignore map
@tparam table ignore map of values that should be rendered as nil
@treturn function a dump function taking the value to dump
]]
function Public.dump_ignore_builder(ignore)
    local function process(item)
        if ignore[item] then
            return nil
        end

        return inspect_process(item)
    end

    local options = {process = process}
    return function(data)
        return inspect(data, options)
    end
end

--[[-- Dump a function's upvalues (name = value), skipping _ENV
@tparam function func the function to dump
@treturn string the upvalue list
]]
function Public.dump_function(func)
    local res = {'upvalues:\n'}

    local i = 1
    while true do
        local n, v = debug.getupvalue(func, i)

        if n == nil then
            break
        elseif n ~= '_ENV' then
            res[#res + 1] = n
            res[#res + 1] = ' = '
            res[#res + 1] = dump(v)
            res[#res + 1] = '\n'
        end

        i = i + 1
    end

    return concat(res)
end

--[[-- Evaluate a Lua expression and dump its result, for the free-text debug input boxes
@tparam string text the expression to evaluate
@tparam LuaPlayer player the player the expression should see as game.player
@treturn boolean true when the expression evaluated
@treturn string the dumped result (only when true)
]]
function Public.dump_text(text, player)
    -- Evaluate in an environment where game.player resolves to the given player,
    -- without overwriting the real global game.player: the proxy shadows only 'player'
    -- and falls through to the real game table for everything else
    local game_proxy = setmetatable({player = player}, {__index = game})
    local env = setmetatable({game = game_proxy}, {__index = _G})

    -- 't' mode: text-only chunk; load() returns nil when the expression has a syntax error
    local func = load('return ' .. text, 'dump_text', 't', env)
    if not func then
        return false
    end

    local suc, var = pcall(func)

    if not suc then
        return false
    end

    return true, dump(var)
end

return Public
