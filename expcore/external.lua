--[[-- Core Module - External
- A module used to make accessing externally set data easier.
@core External
@alias External

@usage-- Reading the server ups set by the external service
local External = require 'expcore.external' --- @dep expcore.external

if External.valid() then
    game.print('Server UPS: '..External.get_server_ups())
end

]]

local External = {}

-- Always read through storage: a module-local cache of storage.ext would be set on the server and
-- unset on a client that joined later, and any game state written based on it would desync

--- Returns storage.ext.var, or nil when the external service has not set it
local function get_var()
    local ext = storage.ext
    return ext and ext.var
end

--[[-- Checks that the external data is present
@treturn boolean If the external data is valid, if false you should not call any other methods from External

@usage-- Check that external data is valid
if not External.valid() then
    -- error code here
end

]]
function External.valid()
    return get_var() ~= nil
end

--[[-- Gets the ups of the current server
@usage-- Get the ups of the current server
local server_ups = External.get_server_ups()

]]
function External.get_server_ups()
    local var = assert(get_var(), 'No external data was found, use External.valid() to ensure external data exists.')
    return assert(var.server_ups, 'No server ups was found, please ensure that the external service is running')
end

return External
