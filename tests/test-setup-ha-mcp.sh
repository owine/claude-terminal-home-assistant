#!/usr/bin/env bash
# Unit tests for claude-terminal/scripts/setup-ha-mcp.sh: how it starts the
# ha-mcp HTTP server, moves its settings, and registers it with Claude Code,
# with the claude CLI and run.sh's helpers stubbed.
#
# setup-ha-mcp.sh guards its entrypoint with a BASH_SOURCE check, so sourcing
# it here defines its functions without running anything.

# shellcheck source=tests/lib.sh
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

CURRENT_SUITE="setup-ha-mcp.sh"

# The script under test sets `set -e`, which the sourcing shell inherits. Turn
# it back off so an assertion failure reports instead of aborting the suite.
# shellcheck source=claude-terminal/scripts/setup-ha-mcp.sh
. "$REPO_ROOT/claude-terminal/scripts/setup-ha-mcp.sh"
set +e

# A claude stub that appends each invocation's arguments, one per line, then a
# separator, so assertions can look for exact arguments.
stubs=$(new_tmpdir)
cat > "$stubs/claude" <<EOF
#!/bin/sh
for arg in "\$@"; do printf '%s\n' "\$arg"; done >> "$stubs/claude.log"
echo --- >> "$stubs/claude.log"
printf '%s %s %s %s @%s\n' "\$1" "\$2" "\$3" "\$4" "\$(pwd)" >> "$stubs/claude.calls"
EOF
chmod +x "$stubs/claude"

# run.sh's helpers, which setup-ha-mcp.sh uses when run.sh sources it.
# supervise records what it was asked to run instead of running it forever.
supervise() { printf '%s\n' "$*" >> "$stubs/supervise.calls"; }
wait_for_http() { printf '%s\n' "$*" >> "$stubs/wait.calls"; return "${WAIT_STATUS:-0}"; }
log_output_line() { printf '%s%s\n' "$1" "$2"; }

fake_bin=$(new_tmpdir)/ha-mcp-web
: > "$fake_bin" && chmod +x "$fake_bin"

legacy_dir=$(cd "$(new_tmpdir)" && pwd -P)

# register [claude.json] - run the setup from / (as run.sh's boot does) with a
# fresh HOME and data dirs, seeded with <claude.json> as ~/.claude.json and,
# when SETTINGS is set, with it as ~/.claude/settings.json.
register() {
    local home
    home=$(new_tmpdir)
    [ -n "${1:-}" ] && printf '%s\n' "$1" > "$home/.claude.json"
    if [ -n "${SETTINGS:-}" ]; then
        mkdir -p "$home/.claude" && printf '%s\n' "$SETTINGS" > "$home/.claude/settings.json"
    fi
    rm -f "$stubs/claude.log" "$stubs/claude.calls" "$stubs/supervise.calls" "$stubs/wait.calls" "$stubs/stderr"
    ( cd /; PATH="$stubs:$PATH"; HOME="$home"; HA_MCP_BIN="$fake_bin"
      HA_MCP_DATA_DIR="$home/ha-mcp"; HA_MCP_LEGACY_DATA_DIR="$home"
      SUPERVISOR_TOKEN=${TOKEN-live-token} HA_MCP_LEGACY_DIR="$legacy_dir"
      configure_ha_mcp_server ) 2>"$stubs/stderr"
}
registered() { cat "$stubs/claude.log" 2>/dev/null; }
calls() { cat "$stubs/claude.calls" 2>/dev/null; }
logs() { cat "$stubs/stderr" 2>/dev/null; }

# ---------------------------------------------------------------------------
# configure_ha_mcp_server
# ---------------------------------------------------------------------------
printf '\n%s\n' "configure_ha_mcp_server"

# Entries as ~/.claude.json holds them. The first three are this app's own,
# one per kind it has ever written; the last is a user's own ha-mcp,
# registered as ha-mcp's app docs say, as home-assistant: this app's name for
# it too until 3.8, now ha-mcp. user_entry and local_entry use the old name,
# new_entry the new one.
OURS_URL='{"type":"http","url":"http://127.0.0.1:7682/mcp"}'
OURS_STDIO='{"type":"stdio","command":"/opt/ha-mcp/.venv/bin/ha-mcp","args":[],"env":{"HOMEASSISTANT_URL":"http://supervisor/core","HOMEASSISTANT_TOKEN":"live-token"}}'
OURS_UVX='{"type":"stdio","command":"uvx","args":["ha-mcp@latest"],"env":{"HOMEASSISTANT_URL":"http://supervisor/core","HOMEASSISTANT_TOKEN":"live-token"}}'
THEIRS_UVX='{"type":"stdio","command":"uvx","args":["ha-mcp@latest"],"env":{"HOMEASSISTANT_URL":"http://homeassistant.local:8123","HOMEASSISTANT_TOKEN":"their-token"}}'
THEIRS='{"type":"http","url":"http://b37de126-ha-mcp:9583/private_zctpwlX7ZkIAr7oqdfLPxw"}'
user_entry() { printf '{"mcpServers":{"home-assistant":%s}}' "$1"; }
local_entry() { printf '{"projects":{"%s":{"mcpServers":{"home-assistant":%s}}}}' "$legacy_dir" "$1"; }
new_entry() { printf '{"mcpServers":{"ha-mcp":%s}}' "$1"; }

reset_config
register
added=$(registered)
assert_contains "the server is registered with claude mcp add" "$added" "add"
assert_contains "over HTTP" "$added" "$(printf -- '--transport\nhttp')"
assert_contains "at the loopback server's URL" "$added" "http://127.0.0.1:7682/mcp"
assert_eq "with nothing registered, it is added in the user scope, so every session loads it" \
    "mcp add --scope user @/" "$(calls)"
assert_contains "under the name ha-mcp" "$added" "$(printf -- 'http\nha-mcp\nhttp://127.0.0.1:7682/mcp')"

# The entry is a URL and nothing else: the credential lives only in the
# server process, never in ~/.claude.json (and so never in a backup).
assert_not_contains "no environment is registered" "$added" "--env"
assert_not_contains "no header is registered" "$added" "--header"
assert_not_contains "the token never reaches the registration" "$added" "live-token"
assert_not_contains "not even as a variable" "$added" "SUPERVISOR_TOKEN"

assert_eq "the server is started under supervise" "ha-mcp run_ha_mcp" \
    "$(cat "$stubs/supervise.calls" 2>/dev/null)"
assert_eq "and awaited on its health route before the terminal starts" \
    "http://127.0.0.1:7682/healthz 60" "$(cat "$stubs/wait.calls" 2>/dev/null)"

# An entry that is already current is left alone: a routine boot spends no
# claude call on it, and the log does not call it an earlier one.
reset_config
register "$(new_entry "$OURS_URL")"
assert_eq "its current entry is kept as it is, with no claude call" "" "$(calls)"
assert_contains "and the log says it is registered" "$(logs)" "ha-mcp is registered with Claude as 'ha-mcp'"
assert_not_contains "not that it is removing an earlier one" "$(logs)" "earlier"
assert_eq "the server is still started" "ha-mcp run_ha_mcp" \
    "$(cat "$stubs/supervise.calls" 2>/dev/null)"

reset_config
register "{\"mcpServers\":{\"ha-mcp\":$OURS_URL},\"projects\":{\"$legacy_dir\":{\"mcpServers\":{\"home-assistant\":$OURS_STDIO}}}}"
assert_eq "beside a current entry, its old local-scope entry still goes" \
    "$(printf 'mcp remove --scope local @%s' "$legacy_dir")" "$(calls)"

# Up to 3.7 the bundled server was registered as home-assistant. Its entry
# there moves to ha-mcp; a user's own under either name is kept (below).
reset_config
register "$(user_entry "$OURS_URL")"
assert_eq "its entry under the old name is moved to the new one" \
    "$(printf 'mcp remove --scope user @/\nmcp add --scope user @/')" "$(calls)"
assert_contains "the old name is the one removed" "$(registered)" "$(printf 'remove\n--scope\nuser\nhome-assistant')"
assert_contains "and the log says so" "$(logs)" "under its old name, 'home-assistant'"

reset_config
register "{\"mcpServers\":{\"ha-mcp\":$OURS_URL,\"home-assistant\":$OURS_URL}}"
assert_eq "with both, as after a downgrade and upgrade, only the old one goes" \
    "mcp remove --scope user @/" "$(calls)"
assert_contains "and it is the old name" "$(registered)" "home-assistant"

reset_config
register "$(new_entry "$THEIRS")"
assert_eq "a user's own server named ha-mcp is kept, and the bundled one not added" "" "$(calls)"
assert_eq "nor started" "" "$(cat "$stubs/supervise.calls" 2>/dev/null)"
assert_contains "and the log names it" "$(logs)" "user-scope 'ha-mcp' MCP server that this app did not register"

reset_config
register "{\"mcpServers\":{\"home-assistant\":$THEIRS,\"ha-mcp\":$OURS_URL}}"
assert_eq "a user's own home-assistant beside this app's ha-mcp: theirs stays, ours goes, none starts" \
    "mcp remove --scope user @/" "$(calls)"
assert_contains "the removed one is the app's" "$(registered)" "$(printf 'remove\n--scope\nuser\nha-mcp')"
assert_eq "and the bundled server is not started" "" "$(cat "$stubs/supervise.calls" 2>/dev/null)"

# Rules and hooks written for the old tool names no longer match.
RULES='{"permissions":{"deny":["mcp__home-assistant__ha_call_service"]}}'
reset_config
SETTINGS="$RULES" register "$(new_entry "$OURS_URL")"
assert_contains "a user setting that names the old tools is warned about" "$(logs)" \
    "names 'mcp__home-assistant'"
assert_contains "with the new name to use" "$(logs)" "mcp__ha-mcp__<tool>"
reset_config
SETTINGS="$RULES" register "$(user_entry "$OURS_URL")"
assert_contains "on the boot that moves the entry, too" "$(logs)" "names 'mcp__home-assistant'"
reset_config
SETTINGS='{"permissions":{"deny":["mcp__ha-mcp__ha_call_service"]}}' register "$(new_entry "$OURS_URL")"
assert_not_contains "rules for the new name are not" "$(logs)" "names 'mcp__home-assistant'"
reset_config
SETTINGS="$RULES" register "$(user_entry "$THEIRS")"
assert_not_contains "nor are old-name rules while a user's own home-assistant runs: they are its rules" \
    "$(logs)" "names 'mcp__home-assistant'"
reset_config
set_config enable_ha_mcp "false"
SETTINGS="$RULES" register
assert_not_contains "nor with the bundled server off" "$(logs)" "names 'mcp__home-assistant'"
reset_config
mkdir -p "$legacy_dir/.claude"
printf '%s\n' "$RULES" > "$legacy_dir/.claude/settings.local.json"
register "$(new_entry "$OURS_URL")"
assert_contains "/config's project settings are checked too" "$(logs)" \
    "$legacy_dir/.claude/settings.local.json names 'mcp__home-assistant'"
rm -rf "$legacy_dir/.claude"

# Beyond settings: anything that can name a tool. register gets a fresh HOME
# each time, so these seed ~/.claude through EXTRA, a command run in it.
OLD_TOOL="mcp__home-assistant__ha_search_entities"
seed_and_register() {
    local home
    home=$(new_tmpdir)
    printf '%s\n' "$(new_entry "$OURS_URL")" > "$home/.claude.json"
    ( cd "$home" && eval "$1" )
    rm -f "$stubs/claude.log" "$stubs/claude.calls" "$stubs/supervise.calls" "$stubs/wait.calls" "$stubs/stderr"
    ( cd /; PATH="$stubs:$PATH"; HOME="$home"; HA_MCP_BIN="$fake_bin"
      HA_MCP_DATA_DIR="$home/ha-mcp"; HA_MCP_LEGACY_DATA_DIR="$home"
      SUPERVISOR_TOKEN=live-token HA_MCP_LEGACY_DIR="$legacy_dir"
      configure_ha_mcp_server ) 2>"$stubs/stderr"
}
reset_config
seed_and_register "mkdir -p .claude/skills/lights && printf -- '---\nallowed-tools: $OLD_TOOL\n---\n' > .claude/skills/lights/SKILL.md"
assert_contains "a skill naming an old tool is warned about" "$(logs)" ".claude/skills/lights/SKILL.md names 'mcp__home-assistant'"
seed_and_register "mkdir -p .claude/agents && printf -- '---\ntools: $OLD_TOOL\n---\n' > .claude/agents/ha.md"
assert_contains "so is an agent" "$(logs)" ".claude/agents/ha.md names"
seed_and_register "mkdir -p .claude/projects/-config/memory && echo 'use $OLD_TOOL' > .claude/projects/-config/memory/ha.md"
assert_contains "and auto-memory" "$(logs)" "memory/ha.md names"
seed_and_register "mkdir -p .claude/projects/-config && echo '{\"tool\":\"$OLD_TOOL\"}' > .claude/projects/-config/abc.jsonl"
assert_not_contains "a transcript is history, not instructions: not warned about" "$(logs)" "names 'mcp__home-assistant'"
printf 'Prefer %s\n' "$OLD_TOOL" > "$legacy_dir/CLAUDE.md"
seed_and_register ":"
assert_contains "/config's CLAUDE.md is read" "$(logs)" "$legacy_dir/CLAUDE.md names"
rm -f "$legacy_dir/CLAUDE.md"
seed_and_register "mkdir -p .claude/skills && for i in 1 2 3 4 5 6 7; do echo '$OLD_TOOL' > .claude/skills/s\$i.md; done"
assert_eq "past five files, the rest are counted, not listed" "5" "$(logs | grep -c "names 'mcp__home-assistant'")"
assert_contains "in one line" "$(logs)" "...and 2 more files"
# The line's command is pasted into the app's terminal, whose grep and find
# are BusyBox's: it must run there and list every file. CI runs this suite
# in the image too, which is what catches a flag BusyBox lacks.
hint=$(logs | grep -o "find ~/.claude .* lists them" | sed 's/ lists them$//')
first=$(logs | grep -m1 -o "/[^ ]*/\.claude/skills/s[0-9]\.md")
assert_eq "and the command it gives lists all seven" "7" \
    "$( (HOME="${first%%/.claude/*}"; eval "$hint") | grep -c '/skills/s[0-9]\.md$')"
seed_and_register "mkdir -p shared && echo '$OLD_TOOL' > shared/lights.md && mkdir -p .claude && ln -s \"\$PWD/shared\" .claude/skills"
assert_contains "a skills folder that is a symlink is read through" "$(logs)" ".claude/skills/lights.md names"
seed_and_register "mkdir -p .claude/skills && echo 'mcp__ha-mcp__ha_search_entities' > .claude/skills/new.md"
assert_not_contains "the new names are not warned about" "$(logs)" "names 'mcp__home-assistant'"

# `claude mcp add` will not replace an entry, so a stale one of its own is
# removed first.
reset_config
register "$(new_entry "$OURS_STDIO")"
assert_eq "its own stale user-scope entry is replaced" \
    "$(printf 'mcp remove --scope user @/\nmcp add --scope user @/')" "$(calls)"

reset_config
register "$(local_entry "$OURS_UVX")"
assert_eq "so is the first versions' uvx entry in /config" \
    "$(printf 'mcp remove --scope local @%s\nmcp add --scope user @/' "$legacy_dir")" "$(calls)"

reset_config
WAIT_STATUS=1 register
assert_contains "a server that is not up yet is still registered" "$(calls)" "mcp add --scope user"

# Earlier versions registered it with no --scope: the local scope, keyed by
# the directory claude ran in. It moves - removed from there by scope, since
# with both scopes present a bare `claude mcp remove` refuses to choose.
reset_config
register "$(local_entry "$OURS_STDIO")"
assert_eq "its old local-scope entry in /config is moved to the user scope" \
    "$(printf 'mcp remove --scope local @%s\nmcp add --scope user @/' "$legacy_dir")" "$(calls)"

reset_config
register "{\"projects\":{\"/elsewhere\":{\"mcpServers\":{\"home-assistant\":$OURS_STDIO}}}}"
assert_not_contains "another project's entry is not treated as the old one" "$(calls)" "--scope local"

reset_config
register "not json"
assert_eq "an unparsable ~/.claude.json does not stop the registration" \
    "mcp add --scope user @/" "$(calls)"

# A user's own ha-mcp, registered under the same name, is never removed.
reset_config
register "$(local_entry "$THEIRS")"
assert_eq "a user's own entry in /config's local scope is kept; the bundled one is added beside it" \
    "mcp add --scope user @/" "$(calls)"

reset_config
register "$(user_entry "$THEIRS")"
assert_eq "a user's own entry in the user scope is kept, and the bundled one not added" "" "$(calls)"
assert_eq "nor started: nothing could reach it under a taken name" "" \
    "$(cat "$stubs/supervise.calls" 2>/dev/null)"
assert_contains "and the log says why" "$(logs)" "did not register"

reset_config
register "{\"mcpServers\":{\"home-assistant\":$THEIRS},\"projects\":{\"$legacy_dir\":{\"mcpServers\":{\"home-assistant\":$OURS_STDIO}}}}"
assert_eq "beside a user's own entry, its own old local one still goes" \
    "mcp remove --scope local @$legacy_dir" "$(calls)"

reset_config
register "$(user_entry "$THEIRS_UVX")"
assert_eq "a user's own uvx ha-mcp in the user scope is theirs, not the first versions'" "" "$(calls)"
assert_eq "and no server is started" "" "$(cat "$stubs/supervise.calls" 2>/dev/null)"

reset_config
register "$(user_entry "$OURS_UVX")"
assert_eq "even with this app's Supervisor URL, a uvx entry in the user scope is not the first versions'" "" "$(calls)"

# Disabled, no server runs, so an entry of its own left behind would show as
# failed in every session: it is removed. Nothing else is.
reset_config
set_config enable_ha_mcp "false"
register "$(user_entry "$OURS_URL")"
assert_eq "enable_ha_mcp false removes its registration" "mcp remove --scope user @/" "$(calls)"
assert_eq "and starts no server" "" "$(cat "$stubs/supervise.calls" 2>/dev/null)"

reset_config
set_config enable_ha_mcp "false"
register
assert_eq "disabled with nothing registered, no claude runs at all" "" "$(calls)"

reset_config
set_config enable_ha_mcp "false"
register "$(local_entry "$OURS_STDIO")"
assert_eq "disabled, its old local-scope stdio entry is removed too, or it would start ha-mcp" \
    "mcp remove --scope local @$legacy_dir" "$(calls)"

reset_config
set_config enable_ha_mcp "false"
register "$(local_entry "$THEIRS")"
assert_eq "disabled, a user's own entry, registered as ha-mcp's docs say, survives the boot" "" "$(calls)"

reset_config
set_config enable_ha_mcp "false"
register "$(user_entry "$THEIRS")"
assert_eq "and so does one in the user scope" "" "$(calls)"

reset_config
set_config enable_ha_mcp "false"
register "$(local_entry "$THEIRS_UVX")"
assert_eq "a user's own uvx entry in /config, without this app's Supervisor URL, survives" "" "$(calls)"

reset_config
TOKEN="" register "$(user_entry "$OURS_URL")"
assert_eq "without a Supervisor token, its earlier registration is removed and none added" \
    "mcp remove --scope user @/" "$(calls)"
assert_eq "and no server is started" "" "$(cat "$stubs/supervise.calls" 2>/dev/null)"

reset_config
real_fake_bin=$fake_bin; fake_bin=/nonexistent/ha-mcp-web
register "$(user_entry "$OURS_URL")"
fake_bin=$real_fake_bin
assert_eq "without the server binary, likewise" "mcp remove --scope user @/" "$(calls)"
assert_eq "and nothing is started" "" "$(cat "$stubs/supervise.calls" 2>/dev/null)"

# ---------------------------------------------------------------------------
# run_ha_mcp
# ---------------------------------------------------------------------------
printf '\n%s\n' "run_ha_mcp"

# A server stub that reports the environment it was given, then logs like
# uvicorn does.
env_bin=$(new_tmpdir)/ha-mcp-web
cat > "$env_bin" <<'EOF'
#!/bin/sh
for v in HOMEASSISTANT_URL HOMEASSISTANT_TOKEN MCP_HOST MCP_PORT MCP_SECRET_PATH \
         MCP_HEALTHZ HA_MCP_CONFIG_DIR HA_MCP_DISABLE_SETTINGS_UI \
         LEGACY_COMPONENT_FALLBACK \
         HA_MCP_DISABLE_UPDATE_CHECK FASTMCP_CHECK_FOR_UPDATES \
         FASTMCP_ENABLE_RICH_LOGGING; do
    eval "printf '%s=%s\n' $v \"\${$v-UNSET}\""
done
echo '2026-12-04 16:59:50 INFO:     127.0.0.1:40918 - "POST /mcp HTTP/1.1" 200 OK'
echo '2026-12-04 16:59:50 INFO:     127.0.0.1:40906 - "GET /mcp/settings HTTP/1.1" 404 Not Found'
echo '2026-12-04 16:59:50 ha_mcp.server INFO: started'
EOF
chmod +x "$env_bin"

out=$(HA_MCP_BIN="$env_bin" HA_MCP_DATA_DIR=/data/ha-mcp SUPERVISOR_TOKEN=live-token run_ha_mcp)
assert_contains "it listens on loopback only" "$out" "[ha-mcp] MCP_HOST=127.0.0.1"
assert_contains "on its own port" "$out" "[ha-mcp] MCP_PORT=7682"
assert_contains "reaches Core through the Supervisor proxy" "$out" "[ha-mcp] HOMEASSISTANT_URL=http://supervisor/core"
assert_contains "with the Supervisor token" "$out" "[ha-mcp] HOMEASSISTANT_TOKEN=live-token"
assert_contains "its settings page is off" "$out" "[ha-mcp] HA_MCP_DISABLE_SETTINGS_UI=true"
assert_contains "a component of another version falls back" "$out" "[ha-mcp] LEGACY_COMPONENT_FALLBACK=true"
assert_contains "its health route is on" "$out" "[ha-mcp] MCP_HEALTHZ=true"
assert_contains "its state goes to its own folder" "$out" "[ha-mcp] HA_MCP_CONFIG_DIR=/data/ha-mcp"
assert_contains "ha-mcp's update check is off" "$out" "[ha-mcp] HA_MCP_DISABLE_UPDATE_CHECK=true"
assert_contains "and fastmcp's" "$out" "[ha-mcp] FASTMCP_CHECK_FOR_UPDATES=off"
assert_contains "fastmcp logs plain lines, not rich's wrapped ones" "$out" "[ha-mcp] FASTMCP_ENABLE_RICH_LOGGING=false"
assert_not_contains "a successful request is not logged" "$out" '"POST /mcp HTTP/1.1" 200'
assert_contains "a failed one is" "$out" '"GET /mcp/settings HTTP/1.1" 404'
assert_contains "and the server's own lines are" "$out" "[ha-mcp] 2026-12-04 16:59:50 ha_mcp.server INFO: started"

# ---------------------------------------------------------------------------
# ha_mcp_log_filter
# ---------------------------------------------------------------------------
printf '\n%s\n' "ha_mcp_log_filter"

# Lines a live install (aarch64, Core 2026.12, ha-mcp 9.4.0) logged during a
# few tool calls, plus failure cases written to look like them.
filtered=$(ha_mcp_log_filter <<'EOF'
2026-12-04 12:09:08 ha_mcp.client.rest_client INFO: Initialized Home Assistant client for http://supervisor/core
2026-12-04 12:09:08 ha_mcp.client.rest_client INFO: Initialized Home Assistant client for http://supervisor/core
2026-12-04 12:09:09 ha_mcp.client.websocket_client INFO: Connecting to Home Assistant WebSocket: ws://supervisor/core/websocket
2026-12-04 12:09:09 httpx INFO: HTTP Request: GET http://supervisor/core/api/config "HTTP/1.1 200 OK"
2026-12-04 12:09:09 ha_mcp.client.websocket_client INFO: WebSocket connected and authenticated successfully
2026-12-04 12:09:09 ha_mcp.client.websocket_client INFO: WebSocket disconnected
2026-12-04 12:11:09 httpx INFO: HTTP Request: GET http://supervisor/core/api/states/sensor.outdoor_temperature "HTTP/1.1 200 OK"
2026-12-04 12:11:34 ha_mcp.client.websocket_client INFO: Connecting to Home Assistant WebSocket: ws://supervisor/core/websocket
2026-12-04 12:11:34 ha_mcp.client.websocket_client INFO: WebSocket connected and authenticated successfully
2026-12-04 12:11:34 ha_mcp.client.websocket_client INFO: WebSocket disconnected
2026-12-04 12:11:35 ha_mcp.client.rest_client INFO: Initialized Home Assistant client for http://supervisor/core
2026-12-04 12:11:34 httpx INFO: HTTP Request: GET http://supervisor/core/api/config/automation/config/vacation_thermostat_preset_mismatch_clear "HTTP/1.1 404 Not Found"
2026-12-04 12:11:45 httpx INFO: HTTP Request: GET http://0f1cc410-puppet:10000/lovelace/0?viewport=402x700&zoom=1.0&wait=2500&format=jpeg "HTTP/1.1 200 OK"
2026-12-04 12:11:46 ha_mcp.client.websocket_client ERROR: WebSocket connection failed: [Errno -2] Name does not resolve
2026-12-04 12:11:47 INFO:     127.0.0.1:40918 - "POST /mcp HTTP/1.1" 200 OK
2026-12-04 12:11:47 INFO:     127.0.0.1:40906 - "GET /mcp/settings HTTP/1.1" 404 Not Found
2026-12-04 12:11:48 ha_mcp.app_discovery WARNING: Could not announce this server to Home Assistant: FileNotFoundError(2, 'No such file or directory')
2026-12-04 12:11:48 ha_mcp.server INFO: Registered bundled skills as MCP resources
EOF
)
assert_not_contains "a successful Home Assistant request is not logged" "$filtered" "sensor.outdoor_temperature"
assert_not_contains "nor one to another app" "$filtered" "0f1cc410-puppet"
assert_contains "a failed one is" "$filtered" '"HTTP/1.1 404 Not Found"'
assert_not_contains "WebSocket connects are not logged" "$filtered" "Connecting to Home Assistant WebSocket"
assert_not_contains "nor disconnects" "$filtered" "WebSocket disconnected"
assert_eq "only one authentication is logged" "1" \
    "$(grep -c 'WebSocket connected and authenticated successfully' <<<"$filtered")"
assert_contains "the first one, at boot, as proof ha-mcp reached Home Assistant" "$filtered" \
    "[ha-mcp] 2026-12-04 12:09:09 ha_mcp.client.websocket_client INFO: WebSocket connected and authenticated successfully"
assert_eq "only one REST client line is logged" "1" \
    "$(grep -c 'Initialized Home Assistant client' <<<"$filtered")"
assert_contains "the first one" "$filtered" \
    "[ha-mcp] 2026-12-04 12:09:08 ha_mcp.client.rest_client INFO: Initialized"
assert_contains "a failed WebSocket connection is" "$filtered" "[ha-mcp] 2026-12-04 12:11:46 ha_mcp.client.websocket_client ERROR: WebSocket connection failed"
assert_not_contains "a successful MCP request is not logged" "$filtered" '"POST /mcp HTTP/1.1" 200'
assert_contains "a failed one is" "$filtered" '"GET /mcp/settings HTTP/1.1" 404'
assert_contains "warnings are" "$filtered" "app_discovery WARNING"
assert_contains "and other INFO lines are" "$filtered" "[ha-mcp] 2026-12-04 12:11:48 ha_mcp.server INFO: Registered bundled skills"
assert_eq "18 lines in, 7 out" "7" "$(grep -c . <<<"$filtered")"

# ---------------------------------------------------------------------------
# migrate_ha_mcp_data
# ---------------------------------------------------------------------------
printf '\n%s\n' "migrate_ha_mcp_data"

old=$(new_tmpdir)
new="$old/ha-mcp"
echo tools > "$old/tool_config.json"
echo pid > "$old/ui.pid"
echo marker > "$old/hacs_refresh_marker_abc.json"
echo app > "$old/options.json"
mkdir -p "$old/logs" && echo usage > "$old/logs/mcp_usage.jsonl"

HA_MCP_LEGACY_DATA_DIR="$old" HA_MCP_DATA_DIR="$new" migrate_ha_mcp_data 2>/dev/null
assert_eq "a settings file moves to ha-mcp's folder" "tools" "$(cat "$new/tool_config.json" 2>/dev/null)"
assert_eq "and leaves the root of /data" "no" "$([ -e "$old/tool_config.json" ] && echo yes || echo no)"
assert_eq "the stdio sidecar's state moves too" "pid" "$(cat "$new/ui.pid" 2>/dev/null)"
assert_eq "HACS refresh markers move" "marker" "$(cat "$new/hacs_refresh_marker_abc.json" 2>/dev/null)"
assert_eq "the usage log moves" "usage" "$(cat "$new/logs/mcp_usage.jsonl" 2>/dev/null)"
assert_eq "and its emptied logs folder goes" "no" "$([ -d "$old/logs" ] && echo yes || echo no)"
assert_eq "the app's own files stay" "app" "$(cat "$old/options.json" 2>/dev/null)"

old=$(new_tmpdir)
new="$old/ha-mcp"
mkdir -p "$new" "$old/logs"
echo stale > "$old/tool_config.json"
echo current > "$new/tool_config.json"
echo usage > "$old/logs/mcp_usage.jsonl"
echo other > "$old/logs/other.log"
HA_MCP_LEGACY_DATA_DIR="$old" HA_MCP_DATA_DIR="$new" migrate_ha_mcp_data 2>/dev/null
assert_eq "a file already in the new folder is never overwritten" "current" "$(cat "$new/tool_config.json")"
assert_eq "and the old copy is left alone" "stale" "$(cat "$old/tool_config.json")"
assert_eq "a logs folder with other files stays" "other" "$(cat "$old/logs/other.log" 2>/dev/null)"

# A move that fails is reported, not silently skipped. A read-only folder
# stands in for the failure; root ignores the mode, so skip under root.
if [ "$(id -u)" != 0 ]; then
    old=$(new_tmpdir)
    new="$old/ha-mcp"
    mkdir -p "$new" && echo tools > "$old/tool_config.json" && chmod 555 "$new"
    warned=$(HA_MCP_LEGACY_DATA_DIR="$old" HA_MCP_DATA_DIR="$new" migrate_ha_mcp_data 2>&1)
    chmod 755 "$new"
    assert_contains "a move that fails is reported" "$warned" "Could not move $old/tool_config.json"
    assert_eq "and the file is left where it was" "tools" "$(cat "$old/tool_config.json" 2>/dev/null)"
fi

old=$(new_tmpdir)
new="$old/ha-mcp"
HA_MCP_LEGACY_DATA_DIR="$old" HA_MCP_DATA_DIR="$new" migrate_ha_mcp_data 2>/dev/null
assert_eq "with nothing to move, the folder is still created" "yes" "$([ -d "$new" ] && echo yes || echo no)"

finish_suite
