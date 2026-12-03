local Gui = require 'utils.gui' --- @dep utils.gui
local ExpGui = require 'expcore.gui' --- @dep expcore.gui
local Color = require 'utils.color_presets' --- @dep utils.color_presets
local Model = require 'modules.gui.debug.model' --- @dep modules.gui.debug.model

local dump = Model.dump

-- A debug page (see modules.gui.debug.main_view): browses the expcore.gui element defines
local Public = {}

-- Unique names for this tab's elements; events are routed by element name
local header_name = Gui.uid_name()
local left_panel_name = Gui.uid_name()
local right_panel_name = Gui.uid_name()
local refresh_name = Gui.uid_name()

Public.name = 'Elements'

-- Tree: main flow → [ left scroll pane of 'uid - file' labels,
--   right column → [ refresh button, read-only dump text-box ] ]
function Public.show(container)
    local main_flow = container.add {type = 'flow', direction = 'horizontal'}

    local left_panel = main_flow.add {type = 'scroll-pane', name = left_panel_name}
    local left_panel_style = left_panel.style
    left_panel_style.width = 300

    -- One label per element define (uid - where it was defined)
    for element_id, file_path in pairs(ExpGui.file_paths) do
        local header = left_panel.add({type = 'flow'}).add {type = 'label', name = header_name, caption = element_id..' - '..file_path}
        -- Attach the define uid to its label so the click handler can find it
        Gui.set_data(header, element_id)
    end

    local right_flow = main_flow.add {type = 'flow', direction = 'vertical'}

    local refresh_button =
        right_flow.add {type = 'sprite-button', name = refresh_name, sprite = 'utility/reset', tooltip = 'refresh'}
    local refresh_button_style = refresh_button.style
    refresh_button_style.width = 32
    refresh_button_style.height = 32

    local right_panel = right_flow.add {type = 'text-box', name = right_panel_name}
    right_panel.read_only = true
    right_panel.selectable = true

    local right_panel_style = right_panel.style
    right_panel_style.vertically_stretchable = true
    right_panel_style.horizontally_stretchable = true
    right_panel_style.maximal_width = 1000
    right_panel_style.maximal_height = 1000

    local data = {
        right_panel = right_panel,
        selected_header = nil,
        selected_id = nil
    }

    -- Shared view state, reachable from the left panel and the refresh button
    Gui.set_data(left_panel, data)
    Gui.set_data(refresh_button, data)
end

-- Dump an element define's debug info (draw/style/events)
local function show_define(data, element_id)
    data.right_panel.text = dump(ExpGui.debug_info[element_id]) or 'nil'
end

-- Selecting an element define: highlight the label and dump its debug info
Gui.on_click(
    header_name,
    function(event)
        local element = event.element
        local element_id = Gui.get_data(element)

        -- climb label → wrapper flow → left panel, which holds the shared view data
        local left_panel = element.parent.parent
        local data = Gui.get_data(left_panel)

        -- restore the previously selected label's colour
        if data.selected_header and data.selected_header.valid then
            data.selected_header.style.font_color = Color.white
        end

        element.style.font_color = Color.orange
        data.selected_header = element
        data.selected_id = element_id

        show_define(data, element_id)
    end
)

-- Re-dump the selected define
Gui.on_click(
    refresh_name,
    function(event)
        local data = Gui.get_data(event.element)
        if data.selected_id ~= nil then
            show_define(data, data.selected_id)
        end
    end
)

return Public
