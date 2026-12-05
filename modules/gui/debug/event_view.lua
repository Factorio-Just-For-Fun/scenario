local Roles = require 'expcore.roles' --- @dep expcore.roles
local Event = require 'utils.event'
local EventCore = require 'utils.event_core'
local table = require 'overrides.table'
local Gui = require 'utils.gui'
local Model = require 'modules.gui.debug.model'

local format = string.format
local insert = table.insert

local events = defines.events

-- Constants
-- How many recent events to keep per event name
local events_to_keep = 10

-- Local vars
-- A debug page (see modules.gui.debug.main_view): name + show
local Public = {
    name = 'Events'
}
-- Maps event id → event name (defined names are the canonical ones)
local name_lookup = {}

-- GUI names (unique so handlers route to this page only)
local checkbox_name = Gui.uid_name()
local filter_name = Gui.uid_name()
local clear_filter_name = Gui.uid_name()

-- Synchronized state, kept in storage.debug_event_view = {enabled = {}, last_events = {}, filter = ''}.
-- It is always read from storage at the point of use (never cached in a module local), so every
-- peer, including clients that joined later, sees the same values. It is created lazily from event
-- handlers every peer runs (it predates named Global.register keys, which would also work now).
local function get_data()
    local tbl = storage.debug_event_view
    if not tbl then
        tbl = {}
        storage.debug_event_view = tbl
    end
    tbl.enabled = tbl.enabled or {}
    tbl.last_events = tbl.last_events or {}
    tbl.filter = tbl.filter or ''
    return tbl
end

-- Local functions
--[[-- Capture one occurrence of an enabled event: keep a short history and print/log it
@tparam table event the raw event table (event.name is cleared before dumping)
]]
local function event_callback(event)
    local id = event.name
    local tbl = storage.debug_event_view
    if not tbl or not tbl.enabled or not tbl.enabled[id] then
        return
    end
    local last_events = get_data().last_events
    local name = name_lookup[id]

    if not last_events[name] then
        last_events[name] = {}
    end

    insert(last_events[name], 1, event)
    -- drop everything beyond the cap (entries are prepended, so the oldest sit at the high
    -- indices; scan the whole table so legacy holes can't leak through `#`)
    for i, _ in pairs(last_events[name]) do
        if type(i) == 'number' and i > events_to_keep then
            last_events[name][i] = nil
        end
    end
    event.name = nil

    local str = format('%s (id = %s): %s', name, id, Model.dump(event))
    -- Only players who may use the debug view see captured events: events such as on_console_chat or
    -- on_console_command carry other players' messages, including whispers
    for _, player in pairs(game.connected_players) do
        if Roles.player_allowed(player, 'command/debug') then
            player.print(str)
        end
    end
    log(str)
end

-- Toggling a checkbox enables/disables capture for that event. The event is subscribed only while
-- capture is on: subscribing to every event all the time made the engine call into Lua for each
-- entity damage, movement and chunk event just to ignore it.
local function on_gui_checked_state_changed(event)
    local element = event.element
    -- the checkbox caption is the event name
    local name = element.caption
    local id = events[name]
    local enabled = get_data().enabled
    -- the frame stays open when a player loses the permission (e.g. jailed), so check it here too
    local player = game.get_player(event.player_index)
    if not Roles.player_allowed(player, 'command/debug') then
        element.state = enabled[id] or false
        return
    end
    local state = element.state and true or false
    element.state = state
    if state then
        enabled[id] = true
        EventCore.add_runtime(id, event_callback)
    else
        enabled[id] = nil
        EventCore.remove_runtime(id, event_callback)
    end
end

-- GUI

-- Create a table with events sorted by their names
local grid_builder = {}
for name, _ in pairs(events) do
    grid_builder[#grid_builder + 1] = name
end

table.sort(grid_builder)

--[[-- (Re)draw one checkbox row per event matching the filter
@tparam LuaGuiElement gui_table the table element to draw into
@tparam string filter substring of the event name to keep ('' = all)
]]
local function redraw_event_table(gui_table, filter)
    local enabled = get_data().enabled
    for _, event_name in pairs(grid_builder) do
        if filter == '' or event_name:find(filter) then
            local index = events[event_name]
            gui_table.add({type = 'flow'}).add {
                name = checkbox_name,
                type = 'checkbox',
                state = enabled[index] or false,
                caption = event_name
            }
        end
    end
end

-- Tree: vertical flow → [ filter row (label + textfield + clear button), scroll pane → checkbox table ]
function Public.show(container)
    local filter = get_data().filter

    local main_frame_flow = container.add({type = 'flow', direction = 'vertical'})

    local filter_flow = main_frame_flow.add({type = 'flow', direction = 'horizontal'})
    filter_flow.add({type = 'label', caption = 'filter'})
    local filter_textfield = filter_flow.add({type = 'textfield', name = filter_name, text = filter})
    local clear_button = filter_flow.add({type = 'button', name = clear_filter_name, caption = 'clear'})

    local scroll_pane = main_frame_flow.add({type = 'scroll-pane'})
    local gui_table = scroll_pane.add({type = 'table', column_count = 3, draw_horizontal_lines = true})

    -- Attach the table to the textfield (it needs it on change) and both to the clear button
    Gui.set_data(filter_textfield, gui_table)
    Gui.set_data(clear_button, {gui_table = gui_table, filter_textfield = filter_textfield})

    redraw_event_table(gui_table, filter)
end

Gui.on_checked_state_changed(checkbox_name, on_gui_checked_state_changed)

-- Typing in the filter: normalize spaces to underscores and re-draw the matching checkboxes
Gui.on_text_changed(
    filter_name,
    function(event)
        local element = event.element
        local gui_table = Gui.get_data(element)

        local filter = element.text:gsub(' ', '_')

        get_data().filter = filter
        element.text = filter

        gui_table.clear()
        redraw_event_table(gui_table, filter)
    end
)

-- Clear the filter and re-draw all checkboxes
Gui.on_click(
    clear_filter_name,
    function(event)
        local element = event.element
        local data = Gui.get_data(element)
        local filter_textfield = data.filter_textfield
        local gui_table = data.gui_table

        filter_textfield.text = ''
        get_data().filter = ''

        gui_table.clear()
        redraw_event_table(gui_table, '')
    end
)

-- Event registers
for name, id in pairs(events) do
    name_lookup[id] = name
end

-- A loading peer subscribes to the events whose capture is on, matching the server
-- (on_load only reads storage; get_data would write to it)
Event.on_load(function()
    local tbl = storage.debug_event_view
    if not tbl or not tbl.enabled then return end
    for id, state in pairs(tbl.enabled) do
        if state then EventCore.add_runtime(id, event_callback) end
    end
end)

return Public
