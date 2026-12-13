#!/command/with-contenv bashio
# Register Home Assistant's own MCP server with Claude Code
# (enable_ha_core_mcp, off by default).
#
# Core's mcp_server integration serves, at /api/mcp, every AI tool set its
# options select: Home Assistant's own, those integrations add, and - since
# HA 2026.10 - each MCP server another app announced through Supervisor
# discovery and the user added in Devices & services (Core's MCP client turns
# each into a tool set, mcp-<slug>). One registration here brings Claude
# whatever the user has connected in Home Assistant.
#
# Why this route: an app cannot read Supervisor's discovery messages (GET
# /discovery is Core-only; each carries its server's secret-path URL, which
# is that server's credential). Core's MCP server is the sanctioned way in.
#
# How Claude reaches it: straight through Supervisor's /core proxy, which
# streams SSE and forwards Mcp-Session-Id both ways for exactly this. The
# proxy wants this app's token; Claude's headersHelper
# (ha-core-mcp-headers.sh) reads it from the session's environment at connect
# time, so the entry in ~/.claude.json is a URL and a script path, never the
# token. Requests run as Core's Supervisor user (admin group), which
# mcp_server's require_admin accepts.
#
# Not migration-proof: the /core proxy over TCP needs the token, which
# supervisor_api_tcp: false withholds, and Supervisor plans to retire both.
# Claude Code cannot dial a Unix socket, so the successor is a loopback relay
# to the Supervisor socket, registered by URL alone as ha-mcp is. Only the
# registration in configure_ha_core_mcp would change.
#
# run.sh sources this file and calls configure_ha_core_mcp.

set -e

HA_CORE_MCP_NAME="ha-core"
# A test seam, like HA_MCP_DATA_DIR in setup-ha-mcp.sh.
HA_CORE_MCP_URL="${HA_CORE_MCP_URL:-http://supervisor/core/api/mcp}"
HA_CORE_MCP_HEADERS_HELPER="/opt/scripts/ha-core-mcp-headers.sh"

# unregister_ha_core_mcp [--if-present] - remove the registration. With
# --if-present, jq looks first and an install without one spends no claude
# launch (the option is off on nearly every install, and this runs every
# boot). The register path calls it bare: `claude mcp add*` will not replace
# an entry. Bounded by timeout like every claude call on the boot path (see
# unregister_ha_mcp in setup-ha-mcp.sh).
unregister_ha_core_mcp() {
    if [ "${1:-}" = "--if-present" ] && ! jq -e --arg name "$HA_CORE_MCP_NAME" \
        '.mcpServers[$name]' "$HOME/.claude.json" >/dev/null 2>&1; then
        return 0
    fi
    timeout 30 claude mcp remove --scope user "$HA_CORE_MCP_NAME" >/dev/null 2>&1 || true
}

# probe_ha_core_mcp - ask Core's MCP server once whether it answers, and say
# in the log what to do if not. Never fails: run in the background, so boot
# does not wait on it, and Claude reconnects on its own once Core answers.
#
# The token goes to curl on stdin (-H @-), not its command line. curl prints
# 000 *and* exits non-zero when it cannot connect or times out; under
# bashio's errexit an unguarded substitution would end the probe before it
# logs, hence `|| true`. A 200 whose SSE body outlasts --max-time still
# prints 200. The Accept header is the streamable-HTTP one: servers may
# answer 406 without it.
probe_ha_core_mcp() {
    local status
    local request='{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"claude-terminal-probe","version":"1.0"}}}'
    status=$(printf 'Authorization: Bearer %s\n' "${SUPERVISOR_TOKEN:-}" \
        | curl -s -o /dev/null -w '%{http_code}' --max-time 5 -X POST \
            -H @- \
            -H 'Content-Type: application/json' \
            -H 'Accept: application/json, text/event-stream' \
            --data "$request" "$HA_CORE_MCP_URL") || true
    case "$status" in
        2[0-9][0-9])
            bashio::log.info "Home Assistant's MCP server answers; Claude has it as '${HA_CORE_MCP_NAME}'" ;;
        404)
            bashio::log.warning "Home Assistant's MCP server is not enabled: turn it on under Settings > System > AI, then run /mcp in Claude to reconnect '${HA_CORE_MCP_NAME}'" ;;
        401|403)
            bashio::log.warning "Home Assistant refused this app's token for its MCP server (HTTP ${status})" ;;
        000|502|503|504|"")
            bashio::log.info "Home Assistant is not reachable yet; Claude connects '${HA_CORE_MCP_NAME}' once it is (/mcp reconnects)" ;;
        *)
            bashio::log.warning "Home Assistant's MCP server answered HTTP ${status}" ;;
    esac
    return 0
}

configure_ha_core_mcp() {
    local enabled json
    enabled=$(bashio::config 'enable_ha_core_mcp' 'false')

    if [ "$enabled" != "true" ]; then
        bashio::log.info "Home Assistant's own MCP server is not connected (enable_ha_core_mcp is off)"
        unregister_ha_core_mcp --if-present
        return 0
    fi

    if [ -z "${SUPERVISOR_TOKEN:-}" ]; then
        bashio::log.warning "SUPERVISOR_TOKEN not available - Home Assistant's MCP server not registered"
        unregister_ha_core_mcp --if-present
        return 0
    fi

    bashio::log.info "Registering Home Assistant's own MCP server with Claude as '${HA_CORE_MCP_NAME}'..."
    unregister_ha_core_mcp

    json=$(jq -cn --arg url "$HA_CORE_MCP_URL" --arg helper "$HA_CORE_MCP_HEADERS_HELPER" \
        '{type: "http", url: $url, headersHelper: $helper}')
    if timeout 30 claude mcp add-json --scope user "$HA_CORE_MCP_NAME" "$json" >/dev/null 2>&1; then
        bashio::log.info "Home Assistant's MCP server registered"
    else
        bashio::log.warning "Failed to register Home Assistant's MCP server - continuing without it"
        bashio::log.warning "You can manually run: claude mcp add-json --scope user ${HA_CORE_MCP_NAME} '${json}'"
    fi

    probe_ha_core_mcp &
    return 0
}

# Sourced by run.sh. Run on its own, refuse: the registration belongs to boot.
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "setup-ha-core-mcp.sh is sourced by run.sh at startup; restart the app to re-register" >&2
    exit 1
fi
