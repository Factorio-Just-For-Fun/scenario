--- A combination of config settings for different popup values like chat and damage
-- @config Popup-Messages

--- Consumed by the chat-popups and damage-popups addons
return {
    show_player_messages=true, --- @setting show_player_messages whether a message in chat will make a popup above the sender
    show_player_mentions=true, --- @setting show_player_mentions whether a mentioned player will have a popup when mentioned in chat
    show_player_damage=true, --- @setting show_player_damage whether to show damage done by players
    show_player_health=true, --- @setting show_player_health whether to show player health when attacked
    damage_popup_interval=10, --- @setting damage_popup_interval the least number of ticks between two popups for the damage done by one player, and between two for the health of one player; every popup is drawn for everyone on the surface, so automatic weapons in a big fight would cost a lot
    damage_location_variance=0.8 --- @setting damage_location_variance scales the random horizontal offset of a popup above its entity; 0 would keep it centred
}