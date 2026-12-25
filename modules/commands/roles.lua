--[[-- Commands Module - Roles
    - Adds a commands that allow interaction with the role system
    @commands Roles
]]

local Commands = require 'expcore.commands' --- @dep expcore.commands
local Roles = require 'expcore.roles' --- @dep expcore.roles
local Colours = require 'utils.color_presets' --- @dep utils.color_presets
local format_chat_player_name, format_chat_colour_localized = _C.format_chat_player_name, _C.format_chat_colour_localized

--- Jail (the role that defers role changes) is not only a role: the jail module sets the other roles aside, stops
-- what the player is doing and tells the moderation feed, so it can't be given or taken with these commands
local function is_jail_role(role)
    return role:has_flag('defer_role_changes')
end

--- Assigns a role to a player
-- @command assign-role
-- @tparam LuaPlayer action_player the player to assign the role to
-- @tparam string role the name of the role to assign to the player (autocompleted)
-- nb: admin only (admin_only flag) and requires the command/assign-role role permission
-- nb: only roles strictly lower than the caller's highest role can be assigned
Commands.new_command('assign-role', {'expcom-roles.description-assign-role'})
:add_param('player', false, 'player-role')
:add_param('role', false, 'role')
:set_flag('admin_only')
:add_alias('rpromote', 'assign', 'role', 'add-role')
:register(function(player, action_player, role)
    if is_jail_role(role) then return Commands.error{'expcom-roles.use-jail', role.name} end
    local player_highest = Roles.get_player_highest_role(player)

    if player_highest.index < role.index then
        Roles.set_auto_assign_withheld(action_player, role, false)
        Roles.assign_player(action_player, role, _C.get_actor_name(player))

    else
        return Commands.error{'expcom-roles.higher-role'}
    end
end)

--- Unassigns a role from a player
-- @command unassign-role
-- @tparam LuaPlayer action_player the player to unassign the role from
-- @tparam string role the name of the role to unassign from the player (autocompleted)
-- nb: admin only (admin_only flag) and requires the command/unassign-role role permission
-- nb: only roles strictly lower than the caller's highest role can be unassigned
-- nb: a role that is given for play time stays away on this map until it is assigned again
Commands.new_command('unassign-role', {'expcom-roles.description-unassign-role'})
:add_param('player', false, 'player-role')
:add_param('role', false, 'role')
:set_flag('admin_only')
:add_alias('rdemote', 'unassign', 'rerole', 'remove-role')
:register(function(player, action_player, role)
    if is_jail_role(role) then return Commands.error{'expcom-roles.use-jail', role.name} end
    local player_highest = Roles.get_player_highest_role(player)

    if player_highest.index < role.index then
        -- or a role that comes with play time would be back within a minute
        Roles.set_auto_assign_withheld(action_player, role, true)
        Roles.unassign_player(action_player, role, _C.get_actor_name(player))

    else
        return Commands.error{'expcom-roles.higher-role'}
    end
end)

--- Lists all roles in the correct order
-- @command list-roles
-- @tparam[opt] LuaPlayer player when given, list only the roles this player has
-- nb: no admin_only flag; requires the command/list-roles role permission
Commands.new_command('list-roles', {'expcom-roles.description-list-roles'})
:add_param('player', true, 'player')
:add_alias('lsroles', 'roles')
:register(function(_, player)
    local roles = Roles.config.order
    local message = {'expcom-roles.list'}

    if player then
        roles = Roles.get_player_roles(player)
    end

    for index, role in pairs(roles) do
        role = Roles.get_role_from_any(role)
        local colour = role.custom_color or Colours.white
        local role_name = format_chat_colour_localized(role.name, colour)
        if index == 1 then
            message = {'expcom-roles.list', role_name}

            if player then
                local player_name_colour = format_chat_player_name(player)
                message = {'expcom-roles.list-player', player_name_colour, role_name}
            end

        else
            message = {'expcom-roles.list-element', message, role_name}
        end
    end

    return Commands.success(message)
end)
