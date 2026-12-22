#!/usr/bin/env bash
# Smoke test: run the scenario on a headless Factorio server and check for Lua errors.
#
#   1. start a new map from the scenario (control.lua + on_init), run console commands, let it tick, save it
#   2. load that save (on_load), run console commands again, tick, save again
#   3. load the re-saved map once more
#
# Any Lua error in the server output, a command that does not answer as expected, a server that exits early,
# or a save that is not written fails the run. Saving also proves storage holds nothing unsaveable
# (e.g. functions). No player ever joins, so the commands exercise the server-console (player == nil)
# paths: commands that need a player must refuse cleanly rather than error.
#
# Environment:
#   FACTORIO_DIR      where the headless server lives / is extracted (default: $RUNNER_TEMP/factorio
#                     or ./.smoke/factorio); downloaded if bin/x64/factorio is missing
#   FACTORIO_VERSION  version to download (default: stable)
#   TICK_SECONDS      how long each phase runs once in game (default: 15)
#   GAME_PORT         UDP port for the game (default: 34197); change both to run beside another server
#   RCON_PORT         TCP port for the console (default: 27015)
#   SCENARIO_DEBUG    1 sets _DEBUG in the scenario, so an error in an event, task or timeout stops the server
#                     (default: 0, what the servers run)
set -euo pipefail

repo_root=$(cd "$(dirname "$0")/../.." && pwd)
work_dir=${RUNNER_TEMP:-$repo_root/.smoke}
factorio_dir=${FACTORIO_DIR:-$work_dir/factorio}
version=${FACTORIO_VERSION:-stable}
tick_seconds=${TICK_SECONDS:-15}
scenario_name=fjff
game_port=${GAME_PORT:-34197}
rcon_port=${RCON_PORT:-27015}
rcon_password=smoke-test
rcon="python3 $repo_root/.github/scripts/rcon.py 127.0.0.1 $rcon_port $rcon_password"
log_dir=$work_dir/logs
mkdir -p "$work_dir" "$log_dir"

# ---- Install the headless server ------------------------------------------------------------
binary=$factorio_dir/bin/x64/factorio
if [ ! -x "$binary" ]; then
    # CI caches the archive of a numbered version; an incomplete one is never left under its final name
    archive=$work_dir/headless-$version.tar.xz
    case $version in stable|experimental) rm -f "$archive" ;; esac # these change
    if [ ! -f "$archive" ]; then
        echo "Downloading Factorio headless ($version)"
        curl -fsSL --retry 3 -o "$archive.part" "https://factorio.com/get-download/$version/headless/linux64"
        mv "$archive.part" "$archive"
    fi
    tar -xJf "$archive" -C "$(dirname "$factorio_dir")"
fi
"$binary" --version | head -n 1

# ---- Install the scenario ---------------------------------------------------------------------
scenario_dir=$factorio_dir/scenarios/$scenario_name
rm -rf "$scenario_dir"
mkdir -p "$scenario_dir"
tar -C "$repo_root" --exclude=./.git --exclude=./.github --exclude=./.claude --exclude=./.smoke -cf - . \
    | tar -C "$scenario_dir" -xf -
if [ "${SCENARIO_DEBUG:-0}" = 1 ]; then
    sed -i 's/^_DEBUG = false$/_DEBUG = true/' "$scenario_dir/control.lua"
    grep -q '^_DEBUG = true$' "$scenario_dir/control.lua" || { echo "::error::could not set _DEBUG in control.lua"; exit 1; }
fi

saves_dir=$factorio_dir/saves
rm -rf "$saves_dir"
mkdir -p "$saves_dir"

# No players will join, so keep the game running instead of auto-pausing, and stay off the server list
settings=$work_dir/server-settings.json
cat > "$settings" <<'EOF'
{
  "name": "FJFF smoke test",
  "description": "CI",
  "visibility": { "public": false, "lan": false },
  "require_user_verification": false,
  "auto_pause": false,
  "autosave_interval": 0
}
EOF

# ---- Helpers ----------------------------------------------------------------------------------
server_pid=

fail() {
    echo "::error::$*"
    stop_server || true
    exit 1
}

# Lua errors: Factorio's own script error reports and the scenario's [ERROR] log lines
check_log() {
    local log=$1
    if grep -n '\[WARN\] Factorio update' "$log"; then
        fail "this Factorio version conflicts with the scenario in $(basename "$log") (lines above)"
    fi
    if grep -nE '\[ERROR\]|Error while running|Lua error|script error|Error in event handler|Mod-loading error' "$log"; then
        fail "Lua errors in $(basename "$log") (lines above)"
    fi
}

start_server() {
    local log=$1; shift
    "$binary" "$@" \
        --server-settings "$settings" \
        --port "$game_port" --rcon-port "$rcon_port" --rcon-password "$rcon_password" \
        > "$log" 2>&1 &
    server_pid=$!
    # wait for the map to be running
    for _ in $(seq 1 180); do
        if grep -q 'to(InGame)' "$log"; then return 0; fi
        if ! kill -0 "$server_pid" 2>/dev/null; then
            cat "$log"
            server_pid=
            fail "server exited before reaching the game ($(basename "$log"))"
        fi
        sleep 1
    done
    cat "$log"
    fail "server did not reach the game within 180s ($(basename "$log"))"
}

stop_server() {
    if [ -n "$server_pid" ] && kill -0 "$server_pid" 2>/dev/null; then
        kill -INT "$server_pid"
        for _ in $(seq 1 60); do
            kill -0 "$server_pid" 2>/dev/null || break
            sleep 1
        done
        kill -KILL "$server_pid" 2>/dev/null || true
    fi
    server_pid=
}

trap 'stop_server' EXIT

# Run the map for a while, then save it through rcon and wait for the save to finish
tick_and_save() {
    local log=$1
    sleep "$tick_seconds"
    kill -0 "$server_pid" 2>/dev/null || { cat "$log"; fail "server stopped while running ($(basename "$log"))"; }
    $rcon '/server-save' || fail "rcon /server-save failed"
    for _ in $(seq 1 60); do
        if grep -q 'Saving finished' "$log"; then return 0; fi
        sleep 1
    done
    cat "$log"
    fail "save did not finish ($(basename "$log"))"
}

latest_save() {
    local save
    save=$(ls -t "$saves_dir"/*.zip 2>/dev/null | head -n 1)
    [ -n "$save" ] || fail "no save was written to $saves_dir"
    echo "$save"
}

# Scenario commands run from the server console. Each must answer without an internal error; the
# ones with a bad target or no player must reject cleanly. /interface also stores a value in its
# persistent env (checked by the save) and must refuse to store a function.
# Each is followed by a text that its answer must contain.
console_commands=(
    '/list-roles'
        'Moderator'
    '/get-reports'
        'The following players have reports'
    '/save-players'
        'Saved the data of 0 of 0'
    '/game-speed 1'
        'Command Complete'
    '/search iron-plate'
        'No players have'
    '/search-online iron-plate'
        'No players have'
    '/kill-biters'
        'Command Complete'
    '/remove-biters nauvis'
        'enemies on nauvis and stopped'
    '/interface if game.planets.gleba then game.planets.gleba.create_surface() end return "gleba"'
        'Command Complete'
    '/remove-biters gleba'
        'enemies on gleba and stopped'
    '/interface local c = game.surfaces.gleba and game.surfaces.gleba.map_gen_settings.autoplace_controls.gleba_enemy_base return "gleba bases: "..(c and tostring(c.size) or "none")'
        'gleba bases: 0'
    '/interface return "sum: "..(1 + 1)'
        'sum: 2'
    '/interface assert(#'"'"'{"a":"","b":"x  y","c":"z"}'"'"' == 27, "quotes were changed")'
        'Command Complete'
    '/interface smoke_value = {count = 1}'
        'Command Complete'
    '/interface smoke_func = function() end'
        'cannot store a function'
    '/interface Roles.set_root = nil'
        'would not be saved with the map'
    '/interface return "not in the lists for Guests: "..table.concat(Group.get_group_by_name("Guest"):unlisted_actions(), ", ").."."'
        'not in the lists for Guests: .'
    '/rpromote NoSuchPlayer Moderator'
        'Invalid Player Name'
    '/jail NoSuchPlayer smoke test'
        'Invalid Player Name'
    '/report NoSuchPlayer smoke test'
        'Invalid Player Name'
    '/home'
        'only be used by an in-game player'
    '/bring NoSuchPlayer'
        'only be used by an in-game player'
    '/debug'
        'only be used by an in-game player'
)

run_console_commands() {
    local name=$1 log=$2
    local out=$log_dir/$name-rcon.log
    local commands=() i
    for ((i = 0; i < ${#console_commands[@]}; i += 2)); do commands+=("${console_commands[i]}"); done
    $rcon "${commands[@]}" > "$out" 2>&1 || { cat "$out"; fail "rcon commands failed ($name)"; }
    cat "$out"
    for ((i = 0; i < ${#console_commands[@]}; i += 2)); do
        # the lines after "rcon> <command>", up to the next command
        if ! awk -v command="rcon> ${console_commands[i]//\\/\\\\}" \
            '/^rcon> / { found = ($0 == command); next } found' "$out" | grep -F -- "${console_commands[i+1]}" > /dev/null; then
            fail "${console_commands[i]} did not answer with \"${console_commands[i+1]}\" ($name)"
        fi
    done
    if grep -n 'Internal Error' "$out"; then
        fail "a console command hit an internal error ($name, lines above)"
    fi
    kill -0 "$server_pid" 2>/dev/null || { cat "$log"; fail "server stopped while running console commands ($name)"; }
}

run_phase() {
    local name=$1 commands=$2; shift 2
    local log=$log_dir/$name.log
    echo "---- $name"
    start_server "$log" "$@"
    if [ "$commands" = commands ]; then
        run_console_commands "$name" "$log"
    fi
    tick_and_save "$log"
    stop_server
    check_log "$log"
    echo "$name: ok"
}

# ---- Phases -----------------------------------------------------------------------------------
run_phase new-map commands --start-server-load-scenario "$scenario_name"
run_phase load-save commands --start-server "$(latest_save)"
run_phase reload-save none --start-server "$(latest_save)"

echo "Smoke test passed"
