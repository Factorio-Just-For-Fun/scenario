-- Luacheck configuration for the Factorio scenario.
--
-- Factorio provides its own set of global objects at runtime (see
-- https://lua-api.factorio.com/latest/index-runtime.html) which luacheck does
-- not know about. This scenario also defines a few globals of its own in
-- control.lua and the overrides it loads.

-- Only read: assigning one of these by accident breaks every module after it
read_globals = {
    -- Factorio runtime globals
    'game',
    'storage',
    'script',
    'defines',
    'remote',
    'commands',
    'rcon',
    'helpers',
    'prototypes',
    'settings',
    'log',
    'serpent',
    'util',
    'table_size',
}

globals = {
    -- Defined by this scenario (control.lua + overrides/)
    '_C',
    '_DEBUG',
    '_STAGE',
    '_LIFECYCLE',
    'inspect',

    -- Overrides.lua deliberately replaces the require function to lock down
    -- loading after the control stage (see overrides/require.lua)
    'require',

    -- Extensions to standard library tables:
    -- math.round comes from overrides/math.lua
    -- table.inspect comes from overrides/table.lua (vendored inspect.lua)
    -- table.deep_copy comes from Factorio (table.deepcopy)
    -- table.array_contains / table.get_random_dictionary_entry / table.keysort
    --   come from overrides/table.lua
    'math.round',
    'table.inspect',
    'table.deep_copy',
    'table.array_contains',
    'table.get_random_dictionary_entry',
    'table.keysort',
}

-- The codebase intentionally uses long lines (documentation blocks, tables and
-- format strings), so the line length check is disabled.
max_line_length = false

-- Vendored third-party library (kikito inspect.lua) — not linted, only re-exported
-- via overrides/table.lua.
exclude_files = {
    'overrides/inspect.lua',
    -- local smoke-test workspace (.github/scripts/smoke-test.sh): an extracted Factorio install
    '.smoke/**',
}

-- The tests replace Factorio's globals with stubs
files['tests/'] = {
    globals = {
        'game', 'script', 'defines', 'storage', 'remote', 'commands', 'rcon', 'helpers', 'prototypes', 'settings',
        'log', 'table_size', 'bit32', 'type',
    },
}

-- Setting a field is how these two are used: storage.x = 1, game.speed = 1
ignore = { '122/storage', '122/game' }
