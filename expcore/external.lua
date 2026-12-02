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

-- cached references to storage.ext and its var field, set by External.valid()
local ext, var

local External = {}

--[[-- Checks that local links are valid, will try to add the links if invalid
@treturn boolean If the external data is valid, if false you should not call any other methods from External

@usage-- Check that external data is valid
if not External.valid() then
    -- error code here
end

]]
function External.valid()
    if storage.ext == nil then return false end
    if ext == storage.ext and var == ext.var then
        return var ~= nil
    else
        ext = storage.ext
        var = ext.var
        return var ~= nil
    end
end

--[[-- Gets the ups of the current server
@usage-- Get the ups of the current server
local server_ups = External.get_server_ups()

]]
function External.get_server_ups()
    assert(var, 'No external data was found, use External.valid() to ensure external data exists.')
    return assert(var.server_ups, 'No server ups was found, please ensure that the external service is running')
end

--- Module return
return External