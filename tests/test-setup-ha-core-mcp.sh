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
# curl: records its arguments and stdin, prints CURL_CODE, exits CURL_EXIT.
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
for arg in "\$@"; do printf '%s\n' "\$arg"; done > "$stubs/curl.args"
cat > "$stubs/curl.stdin"
printf '%s' "\${CURL_CODE:-200}"
exit "\${CURL_EXIT:-0}"
EOT
chmod +x "$stubs/claude" "$stubs/curl"

# register [claude.json] - run configure_ha_core_mcp from / with a fresh HOME
# seeded with <claude.json>, then wait for its background probe, so no case
# races its own assertions or reaches a real network.
register() {
    local home
    home=$(new_tmpdir)
    [ -n "${1:-}" ] && printf '%s\n' "$1" > "$home/.claude.json"
    rm -f "$stubs/claude.log" "$stubs/claude.calls" "$stubs/curl.args" \
        "$stubs/curl.stdin" "$stubs/stderr"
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

finish_suite
