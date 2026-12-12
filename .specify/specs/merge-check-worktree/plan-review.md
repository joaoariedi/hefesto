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

## Round 1 — 2026-12-09 — REVISE_PLAN
decision: no
1. Replace fix 4's whole-word equality: for kind merge|train only, take requires every non-`gh pr merge` command of a repo to contain that repo's derived path as a path prefix (`<root>/<name>` then end of word or `/`) and dies otherwise — accepts `{repo_path}/sub` and `--flag={repo_path}`, refuses another hefesto-checks path, and refuses a pre-upgrade or hand-written action instead of running it in the shared clone. Define `checkwt_for_repo` or drop it.
2. Gate `checkwt_for_action`, `checkwt_verify_action` and `checkwt_drop_action` on scope.kind merge|train, as `scope_fetch` does, and read commands with the string-or-object form `train_heads` uses.
3. Add criteria and mutants (SC-017+, M17+) for: take rollback when a later repo fails; the scope-path refusal of change 1; heads re-verification (missing tree, wrong HEAD; merge and train outcomes); the 300 s bound (124 → "timed out after 300 s", tree gone); the chained EXIT trap (prior trap still runs, tree gone on an am_block exit); `checkwt_reason_text` (control characters, > 300 chars). Scope-path and sanitiser cases in tests/smoke-checkwt-security.sh; timeout cases use the scratch-hooks run-bounded.sh shim (tests/smoke-lane-driver-security.sh:107-114).
4. Add a Risks row and a security criterion for the unsandboxed checkout: a post-checkout hook planted in the clone's .git/hooks must not run at take or in auto-merge (mutant: neutral pins dropped for worktree add). Record the position on filter drivers — neutralise or refuse `filter.*.smudge|process` from the clone's local config for the worktree add, leave global config alone, extend the lane-lib comment to name the checkout class.
5. Complete the file list: the five helper functions the sketches use (checkwt_repo_dir, checkwt_for_repo, checkwt_drop_list, checkwt_am_cleanup, checkwt_trap_chain), plus commands/hef.orchestrate.md:256-257, docs/install.md:402-403 and docs/architecture.md:176 for the new pinned field.
6. Correct R5's count (about 311 code lines today) and keep the stop-and-report threshold.

## Round 2 — 2026-12-09 — REVISE_PLAN
decision: no
1. Replace the per-repo step-range attribution in `checkwt_for_action` with an action-wide rule for kinds merge|train: derive each head's path; die if any non-`gh pr merge` command carries none of the derived paths as a path prefix, or names another `/hefesto-checks/` path; create a worktree for each repo whose path some command carries. Drop `checkwt_repo_checks` (or, if kept, die when a command cannot be attributed). Add to SC-018: a hand-written `kind: train` scope with free step text and a check naming the shared clone is refused at take.
2. Run the same command rule in `checkwt_verify_action` (at heads), not only existence and HEAD, so an action taken before the upgrade stops there. Extend FR-013/FR-014 and SC-019 with that case.
3. Make `checkwt_sweep` remove nothing when `checkwt_open_heads` fails (check its exit code); add a case and mutant to SC-015 (an unreadable action file → the open action's tree survives).
4. Correct research.md's trust-boundary paragraph and R2: a lane check added with `--unsandboxed-command` runs outside the sandbox and now reads the PR's tree. Add a Risks row, say it in commands/hef.orchestrate.md:240 and the security paragraph of docs/quickstart.md, docs/quickstart.pt-BR.md and docs/install.md. Drop research.md's stale "a new part follows the same shape" line.
5. One complete SC-to-file table (every SC-001..SC-023 in exactly one file, agreeing with the spec's Validation Method column); split the main test file by path up front (auto-merge, lane/train, security) or add R5's stop-and-split rule for it; list every part in the tests/smoke.sh row.
6. Rewrite 8b's hang fixture: a `git` wrapper first on PATH that sleeps on `fetch` (shared with SC-013), not an origin URL.
7. `checkwt_filters_refuse`: `git config --local --includes --get-regexp …`, exit code above 1 → die. Split `checkwt_make` so each function stays at or under complexity 10.
8. State whether `scope_fetch`'s origin fetch is under FR-015's 300 s bound; bound it in scope_fetch/train_fetch or amend R4's sentence.

## Round 3 — 2026-12-09 — REVISE_PLAN
decision: no
1. Define `checkwt_repo_dir` for trains and make it fail closed: match each head's owner/repo against the board repos' origins (`am_origin_of`, case-insensitive), die on zero or more than one match; also die, or fetch there, when a head's repo is not one `train_fetch` fetched. State that SC-018's free-step-text train case is refused by `checkwt_cmds_ok` and that M18 turns that case red.
2. Route auto-merge's origin fetch through `checkwt_bounded` and `checkwt_reason_text` (timeout → "timed out after 300 s", failure → git's last line) so Sketch 5 agrees with FR-005, FR-015 and R4. Print the git subcommand, not `-C`.
3. Rewrite 8b/SC-020's wrapper to sleep only on the call under test: the refs/pull/<n>/head fetch for the lane case, the origin fetch for the auto-merge case; say which path each case drives.
4. Give take's refusals a way out: the message and the merge row of commands/hef.orchestrate.md name `ledger.sh request <id> --merge --supersedes <aid>` (or the train form) for a refusal that cannot be retried; replace "the lane can retry" in API Contracts; add a CHANGELOG/docs line to upgrade with no merge or train action taken (the 1800 s heads_ok_at window).
5. Extend SC-023 with two cases and two mutants: a filter defined in a file reached through [include] (mutant: --includes dropped); git config exiting above 1, forced by the fixture git wrapper (mutant: that exit read as "none").
6. State in 8c/SC-021 how the prior EXIT trap is installed (e.g. a scratch hooks copy with a trap injected before automerge_merge, as tests/smoke-lane-driver-security.sh does for mutated copies).

## Segment — person answer — 2026-12-09 — cap 3
