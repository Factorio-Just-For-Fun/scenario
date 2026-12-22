--[[-- Core Module - Common
- Adds some commonly used functions used in many modules
@core Common
@alias Common
]]

local Colours = require 'utils.color_presets' --- @dep utils.color_presets
local Game = require 'utils.game' --- @dep utils.game

local Common = {}

--- Type Checking.
-- @section typeCheck

--[[-- Asserts the argument is of type test_type
@tparam any value the value to be tested
@tparam[opt=nil] string test_type the type to test for if not given then it tests for nil
@treturn boolean is v of type test_type

@usage-- Check for a string value
local is_string = type_check(value, 'string')

@usage-- Check for a nil value
local is_nil = type_check(value)

]]
function Common.type_check(value, test_type)
    return test_type and value and type(value) == test_type or not test_type and not value or false
end

--- Will raise an error if called during runtime
-- @usage error_if_runtime()
function Common.error_if_runtime()
    -- 8 is the runtime stage (see overrides/stages.lua)
    if _LIFECYCLE == 8 then
        local function_name = debug.getinfo(2, 'n').name or '<anon>'
        error(function_name..' can not be called during runtime', 3)
    end
end

--- Get the relative file path of the source at the given stack level
-- @tparam integer|function source the stack level to inspect (2 = the direct caller) or a function object
-- @treturn string the scenario-relative file path
function Common.caller_file(source)
    -- source looks like '@__level__/expcore/common.lua'; keep the scenario-relative path and strip the .lua suffix
    return debug.getinfo(source, 'S').source:match('^.+__level__/(.+)$'):sub(1, -5)
end

-- Per-file counters for Common.registration_key
local registration_counts = {}

--- Returns a stable key "<file>#<n>" for something being registered while a file loads
-- <file> is the file whose top-level code is running (the nearest main chunk on the stack, so helpers
-- and factory functions that register on a module's behalf are attributed to that module) and <n>
-- counts the keys taken from that file. Unlike a global load-order counter, the key does not change
-- when other modules are added, removed or reordered, so it is safe to persist in a save (e.g. in GUI
-- element names and tags).
-- nb: make_key in utils/global.lua makes keys of the same form with counters of its own
-- @treturn string the key
function Common.registration_key()
    local level = 2
    while true do
        local info = debug.getinfo(level, 'S')
        if not info then
            error('registration_key can only be called while a file is loading', 2)
        end
        if info.what == 'main' then
            local file = info.source:match('__level__/(.+)%.lua$') or info.source
            local n = (registration_counts[file] or 0) + 1
            registration_counts[file] = n
            return file..'#'..n
        end
        level = level + 1
    end
end

--- Get where the source at the given stack level was defined, as 'file:function'
-- @tparam integer|function source the stack level to inspect (2 = the direct caller) or a function object
-- @treturn string the file path and function name
function Common.get_defined_at(source)
    local debug_info = debug.getinfo(source, 'Sn')
    local func_name = debug_info.name or ('<anonymous:'..tostring(debug_info.linedefined)..'>')
    -- a stack level counts from the function reading it: caller_file runs one frame deeper than this function
    local file_source = type(source) == 'number' and source + 1 or source
    return Common.caller_file(file_source)..':'..func_name
end

--- Print a message to all connected players whose admin state matches
-- @tparam boolean admin true to print to admins only, false to print to non-admins only
-- @tparam table|LuaChatMessage message the message to print (locale table or message)
function Common.print_to_players(admin, message)
    for _, player in ipairs(game.connected_players) do
        if player.admin == admin then
            player.print(message)
        end
    end
end

--- Get the names of all connected players, in no particular order
-- @treturn table array of player names
function Common.connected_player_names()
    local names = {}
    for _, player in pairs(game.connected_players) do
        names[#names+1] = player.name
    end
    return names
end

--- Value Returns.
-- @section valueReturns

--[[-- Tests if a string contains a given substring.
@tparam string s the string to check for the substring
@tparam string contains the substring to test for
@treturn boolean true if the substring was found in the string

@usage-- Test if a string contains a sub string
local found = string_contains(str, 'foo')

]]
function Common.string_contains(s, contains)
    return s and string.find(s, contains, 1, true) ~= nil -- plain find: callers pass raw player input
end

--[[-- Writes a table object to a file in json format
@tparam string path the path of the file to write include / to use dir
@tparam table tbl the table that will be converted to a json string and wrote to file

@usage-- Write a lua table as a json to script-outpt/dump
write_json('dump', tbl)

]]
function Common.write_json(path, tbl)
    helpers.write_file(path, helpers.table_to_json(tbl)..'\n', true, 0)
end

--[[-- Calls a require that will not error if the file is not found
@usage local file = opt_require('file.not.present') -- will not cause any error
@tparam string path the path that you want to require
@return the returns from that file or nil, error if not loaded

@usage-- Require a file without causing errors, for when a file might not exist
local Module = opt_require 'expcore.common'

]]
function Common.opt_require(path)
    local success, rtn = pcall(require, path)
    if success then return rtn
    else return nil, rtn end
end

--[[-- Returns the entry that the input stands for: the one with that name in any case, else the only one that starts
with it, else the only one that contains it. Input that could mean several entries is not guessed at
@tparam table options table a of options for the auto complete
@tparam string input string the input that will be completed
@tparam[opt=false] boolean use_key when true the keys of options will be used as the options
@tparam[opt=false] boolean rtn_key when true the the key will be returned rather than the value
@return the list item found that matches the input, nil if there is none or more than one
@treturn table|nil the names that match when there is more than one

@usage-- Get the element that includes "foo"
local value = auto_complete(tbl, "foo")

@usage-- Get the element with a key that includes "foo"
local value = auto_complete(tbl, "foo", true)

@usage-- Get the key with that includes "foo"
local key = auto_complete(tbl, "foo", true, true)

]]
function Common.auto_complete(options, input, use_key, rtn_key)
    if type(input) ~= 'string' then return end
    input = input:lower()
    local starting, containing = {}, {}
    for key, value in pairs(options) do
        local check = use_key and key or value
        -- non-string entries (numbers, tables, ...) can't match text input
        if type(check) == 'string' then
            local name = check:lower()
            local match = { name = check, rtn = rtn_key and key or value }
            if name == input then return match.rtn end
            if name:sub(1, #input) == input then starting[#starting+1] = match end
            if Common.string_contains(name, input) then containing[#containing+1] = match end
        end
    end
    local matches = #starting > 0 and starting or containing
    if #matches == 1 then return matches[1].rtn end
    if #matches == 0 then return end
    local names = {}
    for index, match in ipairs(matches) do names[index] = match.name end
    return nil, names
end

--- Formatting.
-- @section formatting

--[[-- Returns a message with valid chat tags to change its colour
@tparam string message the message that will be in the output
@tparam table color a color which contains r, g, b as its keys
@treturn string the message with the color tags included

@usage-- Use factorio tags to color a chat message
local message = format_chat_colour('Hello, World!', { r=355, g=100, b=100 })

]]
function Common.format_chat_colour(message, color)
    color = color or Colours.white
    local color_tag = '[color='..math.round(color.r, 3)..', '..math.round(color.g, 3)..', '..math.round(color.b, 3)..']'
    return string.format('%s%s[/color]', color_tag, message)
end

--[[-- Returns a message with valid chat tags to change its colour, using localization
@tparam ?string|table message the message that will be in the output
@tparam table color a color which contains r, g, b as its keys
@treturn table the message with the color tags included

@usage-- Use factorio tags and locale strings to color a chat message
local message = format_chat_colour_localized('Hello, World!', { r=355, g=100, b=100 })

]]
function Common.format_chat_colour_localized(message, color)
    color = color or Colours.white
    color = math.round(color.r, 3)..', '..math.round(color.g, 3)..', '..math.round(color.b, 3)
    return {'color-tag', color, message}
end

--- Strip Factorio chat tags ([b], [color=...], [/color], [url=...] ...) from a player-supplied
-- string so it cannot be used to inject styled chat for other players
-- @tparam string text the player-supplied string
-- @treturn string the string with all chat tags removed
function Common.sanitize_chat_string(text)
    if type(text) ~= 'string' then
        return text
    end
    -- Lua patterns have no optional groups, so tags with and without a value are stripped in two passes;
    -- [%w_%-] also covers hyphenated tags such as virtual-signal, space-location and train-stop
    -- repeat until nothing changes so nested input like [co[b]lor=red] cannot reassemble into a tag
    local removed_value, removed_bare
    repeat
        text, removed_value = text:gsub('%[/?[%w_%-]+=[^%]]*%]', '')
        text, removed_bare = text:gsub('%[/?[%w_%-]+%]', '')
    until removed_value == 0 and removed_bare == 0
    return text
end

--- Closes the remote view of a player, so that a teleport moves their body and not only what they look at
-- @tparam LuaPlayer player the player who is about to be teleported
-- @treturn boolean false if the view can't be closed: the player is on a space platform or in a rocket
function Common.leave_remote_view(player)
    if player.controller_type ~= defines.controllers.remote then return true end
    player.exit_remote_view()
    return player.controller_type ~= defines.controllers.remote
end

--- One UTF-8 character: Lua's own string functions count and cut bytes, and e.g. a Chinese character has three
Common.utf8_pattern = '[\0-\127\194-\244][\128-\191]*'

--- Counts the characters in a UTF-8 string
-- @tparam string text the string
-- @treturn number the number of characters
function Common.utf8_len(text)
    local _, count = text:gsub(Common.utf8_pattern, '')
    return count
end

--- Cuts a UTF-8 string to a number of characters, never inside one
-- @tparam string text the string
-- @tparam number max_length the most characters to keep
-- @treturn string the start of the string
function Common.utf8_truncate(text, max_length)
    local count = 0
    for start in text:gmatch('()'..Common.utf8_pattern) do
        count = count + 1
        if count > max_length then return text:sub(1, start - 1) end
    end
    return text
end

--- Describes where a surface is, for planets, space platforms and any other surface
-- @tparam LuaSurface surface the surface to describe
-- @treturn string a rich text icon for the location
-- @treturn LocalisedString the location's name, e.g. "Vulcanus" or "the space platform Alpha"
function Common.surface_location(surface)
    local platform = surface.platform
    if platform then
        return '[img=entity/space-platform-hub]', {'location.platform', platform.name}
    end
    local planet = surface.planet
    if planet then
        return '[planet='..planet.name..']', {'location.planet', planet.prototype.localised_name}
    end
    return '[img=utility/surface_editor_icon]', {'location.surface', surface.name}
end

--- Returns the display name of the actor who performed an action, or '<Server>' when the
-- action has no player (rcon / server-triggered)
-- @tparam[opt] LuaPlayer|string player the acting player or their name
-- @treturn string the display name of the actor
function Common.get_actor_name(player)
    local actor = Game.get_player_from_any(player)
    if actor then
        return actor.name
    end
    if type(player) == 'string' then
        return player
    end
    return '<Server>'
end

--[[-- Returns the players name in the players color
@tparam LuaPlayer player the player to use the name and color of
@tparam[opt=false] boolean raw_string when true a string is returned rather than a localized string
@treturn table the players name with tags for the players color

@usage-- Format a players name using the players color as a string
local message = format_chat_player_name(game.player, true)

]]
function Common.format_chat_player_name(player, raw_string)
    player = Game.get_player_from_any(player)
    local player_name = Common.get_actor_name(player)
    local player_chat_colour = player and player.chat_color or Colours.white
    if raw_string then
        return Common.format_chat_colour(player_name, player_chat_colour)
    else
        return Common.format_chat_colour_localized(player_name, player_chat_colour)
    end
end

--[[-- Will return a value of any type to the player/server console, allows colour for in-game players
@tparam any value a value of any type that will be returned to the player or console
@tparam[opt=defines.colour.white] ?defines.color|string colour the colour of the text for the player, ignored when printing to console
@tparam[opt=game.player] LuaPlayer player  the player that return will go to, if no game.player then returns to server

@usage-- Return a value to the current actor, rcon included
player_return('Hello, World!')

@usage-- Return a value to the current actor, with color
player_return('Hello, World!', 'green')

@usage-- Return to a player other than the current
player_return('Hello, World!', nil, player)

]]
function Common.player_return(value, colour, player)
    -- accept a colour table or a preset name, anything else falls back to white
    colour = Common.type_check(colour, 'table') and colour or Colours[colour] ~= Colours.white and Colours[colour] or Colours.white
    player = player or game.player
    -- converts the value to a string
    local returnAsString
    if Common.type_check(value, 'table') or type(value) == 'userdata' then
        if type(value) == 'userdata' then
            -- value is userdata
            returnAsString = 'Cant Display Userdata'
        -- locale table heuristic: first entry is a dotted key with no spaces, eg 'expcore-commands.command-ran'
        elseif Common.type_check(value[1], 'string') and string.find(value[1], '.+[.].+') and not string.find(value[1], '%s') then
            -- value is a locale string
            returnAsString = value
        -- a metatable with no __tostring still prints as 'table: 0x...', so check the output too
        elseif getmetatable(value) ~= nil and not tostring(value):find('table: 0x') then
            -- value has a tostring meta method
            returnAsString = tostring(value)
        else
            -- value is a table
            returnAsString = table.inspect(value, {depth=5, indent=' ', newline='\n'})
        end
    elseif Common.type_check(value, 'function') then
        -- value is a function
        returnAsString = 'Cant Display Functions'
    else returnAsString = tostring(value) end
    -- returns to the player or the server
    if player then
        -- allows any valid player identifier to be used
        player = Game.get_player_from_any(player)
        if not player then error('Invalid Player given to player_return', 2) end
        -- plays a nice sound that is different to normal message sound
        player.play_sound{path='utility/scenario_message'}
        player.print(returnAsString, {color = colour}) -- 2.x takes PrintSettings, not a bare colour
    else rcon.print(returnAsString) end
end

--[[-- Formats tick into a clean format, denominations from highest to lowest
-- time will use : separates
-- when a denomination is false it will overflow into the next one
@tparam number ticks the number of ticks that represents a time
@tparam table options table a of options to use for the format
@treturn string a locale string that can be used

@usage-- Output: "0h 5m"
local time = format_time(18000, { hours=true, minutes=true, string=true })

@usage-- Output: "0 hours and 5 minutes"
local time = format_time(18000, { hours=true, minutes=true, string=true, long=true })

@usage-- Output: "00:05:00"
local time = format_time(18000, { hours=true, minutes=true, seconds=true, string=true })

@usage-- Output: "--:--:--"
local time = format_time(18000, { hours=true, minutes=true, seconds=true, string=true, null=true })

]]
function Common.format_time(ticks, options)
    -- Sets up the options
    options = options or {
        days=false,
        hours=true,
        minutes=true,
        seconds=false,
        long=false,
        time=false,
        string=false,
        null=false
    }
    -- Basic numbers that are used in calculations
    local max_days, max_hours, max_minutes, max_seconds = ticks/5184000, ticks/216000, ticks/3600, ticks/60
    -- each denomination is the remainder after removing the whole higher ones
    local days, hours = max_days, max_hours-math.floor(max_days)*24
    local minutes, seconds = max_minutes-math.floor(max_hours)*60, max_seconds-math.floor(max_minutes)*60
    -- Handles overflow of disabled denominations
    local rtn_days, rtn_hours, rtn_minutes, rtn_seconds = math.floor(days), math.floor(hours), math.floor(minutes), math.floor(seconds)
    if not options.days then
        rtn_hours = rtn_hours + rtn_days*24
    end
    if not options.hours then
        rtn_minutes = rtn_minutes + rtn_hours*60
    end
    if not options.minutes then
        rtn_seconds = rtn_seconds + rtn_minutes*60
    end
    -- Creates the null time format, does not work with long
    if options.null and not options.long then
        rtn_days='--'
        rtn_hours='--'
        rtn_minutes='--'
        rtn_seconds='--'
    end
    -- Format options
    local suffix = 'time-symbol-'
    local suffix_2 = '-short'
    if options.long then
        suffix = ''
        suffix_2 = ''
    end
    local div = options.string and ' ' or 'time-format.simple-format-tagged'
    if options.time then
        div = options.string and ':' or 'time-format.simple-format-div'
        suffix = false
    end
    -- Adds formatting
    if suffix ~= false then
        if options.string then
            -- format it as a string
            local long = suffix == ''
            rtn_days = long and rtn_days..' days' or rtn_days..'d'
            rtn_hours = long and rtn_hours..' hours' or rtn_hours..'h'
            rtn_minutes = long and rtn_minutes..' minutes' or rtn_minutes..'m'
            rtn_seconds = long and rtn_seconds..' seconds' or rtn_seconds..'s'
        else
            rtn_days = {suffix..'days'..suffix_2, rtn_days}
            rtn_hours = {suffix..'hours'..suffix_2, rtn_hours}
            rtn_minutes = {suffix..'minutes'..suffix_2, rtn_minutes}
            rtn_seconds = {suffix..'seconds'..suffix_2, rtn_seconds}
        end
    elseif not options.null then
        -- weather string or not it has same format
        rtn_days = string.format('%02d', rtn_days)
        rtn_hours = string.format('%02d', rtn_hours)
        rtn_minutes = string.format('%02d', rtn_minutes)
        rtn_seconds = string.format('%02d', rtn_seconds)
    end
    -- The final return is construed
    local rtn
    -- only enabled denominations are kept, joined into a plain string or a locale table
    local append = function(dom, value)
        if dom and options.string then
            rtn = rtn and rtn..div..value or value
        elseif dom then
            rtn = rtn and {div, rtn, value} or value
        end
    end
    append(options.days, rtn_days)
    append(options.hours, rtn_hours)
    append(options.minutes, rtn_minutes)
    append(options.seconds, rtn_seconds)
    return rtn
end

--- Factorio.
-- @section factorio

--[[-- Moves items to the position and stores them in the closest entity of the type given
-- Differs from move_items by accepting a table of LuaItemStack and transferring them into the inventory - not copying
-- Each source stack is reduced by the amount moved out of it, so anything still left in the source afterwards
-- could not be placed (no free position or the chest could not be created) and was not duplicated
@tparam table items items which are to be added to the chests, an array of LuaItemStack
@tparam[opt=nauvis] LuaSurface surface the surface that the items will be moved to
@tparam[opt={0, 0}] table position the position that the items will be moved to {x=100, y=100}
@tparam[opt=32] number radius the radius in which the items are allowed to be placed
@tparam[opt=steel-chest] string chest_type the chest type that the items should be moved into
@treturn LuaEntity the last chest that had items inserted into it
@treturn boolean true when every stack was moved completely, false when some items were left in the source

@usage-- Move all the items in a players inventory into chests at {0, 0}
move_items_stack(game.player.get_main_inventory())

]]
function Common.move_items_stack(items, surface, position, radius, chest_type)
    chest_type = chest_type or 'steel-chest'
    surface = surface or game.surfaces[1]

    if position and type(position) ~= 'table' then
        return nil, false
    end

    -- items may be a plain array of stacks or a LuaInventory (userdata)
    if type(items) ~= 'table' and type(items) ~= 'userdata' then
        return nil, false
    end

    -- Finds all chests of the given type; only neutral ones, as those are the ones this function creates,
    -- so player-owned chests in the area are never filled
    local p = position or {x=0, y=0}
    local r = radius or 32
    -- existing iron chests are reused as well, not just the target chest type
    local entities = surface.find_entities_filtered{area={{p.x - r, p.y - r}, {p.x + r, p.y + r}}, name={chest_type, 'iron-chest'}, force='neutral'} or {}
    local count = #entities
    local current = 0
    local last_entity = nil

    -- Removes the moved amount from the source stack, so the source only ever holds what was not moved
    local function take(item, inserted)
        if inserted >= item.count then
            item.clear()
        else
            item.count = item.count - inserted
        end
    end

    -- ipairs does not work on LuaInventory
    for i = 1, #items do
        local item = items[i]
        if item and item.valid_for_read then
            -- Fill the existing chests, starting from the last one used so items spread across them;
            -- insert can place only part of a stack, so keep going with the remainder
            for j = 1, count do
                local entity = entities[((current + j - 1) % count) + 1]
                if entity.valid then
                    local inserted = entity.insert(item)
                    if inserted > 0 then
                        last_entity = entity
                        current = current + 1
                        take(item, inserted)
                        if not item.valid_for_read then break end
                    end
                end
            end

            -- Whatever is left needs new chests
            while item.valid_for_read do
                local pos = surface.find_non_colliding_position(chest_type, p, r, 1, true)
                if not pos then return last_entity, false end
                local entity = surface.create_entity{name=chest_type, position=pos, force='neutral'}
                if not entity then return last_entity, false end

                count = count + 1
                entities[count] = entity
                last_entity = entity

                local inserted = entity.insert(item)
                -- an empty new chest that takes nothing will never take this item, stop rather than loop
                if inserted == 0 then return last_entity, false end
                take(item, inserted)
            end
        end
    end

    return last_entity, true
end

return Common
