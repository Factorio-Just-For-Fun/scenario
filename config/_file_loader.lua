--- This contains a list of all files that will be loaded and the order they are loaded in;
-- to stop a file from loading add "--" in front of it, remove the "--" to have the file be loaded;
-- config files should be loaded after all modules are loaded;
-- core files should be required by modules and not be present in this list;
-- the list is loaded by control.lua via xpcall(require, ...): a failing file is logged and
-- startup is aborted, because changing the file list also shifts the async token ids
-- (utils/token) persisted in storage, which would desync queued tasks and timeouts;
-- @config File-Loader
return {
    --'example.file_not_loaded',
    'modules.factorio-control', -- base factorio free play scenario
    'expcore.player_data', -- loaded before the command/data modules that read from it

    --- Game Commands
    'modules.commands.debug',
    'modules.commands.me',
    'modules.commands.kill',
    'modules.commands.admin-chat',
    'modules.commands.admin-markers',
    'modules.commands.teleport',
    'modules.commands.interface',
    'modules.commands.roles',
    'modules.commands.rainbow',
    'modules.commands.clear-inventory',
    'modules.commands.jail',
    'modules.commands.repair',
    'modules.commands.reports',
    'modules.commands.find',
    'modules.commands.home',
    'modules.commands.last-location',
    'modules.commands.search',
    'modules.commands.bot-queue',
    'modules.commands.speed',
    'modules.commands.enemy',

    --- Addons
    'modules.addons.chat-popups',
    'modules.addons.damage-popups',
    'modules.addons.afk-kick',
    'modules.addons.orders', -- what players mark for robots to do, before protection-jail which counts the marks that stay
    'modules.addons.report-jail',
    'modules.addons.protection-jail',
    'modules.addons.deconlog',
    'modules.addons.guest-research', -- Guests may start research while nobody else is online
    'modules.addons.moderation-feed', -- report/jail/unjail events for the staff Discord channel

    --- Data
    'modules.data.statistics',
    'modules.data.player-colours',
    'modules.data.greetings',
    'modules.data.alt-view',
    'modules.data.tag',
    'modules.data.language',
    'modules.data.jail', -- players jailed by staff stay in jail on later maps

    --- GUI
    'modules.gui.player-list',
    'modules.gui.surveillance',
    'modules.gui.playerdata',
    'modules.gui.toolbar', -- must be loaded last to register toolbar handlers

    --- Config Files
    'config.expcore.command_auth_admin', -- commands tagged with admin_only are blocked for non admins
    'config.expcore.command_auth_roles', -- commands must be allowed via the role config
    'config.expcore.permission_groups', -- loads some predefined permission groups
    'config.expcore.roles', -- loads some predefined roles
}
