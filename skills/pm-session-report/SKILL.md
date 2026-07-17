---
name: pm-session-report
description: "Use at the end of a work session, or whenever the user asks for a session summary, hand-off, or status report for a PM/manager/stakeholder — e.g. 'fasse die Session zusammen', 'Bericht für den Product Manager', 'PM-Update', 'Statusbericht', 'Übergabe'. Also runnable manually via /pm-session-report. Writes a concise, non-engineer-readable summary (what landed, what went sideways, what's next and whether it's tracked, how to verify) as a dated Markdown file in this repo's .nxf/session-report/ folder, replying with only a two-line pointer — meant to be copied into a coordinator session to plan the next task (see pm-next-task)."
---

# PM Session Report

Produce a single, self-contained report that a **Product Manager — not an engineer** —
can read in two minutes and walk away knowing: what got done, what went sideways, what to
do next (and whether it's already tracked), and how to check the work themselves.

**Audience rule:** write for a PM. No code, no stack traces, no internal jargon. Name the
_feature or bug in user terms_, not the function. If a technical detail matters, translate
it into its product/user impact ("the board stopped hiding child items that had nowhere
else to appear" — not "removed the `!i.parent` filter"). Reference item IDs because the
PM can look those up.

**Length rule:** short and crisp, but _complete_. Every section earns its place; cut
filler, never cut a real outcome, problem, or recommendation. Prefer tight bullets over
paragraphs. If a section is genuinely empty (e.g. no surprises came up), say so in one
line rather than omitting it.

The report is **always written to a Markdown file** in this repo (see Step 4) — it is not
rendered into the chat. This is what makes it a hand-off artifact: the file path is the thing
the user copies into a different (coordinator) session to plan the next task with
`pm-next-task`.

## Step 1: Gather the Ground Truth

Don't write from memory of the conversation alone — corroborate it with `nxf` and `git`.
Run these and read the results before drafting:

```bash
# Closed / updated items this session — the spine of "Work Accomplished"
nxf list --status closed --json       # recently closed items
nxf list --json                       # current open/in-progress for "next steps" cross-check

# Code changes this session
git log --oneline main..HEAD          # commits on this branch
git diff --stat main                  # scope of change (files, churn)
git status                            # uncommitted / unpushed work still in flight
```

Then reconcile against the **conversation**: what was actually attempted, what problems
surfaced, what was decided, and what was explicitly deferred. The conversation supplies the
_why_ and the _surprises_ that git/nxf can't show; nxf/git supply the _what_ and keep you
honest about what truly landed.

> **nexus-flow context:** a closed item is real, verifiable work; an open one with recent
> activity may be in progress. Use `nxf show <id>` for a specific item's detail. This
> project tracks everything in nexus-flow (`nxf`), not TodoWrite/markdown — so "does a
> next-step already exist as an issue?" is answered by searching `nxf list` / `nxf next`,
> not by guessing.

## Step 2: Map Recommendations to Existing Issues

For every "next step" you're about to recommend, check whether it's **already filed**:

```bash
nxf next                              # available, unblocked work
nxf list --json                       # full open set to grep against
```

Label each recommendation exactly one of:

- **Tracked** — already an `nxf` item → cite the id.
- **Not tracked** — no issue exists yet. If it's substantive, **offer to file it** (or, if
  the user's workflow expects it, file it with `nxf create --type issue --title "…"` and cite
  the new id). Don't silently leave real follow-up work untracked.

This mapping is mandatory — the PM needs to know what's already in the backlog versus what
is a new ask.

## Step 3: Assemble the Report

Use this structure. Keep headings; drop a sub-bullet only when truly N/A (say "None this
session" rather than deleting the heading).

```markdown
# Session Report — [date] — [one-line headline of what this session was about]

## TL;DR

One or two sentences a PM can paste into a standup. The single most important outcome.

## Work Accomplished

- **[item id] — [plain-language title]** — what changed and why it matters to users.
- **[item id] — …**
  (Only items that actually landed — closed items, merged/committed work. If something is
  done-but-unpushed, say so explicitly here.)

## Unforeseen Problems & Decisions

- **[What came up]** — the surprise, the impact, and how it was handled (or that it's still
  open). Include scope changes, blockers hit, assumptions that proved wrong, trade-offs
  taken. If none: "No surprises — work went as planned."

## Recommended Next Steps

1. **[Recommendation]** — why it matters / what it unblocks. _(Tracked: `id` | Not tracked — can file on request)_
2. **[Recommendation]** — … _(Tracked: `id` | Not tracked)_
   (Ordered by priority. Each MUST carry its tracked/not-tracked label from Step 2.)

## How to Verify This Work

Concrete, PM-runnable checks — not "read the diff". Prefer observable behavior, and use the
project's own run/test commands (find them in `CLAUDE.md` / `README` — e.g. the run command
for an app, the dev server URL for a web app, or the CLI invocation for a tool):

- **Run it:** [the project's run command] then [the exact click-path / screen / endpoint /
  command that demonstrates the fix or feature].
- **What you should see:** [expected result in plain terms] vs. [the old broken behavior].
- **Automated proof:** which tests cover it (name the suite + the project's test command) and
  that they pass; the PR/branch (`[branch name]`) if review is the check.
- For each closed item, give the _one_ thing the PM can look at to believe it's done.
```

## Step 4: Write the report and reply

Write the assembled report (Step 3's full structure) to a dated Markdown file — do **not**
paste the full report into the chat.

- **Folder (fixed):** `{project_root}/.nxf/session-report/`. This is at the PROJECT ROOT, not
  relative to this skill file — same root as `.nxf/session-handover.md`. Create it if
  missing, and make sure `{project_root}/.nxf/.gitignore` exists with contents `*` (create it
  if missing, in case the SessionStart hook hasn't run yet this session).
- **Filename:** dated, e.g. `` `date +%Y-%m-%d-%H%M%S`.md `` — timestamped so repeated runs
  in the same session never collide.
- **Content:** the full report from Step 3, verbatim.

Before replying, invoke the `pm-work-status` skill to resolve whether this repo has an
active tracked work order (same procedure `review-pr` uses). If one resolves and this
session's closed items (Step 1) belong to it, log a `pm_report` event: status `REPORTED`,
summary the TL;DR, one line. If *every* item belonging to that work order is now closed,
immediately log a second event, `done`, status `DONE`, summary `"All items closed"`. If no
work order resolves (ad hoc report outside nxf tracking), skip logging.

Then reply to the caller with **exactly two lines** — nothing else:

```
<TL;DR — the one-line headline / most important outcome>
Report: <absolute path to the file just written>
```

The user copies that path and pastes it into a central coordinator session to plan the next
task with `pm-next-task`.

## Step 5: Final Pass

Before writing the file, self-check the drafted content:

- **Complete?** Every closed item appears under Work Accomplished; every real follow-up
  appears under Recommended Next Steps with a tracked/not-tracked label.
- **Honest?** Done-but-unpushed or partially-done work is flagged as such, not dressed up as
  finished. If a quality gate failed or a test was skipped, the report says so.
- **PM-readable?** No code, no function names, no jargon a non-engineer would stumble on.
- **Verifiable?** The "How to Verify" section gives steps the PM can actually perform.
- **Two-line reply?** The chat response is exactly the TL;DR line + the `Report: <path>`
  line — the full report lives only in the file.
- **Status logged?** If this repo has an active tracked work order, `pm-work-status` logged
  `pm_report` (and `done`, if fully closed) before the reply was sent.

Do **not** trigger the session-close / push workflow as part of this skill — summarizing ≠
shipping. If unpushed work exists and the user wants it shipped, point them to the workflow
in the project's `CLAUDE.md` (or do it only when they ask).
