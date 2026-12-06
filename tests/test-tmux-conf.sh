#!/usr/bin/env bash
# Behaviour tests for claude-terminal/scripts/tmux.conf, run against a real tmux.
#
# run.sh rewrites ~/.tmux.conf from the image on every start, because it carries
# the add-on's mouse configuration (CLAUDE.md: "Mouse ownership") and a stale
# copy must never outlive an image update. The cost was that a user's own tmux
# settings, written into that same file in their persistent HOME, vanished on
# the next restart. The managed file now ends by sourcing ~/.tmux.local.conf,
# which run.sh never touches.
#
# Each case starts a private tmux server - its own socket directory and HOME -
# loads the shipped config, and asks tmux what it actually applied.

# shellcheck source=tests/lib.sh
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

CURRENT_SUITE="tmux.conf"

CONF="$REPO_ROOT/claude-terminal/scripts/tmux.conf"

# Skipping is fine on a laptop without tmux; in CI it would mean the suite
# silently stopped testing anything, so there it fails instead.
if ! command -v tmux >/dev/null 2>&1; then
    if [ -n "${CI:-}" ]; then
        _fail "tmux is required in CI (test.yml installs it)"
    else
        printf '\n  skip tmux is not installed; run in the add-on image to exercise this suite\n'
    fi
    finish_suite
    exit $?
fi

# tmux_query <home> <option> - start a server on the shipped config with HOME
# pointing at <home>, print the global value of <option>, stop the server.
tmux_query() {
    local home="$1" option="$2" sock value
    sock=$(new_tmpdir)
    value=$(
        export HOME="$home" TMUX_TMPDIR="$sock"
        unset TMUX
        tmux -f "$CONF" new-session -d -s probe 2>/dev/null &&
            tmux show-options -gv "$option" 2>/dev/null
        tmux kill-server 2>/dev/null
    )
    printf '%s\n' "$value"
}

# tmux_has_option <option> - does this tmux know <option> at all? Asked of a
# server started with no config, so a typo in the shipped file cannot hide it.
tmux_has_option() {
    local sock status
    sock=$(new_tmpdir)
    local t=(env -u TMUX TMUX_TMPDIR="$sock" tmux)
    "${t[@]}" -f /dev/null new-session -d -s probe 2>/dev/null &&
        "${t[@]}" show-options -g "$1" >/dev/null 2>&1
    status=$?
    "${t[@]}" kill-server 2>/dev/null
    return "$status"
}

# osc52_probe <home> <selection> - on the shipped config, copy a line in
# copy-mode (what a mouse drag does), then have programs in two new windows
# write <selection> with OSC 52, and ask for the clipboard with an OSC 52 read.
# Prints the read's reply, as cat -v shows it, then the top buffer's content.
osc52_probe() {
    local home="$1" selection="$2" sock probe out
    sock=$(new_tmpdir)
    probe=$(new_tmpdir)
    out="$probe/reply"
    # Raw, and a read gives up after a second without input (min 0 time 10;
    # no timeout(1) on macOS): dd stops at the first read that times out.
    cat > "$probe/read" <<'EOF'
#!/bin/sh
stty raw -echo min 0 time 10
printf '\033]52;c;?\007'
dd bs=128 count=8 of="$1" 2>/dev/null
stty sane
EOF
    # Each probe gets its own server: HOME and the socket directory are set
    # per command, so nothing leaks into the suite's environment.
    local t=(env -u TMUX HOME="$home" TMUX_TMPDIR="$sock" tmux)
    "${t[@]}" -f "$CONF" new-session -d -s probe -x 80 -y 20 "echo copied-by-admin; sleep 30" 2>/dev/null || return 0
    sleep 0.5
    "${t[@]}" copy-mode -t probe
    "${t[@]}" send-keys -t probe -X history-top
    "${t[@]}" send-keys -t probe -X select-line
    "${t[@]}" send-keys -t probe -X copy-selection-and-cancel
    "${t[@]}" new-window -d -t probe "sh '$probe/read' '$out'"
    sleep 2
    "${t[@]}" new-window -d -t probe "printf '\033]52;c;%s\007' '$(printf '%s' "$selection" | base64)'; sleep 1"
    sleep 1
    cat -v "$out" 2>/dev/null
    printf '|'
    "${t[@]}" show-buffer 2>/dev/null
    "${t[@]}" kill-server 2>/dev/null
}

printf '\n%s\n' "OSC 52: applications may write the clipboard, never read it"

home=$(new_tmpdir)
assert_eq "set-clipboard is on, so writes reach tmux and the wrapper" "on" "$(tmux_query "$home" set-clipboard)"
result=$(osc52_probe "$home" written-by-pane)

# get-clipboard is newer than tmux 3.6, which rejects it and answers reads
# regardless. The image pins a tmux that has it, but the Unit tests job runs
# this suite on the runner's tmux (Ubuntu 26.04: 3.6). There the read checks
# skip; Test build reruns the suite on the image's own tmux with
# CTP_REQUIRE_GET_CLIPBOARD=1, where a missing option fails instead.
if tmux_has_option get-clipboard; then
    assert_eq "get-clipboard is off" "off" "$(tmux_query "$home" get-clipboard)"
    # The default (get-clipboard buffer) answered a read with the line the
    # admin had just copied: ESC]52;c;Y29waWVkLWJ5LWFkbWluCg==BEL.
    assert_eq "a pane's OSC 52 read gets no reply, the admin's copy stays private" "" "${result%%|*}"
elif [ -n "${CTP_REQUIRE_GET_CLIPBOARD:-}" ]; then
    _fail "this tmux must support get-clipboard" "$(tmux -V) rejects it"
else
    printf '  skip %s has no get-clipboard; the OSC 52 read checks run in the image\n' "$(tmux -V)"
fi
assert_eq "a pane's OSC 52 write still becomes the top buffer" "written-by-pane" "${result#*|}"

printf '\n%s\n' "user overrides in ~/.tmux.local.conf"

home=$(new_tmpdir)
assert_eq "the shipped config loads cleanly with no local file" \
    "1" "$(tmux_query "$home" base-index)"

home=$(new_tmpdir)
printf 'set -g status-left "LOCAL-OVERRIDE"\n' > "$home/.tmux.local.conf"
assert_eq "settings in ~/.tmux.local.conf are applied" \
    "LOCAL-OVERRIDE" "$(tmux_query "$home" status-left)"

# Sourced last, so a user's choice beats the managed default rather than the
# other way round.
home=$(new_tmpdir)
printf 'set -g base-index 0\n' > "$home/.tmux.local.conf"
assert_eq "and override the managed defaults" \
    "0" "$(tmux_query "$home" base-index)"

# A new window (Prefix + c, or a respawned one) runs default-shell, which tmux
# takes from $SHELL or the user's login shell - /bin/sh for root in the image,
# busybox ash. The first window runs bash, so new windows must too. SHELL is
# a stub that is not bash (it sleeps), standing in for the image's sh: the
# host's own sh can be bash itself (macOS), which would pass without the fix.
printf '\n%s\n' "new windows"

home=$(new_tmpdir)
sock=$(new_tmpdir)
not_bash="$(new_tmpdir)/not-bash"
printf '#!/bin/sh\nexec sleep 30\n' > "$not_bash" && chmod +x "$not_bash"
new_window_shell=$(
    export HOME="$home" TMUX_TMPDIR="$sock" SHELL="$not_bash"
    unset TMUX
    tmux -f "$CONF" new-session -d -s probe 'sleep 30' 2>/dev/null &&
        tmux new-window -d -t probe 2>/dev/null
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        cmd=$(tmux display -p -t probe:2 '#{pane_current_command}' 2>/dev/null)
        case "$cmd" in (bash|sleep) break ;; esac
        sleep 0.2
    done
    printf '%s' "$cmd"
    tmux kill-server 2>/dev/null
)
assert_eq "a new window runs bash, like the first" "bash" "$new_window_shell"
unset home sock not_bash new_window_shell

# remain-on-exit off: a window closes when its command ends, whatever its exit
# status. bash's bare `exit` returns the last command's status, so a window
# left after `grep nomatch; exit` would be just as unwanted as after `exit 0`.
# `on` kept every such window as "bash[dead]", only Prefix + & closing it.
printf '\n%s\n' "windows whose command ends"

home=$(new_tmpdir)
sock=$(new_tmpdir)
windows=$(
    export HOME="$home" TMUX_TMPDIR="$sock"
    unset TMUX
    tmux -f "$CONF" new-session -d -s probe 'sleep 30' 2>/dev/null &&
        tmux new-window -d -t probe:2 'exit 0' 2>/dev/null &&
        tmux new-window -d -t probe:3 'exit 3' 2>/dev/null
    # Wait for the state rather than a fixed time: until only window 1 is
    # left, or 5 s, whichever is first.
    for _ in $(seq 1 25); do
        list=$(tmux list-windows -t probe -F '#{window_index}:#{pane_dead}' 2>/dev/null | tr '\n' ' ')
        [ "$list" = "1:0 " ] && break
        sleep 0.2
    done
    printf '%s' "$list"
    tmux kill-server 2>/dev/null
)
assert_eq "a window whose command ends closes, clean exit or not, and the others are untouched" \
    "1:0 " "$windows"
unset home sock windows

finish_suite
