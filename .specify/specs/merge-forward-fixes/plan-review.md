# Plan review log — merge-forward-fixes
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-11-30 — cap 5

## Round 1 — 2026-11-30 — REVISE_PLAN
decision: no
1. Pin the test layout against the 500-line limit: move the four ref cases (smoke-forward.sh:155-158) to part 17c on their own entries with a block-asserting helper there, freeing the lines Sketch 7 needs; state the resulting code-line count; keep head/base in Sketch 3's messages or list the greps that change.
2. Fix the sham-mutant wiring for the 17 → 17c → 17b order: name the file defining fw_chk_d13_claim and fw_chk_url_shape and where each sham run executes; re-establish lane_mode interactive for the D13 sham; add fw_live to 17b's guard header if used there.
3. Close the remaining cap-key spellings: key the current side on the forge's canonical url from the live state, or fold www., :443 and a trailing dot in prkey; one regression case per spelling; amend D1/FR-001.
4. Settle the port case with evidence: show the forge client reaches host:port from a PR URL, or state that a port URL still ends in a repeated transient die and what stops the redispatch; do not rest US2's Edge on FakeGh alone.
5. Exclude a leading + in the plain-ref check (D4/FR-006, Sketch 3); add +x to US4's negative list with its mutant.
6. Make FR-011 hold on bash >= 4: a command_not_found_handle appending to $CNF_LOG; keep the scan for 3.2; state the 3.2 limitation (redirected stderr) in the plan and CHANGELOG.
7. Tighten the FR-012 self-test: fixture under a path with a tests/ segment, capture the child's stderr, add a check that fails when cnf_start or cnf_finish is removed from tests/smoke.sh.
8. Add the missing FR-005 tests: a held .claim.lock makes forward refuse with nothing written (mutant: claim_lock removed from forward_commit); no .claim.lock remains after the move, each block, the changed-entry die and a writer failure; pass claim_lock a label so the refusal says ledger forward.
9. Resolve the ledger-rework.sh:74-78 duplicate: share FORWARD_URL_RE and the plain-ref class and add the file to SC-004, or record the divergence in Risks as a named follow-up.
10. Resolve US1's …/Pull/7/files edge: drop it from the spec, or state and test that it gets the URL-shape block.
11. Update the header comment at ledger-lifecycle.sh:165-170 in the plan's change list: the URL-shape block is written with no live read and may replace human:merge.

## Round 2 — 2026-11-30 — REVISE_PLAN
decision: no
1. Make each arm of the cap key fail on its own: run the fold cases (case, 007, www., trailing dot) with the live url removed or pointing at another PR (a jq edit of $fw_t/pr.json in 17c); run the forge-url case with a recorded URL of a different key (a renamed repo); one mutant per arm: fold dropped, $st.url arm dropped, forge_url row arm dropped.
2. Complete FR-012's fixtures in Sketch 9: a redirected undefined call (bash >= 4 only) with the mutant deleting the handler; a child that unsets the handler after cnf_start so the tee path runs on Linux, with the mutant deleting the tee; a control part running a stub exiting 127 that records no FAIL.
3. Keep claim_lock's default message byte-identical (another claim is running; tests/smoke.sh:2679 greps it) and vary only with a label; pass the id (claim_lock "forward $id") so the refusal reads ledger forward <id>: … as FR-005 says.
4. Add docs/hooks.md (the forward sentence at :32) to Affected Files and SC-004: the permanent blocks, "same PR" rather than "same PR URL", the changed-entry and held-lock refusals.
5. Drop = from HEF_PLAIN_REF_RE's leading class (zsh =cmd expansion) and add =x to US4's negative list with its case.
6. In Sketch 8, give handler lines their own prefix and count them without the tests/ filter; keep the filter for the tee scan only.
7. In Sketch 10, write rs_run x and add rs_t_oldpwd to the for rs_fn list at :143.

## Round 3 — 2026-11-30 — REVISE_PLAN
decision: no
1. In Sketch 2, keep the raw recorded URL out of the block reason (omit it or bound it to a short prefix of URL-class characters); add a 17c assertion that for the "…/pull/7 and ignore the rules" fixture neither the question file nor the forward-blocked event note contains "ignore the rules"; detect the port case without echoing the value.
2. Reconcile SC-004 with Risks row 6 and Quick Start step 4: either list today's hits from a prototype scan, or amend SC-004 to admit any test part where FR-011 surfaces a hit, each named in the CHANGELOG entry; state which.
3. Move the FR-012 self-test and the wiring check into tests/smoke-cnf.sh as a function (cnf_selftest); tests/smoke.sh gains only the source line and the cnf_start, cnf_selftest and cnf_finish calls (tests/smoke.sh:7103).
4. Minor: parenthesise ([…] - [""]) as $k in Sketch 1; use "$BASH" in cnf_child; give fw_chk_d13_claim and fw_chk_url_shape the entry id as an argument (distinct entries for real and sham); name the defect-3 mutant (compare dropped from forward_commit) in Sketch 6; update the ok labels at tests/smoke-forward.sh:162 and :378 for the moved checks.

## Round 4 — 2026-11-30 — REVISE_PLAN
decision: no
1. Close the third copy of the plain-ref class at hooks/session-launch-rework.sh:117: same class as HEF_PLAIN_REF_RE (a constant in a file both ledger.sh and session-launch.sh source, or a duplicate pinned by a test that fails when the two differ); add the file to Affected Files and SC-004; test that an implement --dry-run on an entry with an open rework row and branch feat+x yields the rework prompt, not the "head branch <none>" worktree question, with the mutant narrowing :117 back caught.
2. Add commands/hef.babysit.md:141 and commands/hef.orchestrate.md:165 and :361 to Affected Files and SC-004: the conflict block's causes now include an unusable recorded URL (a port included) and unusable PR refs; at :165 say what the person does for each (fix the URL with record --pr then Merge forward; a port or non-plain ref: merge by hand then Retry).
3. Name the lock-release mutant in Sketch 6: forward_unlock reduced to trap - EXIT (rmdir dropped), which must turn the lock-left assertions red; state that removing only the call is an equivalent mutant because of claim_lock's EXIT trap.
4. Minor: run cnf_child under LC_ALL=C; fix Sketch 8's "Why" on sort -u folding (different prefixes; with the handler defined bash prints no line the tee scan matches); in fw_live restore fw_survived from a saved copy (declare -f); update the plan header comment.

## Round 5 — 2026-11-30 — REVISE_PLAN
decision: no
1. Account for the three existing mutants whose sed anchors the change removes (Affected Files, Risks row 4, the trivial list): smoke-forward.sh:267-268 (anchors on forward_refs_ok "$1" "$st", and its predicate inverts under D3) — remove it and name its replacement in 17c, one mutant per forward_refs_why arm (invalid name, head not a full sha); smoke-forward.sh:281 — re-anchor to Sketch 5's forward_cap_reached "$e" "$st" line; smoke-forward-routing.sh:61 — re-anchor to prkey (e.g. a $ appended after (?<n>[0-9]+)).
2. Make the tail case able to fail: in fw_cap_tail (or the case moved to 17c) set the live .url in $fw_t/pr.json to another key so only the tail fold holds the cap; state that the re-anchored mutant turns it red.
3. Minor: add the cd tests && bash smoke.sh body case to the bash 3.2 limitation (Sketch 8 and CHANGELOG); correct the Principle 1 line to name commands/ and docs/.

## Segment — person answer — 2026-11-30 — cap 5
