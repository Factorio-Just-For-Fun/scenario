<p align="center">
  <img alt="logo" src="https://avatars.githubusercontent.com/org/Factorio-Just-For-Fun" width="120">
  <br>
  <a href="https://github.com/Factorio-Just-For-Fun/scenario/tags">
    <img src="https://img.shields.io/github/tag/Factorio-Just-For-Fun/scenario.svg?label=Release" alt="Release">
  </a>
  <a href="https://github.com/Factorio-Just-For-Fun/scenario/archive/refs/heads/hard-fork.zip">
    <img src="https://img.shields.io/github/downloads/Factorio-Just-For-Fun/scenario/total.svg?label=Downloads" alt="Downloads">
  </a>
  <a href="https://github.com/Factorio-Just-For-Fun/scenario/stargazers">
    <img src="https://img.shields.io/github/stars/Factorio-Just-For-Fun/scenario.svg" alt="Star">
  </a>
  <a href="https://github.com/Factorio-Just-For-Fun/scenario/fork">
    <img src="https://img.shields.io/github/forks/Factorio-Just-For-Fun/scenario.svg" alt="Fork">
  </a>
  <a href="https://discord.gg/QKy2A6exdH">
    <img src="https://img.shields.io/badge/Discord-Join-blue?labelColor=5865F2" alt="Discord">
  </a>
</p>
<h1 align="center">Factorio Just For Fun Scenario</h1>

## About

Factorio Just For Fun (FJFF) is a community-run Factorio server. This repository is a fork of the [Explosive Gaming scenario][upstream] for [Factorio][factorio] — a vanilla+ scenario where we add new features and mechanics that are balanced with base game progression, plus a role system, player data and statistics tracking, and admin tooling. You can find us on [discord].

## Use and Installation

1) Download the zip of our [git repository][repo-dl] (the `hard-fork` branch is the default and the one we maintain). See [Releases](#releases) for the upstream release history.

2) Extract the downloaded zip file into your Factorio scenario directory:
    * Windows: `%appdata%\Factorio\scenarios`
    * Linux: `~/.factorio/scenarios`

3) Within the scenario you can find `./config/_file_loader.lua` which contains a list of all the modules which will be loaded by the scenario. Comment out (or delete) lines for features you do not want. Be aware modules may load other modules as dependencies even when removed from the list.

4) More advanced users can adjust other configs files within `./config` but some files will require a basic understanding of lua.

5) Once you have made your config changes: open Factorio, select either single or multiplayer, select (host) new game, and finally select our scenario which will be called `Factorio Just For Fun` under user scenarios.

6) You will now be asked to generate your map and the scenario will load all selected modules. If any module does not load as expected please check `factorio-current.log` in your Factorio directory for errors and report them on our [issues page][issues].

## External Data Service

The scenario is designed to run alongside an external data service that is **not included in this repository**. Without it the scenario still works (commands, roles and GUIs), but persistent player data will not sync between servers and maps.

When the service is present:

* Datastore `request` and `save` actions are appended as lines to `ext/datastore.out`; the service reads them and answers each request by calling `Datastore.ingest('request', datastoreName, key, valueJson, tag)` on the server through the rcon interface. A request line may end with a tag, which the reply should carry so that it can't be taken for the answer to another request. `ingest` returns `loaded` or `ignored`, and raises an error for a value it can't use.
* Reports, jails and unjails are appended to `ext/moderation.out` as one JSON object per line (`event`, `player`, `by`, `reason`, `tick`); the service posts them to a staff channel. Script errors are sent the same way (`event`, `where`, `message`, `tick`), at most once every 10 minutes for each place in the code.
* Player data (settings and statistics) is requested from the external source when a player joins, and saved about every 5 minutes, when they leave, and when they change their saving preference. If the service does not answer within 5 seconds the player is shown a data load failure message and the request is repeated until the data loads. The saved data is not lost: statistics counted before it loads are added to it, also if that is only at a later join on the same map, but changes to settings made before then are dropped.
* Before stopping the server or changing the map, run `/save-players` (Moderators and the server console) so that nothing since the last save is lost.
* A saving preference below `All` (`/set-preference`) removes what it does not cover from the saved data.

## Moderation

* **Guests**: can build, set recipes and drive trains, but can't use the deconstruction or upgrade planner, wires, train schedules, rockets or research until they are Regular, after 3 hours of active play on the map or 5 hours on all maps. While only Guests are online they can start research. The lists are in `config/expcore/permission_groups.lua`.
* **Reports** (`/report`): everyone is told who was reported, only staff and Supporters see the reason. One report a minute per player, and none about somebody who left more than 10 minutes ago.
* **Jail** (`/jail`, `/unjail`): a jailed player loses their roles until unjailed and is moved to the `Restricted` permission group, so they can chat but not act in the world. Of the commands, they keep only `/list-roles` and the data preference commands (`/preference`, `/set-preference`, `/save-data`), plus the player list. The list is the Jail role's `allow{}` in `config/expcore/roles.lua`.
* **Jails on later maps**: a player jailed with `/jail` is jailed again on every later map, and on every server that shares the database, until somebody uses `/unjail`; there is no time limit. It is saved as `Required.Jail` in the player's data. An unjail of a player who is offline counts from their next join on that map. Automatic jails end with the map. See `modules/data/jail.lua`.
* **Report jail**: a player is jailed automatically when at least two reports against them have not yet been acted on, from players who are Regular or above and online. The reported player has to be below Supporter; one who left is jailed when they return, if the reporters are online then. Reports that led to a jail stop counting once the player is unjailed; they stay listed for staff in `/get-reports`.
* **Protection jail**: a Guest who removes or destroys protected entities that others built (boilers, generators, offshore pumps, power switches and so on) gets a strike for every 3 within 20 minutes, and is jailed on the third strike. Removing one rocket silo, nuclear reactor or fusion reactor, or marking it for deconstruction, jails at once, also a Regular. Strikes are forgotten 24 hours of game time after the last one; leaving and rejoining does not reset them. The numbers are in `config/protection.lua`.
* **AFK kick**: every 5 minutes the server checks for an active player (input within the last 10 minutes). If none has been seen for 30 minutes, everyone is kicked. The timings are in `config/afk_kick.lua`.

## Contributing

All are welcome to make bug reports, feature requests, and pull requests for our scenario. We do not require you to have any lua or coding knowledge to make bug reports and feature requests. If you have any questions ask us in our [discord].

For developers wanting to add features please follow these guidelines:

* All code is documented using ldoc.
* Changes should be made on your own fork and merged into `hard-fork` through a pull request.
* Each pull request should be limited to one feature or a few bug fixes.
* Pull requests are automatically checked with luacheck (see [Linting](#linting)).
* Pull requests are manually reviewed to maintain code and language quality.
* New features should have the branch names: `feature/feature-name`
* Bug fixes should have the branch names: `fix/bug-name`
* Commits should have meaningful messages.

## Linting

All Lua code is checked with [luacheck](https://luacheck.readthedocs.io/). The configuration lives in [.luacheckrc](.luacheckrc) and declares the Factorio scenario globals this codebase relies on.

* **CI** runs `luacheck` on pushes to `hard-fork` and on pull requests (`.github/workflows/lint.yml`). It also runs a smoke test (`.github/scripts/smoke-test.sh`) that starts the scenario on a headless Factorio server, pinned to 2.1.28, and fails on any Lua error. It creates a map, loads its save and reloads it, running a set of console commands. Run it locally with the same script; it downloads the server into `.smoke/`.
* **Pre-commit hook** — to check your work locally before pushing, point git at the repository hooks:

  ```sh
  git config core.hooksPath .githooks
  ```

  The hook (`.githooks/pre-commit`) lints the staged Lua files and blocks the commit if luacheck reports warnings. Bypass a single commit with `SKIP_LINT=1 git commit ...`.

To install luacheck locally:

* **Ubuntu/Debian**: `sudo apt-get install -y git lua5.3 liblua5.3-dev lua-filesystem luarocks && sudo luarocks install luacheck 1.2.0-1` (the version CI pins)
* **macOS**: `brew install luarocks && luarocks install luacheck 1.2.0-1`

About our versioning and branch structure:

* Versions track changes to the main branch and are managed by organisation members.
* Versions do not track changes on feature branches which may contain some critical bugs.
* Other branches may exist for alternative versions of our scenario, these are not versioned.
* Major releases contain significant changes to core modules.
* Minor releases contain many new features and bug fixes.
* Patch releases are only used for critical bugs.

## Releases

Upstream (Explosive Gaming) release history — the FJFF fork builds on top of these:

The fork's code records its lineage as upstream scenario 6.2.0, ExpGaming API (expcore) 2.0.0, and a RedMew-based Lua core from 2019-02-24 (`76871ee`).

| Release* | Release Name | Factorio Version** |
|---|---|---|
| [6.4][s6.4] | Farewell Factorio 1.1 | [1.1.110][f1.1.110] |
| [6.3][s6.3] | Feature Bundle 2: Electric Boogaloo | [1.1.101][f1.1.101] |
| [6.2][s6.2] | Mega Feature Bundle | [1.1.32][f1.1.32] |
| [6.1][s6.1] | External Data Overhaul | [1.0.0][f1.0.0] |
| [6.0][s6.0] | Gui / 0.18 Overhaul | [0.18.17][f0.18.17] |
| [5.10][s5.10] | Data Store Rewrite | [0.17.71][f0.17.71] |
| [5.9][s5.9] | Control Modules and Documentation | [0.17.63][f0.17.63] |
| [5.8][s5.8] | Home and Chat Bot | [0.17.47][f0.17.49] |
| [5.7][s5.7] | Warp System | [0.17.47][f0.17.47] |
| [5.6][s5.6] | Information Guis | [0.17.44][f0.17.44] |
| [5.5][s5.5] | Gui System | [0.17.43][f0.17.43] |
| [5.4][s5.4] | Admin Controls | [0.17.32][f0.17.32] |
| [5.3][s5.3] | Custom Roles | [0.17.28][f0.17.28] |
| [5.2][s5.2] | Quality of life | [0.17.22][f0.17.22] |
| [5.1][s5.1] | Permission Groups | [0.17.13][f0.17.13] |
| [5.0][s5.0] | 0.17 Overhaul| [0.17][f0.17.9] |
| [4.0][s4.0] | Softmod Manager | [0.16.51][f0.16.51] |
| [3.0][s3.0] | 0.16 Overhaul | [0.16][f0.16] |
| [2.0][s2.0] | Localization and clean up | [0.15][f0.15] |
| [1.0][s1.0] | Modulation | [0.15][f0.15] |
| [0.1][s0.1] | First Tracked Version | [0.14][f0.14] |

\* Scenario patch releases have been omitted and can be found [here][releases].

\*\* Factorio versions show the version they were made for, often the minimum requirement to run the scenario.

[s6.4]: https://github.com/explosivegaming/scenario/releases/tag/6.4.0
[s6.3]: https://github.com/explosivegaming/scenario/releases/tag/6.3.0
[s6.2]: https://github.com/explosivegaming/scenario/releases/tag/6.2.0
[s6.1]: https://github.com/explosivegaming/scenario/releases/tag/6.1.0
[s6.0]: https://github.com/explosivegaming/scenario/releases/tag/6.0.0
[s5.10]: https://github.com/explosivegaming/scenario/releases/tag/5.10.0
[s5.9]: https://github.com/explosivegaming/scenario/releases/tag/5.9.0
[s5.8]: https://github.com/explosivegaming/scenario/releases/tag/5.8.0
[s5.7]: https://github.com/explosivegaming/scenario/releases/tag/5.7.0
[s5.6]: https://github.com/explosivegaming/scenario/releases/tag/5.6.0
[s5.5]: https://github.com/explosivegaming/scenario/releases/tag/5.5.0
[s5.4]: https://github.com/explosivegaming/scenario/releases/tag/5.4.0
[s5.3]: https://github.com/explosivegaming/scenario/releases/tag/5.3.0
[s5.2]: https://github.com/explosivegaming/scenario/releases/tag/5.2.0
[s5.1]: https://github.com/explosivegaming/scenario/releases/tag/5.1.0
[s5.0]: https://github.com/explosivegaming/scenario/releases/tag/5.0.0
[s4.0]: https://github.com/explosivegaming/scenario/releases/tag/v4.0
[s3.0]: https://github.com/explosivegaming/scenario/releases/tag/v3.0
[s2.0]: https://github.com/explosivegaming/scenario/releases/tag/v2.0
[s1.0]: https://github.com/explosivegaming/scenario/releases/tag/v1.0
[s0.1]: https://github.com/explosivegaming/scenario/releases/tag/v0.1

[f1.1.110]: https://wiki.factorio.com/Version_history/1.1.0#1.1.110
[f1.1.101]: https://wiki.factorio.com/Version_history/1.1.0#1.1.101
[f1.1.32]: https://wiki.factorio.com/Version_history/1.1.0#1.1.32
[f1.0.0]: https://wiki.factorio.com/Version_history/1.0.0#1.0.0
[f0.18.17]: https://wiki.factorio.com/Version_history/0.18.0#0.18.17
[f0.17.71]: https://wiki.factorio.com/Version_history/0.17.0#0.17.71
[f0.17.63]: https://wiki.factorio.com/Version_history/0.17.0#0.17.63
[f0.17.49]: https://wiki.factorio.com/Version_history/0.17.0#0.17.49
[f0.17.47]: https://wiki.factorio.com/Version_history/0.17.0#0.17.47
[f0.17.44]: https://wiki.factorio.com/Version_history/0.17.0#0.17.44
[f0.17.43]: https://wiki.factorio.com/Version_history/0.17.0#0.17.43
[f0.17.32]: https://wiki.factorio.com/Version_history/0.17.0#0.17.32
[f0.17.28]: https://wiki.factorio.com/Version_history/0.17.0#0.17.28
[f0.17.22]: https://wiki.factorio.com/Version_history/0.17.0#0.17.22
[f0.17.13]: https://wiki.factorio.com/Version_history/0.17.0#0.17.13
[f0.17.9]: https://wiki.factorio.com/Version_history/0.17.0#0.17.9
[f0.16.51]: https://wiki.factorio.com/Version_history/0.16.0#0.16.51
[f0.16]: https://wiki.factorio.com/Version_history/0.16.0
[f0.15]: https://wiki.factorio.com/Version_history/0.15.0
[f0.14]: https://wiki.factorio.com/Version_history/0.14.0

## License

This codebase (a fork of the Explosive Gaming scenario) is licensed under the [GNU General Public License v3.0](LICENSE)

[upstream]: https://github.com/explosivegaming/scenario
[repo-dl]: https://github.com/Factorio-Just-For-Fun/scenario/archive/refs/heads/hard-fork.zip
[releases]: https://github.com/explosivegaming/scenario/releases
[factorio]: https://factorio.com
[issues]: https://github.com/Factorio-Just-For-Fun/scenario/issues/new/choose
[discord]: https://discord.gg/QKy2A6exdH
