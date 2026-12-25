local Gui = require "expcore.gui" --- @dep expcore.gui
local PlayerData = require 'expcore.player_data' --- @dep expcore.player_data
local Event = require 'utils.event' --- @dep utils.event
local Global = require 'utils.global' --- @dep utils.global
local Roles = require 'expcore.roles' --- @dep expcore.roles

-- Per-player toolbar state: button order, favourites, open panels and top-flow open/closed.
-- Backed by PlayerData, so it is restored on join (on_load) and persisted when the player leaves (on_save)
local ToolbarState = PlayerData.Settings:combine('ToolbarState')
-- Metadata for the data/debug views: summarize the stored state instead of dumping the raw arrays
ToolbarState:set_metadata{
    stringify = function(value)
        local buttons, favourites = 0, 0
        for _, state in ipairs(value) do
            buttons = buttons + 1
            if state.favourite then
                favourites = favourites + 1
            end
        end
        return string.format("Buttons: %d, Favourites: %d", buttons, favourites)
    end
}

-- Square-button style presets for the fake toolbar elements: 22px header buttons, 20px list-item buttons
local button_size = 20
local Styles = {
    header = Gui.sprite_style(22),
    item = Gui.sprite_style(button_size)
}

--[[-- Copy a top-flow button's look (style name and size) onto one of the fake toolbar buttons
@tparam LuaGuiElement src the real top-flow button to copy from
@tparam LuaGuiElement dst the fake toolbar button to restyle
]]
local function copy_style(src, dst)
    dst.style = src.style.name
    dst.style.height = button_size
    dst.style.width = button_size
    dst.style.padding = -2
end

-- Forward-declared upvalues so the handlers below can reference elements that are defined further down this file
local toolbar_container, move_up, move_down, toggle_toolbar

--[[-- Enable each row's move buttons by its place among the rows the player can see,
so the first visible row cannot move up and the last visible row cannot move down
@tparam LuaGuiElement list the toolbar list holding the toolbar_list_item rows
]]
local function update_move_buttons(list)
    local first, last
    for index, item in ipairs(list.children) do
        if item.visible then
            first = first or index
            last = index
        end
    end
    for index, item in ipairs(list.children) do
        item.move[move_up.name].enabled = index ~= first
        item.move[move_down.name].enabled = index ~= last
    end
end

--[[-- Move one toolbar list button up or down by one position, keeping the top flow, the left flows and the datastore in sync
@tparam LuaPlayer player the player whose toolbar is being reordered
@tparam LuaGuiElement item the toolbar_list_item row being moved
@tparam number offset -1 to move up, 1 to move down
]]
local function move_toolbar_button(player, item, offset)
    local old_index = item.get_index_in_parent()
    local list = item.parent
    local children = list.children

    -- Swap with the nearest row the player can see; rows of buttons their role does not allow are
    -- hidden, and swapping with one of those would change nothing on screen
    local new_index = old_index + offset
    while children[new_index] and not children[new_index].visible do
        new_index = new_index + offset
    end
    local other_item = children[new_index]
    if not other_item then return end -- already first or last visible row

    -- Ideally the following would all happen in on_update but this had too much latency
    -- Swap the position in the list
    list.swap_children(old_index, new_index)

    -- Swap the position in the top flow, offset by 1 because index 1 is the core hide button
    local top_flow = Gui.get_top_flow(player)
    top_flow.swap_children(old_index+1, new_index+1)

    -- If both buttons own a left-flow panel, swap those too so the left flow order stays in sync
    local element_define = Gui.defines[item.tags.top_element_uid]
    local other_define = Gui.defines[other_item.tags.top_element_uid]
    -- (skipped when either panel failed to draw for this player, so the move itself still works)
    if element_define.left_flow_element and other_define.left_flow_element
    and Gui.left_flow_loaded(player, element_define.left_flow_element)
    and Gui.left_flow_loaded(player, other_define.left_flow_element) then
        local left_element = Gui.get_left_element(player, element_define.left_flow_element)
        local other_left_element = Gui.get_left_element(player, other_define.left_flow_element)
        local left_index = left_element.get_index_in_parent()
        local other_index = other_left_element.get_index_in_parent()
        left_element.parent.swap_children(left_index, other_index)
    end

    -- The moved rows may now be first or last among the visible rows
    update_move_buttons(list)

    -- Persist the new order (update() mutates the stored table in place, then fires on_update)
    ToolbarState:update(player, function(_, order)
        local tmp = order[old_index]
        order[old_index] = order[new_index]
        order[new_index] = tmp
    end)
end

--[[-- Rebuild the toolbar list to match the persisted state: reorder the rows, sync checkbox/visibility and move-button states
@tparam LuaPlayer player the player whose toolbar menu is being redrawn
]]
local function reorder_toolbar_menu(player)
    local frame = Gui.get_left_element(player, toolbar_container)
    local list = frame.container.scroll.list
    local order = ToolbarState:get(player)

    -- Reorder the buttons
    for index, state in ipairs(order) do
        local element_define = Gui.defines[state.element_uid]

        -- Switch item order: rows are named with the element define's static name
        local item = list[element_define.name]
        list.swap_children(index, item.get_index_in_parent())

        local allowed = Gui.element_allowed(player, element_define)

        -- Update the checkbox state and item visibility, rows are hidden when not allowed
        local toolbar_button = Gui.get_top_element(player, element_define)
        toolbar_button.visible = allowed and state.favourite
        item.checkbox.state = state.favourite
        item.visible = allowed
    end

    -- Update the state of the move buttons, now that every row's visibility is known
    update_move_buttons(list)

    -- Update the state of the toggle button: enabled only when some button is visible, toggled mirrors the top flow
    local button = frame.container.header.alignment[toggle_toolbar.name]
    button.enabled = Gui.top_flow_has_visible_elements(player)
    button.toggled = Gui.get_top_flow(player).parent.visible
end

--- Resets the toolbar to its default state when pressed
-- @element reset_toolbar
local reset_toolbar =
Gui.element {
    type = "sprite-button",
    sprite = "utility/reset",
    style = "shortcut_bar_button_red",
    tooltip = {"toolbar.reset"},
    name = Gui.unique_static_name
}
:style(Gui.sprite_style(Styles.header.width, -1))
:on_click(function(player)
    -- Clear the saved state (falls back to the default state), re-open the top flow, then put the
    -- top flow, the left flow and the list back in the default order
    ToolbarState:set(player, nil)
    Gui.toggle_top_flow(player, true)
    Gui.reorder_top_flow(player)
    Gui.reorder_left_flow(player)
    reorder_toolbar_menu(player)
end)

--- Replaces the default method for opening and closing the toolbar
-- @element toggle_toolbar
toggle_toolbar =
Gui.element {
    type = "sprite-button",
    sprite = "utility/bookmark",
    tooltip = {"toolbar.toggle"},
    style = "tool_button",
    auto_toggle = true,
    name = Gui.unique_static_name
}
:style(Styles.header)
:on_click(function(player, element)
    -- element.toggled is the NEW auto-toggle state after this click, i.e. the desired open state
    Gui.toggle_top_flow(player, element.toggled)
end)

--- Move an element up the list
-- @element move_up
move_up =
Gui.element {
    type = "sprite-button",
    sprite = "utility/speed_up",
    tooltip = {"toolbar.move-up"},
    name = Gui.unique_static_name
}
:style(Styles.item)
:on_click(function(player, element)
    -- the move buttons live in a 'move' sub-flow, so parent.parent is the toolbar_list_item row
    local item = element.parent.parent
    move_toolbar_button(player, item, -1)
end)

--- Move an element down the list
-- @element move_down
move_down =
Gui.element {
    type = "sprite-button",
    sprite = "utility/speed_down",
    tooltip = {"toolbar.move-down"},
    name = Gui.unique_static_name
}
:style(Styles.item)
:on_click(function(player, element)
    -- the move buttons live in a 'move' sub-flow, so parent.parent is the toolbar_list_item row
    local item = element.parent.parent
    move_toolbar_button(player, item, 1)
end)

--- A flow which represents one item in the toolbar list
-- Tree: row frame → [ the element's top-flow button (a fake icon), a checkbox, a 'move' flow with the up/down buttons ]
-- @element toolbar_list_item
local toolbar_list_item =
Gui.element(function(definition, parent, element_define)
    local flow = parent.add {
        type = "frame",
        style = "shortcut_selection_row",
        name = element_define.name,
        tags = {
            top_element_uid = element_define.uid
        }
    }
    flow.style.horizontally_stretchable = true
    flow.style.vertical_align = "center"

    -- Draw the element's top-flow button into the row and copy the real button's style (a fake icon for this list)
    local element = element_define(flow)
    local player = Gui.get_player_from_element(parent)
    local top_element = Gui.get_top_element(player, element_define)
    copy_style(top_element, element)

    -- Add the checkbox that can toggle the visibility of the element on the top flow
    local checkbox = flow.add{
        type = "checkbox",
        name = "checkbox",
        caption = element_define.tooltip or element_define.caption or "None",
        state = top_element.visible or false,
        tags = {
            top_element_name = element_define.name
        }
    }
    -- Bind the checkbox to this define's event handlers (drives on_checked_changed below)
    definition:triggers_events(checkbox)
    checkbox.style.width = 180

    -- Add the buttons used to move the flow up and down
    local move_flow = flow.add{ type = "flow", name = "move" }
    move_flow.style.horizontal_spacing = 0
    move_up(move_flow)
    move_down(move_flow)

    -- Return the row without auto-binding events on it (already bound via triggers_events above)
    return definition:no_events(flow)
end)
:on_checked_changed(function(player, element)
    local top_flow = Gui.get_top_flow(player)
    local top_element = top_flow[element.tags.top_element_name]

    -- Check the player is still allowed this button, the row may be stale after a role change
    local element_define = Gui.defines[element.parent.tags.top_element_uid]
    if not Gui.element_allowed(player, element_define) then
        -- revert the click and hide the stale row
        element.state = not element.state
        element.parent.visible = false
        return
    end

    local had_visible = Gui.top_flow_has_visible_elements(player)
    top_element.visible = element.state

    -- Check if we are on the edge case between 0 and 1 visible elements
    if element.state and not had_visible then
        Gui.toggle_top_flow(player, true)
        -- climb checkbox → row → list → scroll → container frame
        local container = element.parent.parent.parent.parent
        local button = container.header.alignment[toggle_toolbar.name]
        button.toggled = true
        button.enabled = true
    elseif not element.state and not Gui.top_flow_has_visible_elements(player) then
        Gui.toggle_top_flow(player, false)
        -- climb checkbox → row → list → scroll → container frame
        local container = element.parent.parent.parent.parent
        local button = container.header.alignment[toggle_toolbar.name]
        button.toggled = false
        button.enabled = false
    end

    -- Persist the new favourite flag (update() mutates the stored table in place)
    ToolbarState:update(player, function(_, order)
        local index = element.parent.get_index_in_parent()
        order[index].favourite = element.state
    end)
end)

--- Scrollable list of all toolbar buttons
-- Tree: scroll pane → 'list' flow with one toolbar_list_item row per top element
-- @element toolbar_list
local toolbar_list =
Gui.element(function(_, parent)
    -- This is a scroll pane for the list
    local scroll_pane = parent.add {
        name = "scroll",
        type = "scroll-pane",
        direction = "vertical",
        horizontal_scroll_policy = "never",
        vertical_scroll_policy = "auto",
        style = "scroll_pane_under_subheader"
    }
    scroll_pane.style.horizontally_stretchable = true
    scroll_pane.style.padding = 0
    scroll_pane.style.maximal_height = 224

    -- This flow is the list, we need a linear list because of get_index_in_parent
    local flow = scroll_pane.add {
        name = "list",
        type = "flow",
        direction = "vertical"
    }
    flow.style.vertical_spacing = 0
    flow.style.horizontally_stretchable = true

    return flow
end)

--- Main toolbar container for the left flow
-- Tree: outer frame → 'container' frame → [ 'header' frame with toggle/reset buttons, 'scroll' pane with the 'list' of rows ]
-- @element toolbar_container
toolbar_container =
Gui.element(function(definition, parent)
    -- Draw the internal container (Gui.container returns the inner frame; the outer one is its parent)
    local container = Gui.container(parent, definition.name, 268)
    container.style.maximal_width = 268
    container.style.minimal_width = 268

    -- Draw the header (add_alignment = true, so it returns the right-aligned flow for the control buttons)
    local player = Gui.get_player_from_element(parent)
    local header = Gui.header(container, {"toolbar.main-caption"}, {"toolbar.main-tooltip"}, true)

    -- Draw the toolbar control buttons
    local toggle_element = toggle_toolbar(header)
    toggle_element.toggled = Gui.get_top_flow(player).parent.visible -- the outer frame is what toggle_top_flow hides
    reset_toolbar(header)

    -- Draw the toolbar list rows, one per top element, in the player's saved order
    local list_element = toolbar_list(container)
    local flow_order = Gui.get_top_flow_order(player)

    for _, element_define in ipairs(flow_order) do
        -- Ensure the element exists
        local element = list_element[element_define.name]
        if not element then
            element = toolbar_list_item(list_element, element_define)
        end

        -- Hide rows the player is not allowed to see
        element.visible = Gui.element_allowed(player, element_define)
    end

    -- Set the state of the move buttons for the first and last element
    local children = list_element.children
    children[1].move[move_up.name].enabled = false
    children[#children].move[move_down.name].enabled = false

    -- Return the external container so the left flow holds it (children are reached via frame.container.<name>)
    return container.parent
end)
:static_name(Gui.unique_static_name)
:add_to_left_flow(false) -- start hidden on join; it is opened by the core preset buttons (see the hide/show_top_flow overrides below)

-- Maps each top element's stable datastore id to its element define; used to resolve persisted ids back to defines
local datastore_id_map = {}
-- Default toolbar state (every button visible, in definition order); the datastore default and the backfill source on load
local toolbar_default_state = {}
ToolbarState:set_default(toolbar_default_state)

--[[-- Get the stable id used to persist an element's state, derived from the tooltip locale key
-- (e.g. {'toolbar.reset'} → 'toolbar') so it stays stable across cosmetic changes
@tparam table element_define the top element define
@treturn string the stable id
]]
local function to_datastore_id(element_define)
    -- First try to use the tooltip locale string (strip everything from the first '.' onward)
    local tooltip = element_define.tooltip
    if type(tooltip) == "table" then
        return tooltip[1]:gsub("%.(.+)", "")
    end

    -- Then try to use the caption or sprite
    return element_define.caption or element_define.sprite
end

-- Wire up every top-flow element defined so far. This file loads last (see config/_file_loader.lua),
-- so Gui.top_elements is complete here
for _, element_define in ipairs(Gui.top_elements) do
    -- This is a bit hacky, the gui system cant have multiple handlers registered
    local prev_handler = element_define[Gui.events.on_toolbar_button_toggled]

    -- Add the handler for when the button is toggled
    element_define:on_event(Gui.events.on_toolbar_button_toggled, function(player, element, event)
        if prev_handler then prev_handler(player, element, event) end -- Kind of hacky but works
        if not Gui.left_flow_loaded(player, toolbar_container) then return end -- Gui might not be loaded yet
        local frame = Gui.get_left_element(player, toolbar_container)
        -- the fake icon is the row's child that shares the top element's static name
        local button = frame.container.scroll.list[element_define.name][element_define.name]
        local toolbar_button = Gui.get_top_element(player, element_define)
        copy_style(toolbar_button, button)
    end)

    -- Insert the element into the id map
    local id = to_datastore_id(element_define)
    if datastore_id_map[id] then
        -- ids must be unique across all top elements or persisted state becomes ambiguous
        error(string.format("All toolbar elements need a unique id to be saved correctly, %s (%s) and %s (%s) share the id %s",
            datastore_id_map[id].uid, datastore_id_map[id].defined_at, element_define.uid, element_define.defined_at, id
        ))
    end
    datastore_id_map[id] = element_define

    -- Add the element to the default state (all buttons visible for new players)
    table.insert(toolbar_default_state, {
        element_uid = element_define.uid,
        favourite = true,
    })
end

--[[-- Top flow order provider: the saved per-player button order
@tparam LuaPlayer player
@treturn table the element defines in the player's saved order (one entry per top element; Gui asserts the count)
]]
Gui.inject_top_flow_order(function(player)
    local order = ToolbarState:get(player)

    local elements = {}
    for index, state in ipairs(order) do
        -- Resolve the saved uids back to element defines
        elements[index] = Gui.defines[state.element_uid]
    end

    return elements
end)

--[[-- Left flow order provider: the toolbar menu first, then the panels owned by top-flow elements in saved order, then the rest
@tparam LuaPlayer player
@treturn table the element defines to draw on the left flow
]]
Gui.inject_left_flow_order(function(player)
    local order = Gui.get_top_flow_order(player)
    local elements, element_map = { toolbar_container }, { [toolbar_container] = true }

    -- Add the flows that have a top element (they follow that button's saved position)
    for _, element_define in ipairs(order) do
        if element_define.left_flow_element then
            table.insert(elements, element_define.left_flow_element)
            element_map[element_define.left_flow_element] = true
        end
    end

    -- Add the flows that dont have a top element (definition order)
    for _, element_define in ipairs(Gui.left_elements) do
        if not element_map[element_define] then
            table.insert(elements, element_define)
        end
    end

    return elements
end)

-- The core preset buttons normally open/close the top flow; here they instead open the toolbar panel
-- (the top flow stays hidden and is managed by the toggle button in the panel header)
Gui.core_defines.hide_top_flow:on_click(function(player, _, _)
    Gui.toggle_left_element(player, toolbar_container)
end)

-- Same as hide_top_flow: the preset button opens the toolbar panel instead of the top flow
Gui.core_defines.show_top_flow:on_click(function(player, _, _)
    Gui.toggle_left_element(player, toolbar_container)
end)

--[[-- Wrap the original top-flow update: after it applies role-based visibility, re-hide any button the player has not favourited,
then refresh the toolbar menu rows
@tparam LuaPlayer player
]]
local _update_top_flow = Gui.update_top_flow
function Gui.update_top_flow(player)
    _update_top_flow(player) -- Call the original
    local any_allowed = Gui.top_flow_has_visible_elements(player)

    local order = ToolbarState:get(player)
    for _, state in ipairs(order) do
        local element_define = Gui.defines[state.element_uid]
        local top_element = Gui.get_top_element(player, element_define)
        -- A button is visible only if allowed (handled above) AND favourited
        top_element.visible = top_element.visible and state.favourite or false
    end

    -- Repeat the original's empty check: hiding unfavourited buttons may have emptied the top flow. The show button
    -- stays if the player is allowed any button, it is then the only way back to the toolbar menu.
    -- The core buttons do not exist yet when this is called during on_player_created
    local core_buttons = Gui.get_left_flow(player).gui_core_buttons
    if core_buttons and not Gui.top_flow_has_visible_elements(player) then
        Gui.toggle_top_flow(player, false)
        core_buttons[Gui.core_defines.show_top_flow.name].visible = any_allowed
    end

    -- Refresh the toolbar menu so its rows match the authenticators (this runs on role changes);
    -- the menu is not drawn yet when this is first called from on_player_created
    if Gui.left_flow_loaded(player, toolbar_container) then
        reorder_toolbar_menu(player)
    end
end

--- Saved panels that the player's role did not allow when their data loaded, by player index: { tick = tick of the load,
--- ids = datastore ids }. The roles that come with play time are given just after the load, the panels are opened then
local waiting_panels = {}
Global.register(waiting_panels, function(tbl)
    waiting_panels = tbl
end)
local max_wait = 300 -- ticks after the load; a later promotion should not open panels by itself

-- expcore.gui adds its handler for this event first, so the panels that the role allows are already drawn
Event.add(Roles.events.on_role_assigned, function(event)
    local waiting = waiting_panels[event.player_index]
    if not waiting then return end
    waiting_panels[event.player_index] = nil
    if game.tick - waiting.tick > max_wait then return end
    local player = game.get_player(event.player_index)
    for _, id in ipairs(waiting.ids) do
        Gui.toggle_left_element(player, datastore_id_map[id].left_flow_element, true)
    end
end)

--[[-- Restore the toolbar when the player's data loads: rebuild the elements array from the persisted ids and apply the saved panel/flow states
@tparam string player_name the player to restore for
@tparam table value the persisted {order, favourites, left_flows, top_flow_open} (nil if never saved)
@treturn table the rebuilt elements array (returned to become the new stored value)
]]
ToolbarState:on_load(function(player_name, value)
    -- If there is no value (or it is not a table, as the external data service could send), use the default state
    if type(value) ~= 'table' then return end
    local player = game.get_player(player_name)
    if not player then return end -- data for a name that has never joined this map
    -- Repair malformed parts rather than erroring half way and keeping the bad value
    for i = 1, 3 do
        if type(value[i]) ~= 'table' then value[i] = {} end
    end
    if type(value[4]) ~= 'boolean' then value[4] = true end

    -- Create a hash map of the favourites
    local favourites = {}
    for _, id in ipairs(value[2]) do
        favourites[id] = true
    end

    -- Read the order from the value (unknown or duplicate ids, e.g. a button removed in a version update, are skipped)
    local elements = {}
    local element_hash = {}
    for _, id in ipairs(value[1]) do
        local element = datastore_id_map[id]
        if element and not element_hash[element.uid] then
            element_hash[element.uid] = true
            -- Append rather than use the saved index, skipped ids would otherwise leave holes
            elements[#elements + 1] = {
                element_uid = element.uid,
                favourite = favourites[id] or false,
            }
        end
    end

    -- Add any in the default state that are missing (buttons added since the state was saved)
    for _, state in ipairs(toolbar_default_state) do
        if not element_hash[state.element_uid] then
            table.insert(elements, table.deep_copy(state))
        end
    end

    -- Create a hash map of the open left flows, with the id of each
    local left_flows = {}
    for _, id in ipairs(value[3]) do
        local element = datastore_id_map[id]
        if element and element.left_flow_element then
            left_flows[element.left_flow_element] = id
        end
    end

    -- Open the saved left flows; the others are left alone, the player may have opened them before the data arrived
    local not_allowed = {}
    for _, left_element in ipairs(Gui.left_elements) do
        local id = left_flows[left_element]
        if id and not Gui.toggle_left_element(player, left_element, true) then not_allowed[#not_allowed + 1] = id end
    end
    waiting_panels[player.index] = #not_allowed > 0 and { tick = game.tick, ids = not_allowed } or nil

    -- Set the toolbar visible state (value[4]: was the top flow open)
    Gui.toggle_top_flow(player, value[4])

    -- Set the data now and update now, ideally this would be on_update but that had too large of a latency
    ToolbarState:raw_set(player_name, elements)
    Gui.reorder_top_flow(player)
    Gui.reorder_left_flow(player)
    reorder_toolbar_menu(player)

    -- Return the rebuilt value so it becomes the new stored value
    return elements
end)

--[[-- Serialize the toolbar state to stable ids for storage: {order, favourites, left_flows, top_flow_open}
@tparam string player_name the player to save for
@tparam table value the current elements array
@treturn table the persisted shape, or nil when nothing is set
]]
ToolbarState:on_save(function(player_name, value)
    if value == nil then return nil end -- Don't save default
    local order, favourites, left_flows = {}, {}, {}

    local player = game.get_player(player_name)
    local top_flow_open = Gui.get_top_flow(player).parent.visible

    for index, state in ipairs(value) do
        -- Add the element to the order array
        local element_define = Gui.defines[state.element_uid]
        local id = to_datastore_id(element_define)
        order[index] = id

        -- If its a favourite then insert it
        if state.favourite then
            table.insert(favourites, id)
        end

        -- If it has a left flow and its open then insert it
        -- (a panel that failed to draw for this player counts as closed instead of failing the save)
        if element_define.left_flow_element and Gui.left_flow_loaded(player, element_define.left_flow_element) then
            local left_element = Gui.get_left_element(player, element_define.left_flow_element)
            if left_element.visible then
                table.insert(left_flows, id)
            end
        end
    end

    return { order, favourites, left_flows, top_flow_open }
end)

-- The patches above cover the buttons that exist now, so a button added later would be missing from the toolbar
function Gui._prototype_element.add_to_top_flow()
    error('modules.gui.toolbar must be the last gui file in config/_file_loader.lua', 2)
end
