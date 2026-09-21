---
name: remote-control-session
description: "Use when the user wants to start a new controllable Claude Code session that shows up in the Claude iOS app — trigger phrases like 'starte eine Remote-Sitzung', 'starte eine Remote-Control-Session', 'clauded remote', 'neue steuerbare Session', 'start a remote-control session', 'remote session for <project>'. Also handles continuing an existing session with its history via --resume --fork-session, and handing the new session a first task (e.g. 'beauftrage den Review'). Also runnable manually via /remote-control-session <project-path> <name> [--resume <session-id>]. macOS only."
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
- **Model (optional)** — if the user names one ("mit Opus", "use Sonnet"), pass it through as
  `--model <alias>` on the `exec` line. Omitted: the session takes the user's configured default.
- **First task (optional)** — when the user wants the new session to start on something right
  away ("beauftrage den Review", "let it run the tests"), it becomes the session's opening prompt
  (step 4). Make it self-contained: the new session knows nothing about this one. A prompt that
  begins with `/<skill>` runs that skill.

## 2. Resolve the real `claude` binary path

The `clauded` alias only exists in interactive shells — it will not resolve inside a `.command`
script run via Launch Services. Resolve the real path and use it verbatim in the script:

```bash
command -v claude
```

(typically `~/.local/bin/claude`). Never write the word `clauded` or a bare `claude` into the
script.

## 3. Make sure Claude Code trusts the project folder

A folder Claude Code has never opened shows the **trust dialog** first — in the new terminal window,
where nobody is watching. The session then waits there for ever: no session record, no bridge, and
a first task never starts. Measured on 2026-09-21 (CLI 2.1.278): a launch into an untrusted folder
sat at 0 % CPU with no record after 70 s; the same launch after trusting the folder had its record
after 1 s and its bridge after 3 s.

The list is `~/.claude.json` (the FILE beside the `~/.claude/` folder), key
`projects["<absolute project path>"].hasTrustDialogAccepted`. Check it, and set it when it is
missing — the user naming the folder as the target is the decision to trust it. Running sessions
rewrite `~/.claude.json` all the time, so write it atomically and read it back a few seconds later:

```bash
python3 - "<project-path>" <<'TRUST'
import json, os, sys, tempfile, time
path = os.path.expanduser("~/.claude.json")
target = sys.argv[1]

def trusted():
    with open(path) as f:
        entry = json.load(f).get("projects", {}).get(target) or {}
    return entry.get("hasTrustDialogAccepted") is True

if trusted():
    print("already trusted:", target)
    sys.exit(0)
with open(path) as f:
    config = json.load(f)
config.setdefault("projects", {}).setdefault(target, {})["hasTrustDialogAccepted"] = True
fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".claude.json.trust.")
with os.fdopen(fd, "w") as f:
    json.dump(config, f, indent=2, ensure_ascii=False)
os.chmod(tmp, os.stat(path).st_mode & 0o777)
os.replace(tmp, path)
time.sleep(5)
ok = trusted()
print("trusted now:" if ok else "LOST — a running session rewrote the file; run this again:", target)
sys.exit(0 if ok else 1)
TRUST
```

Exit 1 means a running session wrote over the entry before it stuck: run it again. Say in the
report (step 7) that the folder was newly trusted.

## 4. Write the launcher `.command` file

Do **not** drive Terminal via `osascript`/AppleEvents to open a new window — that triggers
macOS's Automation permission dialog and hangs until it times out (`AppleEvent … -1712`).
Instead, write an executable `.command` file and open it via Launch Services, which needs no TCC
grant:

```bash
mkdir -p /tmp/nxf-remote-launch
cat > "/tmp/nxf-remote-launch/<name>.command" <<'EOF'
#!/bin/zsh
# This window inherited the environment of whoever ran open(1): a Claude Code session. Its
# markers would make the new session that one's CHILD: no transcript, no session record.
unset CLAUDECODE CLAUDE_CODE_CHILD_SESSION CLAUDE_CODE_SESSION_ID CLAUDE_CODE_BRIDGE_SESSION_ID \
  CLAUDE_CODE_MESSAGING_SOCKET CLAUDE_CODE_MESSAGING_TOKEN CLAUDE_CODE_ENTRYPOINT \
  CLAUDE_CODE_EXECPATH CLAUDE_CODE_SESSION_ATTENDED CLAUDE_PID CLAUDE_EFFORT
export CLAUDE_CODE_FORCE_SESSION_PERSISTENCE=1
cd '<project-path>'
exec '<full-claude-path>' --remote-control <name> --dangerously-skip-permissions
EOF
chmod +x "/tmp/nxf-remote-launch/<name>.command"
```

**`<<'EOF'`, quoted.** Nothing in the launcher may be expanded while it is being WRITTEN — least of
all the `$(cat …)` of a first task below, which has to run when the window starts.

**Why the `unset` and the `export` — measured on CLI 2.1.278 (2026-09-21).** Terminal starts the
window through `login -pf`, and `-p` PRESERVES the environment it was handed — which, when this
skill runs, is the environment of the Claude Code session that called `open`. That session's own
markers came along, and the new session took itself for a child of it:

- it said so in its window: *"Transcript saving is off — inherited CLAUDE_CODE_CHILD_SESSION marker
  · restart with CLAUDE_CODE_FORCE_SESSION_PERSISTENCE=1 to keep future transcripts"* — so there
  was no transcript to go back to;
- it wrote no `~/.claude/sessions/<pid>.json` (only its `<pid>.<hex>.key`), so step 6 found nothing
  and reported a healthy, bridged, working session as failed — on every launch;
- `ListAgents` showed it only as `<name> · Remote Control`, never as a local `interactive` peer.

With the markers unset, the same launch had its record after 1 s, its bridge after 3 s and its
transcript after 2 s. With the markers left in place and only
`CLAUDE_CODE_FORCE_SESSION_PERSISTENCE=1` set, record, bridge and transcript were there too. Both
are in the launcher on purpose: the `unset` because those variables carry THIS session's identity
(its session id, its bridge id, its messaging socket and token), which the new session has no
business holding; the `export` so that a marker a later CLI adds, and this list does not know yet,
still cannot switch the transcript off. The `unset` names only per-session markers, never user
configuration such as `CLAUDE_CODE_USE_BEDROCK`.

Substitute the real name, project path, and claude path — no placeholders left in the file. Add
`--model <alias>` to the `exec` line if the user asked for a specific model. For
a resume-with-history session, append `--resume <session-id> --fork-session` to the `exec` line.
`--fork-session` mints a fresh session ID off the transcript, so it can't collide with a
still-idle process running the original session.

**A first task** goes in as the opening prompt — a positional argument after the flags. Write it to
a file beside the launcher and read it on the `exec` line, so no quote, backtick or `$` in the text
has to survive shell quoting:

```bash
cat > "/tmp/nxf-remote-launch/<name>.prompt.md" <<'EOF'
<the self-contained instruction>
EOF
```

```bash
exec '<full-claude-path>' --remote-control <name> --dangerously-skip-permissions "$(cat '/tmp/nxf-remote-launch/<name>.prompt.md')"
```

Measured on 2026-09-21: a `/nxf-workflow:review-pr …` prompt passed this way started working within
~30 s of the launch, with nobody at the window (in a folder that was already trusted —
step 3).

## 5. Launch it

Record the time first (step 6 identifies the new session by it) and print it — step 6 runs in a
separate shell call, where a shell variable from this one no longer exists:

```bash
launch_ms=$(python3 -c 'import time; print(int(time.time()*1000))')
open "/tmp/nxf-remote-launch/<name>.command"
echo "launch_ms=$launch_ms"
```

**Terminal, not Ghostty — although the owner works in Ghostty.** This skill exists so that a
session can be started from the Claude iOS app with nobody at this machine, and Ghostty asks for a
release in a window first. Measured on 2026-09-21 with Ghostty 1.3.1: `open -a Ghostty
<file>.command` asks *"Allow Ghostty to execute "<file>"?"* for EVERY opened file — unconditionally,
with no configuration key and no remembered answer (the only "remember" in the binary belongs to
clipboard access). `open -na Ghostty.app --args -e <file>` is no way around it: the owner saw a
release request during that probe too, and it starts a separate Ghostty instance per session that
stayed running after its window's command had ended, even with `--quit-after-last-window-closed=true`.
Terminal opens a `.command` file without asking anything.

## 6. Verify the bridge — don't assume it worked

The whole point of this skill is the Remote Control link, so confirm it rather than declaring
success once the window opens. Poll `~/.claude/sessions/*.json` for a record with the matching
`cwd` and a `startedAt` at or after `launch_ms` (match on `cwd`, **not** `name` — see the caveat
below). On a clean launch the record arrives within about a second and its `bridgeSessionId` a
couple of seconds later (measured 1 s and 3 s).

**Poll for the BRIDGE, not merely for the record.** The session file is written first and gains
its `bridgeSessionId` a moment later. A loop that returns on the first `cwd` match will report
"not bridged" for a session that bridges a fraction of a second afterwards — observed live on
2026-08-07, where the record arrived without the field and carried it ~5s later. That false
negative is the failure this step exists to prevent, so keep polling until the field appears.
`<launch_ms>` is the number step 5 printed:

```bash
python3 - "<project-path>" <launch_ms> <<'PY'
import glob, json, os, sys, time

cwd, launch_ms = sys.argv[1], int(sys.argv[2])
sessions_dir = os.path.expanduser("~/.claude/sessions")
found = None

for _ in range(30):
    for path in glob.glob(os.path.join(sessions_dir, "*.json")):
        try:
            rec = json.load(open(path))
        except Exception:
            continue
        if rec.get("cwd") == cwd and rec.get("startedAt", 0) >= launch_ms:
            found = rec                      # remember it, but keep waiting
            if rec.get("bridgeSessionId"):   # …for THIS
                print(json.dumps(rec, indent=2))
                sys.exit(0)
    time.sleep(1)

print(json.dumps(found, indent=2) if found else "no session record for this cwd + launch time")
sys.exit(1)
PY
```

Then act on the result:

- **Exit 0** → the Remote Control link is live. Report the requested name (see the caveat below —
  the record's own `name` field is not what the app shows), `sessionId`, `pid`, `bridgeSessionId`.
- **Exit 1 with a record printed** → the process started but never bridged in 30s. Check whether
  it is still alive (`ps -p <pid>`), then look at the window the launcher opened — a
  startup failure (wrong claude path, an auth prompt, a bad `--resume` id) is printed *there* and
  nowhere else. Report what you find; don't claim success.
- **Exit 1 with no record** → find the process before concluding anything:
  `pgrep -f -- "--remote-control <name> "`.
  - **No process** → the launch produced no session at all. Re-read the `.command` file for a
    leftover placeholder or a wrong claude path, and check the window it opened.
  - **A process that carries this session's markers** — list their names (never the values: one is
    a token) with `ps -E -ww -o command= -p <pid> | tr ' ' '\n' | grep -oE '^CLAUDE[A-Z_]*='`. If
    `CLAUDE_CODE_CHILD_SESSION` or `CLAUDE_CODE_SESSION_ID` is among them, the `unset` in the
    launcher did not run: the session is a child — no record, and a transcript only thanks to the
    `export`. Fix the launcher; the running session cannot be repaired from outside.
  - **A process without them, at 0 % CPU** → it is almost certainly waiting at the trust dialog
    (step 3 skipped, or its entry lost) or at another prompt in its window.

**A second view: `ListAgents`.** A cleanly launched session is listed as a local peer,
`<derived-name> [<ref>] · interactive`. One that shows up ONLY as `<name> · Remote Control` is
bridged, but it is a child of the session that launched it (see step 4) — no record, and no
transcript unless the `export` kept it.

**Do not consult `~/.claude/daemon.status.json` or `~/.claude/daemon.log` for this.** Earlier
revisions of this skill did. As of CLI 2.1.224 those are vestigial — the status file does not
exist at all and the log's last line can be weeks old on a machine whose bridge works fine.
Reading them yields a confident "bridge is dead" for a perfectly live session. The session record
is the only authority.

**Reading a record back later:** the files in `~/.claude/sessions/` are named `<pid>.json`, not
`<sessionId>.json`. Globbing (as above) is safe; constructing a path from the session id is not —
it silently `FileNotFoundError`s and reads as "the session vanished".

**Caveat about `name` — do NOT report it as a problem.** On a fresh (non-resumed) launch the
session record's `name` often stays on the auto-derived `<repo>-<n>` form
(`"nameSource":"derived"` — seen again on 2026-09-21 as `nxf-workflow-f0`) rather than the name
passed to `--remote-control`. **This is a local-bookkeeping detail, not a defect, and the user
never sees it:** the iOS app shows the name that was passed, every time — confirmed by the owner on
2026-08-07 against the app itself, after this skill had repeatedly claimed otherwise.

So the session record is authoritative for the *bridge* and useless for the *name*. Match on
`cwd` (as step 6 does), never on `name`. And never tell the user their requested name "didn't
land" or that they should look for the derived one in the app — that warning is wrong and it
fires on every single launch.

## 7. Report

One short summary: the name the user asked for, session ID, PID, bridge status (live / pending /
failed), whether the folder had to be newly trusted (step 3), whether a first task was handed over,
and — if this was a `--resume --fork-session` launch — which prior session ID it was forked from.

Report the requested name plainly; the app will show it. Mention the record's derived `name` only
if the user is debugging the session files themselves — unprompted, it is noise that reads as a
warning.
