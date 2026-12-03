--[[-- Control Module - Jail
    - Adds a way to jail players.
    @control Jail
    @alias Jail

    @usage
    -- import the module from the control modules
    local Jail = require 'modules.control.jail' --- @dep modules.control.jail

    -- This will move 'MrBiter' to the jail role and remove all other roles from them
    Jail.jail_player('MrBiter', 'Cooldude2606')

    -- This will give 'MrBiter' all his roles back and remove him from jail
    Jail.unjail_player('MrBiter', 'Cooldude2606')
]]

local Roles = require 'expcore.roles' --- @dep expcore.roles
local Game = require 'utils.game' --- @dep utils.game

local valid_player = Game.get_player_from_any
local assign_roles = Roles.assign_player
local unassign_roles = Roles.unassign_player
local has_role = Roles.player_has_role
local get_roles = Roles.get_player_roles

local Jail = {}

--- Jail.
-- Functions related to jail
-- @section jail-functions

--- Moves a player to jail and removes all other roles
-- @tparam LuaPlayer player the player who will be jailed
-- @tparam string by_player_name the name of the player who is doing the jailing
-- @treturn boolean wheather the user was jailed successfully
function Jail.jail_player(player, by_player_name)
    player = valid_player(player)
    if not player then return end
    if not by_player_name then return end

    -- already jailed? nothing to do
    if has_role(player, 'Jail') then return end
    local roles = get_roles(player) -- remember the player's current roles to restore on unjail

    -- Freeze the player's in-progress actions so a jailed player stops walking/mining/shooting/picking/repairing.
    -- Some of these error for some controllers (mining_state needs character, god or editor, so a player in
    -- map view or waiting to respawn would throw); each reset is best-effort so the jail itself always happens.
    pcall(function() player.walking_state = { walking = false, direction = player.walking_state.direction } end)
    pcall(function() player.riding_state = { acceleration = defines.riding.acceleration.nothing, direction = player.riding_state.direction } end)
    pcall(function() player.mining_state = { mining = false } end)
    pcall(function() player.shooting_state = { state = defines.shooting.not_shooting, position = player.shooting_state.position } end)
    pcall(function() player.picking_state = false end)
    pcall(function() player.repair_state = { repairing = false, position = player.repair_state.position } end)

    -- Drop their real roles, add Jail, then re-add their roles. Because the Jail role carries the
    -- defer_role_changes flag, that final re-add is deferred and only applied when they are unjailed.
    unassign_roles(player, roles, by_player_name, nil, true)
    assign_roles(player, 'Jail', by_player_name, nil, true)
    assign_roles(player, roles, by_player_name, nil, true)

    return true
end

--- Moves a player out of jail and restores all roles previously removed
-- @tparam LuaPlayer player the player that will be unjailed
-- @tparam string by_player_name the name of the player that is doing the unjail
-- @treturn boolean whether the player was unjailed successfully
function Jail.unjail_player(player, by_player_name)
    player = valid_player(player)
    if not player then return end
    if not by_player_name then return end

    -- only unjail a player who is actually jailed
    if not has_role(player, 'Jail') then return end

    -- Removing the Jail role turns off defer_role_changes, which flushes the roles that were
    -- deferred when they were jailed, restoring their real roles
    unassign_roles(player, 'Jail', by_player_name, nil, true)

    return true
end

return Jail
