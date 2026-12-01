local Event = require 'utils.event_core' --- @dep utils.event_core
local Token = require 'utils.token' --- @dep utils.token

-- Register helper tables that must survive a save/load in Factorio's persistent storage.
local Global = {}

local concat = table.concat

-- Maps token to "token - filepath" for the debug global views
local names = {}
Global.names = names

-- Persist tbl in storage and re-bind the caller's local reference after a load.
-- tbl is stored in storage.tokens; on a loaded save, callback runs in on_load with the (possibly
-- modified) stored table so the caller re-points its local at the live data. On a fresh game the
-- caller's local already IS the stored table, so no re-bind is needed. Must run in the control
-- stage so the storage slot order stays deterministic and the on_load handler is set up in time.
function Global.register(tbl, callback)
    if _LIFECYCLE ~= _STAGE.control then
        error('can only be called during the control stage', 2)
    end
    local filepath = _C.caller_file(2)
    local token = Token.register_global(tbl)

    -- record the registration site so the debug global view can show where tbl came from
    names[token] = concat {token, ' - ', filepath}

    Event.on_load(
        function()
            -- on a loaded save, re-bind to the table that came back from storage
            callback(Token.get_global(token))
        end
    )
end

-- Like register, but also seeds the table on a fresh game.
-- On a new save (on_init): init_handler(tbl) runs first to populate tbl, then callback(tbl).
-- On a loaded save (on_load): only callback runs, with the re-loaded table. Exactly one of the
-- two fires, since on_init and on_load are mutually exclusive.
function Global.register_init(tbl, init_handler, callback)
    if _LIFECYCLE ~= _STAGE.control then
        error('can only be called during the control stage', 2)
    end
    local filepath = _C.caller_file(2)
    local token = Token.register_global(tbl)

    names[token] = concat {token, ' - ', filepath}

    Event.on_init(
        function()
            -- fresh game: seed the table, then hand it to the caller
            init_handler(tbl)
            callback(tbl)
        end
    )

    Event.on_load(
        function()
            -- loaded save: re-bind to the table that came back from storage
            callback(Token.get_global(token))
        end
    )
end

return Global
