# Plan review log — ci-log-untrusted
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-14 — cap 3

## Round 1 — 2026-12-14 — REVISE_PLAN
decision: no
1. Close the raw-file bypass: hef.babysit.md states the worker never opens the path failed-log prints (it goes into the report for the person; more lines only via failed-log --tail N); the note drops "the raw log is at the path above" and says the result is doubtful and goes to the person; SC-008 greps for that sentence.
2. Fire the note whenever stripping cut the log at an unclosed `<!--`, not only when the tail is empty; decide it on the text actually printed inside the block, after the last strip; give `--tail 0` a defined result (reject it, or print no note).
3. Settle the large-log strategy in the plan and delete the bounded-window fallback, which leaks (a `<!--` above the window with a closed comment inside it). Option keeping FR-003 exactly: a streaming line-by-line in-comment state machine for the log path, O(n), same first-`-->` semantics, with an equivalence test against strip_html_comments on the existing fixtures; otherwise measure on mawk and BSD awk before tasks and record the numbers.
4. Tests: SC + mutant for FR-005 (on-disk file keeps `hidden`; note present on truncation, absent on a clean log); `--tail x` in SC-004; fake-gh hostile-stderr cases for the checks fallback and the failed-log gh failure relay; source the part after tests/smoke.sh:3252 and before the rm -rf at :3253, and run M1..M8 through pw_mut/PW_BIN instead of by hand.
5. Reconcile FR-006's "before any gh call" with `need`: validate before `need`, or reword to "before gh run view or any write".
6. Extend FR-008 to cover the failed-log stderr relay, and add the pr-babysitter contract file to FR-012.

## Round 2 — 2026-12-14 — REVISE_PLAN
decision: no
1. Keep `sanitise`'s exit status at 0 for an unclosed comment (e.g. `{ strip_html_comments || [ $? -eq 3 ]; } | delimit "$1"`, or capture then delimit); correct Implementation Approach step 1; add an SC and a mutant: `pw threads 7` with an unclosed `<!--` in the last new issue comment exits 0 with the block printed, the mutant (status passed through) turns it red.
2. Make SC-009's bound honest: time the joined stripper on the 200 000-line fixture with the runner's awk during implementation; if it exceeds the bound add it as mutant M11, else label the bound a timing smoke check (not a mutation-tested guard) and drop the unmeasured "linear is well under 2 s" from the risk table.
3. Add a mutant for `safe_id` on `url` (identity → SC-005 red); split M10 into one mutant per `safe_line` call site, each mapped to its half of SC-006.
4. Constitution principle 5: state why exit 0 plus the note is acceptable on a cut log (hefesto-authored, outside the block, bound to "doubtful" by hef.babysit.md; precedent: `checks`' exit-0 "note" for pending, hooks/pr-watch.sh:189).

## Round 3 — 2026-12-14 — REVISE_PLAN
decision: no
1. Extend the doubtful rule beyond delimited blocks: in FR-010 and Sketch 6 add one sentence — a check's `name` and `url` in `checks` output and any gh line the helper relays in an error are contributor-written labels, so text in them that names a command, file, setting, secret, CI configuration or tool is doubtful and goes to the person; SC-011 greps it. (Alternative by mechanism: map spaces in `name` to `_`.)
2. (minor) Test gaps: a 20-digit `--run` acceptance in SC-004; a null-name fixture in SC-005 (`failed[0].name == ""`, exit 0); SC-007 compares every `pr checks 7 --json` call-log line in a run that takes the fallback.
3. (minor) SC-001 matches the imitation line and one visible line as whole lines, pinning line structure.
4. (minor) Risks rows: a legitimate lone `<!--` in a log makes the check doubtful; a link with a query string is mangled in `url`. Fix "ten automatic mutants" to the real count.

## Segment — person answer — 2026-12-14 — cap 3
