# Plan review log — ledger-repo-refile
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-09 — cap 3

## Round 1 — 2026-12-09 — REVISE_PLAN
decision: no
1. Add `hooks/lane-lib.sh` to Affected Files: `--repo` joins the `release|record` list in `is_person_sub` (`:66`), so `tests/smoke-signatures.sh:199-203` stays green and a stage lane's unsigned `record <id> --repo` is refused at the hook and at `caller_gate`. Correct the `research.md` Open Questions line that says no change is needed, and add `ask|ledger.sh record HEF-1 --repo x` rows (signed and unsigned) to `sg_rows`.
2. Filter actions by `.entry == $id` in both `refile_withdraw_merges` and the `taken` precondition (the `forward_merge_action_refuse` shape), not by filename glob alone. Add a test with an entry whose id extends the moved one (`X-1-A7`) holding a pending merge action that must survive.
3. Add mutants for the owner check and the `taken`-action check, and preferably the standalone and same-repo checks. Make every SC-002 row valid in all other respects and assert its message, so no refusal passes on a different guard. Update the Principle 3 line to say what is covered.
4. State the `take` race in Risks. Either accept it as a named limit (as the `forward_commit` comment does for `record`/`block`), or re-read each action's status after the withdraw and die if one is now `taken`.
5. Reconcile the function list (`refile_preconditions`) between Affected Files and Sketch 2. Make the event note and success line report only what was cleared ("nothing to clear" for US2's edge), with one wording in API Contracts and Sketch 3. Add `|| exit 1` after `store_consume`.
6. Extend FR-012's file list with `docs/install.md:603`, and add one line in `commands/hef.orchestrate.md` naming the re-file as the person's option when `unblock --merge-sha` dies "not in this clone" on an external board.

## Round 2 — 2026-12-09 — REVISE_PLAN
decision: no
1. Make every `refile_merge_actions` call site fail closed, in the shape of `forward_merge_action_refuse`: assign first, then `|| exit 1` (or `|| die`), then test the value. Apply it in `refile_preconditions`, in `refile_withdraw_merges` and at the post-write re-read. Add a US3-style case: an invalid JSON file in `actions/` → non-zero exit, entry and actions byte-identical.
2. Test the post-write re-read through the M7 copy: assert `.repo` changed, the exit is non-zero, and the message names the taken action and `action stop`. Add a mutant that removes the re-read (the same call then exits 0), and list it in FR-011/SC-004 (11 mutants). State M7's assertion as "the entry moves", not "the call passes".
3. Rewrite the "Named limit" Risks row and the "Why this shape" line of Sketch 3: the re-read catches only a take that lands before it; the usual interleaving ends with exit 0 and the action `taken`; what bounds the damage is the consumed approval, because `try_grant` (`hooks/lane-guard.sh:293`) gives a consumed approval no command grant. Add a test that after a re-file the withdrawn action's approval has `consumed_at` set (SC-003 already asks for it; name it as the race's mitigation).
4. Add a `done` (or `stopped`) merge action of `X-1` to the US2 fixtures; it must be byte-identical after the move.

## Round 3 — 2026-12-09 — REVISE_PLAN
decision: no
1. Sketch 4 / Affected Files (`hooks/lane-lib.sh`): place `--repo` so `tests/smoke-signatures.sh:206-207` still applies, e.g. `--reviewed-by-human|--repo|--body-file|--body-from-board|--rfc) return 0`. Do not edit that test's grep.
2. Sketch 1: initialise `HAVE_REPO=0; RREPO=""` with the other `record` variables (`hooks/ledger.sh:762-763`), and end the hand-off with `exit $?` (or `repo_refile … || exit 1; exit 0`).
3. Correct "exactly two things" in Research Notes and add a Risks row for `.worktree` (`session-launch.sh:272-275`) and `.spec_root` (`hooks/ledger-lanes.sh:274-275`). Have the success line and the `docs/hooks.md` row name a recorded `.worktree`/`.branch`/`.spec_root` as kept, with the `record` option that re-records each.
4. Tests: give one refusal case (the owned entry, say) an approved merge action, and `cmp` its approval-store record before and after (FR-005).
5. Principle 3 line: state that the in-lock `refuse_closed`, the in-repo check and the empty-name check carry no mutant and why, or drop the redundant in-lock `refuse_closed`.

## Segment — person answer — 2026-12-09 — cap 3
