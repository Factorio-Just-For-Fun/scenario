--luacheck:ignore global math
-- Native trig captured before replacing it, otherwise the override would recurse
local _sin = math.sin
local _cos = math.cos

-- math.sin/math.cos are replaced to quantize the result to 7 decimal places.
-- This is a deliberate desync fix: it absorbs small platform/FP differences in
-- the underlying libm result so every instance computes the same value.
math.sin = function(x)
    return math.floor(_sin(x) * 10000000 + 0.5) / 10000000
end

math.cos = function(x)
    return math.floor(_cos(x) * 10000000 + 0.5) / 10000000
end

-- Utility additions to the math table (not part of the standard Lua 5.3 library)

-- rounds num to idp decimal places (idp defaults to 0 when nil)
math.round = function(num, idp)
    local mult = 10 ^ (idp or 0)
    return math.floor(num * mult + 0.5) / mult
end

-- clamps num into the range [min, max]
math.clamp = function(num, min, max)
    if num < min then
        return min
    elseif num > max then
        return max
    else
        return num
    end
end

-- the patched math table (callers ignore the return value)
return math