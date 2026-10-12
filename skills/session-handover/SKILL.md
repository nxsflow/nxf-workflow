---
name: session-handover
description: Write a handover note to .nxf/session-handover.md so the NEXT session continues where this one left off. Manual only - run it via /session-handover right before you end a session; a running session gains nothing from it.
disable-model-invocation: true
allowed-tools: Write
---

Write a handover note so the next session can continue cleanly. Use your knowledge of the current session — you were here. Write in first person ("I").

**Path:** `{project_root}/.nxf/session-handover.md` (overwrite). This is at the PROJECT ROOT, NOT relative to this skill file. If the project root is `/Users/foo/myproject`, the file goes to `/Users/foo/myproject/.nxf/session-handover.md`.

This plugin's SessionStart hook loads the note into context at the start of the next session and then clears it — so write it for your future self, not for the user.

Format:

```
# Handover

## State
{What's done, what's not. Files, MRs, decisions. 2-4 lines max.}

## Next
{What to pick up. Priority order. 1-3 items.}

## Context
{Non-obvious gotchas, blockers, preferences from this session. Skip if nothing.}
```

Rules:

- Under 20 lines total
- Specific: file paths, MR numbers, branch names
- Forward-looking — the next session doesn't care about the journey
- If nothing meaningful to hand over, write: "No active work."

Say "Saved." when done — nothing else.
