#!/usr/bin/env bash
# Unit tests for claude-terminal/scripts/claude-auth-helper.sh, the menu the
# session picker's "Auth helper" entry (claude-session-picker.sh) launches.
#
# The helper guards its `main` call with a BASH_SOURCE check, so sourcing it
# defines the functions without opening the menu. AUTH_CODE_FILE (default
# /config/auth-code.txt) points option 2 at a fixture instead.
#
# `claude` is a stub on PATH that records its argv and stdin, so a case can
# tell whether the helper started it and with what.
#
# What these cases do NOT cover: whether piping a code into `claude` signs
# anyone in. It does not - piped stdin becomes the first chat prompt, and the
# code is only valid in the process that printed the sign-in URL. That is a
# separate fix; these cases pin the helper's own branches.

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
# manual_auth_input (option 1)
# ---------------------------------------------------------------------------
printf '\n%s\n' "manual_auth_input"

reset_claude_log
assert_status "empty input returns 1" 1 manual_auth_input <<< ""
assert_eq "empty input never starts claude" "no" "$(claude_ran)"

# ---------------------------------------------------------------------------
# read_auth_from_file (option 2)
# ---------------------------------------------------------------------------
printf '\n%s\n' "read_auth_from_file"

# The file holds a credential, so it is removed as soon as it is read - even
# when what it holds turns out to be nothing.
reset_claude_log
AUTH_CODE_FILE="$(new_tmpdir)/auth-code.txt"
: > "$AUTH_CODE_FILE"
assert_status "an empty file returns 1" 1 read_auth_from_file
assert_eq "an empty file is deleted anyway" "no" "$([ -e "$AUTH_CODE_FILE" ] && echo yes || echo no)"
assert_eq "an empty file never starts claude" "no" "$(claude_ran)"

reset_claude_log
AUTH_CODE_FILE="$(new_tmpdir)/auth-code.txt"
assert_status "a missing file returns 1" 1 read_auth_from_file
assert_eq "a missing file never starts claude" "no" "$(claude_ran)"
assert_contains "a missing file names the path it looked for" \
    "$(read_auth_from_file 2>&1)" "File not found: $AUTH_CODE_FILE"

# ---------------------------------------------------------------------------
# main (the menu)
# ---------------------------------------------------------------------------
printf '\n%s\n' "main"

# main exits rather than returning, so it runs in a subshell
run_main() { ( main ); }

reset_claude_log
assert_status "choice 4 exits 0" 0 run_main <<< "4"
assert_eq "choice 4 never starts claude" "no" "$(claude_ran)"

finish_suite
