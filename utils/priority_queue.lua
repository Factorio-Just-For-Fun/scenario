-- Binary min-heap stored in a 1-based array, where index 1 is the highest-priority element.
-- "Higher priority" means lower under comp: comp(a, b) is true when a should rank before b.
local PriorityQueue = {}

-- Create an empty heap to be used with the other PriorityQueue.* functions.
function PriorityQueue.new()
    return {}
end

-- Default ordering: natural "less than", giving a min-heap (smallest value at the root).
local function default_comp(a, b)
    return a < b
end

-- Sift the element just added at index #queue up towards the root, restoring heap order.
local function HeapifyFromEndToStart(queue, comp)
    comp = comp or default_comp
    local pos = #queue
    while pos > 1 do
        local parent = bit32.rshift(pos, 1) -- integer division by 2
        -- if the child ranks before its parent, swap them and keep sifting up
        if comp(queue[pos], queue[parent]) then
            queue[pos], queue[parent] = queue[parent], queue[pos]
            pos = parent
        else
            break
        end
    end
end

-- Sift the element now at the root (index 1) down to its correct position, restoring heap order.
local function HeapifyFromStartToEnd(queue, comp)
    comp = comp or default_comp
    local parent = 1
    local smallest = 1
    while true do
        -- 1-based binary-heap children of `parent`: left = 2*parent, right = 2*parent+1
        local child = parent * 2
        if child > #queue then
            break
        end
        -- work out which of parent / left child / right child ranks first (smallest under comp)
        if comp(queue[child], queue[parent]) then
            smallest = child
        end
        child = child + 1
        if child <= #queue and comp(queue[child], queue[smallest]) then
            smallest = child
        end

        -- if a child ranks before the parent, swap and keep sifting down
        if parent ~= smallest then
            queue[parent], queue[smallest] = queue[smallest], queue[parent]
            parent = smallest
        else
            break
        end
    end
end

-- Push element into the heap (comp is optional, defaults to "less than").
function PriorityQueue.push(queue, element, comp)
    table.insert(queue, element)
    HeapifyFromEndToStart(queue, comp)
end

-- Remove and return the root (highest-priority element), or nil if the heap is empty.
function PriorityQueue.pop(queue, comp)
    -- return the root, move the last element into its slot, shrink, then restore heap order
    local element = queue[1]

    queue[1] = queue[#queue]
    queue[#queue] = nil
    HeapifyFromStartToEnd(queue, comp)

    return element
end

-- Return the root (highest-priority element) without removing it, or nil if the heap is empty.
function PriorityQueue.peek(queue)
    return queue[1]
end

return PriorityQueue
