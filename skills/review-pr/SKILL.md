---
name: review-pr
description: Use when the user wants their local changes or branch diff reviewed before committing or opening a PR — including a fresh session explicitly asked to review someone else's already-pushed work, with no memory of the coding itself. Works in any codebase (Node, React, Rust, Python, Go, …). Runs parallel code-quality, test-quality, and integrity/robustness reviews using the project's own quality gates as a baseline signal, and renders a unified summary in chat. When this repo has a tracked work order (.nxf/status.jsonl, see pm-work-status), also logs the review there and saves the report under .nxf/review/ so mitigate-pr-review-findings can pick it up later without a paste.
---

# Review PR

Run three parallel reviews (code quality, test quality, integrity & robustness) against the
current local changes or branch diff, with the **project's own quality gates** as a baseline
signal. Present a unified summary with proposed next actions.

This skill is **stack-agnostic**: it discovers the project's gates and conventions instead of
assuming a language or architecture. The reviewers judge the change against the principles in
the prompts and the invariants the project documents for itself — not against any one repo's
design.

## Step 1: Detect Review Scope

Determine what to review by inspecting git state:

```bash
git diff --stat HEAD
git log --oneline main..HEAD
```

**Decision logic:**

- If uncommitted changes exist but NO branch commits → scope is **uncommitted changes**. Diff: `git diff HEAD`. Files: `git diff --name-only HEAD`.
- If branch commits exist (with or without uncommitted) → scope is **branch diff**. Diff: `git diff main`. Files: `git diff --name-only main`.
- If neither → print "Nothing to review." and stop.

(If the repo's default branch isn't `main`, substitute it — e.g. `master`, `develop`.)

Print to user:

> "Reviewing [uncommitted changes | branch diff against main] — [N] files changed."

## Step 1b: Resolve the tracked work order, if any

You may be a fresh session with no memory of the coding work — e.g. the user explicitly
asked a different agent to review it. Before running the gates, invoke the `pm-work-status`
skill to resolve whether this repo has an **active tracked work order** (see that skill's
"Resolve the active work order" procedure):

- **If one resolves:** log a `review_requested` event for it. That lookup also surfaces the
  target PR — the most recently created/merged PR for this work order. Cross-check it
  against what Step 1 detected (branch/diff); they should refer to the same change. Keep
  the resolved work order id and PR number for Step 5.
- **If none resolves** (no status log, or nothing active — an ad hoc review outside nxf
  tracking): skip status logging entirely for this run and proceed exactly as below.

## Step 2: Run the Project's Quality Gates

Discover and run the project's own gates — don't assume a stack. Find them in this order:

1. `CLAUDE.md` / `AGENTS.md` at the repo root — usually a "Build & Test" / "Quality gates"
   section naming the exact commands.
2. The project manifest's scripts — `package.json` (`scripts`), `Makefile`, `Cargo.toml`,
   `pyproject.toml` / `tox.ini`, `go.mod`, `composer.json`, etc.
3. `README` / `CONTRIBUTING` as a fallback.

Run the gates relevant to what the diff touched — typically **format check**, **lint**,
**type-check** (if the stack has one), **tests**, and **build**. Skip stacks the change
didn't affect (a frontend-only edit doesn't need the backend suite). Capture the combined
output for the reviewers (e.g. `tee` it to a temp file such as `/tmp/nxf-review-gates.txt`).

Examples by ecosystem — **use the project's actual commands**, these are only illustrative:

- **Node/TS:** `npm run lint`, `npm run typecheck` (`tsc --noEmit`), `npm test`, `npm run build`
  (or the pnpm/yarn/biome/eslint/vitest/jest equivalents the project uses).
- **Rust:** `cargo fmt --check`, `cargo clippy --all-targets -- -D warnings`, `cargo test`.
- **Python:** `ruff check` / `flake8`, `mypy`, `pytest`.
- **Go:** `gofmt -l .`, `go vet ./...`, `golangci-lint run`, `go test ./...`.

If the diff is docs-only (no source / manifest changes), you may skip the gates and note that
in the header. Otherwise run the relevant ones — each gate's pass/fail feeds the review,
especially Test Quality, where "do all gates pass?" is part of the signal.

If any gate fails, print a one-line warning but continue:

> "Note: [N] quality gate(s) failed. Reviewers will see the failure output."

## Step 3: Read Review Prompts and Project Context

Read these files:

- The three prompt files bundled with this skill (in its `prompts/` subdirectory):
  `${CLAUDE_PLUGIN_ROOT}/skills/review-pr/prompts/code-quality.md`,
  `${CLAUDE_PLUGIN_ROOT}/skills/review-pr/prompts/test-quality.md`,
  `${CLAUDE_PLUGIN_ROOT}/skills/review-pr/prompts/integrity.md`.
- The project's convention docs: `CLAUDE.md` / `AGENTS.md` at the repo root, plus any
  architecture / spec / contributing docs they point to (`README`, `CONTRIBUTING`, `docs/`).
  These carry the invariants, layering rules, and conventions every reviewer must respect —
  gather the ones relevant to the changed surface so you can pass them to each agent.

## Step 4: Dispatch Parallel Review Agents

Dispatch three agents **in parallel** using the Agent tool. Each receives its prompt, the
project conventions, the diff, the file list, and (for the first two) the quality-gates log.

**IMPORTANT:** All three Agent calls MUST be in a single message to run in parallel.

### Agent 1: Code Quality

```
Description: "Review code quality"
Prompt: |
  <review-prompt>
  [contents of prompts/code-quality.md]
  </review-prompt>

  <project-conventions>
  [contents of CLAUDE.md / AGENTS.md and any architecture/convention docs relevant to the change]
  </project-conventions>

  <diff>
  [diff output from Step 1]
  </diff>

  <changed-files>
  [file list from Step 1]
  </changed-files>

  <quality-gates>
  [captured gate output from Step 2]
  </quality-gates>
```

### Agent 2: Test Quality

Same envelope, but use `prompts/test-quality.md`.

### Agent 3: Integrity & Robustness

Same envelope, but use `prompts/integrity.md`. This agent does NOT need the quality-gates log —
its concerns (adversarial input, error handling, injection, robustness) are orthogonal to
test pass rate.

## Step 5: Summarize Results

After all three agents return, collect their results and present a unified summary.

### Summary Format

```markdown
## Review Summary

| Review                 | Grade | Key Findings |
| ---------------------- | ----- | ------------ |
| Code Quality           | [X]   | [N findings] |
| Test Quality           | [X]   | [N findings] |
| Integrity & Robustness | [X]   | [N findings] |

---

### Code Quality (Grade: [X])

[condensed findings from agent 1]

### Test Quality (Grade: [X])

[condensed findings from agent 2]

### Integrity & Robustness (Grade: [X])

[condensed findings from agent 3]

---

### Proposed Next Actions

- [ ] [Actionable item derived from finding] ([Review Name] #[N])
- [ ] [Actionable item derived from finding] ([Review Name] #[N])
```

**Rules for Proposed Next Actions:**

- Only include actionable items (Critical, High, Medium severity or grade-impacting findings).
- Omit Info-level and minor suggestions.
- Order by priority: Critical first, then High, then Medium.
- Each item references the source review and finding number.
- This project tracks work in **nexus-flow** (`nxf`), not markdown TODOs. After presenting the
  checklist, offer to file the actionable items as `nxf create --type issue --title "…"` issues
  (do not auto-create them).

## Step 6: Persist the report and log the outcome, if tracked

Skip this step entirely if Step 1b found no active work order — an ad hoc review outside nxf
tracking stays exactly as rendered in chat, nothing is written to disk.

If Step 1b **did** resolve an active work order:

1. Write the exact Markdown you just rendered in Step 5 (the full summary — table, three
   sections, Proposed Next Actions) to a dated file: folder (fixed)
   `{project_root}/.nxf/review/` — create it if missing, and make sure
   `{project_root}/.nxf/.gitignore` exists with contents `*` (create if missing, same
   convention as every other `.nxf` subfolder). Filename:
   `` `date -u +%Y-%m-%dT%H-%M-%SZ`.md ``.
2. Invoke `pm-work-status` to log a `review_completed` event for the resolved work order:
   same PR number as the `review_requested` event, `report_path` the absolute path of the
   file you just wrote, status `MITIGATING` if any Critical/High/Medium findings survived
   into Proposed Next Actions else `READY TO MERGE`, summary one line — the three grades
   plus the standout finding, e.g.
   `"Code B+ / Tests B / Integrity A- — 2 High findings (auth check, missing test)"`.

This is what lets a later, unrelated `mitigate-pr-review-findings` invocation ("mitigate the
PR review findings", no paste) find this exact report — see that skill and
`pm-work-status`'s "Find the latest review report" procedure. The chat summary from Step 5
is unchanged by this — the file is a second copy for cross-session lookup, not a replacement
for showing the user the result now.
