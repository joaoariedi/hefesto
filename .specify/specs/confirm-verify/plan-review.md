# Plan review log — confirm-verify
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-16 — cap 3

## Round 1 — 2026-12-16 — REVISE_PLAN
decision: yes
1. Rulings vs confirm: add a FR-004 clause — any ruling since the last reopen (verify_ruled_jq non-empty) → `full ruled findings`; remove/rewrite US2's waived-everything edge; add a mutant.
2. Mode history: replace the single `verify_round` with a history (mode + reason on the verify runs[] row, or a verify_rounds[] array); define D5 "since the last full verify" over it; --finish reads the latest.
3. Narrow the refusal: FR-002/findings_read refuses only an item missing a non-empty recipe, exit or output; an empty array is allowed (INCOMPLETE, the launcher's synthesized FAIL at session-launch.sh:399, mismatch-only FAIL) and the next round falls to `full no recorded reproduction`; list session-launch.sh:399.
4. Mechanical `reviewed:` check: add reviewed[] to the confirm schema; confirm_transcribe_guard compares it with <id>.changed-files (missing → INCOMPLETE → review FAIL); say how the worker's code-review-check --confirm gets the list.
5. Rebuild crc_confirm_check on crc_check's helpers (strip recipes, per-finding statuses, ignore REFUTED); fixtures for a REFUTED blocker and a recipe containing STILL_REPRODUCES.
6. Merge findings on a confirm FAIL: failing old reproductions plus the worker's new findings[], de-duplicated by recipe.
7. Size caps consistent: truncate output instead of failing the schema; raise the 64 KB cap or cap by count with `… +k more` to the person.
8. Spec alignment: FR-004 vs Sketch 2 "round before" clause; FR-011 two-way or amend; FR-015 amended for the schema additions or keep them out of full mode.
9. Tests: list existing fixture files that change; add mutants (record --verify-mode from worker/lane; --findings-refused from non-launcher; FR-003 no-rework/none head; no-head and no-reproduction clauses; FR-002 link/size/array refusals; FR-012 brief); an evals/ case asserting review-repro.sh is invoked once per handed recipe in --confirm.
10. Line budget: session-launch.sh code-line count before/after per edit, as a task with its own check.
11. [DECISION] Fix-route items: (a) fix-route review FAILs keep today's rework without stored findings, next verify always full; or (b) keep D4 as specified. Reviewer recommends (a).

## Segment — person answer — 2026-12-17 — cap 3

> **Owner decision 2026-12-18 (answered on a form):** until the Fable limit resets on 2026-12-21 09:00 UTC, the plan
> reviewer may run on the Opus tier. Run plan review round 2 now with the reviewer on Opus, and record in the round's
> heading that it ran on Opus because Fable was unavailable.
