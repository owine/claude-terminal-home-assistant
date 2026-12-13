#!/usr/bin/env bash
# Unit tests for claude-terminal/scripts/setup-ha-core-mcp.sh and
# ha-core-mcp-headers.sh: registering Home Assistant's own MCP server with
# Claude Code (enable_ha_core_mcp), with claude and curl stubbed.

# shellcheck source=tests/lib.sh
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

CURRENT_SUITE="setup-ha-core-mcp.sh"

HELPER="$REPO_ROOT/claude-terminal/scripts/ha-core-mcp-headers.sh"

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

finish_suite
