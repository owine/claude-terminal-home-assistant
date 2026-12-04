#!/command/with-contenv bashio
# Setup ha-mcp (Home Assistant MCP Server) for Claude Code
# This script configures Claude Code to use ha-mcp for Home Assistant integration
# Repository: https://github.com/homeassistant-ai/ha-mcp

set -e

# ha-mcp is pre-installed at build time via uv sync --locked
HA_MCP_BIN="/opt/ha-mcp/.venv/bin/ha-mcp"

# Check if ha-mcp setup should be enabled
configure_ha_mcp_server() {
    local enable_ha_mcp
    enable_ha_mcp=$(bashio::config 'enable_ha_mcp' 'true')

    if [ "$enable_ha_mcp" != "true" ]; then
        bashio::log.info "ha-mcp integration is disabled in configuration"
        return 0
    fi

    bashio::log.info "Setting up ha-mcp (Home Assistant MCP Server)..."

    # Check for supervisor token (required for HA API access)
    if [ -z "${SUPERVISOR_TOKEN:-}" ]; then
        bashio::log.warning "SUPERVISOR_TOKEN not available - ha-mcp setup skipped"
        bashio::log.warning "MCP server requires Supervisor API access"
        return 0
    fi

    # Verify pre-installed ha-mcp binary exists
    if [ ! -x "$HA_MCP_BIN" ]; then
        bashio::log.warning "ha-mcp binary not found at ${HA_MCP_BIN} - setup skipped"
        bashio::log.warning "This may indicate a build issue. Try reinstalling the app."
        return 0
    fi

    # Configure Claude Code to use ha-mcp
    # The MCP server will connect to Home Assistant via the Supervisor API
    bashio::log.info "Configuring Claude Code MCP server for Home Assistant..."

    # Remove existing ha-mcp configuration if present (to ensure clean state).
    # Both claude calls here run on the boot path, ahead of start_web_terminal,
    # so neither may block startup: a wedged claude binary (e.g. spinning at
    # 100% CPU on a VM whose virtual CPU masks AVX - see check_cpu_capabilities
    # in health-check.sh) would otherwise hang the add-on here forever with no
    # terminal ever coming up. These are local config file edits; 30s is ample.
    #
    #
    # The server lives in the *user* scope, so every session loads it whatever
    # working_directory it starts in. Earlier versions registered it with no
    # --scope, which is the local scope: ~/.claude.json keys that by the
    # directory claude ran in, /config, and a session started anywhere else -
    # a subdirectory of /config or a git repo inside it included - never loaded
    # it. That entry is removed here, by scope: with both present, a bare
    # `claude mcp remove` refuses to choose. jq looks first, so a boot with
    # nothing to migrate spends no claude call on it. The user-scope remove
    # must stay too: `claude mcp add` will not replace an existing entry.
    # HA_MCP_LEGACY_DIR is a test seam.
    local legacy_dir="${HA_MCP_LEGACY_DIR:-/config}"
    if jq -e --arg dir "$legacy_dir" '.projects[$dir].mcpServers["home-assistant"]' \
        "$HOME/.claude.json" >/dev/null 2>&1; then
        bashio::log.info "Moving ha-mcp from ${legacy_dir}'s local scope to the user scope"
        (cd "$legacy_dir" && timeout 30 claude mcp remove --scope local home-assistant) >/dev/null 2>&1 || true
    fi
    timeout 30 claude mcp remove --scope user home-assistant >/dev/null 2>&1 || true

    # Add ha-mcp as MCP server using pre-installed binary
    # Environment variables:
    #   HOMEASSISTANT_URL: Internal Supervisor API endpoint
    #   HOMEASSISTANT_TOKEN: Supervisor token for authentication
    #
    # No skills switch: ha-mcp registers its bundled skills unconditionally
    # (skill:// resources, the MCP Skills extension and ha_get_skill_guide).
    # The ENABLE_SKILLS / ENABLE_SKILLS_AS_TOOLS variables once passed here
    # are read by no ha-mcp release from 9.3.0 on.
    #
    # HOMEASSISTANT_TOKEN is stored as the literal string ${SUPERVISOR_TOKEN} --
    # the single quotes are deliberate, so this shell does NOT expand it. Claude
    # Code expands ${VAR} from its own environment when it launches the MCP
    # server, which keeps the live Supervisor credential out of the on-disk MCP
    # config under $HOME (/data/home/.claude.json) and therefore out of every
    # Home Assistant backup. Double quotes here wrote the token verbatim into
    # /data, against this repo's own credential-handling convention.
    #
    # The token is present where it is actually needed: run.sh runs under
    # with-contenv, so SUPERVISOR_TOKEN is in the environment the tmux server,
    # ttyd and claude inherit, and tmux.conf lists it in update-environment so
    # re-attached sessions keep it.
    #
    # HA_MCP_DISABLE_UPDATE_CHECK / FASTMCP_CHECK_FOR_UPDATES: ha-mcp asks PyPI
    # for a newer ha-mcp, and its bundled fastmcp for a newer fastmcp, BEFORE it
    # answers Claude's MCP handshake. When DNS is not answering yet - at boot -
    # each lookup blocks for the resolver's ~5 s timeout (httpx's own timeout
    # does not cover name resolution), which on a slow box pushed startup past
    # Claude Code's 30 s MCP timeout: the server came up "failed" until
    # reconnected from /mcp. Neither answer is useful here; the image pins
    # ha-mcp and Renovate bumps it.
    # shellcheck disable=SC2016  # the literal ${SUPERVISOR_TOKEN} is the point
    if timeout 30 claude mcp add --scope user home-assistant \
        --env "HOMEASSISTANT_URL=http://supervisor/core" \
        --env 'HOMEASSISTANT_TOKEN=${SUPERVISOR_TOKEN}' \
        --env "HA_MCP_DISABLE_UPDATE_CHECK=true" \
        --env "FASTMCP_CHECK_FOR_UPDATES=off" \
        -- "$HA_MCP_BIN"; then
        bashio::log.info "ha-mcp configured successfully!"
        bashio::log.info "Claude Code now has access to Home Assistant via MCP"
        bashio::log.info "Available tools: entity control, automations, scripts, history, and more"
    else
        bashio::log.warning "Failed to configure ha-mcp - continuing without MCP integration"
        bashio::log.warning "You can manually run: claude mcp add --scope user home-assistant --env HOMEASSISTANT_URL=http://supervisor/core --env 'HOMEASSISTANT_TOKEN=\${SUPERVISOR_TOKEN}' -- ${HA_MCP_BIN}"
    fi
}

# Run setup if executed directly
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    configure_ha_mcp_server
fi
