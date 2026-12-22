
local Event = require 'utils.event' ---@dep utils.event
local Global = require 'utils.global' ---@dep utils.global
local config = require 'config.statistics' ---@dep config.statistics
local format_time = _C.format_time
local floor = math.floor
local afk_required = 5*3600 -- 5 minutes

--- Names of players created this session (see on_player_created below); held so the MapsPlayed
--- increment isn't lost if it happens before the player's data finishes loading.
--- Registered in the global table so it survives map loads.
local new_players = {}
Global.register(new_players, function(tbl)
    new_players = tbl
end)

--- Stores the statistics on a player
local PlayerData = require 'expcore.player_data' --- @dep expcore.player_data
local AllPlayerData = PlayerData.All -- the root PlayerData datastore (all of a player's data)
local Statistics = PlayerData.Statistics -- the Statistics sub-datastore every stat below is combined into
Statistics:set_metadata{
    display_order = config.display_order -- order the playerdata GUI lists the stats in
}

--- on_load: when a player's persistent stats arrive, fold in any stats that accumulated
--- locally before the load completed, then commit the merged value. The `valid` gate means
--- this only runs on the very first load, before PlayerData marks the data valid.
Statistics:on_load(function(player_name, player_statistics)
    local existing_data = AllPlayerData:get(player_name)
    if existing_data and existing_data.valid then return end
    local counters = config.counters

    -- The stats come from the external data service: drop any stat that is not a number so the merge
    -- below and every later increment can rely on numeric values. Other keys belong to child
    -- datastores (e.g. LocalLanguage, a string) and are kept.
    if type(player_statistics) ~= 'table' then player_statistics = {} end
    for key, value in pairs(player_statistics) do
        if (config[key] or counters[key]) and type(value) ~= 'number' then player_statistics[key] = nil end
    end

    -- Merge all data from before you data loaded
    for key, value in pairs(Statistics:get(player_name, {})) do
        -- only real stat keys (a boolean config flag or a counters entry) are merged in
        if config[key] or counters[key] then
            if not player_statistics[key] then
                player_statistics[key] = value
            else
                player_statistics[key] = player_statistics[key] + value
            end
        end
    end

    -- Increment your maps played if this is your first time on this map; the placeholder for a failed load
    -- keeps the flag, so that the real data still gets the map if it loads later or on another join
    if not PlayerData.is_placeholder_load() and new_players[player_name] then
        new_players[player_name] = nil
        local ctn = player_statistics.MapsPlayed
        player_statistics.MapsPlayed = ctn and ctn + 1 or 1
    end

    -- returning commits the merged value as the new local (and saved) stats
    return player_statistics
end)

-- GUI stringifier for a minute-count stat (Playtime/AfkTime): renders "X hours and Y minutes".
-- value is in minutes, so it is multiplied by 3600 to get ticks for format_time.
local function format_minutes(value)
    return format_time(value*3600, {
        long = true,
        hours = true,
        minutes = true
    })
end

-- GUI stringifier (short) for a minute-count stat: renders a compact "Xh Ym" clock string.
-- value is in minutes, multiplied by 3600 to get ticks for format_time.
local function format_clock(value)
    return format_time(value*3600, {
        hours=true,
        minutes=true,
        seconds=false,
        time=false,
        string=true
    })
end

--- Add MapsPlayed if it is enabled
if config.MapsPlayed then
    Statistics:combine('MapsPlayed')
    -- on_player_created: a new player joined; flag them so on_load can count this as a new map
    Event.add(defines.events.on_player_created, function(event)
        local player = game.players[event.player_index]
        new_players[player.name] = true
    end)
end

--- Add Playtime and AfkTime if it is enabled. Both are stored in minutes: every 3600 ticks
--- (1 minute) each connected player's Playtime +1, and AfkTime +1 only while idle for > 5 min.
if config.Playtime or config.AfkTime then
    local playtime, afk_time
    if config.Playtime then playtime = Statistics:combine('Playtime') playtime:set_metadata{stringify=format_minutes, stringify_short=format_clock} end
    if config.AfkTime then afk_time = Statistics:combine('AfkTime') afk_time:set_metadata{stringify=format_minutes, stringify_short=format_clock} end
    Event.on_nth_tick(3600, function()
        if game.tick == 0 then return end
        for _, player in pairs(game.connected_players) do
            if playtime then playtime:increment(player) end
            if afk_time and player.afk_time > afk_required then afk_time:increment(player) end
        end
    end)
end

--- Add DistanceTravelled if it is enabled. +1 tile per position change, skipped while AFK.
if config.DistanceTravelled then
    local stat = Statistics:combine('DistanceTravelled')
    stat:set_metadata{unit=' tiles'}
    -- on_player_changed_position: the player moved a tile
    Event.add(defines.events.on_player_changed_position, function(event)
        local player = game.players[event.player_index]
        if not player.valid or not player.connected or player.afk_time > afk_required then return end
        stat:increment(player)
    end)
end

--- Add MachinesRemoved and TreesDestroyed and OreMined if it is enabled. A removal is
--- classified by entity type: resource -> OreMined, tree -> TreesDestroyed, otherwise a
--- machine on the player's own force -> MachinesRemoved.
if config.MachinesRemoved or config.TreesDestroyed or config.OreMined then
    local machines, trees, ore
    if config.MachinesRemoved then machines = Statistics:combine('MachinesRemoved') end
    if config.TreesDestroyed then trees = Statistics:combine('TreesDestroyed') end
    if config.OreMined then ore = Statistics:combine('OreMined') end
    -- Which stat (if any) a removal of this entity by this player counts toward
    local function stat_for(player, entity)
        if ore and entity.type == 'resource' then
            return ore
        elseif trees and entity.type == 'tree' then
            return trees
        elseif machines and entity.force == player.force then
            return machines
        end
    end

    -- Each removal counts once. A decon-planner mark counts when it is made; mining an entity that is
    -- already marked does not count again; cancelling a mark takes the point back from the canceller,
    -- so marking, cancelling and re-marking an area can't inflate the stat.
    local function on_event(event)
        if not event.player_index then return end  -- Check player is valid
        local player = game.players[event.player_index]
        if not player.valid or not player.connected then return end
        local entity = event.entity -- Check entity is valid
        if not entity.valid then return end
        if event.name == defines.events.on_player_mined_entity and entity.to_be_deconstructed() then return end
        local stat = stat_for(player, entity)
        if not stat then return end
        if event.name == defines.events.on_cancelled_deconstruction then
            if (stat:get(player) or 0) > 0 then stat:increment(player, -1) end
        else
            stat:increment(player)
        end
    end
    Event.add(defines.events.on_marked_for_deconstruction, on_event)
    Event.add(defines.events.on_cancelled_deconstruction, on_event)
    Event.add(defines.events.on_player_mined_entity, on_event)
end

--- Add DamageDealt if it is enabled. Counts damage a player deals to an entity on another
--- (non-neutral) force, incremented by the final (post-mitigation) damage amount.
if config.DamageDealt then
    local stat = Statistics:combine('DamageDealt')
    -- on_entity_damaged: only count damage dealt by a character (player)
    Event.add(defines.events.on_entity_damaged, function(event)
        local character = event.cause -- Check character is valid
        if not character or not character.valid or character.type ~= 'character' then return end
        local player = character.player -- Check player is valid
        if not player or not player.valid or not player.connected then return end
        local entity = event.entity -- Check entity is valid
        -- skip friendly-fire and neutral entities
        if not entity.valid or entity.force == player.force or entity.force.name == 'neutral' then return end
        stat:increment(player, floor(event.final_damage_amount))
    end)
end

--- Add Kills if it is enabled. +1 when an entity on another (non-neutral) force dies from a
--- player's (character) action.
if config.Kills then
    local stat = Statistics:combine('Kills')
    -- on_entity_died: only count kills caused by a character (player)
    Event.add(defines.events.on_entity_died, function(event)
        local character = event.cause -- Check character is valid
        if not character or not character.valid or character.type ~= 'character' then return end
        local player = character.player -- Check player is valid
        if not player or not player.valid or not player.connected then return end
        local entity = event.entity -- Check entity is valid
        -- skip friendly-fire and neutral entities
        if not entity.valid or entity.force == player.force or entity.force.name == 'neutral' then return end
        stat:increment(player)
    end)
end

--- Add RocketsLaunched if it is enabled. A launched rocket credits every connected player
--- on the silo's force.
if config.RocketsLaunched then
    local stat = Statistics:combine('RocketsLaunched')
    -- on_rocket_launched: the silo's force launched a rocket
    Event.add(defines.events.on_rocket_launched, function(event)
        local silo = event.rocket_silo -- Check silo is valid
        if not silo or not silo.valid then return end
        local force = silo.force -- Check force is valid
        if not force or not force.valid then return end
        for _, player in pairs(force.connected_players) do
            stat:increment(player)
        end
    end)
end

--- Add ResearchCompleted if it is enabled. A finished research credits every connected
--- player on the research's force; research finished by script is excluded.
if config.ResearchCompleted then
    local stat = Statistics:combine('ResearchCompleted')
    -- on_research_finished: a research project just completed
    Event.add(defines.events.on_research_finished, function(event)
        local research  = event.research  -- Check research  is valid
        if event.by_script or not research or not research.valid then return end
        local force = research.force -- Check force is valid
        if not force or not force.valid then return end
        for _, player in pairs(force.connected_players) do
            stat:increment(player)
        end
    end)
end

--- Add all the remaining "counter" statistics from config.counters. Each is a simple +1
--- increment, wired to the Factorio event named in config.counters[statistic].
for statistic, event_name in pairs(config.counters) do
    local stat = Statistics:combine(statistic)
    Event.add(event_name, function(event)
        if not event.player_index then return end
        local player = game.players[event.player_index]
        if not player.valid or not player.connected then return end
        stat:increment(player)
    end)
end
