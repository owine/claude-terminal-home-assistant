#!/bin/bash

# Claude Terminal Menu - Interactive menu for Claude session management
# Provides options for new session, continue, resume, custom commands, and tools
#
# With tmux integration, this menu is the "home base" - when Claude exits,
# user returns here to start a new session or access other tools.

# Claude binary (now in PATH via /root/.local/bin)
CLAUDE_BIN="claude"

# Run claude with the given arguments, adding the dangerous-mode flags when the
# add-on's CLAUDE_DANGEROUS_MODE is enabled.
# In dangerous mode, IS_SANDBOX=1 bypasses Claude CLI's refusal to run
# --dangerously-skip-permissions as root (required in the container). This is
# an undocumented workaround.
# IS_SANDBOX is scoped to the claude command, as in run_claude_yolo(). This
# used to be an `export` inside a function that every caller ran as
# $(get_claude_flags) - a subshell - so it never reached claude at all.
# Returns claude's exit status, after reset_terminal has cleaned up the pane.
launch_claude() {
    local status=0
    if [ "${CLAUDE_DANGEROUS_MODE}" = "true" ]; then
        echo "⚠️  Running in DANGEROUS mode (unrestricted file access)" >&2
        IS_SANDBOX=1 "$CLAUDE_BIN" "$@" --dangerously-skip-permissions || status=$?
    else
        "$CLAUDE_BIN" "$@" || status=$?
    fi
    reset_terminal
    return "$status"
}

# Split a typed command line into words the way a shell would quote them, and
# store them in the PARSED_ARGS array. Returns 1 on an unterminated quote.
#
# Why a hand-rolled parser:
# - Unquoted $line word-splits and globs but ignores quotes, so -p "hello"
#   reached claude as the two-character-longer `"hello"`, and `?` or `*` in a
#   prompt could expand to file names.
# - `eval "set -- $line"` honours quotes but also runs $(...) and backticks:
#   the menu would execute whatever was typed at it.
# - `read -a` is not quote-aware, and xargs' quote handling differs between
#   busybox, GNU and BSD.
# This handles the quoting subset people actually type: blanks separate words;
# '...' is literal; "..." is literal except that \ escapes " \ $ and `; a bare
# \ escapes the next character. Nothing is ever expanded or executed - $VAR,
# $(...), `...`, ~ and globs all reach claude as typed.
parse_command_line() {
    local line="$1" len=${#1} i=0 c next word="" in_word=0 quote=""
    PARSED_ARGS=()
    while [ "$i" -lt "$len" ]; do
        c="${line:i:1}"
        if [ "$quote" = "'" ]; then
            if [ "$c" = "'" ]; then quote=""; else word+="$c"; fi
        elif [ "$quote" = '"' ]; then
            if [ "$c" = '"' ]; then
                quote=""
            elif [ "$c" = "\\" ]; then
                next="${line:i+1:1}"
                case "$next" in
                    '"'|"\\"|'$'|'`')
                        word+="$next"
                        i=$((i + 1))
                        ;;
                    *)
                        word+="$c"
                        ;;
                esac
            else
                word+="$c"
            fi
        else
            case "$c" in
                ' '|$'\t')
                    if [ "$in_word" = 1 ]; then
                        PARSED_ARGS+=("$word")
                        word=""
                        in_word=0
                    fi
                    ;;
                "'"|'"')
                    quote="$c"
                    in_word=1
                    ;;
                "\\")
                    i=$((i + 1))
                    word+="${line:i:1}"
                    in_word=1
                    ;;
                *)
                    word+="$c"
                    in_word=1
                    ;;
            esac
        fi
        i=$((i + 1))
    done
    [ -z "$quote" ] || return 1
    if [ "$in_word" = 1 ]; then
        PARSED_ARGS+=("$word")
    fi
}

# Undo whatever terminal state a dead Claude Code left behind. It runs the pane
# in raw mode with bracketed paste, focus events, extended keys and mouse
# reporting on; a crash, OOM kill or `kill -9` skips its cleanup. With icrnl
# still off, Enter sends a bare CR that `read` never sees as end of line, so
# the menu looks frozen (ESJavadex/claude-code-ha #32, #36).
# Run straight after every claude invocation, before anything reads input -
# the return message and the YOLO error prompt both come before the next
# show_banner - and again in show_banner, which covers the bash shell too.
# The mouse modes are switched off here because the menu does not want the
# mouse - a request from a dead process is stale. tmux stays the authority:
# this is the pane's application speaking, as Claude Code did when it asked.
reset_terminal() {
    if [ -t 0 ]; then
        # `sane` turns iutf8 off (BusyBox, GNU and macOS stty alike), and tmux
        # had it on: without it, Backspace in the menu's `read` erases one
        # byte of a multibyte character instead of the whole character.
        stty sane iutf8 2>/dev/null || stty sane 2>/dev/null || true
    fi
    # Kitty keyboard pop, modifyOtherKeys off, bracketed paste, focus events,
    # mouse tracking (X10, normal, button-event, any-event, SGR encoding),
    # alternate screen; cursor visible.
    #
    # Leaving the alternate screen is `?1049h` then `?1049l`, not `?1049l`
    # alone. tmux restores its saved cursor on `?1049l` even when the
    # alternate screen is off, and that cursor is wherever the last program
    # to enter it (an editor or pager opened during the session) started -
    # so a bare `?1049l` moved the cursor up and the return message
    # overwrote Claude's last lines. `?1049h` refreshes the saved cursor to
    # where it is now, so the `?1049l` after it lands back in place. When
    # Claude died with the alternate screen up, tmux ignores the `?1049h`
    # (already on) and `?1049l` restores the cursor from before, as it should.
    printf '\033[<u\033[>4;0m\033[?2004l\033[?1004l\033[?9l\033[?1000l\033[?1002l\033[?1003l\033[?1006l\033[?1049h\033[?1049l\033[?25h'
}

show_banner() {
    reset_terminal
    clear
    echo "╔════════════════════════════════════════╗"
    echo "║         🤖  Claude Terminal Menu       ║"
    echo "╚════════════════════════════════════════╝"
    echo ""
}

is_yolo_enabled() {
    [ "${ALLOW_YOLO_MODE:-0}" = "1" ]
}

# --- other windows -----------------------------------------------------------
#
# A second Claude, or a shell, can run in another window of the tmux session,
# but only Ctrl+B keys reach it, and a phone has none. So the menu lists the
# other windows and offers w) to switch to one.
#
# The tests stand in for tmux, /proc and /proc/meminfo with PICKER_TMUX,
# PICKER_PROC and PICKER_MEMINFO.

# Text helpers for the awk programs below, counting characters rather than
# bytes in every awk. BusyBox awk (the container's), mawk (Ubuntu CI's) and
# macOS awk count bytes, so a plain substr() could cut a conversation name
# through the middle of an accented letter. In those, a byte from 0x80 to
# 0xBF continues a UTF-8 character: it is not counted, and never cut before.
# shellcheck disable=SC2016  # awk source, not shell
PICKER_AWK_TEXT='
function text_init(   i) {
    if (length("é") == 1) return    # this awk counts characters already
    for (i = 128; i < 192; i++) cont[sprintf("%c", i)] = 1
    bytewise = 1
}
function chars(s,   i, n) {
    if (!bytewise) return length(s)
    n = 0
    for (i = 1; i <= length(s); i++) if (!(substr(s, i, 1) in cont)) n++
    return n
}
# s, or its first n - 1 characters and an ellipsis when it is longer than n
function cut(s, n,   i, k) {
    if (chars(s) <= n) return s
    if (!bytewise) return substr(s, 1, n - 1) "…"
    k = 0
    for (i = 1; i <= length(s); i++)
        if (!(substr(s, i, 1) in cont) && ++k == n) break
    return substr(s, 1, i - 1) "…"
}
'

# Every process: "pid ppid name" (name is the kernel's 15-byte comm).
# cat, not awk over the files: a process that exits between the glob and the
# read would make BusyBox awk stop at its missing file, losing every process
# after it, and with them the labels; cat skips it and goes on. The pid comes
# from the file's own Pid: line.
process_table() {
    cat "${PICKER_PROC:-/proc}"/[0-9]*/status 2>/dev/null |
        awk '/^Name:/ { name = $2 } /^Pid:/ { pid = $2 } /^PPid:/ { print pid, $2, name }'
}

# The other windows of this tmux session, one line each:
# "@id<TAB>number<TAB>label<TAB>kind", kind being claude, picker or empty.
# Nothing outside tmux.
#
# What a window runs is found by walking its processes, not from tmux's
# window name: tmux names a window after the pane's foreground process, which
# for the launch command's `bash -c` is bash. Claude's process is named
# `claude`, or its version (2.1.327); this picker's is claude-session-.
#
# Labels: a Claude by its conversation's name - the pane title it sets,
# "✳ <topic>" (a spinner in place of ✳ while it works), or "Claude Code"
# until the conversation has a name - otherwise `claude`; this picker as
# `picker`; anything else by its command. A title without the mark is not
# Claude's: tmux's default title is the host name, still there while Claude
# starts or waits at its login screen. A name set by hand with Ctrl+B , is
# kept whatever runs: renaming turns the window's automatic-rename off, which
# tells it apart from tmux's own names (a stale one, copy mode's [tmux]). Off
# alone is not enough - ~/.tmux.local.conf can turn it off everywhere - so
# the name must also differ from the pane's command.
#
# A window split into panes is a Claude window if Claude runs in any of its
# panes (list-panes -s, every pane of the session); the title is the active
# pane's.
#
# The wrapper's window bar labels windows the same way (windowLabel in
# claude-terminal/wrapper/windows-api.js): keep the two in step.
other_windows() {
    [ -n "${TMUX:-}" ] || return 0
    local tmux_bin="${PICKER_TMUX:-tmux}" own
    local -a target=()
    [ -z "${TMUX_PANE:-}" ] || target=(-t "$TMUX_PANE")
    own=$("$tmux_bin" display-message -p ${target[@]+"${target[@]}"} '#{window_id}' 2>/dev/null) || own=''
    # One stream: the process table, every pane ("P", window, pane pid), then
    # tmux's windows, told apart by their first field
    {
        process_table
        "$tmux_bin" list-panes -s ${target[@]+"${target[@]}"} -F $'P\t#{window_id}\t#{pane_pid}' 2>/dev/null
        "$tmux_bin" list-windows ${target[@]+"${target[@]}"} \
            -F $'#{window_id}\t#{window_index}\t#{window_name}\t#{automatic-rename}\t#{pane_current_command}\t#{pane_pid}\t#{pane_title}' \
            2>/dev/null
    } | awk -F'\t' -v own="$own" "$PICKER_AWK_TEXT"'
        BEGIN { text_init() }
        /^P\t/ { panes[$2] = panes[$2] " " $3; next }
        !/^@/ { split($0, p, " "); parent[p[1]] = p[2]; name[p[1]] = p[3]; next }
        # The kind of a window: claude if any of its panes runs Claude, else
        # picker if any runs the picker. Its pane_pid when tmux listed no panes
        function window_kind(id, root,   list, n, i, k, found) {
            if (!(id in panes)) return kind(root)
            n = split(panes[id], list, " ")
            found = ""
            for (i = 1; i <= n; i++) {
                k = kind(list[i])
                if (k == "claude") return k
                if (k == "picker") found = k
            }
            return found
        }
        function kind(root,   pid, q, d, n, found) {
            found = ""
            for (pid in parent) {
                q = pid
                for (d = 0; d < 64 && q != "" && q != "0"; d++) {
                    if (q == root) {
                        n = name[pid]
                        if (n == "claude" || n ~ /^[0-9]+\.[0-9]+\.[0-9]+/) return "claude"
                        if (n ~ /^claude-session/) found = "picker"
                        break
                    }
                    q = parent[q]
                }
            }
            return found
        }
        $1 == own { next }
        {
            k = window_kind($1, $6)
            named = ($4 == "0" && $3 != $5)
            label = ($5 != "") ? $5 : $3
            if (!named && k == "picker") label = "picker"
            if (!named && k == "claude") {
                label = "claude"
                # The title is the rest of the line, tabs and all
                title = $0
                for (i = 1; i <= 6; i++) sub(/^[^\t]*\t/, "", title)
                gsub(/\t/, " ", title)
                # Titles Claude sets start with a status mark: a first word of
                # one character that is not a letter or digit. Drop only
                # that, not every leading character outside A-Z and 0-9, so a
                # name that starts with Ü or 日 keeps it. No mark: not a
                # title Claude set.
                mark = title
                sub(/ .*/, "", mark)
                if (mark !~ /[A-Za-z0-9]/ && chars(mark) == 1 && length(title) > length(mark)) {
                    title = substr(title, length(mark) + 1)
                    sub(/^ +/, "", title)
                    if (title != "" && title != "Claude Code") label = cut(title, 80)
                }
            }
            if (named) label = $3
            printf "%s\t%s\t%s\t%s\n", $1, $2, label, k
        }'
}

# "  Other windows: 2 claude, 3 Fix the kitchen…", from other_windows' lines.
# Names are cut at 16 characters (the w) list shows them in full), and the
# line wraps before 45 columns, a phone's width.
describe_windows() {
    awk -F'\t' "$PICKER_AWK_TEXT"'
        BEGIN { text_init(); line = "  Other windows:"; w = chars(line) }
        {
            item = $2 " " cut($3, 16)
            if (NR > 1) {
                line = line ","
                w++
                if (w + 1 + chars(item) > 44) { print line; line = "   "; w = 3 }
            }
            line = line " " item
            w += 1 + chars(item)
        }
        END { if (NR) print line }'
}

switch_window() {
    local windows choice id index label
    windows=$(other_windows)
    if [ -z "$windows" ]; then
        echo "No other windows."
        sleep 1
        return
    fi
    echo ""
    echo "Switch to:"
    while IFS=$'\t' read -r id index label _; do
        echo "  ${index}) ${label}"
    done <<<"$windows"
    printf "Window number (Enter to go back): " >&2
    read -r choice
    choice=$(printf '%s' "$choice" | tr -d '[:space:]')
    [ -n "$choice" ] || return 0
    id=$(awk -F'\t' -v n="$choice" '$2 == n { print $1; exit }' <<<"$windows")
    if [ -n "$id" ]; then
        "${PICKER_TMUX:-tmux}" select-window -t "$id"
    else
        echo "❌ No window ${choice}"
        sleep 1
    fi
}

# --- memory --------------------------------------------------------------------
#
# Below this much free memory, ask before starting another Claude. Each takes
# roughly 450-500 MB, and the app has no memory limit of its own: past what
# is free, the kernel's OOM killer picks something to kill.
LOW_MEMORY_MB=1024
CLAUDE_MEMORY_MB=500

available_memory_mb() {
    awk '/^MemAvailable:/ { printf "%d\n", $2 / 1024 }' "${PICKER_MEMINFO:-/proc/meminfo}" 2>/dev/null
}

# True to go ahead: enough memory, memory that cannot be read, or a yes
memory_ok() {
    local free answer
    free=$(available_memory_mb)
    case "$free" in ''|*[!0-9]*) return 0 ;; esac
    [ "$free" -lt "$LOW_MEMORY_MB" ] || return 0
    echo ""
    # Two lines, so a phone's 45 columns don't break a word
    echo "⚠️  Only ${free} MB of memory is free, and"
    echo "   each Claude uses about ${CLAUDE_MEMORY_MB} MB."
    printf "Start Claude anyway? [y/N] " >&2
    read -r answer
    [[ "$answer" =~ ^[Yy] ]]
}

show_menu() {
    local others
    others=$(other_windows)
    echo "  Choose your session type:"
    echo ""
    echo "   1) 🆕  New session"
    echo "   2) ⏩  Continue (-c)"
    echo "   3) 📋  Resume (-r)"
    echo "   4) ⚙️   Custom command"
    echo "   5) 🔐  Auth helper"
    echo "   6) 🐙  GitHub login"
    echo "   7) 🐚  Bash shell"
    echo "   8) 🔄  Restart"
    # 🔀, not 🪟: 🪟 (Unicode 13) is drawn two cells wide but counted as one
    # by the terminal, so it ran into the text
    if [ -n "$others" ]; then
        echo "   w) 🔀  Switch to another window"
    fi
    if is_yolo_enabled; then
        echo "   ────────────────────────────────────"
        echo "   9) ☢️   YOLO Mode"
    fi
    echo ""
    if [ -n "$others" ]; then
        printf '%s\n' "$others" | describe_windows
        echo ""
    fi
}

get_user_choice() {
    local choice
    local max_choice="8"
    if is_yolo_enabled; then
        max_choice="9"
    fi
    printf "Enter your choice [1-%s] (default: 1): " "$max_choice" >&2
    read -r choice

    if [ -z "$choice" ]; then
        choice="1"
    fi

    choice=$(echo "$choice" | tr -d '[:space:]')
    echo "$choice"
}

# Show a message when returning from Claude
show_return_message() {
    echo ""
    echo "────────────────────────────────────────"
    echo "  Session ended. Returning to menu..."
    echo "────────────────────────────────────────"
    sleep 2
}

# Run Claude and return to picker when done (no exec)
run_claude_new() {
    echo "🚀 Starting new Claude session..."
    sleep 1
    launch_claude
    show_return_message
}

run_claude_continue() {
    echo "⏩ Continuing most recent conversation..."
    sleep 1
    launch_claude -c
    show_return_message
}

run_claude_resume() {
    echo "📋 Opening conversation list for selection..."
    sleep 1
    launch_claude -r
    show_return_message
}

run_claude_custom() {
    local custom_line
    echo ""
    echo "Enter your Claude command (e.g., 'claude --help' or 'claude -p \"hello\"'):"
    echo "Available flags: -c (continue), -r (resume), -p (print), --model,"
    echo "                 --dangerously-skip-permissions, etc."
    if [ "${CLAUDE_DANGEROUS_MODE}" = "true" ]; then
        echo "Note: --dangerously-skip-permissions will be automatically added"
    fi
    echo -n "> claude "
    read -r custom_line

    # IMPORTANT: Do NOT use eval here - it runs $(...) typed at the prompt.
    # See parse_command_line.
    if ! parse_command_line "$custom_line"; then
        echo ""
        echo "❌ Unterminated quote in: $custom_line"
        echo ""
        printf "Press Enter to return to menu..." >&2
        read -r
        return
    fi

    # The prompt already shows `claude`, but its help text says to type
    # 'claude --help' - which used to run `claude claude --help`.
    if [ "${#PARSED_ARGS[@]}" -gt 0 ] && [ "${PARSED_ARGS[0]}" = "claude" ]; then
        PARSED_ARGS=("${PARSED_ARGS[@]:1}")
    fi

    if [ "${#PARSED_ARGS[@]}" -eq 0 ]; then
        echo "No arguments provided. Starting default session..."
        run_claude_new
    else
        printf '🚀 Running: claude'
        printf ' %q' "${PARSED_ARGS[@]}"
        printf '\n'
        sleep 1
        launch_claude "${PARSED_ARGS[@]}"
        show_return_message
    fi
}

run_auth_helper() {
    echo "🔐 Starting Claude authentication helper..."
    sleep 1
    if [ -f "/opt/scripts/claude-auth-helper.sh" ]; then
        /opt/scripts/claude-auth-helper.sh
    else
        echo "❌ Auth helper script not found at /opt/scripts/claude-auth-helper.sh"
        echo ""
        printf "Press Enter to return to menu..." >&2
        read -r
    fi
}

run_github_auth() {
    echo ""
    echo "🐙  GitHub CLI Authentication"
    echo "────────────────────────────────"
    echo ""

    if ! command -v gh &>/dev/null; then
        echo "❌ GitHub CLI (gh) is not installed!"
        echo ""
        printf "Press Enter to return to menu..." >&2
        read -r
        return
    fi

    echo "Checking current authentication status..."
    echo ""
    if gh auth status 2>/dev/null; then
        echo ""
        echo "✅ You are already authenticated!"
        echo ""
        echo "Options:"
        echo "  1) Keep current login"
        echo "  2) Login to a different account"
        echo ""
        printf "Choice [1-2] (default: 1): " >&2
        read -r auth_choice

        if [ "$auth_choice" != "2" ]; then
            echo ""
            printf "Press Enter to return to menu..." >&2
            read -r
            return
        fi
    fi

    echo ""
    echo "Choose authentication method:"
    echo ""
    echo "  1) 🌐 Browser login (if you have browser access)"
    echo "  2) 🔑 Token login (recommended for containers)"
    echo ""
    printf "Choice [1-2] (default: 2): " >&2
    read -r method_choice

    echo ""
    if [ "$method_choice" = "1" ]; then
        echo "Starting browser authentication..."
        gh auth login --web
    else
        echo "To create a personal access token:"
        echo ""
        echo "  1. Go to: https://github.com/settings/tokens"
        echo "  2. Click 'Generate new token (classic)'"
        echo "  3. Select scopes: repo, read:org, workflow"
        echo "  4. Generate and copy the token"
        echo ""
        gh auth login -p https -h github.com
    fi

    echo ""
    echo "Verifying authentication..."
    if gh auth status 2>/dev/null; then
        echo ""
        echo "✅ GitHub authentication successful!"
        echo "   Credentials saved to: $GH_CONFIG_DIR"
        echo "   They will persist across reboots."
    else
        echo ""
        echo "⚠️  Authentication may have failed. Try again or use 'gh auth login' from bash."
    fi

    echo ""
    printf "Press Enter to return to menu..." >&2
    read -r
}

# Clear and restart the session fresh
restart_session() {
    echo "🔄 Clearing session and restarting..."
    sleep 1

    # Clear tmux scrollback buffer if we're in tmux
    if [ -n "$TMUX" ]; then
        tmux clear-history 2>/dev/null || true
    fi

    # Clear the screen
    clear

    # Re-exec this script for a fresh start
    exec "$0"
}

# Drop to bash shell - uses exec to exit the menu permanently
drop_to_bash() {
    echo "🐚 Dropping to bash shell..."
    echo ""
    echo "Tips:"
    echo "  • Run 'menu' to return to this menu"
    echo "  • Run 'claude' to start a new Claude session"
    echo "  • Run 'claude -c' to continue most recent conversation"
    echo "  • Run 'claude -r' to resume from conversation list"
    echo ""
    sleep 1
    # Use exec to replace the menu with bash
    exec bash -l
}

# YOLO Mode - unrestricted Claude session with automatic permission approval.
# Uses command-scoped IS_SANDBOX=1 (not exported) to prevent environment pollution
# and ensure subsequent non-YOLO sessions don't inherit the dangerous flag bypass.
run_claude_yolo() {
    if ! command -v "$CLAUDE_BIN" >/dev/null 2>&1; then
        echo "YOLO Mode: Claude binary not found: $CLAUDE_BIN" >&2
        clear
        echo "❌ Error: Claude binary not found"
        echo ""
        echo "The Claude CLI is not installed or not in your PATH."
        echo "Expected location: $CLAUDE_BIN"
        echo ""
        echo "Try running option 5 (Claude authentication helper) to set up Claude."
        echo ""
        printf "Press Enter to return to menu..." >&2
        read -r
        return
    fi

    clear
    echo "╔════════════════════════════════════════╗"
    echo "║     ☢️   DANGEROUS MODE (YOLO)  ☢️     ║"
    echo "╚════════════════════════════════════════╝"
    echo ""
    if ! is_yolo_enabled; then
        echo "❌ YOLO mode is disabled by default for safety"
        echo ""
        echo "To enable it explicitly, set: ALLOW_YOLO_MODE=1"
        echo "(e.g. in app configuration/environment)"
        echo ""
        printf "Press Enter to return to menu..." >&2
        read -r
        return
    fi

    echo "You are about to launch Claude with --dangerously-skip-permissions"
    echo ""
    echo "⚠️  THIS IS EXTREMELY DANGEROUS! ⚠️"
    echo ""
    echo "Dangerous (YOLO) mode allows Claude to:"
    echo "  • DELETE your Home Assistant configuration"
    echo "  • EXPOSE credentials, API keys, and tokens"
    echo "  • MODIFY or DELETE automations without asking"
    echo "  • EXECUTE destructive system commands"
    echo "  • ACCESS and TRANSMIT sensitive data"
    echo ""
    echo "🚨 ONLY use this in isolated test environments!"
    echo "🚨 NEVER use this on production Home Assistant!"
    echo ""
    printf "Type 'YOLO' to confirm (or anything else to cancel): "
    read -r confirmation

    if [ "$confirmation" != "YOLO" ]; then
        echo ""
        echo "❌ YOLO Mode cancelled. Returning to main menu..."
        sleep 2
        return
    fi

    echo ""
    echo "✅ YOLO Mode confirmed!"
    echo ""
    echo "Select session type for YOLO Mode:"
    echo "  1) 🆕 New session"
    echo "  2) ⏩ Continue most recent conversation"
    echo "  3) 📋 Resume from conversation list"
    echo ""
    printf "Enter your choice [1-3] (default: 1): "
    read -r yolo_choice

    if [ -z "$yolo_choice" ]; then
        yolo_choice=1
    fi

    # Reject invalid input instead of silently defaulting
    if [ "$yolo_choice" != "1" ] && [ "$yolo_choice" != "2" ] && [ "$yolo_choice" != "3" ]; then
        echo "YOLO Mode: Invalid session type choice: '$yolo_choice' (expected 1-3)" >&2
        echo ""
        echo "❌ Invalid choice: '$yolo_choice'"
        echo "   Valid options are 1 (New), 2 (Continue), or 3 (Resume)"
        echo ""
        printf "Press Enter to return to menu..." >&2
        read -r
        return
    fi

    memory_ok || return 0

    # Launch Claude with IS_SANDBOX scoped to the command (not exported globally)
    local yolo_exit_code
    case "$yolo_choice" in
        1)
            echo "🚀 Starting new YOLO session..."
            sleep 1
            IS_SANDBOX=1 $CLAUDE_BIN --dangerously-skip-permissions
            yolo_exit_code=$?
            ;;
        2)
            echo "⏩ Continuing most recent conversation in YOLO mode..."
            sleep 1
            IS_SANDBOX=1 $CLAUDE_BIN -c --dangerously-skip-permissions
            yolo_exit_code=$?
            ;;
        3)
            echo "📋 Opening conversation list for YOLO mode..."
            sleep 1
            IS_SANDBOX=1 $CLAUDE_BIN -r --dangerously-skip-permissions
            yolo_exit_code=$?
            ;;
    esac
    # Before the error branch's `read`, which would otherwise wait on a pane
    # still in raw mode. launch_claude does this for the other paths.
    reset_terminal

    # Handle Claude exit: 0=success, 1-128=errors, >128=signal exits (e.g. 130=Ctrl+C)
    if [ "$yolo_exit_code" -eq 0 ]; then
        show_return_message
    elif [ "$yolo_exit_code" -gt 128 ] 2>/dev/null; then
        # Signal exit (user interrupted with Ctrl+C, etc.)
        show_return_message
    else
        # Error exit (codes 1-128)
        echo "YOLO Mode: Claude exited with error code: $yolo_exit_code" >&2
        echo ""
        echo "❌ Claude exited with an error (exit code: $yolo_exit_code)"
        case "$yolo_exit_code" in
            1)   echo "   Cause: Authentication failure or general error" ;;
            2)   echo "   Cause: Invalid command-line arguments" ;;
            126) echo "   Cause: Permission denied (cannot execute)" ;;
            127) echo "   Cause: Claude binary not found in PATH" ;;
            *)   echo "   Cause: Unknown error - check Claude logs" ;;
        esac
        echo ""
        printf "Press Enter to return to menu..." >&2
        read -r
    fi
}

main() {
    while true; do
        show_banner
        show_menu
        choice=$(get_user_choice)

        case "$choice" in
            1)
                memory_ok && run_claude_new
                ;;
            2)
                memory_ok && run_claude_continue
                ;;
            3)
                memory_ok && run_claude_resume
                ;;
            4)
                memory_ok && run_claude_custom
                ;;
            5)
                run_auth_helper
                ;;
            6)
                run_github_auth
                ;;
            7)
                drop_to_bash
                ;;
            8)
                restart_session
                ;;
            w|W)
                switch_window
                ;;
            9)
                if is_yolo_enabled; then
                    run_claude_yolo
                else
                    echo ""
                    echo "❌ Dangerous mode is disabled (set ALLOW_YOLO_MODE=1 to enable)."
                    echo ""
                    printf "Press Enter to continue..." >&2
                    read -r
                fi
                ;;
            *)
                echo ""
                echo "❌ Invalid choice: '$choice'"
                if is_yolo_enabled; then
                    echo "Please select a number between 1-9"
                else
                    echo "Please select a number between 1-8"
                fi
                echo ""
                printf "Press Enter to continue..." >&2
                read -r
                ;;
        esac
    done
}

# Only start the menu when executed, not when sourced: tests/ sources this
# file to exercise its functions.
if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
    # Handle signals gracefully - prevent accidental exit
    trap 'echo ""; echo "Use option 7 to exit to bash shell."; sleep 2' INT TERM

    main "$@"
fi
