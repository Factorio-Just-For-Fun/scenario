--- Registers the 'color' parse function, which resolves a colour name against the preset table
-- @config Commands-Color-Parse

local Commands = require 'expcore.commands' --- @dep expcore.commands
local Colours = require 'utils.color_presets' --- @dep utils.color_presets

--- Validates the input against the preset colour names; on success it returns the
-- input NAME (not the colour table) which the command handler can look up itself
Commands.add_parse('color',function(input, _, reject)
  if not input then return end
  local color = Colours[input]
  if not color then
    return reject{'expcore-commands.reject-color'}
  else
    return input
  end
end)