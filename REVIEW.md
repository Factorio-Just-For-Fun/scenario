# Code Quality Review — FJFF Scenario

**Date:** 2026-12-01
**Scope:** 102 Lua files, ~14,500 lines, plus locale / metadata / tooling
**Method:** full read of framework core, config, and modules; every bug below was verified
by reading the code and grepping for usage (claims marked *verified*); Factorio behaviour
checked against the official wiki / Lua API docs.

Severity legend: 🔴 genuine bug · 🟠 security / robustness · 🟡 design / dead code / metadata

---

## Fix checklist (priority order)

Items 1–9 are mechanical and safe; **9 and 11 need a product decision** first.

- [x] **1.** `expcore/permission_groups.lua:329` — `table.insert(player, player)` → `table.insert(players, player)`; fix inverted doc line 310
- [x] **2.** `expcore/commands.lua:764` — quoted-arg pattern `'"[^"]-"` → `'"[^"]+"'`
- [x] **3.** `modules/commands/roles.lua:18,38` — `set_flag('admin-only')` → `set_flag('admin_only')`
- [x] **4.** `modules/commands/home.lua:17` — guard `pos` (result), not `position` (input)
- [x] **5.** `modules/gui/debug/model.lua:43` — `or` → `and` (type condition is always true)
- [x] **6.** `config/expcore/roles.lua:179` — `disallow(default.allowed)` → `disallow(default.allowed_actions)`
- [x] **7.** `expcore/roles.lua:778` — `internal.root.name` → `internal.root` (root is stored as a string)
- [x] **8.** `expcore/roles.lua:1104` — `block_auto_assign` check: compare role *names* against a lookup of role objects flagged `block_auto_assign`
- [x] **9.** `config/expcore/roles.lua:106–131` — fix minutes-vs-ticks threshold mismatch (**decision:** intended semantics of the `sec25`/`sec5` fallbacks) — resolved as *hours*: `25*60`/`5*60` minutes are 25 h / 5 h cumulative net play; only the names/comment lied (`sec25` → `hours25_min`)
- [x] **10.** `expcore/commands.lua` — convert `params` from string-keyed table to ordered array (parsing at :814 + help text at :617)
- [x] **11.** `clear-inventory` — fix or drop the chest-move path (`common.lua:644` `entity.can_insert` is a LuaInventory method; caller passes a LuaInventory; no surface/position passed) (**decision:** keep as move-to-chests or be honest about plain clear; rename `move-inventory` alias) — resolved as *fix*: inventory's `can_insert`, player's surface/position passed, help text updated
- [x] **12a.** `modules/gui/playerdata.lua:150,167` — name lookup: use dropdown `items[selected_index]` like `surveillance.lua:165`
- [x] **12b.** `modules/commands/reports.lua:43` — rcon guard: `player and player.name or '<server>'` (siblings do this)
- [x] **12c.** `modules/data/statistics.lua:110–122` — nil-guard `ore`/`trees`/`machines` per config flag
- [x] **12d.** `expcore/gui/left_flow.lua` — `hide_left_flow` (:210) / `update_left_flow` (:186) must tolerate skipped elements (nil-check `left_flow[element_define.name]`)
- [x] **12e.** `expcore/player_data.lua:89–104` — make the data-restore path reachable or delete it + `data-restore` locale key; reconcile timeout UX
- [x] **13a.** add missing locale key `expcore-commands.command-error-param-format` (used at `commands.lua:855`, in **no** locale file)
- [x] **13b.** add `scenario-name` + uncategorized `description` locale keys (New Game selector currently shows nothing)
- [x] **13c.** `locale/zh-CN` + `locale/zh-TW`: add missing `exp-settings.ToolbarState{,-tooltip,-value-tooltip}`
- [x] **14a.** README fork-identity pass: 39 `explosivegaming` links → `Factorio-Just-For-Fun`; fix `<h1>…</h2>` (line 23); back or remove the `scenario-stable`/`scenario-dev` claim (line 41)
- [x] **14b.** delete `info.json` (literal `null`), stray root-owned `package-lock.json`, stale `.gitattributes` Office rules, Node.js `.gitignore` block
- [x] **15.** `description.json` — `order: "ExpGaming"` → fork order (e.g. `"fjff"`)

---

## 🔴 Genuine bugs (broken behavior, verified)

### Command framework — `expcore/`

#### 1. `table.insert(player, player)` — crash on any `get_players(true/false)` or `group:print()`
`expcore/permission_groups.lua:329`
```lua
for _, player in pairs(group.players) do
    if player.connected == online then
        table.insert(player, player)   -- should be table.insert(players, player)
    end
end
```
`player` is a LuaPlayer userdata → `table.insert` raises "bad argument #1 (table expected, got userdata)".
`group:print()` (`:346`) calls `get_players(true)` → any group print crashes. Doc comment at `:310`
is also inverted: *"if false returns online players only"* (should be offline).

#### 2. Quoted-argument extraction regex is broken
`expcore/commands.lua:764`
```lua
local input_string = raw_input:gsub('"[^"]-"', function(word)
```
Lua pattern `[^"]` matches **exactly one** character, so the pattern is
`"` + one non-quote char + a **literal hyphen**. A normal quoted phrase with spaces
(e.g. `"my reason here"`, the whole point of the feature — used by `jail`/`report` auto-concat)
never matches; a phrase whose early chars include a hyphen (e.g. `"a-b c"`) partially matches
and gets corrupted (`word:sub(2, -2)` at :766 strips the trailing `-`). Intent: `'"[^"]+"'`.

#### 3. Command param order is hash-iteration order, not declaration order
`expcore/commands.lua:514` vs `:814`
```lua
self.params[name] = { optional = optional, ... }          -- add_param: string keys
...
for param_name, param_data in pairs(command_data.params) do   -- run_command: pairs() over string keys
    ...
    params[index] = param_parsed                            -- positional!
    index = index + 1
```
Multi-param commands (`jail` player/reason, `report`, `teleport`, `clear-reports`, `assign-role`)
only work if the accidental hash order matches declaration order. Renaming/adding a param can
silently swap which input feeds which parser. Help-text generation in `register()` (`:617`)
has the same non-determinism. Fix: ordered array.

**Resolved:** `params` is now an ordered array; `run_command` and the help-text generation
iterate with `ipairs`, and `set_defaults` scans by name.

#### 4. Locale key used in code does not exist
`expcore/commands.lua:855`
```lua
Commands.error{'expcore-commands.command-error-param-format', param_name, 'please make sure it is the correct type'}
```
`command-error-param-format` is absent from **all 50 locale dirs** (verified by grep).
Any parser that returns nil without rejecting shows the raw key to the player.

#### 5. `block_auto_assign` is dead — reads a property off a role *name string*
`expcore/roles.lua:1104–1106`
```lua
for _, role in ipairs(roles) do
    if role.block_auto_assign then return end   -- `role` here is a role NAME (string)
    lookup[role] = true
```
`roles` is `Roles.config.players[player.name]` — an array of role-name strings
(`add_player`, `:973`: `player_roles[#player_roles+1] = self.name`). String property lookup
is always nil, so the block never triggers. `config/expcore/roles.lua:177` sets
`:set_block_auto_assign(true)` on Jail → jailed players are still auto-assignable.

#### 6. `is_allowed` root check indexes `.name` on a string
`expcore/roles.lua:778`
```lua
local is_root = Roles.config.internal.root.name == self.name
```
`set_root` (`:683`) stores `Roles.config.internal.root = name` (a string) → `.name` is always
nil and the root bypass never fires. Masked in practice because `set_root` also calls
`role:set_allow_all(true)`.

#### 7. Jail config passes a nonexistent property → no-op disallow
`config/expcore/roles.lua:179`
```lua
:disallow(default.allowed)
```
`default` is the Guest role object (`:157`); roles expose `allowed_actions`, not `allowed`
(see `is_allowed`, `expcore/roles.lua:779`) → `disallow(nil)` iterates zero entries.
"Jail disallows all Guest actions" is silently not applied.

#### 8. Unit mismatch: stats are in *minutes*, compared against "seconds in ticks"
`config/expcore/roles.lua:106–131`
```lua
-- hours10 = 10 hours in ticks; sec25 = 25 seconds in ticks (25*60)
local hours10, sec25 = 10*216000, 25*60
...
local playTime, afkTime, mapCount = stats.Playtime or 0, stats.AfkTime or 0, stats.MapsPlayed or 0
return playTime - afkTime >= sec25 and mapCount >= 3
```
`Playtime`/`AfkTime` are incremented by 1 **per game minute** (`modules/data/statistics.lua:84–90`,
`on_nth_tick(3600)`; `format_minutes(value)` formats with `value*3600`). Comparing minutes against
1500/300 means the fallback auto-assign thresholds are effectively **25 h / 5 h of net play**,
not "25 s / 5 s". The `online_time >= hours10` branch above it is correctly in ticks —
only the stats fallback is broken.

**Resolved (re-analysis):** `online_time` is per-session ticks while `stats.Playtime` is
cumulative across restarts, and `25*60`/`5*60` *minutes* are exactly 25 h / 5 h — so the
fallback was a reachable, sensible "25 h / 5 h of cumulative net play" bar all along. The
variable names and comment were the only bug; they now say `hours25_min`/`hours5_min`.

#### 9. `home` nil-checks the wrong variable → crash on rare path
`modules/commands/home.lua:17–20`
```lua
local pos = surface.find_non_colliding_position('character', position, 32, 1)
if not position then return false end   -- checks the INPUT, not the result
player.teleport(pos, surface)           -- pos can be nil → runtime error
```
`teleport.lua:14` does it correctly on the result.

#### 10. Player-Data GUI indexes a name-keyed map with a number → selected player is always nil
`modules/gui/playerdata.lua:150` and `:167`
```lua
local player_name = game.connected_players[element.selected_index]
```
`game.connected_players` is keyed by **name**; the dropdown `items` are names
(`playerdata.lua:189–191`). `pd_update(table, nil)` runs for every selection — the GUI cannot
display the selected player's stats. `surveillance.lua:165–167` does it correctly
(`items[selected_index]` → `game.players[name]`).

#### 11. Always-true type condition defeats the whole function
`modules/gui/debug/model.lua:43`
```lua
if type(item) ~= 'table' or type(item) ~= 'userdata' then
    return item
end
```
A value can never be both types → always true; `inspect_process` (the Lua-object
pretty-printer behind every debug view via `Model.dump`) is dead. Should be `and`.

#### 12. `admin_only` flag set with a hyphen — authenticator never sees it
`modules/commands/roles.lua:18` and `:38`
```lua
:set_flag('admin-only')
```
The authenticator checks `tags.admin_only` (`config/expcore/command_auth_admin.lua:10`).
`'admin-only'` ≠ `'admin_only'` → `assign-role`/`unassign-role` get **no** admin-flag check;
they are only protected because the role allow-lists happen to cover them. Every other command
uses `set_flag('admin_only')`.

#### 13. `report` crashes when invoked via rcon
`modules/commands/reports.lua:43`
```lua
if Reports.report_player(action_player, player.name, reason) then
```
`player` is nil when the command is invoked via rcon (explicitly supported by the framework,
`expcore/commands.lua:740–744`) → `player.name` raises. Siblings guard with
`player and player.name or '<server>'` (`jail.lua:23`, `me.lua:15`).

#### 14. Statistics handler crashes if any one of three stat flags is off
`modules/data/statistics.lua:110–122`
```lua
local function on_event(event)
    ...
    if entity.type == 'resource' then ore:increment(player)
    elseif entity.type == 'tree' then trees:increment(player)
    elseif entity.force == player.force then machines:increment(player) end
end
```
`ore`/`trees`/`machines` are only created when their config flag is set; the combined
`if config.MachinesRemoved or config.TreesDestroyed or config.OreMined` (`:105`) registers the
handler if *any* is on. Turning off one leaves a nil local → crash on first matching entity.
Currently masked because all three flags are `true`.

#### 15. A skipped left-flow element poisons `hide_left_flow` / `update_left_flow`
`expcore/gui/left_flow.lua:119–126` vs `:210` and `:186`
```lua
-- draw_left_flow tolerates failures:
local draw_success, left_element = xpcall(function() return element_define(left_flow) end, debug.traceback)
if not draw_success then ... goto continue end
...
-- but hide_left_flow does not:
left_flow[element_define.name].visible = false      -- :210 → nil index error if draw was skipped
...
if left_element.visible then ...                    -- :186 (update_left_flow) → same
```
The module's own error handling is designed to skip a broken element, yet `Gui.hide_left_flow`
(wired to the core hide button, `expcore/gui/core_defines.lua:67`) and
`toggle_left_element` → `update_left_flow` crash on it.

#### 16. Player-data timeout path: "restore" branch unreachable; failure UX inconsistent
`expcore/player_data.lua:89–104` + `expcore/datastore.lua:251–256`
```lua
-- check_data_loaded (after 5 s):
Datastore.ingest('request', 'PlayerData', player.name, '{"valid":false}')
...
-- on_load handler:
if not player_data or player_data.valid == false then return end   -- returns nil
...
if existing_data and existing_data.valid == false then ... 'expcore-data.data-restore'
```
In `ingest`, the `on_load` handler return **is** the value: for `{"valid":false}` it returns
nil → `datastore:set(key, nil)` **deletes the key** (`Datastore:set`, `datastore.lua:497–501`:
`value == self.default` → `raw_set(key)`). Consequences:
- the `existing_data.valid == false` "data-restore" branch and the `data-restore` locale message
  are unreachable dead code;
- a player who times out then gets their data late still saw the "data failed" message.

**Resolved:** made reachable — `on_load` now persists the `{"valid":false}` placeholder
(returning it instead of nil) so a late real load detects it and announces the restore;
the player lookup is also guarded against a late ingest after the player left.

#### 17. Latent (no callers in repo): `Event.remove_removable*` crashes pre-wiring
`utils/event.lua:243–251` (same pattern at :302–309, :353–361, :411–419)
```lua
local handler = Token.get(token)
local handlers = event_handlers[event_name]
remove(tokens, token)
remove(handlers, handler)
if #handlers == 0 then ...   -- #handlers on nil → crash
```
`add_removable` is allowed in the control stage (only `stage_load` forbidden), but during the
control stage `event_handlers[event_name]` is still nil (wiring happens in `add_handlers`,
:422–452). Asymmetric with `add_removable`. **No callers exist in the repo** (verified) —
dead API that is also broken; delete it or fix it and its TODO (`event_view.lua:163`).

**Resolved:** deleted — the entire removable family, its handler tables, the `Global.register`
storage block and the `add_handlers` wiring are gone from `utils/event.lua` (see the
dead-code section below); the TODO at `event_view.lua:163` was removed with it.

### `clear-inventory` — a command that does half its job (18 + 19)

#### 18. `move_items_stack` calls a method that doesn't exist on the entity
`expcore/common.lua:644`
```lua
if entity.can_insert(item) then
```
`entity` is a chest **LuaEntity**; `can_insert` is a **LuaInventory** method.
`copy_items_stack` (`:576`) does it correctly:
`chest.get_inventory(defines.inventory.chest).can_insert(item)`.

**Resolved:** `move_items_stack` now uses the chest inventory's `can_insert` (see bug 19).

#### 19. The only caller passes a LuaInventory → silent no-op
`modules/commands/clear-inventory.lua:17,21`
```lua
local inv = player.get_main_inventory()
...
move_items_stack(inv)
```
`inv` is userdata → `common.lua:622` (`if type(items) ~= 'table' then return end`) silently
returns. The "move items to chests" half (and the `move-inventory`/`move-inv` aliases) never
happens; the inventory is simply wiped. Even if both bugs were fixed, no surface/position is
passed, so items would land at `{0,0}` on `game.surfaces[1]`, not near the player.

**Resolved (all three bugs):** the type guard now accepts a LuaInventory (or array of stacks),
`can_insert` is called on the chest's inventory, and the command passes the player's
surface/position. The command now does what its name and aliases promise: items are rescued
into chests next to the player, leftovers cleared.

---

## 🟠 Security & robustness

- [x] **Fail-open authentication by default** — `expcore/commands.lua:202`:
  `authorization_failure_on_error = false`. An authenticator that *errors* is only logged
  (`:291`) and the command is **allowed**. With `config/expcore/command_auth_roles.lua` as the
  primary gate, a bug in a role check silently grants access. — **Resolved:** flipped to `true`
  (fail-closed); an errored authenticator now denies and logs.
- **Arbitrary Lua execution** (admin-gated, but notable):
  - `modules/commands/interface.lua:90–94` — `load(invocation, 'interface', nil, _env)` +
    `pcall(...)` on chat-supplied code, with `_G` fallback access (:52–60). Full RCE in the chat
    layer (gated by `admin_only` + Administrator role). — **Kept:** intentional admin escape
    hatch; the role gate is the control.
  - `modules/gui/debug/model.lua:128–145` — `dump_text` does `loadstring('return '..text)` and
    **temporarily overwrites `game.player`** via `rawset(game, 'player', player)` while
    evaluating. Fragile; can corrupt concurrent handler state. — **Resolved:** now evaluates in a
    per-call closure environment that shadows `game.player`, so the real global is never touched.
- [x] **Destructive commands trust role order only** — `jail.lua:16`, `clear-inventory.lua:14`,
  `kill.lua:15` use the `player-role` parse (`command_role_parse.lua:37`: pure role-index
  compare). A game admin not yet given the `Administrator` scenario role resolves to Guest and
  can be jailed/killed/inventory-cleared by a Moderator. `jail` also ignores the
  `report-immune` flag that `report` checks (`reports.lua:29`). — **Resolved (partial):**
  `report-immune` is now checked in the `player-role` parser (jail/unjail/kill/clear-inventory
  all reject immune players; self-targeting still allowed). **Kept by decision:** roleless
  players (incl. Factorio game-admins) remain targetable — protecting them is a separate policy call.
- [x] **Chat-tag injection** (cosmetic) — unsanitized player strings reach `game.print`:
  `reason` (`reports.lua:44–45`, `jail.lua:25`, re-printed by `get-reports`), `player.tag`
  (`tag.lua:23–31`, up to 20 chars), Supporter join message (`greetings.lua:19–20`, 255 chars,
  broadcast on every join). `[color=…][/color]` renders for recipients; no sanitization layer
  anywhere. — **Resolved:** `Common.sanitize_chat_string` strips tag syntax at the three input
  points (report reason, join message, tag).
- [x] **Async desync risk** — task/timeout work lives in `storage` (`utils/task.lua:14–16`), but
  token IDs live in module locals (`utils/token.lua:3`). Tokens only re-resolve to the right
  functions if every module re-registers in the **exact same order**; a failed/conditionally
  skipped module load (control.lua continues past load errors, `control.lua:31–40`) can make a
  surviving queued task execute the **wrong function** or nil. — **Resolved (defense in depth):**
  (1) control.lua now aborts startup if any module fails to load instead of continuing past the
  error; (2) `Token.register` records the caller site of every registration and exposes
  `Token.signature()`, and `utils.task` verifies that signature on `on_load` — if the registered
  sequence changed since the work was queued (code update, module added/removed/conditional), the
  persisted task queue, timeouts and weight are dropped with a loud error instead of running
  against a shifted token map.
- [x] **`utils/global.lua:39` — `if _DEBUG or true then`** — the always-true condition makes the
  *second* definitions of `Global.register`/`register_init` (the ones **without** the
  `error('can only be called during the control stage')` guard) the live ones; the guarded
  originals are dead. The desync-safety check is effectively disabled. — **Resolved:** the two
  definition sets were merged so the control-stage guard and the `Global.names` bookkeeping
  (debug global views) always apply.

---

## 🟡 Design, consistency & duplication

- [x] **Two near-identical action APIs with opposite `disallow` semantics** —
  `Permissions_Groups` (`permission_groups.lua:149–199`) vs `Roles` (`roles.lua:738–780`):
  `disallow` *adds* entries in one and *removes* inheritance in the other. Also
  `is_allowed` (`permission_groups.lua:233–242`) crashes on an unknown action string
  (`self.actions[nil]`) while `set_action` (`:150`) validates — `Roles.player_allowed` on a
  typo'd action crashes instead of returning false. — **Resolved:** `Permissions_Groups:is_allowed`
  now returns `false` for an action that doesn't resolve to a number (unknown string).
- **Datastore doc/behavior gaps:**
  - [x] `combine` snapshots the parent's serializer at creation (`datastore.lua:416`), contradicting
    the header claim "the serializer … is always the same as the parent" (a child created before
    `set_serializer` keeps `serializer = false` and later asserts on non-string keys, `:375`). —
    **Resolved:** the snapshot is removed; a `get_serializer` helper walks up the parent chain so a
    child always uses the parent's current serializer.
  - [x] Parent event propagation passes the **new** value as `old_value` (`:783–786`: `raw_get`
    after `raw_set`). — **Resolved:** the parent's true previous value is unknown at that point,
    so `nil` is now passed (no current handler reads it — no behaviour change).
  - [x] `ingest` silently ignores unknown actions (`:238–258` — if/elseif with no else) while
    asserting on the field types. — **Resolved:** an `else` now asserts on the unknown action.
  - [x] Four near-identical log-only `xpcall` handlers, "ocurred" misspelled ×3
    (`:364,525,572,750`); handler failures swallowed and execution continues. — **Resolved:** the
    three log handlers now share a `logging_handler(label)` factory and the typos are fixed.
  - [x] Child `remove`/`save` external persistence is inconsistent for the
    `save_to_disk && not auto_save` parent mode (`:563–570`); `Datastore:save` (`:671`) is
    missing a `return` after delegating to parent (harmless only because of the guard below). —
    **Resolved:** `save` now `return`s the parent's save (matching `remove`).
- [x] **`Gui.raise_event` re-throws** into Factorio's dispatch (`prototype.lua:296–299`),
  contradicting the log-and-continue pattern used by `draw_left_flow`; one bad handler kills
  the rest of the event dispatch for the player. ("There as been" typo, repeated at
  `left_flow.lua:124,134`.) — **Resolved:** now logs the error and continues; the typo is gone.
- **`overrides/math.lua` replaces `math.sin`/`math.cos` globally** with 7-decimal quantized
  versions — a side effect on *all* game code that calls sin/cos. (The six extra `math` helpers
  this once listed — `sqrt2`, `inv_sqrt2`, `tau`, `degrees`, `calculate_slope`,
  `calculate_y_intercept` — were already removed in the dead-code pass; only the sin/cos/round/clamp
  overrides remain.) — **Kept:** the sin/cos quantization is a deliberate desync fix.
- [x] **`control.lua:44` uses `pairs()`** over the order-sensitive module loader
  (`expcore.player_data -- must be loaded first`, `modules.gui.toolbar -- must be loaded last`)
  — should be `ipairs`. — **Resolved:** now `ipairs`.
- [x] **`overrides/require.lua:8`** — `return raw_require` is dead (the caller, `control.lua:52`,
  discards it); lookup by exact path string (`a/b` vs `a.b` mismatch would fail). — **Resolved:**
  the dead `return` (and the unused `raw_require` local) are removed.
- **Duplication** — ✅ **all resolved** (see commit "Deduplicate: …"):
  - `debug.getinfo` path-extraction idiom was in **6×** → now `Common.caller_file` /
    `Common.get_defined_at` (5 call sites use it; `error_if_runtime` keeps its own 1-line name lookup).
  - `print_to_players` copied in `reports.lua` + `addons/deconlog.lua` → `Common.print_to_players`.
  - Three near-identical ammo handlers in `deconlog.lua:86–141` → one handler driven by a `shot_tags` table.
  - Three near-duplicate "browse a global" debug views → shared `modules/gui/debug/browse_view.lua`
    factory; each view is now a thin data-source wrapper (tab names/sources unchanged).
  - Player name-list boilerplate (`surveillance.lua` ×2, `playerdata.lua` ×2) → `Common.connected_player_names`.
  - `<Server>` fallback spelled two ways across **12 sites** → `Common.get_actor_name`.
- [x] **Report docstring contradicted code (intentional behaviour, wrong doc)** —
  `reports.lua:43–45`: `print_to_players(false, {'expcom-report.non-admin', …})` broadcasts to
  **every non-admin player** on every report. The docstring said "notifies moderators". The
  locale strings indicate the public notification is **by design**. — **Resolved:** docstring now
  says the report is broadcast to every non-admin player (code unchanged).
- [x] **`boolean` parser silently accepted garbage** (`command_general_parse.lua:25–36`: returns
  `false` for "banana", never rejects; inconsistent with every sibling parser). — **Resolved:** now
  rejects anything other than yes/no, true/false, 1/0 (new `reject-boolean` key, 3 locales).
- [x] **`metadata.permission` stored but never enforced** (`tag.lua:17,20`,
  `greetings.lua:12`, `server-ups.lua:17`) — nothing read it; enforcement happens via
  `command_auth_roles`. — **Resolved:** the misleading entries are removed (the `stringify`
  metadata on `server-ups` is kept — it is used by the player-data view).

---

## 🟡 Dead code (all verified zero-callers by repo-wide grep)

✅ **All items removed.** Every symbol was re-verified zero-callers immediately before deletion;
luacheck passes with 0 warnings / 0 errors; a reverse-check confirmed every locale key still
referenced from code exists in all three locales. The pass also surfaced extra dead items
beyond the original inventory, all removed: `Roles.set_custom_tag` (+ its doc-example uses),
`Roles._prototype:get_players` / `:print`, the dead `self.auto_assign_condition` field write,
`Token.set_global` / `Token.uid` / `Token.runtime_uid`, `Queue.size`, `PriorityQueue.size`,
`EventCore.get_event_handlers` / `get_on_nth_tick_event_handlers` (existed only for the
removable family), the stale commented `Event` require in `permission_groups.lua`, and the
whole `overrides/debug.lua` module + `Debug` global + `_CHEATS` flag (their last consumers were
the functions deleted in this pass). Kept deliberately: the sin/cos overrides in
`overrides/math.lua` (behavioural desync fix) and `commands.lua` `rtn == Commands.error`
(defensive clause).

- [x] **`expcore/common.lua`:** `type_error` (:42), `multi_type_error` (:77), `validate_argument_type`
  (:96), `validate_argument_multi_type` (:124), `error_if_runetime_closure` (:149, "runetime"
  typo), `cast_bool` (:189), `ternary` (:195), `comma_value` (:201), `set_and_return` (:216),
  `get_file_path` (:256), `enum` (:273), `get_actor` (:330), `copy_items_stack` (:553),
  `print_grid_value` (:764), `clear_flying_text` (:816) — plus the ~90-line commented-out legacy
  implementation at :654–745.
- [x] **`expcore/commands.lua`:** `remove_authenticator` (:246, leaves holes in the array),
  `remove_parse` (:346), `Commands.get` (:394), `Commands.search` (:424).
  (The inventory-search *command* `modules/commands/search.lua` is unrelated and alive.)
- [x] **`expcore/roles.lua`:** `print_to_roles` (:213), `print_to_roles_higher` (:228),
  `print_to_roles_lower` (:248), `Roles.debug` (:194); `short_hand` (:700) stored but never read
  — the `new_role` parameter, its 6 call-site arguments in `config/expcore/roles.lua` and the
  doc examples referencing it all removed.
  `config/expcore/command_role_parse.lua:26` typo `expcore-role.reject-role` →
  `expcore-roles.reject-role` (locale section is plural) fixed so that key stays alive.
- [x] **`utils/game.lua`:** `player_print` (:46).
- [x] **`utils/event.lua`:** the entire `add_removable`/`remove_removable` family (see bug 17)
  + its header docs, handler tables, `Global.register` block, `add_handlers` wiring and 3 now-unused
  requires.
- [x] **`utils/color_presets.lua:31`:** `chart_reuse` — misspelling of *chartreuse*, unused.
- [x] **`overrides/math.lua`:** `sqrt2`, `inv_sqrt2`, `tau`, `calculate_slope`,
  `calculate_y_intercept`, `degrees` (+ `deg_to_rad` local) — zero consumers.
- [x] **Commented blocks:** `permission_groups.lua:110–147` (38 lines, "until a role system is
  added" — it exists now) + the commented `Event` require at :7; `player-list.lua:160–175`
  (the sole reason for the `Colors` require at :12 + `luacheck:ignore 211` at :7 — both also
  removed); `debug/main_view.lua:35–41` (caption "Debuggertron 3002" vs "3000").
- [x] **Locale-only sections with zero code references** (identical deletions in
  `en` / `zh-CN` / `zh-TW`; consumers deleted by hard-fork commit `b4ff9169`):
  - [x] `commands.cfg`: 20 `[expcom-*]` sections — artillery, bonus, cheat, chelp, connect, ff,
    lawnmower, personal-logistics, pol, protection, quickbar, ratio, res, spawn, spectate,
    surface-clearing, tp, train, warnings, waterfill
  - [x] `addons.cfg`: `[warnings]` (whole ban/warning system), `[chat-bot]` (incl. a `verify`
    token flow no code implements), `[nukeprotect]`, `[logging]`, `[info]`; `[links]`
    website/status/github/patreon keys — **`links.discord` kept** (used by `greetings.lua:22`)
  - [x] `data.cfg`: `[quickbar]`, `[exp-required]`; `[exp-settings]` Bonus / QuickbarFilters /
    HasEnabledDecon keys — **other `exp-settings` keys kept** (the settings still exist)
  - [x] `gui.cfg`: `[rocket-info]`, `[science-info]`, `[task-list]`, `[autofill]`, `[warp-list]`,
    `[tree-decon]`, `[bonus]`, `[vlayer]`, `[module]`, `[landfill]`, `[production]`; 10
    `[player-list]` action keys (open/close-action-bar, reason-*, goto/bring/warn/jail/kick/ban
    — the player-list action module was deleted). **`[readme]` kept** — `data-format` is used by
    `playerdata.lua`
  - [x] `expcore.cfg`: `[expcore-roles]` error-log-format-flag / game-message-assign /
    game-message-unassign; `[expcore-data]` preference-{All,Statistics,Settings,Required} (the
    string-options parser uses the raw option values for autocomplete, not these keys)
  - [x] **Kept (looked dead, isn't):** the whole `[exp-statistics]` section (built dynamically
    by `playerdata.lua`), `time-symbol-days-short` (built by `Common.format_time`), and the
    `[join-message]` section (used by `greetings.lua`)

---

## 🟡 Stale / misleading comments (highlights)

✅ **All actionable items fixed** (see commits "Fix stale and misleading comments…" and
"clear-inventory: honest error message; rename open_dubug → open_debug"). Items marked *kept*
were re-examined during the pass and intentionally left as-is.

- [x] `control.lua:4,22` + `config/expcore/command_auth_admin.lua:2` — reference
  `./config/file_loader.lua`; the real file is `config/_file_loader.lua`.
- [x] `config/statistics.lua:11` — `TreesDestroyed` documented as `@setting OreMined` (copy-paste).
- [x] `config/deconlog.lua:8–9` — both `fired_rocket` and `fired_explosive_rocket` documented
  `@setting fired_nuke`.
- [x] `modules/data/statistics.lua:166` — "Add RocketsLaunched" above the `ResearchCompleted` block.
- [x] `modules/gui/player-list.lua:15` — "Stores all data for the warp gui" (this is the player list;
  warp is a deleted module). `:180` — "every 30 sections" (it's `on_nth_tick(1800)` = 30 s).
- [x] `config/expcore/command_color_parse.lua:1` — header copied from the auth file ("only work when
  a valid color…"); the file only registers a parser.
- *kept* `config/expcore/command_general_parse.lua:1–20`, `command_role_parse.lua:1–8` — these are
  ldoc doc blocks that list the parses they register; consistent with the codebase's `--[[-- ]]`
  module headers, no change needed.
- [x] `modules/addons/report-jail.lua:22` — "player less than 30 min" describes neither the actual
  condition nor the other branch.
- [x] `modules/commands/debug.lua:13` + `debug/main_view.lua:20` — `open_dubug` was a frozen typo in
  the public API — renamed `open_debug` (both references in-repo).
- [x] `modules/commands/clear-inventory.lua:19` — "no inventory" reported as
  `reject-player-alive` ("Player is dead.") — now a plain-string error describing the state.
- *kept* `modules/commands/enemy.lua:27` — `autoplace_controls['enemy-base'].size = 'none'` —
  **verified valid**: `'none'` is a documented size value (the Factorio wiki's own "prevent biters"
  console example uses exactly this).
- [x] `expcore/datastore.lua:824–854` — `@tparam`/usage for on_save/on_unload/on_message/on_update all
  copy the `on_load` doc (wrong callback in the `on_unload` usage example, :837).
- [x] `expcore/gui/left_flow.lua:42` — error text says "Elements for the **top** flow…" (copied from
  top_flow); `:257–260` usage examples called `Gui.toggle_top_flow` — now `Gui.toggle_left_element`.
- [x] `expcore/commands.lua:26–29,88–91` — doc examples contained code that would not run verbatim
  (`for 1 = 1, repeat_count do`, `1..msg`). *kept* `:716` — "Internal Error" is the log-category
  label; the player-facing message there is already precise.
- [x] `expcore/common.lua:543,604` — `@tparam[opt=navies] LuaSurface` ("navies" → "nauvis").
- [x] `utils/gui.lua:2` — `@dep expcore.gui` on a `utils.event` require (wrong annotation);
  `:23,28` — unexplained `0x100000000` player-index magic constant (now explained).
- [x] `utils/gui.lua:84–85` — "Can only have one handler per element name" — nothing enforces this;
  two `Gui.on_click('name', …)` calls both fire (comment corrected).
- *kept* `utils/gui.lua:18` / `task.lua:2–4` / `queue.lua` — RedMew provenance naming
  (`"Redmew_"..uid`): it is part of stored state keys, so renaming would break existing saves.

**Nil-safety / edge cases (small, verified):** ✅ **all resolved** (see commit "Safe mechanical fixes: …")
- [x] `modules/gui/surveillance.lua:161–172` — per-tick handler: stale `selected_index` (player left)
  → `game.players[name]` nil → `.position` throws every tick until the dropdown changes. — now guarded.
- [x] `modules/addons/deconlog.lua:93,111,131` — `player.character.selected_gun_index` without a
  `player.character` nil guard (dead character when the ammo event fires). — guards added (now in the single handler).
- [x] `modules/commands/search.lua:138` — `data.count/data.online_time` → `inf` for zero playtime,
  sorts first. — zero playtime now maps to `math.huge` (last, not first).
- [x] `modules/data/player-colours.lua:49–51`, `greetings.lua:17–22`, `alt-view.lua:16–17` —
  on-load handlers dereference `game.players[player_name]` without nil check (async ingestion can
  land after the player left). — nil guards added.
- [x] `modules/gui/server-ups.lua:78–79` — guard is only `External.valid()`, but
  `get_server_ups()` asserts `var.server_ups` → assert-spam 1/s if the external payload lacks it. — now `pcall`'d.

**TODO / FIXME / HACK (complete list):**
- `modules/gui/toolbar.lua:348` — "This is a bit hacky, the gui system cant have multiple handlers registered"
- `modules/gui/toolbar.lua:353` — "Kind of hacky but works"
- `modules/gui/debug/event_view.lua:163` — "TODO: turn to removable hooks.. maybe"
- (no `FIXME`/`XXX` anywhere)

---

## Metadata, docs & tooling

- [x] **No `scenario-name` / `description` locale keys** (verified against the official
  Scenario-system wiki — both must be *uncategorized* locale keys) → the scenario shows no proper
  name/description in the New Game selector. — **Resolved:** added in new `locale/*/global.cfg` (en/zh-CN/zh-TW).
- [x] **`info.json` is literally `null`** (5 bytes) — a stale mod-era artifact (last touched in the
  0.15 era); scenarios use `description.json` + locale keys. — **Resolved:** deleted.
- [x] **`description.json`** — `order: "ExpGaming"` still carries the original org name. — **Resolved:** `order: "fjff"`.
- [x] **`locale/zh-CN` + `locale/zh-TW` missing 3 keys** present in en:
  `exp-settings.ToolbarState`, `ToolbarState-tooltip`, `ToolbarState-value-tooltip` — **Resolved:** added.
- **Localization coverage:** 47 of 50 locale folders contain only `language.cfg`; effective
  translation coverage is en + two Chinese. (Informational.) Scenario-selector identity
  (`scenario-name`/`description`) is set in en, zh-CN and zh-TW via `locale/*/global.cfg`.
  No `version`/`changelog` field was added to `description.json`: the official wiki documents
  only `order`, `multiplayer-compatible` and `is-main-game` for scenario `description.json` —
  the scenario manager shows no version (those fields belong to a mod's `info.json`).
- [x] **README identity drift** — 39 links point at upstream `explosivegaming`, **0** at
  `Factorio-Just-For-Fun`; `<h1>` closed with `</h2>`; the "appears as `scenario-stable`/`scenario-dev`" claim is backed
  by nothing. — **Resolved:** README fork-identity rewrite (FJFF links/badges; upstream release links kept where the tags live).
- [x] **`.gitattributes` / `.gitignore` / `package-lock.json`** — stock/Node.js templates and a
  stray root-owned empty npm lockfile. — **Resolved:** cleaned up.
- [x] **CI:** luacheck not version-pinned (`apt lua5.3` + `luarocks install luacheck` = whatever is
  current); a future release can silently change results or break the build. — **Resolved:** pinned to `luacheck 1.2.0-1`.
- [x] **`.luacheckrc` has no `exclude_files`** — the vendored third-party `overrides/inspect.lua`
  (kikito inspect.lua 3.1.0) is linted by CI and the hook with no pragma. Clean today; fragile
  if the file changes. — **Resolved:** `exclude_files` added for `overrides/inspect.lua` (lint now runs over 100 files, not 101).
- [x] **`.githooks/pre-commit`** lints only *staged* Lua files while CI lints the whole repo
  (different scope); `luacheck $staged_lua` unquoted (word-split risk for paths with spaces —
  none currently); hook executable bit and `core.hooksPath` are correctly set. —
  **Resolved (word-split):** staged Lua files are now collected into a bash array and passed as
  `luacheck "${lua_files[@]}"` (verified end-to-end with a spaced filename); the staged-vs-full
  scope difference is intentional (CI remains the full-repo backstop).

---

## Verified OK (checked, no action needed)

- Every registered command is covered by a real permission source; no role allow-list entry
  references a non-existent command.
- All 39 command description locale keys resolve in `en` — no missing command strings.
- The jail role-strip/restore flow (`modules/control/jail.lua:93–95` ↔
  `expcore/roles.lua:381–399,472–497`) is internally consistent with its docstrings.
- `config/statistics.lua` `display_order` exactly covers the union of configured stats.
- 0–255 color values passed to `player.print`/`game.print` are valid (Factorio accepts 0–255
  when any channel > 1); `format_time`/`format_chat_colour` compute correctly.
- `event_core` clearing `on_init`/`on_load` lists after first run is safe (each player instance
  fires exactly one of the two).
- `config/preset_player_colours.lua` disallow-retry loop terminates for any sane list.
- `Commands.authorize` skipping authenticators for `player == nil` is the intended rcon bypass.
- Lint: **0 warnings / 0 errors in 102 files** (luacheck, current `.luacheckrc`). — after this
  pass: **0 warnings / 0 errors in 100 files** (vendored `overrides/inspect.lua` now excluded).
