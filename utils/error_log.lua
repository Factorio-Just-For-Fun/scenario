--- Logs the errors that are caught so the rest of the scenario can go on, and passes them on to whoever listens
-- (modules/addons/moderation-feed.lua sends them to the staff channel)
-- @module ErrorLog

local ErrorLog = {}

local listeners = {}

--- Add a function that is called for every caught error; can only be used while files are loading
-- @tparam function listener called with what failed and the error text, which starts with the message and may go on
-- with a traceback. It may run in on_load, where there is no game, and on only some of the peers, so it must not
-- change the game or storage
function ErrorLog.on_error(listener)
    if _LIFECYCLE ~= _STAGE.control then error('can only be called during the control stage', 2) end
    listeners[#listeners + 1] = listener
end

--- Pass an error on without logging it, for errors that are logged in another form
-- @tparam string what what failed, such as 'an event handler'
-- @tparam any err the error, with or without a traceback
function ErrorLog.notify(what, err)
    for _, listener in ipairs(listeners) do
        -- reporting an error must never cause one
        local success, listener_error = pcall(listener, what, tostring(err))
        if not success then log('[ERROR] Error while passing on an error: '..tostring(listener_error)) end
    end
end

--- Log an error, marked with [ERROR] which the smoke test looks for, and pass it on
-- @tparam string what what failed, such as 'an event handler'
-- @tparam any err the error, with a traceback
function ErrorLog.report(what, err)
    log('[ERROR] Error in '..what..':\n\t'..tostring(err))
    ErrorLog.notify(what, err)
end

return ErrorLog
