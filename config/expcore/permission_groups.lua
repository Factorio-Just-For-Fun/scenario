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
    -- cheats and map editor settings; not spawn_item, that is how the shortcuts give planners, blueprints and wires
    'cheat',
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
    -- schedules of trains and space platforms, and rockets; stopping a train and sending it to a station stay
    -- allowed, so that Guests can drive (owner decision)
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
    -- other ways to turn a machine, change its recipe or empty its pipes; setting a recipe stays allowed, so that
    -- Guests can build production (owner decision)
    'flip_entity',
    'paste_entity_settings',
    'flush_opened_entity_fluid_system',
    -- research and the names shared by the whole team
    'start_research', -- allowed while only Guests are online, see modules/addons/guest-research.lua
    'move_research',
    'change_research_condition',
    'drag_research_condition',
    'set_research_finished_stops_game',
    'delete_logistic_group',
    'set_logistic_network_name',
}

--- Everything else, which Guests may do. An action in none of these lists is denied to Guests, so what an update of
-- Factorio adds stays closed until somebody has put it in one: the smoke test names the missing ones
local guest_allowed = {
    'activate_paste', 'add_decider_combinator_condition', 'add_decider_combinator_else_output',
    'add_decider_combinator_output', 'add_logistic_section', 'add_pin', 'adjust_blueprint_snapping',
    'alt_select_blueprint_entities', 'alternative_copy', 'begin_mining', 'begin_mining_terrain', 'build',
    'build_rail', 'build_terrain', 'cancel_craft', 'cancel_deconstruct', 'cancel_new_blueprint', 'cancel_select_area',
    'cancel_upgrade', 'change_active_character_tab', 'change_active_item_group_for_crafting',
    'change_active_item_group_for_filters', 'change_active_quick_bar', 'change_arithmetic_combinator_parameters',
    'change_entity_label', 'change_heading_riding_state', 'change_item_label', 'change_logistic_point_group',
    'change_picking_state', 'change_programmable_speaker_circuit_parameters', 'change_riding_state',
    'change_select_area', 'change_selector_combinator_parameters', 'change_shooting_state', 'clear_cursor', 'copy',
    'copy_entity_settings', 'copy_large_opened_blueprint', 'copy_large_opened_item', 'copy_opened_blueprint',
    'copy_opened_item', 'craft', 'cursor_split', 'cursor_transfer', 'custom_input', 'cycle_blueprint_book_backwards',
    'cycle_blueprint_book_forwards', 'cycle_quality_down', 'cycle_quality_up', 'delete_blueprint_library',
    'delete_blueprint_record', 'destroy_item', 'destroy_opened_item', 'drag_decider_combinator_condition',
    'drag_decider_combinator_else_output', 'drag_decider_combinator_output', 'drop_blueprint_record',
    'edit_blueprint_tool_preview', 'edit_display_panel', 'edit_display_panel_always_show', 'edit_display_panel_icon',
    'edit_display_panel_parameters', 'edit_display_panel_show_in_chart', 'edit_display_panel_single_entry',
    'edit_pin', 'export_blueprint', 'fast_entity_split', 'fast_entity_transfer', 'go_to_train_station',
    'grab_blueprint_record', 'gui_checked_state_changed', 'gui_click', 'gui_confirmed', 'gui_elem_changed',
    'gui_hover', 'gui_inventory_action', 'gui_inventory_bar_changed', 'gui_inventory_filter_changed', 'gui_leave',
    'gui_location_changed', 'gui_selected_tab_changed', 'gui_selection_state_changed', 'gui_switch_state_changed',
    'gui_text_changed', 'gui_value_changed', 'import_blueprint', 'import_blueprint_string',
    'import_blueprints_filtered', 'inventory_split', 'inventory_transfer', 'land_at_planet', 'lua_shortcut',
    'market_offer', 'mod_settings_changed', 'modify_decider_combinator_condition',
    'modify_decider_combinator_else_output', 'modify_decider_combinator_output', 'move_pin', 'open_achievements_gui',
    'open_alerts_config_gui', 'open_blueprint_library_gui', 'open_blueprint_record', 'open_bonus_gui',
    'open_character_gui', 'open_current_vehicle_gui', 'open_equipment', 'open_global_electric_network_gui',
    'open_gui', 'open_item', 'open_logistics_gui', 'open_mod_item', 'open_new_platform_button_from_rocket_silo',
    'open_opened_entity_grid', 'open_parent_of_opened_item', 'open_production_gui', 'open_train_gui',
    'open_train_station_gui', 'open_trains_gui', 'parametrise_blueprint', 'pin_alert_group', 'pin_custom_alert',
    'pin_search_result', 'pipette', 'place_equipment', 'quick_bar_pick_slot', 'quick_bar_set_selected_page',
    'quick_bar_set_slot', 'reassign_blueprint', 'redo', 'remote_view_entity', 'remote_view_surface',
    'remove_decider_combinator_condition', 'remove_decider_combinator_else_output',
    'remove_decider_combinator_output', 'remove_logistic_section', 'remove_pin', 'reorder_logistic_section',
    'request_missing_construction_materials', 'select_area', 'select_asteroid_chunk_slot',
    'select_blueprint_entities', 'select_entity_filter_slot', 'select_entity_slot', 'select_item_filter',
    'select_mapper_slot_from', 'select_mapper_slot_to', 'select_next_valid_gun', 'select_tile_slot',
    'send_spidertron', 'send_stack_to_trash', 'send_stacks_to_trash', 'set_behavior_mode', 'set_car_weapons_control',
    'set_circuit_condition', 'set_circuit_mode_of_operation', 'set_combinator_description',
    'set_control_behavior_input_networks', 'set_control_behavior_output_networks', 'set_copy_color_from_train_stop',
    'set_deconstruction_item_tile_selection_mode', 'set_deconstruction_item_trees_and_rocks_only', 'set_entity_color',
    'set_filter', 'set_ghost_cursor', 'set_inserter_max_stack_size', 'set_inventory_bar', 'set_lamp_always_on',
    'set_loader_belt_stack_size_override', 'set_logistic_filter_item', 'set_logistic_section_active',
    'set_player_color', 'set_pump_fluid_filter', 'set_request_from_buffers', 'set_signal', 'set_splitter_priority',
    'set_spoil_priority', 'set_train_stopped', 'set_turret_ignore_unlisted', 'set_use_inserter_filters',
    'set_vehicle_automatic_targeting_parameters', 'setup_assembling_machine', 'setup_blueprint',
    'setup_single_blueprint_record', 'spawn_item', 'spectator_change_surface', 'stack_split', 'stack_transfer',
    'start_repair', 'start_select_area', 'start_walking', 'stop_drag_build', 'swap_asteroid_chunk_slots', 'swap_entity_filter_slots',
    'swap_entity_slots', 'swap_item_filters', 'swap_logistic_filter_items', 'swap_mappers', 'swap_tile_slots',
    'switch_connect_to_logistic_network', 'switch_constant_combinator_state', 'switch_inserter_filter_mode_state',
    'switch_loader_filter_mode', 'switch_mining_drill_filter_mode_state', 'take_equipment',
    'toggle_artillery_auto_targeting', 'toggle_blueprint_snap_to_grid',
    'toggle_deconstruction_item_entity_filter_mode', 'toggle_deconstruction_item_tile_filter_mode', 'toggle_driving',
    'toggle_enable_vehicle_logistics_while_moving', 'toggle_entity_logistic_requests',
    'toggle_equipment_movement_bonus', 'toggle_personal_logistic_requests', 'toggle_personal_roboport',
    'toggle_show_entity_info', 'toggle_tall_entity_visibility', 'trash_not_requested_items',
    'travel_to_space_platform', 'undo', 'upgrade_opened_blueprint_by_item', 'upgrade_opened_blueprint_by_record',
    'use_item', 'write_to_console',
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

--- Guest role group (Guest, the default role): only what is listed as allowed. Default is Factorio's own group, which
-- every new player starts in until their role moves them, so it must not allow more
for _, name in ipairs{'Guest', 'Default'} do
    Permission_Groups.new_group(name)
    :disallow_all()
    :allow(guest_allowed)
    :disallow(admin_only)
    :disallow(trusted_denied)
    :disallow(standard_denied)
    :disallow(guest_denied)
end

--- Jail role group: everything denied except writing to chat
Permission_Groups.new_group('Restricted')
:disallow_all()
:allow('write_to_console')
