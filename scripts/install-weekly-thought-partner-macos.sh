#!/bin/bash

set -euo pipefail

if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "This installer must be run on macOS." >&2
    exit 1
fi

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"
RUNNER="$SCRIPT_DIR/weekly-thought-partner-macos.sh"
CLAUDE_BIN="${CLAUDE_BIN:-$(command -v claude || true)}"
AGENT_DIR="$HOME/Library/LaunchAgents"
PLIST="$AGENT_DIR/com.lennys.weekly-thought-partner.plist"
OUTPUT_DIR="$REPO_ROOT/.thought-partner"

if [[ -z "$CLAUDE_BIN" || ! -x "$CLAUDE_BIN" ]]; then
    echo "Claude Code CLI was not found on PATH. Install it before setting up the schedule." >&2
    exit 1
fi

mkdir -p "$AGENT_DIR" "$OUTPUT_DIR"
chmod 700 "$OUTPUT_DIR"

python3 - "$PLIST" "$REPO_ROOT" "$RUNNER" "$CLAUDE_BIN" "$OUTPUT_DIR" <<'PYTHON'
import os
import plistlib
import sys

plist_path, repo_root, runner, claude_bin, output_dir = sys.argv[1:]
label = "com.lennys.weekly-thought-partner"
path = os.pathsep.join(
    [os.path.dirname(claude_bin), "/opt/homebrew/bin", "/usr/local/bin",
     "/usr/bin", "/bin", "/usr/sbin", "/sbin"]
)
settings = {
    "Label": label,
    "ProgramArguments": ["/bin/bash", runner],
    "WorkingDirectory": repo_root,
    "EnvironmentVariables": {"CLAUDE_BIN": claude_bin, "PATH": path},
    "StartCalendarInterval": [
        {"Weekday": 1, "Hour": 9, "Minute": 0},
        {"Weekday": 5, "Hour": 15, "Minute": 0},
    ],
    "StandardOutPath": os.path.join(output_dir, "launchd.log"),
    "StandardErrorPath": os.path.join(output_dir, "launchd.log"),
}
with open(plist_path, "wb") as file:
    plistlib.dump(settings, file)
os.chmod(plist_path, 0o600)
PYTHON

launchctl bootout "gui/$(id -u)" "$PLIST" >/dev/null 2>&1 || true
launchctl bootstrap "gui/$(id -u)" "$PLIST"

echo "Installed. Check-ins will run Monday at 9:00 and Friday at 15:00 in your Mac's local time."
echo "Reflections and logs are stored in the ignored .thought-partner/ folder."
