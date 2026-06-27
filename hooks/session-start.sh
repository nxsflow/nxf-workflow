#!/bin/sh
# nxf-workflow — SessionStart hook.
#
# Loads the previous session's handover note into the new session's context,
# then consumes it. Claude Code injects a SessionStart hook's stdout into the
# session context, so we simply print the note. A SessionStart hook must never
# fail the session — every path exits 0.
#
# Counterpart: the `session-handover` skill writes the note to
# .nxf/session-handover.md when the user wraps up a session.

project_dir="${CLAUDE_PROJECT_DIR:-$PWD}"
dir="$project_dir/.nxf"
note="$dir/session-handover.md"

# Keep .nxf/ out of version control (handover notes are session-local).
if [ ! -f "$dir/.gitignore" ]; then
    mkdir -p "$dir" 2>/dev/null && printf '*\n' >"$dir/.gitignore" 2>/dev/null
fi

# Nothing to load if the note is missing or blank (whitespace-only).
[ -f "$note" ] || exit 0
if ! grep -q '[^[:space:]]' "$note" 2>/dev/null; then
    exit 0
fi

# Emit the note as session context.
printf '=== SESSION HANDOVER (from previous session) ===\n\n'
cat "$note"
printf '\n=== END HANDOVER — note consumed; write a new one when you wrap up ===\n'

# Consume: blank the file so it is not re-emitted next session.
: >"$note" 2>/dev/null || true

exit 0
