-- Info on the data lifecycle and how we use it: https://github.com/Refactorio/RedMew/wiki/The-data-lifecycle
-- Non-applicable stages are commented out.
-- Global on purpose: every module reads _STAGE (e.g. utils/global.lua, expcore/datastore.lua)
_STAGE = {
    --settings = 1, -- mod data stage, never reached in a scenario
    --data = 2, -- mod data stage, never reached in a scenario
    --migration = 3, -- mod data stage, never reached in a scenario
    control = 4,
    init = 5,
    load = 6,
    --config_change = 7, -- on_configuration_changed is not registered by this scenario
    runtime = 8
}

-- The current lifecycle stage; starts at control and is advanced by utils/event_core.lua
-- (5 = on_init, 6 = on_load, then 8 = runtime). Token, Global and Datastore registration
-- (utils/token.lua, utils/global.lua, expcore/datastore.lua) is only allowed while _LIFECYCLE == _STAGE.control;
-- utils/event.lua and expcore/common.lua guard on 8 (runtime)
_LIFECYCLE = _STAGE.control