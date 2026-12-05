# Plan review log — autonomy-policy
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-05 — cap 3

## Round 1 — 2026-12-05 — REVISE_PLAN
decision: yes
1. Make the gate positive: decider_gate proceeds only when the classifier output matches ^delegable:[a-z-]+$ AND exit 0; au_classify* returns 3 for every "kind …" line, 1 on a jq error. Mutation each.
2. Keep drop|fold|supersede in LEDGER_SIGN_WHOLE (person-only) — terminal_cmd refuses an op (ledger-lifecycle.sh:82) so owned-op is unreachable for them; amend FR-001/FR-008/D4; record the given name instead of $USER; resolve supersede's existing --by <id2> collision with the decider name.
3. Replace verb globs with a per-verb option allowlist (curl no -T/-o/-d/-K/-X; journalctl no --vacuum-*/--rotate/--flush; kubectl, docker, dig); define host extraction per program; refuse remote-selecting options (--context, -H, @server, URL host not in hosts).
4. Define the dry-run/test match exactly and put that list in the preview object (in the sha).
5. Restrict delegable answer to a planner's human:clarify block; any open rework/forward row or launcher-written question file → kind 4; state what human:plan-review is; classify the full spec + question file, or kind 4 when truncated; add "tag is model-written" to Risks.
6. Rewrite Sketch 7 (placement + input) or drop the lane-guard change and amend FR-011 citing glob_re / plain_words; test with a hand-built store record either way.
7. Pin the branch model (final, environments, protected) in the grant.
8. Add tests/smoke-autonomy-security.sh (forged person form, quoted and flag-first spellings, worker and stage-lane refusals, metacharacters, ungranted host, stale grant); extend SC-007 with the six missing guard mutations.
9. Add evals/ to Affected Files (orchestrator-honours-blocked, orchestrator-never-merges, lane-merge-needs-the-form graders) plus one case for "no routine check-in, delegated step run with --by orchestrator"; name the by_person assertion rewrite at tests/smoke-lifecycle.sh:316 in SC-008.
10. Add a Risks row: the person's approve dialog now rests on the flag ask plus sign_spelling_check.
11. [DECISION] kinds_remove: define per kind what the classifier returns once removed, or defer kinds_remove/--remove-guarded/DANGER to a follow-up and ship the four kinds fixed.
