local Token = {}

-- In-memory map of token id -> variable, rebuilt fresh on every run (see Token.register)
local tokens = {}

-- Next token id to hand out; in-memory, restarts at 0 each run
local counter = 0

--- Assigns a unique id for the given var.
-- This function can only be called in the control stage (while files are loading); anything else is a desync risk.
-- Typically this is used to register functions, so the id can be stored in the global table
-- instead of the function. This is because closures cannot be safely stored in the global table.
-- @param  var<any>
-- @return number the unique token for the variable.
function Token.register(var)
    if _LIFECYCLE ~= _STAGE.control then
        error('Calling Token.register outside the control stage is a desync risk: on_init runs only on the peer that created the map and on_load only on peers that load it, so registrations made there differ between peers.', 2)
    end

    counter = counter + 1

    tokens[counter] = var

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

return Token
