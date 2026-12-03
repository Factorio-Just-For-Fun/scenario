local Gui = require 'utils.gui' --- @dep utils.gui
local Color = require 'utils.color_presets' --- @dep utils.color_presets
local Model = require 'modules.gui.debug.model' --- @dep modules.gui.debug.model

local dump = Model.dump

--- Create a debug tab that lists a set of values in a left panel and dumps the
-- selected one into the right panel (the refresh button re-reads it).
-- Handlers dispatch on unique element names (see utils/gui), so each browse_view
-- instance gets its own names via Gui.uid_name()
-- @tparam string tab_name the caption shown in the debug menu
-- @tparam function list_fn called when the tab is shown; returns an array of
--   entries `{name = string, key = string|number}`
-- @tparam function resolve called with an entry's key at click time; returns the value to dump
-- @treturn table a debug page (see modules.gui.debug.main_view): {name, show}
-- Gui.set_data persists in storage, so entries must only hold serializable keys, never the
-- values themselves (functions or tables holding functions would make saving fail)
local function browse_view(tab_name, list_fn, resolve)
    local Public = {}
    Public.name = tab_name

    -- Unique names for this tab's elements; events are routed by element name
    local header_name = Gui.uid_name()
    local left_panel_name = Gui.uid_name()
    local right_panel_name = Gui.uid_name()
    local refresh_name = Gui.uid_name()

    -- Tree: main flow → [ left scroll pane of clickable entry labels,
    --   right column → [ refresh button, read-only dump text-box ] ]
    function Public.show(container)
        local main_flow = container.add {type = 'flow', direction = 'horizontal'}

        local left_panel = main_flow.add {type = 'scroll-pane', name = left_panel_name}
        local left_panel_style = left_panel.style
        left_panel_style.width = 300

        -- One label per entry (all share header_name; the click handler disambiguates via the attached data)
        for _, entry in ipairs(list_fn()) do
            local header =
                left_panel.add({type = 'flow'}).add {type = 'label', name = header_name, caption = entry.name}
            -- Attach the entry's key to its label so the click handler can resolve it (see Gui.set_data)
            Gui.set_data(header, {key = entry.key})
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
            selected_key = nil
        }

        Gui.set_data(left_panel, data)
        Gui.set_data(refresh_button, data)
    end

    -- Dump the value behind a key, resolved now so the current value is shown
    local function show_value(data, key)
        data.right_panel.text = dump(resolve(key)) or 'nil'
    end

    -- Selecting an entry: highlight the label and dump the value
    Gui.on_click(
        header_name,
        function(event)
            local element = event.element
            -- the label's attached data is the entry (set in Public.show)
            local entry = Gui.get_data(element)

            -- climb label → wrapper flow → left panel, which holds the shared view data
            local left_panel = element.parent.parent
            local data = Gui.get_data(left_panel)

            -- restore the previously selected label's colour
            if data.selected_header and data.selected_header.valid then
                data.selected_header.style.font_color = Color.white
            end

            element.style.font_color = Color.orange
            data.selected_header = element
            data.selected_key = entry.key

            show_value(data, entry.key)
        end
    )

    -- Re-dump the selected entry (re-reads its current value)
    Gui.on_click(
        refresh_name,
        function(event)
            local data = Gui.get_data(event.element)
            if data.selected_key ~= nil then
                show_value(data, data.selected_key)
            end
        end
    )

    return Public
end

return browse_view
