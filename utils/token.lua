local Token = {}

local tokens = {}

local counter = 0

-- The registration site in load order, used to build a signature that detects
-- when the token sequence changed between runs (see Token.signature)
local sites = {}

--- Assigns a unique id for the given var.
-- This function cannot be called after on_init() or on_load() has run as that is a desync risk.
-- Typically this is used to register functions, so the id can be stored in the global table
-- instead of the function. This is because closures cannot be safely stored in the global table.
-- @param  var<any>
-- @return number the unique token for the variable.
function Token.register(var)
    if _LIFECYCLE == 8 then
        error('Calling Token.register after on_init() or on_load() has run is a desync risk.', 2)
    end

    counter = counter + 1

    tokens[counter] = var

    local info = debug.getinfo(2, 'Sl')
    sites[counter] = (info.source or '?')..':'..tostring(info.linedefined)

    return counter
end

function Token.get(token_id)
    return tokens[token_id]
end

--- The number of functions registered during this run
-- @treturn number the number of registered functions
function Token.count()
    return counter
end

--- A deterministic signature of the registration sequence
-- Stable between runs only if the exact same functions were registered in the
-- exact same order; used to verify that tokens persisted in storage still
-- resolve to the correct functions (see utils.task)
-- @treturn string the signature
function Token.signature()
    return table.concat(sites, '\x1f')
end

storage.tokens = {}

function Token.register_global(var)
    local c = #storage.tokens + 1

    storage.tokens[c] = var

    return c
end

function Token.get_global(token_id)
    return storage.tokens[token_id]
end

return Token
