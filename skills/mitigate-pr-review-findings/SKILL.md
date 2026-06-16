---
name: mitigate-pr-review-findings
description: "Manual only (invoke with /mitigate-pr-review-findings <pasted report>). Takes a PR review report — the Code Quality / Test Quality / Integrity & Robustness grades, findings, and Proposed Next Actions produced by the review-pr skill — and works through each finding, either fixing it in the code or recording a reasoned justification for leaving it. Do NOT auto-trigger: run only when the user explicitly invokes the slash command and supplies a report."
disable-model-invocation: true
---

# Mitigate PR Review Findings

Take a PR review report the user pasted after the slash command and **resolve every
finding** in it: fix the issue in the code, or record a clear, honest reason why
fixing it is not worthwhile. The report is the companion output of the `review-pr`
skill — it always carries grades and findings for **Code Quality**, **Test Quality**,
and **Integrity & Robustness**, plus a **Proposed Next Actions** checklist.

> **Invocation:** manual only. This skill runs **only** when the user types
> `/mitigate-pr-review-findings <PASTED REPORT>`. Never trigger it automatically from
> conversation context. The pasted report is your input — it arrives as the skill's
> arguments.

## Step 1: Confirm You Have a Report

The report should follow immediately after the command. If the arguments are empty or
clearly not a review report (no grades, no findings), stop and ask the user to paste the
report, e.g.:

> "Paste the PR review report after the command — I need the Code Quality / Test Quality
> / Integrity & Robustness findings to act on."

Do not proceed without one.

## Step 2: Parse the Report into a Finding List

Extract every actionable item. A report has two sources of findings; reconcile them:

1. **The per-section findings** under **Code Quality**, **Test Quality**, **Integrity &
   Robustness**, each tagged with a severity (`Critical` / `High` / `Medium` / `Low` / `Info`).
2. **The Proposed Next Actions** checklist at the end — the reviewer's curated, ranked
   shortlist of what's worth doing (often a subset of the findings, sometimes marked
   _(Optional)_).

Build one deduplicated list. For each finding capture: **source section**, **severity**,
**what it claims**, and **any file:line it cites**. Treat `Info`-level notes as context,
not work items — they rarely need action, but read them, because they often explain _why_
a design choice was deliberate (and thus why a related finding should be declined).

Print the parsed list back to the user as a short checklist so they can see what you're
about to work through, ordered Critical → High → Medium → Low → Optional/Info.

## Step 3: Establish the Code Scope

The findings reference real code, so locate the diff they reviewed. Inspect git state the
same way `review-pr` does:

```bash
git diff --stat HEAD
git log --oneline main..HEAD
```

- Uncommitted changes but no branch commits → scope is **uncommitted changes**
  (`git diff HEAD`).
- Branch commits exist → scope is **branch diff** (`git diff main`).

Read the cited files (`file:line` references in the report) before changing anything.
Honor the project's architecture invariants and conventions — the ones spelled out in its
`CLAUDE.md` / `AGENTS.md` (and any `README`/contributing docs it points to): persistence
rules, the sanctioned data-flow/write paths, naming and typing conventions, i18n/styling
rules, and so on. A fix that violates a documented project invariant is worse than the
finding.

## Step 4: Resolve Each Finding — Fix or Justify

Work through the list in priority order. For **each** finding, decide and act:

**Fix it** when the finding is correct and the fix is sound. Make the smallest change that
genuinely resolves it. If the report names a concrete remediation (e.g. "drop the unused
return value, return the array directly, remove the two test assertions"), follow it
unless you find a better one — and if you deviate, say why. For Test Quality findings,
this usually means **adding or tightening a test**, not loosening one. Re-read the
surrounding code so the change matches local style, comment density, and idioms.

**Justify not fixing it** when, after actually examining the code, fixing it is not
worthwhile. Legitimate reasons include:

- The finding is **already addressed** elsewhere, or rests on a misreading of the code.
- The "fix" would **violate a `CLAUDE.md` invariant** or a deliberate, documented design
  choice (the `Info` notes often flag these).
- The cost/risk clearly **outweighs the benefit** for a `Low`/`Info` item — e.g. the
  reviewer themselves marked it _(Optional)_ or "acceptable here," and the gap is already
  covered by another test layer.
- It's **out of scope** for this PR (belongs in separate, tracked follow-up work).

A justification must be **specific and grounded in the code you read** — not a generic
"low priority, skipping." Cite the file/line or the invariant that makes fixing it the
wrong call. When a declined item is real but better done later, **file it as a nexus-flow
issue** (`nxf create --type issue --title "…"`, per the project's nexus-flow workflow) so it
isn't lost, and reference the id in your justification. Don't silently drop a real finding.

Never weaken a test, delete an assertion, or `.skip`/`xfail` it just to make a Test
Quality finding "go away" — that's masking, not mitigating. If a test is genuinely wrong,
fix it and explain.

## Step 5: Re-run the Quality Gates

If you changed code, re-run the project's quality gates — the build, lint, format, and test
commands the project actually uses. **Find them in the project's `CLAUDE.md` / `AGENTS.md`**
(typically under a "Build & Test" / "Quality gates" section), falling back to the `README` or
the `scripts` in its manifest (`package.json`, `Makefile`, `Cargo.toml`, `pyproject.toml`, …).
Run only the gates relevant to what you touched (skip stacks your change didn't affect — a
frontend-only edit doesn't need the backend's test suite).

Mind the project's own conventions about what counts as a failure: `CLAUDE.md` may note
warnings that are _tolerated_ (so only an actual error is a gate failure) or checks that are
strict (e.g. a formatter diff = failure). Every gate that was green in the report's "Quality
gates" line must stay green. If a gate regresses, fix it before reporting — don't hand back a
broken tree.

## Step 6: Report Back

Present a concise mitigation summary mirroring the report's structure:

```markdown
## Mitigation Summary

| Finding (source · severity)                      | Disposition | Notes                      |
| ------------------------------------------------ | ----------- | -------------------------- |
| [short title] (Code Quality #1 · Low)            | ✅ Fixed    | [what changed, file:line]  |
| [short title] (Integrity & Robustness #2 · High) | ✅ Fixed    | [what changed, file:line]  |
| [short title] (Test Quality #3 · Low)            | ⏭️ Declined | [grounded reason / nxf-id] |
| ...                                              |             |                            |

### Fixed

- **[finding]** — [what you changed and where, one or two lines].

### Declined (with rationale)

- **[finding]** — [specific, code-grounded reason it's not worth doing; cite file:line,
  the `CLAUDE.md` invariant, or the filed `nxf` issue id].

### Quality gates

[one line listing the gates you actually ran and their result, e.g. ✓ build · ✓ lint · ✓ tests [N/N]]
```

Then stop. **Do not commit, push, or run the session-close workflow** unless the user
asks — this skill mitigates findings and reports; the user decides when to ship. (If they
do ask to wrap up, follow the project's session-completion/push workflow as described in its
`CLAUDE.md`.)
