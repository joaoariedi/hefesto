# shellcheck shell=bash
#
# plan-review-rounds smoke checks, part 11: the planner works through plan-review rounds on its own, up to a cap, and
# every round is logged in <spec dir>/plan-review.md (HEF-21; FR-001..FR-010, SC-001..SC-005).
#
# SOURCED by tests/smoke.sh, never run on its own. Self-contained: temp repositories with a spec dir, the round helper
# driven directly, and the launcher run against a fake planner that drives the real helper (constitution 3: the
# assertions sit on the helper's printed action and the ledger, never on model prose). Every guard has a mutant.

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] || ! declare -F ok bad head_ sld >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-plan-review.sh: source it from tests/smoke.sh (needs REPO, SMOKE_HOME as HOME, ok, bad, head_, sld)"
  else echo "tests/smoke-plan-review.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

pr_git() { git -c user.email=t@t -c user.name=t "$@"; }
pr_repo() { # → a fresh repository with .specify/specs/pr/plan.md; prints its path
  local t; t="$(cd "$(mktemp -d)" && pwd -P)"
  ( cd "$t" && git init -q -b main . && pr_git commit -q --allow-empty -m init && mkdir -p .specify/specs/pr .claude \
    && printf '# Plan\n' > .specify/specs/pr/plan.md ) >/dev/null 2>&1
  printf '%s\n' "$t"
}
# pr_h <repo> args… — the round helper from the repository, as a person runs it (HEFESTO_WORKER=0) unless PR_WORKER is set
pr_h() { local t="$1"; shift; (cd "$t" && HEFESTO_WORKER="${PR_WORKER:-0}" bash "${PR_HOOKS:-$REPO/hooks}/speckit-helper.sh" plan-review-round "$@" 2>&1); }
pr_seq() { # repo cap verdict… → the printed actions, space-separated (a refusal prints "refused")
  local t="$1" c="$2" v a out=""; shift 2
  for v; do a="$(pr_h "$t" --spec-dir .specify/specs/pr --cap "$c" --verdict "$v")" || a=refused; out="$out${out:+ }$a"; done
  printf '%s\n' "$out"
}
pr_rounds() { grep -c '^## Round ' "$1/.specify/specs/pr/plan-review.md" 2>/dev/null || echo 0; }
pr_mirror() { # → a temp hook folder of links to every hook, for a mutant to replace one file in
  local md h; md="$(mktemp -d)"; for h in "$REPO"/hooks/*.sh; do ln -s "$h" "$md/$(basename "$h")"; done; printf '%s\n' "$md"
}
pr_mut() { # label file sed-expr test-fn — a mutant of hooks/<file> must turn test-fn red
  local md red; md="$(pr_mirror)"; rm "$md/$2"; sed "$3" "$REPO/hooks/$2" > "$md/$2"
  if cmp -s "$REPO/hooks/$2" "$md/$2"; then bad "mutant did not apply to $2: $1"; rm -rf "$md"; return; fi
  # the block closed inside the subshell (MUT_OPEN/TIERS_D empty): test-fn's own bad calls are its red, never this
  # block's verdict (suite-tiers D13)
  red="$(mut_close_here; x_fail=0; PR_HOOKS="$md" "$4" >/dev/null 2>&1; echo "$x_fail")"; rm -rf "$md"
  [ "$red" = 1 ] && ok "mutant killed: $1" || bad "mutant survived: $1"
}
mut_helper pr_mut

# --- (a) (b) (c) the decision table, on the helper (FR-001, FR-002) --------------------------------------------------
head_ "plan-review-round: revise until approve, a decision blocks on its round, the cap blocks (FR-001, FR-002)"
pr_case_a() { # FR-001 FR-002 US1
  local t; t="$(pr_repo)"
  [ "$(pr_seq "$t" 5 REVISE_PLAN REVISE_PLAN REVISE_PLAN APPROVE)" = "revise revise revise approve" ] && [ "$(pr_rounds "$t")" = 4 ] \
    || { bad "FR-002 (a) REVISE_PLAN ×3 then APPROVE → revise revise revise approve, 4 rounds logged (got '$(cat "$t/.specify/specs/pr/plan-review.md" 2>&1 | head -c 300)')"; x_fail=1; }
  rm -rf "$t"; t="$(pr_repo)"
  [ "$(pr_seq "$t" 5 APPROVE)" = approve ] && [ "$(pr_rounds "$t")" = 1 ] || { bad "FR-002 (a) APPROVE on round 1 → approve, 1 round"; x_fail=1; }
  rm -rf "$t"
}
pr_case_b() { # FR-002 US2: NEEDS_DISCUSSION, a [DECISION] finding, --decision → block decision on that round; then refused
  local t a; t="$(pr_repo)"
  [ "$(pr_seq "$t" 5 NEEDS_DISCUSSION)" = "block decision" ] || { bad "FR-002 (b) NEEDS_DISCUSSION on round 1 → block decision"; x_fail=1; }
  pr_h "$t" --spec-dir .specify/specs/pr --cap 5 --verdict APPROVE >/dev/null && { bad "FR-001 (b) a --verdict after a blocked round must be refused until a person's input"; x_fail=1; }
  grep -qF 'blocked on a decision' <<<"$(pr_h "$t" --spec-dir .specify/specs/pr --cap 5 --verdict APPROVE)" || { bad "FR-001 (b) the refusal names the blocked round"; x_fail=1; }
  [ "$(pr_h "$t" --spec-dir .specify/specs/pr --cap 5 --person-input answer)" = segment ] && [ "$(pr_seq "$t" 5 APPROVE)" = approve ] \
    || { bad "FR-008 (b) a person's answer reopens recording"; x_fail=1; }
  rm -rf "$t"; t="$(pr_repo)"
  printf '1. [DECISION] pick a storage engine\n' > "$t/.specify/specs/pr/.review-findings.md"
  a="$(pr_h "$t" --spec-dir .specify/specs/pr --cap 5 --verdict REVISE_PLAN --findings-file .specify/specs/pr/.review-findings.md)"
  [ "$a" = "block decision" ] && grep -qx 'decision: yes' "$t/.specify/specs/pr/plan-review.md" || { bad "FR-002 (b) a [DECISION] finding on round 1 → block decision, decision: yes logged (got '$a')"; x_fail=1; }
  rm -rf "$t"; t="$(pr_repo)"
  pr_seq "$t" 3 REVISE_PLAN REVISE_PLAN >/dev/null
  [ "$(pr_h "$t" --spec-dir .specify/specs/pr --cap 3 --verdict REVISE_PLAN --decision)" = "block decision" ] || { bad "FR-002 (b) --decision on round 3 = cap → block decision, never block cap"; x_fail=1; }
  rm -rf "$t"
}
pr_case_c() { # FR-002 FR-003 US3: block cap on round N = cap; the next round refused; the log untouched by the refusal
  local t c; t="$(pr_repo)"
  [ "$(pr_seq "$t" 5 REVISE_PLAN REVISE_PLAN REVISE_PLAN REVISE_PLAN REVISE_PLAN)" = "revise revise revise revise block cap" ] || { bad "FR-002 (c) REVISE_PLAN ×5 at cap 5 → block cap on round 5"; x_fail=1; }
  cp "$t/.specify/specs/pr/plan-review.md" "$t/before"
  pr_h "$t" --spec-dir .specify/specs/pr --cap 5 --verdict REVISE_PLAN >/dev/null && { bad "FR-001 (c) a sixth round must be refused"; x_fail=1; }
  cmp -s "$t/before" "$t/.specify/specs/pr/plan-review.md" || { bad "FR-001 (c) the refused sixth round must leave the log byte-identical"; x_fail=1; }
  rm -rf "$t"; t="$(pr_repo)"
  [ "$(pr_seq "$t" 1 REVISE_PLAN)" = "block cap" ] || { bad "FR-002 (c) cap 1: the first REVISE_PLAN blocks"; x_fail=1; }
  rm -rf "$t"; t="$(pr_repo)"
  [ "$(pr_seq "$t" 3 REVISE_PLAN REVISE_PLAN REVISE_PLAN)" = "revise revise block cap" ] || { bad "FR-002 (c) cap 3 blocks on round 3"; x_fail=1; }
  rm -rf "$t"; t="$(pr_repo)"   # FR-003: no --cap → the config at the git top
  printf '{"orchestrate":{"plan_review_rounds":2}}\n' > "$t/.claude/project-status.json"
  [ "$(pr_h "$t" --spec-dir .specify/specs/pr --verdict REVISE_PLAN; pr_h "$t" --spec-dir .specify/specs/pr --verdict REVISE_PLAN)" = "$(printf 'revise\nblock cap')" ] \
    || { bad "FR-003 (c) with no --cap the cap is orchestrate.plan_review_rounds (2)"; x_fail=1; }
  rm -rf "$t"
}
x_fail=0; pr_case_a; pr_case_b; pr_case_c
[ "$x_fail" = 0 ] && ok "plan-review-round: revise ×3 → approve (4 rounds), decisions block on their round and stop recording, the cap blocks and the next round is refused (FR-001, FR-002, FR-003)"
mut_run hooks/plan-review-lib.sh "FR-002 the cap check -ge → -gt" pr_mut "FR-002 the cap check -ge → -gt" plan-review-lib.sh 's/\[ "\$3" -ge "\$4" \]/[ "$3" -gt "$4" ]/' pr_case_c
mut_run hooks/plan-review-lib.sh "FR-002 the decision line dropped" pr_mut "FR-002 the decision line dropped" plan-review-lib.sh '/\[ "\$2" = 1 \] && { echo "block decision"/d' pr_case_b
mut_run hooks/plan-review-lib.sh "FR-001 the blocked-segment check dropped" pr_mut "FR-001 the blocked-segment check dropped" plan-review-lib.sh '/prr_segment_blocked "\$log" && prr_die/d' pr_case_b

# --- (d) the cap's range (FR-003) --------------------------------------------------------------------------------------
head_ "plan_review_rounds: an integer from 1 to 20, refused otherwise by the helper (FR-003)"
pr_case_d() {
  local t v o; t="$(pr_repo)"
  for v in 0 -1 2.5 '"5"' 21 false; do
    o="$(pr_h "$t" --spec-dir .specify/specs/pr --cap "$v" --verdict APPROVE)" && { bad "FR-003 (d) --cap $v must be refused"; x_fail=1; }
    grep -qF "from 1 to 20 — got '$v'" <<<"$o" || { bad "FR-003 (d) the --cap $v refusal names the value and the range: $o"; x_fail=1; }
    printf '{"orchestrate":{"plan_review_rounds":%s}}\n' "$v" > "$t/.claude/project-status.json"
    pr_h "$t" --spec-dir .specify/specs/pr --verdict APPROVE >/dev/null && { bad "FR-003 (d) plan_review_rounds $v in the config must be refused"; x_fail=1; }
  done
  [ ! -e "$t/.specify/specs/pr/plan-review.md" ] || { bad "FR-003 (d) a refused cap must write no log"; x_fail=1; }
  rm -rf "$t"
}
x_fail=0; pr_case_d
[ "$x_fail" = 0 ] && ok "plan_review_rounds 0, -1, 2.5, \"5\", 21 and false are refused as --cap and in the config, naming the value and the range (FR-003)"
mut_run hooks/plan-review-lib.sh "FR-003 the upper bound widened" pr_mut "FR-003 the upper bound widened" plan-review-lib.sh 's/-le 20 \]/-le 99 ]/' pr_case_d

# --- (f) a person's input opens a segment (FR-007, FR-008) -------------------------------------------------------------
head_ "plan-review-round --person-input: a segment restarts the count; person review is unbounded; workers are refused (FR-007, FR-008)"
pr_case_f() {
  local t log; t="$(pr_repo)"; log="$t/.specify/specs/pr/plan-review.md"
  pr_seq "$t" 2 REVISE_PLAN REVISE_PLAN >/dev/null
  [ "$(pr_h "$t" --spec-dir .specify/specs/pr --cap 2 --person-input answer)" = segment ] && grep -q '^## Segment — person answer — .* — cap 2$' "$log" \
    || { bad "FR-008 (f) --person-input answer opens a 'person answer' segment"; x_fail=1; }
  cp "$log" "$t/before"
  [ "$(pr_h "$t" --spec-dir .specify/specs/pr --cap 2 --person-input answer)" = segment ] && cmp -s "$t/before" "$log" \
    || { bad "FR-008 (f) a repeat of the same kind on an empty segment appends nothing"; x_fail=1; }
  pr_h "$t" --spec-dir .specify/specs/pr --cap 3 --verdict REVISE_PLAN >/dev/null && { bad "FR-007 (f) an explicit --cap that differs from the segment's must be refused"; x_fail=1; }
  [ "$(pr_seq "$t" 2 REVISE_PLAN)" = revise ] || { bad "FR-008 (f) the counter restarts: round 1 of the new segment → revise"; x_fail=1; }
  [ "$(pr_seq "$t" 2 REVISE_PLAN)" = "block cap" ] || { bad "FR-008 (f) the new segment's cap binds again"; x_fail=1; }
  # a person's own review: no-op while open, never block cap; a lane's --cap verdict there opens a lane review segment
  [ "$(pr_h "$t" --spec-dir .specify/specs/pr --person-input review)" = segment ] || { bad "FR-008 (f) --person-input review opens a segment"; x_fail=1; }
  cp "$log" "$t/before"; pr_h "$t" --spec-dir .specify/specs/pr --person-input review >/dev/null
  cmp -s "$t/before" "$log" || { bad "FR-008 (f) --person-input review is a no-op in an open, unblocked person review segment"; x_fail=1; }
  [ "$(for _ in 1 2 3 4 5 6; do pr_h "$t" --spec-dir .specify/specs/pr --verdict REVISE_PLAN; done | sort -u)" = revise ] \
    || { bad "FR-002 (f) six REVISE_PLAN in a person review segment never print block cap"; x_fail=1; }
  [ "$(pr_seq "$t" 4 REVISE_PLAN)" = revise ] && grep -q '^## Segment — lane review — .* — cap 4$' "$log" \
    || { bad "FR-007 (f) a --cap verdict in a person review segment opens a lane review segment with that cap"; x_fail=1; }
  # inside a launched worker, the person-only paths are refused; HEFESTO_WORKER=0 is not a worker
  PR_WORKER=1 pr_h "$t" --spec-dir .specify/specs/pr --person-input review >/dev/null && { bad "FR-001 (f) HEFESTO_WORKER=1 refuses --person-input review"; x_fail=1; }
  PR_WORKER=1 pr_h "$t" --spec-dir .specify/specs/pr --verdict REVISE_PLAN >/dev/null && { bad "FR-001 (f) HEFESTO_WORKER=1 refuses a --verdict without --cap"; x_fail=1; }
  PR_WORKER=0 pr_h "$t" --spec-dir .specify/specs/pr --verdict REVISE_PLAN >/dev/null || { bad "FR-001 (f) HEFESTO_WORKER=0 is a person's session: a --verdict without --cap passes"; x_fail=1; }
  rm -rf "$t"
}
x_fail=0; pr_case_f
[ "$x_fail" = 0 ] && ok "--person-input opens a segment and restarts the count, idempotently; a person review never hits the cap; a lane's --cap opens a lane review; workers cannot take the person paths (FR-007, FR-008)"
mut_run hooks/plan-review-lib.sh "FR-001 the worker guard dropped" pr_mut "FR-001 the worker guard dropped" plan-review-lib.sh '/prr_worker && \[ -z "\$PRR_CAP_FLAG" \] && prr_die/d' pr_case_f
mut_run hooks/plan-review-lib.sh "FR-002 the bound dropped (a person review hits the cap)" pr_mut "FR-002 the bound dropped (a person review hits the cap)" plan-review-lib.sh 's/\[ "\$5" = 1 \] && \[ "\$3"/[ "$3"/' pr_case_f

# --- (i) every refusal leaves the log byte-identical and the findings consumed (FR-001) -------------------------------
head_ "plan-review-round refusals: the log is byte-identical and the findings file is gone (FR-001)"
pr_refusal() { # label setup-fn args… — runs one refusal after a two-round log; checks rc, cmp, the findings file
  local t log ff="$1"; shift; t="$(pr_repo)"; log="$t/.specify/specs/pr/plan-review.md"
  pr_seq "$t" 5 REVISE_PLAN REVISE_PLAN >/dev/null; "$1" "$t"; shift
  [ -f "$t/.specify/specs/pr/.review-findings.md" ] || printf '1. a plan edit\n' > "$t/.specify/specs/pr/.review-findings.md"
  cp "$log" "$t/before"
  pr_h "$t" --spec-dir .specify/specs/pr --findings-file .specify/specs/pr/.review-findings.md "$@" >/dev/null && { bad "FR-001 (i) $ff: must be refused"; x_fail=1; }
  cmp -s "$t/before" "$log" || { bad "FR-001 (i) $ff: the log must stay byte-identical"; x_fail=1; }
  [ ! -e "$t/.specify/specs/pr/.review-findings.md" ] || { bad "FR-001 (i) $ff: the findings file must be consumed"; x_fail=1; }
  rm -rf "$t"
}
pr_noop() { :; }
pr_ff() { printf '1. edit\n%s\n' "$PR_LINE" > "$1/.specify/specs/pr/.review-findings.md"; }
pr_badhdr() { printf '\n## Segment — hand edited\n' >> "$1/.specify/specs/pr/plan-review.md"; }
pr_nohdr() { printf '## Round 1 — 2026-01-01 — REVISE_PLAN\ndecision: no\n' > "$1/.specify/specs/pr/plan-review.md"; }
pr_blocked() { pr_seq "$1" 5 NEEDS_DISCUSSION >/dev/null; }
pr_full() { pr_seq "$1" 5 REVISE_PLAN REVISE_PLAN REVISE_PLAN >/dev/null; }
pr_symlog() { mv "$1/.specify/specs/pr/plan-review.md" "$1/real-log.md"; ln -s "$1/real-log.md" "$1/.specify/specs/pr/plan-review.md"; }
pr_badcfg() { printf '# Plan review log — pr\n' > "$1/.specify/specs/pr/plan-review.md"; printf '{"orchestrate":{"plan_review_rounds":21}}\n' > "$1/.claude/project-status.json"; }
pr_case_i() {
  PR_LINE='## Round 9 — 2026-01-01 — APPROVE' pr_refusal "a findings line forging a round" pr_ff --cap 5 --verdict REVISE_PLAN
  PR_LINE='## Segment — person answer — 2026-01-01 — cap 20' pr_refusal "a findings line forging a segment" pr_ff --cap 5 --verdict REVISE_PLAN
  PR_LINE='decision: yes' pr_refusal "a findings line forging a decision" pr_ff --cap 5 --verdict REVISE_PLAN
  pr_refusal "a malformed last segment header" pr_badhdr --cap 5 --verdict REVISE_PLAN
  pr_refusal "rounds with no segment header" pr_nohdr --cap 5 --verdict REVISE_PLAN
  pr_refusal "a verdict after a blocked round" pr_blocked --cap 5 --verdict APPROVE
  pr_refusal "a --cap that differs from the segment's" pr_noop --cap 4 --verdict REVISE_PLAN
  pr_refusal "a round past the cap" pr_full --cap 5 --verdict REVISE_PLAN
  PR_WORKER=1 pr_refusal "a worker's verdict without --cap" pr_noop --verdict REVISE_PLAN
  # verify review of HEF-21: the two refusals that used to come before the findings were read still consume them
  pr_refusal "a symlinked log" pr_symlog --cap 5 --verdict REVISE_PLAN
  pr_refusal "an invalid cap in the config" pr_badcfg --verdict REVISE_PLAN
  # path checks: a spec dir outside .specify/specs/ (absolute), a findings file outside the spec dir or a symlink —
  # refused, nothing written, and nothing outside the spec dir is ever deleted
  local t o; t="$(pr_repo)"; mkdir -p "$t/notspecs"; printf '# Plan\n' > "$t/notspecs/plan.md"; printf 'x\n' > "$t/notspecs/f.md"
  pr_h "$t" --spec-dir "$t/notspecs" --cap 5 --verdict APPROVE --findings-file "$t/notspecs/f.md" >/dev/null && { bad "FR-001 (i) an absolute spec dir outside .specify/specs/ must be refused"; x_fail=1; }
  [ -f "$t/notspecs/f.md" ] && [ ! -e "$t/notspecs/plan-review.md" ] || { bad "FR-001 (i) a spec dir outside .specify/specs/ is never written to or deleted from"; x_fail=1; }
  printf 'x\n' > "$t/outside.md"; ln -s "$t/outside.md" "$t/.specify/specs/pr/.review-findings.md"
  pr_h "$t" --spec-dir .specify/specs/pr --cap 5 --verdict APPROVE --findings-file .specify/specs/pr/.review-findings.md >/dev/null && { bad "FR-001 (i) a symlinked findings file must be refused"; x_fail=1; }
  pr_h "$t" --spec-dir .specify/specs/pr --cap 5 --verdict APPROVE --findings-file "$t/outside.md" >/dev/null && { bad "FR-001 (i) a findings file outside the spec dir must be refused"; x_fail=1; }
  [ -f "$t/outside.md" ] && [ ! -e "$t/.specify/specs/pr/plan-review.md" ] || { bad "FR-001 (i) refused path checks write no log and delete nothing outside the spec dir"; x_fail=1; }
  ln -s "$t/outside.md" "$t/.specify/specs/pr/plan-review.md"; rm -f "$t/.specify/specs/pr/.review-findings.md"
  pr_h "$t" --spec-dir "$t/.specify/specs/pr" --cap 5 --verdict APPROVE >/dev/null && { bad "FR-001 (i) a symlinked log must be refused"; x_fail=1; }
  [ "$(cat "$t/outside.md")" = x ] || { bad "FR-001 (i) a symlinked log is never followed"; x_fail=1; }
  rm -rf "$t"
  # code review of HEF-21: the findings file is only ever .review-findings.md — never the log or the plan it would delete
  local f; for f in plan-review.md plan.md; do t="$(pr_repo)"; pr_seq "$t" 5 REVISE_PLAN >/dev/null; cp "$t/.specify/specs/pr/$f" "$t/before"
    pr_h "$t" --spec-dir .specify/specs/pr --cap 5 --verdict REVISE_PLAN --findings-file ".specify/specs/pr/$f" >/dev/null && { bad "FR-001 (i) --findings-file naming $f must be refused"; x_fail=1; }
    cmp -s "$t/before" "$t/.specify/specs/pr/$f" || { bad "FR-001 (i) --findings-file naming $f must leave it in place, byte-identical"; x_fail=1; }
    rm -rf "$t"; done
}
x_fail=0; pr_case_i
[ "$x_fail" = 0 ] && ok "every refusal (forged lines ×3, malformed or missing header, blocked, cap mismatch, past cap, worker, paths) leaves the log byte-identical and consumes the findings (FR-001)"
# retargeted at HEF-84: the regex also names required: and optional: (plan-review-cap-delegation/FR-001)
mut_run hooks/plan-review-lib.sh "FR-001 the forgery check dropped" pr_mut "FR-001 the forgery check dropped" plan-review-lib.sh "s/'^(## (Round|Segment) |decision:|required:|optional:)'/'^NEVER-MATCHES'/" pr_case_i
mut_run hooks/plan-review-lib.sh "FR-001 the forgery check narrowed to the two headers" pr_mut "FR-001 the forgery check narrowed to the two headers" plan-review-lib.sh "s/'^(## (Round|Segment) |decision:|required:|optional:)'/'^## (Round|Segment) '/" pr_case_i
mut_run hooks/plan-review-lib.sh "FR-001 the findings-file name pin dropped" pr_mut "FR-001 the findings-file name pin dropped" plan-review-lib.sh '/= .review-findings.md \] || prr_die/d' pr_case_i
mut_run hooks/plan-review-lib.sh "FR-001 the delete-on-refusal dropped" pr_mut "FR-001 the delete-on-refusal dropped" plan-review-lib.sh 's/; rm -f -- "\$ff"$//' pr_case_i

# --- (k) required:/optional: per round and the anchored [DECISION] (HEF-84) -------------------------------------------
# plan-review-cap-delegation/FR-001 plan-review-cap-delegation/FR-017 plan-review-cap-delegation/SC-005 plan-review-cap-delegation/SC-008
head_ "plan-review-round: required:/optional: logged per round; [DECISION] and [OPTIONAL] count only at a change's start (HEF-84)"
pr_rec() { # repo findings-text → the helper's action on a fresh log
  local t="$1"; rm -f "$t/.specify/specs/pr/plan-review.md"; printf '%s\n' "$2" > "$t/.specify/specs/pr/.review-findings.md"
  pr_h "$t" --spec-dir .specify/specs/pr --cap 5 --verdict REVISE_PLAN --findings-file .specify/specs/pr/.review-findings.md || echo refused
}
pr_round() { sed -n '/^## Round /,$p' "$1/.specify/specs/pr/plan-review.md" 2>/dev/null | sed -n '2,4p' | tr '\n' '|'; }   # decision|required|optional|
pr_k() { # repo findings want-action want-lines label
  local a r; a="$(pr_rec "$1" "$2")"; r="$(pr_round "$1")"
  [ "$a" = "$3" ] && [ "$r" = "$4" ] || { bad "$5 → '$3' with '$4' (got '$a' with '$r')"; x_fail=1; }
}
pr_case_k() {
  local t; t="$(pr_repo)"
  # T17 (FR-001, SC-005)
  pr_k "$t" $'1. add a test row\n2. [OPTIONAL] reword the intro\n3. a mutant' revise 'decision: no|required: 1,3|optional: 2|' "FR-001 (k) an [OPTIONAL] change listed optional, the rest required"
  pr_k "$t" $'1. [DECISION] [OPTIONAL] pick a store\n2. [OPTIONAL] a nicety' "block decision" 'decision: yes|required: 1|optional: 2|' "FR-001 (k) [DECISION] + [OPTIONAL] is a decision, listed required"
  pr_k "$t" '1. [OPTIONAL] **[DECISION]** pick a store' "block decision" 'decision: yes|required: 1|optional: none|' "FR-001 (k) [OPTIONAL] then [DECISION] is a decision too (review F2)"
  pr_k "$t" $'1. a fix that mentions [OPTIONAL] mid-line' revise 'decision: no|required: 1|optional: none|' "FR-001 (k) a mid-line [OPTIONAL] leaves the change required"
  pr_k "$t" $'1. outside the list\n## Suggested Changes\n1. [OPTIONAL] inside\n2. inside too' revise 'decision: no|required: 2|optional: 1|' "FR-001 (k) only the lines under the Suggested Changes heading count"
  pr_k "$t" 'no numbered change at all' revise 'decision: no|required: none|optional: none|' "FR-001 (k) no numbered change → none and none"
  PR_LINE='required: 1' pr_refusal "a findings line forging required:" pr_ff --cap 5 --verdict REVISE_PLAN
  PR_LINE='optional: 2' pr_refusal "a findings line forging optional:" pr_ff --cap 5 --verdict REVISE_PLAN
  # review of HEF-84: no space after the colon is a forged line too — it reached the log and the questions index
  PR_LINE='required:9' pr_refusal "a findings line forging required: with no space" pr_ff --cap 5 --verdict REVISE_PLAN
  # T18 (FR-017, SC-008): (a) a change starting with [DECISION]; (b) quoted mid-line; (c) not mentioned; (d) markup; (e) a later heading
  pr_k "$t" '1. [DECISION] which queue' "block decision" 'decision: yes|required: 1|optional: none|' "FR-017 (a) a change beginning [DECISION]"
  pr_k "$t" $'1. a fix\n2. the brief quotes "[DECISION]" mid-line' revise 'decision: no|required: 1,2|optional: none|' "FR-017 (b) a [DECISION] quoted mid-line"
  pr_k "$t" '1. a fix' revise 'decision: no|required: 1|optional: none|' "FR-017 (c) no [DECISION] at all"
  local m; for m in '**1.** [DECISION] which queue' '- 1. [DECISION] which queue' '> 1. [DECISION] which queue' '1. **[DECISION]** which queue'; do
    pr_k "$t" "$m" "block decision" 'decision: yes|required: 1|optional: none|' "FR-017 (d) markup before the prefix: $m"; done
  pr_k "$t" $'## Suggested Changes\n1. [DECISION] which queue\n## Suggested Changes\n2. a fix' "block decision" 'decision: yes|required: 1,2|optional: none|' "FR-017 (e) a second Suggested Changes heading does not hide the first's [DECISION]"
  # the question tail's round index shows both lines
  pr_rec "$t" $'1. a fix\n2. [OPTIONAL] a nicety' >/dev/null
  grep -qF '  optional: 2' <<<"$(pr_tail "$t" "$t/.specify/specs/pr" 7000)" || { bad "FR-001 (k) the question tail's round index shows required:/optional:"; x_fail=1; }
  rm -rf "$t"
}
pr_tail() { bash -c '. "$1"; shift; prr_question_tail "$@"' _ "${PR_HOOKS:-$REPO/hooks}/plan-review-lib.sh" "$@"; }   # (h) below reuses it
x_fail=0; pr_case_k
[ "$x_fail" = 0 ] && ok "required:/optional: written per round (unmarked = required, [DECISION] required), forged lines refused; [DECISION] decides only at a change's start, through list, quote and emphasis markup (plan-review-cap-delegation/FR-001, FR-017)"
mut_run hooks/plan-review-lib.sh "plan-review-cap-delegation/FR-017 the substring match restored" pr_mut "plan-review-cap-delegation/FR-017 the substring match restored" plan-review-lib.sh "s/^  grep -q \$'\\\\tdecision\$' <<<\"\$PRR_SCAN\" && dec=1/  grep -qF '[DECISION]' <<<\"\$PRR_FX\" \&\& dec=1/" pr_case_k
mut_run hooks/plan-review-lib.sh "plan-review-cap-delegation/FR-017 the markup prefix dropped from the change regex" pr_mut "plan-review-cap-delegation/FR-017 the markup prefix dropped from the change regex" plan-review-lib.sh 's/(l !~ \/^\[\[:space:\]>\*_`-\]\*/(l !~ \/^[[:space:]]*/' pr_case_k
mut_run hooks/plan-review-lib.sh "plan-review-cap-delegation/FR-017 the first-heading guard dropped" pr_mut "plan-review-cap-delegation/FR-017 the first-heading guard dropped" plan-review-lib.sh 's/ !h && \/^#+/ \/^#+/' pr_case_k
mut_run hooks/plan-review-lib.sh "plan-review-cap-delegation/FR-001 the anchor dropped (a mid-line [OPTIONAL] reads optional)" pr_mut "plan-review-cap-delegation/FR-001 the anchor dropped (a mid-line [OPTIONAL] reads optional)" plan-review-lib.sh 's/t ~ \/^\\\[OPTIONAL\\\]\//t ~ \/\\[OPTIONAL\\]\//' pr_case_k
mut_run hooks/plan-review-lib.sh "plan-review-cap-delegation/FR-001 [OPTIONAL] before [DECISION] read as optional (review F2)" pr_mut "plan-review-cap-delegation/FR-001 [OPTIONAL] before [DECISION] read as optional (review F2)" plan-review-lib.sh 's/d = t; sub(\/^\\\[OPTIONAL\\\]\[\*_`\[:space:\]\]\*\/, "", d)/d = t/' pr_case_k
mut_run hooks/plan-review-lib.sh "plan-review-cap-delegation/FR-001 the forgery regex reverted" pr_mut "plan-review-cap-delegation/FR-001 the forgery regex reverted" plan-review-lib.sh "s/|decision:|required:|optional:)'/|decision:)'/" pr_case_k
mut_run hooks/plan-review-lib.sh "plan-review-cap-delegation/FR-001 the forgery regex needs a space after the colon again (review of HEF-84)" pr_mut "plan-review-cap-delegation/FR-001 the forgery regex needs a space after the colon again (review of HEF-84)" plan-review-lib.sh "s/|decision:|required:|optional:)'/|decision: |required: |optional: )'/" pr_case_k

# --- the launcher: cap validation (d), prompts (e), a retry keeps the segment's cap (g), the fake planner (a)–(c) ------
pr_bin="$(mktemp -d)"; pr_cfg="$(mktemp -d)"
cat > "$pr_bin/claude" <<CLEOF
#!/bin/bash
# FakePlannerReviewer: makes the worktree and plan.md, then records each verdict of the verdicts file through the REAL
# helper, as /hefesto:hef.review would, with the cap the prompt names and the ABSOLUTE --spec-dir of a lane
printf '%s\n' "\$*" >> "$pr_bin/calls"
prev=""; w=""; for a in "\$@"; do if [ "\$prev" = "-w" ]; then w="\$PWD/.claude/worktrees/\$a"; git worktree add -q "\$w" -b "\$a" >/dev/null 2>&1 && git -C "\$w" -c user.email=t@t -c user.name=t commit -q --allow-empty -m "plan \$a" >/dev/null 2>&1; fi; prev="\$a"; done
cap="\$(printf '%s\n' "\$*" | sed -n 's/.*hef\.review plan --cap \([0-9][0-9]*\).*/\1/p' | head -1)"
sd="\$w/.specify/specs/pr"; mkdir -p "\$sd"; printf '# Plan\n' > "\$sd/plan.md"; : > "$pr_bin/actions"; oc=failed
while read -r v; do set --
  [ "\$v" = DECISION ] && { v=REVISE_PLAN; printf '1. [DECISION] which store\n' > "\$sd/.review-findings.md"; set -- --findings-file "\$sd/.review-findings.md"; }
  a="\$(cd "\$w" && bash "$REPO/hooks/speckit-helper.sh" plan-review-round --cap "\$cap" --spec-dir "\$sd" --verdict "\$v" "\$@" 2>/dev/null)" || { oc=failed; break; }
  echo "\$a" >> "$pr_bin/actions"
  case "\$a" in approve) oc=tasks; break ;; block*) oc=blocked; break ;; esac
done < "$pr_bin/verdicts"
bo=null; [ "\$oc" = blocked ] && bo='"human:plan-review"'
printf '{"session_id":"p","total_cost_usd":0.1,"structured_output":{"summary":"planner summary","outcome":"%s","spec_dir":".specify/specs/pr","blocked_on":%s}}\n' "\$oc" "\$bo"
CLEOF
chmod +x "$pr_bin/claude"
pr_launch_repo() { # → a fresh tasks-repo board with HEF-1..HEF-4 in the ledger; $1 extra orchestrate keys
  local t; t="$(cd "$(mktemp -d)" && pwd -P)"
  ( cd "$t" && git init -q -b main . && pr_git commit -q --allow-empty -m init && mkdir -p tasks .claude \
    && printf '# TODO\n\n## HEF-1 — one\nb\n\n## HEF-2 — two\nb\n\n## HEF-3 — three\nb\n\n## HEF-4 — four\nb\n' > tasks/TODO.md \
    && printf '# D\n' > tasks/DOING.md && printf '# D\n' > tasks/DONE.md && printf '# B\n' > tasks/BACKLOG.md \
    && printf '{"source":"tasks-repo","root":"tasks","orchestrate":{"usd_cap":5,"daily_usd_cap":25%s}}\n' "${1:-}" > .claude/project-status.json \
    && for i in 1 2 3 4; do bash "$REPO/hooks/ledger.sh" init "HEF-$i" --kind tasks-repo --ref t >/dev/null; done ) >/dev/null 2>&1
  printf '%s\n' "$t"
}
pr_sl() { local t="$1"; shift; (cd "$t" && unset XDG_CACHE_HOME && PATH="$pr_bin:$PATH" CLAUDE_CONFIG_DIR="$pr_cfg" bash "${PR_HOOKS:-$REPO/hooks}/session-launch.sh" "$@" 2>&1); }
pr_spec_entry() { # repo — HEF-1 records .specify/specs/pr (relative to the top: no worktree)
  mkdir -p "$1/.specify/specs/pr"; printf '# Plan\n' > "$1/.specify/specs/pr/plan.md"
  (cd "$1" && bash "$REPO/hooks/ledger.sh" record HEF-1 --spec-dir .specify/specs/pr >/dev/null 2>&1)
}

head_ "session-launch plan: plan_review_rounds validated before any worker (FR-004)"
pr_case_dl() {
  local t v o; t="$(pr_launch_repo)"
  for v in 0 -1 2.5 '"5"' 21 false; do
    jq --argjson v "$v" '.orchestrate.plan_review_rounds = $v' "$t/.claude/project-status.json" > "$t/ps" && mv "$t/ps" "$t/.claude/project-status.json"
    : > "$pr_bin/calls"; o="$(pr_sl "$t" plan HEF-1)" && { bad "FR-004 (d) the launcher must refuse plan_review_rounds $v"; x_fail=1; }
    grep -qF 'from 1 to 20' <<<"$o" && [ ! -s "$pr_bin/calls" ] || { bad "FR-004 (d) plan_review_rounds $v: refused naming the range, before any worker: $o"; x_fail=1; }
  done
  rm -rf "$t"
}
x_fail=0; pr_case_dl
[ "$x_fail" = 0 ] && ok "the launcher refuses plan_review_rounds 0, -1, 2.5, \"5\", 21 and false before any worker starts (FR-004)"
mut_run hooks/session-launch.sh "FR-004 the launcher's jq back to // 5 (false defaults)" pr_mut "FR-004 the launcher's jq back to // 5 (false defaults)" session-launch.sh 's#plan_review_rounds | if .*tojson end#plan_review_rounds // 5#' pr_case_dl

head_ "planner prompts: the round-helper rule, never 'a second REVISE_PLAN' (FR-005, FR-006)"
pr_prompt_check() { # label prompt-text
  grep -qF 'second REVISE_PLAN' <<<"$2" && { bad "FR-005 (e) the $1 prompt still says 'a second REVISE_PLAN'"; x_fail=1; }
  grep -qF '/hefesto:hef.review plan --cap 5 --spec-dir' <<<"$2" || { bad "FR-005 (e) the $1 prompt names /hefesto:hef.review plan --cap"; x_fail=1; }
  grep -qF 'plan-review-round --verdict' <<<"$2" && { bad "FR-005 (e) the $1 prompt must never name plan-review-round --verdict"; x_fail=1; }
  grep -qF 'a refusal naming a blocked round → outcome "blocked"' <<<"$2" && grep -qF 'any other refusal → outcome "failed"' <<<"$2" \
    || { bad "FR-005 (e) the $1 prompt carries the refusal mapping"; x_fail=1; }
}
pr_case_e() {
  local t fresh resume md; t="$(pr_launch_repo)"
  fresh="$(pr_sl "$t" plan HEF-1 --dry-run)"; pr_spec_entry "$t"; resume="$(pr_sl "$t" plan HEF-1 --dry-run)"
  pr_prompt_check fresh "$fresh"; pr_prompt_check resume "$resume"
  grep -qF -- "--spec-dir <spec dir>" <<<"$fresh" || { bad "FR-005 (e) the fresh prompt has the <spec dir> placeholder"; x_fail=1; }
  grep -qF -- "--cap 5 --spec-dir $t/.specify/specs/pr after every plan change" <<<"$resume" || { bad "FR-005 (e) the resume prompt carries the real --spec-dir"; x_fail=1; }
  md="$(tr '\n' ' ' < "${PR_REVIEW_MD:-$REPO/commands/hef.review.md}")"
  grep -qF 'plan-review-round --verdict' <<<"$md" || { bad "FR-006 (e) hef.review.md records the round through plan-review-round --verdict"; x_fail=1; }
  grep -qF "Print \`next: <the helper's line>\`" <<<"$md" || { bad "FR-006 (e) hef.review.md prints next: and acts on it"; x_fail=1; }
  grep -qF 'Prefix a suggested change with `[DECISION]`' <<<"$md" || { bad "FR-006 (e) the reviewer brief asks for [DECISION] tags"; x_fail=1; }
  grep -qF 'plan-review-round --person-input review' <<<"$md" || { bad "FR-006 (e) a run without --cap opens a person review segment first"; x_fail=1; }
  # plan-review-cap-delegation/FR-002 plan-review-cap-delegation/FR-017 (T19): the brief defines [OPTIONAL], anchors both prefixes, forbids forged lines
  grep -qF 'Prefix a suggested change with `[OPTIONAL]`' <<<"$md" || { bad "plan-review-cap-delegation/FR-002 the reviewer brief defines [OPTIONAL]"; x_fail=1; }
  grep -qF 'Both prefixes count only at the start of a change' <<<"$md" || { bad "plan-review-cap-delegation/FR-017 the brief says the prefixes count only at a change's start"; x_fail=1; }
  grep -qF 'No findings line may start with `required:` or `optional:`' <<<"$md" || { bad "plan-review-cap-delegation/FR-002 the brief forbids findings lines starting required:/optional:"; x_fail=1; }
  grep -qF 'refusal naming a blocked round → outcome `blocked`' <<<"$md" && grep -qF 'any other refusal → outcome `failed`' <<<"$md" \
    || { bad "FR-006 (e) hef.review.md carries the refusal mapping"; x_fail=1; }
  rm -rf "$t"
}
x_fail=0; pr_case_e
# FR-008: a person's answer or revision notes open a segment first (the block wraps the person's text; this pins the rule)
pr_sl_src="$(cat "$REPO/hooks/session-launch.sh")"
grep -qF 'PRR_SEG/<kind>/answer' <<<"$pr_sl_src" && grep -qF 'PRR_SEG/<kind>/revision' <<<"$pr_sl_src" \
  && grep -qF 'plan-review-round --person-input <kind> --spec-dir $PRR_SD --cap $PRR_CAP' <<<"$pr_sl_src" \
  || { bad "FR-008 the answer and revision blocks tell the planner to run plan-review-round --person-input first"; x_fail=1; }
# FR-005 (verify review of HEF-21): the revision block names the review with the lane's flags — without --cap a worker's
# run is a person's, whose first step the worker guard refuses
grep -qF "run /hefesto:hef.review plan --cap '\"\$PRR_CAP\"' --spec-dir '\"\$PRR_SD\"' again" <<<"$pr_sl_src" \
  || { bad "FR-005 the revision block runs /hefesto:hef.review plan with --cap and --spec-dir"; x_fail=1; }
[ "$x_fail" = 0 ] && ok "both planner prompts send the planner through /hefesto:hef.review plan --cap, map a refusal, never name --verdict; hef.review.md records, prints next:, asks for [DECISION] (FR-005, FR-006, FR-008)"
mut_run hooks/session-launch.sh "FR-005 the refusal mapping dropped from the prompt" pr_mut "FR-005 the refusal mapping dropped from the prompt" session-launch.sh 's/ If the round helper refuses instead: .*your summary quoting it"$/"/' pr_case_e
mut_run hooks/session-launch.sh "FR-005 the fresh prompt's old sentence restored" pr_mut "FR-005 the fresh prompt's old sentence restored" session-launch.sh 's/for the review, \${PRR_RULE}\./blocked_on "human:plan-review" if the reviewer returns NEEDS_DISCUSSION or a second REVISE_PLAN./' pr_case_e
mut_run hooks/session-launch.sh "FR-005 the resume prompt loses the real --spec-dir" pr_mut "FR-005 the resume prompt loses the real --spec-dir" session-launch.sh 's/PRR_SD="\${SPEC_DIR:-<spec dir>}"/PRR_SD="<spec dir>"/' pr_case_e
pr_mdmut() { # label phrase — hef.review.md with the line holding <phrase> deleted must turn (e) red
  local m red; m="$(mktemp)"; grep -vF -- "$2" "$REPO/commands/hef.review.md" > "$m"
  if cmp -s "$REPO/commands/hef.review.md" "$m"; then bad "mutant did not apply to hef.review.md: $1"; rm -f "$m"; return; fi
  red="$(mut_close_here; x_fail=0; PR_REVIEW_MD="$m" pr_case_e >/dev/null 2>&1; echo "$x_fail")"; rm -f "$m"
  [ "$red" = 1 ] && ok "mutant killed: $1" || bad "mutant survived: $1"
}
mut_helper pr_mdmut
mut_run commands/hef.review.md "FR-006 the helper call deleted" pr_mdmut "FR-006 the helper call deleted" 'plan-review-round --verdict'
mut_run commands/hef.review.md "FR-006 the next: line deleted" pr_mdmut "FR-006 the next: line deleted" "Print \`next: <the helper's line>\`"
mut_run commands/hef.review.md "FR-006 the [DECISION] brief sentence deleted" pr_mdmut "FR-006 the [DECISION] brief sentence deleted" 'Prefix a suggested change with `[DECISION]`'
mut_run commands/hef.review.md "FR-006 the person-review first step deleted" pr_mdmut "FR-006 the person-review first step deleted" 'plan-review-round --person-input review'
mut_run commands/hef.review.md "FR-006 the refusal mapping deleted" pr_mdmut "FR-006 the refusal mapping deleted" 'refusal naming a blocked round'
mut_run commands/hef.review.md "plan-review-cap-delegation/FR-002 the [OPTIONAL] definition deleted" pr_mdmut "plan-review-cap-delegation/FR-002 the [OPTIONAL] definition deleted" 'Prefix a suggested change with `[OPTIONAL]`'
mut_run commands/hef.review.md "plan-review-cap-delegation/FR-017 the prefix-at-the-start sentence deleted" pr_mdmut "plan-review-cap-delegation/FR-017 the prefix-at-the-start sentence deleted" 'Both prefixes count only at the start of a change'
mut_run commands/hef.review.md "plan-review-cap-delegation/FR-002 the no-forged-lines sentence deleted" pr_mdmut "plan-review-cap-delegation/FR-002 the no-forged-lines sentence deleted" 'No findings line may start with `required:` or `optional:`'

head_ "session-launch plan: a retry keeps the open segment's cap after a config change (FR-004)"
pr_case_g() {
  local t o; t="$(pr_launch_repo ',"plan_review_rounds":3')"; pr_spec_entry "$t"
  pr_h "$t" --spec-dir .specify/specs/pr --cap 5 --verdict REVISE_PLAN >/dev/null
  o="$(pr_sl "$t" plan HEF-1 --dry-run)"
  grep -qF -- '--cap 5 --spec-dir' <<<"$o" && ! grep -qF -- '--cap 3' <<<"$o" || { bad "FR-004 (g) a retry passes the open segment's cap (5), not the changed config (3)"; x_fail=1; }
  pr_h "$t" --spec-dir .specify/specs/pr --person-input review >/dev/null
  grep -qF -- '--cap 3 --spec-dir' <<<"$(pr_sl "$t" plan HEF-1 --dry-run)" || { bad "FR-004 (g) a person review segment's cap does not bind: the configured value (3) goes"; x_fail=1; }
  rm -rf "$t"
}
x_fail=0; pr_case_g
[ "$x_fail" = 0 ] && ok "a plan retry keeps the open segment's cap after a config change; a person review segment passes the configured value (FR-004)"
mut_run hooks/plan-review-lib.sh "FR-004 the segment cap ignored on a retry" pr_mut "FR-004 the segment cap ignored on a retry" plan-review-lib.sh 's/|| sc="\$(prr_segment_cap "\$2")"/|| :/' pr_case_g

head_ "the planner loop end to end: tasks with no block; a decision or the cap blocks with the log in the question (FR-009, FR-010)"
pr_qf() { jq -r '.blocked_on.question_path // empty' "$(sld "$1")/$2.json" 2>/dev/null; }   # under the spec folder since HEF-61 (Amendment A1 H)
pr_case_e2e() {
  local t qf; t="$(pr_launch_repo)"
  printf 'REVISE_PLAN\nREVISE_PLAN\nREVISE_PLAN\nAPPROVE\n' > "$pr_bin/verdicts"; pr_sl "$t" plan HEF-1 >/dev/null
  [ "$(tr '\n' ' ' < "$pr_bin/actions")" = "revise revise revise approve " ] && jq -e '.phase == "tasks" and .blocked_on == null' "$(sld "$t")/HEF-1.json" >/dev/null 2>&1 \
    || { bad "FR-010 (a) revise ×3 then approve reaches tasks with no block (actions: $(tr '\n' ' ' < "$pr_bin/actions"), entry: $(jq -c '{p:.phase,b:.blocked_on}' "$(sld "$t")/HEF-1.json" 2>&1))"; x_fail=1; }
  printf 'DECISION\n' > "$pr_bin/verdicts"; pr_sl "$t" plan HEF-2 >/dev/null; qf="$(pr_qf "$t" HEF-2)"
  jq -e '.blocked_on.kind == "human:plan-review"' "$(sld "$t")/HEF-2.json" >/dev/null 2>&1 && grep -qF '## Review rounds' "$qf" && grep -qF 'decision: yes' "$qf" \
    || { bad "FR-010 (b) a [DECISION] on round 1 blocks human:plan-review with the round index in the question ($(head -c 300 "$qf" 2>&1))"; x_fail=1; }
  # HEF-61 Amendment A1 H (the owner's decision (c) on code review F14): the planner's questions land under the spec folder
  case "$qf" in */.questions/HEF-2.question-*.md) ;; *) bad "autonomy-policy/FR-007: the launcher must write the planner's question file under the spec folder's .questions/ — got '$qf'"; x_fail=1 ;; esac
  printf 'REVISE_PLAN\nREVISE_PLAN\nREVISE_PLAN\nREVISE_PLAN\nREVISE_PLAN\nREVISE_PLAN\n' > "$pr_bin/verdicts"; pr_sl "$t" plan HEF-3 >/dev/null; qf="$(pr_qf "$t" HEF-3)"
  [ "$(tail -1 "$pr_bin/actions")" = "block cap" ] && [ "$(grep -c . "$pr_bin/actions")" = 5 ] && jq -e '.blocked_on.kind == "human:plan-review"' "$(sld "$t")/HEF-3.json" >/dev/null 2>&1 \
    && grep -qF 'planner summary' "$qf" && grep -qF '## Round 5' "$qf" && grep -qF 'Full log: ' "$qf" \
    || { bad "FR-010 (c) REVISE_PLAN ×5 → block cap at round 5, human:plan-review, the question holds the summary and the log ($(head -c 300 "$qf" 2>&1))"; x_fail=1; }
  rm -rf "$t"
}
x_fail=0; pr_case_e2e
[ "$x_fail" = 0 ] && ok "a fake planner driving the real helper: revise ×3 → approve reaches tasks; a decision and the cap block human:plan-review with the review log in the question (FR-010 a–c, FR-009)"
# autonomy-followups/FR-001: the tail reaches the file only as plan_question_write's 5th argument (HEF-63)
mut_run hooks/session-launch.sh "FR-009 the question tail dropped from transcribe" pr_mut "FR-009 the question tail dropped from transcribe" session-launch.sh 's/ dir)" "\$QT")" || QF=""/ dir)")" || QF=""/' pr_case_e2e
mut_run hooks/spec-root-lib.sh "autonomy-policy/FR-007 the question file back in the ledger folder" pr_mut "autonomy-policy/FR-007 the question file back in the ledger folder" spec-root-lib.sh 's/qd="\$sd\/.questions" || { qd=""; qp=""; }/qd="" || { qd=""; qp=""; }/' pr_case_e2e

# --- HEF-63: the tail is staged with the summary, inside the budget; nothing appends to the placed file ----------------
# autonomy-followups/FR-001
head_ "the plan-review question file: summary + tail written before placement, ≤ 8,000 bytes; no append to it (HEF-63, autonomy-followups/FR-001)"
pr_rounds_of() { # repo n width — n REVISE_PLAN rounds, each with a findings line of <width> zeros (also used by (h) below)
  local i; for i in $(seq "$2"); do printf "%0${3}d\n" 0 > "$1/.specify/specs/pr/.review-findings.md"
    pr_h "$1" --spec-dir .specify/specs/pr --verdict REVISE_PLAN --findings-file .specify/specs/pr/.review-findings.md >/dev/null; done
}
pr_qtw() { # repo outcome-JSON → the path the launcher's two calls place: the tail composed first, staged with the summary
  local h="${PR_HOOKS:-$REPO/hooks}"; mkdir -p "$1/ld"
  # shellcheck disable=SC1091  # the real libs or a mutant's mirror
  ( . "$h/plan-review-lib.sh" && . "$h/spec-root-lib.sh" || exit 1
    plan_question_write "$(jq -nc --arg w "$1" '{id: "HEF-9", worktree: $w, spec_dir: ".specify/specs/pr"}')" "$2" "$1" "$1/ld" \
      "$(prr_question_tail_text "$2" "$1" "$1/.specify/specs/pr")" ) 2>/dev/null
}
pr_case_budget() {
  local t qf; t="$(pr_repo)"
  pr_h "$t" --spec-dir .specify/specs/pr --person-input review >/dev/null   # an unbounded person review holds 20 rounds
  pr_rounds_of "$t" 20 3700
  qf="$(pr_qtw "$t" "$(jq -nc --arg s "$(printf 'é%.0s' $(seq 2000))" '{summary: $s}')")"
  [ "${qf#"$t/.specify/specs/pr/.questions/"}" != "$qf" ] && [ "$(wc -c < "$qf")" -le 8000 ] && grep -qF '## Round 20' "$qf" \
    && [ "$(tail -n 1 "$qf" | cut -c 1-10)" = 'Full log: ' ] \
    || { bad "autonomy-followups/FR-001 (a) a 4,000-byte summary + 20 rounds: the placed file holds the tail, ≤ 8,000 bytes (got '$qf', $(wc -c < "$qf" 2>&1) bytes)"; x_fail=1; }
  rm -rf "$t/ld" "$t/.specify/specs/pr/.questions"; qf="$(pr_qtw "$t" "$(jq -nc --arg s "$(printf 'x%.0s' $(seq 7500))" '{summary: $s}')")"
  [ -f "$qf" ] && [ "$(wc -c < "$qf")" -le 8000 ] \
    || { bad "autonomy-followups/FR-001 (b) a 7,500-byte summary: the placed file stays ≤ 8,000 bytes (got '$qf', $(wc -c < "$qf" 2>&1) bytes)"; x_fail=1; }
  # verify F3: four-byte characters — 1,990 leave the tail a budget <= 0, 2,000 are 8,000 bytes before jq's newline
  local c; for c in 1990 2000; do
    rm -rf "$t/ld" "$t/.specify/specs/pr/.questions"; qf="$(pr_qtw "$t" "$(jq -nc --arg s "$(printf '\360\235\220\261%.0s' $(seq "$c"))" '{summary: $s}')")"
    [ -f "$qf" ] && [ "$(wc -c < "$qf")" -le 8000 ] \
      || { bad "autonomy-followups/FR-001 (c) a $c-character four-byte summary: the placed file stays ≤ 8,000 bytes (got '$qf', $(wc -c < "$qf" 2>&1) bytes)"; x_fail=1; }
  done
  # verify of rework 1, F1: a 100,000-byte summary is cut to 8,000 bytes and placed, never refused (main wrote it whole)
  rm -rf "$t/ld" "$t/.specify/specs/pr/.questions"; qf="$(pr_qtw "$t" "$(jq -nc --arg s "$(head -c 100000 /dev/zero | tr '\0' y)" '{summary: $s}')")"
  [ -f "$qf" ] && [ "$(wc -c < "$qf")" -eq 8000 ] \
    || { bad "autonomy-followups/FR-001 (d) a 100,000-byte summary: placed, cut to exactly 8,000 bytes (got '$qf', $(wc -c < "$qf" 2>&1) bytes)"; x_fail=1; }
  rm -rf "$t"
}
x_fail=0; pr_case_budget
[ "$x_fail" = 0 ] && ok "the tail is staged with the summary: 20 rounds and a 4,000-byte summary placed ≤ 8,000 bytes, a 7,500-byte summary too (autonomy-followups/FR-001)"
mut_run hooks/plan-review-lib.sh "autonomy-followups/FR-001 the byte budget ignores the summary" pr_mut "autonomy-followups/FR-001 the byte budget ignores the summary" plan-review-lib.sh 's/7600 - /76000 - /' pr_case_budget
mut_run hooks/spec-root-lib.sh "autonomy-followups/FR-001 the staged text not capped at 8,000 bytes" pr_mut "autonomy-followups/FR-001 the staged text not capped at 8,000 bytes" spec-root-lib.sh 's/ | head -c 8000 > "\$f"/ > "$f"/' pr_case_budget
# The mutant differs from the code only where a builtin printf writing past head's 8,000 bytes fails the pipe (SIGPIPE,
# as on Linux). On macOS /bin/bash 3.2 that pipe exits 0, so there the mutant is equivalent (CI smoke-macos, #243).
# On macOS the pipe is a race: it failed in one run and not in the next (CI smoke-macos on #249, the mutant "survived"
# after the probe said it would not). So the mutant runs only where the pipe fails every time, ten out of ten.
# suite-tiers: registered on every platform; the probe (set-up for this mutant only) sits inside, and a platform where
# the pipe does not fail every time reports the block skipped (D10)
if mut_begin hooks/spec-root-lib.sh "autonomy-followups/FR-001 the cut back under pipefail (a long summary refused)"; then
  pr_pipe_fails=1; pr_big="$(head -c 100000 /dev/zero | tr '\0' y)"
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    if ( set -o pipefail; printf '%s' "$pr_big" | head -c 8000 >/dev/null ) 2>/dev/null; then pr_pipe_fails=0; break; fi
  done; unset pr_big
  if [ "$pr_pipe_fails" = 1 ] && [ "$(uname -s)" != Darwin ]; then
    pr_mut "autonomy-followups/FR-001 the cut back under pipefail (a long summary refused)" spec-root-lib.sh 's/( set -C +o pipefail; printf/( set -C -o pipefail; printf/' pr_case_budget
  else mut_skip "a pipe that fails every time (SIGPIPE under pipefail, 10 of 10, not Darwin): here the mutant is equivalent or a race"; fi
  mut_end; fi
pr_case_noappend() { # autonomy-followups/FR-001: no append to the question file remains in the launcher or its lib
  local h="${PR_HOOKS:-$REPO/hooks}" hit
  hit="$(grep -nE 'prr_append_question_tail|>>[[:space:]]*"\$QF"' "$h/session-launch.sh" "$h/plan-review-lib.sh" 2>&1)"
  [ -z "$hit" ] || { bad "autonomy-followups/FR-001: nothing may append to the placed question file — found: $(head -c 300 <<<"$hit")"; x_fail=1; }
}
x_fail=0; pr_case_noappend
[ "$x_fail" = 0 ] && ok "no prr_append_question_tail and no >> \"\$QF\" in session-launch.sh or plan-review-lib.sh (autonomy-followups/FR-001)"
mut_run hooks/session-launch.sh "autonomy-followups/FR-001 the old post-placement append re-added" pr_mut "autonomy-followups/FR-001 the old post-placement append re-added" session-launch.sh 's/ dir)" "\$QT")" || QF=""$/ dir)" "$QT")" || QF=""; [ -z "$QF" ] || prr_append_question_tail "$QF" "$WT" ""/' pr_case_noappend

# --- (h) the question tail's skip paths and its byte budget (FR-009) --------------------------------------------------
head_ "prr_question_tail: a note for a symlink or an outside spec dir, nothing without a log, inside 8,000 bytes (FR-009)"
pr_case_h() {
  local t o qf; t="$(pr_repo)"
  [ -z "$(pr_tail "$t" "$t/.specify/specs/pr" 7000)" ] || { bad "FR-009 (h) no log → nothing appended, not even a note"; x_fail=1; }
  printf 'x\n' > "$t/elsewhere.md"; ln -s "$t/elsewhere.md" "$t/.specify/specs/pr/plan-review.md"
  o="$(pr_tail "$t" "$t/.specify/specs/pr" 7000)"; [ "$(grep -c . <<<"$o")" = 1 ] && grep -qF symlink <<<"$o" || { bad "FR-009 (h) a symlinked log → one note line: '$o'"; x_fail=1; }
  rm "$t/.specify/specs/pr/plan-review.md"; o="$(pr_tail "$t" "$(mktemp -d)" 7000)"
  [ "$(grep -c . <<<"$o")" = 1 ] && grep -qF 'outside the worktree' <<<"$o" || { bad "FR-009 (h) a spec dir outside the worktree → one note line: '$o'"; x_fail=1; }
  pr_h "$t" --spec-dir .specify/specs/pr --person-input review >/dev/null   # an unbounded person review holds 20 rounds
  pr_rounds_of "$t" 20 3700
  qf="$t/q.md"; printf 'é%.0s' $(seq 2000) > "$qf"
  pr_tail "$t" "$t/.specify/specs/pr" "$(( 7600 - $(wc -c < "$qf") ))" >> "$qf"
  [ "$(wc -c < "$qf")" -le 8000 ] && grep -qF '## Round 20' "$qf" || { bad "FR-009 (h) 20 rounds + a 2,000-é summary stay ≤ 8,000 bytes with the rounds shown (got $(wc -c < "$qf") bytes)"; x_fail=1; }
  # HEF-63 verify F3 (autonomy-followups/FR-001): a budget the headers and the Full log line cannot fit prints nothing
  o="$(pr_tail "$t" "$t/.specify/specs/pr" -361)"; [ -z "$o" ] || { bad "FR-009 (h) a budget <= 0 prints nothing (got $(printf '%s' "$o" | wc -c) bytes)"; x_fail=1; }
  o="$(pr_tail "$t" "$(mktemp -d)" 10)"; [ -z "$o" ] || { bad "FR-009 (h) a note longer than the budget is not printed: '$o'"; x_fail=1; }
  rm -rf "$t"
}
x_fail=0; pr_case_h
[ "$x_fail" = 0 ] && ok "the question tail: one note for a symlinked log or an outside spec dir, nothing without a log, ≤ 8,000 bytes with 20 rounds and a multibyte summary (FR-009)"
mut_run hooks/plan-review-lib.sh "FR-009 the byte budget cut dropped" pr_mut "FR-009 the byte budget cut dropped" plan-review-lib.sh 's/head -c "\$left"/cat/g' pr_case_h
mut_run hooks/plan-review-lib.sh "autonomy-followups/FR-001 a budget <= 0 still prints the headers" pr_mut "autonomy-followups/FR-001 a budget <= 0 still prints the headers" plan-review-lib.sh 's/\[ "\$left" -gt 0 \] || return 0/[ "$left" -gt 0 ] || left=0/' pr_case_h
mut_run hooks/plan-review-lib.sh "autonomy-followups/FR-001 a note ignores the budget" pr_mut "autonomy-followups/FR-001 a note ignores the budget" plan-review-lib.sh 's/ -gt "\$3" \] || printf/ -gt 99999 ] || printf/' pr_case_h
rm -rf "$pr_bin" "$pr_cfg"

# --- FR-011 the docs name the key, the subcommand, the lib and the log --------------------------------------------------
head_ "docs: plan_review_rounds, plan-review-round, plan-review-lib.sh and plan-review.md are documented (FR-011)"
pr_case_docs() {
  local d="${PR_DOCROOT:-$REPO}"
  grep -qF '`plan_review_rounds` (default 5' "$d/docs/install.md" && grep -qF '`plan-review.md`' "$d/docs/install.md" \
    || { bad "FR-011 docs/install.md documents plan_review_rounds and plan-review.md"; x_fail=1; }
  grep -qF '`plan-review-round`' "$d/docs/hooks.md" && grep -qF '`plan-review-lib.sh`' "$d/docs/hooks.md" || { bad "FR-011 docs/hooks.md documents the subcommand and the lib"; x_fail=1; }
  grep -qF 'plan-review-lib.sh' "$d/docs/architecture.md" || { bad "FR-011 docs/architecture.md lists plan-review-lib.sh"; x_fail=1; }
  # capture first, match second (tests/smoke.sh:75): `awk | grep -q` under pipefail failed once Unreleased grew past one flush
  # [Unreleased] down to [9.4.0], the release that shipped it: "the newest release" broke again at the 9.4.1 cut
  local unrel; unrel="$(awk -v r='## [9.4.0]' '/^## \[/{if (f) exit; if (index($0, r) == 1) f=1} !/^## \[/' "$d/CHANGELOG.md")"
  grep -qF 'plan_review_rounds' <<<"$unrel" || { bad "FR-011 CHANGELOG.md's [Unreleased]..[9.4.0] entries name plan_review_rounds"; x_fail=1; }
}
x_fail=0; pr_case_docs
[ "$x_fail" = 0 ] && ok "install.md, hooks.md, architecture.md and the CHANGELOG document the round loop (FR-011)"
if mut_begin docs/install.md "FR-011 the install.md key line deleted"; then
  pr_dm="$(mktemp -d)"; mkdir -p "$pr_dm/docs"; cp "$REPO/docs/hooks.md" "$REPO/docs/architecture.md" "$pr_dm/docs/"; cp "$REPO/CHANGELOG.md" "$pr_dm/"
  grep -vF 'plan_review_rounds' "$REPO/docs/install.md" > "$pr_dm/docs/install.md"
  # the block closed inside the subshell: pr_case_docs's own bad calls are its red, never this block's verdict (D13)
  [ "$(mut_close_here; x_fail=0; PR_DOCROOT="$pr_dm" pr_case_docs >/dev/null 2>&1; echo "$x_fail")" = 1 ] && ok "mutant killed: FR-011 the install.md key line deleted" || bad "mutant survived: FR-011 the install.md key line deleted"
  rm -rf "$pr_dm"; mut_end; fi

