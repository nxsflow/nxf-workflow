---
name: pm-session-report
description: "Write a concise, complete session summary aimed at a (non-engineer) Product Manager: what was accomplished (closed items), unforeseen problems that came up, explicit recommendations for next steps with a note on whether each already exists as an issue, and how the PM can verify the result. Use at the end of a work session or whenever the user asks for a session summary / hand-off / status report for a PM, manager, or stakeholder — including German phrasings like 'fasse die Session zusammen', 'Bericht für den Product Manager', 'PM-Update', 'Statusbericht', 'Übergabe'. Also runnable manually via /pm-session-report."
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

The report is rendered **into the chat as Markdown** — do not write it to a file unless the
user explicitly asks.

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
> next-step already exist as an issue?" is answered by searching `nxf list` / `nxf ready`,
> not by guessing.

## Step 2: Map Recommendations to Existing Issues

For every "next step" you're about to recommend, check whether it's **already filed**:

```bash
nxf ready                             # available, unblocked work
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

## Step 4: Final Pass

Before sending, self-check:

- **Complete?** Every closed item appears under Work Accomplished; every real follow-up
  appears under Recommended Next Steps with a tracked/not-tracked label.
- **Honest?** Done-but-unpushed or partially-done work is flagged as such, not dressed up as
  finished. If a quality gate failed or a test was skipped, the report says so.
- **PM-readable?** No code, no function names, no jargon a non-engineer would stumble on.
- **Verifiable?** The "How to Verify" section gives steps the PM can actually perform.

Render the report in the chat. Do **not** trigger the session-close / push workflow as part
of this skill — summarizing ≠ shipping. If unpushed work exists and the user wants it
shipped, point them to the workflow in the project's `CLAUDE.md` (or do it only when they ask).
