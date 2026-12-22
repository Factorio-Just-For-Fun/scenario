--[[-- Control Module - Player View
    - Who may see where another player is looking, for the player list and the cameras.
    @control PlayerView
    @alias PlayerView
]]

local Roles = require 'expcore.roles' --- @dep expcore.roles

local PlayerView = {}

--- Whether a player may see where another is looking, e.g. in the map view, rather than where they stand: takes the
-- permission for the cameras, and only staff can see where staff are looking
-- @tparam LuaPlayer player the player who wants to see it
-- @tparam LuaPlayer target the player who is looking
-- @treturn boolean whether they may see it
function PlayerView.may_see(player, target)
    if not Roles.player_allowed(player, 'gui/surveillance') then return false end
    return Roles.player_has_flag(player, 'report-immune') or not Roles.player_has_flag(target, 'report-immune')
end

return PlayerView
