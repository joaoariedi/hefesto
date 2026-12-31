# Plan review log — lane-record
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-31 — cap 3

## Round 1 — 2026-12-31 — REVISE_PLAN
decision: no
required: 1,2,3,4,5,6,7
optional: 8,9
1. In Sketch 1, write the sign of life so that its time always moves: `touch`, or a timestamp in the file that `lr_open` reads. Add to the FR-012 row a case where an old sign file exists, the hook runs again, and the record opens. Its mutant is `: >`.
2. Define what happens when one session holds several passes. Either keep one pass file per session and item, or keep one file and state which pass is recorded. In both cases `lr_end` and `lr_cost` must use and remove a pass file only when its `id` and `started` match the pass being finished, and the session start must follow the same rule. Add a test: prepare A, prepare B, finish A; B still records, and A's cost is right or null.
3. Correct the size limit so SC-004 and FR-013 hold: count the new line's length and reserve room for `full` and `done`. For parallel hooks, either make the check and the append exclusive, or reserve a stated margin and make `full` single by construction (a marker created with `noclobber`, for example). Test it with parallel calls at the limit.
4. In `file_text`, return `a file outside the worktree` for any path with a `..` component. Add that case to the FR-003 table.
5. At the session start, for every source but `compact`, set `usd0` to null in any pass file that belongs to this session id, whether or not the session is a lane of the map. Add the non-lane resume to the FR-018 row.
6. Take `make` off the subcommand list, so it reads `make …`, and check that every remaining program's second word is a subcommand.
7. Replace the NR-002 check with one that lists every file under `hooks/` that opens `*.events.jsonl` or the runs folder, or names a record function, and compares it with an allowed list. Give it a mutant: a line in a gate that reads a record must turn it red.
8. [OPTIONAL] In `run_over`, compare `<id>.current` with the followed file without `--run` too, so a follow ends when another claim replaces the pass.
9. [OPTIONAL] Correct "two jq calls" in Sketch 1, and remove leftover `sessions/.<sid>.cost.*` temporary files with the 30-day pruning, because the `*.json` pattern does not match them.

## Round 2 — 2026-12-31 — REVISE_PLAN
decision: no
required: 1,2,3
optional: 4,5,6
1. Add `README.md` to Affected Files (`:26`, "sixteen hooks" → "seventeen hooks"). Name the three places the count check reads: `README.md`, `docs/hooks.md:247` and `docs/architecture.md:19`.
2. Make `run_over` compare the claim as well as the file. The followed pass is also over when the entry's present `owner.started` differs from the start of the claim the followed stream belongs to, for example when it no longer equals `.current`'s `started`. Add a test where a recorded pass is released and the item is claimed again with no record: the plain `--live` follow must end. Its mutant drops the start comparison.
3. Add `tests/smoke-ui-reads-live.sh:162` to Affected Files and to the "Existing checks this change moves" list. State its new expectation: the claim is a `running` row with `tag` null and `record: "none"`, by FR-009.
4. [OPTIONAL] In step 3, say that a pass file written at session start takes the claim's `started` as its `at`, so FR-004's order survives `/clear` with two claims held. Add that case to the two-passes test.
5. [OPTIONAL] Say in the docs that a forwarded deploy pass has no row in `runs --json`, and that its cost appears only in its record's `done` step.
6. [OPTIONAL] `lr_end` removes the pass file before `record_run`, which can fail and leave the claim held. Say that a second `--finish` then records an unknown cost, or remove the pass file only after the run is recorded.

## Round 3 — 2026-12-31 — REVISE_PLAN
decision: no
required: 1,2
optional: 3,4
1. Sketch 3 and the FR-013 row: make `lr_append` return without writing when `<record>.full` exists, before the size test. Add a check where a 400-byte step does not fit and a short step that would fit follows: the record must hold nothing after `full` until `done`. Its mutant is that test removed.
2. Sketch 4: keep the two line shapes that existing checks match. Define `undo` first and call `lr_open` after it (`  undo() { … }; lr_open; rfc_pin_record || undo …`), which also keeps the mutant at `tests/smoke.sh:7020` valid. Put `lr_close` at the end of the `record_run … || exit 1` line, so that `    transcribe; }` stays alone on its line. Otherwise add `tests/smoke-spec-roots.sh:574` and `tests/smoke-forward.sh:368` to Affected Files and to the moved checks in `research.md`.
3. [OPTIONAL] State how `lane-record-lib.sh` gets `valid_sid`, `hef_cache` and `session_file` inside the launcher, which does not source `lane-lib.sh` on purpose (`hooks/session-launch.sh:115`).
4. [OPTIONAL] Add `runs` to the `Edit` deny rules that `hooks/hefesto-setup.sh:297` writes for `ledger`, `approvals` and `sessions`, so that NR-003 has the same second layer as the other state folders.

## Segment — person answer — 2026-12-31 — cap 3

## Round 1 — 2026-12-31 — APPROVE
decision: no
required: none
optional: 1,2,3,4,5
1. [OPTIONAL] In Sketch 7, resolve the base folder and then append `/runs`, as `protected()` does now, for both `~/.cache/hefesto` and the `XDG_CACHE_HOME` one. Add to the NR-003 row a write through a linked cache folder while `runs` does not exist yet.
2. [OPTIONAL] In Sketch 5, let `cost` also give null for an old row with `usd` 0, no tag and a note that starts with `released by `. Add it to the FR-019 row.
3. [OPTIONAL] Say what a live follow does for a forwarded deploy pass that finishes more than 60 seconds after the hand-back: either accept the early "ended without a result" and put it in the docs, or keep the follow open while `<id>.prepare` still names the followed tag.
4. [OPTIONAL] State in the API Contracts whether the `tag` of `watch`'s `started` line is filled or stays null for a lane's claim, and make the FR-011 check assert that value.
5. [OPTIONAL] Name in Sketch 2 where the library's own `plain` is defined, since `lane-record-lib.sh` sources nothing.
