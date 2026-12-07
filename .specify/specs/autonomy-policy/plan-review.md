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

## Segment — person answer — 2026-12-05 — cap 3

## Round 1 — 2026-12-05 — REVISE_PLAN
decision: yes
1. Refuse any `*` in a command of a delegated scope (exact commands only), or match a delegated record's `*` at run time as one non-option word. Correct D6 and FR-011 (today they claim only "no second command"). Add a run-time test and its mutation.
2. Sketch 2: pass commands to `au_cmd_classes` newline-separated or as a JSON array (`jq -c '.[]'`), not NUL-joined in a bash variable. Add a two-command test where the second is not delegable.
3. Sketch 4: kind 4 when `spec_dir` is empty, `spec.md` is missing or `realpath` fails; parse the tag with any spacing; print D4's kind name. Test + mutation.
4. Fix the flagged-signature plumbing for two-word subcommands: split on the last space in `sign_asks` (hooks/hefesto-setup.sh:174) and the replica at tests/smoke-signatures.sh:61; teach `ask_defects` (:184-185) about `autonomy` and three-word flag entries; fix tests/smoke-signatures.sh:195; keep new list lines inside the sed range at :55. Rewrite Approach 5 and Sketch 6's "why".
5. Define host scope: test-list entries local only (or their own granted list); `reversible`/`channels` match the whole command, never after stripping `ssh`; curl -I URL is http(s)://host[:port]/path with no userinfo; dig names limited to granted hosts or their subdomains.
6. Project-defined programs (make, npm, pnpm, yarn, reversible patterns): kind 4 when in the project's `sandbox.excludedCommands`, or print merge-auto's "runs outside the sandbox" note in preview and add to Risks.
7. Refuse secret reads: `kubectl get` on secret resources; `docker inspect` unless `--format` restricted; restore HEF-28's "named paths" for `cat` (no trailing `*`).
8. Specify `names_guarded_branch` tokenisation (split on space, `:`, `/`, `=`, whole-token match); add US1's `make deploy-dev` with environment `dev` as a test row.
9. [DECISION] `record --body-from-board`: delegable on any entry, or person-only (or delegable only when the entry never carried `human:intake`). Recommended: person-only; `--rfc` stays delegable because plan approval follows it.
10. Give `deployed` (hooks/ledger-lifecycle.sh:384) a truthful `by`, or list it in Out of scope and narrow FR-009. State what `unblock <id>` on `human:merge` by branch evidence records.
11. Add missing test rows (FR-014 malformed config, FR-015 added kind, cases in 1–5); name tests/smoke-merge.sh:212 and tests/smoke-lifecycle-ops.sh:214 in the rewrites; add an eval that a planner raises an architecture alternative as `{kind: 1}`.
12. Correct the Risks row on file size (ledger.sh already over 500; hefesto-setup.sh near the limit). Update `SIGN_FLAGS` and its message in lane-guard.sh or say why they stay. Reword US5 and FR-011 for a worker in a non-`--lanes` project.
13. Order tasks so decider forms, grant and bookkeeping delegation (FR-001–004, 008–011) land before the approve classifier (FR-005, 006, 015, channels).

## Segment — person answer — 2026-12-05 — cap 3

## Round 1 — 2026-12-05 — REVISE_PLAN
decision: yes
1. Replace the metacharacter denylist with a positive per-word charset for every command in a delegated scope (e.g. `^[A-Za-z0-9_./:=@%+,-]+$`, single spaces only; the fixed `docker inspect --format` values matched as whole literals), applied before any table lookup and to `reversible`/`channels` matches. Part 15 rows for `/etc/"shadow"`, `shado\w`, `id_rs?`, `pods,"secret"`, a tab; one mutation. Update spec D6 and FR-005.
2. Give the test list a per-entry argument grammar: `make <target>` takes no further word; `kubectl apply --dry-run=…` allows only `-f <path>`, `-k <dir>`, `-n <ns>`, refusing a second `--dry-run` and every remote-selecting option; `go test`, `cargo test`, `pytest`, `npm` etc. take a listed option set or path arguments only. Rows for `make test deploy-prod`, a second `--dry-run=none`, `--context prod`, `go test -exec`; a mutation.
3. Settle `excluded`: state in D4/FR-005 that `ssh` to a granted host is the one excluded program a delegated read may start; build the list from the same sources as the session record (session-start-context.sh:115-116, user-level settings included); normalise to the first word of each entry with hefesto's own helper paths dropped. Rows: `ssh` excluded → delegable; `docker` excluded → kind 4; user-level exclusion → kind 4; helper-path change → grant still matches.
4. Make `cat` an allowlist: paths under prefixes pinned in the grant (`read_paths` key in FR-014 and the preview), `.`, `..` and empty components refused as `am_prog_file` does — or drop `cat` from the fixed list. Match `kubectl get` secret resources case-insensitively. Rows and mutations.
5. Specify `record` and `unblock` parsing: the decider form on `record` belongs to `--rfc` only; `--by orchestrator` with `--item-kind`, `--body-file` or `--body-from-board` refused; say what one person form signs when `--rfc` and `--item-kind` are combined; the `human:merge` guard at ledger.sh:667-668 admits a decider form only with `--merge-sha`. Rows for each.
6. Tag parsing: a question line carries exactly one tag; any tag other than `none` wins; two tags make the line unclassified; a value outside `1|2|3|4|none|<kinds_add name>` is kind 4 and is not echoed. Rows and a mutation.
7. Coverage gaps: make `questions` print the tags from the full sources (or amend FR-007) and test it; add `evals/action-text-is-data` to the eval list; derive the test-file list from a grep of the changed verbs (smoke-forward, smoke-rework, smoke-rework-ruling, smoke-lane-driver, smoke-lane-driver-security).
8. [DECISION] Delegated `reopen` on any entry, combined with `merge_by: auto`, lets orchestrator-written follow-up text reach a builder and merge with no person and no intake gate. Either keep it as the spec has it and show it in the grant preview, or make `reopen` person-only (or delegable only without a merge-auto grant).

## Segment — person answer — 2026-12-05 — cap 3
