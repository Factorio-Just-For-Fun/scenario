---- module surveillance
-- @gui surveillance

local Gui = require 'expcore.gui' --- @dep expcore.gui
local Roles = require 'expcore.roles' --- @dep expcore.roles
local Event = require 'utils.event' --- @dep utils.event
local connected_player_names = _C.connected_player_names --- @dep expcore.common

-- Dropdown listing the connected players, used to pick who the camera follows
-- (items are refreshed on join/leave by gui_update)
local cctv_player =
Gui.element(function(definition, parent, player_list)
    return parent.add{
        name = definition.name,
        type = 'drop-down',
        items = player_list,
        selected_index = #player_list > 0 and 1 or 0
    }
end)
:style{
    horizontally_stretchable = true
}
:static_name(Gui.unique_static_name)

-- Enable/disable the camera display; item 1 = enabled, 2 = disabled (default)
local cctv_status =
Gui.element{
    type = 'drop-down',
    items = {{'surveillance.status-enable'}, {'surveillance.status-disable'}},
    selected_index = 2
}:style{
    width = 96
}:on_selection_changed(function(_, element, _)
    -- climb dropdown → table → scroll pane → camera_set flow, which holds the camera
    if element.selected_index == 1 then
        element.parent.parent.parent.cctv_display.visible = true
    else
        element.parent.parent.parent.cctv_display.visible = false
    end
end)

-- What the camera shows: 1 = follow the selected player, 2 = a static position, 3 = cycle through the players,
-- 4 = show where the selected player is looking (their remote/map view when they use one, else their character)
local cctv_type =
Gui.element{
    type = 'drop-down',
    name = Gui.unique_static_name,
    items = {{'surveillance.type-player'}, {'surveillance.type-static'}, {'surveillance.type-player-loop'}, {'surveillance.type-player-view'}},
    selected_index = 1
}:style{
    width = 96
}

-- Set the static camera position to the acting player's current position (used in 'static' mode)
local cctv_location =
Gui.element{
    type = 'button',
    name = Gui.unique_static_name,
    caption = {'surveillance.func-set'}
}:style{
    width = 48
}:on_click(function(player, element, _)
    -- climb dropdown → table → scroll pane → camera_set flow, which holds the camera
    -- physical_*: where the player's character is, not where their map (remote) view is looking
    local display = element.parent.parent.parent.cctv_display
    display.position = player.physical_position
    display.surface_index = player.physical_surface_index
end)

-- Zoom the camera in by 0.05, capped at 2.0
local zoom_in =
Gui.element{
    type = 'button',
    name = Gui.unique_static_name,
    caption = '+'
}:style{
    width = 32
}:on_click(function(_, element, _)
    -- climb dropdown → table → scroll pane → camera_set flow, which holds the camera
    local display = element.parent.parent.parent.cctv_display
    if display.zoom < 2.0 then
        display.zoom = display.zoom + 0.05
    end
end)

-- Zoom the camera out by 0.05, floored at 0.2
local zoom_out =
Gui.element{
    type = 'button',
    name = Gui.unique_static_name,
    caption = '-'
}:style{
    width = 32
}:on_click(function(_, element, _)
    -- climb dropdown → table → scroll pane → camera_set flow, which holds the camera
    local display = element.parent.parent.parent.cctv_display
    if display.zoom > 0.2 then
        display.zoom = display.zoom - 0.05
    end
end)

-- One camera station: a scrollable column of controls plus the camera display
-- Tree: camera_set flow → [ 'buttons' scroll pane → 'table' → the cctv_* controls, 'cctv_display' camera (hidden by default) ]
local camera_set =
Gui.element(function(_, parent, name, player_list)
    local camera_set = parent.add{type='flow', direction='vertical', name=name}
    local buttons = Gui.scroll_table(camera_set, 480, 6, 'buttons')

    cctv_player(buttons, player_list)
    cctv_status(buttons)
    cctv_type(buttons)
    cctv_location(buttons)
    zoom_out(buttons)
    zoom_in(buttons)

    local camera = camera_set.add{
        type = 'camera',
        name = 'cctv_display',
        position = {x=0, y=0},
        surface_index = game.surfaces['nauvis'].index,
        zoom = 0.75,
    }

    camera.visible = false
    camera.style.minimal_width = 480
    camera.style.minimal_height = 290
    return camera_set
end)

-- The surveillance panel for the left flow: two independent camera stations in a scroll pane
-- Access path used by the handlers: frame.container.scroll['cctv_st_N']
local cctv_container =
Gui.element(function(definition, parent)
    local container = Gui.container(parent, definition.name, 480)
    local scroll = container.add{name='scroll', type='scroll-pane', direction='vertical'}
    scroll.style.maximal_height = 704
    local player_list = connected_player_names()

    camera_set(scroll, 'cctv_st_1', player_list)
    camera_set(scroll, 'cctv_st_2', player_list)

    return container.parent
end)
:static_name(Gui.unique_static_name)
:add_to_left_flow() -- start hidden on join

-- Top-flow button (radar icon) that toggles the panel; only visible if the role allows 'gui/surveillance'
Gui.left_toolbar_button('entity/radar', {'surveillance.main-tooltip'}, cctv_container, function(player)
	return Roles.player_allowed(player, 'gui/surveillance')
end)

--[[-- Refresh the connected-players dropdowns in every player's panel
]]
local function gui_update()
    local player_list = connected_player_names()

    for _, player in pairs(game.connected_players) do
        -- Skip players whose gui has not loaded, get_left_element would assert
        if Gui.left_flow_loaded(player, cctv_container) then
            local frame = Gui.get_left_element(player, cctv_container)
            for i = 1, 2 do
                local dropdown = frame.container.scroll['cctv_st_' .. i].buttons.table[cctv_player.name]

                -- Replacing the items resets selected_index to 0, so restore the selection by name
                local old_index = dropdown.selected_index
                local selected_name = old_index > 0 and dropdown.get_item(old_index) or nil
                dropdown.items = player_list

                local new_index = 0
                for index, name in ipairs(player_list) do
                    if name == selected_name then
                        new_index = index
                        break
                    end
                end
                dropdown.selected_index = new_index
            end
        end
    end
end

Event.add(defines.events.on_player_joined_game, gui_update)
Event.add(defines.events.on_player_left_game, gui_update)

-- Every tick: in 'follow player' (1), 'loop players' (3) or 'player view' (4) mode, move each camera to the selected player.
-- Only cameras that are on screen are updated: every player has the (hidden) panel, so updating all of them
-- would cost two cameras' worth of work per connected player per tick for nothing.
Event.add(defines.events.on_tick, function(_)
    for _, player in pairs(game.connected_players) do
        -- Skip players whose gui has not loaded, get_left_element would assert
        if Gui.left_flow_loaded(player, cctv_container) then
            local frame = Gui.get_left_element(player, cctv_container)

            for i=1, frame.visible and 2 or 0 do
                local scroll_table_name = 'cctv_st_' .. i
                local current_camera_set = frame.container.scroll[scroll_table_name]
                local switch_index = current_camera_set.buttons.table[cctv_type.name].selected_index

                if current_camera_set['cctv_display'].visible and (switch_index == 1 or switch_index == 3 or switch_index == 4) then
                    local selected_index = current_camera_set.buttons.table[cctv_player.name].selected_index

                    local selected_name = current_camera_set.buttons.table[cctv_player.name].items[selected_index]
                    local selected_player = selected_name and game.players[selected_name]
                    if selected_player and switch_index == 4 then
                        -- position/surface_index: where the player is looking, which follows their map (remote) view
                        current_camera_set['cctv_display'].position = selected_player.position
                        current_camera_set['cctv_display'].surface_index = selected_player.surface_index

                    elseif selected_player then
                        -- physical_*: follow the player's character, not where their map (remote) view is looking
                        current_camera_set['cctv_display'].position = selected_player.physical_position
                        current_camera_set['cctv_display'].surface_index = selected_player.physical_surface_index

                    else
                        -- the selected player left: fall back to the origin on nauvis
                        current_camera_set['cctv_display'].position = {x=0, y=0}
                        current_camera_set['cctv_display'].surface_index = game.surfaces['nauvis'].index
                    end
                end
            end
        end
    end
end)

-- Every 10s in 'loop players' mode: advance the player dropdown to the next player (wrapping around)
Event.on_nth_tick(600, function(_)
    for _, player in pairs(game.connected_players) do
        -- Skip players whose gui has not loaded, get_left_element would assert
        if Gui.left_flow_loaded(player, cctv_container) then
            local frame = Gui.get_left_element(player, cctv_container)

            for i=1, 2 do
                local current_camera_set = frame.container.scroll['cctv_st_' .. i]

                if current_camera_set.buttons.table[cctv_type.name].selected_index == 3 then
                    local item_n = #current_camera_set.buttons.table[cctv_player.name].items

                    if item_n ~= 0 then
                        if current_camera_set.buttons.table[cctv_player.name].selected_index < item_n then
                            current_camera_set.buttons.table[cctv_player.name].selected_index = current_camera_set.buttons.table[cctv_player.name].selected_index + 1

                        else
                            current_camera_set.buttons.table[cctv_player.name].selected_index = 1
                        end
                    end
                end
            end
        end
    end
end)
