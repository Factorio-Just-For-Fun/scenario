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

--- Trusted role group (Supporter, Veteran)
Permission_Groups.new_group('Trusted')
:allow_all()
:disallow{
    'add_permission_group', -- admin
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
    'admin_action' -- trusted
}

--- Standard role group (Regular)
Permission_Groups.new_group('Standard')
:allow_all()
:disallow{
    'add_permission_group', -- admin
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
    'admin_action', -- trusted
    'change_programmable_speaker_alert_parameters', -- standard
    'drop_item'
}

--- Guest role group (Guest, the default role)
Permission_Groups.new_group('Guest')
:allow_all()
:disallow{
    'add_permission_group', -- admin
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
    'admin_action', -- trusted
    'change_programmable_speaker_alert_parameters', -- standard
    'drop_item',
    'change_programmable_speaker_parameters', -- guest
    'change_train_stop_station',
    'deconstruct',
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
    'remove_train_interrupt'
}

--- Jail role group: everything denied except writing to chat
Permission_Groups.new_group('Restricted')
:disallow_all()
:allow('write_to_console')
