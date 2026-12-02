local Token = {}

-- In-memory map of token id -> variable, rebuilt fresh on every run (see Token.register)
local tokens = {}

-- Next token id to hand out; in-memory, restarts at 0 each run
local counter = 0

-- The registration site (source:call line) in load order, used to build a signature that detects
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

    -- Level 2 is the code that called Token.register (Async.register is the same function, so
    -- there's no wrapper frame). Use the call-site line (currentline), not linedefined: linedefined
    -- is the enclosing function's start line, which is 0 for every top-level registration in a file,
    -- so swapping two registrations wouldn't change the signature. Trade-off: any line shift in a
    -- registering file now also counts as a change, so queued tasks are dropped on that restart.
    local info = debug.getinfo(2, 'Sl')
    sites[counter] = (info.source or '?')..':'..tostring(info.currentline)

    return counter
end

--- Resolve a token id back to the variable it was registered with.
-- @param  token_id<number>
-- @return the variable registered under this token, or nil if the id is unknown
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

-- Persistent store for Token.register_global, reset at control time so slot ids stay deterministic.
-- This is a separate namespace from the in-memory `tokens` map used by Token.register.
storage.tokens = {}

--- Register a variable in the persistent global table and return a stable slot id.
-- Unlike Token.register the id lives in storage, so it survives save/load and can itself be
-- stored in another global; re-fetch the value any time with Token.get_global.
-- @param  var<any>
-- @return number the stable token (slot) for the variable
function Token.register_global(var)
    local c = #storage.tokens + 1

    storage.tokens[c] = var

    return c
end

--- Fetch a variable previously registered with Token.register_global.
-- @param  token_id<number>
-- @return the variable stored at this slot, or nil if the id is unknown
function Token.get_global(token_id)
    return storage.tokens[token_id]
end

return Token
