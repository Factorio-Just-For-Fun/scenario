local Event = require 'utils.event_core' --- @dep utils.event_core

-- Register helper tables that must survive a save/load in Factorio's persistent storage.
--
-- Each table is stored by a stable name, storage.globals['<file>#<n>'], where <file> is the
-- registering file and <n> counts the registrations made from that file. Adding, removing or
-- reordering modules (e.g. in config/_file_loader.lua) therefore no longer hands a module another
-- module's data on an existing save; only reordering the Global.register calls inside one file does.
local Global = {}

-- Maps key -> key for the debug global view (keys already read as "file#n")
local names = {}
Global.names = names

-- Fresh game: the tables registered at control time are the stored ones. On a loaded save this
-- whole table is replaced by the save's copy.
storage.globals = {}

-- Registrations per file, for the "#n" part of the key
local file_counts = {}

--- Builds the stable key for a registration made from the function at the given stack level
-- _C.registration_key (expcore/common.lua) makes keys of the same form with counters of its own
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
    local entry = { key = key, tbl = tbl }
    storage.globals[key] = tbl
    names[key] = key
    return entry
end

--- The table a loaded save holds for an entry (read only: runs in on_load)
-- Scenario code never changes on an existing world, so the save always has every key
local function loaded_table(entry)
    return storage.globals[entry.key]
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

--- Get a registered table by its key ("file#n"), used by the debug global view
function Global.get(key)
    return storage.globals[key]
end

return Global
