# Plan review log — merge-commit-delta-gates
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-09 — cap 3

## Round 1 — 2026-12-09 — REVISE_PLAN
decision: no
1. Fix Sketch 4's base-file fixture so `big.py` really has 543 lines of code and 3 markers (fl_gen writes to its own argument, tests/smoke.sh:1451), e.g. `fl_gen big.py 540; printf 'v # LIZARD_VIOLATION\n%.0s' 1 2 3 >> big.py`; assert the fixture counts 543 so a wrong fixture fails loudly.
2. Require that every US3 resolution meant to catch M2/M3 has the target count but content differing from every parent's blob; assert `git rev-parse :big.py` differs from `MERGE_HEAD:big.py`.
3. Prove each of M1's two edits applied separately, not with one `cmp -s` over the copy.
4. Say how the octopus case is built (a second id appended to a real conflicted MERGE_HEAD, as tests/smoke-publish-commit.sh:107 does) and mark it as D8's one exception.
5. Name the M3 fixture (HEAD the worse parent: HEAD 2, MERGE_HEAD 0, resolution 2) and plan or record why US2's "empty MERGE_HEAD everywhere" check is covered by the existing gate cases.
6. Add `git merge --squash` to the spec's Out of Scope with one line why.
7. Note the pre-existing vacuous test at tests/smoke.sh:1456 (same fl_gen redirect mistake) as outside scope; flag it to the person.
(Also non-numbered: note the working-tree `now` vs index identity mismatch; symlink lane-lib.sh and host-limits.sh beside mutant copies.)

## Round 2 — 2026-12-09 — REVISE_PLAN
decision: no
1. Rebuild T4 so the identity match is on the SECOND MERGE_HEAD line (spec US1 octopus edge): commit a big.py variant on a side branch worse than every other parent, stage it with `git checkout side -- big.py`, append the side commit's id after main's line in the real MERGE_HEAD, expect rc 0; add a fifth mutant that reads only the first MERGE_HEAD line and must turn T4 red.
2. Name the T2 runner variant: `git -C <dir> commit` with cwd set to an unrelated temp dir.
3. Name M4's exact sed edit (e.g. `[ -f "$dg_mh" ]` → `false` on the detection line) so its cmp -s proves detection is off.

## Round 3 — 2026-12-09 — APPROVE
decision: no
