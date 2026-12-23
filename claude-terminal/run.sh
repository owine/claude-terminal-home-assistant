#!/command/with-contenv bashio

# Enable strict error handling
set -e
set -o pipefail

# Initialize environment for Claude Code CLI using /data (HA best practice)
init_environment() {
    # Use /data exclusively - guaranteed writable by HA Supervisor
    local data_home="/data/home"
    local config_dir="/data/.config"
    local cache_dir="/data/.cache"
    local state_dir="/data/.local/state"
    local claude_config_dir="/data/.config/claude"
    local gh_config_dir="/data/.config/gh"
    local persist_root="/data/packages"
    local persist_python="$persist_root/python"

    bashio::log.info "Initializing Claude Code environment in /data..."

    # Create all required directories
    if ! mkdir -p "$data_home" "$data_home/.local/bin" "$config_dir/claude" "$config_dir/gh" "$cache_dir" "$state_dir" "/data/.local" \
                  "$persist_python"; then
        bashio::log.error "Failed to create directories in /data"
        exit 1
    fi

    # Set permissions
    chmod 755 "$data_home" "$config_dir" "$cache_dir" "$state_dir" "$claude_config_dir" "$gh_config_dir" \
              "$persist_root" "$persist_python"

    # Set XDG and application environment variables
    export HOME="$data_home"
    export XDG_CONFIG_HOME="$config_dir"
    export XDG_CACHE_HOME="$cache_dir"
    export XDG_STATE_HOME="$state_dir"
    export XDG_DATA_HOME="/data/.local/share"

    # Claude-specific environment variables
    export ANTHROPIC_CONFIG_DIR="$claude_config_dir"
    export ANTHROPIC_HOME="/data"

    # GitHub CLI persistent configuration
    export GH_CONFIG_DIR="$gh_config_dir"

    # Get dangerously-skip-permissions configuration
    local dangerously_skip_permissions
    dangerously_skip_permissions=$(bashio::config 'dangerously_skip_permissions' 'false')
    export CLAUDE_DANGEROUS_MODE="$dangerously_skip_permissions"

    # Wire app configuration to session-picker dangerous mode gate
    if [ "$dangerously_skip_permissions" = "true" ]; then
        export ALLOW_YOLO_MODE=1
    else
        export ALLOW_YOLO_MODE=0
    fi

    # Set IS_SANDBOX=1 to allow --dangerously-skip-permissions when running as root
    if [ "$dangerously_skip_permissions" = "true" ]; then
        export IS_SANDBOX=1
    fi

    # Configure npm cache location. By default the cache is ephemeral (/tmp) so
    # it never accumulates in persistent /data storage, where it would bloat
    # every HA backup (see issue heytcass/home-assistant-addons#103). Opting into
    # persist_npm_cache restores the legacy $HOME/.npm behavior.
    local persist_npm_cache
    persist_npm_cache=$(bashio::config 'persist_npm_cache' 'false')
    if [ "$persist_npm_cache" = "true" ]; then
        # Legacy behavior: npm uses its default cache at $HOME/.npm (persisted).
        unset npm_config_cache
        bashio::log.info "  - npm cache: persistent ($data_home/.npm)"
    else
        # Ephemeral cache in /tmp keeps it out of /data (and HA backups).
        export npm_config_cache="/tmp/npm-cache"
        mkdir -p "$npm_config_cache"
        # Reclaim any legacy cache accumulated in persistent storage by earlier
        # versions, shrinking existing backups on the next run. ${data_home:?}
        # guards against ever running rm against a bare "/.npm" if the path were
        # somehow unset.
        if [ -d "$data_home/.npm" ]; then
            bashio::log.info "  - npm cache: reclaiming legacy cache at $data_home/.npm"
            rm -rf "${data_home:?}/.npm"
        fi
        bashio::log.info "  - npm cache: ephemeral ($npm_config_cache)"
    fi

    # Same class of backup bloat as the npm cache above, different directory:
    # superseded Claude Code binaries accumulate in versions/. XDG_DATA_HOME
    # and HOME are both exported by this point.
    prune_claude_versions

    # Persistent packages are reinstalled into the system paths by apk (see
    # setup_persistent_packages), so they need no PATH entry of their own.
    # $persist_root/bin goes LAST: it holds binaries copied by persist-install
    # before it recorded packages instead, which may only fill gaps now - never
    # shadow a real installation. Their copied libraries get no
    # LD_LIBRARY_PATH entry at all: every entry there is searched before the
    # system directories wherever it sits, so a stale .so would win.
    #
    # The venv and $HOME/.local/bin (Claude Code's native launcher) come in two
    # orders; see set_path_orders.
    set_path_orders "$persist_python/venv/bin:$HOME/.local/bin" "$persist_root/bin"

    # Python virtual environment if it exists
    export_persistent_venv "$persist_python/venv"

    # Create profile script for persistent environment variables
    # This ensures ALL bash sessions (including ttyd shells) have correct PATH
    cat > /etc/profile.d/persistent-packages.sh << 'PROFILE_EOF'
# Persistent package environment - auto-loaded for all bash sessions
export HOME="/data/home"
export XDG_CONFIG_HOME="/data/.config"
export XDG_CACHE_HOME="/data/.cache"
export XDG_STATE_HOME="/data/.local/state"
export XDG_DATA_HOME="/data/.local/share"
export ANTHROPIC_CONFIG_DIR="/data/.config/claude"
export ANTHROPIC_HOME="/data"

# GitHub CLI persistent configuration
export GH_CONFIG_DIR="/data/.config/gh"

# Claude Code deliberately keeps its own mouse tracking (it asks for ?1000h +
# ?1006h, press/release with SGR, which includes wheel events). There used to be
# a CLAUDE_CODE_DISABLE_MOUSE=1 here; removing it is what makes the wheel scroll
# the Claude Code session instead of tmux's pane history.
#
# tmux ORs an application's mouse request into the outer terminal's mode and its
# WheelUpPane binding forwards the wheel to the application whenever
# mouse_any_flag is set. So the wheel lands wherever it should without anything
# having to detect which program is running: inside Claude Code it scrolls the
# session, and at a shell prompt - where nothing has claimed the mouse - tmux
# takes it and scrolls history.
#
# Disabling it was originally defense in depth for the DECSET veto, which no
# longer exists. Handing an application the mouse is safe now because text
# selection no longer depends on denying it: Shift+drag (Option on macOS) forces
# xterm's own selection whatever holds mouse reporting.

# Persistent packages: apk reinstalls them into the system paths at start.
# The venv and Claude Code's native launcher come first; copies persist-install
# made before it recorded packages come last, to fill gaps only (see run.sh).
# This is the terminal's order. run.sh and the app's services use the other
# one, system first (set_path_orders in run.sh).
export PATH="/data/packages/python/venv/bin:$HOME/.local/bin:$PATH:/data/packages/bin"

# Python virtual environment if it exists
if [ -d "/data/packages/python/venv" ]; then
    export VIRTUAL_ENV="/data/packages/python/venv"
fi

# Convenience alias to return to menu from bash shell
alias menu='/usr/local/bin/claude-session-picker'
PROFILE_EOF

    # Mirror the ephemeral npm cache into interactive shells (ttyd sessions).
    # The heredoc above rewrites this file with `>` (truncate) on every startup,
    # so this appends exactly one line to a freshly written file - it never
    # accumulates across restarts. In persistent mode npm falls back to its
    # $HOME/.npm default, so nothing extra is needed there.
    if [ "$persist_npm_cache" != "true" ]; then
        echo 'export npm_config_cache="/tmp/npm-cache"' >> /etc/profile.d/persistent-packages.sh
    fi

    chmod 644 /etc/profile.d/persistent-packages.sh
    bashio::log.info "  - Profile script created: /etc/profile.d/persistent-packages.sh"

    # Install tmux configuration to user home directory
    if [ -f "/opt/scripts/tmux.conf" ]; then
        cp /opt/scripts/tmux.conf "$data_home/.tmux.conf"
        chmod 644 "$data_home/.tmux.conf"

        # Apply tmux mouse mode setting from configuration
        local tmux_mouse_mode
        tmux_mouse_mode=$(bashio::config 'tmux_mouse_mode' 'true')

        # Only an explicit "false" disables it. Testing for "true" instead would
        # silently disable the mouse whenever bashio::config returns nothing --
        # which is exactly what happens when the Supervisor API is unreachable,
        # and it produced a container with mouse off despite the default being
        # on. The safe direction for a missing value is the documented default.
        if [ "$tmux_mouse_mode" = "false" ]; then
            sed -i 's/set -g mouse on/set -g mouse off/' "$data_home/.tmux.conf"
            bashio::log.info "  - tmux mouse mode: disabled (no wheel scrolling; Ctrl+B, [ to scroll)"
        else
            sed -i 's/set -g mouse off/set -g mouse on/' "$data_home/.tmux.conf"
            bashio::log.info "  - tmux mouse mode: enabled (wheel scrolls, drag copies; Shift/Option+drag for terminal selection)"
        fi

        bashio::log.info "  - tmux configuration installed"
    fi

    install_shipped_claude_assets "$data_home/.claude"

    # Migrate any existing authentication files from legacy locations into
    # HOME, where Claude Code reads them.
    migrate_legacy_auth_files "$data_home"
    secure_claude_credentials "$data_home"

    install_bundled_claude "$data_home"

    bashio::log.info "Environment initialized:"
    bashio::log.info "  - Home: $HOME"
    bashio::log.info "  - Config: $XDG_CONFIG_HOME"
    bashio::log.info "  - Claude config: $ANTHROPIC_CONFIG_DIR"
    bashio::log.info "  - GitHub config: $GH_CONFIG_DIR"
    bashio::log.info "  - Cache: $XDG_CACHE_HOME"
    bashio::log.info "  - Persistent packages: $persist_root"
}

# Export VIRTUAL_ENV for the persistent venv, if it is there. With its bin on
# PATH (set_path_orders) that is all `activate` does for a program; `uv pip`
# finds the venv by it. Called twice: the first start with
# persistent_pip_packages creates the venv only after init_environment.
export_persistent_venv() {
    [ -d "$1" ] || return 0
    [ "${VIRTUAL_ENV:-}" != "$1" ] || return 0
    export VIRTUAL_ENV="$1"
    bashio::log.info "  - Python venv: active"
}

# set_path_orders <user dirs> <legacy dir>
#
# Two orders of the same PATH, from the system PATH run.sh starts with:
#
# - PATH, for run.sh and every service it starts (the wrapper's node, the tmux
#   server, ttyd, bashio's curl and jq, the health check, persist-install):
#   the system first, then <user dirs>, then <legacy dir>.
# - TERMINAL_PATH, for what the user types and what Claude runs: <user dirs>
#   first, as before, then the system, then <legacy dir>.
#
# <user dirs> are the persistent venv's bin and $HOME/.local/bin, and both are
# writable from the terminal: pip installs console scripts into the first
# (nodejs-wheel-binaries ships a `node`), and anything can be saved into the
# second. First on run.sh's PATH, such a file silently replaced the app's own
# node, tmux or ttyd on the next start. Still on PATH after the system, a
# program only they provide is found - `claude` for setup-ha-mcp.sh, which no
# system directory has.
#
# TERMINAL_PATH is not exported; it is applied where the interactive
# environment is born - the tmux session environment (setup_tmux_session) and
# the init_commands (run_init_commands). Login shells, which is what the panes
# run, get the same order from /etc/profile.d/persistent-packages.sh, since
# Alpine's /etc/profile resets PATH before sourcing it.
# Inspired by Eifel-Joe/claude-workbench a7bee30 and b37bb78 (Eifel-Joe).
set_path_orders() {
    local user_dirs="$1" legacy_dir="$2" system_path="$PATH"
    TERMINAL_PATH="$user_dirs:$system_path:$legacy_dir"
    # Not exported even when it arrived exported (from the environment run.sh
    # was started with): an assignment keeps the export attribute.
    export -n TERMINAL_PATH
    export PATH="$system_path:$user_dirs:$legacy_dir"
}

# Copy the image's Claude binary into the persistent home if none is there.
# /root/.local/bin is not on PATH; $HOME/.local/bin is.
#
# Once Claude self-updates, the launcher becomes a symlink into
# $XDG_DATA_HOME/claude/versions. config.yaml leaves both the launcher and
# versions/ out of HA backups, so a restore brings back neither. A launcher
# whose target is gone anyway (versions/ removed by hand) is a dangling link:
# [ -f ] is false for it, so the copy below runs against it. BusyBox cp
# replaces the link, but GNU cp - first on PATH once a user persists coreutils
# - refuses to write through it and fails, aborting startup under set -e.
# Remove it so the copy starts clean whichever cp runs.
install_bundled_claude() {
    local data_home="$1"
    local source="${CLAUDE_BUNDLED_BIN:-/root/.local/bin/claude}"
    local launcher="$data_home/.local/bin/claude"

    [ -f "$source" ] || return 0
    if [ -L "$launcher" ] && [ ! -e "$launcher" ]; then
        rm -f "$launcher"
        bashio::log.info "  - Claude launcher pointed at a missing version; replacing it"
    fi
    [ -f "$launcher" ] && return 0

    mkdir -p "$data_home/.local/bin"
    cp "$source" "$launcher"
    chmod +x "$launcher"
    bashio::log.info "  - Claude binary installed to persistent home"
}

# Copy the commands and skills shipped in the image over ~/.claude on every
# start. They used to be copied only into a missing ~/.claude, which exists
# from the first boot on (it holds the login), so an existing install kept
# its first version of them for good. Only the shipped files are written: the
# login, settings, projects and the user's own commands and skills stay. A
# shipped file the user edited in place is replaced; DOCS.md says to save
# variants under another name.
install_shipped_claude_assets() {
    local target="$1"
    local source="${SHIPPED_CLAUDE_DIR:-/opt/.claude}"

    [ -d "$source" ] || return 0
    mkdir -p "$target"
    cp -R "$source/." "$target/"
    bashio::log.info "  - Claude Code skills & commands: up to date"
}

# Reclaim persistent storage taken by superseded Claude Code binaries.
#
# The native CLI self-updates through its own path regardless of any add-on
# setting (autoUpdatesProtectedForNative exempts native installs from the
# autoUpdates toggle), leaving a ~250 MB binary behind in versions/ on every
# update. XDG_DATA_HOME points into /data, so each one is dead weight carried
# into every Home Assistant backup from then on - the same failure mode as the
# legacy npm cache handled above.
#
# Keep two entries: whatever the active symlink resolves to, and the newest
# entry (so a rollback target survives). Prune the rest. A pruned binary that
# is mid-execution keeps running - the inode stays alive until the process
# exits - so no running-session check is needed.
prune_claude_versions() {
    local versions_dir="${XDG_DATA_HOME:?}/claude/versions"
    [ -d "$versions_dir" ] || return 0

    local active newest entry canonical pruned=0
    # Both sides of the comparison are canonicalized. readlink -f resolves every
    # component, so comparing its output against a raw "$versions_dir/*" path
    # silently fails to match whenever any parent component is itself a symlink
    # - and a missed match here deletes the binary that is actually in use.
    active=$(readlink -f "$HOME/.local/bin/claude" 2>/dev/null || true)
    # busybox-safe newest-entry lookup: find -printf is not available here, and
    # version directory names are semver (no whitespace or globs to mangle).
    # shellcheck disable=SC2012  # ls is safe for these controlled names
    newest=$(readlink -f "$versions_dir/$(ls -1t "$versions_dir" 2>/dev/null | head -1)" 2>/dev/null || true)

    for entry in "$versions_dir"/*; do
        [ -e "$entry" ] || continue
        canonical=$(readlink -f "$entry" 2>/dev/null || echo "$entry")
        [ -n "$active" ] && [ "$canonical" = "$active" ] && continue
        [ -n "$newest" ] && [ "$canonical" = "$newest" ] && continue
        rm -rf "$entry"
        pruned=$((pruned + 1))
    done

    if [ "$pruned" -gt 0 ]; then
        bashio::log.info "  - Claude versions: pruned $pruned superseded binary/binaries from /data"
    fi
}

# One-time migration of existing authentication files into HOME.
#
# Claude Code keeps its login in exactly two files, and finds them through
# CLAUDE_CONFIG_DIR (unset here), falling back to HOME:
#   ~/.claude/.credentials.json   OAuth credentials
#   ~/.claude.json                account and settings
# Earlier versions of this add-on kept the login in other locations; this
# copies it into HOME once, on the first boot that runs this code, and then
# closes the window for good.
#
# Why the window closes, and never reopens (SECURITY):
#   Two of the sources below, /config/claude-config and /tmp/claude-config, are
#   writable by other add-ons and by Samba users. An earlier version re-checked
#   every source on every boot, migrating any that "appeared later" — so after
#   the admin ran /logout (which deletes the HOME credential), a login a
#   different writer had planted in /config/claude-config would be copied into
#   HOME on the next boot, and the terminal would come up logged in as that
#   account, sending the admin's sessions to it. Migration is therefore a
#   one-time event: once this has run a clean pass, `.legacy-auth-complete`
#   marks it done and the function returns immediately ever after, whatever
#   later appears in a legacy location. Found in the 2026-11-06 security audit.
#
# Two further guarantees, within that single pass:
#   - A live login is never overwritten. Each file is copied only if HOME has
#     none; an admin who has logged in keeps that login (copy_auth_file_if_absent).
#   - A copy failure leaves the window OPEN, so a transient error (a full disk,
#     say) is retried on the next boot rather than lost. The window closes only
#     after a pass with no failure. A /config writer cannot force a failure:
#     the destination is HOME, which they cannot touch.
migrate_legacy_auth_files() {
    local home="$1"
    local complete="$home/.claude/.legacy-auth-complete"

    # The window is closed: never migrate again, so a planted credential in a
    # world-writable legacy location is ignored. This is the whole fix.
    if [ -e "$complete" ]; then
        bashio::log.info "Legacy auth migration already completed; skipping"
        return 0
    fi

    bashio::log.info "Checking for existing authentication files to migrate..."

    # LEGACY_AUTH_PREFIX is a test seam and is empty in production, mirroring
    # CLAUDE_BIN_PREFIX in health-check.sh: these paths are absolute and cannot
    # otherwise be pointed at a fixture tree.
    local prefix="${LEGACY_AUTH_PREFIX:-}"
    local legacy_locations=(
        "$prefix/root/.config/anthropic"
        "$prefix/root/.anthropic"
        "$prefix/config/claude-config"
        "$prefix/tmp/claude-config"
        "$prefix/data/.config/claude"
    )

    local legacy_path cred_src account_src
    local migrated=false failed=false
    for legacy_path in "${legacy_locations[@]}"; do
        [ -d "$legacy_path" ] || continue

        # The original add-on mirrored /root, so a credential may sit in a
        # .claude/ directory as it does in HOME, or loose at the top level.
        cred_src=""
        account_src=""
        if [ -f "$legacy_path/.claude/.credentials.json" ]; then
            cred_src="$legacy_path/.claude/.credentials.json"
        elif [ -f "$legacy_path/.credentials.json" ]; then
            cred_src="$legacy_path/.credentials.json"
        fi
        if [ -f "$legacy_path/.claude.json" ]; then
            account_src="$legacy_path/.claude.json"
        fi
        if [ -z "$cred_src" ] && [ -z "$account_src" ]; then
            continue
        fi

        bashio::log.info "Migrating auth files from: $legacy_path"
        if copy_auth_file_if_absent "$cred_src" "$home/.claude/.credentials.json" &&
           copy_auth_file_if_absent "$account_src" "$home/.claude.json"; then
            migrated=true
            bashio::log.info "Migration completed from: $legacy_path (it can now be deleted)"
        else
            failed=true
            bashio::log.warning "Failed to migrate from: $legacy_path"
        fi
    done

    if [ "$failed" = true ]; then
        # Leave the window open: do not write the marker, so the next boot
        # retries. Copies that did succeed are no-ops then (dest exists).
        bashio::log.warning "A legacy source failed to copy; will retry on the next start"
        return 0
    fi

    # A clean pass (including a pass that found nothing): close the window.
    [ "$migrated" = false ] && bashio::log.info "No existing authentication files found to migrate"
    mkdir -p "$(dirname "$complete")"
    : > "$complete"
    chmod 600 "$complete" 2>/dev/null || true
    bashio::log.info "Legacy auth migration window closed; it will not run again"
}

# copy_auth_file_if_absent <source or ""> <destination>
#
# Copy a credential file into place, 600 from the moment it exists, unless the
# destination is already there. An empty source is a no-op success.
copy_auth_file_if_absent() {
    local src="$1" dest="$2"
    if [ -z "$src" ]; then
        return 0
    fi
    if [ -e "$dest" ]; then
        bashio::log.info "  - keeping existing $(basename "$dest"), not overwriting it"
        return 0
    fi
    mkdir -p "$(dirname "$dest")" &&
        (umask 077 && cp "$src" "$dest") &&
        chmod 600 "$dest"
}

# secure_claude_credentials <home>
#
# Hold Claude Code's login files at 600 on every boot. The permission pass used
# to cover /data/.config/claude only, which holds neither file.
secure_claude_credentials() {
    local home="$1" f
    for f in "$home/.claude/.credentials.json" "$home/.claude.json"; do
        if [ -f "$f" ]; then
            chmod 600 "$f"
        fi
    done
}

# Setup session picker script
setup_session_picker() {
    # Copy session picker script from built-in location
    if [ -f "/opt/scripts/claude-session-picker.sh" ]; then
        if ! cp /opt/scripts/claude-session-picker.sh /usr/local/bin/claude-session-picker; then
            bashio::log.error "Failed to copy claude-session-picker script"
            exit 1
        fi
        chmod +x /usr/local/bin/claude-session-picker
        bashio::log.info "Session picker script installed successfully"
    else
        bashio::log.warning "Session picker script not found, using auto-launch mode only"
    fi

    # Setup authentication helper if it exists
    if [ -f "/opt/scripts/claude-auth-helper.sh" ]; then
        chmod +x /opt/scripts/claude-auth-helper.sh
        bashio::log.info "Authentication helper script ready"
    fi

    # Expose the health check as a user-facing diagnostic. It already runs once
    # at boot into the add-on log, which is not where a user looks when the
    # terminal misbehaves - they are in the terminal. A symlink rather than a
    # copy so the two can never drift.
    if [ -f "/opt/scripts/health-check.sh" ]; then
        chmod +x /opt/scripts/health-check.sh
        ln -sf /opt/scripts/health-check.sh /usr/local/bin/claude-doctor
        bashio::log.info "Diagnostic command installed: 'claude-doctor'"
    fi
}

# Setup persistent package manager
setup_persistent_packages() {
    # Install persist-install command globally
    if [ -f "/opt/scripts/persist-install" ]; then
        cp /opt/scripts/persist-install /usr/local/bin/persist-install
        chmod +x /usr/local/bin/persist-install
        bashio::log.info "Persistent package manager installed: 'persist-install'"
    fi

    # Replay what persist-install recorded, from apk's persistent cache. Before
    # the option packages below, so a list that cannot be restored in full
    # still leaves those to install.
    /usr/local/bin/persist-install --restore || bashio::log.warning "Some persistent packages could not be restored"

    # Auto-install packages from configuration
    auto_install_packages

    export_persistent_venv "/data/packages/python/venv"
}

# Auto-install packages from app configuration
auto_install_packages() {
    # ADDON_OPTIONS_FILE and PERSIST_INSTALL are test seams.
    local options="${ADDON_OPTIONS_FILE:-/data/options.json}"
    local persist_install="${PERSIST_INSTALL:-/usr/local/bin/persist-install}"
    local apk_count=0
    local pip_count=0

    # Read /data/options.json directly — bashio::config mangles list types
    # through shell variable assignment, making them unparseable as JSON.
    if [ ! -f "$options" ]; then
        bashio::log.debug "No options.json found — skipping package auto-install"
        return 0
    fi

    apk_count=$(jq -r '.persistent_apk_packages | if type == "array" then length else 0 end' "$options" 2>/dev/null) || apk_count=0
    pip_count=$(jq -r '.persistent_pip_packages | if type == "array" then length else 0 end' "$options" 2>/dev/null) || pip_count=0

    # Install APK packages if configured. --no-record: the option is their
    # record, so one taken out of it is not reinstalled on the next start.
    if [ "$apk_count" -gt 0 ] 2>/dev/null; then
        local apk_packages=()
        local pkg
        while IFS= read -r pkg; do
            [ -n "$pkg" ] && apk_packages+=("$pkg")
        done < <(jq -r '.persistent_apk_packages[]' "$options" 2>/dev/null)

        if [ "${#apk_packages[@]}" -gt 0 ]; then
            bashio::log.info "Auto-installing ${#apk_packages[@]} system package(s) from config: ${apk_packages[*]}"
            "$persist_install" --no-record "${apk_packages[@]}" ||
                bashio::log.warning "Not every configured system package installed"
        fi
    fi

    # Install Python packages if configured. Read into an array and passed
    # quoted, as the apk ones are: unquoted, each spec was also a filename
    # pattern, expanded against the current directory, so `requests[socks]`
    # became `requestss` when a file of that name was there, and a spec like
    # `somepkg==1.*` matched a planted archive and installed it.
    if [ "$pip_count" -gt 0 ] 2>/dev/null; then
        local pip_packages=()
        local pkg
        while IFS= read -r pkg; do
            [ -n "$pkg" ] && pip_packages+=("$pkg")
        done < <(jq -r '.persistent_pip_packages[]' "$options" 2>/dev/null)

        if [ "${#pip_packages[@]}" -gt 0 ]; then
            bashio::log.info "Auto-installing ${#pip_packages[@]} Python package(s) from config: ${pip_packages[*]}"
            "$persist_install" --python "${pip_packages[@]}" ||
                bashio::log.warning "Not every configured Python package installed"
        fi
    fi
}

# Run the user's init_commands once per start, after packages and Docker CLI
# are in place and before the terminal (adapted from ESJavadex/claude-code-ha
# #33). They come only from the add-on options, which only HA admins can
# change; nothing under /config is ever run, since other add-ons can write
# there. A failure warns and startup carries on.
#
# Each command's shell gets INIT_COMMAND_TIMEOUT seconds, then SIGTERM, then
# SIGKILL INIT_COMMAND_KILL_AFTER seconds later if it ignores that - so a
# mistake cannot hold the terminal back. What else is signalled depends on
# which timeout is first on PATH:
# - BusyBox's (the image's) signals that shell's PID only. Programs it started
#   (`sleep 30; true`, `npm ci && npm run build`) keep running after it is
#   stopped.
# - GNU coreutils' (if coreutils is a persistent package, apk installs its
#   timeout over BusyBox's) moves itself and the command into a new process group and
#   signals the whole group, so those programs stop too - and so does any
#   service the command backgrounded before it ran out of time.
# Neither reaches run.sh's own process group, which the wrapper supervisor
# shares: BusyBox never signals a group, and GNU's group is its own.
# Long-running services must background themselves and redirect their own
# output (nohup cmd > log 2>&1 &): unredirected, it goes to the temporary
# file below, which is deleted once replayed.
#
# ADDON_OPTIONS_FILE and INIT_COMMANDS_DIR are test seams; production uses the
# defaults.
run_init_commands() {
    local options="${ADDON_OPTIONS_FILE:-/data/options.json}"
    local workdir="${INIT_COMMANDS_DIR:-/config}"
    local timeout_seconds="${INIT_COMMAND_TIMEOUT:-120}"
    local kill_after="${INIT_COMMAND_KILL_AFTER:-10}"
    local count=0 index=0 command status output_file

    [ -f "$options" ] || return 0
    # Same reading as auto_install_packages: straight from options.json, since
    # bashio::config mangles lists, and anything but an array counts as none.
    count=$(jq -r '.init_commands | if type == "array" then length else 0 end' "$options" 2>/dev/null) || count=0
    [ "$count" -gt 0 ] 2>/dev/null || return 0

    bashio::log.info "Running ${count} init command(s) from configuration..."
    while [ "$index" -lt "$count" ]; do
        # One jq call per entry rather than splitting a listing on newlines:
        # a command may itself span several lines.
        command=$(jq -r --argjson i "$index" '.init_commands[$i] // empty' "$options" 2>/dev/null) || command=""
        index=$((index + 1))
        [ -n "$command" ] || continue

        # bashio logs with printf '%b': unescaped, a `\c` in the command would
        # cut the line short and `\t` would become a tab.
        bashio::log.info "  Running: ${command//\\/\\\\}"
        # Output goes to a file, not a pipe: a service started in the
        # background inherits stdout, and a pipe reader would wait for it.
        # The file is removed after replay; a service still writing to it
        # writes to an unlinked file nobody can read.
        if ! output_file=$(mktemp 2>/dev/null); then
            bashio::log.warning "  Skipped, could not create a temporary file: ${command//\\/\\\\}"
            continue
        fi
        status=0
        # The command is the user's, so it runs with the terminal's PATH (venv
        # and $HOME/.local/bin first, set_path_orders); timeout and env are
        # run.sh's, and bash is named in full so no other one is picked up.
        (cd "$workdir" && timeout -k "$kill_after" "$timeout_seconds" \
            env PATH="${TERMINAL_PATH:-$PATH}" /bin/bash -c "$command") \
            < /dev/null > "$output_file" 2>&1 || status=$?
        log_init_output "$output_file"
        rm -f "$output_file"

        # 124 from coreutils timeout, 143 (SIGTERM) from BusyBox's, 137 when
        # the shell ignored SIGTERM and was killed
        if [ "$status" -eq 124 ] || [ "$status" -eq 143 ] || [ "$status" -eq 137 ]; then
            bashio::log.warning "  Stopped after ${timeout_seconds}s (run a service as 'nohup <command> > <log file> 2>&1 &'): ${command//\\/\\\\}"
        elif [ "$status" -ne 0 ]; then
            bashio::log.warning "  Exited with status ${status}: ${command//\\/\\\\}"
        fi
    done
}

# Replay one init command's output into the log - only the last
# INIT_COMMAND_LOG_LINES lines, since replay is not covered by the timeout and
# every line costs a bashio call. Never fails: the command may have deleted
# its own output file (rm -rf /tmp/tmp.*), and under errexit an unguarded
# redirection from a missing file would abort startup on every boot.
log_init_output() {
    local file="$1" max="${INIT_COMMAND_LOG_LINES:-200}" total line

    # awk, not wc -l: it also counts a last line with no trailing newline
    total=$(awk 'END { print NR }' "$file" 2>/dev/null) || total=0
    [ "$total" -gt 0 ] 2>/dev/null || return 0
    if [ "$total" -gt "$max" ]; then
        bashio::log.info "  [init] ... $((total - max)) earlier line(s) omitted"
    fi
    while IFS= read -r line || [ -n "$line" ]; do
        log_output_line "  [init] " "$line"
    done < <(tail -n "$max" "$file" 2>/dev/null) || true
}

# log_output_line <prefix> <line>
#
# Log one line of another program's output as it was written. bashio logs
# with printf '%b', which expands backslashes: `\n` would start a forged line,
# `\033` or `\u001b` an ANSI sequence, `\c` cut the line short; so they are
# doubled. Raw control bytes go too: a path in an error message is quoted by
# no one, and an ESC in it would reach whatever shows the log as it is. Each
# becomes `?`, except a tab, which is just spacing and becomes a space.
log_output_line() {
    local line="${2//$'\t'/ }"
    line="${line//[[:cntrl:]]/?}"
    bashio::log.info "$1${line//\\/\\\\}"
}

# Optional Docker CLI support.
# Installs docker-cli (+ compose, optional buildx) through persist-install's
# cache, unrecorded - turning the option off stops installing them - and
# validates access to the host Docker socket. Requires Protection Mode OFF.
# Never aborts startup — all failures degrade to warnings.
init_docker() {
    local enable_docker enable_buildx
    enable_docker=$(bashio::config 'enable_docker' 'false')

    if [ "$enable_docker" != "true" ]; then
        return 0
    fi

    bashio::log.info "Docker support enabled — installing Docker CLI..."

    local packages="docker-cli docker-cli-compose"
    enable_buildx=$(bashio::config 'enable_docker_buildx' 'false')
    if [ "$enable_buildx" = "true" ]; then
        packages="$packages docker-cli-buildx"
    fi

    # shellcheck disable=SC2086  # word-splitting is intentional for the package list
    if ! /usr/local/bin/persist-install --no-record $packages; then
        bashio::log.warning "Failed to install Docker CLI packages; 'docker' may be unavailable"
        return 0
    fi

    # Validate socket presence (mounted by docker_api when Protection Mode is OFF).
    if [ ! -S "/run/docker.sock" ]; then
        bashio::log.warning "Docker socket /run/docker.sock not found."
        bashio::log.warning "Disable Protection Mode in the app's Info tab to enable Docker access."
        return 0
    fi

    # Docker is active — surface the security implications now that it can actually be used.
    bashio::log.warning "SECURITY: Docker socket access grants effectively ROOT on the host."
    bashio::log.warning "SECURITY: Only keep enable_docker on if you understand this risk."

    # Confirm daemon connectivity (lightweight).
    # Bounded: a wedged daemon can accept the connection and never answer,
    # and startup waits on this.
    if timeout 10 docker version >/dev/null 2>&1; then
        bashio::log.info "Docker CLI ready and connected to the host daemon."
    else
        bashio::log.warning "Docker socket present but daemon unreachable ('docker version' failed)."
    fi
}

# Turn binaries the copy-based persist-install left in /data/packages/bin into
# recorded packages, once (see persist-install --migrate-legacy). After the
# restore, the option packages and the Docker CLI, so whatever those already
# provide is not looked up at all. Never fails startup.
migrate_legacy_packages() {
    [ -x /usr/local/bin/persist-install ] || return 0
    /usr/local/bin/persist-install --migrate-legacy || bashio::log.warning "Legacy package migration failed; it retries on the next start"
}

# Legacy monitoring functions removed - using simplified /data approach

# Non-interactive authentication via a token from `claude setup-token`.
#
# The value reaches the auto-launched claude through the environment: run.sh
# starts the tmux server, so every session and pane inherits this export, and
# tmux.conf lists CLAUDE_CODE_OAUTH_TOKEN in update-environment so re-attached
# clients keep it. It deliberately does NOT go into
# /etc/profile.d/persistent-packages.sh - that file lives on disk and would put
# a long-lived credential somewhere it can be read back, and the tmux session
# command runs through a non-interactive shell that never sources it anyway.
#
# The token itself is never logged. It is declared password? in the schema so
# the Supervisor UI masks it.
#
# Note: token auth cannot establish Remote Control sessions.
export_oauth_token() {
    local token
    token=$(bashio::config 'claude_code_oauth_token' '')

    if [ -n "$token" ] && [ "$token" != "null" ]; then
        export CLAUDE_CODE_OAUTH_TOKEN="$token"
        bashio::log.info "CLAUDE_CODE_OAUTH_TOKEN set from app configuration"
    fi
}

# Print the deny rules one *_access option asks for, one per line, for each
# path pattern given: none (the default, and anything unrecognised - this
# fails closed) denies reading and editing, read_only denies editing, full
# denies nothing. An Edit rule covers every built-in tool that writes files.
ha_path_deny_rules() {
    local option="$1"
    shift
    local access pattern
    access=$(bashio::config "$option" 'none')
    for pattern in "$@"; do
        case "$access" in
            full) ;;
            read_only) printf 'Edit(%s)\n' "$pattern" ;;
            *) printf 'Read(%s)\nEdit(%s)\n' "$pattern" "$pattern" ;;
        esac
    done
}

# Keep Claude away from Home Assistant's sensitive files, as far as the
# secrets_yaml_access, storage_access and database_access options say:
# secrets.yaml, .storage (auth tokens, integration credentials, state HA
# rewrites while running) and the SQLite databases at the top of /config
# (the recorder's, ZHA's zigbee.db). Written as Claude Code *managed*
# settings, the one scope every install reads and no user or project file
# can loosen: a deny from any scope beats an allow from any other, and deny
# rules hold in every permission mode, --dangerously-skip-permissions
# included. A Read deny also stops `cat` of the path through Bash; a script
# that opens the file is not caught.
#
# With every path at full the file is removed rather than left empty: the
# container's writable layer survives a Supervisor restart, so a file from an
# earlier boot would otherwise keep enforcing what the user just turned off.
write_managed_settings() {
    local file="${CLAUDE_MANAGED_SETTINGS:-/etc/claude-code/managed-settings.json}"
    local rules
    rules=$(
        ha_path_deny_rules secrets_yaml_access '//config/secrets.yaml'
        ha_path_deny_rules storage_access '//config/.storage/**'
        ha_path_deny_rules database_access '//config/*.db' '//config/*.db-*'
    )

    if [ -z "$rules" ]; then
        rm -f "$file"
        bashio::log.info "Home Assistant file protection: off (every *_access option is full)"
        return 0
    fi

    mkdir -p "$(dirname "$file")"
    printf '%s\n' "$rules" | jq -R . | jq -s '{permissions: {deny: .}}' > "$file"
    chmod 644 "$file"
    bashio::log.info "Home Assistant file protection: $(printf '%s\n' "$rules" | wc -l | tr -d ' ') deny rule(s) in $file"
}

# Hand the login_notification option to the wrapper, which posts Claude's
# login link as a Home Assistant notification (wrapper/login-notifier.js).
# Anything but an explicit false keeps it on, matching the option's default.
# The wrapper also stays quiet when CLAUDE_CODE_OAUTH_TOKEN is set, so
# export_oauth_token must run first - main() calls both before the wrapper.
export_login_notification() {
    local enabled
    enabled=$(bashio::config 'login_notification' 'true')

    if [ "$enabled" = "false" ]; then
        export LOGIN_NOTIFICATION="false"
        bashio::log.info "Login link notification: disabled"
    else
        export LOGIN_NOTIFICATION="true"
    fi
}

# Hand the upload_max_mb option (whole megabytes) to the wrapper, which caps
# Files sidebar uploads with it (wrapper/files-upload.js). Passed on as read:
# the wrapper falls back to 25 for anything but a positive whole number. An
# unreachable Supervisor never gets this far (bashio's inherit_errexit stops
# run.sh at the first option it cannot read); the fallback is defence in
# depth, as is the wrapper's own parse behind the schema's 1 to 1024.
export_upload_max_mb() {
    UPLOAD_MAX_MB=$(bashio::config 'upload_max_mb' '25')
    export UPLOAD_MAX_MB
}

# Directory the terminal session starts in.
#
# Defaults to /config, which is what the container already used: the Dockerfile
# sets WORKDIR /config, so run.sh - and therefore the tmux server and every
# session it spawns - inherits it. Keeping /config as the default makes this
# option a no-op for anyone who does not set it.
#
# A configured directory that does not exist warns and falls back rather than
# failing: a typo in an add-on option must never take the terminal down, since
# the terminal is how the user would fix the typo. Claude Code shows its
# one-time per-directory trust prompt on first use of a new directory.
get_working_directory() {
    local dir
    dir=$(bashio::config 'working_directory' '')

    if [ -z "$dir" ] || [ "$dir" = "null" ]; then
        echo "/config"
        return 0
    fi

    if [ -d "$dir" ]; then
        echo "$dir"
    else
        bashio::log.warning "working_directory '$dir' does not exist; starting in /config instead"
        echo "/config"
    fi
}

# Determine Claude launch command based on configuration
get_claude_launch_command() {
    local auto_launch_claude
    local dangerously_skip_permissions
    local claude_flags=""

    # Get configuration values
    auto_launch_claude=$(bashio::config 'auto_launch_claude' 'true')
    dangerously_skip_permissions=$(bashio::config 'dangerously_skip_permissions' 'false')

    # Build Claude flags
    if [ "$dangerously_skip_permissions" = "true" ]; then
        claude_flags="--dangerously-skip-permissions"
        bashio::log.warning "Claude will run with --dangerously-skip-permissions (unrestricted file access)"
    fi

    # Launch Claude directly; also the fallback when the picker is missing,
    # which must keep the flags too
    local auto_launch="clear && echo 'Welcome to Claude Terminal!' && echo '' && echo 'Starting Claude...' && sleep 1 && claude${claude_flags:+ $claude_flags}"

    if [ "$auto_launch_claude" = "true" ]; then
        echo "$auto_launch"
    else
        # Show interactive session picker
        if [ -f /usr/local/bin/claude-session-picker ]; then
            echo "clear && /usr/local/bin/claude-session-picker"
        else
            bashio::log.warning "Session picker not found, falling back to auto-launch"
            echo "$auto_launch"
        fi
    fi
}


# prune_old_files <dir> <option> <name pattern> <what> [keep]
#
# Delete the regular files at the top level of <dir> whose names match
# <pattern> and that are older than <option> days (default 30; 0 keeps them
# all), except one named <keep>. Never a subfolder, nor anything in one, nor
# a symlink: `find -type f` does not match a link, and without -L it is not
# followed. A value that is not a whole number, or is over 36500, deletes
# nothing: guessing wrong here is the one mistake that cannot be undone.
prune_old_files() {
    local dir="$1" option="$2" pattern="$3" what="$4" keep="${5:-}"
    local days
    days=$(bashio::config "$option" '30')

    # An empty value is read as "delete nothing". Current bashio never yields
    # one for an unreachable Supervisor (its inherit_errexit stops run.sh
    # there instead), but older ones did, and for a deletion the safe
    # reading of a missing value is not its default: it is nothing.
    case "$days" in
        '')
            bashio::log.info "${option} could not be read; keeping all ${what} this boot"
            return 0
            ;;
        *[!0-9]*)
            bashio::log.warning "${option} is not a whole number (${days}); keeping all ${what}"
            return 0
            ;;
    esac
    # Over 36500 days (100 years, upload_retention_days' schema cap) keeps
    # everything. find is given $((days * 1440)) minutes and shell arithmetic
    # wraps past 2^63 without a word: 12810238940076078 days came out as 704
    # minutes, and swept every file older than half a day. The length is
    # checked first, so no arithmetic or `[` comparison sees a huge value (a
    # 20-digit one is not even a number to `[`). Checked here rather than in
    # the schema, which would invalidate existing image_retention_days values.
    if [ "${#days}" -gt 5 ] || [ "$days" -gt 36500 ]; then
        bashio::log.warning "${option} is more than 36500 days (${days}); keeping all ${what}"
        return 0
    fi
    if [ "$days" -eq 0 ] || [ ! -d "$dir" ]; then
        return 0
    fi

    # -mmin rather than -mtime: -mtime counts whole 24h periods and rounds,
    # which makes "older than N days" off by up to a day. -delete before
    # -print, so GNU find counts only what it deleted (busybox counts what it
    # tried). A find that fails - a folder it cannot read, an I/O error - must
    # not take startup down under bashio's errexit and pipefail (the inbox is
    # the user's folder): it is logged, and startup goes on. Without <keep>,
    # `! -name ''` spares nothing: no file has an empty name (GNU, busybox and
    # BSD find all accept the empty pattern, silently).
    local removed status=0
    removed=$(find "$dir" -maxdepth 1 -type f -name "$pattern" ! -name "$keep" -mmin +$((days * 1440)) -delete -print | wc -l | tr -d ' ') || status=$?
    if [ "$status" -ne 0 ]; then
        bashio::log.warning "${what}: could not sweep all of ${dir} (find exited ${status}); continuing"
    fi
    if [ "$removed" -gt 0 ]; then
        bashio::log.info "${what}: removed ${removed} older than ${days} day(s) from ${dir}"
    fi
}

# prune_uploaded_images [dir]
#
# Delete pasted/dropped images older than the image_retention_days option.
# Nothing else ever removed them, and /data is in every Home Assistant backup,
# so the folder grew those without bound. Only the wrapper's own `pasted-*`
# files are candidates - anything a user put in the folder is left alone.
prune_uploaded_images() {
    prune_old_files "${1:-/data/images}" image_retention_days 'pasted-*' "uploaded images"
}

# prune_upload_inbox [dir]
#
# Delete the Files sidebar inbox's files older than upload_retention_days.
# The inbox is disposable by contract (DOCS.md): every regular file at its top
# level goes once it is old enough, whatever its name and whoever put it
# there. A folder chosen with "Upload here" is never swept.
#
# Only an inbox the add-on made, though: the wrapper writes the marker
# .ctp-inbox into the folder when it makes it (files-upload.js), and a folder
# without one, such as an `uploads` the user had before the inbox existed, is
# left alone and said so, with how to opt in (unless upload_retention_days is
# 0, when nothing would be swept). The line does not say who made the folder:
# a marker the wrapper could not write, or one the user deleted to opt out,
# leaves a folder the add-on made. The marker must be a regular
# file - `[ -f ]` follows a link, so a symlink to any file would pass - and
# is never swept itself.
#
# An inbox that is a symlink, or not a folder at all, is left alone and said
# so: `[ -d ]` follows a link, so without this a symlinked inbox would pass
# for one, and its target be swept.
prune_upload_inbox() {
    local dir="${1:-/config/uploads}"
    local marker_name=".ctp-inbox"
    local marker="${dir}/${marker_name}"
    local days
    if [ -L "$dir" ]; then
        bashio::log.warning "${dir} is a symlink, not a plain folder; not sweeping it (upload_retention_days)"
        return 0
    fi
    if [ -e "$dir" ] && [ ! -d "$dir" ]; then
        bashio::log.warning "${dir} is not a folder; not sweeping it (upload_retention_days)"
        return 0
    fi
    if [ ! -d "$dir" ]; then
        return 0
    fi
    # With retention 0 no sweep runs, so a missing marker needs no word at
    # every start. Any other value, even one prune_old_files will refuse,
    # goes on: the marker is checked first, and prune_old_files says the rest.
    days=$(bashio::config 'upload_retention_days' '30')
    case "$days" in
        '' | *[!0]*) ;;
        *) return 0 ;;
    esac
    if [ -L "$marker" ]; then
        bashio::log.warning "${marker} is a symlink, not the app's marker; not sweeping ${dir} (upload_retention_days)"
        return 0
    fi
    if [ ! -f "$marker" ]; then
        bashio::log.info "${dir} has no ${marker_name} marker, so it is not swept (upload_retention_days). To have it swept as the upload inbox: touch ${marker}. To keep it as your own folder, move it elsewhere; the app makes a fresh inbox on the next upload"
        return 0
    fi
    prune_old_files "$dir" upload_retention_days '*' "upload inbox files" "$marker_name"
}

# wrapper_port_published <port>
#
# Succeed when the Network tab gives <port> a host port. The Supervisor
# restarts the app when that changes, so reading it once at boot is enough.
# A failed lookup counts as unpublished: the wrapper then admits only ingress,
# which is what an install that never published the port expects.
wrapper_port_published() {
    local host_port
    host_port=$(bashio::app.port "$1") || host_port=""
    if [ -n "$host_port" ] && [ "$host_port" != "null" ]; then
        bashio::log.info "Port $1 is published on host port ${host_port}"
        return 0
    fi
    bashio::log.info "Port $1 is unpublished"
    return 1
}

# wrapper_proxy_token - print the proxy_token option ("" when unset).
#
# With it set, the wrapper admits a peer other than ingress and loopback only
# when the request carries it in X-Claude-Terminal-Token (createPeerGuard,
# http-guards.js), published or not: the one way to keep the LAN and the other
# apps off a port the user's own reverse proxy needs. Its value is printed for
# the caller and never logged; a short one is warned about, since the header is
# all that stands between the network and a root shell.
wrapper_proxy_token() {
    local token
    token=$(bashio::config 'proxy_token' '')
    [ "$token" = "null" ] && token=""
    if [ -n "$token" ] && [ "${#token}" -lt 32 ]; then
        bashio::log.warning "proxy_token is only ${#token} characters: use a random one of 32 or more, e.g. openssl rand -hex 32"
    fi
    printf '%s' "$token"
}

# Start wrapper service (UI, terminal proxy, image uploads, clipboard delivery)
start_wrapper_service() {
    local wrapper_port=7680
    local ttyd_port=7681
    local upload_dir="/data/images"
    local service_dir="/opt/wrapper"
    local server_file="${service_dir}/server.js"

    bashio::log.info "Starting wrapper service on port ${wrapper_port}..."

    # Create upload directory if it doesn't exist
    mkdir -p "${upload_dir}"
    chmod 755 "${upload_dir}"

    # Export environment variables for the wrapper service
    export WRAPPER_PORT="${wrapper_port}"
    export TTYD_PORT="${ttyd_port}"
    export UPLOAD_DIR="${upload_dir}"
    # Unpublished, the wrapper admits only the ingress proxy and loopback
    # (createPeerGuard, http-guards.js): it listens on 0.0.0.0, where every
    # other container on the hassio network can reach it.
    local published=false
    if wrapper_port_published "${wrapper_port}"; then
        export WRAPPER_DIRECT_PORT=1
        published=true
    else
        export WRAPPER_DIRECT_PORT=0
    fi
    # Not exported: run_wrapper hands it to node alone, so the tmux sessions,
    # ttyd and Claude, all started from this shell later, never inherit it.
    wrapper_proxy_token_value=$(wrapper_proxy_token)
    if [ -n "$wrapper_proxy_token_value" ]; then
        bashio::log.info "proxy_token is set: the web UI admits Home Assistant ingress, and any client that sends the token"
    elif [ "$published" = true ]; then
        bashio::log.info "The web UI admits any client that can reach port ${wrapper_port}; set proxy_token to admit only your reverse proxy"
    else
        bashio::log.info "The web UI admits only Home Assistant ingress"
    fi

    # Check if server.js exists
    if [ ! -f "${server_file}" ]; then
        bashio::log.error "server.js not found at ${server_file}"
        ls -la "${service_dir}"
        return 1
    fi

    # Check if node_modules exists
    if [ ! -d "${service_dir}/node_modules" ]; then
        bashio::log.error "node_modules not found in ${service_dir}"
        bashio::log.info "Attempting to install dependencies..."
        if cd "${service_dir}" && npm install; then
            cd - > /dev/null
        else
            bashio::log.error "npm install failed"
            cd - > /dev/null 2>&1
        fi
    fi

    # Start under supervise so a crash is followed by a restart rather than a
    # permanent 502 on ingress. ttyd, exec'd later, keeps the container alive
    # either way, so without this nothing would ever notice the wrapper died.
    bashio::log.info "Starting Node.js service from ${server_file}..."
    supervise Wrapper run_wrapper "${server_file}" &
    bashio::log.info "Wrapper service supervisor started (PID: $!)"

    # Poll the health endpoint rather than checking a PID: the PID is the
    # supervisor, which is alive whether or not node is. Not fatal - supervise
    # keeps retrying, and failing startup here would only take ttyd down too.
    if wait_for_http "http://127.0.0.1:${wrapper_port}/health" 15; then
        bashio::log.info "Wrapper service is running successfully"
    else
        bashio::log.error "Wrapper service is not answering yet - check the [Wrapper] lines above"
    fi
}

# Run the wrapper once, prefixing its output into the add-on log. Under
# pipefail the pipeline's status is node's, which is what supervise reports.
#
# Each line goes through log_output_line: the wrapper JSON-quotes the names
# it logs so that one cannot carry a newline or an ANSI sequence, and bashio's
# printf '%b' would turn `\n` and `\u001b` back into the real thing - a
# forged log line from a file's name.
run_wrapper() {
    WRAPPER_PROXY_TOKEN="${wrapper_proxy_token_value:-}" node "$1" 2>&1 | while IFS= read -r line; do
        log_output_line "[Wrapper] " "$line"
    done
}

# supervise <name> <command...>
#
# Run a command forever, restarting it whenever it exits. Back-off doubles from
# 1s to a 30s cap so a crash loop does not flood the log, and resets after a run
# that stayed up for a minute - a crash after a long healthy run is not a loop.
#
# The command's failure is captured with `|| status=$?` rather than left to
# errexit: under bashio's `set -e` an unguarded failing command would end the
# loop on the first crash, which is the one thing it exists to survive.
#
# SUPERVISE_MAX_RUNS is a test seam, mirroring LEGACY_AUTH_PREFIX: unset in
# production, where the loop never returns.
supervise() {
    local name="$1"
    shift
    local delay=1 max_delay=30 healthy_after=60
    local runs=0 started status

    while true; do
        started=$SECONDS
        status=0
        "$@" || status=$?
        runs=$((runs + 1))

        if [ -n "${SUPERVISE_MAX_RUNS:-}" ] && [ "$runs" -ge "$SUPERVISE_MAX_RUNS" ]; then
            bashio::log.warning "${name} exited (status ${status})"
            return 0
        fi

        if [ $((SECONDS - started)) -ge "$healthy_after" ]; then
            delay=1
        fi
        bashio::log.warning "${name} exited (status ${status}); restarting in ${delay}s"
        sleep "$delay"
        delay=$((delay * 2))
        if [ "$delay" -gt "$max_delay" ]; then
            delay=$max_delay
        fi
    done
}

# wait_for_http <url> <timeout seconds>
#
# Poll a URL until it answers with a 2xx, or give up once <timeout> seconds
# have passed. A deadline rather than an attempt count: an endpoint that
# accepts the connection and then stalls makes each attempt cost its full
# --max-time, so counting attempts stretched a 15s wait to 45s. No attempt is
# allowed to run past the deadline either.
wait_for_http() {
    local url="$1" timeout="$2"
    local deadline=$((SECONDS + timeout)) remaining

    while [ "$SECONDS" -lt "$deadline" ]; do
        remaining=$((deadline - SECONDS))
        [ "$remaining" -gt 2 ] && remaining=2
        if curl -sf --max-time "$remaining" "$url" > /dev/null 2>&1; then
            return 0
        fi
        [ "$SECONDS" -lt "$deadline" ] || break
        sleep 1
    done
    return 1
}

# Create or attach to tmux session
# This function handles session lifecycle - creating new or reusing existing
# The tmux session, as new-session arguments after its first flag, into the
# TMUX_SESSION_ARGS array. Both setup_tmux_session (-d, at boot) and ttyd (-A,
# on every connection) use it, so the session ttyd recreates is the one boot
# made.
#
# PATH: the new-session call that starts the tmux server passes on its own
# environment, so run.sh's system-first PATH stays the server's, and a `tmux`
# or `bash` in the venv cannot replace the app's. The session environment gets
# TERMINAL_PATH, for what runs there without a login shell. It does not reach
# the first pane: tmux 3.7 gives that one the PATH of the client running
# new-session (spawn.c), run.sh's or ttyd's (which inherits run.sh's) -
# `tmux show-environment` looks right while the pane is not. The pane's
# `bash -l` is what sets it, through /etc/profile.d/persistent-packages.sh
# (see set_path_orders).
#
# CTP_LAUNCH_COMMAND: the launch command again, in the session environment,
# for the header's window bar. A window it opens (wrapper/windows-api.js)
# runs it the way the first window does, so it starts Claude, or the session
# picker with auto_launch_claude off. Not CLAUDE_*: Claude Code reads that
# namespace.
tmux_session_args() {
    local launch_command="$1"
    local workdir="$2"
    TMUX_SESSION_ARGS=(-s claude -x 200 -y 50 -c "$workdir"
        -e "PATH=${TERMINAL_PATH:-$PATH}"
        -e "CTP_LAUNCH_COMMAND=$launch_command"
        "TERM=xterm-256color COLORTERM=truecolor bash -l -c \"$launch_command; exec bash -l\"")
}

setup_tmux_session() {
    local session_name="claude"
    local launch_command="$1"
    local workdir="$2"

    # Ensure TERM is set for proper color support in tmux
    export TERM="${TERM:-xterm-256color}"

    # Check if session already exists
    if tmux has-session -t "$session_name" 2>/dev/null; then
        bashio::log.info "tmux session '$session_name' exists - will attach"
        # Made before this launch command (another auto_launch_claude, or a
        # version without it): the window bar's new windows read it from here
        tmux set-environment -t "$session_name" CTP_LAUNCH_COMMAND "$launch_command" || true
    else
        bashio::log.info "Creating new tmux session '$session_name'..."
        # Create a detached session running our command, in bash, with TERM
        # and COLORTERM set explicitly for full color support
        tmux_session_args "$launch_command" "$workdir"
        tmux new-session -d "${TMUX_SESSION_ARGS[@]}"
        bashio::log.info "tmux session created successfully"
    fi
}

# Start main web terminal
start_web_terminal() {
    local port=7681
    bashio::log.info "Starting web terminal on port ${port}..."

    # Log environment information for debugging
    bashio::log.info "Environment variables:"
    bashio::log.info "ANTHROPIC_CONFIG_DIR=${ANTHROPIC_CONFIG_DIR}"
    bashio::log.info "HOME=${HOME}"

    # Get the appropriate launch command based on configuration
    local launch_command
    launch_command=$(get_claude_launch_command)

    # Log the configuration being used
    local auto_launch_claude
    auto_launch_claude=$(bashio::config 'auto_launch_claude' 'true')
    bashio::log.info "Auto-launch Claude: ${auto_launch_claude}"

    # The wrapper (UI, proxy, uploads) is already running: main() starts it
    # before the slow network-bound steps.

    # Create the tmux session BEFORE ttyd starts (key insight from ttyd#1396)
    # This avoids the "nested session" error because tmux session exists independently
    local workdir
    workdir=$(get_working_directory)
    bashio::log.info "Session working directory: ${workdir}"
    setup_tmux_session "$launch_command" "$workdir"

    # Run ttyd - it just attaches to the existing tmux session
    # Each browser connection gets attached to the same session
    #
    # Loopback only. The wrapper is the sole client (it proxies /terminal/ to
    # localhost), and it is where the WebSocket origin check lives. Bound to
    # 0.0.0.0, ttyd was a second, unguarded way into the same root session -
    # reachable by other containers on the hassio network even with 7681
    # unpublished.
    #
    # disableLeaveAlert: ttyd's page asks "Close terminal? this will also
    # terminate the command" on every reload or tab close while connected.
    # Not here: the command runs in tmux, which outlives the browser, and the
    # next page attaches to the same session.
    #
    # new-session -A attaches to the session when it exists and creates it
    # otherwise. A plain attach-session failed on every connection once the
    # session was gone (its last window closed with Prefix + &, a
    # kill-server), leaving the terminal empty until the app restarted.
    bashio::log.info "Starting ttyd with tmux attach..."
    tmux_session_args "$launch_command" "$workdir"
    exec ttyd \
        --port "${port}" \
        --interface 127.0.0.1 \
        --writable \
        --client-option disableLeaveAlert=true \
        tmux new-session -A "${TMUX_SESSION_ARGS[@]}"
}

# Run health check
run_health_check() {
    if [ -f "/opt/scripts/health-check.sh" ]; then
        bashio::log.info "Running system health check..."
        chmod +x /opt/scripts/health-check.sh
        /opt/scripts/health-check.sh || bashio::log.warning "Some health checks failed but continuing..."
    fi
}

# Setup ha-mcp (Home Assistant MCP Server) for Claude Code integration
setup_ha_mcp() {
    if [ -f "/opt/scripts/setup-ha-mcp.sh" ]; then
        bashio::log.info "Setting up Home Assistant MCP integration..."
        chmod +x /opt/scripts/setup-ha-mcp.sh
        # Source the script to get the configure function
        source /opt/scripts/setup-ha-mcp.sh
        configure_ha_mcp_server || bashio::log.warning "ha-mcp setup encountered issues but continuing..."
    else
        bashio::log.info "ha-mcp setup script not found, skipping MCP integration"
    fi
}

# Register Home Assistant Core's MCP server (opt-in, enable_ha_core_mcp). Its
# script unregisters when the option is off, so it is sourced either way.
setup_ha_core_mcp() {
    if [ -f "/opt/scripts/setup-ha-core-mcp.sh" ]; then
        source /opt/scripts/setup-ha-core-mcp.sh
        configure_ha_core_mcp || bashio::log.warning "Home Assistant Core's MCP server setup encountered issues but continuing..."
    else
        bashio::log.info "setup-ha-core-mcp.sh not found, skipping Home Assistant Core's MCP server"
    fi
}

# Main execution
main() {
    # Every step runs from /, not /config. The image's WORKDIR is /config and
    # s6 starts this script there, but other apps and Samba users can write
    # /config, and much of what runs below as root resolves files from its
    # current directory: `python3 -m venv` imported a planted venv.py, and pip
    # took an option package spec that names a file there as that local file.
    # A step that wants /config names it: init_commands, the tmux session,
    # and the ha-mcp registration (setup-ha-mcp.sh).
    cd /

    bashio::log.info "Initializing Claude Terminal app..."

    init_environment
    export_oauth_token
    export_login_notification
    write_managed_settings
    export_upload_max_mb
    prune_uploaded_images
    prune_upload_inbox

    # Serve the UI before anything that reaches the network. Package installs,
    # Docker CLI setup and ha-mcp registration can take minutes on a slow
    # link, and until the wrapper listens, ingress has nothing to talk to and
    # Home Assistant shows a bare 502. With it up, the page loads and its
    # terminal pane connects as soon as ttyd does.
    start_wrapper_service

    # Run diagnostics after environment is initialized (Claude binary needs PATH setup)
    run_health_check
    setup_session_picker
    setup_persistent_packages
    init_docker
    migrate_legacy_packages
    setup_ha_mcp
    setup_ha_core_mcp
    run_init_commands

    # Last: ha-mcp and Home Assistant Core's MCP server must be registered,
    # and persistent packages on PATH, before the first Claude session launches
    # inside tmux.
    start_web_terminal
}

# Execute main function, unless this file is being sourced.
#
# The guard matches the convention already used by health-check.sh and
# setup-ha-mcp.sh, and lets tests/ source this file to exercise individual
# helpers against stubbed bashio functions without starting the add-on.
if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
    main "$@"
fi
