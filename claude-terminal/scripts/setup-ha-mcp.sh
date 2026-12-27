#!/command/with-contenv bashio
# Setup ha-mcp (Home Assistant MCP Server) for Claude Code
# Repository: https://github.com/homeassistant-ai/ha-mcp
#
# ha-mcp runs as ONE long-lived HTTP server (ha-mcp-web) on loopback, started
# under run.sh's supervise(), and Claude Code is registered against its URL.
# ha-mcp 9.4.0 deprecated the stdio mode used until then (ha-mcp#3259), where
# every Claude session spawned its own server plus a settings-UI sidecar.
#
# run.sh sources this file and calls configure_ha_mcp_server, which uses
# run.sh's supervise, wait_for_http and log_output_line.

set -e

# ha-mcp is pre-installed at build time via uv sync --locked
HA_MCP_BIN="/opt/ha-mcp/.venv/bin/ha-mcp-web"

# Loopback only, next to ttyd's 7681. See run_ha_mcp for why it must never
# listen on 0.0.0.0.
#
# Any URL this app has registered before must stay recognised in
# HA_MCP_OWN_ENTRY, or a changed port/path would turn the old entry "foreign"
# and keep the bundled server off.
HA_MCP_PORT=7682
HA_MCP_URL="http://127.0.0.1:${HA_MCP_PORT}/mcp"

# The name Claude knows the bundled server by, so its tools are
# mcp__ha-mcp__<tool>. Up to 3.7 it was home-assistant, the name ha-mcp's own
# docs give a user's server: this app's entry under the old name is moved to
# the new one, and anything else under either name is the user's own ha-mcp.
HA_MCP_NAME="ha-mcp"
HA_MCP_OLD_NAME="home-assistant"

# ha-mcp's settings and caches. ha-mcp detects an app container by its
# SUPERVISOR_TOKEN and then writes them to the ROOT of /data, among this
# app's own files; HA_MCP_CONFIG_DIR gives them a folder of their own.
# Backups stay in /data/ha_mcp_backups, a path ha-mcp fixes for apps.
# Both are test seams.
HA_MCP_DATA_DIR="${HA_MCP_DATA_DIR:-/data/ha-mcp}"
HA_MCP_LEGACY_DATA_DIR="${HA_MCP_LEGACY_DATA_DIR:-/data}"

# What ha-mcp keeps in its data dir (ha_mcp/utils/data_paths.py and the
# *_FILENAME constants), plus the stdio settings sidecar's state files.
HA_MCP_DATA_FILES=(
    tool_config.json tool_metadata.json feature_flags.json
    backup_settings.json theme_prefs.json entity_visibility.json
    approval_pin.json tool_policy.json
    ui.url ui.pid ui.state files.lock sidecar.log settings_ui_disabled
)

# run_ha_mcp - run the server once, its output prefixed into the app log.
# Under pipefail the pipeline's status is the server's, which supervise reports.
#
# The environment is the whole configuration, so this is the place to read it:
#
# - MCP_HOST=127.0.0.1 is load-bearing. The HTTP endpoint has no auth beyond
#   its path, and any server-wide credential reaches Home Assistant with the
#   app's admin token. On 0.0.0.0 (ha-mcp's default) every other container on
#   the hassio network could drive Home Assistant through it. On loopback only
#   processes in this container reach it, and they already hold the token.
#   The default /mcp path is fine on loopback (ha-mcp's own docs agree).
# - HOMEASSISTANT_TOKEN is given to this process alone. It is the Supervisor
#   token, which every process here inherits anyway; nothing is written to disk.
# - HA_MCP_DISABLE_SETTINGS_UI: ha-mcp-web otherwise serves an unauthenticated
#   settings page on the same port. In app mode its handlers write
#   /addons/self/options and can call /addons/self/restart, which here would be
#   THIS app's options and THIS app. Nothing here needs it: in app mode ha-mcp
#   takes non-beta feature flags and backup settings only from env vars, and
#   with none set it runs on its defaults, which are the defaults of ha-mcp's
#   own app (best-practice checks on, auto-backup on, read-only and redaction
#   off). The one exception is LEGACY_COMPONENT_FALLBACK, below.
# - No beta flag is set here (ENABLE_BETA_FEATURES and its sub-flags). ha-mcp
#   reads those from feature_flags.json in its data dir too, and an env var
#   beats the file, so one set here would override the user's choice.
# - LEGACY_COMPONENT_FALLBACK: ha-mcp has an optional companion, the
#   ha_mcp_tools component, that users update through the Marketplace
#   (formerly HACS) while this image pins the server, so the two versions
#   drift apart. 10.0.0 refuses any
#   component of another version, and 9.5.0 refuses a 10.0.0 one: every tool
#   that asks the component then fails. With this on, a tool that has a route
#   for installs without the component takes it instead. Upstream calls those
#   routes unsupported. It also covers a current component that fails a
#   command; ha-mcp logs a warning either way. No effect in normal use without
#   the component, but when ha-mcp cannot reach Core (a restart) it logs the
#   same warning, so that alone does not prove a version mismatch.
# - MCP_HEALTHZ: an unauthenticated GET /healthz for wait_for_http, on loopback.
# - HA_MCP_DISABLE_UPDATE_CHECK / FASTMCP_CHECK_FOR_UPDATES: ha-mcp asks PyPI
#   for a newer ha-mcp, and its bundled fastmcp for a newer fastmcp, at
#   startup. When DNS is not answering yet - at boot - each lookup blocks for
#   the resolver's ~5 s timeout. In app mode ha-mcp's check also asks
#   Supervisor's /addons/self/info, which describes THIS app, not ha-mcp.
#   Neither answer is useful; the image pins ha-mcp and Renovate bumps it.
# - FASTMCP_SHOW_SERVER_BANNER: the startup banner is box art for a terminal,
#   not for the app log.
# - FASTMCP_ENABLE_RICH_LOGGING: fastmcp's own lines (the startup line, a
#   failed tool call) otherwise go through rich, which wraps them over several
#   lines at a guessed width, pads them with spaces and drops the level. Off,
#   each is one plain "LEVEL: message" line: a failed tool call reads
#   "WARNING: Error calling tool '<name>'".
run_ha_mcp() {
    HOMEASSISTANT_URL="http://supervisor/core" \
    HOMEASSISTANT_TOKEN="${SUPERVISOR_TOKEN:-}" \
    MCP_HOST=127.0.0.1 \
    MCP_PORT="${HA_MCP_PORT}" \
    MCP_SECRET_PATH=/mcp \
    MCP_HEALTHZ=true \
    HA_MCP_CONFIG_DIR="${HA_MCP_DATA_DIR}" \
    HA_MCP_DISABLE_SETTINGS_UI=true \
    LEGACY_COMPONENT_FALLBACK=true \
    HA_MCP_DISABLE_UPDATE_CHECK=true \
    FASTMCP_CHECK_FOR_UPDATES=off \
    FASTMCP_SHOW_SERVER_BANNER=false \
    FASTMCP_ENABLE_RICH_LOGGING=false \
        "$HA_MCP_BIN" 2>&1 | ha_mcp_log_filter
}

# ha_mcp_log_filter - pass ha-mcp's output into the app log without the lines
# every tool call repeats. A busy session is hundreds of tool calls, and on a
# live install a handful of them logged a dozen such lines.
#
# Dropped, all at INFO and all for something that worked:
# - uvicorn's access line for each MCP request from loopback answered 2xx
# - httpx's line for each Home Assistant or Supervisor request answered 2xx
# - the WebSocket connect / authenticated / disconnected lines most tool
#   calls open and close, except the first authentication of each server run,
#   kept as the boot log's proof that ha-mcp reached Home Assistant
# - the REST client's "Initialized" line, logged three times at startup,
#   except the first of each server run
#
# Anything else passes: a 3xx/4xx/5xx, a failed WebSocket connection (ERROR),
# a warning, and every other INFO line.
ha_mcp_log_filter() {
    local line ws_seen=false rest_seen=false
    while IFS= read -r line; do
        case "$line" in
            *'INFO:     127.0.0.1:'*'HTTP/1.1" 2'[0-9][0-9]' '*) continue ;;
            *' httpx INFO: HTTP Request: '*'"HTTP/1.1 2'[0-9][0-9]' '*) continue ;;
            *'websocket_client INFO: Connecting to Home Assistant WebSocket: '*) continue ;;
            *'websocket_client INFO: WebSocket disconnected') continue ;;
            *'websocket_client INFO: WebSocket connected and authenticated successfully')
                [ "$ws_seen" = true ] && continue
                ws_seen=true ;;
            *'rest_client INFO: Initialized Home Assistant client for '*)
                [ "$rest_seen" = true ] && continue
                rest_seen=true ;;
        esac
        log_output_line "[ha-mcp] " "$line"
    done
}

# migrate_ha_mcp_data - move ha-mcp's files from the root of /data into its
# own folder, once. A file already in the new folder wins: the move never
# overwrites, so a second boot, or one after a partial move, changes nothing.
migrate_ha_mcp_data() {
    local src="$HA_MCP_LEGACY_DATA_DIR" dst="$HA_MCP_DATA_DIR" name path moved=0

    mkdir -p "$dst"
    for path in "${HA_MCP_DATA_FILES[@]/#/$src/}" "$src"/hacs_refresh_marker_*.json; do
        [ -f "$path" ] || continue
        name=${path##*/}
        [ -e "$dst/$name" ] && continue
        if mv "$path" "$dst/$name"; then
            moved=$((moved + 1))
        else
            bashio::log.warning "Could not move ${path} to ${dst}; ha-mcp will not see it"
        fi
    done
    # The usage log is the one file in a subfolder. /data/logs is a generic
    # name, so only ha-mcp's file moves, and the folder goes only if empty.
    if [ -f "$src/logs/mcp_usage.jsonl" ] && [ ! -e "$dst/logs/mcp_usage.jsonl" ]; then
        mkdir -p "$dst/logs"
        if mv "$src/logs/mcp_usage.jsonl" "$dst/logs/"; then
            moved=$((moved + 1))
            rmdir "$src/logs" 2>/dev/null || true
        else
            bashio::log.warning "Could not move ${src}/logs/mcp_usage.jsonl to ${dst}/logs"
        fi
    fi
    if [ "$moved" -gt 0 ]; then
        bashio::log.info "Moved ${moved} ha-mcp settings file(s) from ${src} to ${dst}"
    fi
}

# start_ha_mcp_server - start ha-mcp-web under supervise and wait until it
# answers. Not fatal either way: supervise keeps retrying, and a Claude session
# started before the server is up reconnects from /mcp.
start_ha_mcp_server() {
    migrate_ha_mcp_data

    bashio::log.info "Starting ha-mcp on 127.0.0.1:${HA_MCP_PORT}..."
    supervise ha-mcp run_ha_mcp &

    # Before the first Claude session starts (start_web_terminal runs next):
    # one that connects too early marks the server failed until reconnected.
    # 60 s covers a cold Python import on a slow aarch64 board.
    if wait_for_http "http://127.0.0.1:${HA_MCP_PORT}/healthz" 60; then
        bashio::log.info "ha-mcp is running"
    else
        bashio::log.warning "ha-mcp is not answering yet - check the [ha-mcp] lines above; in Claude, /mcp reconnects once it is up"
    fi
}

# The entries this app has ever registered, under either name, as jq
# predicates over one entry (null when there is none). `ours`: today's loopback
# URL and the stdio entry that ran the pre-installed binary. `ours_legacy` adds
# the first versions' `uvx ha-mcp@latest`, which was registered with no --scope
# and so only ever lived in /config's local scope, with this app's Supervisor
# URL in its env; in the user scope a uvx entry can only be the user's own.
# Anything else under either name is the user's own too - ha-mcp's app docs
# tell users to register theirs as "home-assistant", in the local scope of the
# folder they ran claude in, /config by default - and this file never removes
# it. The local scope only ever held the old name. $url is bound by
# ha_mcp_entry.
# shellcheck disable=SC2016  # $url is jq's, not the shell's
HA_MCP_OWN_ENTRY='def ours: type == "object" and (.url == $url
    or (.command | type == "string" and startswith("/opt/ha-mcp/")));
def ours_legacy: ours or (type == "object" and .command == "uvx"
    and (.args | arrays | any(.[]; . == "ha-mcp@latest"))
    and (.env | objects | .HOMEASSISTANT_URL) == "http://supervisor/core");'

# ha_mcp_entry <ours|ours_legacy|foreign|current> <jq path> - whether
# ~/.claude.json holds, at <path>, an entry of that kind. `current` is exactly
# what `claude mcp add --transport http` writes for $url today. <path> may use
# $dir, the legacy /config directory. An absent or unreadable file holds none.
ha_mcp_entry() {
    local filter
    # shellcheck disable=SC2016  # $url is jq's
    case "$1" in
        ours) filter='ours' ;;
        ours_legacy) filter='ours_legacy' ;;
        foreign) filter='. != null and (ours | not)' ;;
        current) filter='. == {type: "http", url: $url}' ;;
        *) return 2 ;;
    esac
    jq -e --arg dir "${HA_MCP_LEGACY_DIR:-/config}" --arg url "$HA_MCP_URL" \
        "${HA_MCP_OWN_ENTRY} $2 | ${filter}" "$HOME/.claude.json" >/dev/null 2>&1
}

# unregister_ha_mcp - remove this app's registrations of the server, in both
# scopes it has ever lived in, and nothing else.
#
# The server lives in the *user* scope, so every session loads it whatever
# working_directory it starts in. Earlier versions registered it with no
# --scope, which is the local scope: ~/.claude.json keys that by the directory
# claude ran in, /config, and a session started anywhere else never loaded it.
# Such an entry is a stdio one that launches ha-mcp by itself, so it goes on
# every path, the disabled one included. It is removed by scope: with both
# present, a bare `claude mcp remove` refuses to choose. jq looks first, so a
# boot with nothing of ours registered spends no claude call.
# HA_MCP_LEGACY_DIR is a test seam.
#
# Every claude call in this file runs on the boot path, ahead of
# start_web_terminal, so none may block startup: a wedged claude binary (e.g.
# spinning at 100% CPU on a VM whose virtual CPU masks AVX - see
# check_cpu_capabilities in health-check.sh) would otherwise hang the app here
# forever with no terminal ever coming up. These are local config file edits;
# 30s is ample.
unregister_ha_mcp() {
    unregister_ha_mcp_old
    if ha_mcp_entry ours ".mcpServers[\"${HA_MCP_NAME}\"]"; then
        bashio::log.info "Removing ha-mcp's user-scope registration"
        timeout 30 claude mcp remove --scope user "$HA_MCP_NAME" >/dev/null 2>&1 || true
    fi
}

# unregister_ha_mcp_old - remove only this app's registrations from before
# 3.8: under the old name in the user scope, and in /config's local scope.
unregister_ha_mcp_old() {
    unregister_ha_mcp_local
    if ha_mcp_entry ours ".mcpServers[\"${HA_MCP_OLD_NAME}\"]"; then
        bashio::log.info "Removing ha-mcp's registration under its old name, '${HA_MCP_OLD_NAME}'"
        timeout 30 claude mcp remove --scope user "$HA_MCP_OLD_NAME" >/dev/null 2>&1 || true
    fi
}

# unregister_ha_mcp_local - remove only this app's old registration in
# /config's local scope (see unregister_ha_mcp).
unregister_ha_mcp_local() {
    local legacy_dir="${HA_MCP_LEGACY_DIR:-/config}"
    # shellcheck disable=SC2016  # $dir is jq's
    if ha_mcp_entry ours_legacy '.projects[$dir].mcpServers["home-assistant"]'; then
        bashio::log.info "Removing ha-mcp's old registration in ${legacy_dir}'s local scope"
        (cd "$legacy_dir" && timeout 30 claude mcp remove --scope local home-assistant) >/dev/null 2>&1 || true
    fi
}

# warn_old_ha_mcp_names - warn about Claude files that still name the bundled
# server's old tools (mcp__home-assistant__<tool>). Some stop working without
# a sound: permission rules, hook matchers, and the tool lists of agents
# (tools:) and of skills and commands (allowed-tools:). Others point Claude
# at tools that are gone: CLAUDE.md, skills, rules, auto-memory. Only called
# with the bundled server in use and no server of the user's under the old
# name, so such a name can only have meant it. The files are left as they
# are: they are the user's.
#
# Read: settings, CLAUDE.md and the skills/agents/commands/rules folders, in
# ~/.claude and in /config (the folder claude runs in by default, and where a
# project's .claude lives), plus auto-memory (~/.claude/projects/*/memory).
# Not transcripts or caches: those record old tool calls as history, and
# only *.md and *.json are read. Up to five files are named; past that, a
# count, so a large memory cannot flood the log.
#
# find picks the files, not grep: the image's grep is BusyBox's, which has
# no --include and exits 2 on it, and 3.8.1 shipped a scan that found
# nothing that way. -H follows a folder that is itself a symlink, as grep -r
# did. CI runs this suite inside the built image to keep it honest.
HA_MCP_OLD_NAME_SHOWN=5
warn_old_ha_mcp_names() {
    local dir="${HA_MCP_LEGACY_DIR:-/config}" base found=() file count=0
    local paths=()
    for base in "$HOME/.claude" "$dir/.claude"; do
        paths+=("$base/settings.json" "$base/settings.local.json" "$base/CLAUDE.md"
            "$base/skills" "$base/agents" "$base/commands" "$base/rules")
    done
    paths+=("$dir/CLAUDE.md" "$dir/CLAUDE.local.md" "$HOME/.claude/projects/"*/memory)
    for file in "${paths[@]}"; do
        [ -e "$file" ] || continue
        while IFS= read -r file; do
            [ -n "$file" ] && found+=("$file")
        done < <(find -H "$file" -type f \( -name '*.md' -o -name '*.json' \) \
            -exec grep -lF "mcp__${HA_MCP_OLD_NAME}" {} + 2>/dev/null)
    done
    [ "${#found[@]}" -gt 0 ] || return 0
    for file in "${found[@]}"; do
        count=$((count + 1))
        [ "$count" -le "$HA_MCP_OLD_NAME_SHOWN" ] || continue
        bashio::log.warning "${file} names 'mcp__${HA_MCP_OLD_NAME}', the bundled ha-mcp's tools before 3.8: they are now 'mcp__${HA_MCP_NAME}__<tool>'. Rules, hooks and tool lists naming the old ones no longer match, and instructions point at tools that are gone. Rename them there"
    done
    if [ "$count" -gt "$HA_MCP_OLD_NAME_SHOWN" ]; then
        bashio::log.warning "...and $((count - HA_MCP_OLD_NAME_SHOWN)) more files name 'mcp__${HA_MCP_OLD_NAME}'; find ~/.claude ${dir} \\( -name '*.md' -o -name '*.json' \\) -exec grep -lF mcp__${HA_MCP_OLD_NAME} {} + lists them"
    fi
    return 0
}

configure_ha_mcp_server() {
    local enable_ha_mcp name
    enable_ha_mcp=$(bashio::config 'enable_ha_mcp' 'true')

    if [ "$enable_ha_mcp" != "true" ]; then
        bashio::log.info "ha-mcp integration is disabled in configuration"
        # Every path that starts no server removes the registration: an entry
        # left behind would show as failed in every session (or, if it is an
        # old stdio one, start ha-mcp anyway).
        unregister_ha_mcp
        return 0
    fi

    bashio::log.info "Setting up ha-mcp (Home Assistant MCP Server)..."

    # Check for supervisor token (required for HA API access)
    if [ -z "${SUPERVISOR_TOKEN:-}" ]; then
        bashio::log.warning "SUPERVISOR_TOKEN not available - ha-mcp setup skipped"
        bashio::log.warning "MCP server requires Supervisor API access"
        unregister_ha_mcp
        return 0
    fi

    # Verify pre-installed ha-mcp binary exists
    if [ ! -x "$HA_MCP_BIN" ]; then
        bashio::log.warning "ha-mcp binary not found at ${HA_MCP_BIN} - setup skipped"
        bashio::log.warning "This may indicate a build issue. Try reinstalling the app."
        unregister_ha_mcp
        return 0
    fi

    # A user-scope entry under either name that this app did not write is
    # the user's own ha-mcp (ha-mcp's docs name it home-assistant). It stays,
    # and the bundled server is not started beside it: Claude would get
    # every tool twice. This app's own entries still go.
    for name in "$HA_MCP_NAME" "$HA_MCP_OLD_NAME"; do
        if ha_mcp_entry foreign ".mcpServers[\"${name}\"]"; then
            bashio::log.warning "Claude already has a user-scope '${name}' MCP server that this app did not register: keeping it, and not starting the bundled ha-mcp"
            bashio::log.warning "To use the bundled one instead, run 'claude mcp remove --scope user ${name}' and restart the app; to silence this, set enable_ha_mcp: false"
            unregister_ha_mcp
            return 0
        fi
    done

    start_ha_mcp_server

    # An entry that is already current stays as it is, so a routine boot
    # spends no claude call on it. Only an old local-scope entry still goes.
    if ha_mcp_entry current ".mcpServers[\"${HA_MCP_NAME}\"]"; then
        unregister_ha_mcp_old
        bashio::log.info "ha-mcp is registered with Claude as '${HA_MCP_NAME}'"
        warn_old_ha_mcp_names
        return 0
    fi

    bashio::log.info "Configuring Claude Code MCP server for Home Assistant..."

    # claude mcp add will not replace an entry, so ours is removed first,
    # under the old name too.
    unregister_ha_mcp

    # The entry is a loopback URL and nothing else: no token, no header, no
    # environment. The credential lives only in the server process (run_ha_mcp).
    if timeout 30 claude mcp add --scope user --transport http "$HA_MCP_NAME" "$HA_MCP_URL"; then
        bashio::log.info "ha-mcp configured successfully!"
        bashio::log.info "Claude Code now has access to Home Assistant via MCP"
        bashio::log.info "Available tools: entity control, automations, scripts, history, and more"
    else
        bashio::log.warning "Failed to configure ha-mcp - continuing without MCP integration"
        bashio::log.warning "You can manually run: claude mcp add --scope user --transport http ${HA_MCP_NAME} ${HA_MCP_URL}"
    fi
    warn_old_ha_mcp_names
}

# Sourced by run.sh, which supplies supervise, wait_for_http and log_output_line
# and owns the server's lifetime. Run on its own, refuse rather than start a
# second server outside run.sh's supervision.
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "setup-ha-mcp.sh is sourced by run.sh at startup; restart the app to restart ha-mcp" >&2
    exit 1
fi
