--- Use this file to add new permission groups to the game;
-- start with Permission_Groups.new_group('name');
-- then use either :allow_all() or :disallow_all() to set the default for non specified actions;
-- then use :allow{} and :disallow{} to specify certain actions to allow/disallow
-- @config Permission-Groups

--- A player is moved to the group of their highest role (see set_permission_group in
-- config/expcore/roles.lua); each group starts from allow_all/disallow_all and lists the exceptions
local Permission_Groups = require 'expcore.permission_groups' --- @dep expcore.permission_groups

--- Admin role group (Administrator, Moderator)
Permission_Groups.new_group('Admin')
:allow_all()
:disallow{
    -- FJFF - We allow admins access to this
    -- 'add_permission_group', -- admin
    -- 'delete_permission_group',
    -- 'edit_permission_group',
    -- 'import_permissions_string',
    -- 'map_editor_action',
    -- 'toggle_map_editor',
    -- 'change_multiplayer_config',
    'set_heat_interface_mode',
    'set_heat_interface_temperature',
    'set_infinity_container_filter_item',
    'set_infinity_container_remove_unfiltered_items',
    'set_infinity_pipe_filter'
}

--- The groups below Admin are tiers: each denies everything the tier above it does, and some more.
-- Add an action to the highest tier that must not have it
local admin_only = {
    'add_permission_group',
    'delete_permission_group',
    'edit_permission_group',
    'import_permissions_string',
    'map_editor_action',
    'toggle_map_editor',
    'change_multiplayer_config',
    'set_heat_interface_mode',
    'set_heat_interface_temperature',
    'set_infinity_container_filter_item',
    'set_infinity_container_remove_unfiltered_items',
    'set_infinity_pipe_filter',
    -- cheats and map editor settings
    'cheat',
    'spawn_item',
    'set_cheat_mode_quality',
    'instantly_create_space_platform',
    'set_infinity_container_logistic_mode',
    'swap_infinity_container_filter_items',
    'set_entity_energy_property',
    'set_equipment_energy_property',
    'set_linked_container_link_i_d',
}

local trusted_denied = {
    'admin_action',
}

local standard_denied = {
    'change_programmable_speaker_alert_parameters',
    'drop_item',
}

local guest_denied = {
    'change_programmable_speaker_parameters',
    'change_train_stop_station',
    'deconstruct', -- modules/addons/orders.lua also takes back what a blueprint built over other entities marks
    'upgrade',
    'remove_cables',
    'remove_train_station',
    'reset_assembling_machine',
    'rotate_entity',
    'cancel_research',
    'flush_opened_entity_fluid',
    'flush_opened_entity_specific_fluid',
    'delete_custom_tag',
    'edit_custom_tag',
    'delete_space_platform',
    'rename_space_platform',
    'rename_interrupt',
    'activate_interrupt',
    'add_train_interrupt',
    'drag_train_schedule_interrupt',
    'edit_interrupt',
    'remove_train_interrupt',
    -- wires and power switches: removing one wire or flipping one switch can cut the power of the whole factory
    'wire_dragging',
    'switch_power_switch_state',
    'toggle_selected_entity',
    -- schedules of trains and space platforms, and rockets; stopping a train and sending it to a station stay allowed, so that Guests can drive (owner decision)
    'add_train_station',
    'change_train_station',
    'change_train_wait_condition',
    'change_train_wait_condition_data',
    'drag_train_schedule',
    'drag_train_wait_condition',
    'set_schedule_record_allow_unloading',
    'change_train_name',
    'set_trains_limit',
    'set_train_stop_priority',
    'connect_rolling_stock',
    'disconnect_rolling_stock',
    'send_train_to_pin_target',
    'launch_rocket',
    'set_rocket_silo_send_to_orbit_automated_mode',
    'create_space_platform',
    'cancel_delete_space_platform',
    'providing_to_other_platforms',
    -- other ways to turn a machine, change its recipe or empty its pipes; setting a recipe stays allowed, so that Guests can build production (owner decision)
    'flip_entity',
    'paste_entity_settings',
    'flush_opened_entity_fluid_system',
    -- research and the names shared by the whole team
    'start_research',
    'move_research',
    'change_research_condition',
    'drag_research_condition',
    'set_research_finished_stops_game',
    'delete_logistic_group',
    'set_logistic_network_name',
}

--- Trusted role group (Supporter, Veteran)
Permission_Groups.new_group('Trusted')
:allow_all()
:disallow(admin_only)
:disallow(trusted_denied)

--- Standard role group (Regular)
Permission_Groups.new_group('Standard')
:allow_all()
:disallow(admin_only)
:disallow(trusted_denied)
:disallow(standard_denied)

--- Guest role group (Guest, the default role)
Permission_Groups.new_group('Guest')
:allow_all()
:disallow(admin_only)
:disallow(trusted_denied)
:disallow(standard_denied)
:disallow(guest_denied)

--- Jail role group: everything denied except writing to chat
Permission_Groups.new_group('Restricted')
:disallow_all()
:allow('write_to_console')
