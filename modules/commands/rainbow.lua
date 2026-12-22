--[[-- Commands Module - Rainbow
    - Adds a command that prints your message in rainbow font
    @commands Rainbow
]]

local Commands = require 'expcore.commands' --- @dep expcore.commands
local Mutes = require 'modules.control.mutes' --- @dep modules.control.mutes
local format_chat_colour = _C.format_chat_colour --- @dep expcore.common
local get_actor_name = _C.get_actor_name --- @dep expcore.common

--- Clamps a colour component to [0,1], pushing its overflow/underflow into the neighbour
-- @tparam number c1 the component to clamp (0-1 expected)
-- @tparam number c2 the neighbouring component that absorbs the overflow/underflow
-- @treturn number, number the clamped c1 and the adjusted c2
local function step_component(c1, c2)
    if c1 < 0 then
        return 0, c2+c1
    elseif c1 > 1 then
        return 1, c2-c1+1
    else
        return c1, c2
    end
end

--- Normalises a colour by propagating carry/borrow around the r→g→b chain so components stay in [0,1]
-- @tparam table color the colour {r=, g=, b=} to normalise (mutated in place)
-- @treturn table the normalised colour
local function step_color(color)
    color.r, color.g = step_component(color.r, color.g)
    color.g, color.b = step_component(color.g, color.b)
    color.b, color.r = step_component(color.b, color.r)
    color.r = step_component(color.r, 0)
    return color
end

--- Advances the hue by step along the red→green→blue→red cycle (cross-fading one primary into the next)
-- @tparam table color the current colour {r=, g=, b=}
-- @tparam[opt=0.1] number step how far to advance the hue
-- @treturn table the next colour
local function next_color(color, step)
    step = step  or 0.1
    local new_color = {r=0, g=0, b=0}
    if color.b == 0 and color.r ~= 0 then
        new_color.r = color.r-step
        new_color.g = color.g+step
    elseif color.r == 0 and color.g ~= 0 then
        new_color.g = color.g-step
        new_color.b = color.b+step
    elseif color.g == 0 and color.b ~= 0 then
        new_color.b = color.b-step
        new_color.r = color.r+step
    end
    return step_color(new_color)
end

--- Sends an rainbow message in the chat
-- @command rainbow
-- @tparam string message the message that will be printed in chat
-- nb: no admin_only flag; requires the command/rainbow role permission
Commands.new_command('rainbow', {'expcom-rainbow.description'})
:add_param('message', false)
:enable_auto_concat()
:register(function(player, message)
    if Mutes.is_muted(player) then return Commands.error{'expcore-commands.muted'} end
    local player_name = get_actor_name(player)
    local player_color = player and player.color or nil
    -- hue advances across the full 3-primary cycle over the whole message length (capped at 1 for short messages)
    local color_step = 3/_C.utf8_len(message)
    if color_step > 1 then color_step = 1 end
    local current_color = {r=1, g=0, b=0}
    local output = format_chat_colour(player_name..': ', player_color)
    -- only non-space characters are coloured; spaces pass through unchanged
    output = output..message:gsub(_C.utf8_pattern, function(letter)
        if letter:find('^%s') then return end
        local rtn = format_chat_colour(letter, current_color)
        current_color = next_color(current_color, color_step)
        return rtn
    end)
    game.print(output)
end)
