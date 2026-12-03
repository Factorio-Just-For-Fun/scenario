local Token = {}

-- In-memory map of token id -> variable, rebuilt fresh on every run (see Token.register)
local tokens = {}

-- Next token id to hand out; in-memory, restarts at 0 each run
local counter = 0

-- The registration site (source:call line) in load order, used to build a signature that detects
-- when the token sequence changed between runs (see Token.signature)
local sites = {}

--- Assigns a unique id for the given var.
-- This function can only be called in the control stage (while files are loading); anything else is a desync risk.
-- Typically this is used to register functions, so the id can be stored in the global table
-- instead of the function. This is because closures cannot be safely stored in the global table.
-- @param  var<any>
-- @param  label<string|nil> optional name added to the signature site; pass one when the same line
-- registers many functions (e.g. a helper that registers on behalf of its callers)
-- @return number the unique token for the variable.
function Token.register(var, label)
    if _LIFECYCLE ~= _STAGE.control then
        error('Calling Token.register outside the control stage is a desync risk: on_init runs only on the peer that created the map and on_load only on peers that load it, so registrations made there differ between peers.', 2)
    end

    counter = counter + 1

    tokens[counter] = var

    -- Level 2 is the code that called Token.register (Async.register is the same function, so
    -- there's no wrapper frame). Use the call-site line (currentline), not linedefined: linedefined
    -- is the enclosing function's start line, which is 0 for every top-level registration in a file,
    -- so swapping two registrations wouldn't change the signature. Trade-off: any line shift in a
    -- registering file now also counts as a change, so queued tasks are dropped on that restart.
    local info = debug.getinfo(2, 'Sl')
    sites[counter] = (info.source or '?')..':'..tostring(info.currentline)..(label and ':'..label or '')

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

return Token
