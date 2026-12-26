# Plan review log — relaunch-own-work
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-26 — cap 3

## Round 1 — 2026-12-26 — REVISE_PLAN
decision: no
required: 1,2,3
optional: 4,5
1. Make the check before the claim agree with `app_check` on links: `app_check` (`hooks/launch-item.sh:233-235`) refuses only a link that resolves outside the worktree, so requiring `cat-file -t` = tree refuses a layout that launches today. One way is `git cat-file --batch-check='%(objecttype)' --follow-symlinks <<<"$ref:$APPDIR/.specify"`, accepted only when the output is exactly `tree`. Correct D4, the Sketch 2 comment, and the spec's US2 edge and SC-004 to say "a link that leaves the repository".
2. Change `wb3_noapp` to match. A `.specify` link that leaves the repository exits 1 with nothing claimed. A link to a folder inside the repository launches as today. Register a mutant for each: `--follow-symlinks` removed, and `= tree` turned into `!= ""`.
3. Cover the folder that was deleted by hand while `origin/<integration>` holds all of the recorded branch (`wt_add` fails after the claim, `hooks/launch-item.sh:275`). Either make the launch start there, with a case on the app and `--prepare` paths, or refuse before the claim and name `git worktree prune`. If it is left as it is, say so in the spec's "Out of scope" and qualify US1's edge.
4. [OPTIONAL] Correct the first Risks row: a session is denied `git branch -D` (`hooks/block-destructive-commands.sh:223`), so deleting a squash-merged branch is the person's step. Say the same in the `docs/hooks.md` sentence, so the orchestrator reports it instead of retrying.
5. [OPTIONAL] Add a mutant that moves the `--prepare` check after its claim (the sed of `:430`) and runs on `wb3_noapp`. The planned one covers only the headless path.

## Round 2 — 2026-12-26 — APPROVE
decision: no
required: none
optional: 1,2,3,4,5
1. [OPTIONAL] In `wt_ahead`, also treat a non-zero `rev-list` exit status as "has work", so a comparison that dies without output still refuses. Let the fake git in `wb3_failed` exit non-zero with no output to cover it.
2. [OPTIONAL] In `wb3_docs`, have each mutant cut only its own sentence, as `wb_doc_cut` does at `tests/smoke-worktree-base.sh:269`. Register the new helper with `mut_helper`.
3. [OPTIONAL] State in the case table that each half of `wb3_command` starts from a fresh fixture. Also state that `wb2_planned` takes the board as a parameter, defaulting to `$WB_DEV`.
4. [OPTIONAL] In the new changelog entry, say that a leftover the entry does not record is now reset even when it holds the item's spec, provided `origin` holds its commits.
5. [OPTIONAL] Word the app-folder refusal so it also covers a `.specify` link that leaves the repository, for example "has no .specify/ folder inside the repository on origin/dev".
