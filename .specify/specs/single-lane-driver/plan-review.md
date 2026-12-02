# Plan review log — single-lane-driver
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-02 — cap 5

## Round 1 — 2026-12-02 — REVISE_PLAN
decision: no
1. Add a driver-side no-progress rule: an item whose launch exits non-zero (not 75) with the entry unchanged (same `updated`/attempts) is not relaunched by this driver; it is listed in the stop report (`✖ <id> · <rc>` + stderr tail) and the driver exits non-zero when that is all that remains.
2. Define `unowned_verify_not_mine` (and FR-004) as phase `verify`, owner null and `blocked_on == null`; fixture: a `verdict`-capped entry is never relaunched and its block never replaced by `stall`.
3. Rewrite Sketch 6 with the real ordering: trap + heartbeat before the suite, covering the suite's process group, then the worker; `run-bounded.sh -k`; run the suite under `env "${WORKER_ENV[@]}" HEFESTO_WORKER=1`; state the exit code after a tests FAIL, run mode only (not `--finish`), and the cwd for app items; drop the "only the source line and two calls" claim.
4. Fix the lock: renew in the poll loop, check `pid == $$` before touch and remove, take over as `claim_lock` does; add an SC, fixtures and mutations for FR-010.
5. Complete Sketch 8: keep the orchestrator's deploy launch in single-lane mode; restart the driver only after a ledger change; stop report names unblocked `pr` entries waiting on deploy; set the background timeout and restart a driver stopped without a stop report; drop the step-3 10-minute verify rule in single-lane mode.
6. Make ledger failures loud in the driver: distinguish `next`'s "no dispatchable entry" from an error, check `list --active`, `reap` exits non-zero when a release write fails; return reaped ids through a variable, not by parsing stderr.
7. Extend the test plan: the missing guards (lock, worker refusals, every reset site, stall-not-over-human, FR-015 refusal, tests timeout, FR-013, blocked-verify skip, pre-claim loop), a defined call-log seam for SC-001, a static check for FR-016 incl. the allow-rule byte match, two security fixtures for `orchestrate.tests`.
8. Qualify FR-013 for hosts with no detacher (stock macOS); add `LOGDIR` to the Data Model; name the docs files that gain the two config keys; reconcile FR-004's "every" with one launch per stage per pass.

## Round 2 — 2026-12-02 — REVISE_PLAN
decision: no
1. Sketch 6: drop the `LANE_MODE = 0` guard (the run block is `MODE=run` only); guard on `ROLE = verify` and a non-empty `TESTS_CMD`. Fixture: the verify launch with `HEFESTO_TRUSTED_TOP` set runs the suite, plus its mutation. Docs trust note: any session able to call the launcher triggers the suite.
2. Remove the head-of-line block: a read-only `ledger.sh next --skip <id>[,<id>…]` (or select from `list`), passed the `FAILED` and in-flight ids for build, plan and `verify_candidate`. Fixture: a `✖` lowest item followed by a runnable one that gets launched, plus its mutation.
3. Exit 3 covers every "nothing" path of `next`: the empty ledger and both `next_external` cases (no candidate; every candidate's repo busy); 1 stays for invalid JSON and "entries record no repo". The driver discards `next`'s stderr on 3. Say whether external boards are in scope; if they are, count the stage pre-check per repo as `claim` does.
4. Sketch 6 ordering: `CHILD=""` before the trap, trap safe with an empty child; on a tests FAIL kill `HB` and clear the trap before `ledger run`.
5. Sketch 7: re-check `lock_mine` at the start of each pass, before any launch; correct the "only one moves" claim (or re-test staleness after the `mv` and back off).
6. Tests: fixtures for FR-013, FR-012, FR-001 (`--dry-run`, `--once`, `--interval` refusal), the FR-002/FR-003 failed-write path, the FR-014 PASS path and a TERM during the suite; the mutations missing from SC-005 (next 3-vs-1, worker refusals, config from the resolved board, tests-config refusal before the claim, run-cap and stage pre-checks).
7. Driver fixtures in a new sourced part `tests/smoke-lane-driver.sh`; the security paths in a dedicated security part, including a suite calling `ledger.sh unblock`/`rework` refused. Correct SC-001's tier to the default tier.

## Round 3 — 2026-12-02 — REVISE_PLAN
decision: no
1. Sketch 8 / FR-016, driver exits: restart only on a call the tool reports as timed out or killed; exit 1 with no stop report → show stderr as a failure, start none; exit 75 → name the holder; after a timeout/kill state the five-minute takeover and what starts the next attempt. Sketch 7: trap TERM/INT/HUP explicitly so the holder removes its lock. Fixtures: a TERM'd driver leaves no lock; exit 1 with no stop report is distinguishable. Extend SC-012's static check to these prose rules.
2. Bound the deploy cycle: restart the driver after a deploy launch only when that entry's phase or block changed; a `▷` id whose deploy left it unchanged is not launched again in this orchestrator pass. One rule for step 3's existing `next --stage deploy` (which returns `human:merge` entries) and the `▷` launches.
3. Give `BUSY` a lifecycle (Sketch 2/3, FR-006): rebuilt each pass, busy only while its latest launch in this pass returned 75. Fixture: a busy item a person blocks lets the driver stop with `⏸`. Mutation: `BUSY` never cleared → the driver does not exit.
4. Reword the first Risks row, Sketch 6's "Why" and the quickstart trust note: `HEFESTO_WORKER=1` stops the careless path only; with `orchestrate.tests` set, code a build worker wrote runs unsandboxed as the person's user, so the worker sandbox no longer bounds the builder in that project. Keep the SC-016 fixture; assert the worker-refusal text.
5. Cut fixture wall time: poll children every 1 s (renew the lock on the same step or every fifth), or state the measured added time for the part and its mutations, with a ceiling the tasks must meet.

## Round 4 — 2026-12-02 — REVISE_PLAN
decision: no
1. Close the stage-limit race: the per-repository pre-check counts live owners of the role plus this driver's in-flight children of that kind whose entry shows no owner yet. Correct "75 covers the race" to the run cap only. Fixtures: two build-ready items with `max_builders` 1 and a pass forced early — the second is never `✖` and is launched after the first; the same for two plan-ready items. Point the SC-005 pre-check mutations at these (and a run-cap-1 fixture) instead of SC-001.
2. Stop the chain when the driver is gone: `build_child` checks `lock_mine` before its verify launch and returns if the driver no longer holds the lock; a later driver's `verify_candidate` picks it up. State it in FR-013 and Sketch 3. Fixture: a driver TERM'd during implement launches no verify, and the next driver does — with its mutation.
3. Split the test part so no new file crosses 500 code lines: `smoke-lane-driver-ledger.sh` (SC-004, SC-013), `smoke-lane-driver.sh` (SC-001..003, SC-009..011, SC-014, SC-015, SC-017), `smoke-lane-driver-security.sh` with the tier-1 fixtures (SC-008, SC-016). Add the test parts to SC-007's limit.
4. Correct Sketch 6: the `-k 30` claim holds for the timeout path only (or have the launcher's trap KILL the suite's group after the wait); `VH0` is set before `tests_run_step`; `next --skip ""` is valid.

## Round 5 — 2026-12-02 — REVISE_PLAN
decision: no
1. Stop the busy hot loop (FR-006, Implementation Approach step 2, Sketch 3): a child exit of 75 never starts a pass early; the item is retried no sooner than `--interval` after its 75. Fixture: a host busy for N intervals sees at most N+1 launches of the item (trace `launch` lines). SC-005 mutation: 75 starts an early pass → red.
2. Add `lane-driver` to the `ours` matcher (`hooks/hefesto-setup.sh:456`), the Affected Files row and FR-016's list. Extend SC-012: after `hefesto-setup.sh --remove`, no allow rule and no `sandbox.excludedCommands` entry names `lane-driver.sh`. Mutation: the name dropped from `ours` → red.
3. Make FR-007's test a content comparison: a digest of `ledger.sh show <id>` before and after the launch, not `updated` (one-second resolution). Fixture: a launch whose claim writes a stall in the same second as the preceding `reap` is reported `⏸ <id> · stall`, not `✖`.
4. Give the launcher reorder its own guard (Sketch 6, Risks row 3): fixture in `tests/smoke-lane-driver-security.sh` — SIGKILL the launcher copy (`owner.pid`) while the fake worker sleeps; the heartbeat stays alive and the entry owned; it exits once the worker ends. SC-005 mutation: the heartbeat watches `$$` only. Correct the Risks row, which names a fixture that kills the caller.
5. Align Sketch 2's `room` line with its prose: subtract the launched-but-unclaimed children as well.

## Segment — person answer — 2026-12-02 — cap 5
