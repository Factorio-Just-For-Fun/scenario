local browse_view = require 'modules.gui.debug.browse_view' --- @dep modules.gui.debug.browse_view

local ignore = {tokens = true, data_store = true, datastores = true}

-- Browsing the scenario's storage table
return browse_view('global', function()
    local entries = {}
    for key in pairs(storage) do
        if not ignore[key] then
            entries[#entries+1] = {
                name = tostring(key),
                value = function() return storage[key] end,
                expression = "storage['"..key.."']"
            }
        end
    end
    return entries
end)
