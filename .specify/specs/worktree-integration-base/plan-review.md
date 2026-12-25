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

## Segment — person answer — 2026-12-23 — cap 3

## Round 1 — 2026-12-23 — REVISE_PLAN
decision: no
(reviewer run on opus: the fable-pinned code-reviewer hit the Fable spend limit, resets 2026-12-28)
1. Add `tests/smoke.sh:4463-4464` (configured ops OPS-2 dry run asserts first line `# cwd: $eb_ops`) and `:4584-4585` (mutant 5 checked via `-w OPS-2` on the configured item) to the sweep table with their changes; remove the claim that no other configured launch fixture exists.
2. Test the post-claim creation failure (`.claude/worktrees` as a regular file → exit ≠ 0, claim released, "worktree failed" run, no branch) plus a mutant `wt_make: wt_add wt_undo → wt_add die`.
3. Add the SC-007 "existing worktree" mutant: configured arm before the existing-`$WT` arm, caught by SC-006.
4. `wt_enter` does `cd "$TOP"` as the `-w` arm does at `:669`.
5. Run the configured pre-claim check after the human gate (`:693-695`) and before the run-survival re-exec (`:707`), or say why not.
6. Name in the risk table what a launcher-made worktree does not get from `claude -w` (worktree hooks, `.worktreeinclude`), with app/--prepare as precedent; fix "M1..M11" → "M1..M12".

## Round 2 — 2026-12-23 — REVISE_PLAN
decision: no
(reviewer run on opus: the fable-pinned code-reviewer hit the Fable spend limit, resets 2026-12-28)
1. Failed creation must not leave a branch: T001 proves what `git worktree add -b` leaves when the path cannot be made (SC-013 fixture); if the branch is left, `wt_add` deletes a `worktree-$ID` it just created before calling its fail-fn, plus a mutant removing the delete (caught by SC-013); otherwise record the evidence.
2. Scope the app arm in the spec: amend FR-006's last sentence and the risk table — `app_enter` (pre-gate, pre-claim) keeps its placement, strict only via `wt_add`; a refused app launch may still leave a worktree and may report the remote before its human gate; name the follow-up item (or route `app_enter` through the same `wt_check`/`wt_make` split).
3. Correct the cwd claim: `advance` runs from `$WT` once `wt_make` ran (or move `wt_make` after `:719` and say what an advance failure leaves).
4. Test the fetch-failure refusal (ls-remote succeeds, explicit-refspec fetch fails → "cannot be fetched", nothing created) and add a mutant dropping that fetch's `|| "$1"`.
5. Test the D3 fallback: `refs/remotes/origin/HEAD` removed → the message says "the default branch", never an `origin/`-prefixed name.

## Round 3 — 2026-12-23 — REVISE_PLAN
decision: no
(reviewer run on opus: the fable-pinned code-reviewer hit the Fable spend limit, resets 2026-12-28)
1. `wt_undo` passes `--pid "$$"` to `ledger run` (as the trap `:743` and the final run `:756` do); without it `ledger.sh:754-756` never clears a headless owner, so FR-006/SC-013 fail and M13 is equivalent. Correct Sketch 2's "copies undo's call exactly".
2. SC-015: push a new `dev` commit to the bare remote first so the explicit fetch must take `refs/remotes/origin/dev.lock` (an up-to-date ref takes no lock); pin fixture repos to `--ref-format=files` or state it.
3. Guard the failure cleanup with the old value: `update-ref -d refs/heads/worktree-$ID <base oid>`, so a concurrent app-arm launch's branch is never deleted.
4. Initialise `WT_NEW=""` at `:281` next to `APP_CWD=""`; `wt_check` refuses through a fail-fn that `rm -f "${RFC_PIN:-}"` before `die`.
5. Risk table: (a) every post-claim step runs from `$WT`, `repo_config` reads the worktree's tracked `project-status.json` (app-arm precedent); (b) up to three remote round trips per configured launch.
6. State each refusal's exit code — recommended 75 for "cannot be fetched" (transient), 1 for "does not exist" (config error); SC-005/SC-004 assert them.

## Segment — person answer — 2026-12-23 — cap 3
