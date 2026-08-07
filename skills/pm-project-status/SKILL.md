---
name: pm-project-status
description: "Use when the user asks about the state of the projects/repos worked on recently — e.g. 'wie ist der Stand der Projekte', 'was läuft gerade', 'project status', 'Statusübersicht', 'was ist offen'. Run from the central coordinator session; also runnable manually via /pm-project-status. Reads the tracked-repos registry and every tracked repo's .nxf/status.jsonl (maintained by pm-next-task / pm-work-status) and renders one concise cross-repo summary in chat — no file is written, this is a live query, not a hand-off artifact."
---

# PM Project Status

Give the user a glance-able answer to "what's going on across the repos we've been working
in" — sourced from data, not memory. This is the coordinator-side counterpart to
`pm-work-status` (which maintains the per-repo log this reads).

## Step 1: Load the tracked-repos registry

- **Path:** `{project_root}/.nxf/tracked-repos.jsonl` — this coordinator session's own
  project root. Each line was appended by `pm-next-task` when it dispatched a brief:
  `{"ts": "...", "repo": "<absolute path>"}`.
- If the file is missing or empty: nothing has been dispatched from this coordinator yet.
  Say so in one line and stop — don't guess at repo paths.
- Dedup to the unique set of `repo` paths (a repo can appear many times as more briefs go
  out to it).

## Step 2: Read each repo's status log

For each repo path from Step 1:

- Read `<repo>/.nxf/status.jsonl`. If it doesn't exist, that repo has no tracked work yet —
  skip it silently (don't error, don't pad the summary with empty rows).
- Compute the **latest line per `work_order_id`** (last-write-wins) — this time keep the
  ones whose latest event is `"done"` too, you need them to report recent completions.
- For each `work_order_id`, also scan its **full** history (not just the latest line) to
  derive stage flags — whether each of these event types ever occurred for that id:
  `intake` (Work Order), `pr_created` (Coding), `review_completed` (PR Review), `mitigated`
  (Mitigate), `pr_merged` (Merge), `release` (Release), `pm_report` (PM Report), `done`
  (Done).
- From that same full-history scan, also take the `version`/`prerelease` off the **latest**
  `release` event for the id, if any — that's what a released work order shows the user, not
  just a checkmark.

## Step 2.5: Check every PR against the truth

The log mirrors **work orders, not the repo**. Anything done without one — a chore, a hotfix,
a follow-up PR — leaves no trace here. You don't notice it as a gap; you notice it as an old
sentence that stays plausible forever. So never repeat what the log says about a PR without
resolving it first.

- **Collect** the PR numbers this summary will actually mention, per repo: the `pr` field of
  every line you are about to render (active *and* recently finished), **plus** every `#NNN`
  appearing in the `current_work`/`summary` text you are about to quote or paraphrase. Only
  those — don't sweep the whole log.
- **Resolve** them with one shell call per repo — a probe first, then the distinct numbers:

  ```bash
  cd <repo> && gh repo view --json nameWithOwner && for n in 297 299 300; do
    gh pr view "$n" --json number,state,mergedAt,title
  done
  ```

  The probe is not decoration. A number scraped from prose may not be a PR at all — an issue
  number, a changelog reference, a typo — and `gh pr view` exits `1` for that exactly as it
  does when `gh` itself can't answer. The exit code alone cannot tell them apart. The probe
  can: **probe succeeded → a failing number simply isn't a PR** (drop it silently, claim
  nothing about it, and do *not* print the unverified line); **probe failed → `gh` is
  unavailable** for that repo.
- **The real state wins.** Render what `gh` returned, never what the log claimed.
- **Name the divergence** where they disagree — one line under the table:
  `` `#299` is merged (14:56); the log still has it as "waiting for its checks". ``
  The divergence is itself the finding: work happened outside any work order, which is
  precisely what a status log cannot tell you on its own.
- **If the probe failed** — `gh` not installed, not authenticated, offline, no GitHub remote —
  print one line, `PR states unverified for <repo> (gh unavailable)`, and leave that repo's
  logged values standing. Scope it to the repo whose probe failed, not to the whole summary.
  Never fall back silently: an unchecked number that reads as checked is the entire bug this
  step exists to prevent.

## Step 3: Render the summary

Keep it **short** — this is a status check, not a report. Two parts:

1. **Active work** (latest event is *not* `done`) — one table row each:

   ```markdown
   | Repository | ID | Current Work | Status | PR | Release | Stage |
   | ---------- | -- | ------------ | ------ | -- | ------- | ----- |
   | manufakt-io | 2045 | Seam-read cache for issue 0eb1 | MITIGATING | #100 | — | Order✓ Code✓ Review✓ Mitigate… |
   | app-foundations | 8034 | Update-feed/manifest + updater lambda | DONE | #50 | 0.26.1 | Order✓ Code✓ Merge✓ Release✓ Report✓ |
   ```

   Derive `Repository` from the repo path's basename. `Current Work` and `Status` come from
   the latest line. `Release` is the `version`/`prerelease` pulled above — the version alone
   if stable, `<version> (pre)` if `prerelease` is true, or `—` if no `release` event exists
   yet. `Stage` is a compact rendering of the flags from Step 2 — e.g. list only the
   completed ones, or use a compact `✓✓✓·__` style; don't print all eight flags spelled out
   for every row, that's noisy at a glance.

2. **Recently finished** (latest event *is* `done`) — one short bullet line each, not a full
   row: `` `manufakt-io` — 2044: shipped and reported. `` If a `release` event exists, fold
   the version in: `` `app-foundations` — 8034: released 0.26.1, reported. `` Omit this
   section entirely if nothing finished recently, rather than an empty heading.

If a repo from the registry has no active *or* recent work (e.g. its only work order is long
done, or its log is empty), leave it out of the summary rather than padding with a blank row.

## Final pass

- **Data-grounded?** Every row traces to an actual line in that repo's `.nxf/status.jsonl` —
  don't fill in from memory of the conversation.
- **No PR retold unchecked?** Every PR number in the answer — in a row *or* inside a sentence
  carried over from the log — went through Step 2.5, or falls under the "unverified" line.
- **Concise?** A user should read the whole thing in a few seconds. Trim the "recently
  finished" section hard; it's a footnote, not the point.
- **No file written?** This skill only ever renders into the chat.
