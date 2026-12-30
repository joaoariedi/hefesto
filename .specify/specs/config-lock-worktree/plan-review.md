# Plan review log — config-lock-worktree
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-28 — cap 3

## Round 1 — 2026-12-28 — REVISE_PLAN
decision: no
required: 1,2
optional: 3,4
1. Correct D3 and the Risks row "The printed command succeeds", and extend `wb4_reason`: on a configured board with a leftover `worktree-HEF-1` that has no work of its own and the ref-lock cause, the command as printed must not leave a worktree on the old commit that the next launch enters. Give `wt_add_refuse` the rule for an existing branch that is not at `$3` (for example, print the plain form only when the branch resolves to the base, and otherwise say that the worktree it makes must be removed before launching again), still without `-B` or `-f`. Add the mutant for that rule.
2. Add to `wb4_reason` an assertion that the launcher's output carries none of git's text for the failed add (git's `fatal:` line, or a marker planted where git echoes it), with a mutant that drops the `>/dev/null 2>&1` of a `wt_add` call. This covers FR-004's "git's own output is not relayed".
3. [OPTIONAL] Add a mutant that cuts `--no-track` from the printed `-b` command; the "no upstream" check in `wb4_reason` catches it.
4. [OPTIONAL] Have `measure.sh` run one more pair without `--settings worktree.baseRef` and without moving `origin/HEAD`, so FR-006 also covers the headless launch on a board with no `branches` block.

## Round 2 — 2026-12-28 — REVISE_PLAN
decision: no
required: 1,2
optional: 3,4,5,6
1. Add a case (or an arm of `wb4_reason`) for the third call: no `branches` block, a leftover `worktree-HEF-1`, and a cause that makes the plain add fail. Assert the "cannot add the worktree" sentence, the plain command as printed (it fails, then works once the cause is gone, at the leftover's commit), and no `fatal:` line. Add its mutants: the refusal reverted to the bare sentence, and `>/dev/null 2>&1` cut from that call. In `wt_add_refuse`, use `${3:-HEAD}` in the `-b` form so a missing start cannot abort under `set -u`.
2. Make the `master` run of `wb4_base` able to kill "`master` left out": commit two item files in two commits and assert that `pr-files` lists the first one (or assert that `pr-commits` shows both).
3. [OPTIONAL] In D5's message, also cover a folder git still lists but that is gone (`git worktree prune`), after confirming with git that `-B` refuses in that state.
4. [OPTIONAL] Run the launcher under `LC_ALL=C` in `wb4_reason`, or plant a marker in what git echoes, so the two redirect mutants die in any locale.
5. [OPTIONAL] Run one arm of `wb4_locked` without the lock, with the same checks on the config and the upstream.
6. [OPTIONAL] Have `measure.sh` say that a failed control arm means "no result", and name in the plan that the orchestrator or the person runs it outside the sandbox.

## Round 3 — 2026-12-28 — REVISE_PLAN
decision: no
required: 1
optional: 2,3,4
1. Give FR-006 a check that cites `config-lock-worktree/FR-006`, and settle the order. Add a case (with its cut mutant) that reads the HEF-95 item wherever it sits under `tasks/` (the item moves between files) for the measured result and the Claude Code version. Replace "the pull request's description says that FR-006 is open" with: the measurement is run and written before verify, and when the builder is refused `claude` it ends blocked on that step instead of opening the PR. Without this, `req-coverage` reports FR-006 UNCOVERED and verify fails. A case that only runs `measure.sh` against the fake `claude` would cite the id without proving the requirement.
2. [OPTIONAL] Add an arm to `wb4_base`: local `main` one commit ahead of `origin/main`, the branch cut from local `main`, and `pr-files` does not list that commit's file. Add the mutant "`pr_base` asks only `origin/<b>`". This covers US2's edge and the second Risks row.
3. [OPTIONAL] In `wt_add_refuse`, add `2>/dev/null` to both `git rev-parse` calls, so a broken ref cannot put git's text into the launch output (FR-004).
4. [OPTIONAL] Name the cut helper for the two CHANGELOG mutants: `wb3_doc_cut` re-runs `wb3_docs` by name (`tests/smoke-relaunch.sh:247`), so it needs the case as a parameter or a `wb4` twin.
