#!/usr/bin/env bash
# Unit tests for claude-terminal/scripts/setup-ha-core-mcp.sh and
# ha-core-mcp-headers.sh: registering Home Assistant's own MCP server with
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
set_config enable_ha_core_mcp "true"
register
assert_eq "on, it is (re)placed in the user scope" \
    "$(printf 'mcp remove --scope user ha-core\nmcp add-json --scope user ha-core')" "$(calls)"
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

reset_config
set_config enable_ha_core_mcp "true"
TOKEN="" register "$ENTRY"
assert_eq "without a Supervisor token, an earlier registration is removed and none added" \
    "mcp remove --scope user ha-core" "$(calls)"

reset_config
set_config enable_ha_core_mcp "true"
TOKEN="" register
assert_eq "and with none, no claude runs" "" "$(calls)"

finish_suite
