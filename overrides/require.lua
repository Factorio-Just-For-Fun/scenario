local loaded = package.loaded

function require(path)
    return loaded[path] or error('Can only require files at runtime that have been required in the control stage.', 2)
end
