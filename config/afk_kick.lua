--- All times are in ticks (3600 = 1 minute); the module only kicks when NO connected
-- player is considered active by any of the three "as active" rules below
return {
    admin_as_active = false, --- @setting admin_as_active When true admins will be treated as active regardless of afk time
    trust_as_active = false, --- @setting trust_as_active When true trusted players (online_time > trust_time) will be treated as active regardless of afk time
    active_role = nil, --- @setting active_role When not nil a player with this role or any higher one will be treated as active regardless of afk time
    afk_time = 3600*10, --- @setting afk_time Threshold for Factorio's built-in player.afk_time (ticks since last input) above which the player counts as afk
    kick_time = 3600*30, --- @setting kick_time Ticks since the last seen active player after which all players are kicked
    trust_time = 3600*60*10, --- @setting trust_time Minimum player.online_time in ticks (all sessions combined) to count as trusted
    update_time = 3600*5, --- @setting update_time How often in ticks the script checks for active players; must be well below kick_time, since last_active only advances at a check
}