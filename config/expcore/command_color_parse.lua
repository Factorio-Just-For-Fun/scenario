--- Registers the 'color' parse function, which resolves a colour name against the preset table
-- @config Commands-Color-Parse

local Commands = require 'expcore.commands' --- @dep expcore.commands
local Colours = require 'utils.color_presets' --- @dep utils.color_presets

Commands.add_parse('color',function(input, _, reject)
  if not input then return end
  local color = Colours[input]
  if not color then
    return reject{'expcore-commands.reject-color'}
  else
    return input
  end
end)