--- This is the main config file for the role system; file includes defines for roles and role flags and default values
-- @config Roles

local Roles = require 'expcore.roles' --- @dep expcore.roles
local PlayerData = require 'expcore.player_data' --- @dep expcore.player_data
local Statistics = PlayerData.Statistics
local ActiveTime = require 'modules.control.active-time' --- @dep modules.control.active-time
local Async = require 'expcore.async' --- @dep expcore.async

--- The conditions below use the player's statistics, which are not there yet on join, so check them again when the
-- data loads. The loaded values are only stored after every on_load handler has run, so the check waits for that
local auto_assign = Async.register(function(player)
    if player.valid and player.connected then Roles.auto_assign(player) end
end)
PlayerData.All:on_load(function(player_name)
    if PlayerData.is_placeholder_load() then return end
    local player = game.players[player_name]
    if player then Async(auto_assign, player) end
end)

--- Flag triggers run (via expcore.async) whenever a player's roles change and on join;
-- `state` is true when the player now has at least one role carrying the flag
Roles.define_flag_trigger('is_admin',function(player,state)
    player.admin = state
end)

--- Admin Roles
Roles.new_role('System')
:set_permission_group('Admin')
:set_flag('is_admin')
:set_flag('report-immune')
:set_allow_all()

Roles.new_role('Administrator')
:set_permission_group('Admin')
:set_custom_color{r=233,g=63,b=233}
:set_flag('is_admin')
:set_flag('report-immune')
:set_flag('deconlog-bypass')
:set_parent('Moderator')
:allow{
    -- FJFF
    -- Pasted from removed role SAdmin
    'command/interface',
    'command/debug'
}

Roles.new_role('Moderator')
:set_permission_group('Admin')
:set_custom_color{r=0,g=170,b=0}
:set_flag('is_admin')
:set_flag('report-immune')
:set_flag('deconlog-bypass')
:set_parent('Veteran')
:allow{
    'command/assign-role',
    'command/unassign-role',
    'command/repair',
    'command/kill/always',
    'command/clear-tag/always',
    'command/clear-reports',
    'command/save-players',
    'command/clear-inventory',
    'command/home',
    'command/home-set',
    'command/home-get',
    'command/return',

    -- FJFF
    -- Pasted from removed role Trainee
    'command/admin-chat',
    'command/admin-marker',
    'command/teleport',
    'command/bring',
    'command/get-reports',
    'command/jail',
    'command/unjail',
    'command/search',
    'command/search-amount',
    'command/search-recent',
    'command/search-online',
    'command/bot-queue-get',
    'command/bot-queue-set',
    'command/game-speed',
    'command/kill-biters',
    'command/remove-biters',
    'gui/playerdata'
}

--- Trusted Roles
Roles.new_role('Supporter')
:set_permission_group('Trusted')
:set_custom_color{r=230,g=99,b=34}
:set_parent('Veteran')
:allow{
    'command/tag-color',
    'command/jail',
    'command/unjail',
    'command/join-message',
    'command/join-message-clear',

    -- FJFF
    'command/home',
    'command/home-set',
    'command/home-get',
    'command/return'
}

-- in minutes: 10 hours of active play on this map, or 25 hours on all maps (stats.Playtime less AfkTime)
local hours10_min, hours25_min = 10*60, 25*60
Roles.new_role('Veteran')
:set_permission_group('Trusted')
:set_custom_color{r=140,g=120,b=200}
-- Member was removed in the FJFF hard fork (its permissions were pasted into
-- Veteran above); Regular is the role below Veteran in the chain, so inherit
-- from it. The link is established by define_role_order at the end of config.
:set_parent('Regular')
-- not deconlog-bypass: this role comes by itself with time, so areas, rockets and nukes are still logged
:set_flag('deconlog-bypass-entities')
:allow{
    'command/last-location',

    -- FJFF
    -- Pasted from removed role Member
    'gui/surveillance',
    -- see in the player list when somebody last moved
    'gui/player-list/idle-time',
    -- may also remove rocket silos and reactors that others built, see config/protection.lua
    'bypass-entity-protection/severe'
}
:set_auto_assign_condition(function(player)
    if ActiveTime.get_minutes(player) >= hours10_min then
        return true
    else
        local stats = Statistics:get(player, {})
        local playTime, afkTime, mapCount = stats.Playtime or 0, stats.AfkTime or 0, stats.MapsPlayed or 0
        return playTime - afkTime >= hours25_min and mapCount >= 3
    end
end)

--- Standard User Roles
-- in minutes: 3 hours of active play on this map, or 5 hours on all maps (stats.Playtime less AfkTime)
local hours3_min, hours5_min = 3*60, 5*60
Roles.new_role('Regular')
:set_permission_group('Standard')
:set_custom_color{r=79,g=155,b=163}
:set_parent('Guest')
:allow{
    'command/kill',
    'command/rainbow',
    'command/me',
    -- grants immunity from the entity-protection filter (config/protection.lua ignore_permission), except for rocket
    -- silos and reactors
    'bypass-entity-protection'
}
:set_auto_assign_condition(function(player)
    if ActiveTime.get_minutes(player) >= hours3_min then
        return true
    else
        local stats = Statistics:get(player, {})
        local playTime, afkTime = stats.Playtime or 0, stats.AfkTime or 0
        return playTime - afkTime >= hours5_min
    end
end)

--- Guest/Default role
Roles.new_role('Guest')
:set_permission_group('Guest')
:set_custom_color{r=185,g=187,b=160}
:allow{
    'command/tag',
    'command/tag-clear',
    'command/list-roles',
    'command/find-on-map',
    'command/report',
    'command/save-data',
    'command/preference',
    'command/set-preference',
    'gui/player-list'
}

--- Jail role
-- set_block_auto_assign keeps auto-assign from granting roles while jailed;
-- defer_role_changes queues any role (un)assignments until the player is unjailed;
-- restrict_actions makes this role's allow list the only one that counts while jailed, so the
-- Guest permissions every player has (report, tag, find-on-map, ...) do not apply
Roles.new_role('Jail')
:set_permission_group('Restricted')
:set_custom_color{r=50,g=50,b=50}
:set_block_auto_assign(true)
:set_flag('defer_role_changes')
:set_flag('restrict_actions')
:allow{
    'command/list-roles',
    'command/save-data',
    'command/preference',
    'command/set-preference',
    'gui/player-list'
}

--- System defaults which are required to be set
-- root role: acts with full permissions for server actions; every player also always has the default role
Roles.set_root('System')
Roles.set_default('Guest')

--- Lower index = higher privilege (used to compare two players' highest roles);
-- defining the order also re-links the set_parent() inheritance chain
Roles.define_role_order{
    'System', -- Best to keep root at top
    'Administrator',
    'Moderator',
    'Supporter',
    'Veteran',
    'Regular',
    'Jail',
    'Guest' -- Default must be last if you want to apply restrictions to other roles
}

Roles.override_player_roles{
    -- ExpGaming roles
    -- Replace them with Supporter in honor
    ['PHIDIAS0303']={'Supporter'},
    ['aldldl']={'Supporter'},
    ['arty714']={'Supporter'},
    ['Cooldude2606']={'Supporter'},
    ['Drahc_pro']={'Supporter'},
    ['mark9064']={'Supporter'},
    ['7h3w1z4rd']={'Supporter'},
    ['FlipHalfling90']={'Supporter'},
    ['hamsterbryan']={'Supporter'},
    ['HunterOfGames']={'Supporter'},
    ['NextIdea']={'Supporter'},
    ['TheKernel32']={'Supporter'},
    ['TheKernel64']={'Supporter'},
    ['tovernaar123']={'Supporter'},
    ['UUBlueFire']={'Supporter'},
    ['AssemblyStorm']={'Supporter'},
    ['banakeg']={'Supporter'},
    ['connormkii']={'Supporter'},
    ['cydes']={'Supporter'},
    ['darklich14']={'Supporter'},
    ['facere']={'Supporter'},
    ['freek18']={'Supporter'},
    ['Gizan']={'Supporter'},
    ['LoicB']={'Supporter'},
    ['M74132']={'Supporter'},
    ['mafisch3']={'Supporter'},
    ['maplesyrup01']={'Supporter'},
    ['ookl']={'Supporter'},
    ['Phoenix27833']={'Supporter'},
    ['porelos']={'Supporter'},
    ['Ruuyji']={'Supporter'},
    ['samy115']={'Supporter'},
    -- ['SilentLog'] also listed as a Moderator in the FJFF block below; that entry wins
    ['Tcheko']={'Supporter'},
    ['thadius856']={'Supporter'},
    ['whoami32']={'Supporter'},
    ['Windbomb']={'Supporter'},
    ['XenoCyber']={'Supporter'},

    -- FJFF
    -- People with root access to the server
    ['Ashy314']={ "Administrator" },
    ['Nightmare-Squirrel']={ "Administrator" },
    ['joloman2']={ "Administrator", "Supporter" },
    ['uno_chaos']={ "Administrator", "Supporter" },

    -- Moderators
    ['DrSuperGood']={ "Moderator" },
    ['Foxologe']={ "Moderator" },
    ['Kerza_']={ "Moderator" },
    ['RootWyrm']={ "Moderator" },
    ['SilentLog']={ "Moderator" },
    ['bananna_manuk']={ "Moderator" },
    ['cfras5']={ "Moderator", "Supporter" },
    ['dfarmer']={ "Moderator" },
    ['elefetor']={ "Moderator" },
    ['jrz126']={ "Moderator" },
    ['mnboiler']={ "Moderator" },
    ['mskitty']={ "Moderator" },
    ['ratmonkies']={ "Moderator" },
    ['telexicon']={ "Moderator" },

    -- Supporters
    ['BAD4EVR']={ "Supporter" },
    ['SalatkerneMix']={ "Supporter" },
    ['TomKron']={ "Supporter" },
    ['afarabaugh']={ "Supporter" },
    ['ciderdave']={ "Supporter" },
    -- ['cydes'] already listed as a Supporter in the ExpGaming block above
    ['gigiati']={ "Supporter" },
    ['jballou']={ "Supporter" },
    ['RockinMozart']={ "Supporter" },
}
