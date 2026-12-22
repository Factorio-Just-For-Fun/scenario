--- Consumed by modules/control/protection.lua: entities whose name/type is listed here are protected,
-- and repeated removals raise on_repeat_violation (handled by the protection-jail addon)
return {
    ignore_admins = true, --- @setting ignore_admins If admins are ignored by the protection filter
    ignore_permission = 'bypass-entity-protection', --- @setting ignore_permission Players with this permission will be ignored by the protection filter, leave nil if expcore.roles is not used
    ignore_severe_permission = 'bypass-entity-protection/severe', --- @setting ignore_severe_permission The same for the entities which jail on the first removal (always_trigger_repeat_names and _types), for which ignore_permission is not enough
    repeat_count = 3, --- @setting repeat_count Number of protected entities that must be removed within repeat_lifetime in order to trigger repeated removal protection
    repeat_lifetime = 3600*20, --- @setting repeat_lifetime The length of time, in ticks, that protected removals will be remembered for
    strikes_until_jail = 3, --- @setting strikes_until_jail Number of repeated removals (see repeat_count) after which modules/addons/protection-jail.lua jails the player
    strike_lifetime = 24*216000, --- @setting strike_lifetime The length of time, in ticks, after the last strike that the strikes of a player are forgotten
    refresh_rate = 3600*5, --- @setting refresh_rate How often the age of protected removals are checked against repeat_lifetime
    always_protected_names = { --- @setting always_protected_names Entity names (entity.name) which are always protected, array converted to a lookup table by the module

    },
    always_protected_types = { --- @setting always_protected_types Entity types (entity.type) which are always protected
        -- 'reactor' also covers the Space Age heating tower; 'fusion-*' are Space Age only (absent types are harmless)
        'boiler', 'generator', 'offshore-pump', 'power-switch', 'reactor', 'rocket-silo',
        'fusion-reactor', 'fusion-generator'
    },
    always_trigger_repeat_names = { --- @setting always_trigger_repeat_names Entity names (entity.name) which jail the player on the first removal
        -- by name, not the 'reactor' type, so removing someone's heating tower counts towards repeat_count instead
        'nuclear-reactor'
    },
    always_trigger_repeat_types = { --- @setting always_trigger_repeat_types Entity types (entity.type) which jail the player on the first removal
        'rocket-silo', 'fusion-reactor'
    }
}