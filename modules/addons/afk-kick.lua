--- Kicks players when all players on the server are afk
-- @addon afk-kick

local Event = require 'utils.event' --- @dep utils.event
local Global = require 'utils.global' --- @dep utils.global
local config = require 'config.afk_kick' --- @dep config.afk_kick
local Async = require 'expcore.async' --- @dep expcore.async

--- Roles is only needed when config.active_role is set, which is the one "active" rule that compares roles
local Roles
if config.active_role then
    Roles = require 'expcore.roles'
end

--- last_active: the most recent tick at which an "active" player was seen; the kick
--- decision compares game.tick against this. Registered in the global table so it
--- survives map loads (the callback re-binds the local to the persisted table).
local primitives = { last_active = 0 }
Global.register(primitives, function(tbl)
    primitives = tbl
end)

--[[-- Kicks a single player. Registered as an async (token) function so it runs on a
later tick via Async.wait, giving the "you were kicked" frame time to render before
the disconnect lands.
@tparam LuaPlayer player the player to kick
@usage-- Invoked as Async.wait(10, kick_player, player); not called directly
]]
local kick_player =
Async.register(function(player)
    -- Safety catch: the player may have left or become active again while the kick was queued
    if not player.valid or not player.connected or player.afk_time < config.afk_time then
        if player.valid and player.gui.screen['afk-kick'] then player.gui.screen['afk-kick'].destroy() end
        return
    end
    game.kick_player(player, 'AFK while no active players on the server')
end)

--- Runs the AFK sweep every config.update_time ticks (default 5 min): if any connected
--- player is "active" reset last_active; otherwise, once everyone has been idle for
--- kick_time, show a "you were kicked" frame and kick every player
Event.on_nth_tick(config.update_time, function()
    -- Check for active players
    for _, player in ipairs(game.connected_players) do
        -- A player counts as active if idle for less than afk_time, or via one of the
        -- opt-in overrides (config.admin_as_active / trust_as_active / active_role).
        -- player.afk_time is ticks since the player's last input; player.online_time is total ticks played on this save.
        -- Role index: lower = higher role, so "active_role or higher" is index <= active_role.index.
        if player.afk_time < config.afk_time
        or config.admin_as_active and player.admin
        or config.trust_as_active and player.online_time > config.trust_time
        or config.active_role and (Roles.get_player_highest_role(player).index <= Roles.get_role_from_any(config.active_role).index) then
            -- Active player was found
            primitives.last_active = game.tick
            return
        end
    end

    -- No active player was found, check if players should be kicked
    if game.tick - primitives.last_active < config.kick_time then return end

    -- Kick time exceeded, kick all players
    for _, player in ipairs(game.connected_players) do
        -- Add a frame to say why the player was kicked
        local res = player.display_resolution
        local uis = player.display_scale
        if player.gui.screen['afk-kick'] then player.gui.screen['afk-kick'].destroy() end
        player.gui.screen.add{
            type = 'frame',
            name = 'afk-kick',
            caption = {'afk-kick.message'},
        }.location = { x=res.width*(0.5 - 0.11*uis), y=res.height*(0.5 - 0.14*uis) }

        -- Kick the player, some delay needed because network delay
        -- (10-tick async gap lets the frame render before the disconnect)
        Async.wait(10, kick_player, player)
    end
end)

--- on_player_joined_game: clear a stale "afk-kick" frame left on the screen gui by a
--- previous AFK-kick session (screen-gui elements persist until destroyed)
Event.add(defines.events.on_player_joined_game, function(event)
    local player = game.get_player(event.player_index)
    local frame = player.gui.screen["afk-kick"]
    if frame and frame.valid then frame.destroy() end
end)
