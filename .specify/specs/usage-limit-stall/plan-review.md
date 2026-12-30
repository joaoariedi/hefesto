# Plan review log — usage-limit-stall
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-30 — cap 3

## Round 1 — 2026-12-30 — REVISE_PLAN
decision: no
required: 1,2,3
optional: 4,5,6,7
1. Sketch 3: lower the count only when the entry still has an owner whose pid is this launcher's (`.owner != null and (.owner.pid | tostring) == $p`, same role), not on `$mine`, which is true for an entry with no owner. Correct the `:774` sentence in research.md. Keep the test row "the claim released during the run", add the reaped-lease case, and give the condition its mutant.
2. API Contracts and `ledger.sh block`: `--role` must be one of `plan`, `implement`, `verify`, `deploy` (the list `claim` uses at `hooks/ledger.sh:528`), refused otherwise, since it is printed in the fix line. Add test rows with a mutant: an off-list `--role`, the cause without `--tier` or `--role`, `--tier`/`--role`/`--resets` with another cause or kind, and `verdict --tier` off the list.
3. Move the security cases (the reset-text injection rows, `run --limit` from a worker and from a session, a limit stop over a person's block, the off-list `--role`) into a dedicated part `tests/smoke-usage-limit-security.sh`, sourced from `tests/smoke.sh` beside the main part. Add it to Affected Files.
4. [OPTIONAL] Keep an existing block inside `block`'s own jq write when the cause is `usage-limit` (`if .blocked_on != null then . else … end`, as `claim` does), and let the launcher read back which block stands. One place for NR-003, one mutant, no window between `show` and `block`.
5. [OPTIONAL] Word the fix line without asserting which limit it was, for example "a usage limit stopped the run on the <tier> tier (…)", and say that another tier helps only when the limit is that tier's own.
6. [OPTIONAL] Put the new argument checks (tier, role, the reset re-check) in a function of `hooks/forge-lib.sh` or `hooks/ledger-lifecycle.sh`, so `hooks/ledger.sh` grows by the flag parsing only; name the growth in Risks.
7. [OPTIONAL] Add reset-form rows for "Dec 1" (date only) and for "resets 3 hours from now" / "resets in 5 hours", and decide in the grammar whether a bare number without minutes or am/pm counts as a time.

## Round 2 — 2026-12-30 — REVISE_PLAN
decision: no
required: 1,2
optional: 3,4,5,6
1. Make the cause `usage-limit` the launcher's own in `ledger.sh block`: refuse it under `HEFESTO_WORKER`, as `run` does at `hooks/ledger.sh:768`, or behind the launcher marker with `limit_stop` passing `HEFESTO_LAUNCHER=1`. Correct the "no worker can report it" sentence in Research Notes. Add security rows with a mutant: a worker's `block --cause usage-limit …` is refused and the entry unchanged; a worker outcome with `infra_cause: "usage-limit"` is refused.
2. Add a test row and mutant for FR-005's floor: with the claim still held, the count is already 0 when `run --limit` arrives (for example `attempts` and `role_attempts` reset during the run), and the result is 0, not -1.
3. [OPTIONAL] Filter `reviewer_fallback` to the four tiers before it reaches `run --reviewer-tier` at `:778`, so an off-list value drops the field instead of losing the run record.
4. [OPTIONAL] Tighten `RE_TZ` (for example `UTC`, an upper-case abbreviation, or `Area/City` with capitalised parts) and the month names. Add a security row for `resets 3pm (free-text/free-text)`. Reword the "No free word fits" sentence to what the grammar actually guarantees.
5. [OPTIONAL] In `same_tier_review`, skip an implement run that never started a session (the `launch_undo` row) as a limit-stopped one is skipped, or state in the plan that such a run silences the flag.
6. [OPTIONAL] Add a row for `verdict_tier` when `agents/code-reviewer.md` has no readable `model:` line (no tier recorded, no flag), and one for a `tests` verdict and a `--finish` non-review gate recording none.

## Round 3 — 2026-12-30 — REVISE_PLAN
decision: no
required: 1,2
optional: 3,4
1. Make spec and plan agree on which build run is "the builder". Either amend spec.md FR-011 and the US4 edge to "the last build run that a limit did not stop and whose session started" (matching Sketch 5 and the row at plan.md:231), or remove the "launch failed"/"prepare failed" filter and that row's second half. Amending the spec is the better of the two: a launch that never started built nothing.
2. Add a test row with its mutant for the stop trap's tier: a build stopped by TERM records `tier` on its row (session-launch.sh:765), and a later `review` verdict on that tier is flagged in `show`. The mutant removes `--tier` from the trap's `record_run`.
3. [OPTIONAL] In the `usage-limit` fix line, or in docs/install.md, say that for verify the other tier may not rank below `orchestrate.tiers.implement` (session-launch.sh:211-212).
4. [OPTIONAL] In `limit_stop`, compare the standing block's `tier` and `role` with this run's before quoting its reason as this run's stall, or say in the plan that an earlier usage-limit stall is reported as it stands.
