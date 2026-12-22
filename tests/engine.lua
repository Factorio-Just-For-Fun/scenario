--- A stand-in for the Factorio engine that can load the whole scenario (control.lua) in plain Lua and let players
-- join, use the gui, run commands and leave. CI has no client, so without this no player code would ever run there.
-- tests/harness.lua is the smaller one: it loads chosen modules on stubs; this one stubs only the engine.
-- nb: it checks that the code runs and what it does to the stubs, not that the real engine behaves the same way.
-- Reading a field that a stub does not have raises an error like the engine does; add the field to the stub if the
-- API has it
-- @module tests.engine

local Engine = { logged = {}, files = {}, printed = {}, commands = {} }

-- Engine objects are userdata, which the scenario tells from tables with type()
local objects = setmetatable({}, { __mode = 'k' })
local lua_type = type
type = function(...) -- luacheck: ignore 121
    local value = ...
    if value ~= nil and objects[value] then return 'userdata' end
    return lua_type(...)
end

--- A table that raises an error when a field it does not have is read; optional names the fields that may be nil
local function strict(kind, fields, optional)
    local may_be_nil = {}
    if fields.valid == nil then fields.valid = true end
    for _, name in ipairs(optional or {}) do may_be_nil[name] = true end
    objects[fields] = true
    return setmetatable(fields, { __index = function(_, key)
        if not may_be_nil[key] then error(kind.." doesn't contain key "..tostring(key), 2) end
    end })
end

----- Gui elements -----

local element_mt = {}
local methods = {}
local next_element = 0

local function new_element(define, parent, player_index)
    next_element = next_element + 1
    local data = {
        valid = true, visible = true, enabled = true, name = '', caption = '', tooltip = '', tags = {}, items = {},
        selected_index = 0, state = false, toggled = false, zoom = 1, children = {},
    }
    for key, value in pairs(define) do data[key] = value end
    data.style = setmetatable({ name = define.style or define.type }, { __index = function() return 0 end })
    data.parent, data.player_index, data.index = parent, player_index, next_element
    local element = setmetatable({ data = data }, element_mt)
    objects[element] = true
    return element
end

function element_mt.__index(self, key)
    local data = rawget(self, 'data')
    if key == 'valid' then return data.valid end
    if not data.valid then error('LuaGuiElement API call when LuaGuiElement was invalid', 2) end
    if methods[key] then return function(...) return methods[key](self, data, ...) end end
    if key == 'children' then return { table.unpack(data.children) } end
    if data[key] ~= nil then return data[key] end
    for _, child in ipairs(data.children) do
        if child.name == key then return child end
    end
end

function element_mt.__newindex(self, key, value)
    local data = rawget(self, 'data')
    if not data.valid then error('LuaGuiElement API call when LuaGuiElement was invalid', 2) end
    if methods[key] or key == 'children' or key == 'parent' or key == 'name' then error('LuaGuiElement::'..key..' is read only', 2) end
    if key == 'style' then
        data.style = setmetatable({ name = value }, { __index = function() return 0 end })
        return
    end
    data[key] = value
    if key == 'items' then data.selected_index = 0 end
    if key == 'selected_index' and value > #data.items then error('Index out of range', 2) end
end

function methods.add(self, data, define)
    if define.name and define.name ~= '' then
        for _, child in ipairs(data.children) do
            if child.name == define.name then error('Gui element with name '..define.name..' already present in the parent element.', 3) end
        end
    end
    local child = new_element(define, self, data.player_index)
    table.insert(data.children, define.index or #data.children + 1, child)
    return child
end

local function invalidate(element)
    local data = rawget(element, 'data')
    for _, child in ipairs(data.children) do invalidate(child) end
    data.valid = false
end

function methods.destroy(self, data)
    local siblings = rawget(data.parent, 'data').children
    for index, child in ipairs(siblings) do
        if child == self then table.remove(siblings, index) break end
    end
    invalidate(self)
end

function methods.clear(_, data)
    for _, child in ipairs(data.children) do invalidate(child) end
    data.children = {}
end

function methods.get_index_in_parent(self, data)
    for index, child in ipairs(rawget(data.parent, 'data').children) do
        if child == self then return index end
    end
end

function methods.swap_children(_, data, a, b)
    if not data.children[a] or not data.children[b] then error('Index out of range', 3) end
    data.children[a], data.children[b] = data.children[b], data.children[a]
end

function methods.get_item(_, data, index)
    return data.items[index] or error('Index out of range', 3)
end

----- Script, events and storage -----

storage = {}
local handlers, nth_tick_handlers, event_filters, on_init = {}, {}, {}, nil
local next_event = 1000

script = strict('LuaBootstrap', {
    active_mods = { base = '2.1.28', ['space-age'] = '2.1.28' },
    on_init = function(handler) on_init = handler end,
    on_load = function() end,
    on_event = function(id, handler) handlers[id] = handler end,
    register_on_object_destroyed = function() return 1, 1, 'entity' end,
    set_event_filter = function(id, filters)
        if not handlers[id] then error('no handler for the event') end
        event_filters[id] = filters
    end,
    on_nth_tick = function(tick, handler) nth_tick_handlers[tick] = handler end,
    generate_event_name = function() next_event = next_event + 1 return next_event end,
    raise_event = function(id, event) Engine.raise(id, event) end,
    register_metatable = function() end,
})

--- defines: every name exists and is unique; events are named by their own name
local function defines_group(path)
    return setmetatable({}, { __index = function(group, key)
        local value = path..'.'..key
        rawset(group, key, value)
        return value
    end })
end
local define_groups = {}
defines = setmetatable({}, { __index = function(_, key)
    define_groups[key] = define_groups[key] or defines_group(key)
    return define_groups[key]
end })
local next_action = 0
defines.input_action = setmetatable({}, { __index = function(actions, name)
    next_action = next_action + 1
    rawset(actions, name, next_action)
    return next_action
end })
defines.riding = { acceleration = defines_group('acceleration'), direction = defines_group('direction') }

function Engine.raise(id, event)
    event = event or {}
    event.name, event.tick = id, game.tick
    if not handlers[id] then return end
    if event_filters[id] then -- only filters on the type are known here
        local matches = false
        for _, filter in ipairs(event_filters[id]) do matches = matches or filter.type == event.entity.type end
        if not matches then return end
    end
    handlers[id](event)
end

--- Run the game for some ticks
function Engine.advance(ticks)
    for _ = 1, ticks do
        game.tick = game.tick + 1
        Engine.raise(defines.events.on_tick)
        for tick, handler in pairs(nth_tick_handlers) do
            if game.tick % tick == 0 then handler{ tick = game.tick, nth_tick = tick } end
        end
    end
end

----- Files, console and logs -----

local Json = dofile('tests/json.lua')
helpers = strict('LuaHelpers', {
    write_file = function(file, text) table.insert(Engine.files, { file = file, text = text }) end,
    table_to_json = Json.encode,
    json_to_table = Json.decode,
})
log = function(message) table.insert(Engine.logged, type(message) == 'table' and Json.encode(message) or message) end
local function print_to(list)
    return function(message) table.insert(list, message) end
end
rcon = strict('LuaRCON', { print = print_to(Engine.printed) })
remote = strict('LuaRemote', { add_interface = function() end, interfaces = {} })
commands = strict('LuaCommandProcessor', {
    commands = {}, game_commands = {},
    add_command = function(name, _, handler)
        assert(not commands.commands[name], 'Command already exists: '..name)
        commands.commands[name] = 'help'
        Engine.commands[name] = handler
    end,
})
prototypes = strict('LuaPrototypes', { item = { ['iron-plate'] = { name = 'iron-plate' } } })

----- Game -----

local groups = {}
local nauvis = strict('LuaSurface', {
    name = 'nauvis', index = 1, planet = { name = 'nauvis', prototype = { localised_name = 'Nauvis' } },
    map_gen_settings = { autoplace_controls = { ['enemy-base'] = { size = 1 } } },
    find_non_colliding_position = function(_, position) return position end,
    find_entities_filtered = function() return {} end,
    count_entities_filtered = function() return 0 end, cancel_deconstruct_area = function() end,
    get_tile = function() return { name = 'grass' } end,
    create_entity = function() return { valid = true } end,
}, { 'platform' })
local force = strict('LuaForce', {
    name = 'player', index = 1, players = {}, connected_players = {}, chart = function() end, kill_all_units = function() end,
})

--- game.players and game.surfaces: found by index or name, listed by index
local function custom_table(list)
    return setmetatable({}, {
        __index = function(_, key)
            if type(key) == 'number' then return list[key] end
            for _, item in ipairs(list) do
                if item.name == key then return item end
            end
        end,
        __len = function() return #list end,
        __pairs = function() return next, list, nil end,
    })
end

local players = {}
game = strict('LuaGameScript', {
    tick = 100, speed = 1,
    players = custom_table(players), connected_players = {},
    surfaces = custom_table{ nauvis }, planets = { nauvis = { name = 'nauvis' } },
    forces = { player = force, enemy = force, neutral = force },
    permissions = strict('LuaPermissionGroups', {
        groups = groups,
        get_group = function(name) return groups[name] end,
        create_group = function(name)
            groups[name] = strict('LuaPermissionGroup', {
                name = name, denied = {}, players = {},
                allows_action = function(action) return not groups[name].denied[action] end,
                add_player = function(player) player.permission_group = groups[name] return true end,
                set_allows_action = function(action, state) groups[name].denied[action] = not state or nil return true end,
            })
            return groups[name]
        end,
    }),
    get_player = function(key) return game.players[key] end,
    get_surface = function(key) return game.surfaces[key] end,
    print = print_to(Engine.printed),
    is_multiplayer = function() return true end,
    show_message_dialog = function() end,
    kick_player = function(player) Engine.leave(player) end,
}, { 'player' })
game.permissions.create_group('Default')

----- Players -----

--- A player who has never been on this map; raises on_player_created
function Engine.new_player(name)
    local index = #players + 1
    local player
    local character = strict('LuaEntity', {
        get_health_ratio = function() return 1 end, get_radius = function() return 0.4 end, surface = nauvis, position = { x = 0, y = 0 },
        valid = true, health = 250, selected_gun_index = 1, name = 'character', type = 'character', is_player = function() return false end,
        get_inventory = function() return {} end,
        die = function() player.character, player.ticks_to_respawn = nil, 600 end,
    })
    local position = { x = 0, y = 0 }
    local fields = {
        name = name, index = index, valid = true, connected = false, admin = false, tag = '', spectator = false,
        color = { r = 1, g = 1, b = 1, a = 1 }, chat_color = { r = 1, g = 1, b = 1, a = 1 }, locale = 'en',
        online_time = 0, afk_time = 0, last_online = 0, printed = {}, force = force, character = character,
        surface = nauvis, surface_index = 1, position = position, driving = false,
        physical_surface = nauvis, physical_surface_index = 1, physical_position = position,
        controller_type = defines.controllers.character, permission_group = groups.Default,
        game_view_settings = {}, display_resolution = { width = 1920, height = 1080 }, display_scale = 1,
        walking_state = {}, riding_state = {}, mining_state = {}, shooting_state = { position = position, state = 0 },
        picking_state = false, repair_state = {}, cursor_stack = nil, opened = nil, gui = {},
        insert = function() return 1 end, can_insert = function() return true end,
        get_item_count = function() return 0 end, clear_items_inside = function() end,
        get_inventory = function() return nil end, get_main_inventory = function() return nil end,
        play_sound = function() end, request_translation = function() return 1 end, teleport = function() return true end,
        create_local_flying_text = function() end, set_controller = function() end, exit_remote_view = function() end,
        open_map = function() end, zoom_to_world = function() end,
    }
    fields.is_player = function() return true end
    fields.print = print_to(fields.printed)
    for _, root in ipairs{ 'top', 'left', 'center', 'screen', 'goal' } do
        fields.gui[root] = new_element({ type = 'flow', name = root }, nil, index)
    end
    player = strict('LuaPlayer', fields, {
        'character', 'ticks_to_respawn', 'vehicle', 'physical_vehicle', 'selected', 'opened', 'cursor_stack', 'hub',
    })
    character.player, character.force = player, force
    players[index] = player
    Engine.raise(defines.events.on_player_created, { player_index = index })
    return player
end

local function update_connected()
    game.connected_players = {}
    for _, player in ipairs(players) do
        if player.connected then table.insert(game.connected_players, player) end
    end
    force.connected_players = game.connected_players
end

function Engine.join(player)
    player.connected = true
    update_connected()
    Engine.raise(defines.events.on_player_joined_game, { player_index = player.index })
end

function Engine.leave(player)
    player.connected = false
    update_connected()
    Engine.raise(defines.events.on_player_left_game, { player_index = player.index })
end

--- Run a command as a player, or as the server console when player is nil
function Engine.command(player, name, parameter)
    game.player = player
    Engine.commands[name]{ name = name, player_index = player and player.index, parameter = parameter, tick = game.tick }
    game.player = nil
end

--- The names of the actions a permission group does not allow, sorted
function Engine.denied_actions(group)
    local names = {}
    for name, action in pairs(defines.input_action) do
        if groups[group].denied[action] then table.insert(names, name) end
    end
    table.sort(names)
    return names
end

----- Using the gui -----

function Engine.click(element, button)
    Engine.raise(defines.events.on_gui_click, {
        element = element, player_index = element.player_index, button = button or defines.mouse_button_type.left,
        alt = false, control = false, shift = false,
    })
end

function Engine.set_checked(element, state)
    element.state = state
    Engine.raise(defines.events.on_gui_checked_state_changed, { element = element, player_index = element.player_index })
end

function Engine.select(element, index)
    element.selected_index = index
    Engine.raise(defines.events.on_gui_selection_state_changed, { element = element, player_index = element.player_index })
end

--- Every element under root, in drawing order
function Engine.elements(root)
    local rtn = {}
    local function walk(element)
        table.insert(rtn, element)
        for _, child in ipairs(element.children) do walk(child) end
    end
    walk(root)
    return rtn
end

--- The errors that were caught and logged since the start, see QL-001
function Engine.errors()
    local rtn = {}
    for _, line in ipairs(Engine.logged) do
        if line:find('[ERROR]', 1, true) then table.insert(rtn, line) end
    end
    return rtn
end

----- Factorio's own Lua libraries, only what is used -----

bit32 = bit32 or { -- luacheck: ignore 121 (part of Lua 5.2, which Factorio uses)
    rshift = function(value, bits) return value // 1 >> bits end,
    arshift = function(value, bits) return value // 1 >> bits end,
    lshift = function(value, bits) return value // 1 << bits end,
}

package.preload['util'] = function()
    local function deepcopy(value)
        if type(value) ~= 'table' then return value end
        local copy = {}
        for key, child in pairs(value) do copy[key] = deepcopy(child) end
        return setmetatable(copy, getmetatable(value))
    end
    rawset(table, 'deepcopy', deepcopy)
    return { table = { deepcopy = deepcopy }, format_number = tostring, insert_safe = function() end }
end
package.preload['mod-gui'] = function()
    local function child(parent, define) return parent[define.name] or parent.add(define) end
    return {
        button_style = 'mod_gui_button', frame_style = 'non_draggable_frame',
        get_button_flow = function(player)
            local frame = child(player.gui.top, { type = 'frame', name = 'mod_gui_top_frame' })
            return child(frame, { type = 'frame', name = 'mod_gui_inner_frame' })
        end,
        get_frame_flow = function(player) return child(player.gui.left, { type = 'flow', name = 'mod_gui_frame_flow' }) end,
    }
end
table_size = function(tbl)
    local size = 0
    for _ in pairs(tbl) do size = size + 1 end
    return size
end

--- Load the scenario as a new map
function Engine.start()
    -- under the names the engine gives them, which the scenario reads its own file names from
    local function load_file(file)
        local source = assert(io.open(file)):read('a')
        return assert(load(source, '@__level__/'..file))
    end
    table.insert(package.searchers, 2, function(path)
        local file = path:gsub('%.', '/')..'.lua'
        local found = io.open(file)
        if not found then return end
        found:close()
        return load_file(file), file
    end)
    -- Factorio's require returns one value, newer Lua versions add the file name
    local lua_require = require
    require = function(path)
        local module = lua_require(path)
        return module
    end
    load_file('control.lua')()
    on_init()
end

return Engine
