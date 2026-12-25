# FJFF scenario

The Factorio Just For Fun (FJFF) scenario: a Lua softmod for Factorio, forked
from the Explosive Gaming scenario. Shared repo of the Factorio-Just-For-Fun
GitHub org; `hard-fork` is the main line and the PR target. README.md covers
installation, moderation behavior and contribution rules.

## Target and API

- Factorio 2.1. Check API usage against https://lua-api.factorio.com/stable/,
  not 2.0 docs or memory; don't flag 2.1-valid APIs or suggest 2.0-only behavior.
- Runtime globals the code relies on are declared in `.luacheckrc`.

## Layout

- `control.lua`: entry point; loads `overrides/`, then every file listed in
  `config/_file_loader.lua`. A module that fails to load aborts startup.
- `config/`: settings, one commented file per feature; `config/expcore/` holds
  roles, permission groups and command auth/parse rules.
- `expcore/`: framework (commands, roles, permission groups, datastore,
  player data, GUI, async).
- `modules/`: features: `commands/`, `addons/`, `control/` (jail, reports,
  protection), `data/` (per-player data), `gui/`.
- `utils/`, `overrides/`: event/task/token core and stdlib extensions.
- `locale/`: translations; `locale/en/` is the source.

## Lint and test

```sh
luacheck .                          # what CI runs (luacheck 1.2.0-1)
lua tests/player_data.lua           # player data load/save tests in plain Lua, also in CI
lua tests/commands.lua              # command, role and moderation tests in plain Lua, also in CI
lua tests/game.lua                  # loads the whole scenario, players use the gui and commands; also in CI
git config core.hooksPath .githooks # enable the pre-commit hook (lints staged Lua, or everything when .luacheckrc changes)
FACTORIO_VERSION=2.1.28 .github/scripts/smoke-test.sh
```

`tests/harness.lua` stubs the Factorio API and loads the real datastore, player
data, command and `modules/data/` files, so joins, answers and leaves can be
tested without a client. It checks logic, not engine behaviour.
`tests/engine.lua` stubs only the engine and loads all of `control.lua`, for
anything that needs the gui or several modules together. Reading an API field the
stub lacks is an error: check the API docs, then add it.

The smoke test (needs bash, curl, python3) downloads the headless server into
`.smoke/` (gitignored) unless `.smoke/factorio/bin/x64/factorio` already exists,
in which case `FACTORIO_VERSION` is ignored. It starts a new map from the
scenario, runs the console commands in `console_commands` in the script, saves,
loads the save, repeats, and reloads once more. Any Lua error, "Internal Error"
reply, early exit or missing save fails it. No player joins, so new commands
must refuse cleanly when `player` is nil; add commands worth exercising to that
list, each followed by a text its answer must contain. `GAME_PORT`/`RCON_PORT`
let it run beside another server; `SCENARIO_DEBUG=1` makes caught errors stop
the server. Logs go to `.smoke/logs/`. CI (`.github/workflows/lint.yml`) runs luacheck
and the smoke test, pinned to 2.1.28, on pushes to `hard-fork` and on PRs.
`.github/workflows/factorio-update.yml` runs it weekly on the current stable and
experimental builds, to catch an update that breaks the scenario.

## Owner decisions (not bugs)

- A world keeps the scenario version it was created with; scripts are never
  updated mid-world. Don't add migrations or `on_configuration_changed`
  upgrade paths, and don't treat code-position-dependent ids (GUI uids, token
  order, Global keys) as bugs. Desync and save/load within one version still
  matter.
- Moderators are fully trusted, same as Administrators (admin flag, Lua console,
  map editor, permission-group edits). The trust boundary worth checking is
  Veteran/Regular/Guest/Jail versus Moderator and up.
- Guests may build, set recipes, and drive or stop trains; they may not touch
  wires, schedules, research, rockets or other players' machines. The Guest
  permission group is an allow list: a new input action has to be put in one of
  the lists in `config/expcore/permission_groups.lua`, or the smoke test fails.
- Jail doesn't stop trains the player sent off, that could block the network.
- Jailed players can chat, `/home` works across planets and platforms, and the
  log files are not rotated.
- The names of the statistics say what is counted; don't change the counting,
  saved values must stay comparable. Control's `statLabels` has the same names.
- Jails by staff carry over to later maps without a time limit, automatic jails
  don't. A role removed with `/unassign-role` stays away on that map only.
- Supporters may `/jail` and `/unjail` anyone, including moderator, report and
  protection jails. This is by design.

## Working with Control

The Discord/RCON bot lives in `../Control` (repo Factorio-Just-For-Fun/Control)
and talks to the scenario through files and RCON:

- `ext/datastore.out` (script-output): datastore lines, `request PlayerData <name>
  <tag>` and `save PlayerData <name> <json>`. The bot answers a request via
  `/interface Datastore.ingest('request', 'PlayerData', name, json, tag)`; the tag
  is the join tick, so an answer for an earlier session is ignored. A player whose
  data doesn't arrive within 5 seconds gets a load-failure message and the request
  is repeated until it loads. Worlds keep their scripts, so the bot must also work
  with older scenarios, which send no tag and ask only once.
- `ext/moderation.out`: one JSON object per line (`event`, `player`, `by`,
  `reason`, `tick`) for reports, jails and unjails, and (`event`, `where`,
  `message`, `tick`) for `script_error`, at most once per 10 minutes for each
  place in the code. Report caught errors with `utils/error_log.lua`.
- Discord chat is sent with `/sc game.print(...)`; the bot's string escaping is
  written against the scenario's command parsing and `sanitize_chat_string`.

Changing any of these formats needs a matching change in Control.
`tests/contract.lua` feeds what this repo writes to Control's contract test
(`npm test` in `../Control`, also run by CI here), which fails when they differ. Only servers
marked `scenario` in the bot's settings use them.

## Conventions

- Code is documented with ldoc comments; keep them up to date.
- Branches `feature/<name>` and `fix/<name>`; one feature or a few fixes per PR.
- Commit subjects are short imperatives describing the change.
