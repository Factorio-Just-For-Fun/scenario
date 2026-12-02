local Event = require 'utils.event_core' --- @dep utils.event_core

-- Register helper tables that must survive a save/load in Factorio's persistent storage.
--
-- Each table is stored by a stable name, storage.globals['<file>#<n>'], where <file> is the
-- registering file and <n> counts the registrations made from that file. Adding, removing or
-- reordering modules (e.g. in config/_file_loader.lua) therefore no longer hands a module another
-- module's data on an existing save; only reordering the Global.register calls inside one file does.
--
-- Saves made before this scheme stored the tables positionally in storage.tokens[<slot>], in
-- registration order. Those are read by position on load (which assumes the module set has not
-- changed since that save, as the old scheme already required) and moved to the named store on the
-- first tick.
local Global = {}

-- Maps key -> key for the debug global view (keys already read as "file#n")
local names = {}
Global.names = names

-- Fresh game: the tables registered at control time are the stored ones. On a loaded save this
-- whole table is replaced by the save's copy (or is nil for a save from before named globals).
storage.globals = {}

-- Registration order: { key = string, tbl = control-time table, loaded = table handed to the callback on load }
local registered = {}
local file_counts = {}

--- Builds the stable key for a registration made from the function at the given stack level
local function make_key(level)
    local source = debug.getinfo(level, 'S').source
    local file = source:match('__level__/(.+)%.lua$') or source
    local n = (file_counts[file] or 0) + 1
    file_counts[file] = n
    return file..'#'..n
end

--- Adds a registration and returns its entry; level is the stack level of the registering file
local function add_entry(tbl, level)
    if _LIFECYCLE ~= _STAGE.control then
        error('can only be called during the control stage', level)
    end
    local key = make_key(level + 1)
    local entry = { key = key, tbl = tbl, index = #registered + 1 }
    registered[entry.index] = entry
    storage.globals[key] = tbl
    names[key] = key
    return entry
end

--- The table a loaded save holds for an entry (read only: runs in on_load)
-- A registration the save does not know yet (a module added since) keeps its fresh control-time table,
-- which the first-tick migration then puts into storage.
local function loaded_table(entry)
    local globals = storage.globals
    local tbl
    if globals then
        tbl = globals[entry.key]
    else
        local tokens = storage.tokens -- legacy positional store
        tbl = tokens and tokens[entry.index]
    end
    entry.loaded = tbl or entry.tbl
    return entry.loaded
end

--- Persist tbl in storage and re-bind the caller's local reference after a load.
-- On a fresh game the caller's local already IS the stored table, so no re-bind is needed. On a loaded
-- save, callback runs in on_load with the stored table so the caller re-points its local at the live data.
-- Must run in the control stage.
-- @tparam table tbl the table to persist
-- @tparam function callback called with the stored table on load
function Global.register(tbl, callback)
    local entry = add_entry(tbl, 3)
    Event.on_load(function()
        callback(loaded_table(entry))
    end)
end

--- Like register, but also seeds the table on a fresh game.
-- On a new save (on_init): init_handler(tbl) runs first to populate tbl, then callback(tbl).
-- On a loaded save (on_load): only callback runs, with the re-loaded table. Exactly one of the
-- two fires, since on_init and on_load are mutually exclusive.
function Global.register_init(tbl, init_handler, callback)
    local entry = add_entry(tbl, 3)
    Event.on_init(function()
        init_handler(tbl)
        callback(tbl)
    end)
    Event.on_load(function()
        callback(loaded_table(entry))
    end)
end

--- Get a registered table by its key ("file#n"), used by the debug global view
function Global.get(key)
    return storage.globals and storage.globals[key]
end

-- First tick after a load: put every table that is not yet in the named store there (legacy saves and
-- registrations added since the save), then drop the legacy positional store. The tables moved are the
-- same objects the modules were re-bound to, so nothing written before this runs is lost. The decision
-- to write depends only on storage, so a client that joins later (whose save already has every key)
-- writes nothing.
local migrated = false
Event.on_init(function() migrated = true end)
Event.add(defines.events.on_tick, function()
    if migrated then return end
    migrated = true
    local globals = storage.globals
    if not globals then
        globals = {}
        storage.globals = globals
    end
    for _, entry in ipairs(registered) do
        if globals[entry.key] == nil then
            globals[entry.key] = entry.loaded or entry.tbl
        end
    end
    if storage.tokens ~= nil then
        storage.tokens = nil
    end
end)

return Global
