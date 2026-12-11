# Plan review log — merge-auto-per-repo
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-09 — cap 3

## Round 1 — 2026-12-09 — REVISE_PLAN
decision: no
1. Edit merge_by_resolve at hooks/ledger-automerge.sh:189: project the fresh preview to {repos, checks, lane_modes} too; correct "unchanged" in step 3 / Data Model; point the FR-007 mutant at that projection; add a second FR-007 mutant (compare whole preview) caught by "adding a main-only repo keeps auto".
2. Resolve the invalid-branch-model path: merge_repo_ctx dies before am_int_ineligible can report it; recommended: invalid block/model refuses the whole preview (D1 misconfiguration), drop integration: null, amend spec D1/D2/Context.
3. Move new tests to their own part (e.g. tests/smoke-automerge-repos.sh, sourced as tests/smoke-item-kind.sh is); smoke-automerge.sh is near the 500-code-line limit.
4. Add the FR-006 launcher test (session-launch verify on ps: pr blocked human:merge; on ops unblocked) and its mutant (drop --entry at session-launch.sh:268 via AM_SL); say how the launcher runs on the external board fixture.
5. Replace the FR-004/FR-009 mutant: assert the skip reason and auto-merge-skipped event note; mutate the pin guard or wording helper; state :274,:276 origin/base checks are the second layer.
6. Specify the fake for two repos (per-PR JSON keyed by -R/number, or one PR staged at a time) so SC-002 asserts pr merge -R acme/ops exactly once and none for acme/ps.
7. Name missing cases: protected glob lands in person on the external board; no-origin refuses for a person and an eligible repo; a pre-change grant (no person key) still resolves auto.
8. Extend docs list: docs/hooks.md:40,46, docs/install.md:136, header comment hooks/ledger-automerge.sh:8.
9. The repo name echoed in MB_WHY and the skip reason comes from the board's repo map (or is sanitised), not raw from the entry.

## Round 2 — 2026-12-09 — REVISE_PLAN
decision: no
1. Replace the membership test in am_entry_repo with an exact one, no pipe into grep -q: in-repo [ "$nm" = . ], external jq -e --arg n "$nm" '.repos | has($n)' <<<"$BCTX". Add a T5 case with a two-line .repo whose second line is ops: it dies, and neither output nor events carry the first line. Point the membership mutant at it.
2. Fix T9 and US3: state the board per sub-case; (b) keep a second eligible repo or expect "preview refuses now" and amend US3; add (d) under a live grant ops turns ineligible: merge-by person, automerge on ops skips, no pr merge.
3. Complete FR-002 in the new part: (a) invalid branches block/model on ps refuses the whole preview; (b) a refused check program (bash x) still refuses on the ops+ps board. Sketch 1 treats am_int_ineligible's two "invalid" reasons (:103-104) as die, not a person row.
4. Record the unknown-repo rule in the spec (D4 / FR-005): an entry whose .repo the board does not feed is refused (exit 1, nothing recorded) by merge-by --entry and automerge; FR-004's skip applies to a fed repo the grant does not pin. Align T5's message with Sketch 4.
5. Extend the commands/hef.orchestrate.md row to :251-254 (an entry on an ungranted repo is asked in the merge form, not "awaiting auto-merge"); check docs/install.md:406, :604, docs/quickstart.md:277, docs/quickstart.pt-BR.md:293.
6. Move the --entry narrowing out of merge_by_cmd into a small named function (complexity delta gate).

## Round 3 — 2026-12-09 — REVISE_PLAN
decision: no
1. Validate the entry and its repo before any short-circuit: in merge_by_narrow run entry + am_entry_repo first, then the MB_EFF check; in automerge_cmd call am_entry_repo right after e=$(entry "$ID") at :336, before --if-merged and automerge_gate, so nothing is recorded for an unfed repo under any merge_by. Update step 5, Sketch 4 and API Contracts.
2. In am_entry_repo print the validated id (the argument entry accepted, or $ID), never the entry's .id field.
3. Extend T5: under merge_by person / no grant, merge-by --entry <evil-repo id> exits 1 and automerge <id> exits 1 with events/blocked_on unchanged; automerge --if-merged on the INJ\nops entry exits 1 without INJ; merge-by --entry NOPE-1 exits 1; add a mutant moving validation back behind the MB_EFF short-circuit, killed by the person case.
4. Specify the two-repo fixture honestly: a named fake (e.g. FakeGhPrRepos, or the existing one choosing the upstream clone from -R) whose pr merge merges and pushes in that repo's own bare origin; amx_entry / amx_case writing to the board ledger dir, setting .repo and pr.url acme/ops|acme/ps, running amx; drop am_entry/am_case from Sketch 6's reuse list; state where the fake lives so tests/smoke-automerge.sh stays under 500 code lines.

## Segment — person answer — 2026-12-09 — cap 3
