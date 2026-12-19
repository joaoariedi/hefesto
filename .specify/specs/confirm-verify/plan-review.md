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

## Round 1 — 2026-12-18 — REVISE_PLAN
decision: no
(Reviewer ran on the Opus tier because Fable was unavailable — owner decision 2026-12-18, until the 2026-12-21 09:00 UTC reset.)
1. Record mode after the claim: verify_mode_decide computes read-only in the prompt arm; the `record --verify-mode` row and <id>.changed-files are written only after the claim succeeds (session-launch.sh:714 run, :614 prepare), never on --dry-run; mode/base/changed-files digest go in the $ID.prepare record and --finish cross-checks them against .verify_rounds[-1]; test --dry-run leaves the ledger byte-identical; mutant recording before the claim.
2. Ancestor test in the launcher: `git -C "$WT" merge-base --is-ancestor <base> HEAD` in verify_mode_decide (ledger.sh has no TOP; external boards would always be full); `ledger.sh verify-mode` returns `confirm <base>` as a candidate; external-board fixture in SC-004.
3. Size against the real ceilings (128 KB per argv arg, --finish 32 KB outcome cap), not 512 KB: pass entry/findings JSON on stdin or via --slurpfile/--rawfile, never --argjson (rework_brief, rework_cap_question, Sketch 5, confirm_reproductions); one total byte budget well under 128 KB for the confirm data block and the rework brief, over budget hand first N and list the rest by id/where with `… +k more`; verify outcome schema caps fit 32 KB or raise that cap for the verify role with the bound stated; test with 40 full-length findings.
4. confirm_transcribe_guard fails closed: a jq error dies or becomes a review FAIL naming the guard, never an empty `bad`; mode-mismatch check runs on its own; changed-files read only in confirm mode and required there; mutant: a guard error passes the round.
5. Narrow `no recorded reproduction` (amends FR-004, SC-004): full only when the latest review verdict since the last full round is a FAIL with [] findings or was written --findings-refused; review PASS + another gate FAIL → confirm with zero reproductions (changed-lines review, tier 1, quality, scan, verify); keep M21 on the narrowed clause; fixture for review-PASS/quality-FAIL.
6. Define the confirm report shape in agents/code-reviewer.md (`## Confirmations` with one `C<n> <recipe_sha>: FIXED|STILL_REPRODUCES|UNCONFIRMED` per handed recipe, `## Reviewed` with `reviewed: <file>` lines, then lens sections); crc_confirm_check splits the report and runs crc_lines_ok/crc_statuses_ok on the lens part only (or crc_heading_ok gets a confirm mode); `code-review-check --confirm` takes a second file with the handed recipe_sha list; fixture where a well-formed confirm report APPROVEs.
7. VERIFY_RULED_JQ goes in rework-pairs.sh (sourced by both ledger and launcher), added to Affected Files; Sketch 2 tests the route as `IN("light","full") | not`, matching crc_route_from_entry.

## Round 2 — 2026-12-18 — REVISE_PLAN
decision: no
(Reviewer ran on the Opus tier because Fable was unavailable — owner decision 2026-12-18, until the 2026-12-21 09:00 UTC reset.)
1. TESTS_ONLY and the guard: skip confirm_transcribe_guard when TESTS_ONLY is set (session-launch-tests.sh:50-51,70; session-launch.sh:396-398 "no review synthesis") — a tier-1 FAIL writes no review verdict in either mode, as today; fixture (tier-1 FAIL in a confirm round: no review row, next launch confirm) and a mutant running the guard on TESTS_ONLY.
2. Diff base = the last completed review, not the newest rework row's head_sha: record reviewed_head on .verify_rounds[-1] at transcription only when the worker's review verdict stood (no INCOMPLETE, mismatch or guard error; full round or clean confirm), Sketch 2 confirms from the newest reviewed_head since the last reopen, else full; resolve Approach 1 vs Approach 7 (an INCOMPLETE/mismatch/guard-error review either writes [] → next full, or merges and the base does not advance); fixtures for TESTS_ONLY→confirm and INCOMPLETE+STILL_REPRODUCES→next launch, each with a mutant.
3. Sketch 4 / Approach 2: ancestor test and diff run in $WORKTREE, not $WT (still $TOP/.claude/worktrees/$ID at :547, set at :278); risk row updated.
4. Confirmations output is one line (drop "or a fenced block" in Sketch 6); fixture where a confirmation's output prints `reviewed: x` and x still counts unreviewed.
5. Nits: research.md:68 (ancestor test is in the launcher); FR-004 "no consumed rework row" vs Sketch 2 "newest row not consumed" — one wording; one name VERIFY_RULED_JQ in Sketch 1; rewrite the contradictory Sketch 6 fixture sentence.

## Round 3 — 2026-12-18 — REVISE_PLAN
decision: no
(Reviewer ran on the Opus tier because Fable was unavailable — owner decision 2026-12-18, until the 2026-12-21 09:00 UTC reset.)
1. One output form for D6/FR-010: findings[].output and confirmations[].output are both review-repro.sh's whole output after the `exit:` line (not an excerpt), newlines as ⏎, cut at 600 with the same marker; `exit` the bare number on both sides; written in the verify-run rule (commands/hef.review.md) and the exhaustive verifier's role (agents/code-reviewer.md); confirm_check_json normalises both sides before comparing; fixture: multi-line recorded output vs the same output in ⏎ form, verifier says FIXED, guard says STILL_REPRODUCES — M8's target.
2. Guard reads a fresh entry in run mode: $E is read at session-launch.sh:232 before the claim and transcribe never re-reads it, so .verify_rounds[-1] is the previous round's row (every run-mode confirm round would fail "launched full, reported confirm"); re-read the entry at the guard's start (and for vm_findings_since_full) or reset E after verify_mode_record; run-mode transcription fixture (clean confirm after a recorded full round → PASS, verified_mode confirm) and a stale-$E mutant.
3. Guard temp folder on every path: $RUNDIR in run mode; on --finish a launcher-private mktemp file in $LDF removed on exit ($RUNDIR is unset there, assigned at :699 after the --finish branch); fix the budget-table row; --finish confirm fixture that passes, and one where a bad temp path reports `confirm guard error`.
Nits: Approach 1 — after INCOMPLETE/mismatch/guard error with no blocker carried, merged findings are [] so the next round is full (say so); `git diff --name-only -z` or core.quotePath=false; document that a path over 150 chars makes the round INCOMPLETE → full.

## Segment — person answer — 2026-12-19 — cap 3
