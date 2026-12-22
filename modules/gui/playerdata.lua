---- module pd
-- @gui PlayerData

local Gui = require 'expcore.gui' --- @dep expcore.gui
local Roles = require 'expcore.roles' --- @dep expcore.roles
local Event = require 'utils.event' --- @dep utils.event
local PlayerData = require 'expcore.player_data' --- @dep expcore.player_data
-- Registers the PlayerData.Statistics datastores and their metadata (already loaded by the file loader; required here to make the dependency explicit)
require 'modules.data.statistics'
local format_time = _C.format_time --- @dep expcore.common
local connected_player_names = _C.connected_player_names --- @dep expcore.common
local format_number = require('util').format_number --- @dep util

local pd_container
-- Column widths for the stats tables; 480 also doubles as the max height passed to Gui.scroll_table
local label_width = {
    ['name'] = 135,
    ['count'] = 105,
    ['total'] = 480
}

--[[-- Format a value in hours as a short time string (hours + minutes)
@tparam number value hours
@treturn table the localized time string
]]
local function format_time_short(value)
    return format_time(value*3600, {
        hours=true,
        minutes=true,
        seconds=false
    })
end

--[[-- Format a number with a thousands separator and exactly two decimals
@tparam number n the number to format
@treturn string the formatted number
]]
local function format_number_n(n)
    return format_number(math.floor(n)) .. string.format('%.2f', n % 1):sub(2)
end

local playerStats = PlayerData.Statistics

-- A statistic to divide by: at least 1, since one can be stored as 0 (e.g. after a cancelled deconstruction)
local function divisor(stat_name, player_name)
    return math.max(1, playerStats[stat_name]:get(player_name, 1))
end

-- Stats derived from the raw counters; each division uses a minimum of 1 to avoid divide-by-zero.
-- inputs lists the statistics each one reads, see the filter below
local computed_stats = {
    DamageDeathRatio = {
        inputs = {'DamageDealt', 'Deaths'},
        default = format_number_n(0),
        calculate = function(player_name)
            return format_number_n(playerStats['DamageDealt']:get(player_name, 0) / divisor('Deaths', player_name))
        end
    },
    KillDeathRatio = {
        inputs = {'Kills', 'Deaths'},
        default = format_number_n(0),
        calculate = function(player_name)
            return format_number_n(playerStats['Kills']:get(player_name, 0) / divisor('Deaths', player_name))
        end
    },
    SessionTime = {
        inputs = {'Playtime', 'AfkTime', 'JoinCount'},
        default = format_time_short(0),
        calculate = function(player_name)
            return format_time_short((playerStats['Playtime']:get(player_name, 0) - playerStats['AfkTime']:get(player_name, 0)) / divisor('JoinCount', player_name))
        end
    },
    BuildRatio = {
        inputs = {'MachinesBuilt', 'MachinesRemoved'},
        default = format_number_n(0),
        calculate = function(player_name)
            return format_number_n(playerStats['MachinesBuilt']:get(player_name, 0) / divisor('MachinesRemoved', player_name))
        end
    },
    RocketPerHour = {
        inputs = {'RocketsLaunched', 'Playtime'},
        default = format_number_n(0),
        calculate = function(player_name)
            return format_number_n(playerStats['RocketsLaunched']:get(player_name, 0) * 60 / divisor('Playtime', player_name))
        end
    },
    TreeKillPerMinute = {
        inputs = {'TreesDestroyed', 'Playtime'},
        default = format_number_n(0),
        calculate = function(player_name)
            return format_number_n(playerStats['TreesDestroyed']:get(player_name, 0) / divisor('Playtime', player_name))
        end
    },
    NetPlayTime = {
        inputs = {'Playtime', 'AfkTime'},
        default = format_time_short(0),
        calculate = function(player_name)
            return format_time_short((playerStats['Playtime']:get(player_name, 0) - playerStats['AfkTime']:get(player_name, 0)))
        end
    },
    AFKTimeRatio = {
        inputs = {'AfkTime', 'Playtime'},
        default = format_number_n(0),
        calculate = function(player_name)
            return format_number_n(playerStats['AfkTime']:get(player_name, 0) * 100 / divisor('Playtime', player_name))
        end
    },
}

-- Statistics only exist when enabled in config.statistics, so drop computed stats with a missing input
for stat_name, data in pairs(computed_stats) do
    for _, input in ipairs(data.inputs) do
        if not playerStats[input] then
            computed_stats[stat_name] = nil
            break
        end
    end
end

-- display_order comes straight from config.statistics, so keep only the statistics that are enabled
local stat_names = {}
for _, stat_name in ipairs(playerStats.metadata.display_order) do
    if rawget(playerStats.children, stat_name) then
        stat_names[#stat_names+1] = stat_name
    end
end

-- A fixed-width heading label (width comes first so it can be reused for both columns)
local label =
Gui.element(function(_, parent, width, caption, tooltip, name)
    local new_label = parent.add{
        type = 'label',
        caption = caption,
        tooltip = tooltip,
        name = name,
        style = 'heading_2_label'
    }

    new_label.style.width = width
    return new_label
end)

-- The stats table: one row per statistic (name + value), in the config's display order, then the computed stats
-- Tree: pd_data_set flow → 'disp' scroll pane → 4-column 'table' with two labels per stat (the value label is named by stat name)
local pd_data_set =
Gui.element(function(_, parent, name)
    local pd_data_set = parent.add{type='flow', direction='vertical', name=name}
    local disp = Gui.scroll_table(pd_data_set, label_width['total'], 4, 'disp')

    -- Raw statistics registered in modules.data.statistics (0 shown as a placeholder until pd_update fills it)
    for _, stat_name in ipairs(stat_names) do
        local child = PlayerData.Statistics[stat_name]
        local metadata = child.metadata
        local value = metadata.stringify_short and metadata.stringify_short(0) or metadata.stringify and metadata.stringify(0) or format_number(0)
        label(disp, label_width['name'], metadata.name or {'exp-statistics.'..stat_name}, metadata.tooltip or {'exp-statistics.'..stat_name..'-tooltip'})
        label(disp, label_width['count'], {'readme.data-format', value, metadata.unit or ''}, metadata.value_tooltip or {'exp-statistics.'..stat_name..'-tooltip'}, stat_name)
    end

    -- Computed statistics (derived from the raw counters)
    for stat_name, data in pairs(computed_stats) do
        label(disp, label_width['name'], {'exp-statistics.'..stat_name}, {'exp-statistics.'..stat_name..'-tooltip'})
        label(disp, label_width['count'], {'readme.data-format', data.default, ''}, {'exp-statistics.'..stat_name..'-tooltip'}, stat_name)
    end

    return pd_data_set
end)

--[[-- Reset the stats table to its placeholder values, used when the selected player is no longer listed
@tparam LuaGuiElement table the stats 'table' element (its children are the value labels, named by stat name)
]]
local function pd_clear(table)
    for _, stat_name in ipairs(stat_names) do
        local metadata = PlayerData.Statistics[stat_name].metadata
        local value = metadata.stringify_short and metadata.stringify_short(0) or metadata.stringify and metadata.stringify(0) or format_number(0)
        table[stat_name].caption = {'readme.data-format', value, metadata.unit or ''}
    end

    for stat_name, data in pairs(computed_stats) do
        table[stat_name].caption = {'readme.data-format', data.default, ''}
    end
end

--[[-- Fill the stats table with the current values for a player
@tparam LuaGuiElement table the stats 'table' element (its children are the value labels, named by stat name)
@tparam string player_name the player to read the values for
]]
local function pd_update(table, player_name)
    for _, stat_name in ipairs(stat_names) do
        local child = PlayerData.Statistics[stat_name]
        local metadata = child.metadata
        local value = child:get(player_name)
        if metadata.stringify_short then
            value = metadata.stringify_short(value or 0)
        elseif metadata.stringify then
            value = metadata.stringify(value or 0)
        else
            value = format_number(value or 0)
        end
        table[stat_name].caption = {'readme.data-format', value, metadata.unit or ''}
    end

    for stat_name, data in pairs(computed_stats) do
        table[stat_name].caption = {'readme.data-format', data.calculate(player_name), ''}
    end
end

-- Dropdown of the connected players; selecting one refreshes the stats table
local pd_username_player =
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
}:on_selection_changed(function(_, element, _)
    local player_name = element.items[element.selected_index]
    -- climb dropdown → table → scroll → username set → container, then find the sibling stats set
    local table = element.parent.parent.parent.parent['pd_st_2'].disp.table
    pd_update(table, player_name)
end)
:static_name(Gui.unique_static_name)

-- Re-read the current datastore values and refresh the stats table (catches increments since the last update)
local pd_username_update =
Gui.element{
    type = 'button',
    name = Gui.unique_static_name,
    caption = 'update'
}:style{
    width = 128
}:on_click(function(_, element, _)
    -- the dropdown is a sibling in the same table
    local player_index = element.parent[pd_username_player.name].selected_index

    if player_index > 0 then
        local player_name = element.parent[pd_username_player.name].items[player_index]
        -- climb dropdown → table → scroll → username set → container, then find the sibling stats set
        local table = element.parent.parent.parent.parent['pd_st_2'].disp.table
        pd_update(table, player_name)
    end
end)

-- The username row: the player dropdown and the update button in a scrollable 2-column table
local pd_username_set =
Gui.element(function(_, parent, name, player_list)
    local pd_username_set = parent.add{type='flow', direction='vertical', name=name}
    local disp = Gui.scroll_table(pd_username_set, label_width['total'], 2, 'disp')

    pd_username_player(disp, player_list)
    pd_username_update(disp)

    return pd_username_set
end)

-- The player data panel: the username row (pd_st_1) and the stats table (pd_st_2) in a scrollable container
pd_container =
Gui.element(function(definition, parent)
    local container = Gui.container(parent, definition.name, label_width['total'])
    local player_list = connected_player_names()

    pd_username_set(container, 'pd_st_1', player_list)
    pd_data_set(container, 'pd_st_2')

    return container.parent
end)
:static_name(Gui.unique_static_name)
:add_to_left_flow() -- start hidden on join

--[[-- Show the current values of the selected player, if the panel is open
@tparam LuaPlayer player the player whose panel to refresh
]]
local function pd_refresh(player)
    if not Gui.left_flow_loaded(player, pd_container) then return end
    local frame = Gui.get_left_element(player, pd_container)
    if not frame.visible then return end
    local dropdown = frame.container['pd_st_1'].disp.table[pd_username_player.name]
    if dropdown.selected_index > 0 then
        pd_update(frame.container['pd_st_2'].disp.table, dropdown.get_item(dropdown.selected_index))
    end
end

-- Top-flow button (power armor icon) that toggles the panel; only visible if the role allows 'gui/playerdata'
Gui.left_toolbar_button('item/power-armor-mk2', 'Player Data GUI', pd_container, function(player)
	return Roles.player_allowed(player, 'gui/playerdata')
end)
:on_event(Gui.events.on_toolbar_button_toggled, function(player, _, event)
    -- the panel is drawn with placeholder values, so fill it in when it is opened
    if event.state then pd_refresh(player) end
end)

--[[-- Refresh the connected-players dropdown in every player's panel
]]
local function gui_player_list_update()
    local player_list = connected_player_names()

    for _, player in pairs(game.connected_players) do
        -- Skip players whose gui has not loaded, get_left_element would assert
        if Gui.left_flow_loaded(player, pd_container) then
            local frame = Gui.get_left_element(player, pd_container)
            local dropdown = frame.container['pd_st_1'].disp.table[pd_username_player.name]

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
            if new_index == 0 and selected_name ~= nil then
                -- The selected player is no longer listed, dont keep showing their stats
                pd_clear(frame.container['pd_st_2'].disp.table)
            end
            pd_refresh(player)
        end
    end
end

Event.add(defines.events.on_player_joined_game, gui_player_list_update)
Event.add(defines.events.on_player_left_game, gui_player_list_update)
