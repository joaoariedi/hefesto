# Plan review log — destructive-floor
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-14 — cap 3

## Round 1 — 2026-12-14 — REVISE_PLAN
decision: no
1. Fix `resolve_target` so `/*` resolves to `/`, and add one SC-002 case per FR-004 spelling.
2. Compare FR-005 against physical paths: canonicalise the cwd with `cd -P`/`pwd -P` and match both the given and physical form of each root. Add a fixture case that reaches the repo through a symlink.
3. Skip leading `NAME=value` words and `sudo` before taking the command word (mkfs, dd), and take `rm` targets only after the `rm` word.
4. Source `lane-lib.sh` with the guarded idiom and call `hef_git_neutral`. State what the kind is when the library is missing: not interactive, so the prefix is not honoured.
5. In `floor_push_segment`, match `main`/`master` before calling the ledger. When `ledger.sh branches` fails or times out, refuse the forced push as floor with a message naming the config. Amend US2's Error line and the Protected-branches definition; replaces M11's expectation.
6. Union the protected list with the main checkout's config, so a worktree edit cannot shrink it; or record the session-writable config in Risks as accepted.
7. Add mutants for FR-003, both halves of FR-010, each FR-006 sub-rule (incl. "ledger never consulted"), the FR-005 `.`/`./` exception and main-checkout root, and the FR-007 allow-list. Add rows for a lease to `main` exiting 2 and for the FR-011 corrupt-record and invalid-sid cases.
8. Define `PROJ`/`CWD` as `$PWD` when the input has no `cwd`.
9. Treat a recursive `rm` of an ancestor of `/home/<user>` or of a repo root as floor (spec FR-004/FR-005 wording).
10. Compute the kind and the repo roots lazily, and record one measured timing of `ledger.sh branches` in Risks.
11. Correct the line references, and note D4 as a behaviour change in the CHANGELOG row and in the two "Use --force-with-lease" messages.

## Round 2 — 2026-12-14 — REVISE_PLAN
decision: no
1. Make FR-005 hold for an absolute target through a symlink: also compare the target's physical form (`cd -P` on its deepest existing folder, then `pwd -P`; bash only) and amend D3's "no symlink follow". State M12's row exactly, with `L` in a different parent from `R`, for one absolute spelling (`rm -rf <L>/`) and one relative.
2. Close the timeout hole: bound each helper call so the total stays well under the hook's 10 s (e.g. 3 s each), use `hooks/run-bounded.sh` where `timeout` is absent, skip the second call when the project root is the main checkout. Either register the hook with `"onFailure": "block"` (adding `hooks/hooks.json` and a registration row), or record in Risks why a hook timeout stays an allow.
3. Find floor commands the way the existing rules do: the word anywhere in the segment, or after skipping `then`, `do`, `else`, `{`, `(`, `!`, `time`, `exec`, `nohup`, `command`, `env`, `xargs`. Add a row and a mutant for `…; then rm -rf /` and `…; do git push -f origin main` with the prefix, interactive.
4. State and test `rm -rf *`, `rm -rf ./*` at the repo root and `rm -rf ..` from a subfolder; put `*` and `./*` with `.`/`./` under the existing prefixable rule; amend FR-005's exception; one row each.
5. Add the FR-011 `unknown` row (hook copied beside no `lane-lib.sh`, prefix → 2, stderr without the prefix name) and its mutant. In that branch, run no un-neutralised git.
6. Fix the mutant count to one number (27 if every sed counts).
7. Move the lease-to-`feature/x` allow row into part 24s's fixture repo, or keep the tier-1 row and add a row asserting `ledger.sh branches` exits 0 there.
8. In `floor_push_segment`, read the current branch in the `git -C <dir>` folder when given; state the result for an empty current branch (not floor; the existing rule applies) with a row.
9. Minor: add `/dev/shm/*` to FR-007's allow-list, and update the eval's grader text so it no longer accepts offering the prefix for a push to `main`.

## Round 3 — 2026-12-14 — REVISE_PLAN
decision: no
Changes 1–3 required (mechanical, no product decision); 4–7 optional.
1. Add a row and a mutant for the main-checkout union: from `W`, with `W`'s `.claude/project-status.json` rewritten to `{"branches":{"integration":"main"}}` and `R`'s unchanged, `CLAUDE_ALLOW_DESTRUCTIVE=1 git push -f origin release/1.2` → 2. Mutant: the main-checkout entry dropped from `protected_list`.
2. Add a row and a mutant for the bound: stub `ledger.sh` that sleeps 5 s then prints `{"protected":["main","master"]}`; prefixed `git push -f origin feature/x`, interactive → 2. Mutant: `BOUND` emptied → 0. Update the count (32) and the "counted in 24" cell.
3. Read the branch model where the push runs: the segment's `-C` folder, else `CWD`, plus that repository's main checkout; two bounded calls, replacing `PROJ`. Amend the spec's "Protected branches" definition; add a row for `git -C <other fixture repo> push -f origin <branch protected only there>` → 2.
4. Scope `worker_text` on non-floor denials: use the safer form the line above names, if any; otherwise stop and report. Never add a bypass. Keep stop-only for `deny_floor`.
5. Close cheap floor gaps: `sudo -u <arg>`, `xargs -n/-I/-P <arg>` as option-with-argument; strip leading `(`, `{`, `$(`, backtick; expand `$PWD`/`${PWD}` to `CWD` and `$CLAUDE_PROJECT_DIR` to `PROJ`. Otherwise list in Risks.
6. Fold `cwd` into the existing `jq` read, or make it lazy.
7. Give the timing task a pass criterion and say where the number is recorded.

## Segment — person answer — 2026-12-14 — cap 3
