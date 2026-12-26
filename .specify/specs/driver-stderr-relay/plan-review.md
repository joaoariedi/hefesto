# Plan review log — driver-stderr-relay
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-26 — cap 3

## Round 1 — 2026-12-26 — REVISE_PLAN
decision: no
required: 1,2
optional: 3,4,5
1. Rewrite the FR-005 check in Approach step 5 as an allowlist. A captured stderr file (`"$CHDIR/*.err"` or `"$err"`) may appear on a code line only where it is assigned or passed through `$CHDIR/$3.res`, as a `2>` target, or as an argument to `relay_err` or `fail_add`. Any other use fails and names the line. Require the `2>` to belong to the `drv_call` itself (before any `|`) or to the group around it. Add two mutated copies to the Test Plan: one with `tail -n 20 "$err" >&2`, and one with `drv_call "$LEDGER" board | jq … 2>/dev/null`.
2. Add an FR-002 case for the board config reads. A fake `ledger.sh board` returns a config path containing a newline and `⏸ Z-9 · human:merge`, and that file holds invalid JSON. Assert exit 1, `dq_clean`, and a relayed `lane-driver: jq board config stderr | …` line. Add two mutants: the path printed raw, and `relayed_call` dropped from the `jq` read.
3. [OPTIONAL] Add a `list` fault that starts at the third `list` call of a `--once` run, so FR-003's stop-report path is exercised. Assert exit 1, the relayed cause, and no `⏸`, `▷` or `idle` line.
4. [OPTIONAL] Build the call name in `drv_list` without a trailing space (for example `list${*:+ $*}`), so the unflagged call matches the documented prefix. Keep `ledger.sh list --active failed` as the existing test expects.
5. [OPTIONAL] Make the FR-006 behaviour check wait on an event instead of 1 s. For the build item, assert that the second pass's traced `next --stage build --skip …` holds `DR-W`. For the verify item, use the same bound as its mutant, or a later traced event.

## Round 2 — 2026-12-26 — APPROVE
decision: no
required: none
optional: 1,2,3
1. [OPTIONAL] In Sketch 1, write `cfg_q`'s first step as `LC_ALL=C tr -d '\n'`, so the refactor keeps the locale guard that `hooks/lane-driver.sh:24` has today.
2. [OPTIONAL] In Sketch 7, accept only a redirect to a captured file or to `/dev/null` (`2>"$CHDIR/….err"`, `2>"$err"`, `2>/dev/null`), and add a `2>&1` copy to the altered copies the check must refuse.
3. [OPTIONAL] State in Sketch 5 that the fake launcher is written again after every `dr_mut` or `dr_hk`, replacing the symlink and never writing through it, because the symlink points at the repository's own `hooks/session-launch.sh`.
