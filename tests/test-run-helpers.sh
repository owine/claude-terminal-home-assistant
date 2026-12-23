#!/usr/bin/env bash
# Unit tests for the pure helper functions in claude-terminal/run.sh.
#
# run.sh guards its `main` call with a BASH_SOURCE check, so sourcing it here
# defines the functions without starting the add-on.

# shellcheck source=tests/lib.sh
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

CURRENT_SUITE="run.sh helpers"

# run.sh sets `set -e` and `set -o pipefail` at the top level, which the
# sourcing shell inherits. Turn errexit back off for the test driver so an
# assertion failure reports instead of aborting the suite; individual cases
# that care about errexit re-enable it in a subshell.
# shellcheck source=claude-terminal/run.sh
. "$REPO_ROOT/claude-terminal/run.sh"
set +e

# ---------------------------------------------------------------------------
# get_working_directory
# ---------------------------------------------------------------------------
printf '\n%s\n' "get_working_directory"

reset_config
assert_eq "unset falls back to /config" "/config" "$(get_working_directory 2>/dev/null)"

reset_config
set_config working_directory ""
assert_eq "empty falls back to /config" "/config" "$(get_working_directory 2>/dev/null)"

reset_config
set_config working_directory "null"
assert_eq "the string null falls back to /config" "/config" "$(get_working_directory 2>/dev/null)"

reset_config
existing=$(new_tmpdir)
set_config working_directory "$existing"
assert_eq "an existing directory is used" "$existing" "$(get_working_directory 2>/dev/null)"

reset_config
set_config working_directory "/nope/definitely-not-here"
assert_eq "a missing directory falls back to /config" "/config" "$(get_working_directory 2>/dev/null)"

# The fallback warning must not reach stdout. get_working_directory's result is
# consumed via command substitution, so a log line on stdout would be spliced
# into the returned path and tmux would be handed a nonsense directory.
reset_config
set_config working_directory "/nope/definitely-not-here"
captured=$(get_working_directory 2>/dev/null)
assert_not_contains "the fallback warning stays off stdout" "$captured" "does not exist"
warned=$(get_working_directory 2>&1 >/dev/null)
assert_contains "the fallback warning is still emitted on stderr" "$warned" "does not exist"

# ---------------------------------------------------------------------------
# get_claude_launch_command
# ---------------------------------------------------------------------------
# The command each new tmux window runs: Claude straight away, or the session
# picker. Its stdout is the command itself, so a warning must stay on stderr.
printf '\n%s\n' "get_claude_launch_command"

PICKER=/usr/local/bin/claude-session-picker
AUTO_LAUNCH="clear && echo 'Welcome to Claude Terminal!' && echo '' && echo 'Starting Claude...' && sleep 1 && claude"

# run.sh copies the picker to $PICKER at boot (setup_session_picker), so no
# test host has it: not the runner, not the image's test run. Shadow `[` in a
# subshell to answer that one -f test as asked, and hand every other test to
# the builtin. Defined through eval: shellcheck cannot parse a function
# named `[`, though bash 3.2 and 5 both accept it.
# shellcheck disable=SC2016  # expanded by the eval, not here
PICKER_SHIM='[() {
    if builtin [ "$#" -eq 3 ] && builtin [ "$1" = -f ] && builtin [ "$2" = "$PICKER" ]; then
        builtin [ "$PICKER_PRESENT" = yes ]
        return
    fi
    builtin [ "$@"
}'

# launch_command <present|missing>
launch_command() {
    (
        # shellcheck disable=SC2034  # read by the eval'd shim
        PICKER_PRESENT=$([ "$1" = present ] && echo yes || echo no)
        eval "$PICKER_SHIM"
        get_claude_launch_command
    )
}

reset_config
assert_eq "unset options auto-launch claude without flags" \
    "$AUTO_LAUNCH" "$(launch_command present 2>/dev/null)"

reset_config
set_config auto_launch_claude "true"
set_config dangerously_skip_permissions "false"
assert_eq "auto-launch, permissions kept: plain claude" \
    "$AUTO_LAUNCH" "$(launch_command present 2>/dev/null)"

reset_config
set_config auto_launch_claude "true"
set_config dangerously_skip_permissions "true"
assert_eq "auto-launch, permissions skipped: claude gets the flag" \
    "$AUTO_LAUNCH --dangerously-skip-permissions" "$(launch_command present 2>/dev/null)"
assert_contains "and the flag is warned about on stderr" \
    "$(launch_command present 2>&1 >/dev/null)" "--dangerously-skip-permissions"

# The picker offers the flag as its own menu choice; it is never passed one.
reset_config
set_config auto_launch_claude "false"
set_config dangerously_skip_permissions "false"
assert_eq "picker, permissions kept: the picker" \
    "clear && $PICKER" "$(launch_command present 2>/dev/null)"

reset_config
set_config auto_launch_claude "false"
set_config dangerously_skip_permissions "true"
assert_eq "picker, permissions skipped: the picker, with no flag" \
    "clear && $PICKER" "$(launch_command present 2>/dev/null)"

reset_config
set_config auto_launch_claude "false"
set_config dangerously_skip_permissions "false"
assert_eq "picker missing: falls back to auto-launch" \
    "$AUTO_LAUNCH" "$(launch_command missing 2>/dev/null)"
warned=$(launch_command missing 2>&1 >/dev/null)
assert_contains "and warns on stderr" "$warned" "Session picker not found"
assert_not_contains "with nothing but the command on stdout" \
    "$(launch_command missing 2>/dev/null)" "not found"
# The fallback is auto-launch, so it keeps the flag as auto-launch does
reset_config
set_config auto_launch_claude "false"
set_config dangerously_skip_permissions "true"
assert_eq "picker missing, permissions skipped: the fallback keeps the flag" \
    "$AUTO_LAUNCH --dangerously-skip-permissions" "$(launch_command missing 2>/dev/null)"
unset warned

# ---------------------------------------------------------------------------
# auto_install_packages
# ---------------------------------------------------------------------------
# Each spec reaches persist-install exactly as configured. The pip ones used to
# be passed unquoted, so each was also a filename pattern, expanded against the
# current directory - /config at the time, which other apps can write.
printf '\n%s\n' "auto_install_packages"

pkg_dir=$(new_tmpdir)
pkg_log="$pkg_dir/persist-install.log"
cat > "$pkg_dir/persist-install" <<EOF
#!/bin/sh
for arg in "\$@"; do printf '%s\n' "\$arg"; done >> "$pkg_log"
echo --- >> "$pkg_log"
EOF
chmod +x "$pkg_dir/persist-install"
printf '%s\n' '{"persistent_apk_packages": ["git", "py3-*"], "persistent_pip_packages": ["requests[socks]", "somepkg==1.*", "black >= 24"]}' \
    > "$pkg_dir/options.json"

# Files a planted spec would match: requests[socks] is a bracket pattern
# matching `requestss`, and somepkg==1.* matched an archive pip then installed.
planted=$(new_tmpdir)
: > "$planted/requestss"
: > "$planted/somepkg==1.0.tar.gz"
: > "$planted/py3-evil"

(cd "$planted" && ADDON_OPTIONS_FILE="$pkg_dir/options.json" PERSIST_INSTALL="$pkg_dir/persist-install" \
    auto_install_packages 2>/dev/null)
expected=$(printf '%s\n' --no-record git 'py3-*' --- --python 'requests[socks]' 'somepkg==1.*' 'black >= 24' ---)
assert_eq "every spec is passed verbatim, never matched against the cwd" "$expected" "$(cat "$pkg_log" 2>/dev/null)"

rm -f "$pkg_log"
printf '%s\n' '{"persistent_apk_packages": [], "persistent_pip_packages": []}' > "$pkg_dir/options.json"
(ADDON_OPTIONS_FILE="$pkg_dir/options.json" PERSIST_INSTALL="$pkg_dir/persist-install" auto_install_packages 2>/dev/null)
assert_status "empty lists install nothing" 1 test -e "$pkg_log"

# An install that fails - offline, say, once pip gives up - warns and lets
# startup carry on to the terminal; it must never abort run.sh.
make_stub "$pkg_dir/persist-install-fails" 1
printf '%s\n' '{"persistent_apk_packages": [], "persistent_pip_packages": ["requests"]}' > "$pkg_dir/options.json"
# Under errexit, as run.sh runs it. The subshell is a plain command, not part
# of a `||` or `if`: bash ignores `set -e` inside any of those, subshells
# included, so a bare failing install there would fall through unnoticed.
(
    set -e
    ADDON_OPTIONS_FILE="$pkg_dir/options.json" PERSIST_INSTALL="$pkg_dir/persist-install-fails" \
        auto_install_packages
    echo "startup continued"
) > "$pkg_dir/out" 2> "$pkg_dir/err"
pkg_status=$?
assert_eq "a failed pip install does not fail startup (errexit on)" "0" "$pkg_status"
assert_contains "startup carries on past it" "$(cat "$pkg_dir/out")" "startup continued"
assert_contains "it is logged as a warning" "$(cat "$pkg_dir/err")" "WARNING: Not every configured Python package installed"

# ---------------------------------------------------------------------------
# export_oauth_token
# ---------------------------------------------------------------------------
printf '\n%s\n' "export_oauth_token"

reset_config
unset CLAUDE_CODE_OAUTH_TOKEN
export_oauth_token 2>/dev/null
assert_eq "unset exports nothing" "" "${CLAUDE_CODE_OAUTH_TOKEN:-}"

reset_config
set_config claude_code_oauth_token "null"
unset CLAUDE_CODE_OAUTH_TOKEN
export_oauth_token 2>/dev/null
assert_eq "the string null exports nothing" "" "${CLAUDE_CODE_OAUTH_TOKEN:-}"

reset_config
set_config claude_code_oauth_token "sk-ant-oat-TESTSECRET"
unset CLAUDE_CODE_OAUTH_TOKEN
export_oauth_token 2>/dev/null
assert_eq "a configured token is exported" "sk-ant-oat-TESTSECRET" "${CLAUDE_CODE_OAUTH_TOKEN:-}"

# The token is a long-lived credential. It must never be written to the add-on
# log, which users routinely paste into support threads.
reset_config
set_config claude_code_oauth_token "sk-ant-oat-TESTSECRET"
unset CLAUDE_CODE_OAUTH_TOKEN
logged=$(export_oauth_token 2>&1)
assert_not_contains "the token never reaches the log" "$logged" "TESTSECRET"
assert_contains "but the log records that one was set" "$logged" "CLAUDE_CODE_OAUTH_TOKEN set"
unset CLAUDE_CODE_OAUTH_TOKEN

# ---------------------------------------------------------------------------
# install_bundled_claude
# ---------------------------------------------------------------------------
printf '\n%s\n' "install_bundled_claude"

bundled_dir=$(new_tmpdir)
export CLAUDE_BUNDLED_BIN="$bundled_dir/claude"
printf 'image-binary\n' > "$CLAUDE_BUNDLED_BIN"

home_dir=$(new_tmpdir)
install_bundled_claude "$home_dir" 2>/dev/null
assert_eq "a fresh home gets a copy of the image's binary" \
    "image-binary" "$(cat "$home_dir/.local/bin/claude" 2>/dev/null)"
assert_eq "the copy is executable" "yes" \
    "$([ -x "$home_dir/.local/bin/claude" ] && echo yes || echo no)"

home_dir=$(new_tmpdir)
mkdir -p "$home_dir/.local/bin" "$home_dir/versions"
printf 'self-updated\n' > "$home_dir/versions/2.9.0"
ln -s "$home_dir/versions/2.9.0" "$home_dir/.local/bin/claude"
install_bundled_claude "$home_dir" 2>/dev/null
assert_eq "a launcher symlinked to a live version is left alone" \
    "self-updated" "$(cat "$home_dir/.local/bin/claude")"

home_dir=$(new_tmpdir)
mkdir -p "$home_dir/.local/bin"
printf 'older-copy\n' > "$home_dir/.local/bin/claude"
install_bundled_claude "$home_dir" 2>/dev/null
assert_eq "an existing copied launcher is not overwritten by the image's" \
    "older-copy" "$(cat "$home_dir/.local/bin/claude")"

# versions/ removed by hand, leaving the launcher dangling. Not reachable
# through a restore - a backup holds both paths or neither - but GNU cp (on
# PATH when coreutils is persisted) fails on such a link, as does the BSD cp
# these tests may run under; BusyBox cp happens to cope.
home_dir=$(new_tmpdir)
mkdir -p "$home_dir/.local/bin"
ln -s "$home_dir/versions/2.9.0" "$home_dir/.local/bin/claude"
(set -e; install_bundled_claude "$home_dir" 2>/dev/null)
assert_eq "a dangling launcher does not abort startup under set -e" "0" "$?"
assert_eq "a dangling launcher is replaced by the image's binary" \
    "image-binary" "$(cat "$home_dir/.local/bin/claude" 2>/dev/null)"
assert_eq "and the replacement is a regular file, not a link" "no" \
    "$([ -L "$home_dir/.local/bin/claude" ] && echo yes || echo no)"

home_dir=$(new_tmpdir)
CLAUDE_BUNDLED_BIN="$bundled_dir/missing" install_bundled_claude "$home_dir" 2>/dev/null
assert_eq "no image binary, nothing installed" "no" \
    "$([ -e "$home_dir/.local/bin/claude" ] && echo yes || echo no)"
unset CLAUDE_BUNDLED_BIN

# ---------------------------------------------------------------------------
# install_shipped_claude_assets
# ---------------------------------------------------------------------------
printf '\n%s\n' "install_shipped_claude_assets"

shipped_dir=$(new_tmpdir)
mkdir -p "$shipped_dir/commands" "$shipped_dir/skills/persistent-package-manager"
printf 'install v2\n' > "$shipped_dir/commands/install.md"
printf 'skill v2\n' > "$shipped_dir/skills/persistent-package-manager/SKILL.md"
export SHIPPED_CLAUDE_DIR="$shipped_dir"

home_dir=$(new_tmpdir)
install_shipped_claude_assets "$home_dir/.claude" 2>/dev/null
assert_eq "a fresh home gets the shipped commands" \
    "install v2" "$(cat "$home_dir/.claude/commands/install.md" 2>/dev/null)"
assert_eq "and the shipped skills" \
    "skill v2" "$(cat "$home_dir/.claude/skills/persistent-package-manager/SKILL.md" 2>/dev/null)"

# The case that never updated before: ~/.claude exists from the first boot,
# holding the login, the user's settings and skills, and older shipped files.
home_dir=$(new_tmpdir)
mkdir -p "$home_dir/.claude/commands" "$home_dir/.claude/skills/persistent-package-manager" \
    "$home_dir/.claude/skills/mine"
printf 'install v1\n' > "$home_dir/.claude/commands/install.md"
printf 'skill v1\n' > "$home_dir/.claude/skills/persistent-package-manager/SKILL.md"
printf 'my command\n' > "$home_dir/.claude/commands/mine.md"
printf 'my skill\n' > "$home_dir/.claude/skills/mine/SKILL.md"
printf '{"token":"t"}\n' > "$home_dir/.claude/.credentials.json"
printf '{"model":"x"}\n' > "$home_dir/.claude/settings.json"
install_shipped_claude_assets "$home_dir/.claude" 2>/dev/null
assert_eq "an existing home gets the current shipped command" \
    "install v2" "$(cat "$home_dir/.claude/commands/install.md")"
assert_eq "and the current shipped skill" \
    "skill v2" "$(cat "$home_dir/.claude/skills/persistent-package-manager/SKILL.md")"
assert_eq "the user's own command is kept" "my command" "$(cat "$home_dir/.claude/commands/mine.md")"
assert_eq "the user's own skill is kept" "my skill" "$(cat "$home_dir/.claude/skills/mine/SKILL.md")"
assert_eq "the login is untouched" '{"token":"t"}' "$(cat "$home_dir/.claude/.credentials.json")"
assert_eq "settings are untouched" '{"model":"x"}' "$(cat "$home_dir/.claude/settings.json")"

home_dir=$(new_tmpdir)
(set -e; SHIPPED_CLAUDE_DIR="$shipped_dir/missing" install_shipped_claude_assets "$home_dir/.claude" 2>/dev/null)
assert_eq "no shipped directory is not an error under set -e" "0" "$?"
assert_eq "and creates nothing" "no" "$([ -e "$home_dir/.claude" ] && echo yes || echo no)"
unset SHIPPED_CLAUDE_DIR

# ---------------------------------------------------------------------------
# export_login_notification
# ---------------------------------------------------------------------------
printf '\n%s\n' "export_login_notification"

reset_config
unset LOGIN_NOTIFICATION
export_login_notification 2>/dev/null
assert_eq "unset defaults to on" "true" "${LOGIN_NOTIFICATION:-}"

reset_config
set_config login_notification "null"
unset LOGIN_NOTIFICATION
export_login_notification 2>/dev/null
assert_eq "the string null stays on" "true" "${LOGIN_NOTIFICATION:-}"

reset_config
set_config login_notification "true"
unset LOGIN_NOTIFICATION
export_login_notification 2>/dev/null
assert_eq "true is exported as true" "true" "${LOGIN_NOTIFICATION:-}"

reset_config
set_config login_notification "false"
unset LOGIN_NOTIFICATION
export_login_notification 2>/dev/null
assert_eq "false is exported as false" "false" "${LOGIN_NOTIFICATION:-}"
logged=$(export_login_notification 2>&1)
assert_contains "turning it off is logged" "$logged" "disabled"
unset LOGIN_NOTIFICATION

# ---------------------------------------------------------------------------
# write_managed_settings
# ---------------------------------------------------------------------------
printf '\n%s\n' "write_managed_settings"

settings_dir=$(new_tmpdir)
export CLAUDE_MANAGED_SETTINGS="$settings_dir/claude-code/managed-settings.json"
deny_rules() { jq -r '.permissions.deny | join(" ")' "$CLAUDE_MANAGED_SETTINGS" 2>/dev/null; }

reset_config
write_managed_settings 2>/dev/null
assert_eq "unset options deny reading and editing all three" \
    "Read(//config/secrets.yaml) Edit(//config/secrets.yaml) Read(//config/.storage/**) Edit(//config/.storage/**) Read(//config/*.db) Edit(//config/*.db) Read(//config/*.db-*) Edit(//config/*.db-*)" \
    "$(deny_rules)"
assert_eq "the file is valid JSON with nothing but permissions.deny" '["permissions"]' \
    "$(jq -c 'keys' "$CLAUDE_MANAGED_SETTINGS" 2>/dev/null)"

reset_config
set_config secrets_yaml_access "read_only"
set_config storage_access "full"
set_config database_access "none"
write_managed_settings 2>/dev/null
assert_eq "read_only denies only editing, full denies nothing, none denies both" \
    "Edit(//config/secrets.yaml) Read(//config/*.db) Edit(//config/*.db) Read(//config/*.db-*) Edit(//config/*.db-*)" \
    "$(deny_rules)"

reset_config
set_config secrets_yaml_access "null"
set_config storage_access "something-else"
set_config database_access "full"
write_managed_settings 2>/dev/null
assert_eq "an unrecognised value fails closed, as none" \
    "Read(//config/secrets.yaml) Edit(//config/secrets.yaml) Read(//config/.storage/**) Edit(//config/.storage/**)" \
    "$(deny_rules)"

# Full on all three must remove a file left by an earlier boot: the
# container's writable layer survives a Supervisor restart.
reset_config
set_config secrets_yaml_access "full"
set_config storage_access "full"
set_config database_access "full"
logged=$(write_managed_settings 2>&1)
assert_eq "full on every path removes the managed settings" "no" \
    "$([ -e "$CLAUDE_MANAGED_SETTINGS" ] && echo yes || echo no)"
assert_contains "and says so in the log" "$logged" "off"
(set -e; write_managed_settings 2>/dev/null)
assert_eq "with nothing to remove, that is not an error under set -e" "0" "$?"
unset CLAUDE_MANAGED_SETTINGS
unset -f deny_rules

# ---------------------------------------------------------------------------
# export_upload_max_mb
# ---------------------------------------------------------------------------
# Passed to the wrapper as read; the wrapper owns the fallback to 25
# (files-upload.js, uploadMaxBytes), so an unreadable value must arrive as
# the empty string, not as a guess.
printf '\n%s\n' "export_upload_max_mb"

reset_config
unset UPLOAD_MAX_MB
export_upload_max_mb 2>/dev/null
assert_eq "unset defaults to 25" "25" "${UPLOAD_MAX_MB:-}"

reset_config
set_config upload_max_mb "100"
export_upload_max_mb 2>/dev/null
assert_eq "a set value is exported" "100" "${UPLOAD_MAX_MB:-}"
assert_eq "and reaches a child process" "100" "$(bash -c 'printf %s "$UPLOAD_MAX_MB"')"

reset_config
set_config upload_max_mb ""
export_upload_max_mb 2>/dev/null
assert_eq "an unreadable value is passed on empty" "set:" "${UPLOAD_MAX_MB+set}:${UPLOAD_MAX_MB:-}"
unset UPLOAD_MAX_MB
reset_config

# The schema is the cap: the Supervisor refuses to save a bigger value, so
# the wrapper never sees one (its own parse of up to 7 digits stays as
# defence). DOCS.md's options table states the same maximum.
assert_eq "config.yaml's schema caps upload_max_mb at 1024 MB" "  upload_max_mb: int(1,1024)?" \
    "$(grep -E '^  upload_max_mb: int' "$REPO_ROOT/claude-terminal/config.yaml")"
# shellcheck disable=SC2016  # the backticks are Markdown, matched literally
assert_contains "DOCS.md states the 1024 MB maximum" \
    "$(grep -E '^\| `upload_max_mb`' "$REPO_ROOT/claude-terminal/DOCS.md")" "1024"

# upload_retention_days likewise: prune_old_files (run.sh) finds files older
# than $((days * 1440)) minutes, and shell arithmetic wraps past 2^63, so an
# unbounded value could come out small or negative and sweep the inbox.
# 36500 days (100 years) is far from that.
assert_eq "config.yaml's schema caps upload_retention_days at 36500 days" "  upload_retention_days: int(0,36500)?" \
    "$(grep -E '^  upload_retention_days: int' "$REPO_ROOT/claude-terminal/config.yaml")"
# shellcheck disable=SC2016  # the backticks are Markdown, matched literally
assert_contains "DOCS.md states the 36500-day maximum" \
    "$(grep -E '^\| `upload_retention_days`' "$REPO_ROOT/claude-terminal/DOCS.md")" "36500"

# ---------------------------------------------------------------------------
# prune_old_files: a retention period too large to count in minutes
# ---------------------------------------------------------------------------
# find is given $((days * 1440)) minutes, and shell arithmetic wraps past 2^63
# without a word. 12810238940076078 days times 1440 is 2^64 + 704, so it came
# out as 704 minutes and swept every file older than half a day.
# 18459554312649627694 is that number plus 2^64: the shell's own parse wraps
# it to the same value, and `[` cannot read it at all. The schema caps
# upload_retention_days, but image_retention_days is int(0,)? and existing
# installs must keep validating, so prune_old_files refuses anything over
# 36500 days itself.
printf '\n%s\n' "prune_old_files: oversized retention"

# A folder holding one file last modified in 2020.
aged_folder() {
    local dir
    dir=$(new_tmpdir)
    touch -t 202001010000 "$dir/old.txt"
    printf '%s\n' "$dir"
}
kept() { [ -e "$1/old.txt" ] && echo yes || echo no; }

for huge in 12810238940076078 18459554312649627694; do
    reset_config
    dir=$(aged_folder)
    set_config image_retention_days "$huge"
    out=$(prune_old_files "$dir" image_retention_days '*' "test files" 2>&1 >/dev/null)
    assert_eq "a ${#huge}-digit retention deletes nothing" "yes" "$(kept "$dir")"
    assert_contains "and says it keeps them all (${#huge} digits)" "$out" "more than 36500 days (${huge}); keeping all test files"
done

reset_config
dir=$(aged_folder)
set_config image_retention_days 36501
out=$(prune_old_files "$dir" image_retention_days '*' "test files" 2>&1 >/dev/null)
assert_contains "36501 days, one past the cap, keeps all too" "$out" "keeping all test files"

reset_config
dir=$(aged_folder)
set_config image_retention_days 36500
out=$(prune_old_files "$dir" image_retention_days '*' "test files" 2>&1 >/dev/null)
assert_not_contains "36500 days, the cap itself, is accepted" "$out" "keeping all"

reset_config
dir=$(aged_folder)
set_config image_retention_days 30
prune_old_files "$dir" image_retention_days '*' "test files" 2>/dev/null
assert_eq "an ordinary retention still prunes" "no" "$(kept "$dir")"

# bashio logs to LOG_FD, never stdout; the stub logs to stderr likewise.
reset_config
set_config image_retention_days 18459554312649627694
assert_eq "the refusal writes nothing to stdout" "" \
    "$(prune_old_files "$(aged_folder)" image_retention_days '*' "test files" 2>/dev/null)"
reset_config

# Under bashio's options, inherit_errexit included: a 20-digit value is not a
# number to `[`, and the guard must neither abort startup nor fall through.
dir=$(aged_folder)
# shellcheck disable=SC2016  # expanded by the inner shell
assert_status "survives bashio's shell options, and still deletes nothing" 0 run_under_bashio '
    shopt -s inherit_errexit 2>/dev/null || true
    bashio::config() { printf "%s\n" 18459554312649627694; }
    . "$REPO_ROOT/claude-terminal/run.sh"
    prune_old_files "$1" image_retention_days "*" "test files"
    [ -e "$1/old.txt" ]
' "$dir"

# shellcheck disable=SC2016  # the backticks are Markdown, matched literally
assert_contains "DOCS.md says a retention over 36500 days keeps everything" \
    "$(grep -E '^\| `image_retention_days`' "$REPO_ROOT/claude-terminal/DOCS.md")" "over 36500"

# ---------------------------------------------------------------------------
# prune_upload_inbox: only an inbox the add-on made
# ---------------------------------------------------------------------------
# /config/uploads is swept by default, and before 2.11.0 it was the user's
# own folder name to use: a folder called uploads that predates the add-on's
# inbox lost every file older than 30 days on the first boot after the
# upgrade, whoever made it (an mtime-preserving copy too). The wrapper now
# writes a marker, .ctp-inbox, into the inbox when it makes it
# (files-upload.js), and only a folder holding that marker as a regular file
# is swept. The marker itself is never deleted, however old.
printf '\n%s\n' "prune_upload_inbox: ownership marker"

# An inbox holding one old file, and (with "marked") an old marker.
inbox_with() {
    local dir
    dir="$(new_tmpdir)/uploads"
    mkdir -p "$dir"
    touch -t 202001010000 "$dir/old.pdf"
    if [ "${1:-}" = "marked" ]; then
        printf 'note\n' >"$dir/.ctp-inbox"
        touch -t 202001010000 "$dir/.ctp-inbox"
    fi
    printf '%s\n' "$dir"
}
there() { [ -e "$1" ] && echo yes || echo no; }

reset_config
set_config upload_retention_days 30
dir=$(inbox_with marked)
out=$(prune_upload_inbox "$dir" 2>&1 >/dev/null)
assert_eq "a marked inbox is swept" "no" "$(there "$dir/old.pdf")"
assert_eq "but never its marker, however old" "yes" "$(there "$dir/.ctp-inbox")"
assert_contains "and the count leaves the marker out" "$out" "removed 1 "

dir=$(inbox_with)
out=$(prune_upload_inbox "$dir" 2>&1 >/dev/null)
assert_eq "an inbox without the marker is untouched" "yes" "$(there "$dir/old.pdf")"
assert_contains "and the log says it is skipped" "$out" "${dir} has no .ctp-inbox marker, so it is not swept"
assert_contains "and how to opt in" "$out" "touch ${dir}/.ctp-inbox"
assert_eq "and creates no marker" "no" "$(there "$dir/.ctp-inbox")"
# Not "the add-on did not make it": a marker the wrapper could not write, or
# one the user deleted to opt out, leaves a folder the add-on did make.
assert_not_contains "and does not guess who made the folder" "$out" "did not make"

# With upload_retention_days 0 nothing would be swept anyway, so there is
# nothing to explain: no line at every start for a choice already made.
set_config upload_retention_days 0
dir=$(inbox_with)
assert_eq "retention 0: an unmarked inbox logs nothing" "" "$(prune_upload_inbox "$dir" 2>&1)"
ln -s "$(inbox_with marked)/.ctp-inbox" "$dir/.ctp-inbox"
assert_eq "retention 0: nor does a symlinked marker" "" "$(prune_upload_inbox "$dir" 2>&1)"
assert_eq "and the files stay" "yes" "$(there "$dir/old.pdf")"
set_config upload_retention_days 30

# A symlink is not the marker: `[ -f ]` follows one, so a link to any regular
# file (another folder's marker, say) would pass for it.
dir=$(inbox_with)
other=$(inbox_with marked)
ln -s "$other/.ctp-inbox" "$dir/.ctp-inbox"
out=$(prune_upload_inbox "$dir" 2>&1 >/dev/null)
assert_eq "a symlinked marker does not count" "yes" "$(there "$dir/old.pdf")"
assert_contains "and the log says why" "$out" "is a symlink"
assert_eq "and the link stays" "yes" "$([ -L "$dir/.ctp-inbox" ] && echo yes || echo no)"

dir=$(inbox_with)
mkdir "$dir/.ctp-inbox"
prune_upload_inbox "$dir" 2>/dev/null
assert_eq "a folder named like the marker does not count" "yes" "$(there "$dir/old.pdf")"

# The skip line is logged, never printed: main reads nothing back from this
# function, but bashio logs to LOG_FD and the stub to stderr likewise.
assert_eq "the skip writes nothing to stdout" "" "$(prune_upload_inbox "$(inbox_with)" 2>/dev/null)"

# image_retention_days shares prune_old_files, which spares the marker only
# when asked: a .ctp-inbox among the pasted images is nothing special.
reset_config
set_config image_retention_days 30
dir=$(inbox_with marked)
prune_old_files "$dir" image_retention_days '*' "test files" 2>/dev/null
assert_eq "prune_old_files spares no name unless told to" "no" "$(there "$dir/.ctp-inbox")"
reset_config

dir=$(inbox_with)
other=$(inbox_with)
ln -s "$other/old.pdf" "$other/link"
# shellcheck disable=SC2016  # expanded by the inner shell
assert_status "every skip survives bashio's shell options" 0 run_under_bashio '
    shopt -s inherit_errexit 2>/dev/null || true
    bashio::config() { printf "%s\n" "${2:-}"; }
    . "$REPO_ROOT/claude-terminal/run.sh"
    prune_upload_inbox "$1"
    ln -s "$2/link" "$1/.ctp-inbox"
    prune_upload_inbox "$1"
    [ -e "$1/old.pdf" ]
' "$dir" "$other"

# The wrapper writes the marker and hides it; run.sh looks for it. One name.
assert_contains "the wrapper writes the marker run.sh looks for" \
    "$(grep -E "^const INBOX_MARKER = " "$REPO_ROOT/claude-terminal/wrapper/files-api.js")" "'.ctp-inbox'"
# shellcheck disable=SC2016  # the backticks are Markdown, matched literally
assert_contains "DOCS.md's upload_retention_days row names the marker" \
    "$(grep -E '^\| `upload_retention_days`' "$REPO_ROOT/claude-terminal/DOCS.md")" ".ctp-inbox"

# ---------------------------------------------------------------------------
# prune_claude_versions
# ---------------------------------------------------------------------------
printf '\n%s\n' "prune_claude_versions"

# Build a versions/ tree. Entries are given oldest-to-newest so that mtime
# ordering (which the function uses to find the newest) is deterministic.
setup_versions() {
    local root="$1"; shift
    local v stamp=1
    export XDG_DATA_HOME="$root/data"
    export HOME="$root/home"
    rm -rf "$XDG_DATA_HOME/claude" "$HOME/.local/bin"
    mkdir -p "$XDG_DATA_HOME/claude/versions" "$HOME/.local/bin"
    for v in "$@"; do
        mkdir -p "$XDG_DATA_HOME/claude/versions/$v"
        touch -t "260101000${stamp}" "$XDG_DATA_HOME/claude/versions/$v"
        stamp=$((stamp + 1))
    done
}

survivors() {
    # shellcheck disable=SC2012  # controlled semver names, no odd characters
    ls -1 "$XDG_DATA_HOME/claude/versions" 2>/dev/null | sort | tr '\n' ' ' | sed 's/ $//'
}

root=$(new_tmpdir)

# A launcher symlinked at an older version: that version AND the newest must
# both survive, so a rollback target is always available.
setup_versions "$root" 2.1.100 2.1.200 2.1.236 2.1.240
ln -sf "$XDG_DATA_HOME/claude/versions/2.1.200" "$HOME/.local/bin/claude"
prune_claude_versions 2>/dev/null
assert_eq "symlinked launcher: active and newest survive" "2.1.200 2.1.240" "$(survivors)"

# Our Dockerfile installs a plain copy rather than a symlink into versions/,
# so readlink resolves to the file itself and matches no entry. Only the
# newest-entry guard applies.
setup_versions "$root" 2.1.100 2.1.200 2.1.240
printf '#!/bin/sh\n' > "$HOME/.local/bin/claude"
chmod +x "$HOME/.local/bin/claude"
prune_claude_versions 2>/dev/null
assert_eq "plain copied launcher: newest survives" "2.1.240" "$(survivors)"

setup_versions "$root" 2.1.100 2.1.240
prune_claude_versions 2>/dev/null
assert_eq "absent launcher: newest survives" "2.1.240" "$(survivors)"

setup_versions "$root" 2.1.240
prune_claude_versions 2>/dev/null
assert_eq "a single version is never pruned" "2.1.240" "$(survivors)"

setup_versions "$root"
assert_status "an empty versions dir succeeds" 0 prune_claude_versions
assert_eq "an empty versions dir stays empty" "" "$(survivors)"

setup_versions "$root" 2.1.240
rm -rf "$XDG_DATA_HOME/claude"
assert_status "a missing versions dir succeeds" 0 prune_claude_versions

# Pruning is idempotent: a second pass over an already-pruned tree changes
# nothing and still succeeds.
setup_versions "$root" 2.1.100 2.1.200 2.1.240
prune_claude_versions 2>/dev/null
first=$(survivors)
prune_claude_versions 2>/dev/null
assert_eq "pruning is idempotent" "$first" "$(survivors)"

# init_environment runs under bashio's errexit. The guard clauses inside the
# prune loop are AND-lists whose test can legitimately fail, and errexit must
# not treat that as fatal.
setup_versions "$root" 2.1.100 2.1.200 2.1.240
ln -sf "$XDG_DATA_HOME/claude/versions/2.1.100" "$HOME/.local/bin/claude"
# shellcheck disable=SC2016  # $REPO_ROOT is expanded by the inner shell
assert_status "survives bashio's shell options" 0 run_under_bashio '
    . "$REPO_ROOT/claude-terminal/run.sh"
    prune_claude_versions
'

# ---------------------------------------------------------------------------
# supervise
# ---------------------------------------------------------------------------
# Keeps the wrapper alive. Nothing else restarts it: config.yaml has no
# watchdog, and ttyd keeps the container "running" without it, so a dead
# wrapper meant a 502 on ingress until someone restarted the add-on by hand.
#
# Every case runs under `set -Eeuo pipefail`, which is what bashio applies in
# production. A restart loop is exactly the code errexit breaks: the supervised
# command failing is the normal case, not the exceptional one.
printf '\n%s\n' "supervise"

sup_dir=$(new_tmpdir)
# Record each back-off delay instead of sleeping through it.
sleep() { printf '%s ' "$1" >> "$sup_dir/delays"; }
runs() { cat "$sup_dir/runs" 2>/dev/null | wc -l | tr -d ' '; }
reset_supervise() { rm -f "$sup_dir/runs" "$sup_dir/delays"; }

exits_ok()   { echo run >> "$sup_dir/runs"; return 0; }
exits_fail() { echo run >> "$sup_dir/runs"; return 7; }
# A pipeline whose first stage fails - the shape of the real wrapper command,
# `node ... | while read ...`. Under pipefail this returns node's status.
pipeline_fail() { echo run >> "$sup_dir/runs"; false | cat; }

reset_supervise
( set -Eeuo pipefail; SUPERVISE_MAX_RUNS=3 supervise test exits_ok ) 2>/dev/null
assert_eq "restarts a command that exits cleanly" "3" "$(runs)"

reset_supervise
( set -Eeuo pipefail; SUPERVISE_MAX_RUNS=3 supervise test exits_fail ) 2>/dev/null
assert_eq "restarts a command that fails, under errexit" "3" "$(runs)"

reset_supervise
( set -Eeuo pipefail; SUPERVISE_MAX_RUNS=3 supervise test pipeline_fail ) 2>/dev/null
assert_eq "restarts a failing pipeline, under pipefail" "3" "$(runs)"

reset_supervise
log=$( ( set -Eeuo pipefail; SUPERVISE_MAX_RUNS=1 supervise Wrapper exits_fail ) 2>&1 >/dev/null)
assert_contains "logs which service exited and with what status" "$log" "Wrapper exited (status 7)"

reset_supervise
( set -Eeuo pipefail; SUPERVISE_MAX_RUNS=7 supervise test exits_fail ) 2>/dev/null
assert_eq "backs off exponentially, capped at 30s" "1 2 4 8 16 30 " "$(cat "$sup_dir/delays")"

# A crash after a long healthy run is not a crash loop; it should come back
# quickly rather than inheriting the back-off of some earlier burst.
reset_supervise
long_on_third() {
    echo run >> "$sup_dir/runs"
    [ "$(runs)" -eq 3 ] && SECONDS=$((SECONDS + 120))
    return 1
}
( set -Eeuo pipefail; SUPERVISE_MAX_RUNS=4 supervise test long_on_third ) 2>/dev/null
assert_eq "resets the back-off after a run that stayed up" "1 2 1 " "$(cat "$sup_dir/delays")"

# ---------------------------------------------------------------------------
# run_wrapper
# ---------------------------------------------------------------------------
# Relays every line the wrapper prints into the add-on log. bashio logs with
# printf '%b', so the escapes in a line were expanded: the wrapper JSON-quotes
# names it logs precisely so that one cannot hold a newline or an ANSI
# sequence, and the relay turned `\n` and `\u001b` back into the real thing.
# A file named in an upload or download refusal could forge log lines. Logged
# through a stub that interprets escapes the same way.
printf '\n%s\n' "run_wrapper"

# The wrapper's output: one line holding JSON escapes, one holding a
# backslash before a letter printf knows (\c ends %b's output outright), a
# percent sign and an octal escape, a trailing backslash, raw control bytes
# (an unquoted err.message can carry a path's ESC as it is), and a tab.
# shellcheck disable=SC2329  # invoked by run_wrapper
node() {
    printf '%s\n' 'Blocked request for "a\nINFO: [Wrapper] forged\u001b[2J\x1b[31m"'
    printf '%s\n' 'Upload saved at C:\cut\there'
    printf '%s\n' '100% done, %s %b \0101'
    printf '%s\n' "ends in a backslash\\"
    printf 'raw\033[2Jesc\001soh\177del\n'
    printf 'col1\tcol2\n'
}
out=$(
    bashio::log.info() { printf 'INFO: %b\n' "$*" >&2; }
    run_wrapper server.js 2>&1
)
assert_eq "each wrapper line is one log line" "6" "$(printf '%s\n' "$out" | wc -l | tr -d ' ')"
assert_contains "escapes in a wrapper line are logged as written" \
    "$out" 'INFO: [Wrapper] Blocked request for "a\nINFO: [Wrapper] forged\u001b[2J\x1b[31m"'
assert_contains "a backslash before a letter is logged as written (\\c)" \
    "$out" 'INFO: [Wrapper] Upload saved at C:\cut\there'
assert_contains "a percent sign and an octal escape are logged as written" \
    "$out" 'INFO: [Wrapper] 100% done, %s %b \0101'
assert_contains "a trailing backslash is logged as written" \
    "$out" "INFO: [Wrapper] ends in a backslash\\"
assert_contains "raw control bytes are logged as ?" \
    "$out" 'INFO: [Wrapper] raw?[2Jesc?soh?del'
assert_contains "a tab is logged as a space" "$out" 'INFO: [Wrapper] col1 col2'
assert_not_contains "no escape byte reaches the log" "$out" "$(printf '\033')"
assert_not_contains "no other control byte reaches the log" "$out" "$(printf '\001')"
unset -f node

# proxy_token reaches the node process, and only it: start_wrapper_service keeps
# it in an unexported variable, because the tmux sessions, ttyd and Claude are
# all started from this shell afterwards and would inherit an export.
# shellcheck disable=SC2329  # invoked by run_wrapper
node() { sh -c 'printf "token=%s\n" "${WRAPPER_PROXY_TOKEN:-}"'; }
wrapper_proxy_token_value=abc123SECRET
out=$(run_wrapper server.js 2>&1)
assert_contains "the node process gets proxy_token" "$out" "token=abc123SECRET"
assert_eq "the shell's own environment does not" "" "$(sh -c 'printf "%s" "${WRAPPER_PROXY_TOKEN:-}"')"
unset wrapper_proxy_token_value
out=$(run_wrapper server.js 2>&1)
assert_contains "unset, node gets an empty one" "$out" "token="
assert_not_contains "and nothing left over" "$out" "abc123"
unset -f node

# ---------------------------------------------------------------------------
# wait_for_http
# ---------------------------------------------------------------------------
# Replaces a `kill -0` on the backgrounded pipeline, which only ever proved the
# `while read` loop was alive - never node - and now that the wrapper runs under
# supervise() would prove nothing at all.
printf '\n%s\n' "wait_for_http"

# Simulated clock: nothing here really waits. sleep advances SECONDS by its
# argument, and each curl stub advances it by however long that attempt "took".
# shellcheck disable=SC2329  # invoked by wait_for_http
sleep() { SECONDS=$((SECONDS + $1)); }

curl_calls="$sup_dir/curl_calls"
curl_ok_on_third() {
    echo call >> "$curl_calls"
    [ "$(wc -l < "$curl_calls" | tr -d ' ')" -ge 3 ]
}

# An endpoint that accepts the connection and never answers: every attempt
# runs until curl's own --max-time (capped at 2s, like the real call), then
# fails with curl's timeout status.
curl_stalls() {
    local limit=2
    while [ $# -gt 0 ]; do
        [ "$1" = "--max-time" ] && limit="$2"
        shift
    done
    [ "$limit" -gt 2 ] && limit=2
    SECONDS=$((SECONDS + limit))
    return 28
}

rm -f "$curl_calls"
# shellcheck disable=SC2329  # invoked by wait_for_http
curl() { curl_ok_on_third; }
assert_status "succeeds once the endpoint answers" 0 wait_for_http http://127.0.0.1:7680/health 5
assert_eq "stops polling once it has answered" "3" "$(wc -l < "$curl_calls" | tr -d ' ')"

# shellcheck disable=SC2329  # invoked by wait_for_http
curl() { return 7; }
assert_status "fails when the endpoint never answers" 1 wait_for_http http://127.0.0.1:7680/health 3

# The argument is a deadline, not an attempt count. Counting attempts let a
# stalled endpoint stretch a 15s startup wait to 45s: 15 x (2s timeout + 1s).
# shellcheck disable=SC2329  # invoked by wait_for_http
curl() { curl_stalls "$@"; }
started=$SECONDS
wait_for_http http://127.0.0.1:7680/health 15
waited=$((SECONDS - started))
assert_status "gives up by its deadline even when every attempt stalls" 0 test "$waited" -le 15

unset -f curl sleep

# ---------------------------------------------------------------------------
# wrapper_port_published
# ---------------------------------------------------------------------------
# Decides WRAPPER_DIRECT_PORT, which opens the wrapper to every peer. Only an
# actual host port may do that; a failed lookup must count as unpublished.
printf '\n%s\n' "wrapper_port_published"

# shellcheck disable=SC2329  # invoked by wrapper_port_published
bashio::app.port() { [ "$1" = 7680 ] && printf '%s' "$APP_PORT_STUB"; }
APP_PORT_STUB=7680
assert_status "a host port counts as published" 0 wrapper_port_published 7680
APP_PORT_STUB=8443
assert_status "a different host port counts as published" 0 wrapper_port_published 7680
APP_PORT_STUB=""
assert_status "no host port is unpublished" 1 wrapper_port_published 7680
APP_PORT_STUB=null
assert_status "a literal null is unpublished" 1 wrapper_port_published 7680

# A Supervisor that cannot be reached must leave the port closed to peers.
# shellcheck disable=SC2329  # invoked by wrapper_port_published
bashio::app.port() { return 1; }
assert_status "a failed lookup is unpublished" 1 wrapper_port_published 7680
unset -f bashio::app.port
unset APP_PORT_STUB

# bashio renamed bashio::addon* to bashio::app*. The old names still
# work, through aliases that log "is deprecated" on every boot, and will go
# away. Comments may name them; code may not.
assert_eq "no script calls a deprecated bashio::addon function" "" \
    "$(grep -nE 'bashio::addons?[.:( ]|bashio::addons?$' "$REPO_ROOT"/claude-terminal/run.sh \
        "$REPO_ROOT"/claude-terminal/scripts/*.sh "$REPO_ROOT"/claude-terminal/scripts/persist-install \
        | grep -vE '^[^:]+:[0-9]+:[[:space:]]*#')"

# ---------------------------------------------------------------------------
# wrapper_proxy_token
# ---------------------------------------------------------------------------
# The header value that admits the user's reverse proxy. It is a credential to
# a root shell: printed for the caller, never logged.
printf '\n%s\n' "wrapper_proxy_token"

reset_config
assert_eq "unset is empty" "" "$(wrapper_proxy_token 2>/dev/null)"

reset_config
set_config proxy_token "null"
assert_eq "the string null is empty" "" "$(wrapper_proxy_token 2>/dev/null)"

long=0123456789abcdef0123456789abcdefTESTSECRET
reset_config
set_config proxy_token "$long"
assert_eq "a set token is printed verbatim" "$long" "$(wrapper_proxy_token 2>/dev/null)"
assert_eq "and a long one logs nothing" "" "$(wrapper_proxy_token 2>&1 >/dev/null)"

reset_config
set_config proxy_token "hunter2SECRET"
logged=$(wrapper_proxy_token 2>&1 >/dev/null)
assert_contains "a short token is warned about" "$logged" "only 13 characters"
assert_not_contains "without logging it" "$logged" "SECRET"
assert_eq "and still used" "hunter2SECRET" "$(wrapper_proxy_token 2>/dev/null)"
unset long logged

# ---------------------------------------------------------------------------
# start_web_terminal
# ---------------------------------------------------------------------------
# ttyd attaches every browser to the tmux session run.sh creates at boot. Once
# that session is gone (its last window closed, kill-server), a plain
# attach-session fails on every connection until the app restarts, so ttyd
# runs new-session -A: attach when the session exists, create it otherwise,
# with the same arguments as the boot-time session.
printf '\n%s\n' "start_web_terminal"

stubs=$(new_tmpdir)
for bin in tmux ttyd; do
    # One line per argument, then ---. tmux has-session fails: no session yet.
    cat > "$stubs/$bin" <<EOF
#!/bin/sh
for arg in "\$@"; do printf '%s\n' "\$arg"; done >> "$stubs/$bin.log"
echo --- >> "$stubs/$bin.log"
[ "\$1" = has-session ] && exit 1
exit 0
EOF
    chmod +x "$stubs/$bin"
done
reset_config
( PATH="$stubs:$PATH"; TERMINAL_PATH=/terminal/path; start_web_terminal ) >/dev/null 2>&1
# The arguments after `new-session` and its first flag, one per line.
session_args() { awk -v want="$1" '/^---$/ { if (hit) exit; n = 0; next }
    { n++; if (n == 1) cmd = $0; else if (n == 2) hit = (cmd == "new-session" && $0 == want); else if (hit) print }' "$2"; }
boot=$(session_args -d "$stubs/tmux.log")
ttyd_cmd=$(sed -n '/^tmux$/,/^---$/p' "$stubs/ttyd.log" | sed '1d;$d')
assert_contains "ttyd runs tmux new-session -A, which recreates a missing session" \
    "$(printf '%s\n' "$ttyd_cmd" | head -2 | tr '\n' ' ')" "new-session -A "
assert_eq "and ttyd's session is the one created at boot, same arguments" \
    "$boot" "$(printf '%s\n' "$ttyd_cmd" | sed '1,2d')"
assert_contains "which name the session, start in the working directory and set the terminal PATH" \
    "$(printf '%s\n' "$boot" | tr '\n' ' ')" "-s claude -x 200 -y 50 -c /config -e PATH=/terminal/path "
# The window bar's new windows run the same launch command, from the session
# environment (wrapper/windows-api.js)
launch=$(printf '%s\n' "$boot" | sed -n 's/^CTP_LAUNCH_COMMAND=//p')
assert_contains "the session environment carries the launch command for new windows" \
    "$launch" "claude"
assert_contains "the same command the first window runs" \
    "$(printf '%s\n' "$boot" | tail -1)" "$launch; exec bash -l"

# A session that already exists is reused, and gets this boot's launch command
# for the windows the bar opens
: > "$stubs/tmux.log"
sed -i.bak '/has-session/d' "$stubs/tmux"
( export PATH="$stubs:/usr/bin:/bin"; setup_tmux_session "the launch" /config ) >/dev/null 2>&1
assert_eq "an existing session gets the launch command set, not a new session" \
    "$(sed -n '/^set-environment$/,/^---$/p' "$stubs/tmux.log" | tr '\n' ' ')" \
    "set-environment -t claude CTP_LAUNCH_COMMAND the launch --- "
assert_eq "and no second session is made" "$(grep -c '^new-session$' "$stubs/tmux.log")" "0"
unset stubs boot ttyd_cmd launch

finish_suite
