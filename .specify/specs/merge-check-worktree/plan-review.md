# Plan review log — merge-check-worktree
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-09 — cap 3

## Round 1 — 2026-12-09 — REVISE_PLAN
decision: yes
1. Bound the sweep and the drop: refuse unless `hefesto-checks` is a real directory whose physical path is `<common>/hefesto-checks`; act only on names matching the two patterns; never follow a symlink entry. Add mutants for each and put the cases in `tests/smoke-checkwt-security.sh`.
2. Hold the auto-merge trap's paths in globals (as `RECIPE_TMP` does) and chain the existing trap. Keep SC-005 "pass + merge" asserting that the directory and the `git worktree list` entry are gone.
3. Make `checkwt_make` drop an existing path under the bounded root before adding, and make `checkwt_for_action` drop everything it created when a later repo fails.
4. In `checkwt_for_action`, die when the action's commands name a `/hefesto-checks/` path that the re-derived path does not equal.
5. Fix the file list. Either name every fixture list (`tests/smoke.sh:2044, 2067, 2290, 2535, 2788, 3217, 3347, 3397, 3491, 3801, 6168`; `tests/smoke-lifecycle.sh:159,164`) plus `docs/hooks.md:46`, or fold the functions into `ledger-recipes.sh` and drop the new part.
6. Plan the `heads` re-verification from spec D2 (worktree exists and `HEAD` is the pinned sha, else `merge_stop` or die), or record why `take` alone suffices.
7. Add criteria and mutants for the PR-ref fetch succeeding, the FR-003 guard, FR-009 and sweep ownership.
8. Update the preview note at `ledger-automerge.sh:216` and `docs/quickstart.md:283` to say the checks run in a worktree of the PR's head; correct research.md's trust-boundary line.
9. Bound the auto-merge fetch and worktree creation with `AM_TIMEOUT`.
10. [DECISION] Lane-path checks that do not name `{repo_path}` still run in the shared clone: refuse them at `request --merge/--train`, or keep them and document the difference from auto-merge in FR-011.
11. [DECISION] FR-010 keeps existing merge-auto grants valid although their unsandboxed checks now run in the PR's tree: keep that, or change the preview so the person re-grants once.

## Segment — person answer — 2026-12-09 — cap 3
