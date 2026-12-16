#!/usr/bin/env bash
# Unit tests for claude-terminal/scripts/setup-ha-core-mcp.sh and
# ha-core-mcp-headers.sh: registering Home Assistant Core's MCP server with
# Claude Code (enable_ha_core_mcp), with claude and curl stubbed.

# shellcheck source=tests/lib.sh
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

CURRENT_SUITE="setup-ha-core-mcp.sh"

HELPER="$REPO_ROOT/claude-terminal/scripts/ha-core-mcp-headers.sh"

# setup-ha-core-mcp.sh guards its entrypoint, so sourcing defines functions
# only. It sets `set -e`; turn it back off so failures report.
# shellcheck source=claude-terminal/scripts/setup-ha-core-mcp.sh
. "$REPO_ROOT/claude-terminal/scripts/setup-ha-core-mcp.sh"
set +e

# claude: logs each invocation's arguments one per line, then ---, and a
# one-line summary per call; exits CLAUDE_STATUS.
# curl: every call's arguments go to curl.log, one line per call. The probe's
# POST (it alone has --data) records its arguments and stdin, prints
# CURL_CODE and exits CURL_EXIT. A GET answers with the file respond() wrote
# for its URL, or fails as curl -f does on a 404.
stubs=$(new_tmpdir)
cat > "$stubs/claude" <<EOT
#!/bin/sh
for arg in "\$@"; do printf '%s\n' "\$arg"; done >> "$stubs/claude.log"
echo --- >> "$stubs/claude.log"
printf '%s %s %s %s %s\n' "\$1" "\$2" "\$3" "\$4" "\$5" >> "$stubs/claude.calls"
[ "\${CLAUDE_STATUS:-0}" = 0 ] || echo "MCP server ha-core already exists" >&2
exit "\${CLAUDE_STATUS:-0}"
EOT
cat > "$stubs/curl" <<EOT
#!/bin/sh
url=""; post=no
for arg in "\$@"; do
    case "\$arg" in http://*) url=\$arg ;; --data) post=yes ;; esac
done
printf '%s\n' "\$*" >> "$stubs/curl.log"
if [ "\$post" = yes ]; then
    for arg in "\$@"; do printf '%s\n' "\$arg"; done > "$stubs/curl.args"
    cat > "$stubs/curl.stdin"
    printf '%s' "\${CURL_CODE:-200}"
    exit "\${CURL_EXIT:-0}"
fi
cat > "$stubs/curl.get-stdin"
f="$stubs/responses/\$(printf '%s' "\$url" | tr -c 'A-Za-z0-9' _)"
[ -f "\$f" ] || exit 22
cat "\$f"
EOT
mkdir -p "$stubs/responses"
# respond <url> <body> - what the curl stub answers a GET of <url> with.
respond() { printf '%s' "$2" > "$stubs/responses/$(printf '%s' "$1" | tr -c 'A-Za-z0-9' _)"; }
# no_responses - every GET fails, as with no Supervisor (the default).
no_responses() { rm -f "$stubs/responses/"*; }
chmod +x "$stubs/claude" "$stubs/curl"

# register [claude.json] - run configure_ha_core_mcp from / with a fresh HOME
# seeded with <claude.json>, then wait for its background probe, so no case
# races its own assertions or reaches a real network.
register() {
    local home
    home=$(new_tmpdir)
    [ -n "${1:-}" ] && printf '%s\n' "$1" > "$home/.claude.json"
    rm -f "$stubs/claude.log" "$stubs/claude.calls" "$stubs/curl.args" \
        "$stubs/curl.stdin" "$stubs/curl.log" "$stubs/stderr"
    ( cd /; PATH="$stubs:$PATH"; HOME="$home"
      SUPERVISOR_TOKEN=${TOKEN-live-token}
      export CLAUDE_STATUS CURL_CODE CURL_EXIT
      configure_ha_core_mcp; rc=$?; wait; exit "$rc" ) 2>"$stubs/stderr"
}
registered() { cat "$stubs/claude.log" 2>/dev/null; }
calls() { sed 's/ *$//' "$stubs/claude.calls" 2>/dev/null; }
logs() { cat "$stubs/stderr" 2>/dev/null; }
probed() { [ -e "$stubs/curl.args" ] && echo yes || echo no; }

ENTRY='{"mcpServers":{"ha-core":{"type":"http","url":"http://supervisor/core/api/mcp","headersHelper":"/opt/scripts/ha-core-mcp-headers.sh"}}}'
THEIRS='{"mcpServers":{"ha-core":{"type":"http","url":"http://homeassistant.local:8123/api/mcp","headers":{"Authorization":"Bearer their-llat"}}}}'
STALE='{"mcpServers":{"ha-core":{"type":"http","url":"http://supervisor/core/api/mcp/assist","headersHelper":"/opt/scripts/ha-core-mcp-headers.sh"}}}'

# ---------------------------------------------------------------------------
# ha-core-mcp-headers.sh
# ---------------------------------------------------------------------------
printf '\n%s\n' "ha-core-mcp-headers.sh"

out=$(SUPERVISOR_TOKEN=live-token sh "$HELPER")
assert_eq "it prints the bearer header as JSON" "Bearer live-token" \
    "$(printf '%s' "$out" | jq -er '.Authorization')"
assert_eq "and nothing else" '["Authorization"]' "$(printf '%s' "$out" | jq -c 'keys')"

out=$(SUPERVISOR_TOKEN='a"b\c' sh "$HELPER")
assert_eq "a token with JSON-special characters stays valid JSON" 'Bearer a"b\c' \
    "$(printf '%s' "$out" | jq -er '.Authorization')"

out=$(SUPERVISOR_TOKEN='' sh "$HELPER" 2>/dev/null); status=$?
assert_eq "without a token it fails, so Claude reports the server as failed" "1" "$status"
assert_eq "and prints no header" "" "$out"

# ---------------------------------------------------------------------------
# configure_ha_core_mcp
# ---------------------------------------------------------------------------
printf '\n%s\n' "configure_ha_core_mcp"

# Off is the default and nearly every install: no claude launch at all when
# there is nothing to remove (it costs seconds on a slow board, every boot).
reset_config
register
assert_eq "off by default, with nothing registered, no claude runs" "" "$(calls)"
assert_contains "and the log says it is off" "$(logs)" "enable_ha_core_mcp"
assert_eq "and nothing is probed" "no" "$(probed)"

reset_config
register "$ENTRY"
assert_eq "off, an earlier registration is removed" "mcp remove --scope user ha-core" "$(calls)"

reset_config
register "$THEIRS"
assert_eq "off, a user's own ha-core entry is kept" "" "$(calls)"

reset_config
register "not json"; rc=$?
assert_eq "off, an unparsable ~/.claude.json runs no claude" "" "$(calls)"
assert_eq "and does not fail the boot" "0" "$rc"

reset_config
set_config enable_ha_core_mcp "true"
register
assert_eq "on, with none registered, it is added in the user scope" \
    "mcp add-json --scope user ha-core" "$(calls)"
assert_eq "as an HTTP server at Core's MCP endpoint, its headers from the helper, and nothing else" \
    '{"headersHelper":"/opt/scripts/ha-core-mcp-headers.sh","type":"http","url":"http://supervisor/core/api/mcp"}' \
    "$(grep '^{' "$stubs/claude.log" | jq -cS .)"
assert_not_contains "the token never reaches the registration" "$(registered)" "live-token"
assert_eq "Core is probed in the background" "yes" "$(probed)"

reset_config
set_config enable_ha_core_mcp "true"
CLAUDE_STATUS=1 register; rc=$?
assert_eq "a failed registration does not fail the boot" "0" "$rc"
assert_contains "it warns with the command to run by hand" "$(logs)" \
    "claude mcp add-json --scope user ha-core"
assert_contains "and says claude's own reason" "$(logs)" "already exists"
assert_not_contains "and the token is not in the log" "$(logs)" "live-token"

reset_config
set_config enable_ha_core_mcp "true"
register "$ENTRY"
assert_eq "an unchanged registration costs no claude launch" "" "$(calls)"
assert_eq "is still probed" "yes" "$(probed)"
assert_contains "and the log says it is registered" "$(logs)" "is registered"

reset_config
set_config enable_ha_core_mcp "true"
register "$STALE"
assert_eq "a stale registration of ours is replaced" \
    "$(printf 'mcp remove --scope user ha-core\nmcp add-json --scope user ha-core')" "$(calls)"

reset_config
set_config enable_ha_core_mcp "true"
register "$THEIRS"
assert_eq "on, a user's own ha-core entry is neither removed nor replaced" "" "$(calls)"
assert_eq "and nothing is probed" "no" "$(probed)"
assert_contains "and the log says whose it is" "$(logs)" "did not register"

reset_config
set_config enable_ha_core_mcp "true"
TOKEN="" register "$ENTRY"
assert_eq "without a Supervisor token, an earlier registration is removed and none added" \
    "mcp remove --scope user ha-core" "$(calls)"
assert_eq "and nothing is probed" "no" "$(probed)"

reset_config
set_config enable_ha_core_mcp "true"
TOKEN="" register
assert_eq "and with none, no claude runs" "" "$(calls)"
assert_eq "and nothing is probed" "no" "$(probed)"

# The off path under production shell options, with an odd ~/.claude.json: a
# failing jq lookup must not end configure_ha_core_mcp under errexit.
rm -f "$stubs/claude.calls"
odd_home=$(new_tmpdir)
printf 'not json\n' > "$odd_home/.claude.json"
# shellcheck disable=SC2016  # expanded by the inner shell
out=$(run_under_bashio '
    bashio::config() { printf "%s\n" "${2:-}"; }
    . "$REPO_ROOT/claude-terminal/scripts/setup-ha-core-mcp.sh"
    HOME=$2
    PATH="$1:$PATH"
    configure_ha_core_mcp
    echo "configure returned"
' "$stubs" "$odd_home" 2>&1)
assert_contains "under bashio's errexit, an unparsable file does not end the boot" "$out" "configure returned"
assert_eq "and runs no claude" "no" "$([ -e "$stubs/claude.calls" ] && echo yes || echo no)"

# ---------------------------------------------------------------------------
# probe_ha_core_mcp
# ---------------------------------------------------------------------------
printf '\n%s\n' "probe_ha_core_mcp"

probe() {
    rm -f "$stubs/curl.args" "$stubs/curl.stdin"
    ( PATH="$stubs:$PATH"; SUPERVISOR_TOKEN=live-token
      export CURL_CODE CURL_EXIT
      probe_ha_core_mcp ) 2>&1
}

out=$(CURL_CODE=200 probe); rc=$?
assert_contains "200: connected" "$out" "answers"
assert_eq "and it returns 0" "0" "$rc"
args=$(cat "$stubs/curl.args")
assert_contains "it POSTs to Core's MCP endpoint" "$args" "http://supervisor/core/api/mcp"
assert_contains "as JSON" "$args" "Content-Type: application/json"
assert_contains "accepting a streamed answer" "$args" "Accept: application/json, text/event-stream"
assert_contains "an MCP initialize request" "$args" '"method":"initialize"'
assert_not_contains "the token stays off curl's command line" "$args" "live-token"
assert_eq "and goes in on stdin as the header" "Authorization: Bearer live-token" \
    "$(cat "$stubs/curl.stdin")"

out=$(CURL_CODE=404 probe)
assert_contains "404: says where to turn the server on" "$out" "Settings > System > AI"
out=$(CURL_CODE=401 probe)
assert_contains "401: the token was refused" "$out" "refused"
out=$(CURL_CODE=503 probe)
assert_contains "503: Core is not up yet" "$out" "not reachable yet"
out=$(CURL_CODE=406 probe); rc=$?
assert_contains "anything else: a warning naming the status" "$out" "HTTP 406"
assert_eq "and still 0" "0" "$rc"

# Real curl prints 000 AND exits non-zero when it cannot connect. Run under
# bashio's shell options: an unguarded $(curl ...) would end the probe there,
# which the cases above (options off) cannot see.
# shellcheck disable=SC2016  # expanded by the inner shell
out=$(run_under_bashio '
    bashio::log.info() { printf "INFO: %s\n" "$*"; }
    . "$REPO_ROOT/claude-terminal/scripts/setup-ha-core-mcp.sh"
    PATH="$1:$PATH"
    SUPERVISOR_TOKEN=live-token CURL_CODE=000 CURL_EXIT=7
    export CURL_CODE CURL_EXIT
    probe_ha_core_mcp
    echo "probe returned"
' "$stubs" 2>&1)
assert_contains "under bashio's errexit, curl failing to connect is still logged" "$out" "not reachable yet"
assert_contains "and the probe returns" "$out" "probe returned"

# ---------------------------------------------------------------------------
# report_app_mcp_servers
# ---------------------------------------------------------------------------
printf '\n%s\n' "report_app_mcp_servers"

SUP=http://supervisor
ENTRIES_URL="$SUP/core/api/config/config_entries/entry?domain=mcp"
# Three apps: two offer an MCP server, Samba does not. HA has added ESPHome's.
apps_fixture() {
    no_responses
    respond "$SUP/addons" '{"result":"ok","data":{"addons":[{"slug":"5c53de3b_esphome"},{"slug":"core_samba"},{"slug":"d5369777_music_assistant"}]}}'
    respond "$SUP/addons/5c53de3b_esphome/info" '{"result":"ok","data":{"slug":"5c53de3b_esphome","name":"ESPHome Device Builder","discovery":["esphome","mcp"]}}'
    respond "$SUP/addons/core_samba/info" '{"result":"ok","data":{"slug":"core_samba","name":"Samba share","discovery":[]}}'
    respond "$SUP/addons/d5369777_music_assistant/info" '{"result":"ok","data":{"slug":"d5369777_music_assistant","name":"Music Assistant","discovery":["music_assistant","mcp"]}}'
    respond "$ENTRIES_URL" '[{"entry_id":"01JQ7Z3V9K2M4N6P8R0S1T3W5X","domain":"mcp","title":"ESPHome Device Builder","state":"loaded"}]'
}

# report <true|false> [claude.json] - run it with a fresh HOME; prints its log.
report() {
    local home
    home=$(new_tmpdir)
    [ -n "${2:-}" ] && printf '%s\n' "$2" > "$home/.claude.json"
    rm -f "$stubs/curl.log"
    ( PATH="$stubs:$PATH"; HOME="$home"; SUPERVISOR_TOKEN=live-token
      HA_CORE_MCP_PROJECT_DIR="$project_dir"
      report_app_mcp_servers "$1" ) 2>&1
}
# The folder whose .mcp.json is Claude's project scope; empty unless a case
# writes one.
project_dir=$(new_tmpdir)
fetched() { cat "$stubs/curl.log" 2>/dev/null; }

apps_fixture
out=$(report false); rc=$?
assert_contains "off: one line names the apps that offer an MCP server" "$out" \
    "Other apps offer MCP servers (ESPHome Device Builder, Music Assistant)"
assert_contains "and the option that lets Claude use them" "$out" "enable_ha_core_mcp"
assert_not_contains "and not an app without one" "$out" "Samba"
assert_eq "it is one line" "1" "$(printf '%s\n' "$out" | grep -c .)"
assert_not_contains "off, Core's config entries are not asked for" "$(fetched)" "config_entries"
assert_eq "and it returns 0" "0" "$rc"

apps_fixture
out=$(report true)
esphome=$(printf '%s\n' "$out" | grep '^INFO: ESPHome Device Builder')
music=$(printf '%s\n' "$out" | grep '^INFO: Music Assistant')
assert_contains "on: an app HA has added is reported connected" "$esphome" "connected in Home Assistant"
assert_contains "and ha-core is offered only on condition: the app cannot see HA's selection" "$esphome" \
    "through 'ha-core' if that serves its tool set"
assert_contains "with the command for a server of its own, named from its slug" "$esphome" \
    "claude mcp add-json --scope user esphome '"
assert_eq "whose entry is that tool set alone, through the /core proxy, with our headers helper" \
    '{"headersHelper":"/opt/scripts/ha-core-mcp-headers.sh","type":"http","url":"http://supervisor/core/api/mcp/mcp-01JQ7Z3V9K2M4N6P8R0S1T3W5X"}' \
    "$(printf '%s' "$esphome" | sed "s/.*esphome '//; s/'\$//" | jq -cS .)"
assert_contains "an app HA has not added says where to add it" "$music" "Settings > Devices & services"
assert_contains "and ha-core again only on condition" "$music" "if that serves its tool set"
assert_not_contains "and gives no command" "$music" "claude mcp"
assert_eq "the hash in a slug is dropped and _ becomes -" "1" \
    "$(respond "$ENTRIES_URL" '[{"entry_id":"X","title":"Music Assistant","state":"loaded"}]'
       report true | grep -c "add-json --scope user music-assistant '")"
assert_eq "no claude runs: it only reports" "no" "$([ -e "$stubs/claude.calls" ] && echo yes || echo no)"
apps_fixture
report true >/dev/null
assert_not_contains "the token stays off curl's command line" "$(fetched)" "live-token"
assert_eq "and goes in on stdin" "Authorization: Bearer live-token" "$(cat "$stubs/curl.get-stdin")"

apps_fixture
OWN='{"mcpServers":{"esphome-builder":{"type":"http","url":"http://homeassistant:8123/api/mcp/mcp-01JQ7Z3V9K2M4N6P8R0S1T3W5X","headers":{"Authorization":"Bearer x"}}}}'
out=$(report true "$OWN" | grep '^INFO: ESPHome')
assert_contains "a server of the user's for that tool set is named, whatever its host" "$out" \
    "a server of its own, 'esphome-builder'"
assert_not_contains "and no command is offered" "$out" "claude mcp"
assert_not_contains "a user-scope one needs no scope named" "$out" "(local"

apps_fixture
LOCAL='{"projects":{"/config":{"mcpServers":{"esphome-builder":{"type":"http","url":"http://homeassistant:8123/api/mcp/mcp-01JQ7Z3V9K2M4N6P8R0S1T3W5X"}}}}}'
out=$(report true "$LOCAL" | grep '^INFO: ESPHome')
assert_contains "one in a folder's local scope is found too" "$out" \
    "a server of its own, 'esphome-builder' (local to /config)"
assert_not_contains "and no command is offered for it" "$out" "claude mcp"

apps_fixture
printf '%s\n' '{"mcpServers":{"esphome":{"type":"http","url":"http://supervisor/core/api/mcp/mcp-01JQ7Z3V9K2M4N6P8R0S1T3W5X"}}}' \
    > "$project_dir/.mcp.json"
out=$(report true | grep '^INFO: ESPHome')
assert_contains "so is one in the project scope's .mcp.json" "$out" \
    "a server of its own, 'esphome' (in $project_dir/.mcp.json)"
printf 'not json\n' > "$project_dir/.mcp.json"
out=$(report true "$OWN" | grep '^INFO: ESPHome')
assert_contains "an unreadable .mcp.json does not hide the other scopes" "$out" "'esphome-builder'"
rm -f "$project_dir/.mcp.json"

apps_fixture
STDIO='{"projects":{"/config":{"mcpServers":{"local-tool":{"type":"stdio","command":"x"}}}}}'
out=$(report true "$STDIO" | grep '^INFO: ESPHome')
assert_contains "servers with no URL are passed over" "$out" "add-json --scope user esphome"

apps_fixture
respond "$ENTRIES_URL" '[{"entry_id":"01M5","title":"ESPHome Device Builder","state":"setup_retry"}]'
assert_contains "an entry HA has not loaded says so, with its state" \
    "$(report true | grep '^INFO: ESPHome')" "not loaded (setup_retry)"

apps_fixture
respond "$ENTRIES_URL" '[{"entry_id":"OLD","title":"ESPHome Device Builder","state":"not_loaded"},{"entry_id":"NEW","title":"ESPHome Device Builder","state":"loaded"}]'
assert_contains "of two entries for one app, the loaded one is used" \
    "$(report true | grep '^INFO: ESPHome')" "mcp-NEW"

apps_fixture
rm -f "$stubs/responses/$(printf '%s' "$ENTRIES_URL" | tr -c 'A-Za-z0-9' _)"
out=$(report true)
assert_contains "with Core's entries out of reach, the apps are still named" "$out" \
    "ESPHome Device Builder offers an MCP server"
assert_not_contains "but not called un-added" "$out" "Settings > Devices"
assert_not_contains "nor given a command" "$out" "claude mcp"

apps_fixture
out=$(report true "not json" | grep '^INFO: ESPHome')
assert_contains "an unreadable ~/.claude.json still gets the command" "$out" "add-json --scope user esphome"

no_responses
respond "$SUP/addons" '{"result":"ok","data":{"addons":[{"slug":"core_samba"}]}}'
respond "$SUP/addons/core_samba/info" '{"result":"ok","data":{"slug":"core_samba","name":"Samba share","discovery":[]}}'
assert_eq "with no app offering one, nothing is logged" "" "$(report false)"
assert_eq "on, too" "" "$(report true)"

no_responses
respond "$SUP/addons" '{"result":"ok","data":{"addons":[{"slug":"../core/api"},{"slug":"5c53de3b_esphome"}]}}'
respond "$SUP/addons/5c53de3b_esphome/info" '{"result":"ok","data":{"slug":"5c53de3b_esphome","name":"ESPHome Device Builder","discovery":["mcp"]}}'
report false >/dev/null
assert_not_contains "a slug that is not [a-z0-9_] is never put in a URL" "$(fetched)" "../core"

no_responses
out=$(report true); rc=$?
assert_eq "with no Supervisor answering, nothing is logged" "" "$out"
assert_eq "and it returns 0" "0" "$rc"

# Through configure_ha_core_mcp: on, off, and with no token.
apps_fixture
reset_config
set_config enable_ha_core_mcp "true"
register
assert_contains "configure, on, reports the apps" "$(logs)" "ESPHome Device Builder offers an MCP server, connected"
assert_eq "and still registers ha-core alone" "mcp add-json --scope user ha-core" "$(calls)"
reset_config
register
assert_contains "configure, off, names them and the option" "$(logs)" "Other apps offer MCP servers"
reset_config
TOKEN="" register
assert_not_contains "configure, off with no token, asks the Supervisor nothing" "$(fetched)" "/addons"
reset_config
set_config enable_ha_core_mcp "true"
register "$THEIRS"
assert_not_contains "a user's own ha-core: no report naming ha-core as the way in" "$(logs)" "offers an MCP server"
no_responses

# Under bashio's shell options, with every Supervisor call failing as real
# curl does (exit 22): the background report must end quietly, not abort.
# shellcheck disable=SC2016  # expanded by the inner shell
out=$(run_under_bashio '
    bashio::log.info() { printf "INFO: %s\n" "$*"; }
    . "$REPO_ROOT/claude-terminal/scripts/setup-ha-core-mcp.sh"
    PATH="$1:$PATH"
    SUPERVISOR_TOKEN=live-token
    report_app_mcp_servers true
    echo "report returned"
' "$stubs" 2>&1)
assert_contains "under bashio's errexit, a Supervisor that does not answer ends the report quietly" \
    "$out" "report returned"

finish_suite
