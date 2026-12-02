local Global = require 'utils.global' --- @dep utils.global
local browse_view = require 'modules.gui.debug.browse_view' --- @dep modules.gui.debug.browse_view

-- Browsing the tables registered through utils.global (stored by name in storage.globals).
-- Thin browse_view variant: one entry per registered table (label is its "file#n" key);
-- values are read lazily via the key and the expression storage.globals['<key>'] is pre-filled
return browse_view('Global', function()
    local entries = {}
    for key in pairs(Global.names) do
        entries[#entries+1] = {
            name = key,
            key = key,
            expression = "storage.globals['"..key.."']"
        }
    end
    return entries
end, function(key)
    return Global.get(key)
end)
