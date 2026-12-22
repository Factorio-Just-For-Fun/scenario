--- Config file for the repair command (modules/commands/repair.lua)
-- @config Repair

return {
    disallow = { --- @setting disallow entity names (ghost_name) in this list will never be revived by repair
        ['loader']=true,
        ['fast-loader']=true,
        ['express-loader']=true,
        ['electric-energy-interface']=true,
        ['infinity-chest']=true
    },
    max_range=100, --- @setting max_range the max range that can be used with the repair command; everything in range is looked at in one tick
    allow_ghost_revive=true, --- @setting allow_ghost_revive when true will instantly build every ghost in range (on 2.x ghosts from destroyed entities and from blueprints cannot be told apart)
    allow_heal_entities=true --- @setting allow_heal_entities when true will heal entities to full health that are within range
}