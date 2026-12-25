# Plan review log — item-heading-owner
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-24 — cap 3

## Round 1 — 2026-12-24 — REVISE_PLAN
decision: no
required: 1,2
optional: 3,4,5,6,7
1. Give FR-006 and FR-008 a citing check in `tests/smoke-item-lookup.sh`, and update the Affected Files row and Test Plan. For FR-008, grep `docs/hooks.md` and `CHANGELOG.md` `[Unreleased]` for the rule and the refusal, in the manner of `tests/smoke-next-priority.sh:394-403`. For FR-006, a behaviour check citing `item-heading-owner/FR-006` that can fail, such as a github-project config answering `--item` through `body_of`'s github branch. Without both, `req-coverage` exits 1 at verify.
2. Add a check and a mutant for D4's stale-line guard. One workable shape is `il_stale`: run `--mark` from a mutant hooks folder whose `item_column` returns the line off by one, and assert a non-zero exit, no temp file left, and unchanged column hashes. Then register a mutant that drops the guard and must turn `il_stale` red. Make the die message for this case say the line no longer holds the id and to run again, not the generic "rewriting … failed".
3. [OPTIONAL] Make the D4 guard ownership-strength (`$0 ~ h` and the id is the heading's first id) rather than `index($0, id)`. Apply the same check to line `n` in `item_body` and `item_kind`, dying on a mismatch, so a concurrent edit gives a refusal and never another line's text.
4. [OPTIONAL] Consider one awk per file for `column_headings` (`$0 ~ h`, strip `^#+ *`, `match(text, idp)`, pattern via `ENVIRON`). It removes the two-stream join and the unverified BSD `grep -no` dependency, and cuts a lookup to four processes. The cost is that the id engine moves from `grep -E` to awk, which matters only for a custom `id_pattern` using GNU escapes. If the grep join stays, say so in D1.
5. [OPTIONAL] Extend `il_own` to AB-1 in BACKLOG and in DONE (text and priority only for DONE, since FR-010 refuses the kind), matching US1's edge.
6. [OPTIONAL] Write out the sed for the three "back to the mention test" mutants in the Test Plan, as Sketch 5 does for the first-id guard.
7. [OPTIONAL] Rename the lookup (for example `owned_heading`) so it does not share a name with the `item_heading` config key.

## Round 2 — 2026-12-24 — REVISE_PLAN
decision: no
required: 1,2
optional: 3,4,5
1. In `mark_item`, run the ownership check on the bytes the rewrite read. Let the awk write the temp file first, then run `check_owned` on line `at` of that temp file (leading marker tokens do not change the first id). On a refusal, remove the temp file and exit before the `mv`. Replace "runs `check_owned` before it creates its temp file" (plan.md:74) and Sketch 4's line :167. Keep M10 and the "no `.mark.*` left" assertion pointed at the new placement. Add no second guard inside the awk.
2. Extend `il_stale_case` with a layout where the shifted line is another item's heading that mentions the id (`## AB-1 — P3 the first one` directly above `## AB-2 — P0 the follow-up of AB-1`). Add a mutant in which `check_owned` accepts a heading that mentions the id, and require red for `--item-raw`, `--item-kind` and `--mark`. Update the Constitution 3 line to name it.
3. [OPTIONAL] State the "board changed during the read" refusal in spec.md as an edge-case FR, and cite it from `il_stale_case` and M7-M10 instead of FR-001/FR-004.
4. [OPTIONAL] Add a Risks row for the `status-board.sh` budget: the builder counts code lines after step 2 of Quick Start, and `heading_places` and `check_owned` move to `board-mark.sh` if the count passes 500.
5. [OPTIONAL] Add one `--item-repo AB-1` assertion on the external board to `il_own`. In the builder notes, list the comments to reword (`status-board.sh:176`, `:189-190`, `:221-222`, `board-mark.sh:11`), and read `column_items` with a form that keeps trailing tabs in the heading text.

## Round 3 — 2026-12-24 — APPROVE
decision: no
required: none
optional: 1,2,3,4,5
1. [OPTIONAL] Give the marker-matches-`id_pattern` case its own refusal in `mark_item` before the temp file, for example "marker `<m>` matches id_pattern — choose another marker", instead of the "run it again" text. Add one check for it in `il_mark` and one sentence to the `docs/hooks.md` row.
2. [OPTIONAL] Add a three-line `il_list` asserting the exact `--list todo` output on `il_own`'s board, and register M1 against it as well (`np_killed status-board.sh … il_list`), so FR-001's "same code" clause has a check that goes red alone.
3. [OPTIONAL] In `il_two`, compare the refusal with its exact literal line (`… 2 headings have AB-1 as their first id — TODO.md:3, DOING.md:7 — …`) rather than asserting that heading text is absent.
4. [OPTIONAL] Print the configured column name (`$(col "$c")`, already in the hit row) rather than `basename` in `heading_places` and `check_owned`.
5. [OPTIONAL] Correct the `status-board.sh` line references in plan.md and research.md (`:174`→`:176`, `:219-220`→`:221-222`, `safe_list :267`→`:268`, `col:391`→`:393`, `item_kind:229`→`:233`, `ledger-priority.sh:268`→`:257`).
