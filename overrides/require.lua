-- Replaces the global require. It is installed as the last step of control.lua,
-- after every module has been loaded, so no new script files can be loaded
-- for the rest of the scenario's runtime.
local loaded = package.loaded -- live module cache: a key exists only if that path was required before this override was installed

-- stubbed require: returns an already-loaded module, or errors attributed to the caller (level 2)
function require(path)
    return loaded[path] or error('Can only require files at runtime that have been required in the control stage.', 2)
end
