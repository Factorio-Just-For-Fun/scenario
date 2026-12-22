--[[-- Core Module - Gui
- Functions used to help with the use of guis
@module Gui
]]

local Gui = require 'expcore.gui.prototype'

--- Helper Functions.
-- @section helperFunctions

--[[-- Get the player that owns a gui element
@tparam LuaGuiElement element the element to get the owner of
@treturn LuaPlayer the player that owns this element, or nil if the element is invalid

@usage-- Geting the owner of an element
local player = Gui.get_player_from_element(element)

]]
function Gui.get_player_from_element(element)
    if not element or not element.valid then return end
    return game.players[element.player_index]
end

--[[-- Destory a gui element without causing any errors, often because the element was already removed
@tparam LuaGuiElement element the element that you want to remove
@treturn boolean true if the element was valid and has been removed

@usage-- Remove a child element if it exists
Gui.destroy_if_valid(element[child_name])

]]
function Gui.destroy_if_valid(element)
    if not element or not element.valid then return false end
    element.destroy()
    return true
end

--[[-- Returns a table to be used as the style for a sprite buttons, produces a sqaure button
@tparam number size the size that you want the button to be
@tparam[opt=-2] number padding the padding that you want on the sprite
@tparam[opt] table style any extra style settings that you want to have
@treturn table the style table to be used with element_define:style()

@usage-- Adding a sprite button with size 20
local button =
Gui.element{
    type = 'sprite-button',
    sprite = 'entity/inserter'
}
:style(Gui.sprite_style(20))

]]
function Gui.sprite_style(size, padding, style)
    style = style or {}
    style.padding = padding or -2
    style.height = size
    style.width = size
    return style
end

--[[-- Replace the items of a drop-down and keep the selected item selected, setting items alone resets the selection
@tparam LuaGuiElement dropdown the drop-down to change
@tparam table items the new items, an array of strings
@treturn number the new selected index, 0 when the selected item is not in the new items
@treturn ?string the item that was selected before, nil when there was none

@usage-- Updating a list of players
Gui.set_dropdown_items(dropdown, _C.connected_player_names())

]]
function Gui.set_dropdown_items(dropdown, items)
    local old_index = dropdown.selected_index
    local selected_item = old_index > 0 and dropdown.get_item(old_index) or nil
    dropdown.items = items

    local new_index = 0
    for index, item in ipairs(items) do
        if item == selected_item then
            new_index = index
            break
        end
    end
    dropdown.selected_index = new_index
    return new_index, selected_item
end
