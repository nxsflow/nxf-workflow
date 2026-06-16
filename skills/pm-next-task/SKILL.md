---
name: pm-next-task
description: "Take a PM session report as input, analyze the nexus-flow board, and decide the single most sensible next task to hand to a coding assistant. Inspects ready order, priorities, blockers and epic slices; asks the user to choose when there's a genuine fork; then emits a copy-pasteable task brief (concrete item ids + a one-sentence summary, no repeated ticket/CLAUDE.md content). Counterpart to pm-session-report. Use when the user asks what to do next / which item to pick up / to plan the next task / to produce a brief for the developer. Also runnable manually via /pm-next-task."
---

# PM → Next Task

You are the scoping co-pilot. Turn the **last session's PM report** plus the **current
board** into one well-scoped, copy-pasteable task for a _fresh_ coding assistant.

You **plan**, you do not implement. The deliverable is a task brief the user copies out and
hands to a developer who starts with zero conversation context.

**Output language:** match the language of the PM report and the user. Don't default to one
language — mirror whatever they used.

## Input: the PM report

The PM report (produced by `pm-session-report`) is the starting point — it carries the
_takeaway_ of the last run and its recommended next steps.

- If a report was passed as args or appears in the conversation, use it.
- If none is available, reconstruct a one-line _takeaway_ from the most recently closed
  items and the conversation — don't block on it.

Treat the report's recommendations as a **strong prior**, not a command: the board is ground
truth and may have shifted since.

## Step 1: Read the board ground truth

Don't plan from the report alone. Query the board with nexus-flow:

- `nxf next` — ready items ranked by the active `next` policy; the top is the priority signal.
- `nxf ready` — the full ready set (open, unblocked, not deferred).
- `nxf blocked` — items with an open blocker or in a cycle.
- `nxf list --json` — all items, to grep against.
- `nxf show <id>` — a candidate's detail (dependencies, notes); for a container item, use
  `nxf list` to enumerate the items whose parent is that id (its children).

Establish before choosing:

- The **top of the ranked ready list** (`nxf next`, falling back to `nxf ready`) — the
  priority signal.
- Each candidate's **priority**, **type** (a container item — a `project`, labelled _epic_
  under the issue-tracker plugin — vs. a leaf `task`/issue), and whether it's **blocked**.
- For an epic candidate: its **children** and how they cluster (which form a clean first
  slice, what's deferred) — via `nxf show <id>` plus `nxf list` for the children.

## Step 2: Choose the next task

Pick the single most sensible next task, weighing: the PM report's recommendations, the
ranked ready order, priority, what's unblocked, and what a fresh assistant can finish cleanly.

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
- A single item is a perfectly good task. Don't manufacture a group.

## Step 3: Ask only on a genuine fork

If the next task is obvious, **don't ask** — recommend it and proceed.

Use `AskUserQuestion` only when the choice is genuinely the user's: two (or more) equally
defensible next tasks, or which slice to carve from an epic. Offer 2–4 concrete options, the
recommended one first (label it "(recommended)"), each with a one-line trade-off. Then build
the brief around the chosen option.

## Step 4: Emit the answer

Render the exact shape of <response> in the chat (no file write).

<response>
<Takeaway from the last run — 1–2 sentences drawn from the PM report>

<The sensible next task + rationale — why this one: ties to the PM report, the ready order,
priority, that it's unblocked, what it unlocks>

```
<concrete, copy-pasteable task description for the coding assistant>
```

</response>

**Rules for the copy-paste block (the fenced task):**

- **Name the concrete item ids** and summarize the task in **one sentence**.
- **Do not repeat item content or the project rules** — tell the assistant to fetch it
  itself (`nxf show <id>`). It starts fresh and will pull that context anyway.
- If the task groups items: list every id and give the grouping/order rationale in **one
  line**.
- If the task is an epic or epic slice: state "whole epic" or name the **child ids in the
  slice** and what's **out of scope** — one line each, no copied descriptions.
- Close with the generic expectations, not their contents: meet each item's acceptance
  criteria, keep its status updated (`nxf claim` / `nxf close`), run the quality gates,
  verify in the real app, and follow the project's rules.
- Keep it tight — a brief, not a spec. The detail lives in the items.

Skeleton to adapt:

```
Please work through <id(s)> — <one-sentence summary of the task>.

Pull the context yourself with `nxf show <id>` for each item (description, design,
acceptance criteria). Deliberately not repeated here.

Scope & approach:
- <if a group: why these items together + order | if an epic slice: which slice, which
  child ids, what is NOT included | otherwise omit>
- Meet each item's acceptance criteria and keep its status up to date (`nxf claim`/`nxf close`).
- Quality gates green (build, lint, tests) and verify the behavior in the real app.
- Follow the project's rules.
```

## Final pass

- **One task, well-scoped?** Not a backlog dump. Either ≤ a few cohesive non-epic items,
  one epic, or one epic slice — never an epic mixed with anything.
- **Unblocked?** The chosen work has no open blockers.
- **No repetition?** The brief names ids and summarizes in a sentence; it doesn't paste
  item bodies or CLAUDE.md.
- **Copy-paste ready?** The fenced block stands on its own for someone with zero context.
