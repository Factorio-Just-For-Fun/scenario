local Gui = require 'utils.gui' --- @dep utils.gui
local Color = require 'utils.color_presets' --- @dep utils.color_presets
local Event = require 'utils.event' --- @dep utils.event
local Roles = require 'expcore.roles' --- @dep expcore.roles

-- A debug page container: opened by the /debug command (modules.commands.debug)
local Public = {}

-- The tab pages, in order; each is a module with .name (tab caption) and .show(container)
local pages = {
    require 'modules.gui.debug.redmew_global_view',
    require 'modules.gui.debug.expcore_datastore_view',
    require 'modules.gui.debug.expcore_gui_view',
    require 'modules.gui.debug.global_view',
    require 'modules.gui.debug.package_view',
    require 'modules.gui.debug._g_view',
    require 'modules.gui.debug.event_view'
}

-- Unique names for the frame, close button and tab buttons; events are routed by element name
local main_frame_name = Gui.uid_name()
local close_name = Gui.uid_name()
local tab_name = Gui.uid_name()

--[[-- Open (or focus) the debug frame for a player: one tab button per page, first tab active
@tparam LuaPlayer player the player to open the debug frame for
]]
function Public.open_debug(player)
    local center = player.gui.center
    local frame = center[main_frame_name]
    if frame then
        -- already open for this player: opening is idempotent
        return
    end

    frame = center.add {type = 'frame', name = main_frame_name, caption = 'Debuggertron 3002', direction = 'vertical'}
    local frame_style = frame.style
    frame_style.height = 600
    frame_style.width = 900

    -- Tree: frame → [ row of tab buttons, container flow (the active page is drawn here), close button ]
    local tab_flow = frame.add {type = 'flow', direction = 'horizontal'}
    local container = frame.add {type = 'flow'}
    container.style.vertically_stretchable = true

    local data = {}

    for i = 1, #pages do
        local page = pages[i]
        -- each tab button is wrapped in its own flow (shared tab_name, data disambiguates)
        local tab_button = tab_flow.add({type = 'flow'}).add {type = 'button', name = tab_name, caption = page.name}
        local tab_button_style = tab_button.style

        -- Attach the page index and a shared reference to the frame state
        Gui.set_data(tab_button, {index = i, frame_data = data})

        if i == 1 then
            tab_button_style.font_color = Color.orange

            -- frame state: active tab, its button and the page container
            data.selected_index = i
            data.selected_tab_button = tab_button
            data.container = container

            Gui.set_data(frame, data)
            page.show(container)
        end
    end

    frame.add {type = 'button', name = close_name, caption = 'Close'}
end

--[[-- Close the debug frame if the player is no longer allowed to use it: the frame lives in
player.gui.center, so it outlives a demotion and a rejoin unless it is closed here
@tparam LuaPlayer player the player to check
]]
local function close_if_not_allowed(player)
    if not player or not player.valid then return end
    local frame = player.gui.center[main_frame_name]
    if frame and not Roles.player_allowed(player, 'command/debug') then
        Gui.destroy(frame)
    end
end

Event.add(Roles.events.on_role_unassigned, function(event)
    close_if_not_allowed(game.get_player(event.player_index))
end)

Event.add(defines.events.on_player_joined_game, function(event)
    close_if_not_allowed(game.get_player(event.player_index))
end)

-- Switching tabs: re-color the buttons, clear the container and re-draw the target page
Gui.on_click(
    tab_name,
    function(event)
        local element = event.element
        if not Roles.player_allowed(event.player, 'command/debug') then
            close_if_not_allowed(event.player)
            return
        end
        local data = Gui.get_data(element)

        local index = data.index
        local frame_data = data.frame_data
        local selected_index = frame_data.selected_index

        if selected_index == index then
            return
        end

        local selected_tab_button = frame_data.selected_tab_button
        selected_tab_button.style.font_color = Color.black

        frame_data.selected_tab_button = element
        frame_data.selected_index = index
        element.style.font_color = Color.orange

        local container = frame_data.container
        -- remove the old page (and its associated data) before drawing the new one
        Gui.clear(container)
        pages[index].show(container)
    end
)

-- Close the debug frame (destroys the frame and its associated data)
Gui.on_click(
    close_name,
    function(event)
        local frame = event.player.gui.center[main_frame_name]
        if frame then
            Gui.destroy(frame)
        end
    end
)

return Public
