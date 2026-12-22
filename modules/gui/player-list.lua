--[[-- Gui Module - Player List
    - Adds a player list to show names and play time; also includes action buttons which can preform actions to players
    @gui Player-List
    @alias player_list
]]

local Gui = require 'expcore.gui' --- @dep expcore.gui
local Roles = require 'expcore.roles' --- @dep expcore.roles
local Event = require 'utils.event' --- @dep utils.event
local Global = require 'utils.global' --- @dep utils.global
local PlayerData = require 'expcore.player_data' --- @dep expcore.player_data
local format_time = _C.format_time --- @dep expcore.common

--- Whether a player may see where another is looking, e.g. in the map view, rather than where they stand: takes the
-- permission for the cameras, and only staff can see where staff are looking
local function may_see_view(player, target)
    if not Roles.player_allowed(player, 'gui/surveillance') then return false end
    return Roles.player_has_flag(player, 'report-immune') or not Roles.player_has_flag(target, 'report-immune')
end

--- The tooltip of a time label: since when somebody is idle tells a griefer when nobody is watching, so it is only for
-- those with the permission
local function time_tooltip(list, player_time)
    local viewer = game.players[list.player_index]
    return Roles.player_allowed(viewer, 'gui/player-list/idle-time') and player_time.tooltip or player_time.public_tooltip
end

-- Name, location and time
local column_count = 3

--- One row of the player table: the player's name (coloured, clickable), where they are and their online time;
-- added as the given row, at the end when none is given
-- @element add_player_base
local add_player_base =
Gui.element(function(_, parent, player_data, row)
    local index = row and (row - 1) * column_count + 1
    -- Add the player name (caption doubles as the name used by the click handler)
    local player_name = parent.add{
        type = 'label',
        name = 'player-name-'..player_data.index,
        index = index,
        caption = player_data.name,
        tooltip = {'player-list.open-map', player_data.name, player_data.tag, player_data.role_name}
    }
    player_name.style.padding = {0, 2,0, 0}
    player_name.style.font_color = player_data.chat_color

    -- Add the location icon (planet, space platform or other surface), named in the tooltip
    parent.add{
        type = 'label',
        name = 'player-location-'..player_data.index,
        index = index and index + 1,
        caption = player_data.location_icon,
        tooltip = {'player-list.location', player_data.location}
    }

    -- Add the time played label (in a right-aligned flow)
    local alignment = Gui.alignment(parent, 'player-time-'..player_data.index, nil, nil, index and index + 2)
    local time_label = alignment.add{
        name = 'label',
        type = 'label',
        caption = player_data.caption,
        tooltip = time_tooltip(parent, player_data)
    }
    time_label.style.padding = 0

    return player_name
end)
:on_click(function(_, element, event)
    -- the row label's caption is the player's name, so no element data is needed
    local selected_player_name = element.caption
    local selected_player = game.players[selected_player_name]
    if event.button == defines.mouse_button_type.left or not may_see_view(event.player, selected_player) then
        -- LMB will open the map to the selected player's physical position
        event.player.set_controller{ type = defines.controllers.remote, position = selected_player.physical_position, surface = selected_player.physical_surface }
    else
        -- RMB will open the map to where the selected player is looking
        event.player.set_controller{ type = defines.controllers.remote, position = selected_player.position, surface = selected_player.surface }
    end
end)

--[[-- Remove a player's row elements from the table
@tparam LuaGuiElement parent the table element
@tparam number player_index the player whose row it is
]]
-- Removes the elements that are added as part of the base (rows are named by player index)
local function remove_player_base(parent, player_index)
    Gui.destroy_if_valid(parent['player-name-'..player_index])
    Gui.destroy_if_valid(parent['player-location-'..player_index])
    Gui.destroy_if_valid(parent['player-time-'..player_index])
end

--[[-- Update a row's time label (caption + tooltip) without redrawing the table
@tparam LuaGuiElement parent the table element
@tparam table player_time the {element_name, caption, tooltip} entry from get_player_times
]]
-- Update the time label for a player using there player time data
local function update_player_base(parent, player_time)
    local time_element = parent[player_time.element_name]
    if time_element and time_element.valid then
        -- the time label is the 'label' child of the 'player-time-N' alignment flow
        time_element.label.caption = player_time.caption
        time_element.label.tooltip = time_tooltip(parent, player_time)
    end
end

--- Main player list container for the left flow
-- Tree: outer frame → 'container' frame → 'scroll' pane → 2-column 'table' with one row per online player
-- @element player_list_container
local player_list_container =
Gui.element(function(definition, parent)
    -- Draw the internal container
    local container = Gui.container(parent, definition.name, 200)

    -- Draw the scroll table for the players
    local scroll_table = Gui.scroll_table(container, 184, column_count)

    -- Change the style of the scroll table
    local scroll_table_style = scroll_table.style
    scroll_table_style.padding = {1, 0,1, 2}

    -- Return the exteral container
    return container.parent
end)
:static_name(Gui.unique_static_name)
:add_to_left_flow(true) -- open by default on join

--- Get the table of a player's list, or nil when the list is not drawn or closed: a closed list is not kept up to date,
-- it is redrawn when it is opened
local function get_open_table(player)
    if not Gui.left_flow_loaded(player, player_list_container) then return end
    local frame = Gui.get_left_element(player, player_list_container)
    return frame.visible and frame.container.scroll.table or nil
end

-- defined below, once there is data to draw
local redraw_player_list

--- Button on the top flow used to toggle the player list container
-- @element toggle_player_list
-- the returned button define is registered on the top flow by left_toolbar_button; no local handle needed
Gui.left_toolbar_button('entity/character', {'player-list.main-tooltip'}, player_list_container, function(player)
    return Roles.player_allowed(player, 'gui/player-list')
end)
:on_event(Gui.events.on_toolbar_button_toggled, function(player, _, event)
    if event.state then redraw_player_list(player) end
end)

--[[-- Build the caption (online time) and tooltip (share of total map time online + last moved ago) for a player row
@tparam number online_time ticks the player has been online
@tparam number afk_time ticks since the player last moved
@treturn string the caption
@treturn table the tooltip
@treturn table the tooltip for those who may not see when a player last moved
]]
-- Get caption and tooltip format for a player
local function get_time_formats(online_time, afk_time)
    -- percent of total map time the player was online (game.tick guards against divide-by-zero at map start)
    local tick = game.tick > 0 and game.tick or 1
    local percent = math.round(online_time/tick, 3)*100
    local caption = format_time(online_time)
    local tooltip = {'player-list.afk-time', percent, format_time(afk_time, {minutes=true, long=true})}
    return caption, tooltip, {'player-list.map-time', percent}
end

--[[-- Collect the time label updates for all connected players
@treturn table array of {element_name, caption, tooltip} entries
]]
-- Get the player time to be used to update time label
local function get_player_times()
    local ctn = 0
    local player_times = {}
    for _, player in pairs(game.connected_players) do
        ctn = ctn + 1
        -- Add the player time details to the array
        local caption, tooltip, public_tooltip = get_time_formats(player.online_time, player.afk_time)
        player_times[ctn] = {
            element_name = 'player-time-'..player.index,
            caption = caption,
            tooltip = tooltip,
            public_tooltip = public_tooltip
        }
    end

    return player_times
end

--[[-- Get the online players grouped by their highest role, in the role config's order
@treturn table array of row data {name, index, tag, role_name, chat_color, caption, tooltip}
]]
-- Get a sorted list of all online players
local function get_player_list_order()
    -- Sort all the online players into roles
    local players = {}
    for _, player in pairs(game.connected_players) do
        local highest_role = Roles.get_player_highest_role(player)
        if not players[highest_role.name] then
            players[highest_role.name] = {}
        end
        table.insert(players[highest_role.name], player)
    end

    -- Sort the players from roles into a set order
    local ctn = 0
    local player_list_order = {}
    for _, role_name in pairs(Roles.config.order) do
        if players[role_name] then
            for _, player in pairs(players[role_name]) do
                ctn = ctn + 1
                -- Add the player data to the array
                local caption, tooltip, public_tooltip = get_time_formats(player.online_time, player.afk_time)
                local location_icon, location = _C.surface_location(player.physical_surface)
                player_list_order[ctn] = {
                    location_icon = location_icon,
                    location = location,
                    name = player.name,
                    index = player.index,
                    tag = player.tag,
                    role_name = role_name,
                    chat_color = player.chat_color,
                    caption = caption,
                    tooltip = tooltip,
                    public_tooltip = public_tooltip
                }
            end
        end
    end

    return player_list_order
end

--- Update the play times every 30 seconds (1800 ticks)
Event.on_nth_tick(1800, function()
    local player_times = get_player_times()
    for _, player in pairs(game.connected_players) do
        local list = get_open_table(player)
        if list then
            for _, player_time in pairs(player_times) do
                update_player_base(list, player_time)
            end
        end
    end
end)

--- When a player leaves only remove their entry
Event.add(defines.events.on_player_left_game, function(event)
    for _, player in pairs(game.connected_players) do
        local list = get_open_table(player)
        if list then remove_player_base(list, event.player_index) end
    end

    -- Their own list is drawn again when they return: until then it would only make the save larger
    local player = game.players[event.player_index]
    if Gui.left_flow_loaded(player, player_list_container) then
        Gui.get_left_element(player, player_list_container).container.scroll.table.clear()
    end
end)

--- Redraw the whole list of one player, sorted by role, with fresh times
function redraw_player_list(player)
    local list = get_open_table(player)
    if not list then return end
    list.clear()
    for _, player_data in ipairs(get_player_list_order()) do
        add_player_base(list, player_data)
    end
end

-- The players whose row has to be drawn again, by index, and those among them whose whole list has to be. A join
-- usually raises several role events in the same tick, so they are collected and drawn on the next tick. Kept in
-- storage so a save taken between the two ticks carries them to joining clients.
local pending = { rows = {}, lists = {} }
Global.register(pending, function(tbl)
    pending = tbl
end)

--- Draw the row of a player again in every list: their role (which decides the place), name, tag or colour changed
local function queue_row(player_index)
    pending.rows[player_index] = true
end

Event.add(defines.events.on_tick, function()
    if not next(pending.rows) then return end
    local rows, lists = pending.rows, pending.lists
    pending.rows, pending.lists = {}, {}

    local player_list_order = get_player_list_order()
    for _, player in pairs(game.connected_players) do
        local list = get_open_table(player)
        if list and lists[player.index] then
            redraw_player_list(player)
        elseif list then
            -- take the rows out, then put each back in its place: the other rows are in order already
            for player_index in pairs(rows) do
                remove_player_base(list, player_index)
            end
            for row, player_data in ipairs(player_list_order) do
                if rows[player_data.index] then add_player_base(list, player_data, row) end
            end
        end
    end
end)

-- A player who joins needs a row in every list, and a list of who is here now
Event.add(defines.events.on_player_joined_game, function(event)
    queue_row(event.player_index)
    pending.lists[event.player_index] = true
end)

-- A player moved to another planet or platform: update just their location cell in every list
Event.add(defines.events.on_player_changed_surface, function(event)
    local moved = game.players[event.player_index]
    local icon, location = _C.surface_location(moved.physical_surface)
    for _, player in pairs(game.connected_players) do
        local list = get_open_table(player)
        local cell = list and list['player-location-'..moved.index]
        if cell and cell.valid then
            cell.caption = icon
            cell.tooltip = {'player-list.location', location}
        end
    end
end)

local function queue_event_row(event)
    queue_row(event.player_index)
end
Event.add(Roles.events.on_role_assigned, queue_event_row)
Event.add(Roles.events.on_role_unassigned, queue_event_row)

-- Rows show each player's tag and chat colour, which change outside the events above: listen to the
-- datastores that set them (made by modules/data/tag.lua and player-colours.lua, which load first; looked up
-- rather than combined again, since combine would reset them). The handlers return nothing, so they never
-- change the stored value. A datastore is missing only if its module is not loaded.
local function queue_named_row(player_name)
    local player = game.players[player_name]
    if player then queue_row(player.index) end
end
for _, name in ipairs{'Tag', 'TagColor', 'Colour'} do
    local datastore = PlayerData.Settings.children[name]
    if datastore then
        datastore:on_update(queue_named_row)
        datastore:on_load(queue_named_row)
    end
end