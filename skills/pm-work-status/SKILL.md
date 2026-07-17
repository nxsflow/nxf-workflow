---
name: pm-work-status
description: "Use automatically, not as a user-facing workflow on its own: right after `gh pr create` / `gh pr merge` or the project's own release process (tag, `gh release create`, `npm publish`, …) in a repo with a tracked work order, when a session starts work on a freshly pasted pm-next-task brief, and whenever review-pr / mitigate-pr-review-findings / pm-session-report need to log or look up a work order's status. Also answers a direct 'what's the status here' for this one repo (for the cross-repo view, see pm-project-status). Appends one JSON snapshot line per phase change to this repo's .nxf/status.jsonl, and resolves which open work order an action belongs to from that log's history."
---

# PM Work Status

A shared utility, not a user-facing workflow on its own. Other nxf-workflow skills — and
your own normal git/gh actions — call into this one to keep `.nxf/status.jsonl` an honest,
append-only history of every tracked work order in **this** repo.

## The log: `.nxf/status.jsonl`

- **Path:** `{project_root}/.nxf/status.jsonl` — project root, not relative to this skill.
  Create the folder if missing, and make sure `{project_root}/.nxf/.gitignore` exists with
  contents `*` (create it if missing — don't assume a SessionStart hook already ran).
- **Format:** append-only JSON Lines. **Never rewrite or edit existing lines** — every
  update is a new line. The "current state" of a work order is always its **most recent**
  line (last write wins per `work_order_id`); the lines before it are history.
- **One line = one full snapshot**, not a diff. Always write every field, even if a value is
  unchanged from the previous line for this id.

Line schema:

```json
{
  "ts": "2026-07-17T14:32:05Z",
  "work_order_id": "8034",
  "event": "intake | pr_created | pr_merged | review_requested | review_completed | mitigated | release | pm_report | done",
  "status": "one short phase word/phrase, e.g. CODING, IN REVIEW, MITIGATING, MERGED, RELEASED, REPORTED, DONE",
  "current_work": "one line, PM-readable: what is being worked on right now",
  "pr": 64,
  "report_path": "/absolute/path/to/.nxf/review/<file>.md",
  "version": "0.26.1",
  "prerelease": false,
  "summary": "one line specific to this event, or null"
}
```

- `work_order_id`: the exact id, or comma-joined ids with no spaces (`"8034,8035"`), as named
  in the task brief right after "Please work through" — this is the correlation key across
  every line for the same piece of work. Keep the identical string on every line for one
  work order.
- `pr`: the GitHub PR number once one exists, else `null`.
- `report_path`: absolute path to a persisted Markdown artifact this event produced, or
  `null` if it didn't produce one. Only `review_completed` writes this today (see below) —
  it's what lets a *later, otherwise unrelated* invocation of `mitigate-pr-review-findings`
  find the review without anyone pasting it.
- `version` / `prerelease`: the released version string and whether it was a pre-release
  (beta/RC — `true`) vs. a stable/latest release (`false`), or both `null` before any
  release. Only `release` writes these (see below).
- Use UTC timestamps (`date -u +%Y-%m-%dT%H:%M:%SZ`).

**Append safely** — don't hand-roll shell quoting for a field that might contain quotes.
Build the line with `python3` (available on macOS/Linux) and redirect:

```bash
python3 -c '
import json, datetime
line = {
    "ts": datetime.datetime.utcnow().strftime("%Y-%m-%dT%H:%M:%SZ"),
    "work_order_id": "8034",
    "event": "pr_created",
    "status": "CODING",
    "current_work": "Building the seam-read cache for issue 0eb1",
    "pr": 100,
    "report_path": None,
    "version": None,
    "prerelease": None,
    "summary": "PR #100 opened: seam-read cache"
}
print(json.dumps(line, ensure_ascii=False))
' >> .nxf/status.jsonl
```

## Resolve the active work order

Most events need to know *which* work order in this repo they belong to. Use this procedure
every time, before writing anything:

1. If `.nxf/status.jsonl` doesn't exist or is empty → no tracked work order yet. For
   `intake`, that's expected (you're about to create the first line). For any other event,
   this action isn't tied to nxf tracking — skip logging and proceed with the calling
   skill's normal behavior; don't force tracking onto untracked work.
2. Otherwise, read every line and keep only the **latest line per `work_order_id`**
   (last-write-wins), e.g.:

   ```bash
   python3 -c '
   import json
   latest = {}
   with open(".nxf/status.jsonl") as f:
       for line in f:
           line = line.strip()
           if not line:
               continue
           rec = json.loads(line)
           latest[rec["work_order_id"]] = rec
   for wid, rec in latest.items():
       print(wid, rec["event"], rec.get("status"), rec.get("pr"))
   '
   ```

3. Drop any whose latest event is `"done"` — that work order is closed out.
4. **Exactly one remains** → that's the active work order; use its id and its latest `pr`.
5. **None remain** → nothing active; treat like step 1 (skip logging, don't invent one).
6. **More than one remains** → ask the user which work order this action is for (name each
   by id + its latest `current_work` line so they can tell them apart).

To find "the last PR created/merged" or "the last PR reviewed" for a work order, don't just
take the single latest line — scan **all** of that id's lines in order and take the most
recent `pr` value from a `pr_created`/`pr_merged` event (for "last shipped PR"), and
separately the most recent `pr` value from a `review_requested`/`review_completed` event
(for "last PR that had a review"). Comparing the two tells you whether the current PR has
already been reviewed or is new since the last review.

## Find the latest review report for a work order

Used by `mitigate-pr-review-findings` when the user asks it to act without pasting a
report. After resolving the active work order (above):

1. Read every line for that `work_order_id`, filter to `event == "review_completed"`, and
   take the one with the latest `ts`. If there is none, there is no completed review on file
   yet — say so and stop (suggest running `review-pr` first, or pasting a report).
2. Check what happened *since* that line: look at the single overall-latest line for the id
   (from "Resolve the active work order" step 2, before dropping anything).
   - If it's still that same `review_completed` line (nothing newer) → this is the review to
     mitigate. Return its `report_path`.
   - If something newer exists with event `mitigated` (or later: `pr_merged`, `pm_report`,
     `done`) → this review was already mitigated. Report the `summary` of that later event
     and ask whether the user wants to re-open it anyway (e.g. because a fresh review just
     landed that hasn't been logged yet) rather than silently redoing the work.
3. Read the file at `report_path` (absolute path, safe to `Read` directly) and hand its
   content to the caller as if it had been pasted.

## Recording an event

In every case: resolve the active work order first (or establish the new id, for intake),
then append exactly one line via the safe-append pattern above, then return to the calling
context — this skill never talks to the user directly except to ask a disambiguation
question from step 6 above, or to answer a direct status query.

- **intake** — a fresh session was just handed a task brief (recognizable by the
  `pm-next-task` skeleton: "Please work through `<id(s)>` — …", "Pull the context yourself
  with `nxf show <id>`…"). Extract the id(s) → `work_order_id`. Run `nxf show <id>` for each
  (the brief deliberately didn't repeat ticket content — pull it yourself) before writing
  the line, so `current_work` is grounded in the real ticket, not just the brief's one-liner.
  `status: "CODING"`, `pr: null`, `summary: null`.

- **pr_created** — you just ran `gh pr create` (or equivalent) for the active work order.
  `status: "CODING"`, `pr: <new PR number>`, `summary: "PR #<n> opened: <title>"`.

- **pr_merged** — you just ran `gh pr merge` (or equivalent), or confirmed the PR shows
  merged. `status: "MERGED"`, `pr: <merged PR number>`, `summary: "PR #<n> merged"`.

- **review_requested** — `review-pr` is starting, for a resolved active work order. Set
  `pr` to the target PR (the last one created/merged per the lookup above — that's *what*
  gets reviewed even if it isn't merged yet). `status: "IN REVIEW"`,
  `summary: "Review requested for PR #<n>"`.

- **review_completed** — `review-pr` just finished and has **written its full report to a
  Markdown file** (`{project_root}/.nxf/review/<dated file>.md` — same create-folder /
  create-`.gitignore`-if-missing convention as every other `.nxf` subfolder). `pr` stays the
  PR just reviewed. `report_path`: the absolute path to that file — **required**, this is
  what makes the review findable later without anyone pasting them. `status: "MITIGATING"`
  if there are actionable findings, else `"READY TO MERGE"`. `summary`: one line — the
  grades and the standout issue, e.g.
  `"Code B+ / Tests B / Integrity A- — 2 High findings (auth check, missing test)"`.

- **mitigated** — `mitigate-pr-review-findings` just finished working the findings. `pr`
  stays the same, `report_path: null` (the review file it read stays as-is; this event
  doesn't produce a new artifact). `status: "READY TO MERGE"`. `summary`: one line — what
  got fixed vs. declined, e.g. `"Fixed 4/5 findings; 1 declined (out of scope, filed as
  ab12.0099)"`.

- **release** — you just ran the project's own release process (however this repo does it —
  a version bump + tag, `gh release create`, `npm publish`, `cargo release`, … check
  `CLAUDE.md`/`AGENTS.md` if unsure) and it succeeded, for the active work order. `version`:
  the exact released version string (e.g. `"0.26.1"`), **required**. `prerelease`: `true` for
  a beta/RC/pre-release, `false` for a stable/latest release — **required**, don't guess;
  read it off the actual release (a git tag suffix, the `--prerelease` flag you passed, the
  registry's dist-tag). `status: "RELEASED"`. `summary`: one line, e.g.
  `"Released v0.26.1 (stable)"` or `"Released v0.27.0-beta.1 (prerelease)"`.

- **pm_report** — `pm-session-report` just filed its report and this work order's items were
  part of it. `status: "REPORTED"`. `summary`: the report's TL;DR, one line. If every item
  belonging to this work order is now closed, immediately append a second line with
  `event: "done"`, `status: "DONE"`, `summary: "All items closed"` right after.

## Answering a direct status query

If asked about the status of *this* repo (not the cross-repo view — that's
`pm-project-status`), resolve latest-per-id (step 2 above, without dropping `done` ones this
time) and render a short table or bullet list: id, current phase (`status`), PR, the latest
released version + channel if any `release` event exists for that id, one-line summary of
the most recent event. Keep it to what fits in a glance — this mirrors a row of the user's
status table, not a full history dump.
