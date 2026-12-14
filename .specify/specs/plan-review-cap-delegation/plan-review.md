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
