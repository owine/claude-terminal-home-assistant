#!/usr/bin/env bash
# Unit tests for claude-terminal/scripts/claude-session-picker.sh - the menu
# every terminal opens into.
#
# The picker guards its main loop with a BASH_SOURCE check, so sourcing it
# here defines the functions without starting the menu. `claude` is replaced
# by a stub that records the argv and IS_SANDBOX it was launched with.

# shellcheck source=tests/lib.sh
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

CURRENT_SUITE="claude-session-picker.sh"

# shellcheck source=claude-terminal/scripts/claude-session-picker.sh
. "$REPO_ROOT/claude-terminal/scripts/claude-session-picker.sh"

# The launch paths pause for effect; the tests have no use for that.
sleep() { :; }
clear() { :; }

fixture=$(new_tmpdir)
record="$fixture/argv"

# A claude that writes each argument on its own line, bracketed so empty and
# space-containing arguments are visible, then IS_SANDBOX's value.
CLAUDE_BIN="$fixture/claude"
cat > "$CLAUDE_BIN" <<'EOF'
#!/bin/sh
out="$CLAUDE_RECORD"
: > "$out"
for a in "$@"; do printf '[%s]\n' "$a" >> "$out"; done
printf 'IS_SANDBOX=%s\n' "${IS_SANDBOX-<unset>}" >> "$out"
EOF
chmod +x "$CLAUDE_BIN"
export CLAUDE_RECORD="$record"

# Feed one line to the custom-command prompt and return what claude received.
custom() {
    rm -f "$record"
    printf '%s\n' "$1" | run_claude_custom >/dev/null 2>&1
    if [ -f "$record" ]; then cat "$record"; else printf '<claude not run>\n'; fi
}

nl=$'\n'
unset CLAUDE_DANGEROUS_MODE IS_SANDBOX
# The menu asks before starting Claude when memory is low (see "memory
# check"); keep the host's own memory out of every other case.
export PICKER_MEMINFO="$fixture/no-meminfo"

# --- custom command: argument parsing --------------------------------------
#
# Background: the line was run as `$CLAUDE_BIN $custom_args` - unquoted word
# splitting. Quotes the user typed reached claude as literal characters, so
# the prompt's own example, -p "hello", sent claude the prompt `"hello"`, and
# any multi-word prompt was split into separate arguments.

printf '\n%s\n' "run_claude_custom: quoting"

assert_eq "a double-quoted prompt arrives as one argument, without quotes" \
    "[-p]${nl}[hello world]${nl}IS_SANDBOX=<unset>" "$(custom '-p "hello world"')"

assert_eq "single quotes work too" \
    "[-p]${nl}[say \"hi\" now]${nl}IS_SANDBOX=<unset>" "$(custom "-p 'say \"hi\" now'")"

assert_eq "a backslash escapes outside quotes" \
    "[-p]${nl}[a b]${nl}IS_SANDBOX=<unset>" "$(custom '-p a\ b')"

assert_eq "backslash-quote inside double quotes is a literal quote" \
    "[-p]${nl}[say \"hi\"]${nl}IS_SANDBOX=<unset>" "$(custom '-p "say \"hi\""')"

assert_eq "an explicitly empty argument is kept" \
    "[--model]${nl}[]${nl}IS_SANDBOX=<unset>" "$(custom '--model ""')"

assert_eq "adjacent quoted and bare text join into one argument" \
    "[--flag=a b]${nl}IS_SANDBOX=<unset>" "$(custom '--flag="a b"')"

assert_eq "runs of blanks separate arguments without adding empty ones" \
    "[-c]${nl}[--verbose]${nl}IS_SANDBOX=<unset>" "$(custom '   -c 	  --verbose  ')"

# --- custom command: nothing is expanded or executed -----------------------
#
# The easy quote-aware parser is `eval "set -- $line"`, which would also run
# command substitutions typed at the prompt. Parsing must never execute.

printf '\n%s\n' "run_claude_custom: no expansion"

marker="$fixture/pwned"
assert_eq "command substitution is passed through literally" \
    "[-p]${nl}[\$(touch $marker)]${nl}IS_SANDBOX=<unset>" "$(custom "-p \"\$(touch $marker)\"")"
assert_eq "and never runs" "absent" "$([ -e "$marker" ] && echo present || echo absent)"

assert_eq "backticks and semicolons stay literal (and do not quote)" \
    "[-p]${nl}[\`touch]${nl}[$marker\`;]${nl}IS_SANDBOX=<unset>" "$(custom "-p \`touch $marker\`;")"
assert_eq "and never run" "absent" "$([ -e "$marker" ] && echo present || echo absent)"

# shellcheck disable=SC2016  # an unexpanded $HOME is exactly what is typed
assert_eq "variables and globs stay literal" \
    "[-p]${nl}[\$HOME]${nl}[*]${nl}IS_SANDBOX=<unset>" "$(custom '-p $HOME *')"

assert_eq "an unterminated quote runs nothing" \
    "<claude not run>" "$(custom '-p "oops')"

# --- custom command: the leading `claude` ----------------------------------
#
# The prompt reads `> claude ` but its own help text says to type
# 'claude --help', which ran `claude claude --help`.

printf '\n%s\n' "run_claude_custom: leading claude"

assert_eq "a typed leading 'claude' is dropped" \
    "[--help]${nl}IS_SANDBOX=<unset>" "$(custom 'claude --help')"

assert_eq "the prompt's own example works as written" \
    "[-p]${nl}[hello]${nl}IS_SANDBOX=<unset>" "$(custom 'claude -p "hello"')"

assert_eq "only a leading 'claude' is dropped, not a later one" \
    "[-p]${nl}[claude]${nl}IS_SANDBOX=<unset>" "$(custom '-p claude')"

assert_eq "'claude' alone starts a default session" \
    "IS_SANDBOX=<unset>" "$(custom 'claude')"

assert_eq "an empty line starts a default session" \
    "IS_SANDBOX=<unset>" "$(custom '')"

# --- dangerous mode reaches claude -----------------------------------------
#
# Background: get_claude_flags exported IS_SANDBOX=1, but every caller ran it
# as $(get_claude_flags) - a subshell - so the export died with it and never
# reached the claude it was for. Claude refuses
# --dangerously-skip-permissions as root without it.

printf '\n%s\n' "dangerous mode"

launch() {
    rm -f "$record"
    "$@" >/dev/null 2>&1
    cat "$record"
}

export CLAUDE_DANGEROUS_MODE=true
assert_eq "new session gets the flag and IS_SANDBOX=1" \
    "[--dangerously-skip-permissions]${nl}IS_SANDBOX=1" "$(launch run_claude_new)"
assert_eq "continue gets both" \
    "[-c]${nl}[--dangerously-skip-permissions]${nl}IS_SANDBOX=1" "$(launch run_claude_continue)"
assert_eq "resume gets both" \
    "[-r]${nl}[--dangerously-skip-permissions]${nl}IS_SANDBOX=1" "$(launch run_claude_resume)"
assert_eq "a custom command gets both" \
    "[-p]${nl}[a b]${nl}[--dangerously-skip-permissions]${nl}IS_SANDBOX=1" "$(custom '-p "a b"')"

# Scoped to the claude command, like the YOLO path: the menu's own
# environment - and the bash shell option 7 execs into - is left alone.
run_claude_new >/dev/null 2>&1
assert_eq "IS_SANDBOX is not left set in the picker afterwards" "<unset>" "${IS_SANDBOX-<unset>}"

unset CLAUDE_DANGEROUS_MODE
assert_eq "without dangerous mode, neither is passed" \
    "IS_SANDBOX=<unset>" "$(launch run_claude_new)"

# --- other windows ------------------------------------------------------------
#
# A second Claude, or a shell, can run in another tmux window, but only
# Ctrl+B keys reach it and a phone has none. The menu lists the other windows
# and w) switches to one. A stand-in tmux answers for window @1 (the picker's
# own) and seven others; a stand-in /proc gives each window its processes.

printf '\n%s\n' "other windows"

win_dir=$(new_tmpdir)
fake_tmux="$win_dir/tmux"
cat > "$fake_tmux" <<'TMUX'
#!/bin/sh
case "$1" in
    display-message) echo '@1' ;;
    list-windows)
        # @id, number, window name, automatic-rename, pane command, pane
        # pid, pane title
        printf '@1\t1\tbash\t1\tbash\t100\t✳ Claude Code\n'
        printf '@4\t2\tbash\t1\tbash\t200\t✳ Claude Code\n'
        printf '@7\t3\tbash\t1\tbash\t300\thomeassistant\n'
        printf '@9\t4\tbuild\t0\tbash\t400\t✳ Build\n'
        printf '@11\t5\tbash\t1\tbash\t500\t⠐ Fix the\tkitchen lights\n'
        printf '@12\t6\t2.1.327\t1\t2.1.327\t600\t✳ Überprüfe die Küchenbeleuchtung\n'
        printf '@13\t7\tbash\t1\tbash\t700\t✳\n'
        printf '@15\t8\tbash\t1\tbash\t800\t✳ Old conversation\n'
        printf '@16\t9\tbash\t1\tbash\t900\tcf20bb75dfe5\n'
        printf '@17\t10\t[tmux]\t1\tbash\t1000\t✳ Copy mode\n'
        printf '@18\t11\tbash\t1\thtop\t1100\thomeassistant\n'
        printf '@19\t12\tbash\t1\tbash\t1200\thomeassistant\n'
        printf '@20\t13\tbash\t0\tbash\t1300\t✳ Global rename off\n'
        ;;
    list-panes)
        # "P", window, pane pid: one pane each, except @19, split, whose
        # Claude runs in its second pane (the first, active, is a shell)
        for w in "@1 100" "@4 200" "@7 300" "@9 400" "@11 500" "@12 600" "@13 700" \
                 "@15 800" "@16 900" "@17 1000" "@18 1100" "@19 1200" "@19 1210" "@20 1300"; do
            printf 'P\t%s\t%s\n' ${w}
        done
        ;;
    select-window) echo "$*" >> "$TMUX_LOG" ;;
esac
TMUX
chmod +x "$fake_tmux"

# Window 1 (@1) is this picker; 2 a picker that started Claude, which is
# named by its version; 3 a plain shell; 4 renamed by hand, running Claude;
# 5 and 6 Claudes with conversation names; 7 a Claude whose title is only the
# mark; 8 a picker back from a Claude, its title left over from it
fake_proc="$win_dir/proc"
for entry in "100 1 bash" "101 100 claude-session-" \
             "200 1 bash" "201 200 claude-session-" "202 201 2.1.327" \
             "300 1 bash" "400 1 bash" "401 400 claude" "500 1 bash" "501 500 claude" \
             "600 1 2.1.327" "700 1 bash" "701 700 claude" "800 1 bash" "801 800 claude-session-" \
             "900 1 bash" "901 900 claude" "1000 1 bash" "1001 1000 claude" "1100 1 bash" \
             "1200 1 bash" "1210 1 bash" "1211 1210 claude" "1300 1 bash" "1301 1300 claude"; do
    read -r pid ppid pname <<<"$entry"
    mkdir -p "$fake_proc/$pid"
    printf 'Name:\t%s\nUmask:\t0022\nState:\tS\nPid:\t%s\nPPid:\t%s\n' "$pname" "$pid" "$ppid" \
        > "$fake_proc/$pid/status"
done
# A process that exits between the glob and the read: its status can't be
# read (a directory stands in), and the processes after it must still count
mkdir -p "$fake_proc/150/status"

export PICKER_TMUX="$fake_tmux" PICKER_PROC="$fake_proc" TMUX_LOG="$win_dir/tmux.log"
export TMUX=/tmp/fake,1,0 TMUX_PANE=%1

windows=$(other_windows)
label_of() { awk -F'\t' -v id="$1" '$1 == id { print $3 "|" $4 }' <<<"$windows"; }

assert_eq "this window is left out" "" "$(label_of @1)"
assert_eq "an untitled Claude, found under a picker by its version, is 'claude'" \
    "claude|claude" "$(label_of @4)"
assert_eq "a plain shell is its command" "bash|" "$(label_of @7)"
assert_eq "a name set by hand is kept" "build|claude" "$(label_of @9)"
assert_eq "a Claude is named by its conversation, mark dropped, tabs as spaces" \
    "Fix the kitchen lights|claude" "$(label_of @11)"
assert_eq "a conversation name keeps a first letter outside A-Z" \
    "Überprüfe die Küchenbeleuchtung|claude" "$(label_of @12)"
assert_eq "a title that is only the mark means no name yet" "claude|claude" "$(label_of @13)"
assert_eq "a picker is 'picker', whatever title a Claude left" "picker|picker" "$(label_of @15)"
assert_eq "a title without the mark (tmux's default, the host name) is not a conversation" \
    "claude|claude" "$(label_of @16)"
assert_eq "tmux's own names are not hand-set: copy mode's [tmux] still shows the conversation" \
    "Copy mode|claude" "$(label_of @17)"
assert_eq "a window running something else is labelled by its command" "htop|" "$(label_of @18)"
assert_eq "a split window runs Claude if any of its panes does" "claude|claude" "$(label_of @19)"
assert_eq "automatic-rename off everywhere is not a hand-set name" \
    "Global rename off|claude" "$(label_of @20)"
assert_eq "windows are listed in tmux's order, with their numbers" \
    "@4:2 @7:3 @9:4 @11:5 @12:6 @13:7 @15:8 @16:9 @17:10 @18:11 @19:12 @20:13" "$(cut -f1,2 <<<"$windows" | tr '\t\n' ': ' | sed 's/ $//')"

assert_eq "outside tmux, no windows" "" "$(TMUX='' other_windows)"
assert_eq "without tmux to ask, no windows" "" "$(PICKER_TMUX="$win_dir/missing" other_windows)"

summary=$(printf '%s\n' "$windows" | describe_windows)
assert_eq "the summary cuts names at 16 characters, not mid-letter, and wraps" \
    "  Other windows: 2 claude, 3 bash, 4 build,${nl}    5 Fix the kitchen…, 6 Überprüfe die K…,${nl}    7 claude, 8 picker, 9 claude,${nl}    10 Copy mode, 11 htop, 12 claude,${nl}    13 Global rename o…" \
    "$summary"

# Characters, counted without a locale: every byte but UTF-8's continuations
widest() {
    local line n max=0
    while IFS= read -r line; do
        n=$(printf '%s' "$line" | LC_ALL=C tr -d '\200-\277' | wc -c | tr -d ' ')
        [ "$n" -le "$max" ] || max=$n
    done
    echo "$max"
}
assert_status "and fits a 45-column phone" 0 [ "$(widest <<<"$summary")" -le 44 ]

menu=$(show_menu)
assert_contains "the menu offers w) when there are other windows" "$menu" "   w) 🔀  Switch to another window"
assert_contains "and lists them" "$menu" "  Other windows: 2 claude, 3 bash"
menu=$(TMUX='' show_menu)
assert_not_contains "but not outside tmux" "$menu" "w) "
assert_not_contains "nor its list" "$menu" "Other windows"

rm -f "$TMUX_LOG"
out=$(switch_window <<<"3" 2>&1)
assert_contains "w) lists the windows by number" "$out" "  5) Fix the kitchen lights"
assert_eq "and switching to window 3 selects its id" "select-window -t @7" "$(cat "$TMUX_LOG" 2>/dev/null)"

rm -f "$TMUX_LOG"
out=$(switch_window <<<"42" 2>&1)
assert_contains "an unknown number says so" "$out" "No window 42"
assert_eq "and selects nothing" "absent" "$([ -e "$TMUX_LOG" ] && echo present || echo absent)"
switch_window <<<"" >/dev/null 2>&1
assert_eq "Enter goes back without selecting" "absent" "$([ -e "$TMUX_LOG" ] && echo present || echo absent)"

unset PICKER_TMUX PICKER_PROC TMUX_LOG TMUX TMUX_PANE

# --- memory check -------------------------------------------------------------
#
# Each Claude takes about 500 MB and the app has no memory limit: below about
# 1 GB free, ask before starting one.

printf '\n%s\n' "memory check"

meminfo="$win_dir/meminfo"
export PICKER_MEMINFO="$meminfo"

printf 'MemTotal:        4000000 kB\nMemAvailable:    3000000 kB\n' > "$meminfo"
out=$(memory_ok </dev/null 2>&1)
assert_status "with plenty free, Claude starts" 0 memory_ok </dev/null
assert_eq "without asking" "" "$out"

printf 'MemTotal:        4000000 kB\nMemAvailable:     600000 kB\n' > "$meminfo"
assert_contains "low memory warns with what is free" "$(memory_ok <<<"n" 2>&1)" \
    "Only 585 MB of memory is free, and${nl}   each Claude uses about 500 MB."
assert_contains "and asks" "$(memory_ok <<<"n" 2>&1)" "Start Claude anyway? [y/N]"
assert_status "answered no, Claude does not start" 1 memory_ok <<<"n"
assert_status "answered with Enter, Claude does not start" 1 memory_ok <<<""
assert_status "answered yes, Claude starts" 0 memory_ok <<<"y"

rm -f "$record"
printf 'YOLO\n1\nn\n' | ALLOW_YOLO_MODE=1 run_claude_yolo >/dev/null 2>&1
assert_eq "YOLO mode asks too, and no means no Claude" "absent" \
    "$([ -e "$record" ] && echo present || echo absent)"
printf 'YOLO\n1\ny\n' | ALLOW_YOLO_MODE=1 run_claude_yolo >/dev/null 2>&1
assert_eq "and yes starts it" "[--dangerously-skip-permissions]${nl}IS_SANDBOX=1" \
    "$(cat "$record" 2>/dev/null)"

printf 'MemTotal:        4000000 kB\n' > "$meminfo"
assert_eq "no MemAvailable line: start without asking" "" "$(memory_ok </dev/null 2>&1)"
rm -f "$meminfo"
assert_eq "unreadable meminfo: start without asking" "" "$(memory_ok </dev/null 2>&1)"
assert_status "and go ahead" 0 memory_ok </dev/null

export PICKER_MEMINFO="$fixture/no-meminfo"

# --- terminal reset ----------------------------------------------------------
#
# Background: a Claude Code that dies in raw mode (crash, OOM, kill -9) left
# icrnl off, so Enter never ended the menu's `read` and the picker looked
# frozen until the page was reloaded (ESJavadex/claude-code-ha #32, #36).

printf '\n%s\n' "reset_terminal"

reset_out=$(reset_terminal </dev/null)
for seq in '\033[<u' '\033[>4;0m' '\033[?2004l' '\033[?1004l' '\033[?9l' '\033[?1000l' \
           '\033[?1002l' '\033[?1003l' '\033[?1006l' '\033[?1049l' '\033[?25h'; do
    expected=$(printf '%b' "$seq")
    assert_contains "emits ${seq#\\033}" "$reset_out" "$expected"
done
# Why the pair, and not ?1049l alone: see the real-tmux cases below.
assert_contains "refreshes the saved cursor (?1049h) straight before ?1049l" \
    "$reset_out" "$(printf '\033[?1049h\033[?1049l')"

# stty only runs against a terminal: under test, stdin is not one, and stty on
# a pipe would only print an error.
stty() { printf 'stty %s\n' "$*" >> "$fixture/stty"; }
rm -f "$fixture/stty"
reset_terminal </dev/null >/dev/null
assert_eq "stty is not run when stdin is not a terminal" "no" \
    "$([ -e "$fixture/stty" ] && echo yes || echo no)"
unset -f stty

banner_out=$(show_banner </dev/null)
assert_eq "show_banner resets the terminal before drawing" \
    "$(printf '\033[<u')" "${banner_out:0:4}"

# Claude's exit is followed by prompts that read input before the next
# show_banner: the return message, and the YOLO error branch's "Press Enter".
# The reset must come before those, not only before the menu.
failing_claude="$fixture/claude-fails"
cat > "$failing_claude" <<'EOF'
#!/bin/sh
exit "${CLAUDE_EXIT:-1}"
EOF
chmod +x "$failing_claude"

reset_terminal() { printf 'RESET\n'; }

saved_bin="$CLAUDE_BIN"
CLAUDE_BIN="$failing_claude"

out=$(CLAUDE_EXIT=3 launch_claude 2>&1; printf 'status=%s\n' "$?")
assert_eq "launch_claude resets after claude and keeps its exit status" \
    "RESET${nl}status=3" "$out"

out=$(printf 'YOLO\n1\n\n' | ALLOW_YOLO_MODE=1 run_claude_yolo 2>&1)
assert_contains "the YOLO error path resets the terminal" "$out" "RESET"
before_prompt=${out%%Press Enter to return to menu*}
assert_contains "and does so before its Press Enter prompt" "$before_prompt" "RESET"

CLAUDE_BIN="$saved_bin"

# --- in a real tmux pane -----------------------------------------------------
#
# What reset_terminal does to a pane is tmux's and the tty driver's business,
# so these cases run the picker in a pane of a private tmux server and look at
# the result from outside. Skipped on a laptop without tmux; in CI (test.yml
# installs tmux) a skip would mean nothing was tested, so there it fails.

printf '\n%s\n' "reset_terminal in a real tmux pane"

if ! command -v tmux >/dev/null 2>&1; then
    if [ -n "${CI:-}" ]; then
        _fail "tmux is required in CI (test.yml installs it)"
    else
        printf '  skip tmux is not installed; run in the add-on image to exercise these cases\n'
    fi
    finish_suite
    exit $?
fi

pane_tmp=$(new_tmpdir)
export TMUX_TMPDIR="$pane_tmp"
unset TMUX

# in_pane <script> - run <script> (bash source) in a fresh 80x30 pane, with
# the picker sourced and its pauses stubbed. $OUT is a directory the script
# and the test share.
in_pane() {
    local script="$pane_tmp/pane.sh"
    {
        printf '. %q\n' "$REPO_ROOT/claude-terminal/scripts/claude-session-picker.sh"
        printf 'sleep() { :; }\nOUT=%q\n' "$pane_tmp"
        printf '%s\n' "$1"
        printf 'command sleep 30\n'
    } > "$script"
    tmux kill-server 2>/dev/null
    rm -f "$pane_tmp"/out.*
    # A fresh socket directory per pane. kill-server returns before the old
    # server has exited, and a new-session on the same socket could reach it
    # while it was still going away: "server exited unexpectedly", no pane,
    # and every capture after it blank (seen three times on CI runners).
    TMUX_TMPDIR=$(new_tmpdir)
    export TMUX_TMPDIR
    if ! tmux -f /dev/null new-session -d -s picker -x 80 -y 30 "bash $script"; then
        _fail "tmux new-session could not start the pane"
    fi
}

# wait_for <file> - up to 5 s
wait_for() {
    local i=0
    while [ ! -e "$1" ] && [ "$i" -lt 50 ]; do
        command sleep 0.1
        i=$((i + 1))
    done
}

# screen_with <text> - capture the pane until it shows <text>, up to 5 s, and
# print the last capture. A marker file written by the pane proves only that
# the pane's script got that far, not that tmux has parsed the output before
# it - on a slow runner the capture could miss the end of it.
screen_with() {
    local i=0 screen
    while :; do
        screen=$(tmux capture-pane -p -t picker 2>/dev/null)
        case "$screen" in *"$1"*) break ;; esac
        [ "$i" -ge 50 ] && break
        command sleep 0.1
        i=$((i + 1))
    done
    printf '%s\n' "$screen"
}

# `stty sane` turns iutf8 off - BusyBox's, GNU's and macOS's alike - and tmux
# had turned it on. Without it the tty driver's erase removes one byte, not
# one character, so Backspace over `é` in the menu's canonical-mode `read`
# left half of it behind: the line read back was \xc3 + what came after.
# shellcheck disable=SC2016  # expanded in the pane
in_pane '
reset_terminal
stty -a > "$OUT/out.stty"
IFS= read -r line
printf "%s" "$line" | od -An -tx1 | tr -d " \n" > "$OUT/out.line"
'
wait_for "$pane_tmp/out.stty"
tmux send-keys -t picker -l 'é'
tmux send-keys -t picker BSpace
tmux send-keys -t picker -l 'a'
tmux send-keys -t picker Enter
wait_for "$pane_tmp/out.line"
assert_eq "reset_terminal leaves iutf8 on" "iutf8" \
    "$(tr ' ' '\n' < "$pane_tmp/out.stty" 2>/dev/null | grep -x -e iutf8 -e -iutf8)"
assert_eq "so Backspace over a multibyte character erases all of it" "61" \
    "$(cat "$pane_tmp/out.line" 2>/dev/null)"

# A program that used the alternate screen during the session - an editor
# opened from Claude Code, a pager - leaves tmux's saved cursor at the row
# where it started. tmux restores that cursor on `?1049l` even when the
# alternate screen is not in use, so reset_terminal jumped the cursor back up
# and "Session ended" overwrote Claude's last lines, in the scrollback too.
# The reset must leave the cursor where Claude left it.
cat > "$pane_tmp/claude" <<'EOF'
#!/bin/sh
printf 'transcript start\n'
printf '\033[?1049h\033[Hin an editor\033[?1049l'
for i in 1 2 3 4 5 6; do printf 'final output %s\n' "$i"; done
EOF
chmod +x "$pane_tmp/claude"
# shellcheck disable=SC2016  # expanded in the pane
in_pane "CLAUDE_BIN=$pane_tmp/claude"'
launch_claude
show_return_message
'
screen=$(screen_with "Session ended")
for i in 1 2 3 4 5 6; do
    assert_contains "Claude's last output survives the exit message (line $i)" \
        "${nl}${screen}${nl}" "${nl}final output $i${nl}"
done
assert_contains "and the exit message follows it" "${screen#*final output 6}" "Session ended"

# The other case ?1049l exists for: Claude killed while it had the alternate
# screen up. Leaving it must still restore the screen and cursor from before.
cat > "$pane_tmp/claude" <<'EOF'
#!/bin/sh
printf 'transcript start\n'
for i in 1 2 3; do printf 'final output %s\n' "$i"; done
printf '\033[?1049h\033[10;10Hfull-screen UI when killed'
EOF
# shellcheck disable=SC2016  # expanded in the pane
in_pane "CLAUDE_BIN=$pane_tmp/claude"'
launch_claude
show_return_message
'
screen=$(screen_with "Session ended")
assert_not_contains "a killed full-screen Claude leaves the alternate screen" "$screen" "full-screen UI"
assert_contains "and the exit message follows the main screen's output directly" \
    "$screen" "final output 3${nl}${nl}────"

tmux kill-server 2>/dev/null

finish_suite
