---
name: pm-next-task
description: "Use when the user asks what to do next, which item to pick up, or wants the next task planned / a brief produced for a developer — e.g. 'what's next', 'plan the next task', 'was machen wir als Nächstes', 'nächster Auftrag'. Typically run from a central coordinator session juggling several repos. Also runnable manually via /pm-next-task <path-to-session-report.md>. Reads the last pm-session-report to find which repo the work belongs to, reads THAT repo's own nexus-flow board (never this session's own), and writes a self-contained task-brief document as a dated Markdown file into the target repo's .nxf/next-task/ folder — what was last achieved, the task, and why this one over the alternatives — replying with only a two-line pointer to it."
---

# PM → Next Task

You are the scoping co-pilot. Turn the **last session's PM report** plus the **current
board** into one well-scoped task for a _fresh_ coding assistant, written up as a
self-contained brief the target repo's next session can pick up and act on directly.

You **plan**, you do not implement. The deliverable is a task-brief **file** the user points
a developer session at, who starts with zero conversation context and reads the whole thing —
not a snippet to paste. It should read like a short hand-off memo: what happened last, what
to do now, and why this and not something else.

**Output language:** match the language of the PM report and the user. Don't default to one
language — mirror whatever they used.

## Input: the PM report

The PM report (produced by `pm-session-report`) is the starting point — it carries the
_takeaway_ of the last run and its recommended next steps. It is always a file under
`<some-repo>/.nxf/session-report/`, never pasted chat text.

- If a report **path** was passed as args or appears in the conversation, read it with the
  Read tool.
- If raw report text was pasted instead of a path (legacy/manual case), use it for the
  takeaway — but you will need to ask for the target repo explicitly (see next section), since
  there is no path to derive it from.
- If no report is available at all, reconstruct a one-line _takeaway_ from the most recently
  closed items and the conversation — don't block on it. Target-repo resolution below still
  applies.

Treat the report's recommendations as a **strong prior**, not a command: the board is ground
truth and may have shifted since.

## Resolve the target repo

The brief must land in the repo the chosen task actually belongs to — **never** in this
session's own project directory. This skill is typically run from a central coordinator
session that plans work across several repos, so "here" is almost always the wrong place.

- **Derive it from the report's path.** A session report always lives at
  `<repo-root>/.nxf/session-report/<file>.md`, so `<repo-root>` is the report path with
  `/.nxf/session-report/<file>.md` stripped off. Use that as the target repo root.
- **If it can't be derived** (no report path available — raw pasted text or no report at
  all), ask the user for the absolute path to the target repo before writing anything. Don't
  guess and don't default to the current directory.

## Step 1: Read the board ground truth

Don't plan from the report alone. Query the board with nexus-flow — but **`nxf` discovers
its workspace (`.nxs/`) by walking up from the current directory**, so run every `nxf`
command below with the **target repo root resolved above** as the working directory, not
this session's own. This session may itself be sitting in a completely different repo (e.g.
a central coordinator checked out at one project while the report — and the board it must
read — belongs to another); never assume "here" is right. Wrap each call:

```bash
(cd "<target-repo-root>" && nxf next --json)
```

- `nxf next` — ready items ranked by the active `next` policy; the top is the priority signal.
- `nxf blocked` — items with an open blocker or in a cycle.
- `nxf list --json` — all items, to grep against.
- `nxf show <id>` — a candidate's detail (dependencies, notes); for a container item, use
  `nxf list` to enumerate the items whose parent is that id (its children).

Each `nxf` workspace is local to its own repo — there is no cross-repo dependency graph.
Blockers, priorities, and ranking are computed purely within the target repo's own board.
If the chosen work genuinely depends on something in a _different_ repo, that dependency
will not show up as an `nxf` blocker at all (nexus-flow can't see across repos) — you'd only
learn about it from the PM report's prose or the item's own notes/description, so read those
for cross-repo mentions and flag any you find in the brief.

Establish before choosing:

- The **top of the ranked ready list** (`nxf next`) — the
  priority signal.
- Each candidate's **priority**, **type** (a container item — a `project`, labelled _epic_
  under the issue-tracker plugin — vs. a leaf `task`/issue), and whether it's **blocked**.
- For an epic candidate: its **children** and how they cluster (which form a clean first
  slice, what's deferred) — via `nxf show <id>` plus `nxf list` for the children.

## Step 2: Choose the next task

Pick the single most sensible next task, weighing: the PM report's recommendations, the
ranked order, priority, what's unblocked, and what a fresh assistant can finish cleanly.

**Hard rules:**

- **Never pick a blocked item.** If the obvious next item is blocked, surface its blocker
  instead and pick the best unblocked alternative.
- **Grouping is allowed for non-epics.** Bundle several small items into one task only when
  they form a genuine unit — same area, shared context, naturally done in one sitting. State
  the grouping rationale in one line; don't bundle unrelated work to look productive.
- **Epics are never grouped** — not with other items, not with another epic. A task built
  on an epic is exactly one of:
  - **the whole epic**, when it's small and coherent enough to land in one pass, or
  - **one sensible slice of it** — a cluster of its children that hangs together (e.g. a
    foundational first track), naming the child ids in the slice and what is deliberately
    left out.
- Try to group tasks without violating the above rules.

Note, for use in the brief (Step 4), **why this item and not the next-best alternative(s)**
— e.g. it's ranked higher, it's unblocked while the runner-up isn't, it's a smaller slice
that unblocks more downstream work. This is required even when the choice was obvious enough
that you didn't ask the user (Step 3) — the brief still needs to tell the developer why this
and not something else on the board.

## Step 3: Ask only on a genuine fork

If the next task is obvious, **don't ask** — recommend it and proceed.

Use `AskUserQuestion` only when the choice is genuinely the user's: two (or more) equally
defensible next tasks, or which slice to carve from an epic. Offer 2–4 concrete options, the
recommended one first (label it "(recommended)"), each with a one-line trade-off. Then build
the brief around the chosen option.

However, lean towards deciding it by yourself by diving deeper on the forks available.

## Step 4: Write the brief

Write the full brief to a dated Markdown file in the **target repo** resolved above — do
**not** render it into the chat.

- **Folder (fixed):** `<target-repo-root>/.nxf/next-task/`. Create it if missing, and make
  sure `<target-repo-root>/.nxf/.gitignore` exists with contents `*` (create it if missing —
  don't assume the target repo's own SessionStart hook already did this; that hook only runs
  in _its own_ sessions, not from this coordinator session).
- **Filename:** dated, e.g. `` `date +%Y-%m-%d-%H%M%S`.md `` — timestamped so repeated runs
  never collide.
- **Content:** the exact shape of <brief> below — a self-contained document, not a summary.
  The whole file is what the developer session reads, in order — it doubles as their
  onboarding: what happened, what to do, why this and not something else, how to work it.

<brief>
```markdown
# Next Task — <date>

## Last session
<Takeaway from the last run — 1–2 sentences drawn from the PM report.>

## Task
Work through <id(s)> — <one-sentence summary of the task>.

Pull the context yourself with `nxf show <id>` for each item (description, design,
acceptance criteria) — deliberately not repeated here, you're starting fresh and will pull
it anyway.

## Why this task
<Why this one, specifically — ties to the PM report's recommendation, the ready order,
priority, that it's unblocked, what it unlocks. Then, explicitly, why not the next-best
alternative(s) from Step 2/3 — name what else was on the board and the one-line reason it
lost out (blocked, lower priority, bigger, less ready). If the user picked via
AskUserQuestion, this is just their stated trade-off.>

## Scope & approach
<Only if it adds something beyond "Task" above — omit this section entirely otherwise:>
- <if a group: why these items together + order | if an epic slice: which slice, which
  child ids, what is NOT included>

## Expectations
- Meet each item's acceptance criteria and keep its status up to date (`nxf claim`/`nxf close`).
- Quality gates green (build, lint, tests) and verify the behavior in the real app.
- Follow the project's rules.
```
</brief>

**Rules for the content:**

- **Name the concrete item ids** and summarize the task in **one sentence** under `## Task`.
- **Do not repeat item content or the project rules** — tell the developer to fetch it
  themselves (`nxf show <id>`).
- If the task groups items: list every id under `## Task` and give the grouping/order
  rationale under `## Scope & approach`.
- If the task is an epic or epic slice: state "whole epic" or name the **child ids in the
  slice** and what's **out of scope** — no copied descriptions.
- `## Why this task` is not optional — a brief that only names the task without saying why
  it beat the alternatives forces the developer to re-derive a decision you already made.
- Keep every section tight — a brief, not a spec. The detail lives in the items.

Then register the target repo in this coordinator session's own tracked-repos registry, so
`pm-project-status` can later find it: append one line to
`{this session's project root}/.nxf/status.jsonl`'s sibling registry,
`{this session's project root}/.nxf/tracked-repos.jsonl` (create the folder/`.gitignore` the
same way, if missing):

```bash
python3 -c '
import json, datetime
print(json.dumps({
    "ts": datetime.datetime.utcnow().strftime("%Y-%m-%dT%H:%M:%SZ"),
    "repo": "<absolute target-repo-root>"
}))
' >> .nxf/tracked-repos.jsonl
```

Always append — don't check for an existing entry first; the registry is append-only and
`pm-project-status` dedups on read.

## Step 5: Reflect the report on the coordinator board

Whenever you processed a PM session report, don't stop at scoping the next task: also keep the
**product-line epics on the coordinator board** current, so that board keeps reflecting what the
products can actually do. This one step runs on **this coordinator session's own board** — the
repo this skill is being run from, the same root as the tracked-repos registry above (today
`/Users/ckoch/Development/nxsflow/nxsflow-orchestrator`, ticket prefix `47jy`) — **not** the
target repo the brief was written to.

Be clear about why this is manual: **there are no cross-repo dependencies in the tracker.** A
coordinator-board item cannot point at a product-board ticket and be told when it moves, so
carrying the report over by hand is a deliberate workaround, not a nice solution. Keep it to
notes and it stays harmless.

1. **Find the product-line epic of the repo the report came from.** Run `nxf list --json` on the
   coordinator board and pick the `epic` (P4) whose **title names that repo's product** — match
   on the name, not on the directory string (the repo `manufakt-io` reads "manufakt.io" in the
   title). Never guess. There is one per product and further ones are still being added, so **if
   none matches this repo, skip the rest of this step** and mention it in the reply (Step 6).
2. **Read its feature-set children.** The children carry `belongs_to: <epic-id>` in
   `nxf list --json`; they are `feature` items phrased as sentences a user would understand
   ("I can …"). Read each child's **description** (`nxf show <id>`) — that is where the **product
   board's ticket ids** belonging to that feature set are listed.
3. **Match the report against them.** For every item the report reports as closed or moved
   forward, work out which feature set it belongs to, via those ids.
4. **Record the outcome as a note** — `nxf note add <id> -`, body from stdin. Put it on the
   feature set concerned; if the report touches several, put one note on the product-line epic
   instead. **Never change a description and never create new children** — a note is the only
   write this step makes.
5. **Record new themes too.** If the report surfaces something that matches no ticket on the
   product board at all, note that as well — on the closest feature set, or on the product-line
   epic if it fits none of them.
6. **Never close a feature set yourself.** If the report would fully satisfy one, say so in the
   note and mention it in the reply (Step 6). A feature set is done once a human can use the
   thing; calling that is the owner's decision.

**Two constraints that have already gone wrong:**

- **One Bash call per target repo — never a `cd` chain across repos.** A `cd` at the start of a
  compound command applies to the *whole* chain, so a write meant for the coordinator board lands
  in the target repo's `.nxs`, or the other way round. Give every coordinator-board write its own
  call, separate from anything touching the target repo:

  ```bash
  (cd "<coordinator-repo-root>" && nxf note add <id> -) <<'EOF'
  <note body>
  EOF
  ```

- **The product-line epic never gets a blocker and never a defer date.** Parenthood is gating in
  the tracker: a blocked parent pulls every one of its children out of the ready lists and hides
  the whole product view. Nothing in this step ever sets one.

## Step 6: Reply to the caller

After writing the file, reply to the caller with **exactly two lines** — nothing else:

```
<One sentence: chosen item id(s) + one-sentence summary of the task>
Brief: <absolute path to the file just written>
```

If Step 5 left something to flag — no product-line epic exists for this repo, or a feature set
now looks fully satisfied — append it to the **first** line as a short trailing clause
(`… — note: <flag>`). It never gets a line of its own: the reply is two lines, always.

The user copies that path and pastes it into a fresh session opened in the target repo, to
hand the work off. That fresh session's first action on the brief is its own `intake` event
in the target repo's status log — see the `pm-work-status` skill.

## Final pass

Before writing the file, self-check:

- **One task, well-scoped?** Not a backlog dump. Either ≤ a few cohesive non-epic items,
  one epic, or one epic slice — never an epic mixed with anything.
- **Unblocked?** The chosen work has no open blockers.
- **No repetition?** The brief names ids and summarizes in a sentence; it doesn't paste
  item bodies or CLAUDE.md.
- **Self-contained?** The document stands on its own for someone with zero context — last
  session, task, and rationale are all there, nothing assumes they saw this conversation.
- **Says why, not just what?** `## Why this task` names the alternative(s) considered and
  why they lost out, not just a restatement of why the chosen one is fine.
- **Right repo?** The target repo root was derived from the report path (or explicitly asked
  for) — not defaulted to this session's own directory — and every `nxf` command in Step 1
  ran with that repo as its working directory, not this session's own.
- **Registered?** The target repo was appended to this session's `.nxf/tracked-repos.jsonl`.
- **Coordinator board caught up?** If a PM report was processed: its repo's product-line epic was
  found on the coordinator board and the affected feature sets — or the epic itself, when several
  are touched — carry a fresh note, new themes included; or no such epic exists yet and the reply
  says so. Notes only: no description edited, no child created, no blocker or defer date on the
  epic, and no feature set closed.
- **Two-line reply?** The chat response is exactly the summary line + the `Brief: <path>`
  line — the full brief lives only in the file.
