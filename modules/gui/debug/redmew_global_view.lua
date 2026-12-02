local Global = require 'utils.global' --- @dep utils.global
local Token = require 'utils.token' --- @dep utils.token
local browse_view = require 'modules.gui.debug.browse_view' --- @dep modules.gui.debug.browse_view

-- Browsing the globals registered through utils.global (their tokens live in storage.tokens).
-- Thin browse_view variant: one entry per registered global (label is "token - filepath");
-- values are read lazily via the token and the expression storage.tokens[<id>] is pre-filled
return browse_view('Global', function()
    local entries = {}
    for token_id, token_name in pairs(Global.names) do
        entries[#entries+1] = {
            name = token_name,
            key = token_id,
            expression = 'storage.tokens['..token_id..']'
        }
    end
    return entries
end, function(token_id)
    return Token.get_global(token_id)
end)
