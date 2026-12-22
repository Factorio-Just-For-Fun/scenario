--- JSON for the tests: enough for the shapes in player data, keys sorted so output can be compared
-- @module tests.json

local escapes = { ['"'] = '\\"', ['\\'] = '\\\\', ['\n'] = '\\n', ['\r'] = '\\r', ['\t'] = '\\t' }
local function encode(value)
    if type(value) == 'string' then
        return '"'..value:gsub('[%c"\\]', function(c) return escapes[c] or string.format('\\u%04x', c:byte()) end)..'"'
    elseif type(value) ~= 'table' then
        return tostring(value)
    end
    local parts = {}
    if #value > 0 then
        for _, v in ipairs(value) do parts[#parts+1] = encode(v) end
        return '['..table.concat(parts, ',')..']'
    end
    local keys = {}
    for key in pairs(value) do keys[#keys+1] = tostring(key) end
    table.sort(keys)
    for _, key in ipairs(keys) do parts[#parts+1] = encode(key)..':'..encode(value[key]) end
    return '{'..table.concat(parts, ',')..'}'
end

local unescapes = { b = '\b', f = '\f', n = '\n', r = '\r', t = '\t' }
local literals = { ['true'] = true, ['false'] = false }
local function decode(text)
    local pos = 1
    local decode_value
    local function peek()
        pos = text:find('%S', pos) or #text + 1
        return text:sub(pos, pos)
    end
    local function take(expected)
        assert(peek() == expected, 'invalid json')
        pos = pos + 1
    end
    local function decode_string()
        take('"')
        local out = {}
        while true do
            local c = text:sub(pos, pos)
            assert(c ~= '', 'invalid json')
            pos = pos + 1
            if c == '"' then return table.concat(out) end
            if c == '\\' then
                c = text:sub(pos, pos)
                pos = pos + 1
                if c == 'u' then
                    c = utf8.char(tonumber(text:sub(pos, pos + 3), 16))
                    pos = pos + 4
                else
                    c = unescapes[c] or c
                end
            end
            out[#out+1] = c
        end
    end
    local function decode_list(close, read_item)
        local rtn = {}
        pos = pos + 1
        if peek() == close then pos = pos + 1 return rtn end
        while true do
            read_item(rtn)
            if peek() == close then pos = pos + 1 return rtn end
            take(',')
        end
    end
    function decode_value()
        local c = peek()
        if c == '{' then
            return decode_list('}', function(rtn)
                local key = decode_string()
                take(':')
                rtn[key] = decode_value()
            end)
        elseif c == '[' then
            return decode_list(']', function(rtn) rtn[#rtn+1] = decode_value() end)
        elseif c == '"' then
            return decode_string()
        end
        local word = text:match('^[%w%.%+%-]+', pos)
        assert(word, 'invalid json')
        pos = pos + #word
        if word == 'null' then return nil end
        if literals[word] ~= nil then return literals[word] end
        return assert(tonumber(word), 'invalid json')
    end
    local value = decode_value()
    assert(peek() == '', 'invalid json')
    return value
end

return { encode = encode, decode = decode }
