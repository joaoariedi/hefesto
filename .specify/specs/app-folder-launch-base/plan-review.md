# Plan review log — app-folder-launch-base
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-25 — cap 3

## Round 1 — 2026-12-25 — REVISE_PLAN
decision: no
required: 1,2,3
optional: 4,5
1. Add a case citing `app-folder-launch-base/FR-008` that reads the three texts for the new rule (app items, `--prepare`, exit 75), with a mutant in the style of `wb_docs`. State that the six phrases `wb_docs` greps in `docs/hooks.md` survive the edit of row `:35`.
2. Add a case and a mutant for a failure of the app check after the claim: an app folder with no `.specify/` on `dev` ends with no owner, one failed run and no session. Mutant: `app_enter "$WT" launch_undo` → `app_enter "$WT"`.
3. In the case table, name the path or paths and the board each case runs on, with the expected exit code per path. `wb2_busy` is headless-only for exit 75 (`--prepare` exits 1 at `session-launch.sh:625`) and needs a run on a board with no `branches` block for FR-004, with a mutant that defers only on a configured board. `wb2_dry` and the `launch_undo` mutant are headless-only.
4. [OPTIONAL] Confirm that the mutant at `tests/smoke-spec-roots.sh:462` still has a case that kills it after the deferral. In Sketch 1 the only non-dry route to that line with a missing worktree is a dangling link, which `app_check` refuses first.
5. [OPTIONAL] Have `launch_undo` say in its message when the failed run could not be recorded, so a claim left held is visible.

## Round 2 — 2026-12-25 — APPROVE
decision: no
required: none
optional: 1,2,3,4,5
1. [OPTIONAL] Sketch 1: defer only on the first call (add `[ -z "$APP_LATER" ] &&` to the deferral condition), so a post-claim call that still finds no worktree fails through `app_check` and `launch_undo` instead of starting the session in `$TOP`.
2. [OPTIONAL] Risks table: add the claim-to-trap window (`session-launch.sh:727` to `:756`) now holding a checkout, with what a kill there leaves behind.
3. [OPTIONAL] Risks table and the changelog entry: say that on `--prepare` a leftover branch whose work is pushed is now reset to the integration branch, as a plain launch does.
4. [OPTIONAL] `wb2_gated`: on the app path, on both boards, also assert Nothing (`wb_nothing` plus `wb_no_branch`), so US3's human-gate clause has its own assertion.
5. [OPTIONAL] Add a memory-floor case for an app item (`HEFESTO_PROC_MEMINFO` low → 75, Nothing), or say in the table that `wb2_busy` stands for it.
