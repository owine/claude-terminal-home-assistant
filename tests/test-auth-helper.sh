#!/usr/bin/env bash
# Unit tests for claude-terminal/scripts/claude-auth-helper.sh, the menu the
# session picker's "Auth helper" entry (claude-session-picker.sh) launches.
#
# The helper guards its `main` call with a BASH_SOURCE check, so sourcing it
# defines the functions without opening the menu.
#
# `claude` is a stub on PATH that records its argv and stdin, so a case can
# tell whether the helper started it and with what.
#
# Earlier, the menu also offered "Manual input" and "Read from
# /config/auth-code.txt", which piped the code into a new `claude`. That never
# signed anyone in: piped stdin becomes the first chat prompt, and a sign-in
# code is only valid in the process that printed its URL (PKCE). Both were
# removed; these cases keep them out.

# shellcheck source=tests/lib.sh
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

CURRENT_SUITE="claude-auth-helper.sh"

# The menu clears the screen and pauses between steps; neither means anything
# here, and the pauses would cost seconds per case.
clear() { :; }
sleep() { :; }

# shellcheck source=claude-terminal/scripts/claude-auth-helper.sh
. "$REPO_ROOT/claude-terminal/scripts/claude-auth-helper.sh"

STUB_BIN=$(new_tmpdir)
CLAUDE_LOG=$(new_tmpdir)
cat > "$STUB_BIN/claude" <<'EOF'
#!/bin/sh
printf '%s\n' "$@" > "$CLAUDE_LOG/argv"
cat > "$CLAUDE_LOG/stdin"
EOF
chmod +x "$STUB_BIN/claude"
PATH="$STUB_BIN:$PATH"
export CLAUDE_LOG

reset_claude_log() {
    rm -f "$CLAUDE_LOG/argv" "$CLAUDE_LOG/stdin"
}

claude_ran() {
    [ -e "$CLAUDE_LOG/argv" ] && echo yes || echo no
}

# ---------------------------------------------------------------------------
# main (the menu)
# ---------------------------------------------------------------------------
printf '\n%s\n' "main"

# main exits or execs rather than returning, so it runs in a subshell
run_main() { ( main ); }

menu=$(show_auth_menu)
assert_contains "the menu offers the standard sign-in" "$menu" "1) 🔄  Retry standard auth"
assert_contains "and exit" "$menu" "2) ❌  Exit"
assert_not_contains "but not manual input" "$menu" "Manual input"
assert_not_contains "nor a code file" "$menu" "auth-code.txt"

reset_claude_log
assert_status "choice 1 starts claude" 0 run_main <<< "1"
assert_eq "claude was started" "yes" "$(claude_ran)"
assert_eq "with no arguments" "" "$(cat "$CLAUDE_LOG/argv")"
assert_eq "and nothing piped in: the code goes to the sign-in screen" \
    "" "$(cat "$CLAUDE_LOG/stdin")"

reset_claude_log
assert_status "choice 2 exits 0" 0 run_main <<< "2"
assert_eq "choice 2 never starts claude" "no" "$(claude_ran)"

finish_suite
