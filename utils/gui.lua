local Global = require 'utils.global' --- @dep utils.global
local Event = require 'utils.event' --- @dep utils.event
local mod_gui = require 'mod-gui' --- @dep mod-gui

local Gui = {}
-- Per-element data store; persisted in storage (see Global.register) so it survives save/load
local data = {}

-- Re-bind `data` to the table that came back from storage after a load
Global.register(
    data,
    function(tbl)
        data = tbl
    end
)

-- Return a unique element name ("Redmew_<file>#<n>", see _C.registration_key). Names end up in GUIs
-- saved with the game, so they must not shift when other modules are added, removed or reordered.
-- Can only be called while a file is loading.
function Gui.uid_name()
    return "Redmew_".._C.registration_key()
end

-- Associates data with the LuaGuiElement. If data is nil then removes the data
-- key = player_index * 2^32 + element.index: element.index fits in the lower 32 bits, so keys cannot collide
function Gui.set_data(element, value)
    data[element.player_index * 0x100000000 + element.index] = value
end

-- Gets the Associated data with this LuaGuiElement if any.
function Gui.get_data(element)
    return data[element.player_index * 0x100000000 + element.index]
end

-- Removes data associated with LuaGuiElement and its children recursively.
function Gui.remove_data_recursively(element)
    Gui.set_data(element, nil)

    local children = element.children

    if not children then
        return
    end

    for _, child in ipairs(children) do
        if child.valid then
            Gui.remove_data_recursively(child)
        end
    end
end

-- Remove the associated data for this element's children (not the element itself), recursively.
function Gui.remove_children_data(element)
    local children = element.children

    if not children then
        return
    end

    for _, child in ipairs(children) do
        if child.valid then
            Gui.set_data(child, nil)
            Gui.remove_children_data(child)
        end
    end
end

-- Drop this element's associated data (recursively) then destroy the GUI element.
function Gui.destroy(element)
    Gui.remove_data_recursively(element)
    element.destroy()
end

-- Drop the children's associated data (recursively) then clear the element's children, keeping the element.
function Gui.clear(element)
    Gui.remove_children_data(element)
    element.clear()
end

-- Build a handler-registration function for one GUI event, filtered by element name.
-- Each returned function takes (element_name, handler) and subscribes handler to the event, but
-- only fires it when event.element is valid and its name matches element_name; it also sets
-- event.player so the handler can use the acting player directly.
local function handler_factory(event_name)
    return function(element_name, handler)
        Event.add(defines.events[event_name], function(event)
            if event.element and event.element.valid and event.element.name == element_name then
                event.player = game.get_player(event.player_index)
                handler(event)
            end
        end)
    end
end

-- Register a handler for the on_gui_checked_state_changed event for LuaGuiElements with element_name.
-- Registering multiple handlers for the same element name is allowed; they all fire.
-- Guarantees that the element and the player are valid when calling the handler.
-- Adds a player field to the event table.
Gui.on_checked_state_changed = handler_factory('on_gui_checked_state_changed')

-- Register a handler for the on_gui_click event for LuaGuiElements with element_name.
-- Registering multiple handlers for the same element name is allowed; they all fire.
-- Guarantees that the element and the player are valid when calling the handler.
-- Adds a player field to the event table.
Gui.on_click = handler_factory('on_gui_click')

-- Register a handler for the on_gui_closed event for a custom LuaGuiElements with element_name.
-- Registering multiple handlers for the same element name is allowed; they all fire.
-- Guarantees that the element and the player are valid when calling the handler.
-- Adds a player field to the event table.
Gui.on_custom_close = handler_factory('on_gui_closed')

-- Register a handler for the on_gui_elem_changed event for LuaGuiElements with element_name.
-- Registering multiple handlers for the same element name is allowed; they all fire.
-- Guarantees that the element and the player are valid when calling the handler.
-- Adds a player field to the event table.
Gui.on_elem_changed = handler_factory('on_gui_elem_changed')

-- Register a handler for the on_gui_selection_state_changed event for LuaGuiElements with element_name.
-- Registering multiple handlers for the same element name is allowed; they all fire.
-- Guarantees that the element and the player are valid when calling the handler.
-- Adds a player field to the event table.
Gui.on_selection_state_changed = handler_factory('on_gui_selection_state_changed')

-- Register a handler for the on_gui_text_changed event for LuaGuiElements with element_name.
-- Registering multiple handlers for the same element name is allowed; they all fire.
-- Guarantees that the element and the player are valid when calling the handler.
-- Adds a player field to the event table.
Gui.on_text_changed = handler_factory('on_gui_text_changed')

-- Register a handler for the on_gui_value_changed event for LuaGuiElements with element_name.
-- Registering multiple handlers for the same element name is allowed; they all fire.
-- Guarantees that the element and the player are valid when calling the handler.
-- Adds a player field to the event table.
Gui.on_value_changed = handler_factory('on_gui_value_changed')

--- Returns the player's top element flow: the LuaGuiElement that top/toolbar elements are added to.
-- Backed by mod_gui.get_button_flow; each player has their own top flow.
-- @tparam LuaPlayer player the player whose top flow to get
-- @treturn LuaGuiElement the top element flow for that player
Gui.get_top_element_flow = mod_gui.get_button_flow

return Gui