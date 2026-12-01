--luacheck:ignore global print
-- Factorio's built-in print() only writes to stdout (visible when the server
-- is run from a terminal), never to the log file. This override re-routes
-- print() through log() so plain print calls actually land in the server log.
local locale_string = {'', '[PRINT] ', nil} -- LocalisedString: log() renders its string entries concatenated, giving a '[PRINT] ' prefix
local raw_print = print -- the original print, kept so it can be returned below

-- Note: unlike standard print, only the first argument is logged
function print(str)
    locale_string[3] = str
    log(locale_string)
end

-- returns the original print; control.lua ignores the return value
return raw_print