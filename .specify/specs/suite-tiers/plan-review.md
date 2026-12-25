# Plan review log — suite-tiers
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-21 — cap 3

## Round 1 — 2026-12-21 — REVISE_PLAN
decision: no
1. Add `tests/smoke-cnf.sh` to Affected Files. Specify how `cnf_wired` finds "first part" and "summary" after the library is sourced early and the summary moves, keep its two wiring-removal mutants catching, and gate the five cnf mutants.
2. Pick one `--list` design. Recommended: literal `mut_begin <path> "<label>"` at every call site, never inside a helper; the static scan excludes `smoke-tiers*.sh`; a `--mutants`/`--all` run FAILs when run-time registrations ≠ static count. Remove the `SMOKE_LIST` branch from Sketch 3 and the `# mut-helper:` convention.
3. Make an unclosed mutant block a FAIL in `mut_begin`, `head_` and the summary, with a library mutant added to FR-018's set.
4. Add a fifth result, "skipped: precondition absent (<what>)", printed and counted. Restate SC-003 as list == caught + skipped, per platform.
5. State the block invariant (a skipped block changes nothing later statements read; restores inside the block) and add a "state touched" column to `inventory.md`. Say how shams (`fw_live`) and self-counting lines (`$amx_mc of 15`) are handled.
6. Make `--changed` also select mutants registered in a changed test file, and amend FR-010 to match.
7. Make the inventory total a hard suite assertion, replacing the warn-only grep, and add a static check with a mutant for the four-job shape of `smoke.yml`.
8. Refuse conflicting tier flags with exit 2, define `--changed --for` (union or refusal), add the two "none matched" lines, and count "did not apply" separately from "survived".
9. Update `hooks/release.sh:72` and `AGENTS.md:24` to the post-split commands and add both to Affected Files.
10. Name the SC-001 fallback, to be decided before the remaining files are gated.

## Round 2 — 2026-12-21 — REVISE_PLAN
decision: no
1. Move the session instruction out of `.claude/CLAUDE.md`. Put it in the repository-root `CLAUDE.md` (not installed) and `AGENTS.md:24`; amend FR-016 and US5's Files; correct the P1 compliance line. Keep `.claude/CLAUDE.md` untouched.
2. Narrow D9's call-site rule to the fixture section. A block is selected when a changed hunk of its test file falls in its section (`head_` to the next `head_`, D2's boundary), using `git diff -U0` hunk ranges; a whole-file match stays for a new file. Add to step 4 a measurement of `--changed` on a branch that only adds one source line to `tests/smoke.sh`. If section granularity is rejected, state the measured cost in `docs/contributing.md` and in FR-016's rationale.
3. Resolve the self-test registration. Register the FR-018 library mutants as blocks with target `tests/smoke-tiers.sh` at call sites the static scan reads (for example in `tests/smoke.sh` beside `cnf_selftest`, or a third file holding only the registrations). Keep the scratch-part text, which contains literal `mut_begin`, in the excluded file. State that these blocks are skipped in the behaviour tier.
4. Make "judged" mechanical and fix the claim. Add a static check, in every tier and with a library mutant, that each `mut_begin…mut_end` span or `mut_run` line contains a `bad` call or a `MUT_HELPERS` name. Add a scratch case "block with no judge" that must FAIL. Reword the Risks row and the Sketch 3 note to what the sham proves.
5. Add a run-time guard for US1: an `ok`/`bad` outside an open block whose text matches `mutant|mutation(s)? (caught|survived)|did not apply` is a FAIL naming the line, with a library mutant. This catches inline ungated mutants that `MUT_HELPERS` cannot.
6. Specify the call site for both forms (`mut_run` passes its caller's frame to `mut_begin`, or `mut_begin` skips library frames) and require the D9 self-test to use both forms.
7. Name the tests for FR-016 and FR-017 (docs assertions on `docs/contributing.md`, root `CLAUDE.md`, `AGENTS.md`, `commands/hef.release.md`, the `hooks/release.sh` hint) and for FR-019 (a scratch run under each tier asserting the cnf FAIL, `$SMOKE_TMP` removal and exit code; `SMOKE_LIVE` reaching tier 2 under `--mutants`).
8. Add a `tiers_wired` static check with removal mutants (parse before `SMOKE_TMP`; registry, helper and CI-shape checks and the tier summary before the totals). Run the refusal cases and `--list` through the real `tests/smoke.sh` entry, asserting exit 2 and that no `hefesto-smoke.*` directory was created.
9. Minor: add "block wholly inside a subshell" to the inventory's flag, counting through a file or lifting the block out. State how SC-004 is validated given `--list --for` is refused. Note in `docs/contributing.md` that `--changed` does not select mutants of files that source a changed library.

## Round 3 — 2026-12-21 — REVISE_PLAN
decision: no
1. Make D9 static end to end. Select a block when its call site (`MUT_SITE` file:line) lies in a changed section range of that file, not by the run-time `FX_KEY`. Drop `FX_KEY` from `head_`, remove the contradiction between D9's `--fixture` sentence and D9a/Sketch 4, and state that a `+c,0` hunk hits the section containing line `c`. Add self-test cases: a deletion-only hunk; a block whose executing `head_` is in another file than its call site; a `--fixture` block.
2. Give D17's blocks their own fixture: the `mut_run tests/smoke-tiers.sh …` lines come directly after the tier self-test's `head_`. State the order, and add it to `tiers_wired`.
3. Compare call-site sets in `tiers_registry_check`: a listed site not registered, a registered site not listed, or a site registered twice is a FAIL naming the site. Give it a library mutant, and correct the Principle 3 line.
4. Map SC-005..008 in step 8. For SC-008, state that `--all` equals `--mutants` plus printing, add the equal-counters self-test case, and name the run (for example one `--all` run per platform recorded in the PR).
5. Restrict the list, judge and helper scans to non-comment lines, with a scratch case: a comment naming `mut_begin`, and a block whose only `bad` is in a comment.
6. Smaller items, one line each in the plan: the multi-target form, or "one target per block" (FR-007); SC-002 expectation = pre-split − pure-mutant lines + enumerated new lines; a mechanical per-file cross-check column in `inventory.md`; D11 run under each of a file's targets; how "Tier 1/2" and "behaviour/mutation tier" are named together in the header and `docs/contributing.md`, with the stale constitution Testing line listed as an owner follow-up; the CI compute cost beside D5; the fork-free and no-read-loop constraints on the per-call check and the scans.

## Segment — person answer — 2026-12-21 — cap 3
