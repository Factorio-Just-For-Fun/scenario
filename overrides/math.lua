--luacheck:ignore global math
-- Utility additions to the math table (not part of the standard Lua 5.3 library)

-- rounds num to idp decimal places (idp defaults to 0 when nil)
math.round = function(num, idp)
    local mult = 10 ^ (idp or 0)
    return math.floor(num * mult + 0.5) / mult
end

-- the patched math table (callers ignore the return value)
return math