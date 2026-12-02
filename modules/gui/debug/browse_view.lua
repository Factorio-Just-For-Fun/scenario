local Gui = require 'utils.gui' --- @dep utils.gui
local Color = require 'utils.color_presets' --- @dep utils.color_presets
local Model = require 'modules.gui.debug.model' --- @dep modules.gui.debug.model

local dump = Model.dump
local dump_text = Model.dump_text

--- Create a debug tab that lists a set of values in a left panel and dumps the
-- selected one (or any typed expression) into the right panel.
-- Handlers dispatch on unique element names (see utils/gui), so each browse_view
-- instance gets its own names via Gui.uid_name()
-- @tparam string tab_name the caption shown in the debug menu
-- @tparam function list_fn called when the tab is shown; returns an array of
--   entries `{name = string, key = string|number, expression = string?}`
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
    local input_text_box_name = Gui.uid_name()
    local refresh_name = Gui.uid_name()

    -- Tree: main flow → [ left scroll pane of clickable entry labels,
    --   right column → [ expression text-box + refresh button, read-only dump text-box ] ]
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
            Gui.set_data(header, {key = entry.key, expression = entry.expression})
        end

        local right_flow = main_flow.add {type = 'flow', direction = 'vertical'}

        local right_top_flow = right_flow.add {type = 'flow', direction = 'horizontal'}

        local input_text_box = right_top_flow.add {type = 'text-box', name = input_text_box_name}
        local input_text_box_style = input_text_box.style
        input_text_box_style.horizontally_stretchable = true
        input_text_box_style.height = 32
        input_text_box_style.maximal_width = 1000

        local refresh_button =
            right_top_flow.add {type = 'sprite-button', name = refresh_name, sprite = 'utility/reset', tooltip = 'refresh'}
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
            input_text_box = input_text_box,
            selected_header = nil
        }

        Gui.set_data(input_text_box, data)
        Gui.set_data(left_panel, data)
        Gui.set_data(refresh_button, data)
    end

    -- Selecting an entry: highlight the label, pre-fill the expression box (if the entry has one) and dump the value
    Gui.on_click(
        header_name,
        function(event)
            local element = event.element
            -- the label's attached data is the entry (set in Public.show)
            local entry = Gui.get_data(element)

            -- climb label → wrapper flow → left panel, which holds the shared view data
            local left_panel = element.parent.parent
            local data = Gui.get_data(left_panel)
            local right_panel = data.right_panel
            local selected_header = data.selected_header
            local input_text_box = data.input_text_box

            -- restore the previously selected label's colour
            if selected_header then
                selected_header.style.font_color = Color.white
            end

            element.style.font_color = Color.orange
            data.selected_header = element

            if entry.expression then
                input_text_box.text = entry.expression
            end
            input_text_box.style.font_color = Color.black

            -- resolve the key at click time, so the current value is shown
            local value = resolve(entry.key)
            local content = dump(value) or 'nil'
            right_panel.text = content
        end
    )

    -- Evaluate the expression in the input box; red font marks a failed evaluation
    local function update_dump(text_input, data, player)
        local suc, ouput = dump_text(text_input.text, player)
        if not suc then
            text_input.style.font_color = Color.red
        else
            text_input.style.font_color = Color.black
            data.right_panel.text = ouput
        end
    end

    -- Re-dump on every keystroke in the input box
    Gui.on_text_changed(
        input_text_box_name,
        function(event)
            local element = event.element
            local data = Gui.get_data(element)

            update_dump(element, data, event.player)
        end
    )

    -- Re-dump the current input box content (re-reads lazy values)
    Gui.on_click(
        refresh_name,
        function(event)
            local element = event.element
            local data = Gui.get_data(element)

            local input_text_box = data.input_text_box

            update_dump(input_text_box, data, event.player)
        end
    )

    return Public
end

return browse_view
