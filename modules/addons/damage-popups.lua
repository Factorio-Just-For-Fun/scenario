--- Displays the amount of dmg that is done by players to entities;
-- also shows player health when a player is attacked
-- @addon Damage-Popups

local Game = require 'utils.game' --- @dep utils.game
local Event = require 'utils.event' --- @dep utils.event
local config = require 'config.popup_messages' --- @dep config.popup_messages

--- on_entity_damaged: any entity just took damage. Shows the target's remaining health
--- when a player (character) is hit, or the damage dealt when a player hits something else.
Event.add(defines.events.on_entity_damaged, function(event)
    local entity = event.entity
    local cause = event.cause

    -- Decide whether there is anything to show before doing any other work: this event fires for every
    -- damaged entity on the map (turrets vs biters, worms, ...), and almost none of them involve a character
    local message
    if entity.name == 'character' then
        if not config.show_player_health then return end
        message = {'damage-popup.player-health', math.floor(entity.health)}
    elseif cause and cause.valid and cause.name == 'character' and config.show_player_damage then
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