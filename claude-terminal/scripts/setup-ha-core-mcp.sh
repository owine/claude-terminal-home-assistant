#!/command/with-contenv bashio
# Register Home Assistant Core's MCP server with Claude Code
# (enable_ha_core_mcp, off by default).
#
# Core's mcp_server integration serves, at /api/mcp, every AI tool set its
# options select: Home Assistant's own, those integrations add, and - since
# HA 2026.10 - each MCP server another app announced through Supervisor
# discovery and the user added in Devices & services. Core's MCP client turns
# each into a tool set with the id mcp-<slug>, or mcp-<config entry id> when
# the entry has no slug, and names its tools <server name>__<tool> (in Claude,
# mcp__ha-core__esphome-device-builder__get_config). One registration here
# brings Claude whatever the user has connected in Home Assistant.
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
# Every boot it also names the apps that offer an MCP server (their manifest
# lists `mcp` under discovery, which /addons/<slug>/info shows this app; the
# discovery message itself stays Core-only). With the option on it says, from
# Core's config entries for its MCP client, whether Home Assistant has added
# each one, and for one it has, prints a registration of that tool set alone
# (Core serves each at /api/mcp/<tool set id>, here mcp-<config entry id>)
# that the user may add under a name of their own. The app never adds or
# removes those entries.
#
# run.sh sources this file and calls configure_ha_core_mcp.

set -e

HA_CORE_MCP_NAME="ha-core"
# A test seam, like HA_MCP_DATA_DIR in setup-ha-mcp.sh.
HA_CORE_MCP_URL="${HA_CORE_MCP_URL:-http://supervisor/core/api/mcp}"
HA_CORE_MCP_HEADERS_HELPER="/opt/scripts/ha-core-mcp-headers.sh"
# Supervisor's address, and the folder whose .mcp.json report_app_mcp_servers
# reads, Claude's project scope there. Test seams.
HA_CORE_MCP_SUPERVISOR="${HA_CORE_MCP_SUPERVISOR:-http://supervisor}"
HA_CORE_MCP_PROJECT_DIR="${HA_CORE_MCP_PROJECT_DIR:-/config}"

# ha_core_mcp_entry <ours|foreign|current> - what ~/.claude.json holds under
# ha-core. `ours`: an entry this app wrote, known by its headersHelper path,
# which nothing else would name. `foreign`: anything else there - a user's own
# server under the same name, which this file never removes or replaces (as
# setup-ha-mcp.sh does for ha-mcp's names). `current`: ours exactly as it
# would be registered now, so a boot has nothing to change. An absent or
# unparsable file holds none of them.
ha_core_mcp_entry() {
    local filter
    # shellcheck disable=SC2016  # jq's variables
    case "$1" in
        ours) filter='type == "object" and .headersHelper == $helper' ;;
        foreign) filter='. != null and (type != "object" or .headersHelper != $helper)' ;;
        current) filter='. == {type: "http", url: $url, headersHelper: $helper}' ;;
        *) return 2 ;;
    esac
    jq -e --arg name "$HA_CORE_MCP_NAME" --arg url "$HA_CORE_MCP_URL" \
        --arg helper "$HA_CORE_MCP_HEADERS_HELPER" \
        ".mcpServers[\$name] | ${filter}" "$HOME/.claude.json" >/dev/null 2>&1
}

# unregister_ha_core_mcp - remove this app's registration, and nothing else.
# jq looks first, so a boot with none spends no claude launch (the option is
# off on nearly every install, and this runs every boot). Bounded by timeout
# like every claude call on the boot path (see unregister_ha_mcp).
unregister_ha_core_mcp() {
    ha_core_mcp_entry ours || return 0
    timeout 30 claude mcp remove --scope user "$HA_CORE_MCP_NAME" >/dev/null 2>&1 || true
}

# probe_ha_core_mcp - ask Core's MCP server once whether it answers, and say
# in the log what to do if not. Never fails: run in the background, so boot
# does not wait on it. Claude sessions started once Core answers connect;
# an open one needs /mcp to reconnect.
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
        | curl -s -o /dev/null -w '%{http_code}' --max-time 5 \
            -H @- \
            -H 'Content-Type: application/json' \
            -H 'Accept: application/json, text/event-stream' \
            --data "$request" "$HA_CORE_MCP_URL") || true
    case "$status" in
        2[0-9][0-9])
            bashio::log.info "Home Assistant Core's MCP server answers" ;;
        404)
            bashio::log.warning "Home Assistant Core's MCP server is not enabled: turn it on under Settings > System > AI, then run /mcp in Claude to reconnect '${HA_CORE_MCP_NAME}'" ;;
        401|403)
            bashio::log.warning "Home Assistant refused this app's token for its MCP server (HTTP ${status})" ;;
        000|502|503|504|"")
            bashio::log.info "Home Assistant is not reachable yet; Claude connects '${HA_CORE_MCP_NAME}' once it is (/mcp reconnects)" ;;
        *)
            bashio::log.warning "Home Assistant Core's MCP server answered HTTP ${status}" ;;
    esac
    return 0
}

# supervisor_get <path> - GET a Supervisor path (Core's API under /core/api),
# printing the body. The token goes to curl on stdin, as in probe_ha_core_mcp.
# Fails on any error or HTTP status >= 400.
supervisor_get() {
    printf 'Authorization: Bearer %s\n' "${SUPERVISOR_TOKEN:-}" \
        | curl -sf --max-time 5 -H @- "${HA_CORE_MCP_SUPERVISOR}$1"
}

# report_app_mcp_servers <true|false> - log the installed apps that offer an
# MCP server, and with enable_ha_core_mcp on (true), how Claude can reach
# each. Log only: never registers anything, never fails, runs in the
# background. Every call is bounded, and a lookup that fails says less
# rather than something wrong: with Core's config entries out of reach (Core
# still starting after a host reboot) the apps are named with no advice.
report_app_mcp_servers() {
    local enabled=$1 slugs slug info apps='[]' entries servers lines line

    slugs=$(supervisor_get /addons | jq -r '.data.addons[].slug') || return 0
    for slug in $slugs; do
        # Slugs are [a-z0-9_]; anything else is not put in a URL.
        [[ "$slug" =~ ^[a-z0-9_]+$ ]] || continue
        info=$(supervisor_get "/addons/${slug}/info") || continue
        apps=$(jq -c --argjson apps "$apps" \
            '$apps + [.data | select((.discovery // []) | index("mcp")) | {slug, name}]' \
            <<<"$info") || continue
    done
    [ "$(jq length <<<"$apps")" -gt 0 ] || return 0

    if [ "$enabled" != "true" ]; then
        bashio::log.info "Other apps offer MCP servers ($(jq -r 'map(.name) | join(", ")' <<<"$apps")): enable_ha_core_mcp lets Claude use them through Home Assistant"
        return 0
    fi

    entries=$(supervisor_get '/core/api/config/config_entries/entry?domain=mcp' \
        | jq -c 'if type == "array" then . else error("not a list") end') || entries=''
    # Every server the user has, in each scope Claude reads: user, local
    # (~/.claude.json, per folder) and project (.mcp.json), as
    # [{name, scope, url}]. An unreadable file adds none.
    # shellcheck disable=SC2016  # jq's variables
    servers=$( { jq -c '
            def list(scope): objects | to_entries[]
                | {name: .key, scope: scope, url: (.value.url? // null)};
            [(.mcpServers | list("user")),
             (.projects | objects | to_entries[] | .key as $dir
                | .value.mcpServers | list("local to " + $dir))]' \
            "$HOME/.claude.json" 2>/dev/null || echo '[]'
        jq -c --arg file "${HA_CORE_MCP_PROJECT_DIR}/.mcp.json" '
            [.mcpServers | objects | to_entries[]
                | {name: .key, scope: ("in " + $file), url: (.value.url? // null)}]' \
            "${HA_CORE_MCP_PROJECT_DIR}/.mcp.json" 2>/dev/null || echo '[]'
        } | jq -sc 'add') || servers='[]'

    # One line per app. The entry Home Assistant made for an app is told by
    # its title, which is the app's name. A server of the user's is told by
    # its URL ending in that entry's tool set path, whatever its host and
    # scope. Whether ha-core serves the app's tool set is up to the tool sets
    # selected in Home Assistant, which its REST API does not show: the
    # lines say "if", never that it does.
    # shellcheck disable=SC2016  # jq's variables
    lines=$(jq -r --argjson entries "${entries:-null}" --argjson servers "$servers" \
        --arg base "$HA_CORE_MCP_URL" --arg helper "$HA_CORE_MCP_HEADERS_HELPER" \
        --arg core "$HA_CORE_MCP_NAME" '
        .[] | . as $app
        | ($app.name + " offers an MCP server") as $head
        | if $entries == null then $head
          else ([$entries[] | select(.title == $app.name)]
                | (map(select(.state == "loaded")) + .) | first) as $entry
          | if $entry == null then
              $head + ": add it in Home Assistant under Settings > Devices & services; Claude then reaches it through \u0027" + $core + "\u0027 if that serves its tool set"
            elif $entry.state != "loaded" then
              $head + ", added in Home Assistant but not loaded (" + ($entry.state | tostring) + ")"
            else ("/mcp-" + $entry.entry_id) as $path
              | ([$servers[] | select(.url | type == "string" and endswith($path))] | first) as $own
              | if $own != null then
                  $head + ", connected in Home Assistant; Claude has it as a server of its own, \u0027" + $own.name + "\u0027"
                    + (if $own.scope == "user" then "" else " (" + $own.scope + ")" end)
                else
                  ($app.slug | sub("^[0-9a-f]{8}_"; "") | gsub("_"; "-")) as $name
                  | $head + ", connected in Home Assistant: Claude reaches it through \u0027" + $core
                    + "\u0027 if that serves its tool set, or as a server of its own with: claude mcp add-json --scope user " + $name + " \u0027"
                    + ({type: "http", url: ($base + $path), headersHelper: $helper} | tojson) + "\u0027"
                end
            end
          end' <<<"$apps") || return 0
    while IFS= read -r line; do
        [ -n "$line" ] && bashio::log.info "$line"
    done <<<"$lines"
    return 0
}

configure_ha_core_mcp() {
    local enabled json out
    enabled=$(bashio::config 'enable_ha_core_mcp' 'false')

    if [ "$enabled" != "true" ]; then
        bashio::log.info "Home Assistant Core's MCP server is not connected (enable_ha_core_mcp is off)"
        unregister_ha_core_mcp
        [ -z "${SUPERVISOR_TOKEN:-}" ] || report_app_mcp_servers false &
        return 0
    fi

    if [ -z "${SUPERVISOR_TOKEN:-}" ]; then
        bashio::log.warning "SUPERVISOR_TOKEN not available - Home Assistant Core's MCP server not registered"
        unregister_ha_core_mcp
        return 0
    fi

    if ha_core_mcp_entry foreign; then
        bashio::log.warning "Claude already has an MCP server named '${HA_CORE_MCP_NAME}' that this app did not register: keeping it, and not registering Home Assistant Core's"
        bashio::log.warning "To let the app register it, run 'claude mcp remove --scope user ${HA_CORE_MCP_NAME}' and restart the app"
        return 0
    fi

    json=$(jq -cn --arg url "$HA_CORE_MCP_URL" --arg helper "$HA_CORE_MCP_HEADERS_HELPER" \
        '{type: "http", url: $url, headersHelper: $helper}')
    if ha_core_mcp_entry current; then
        bashio::log.info "Home Assistant Core's MCP server is registered with Claude as '${HA_CORE_MCP_NAME}'"
    else
        bashio::log.info "Registering Home Assistant Core's MCP server with Claude as '${HA_CORE_MCP_NAME}'..."
        # claude mcp add-json will not replace an entry, so ours is removed first.
        unregister_ha_core_mcp
        if out=$(timeout 30 claude mcp add-json --scope user "$HA_CORE_MCP_NAME" "$json" 2>&1); then
            bashio::log.info "Home Assistant Core's MCP server registered"
        else
            bashio::log.warning "Failed to register Home Assistant Core's MCP server - continuing without it: ${out//\\/\\\\}"
            bashio::log.warning "You can manually run: claude mcp add-json --scope user ${HA_CORE_MCP_NAME} '${json}'"
        fi
    fi

    probe_ha_core_mcp &
    report_app_mcp_servers true &
    return 0
}

# Sourced by run.sh. Run on its own, refuse: the registration belongs to boot.
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "setup-ha-core-mcp.sh is sourced by run.sh at startup; restart the app to re-register" >&2
    exit 1
fi
