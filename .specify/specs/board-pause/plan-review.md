# Plan review log — board-pause
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-31 — cap 3

## Round 1 — 2026-12-31 — REVISE_PLAN
decision: no
required: 1,2,3
optional: 4,5
1. Add `tests/fixtures/lane-driver-relay.txt` to Affected Files, with the new `pause_read` lines and the changed `idle` line of `report`. Without it, the static check at `tests/smoke-lane-driver-relay-security.sh:99-100` fails.
2. Make `pause` refuse an empty or missing `--until` value, by recording that the flag was given instead of testing the value for emptiness. Add `--until ""` and a trailing `--until` to the FR-003 test row, with a mutant.
3. State what `pause` does when the existing record is damaged. Failing and naming the file, nothing written, matches `claim`, `resume` and `paused`. Put it in the API table and add `pause` to the NR-001 test row.
4. [OPTIONAL] In `pause_line`, treat an existing `pause/` folder that cannot be searched as an error, so NR-001 also holds there.
5. [OPTIONAL] In `commands/hef.orchestrate.md`, have the brief under a pause with an end time say that work starts on the first orchestrator pass after that time, since no driver is running to notice it.

## Round 2 — 2026-12-31 — REVISE_PLAN
decision: no
required: 1
optional: none
1. In Sketch 3, put the two words before `reopen` in `is_person_sub` (`…|fold|supersede|pause|resume|reopen|prioritize) return 0 ;;`), and say that the text `|reopen|prioritize) return 0` stays because `tests/smoke-next-priority-security.sh:108-109` mutate it. The alternative is to add that test file to Affected Files and update both patterns.

## Round 3 — 2026-12-31 — APPROVE
decision: no
required: none
optional: none
