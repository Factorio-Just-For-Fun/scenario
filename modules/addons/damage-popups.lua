--- Displays the amount of dmg that is done by players to entities;
-- also shows player health when a player is attacked
-- @addon Damage-Popups

local Game = require 'utils.game' --- @dep utils.game
local PlayerDamage = require 'modules.control.player-damage' --- @dep modules.control.player-damage
local Global = require 'utils.global' --- @dep utils.global
local config = require 'config.popup_messages' --- @dep config.popup_messages

--- The tick of the last popup, by player index: for damage they did and for their own health
local last_popup = { damage = {}, health = {} }
Global.register(last_popup, function(tbl)
    last_popup = tbl
end)

--- Whether it is time for another popup for this character; counts it as shown if so
local function popup_due(shown, character)
    local player = character.player
    if not player then return true end
    local index, tick = player.index, game.tick
    if shown[index] and tick - shown[index] < config.damage_popup_interval then return false end
    shown[index] = tick
    return true
end

--- Shows the remaining health when a player (character) is hit, or the damage dealt when a player hits an enemy
PlayerDamage.on_damage(function(event, entity, attacker)
    local message
    if entity.type == 'character' then
        if not config.show_player_health or not popup_due(last_popup.health, entity) then return end
        message = {'damage-popup.player-health', math.floor(entity.health)}
    elseif attacker and config.show_player_damage and popup_due(last_popup.damage, attacker) then
        message = {'damage-popup.player-damage', math.floor(event.original_damage_amount)}
    else
        return
    end

    local health_percentage = entity.get_health_ratio()
    -- Text colour runs red (empty) -> green (full) as health drops
    local text_colour = {r=1-health_percentage, g=health_percentage, b=0}

    -- Gets the location of the text: just above the entity (y - radius) with a small
    -- random horizontal jitter scaled by the entity radius and damage_location_variance
    local size = entity.get_radius()
    if size < 1 then size = 1 end
    local r = (math.random()-0.5)*size*config.damage_location_variance
    local p = entity.position
    local position = {x=p.x+r, y=p.y-size}

    -- Outputs the message as floating text: a hit character shows its remaining health;
    -- a non-character hit by a character shows the damage the player dealt
    Game.print_floating_text(
        entity.surface,
        position,
        message,
        text_colour
    )

end)