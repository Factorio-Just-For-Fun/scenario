--- Stores the language used to join the server
-- @data Language

local Event = require 'utils.event' ---@dep utils.event
local PlayerData = require 'expcore.player_data' --- @dep expcore.player_data
-- LocalLanguage lives under PlayerData.Statistics and holds the client's language name; default "Unknown"
local LocalLanguage = PlayerData.Statistics:combine('LocalLanguage')
LocalLanguage:set_default("Unknown")

--- On load, ask the client to translate the "language.local-language" key. Each locale file
--- defines that key as the human name of its own language (e.g. a French client -> "French"),
--- so the result of the round-trip reveals the client's actual language.
LocalLanguage:on_load(function(player_name, _)
  local player = game.players[player_name]
  -- the data can load for a player who has since left; only a connected client can translate
  if not player or not player.connected then return end
  player.request_translation({"language.local-language"})
end)

--- on_string_translated: a translation request just resolved. Only handle the one we made
--- for "language.local-language" (other translations carry a different localised_string).
Event.add(defines.events.on_string_translated, function(event)
  -- Check if event.localised_string is a table
  -- Check if the translation request was for language setting
  if type(event.localised_string) ~= "table" or event.localised_string[1] ~= "language.local-language" then
    return
  end

  -- Check if the translation request was succesful
  local player = game.players[event.player_index]
  if not event.translated then
    player.print("Could not detect your language settings")
    return
  end

  -- Change LocalLanguage value for the player to the recognized one
  local language = event.result -- the client's language name, e.g. "French"
  LocalLanguage:set(player, language)
end)