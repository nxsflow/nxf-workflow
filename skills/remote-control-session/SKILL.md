---
name: remote-control-session
description: "Use when the user wants to start a new controllable Claude Code session that shows up in the Claude iOS app — trigger phrases like 'starte eine Remote-Sitzung', 'starte eine Remote-Control-Session', 'clauded remote', 'neue steuerbare Session', 'start a remote-control session', 'remote session for <project>'. Also handles continuing an existing session with its history via --resume --fork-session. Also runnable manually via /remote-control-session <project-path> <name> [--resume <session-id>]. macOS only."
---

# Remote Control Session

Starts a new `clauded` session (`claude --dangerously-skip-permissions --remote-control <name>`)
in its own Terminal window, so it appears — and is controllable — in the Claude iOS app under
Remote Control.

**macOS only.** The launch mechanism below is Launch Services (`open` on a `.command` file). On
Linux or elsewhere this skill doesn't apply — that's a documented gap, not silently attempted.

## 1. Collect inputs

- **Project path** — absolute path to the target repo. If the user doesn't name one, use the
  current project root only if that's clearly what they mean; otherwise ask.
- **Session name** — becomes both the `--remote-control <name>` argument and the name shown in
  the iOS app. Ask if not given — an explicit name is far easier to recognize in the app than an
  auto-derived `<repo>-<n>` one.
- **Resume (optional)** — an existing session ID to continue with full history. Only relevant if
  the user says "continue"/"resume"/"fortsetzen" an existing session, or names one directly.

## 2. Resolve the real `claude` binary path

The `clauded` alias only exists in interactive shells — it will not resolve inside a `.command`
script run via Launch Services. Resolve the real path and use it verbatim in the script:

```bash
command -v claude
```

(typically `~/.local/bin/claude`). Never write the word `clauded` or a bare `claude` into the
script.

## 3. Write the launcher `.command` file

Do **not** drive Terminal via `osascript`/AppleEvents to open a new window — that triggers
macOS's Automation permission dialog and hangs until it times out (`AppleEvent … -1712`).
Instead, write an executable `.command` file and open it via Launch Services, which needs no TCC
grant:

```bash
mkdir -p /tmp/nxf-remote-launch
cat > "/tmp/nxf-remote-launch/<name>.command" <<EOF
#!/bin/zsh
cd '<project-path>'
exec '<full-claude-path>' --remote-control <name> --dangerously-skip-permissions
EOF
chmod +x "/tmp/nxf-remote-launch/<name>.command"
```

Substitute the real name, project path, and claude path — no placeholders left in the file. For
a resume-with-history session, append `--resume <session-id> --fork-session` to the `exec` line.
`--fork-session` mints a fresh session ID off the transcript, so it can't collide with a
still-idle process running the original session.

## 4. Launch it

```bash
open "/tmp/nxf-remote-launch/<name>.command"
```

Record the current time first (used to identify the new session in step 5):

```bash
launch_ms=$(python3 -c 'import time; print(int(time.time()*1000))')
```

## 5. Verify the bridge — don't assume it worked

The whole point of this skill is the Remote Control link, so confirm it rather than declaring
success once the window opens. Poll `~/.claude/sessions/*.json` for a record with the matching
`cwd` and a `startedAt` at or after `launch_ms` (match on `cwd`, **not** `name` — see the caveat
below):

```bash
python3 - "<project-path>" "$launch_ms" <<'PY'
import glob, json, os, sys, time

cwd, launch_ms = sys.argv[1], int(sys.argv[2])
sessions_dir = os.path.expanduser("~/.claude/sessions")

for _ in range(15):
    for path in glob.glob(os.path.join(sessions_dir, "*.json")):
        try:
            rec = json.load(open(path))
        except Exception:
            continue
        if rec.get("cwd") == cwd and rec.get("startedAt", 0) >= launch_ms:
            print(json.dumps(rec))
            sys.exit(0)
    time.sleep(1)
sys.exit(1)
PY
```

Then act on the result:

- **Found, `bridgeSessionId` non-null** → the Remote Control link is live; the session will show
  up in the iOS app. Report the session's *actual* `name` (see caveat below), `sessionId`, `pid`,
  `bridgeSessionId`.
- **Found, `bridgeSessionId` null** → the process started but hasn't bridged yet. Check
  `~/.claude/daemon.status.json` (is `supervisorPid` present and recent?) and the tail of
  `~/.claude/daemon.log` for errors; report what you find and don't claim success.
- **Nothing found after ~15s** → the `.command` launch didn't produce a session at all. Re-check
  the written file for a leftover placeholder or wrong claude path, and check the daemon log the
  same way.

**Caveat, confirmed by testing (not just reading `--help`):** for a **fresh** (non-resumed)
launch, the name passed to `--remote-control <name>` does not reliably land in the session
record's `name` field — it can stay on the auto-derived `<repo>-<n>` form
(`"nameSource":"derived"`) even though the bridge itself comes up fine and the CLI arguments were
parsed correctly (no stray text leaks into the first prompt). A `--resume <id> --fork-session`
launch **does** reliably keep the passed name. Don't promise the user their exact requested name
will show up in the app for a fresh session — read back and report whatever `name` actually
landed in the session file.

## 6. Report

One short summary: session name, session ID, PID, bridge status (live / pending / failed), and
— if this was a `--resume --fork-session` launch — which prior session ID it was forked from.
