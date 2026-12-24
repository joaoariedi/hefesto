# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs and sed programs are single-quoted on purpose
#
# plan-review-cap-delegation (HEF-84) smoke checks, part 21s4: the plan launcher turns the orchestrator's cap answer
# into a FIXED instruction (plan_cap_block, hooks/launch-item.sh) — chosen by the answer's id, never relayed text, and
# only while the review log is the one the answer was given on. Driven through `session-launch.sh plan --dry-run` on a
# tasks-repo board whose entry already has its spec folder (the resume prompt); every rule has a caught mutant.
#
# SOURCED by tests/smoke.sh after part 21s3. Self-contained: its own board, its own launcher mirror for the mutants.

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] || ! declare -F ok bad head_ sld >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-autonomy-plancap-launch-security.sh: source it from tests/smoke.sh (needs REPO, SMOKE_HOME as HOME, ok, bad, head_, sld)"
  else echo "tests/smoke-autonomy-plancap-launch-security.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

pcl_t="$(cd "$(mktemp -d)" && pwd -P)"; pcl_bin="$pcl_t/bin"; pcl_cfg="$pcl_t/cfg"; mkdir -p "$pcl_bin" "$pcl_cfg"
printf '#!/bin/bash\necho "the stub claude must not run under --dry-run" >&2; exit 1\n' > "$pcl_bin/claude"; chmod +x "$pcl_bin/claude"
pcl_w="$pcl_t/board"; pcl_sd="$pcl_w/.specify/specs/pc"
( cd "$pcl_t" && git init -q -b main board && cd board && git -c user.email=t@t -c user.name=t commit -q --allow-empty -m init \
  && mkdir -p tasks .claude "$pcl_sd" && printf '# TODO\n\n## HEF-1 — one\nb\n' > tasks/TODO.md \
  && printf '# D\n' > tasks/DOING.md && printf '# D\n' > tasks/DONE.md && printf '# B\n' > tasks/BACKLOG.md \
  && printf '{"source":"tasks-repo","root":"tasks","orchestrate":{"usd_cap":5,"daily_usd_cap":25}}\n' > .claude/project-status.json \
  && printf '# Spec\nsettled\n' > "$pcl_sd/spec.md" && printf '# Plan\n' > "$pcl_sd/plan.md" \
  && bash "$REPO/hooks/ledger.sh" init HEF-1 --kind tasks-repo --ref t && bash "$REPO/hooks/ledger.sh" record HEF-1 --spec-dir .specify/specs/pc ) >/dev/null 2>&1 \
  || bad "the plan-cap launcher fixture could not be built"
pcl_ld="$(sld "$pcl_w")"; cp "$pcl_ld/HEF-1.json" "$pcl_t/base.json"
pcl_log() { # pcl_log [with-lists 1|0] — a capped lane review segment, round 3 of 3
  { printf '# Plan review log — pc\n\n## Segment — lane review — 2026-12-14 — cap 3\n'
    printf '\n## Round 1 — 2026-12-14 — REVISE_PLAN\ndecision: no\n1. a fix\n\n## Round 2 — 2026-12-14 — REVISE_PLAN\ndecision: no\n1. a fix\n'
    printf '\n## Round 3 — 2026-12-14 — REVISE_PLAN\ndecision: no\n'; [ "${1:-1}" = 0 ] || printf 'required: 1\noptional: 2\n'
    printf '1. add a test row\n2. [OPTIONAL] reword\n'; } > "$pcl_sd/plan-review.md"
}
pcl_sha() { { sha256sum 2>/dev/null || shasum -a 256; } < "$1" | cut -c1-64; }
pcl_row() { # pcl_row <n> <decider> <text> [jq object merged into the row] — answers-<n>.md stored with its sha, the row appended
  local x="${4:-}"; [ -n "$x" ] || x='{}'
  printf '%s\n' "$3" > "$pcl_ld/HEF-1.answers-$1.md"
  jq --arg p "$pcl_ld/HEF-1.answers-$1.md" --arg s "$(pcl_sha "$pcl_ld/HEF-1.answers-$1.md")" --arg d "$2" --argjson x "$x" \
    '.answers = ((.answers // []) + [{path: $p, sha256: $s, by: (if $d == "person" then "Ana" else "orchestrator" end), kind: "human:plan-review",
      question: null, at: "2026-12-15T00:00:00Z", decider: $d} + $x])' "$pcl_ld/HEF-1.json" > "$pcl_t/e" && mv "$pcl_t/e" "$pcl_ld/HEF-1.json"
}
pcl_cap() { # pcl_cap <answer id> [round] [log sha override] — a fresh entry with one plan-cap row bound to the log
  cp "$pcl_t/base.json" "$pcl_ld/HEF-1.json"; rm -f "$pcl_ld"/HEF-1.answers-*.md
  pcl_row 1 orchestrator "a fixed answer" "$(jq -nc --arg a "$1" --argjson r "${2:-3}" --arg h "${3:-$(pcl_sha "$pcl_sd/plan-review.md")}" \
    '{autonomy_class: "plan-cap", cap_answer: $a, cap_round: {segment: "lane review", round: $r, cap: 3, log_sha256: $h}}')"
}
pcl_sl() { (cd "$pcl_w" && unset XDG_CACHE_HOME && PATH="$pcl_bin:$PATH" CLAUDE_CONFIG_DIR="$pcl_cfg" bash "${PCL_HOOKS:-$REPO/hooks}/session-launch.sh" plan HEF-1 --dry-run 2>&1); }
PCL_REV='Append "## Reviewed <today> — approved at the plan-review cap by the orchestrator (round 3)" to plan.md, do not run /hefesto:hef.review again'
PCL_REPL='For this run this replaces the rule to run /hefesto:hef.review plan after every plan change'
PCL_GEN='The orchestrator answered the open questions below'
pcl_has() { grep -qF -- "$2" <<<"$1" || { bad "$3 — the prompt must hold: ${2:0:80} (plan-review-cap-delegation/FR-011)"; x_fail=1; }; }
pcl_lacks() { grep -qF -- "$2" <<<"$1" && { bad "$3 — the prompt must not hold: ${2:0:80} (plan-review-cap-delegation/FR-011)"; x_fail=1; }; return 0; }

# --- T10, T12: the block per answer id; an old log; never the generic delegated block -----------------------------------
# plan-review-cap-delegation/FR-011
pcl_case_block() {
  local o; pcl_log 1; pcl_cap apply-and-approve; o="$(pcl_sl)"
  pcl_has "$o" 'Apply every required change of round 3 in plan-review.md to plan.md' "T10 apply-and-approve"
  pcl_has "$o" "$PCL_REPL" "T10 apply-and-approve"; pcl_has "$o" "$PCL_REV" "T10 apply-and-approve"; pcl_has "$o" "--spec-dir $pcl_sd" "T10 SPEC_DIR resolved"
  pcl_lacks "$o" "$PCL_GEN" "T12 a cap row is never the generic delegated block"; pcl_lacks "$o" 'a fixed answer' "T12 a cap row's stored text is never relayed"
  pcl_cap approve-as-is; o="$(pcl_sl)"
  pcl_has "$o" "$PCL_REPL" "T10 approve-as-is"; pcl_has "$o" "$PCL_REV" "T10 approve-as-is"; pcl_lacks "$o" 'Apply every' "T10 approve-as-is applies nothing"
  pcl_log 0; pcl_cap apply-and-approve; o="$(pcl_sl)"
  pcl_has "$o" 'Apply every numbered change of round 3 in plan-review.md to plan.md' "T10 a log from before required:/optional:"
}
# --- T11, T13: an unknown id, a log that changed, a later person row ------------------------------------------------
# plan-review-cap-delegation/FR-011
pcl_case_guard() {
  local o; pcl_log 1
  pcl_cap bogus; o="$(pcl_sl)" && { bad "T11 an unknown cap_answer must stop the launch (plan-review-cap-delegation/FR-011)"; x_fail=1; }
  grep -qF 'unknown cap_answer' <<<"$o" || { bad "T11 the refusal names the row's unknown cap_answer — got ${o:0:200}"; x_fail=1; }
  pcl_cap apply-and-approve 3 0000000000000000000000000000000000000000000000000000000000000000; o="$(pcl_sl)" && { bad "T13 a log sha mismatch must stop the launch (plan-review-cap-delegation/FR-011)"; x_fail=1; }
  grep -qF 'the review log changed after the orchestrator' <<<"$o" || { bad "T13 the refusal names the changed log — got ${o:0:200}"; x_fail=1; }
  pcl_cap apply-and-approve 2; pcl_sl >/dev/null && { bad "T13 a round mismatch must stop the launch (plan-review-cap-delegation/FR-011)"; x_fail=1; }
  pcl_cap apply-and-approve; pcl_row 2 person "use the Postgres store"; o="$(pcl_sl)"
  pcl_lacks "$o" "$PCL_REPL" "T13 a later person row outranks the cap answer"; pcl_has "$o" 'use the Postgres store' "T13 the person's answer is relayed"
  pcl_case_reblock
}
# --- T13: a real launch over a changed log re-blocks on human:plan-review, so the fix it names (ledger.sh answer) works
# (HEF-84 verify round 2 BLOCKING 1: the item sat queued, blocked_on null, and `answer` refused "it waits on nothing")
pcl_case_reblock() {
  local o; pcl_log 1; pcl_cap apply-and-approve 3 0000000000000000000000000000000000000000000000000000000000000000
  o="$(cd "$pcl_w" && unset XDG_CACHE_HOME && PATH="$pcl_bin:$PATH" CLAUDE_CONFIG_DIR="$pcl_cfg" bash "${PCL_HOOKS:-$REPO/hooks}/session-launch.sh" plan HEF-1 </dev/null 2>&1)" \
    && { bad "T13 a real launch over a changed log must stop (plan-review-cap-delegation/FR-011)"; x_fail=1; }
  jq -e '.blocked_on.kind == "human:plan-review"' "$pcl_ld/HEF-1.json" >/dev/null \
    || { bad "T13 a changed log must leave the item blocked on human:plan-review — got $(jq -c .blocked_on "$pcl_ld/HEF-1.json"); ${o:0:200}"; x_fail=1; }
  (cd "$pcl_w" && printf 'approve the revision as it stands\n' | bash "$REPO/hooks/ledger.sh" answer HEF-1 --reviewed-by-human --by Ana) >/dev/null 2>&1 \
    || { bad "T13 the fix the refusal names (ledger.sh answer) must then be accepted (plan-review-cap-delegation/FR-011)"; x_fail=1; }
}
head_ "Plan-review cap launcher: a fixed block per answer id, bound to its log; a person's later answer wins (HEF-84)"
x_fail=0; pcl_case_block; pcl_case_guard
[ "$x_fail" = 0 ] && ok "the planner gets the fixed cap block (apply only for apply-and-approve, the old-log wording, the replaces-review sentence, the ## Reviewed line), never the stored text; an unknown id, a changed log or round stop the launch; a later person answer wins (plan-review-cap-delegation/FR-011)"
pcl_mut() { # label sed-on-launch-item.sh case-fn — the mutant must turn the case red
  local md red h; md="$(mktemp -d)"; for h in "$REPO"/hooks/*.sh; do ln -s "$h" "$md/${h##*/}"; done
  rm "$md/launch-item.sh"; sed "$2" "$REPO/hooks/launch-item.sh" > "$md/launch-item.sh"
  if cmp -s "$REPO/hooks/launch-item.sh" "$md/launch-item.sh"; then bad "mutant did not apply to launch-item.sh: $1"; rm -rf "$md"; return; fi
  # the block closed inside the subshell: the case's own bad calls are its red, never this block's verdict (suite-tiers D13)
  red="$(mut_close_here; x_fail=0; PCL_HOOKS="$md" "$3" >/dev/null 2>&1; echo "$x_fail")"; rm -rf "$md"
  [ "$red" = 1 ] || bad "mutant survived: $1"
}
mut_helper pcl_mut
mut_run hooks/launch-item.sh "plan-review-cap-delegation/FR-011 the answer-id test inverted" pcl_mut "the answer-id test inverted" 's/\[ "\$a" = apply-and-approve \]/[ "$a" != apply-and-approve ]/' pcl_case_block
mut_run hooks/launch-item.sh "plan-review-cap-delegation/FR-011 the old-log branch removed" pcl_mut "the old-log branch removed" 's/^    if plan_cap_has_lists "\$log"; then /    if true; then /' pcl_case_block
mut_run hooks/launch-item.sh "plan-review-cap-delegation/FR-011 the replaces-review sentence deleted" pcl_mut "the replaces-review sentence deleted" '/For this run this replaces the rule/d' pcl_case_block
mut_run hooks/launch-item.sh "plan-review-cap-delegation/FR-011 the plan-cap skip in person_text_as_data removed" pcl_mut "the plan-cap skip in person_text_as_data removed" 's/ | select(\$d != "orchestrator" or .value.autonomy_class != "plan-cap")//' pcl_case_block
mut_run hooks/launch-item.sh "plan-review-cap-delegation/FR-011 the cap_answer validation removed" pcl_mut "the cap_answer validation removed" 's/^  case "\$a" in apply-and-approve|approve-as-is) ;; \*) plan_cap_reblock; die .*$/  :/' pcl_case_guard
mut_run hooks/launch-item.sh "plan-review-cap-delegation/FR-011 the log sha comparison removed" pcl_mut "the log sha comparison removed" '/^plan_cap_matches_log()/,/^}/s/^  \[ "\$({ sha256sum.*$/  true/' pcl_case_guard
mut_run hooks/launch-item.sh "plan-review-cap-delegation/FR-011 a changed log no longer re-blocks on human:plan-review" pcl_mut "a changed log no longer re-blocks on human:plan-review" 's/^  \[ "\${DRY:-0}" = 1 \] || "\$LEDGER" block /  true || "$LEDGER" block /' pcl_case_reblock
mut_run hooks/launch-item.sh "plan-review-cap-delegation/FR-011 a later person row no longer outranks it" pcl_mut "a later person row no longer outranks it" 's/| length'"'"' <<<"\$E")" = 0 \] || return 0$/| length'"'"' <<<"$E")" = 0 ] || :/' pcl_case_guard
rm -rf "$pcl_t"
