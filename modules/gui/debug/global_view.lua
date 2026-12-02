local browse_view = require 'modules.gui.debug.browse_view' --- @dep modules.gui.debug.browse_view

-- storage keys that are huge or internal, not worth listing
local ignore = {tokens = true, globals = true, data_store = true, datastores = true}

-- Browsing the scenario's storage table.
-- Thin browse_view variant: one entry per storage key; values are read lazily at click time
-- (by key) and the expression storage['key'] is pre-filled in the input box
return browse_view('global', function()
    local entries = {}
    for key in pairs(storage) do
        if not ignore[key] then
            entries[#entries+1] = {
                name = tostring(key),
                key = key,
                expression = "storage['"..key.."']"
            }
        end
    end
    return entries
end, function(key)
    return storage[key]
end)
