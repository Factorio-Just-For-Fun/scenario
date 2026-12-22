--- Lets Guests start research while nobody else is online: they normally may not, so a server with only new players
-- would be stuck until one of them is promoted
-- @addon Guest-Research

local Event = require 'utils.event' --- @dep utils.event
local Groups = require 'expcore.permission_groups' --- @dep expcore.permission_groups
local Roles = require 'expcore.roles' --- @dep expcore.roles

local action = defines.input_action.start_research

--- Set whether the Guest group may start research. The group itself is asked for the present state: permission groups are
-- saved with the map, and are set to what the config says when that changes
local function update_guest_research()
    local lowest = Roles.get_role_by_name('Regular').index
    local allow = true
    for _, player in pairs(game.connected_players) do
        if Roles.get_player_highest_role(player).index <= lowest then
            allow = false
            break
        end
    end
    local group = Groups.get_group_by_name('Guest'):get_raw()
    if group and group.allows_action(action) ~= allow then group.set_allows_action(action, allow) end
end

Event.add(defines.events.on_player_joined_game, update_guest_research)
Event.add(defines.events.on_player_left_game, update_guest_research)
Event.add(Roles.events.on_role_assigned, update_guest_research)
Event.add(Roles.events.on_role_unassigned, update_guest_research)
