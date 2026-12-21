# Plan review log — plan-review-cap-delegation
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-14 — cap 3

## Round 1 — 2026-12-14 — REVISE_PLAN
decision: yes
1. Add `tests/smoke-autonomy-security.sh` to Affected Files: rewrite the HEF-180 mutant at `:435` for the new arm line and check the file stays under 500 code lines. State whether `au_plan_review_kind` is reused or removed.
2. Define FR-006 for a block with no question line (admitted when no marker, no `[DECISION]` and no tag is present). Do not pass through `au_tags_verdict`'s n=0 branch. Add an SC-001 fixture whose `spec.md` and question file hold no question line, plus a mutant for it.
3. Fix Sketch 3: compute the cap record (and re-check admission, dying on a refusal) before `cp`. Clean the staging folder without an EXIT trap over a `local`; use explicit `rm -rf` after the gate and on the die path, or a global chained as `checkwt_trap_chain` does.
4. Fix the arm wiring: pass `"${@:2}"` and find `--file` by scanning the flags, not by position. Add a row for `classify answer <id> --by orchestrator --file f`.
5. Make Sketch 1 match step 1: optional only when the change's text begins with `[OPTIONAL]` after the number and markup, and count only numbered lines under the Suggested Changes heading. Add a row where a required change mentions `[OPTIONAL]` mid-line and must be listed required.
6. Make `plan_cap_block` check the row against the log (same open segment, round and `log_sha256`). Print nothing, or die, when they differ or a later unconsumed person row exists. Add a row for the mismatch.
7. Add launcher tests for FR-011: the block's text per answer id, the die on an unknown `cap_answer`, and the `plan-cap` skip in `person_text_as_data`, each with a mutant.
8. Add structural rows citing FR-002, FR-013, FR-014 and FR-015. Include a guard that both fixed answer texts appear byte-identical in `commands/hef.orchestrate.md` and `docs/install.md` to the constants in `hooks/ledger-plancap.sh`, and have `hef.orchestrate.md` give the exact file content to write.
9. Settle the refusal lines against FR-003: the item-kind refusal's kind, and the `[DECISION]` check before the sources check so today's kind 1 line is kept. Give US4's empty-file case its real message.
10. Say in the `hef.review.md` brief that no findings line starts with `required:` or `optional:`, so a round is not lost to the forgery check.

## Segment — person answer — 2026-12-15 — cap 3

## Round 1 — 2026-12-15 — REVISE_PLAN
decision: no
1. Fix the FR-013 flow in the `hef.orchestrate.md` row, step 9 and the API contract: the orchestrator writes the fixed-answer file first, then runs `ledger.sh autonomy classify answer <id> --by orchestrator --file <f>`, then `answer` with the same file. Make T15 assert that the row's classify command carries `--file`.
2. Add the planner-block condition to the cap arm, before the log state: the entry's phase is in `AU_PLAN_PHASES` and `au_open_round` is false, each a kind 4 refusal as in the clarify arm (`ledger-autonomy.sh:391-392`). Note it under FR-004 in the spec. Add T3 rows (a `human:plan-review` block at phase `implement`; one with an open rework row) and one mutant per check.
3. Complete Affected Files: every fixed sibling list in `tests/smoke.sh` that names `ledger-autonomy-cmds.sh` gains `ledger-plancap.sh` (and `plan-review-lib.sh` where the mirror classifies a plan-review block); `tests/smoke-lifecycle.sh:159,164` gains the new part; `docs/architecture.md:19` gains it. State that a `plan-review-lib.sh` that cannot be sourced in `au_cap_log_state` is a kind 4 refusal naming the file, with a row for it.
4. Harden `prr_change_scan`: only the first `Suggested Changes` heading sets the start, and a change line may carry list or emphasis markup before its number (`**1.**`, `- 1.`, `> 1.`). Add T17/T18 rows: a second heading after the changes, and a markup-wrapped number whose text begins with the DECISION prefix must give `decision: yes`.
5. Keep the text-independent refusals ahead of the read in `answer_item` (worker, lane, decider form, grant), or state the new order and add a row: an `answer` with no decider form and an open stdin still gets today's refusal line and does not wait for input.
6. Make T14 non-vacuous: sign a grant on a preview produced without `plan_cap` (a mutated `au_policy`), then assert `answer --by orchestrator` on an admissible capped block is refused with the "policy changed" line naming `plan_cap`. The mutant is `plan_cap` dropped from `au_policy`'s jq.
7. Add the missing rule rows to T3/T4: an over-32 KB log, an unparseable segment line, a missing `decision:` line, a mutant for the symlinked-log check, and an answer file that is a symlink or over 1 KB. Put the "log without the two list lines → every numbered change" wording in step 7 with a T10 row.
8. Add a Risks row: the question file carries the last round's findings, so a cap round that quotes the DECISION prefix mid-line still goes to the person (kind 1), by design.

## Round 2 — 2026-12-15 — REVISE_PLAN
decision: no
1. Bind the cap answer to its round, once. `au_classify_plan_cap` refuses (kind 4, "the cap answer for this round was already given — the planner's new block is the person's") when the entry's `answers[]` already holds a `plan-cap` row, consumed or not, whose `cap_round.log_sha256` equals the log's sha256 now. Add the clause to FR-004 in the spec. Add a T3 row (a cap answer, a planner re-block on the unchanged log, a second fixed answer → refused, nothing written) and a mutant removing the check.
2. Make the fixed launcher block (step 7, Sketch 4) say that for this run it replaces the "run /hefesto:hef.review after every plan change" rule. T10 asserts that sentence, with a mutant deleting it.
3. Fix Sketch 4's log path: use the launcher's `SPEC_DIR` (`session-launch.sh:244`) or `spec_dir_abs "$E" "$TOP"`. `entry_spec_dir` is `ledger-lanes.sh`'s and is not defined in the launcher.
4. Give the real `au_cap_record_json` a row. With the gate's classifier line mutated to always print `delegable:plan-cap`, an inadmissible fixture (say, below the cap) must die at the record with nothing placed. The mutant that must turn it red is the record's own check of the arm's result removed. T8's stub row can stay for the `|| die`.
5. [OPTIONAL] In `prr_record_round`, capture the scan first and test it with a here-string (`s=$(prr_change_scan <<<"$PRR_FX")`, then `grep -q … <<<"$s"`), as `:174` does today, so the decision flag never depends on a pipeline's exit status.

## Round 3 — 2026-12-15 — REVISE_PLAN
decision: no
1. Account for the mutants keyed to the lines the `decider_gate` split moves. Either retarget `tests/smoke-autonomy.sh:544`, `:546`, `:548`, `:568` to the `decider_gate_pre` range and `tests/smoke.sh:6024` to the new `decider_gate "$k" answer "$E" --file "$st"` line, and list both files as modified in Affected Files (drop "unchanged" for `smoke-autonomy.sh`; HEF-91/HEF-92 still must stay green). Or keep lines `:182-187` inside `decider_gate` and give it an early-return mode that `answer_item` calls first, so those seds still match. State which, and have the task grep `tests/` for `decider_gate` and `answer "$E"` seds again.
2. Make the cap arm read the DECISION prefix from the log itself. In `au_cap_log_state`, a last round of the open segment whose findings hold the literal prefix anywhere (substring, as the question-file check does) refuses with the kind 1 "the last plan-review round asked for a decision" line. Add the clause to FR-005 in the spec. Add two T3 rows — a capped `decision: no` block with no `question_path`, and one whose question file was cut before the prefix — each refused with nothing written, and a mutant removing the log check. Correct the two Risks rows to name the log as what keeps this fail closed.
3. Extend T3's tag cases to what US3 states: a `{kind: 2}` tag, an unparseable tag (`{kind: maybe}`), two tags on one line, and an answered `{kind: 1}` question in `spec.md` are each refused with nothing written. Add the mutant `$2 != "none"` → `$2 == "1"` in `au_cap_markers`, which must turn the first two red.
4. [OPTIONAL] Say in `docs/install.md` (FR-015) and in the Risks row for `approve-as-is` that under `merge_by: auto` there is no merge form: the cap approval is in the entry's `answers[]` row and in the orchestrator's brief, not shown at a merge moment.
5. [OPTIONAL] Give a code-line estimate for `tests/smoke-autonomy-plancap-security.sh`, and name the split if it nears 500 (the launcher rows T10–T13 in their own part, since they use the `session-launch.sh` stub harness rather than the ledger fixtures).

## Segment — person answer — 2026-12-15 — cap 3
