local Gui = require 'utils.gui' --- @dep utils.gui
local Color = require 'utils.color_presets' --- @dep utils.color_presets
local Model = require 'modules.gui.debug.model' --- @dep modules.gui.debug.model

local dump_function = Model.dump_function
-- The require cache: module name → module return value (or loader function)
local loaded = _G.package.loaded

-- A debug page (see modules.gui.debug.main_view): browses the loaded Lua modules (package.loaded)
local Public = {}

-- The standard library and a few well-known modules; everything else is scenario-specific
local ignore = {
    _G = true,
    package = true,
    coroutine = true,
    table = true,
    string = true,
    bit32 = true,
    math = true,
    debug = true,
    serpent = true,
    ['overrides.math'] = true,
    util = true,
    ['overrides.inspect'] = true,
    ['mod-gui'] = true
}

-- Unique names for this tab's elements; events are routed by element name
local file_label_name = Gui.uid_name()
local left_panel_name = Gui.uid_name()
local breadcrumbs_name = Gui.uid_name()
local top_panel_name = Gui.uid_name()
local variable_label_name = Gui.uid_name()
local text_box_name = Gui.uid_name()

Public.name = 'package'

-- Gui.set_data persists in storage, so labels only store serializable paths
-- ({module_name, key, key, ...}) which are resolved from package.loaded on click;
-- storing the modules or their values would put functions in storage and break saving
local serializable_key = {string = true, number = true, boolean = true}

-- Walk a path from package.loaded, returns nil if any step is no longer a table
local function resolve_path(path)
    local value = loaded[path[1]]
    for i = 2, #path do
        if type(value) ~= 'table' then
            return nil
        end
        value = value[path[i]]
    end
    return value
end

-- List the keys of tbl as clickable variable labels, each holding its path from package.loaded
local function add_variable_labels(top_panel, tbl, parent_path)
    for k in pairs(tbl) do
        local label =
            top_panel.add({type = 'flow'}).add {type = 'label', name = variable_label_name, caption = tostring(k)}
        -- keys that are tables/functions cannot be stored; their labels are shown but not clickable
        if serializable_key[type(k)] then
            local path = {}
            for i = 1, #parent_path do
                path[i] = parent_path[i]
            end
            path[#path + 1] = k
            Gui.set_data(label, path)
        end
    end
end

-- Tree: main flow → [ left scroll pane of module-name labels,
--   right column → [ 'breadcrumbs' label, 'top' scroll pane of variable labels, read-only dump text-box ] ]
-- Selecting a module lists its keys in the top panel; selecting a key lists its sub-keys (tables)
-- or dumps it (functions via their upvalues, scalars via tostring) in the text-box
function Public.show(container)
    local main_flow = container.add {type = 'flow', direction = 'horizontal'}

    local left_panel = main_flow.add {type = 'scroll-pane', name = left_panel_name}
    local left_panel_style = left_panel.style
    left_panel_style.width = 300

    -- One label per loaded module (all share file_label_name, the module name is attached as data)
    for name in pairs(loaded) do
        if not ignore[name] then
            local file_label =
                left_panel.add({type = 'flow'}).add {type = 'label', name = file_label_name, caption = name}
            Gui.set_data(file_label, name)
        end
    end

    local right_flow = main_flow.add {type = 'flow', direction = 'vertical'}

    local breadcrumbs = right_flow.add {type = 'label', name = breadcrumbs_name}

    local top_panel = right_flow.add {type = 'scroll-pane', name = top_panel_name}
    local top_panel_style = top_panel.style
    top_panel_style.height = 200
    top_panel_style.maximal_width = 1000
    top_panel_style.horizontally_stretchable = true

    local text_box = right_flow.add {type = 'text-box', name = text_box_name}
    text_box.read_only = true
    text_box.selectable = true

    local text_box_style = text_box.style
    text_box_style.vertically_stretchable = true
    text_box_style.horizontally_stretchable = true
    text_box_style.maximal_width = 1000
    text_box_style.maximal_height = 1000

    local data = {
        left_panel = left_panel,
        breadcrumbs = breadcrumbs,
        top_panel = top_panel,
        text_box = text_box,
        selected_file_label = nil,
        selected_variable_label = nil
    }

    -- Shared view state, reachable from the panels that hold the labels
    Gui.set_data(left_panel, data)
    Gui.set_data(top_panel, data)
end

-- Selecting a module: highlight its label and list its keys in the top panel (or dump it directly)
Gui.on_click(
    file_label_name,
    function(event)
        local element = event.element
        local file_name = Gui.get_data(element)
        local file = loaded[file_name]

        -- climb label → wrapper flow → left panel, which holds the shared view data
        local left_panel = element.parent.parent
        local data = Gui.get_data(left_panel)

        local selected_file_label = data.selected_file_label

        -- restore the previously selected label's colour
        if selected_file_label then
            selected_file_label.style.font_color = Color.white
        end

        element.style.font_color = Color.orange
        data.selected_file_label = element

        local top_panel = data.top_panel
        local text_box = data.text_box

        Gui.clear(top_panel)

        local file_type = type(file)

        if file_type == 'table' then
            -- list the module's keys as clickable variable labels
            add_variable_labels(top_panel, file, {file_name})
        elseif file_type == 'function' then
            text_box.text = dump_function(file)
        else
            text_box.text = tostring(file)
        end
    end
)

-- Selecting a variable: tables drill down (re-listed in the top panel), everything else is dumped
Gui.on_click(
    variable_label_name,
    function(event)
        local element = event.element
        local path = Gui.get_data(element)
        if not path then
            return
        end
        local variable = resolve_path(path)

        -- climb label → wrapper flow → top panel, which holds the shared view data
        local top_panel = element.parent.parent
        local data = Gui.get_data(top_panel)
        local text_box = data.text_box

        local variable_type = type(variable)

        if variable_type == 'table' then
            -- drill down: replace the variable list with this table's keys
            Gui.clear(top_panel)
            add_variable_labels(top_panel, variable, path)
            return
        end

        local selected_label = data.selected_variable_label

        -- restore the previously selected label's colour
        if selected_label and selected_label.valid then
            selected_label.style.font_color = Color.white
        end

        element.style.font_color = Color.orange
        data.selected_variable_label = element

        if variable_type == 'function' then
            text_box.text = dump_function(variable)
        else
            text_box.text = tostring(variable)
        end
    end
)

return Public
