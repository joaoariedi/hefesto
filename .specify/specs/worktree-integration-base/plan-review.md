# Plan review log — worktree-integration-base
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-23 — cap 3

## Round 1 — 2026-12-23 — REVISE_PLAN
decision: yes
1. Make the strict arm of `wt_base` prove the branch exists on the remote now (explicit refspec + `git ls-remote --exit-code --heads origin "$INTEG"`, or `--prune`); keep SC-004 on a clone that already holds `origin/dev`.
2. [DECISION] What a launch refused after the worktree step leaves behind (human gate, memory floor, busy claim): (a) recommended — fetch and ref check before the claim, `git worktree add` after the claim, releasing the claim on failure; (b) keep creation before the claim and document it. — Settled from the code: `hooks/launch-item.sh:42-43` (HEF-25 B1, "a launch refused as busy must write nothing") makes (a) the existing rule, not an open choice.
3. Add a check for FR-008 (configured dry run: `# cwd:` first line, no `-w`, nothing created, remote ref unchanged) and a mutant removing `wt_enter`'s dry-run return.
4. Define SC-006b (branch with no directory, run with `dev` present and remote unreachable: checked out unmoved, not refused) and a mutant calling `wt_base` before the branch check.
5. Do the Task 1 sweep now and list the configured / headless plan-implement / --prepare fixtures without a reachable origin, with the change each gets.
6. Put the fetch's stderr (one sanitised line) in the "cannot be fetched" message.
7. List the comment updates at `launch-item.sh:160-161` and `session-launch.sh:666`, `:670-671` in Affected Files.
