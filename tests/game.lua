--- Loads the whole scenario on the engine stub and plays through it: players join, use every gui element and command,
-- change role, go to jail and leave. Any caught error fails the test it happened in.
-- Run from the repository root: lua tests/game.lua

local Engine = dofile('tests/engine.lua')
local write = io.write -- the scenario sends print() to the log
Engine.start()

local Gui = require 'expcore.gui'
local Roles = require 'expcore.roles'
local Datastore = require 'expcore.datastore'
local PlayerData = require 'expcore.player_data'
local Jail = require 'modules.control.jail'

local passed, failed = 0, 0
local function test(name, callback)
    Engine.logged = {}
    local success, err = xpcall(callback, debug.traceback)
    local errors = Engine.errors()
    if success and #errors == 0 then
        passed = passed + 1
    else
        failed = failed + 1
        write('FAIL ', name, '\n', success and errors[1] or err, '\n')
    end
end
local function equal(actual, expected, what)
    if actual ~= expected then
        error(string.format('%s: expected %s, got %s', what, tostring(expected), tostring(actual)), 2)
    end
end

local next_id = 0
local function new_player(...)
    next_id = next_id + 1
    local player = Engine.new_player('Player'..next_id)
    Engine.join(player)
    for _, role in ipairs{ ... } do Roles.assign_player(player, role, nil, nil, true) end
    Engine.advance(10) -- roles set the permission group and flags through the task queue
    return player
end
local function answer(player, json)
    Datastore.ingest('request', 'PlayerData', player.name, json or '{}')
end

--- The left panel or toolbar button of the element that has this text in the place it was defined
local function panel(player, file)
    for _, define in ipairs(Gui.left_elements) do
        if define.defined_at:find(file, 1, true) then
            return Gui.left_flow_loaded(player, define) and Gui.get_left_element(player, define), define
        end
    end
end
local function open(player, file)
    local _, define = panel(player, file)
    Engine.click(Gui.get_top_element(player, define.toolbar_button))
    return panel(player, file)
end

--- Click and change everything a player can see, once for each element that is still there when its turn comes
local function use_everything(player)
    for _, root in ipairs{ 'top', 'left', 'center', 'screen' } do
        for _, element in ipairs(Engine.elements(player.gui[root])) do
            if element.valid and element.enabled then
                local kind = element.type
                if kind == 'checkbox' then
                    Engine.set_checked(element, not element.state)
                    if element.valid then Engine.set_checked(element, not element.state) end
                elseif kind == 'drop-down' then
                    for index = 1, #element.items do Engine.select(element, index) end
                else
                    Engine.click(element)
                    if element.valid then Engine.click(element, defines.mouse_button_type.right) end
                end
            end
        end
    end
end

test('the scenario loads without errors', function()
    equal(#Engine.errors(), 0, 'errors')
end)

test('players of every role can join, use the whole gui and leave', function()
    for _, role in ipairs(Roles.config.order) do
        local player = new_player(role ~= 'Guest' and role or nil)
        use_everything(player) -- before the data arrives
        answer(player)
        use_everything(player)
        Engine.advance(1800) -- the slowest of the regular gui updates
        Engine.leave(player)
        Engine.join(player)
        answer(player, '{"Settings":{"Tag":"hi","ToolbarState":[[],[],[],true]},"Statistics":{"Playtime":100}}')
        use_everything(player)
        Engine.leave(player)
    end
end)

test('the debug window opens and every tab can be used', function()
    local player = new_player('Administrator')
    player.admin = true
    Engine.command(player, 'debug')
    equal(#player.gui.center.children, 1, 'windows')
    use_everything(player)
end)

test('panels follow the role', function()
    local player = new_player()
    answer(player)
    equal(panel(player, 'surveillance'), false, 'camera panel of a Guest')
    Roles.assign_player(player, 'Moderator')
    Engine.advance(10)
    equal(open(player, 'surveillance').visible, true, 'camera panel of a Moderator')
    Roles.unassign_player(player, 'Moderator')
    Engine.advance(10)
    equal(panel(player, 'surveillance'), false, 'camera panel after losing the role')
end)

test('jail and unjail', function()
    local player = new_player('Regular')
    Jail.jail_player(player, 'Someone', 'test')
    Engine.advance(10)
    equal(player.permission_group.name, 'Restricted', 'group in jail')
    Engine.leave(player)
    Engine.join(player)
    Engine.advance(10)
    equal(player.permission_group.name, 'Restricted', 'group after rejoining')
    Jail.unjail_player(player, 'Someone')
    Engine.advance(10)
    equal(player.permission_group.name, 'Standard', 'group after')
end)

test('roles earned on earlier maps are given as soon as the data loads', function()
    local function has(player, role) return Roles.player_has_role(player, role) end
    local player = new_player()
    equal(has(player, 'Regular'), false, 'Regular before the data loads')
    answer(player, '{"Statistics":{"Playtime":400,"AfkTime":50}}')
    Engine.advance(10)
    equal(has(player, 'Regular'), true, 'Regular after 350 active minutes')
    equal(has(player, 'Veteran'), false, 'Veteran after 350 active minutes')
    equal(player.permission_group.name, 'Standard', 'group')

    local afk = new_player()
    answer(afk, '{"Statistics":{"Playtime":400,"AfkTime":200}}')
    Engine.advance(10)
    equal(has(afk, 'Regular'), false, 'Regular after 200 active minutes')

    local jailed = new_player()
    Jail.jail_player(jailed, 'Someone', 'test')
    answer(jailed, '{"Statistics":{"Playtime":400}}')
    Engine.advance(10)
    equal(has(jailed, 'Regular'), false, 'Regular in jail')
    equal(jailed.permission_group.name, 'Restricted', 'group in jail')
end)

test('a role removed by staff does not come back by itself', function()
    local function has(player, role) return Roles.player_has_role(player, role) end
    local player = new_player()
    answer(player, '{"Statistics":{"Playtime":4000,"MapsPlayed":9}}')
    Engine.advance(10)
    equal(has(player, 'Veteran'), true, 'Veteran at first')
    Engine.command(nil, 'unassign-role', player.name..' Veteran')
    Engine.advance(3700)
    equal(has(player, 'Veteran'), false, 'Veteran a minute after it was removed')
    equal(has(player, 'Regular'), true, 'Regular a minute after Veteran was removed')
    Engine.command(nil, 'unassign-role', player.name..' Regular')
    Engine.command(nil, 'assign-role', player.name..' Veteran')
    Engine.command(nil, 'unassign-role', player.name..' Veteran')
    Engine.advance(3700)
    equal(has(player, 'Regular') or has(player, 'Veteran'), false, 'either after both were removed')
    Engine.command(nil, 'assign-role', player.name..' Regular')
    Engine.command(nil, 'assign-role', player.name..' Veteran')
    Engine.advance(3700)
    equal(has(player, 'Regular') and has(player, 'Veteran'), true, 'both after they were assigned again')

    local regular = new_player()
    Engine.command(nil, 'unassign-role', regular.name..' Regular')
    answer(regular, '{"Statistics":{"Playtime":4000,"MapsPlayed":9}}')
    Engine.advance(10)
    equal(has(regular, 'Veteran'), false, 'Veteran without Regular')
end)

test('a tag chosen before the data loads is kept', function()
    local player = new_player()
    Engine.command(player, 'tag-clear')
    Engine.command(player, 'tag', 'new')
    answer(player, '{"Settings":{"Tag":"old"}}')
    equal(player.tag, '- new', 'tag')
    local cleared = new_player()
    Engine.command(cleared, 'tag', 'new')
    Engine.command(cleared, 'tag-clear')
    answer(cleared, '{"Settings":{"Tag":"old"}}')
    equal(cleared.tag, '', 'cleared tag')
end)

test('a tag that names a role follows the role', function()
    local player = new_player()
    answer(player, '{"Settings":{"Tag":"Veteran"},"Statistics":{"Playtime":4000,"MapsPlayed":9}}')
    Engine.advance(10)
    equal(player.tag, '- Veteran', 'tag once the role came with the data')
    Jail.jail_player(player, 'Someone')
    equal(player.tag, '', 'tag in jail')
    Jail.unjail_player(player, 'Someone')
    equal(player.tag, '- Veteran', 'tag after jail')
    Roles.unassign_player(player, 'Veteran')
    equal(player.tag, '', 'tag without the role')
end)

test('a saved panel opens when the role for it comes with the data, not with a later promotion', function()
    local function is_open(player)
        local element = panel(player, 'modules/gui/surveillance')
        return element and element.visible or false
    end
    local saved = '"Settings":{"ToolbarState":[[],[],["surveillance"],true]}'
    local veteran, guest = new_player(), new_player()
    answer(veteran, '{'..saved..',"Statistics":{"Playtime":4000,"MapsPlayed":9}}')
    answer(guest, '{'..saved..'}')
    equal(is_open(veteran), false, 'panel before the role')
    Engine.advance(10)
    equal(is_open(veteran), true, 'panel after the role')
    Engine.advance(400)
    Roles.assign_player(guest, 'Veteran')
    equal(is_open(guest), false, 'panel after a later promotion')
end)

test('a jail by staff carries over to the next map, an automatic one does not', function()
    local function in_jail(player) return Roles.player_has_role(player, 'Jail') end
    --- The data the scenario saved last for a player
    local function saved(player)
        local prefix, rtn = 'save PlayerData '..player.name..' ', nil
        for _, line in ipairs(Engine.files) do
            if line.text:sub(1, #prefix) == prefix then rtn = line.text:sub(#prefix + 1) end
        end
        return rtn
    end
    --- A player who joins a map they have never been on, with the data of another
    local function next_map(json)
        local player = new_player()
        answer(player, json)
        Engine.advance(10)
        return player
    end

    local griefer = new_player()
    answer(griefer, '{"DataSavingPreference":"Required","Statistics":{"Playtime":4000,"MapsPlayed":9}}')
    Engine.advance(10)
    Engine.command(nil, 'jail', griefer.name..' took the "reactor"')
    local json = saved(griefer)
    equal(helpers.json_to_table(json).Required.Jail.reason, 'took the "reactor"', 'saved reason')
    local again = next_map(json)
    equal(in_jail(again), true, 'jail on the next map')
    equal(again.permission_group.name, 'Restricted', 'group on the next map')
    Engine.leave(again)
    equal(helpers.json_to_table(saved(again)).Required.Jail.reason, 'took the "reactor"', 'reason saved on the next map')

    Engine.join(again)
    answer(again, json)
    Engine.command(nil, 'unjail', again.name)
    Engine.advance(10)
    equal(in_jail(again), false, 'jail after an unjail')
    equal(in_jail(next_map(saved(again))), false, 'jail on the map after an unjail')

    local automatic = new_player()
    answer(automatic)
    Jail.jail_player(automatic, '<reports>', 'reported too many times')
    Engine.leave(automatic)
    equal(in_jail(next_map(saved(automatic))), false, 'automatic jail on the next map')
end)

test('a jail or unjail while the data is not loaded is saved when it loads', function()
    local function in_jail(player) return Roles.player_has_role(player, 'Jail') end
    local function stored(player)
        local required = PlayerData.All:get(player, {}).Required
        return required and required.Jail ~= nil or false
    end
    local jailed = new_player()
    Engine.leave(jailed)
    Engine.command(nil, 'jail', jailed.name..' test')
    Engine.join(jailed)
    Engine.advance(400) -- the data fails to load at first
    answer(jailed)
    equal(stored(jailed), true, 'jail')

    local free = new_player()
    answer(free, '{"Required":{"Jail":{"by":"Someone","reason":"test"}}}')
    Engine.advance(10)
    Engine.leave(free)
    Engine.command(nil, 'unjail', free.name)
    Engine.join(free)
    answer(free, '{"Required":{"Jail":{"by":"Someone","reason":"test"}}}')
    Engine.advance(10)
    equal(stored(free) or in_jail(free), false, 'jail after an unjail while offline')

    local odd = new_player()
    answer(odd, '{"Required":{"Jail":{"by":5}}}')
    Engine.advance(10)
    equal(in_jail(odd), true, 'jail with a damaged entry')
end)

test('BUG-018, BUG-019: the player data panel shows real values as soon as it opens', function()
    local player = new_player('Moderator')
    answer(player, '{"Statistics":{"Playtime":120,"MachinesBuilt":10,"MachinesRemoved":0}}')
    local container = open(player, 'modules/gui/playerdata').container
    local dropdown
    for _, element in ipairs(Engine.elements(container)) do
        if element.type == 'drop-down' then dropdown = element end
    end
    for index, name in ipairs(dropdown.items) do
        if name == player.name then Engine.select(dropdown, index) end
    end
    local values = container.pd_st_2.disp.table
    equal(values.BuildRatio.caption[2], '10.00', 'build ratio')
    local toggle = select(2, panel(player, 'modules/gui/playerdata')).toolbar_button
    Engine.click(Gui.get_top_element(player, toggle))
    PlayerData.Statistics.MachinesBuilt:set(player, 20)
    Engine.click(Gui.get_top_element(player, toggle))
    equal(values.BuildRatio.caption[2], '20.00', 'build ratio after opening the panel again')
end)

test('BUG-020: a player whose role allows no toolbar button gets a gui', function()
    local authenticators = {}
    for _, define in ipairs(Gui.top_elements) do
        authenticators[define], define.authenticator = define.authenticator, function() return false end
    end
    local player = new_player()
    for define, authenticator in pairs(authenticators) do define.authenticator = authenticator end
    Gui.update_top_flow(player)
    equal(Gui.get_left_flow(player).gui_core_buttons ~= nil, true, 'core buttons')
    equal(panel(player, 'player-list') ~= nil, true, 'player list once it is allowed')
end)

test('BUG-021: the toolbar menu can be opened after a role change with no favourites', function()
    local player = new_player()
    answer(player)
    for _, element in ipairs(Engine.elements(panel(player, 'toolbar'))) do
        if element.type == 'checkbox' and element.state then Engine.set_checked(element, false) end
    end
    Roles.assign_player(player, 'Regular')
    Engine.advance(10)
    local button = Gui.get_left_flow(player).gui_core_buttons[Gui.core_defines.show_top_flow.name]
    equal(button.visible, true, 'the button that opens the menu')
end)

test('the player lists keep their selection when players join and leave', function()
    local before = { new_player(), new_player() }
    local player, other = new_player('Moderator'), new_player()
    answer(player)
    local function dropdown(file, name)
        for _, element in ipairs(Engine.elements(panel(player, file))) do
            if element.type == 'drop-down' and table.array_contains(element.items, name) then return element end
        end
    end
    for index_before, file in ipairs{ 'modules/gui/surveillance', 'modules/gui/playerdata' } do
        local list = dropdown(file, other.name)
        for index, name in ipairs(list.items) do
            if name == other.name then Engine.select(list, index) end
        end
        Engine.leave(before[index_before]) -- moves the names after it up
        equal(list.get_item(list.selected_index), other.name, 'selection in '..file)
    end
    Engine.leave(other)
    equal(dropdown('modules/gui/surveillance', player.name).selected_index, 0, 'selection after they left')
end)

test('BUG-015: /remove-biters clears the surface the player stands on, not the one they look at', function()
    local player = new_player('Administrator')
    player.admin = true
    local searched
    local function surface(name)
        return { name = name, map_gen_settings = {}, find_entities_filtered = function() searched = name return {} end }
    end
    player.surface, player.physical_surface = surface('viewed'), surface('standing')
    Engine.command(player, 'remove-biters')
    equal(searched, 'standing', 'surface')
end)

test('BUG-022: the saved layout opens panels but does not close any', function()
    local player = new_player('Moderator')
    answer(player)
    equal(panel(player, 'modules/gui/playerdata').visible, false, 'player data panel at first')
    open(player, 'modules/gui/playerdata')
    for _, element in ipairs(Engine.elements(panel(player, 'modules/gui/toolbar'))) do
        if element.type == 'checkbox' then Engine.set_checked(element, false) break end -- only a changed layout is saved
    end
    Engine.files = {}
    Engine.leave(player)
    local saved
    for _, line in ipairs(Engine.files) do saved = line.text:match('^save PlayerData '..player.name..' (.+)\n$') or saved end
    Engine.join(player)
    local _, define = panel(player, 'modules/gui/playerdata')
    Gui.toggle_left_element(player, define, false)
    equal(open(player, 'surveillance').visible, true, 'camera panel, opened before the data arrives')
    answer(player, saved)
    equal(panel(player, 'surveillance').visible, true, 'camera panel after the data arrived')
    equal(panel(player, 'modules/gui/playerdata').visible, true, 'saved panel')
end)

test('RT-003: the log lines of one tick are written at once', function()
    local player = new_player()
    Engine.files = {}
    for x = 1, 3 do
        Engine.raise(defines.events.on_built_entity, { player_index = player.index, entity = {
            valid = true, name = 'stone-wall', type = 'wall', surface = game.surfaces.nauvis, position = { x = x, y = 0 }, direction = 0,
            orientation = 0,
        } })
    end
    Engine.advance(2)
    equal(#Engine.files, 1, 'writes')
    equal(Engine.files[1].file, 'log/decon.log', 'file')
    equal(select(2, Engine.files[1].text:gsub('[^\n]*,built_entity,nauvis,stone%-wall,%d,0,0,0\n', '')), 3, 'lines')
end)

--- An entity that can be hit, mined or marked
local function entity(kind, fields)
    fields = fields or {}
    fields.name, fields.type, fields.valid = fields.name or kind, kind, true
    fields.force = fields.force or { name = 'enemy', valid = true }
    fields.surface, fields.position = game.surfaces.nauvis, fields.position or { x = 0, y = 0 }
    fields.surface_index = 1
    fields.health, fields.get_health_ratio, fields.get_radius = 50, function() return 0.5 end, function() return 1 end
    fields.to_be_deconstructed = fields.to_be_deconstructed or function() return false end
    return fields
end
local function hit(target, cause, amount)
    Engine.raise(defines.events.on_entity_damaged, {
        entity = target, cause = cause, final_damage_amount = amount, original_damage_amount = amount,
    })
end

test('RT-004: damage by and to players is counted and shown, other damage is not', function()
    local player, popups = new_player(), 0
    answer(player)
    player.create_local_flying_text = function() popups = popups + 1 end
    hit(entity('unit'), player.character, 10.7)
    equal(PlayerData.Statistics:get(player).DamageDealt, 10, 'damage dealt')
    equal(popups, 1, 'popups')
    Engine.advance(60)
    hit(player.character, entity('unit'), 5)
    equal(popups, 2, 'popups after being hit')
    Engine.advance(60)
    hit(entity('unit'), entity('ammo-turret'), 5)
    hit(entity('unit'), nil, 5)
    hit(entity('wall'), player.character, 5)
    equal(popups, 2, 'popups after damage without a player')
    equal(PlayerData.Statistics:get(player).DamageDealt, 10, 'damage dealt after that')
end)

test('RT-006: a player gets one damage popup every 10 ticks', function()
    local player, popups = new_player(), 0
    player.create_local_flying_text = function() popups = popups + 1 end
    for _ = 1, 30 do
        hit(entity('unit'), player.character, 1)
        hit(player.character, entity('unit'), 1)
        Engine.advance(1)
    end
    equal(popups, 6, 'popups in 30 ticks, of damage and of health')
end)

--- The names in a player's player list from top to bottom, and the table it is in
local function listed(player)
    local names, list = {}, panel(player, 'modules/gui/player-list').container.scroll.table
    for index, element in ipairs(list.children) do
        local kinds = { 'player%-name%-', 'player%-location%-', 'player%-time%-' }
        equal(element.name:find(kinds[(index - 1) % 3 + 1]) ~= nil, true, 'column of '..element.name)
        if index % 3 == 1 then table.insert(names, element.caption) end
    end
    return names, list
end

test('RT-007: the player list only redraws the rows that changed', function()
    for _, player in ipairs{ table.unpack(game.connected_players) } do Engine.leave(player) end
    local a, b, c = new_player('Moderator'), new_player(), new_player('Regular')
    equal(table.concat(listed(a), ' '), a.name..' '..c.name..' '..b.name, 'by role')
    local _, list = listed(a)
    local kept = list['player-name-'..c.index]
    local moved = list['player-name-'..b.index]
    Roles.assign_player(b, 'Supporter')
    Engine.advance(10)
    equal(table.concat(listed(a), ' '), a.name..' '..b.name..' '..c.name, 'after a promotion')
    equal(kept.valid, true, 'the row of somebody else')
    equal(moved.valid, false, 'the old row')
    Engine.leave(c)
    equal(table.concat(listed(a), ' '), a.name..' '..b.name, 'after somebody left')

    open(a, 'modules/gui/player-list') -- closes it, it is open by default
    Engine.join(c)
    Engine.advance(2)
    equal(#listed(a), 2, 'rows in a closed list')
    open(a, 'modules/gui/player-list')
    equal(table.concat(listed(a), ' '), a.name..' '..b.name..' '..c.name, 'once it is opened')
    equal(table.concat(listed(c), ' '), a.name..' '..b.name..' '..c.name, 'the list of who joined')
end)

test('RT-011: the player list of somebody who left is empty', function()
    local player = new_player()
    equal(#listed(player) > 0, true, 'rows while playing')
    Engine.leave(player)
    equal(#listed(player), 0, 'rows after leaving')
    Engine.join(player)
    Engine.advance(2)
    equal(#listed(player), #game.connected_players, 'rows after returning')
end)

test('TB-021: only those who may use the cameras see where somebody is looking, and never where staff look', function()
    local staff, veteran, guest = new_player('Moderator'), new_player('Veteran'), new_player()
    for _, player in ipairs{ staff, veteran, guest } do player.position = { x = 100, y = 100 } end -- looking away
    local function shown(player, target)
        local x
        player.set_controller = function(options) x = options.position.x end
        Engine.click(select(2, listed(player))['player-name-'..target.index], defines.mouse_button_type.right)
        return x == 100 and 'view' or 'body'
    end
    equal(shown(guest, veteran), 'body', 'a Guest')
    equal(shown(veteran, guest), 'view', 'a Veteran')
    equal(shown(veteran, staff), 'body', 'a Veteran looking for staff')
    equal(shown(staff, staff), 'view', 'staff')
end)

test('TB-022: only a Veteran and above see when somebody last moved', function()
    local veteran, guest = new_player('Veteran'), new_player()
    local function tooltip(viewer) return select(2, listed(viewer))['player-time-'..guest.index].label.tooltip[1] end
    for _, when in ipairs{ 'at first', 'after an update' } do
        equal(tooltip(veteran), 'player-list.afk-time', 'a Veteran '..when)
        equal(tooltip(guest), 'player-list.map-time', 'a Guest '..when)
        Engine.advance(1800)
    end
end)

test('RT-008: an open camera follows its player, a closed one does not', function()
    for _, player in ipairs{ table.unpack(game.connected_players) } do Engine.leave(player) end
    local viewer = new_player('Moderator')
    local target = new_player()
    local camera = open(viewer, 'modules/gui/surveillance').container.scroll.cctv_st_1
    local dropdowns = {}
    for _, element in ipairs(Engine.elements(camera)) do
        if element.type == 'drop-down' then table.insert(dropdowns, element) end
    end
    Engine.select(dropdowns[1], 2) -- the target
    Engine.select(dropdowns[2], 1) -- enabled
    local function follows(x)
        target.physical_position = { x = x, y = 0 }
        Engine.advance(1)
        return camera.cctv_display.position.x == x
    end
    equal(follows(5), true, 'open')
    open(viewer, 'modules/gui/surveillance') -- closes it
    equal(follows(6), false, 'closed')
    open(viewer, 'modules/gui/surveillance')
    Engine.leave(viewer)
    equal(follows(7), false, 'after leaving')
    Engine.join(viewer)
    equal(follows(8), true, 'after returning')
    Engine.leave(target)
    Engine.advance(1)
    equal(camera.cctv_display.position.x, 0, 'position without a player')
    Roles.unassign_player(viewer, 'Moderator')
    Engine.advance(5)
    equal(panel(viewer, 'modules/gui/surveillance'), false, 'the panel without the role')
end)

test('RT-009: /remove-biters removes everything over the next ticks, spawners first', function()
    local enemies, destroyed = {}, {}
    for index = 1, 250 do
        enemies[index] = entity(index % 50 == 0 and 'unit-spawner' or 'unit', {
            destroy = function() table.insert(destroyed, enemies[index].type) return true end
        })
    end
    local find = game.surfaces.nauvis.find_entities_filtered
    game.surfaces.nauvis.find_entities_filtered = function() return enemies end
    Engine.command(nil, 'remove-biters', 'nauvis')
    game.surfaces.nauvis.find_entities_filtered = find
    equal(#destroyed, 0, 'removed by the command itself')
    Engine.advance(1)
    equal(#destroyed, 100, 'removed in one tick')
    equal(table.concat(destroyed, ' ', 1, 6), ('unit-spawner '):rep(5)..'unit', 'order')
    Engine.advance(5)
    equal(#destroyed, 250, 'removed in the end')
end)

test('RT-001: /interface can use the modules but not assign to them', function()
    local staff = new_player('Administrator')
    staff.admin = true
    local function run(code)
        local first = #staff.printed + 1
        Engine.command(staff, 'interface', code)
        return helpers.table_to_json{ table.unpack(staff.printed, first) }
    end
    equal(run('return Roles.get_role_by_name("Guest").name'):find('Guest') ~= nil, true, 'reading')
    equal(run('Roles.assign_player = nil'):find('would not be saved') ~= nil, true, 'assigning')
    equal(type(Roles.assign_player), 'function', 'the module')
end)

test('Guests can start research while only Guests are online', function()
    for _, player in ipairs{ table.unpack(game.connected_players) } do Engine.leave(player) end
    local function allowed() return game.permissions.get_group('Guest').allows_action(defines.input_action.start_research) end
    new_player()
    equal(allowed(), true, 'with only a Guest')
    local regular = new_player('Regular')
    equal(allowed(), false, 'with a Regular')
    Jail.jail_player(regular, 'Someone')
    equal(allowed(), true, 'with the Regular in jail')
    Jail.unjail_player(regular, 'Someone')
    equal(allowed(), false, 'with the Regular released')
    Engine.leave(regular)
    equal(allowed(), true, 'after the Regular left')
end)

test('TB-001: a Guest can not have machines removed or replaced by robots', function()
    local guest, regular = new_player(), new_player('Regular')
    local function stays_marked(player, fields)
        local marked = true
        fields.cancel_deconstruction = function() marked = false end
        local target = entity('assembling-machine', fields)
        Engine.raise(defines.events.on_marked_for_deconstruction, { player_index = player.index, entity = target })
        return marked
    end
    equal(stays_marked(guest, { force = guest.force, last_user = regular }), false, 'a machine of somebody else')
    equal(stays_marked(guest, { force = guest.force, last_user = guest }), true, 'their own machine')
    equal(stays_marked(guest, {}), true, 'something that is not of the force, such as a tree')
    equal(stays_marked(regular, { force = guest.force, last_user = guest }), true, 'an order of a Regular')
    local denied = {}
    for _, action in ipairs(Engine.denied_actions('Guest')) do denied[action] = true end
    equal(denied.upgrade, true, 'the upgrade planner is denied')
end)

test('TB-006: an action Factorio adds is denied to Guests and named by the check', function()
    local Groups = require 'expcore.permission_groups'
    local guest, regular = Groups.get_group_by_name('Guest'), Groups.get_group_by_name('Standard')
    equal(#guest:unlisted_actions(), 0, 'actions that are not listed')
    local action = defines.input_action.action_of_a_later_version -- the stub makes it up
    equal(guest:is_allowed(action), false, 'a Guest')
    equal(regular:is_allowed(action), true, 'a Regular')
    equal(guest:unlisted_actions()[1], 'action_of_a_later_version', 'the action that is not listed')
    defines.input_action.action_of_a_later_version = nil
end)

test('the shortcuts for planners, blueprints and wires work for everybody but the jailed', function()
    local Groups = require 'expcore.permission_groups'
    for _, name in ipairs{'Admin', 'Trusted', 'Standard', 'Guest', 'Default'} do
        equal(Groups.get_group_by_name(name):is_allowed('spawn_item'), true, name)
    end
    equal(Groups.get_group_by_name('Restricted'):is_allowed('spawn_item'), false, 'Restricted')
    equal(Groups.get_group_by_name('Trusted'):is_allowed('deconstruct'), true, 'deconstruct for Veterans')
    equal(Groups.get_group_by_name('Guest'):is_allowed('deconstruct'), false, 'deconstruct for Guests')
end)

test('TB-008: a player is never in a group that allows more than their role', function()
    equal(table.concat(Engine.denied_actions('Default'), ' '), table.concat(Engine.denied_actions('Guest'), ' '), 'the first group')
    local player = Engine.new_player('Fresh')
    Engine.join(player)
    equal(player.permission_group.name, 'Guest', 'group in the tick they join')
    Jail.jail_player(player, 'Someone')
    equal(player.permission_group.name, 'Restricted', 'group in the tick they are jailed')
end)

test('TB-009: jail cancels what the player marked for robots', function()
    local player, areas, upgrades = new_player('Regular'), {}, 0
    local nauvis = game.surfaces.nauvis
    local cancel, find = nauvis.cancel_deconstruct_area, nauvis.find_entities_filtered
    nauvis.cancel_deconstruct_area = function(options) table.insert(areas, options.area) end
    nauvis.find_entities_filtered = function(filter)
        return filter.to_be_upgraded and { { cancel_upgrade = function() upgrades = upgrades + 1 end } } or {}
    end
    local function mark(name, x, y)
        Engine.raise(defines.events[name], { player_index = player.index, entity = entity('wall', { position = { x = x, y = y } }) })
    end
    mark('on_marked_for_deconstruction', 0, 0) -- long ago
    Engine.advance(31*3600)
    for x = 1, 5 do mark('on_marked_for_deconstruction', x, -x) end
    mark('on_marked_for_upgrade', 9, 9)
    Jail.jail_player(player, 'Someone')
    equal(#areas, 1, 'areas')
    equal(table.concat({ areas[1][1][1], areas[1][1][2], areas[1][2][1], areas[1][2][2] }, ' '), '0.9 -5.1 5.1 -0.9', 'the area')
    equal(upgrades, 1, 'upgrades')
    nauvis.cancel_deconstruct_area, nauvis.find_entities_filtered = cancel, find
end)

test('TB-011: only those who can act on a report see its reason', function()
    for _, player in ipairs{ table.unpack(game.connected_players) } do Engine.leave(player) end
    local staff, supporter, guest, target = new_player('Moderator'), new_player('Supporter'), new_player(), new_player()
    local other = new_player()
    staff.admin = true
    local function last(player) return player.printed[#player.printed] end
    Engine.command(guest, 'report', target.name..' stole my iron')
    equal(last(staff)[1], 'expcom-report.admin', 'staff')
    equal(last(supporter)[1], 'expcom-report.non-admin', 'a Supporter')
    equal(last(other)[1], 'expcom-report.filed', 'a Guest')
    equal(helpers.table_to_json(last(other)):find('iron'), nil, 'the reason for a Guest')

    local Reports = require 'modules.control.reports'
    Engine.command(guest, 'report', other.name..' too')
    equal(Reports.count_reports(other), 0, 'a second report at once')
    Engine.advance(3600)
    Engine.leave(other)
    other.last_online = game.tick - 11*3600
    Engine.command(guest, 'report', other.name..' too')
    equal(Reports.count_reports(other), 0, 'a report on somebody who left long ago')
    other.last_online = game.tick - 3600
    Engine.command(guest, 'report', other.name..' too')
    equal(Reports.count_reports(other), 1, 'a report on somebody who just left')
end)

test('TB-012: a muted player can not talk through commands, and no command shows chat tags', function()
    local player = new_player('Regular')
    local function says(command)
        local before = #Engine.printed
        Engine.command(player, command, 'hello [color=red]there[/color]')
        return Engine.printed[before + 1]
    end
    equal(says('me'), '* '..player.name..' hello there *', '/me')
    equal(says('rainbow') ~= nil, true, '/rainbow')
    Engine.raise(defines.events.on_player_muted, { player_index = player.index })
    equal(says('me'), nil, '/me while muted')
    equal(says('rainbow'), nil, '/rainbow while muted')
    Engine.raise(defines.events.on_player_unmuted, { player_index = player.index })
    equal(says('me') ~= nil, true, '/me after an unmute')
end)

test('TB-013: a tag can not name a role the player does not have', function()
    local guest, supporter, staff = new_player(), new_player('Supporter'), new_player('Moderator')
    local function tag_after(player, tag)
        Engine.command(player, 'tag-clear')
        Engine.command(player, 'tag', tag)
        return player.tag
    end
    for _, tag in ipairs{ 'Moderator', 'server ADMIN', 'a.d.m.i.n', 'mod', 'Staff', 'Veteran' } do
        equal(tag_after(guest, tag), '', 'a Guest as '..tag)
        equal(tag_after(staff, tag), '- '..tag, 'staff as '..tag)
    end
    equal(tag_after(guest, 'modular base'), '- modular base', 'another word')
    equal(tag_after(supporter, 'Supporter'), '- Supporter', 'a Supporter')
    equal(tag_after(supporter, 'Mod'), '', 'a Supporter as Mod')
    local returning = new_player()
    answer(returning, '{"Settings":{"Tag":"Moderator"}}')
    equal(returning.tag, '', 'a saved tag')
end)

test('TB-015: two Regulars who are online jail the player they report, others do not', function()
    local Reports = require 'modules.control.reports'
    local function jailed_by(target, ...)
        for _, reporter in ipairs{ ... } do Reports.report_player(target, reporter.name, 'test') end
        return Roles.player_has_role(target, 'Jail')
    end
    local a, b, guest_a, guest_b = new_player('Regular'), new_player('Veteran'), new_player(), new_player()
    guest_a.online_time, guest_b.online_time = 10*216000, 10*216000
    equal(jailed_by(new_player(), guest_a, guest_b, a), false, 'two Guests and a Regular')
    equal(jailed_by(new_player('Regular'), a, b), true, 'two Regulars')
    equal(jailed_by(new_player('Supporter'), a, b), false, 'a Supporter')
    local gone = new_player()
    Engine.leave(gone)
    equal(jailed_by(gone, a, b), false, 'somebody who is offline')
    Engine.leave(b)
    equal(jailed_by(new_player(), b, a), false, 'a reporter who is offline')
    Engine.join(b)
    Jail.jail_player(b, 'Someone')
    equal(jailed_by(new_player(), b, a), false, 'a reporter in jail')
end)

local next_unit = 0
--- A protected entity of the player's force, built by one player and last changed by another
local function built(kind, builder, last_user)
    next_unit = next_unit + 1
    local target = entity(kind, { name = kind == 'reactor' and 'nuclear-reactor' or kind, unit_number = next_unit,
        force = game.forces.player, last_user = builder })
    if builder then Engine.raise(defines.events.on_built_entity, { player_index = builder.index, entity = target }) end
    target.last_user = last_user or builder
    return target
end
local function remove(player, target)
    Engine.raise(defines.events.on_player_mined_entity, { player_index = player.index, entity = target })
    Engine.raise(defines.events.on_object_destroyed, { type = defines.target_type.entity, useful_id = target.unit_number })
end
--- How many entities a player can remove before they are in jail, up to 50
local function removals_until_jail(player, make, remove_one)
    for count = 1, 50 do
        (remove_one or remove)(player, make())
        if Roles.player_has_role(player, 'Jail') then return count end
    end
end

test('TB-019: a protected entity belongs to who built it, not to who changed it last', function()
    local owner, guest = new_player('Regular'), new_player()
    equal(removals_until_jail(guest, function() return built('boiler', guest, owner) end), nil, 'their own')
    equal(removals_until_jail(guest, function() return built('boiler') end), nil, 'those of nobody')
    equal(removals_until_jail(guest, function() return built('boiler', owner, guest) end) ~= nil, true, 'those of others')
end)

test('TB-016: destroying a protected entity counts like removing it', function()
    local owner = new_player('Regular')
    local function of_owner() return built('boiler', owner) end
    local function die(cause_of)
        return function(player, target)
            Engine.raise(defines.events.on_entity_died, { entity = target, cause = cause_of(player) })
        end
    end
    local by_hand = removals_until_jail(new_player(), of_owner)
    local function grenade(player) return player.character end
    local function tank(player) return entity('car', { get_driver = function() return player.character end }) end
    equal(removals_until_jail(new_player(), of_owner, die(grenade)), by_hand, 'with a grenade')
    equal(removals_until_jail(new_player(), of_owner, die(tank)), by_hand, 'with a tank')
    equal(removals_until_jail(new_player(), of_owner, die(function() return entity('unit') end)), nil, 'by a biter')
    equal(removals_until_jail(new_player(), of_owner, die(function() end)), nil, 'by nobody')
end)

test('TB-020: the ninth boiler or the first reactor leads to jail, old strikes are forgotten', function()
    local owner = new_player('Regular')
    local function boiler() return built('boiler', owner) end
    equal(removals_until_jail(new_player(), boiler), 9, 'boilers')
    equal(removals_until_jail(new_player(), function() return built('reactor', owner) end), 1, 'nuclear reactors')
    equal(removals_until_jail(new_player(), function() return built('rocket-silo', owner) end), 1, 'rocket silos')
    local player = new_player()
    for _ = 1, 8 do remove(player, boiler()) end
    game.tick = game.tick + 25*216000
    Engine.advance(18000 - game.tick % 18000) -- protection.lua forgets old removals every 5 minutes
    equal(removals_until_jail(player, boiler), 9, 'boilers after a day')
end)

test('TB-017: only active time on the map leads to Regular and Veteran', function()
    local active, idle = new_player(), new_player()
    idle.afk_time, idle.online_time = 6*3600, 20*216000
    local function has(player, role) return Roles.player_has_role(player, role) end
    game.tick = game.tick - game.tick % 3600
    local function play(minutes)
        for _ = 1, minutes do
            game.tick = game.tick + 3599
            Engine.advance(1)
        end
    end
    play(179)
    equal(has(active, 'Regular'), false, 'Regular before 3 hours')
    play(2)
    equal(has(active, 'Regular'), true, 'Regular after 3 hours')
    equal(has(active, 'Veteran'), false, 'Veteran after 3 hours')
    play(420)
    equal(has(active, 'Veteran'), true, 'Veteran after 10 hours')
    equal(has(idle, 'Regular'), false, 'Regular for being idle')
end)

test('TB-018: areas are logged for everyone but staff, single entities also not for a Veteran', function()
    local function lines(player)
        Engine.advance(2)
        Engine.files = {}
        Engine.raise(defines.events.on_built_entity, { player_index = player.index, entity = entity('wall', { direction = 0, orientation = 0 }) })
        Engine.raise(defines.events.on_player_deconstructed_area, {
            player_index = player.index, surface = game.surfaces.nauvis, alt = false,
            area = { left_top = { x = 0, y = 0 }, right_bottom = { x = 1, y = 1 } },
        })
        Engine.advance(1)
        local text = Engine.files[1] and Engine.files[1].text or ''
        return (text:find('built_entity') and 'entity ' or '')..(text:find('decon_area') and 'area' or '')
    end
    equal(lines(new_player('Regular')), 'entity area', 'a Regular')
    equal(lines(new_player('Veteran')), 'area', 'a Veteran')
    equal(lines(new_player('Supporter')), 'area', 'a Supporter')
    equal(lines(new_player('Moderator')), '', 'a Moderator')
end)

--- Mark an entity as a player; returns whether the mark stays
local function mark(player, target)
    local marked = true
    target.to_be_deconstructed = function() return marked end
    target.cancel_deconstruction = function() marked = false end
    Engine.raise(defines.events.on_marked_for_deconstruction, { player_index = player.index, entity = target })
    return marked
end
local function in_jail(player) return Roles.player_has_role(player, 'Jail') end

test('mining what somebody else marked does not count, marking it does', function()
    local owner, staff = new_player('Regular'), new_player('Moderator')
    local helper = new_player()
    local silo = built('rocket-silo', owner)
    equal(mark(staff, silo), true, 'a mark by staff')
    remove(helper, silo)
    equal(in_jail(helper), false, 'the helper in jail')
    -- changing a setting makes them the last user, so the mark stays, but it is still the silo of the owner
    local sneaky = new_player()
    mark(sneaky, built('rocket-silo', owner, sneaky))
    equal(in_jail(sneaky), true, 'who marked a silo they only changed a setting of')
    local clumsy = new_player()
    equal(mark(clumsy, built('rocket-silo', owner)), false, 'a mark that is taken back')
    equal(in_jail(clumsy), false, 'whose mark was taken back')
end)

test('an entity without a known builder belongs to its last user', function()
    local owner, guest = new_player('Regular'), new_player()
    local function revived(last_user)
        return function() local target = built('boiler') target.last_user = last_user return target end
    end
    equal(removals_until_jail(guest, revived(guest)), nil, 'their own')
    equal(removals_until_jail(guest, revived(owner)), 9, 'those of others')
end)

test('a player reported after they left is jailed when they return', function()
    local Reports = require 'modules.control.reports'
    local a, b, target = new_player('Regular'), new_player('Regular'), new_player()
    Engine.leave(target)
    for _, reporter in ipairs{ a, b } do Reports.report_player(target, reporter.name, 'test') end
    equal(in_jail(target), false, 'in jail while offline')
    Engine.join(target)
    Engine.advance(5)
    equal(in_jail(target), true, 'in jail after returning')
    equal(target.permission_group.name, 'Restricted', 'group')
    Jail.unjail_player(target, 'Someone')
    Engine.leave(target)
    Engine.join(target)
    equal(in_jail(target), false, 'in jail again for the same reports')
end)

test('the camera shows where staff look only to staff', function()
    for _, player in ipairs{ table.unpack(game.connected_players) } do Engine.leave(player) end
    local veteran, staff, regular = new_player('Veteran'), new_player('Moderator'), new_player('Regular')
    for _, player in ipairs{ veteran, staff, regular } do player.position = { x = 100, y = 100 } end -- looking away
    local function shown(viewer, index)
        local container = panel(viewer, 'modules/gui/surveillance')
        if not container.visible then container = open(viewer, 'modules/gui/surveillance') end
        local camera, dropdowns = container.container.scroll.cctv_st_1, {}
        for _, element in ipairs(Engine.elements(camera)) do
            if element.type == 'drop-down' then table.insert(dropdowns, element) end
        end
        Engine.select(dropdowns[1], index)
        Engine.select(dropdowns[2], 1) -- enabled
        Engine.select(dropdowns[3], 4) -- player view
        Engine.advance(1)
        return camera.cctv_display.position.x == 100 and 'view' or 'body'
    end
    equal(shown(veteran, 2), 'body', 'staff for a Veteran')
    equal(shown(veteran, 3), 'view', 'a Regular for a Veteran')
    equal(shown(staff, 2), 'view', 'staff for staff')
end)

test('a muted player can not set a tag or join message', function()
    local player = new_player('Supporter')
    answer(player)
    Engine.raise(defines.events.on_player_muted, { player_index = player.index })
    Engine.command(player, 'tag', 'hello')
    Engine.command(player, 'join-message', 'hello')
    equal(player.tag, '', 'tag while muted')
    equal(PlayerData.Settings:get(player).JoinMessage, nil, 'join message while muted')
    Engine.raise(defines.events.on_player_unmuted, { player_index = player.index })
    Engine.command(player, 'tag', 'hello')
    Engine.command(player, 'join-message', 'hello')
    equal(player.tag, '- hello', 'tag')
    equal(PlayerData.Settings:get(player).JoinMessage, 'hello', 'join message')
end)

test('a Regular is jailed for the silo or reactor of somebody else, a Veteran is not', function()
    local owner = new_player('Regular')
    local function silo() return built('rocket-silo', owner) end
    equal(removals_until_jail(new_player('Regular'), silo), 1, 'silos for a Regular')
    equal(removals_until_jail(new_player('Veteran'), silo), nil, 'silos for a Veteran')
    equal(removals_until_jail(new_player('Regular'), function() return built('boiler', owner) end), nil, 'boilers for a Regular')
    equal(removals_until_jail(owner, silo), nil, 'their own')
    local regular = new_player('Regular')
    equal(mark(regular, silo()), true, 'the mark that leads to jail')
    equal(in_jail(regular), true, 'a Regular who marks a silo')
    equal(mark(regular, built('assembling-machine', owner)), false, 'the rest of the same order')
end)

test('every command answers without an internal error', function()
    local staff, target = new_player('Administrator'), new_player('Regular')
    staff.admin = true
    answer(staff)
    answer(target)
    local parameters = {
        nil, '', target.name, target.name..' some text', 'iron-plate', '5', 'red', 'All', target.name..' '..staff.name,
        target.name..' Veteran', staff.name, 'NoSuchPlayer', 'nauvis',
    }
    for name in pairs(Engine.commands) do
        if name ~= 'interface' then
            Engine.command(staff, name)
            Engine.command(nil, name)
            for index = 1, 13 do
                Engine.command(staff, name, parameters[index])
                Engine.command(nil, name, parameters[index])
                target.character = target.character or staff.character or { health = 1, die = function() end }
                staff.character = staff.character or target.character
                staff.ticks_to_respawn, target.ticks_to_respawn = nil, nil
            end
        end
    end
    Engine.advance(10)
end)

write(string.format('%d passed, %d failed\n', passed, failed))
os.exit(failed == 0 and 0 or 1)
