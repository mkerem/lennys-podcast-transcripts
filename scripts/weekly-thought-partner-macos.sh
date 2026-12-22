#!/bin/bash

set -euo pipefail
umask 077

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"
OUTPUT_DIR="$REPO_ROOT/.thought-partner"
COMMAND_FILE="$REPO_ROOT/.claude/commands/weekly-thought-partner.md"
CLAUDE_BIN="${CLAUDE_BIN:-$(command -v claude || true)}"
LOG_FILE="$OUTPUT_DIR/runner.log"

notify() {
    /usr/bin/osascript - "$1" <<'APPLESCRIPT' >/dev/null 2>&1 || true
on run argv
    display notification (item 1 of argv) with title "Weekly thought partner"
end run
APPLESCRIPT
}

if [[ -z "$CLAUDE_BIN" || ! -x "$CLAUDE_BIN" ]]; then
    echo "Claude Code CLI not found; install it and rerun the weekly thought partner." >&2
    exit 1
fi

mkdir -p "$OUTPUT_DIR"
chmod 700 "$OUTPUT_DIR"

date_label="$(/bin/date '+%Y-%m-%d-%A')"
output_file="$OUTPUT_DIR/$date_label.md"
temp_file="$(/usr/bin/mktemp "$OUTPUT_DIR/.reflection.XXXXXX")"

on_exit() {
    status=$?
    if [[ -n "${temp_file:-}" && -f "$temp_file" ]]; then
        /bin/rm -f "$temp_file"
    fi
    if (( status != 0 )); then
        notify "A check-in failed. See .thought-partner/runner.log."
    fi
}
trap on_exit EXIT

prompt="$(/usr/bin/awk '
    /^---[[:space:]]*$/ { separators++; next }
    separators >= 2 { print }
' "$COMMAND_FILE")"
prompt="${prompt//\$ARGUMENTS/no specific focus; cover all recent work}"
prompt+=$'\n\nThis is a scheduled check-in. Return only the finished Markdown reflection as text. Do not write or modify files.'

{
    printf '\n[%s] Starting scheduled reflection.\n' "$(/bin/date '+%Y-%m-%d %H:%M:%S')"
    "$CLAUDE_BIN" -p --output-format text --permission-mode dontAsk "$prompt" >"$temp_file"
} >>"$LOG_FILE" 2>&1

if [[ ! -s "$temp_file" ]]; then
    echo "Claude returned an empty reflection." >>"$LOG_FILE"
    exit 1
fi

/bin/mv -f "$temp_file" "$output_file"
temp_file=""
/bin/chmod 600 "$output_file"
notify "Your check-in is ready: $date_label.md"
