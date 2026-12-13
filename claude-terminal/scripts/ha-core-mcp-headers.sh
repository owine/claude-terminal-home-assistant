#!/bin/sh
# Claude Code's headersHelper for the ha-core MCP server (setup-ha-core-mcp.sh).
#
# Claude runs this when it connects to Home Assistant Core's MCP server and sends
# the JSON object it prints as request headers. The token comes from the
# session's own environment - every Claude session here already has
# SUPERVISOR_TOKEN (tmux.conf's update-environment) - so ~/.claude.json holds
# this script's path, never the token, and jq reads it from the
# environment so it stays off jq's command line. Plain sh: Claude runs it outside
# bashio and s6.
if [ -z "${SUPERVISOR_TOKEN:-}" ]; then
    echo "ha-core-mcp-headers: SUPERVISOR_TOKEN is not set in this session" >&2
    exit 1
fi
exec jq -cn '{Authorization: ("Bearer " + $ENV.SUPERVISOR_TOKEN)}'
