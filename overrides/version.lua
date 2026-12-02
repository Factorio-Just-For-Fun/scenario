-- Version metadata for this scenario and its upstream lineage.
-- Read it with require 'overrides.version'. It is deliberately not copied into storage: a main-chunk
-- write to storage is replaced by the loaded save's copy, so it would never reflect the running code.
return {
    expgaming_lua = '6.2.0', -- upstream ExpGaming scenario version this fork was based on
    fork = 'hard-fork',      -- this branch (FJFF hard fork)
    expgaming_api = '2.0.0', -- ExpGaming API (expcore) version
    redmew_lua = '2019-02-24-76871ee' -- RedMew-based lua core this descends from: date and commit
}