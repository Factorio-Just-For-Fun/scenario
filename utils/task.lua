--- Threading simulation module
-- Task.sleep()
-- @author Valansch and Grilledham
-- github: https://github.com/Refactorio/RedMew
-- ======================================================= --

local Queue = require 'utils.queue' --- @dep utils.queue
local PriorityQueue = require 'utils.priority_queue' --- @dep utils.priority_queue
local Event = require 'utils.event' --- @dep utils.event
local Token = require 'utils.token' --- @dep utils.token
local ErrorLog = require 'utils.error_log' --- @dep utils.error_log

local trace = debug.traceback

local Task = {}

-- Persistent async state, all kept in Factorio's storage table so it survives a reload.
-- These are new-game defaults: storage is empty while control.lua runs, and on a loaded save the
-- save's values replace them after this chunk runs, so nothing here resets a running game.
storage.callbacks = PriorityQueue.new()  -- min-heap of pending timeouts, earliest due time at the root
storage.task_queue = Queue.new()         -- FIFO queue of split-up tasks to run
storage.total_task_weight = 0            -- sum of weights currently queued; drives the task-per-tick budget
storage.task_queue_speed = 1             -- multiplier applied to the task-per-tick budget
storage.tpt = 1                          -- cached "tasks per tick" budget, recomputed every 300 ticks (5s at 60 ticks/s)

-- Heap ordering for timeouts: the callback with the earliest due time ranks first (min-heap root).
local function comp(a, b)
    return a.time < b.time
end

-- Recompute the budget when the backlog is large: a bigger total_task_weight earns a bigger budget so
-- heavy split-up work drains faster without blocking a single tick.
local function get_task_per_tick()
    if game.tick % 300 == 0 then
        local size = storage.total_task_weight
        -- budget grows with log10 of the backlog (size + 1 keeps log valid at 0), floored to >= 1
        storage.tpt = math.floor(math.log(size + 1, 10)) * storage.task_queue_speed
        if storage.tpt < 1 then
            storage.tpt = 1
        end
    end
    return storage.tpt
end

-- True only while on_tick is firing due timeouts (set and cleared within one tick, never saved)
local firing_timeouts = false

-- on_tick driver: run a budget's worth of queued tasks, then fire every timeout whose due tick has passed.
local function on_tick()
    local queue = storage.task_queue
    -- tasks that asked to run again: put back at the end of the queue after this tick's pass, so each
    -- runs at most once per tick and the tasks behind it get their turn instead of waiting for it to finish
    local run_again
    for _ = 1, get_task_per_tick() do
        local task = Queue.peek(queue)
        if task == nil then break end
        -- result is error if not success else result is a boolean for if the task should stay in the queue.
        local success, result = xpcall(Token.get(task.func_token), trace, task.params)
        Queue.pop(queue)
        if not success then
            -- task threw: log it (or re-raise in _DEBUG), then drop it and account for its weight
            storage.total_task_weight = storage.total_task_weight - task.weight
            if _DEBUG then
                error(result)
            else
                ErrorLog.report('a queued task', result)
            end
        elseif not result then
            -- task signalled it is done (returned false/nil): drop it and account for its weight
            storage.total_task_weight = storage.total_task_weight - task.weight
        else
            run_again = run_again or {}
            run_again[#run_again + 1] = task
        end
    end
    if run_again then
        for _, task in ipairs(run_again) do
            Queue.push(queue, task)
        end
    end

    local callbacks = storage.callbacks
    local callback = PriorityQueue.peek(callbacks)
    firing_timeouts = true
    while callback ~= nil and game.tick >= callback.time do
        -- timeouts are one-shot: fire each that is due, then pop it off the heap
        local success, result = xpcall(Token.get(callback.func_token), trace, callback.params)
        if not success then
            if _DEBUG then
                error(result)
            else
                ErrorLog.report('a timeout', result)
            end
        end
        PriorityQueue.pop(callbacks, comp)
        callback = PriorityQueue.peek(callbacks)
    end
    firing_timeouts = false
end

--- Allows you to set a timer (in ticks) after which the tokened function will be run with params given as an argument
-- Cannot be called before init
-- @param ticks <number>
-- @param func_token <number> a token for a function store via the token system
-- @param params <any> the argument to send to the tokened function
function Task.set_timeout_in_ticks(ticks, func_token, params)
    if not game then
        error('cannot call when game is not available', 2)
    end
    -- a timeout set while timeouts are firing must wait at least a tick: one due now would be picked up by
    -- the same loop, and a callback that re-arms itself with 0 ticks would never let the tick finish
    if firing_timeouts and ticks < 1 then ticks = 1 end
    local time = game.tick + ticks
    local callback = {time = time, func_token = func_token, params = params}
    PriorityQueue.push(storage.callbacks, callback, comp)
end

--- Queueing allows you to split up heavy tasks which don't need to be completed in the same tick.
-- Queued tasks are generally run 1 per tick. If the queue backs up, more tasks will be processed per tick.
-- @param func_token <number> a token for a function stored via the token system
-- If this function returns `true` it will run again on a later tick, after the tasks queued behind it (see weight)
-- @param params <any> the argument to send to the tokened function
-- @param weight <number> (defaults to 1) weight is the number of ticks a task is expected to take.
-- Ex. if the task is expected to repeat multiple times (ie. the function returns true and loops several ticks)
function Task.queue_task(func_token, params, weight)
    weight = weight or 1
    storage.total_task_weight = storage.total_task_weight + weight
    Queue.push(storage.task_queue, {func_token = func_token, params = params, weight = weight})
end

Event.add(defines.events.on_tick, on_tick)

return Task
