# Plan review log — next-priority
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-14 — cap 3

## Round 1 — 2026-12-14 — REVISE_PLAN
decision: no
1. Resolve FR-013 against FR-016: exempt the orchestrator role from `own_lane_check`, and run the build-lane validation only for `--stage build`, so `--lane <planner|deployer>` passes with plan/deploy. Amend FR-013 and add a test for each.
2. Make the refresh reachable. Change `hef.orchestrate.md` step 1 to call `register` for every non-terminal entry's id each pass, not only ids with no entry, and delete the "existing entry is left untouched" sentence there. State that only `todo` ids are newly registered, so backlog items do not become dispatchable. Add this to FR-016.
3. `steer_apply`: take `claim_lock`, read the entry inside it, and write only when one of the three fields differs. Skip entries with a live owner. Check existence and done phase before `steer_read`. Add `|| exit 1` after every `write_entry`. In `prioritize_cmd`, read `E` under the lock and write the event before the list.
4. Fix `item_priority`'s heading path so no token gives exit 0 with empty output (capture into a variable, then print), and add the mutation and assertion for it.
5. Take lane names from `HEFESTO_LANE_MAP` when set, as `ledger lanes` does. Either pin the repo lists in the settings env through `hefesto-setup.sh` (with drift detection as at `:473`), or state in the plan that repo routing is not a boundary and why.
6. Read steering with one board read per item: one internal mode or one `body_of` shared by the three parsers. Keep the three public flags of FR-001..003.
7. Move the implicit own-lane rule into the spec (FR-013/014) and exclude `worker: true` records from it.
8. Tests: add `tests/smoke-next-priority-security.sh`, a github-project fixture for FR-001/002, a no-change-register byte-identity assertion, and tests citing FR-010, FR-011, FR-013 (unfed repo, plan/deploy), FR-016 and FR-017.

## Round 2 — 2026-12-14 — REVISE_PLAN
decision: yes
1. Sketch 1: capture each parser's result before `jq` (`p=$(steer_priority …) || exit 1`, same for owner and position) so a refusal exits non-zero with no JSON. Add a test row that sends a malformed `priority:` and two `owner:` lines through `--item-steer` and through `register` (new item: no entry file; existing: sha256-identical), with the mutation "inline the substitution".
2. Make the position follow an item that leaves `todo`. Either step 1 also runs `register` for ids under `doing` that already have a non-done entry (never creating one), or drop the column key from FR-007/US1/SC-002 and say why. Add the test for an item moved after registration.
3. Replace one call per id per pass with one call (for example `ledger.sh register --board`): list the column once, register new todo ids, refresh existing ones, print only changes, refusals and a count. Amend FR-016 and step 1's "(one call per id)" text; keep the single-id form for `/hefesto:hef.ship`. If the per-id form stays, state the cost in tool calls and GraphQL queries and why it is acceptable.
4. Say in the plan (Risks and Sketch 4) that `next --lane` is routing, not enforcement: a lane can still launch an id it was not offered, and claims are out of scope per the spec. Reword the "takes another lane's items" row to match.
5. `steer_refresh`: repeat the done-phase and live-owner test on the entry re-read inside `claim_lock`, before the equality check.
6. `prioritize`: refuse an id in a done phase, naming the phase, with the list unchanged; add it to FR-009 and the security test. State whether an owned entry may be pinned. If yes, say why its event write is safe against the owner's unlocked writes, or keep the decider record where no worker writes.
7. `lane_repos`: with `HEFESTO_LANES=1` and `HEFESTO_LANE_REPOS` unset, die naming `hefesto-setup.sh --lanes`, with a test. Replace the `{\}` defaults with a plain variable holding `{}`.
8. `hefesto-setup.sh`: write `HEFESTO_LANE_REPOS` at `:274` and delete it at both `:529` and `:535`; assert `--remove` leaves no such key.
9. Board grammar: remove the item's own id from the heading before the `P<d>` scan; compare `priority:` values case-insensitively before counting distinct lines; define an empty repo list (refuse it in `resolve_lane_map`, or treat it as no list); print a note when a repo map is set on an in-repo board.
10. Tests: add mutations for FR-006 and FR-015, assert the FR-012 exit-3 message, and either drop the "jq 1.6 and 1.7" claim or name how both run without an install.
11. [DECISION] On a github-project board, should the refresh apply `priority:`/`owner:` from an issue whose trust read fails? Applying them lets an outside author reorder the queue without a dialog. Skipping costs a trust read per item per pass, or needs the trust data in the same query. — settled from the code by the planner: `GQ_ISSUE` (`hooks/board-github.sh:63`) already returns `authorAssociation`, `author` and `editor` in the same query `ghb_text` makes, so the trust check costs nothing extra; steering from an untrusted issue is not applied (the previous values stay, a note says why), consistent with the intake rule.
