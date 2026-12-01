-- This module exists to break the circular dependency between event.lua and storage.lua.
-- It is not expected that any user code would require this module instead event.lua should be required.
--
-- It is the low-level dispatcher that event.lua wraps with safety checks: it keeps one handler
-- list per event and calls script.on_* only once per event, so any number of handlers can be
-- attached to the same event (which script.on_event alone does not allow).

local Public = {}

-- Sentinel "event names" for on_init/on_load: negative ids that can never collide with a real
-- defines.events.* id, so they can live in event_handlers alongside real events.
local init_event_name = -1
local load_event_name = -2

-- map of event_name to handlers[]
local event_handlers = {}
-- map of nth_tick to handlers[]
local on_nth_tick_event_handlers = {}

-- Cache the globals we use in the hot dispatch path so handlers do not pay a global lookup each call
local trace = debug.traceback
local xpcall = xpcall
local log = log
local script_on_event = script.on_event
local script_on_nth_tick = script.on_nth_tick

-- Log an errored handler with its traceback, then let the remaining handlers still run.
local function handler_error(err)
    log('\n\t'..trace(err))
end

-- Run every handler for an event. In _DEBUG handlers run bare so errors surface while developing;
-- otherwise each is wrapped in xpcall so one throwing handler cannot stop the rest.
local function call_handlers(handlers, event)
    if _DEBUG then
        for i = 1, #handlers do
            local handler = handlers[i]
            handler(event)
        end
    else
        for i = 1, #handlers do
            xpcall(handlers[i], handler_error, event)
        end
    end
end

-- script.on_event callback: dispatch a named event to every handler registered for it.
local function on_event(event)
    local handlers = event_handlers[event.name]
    call_handlers(handlers, event)
end

-- script.on_init callback: run the registered init handlers, then clear the one-shot init/load
-- tables (on_init and on_load are mutually exclusive, so whichever runs drops both) and enter runtime.
local function on_init()
    _LIFECYCLE = 5 -- on_init
    log('[INFO] Entering on_init')
    local handlers = event_handlers[init_event_name]
    call_handlers(handlers)

    event_handlers[init_event_name] = nil
    event_handlers[load_event_name] = nil

    _LIFECYCLE = 8 -- Runtime
    log('[INFO] Entering runtime')
end

-- script.on_load callback: run the registered load handlers, then clear the one-shot init/load
-- tables and enter runtime (same teardown as on_init since the two never both run).
local function on_load()
    _LIFECYCLE = 6 -- on_load
    log('[INFO] Entering on_load')
    local handlers = event_handlers[load_event_name]
    call_handlers(handlers)

    event_handlers[init_event_name] = nil
    event_handlers[load_event_name] = nil

    _LIFECYCLE = 8 -- Runtime
    log('[INFO] Entering runtime')
end

-- script.on_nth_tick callback: dispatch a tick event to the handlers registered for that nth_tick.
local function on_nth_tick_event(event)
    local handlers = on_nth_tick_event_handlers[event.nth_tick]
    call_handlers(handlers, event)
end

--- Do not use this function, use Event.add instead as it has safety checks.
-- Low-level: attach handler to event_name; subscribes script.on_event once for the first handler.
-- @tparam number event_name a defines.events.* id (or a custom event name)
-- @tparam function handler the handler to run for that event
function Public.add(event_name, handler)
    local handlers = event_handlers[event_name]
    if not handlers then
        event_handlers[event_name] = {handler}
        script_on_event(event_name, on_event)
    else
        table.insert(handlers, handler)
        if #handlers == 1 then
            script_on_event(event_name, on_event)
        end
    end
end

--- Do not use this function, use Event.on_init instead as it has safety checks.
-- Low-level: attach handler to the one-shot script.on_init event.
-- @tparam function handler the handler to run during on_init
function Public.on_init(handler)
    local handlers = event_handlers[init_event_name]
    if not handlers then
        event_handlers[init_event_name] = {handler}
        script.on_init(on_init)
    else
        table.insert(handlers, handler)
        if #handlers == 1 then
            script.on_init(on_init)
        end
    end
end

--- Do not use this function, use Event.on_load instead as it has safety checks.
-- Low-level: attach handler to the one-shot script.on_load event.
-- @tparam function handler the handler to run during on_load
function Public.on_load(handler)
    local handlers = event_handlers[load_event_name]
    if not handlers then
        event_handlers[load_event_name] = {handler}
        script.on_load(on_load)
    else
        table.insert(handlers, handler)
        if #handlers == 1 then
            script.on_load(on_load)
        end
    end
end

--- Do not use this function, use Event.on_nth_tick instead as it has safety checks.
-- Low-level: attach handler to run every `tick`-th tick (the script.on_nth_tick event).
-- @tparam number tick the tick interval; handler runs when game.tick % tick == 0
-- @tparam function handler the handler to run for that nth tick
function Public.on_nth_tick(tick, handler)
    local handlers = on_nth_tick_event_handlers[tick]
    if not handlers then
        on_nth_tick_event_handlers[tick] = {handler}
        script_on_nth_tick(tick, on_nth_tick_event)
    else
        table.insert(handlers, handler)
        if #handlers == 1 then
            script_on_nth_tick(tick, on_nth_tick_event)
        end
    end
end

return Public
