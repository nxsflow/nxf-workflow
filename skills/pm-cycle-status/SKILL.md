---
name: pm-cycle-status
description: "Use when the user asks how far the current work cycle in this repo has got — e.g. 'has the current task brief been reviewed yet', 'is there a review for the latest work order', 'is there a session report yet', 'where are we in the cycle', 'when was the last task brief written', 'do we still owe a report'. The same question asked in any other language (German 'gibt es für den letzten Auftrag schon ein Review / einen Abschlussbericht', Spanish, French, …) must trigger this skill just as reliably — match on meaning, not on the English wording. Answers from the presence and filesystem timestamps of .nxf/next-task/, .nxf/review/ and .nxf/session-report/ in THIS repo only: two to four lines, in the language the question was asked in, with local times — no report contents, no file written."
---

# PM Cycle Status

Answer one narrow question: **for the most recent task brief in this repo, does a review
exist yet, and does a session report exist yet?** Sourced from files on disk, not from
memory of the session.

This is a live query. It writes nothing, reads no report contents, consults no
`status.jsonl`, and never looks at another repo. For the cross-repo view use
`pm-project-status`; for the event-log view of one repo use `pm-work-status`.

## The cycle

A normal loop through this plugin's skills leaves three dated artifacts behind:

| Folder | Written by | Means |
|---|---|---|
| `.nxf/next-task/` | `pm-next-task` | the work order — the task was handed over |
| `.nxf/review/` | `review-pr` | the work was reviewed |
| `.nxf/session-report/` | `pm-session-report` | the work was reported / handed back |

The newest file in `next-task/` is **the current work order**. Everything else is judged
relative to it.

## Step 1: Read the timestamps

Run the bundled script against this repo's project root:

```bash
${CLAUDE_PLUGIN_ROOT}/skills/pm-cycle-status/scripts/cycle-status.sh .
```

It prints tab-separated lines, columns `folder`, `epoch`, `local-time`, `time-source`,
`filename`, `count`:

```
now	1787509648	2026-08-23 20:27	CEST	-	-
next-task	1787496629	2026-08-23 16:50	birth	2026-08-23-164936.md	57
review	1787492823	2026-08-23 15:47	birth	2026-08-23T13-46-38Z.md	55
session-report	1787482703	2026-08-23 12:58	birth	2026-08-23-125716.md	59
```

- The `now` line is the current local time and zone — use it to phrase "today"/"yesterday".
- A `nxf … missing` line instead of the three folder lines means this repo has no `.nxf/`
  at all.
- An empty folder reports `-` for every field and `0` as the count.

**Never re-derive times from the filenames.** `next-task/` and `session-report/` stamp local
time into the name, `review/` stamps UTC (`…T13-46-38Z.md`), some files carry no time at all
(`2026-08-01-nachtrag-vor-review.md`). The filesystem timestamp the script reports is the
one honest source — quote the filename only as evidence, never as a time.

## Step 2: Decide what belongs to the current work order

Purely chronological, using the epoch column:

- `review` epoch **later than** `next-task` epoch → the current work order has been reviewed.
- `session-report` epoch **later than** `next-task` epoch → the current work order has been
  reported.
- Earlier (or the folder is empty) → **not done yet for this work order**. If a file exists
  but is older, say so explicitly and name its time — "the last review was Friday 15:47, but
  that one belongs to the previous work order". Don't let an old artifact read as a fresh one.

That is the whole rule. Don't try to correlate work-order ids, PR numbers or file contents —
if the timestamps genuinely can't answer the question, say that rather than guess.

## Step 3: Answer

Two to four lines in chat, at roughly this level of detail:

> Der letzte Auftrag wurde gestern um 22:15 Uhr erteilt und das Review ist heute um 5:13 Uhr
> abgeschlossen worden; einen Abschlussbericht gibt es noch nicht.

Rules for the answer:

- **Language:** reply in the language the question was asked in — German question, German
  answer; French question, French answer. This file is English; the answer is not.
- **Times:** system timezone, as reported by the script, 24-hour clock. Never print UTC and
  never print the `Z` filename as if it were the time. Phrase relative to the `now` line:
  same calendar day → "today at 16:50"; the day before → "yesterday at 22:15"; within the
  last week → weekday + time; older → date + time.
- **Scope:** state existence and timing only. No grades, no findings, no summaries — those
  live in the files. Offer to open a file if the user wants the content.
- **Evidence on request:** keep filenames out of the two-to-four lines, but have them ready
  if the user asks which file you mean.
- If the user asked about only one artifact ("is there a report yet?"), lead with that
  answer, and mention the others in one short clause at most.

## Edge cases

- **No `.nxf/` folder** — one line: this repo isn't running the nxf cycle. Stop.
- **`next-task/` empty, but reviews or reports exist** — there is no current work order to
  measure against; report what exists with its time and say the work order itself is missing.
- **Everything empty** — one line: the cycle folders exist but nothing has been written yet.
- **`time-source` is `mtime` for a file** — the platform didn't record a creation time and
  the modification time was used. Only worth mentioning if the user is asking precisely why
  a time looks off.
- **Two artifacts within the same minute** — report both times as printed; don't invent an
  ordering finer than the data.
