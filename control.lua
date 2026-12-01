
--- Please go to ./config if you want to change settings, each file is commented with what it does
-- if it is not in ./config then you should not attempt to change it unless you know what you are doing
-- all files which are loaded (including the config files) are present in ./config/_file_loader.lua
-- this file is the landing point for all scenarios please DO NOT edit directly, further comments are to aid development

log('[START] -----| Explosive Gaming Scenario Loader |-----')
log('[INFO] Setting up lua environment')

-- Require the global overrides
require 'overrides.stages' -- defines the _STAGE ids and the initial _LIFECYCLE; runtime checks guard on _LIFECYCLE == 8
require 'overrides.print' -- re-routes print() through log() so it reaches the server log (built-in print() only writes to stdout)
require 'overrides.math' -- adds math.round/math.clamp and quantizes math.sin/math.cos for deterministic results across instances
require 'overrides.table' -- adds a lot of utility functions to the table module (merge_table, remove_element, keysort, ...)
storage.version = require 'overrides.version' -- stores the scenario/upstream version metadata in the persistent storage table
inspect = require 'overrides.inspect' -- vendored inspect.lua: human-readable rendering of values/tables (also exposed as table.inspect by overrides.table)
_C = require 'expcore.common' -- shared helper library (type checks, runtime guards, print helpers) used across modules
-- debug switch: when true, event/task handler errors are re-raised as hard errors instead of being caught and logged (utils/event_core.lua, utils/task.lua)
_DEBUG = false

-- Please go to config/_file_loader.lua to edit the files that are loaded
log('[INFO] Reading loader config')
local files = require 'config._file_loader'

-- Error handler for loading files: distinguishes a missing file from other load
-- failures, logs both, and records them for the abort report below
local errors = {}
local error_count = 0
local error_format = '[ERROR] %s :: %s'
local currently_loading = nil -- module currently being loaded; read by error_handler
local function error_handler(err)
    error_count = error_count + 1
    if err:find('module '..currently_loading..' not found;', nil, true) then
        log('[ERROR] File not found: '..currently_loading)
        errors[error_count] = error_format:format(currently_loading, err)
    else
        log('[ERROR] Failed to load: '..currently_loading)
        errors[error_count] = debug.traceback(error_format:format(currently_loading, err))
    end
end

-- Loads all files from the config and logs that they are loaded
local total_file_count = string.format('%3d', #files)
for index, path in ipairs(files) do
    currently_loading = path
    log(string.format('[INFO] Loading file %3d/%s (%s)', index, total_file_count, path))
    xpcall(require, error_handler, path)
end

-- If any module failed to load, the async token sequence (utils/token) is
-- shifted compared to a healthy run, so tasks and timeouts persisted in
-- storage would resolve to the wrong functions. Abort the startup instead of
-- running desynced.
if error_count > 0 then
    log('[ERROR] All files loaded with '..error_count..' errors:')
    for _, error in ipairs(errors) do log(error) end
    error('Aborting startup: '..error_count..' module(s) failed to load (see errors above); continuing would desync the async task system.')
end

log('[INFO] All files loaded with 0 errors')

-- Override the default require; require can no longer load new scripts.
-- Installed last on purpose: installing the override itself needs the original require.
log('[INFO] Require Overwrite! No more requires can be made!')
require 'overrides.require'

log('[END] -----| Explosive Gaming Scenario Loader |-----')