-- FIFO queue with O(1) push/peek/pop, safe to persist in Factorio's storage table.
-- Elements occupy the contiguous index range [_head+1, _tail] (empty when _head == _tail);
-- both pointers only ever decrement, so existing elements are never shifted (push writes below 0).
local Queue = {}

-- Create an empty queue to be used with the other Queue.* functions.
function Queue.new()
    -- _head: next push slot (write pointer); _tail: FIFO head (read pointer). Both start at 0.
    local queue = {_head = 0, _tail = 0}
    return queue
end

-- Push element to the back of the queue (queue is a table from Queue.new).
function Queue.push(queue, element)
    -- write at the current head, then step the head pointer down; never shifts existing elements
    local index = queue._head
    queue[index] = element
    queue._head = index - 1
end

-- Return the front (oldest) element without removing it, or nil if the queue is empty.
function Queue.peek(queue)
    return queue[queue._tail]
end

-- Remove and return the front (oldest) element, or nil if the queue is empty.
function Queue.pop(queue)
    -- read from the tail (FIFO head) and clear the slot so persisted storage drops the value
    local index = queue._tail

    local element = queue[index]
    queue[index] = nil

    -- only step the tail pointer when an element was present, so an empty pop is a no-op
    if element then
        queue._tail = index - 1
    end
    return element
end

return Queue
