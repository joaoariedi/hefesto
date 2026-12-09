# Plan review log — autonomy-followups
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-07 — cap 3

## Round 1 — 2026-12-07 — REVISE_PLAN
decision: no
1. Pin the checked folder instead of check-then-undo: in a subshell `cd "$qp"`, confirm `pwd -P` is inside the root, and place with `ln -n "$staged" "./$name"`. Keep `plan_regular_placed` (`-ef`, `-f`, not `-L`) and the undo as defence, and shrink Risks row 1 to match.
2. Cross-filesystem path: create and write the stage copy in one open (unguessable name plus `set -C`, inside the pinned folder) instead of `mktemp` then `>> "$t"`. Reword spec D4/FR-004 from "created by `mktemp`" to "created and written by one exclusive open under an unguessable name". If `mktemp` stays, record the reopen window as a residual with a threat model consistent with US1/US2.
3. Sketch 2: `jq … && printf …`, so a failed summary still returns 1.
4. Add smoke-plan-review.sh:331 to the re-targeted mutants; its sed text changes with Sketch 2.
5. Add rows and mutants: `-ef` (dest replaced after the link); the `rm -f "$2"` undo; cross-filesystem path with a swapped folder (nothing left outside, no stage file); a swap driven through `plan_question_write` by an `ln()` override, asserting the printed ledger path.
6. Add a budget row through `prr_question_tail_text` and `plan_question_write` (a summary near 7,600 bytes plus a long log gives a file ≤ 8,000 bytes), with a mutant on the `7600 -` arithmetic.
7. Scope the static no-`>>` guard to `hooks/`, and add a mutant that re-adds the append.
8. Add a `{KIND: 1}` / `{ kind : 1 }` CLR heading row (US3), and reword the messages at smoke-autonomy-review.sh:279 and :282 and the comment at ledger-autonomy.sh:308-310.

## Round 2 — 2026-12-07 — REVISE_PLAN
decision: no
1. Make the pin inode-true. Replace both `[ "$(pwd -P)" = "$3" ]` tests (entry and `plan_pinned_ok`) with the external utility, e.g. `[ "$(env pwd -P)" = "$3" ]`, which calls getcwd(). Add row R6: a `cd()` override that swaps `.questions` for a link outside before `builtin cd` and restores a real folder after it. Expect the ledger path printed and nothing outside; the mutant is external `pwd` put back to the builtin. If R6 passes with the builtin on Linux and macOS, record that in research.md and keep the builtin.
2. In `plan_stage_link`, refuse a short random suffix (a length/shape test). Add a row where `od` is overridden to fail (expect the ledger path and no `.stage.` file) and a mutant that removes the check.
3. Avoid the `:264` collision. Either write Sketch 4 as `l ~ /…clr-[0-9]+/ && !k1($0) { next }`, so a kind-1 heading falls through to the `{kind:` rule at `:337` and is held and emitted; or anchor both the `:264` sed and the new mutant to their own lines. State that `:278` is re-targeted and its `au_kill` moves to HEF-337.
4. List `smoke-autonomy-r3.sh:223` and `:247` as re-targeted mutants, with their new sed texts (`ln -n "$1" "./$n"`, and the absent-name line in `plan_stage_link`).
5. Fix the static guard to `prr_append_question_tail|>>[[:space:]]*"\$QF"`, so `plan-review-lib.sh:52` is not matched, and make the table and the sketch agree on its file scope.
6. Budget row: use a summary that leaves room for the index (the 4,000-byte one of `:349`) for the `## Round 20` assertion. Assert only `≤ 8,000` for the near-7,600 case. Check that the `76000` mutant turns the first one red.
7. Sketch 2: on the `jq` failure, remove the staged file the call created (test the name absent before the open), and have the failing-`jq` row assert the ledger folder is empty.

## Round 3 — 2026-12-07 — APPROVE
decision: no
