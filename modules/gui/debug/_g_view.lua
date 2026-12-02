local browse_view = require 'modules.gui.debug.browse_view' --- @dep modules.gui.debug.browse_view

-- The Lua standard library and the core Factorio/scripting globals; everything else is scenario-specific
local ignore = {
    _G = true,
    assert = true,
    collectgarbage = true,
    error = true,
    getmetatable = true,
    ipairs = true,
    load = true,
    loadstring = true,
    next = true,
    pairs = true,
    pcall = true,
    print = true,
    rawequal = true,
    rawlen = true,
    rawget = true,
    rawset = true,
    select = true,
    setmetatable = true,
    tonumber = true,
    tostring = true,
    type = true,
    xpcall = true,
    _VERSION = true,
    ['module'] = true,
    require = true,
    package = true,
    unpack = true,
    table = true,
    string = true,
    bit32 = true,
    math = true,
    debug = true,
    serpent = true,
    log = true,
    table_size = true,
    global = true,
    remote = true,
    commands = true,
    settings = true,
    rcon = true,
    script = true,
    util = true,
    mod_gui = true,
    game = true,
    rendering = true
}

-- Browsing the Lua global environment.
-- Thin browse_view variant: one entry per non-core _G global; values are read from _G by key
-- at click time and no expression is pre-filled
return browse_view('_G', function()
    local entries = {}
    for key in pairs(_G) do
        if not ignore[key] and type(key) == 'string' then
            entries[#entries+1] = {
                name = key,
                key = key
            }
        end
    end
    return entries
end, function(key)
    return _G[key]
end)
