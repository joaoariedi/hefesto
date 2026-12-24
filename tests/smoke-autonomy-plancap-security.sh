# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs and sed programs are single-quoted on purpose
# shellcheck disable=SC2154,SC2034  # au_t and au_md are part 21's; AU_ENV and AU_LG are read by its au_lg (sourced)
#
# plan-review-cap-delegation (HEF-84) smoke checks, part 21s3: the orchestrator's answer at the plan-review round cap.
# Admitted only on a capped `decision: no` block of a planner, with no marker, [DECISION] or non-none tag, on a feature
# item, once per log, with one of two fixed texts; every refusal writes nothing (the entry, the ledger folder's answer
# files and the log byte-identical). Each admission rule has a mutant that turns its row red (FR-016, SC-004).
#
# SOURCED by tests/smoke.sh after part 21s2, reusing part 21's helpers (au_fixture, au_lg, au_entry, au_spec, au_qentry,
# au_sums, au_ledger_ok, au_grant, au_cfg, au_mut, au_kill, AU_POL, AU_NC, AU_NONE) on a fixture board of its own.

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] || ! declare -F ok bad head_ sld au_fixture au_lg au_mut au_grant au_spec au_qentry >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-autonomy-plancap-security.sh: source it from tests/smoke.sh after tests/smoke-autonomy.sh (needs part 21's au_* helpers)"
  else echo "tests/smoke-autonomy-plancap-security.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

au_fixture p21s3 || bad "the plan-cap fixture board could not be built (git)"
au_cfg "$AU_POL"; AU_LG=""; au_fail=0; au_grant
# the fixed texts, read from the part that compares them (T16 holds the docs to the same bytes)
PC_T1="$(sed -n 's/^AU_CAP_A1="\(.*\)"$/\1/p' "$REPO/hooks/ledger-plancap.sh")"
PC_T2="$(sed -n 's/^AU_CAP_A2="\(.*\)"$/\1/p' "$REPO/hooks/ledger-plancap.sh")"
PC_A1="$au_t/pc-a1.md"; printf '%s\n' "$PC_T1" > "$PC_A1"
PC_A2="$au_t/pc-a2.md"; printf '%s  \n\n' "$PC_T2" > "$PC_A2"   # trailing blanks and newlines: still the fixed answer
PC_SPEC=$'# Spec\nA plain spec: every question was settled.'
PC_Q='plan-review cap 3 reached: round 3 asks for a test row and a mutant'
pc_log() { # pc_log <spec dir> <segment kind> <cap> <rounds> <last verdict> <last decision line(s)> [last findings]
  local i
  { printf '# Plan review log — x\n<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->\n'
    printf '\n## Segment — %s — 2026-12-14 — cap %s\n' "$2" "$3"
    for i in $(seq 1 $(($4 - 1))); do printf '\n## Round %s — 2026-12-14 — REVISE_PLAN\ndecision: no\nrequired: 1\noptional: none\n1. a fix\n' "$i"; done
    printf '\n## Round %s — 2026-12-14 — %s\n%s\nrequired: 1\noptional: 2\n%s\n' "$4" "$5" "$6" "${7:-$'1. add a test row\n2. [OPTIONAL] reword the intro'}"; } > "$1/plan-review.md"
}
pc_item() { # pc_item <id> [spec.md text] [question text, - for none] [phase] [jq filter] → AU_SD, AU_QP; a capped decision: no log
  local q="${3:-$PC_Q}"; [ "$q" != - ] || q=""
  au_spec "$1" "${2:-$PC_SPEC}" "$q"; au_qentry "$1" human:plan-review "$AU_SD" "$AU_QP" "${4:-plan}" "${5:-.}"
  pc_log "$AU_SD" "lane review" 3 3 REVISE_PLAN "decision: no"
}
pc_mds() { local f; for f in "$AU_LD"/*.md; do [ ! -e "$f" ] || printf '%s\n' "${f##*/}"; done; }   # the ledger folder's answer and question copies
pc_no() { # pc_no <id> <text the refusal names> [ledger args…] (default: answer <id> --file $PC_A1 --by orchestrator)
  local id="$1" want="$2" sd l0 s0; shift 2; [ $# -gt 0 ] || set -- answer "$id" --file "$PC_A1" --by orchestrator
  sd="$(jq -r '.spec_dir' "$AU_LD/$id.json")"; l0="$(pc_mds)"; s0="$(au_sums "$AU_LD/$id.json" "$sd/plan-review.md")"
  AU_O="$(au_lg "$@" 2>&1)" && { bad "$id ($*): must be refused — it passed (plan-review-cap-delegation/FR-003)"; au_fail=1; return 1; }
  grep -qF -- "$want" <<<"$AU_O" || { bad "$id ($*): the refusal must name '$want' — got: ${AU_O:0:300}"; au_fail=1; return 1; }
  [ "$(pc_mds)" = "$l0" ] && [ "$(au_sums "$AU_LD/$id.json" "$sd/plan-review.md")" = "$s0" ] \
    || { bad "$id: a refused answer must write nothing — entry, ledger folder and log byte-identical (plan-review-cap-delegation/FR-009)"; au_fail=1; }
}
pc_cls() { au_lg autonomy classify answer "$1" --by orchestrator --file "${2:-$PC_A1}" 2>&1; }
pc_pass() { pc_cls "$@" >/dev/null && echo caught; }   # the mutant delegated what the real classifier refuses
pc_ctl() { [ -z "$(pc_pass "$@")" ] || { bad "control: the real classifier must refuse $1 (plan-review-cap-delegation/FR-003)"; au_fail=1; }; }
pc_uctl() { grep -qF -- "$2" <<<"$(pc_cls "$1")" || { bad "control: $1's refusal must name '$2'"; au_fail=1; }; }   # <id> <text>
# suite-tiers: the controls (pc_ctl, pc_uctl: behaviour checks of the real ledger) run outside any block, the mutants
# (pc_kill, pc_unkill) inside one, whose label says what was removed (D11)
pc_kill() { # pc_kill <file in hooks/> <sed program> <id> [answer file] — the classifier on <id> delegates under the mutant
  au_mut "$1" "$2"; au_kill "$(pc_pass "$3" "${4:-}")" "the classifier still refuses the cap answer on $3"; AU_LG=""
}
pc_unkill() { # pc_unkill <file> <sed> <id> <text the real refusal names> — under the mutant the text goes missing
  au_mut "$1" "$2"; au_kill "$(grep -qF -- "$4" <<<"$(pc_cls "$3")" || echo caught)" "the refusal on $3 still names '$4'"; AU_LG=""
}
mut_helper pc_kill pc_unkill
pc_mut2() { # pc_mut2 <file> <sed> <file2> <sed2> — two parts mutated in one mirror (inside a mutation block)
  au_mut "$1" "$2"; rm -f "$au_md/$3"; sed "$4" "$REPO/hooks/$3" > "$au_md/$3"
  cmp -s "$REPO/hooks/$3" "$au_md/$3" && bad "mutation did not apply ($3): $4"
}

# --- T1, T2: admitted, with either answer; the row records the round it relied on --------------------------------------
# plan-review-cap-delegation/FR-003 plan-review-cap-delegation/FR-006 plan-review-cap-delegation/FR-010 plan-review-cap-delegation/SC-001
head_ "Plan-review cap: a capped decision: no plan is cleared --by orchestrator with either fixed answer, the row records the round (HEF-84)"
pc_ok() { # pc_ok <id> <answer file> <answer id>
  local h; h="$({ sha256sum 2>/dev/null || shasum -a 256; } < "$AU_SD/plan-review.md" | cut -c1-64)"
  au_ledger_ok "answer $1 --file $2 --by orchestrator" "the cap answer on $1 (plan-review-cap-delegation/FR-003)" || return 1
  jq -e --arg h "$h" --arg a "$3" '.blocked_on == null and (.answers[-1] | .by == "orchestrator" and .decider == "orchestrator"
      and .autonomy_class == "plan-cap" and .cap_answer == $a and .cap_round == {segment: "lane review", round: 3, cap: 3, log_sha256: $h})' \
    "$AU_LD/$1.json" >/dev/null 2>&1 || { bad "$1: the row must carry decider, plan-cap, $3 and cap_round (plan-review-cap-delegation/FR-010) — got $(jq -c '.answers[-1]' "$AU_LD/$1.json")"; au_fail=1; }
}
pc_item HEF-300; pc_ok HEF-300 "$PC_A1" apply-and-approve
pc_item HEF-299 "$PC_SPEC" -; pc_ok HEF-299 "$PC_A2" approve-as-is   # no question file at all: no question line passes (R1.2)
grep -qF "$PC_T2" "$AU_LD/HEF-299.answers-1.md" 2>/dev/null || { bad "the cap answer's text is placed as given (plan-review-cap-delegation/FR-010)"; au_fail=1; }
[ "$au_fail" -eq 0 ] && ok "both fixed answers clear a capped decision: no plan (no question line, a question file or none) and the row carries decider orchestrator, plan-cap, the answer id and cap_round with the log's sha256 (plan-review-cap-delegation/FR-003, FR-006, FR-010, SC-001)"

# --- T3: every inadmissible block refused, nothing written -------------------------------------------------------------
# plan-review-cap-delegation/FR-004 plan-review-cap-delegation/FR-005 plan-review-cap-delegation/FR-006 plan-review-cap-delegation/FR-007 plan-review-cap-delegation/FR-009 plan-review-cap-delegation/SC-002
head_ "Plan-review cap: a decision, a marker, a tag, a guarded item kind or a block not at the cap stays the person's (HEF-84)"
au_fail=0
PC_K1D="kind 1: architecture/security — the last plan-review round asked for a decision"
PC_K1P="kind 1: architecture/security — a plan-review [DECISION] is the person's call on the plan"
pc_item HEF-301; pc_log "$AU_SD" "lane review" 3 3 REVISE_PLAN "decision: yes"; pc_no HEF-301 "$PC_K1D"
pc_item HEF-302; pc_log "$AU_SD" "lane review" 3 3 NEEDS_DISCUSSION "decision: no"; pc_no HEF-302 "$PC_K1D"
pc_item HEF-303 "$AU_NONE"; pc_no HEF-303 "NEEDS CLARIFICATION marker"
pc_item HEF-304 "$PC_SPEC" "Q1: still open [needs clarification: the port {kind: none}]"; pc_no HEF-304 "NEEDS CLARIFICATION marker"
pc_item HEF-305 "$PC_SPEC" "- [DECISION] the queue: Redis or Postgres"; pc_no HEF-305 "$PC_K1P"
pc_item HEF-306 $'# Spec\n- [DECISION] the queue'; pc_no HEF-306 "$PC_K1P"
pc_item HEF-307 "$PC_SPEC" "Q1: the session store {kind: 1}"; pc_no HEF-307 "kind 1: architecture/security"
pc_item HEF-308 "" "" plan '.item_kind = "vulnerability"'; pc_no HEF-308 "the item is of kind vulnerability"
pc_item HEF-309 "" "" plan '.intake_kind = "incident"'; pc_no HEF-309 "the item is of kind incident"
pc_item HEF-310; pc_log "$AU_SD" "lane review" 3 2 REVISE_PLAN "decision: no"; pc_no HEF-310 "the cap is not reached"
pc_item HEF-311; pc_log "$AU_SD" "person review" 3 3 REVISE_PLAN "decision: no"; pc_no HEF-311 "a person review segment"
pc_item HEF-312; mv "$AU_SD/plan-review.md" "$au_t/pc-real-log.md"; ln -s "$au_t/pc-real-log.md" "$AU_SD/plan-review.md"; pc_no HEF-312 "no plain plan-review.md"
pc_item HEF-313; pc_log "$AU_SD" "lane review" 3 3 REVISE_PLAN "decision: no" "1. $(head -c 33000 /dev/zero | tr '\0' x)"; pc_no HEF-313 "over 32 KB"
pc_item HEF-314; sed_i 's/^## Segment — lane review — 2026-12-14 — cap 3$/## Segment — lane review — someday — cap 3/' "$AU_SD/plan-review.md"; pc_no HEF-314 "does not parse"
pc_item HEF-315; pc_log "$AU_SD" "lane review" 3 3 REVISE_PLAN "required: 0"; pc_no HEF-315 "no single decision: line"
pc_item HEF-316; pc_log "$AU_SD" "lane review" 3 3 REVISE_PLAN $'decision: no\ndecision: no'; pc_no HEF-316 "no single decision: line"
pc_item HEF-317 "" "" implement; pc_no HEF-317 "is not a planner's"
pc_item HEF-318 "" "" plan '.reworks = [{n: 1, consumed: false}]'; pc_no HEF-318 "open rework or merge-forward round"
pc_item HEF-319 "$PC_SPEC" "Q1: which goes first {kind: 2}"; pc_no HEF-319 "kind 2: task kind/priority"
pc_item HEF-320 "$PC_SPEC" "Q1: a hunch {kind: maybe}"; pc_no HEF-320 "kind 4: unclassified — a question carries no single known"
pc_item HEF-321 "$PC_SPEC" "Q1: two tags {kind: none} {kind: none}"; pc_no HEF-321 "kind 4: unclassified — a question carries no single known"
pc_item HEF-322 $'# Spec\n- Q: the session store {kind: 1}\n  → A: Postgres'; pc_no HEF-322 "kind 1: architecture/security"
# R4.2: the round's own findings in the log decide — whatever the question file holds, or when there is none
pc_item HEF-323 "$PC_SPEC" -; pc_log "$AU_SD" "lane review" 3 3 REVISE_PLAN "decision: no" '1. a change that quotes [DECISION] mid-line'; pc_no HEF-323 "$PC_K1D"
pc_item HEF-324; pc_log "$AU_SD" "lane review" 3 3 REVISE_PLAN "decision: no" $'## Suggested Changes\n1. a fix\n2. [DECISION] the store'; pc_no HEF-324 "$PC_K1D"
pc_item HEF-325; pc_log "$AU_SD" "lane review" 3 3 APPROVE "decision: no"; pc_no HEF-325 "not REVISE_PLAN"
# review of HEF-84: one decision: line that is neither yes nor no
pc_item HEF-326; pc_log "$AU_SD" "lane review" 3 3 REVISE_PLAN "decision: maybe"; pc_no HEF-326 "no single decision: line"
# review of HEF-84: the plain-file check comes before the size read (a FIFO or a link to /dev/zero hung it) — a link to an
# over-32 KB log is refused as a link, so the order is checked without a row that could hang
pc_item HEF-327; pc_log "$AU_SD" "lane review" 3 3 REVISE_PLAN "decision: no" "1. $(head -c 33000 /dev/zero | tr '\0' x)"
mv "$AU_SD/plan-review.md" "$au_t/pc-big-log.md"; ln -s "$au_t/pc-big-log.md" "$AU_SD/plan-review.md"; pc_no HEF-327 "no plain plan-review.md"
# review of HEF-84: a question file whose name carries ESC and BEL — the refusal names it by role, no control byte printed
pc_item HEF-328; PC_QE="$AU_SD/q"$'\033]0;x\a'".md"; printf 'Q1: [needs clarification: the port]\n' > "$PC_QE"
au_qentry HEF-328 human:plan-review "$AU_SD" "$PC_QE" plan; pc_no HEF-328 "the question file holds a NEEDS CLARIFICATION marker"
case "$AU_O" in *$'\033'*|*$'\a'*) bad "HEF-328: the refusal printed a control byte from the question file's name (plan-review-cap-delegation/FR-006)"; au_fail=1 ;; esac
[ "$au_fail" -eq 0 ] && ok "refused, nothing written: decision: yes, NEEDS_DISCUSSION, a marker in spec.md or the question (named by role, no control byte), [DECISION] in either (today's line), {kind: 1}, 2, an unparseable or doubled tag, an answered {kind: 1}, vulnerability, incident, below the cap, person review, a symlinked (checked before its size), over-32 KB or unparseable log, a missing, doubled or neither-yes-nor-no decision: line, an APPROVE round, a builder's phase, an open round, a [DECISION] in the log's last round (plan-review-cap-delegation/FR-004..FR-007, FR-009, SC-002)"

# --- T4–T7, T20: free text, empty text, flags in any order, nothing staged in the ledger, refusals before the read ----
# plan-review-cap-delegation/FR-008 plan-review-cap-delegation/FR-009 plan-review-cap-delegation/SC-003
head_ "Plan-review cap: only the two fixed texts, read before any write; the decider refusals never wait on stdin (HEF-84)"
au_fail=0; PC_FREE="at the plan-review cap the orchestrator answers only with one of the two fixed answers"
pc_item HEF-330
pc_txt() { printf '%s' "$2" > "$au_t/pc-$1.md"; printf '%s\n' "$au_t/pc-$1.md"; }   # pc_txt <name> <text> → the file
pc_no HEF-330 "$PC_FREE" answer HEF-330 --file "$(pc_txt more "$PC_T1 now")" --by orchestrator
pc_no HEF-330 "$PC_FREE" answer HEF-330 --file "$(pc_txt word "${PC_T1/approve/approved}")" --by orchestrator
pc_no HEF-330 "$PC_FREE" answer HEF-330 --file "$(pc_txt two "$PC_T1"$'\n'"$PC_T2")" --by orchestrator
pc_no HEF-330 "$PC_FREE" answer HEF-330 --file "$(pc_txt lead " $PC_T1")" --by orchestrator
pc_no HEF-330 "$PC_FREE" answer HEF-330 --file "$(pc_txt big "$PC_T1$(printf '%1100s' '')")" --by orchestrator
printf '%s\0' "$PC_T1" > "$au_t/pc-nul.md"   # review of HEF-84: a NUL byte, which $(<f) would drop to compare equal
pc_no HEF-330 "$PC_FREE" answer HEF-330 --file "$au_t/pc-nul.md" --by orchestrator
pc_no HEF-330 "the text is empty" answer HEF-330 --file "$(pc_txt empty '')" --by orchestrator   # T5: the store refuses first
ln -sf "$PC_A1" "$au_t/pc-link.md"
for pc_f in "$au_t/pc-link.md" "$au_t/pc-gone.md" ""; do
  grep -qF "$PC_FREE" <<<"$(au_lg autonomy classify answer HEF-330 --by orchestrator ${pc_f:+--file "$pc_f"} 2>&1)" || { bad "classify: a symlinked, missing or absent --file is the US4 line (plan-review-cap-delegation/FR-008)"; au_fail=1; }
done
# T6: --file in any position
for pc_o in "--by orchestrator --file $PC_A1" "--file $PC_A1 --by orchestrator"; do
  au_args "autonomy classify answer HEF-330 $pc_o"; [ "$(au_lg "${AU_ARGS[@]}" 2>&1)" = delegable:plan-cap ] || { bad "classify answer HEF-330 $pc_o → delegable:plan-cap (plan-review-cap-delegation/FR-003)"; au_fail=1; }
done
# T20: no decider form with an open stdin, and a worker — refused at once, never reading the text
# (stdin: a pipe that stays open 3 s and then ends empty — a gate after the read would wait for it, then refuse the
# empty text instead of naming the decider; the message is the check, not a clock: a command substitution may wait on
# the pipe's writer either way. No `timeout`, which stock macOS lacks)
pc_t20() { # → caught when a text-independent refusal read stdin first (it then names the empty text, not the decider)
  local o r; o="$(cd "$AU_W" && env CLAUDE_CONFIG_DIR="$AU_CFGDIR" bash "${AU_LG:-$REPO/hooks/ledger.sh}" answer HEF-330 2>&1 < <(sleep 3))"; r=$?
  { [ "$r" = 1 ] && grep -qF 'name the decider' <<<"$o"; } || echo caught
}
[ -z "$(pc_t20)" ] || { bad "answer with no decider form and an open stdin: refused at once naming the decider (plan-review-cap-delegation/FR-009)"; au_fail=1; }
pc_o="$(cd "$AU_W" && env CLAUDE_CONFIG_DIR="$AU_CFGDIR" HEFESTO_WORKER=1 bash "$REPO/hooks/ledger.sh" answer HEF-330 --by orchestrator 2>&1 < <(sleep 3))"
[ $? = 1 ] && grep -qF worker <<<"$pc_o" || { bad "a worker's answer is refused at once, naming the worker (plan-review-cap-delegation/FR-009) — got ${pc_o:0:200}"; au_fail=1; }
# an inherited DG_PRE=1 never skips the classifier
AU_ENV="DG_PRE=1"; pc_no HEF-330 "$PC_FREE" answer HEF-330 --file "$au_t/pc-more.md" --by orchestrator; AU_ENV=""
# review F1: in POSIX mode the DG_PRE=1 prefix outlives the call — answer_item resets it before the full gate
# The POSIX-mode rows need a bash that keeps process substitution in POSIX mode: macOS /bin/bash 3.2 does not, and there
# ledger.sh cannot even load (board-lib.sh reads with `< <(…)`), so the rows run only where the probe says so (CI smoke-macos, PR #264).
PC_POSIX_OK=0; [ "$(POSIXLY_CORRECT=1 bash -c 'cat < <(echo ok)' 2>/dev/null)" = ok ] && PC_POSIX_OK=1
if [ "$PC_POSIX_OK" = 1 ]; then
  AU_ENV="POSIXLY_CORRECT=1"; pc_no HEF-330 "$PC_FREE" answer HEF-330 --file "$au_t/pc-more.md" --by orchestrator; AU_ENV=""
else ok "the POSIX-mode refusal row needs process substitution in POSIX mode, which this bash lacks — not run"; fi
[ "$au_fail" -eq 0 ] && ok "free text (+1 word, a changed word, two answers, a leading blank, over 1 KB), an empty, symlinked, missing or absent file and an inherited DG_PRE=1 are refused, nothing written; --file in any position; no decider and a worker refused at once (plan-review-cap-delegation/FR-008, FR-009, SC-003)"

# --- T14: a grant signed before plan_cap no longer matches -------------------------------------------------------------
# plan-review-cap-delegation/FR-012 plan-review-cap-delegation/SC-006
head_ "Plan-review cap: a grant signed on a preview without plan_cap is stale (HEF-84)"
au_fail=0; pc_item HEF-340
au_mut ledger-autonomy.sh 's/ plan_cap: \$pc,//'; au_grant; PC_OLD="$AU_LG"; AU_LG=""   # the old preview: also what the real ledger refuses below
pc_no HEF-340 "the policy changed since it was signed (plan_cap)"
if mut_begin hooks/ledger-autonomy.sh "plan_cap dropped from the grant's preview (plan-review-cap-delegation/FR-012)"; then
  AU_LG="$PC_OLD"; au_kill "$(au_lg answer HEF-340 --file "$PC_A1" --by orchestrator >/dev/null 2>&1 && echo caught)" "plan_cap dropped from the preview, yet the old grant still did not match (FR-012)"
  mut_end; fi
AU_LG=""; au_grant
[ "$au_fail" -eq 0 ] && ok "a grant on the old preview is refused as stale naming plan_cap (plan-review-cap-delegation/FR-012, SC-006)"

# --- T23, T21, T8, T22, T7: once per round, the parser, the record, the stage ----------------------------------------
# plan-review-cap-delegation/FR-004 plan-review-cap-delegation/FR-010 plan-review-cap-delegation/FR-009
head_ "Plan-review cap: one answer per round, a missing parser refuses, the record re-checks, nothing staged in the ledger (HEF-84)"
au_fail=0
pc_item HEF-341; pc_ok HEF-341 "$PC_A1" apply-and-approve
pc_reblock() { jq '.blocked_on = {kind: "human:plan-review", since: "2026-12-15T00:00:00Z", question_path: null} | .answers |= map(.consumed = true)' "$AU_LD/$1.json" > "$au_t/pc-e" && mv "$au_t/pc-e" "$AU_LD/$1.json"; }
pc_reblock HEF-341; pc_no HEF-341 "the cap answer for this round was already given"
pc_ctl HEF-341; mut_run hooks/ledger-plancap.sh "the once-per-round check removed (FR-004)" pc_kill ledger-plancap.sh 's/^  au_cap_once "\$e" .*$/  :/' HEF-341
printf '\n' >> "$AU_SD/plan-review.md"; [ "$(pc_cls HEF-341)" = delegable:plan-cap ] || { bad "a changed log (a new round) admits a cap answer again (plan-review-cap-delegation/FR-004)"; au_fail=1; }
# T21: a mirror without plan-review-lib.sh → the kind 4 line naming it
pc_item HEF-342
au_mut ledger-plancap.sh 's/^# The fixed answers/# The fixed answers (mirror)/'; rm -f "$au_md/plan-review-lib.sh"
grep -qF "plan-review log parser $au_md/plan-review-lib.sh cannot be loaded" <<<"$(pc_cls HEF-342)" || { bad "a missing plan-review-lib.sh refuses naming it (plan-review-cap-delegation/FR-004)"; au_fail=1; }
if mut_begin hooks/ledger-plancap.sh "the parser load check removed (FR-004)"; then
  sed 's/ || exit 9;/;/' "$REPO/hooks/ledger-plancap.sh" > "$au_md/ledger-plancap.sh"
  cmp -s "$REPO/hooks/ledger-plancap.sh" "$au_md/ledger-plancap.sh" && bad "mutation did not apply (ledger-plancap.sh): the parser load check"
  au_kill "$(grep -qF 'cannot be loaded' <<<"$(pc_cls HEF-342)" || echo caught)" "the parser load check removed, yet a missing plan-review-lib.sh was still named (FR-004)"
  mut_end; fi
AU_LG=""
# T8: a record that no longer classifies dies before the copy; with the die removed, the copy lands — caught
pc_l0="$(pc_mds)"; au_mut ledger-plancap.sh 's/^  au_classify_plan_cap "\$@" >\/dev\/null || return 1$/  return 1/'
grep -qF 'no longer classifies' <<<"$(au_lg answer HEF-342 --file "$PC_A1" --by orchestrator 2>&1)" && [ "$(pc_mds)" = "$pc_l0" ] \
  || { bad "a record that no longer classifies dies before anything is placed (plan-review-cap-delegation/FR-010)"; au_fail=1; }
if mut_begin hooks/ledger-lanes.sh "the record's die on a cap answer that no longer classifies removed (FR-010)"; then
  pc_mut2 ledger-plancap.sh 's/^  au_classify_plan_cap "\$@" >\/dev\/null || return 1$/  return 1/' ledger-lanes.sh 's/) || die "ledger answer \$ID: the cap answer no longer classifies.*$/) || :/'
  au_lg answer HEF-342 --file "$PC_A1" --by orchestrator >/dev/null 2>&1; au_kill "$([ "$(pc_mds)" != "$pc_l0" ] && echo caught)" "the record's || die removed, yet nothing was placed (FR-010)"
  mut_end; fi
rm -f "$AU_LD"/HEF-342.answers-*.md; AU_LG=""
# T22: the gate's classifier forced delegable on a below-cap block → the record's own check refuses; removed → placed
pc_item HEF-343; pc_log "$AU_SD" "lane review" 3 2 REVISE_PLAN "decision: no"; pc_l0="$(pc_mds)"
au_mut ledger-autonomy.sh 's/^  local c rc; c=\$(au_classify "\$2" "\${@:3}"); rc=\$?$/  local c rc; c=delegable:plan-cap; rc=0/'
grep -qF 'no longer classifies' <<<"$(au_lg answer HEF-343 --file "$PC_A1" --by orchestrator 2>&1)" && [ "$(pc_mds)" = "$pc_l0" ] \
  || { bad "the record re-runs the arm: a forced gate on a below-cap block dies, nothing placed (plan-review-cap-delegation/FR-010)"; au_fail=1; }
if mut_begin hooks/ledger-plancap.sh "the record's own check of the arm removed (FR-010)"; then
  pc_mut2 ledger-autonomy.sh 's/^  local c rc; c=\$(au_classify "\$2" "\${@:3}"); rc=\$?$/  local c rc; c=delegable:plan-cap; rc=0/' ledger-plancap.sh 's/^  au_classify_plan_cap "\$@" >\/dev\/null || return 1$/  au_classify_plan_cap "$@" >\/dev\/null/'
  au_lg answer HEF-343 --file "$PC_A1" --by orchestrator >/dev/null 2>&1; au_kill "$([ "$(pc_mds)" != "$pc_l0" ] && echo caught)" "the record's own check removed, yet the forced gate placed nothing (FR-010)"
  mut_end; fi
rm -f "$AU_LD"/HEF-343.answers-*.md; AU_LG=""
# T7: a copy before the gate leaves a file in the ledger folder on a refusal — caught by the byte check
pc_item HEF-344; pc_l0="$(pc_mds)"
pc_no HEF-344 "$PC_FREE" answer HEF-344 --file "$au_t/pc-more.md" --by orchestrator   # the control: nothing staged
if mut_begin hooks/ledger-lanes.sh "a copy into the ledger folder before the gate (FR-009)"; then
  au_mut ledger-lanes.sh 's/^  lanes_take_text "\$1" "\$st" answer$/&; cp -- "$st" "$DIR\/$ID.answers-9.md"/'
  au_lg answer HEF-344 --file "$au_t/pc-more.md" --by orchestrator >/dev/null 2>&1; au_kill "$([ "$(pc_mds)" != "$pc_l0" ] && echo caught)" "a copy before the gate, yet the ledger folder stayed unchanged (FR-009)"
  mut_end; fi
rm -f "$AU_LD/HEF-344.answers-9.md"; AU_LG=""
[ "$au_fail" -eq 0 ] && ok "one cap answer per log (a changed log admits again), a missing parser named, the record re-checks the arm and dies before the copy, a refused answer stages nothing in the ledger (plan-review-cap-delegation/FR-004, FR-009, FR-010)"

# --- the rule mutants (FR-016, SC-004): each turns its row red ---------------------------------------------------------
# plan-review-cap-delegation/FR-016 plan-review-cap-delegation/SC-004 plan-review-cap-delegation/FR-008
head_ "Plan-review cap mutations: every admission rule, removed, delegates its row (HEF-84, SC-004)"
mut_fixture_of smoke-autonomy-plancap-security.sh
au_fail=0; PC_LR='/^au_cap_log_read()/,/^au_cap_log_state()/'   # the log reader and its last-round half
pc_ctl HEF-308; mut_run hooks/ledger-plancap.sh "the item-kind check removed (FR-007)" pc_kill ledger-plancap.sh 's/^  au_cap_item_kind "\$e" || return$/  :/' HEF-308
pc_ctl HEF-317; mut_run hooks/ledger-plancap.sh "the planner-phase check removed (FR-004)" pc_kill ledger-plancap.sh '/^au_cap_planner_block()/,/^}/s/^  case .*$/  :/' HEF-317
pc_ctl HEF-318; mut_run hooks/ledger-plancap.sh "the open-round check removed (FR-004)" pc_kill ledger-plancap.sh '/^au_cap_planner_block()/,/^}/s/^  ! au_open_round .*$/  :/' HEF-318
pc_ctl HEF-312; mut_run hooks/ledger-plancap.sh "the symlinked-log check removed (FR-004)" pc_kill ledger-plancap.sh 's/ && \[ ! -L "\$1" \] || { au_line "\$AU_CAP_K4/ || { au_line "$AU_CAP_K4/' HEF-312
pc_ctl HEF-313; mut_run hooks/ledger-plancap.sh "the log's 32 KB check removed (FR-004)" pc_kill ledger-plancap.sh 's/ "\$AU_RQP" "\$AU_RSD\/plan-review.md" \\$/ "$AU_RQP" \\/' HEF-313
pc_ctl HEF-314; mut_run hooks/ledger-plancap.sh "the segment parse check removed (FR-004)" pc_kill ledger-plancap.sh "${PC_LR}s/^  \[ -n \"\\\$cap\" \] && \[ -n \"\\\$kind\" \] ||/  true ||/" HEF-314
pc_ctl HEF-310; mut_run hooks/ledger-plancap.sh "the cap count removed (FR-004)" pc_kill ledger-plancap.sh "${PC_LR}s/^  \[ \"\\\$n\" = \"\\\$cap\" \] ||/  true ||/" HEF-310
pc_ctl HEF-311; mut_run hooks/ledger-plancap.sh "the segment kind check removed (FR-004)" pc_kill ledger-plancap.sh "${PC_LR}s/^  \[ \"\\\$kind\" != \"person review\" \] ||/  true ||/" HEF-311
pc_ctl HEF-315; mut_run hooks/ledger-plancap.sh "the single decision: line check removed — missing (FR-005)" pc_kill ledger-plancap.sh "${PC_LR}s/^  \[ \"\\\$(grep -c .*$/  :/" HEF-315
pc_ctl HEF-316; mut_run hooks/ledger-plancap.sh "the single decision: line check removed — doubled (FR-005)" pc_kill ledger-plancap.sh "${PC_LR}s/^  \[ \"\\\$(grep -c .*$/  :/" HEF-316
pc_ctl HEF-325; mut_run hooks/ledger-plancap.sh "the verdict check removed (FR-005)" pc_kill ledger-plancap.sh "${PC_LR}s/^  \[ \"\\\$v\" = REVISE_PLAN \] ||.*$/  :/" HEF-325
pc_uctl HEF-301 "$PC_K1D"; mut_run hooks/ledger-plancap.sh "the decision: yes line removed (FR-005)" pc_unkill ledger-plancap.sh "${PC_LR}s/^  ! grep -qx 'decision: yes' .*$/  :/" HEF-301 "$PC_K1D"
pc_uctl HEF-302 "$PC_K1D"; mut_run hooks/ledger-plancap.sh "the NEEDS_DISCUSSION check removed (FR-005)" pc_unkill ledger-plancap.sh "${PC_LR}s/^  \[ \"\\\$v\" != NEEDS_DISCUSSION \] .*$/  :/" HEF-302 "$PC_K1D"
pc_ctl HEF-323; mut_run hooks/ledger-plancap.sh "the log's [DECISION] check removed — no question file (FR-005, R4.2)" pc_kill ledger-plancap.sh "${PC_LR}s/^  ! grep -qF '\\[DECISION\\]' <<<\"\\\$blk\" || return 5$/  :/" HEF-323
pc_ctl HEF-324; mut_run hooks/ledger-plancap.sh "the log's [DECISION] check removed — a question file without it (FR-005, R4.2)" pc_kill ledger-plancap.sh "${PC_LR}s/^  ! grep -qF '\\[DECISION\\]' <<<\"\\\$blk\" || return 5$/  :/" HEF-324
pc_ctl HEF-304; mut_run hooks/ledger-plancap.sh "the marker check removed (FR-006)" pc_kill ledger-plancap.sh '/^au_cap_markers()/,/^}/s/^    ! grep -qi .*$/    :/' HEF-304
pc_ctl HEF-306; mut_run hooks/ledger-plancap.sh "the spec.md [DECISION] check removed (FR-006)" pc_kill ledger-plancap.sh '/^au_cap_markers()/,/^}/s/^    ! grep -qF .*$/    :/' HEF-306
pc_ctl HEF-307; mut_run hooks/ledger-plancap.sh "the tag verdict removed (FR-006)" pc_kill ledger-plancap.sh 's/^  \[ -z "\$t" \] || { au_line "\$(au_tags_verdict <<<"\$t")"; return; }$/  :/' HEF-307
pc_ctl HEF-319; mut_run hooks/ledger-plancap.sh "the non-none tag rule narrowed to kind 1 — {kind: 2} (FR-006, R4.3)" pc_kill ledger-plancap.sh 's/\$2 != "none"/$2 == "1"/' HEF-319
pc_ctl HEF-320; mut_run hooks/ledger-plancap.sh "the non-none tag rule narrowed to kind 1 — {kind: maybe} (FR-006, R4.3)" pc_kill ledger-plancap.sh 's/\$2 != "none"/$2 == "1"/' HEF-320
pc_ctl HEF-305; mut_run hooks/ledger-plancap.sh "the question file's [DECISION] check removed (FR-006)" pc_kill ledger-plancap.sh 's/^  au_cap_decision_file "\$e" || return$/  :/; /^au_cap_markers()/,/^}/s/^    ! grep -qF .*$/    :/' HEF-305
# T2: the empty list routed through au_tags_verdict ("names no question") refuses the admitted control
pc_item HEF-346 "$PC_SPEC" -; pc_ctl_ok() { [ "$(pc_cls HEF-346)" = delegable:plan-cap ] || { bad "control: HEF-346 (no question line) must classify delegable:plan-cap"; au_fail=1; }; }; pc_ctl_ok
# (a here-string would feed one blank line, which au_tags_verdict reads as all none — the empty list goes through a pipe)
if mut_begin hooks/ledger-plancap.sh "the marker check on an empty tag list (FR-006, R1.2)"; then
  au_mut ledger-plancap.sh 's/^  \[ -z "\$t" \] || { au_line "\$(au_tags_verdict <<<"\$t")"; return; }$/  { au_line "$(printf "%s" "$t" | au_tags_verdict)"; return; }/'
  au_kill "$([ -z "$(pc_pass HEF-346)" ] && echo caught)" "the marker check on an empty tag list, yet a plan with no question line was still admitted (FR-006, R1.2)"
  AU_LG=""; mut_end; fi
# T4 / T6: the answer's rules
pc_ctl HEF-330 "$au_t/pc-more.md"; mut_run hooks/ledger-plancap.sh "the fixed-answer compare as a pattern (FR-008)" pc_kill ledger-plancap.sh 's/if \[ "\$t" = "\$AU_CAP_A1" \]; then/if [[ "$t" == $AU_CAP_A1* ]]; then/' HEF-330 "$au_t/pc-more.md"
pc_ctl HEF-330 "$au_t/pc-lead.md"; mut_run hooks/ledger-plancap.sh "a full trim instead of a trailing one (FR-008)" pc_kill ledger-plancap.sh 's/^  t=\$(<"\$f"); /  t=$(<"$f"); t="${t#"${t%%[![:space:]]*}"}"; /' HEF-330 "$au_t/pc-lead.md"
pc_ctl HEF-330 "$au_t/pc-link.md"; mut_run hooks/ledger-plancap.sh "the answer file's symlink check removed (FR-008)" pc_kill ledger-plancap.sh 's/ && \[ ! -L "\$f" \]//' HEF-330 "$au_t/pc-link.md"
pc_ctl HEF-330 "$au_t/pc-big.md"; mut_run hooks/ledger-plancap.sh "the 1 KB check removed (FR-008)" pc_kill ledger-plancap.sh 's/-le 1024 \]/-le 999999 ]/' HEF-330 "$au_t/pc-big.md"
pc_ctl HEF-330 "$au_t/pc-nul.md"; mut_run hooks/ledger-plancap.sh "the NUL-byte check removed (FR-008, review of HEF-84)" pc_kill ledger-plancap.sh 's/^    && \[ "\$(tr -d .*$/    || { au_line "$AU_CAP_FREE"; return; }/' HEF-330 "$au_t/pc-nul.md"
# review of HEF-84: the decision: no match, the plain-log check before the size read, the question file named by role
pc_ctl HEF-326; mut_run hooks/ledger-plancap.sh "the decision: no match removed — a decision: maybe line (FR-005)" pc_kill ledger-plancap.sh 's/ && grep -qx .decision: no. <<<"\$blk"//' HEF-326
pc_uctl HEF-327 "no plain plan-review.md"; mut_run hooks/ledger-plancap.sh "the plain-log check before the size read removed (FR-004)" pc_unkill ledger-plancap.sh '/^  au_cap_log_plain "\$AU_RSD\/plan-review.md" || return$/d' HEF-327 "no plain plan-review.md"
pc_esc() { case "$(pc_cls HEF-328)" in *$'\033'*|*$'\a'*) echo caught ;; esac; }
[ -z "$(pc_esc)" ] || { bad "control: HEF-328's refusal must print no control byte"; au_fail=1; }
if mut_begin hooks/ledger-plancap.sh "the question file named by its own name (FR-006)"; then
  au_mut ledger-plancap.sh 's/ — \$n holds/ — ${f##*\/} holds/'; au_kill "$(pc_esc)" "the question file named by its own name, yet no control byte reached the output (FR-006)"
  AU_LG=""; mut_end; fi
if mut_begin hooks/ledger-plancap.sh "--file read by position (FR-008, R1.4)"; then
  au_mut ledger-plancap.sh '/^au_cap_answer_id()/,/^}/s/^  while \[ \$# -gt 0 \].*$/  f="${2:-}"/'; au_kill "$([ -z "$(pc_pass HEF-330)" ] && echo caught)" "--file read by position, yet --by orchestrator --file f still classified (FR-008, R1.4)"
  AU_LG=""; mut_end; fi
# T20: the pre-gate moved after the read waits on stdin; an inherited DG_PRE no longer reset skips the classifier
if mut_begin hooks/ledger-lanes.sh "the text-independent gate moved after the read (FR-009, R4.1)"; then
  au_mut ledger-lanes.sh '/^  DG_PRE=1 decider_gate "\$k" answer$/d; s/^  lanes_take_text "\$1" "\$st" answer$/&\n  DG_PRE=1 decider_gate "$k" answer/'
  au_kill "$(pc_t20)" "the text-independent gate moved after the read, yet no decider was still refused at once (FR-009, R4.1)"
  AU_LG=""; mut_end; fi
# the load-time reset guards every other decider_gate caller (answer resets it itself): record --rfc after a person's
# plan approval is kind 1 — an inherited DG_PRE=1 must not skip that classifier
au_entry HEF-11 '.phase = "plan-review" | .reviewed = [{kind: "human:plan-approval", by: "Ana"}]'
AU_ENV="DG_PRE=1"; grep -qF 'a person approved the plan' <<<"$(au_lg record HEF-11 --rfc --by orchestrator 2>&1)" \
  || { bad "control: an inherited DG_PRE=1 must not skip record --rfc's classifier (plan-review-cap-delegation/FR-009)"; au_fail=1; }
if mut_begin hooks/ledger-autonomy.sh "the load-time DG_PRE reset removed (FR-009)"; then
  au_mut ledger-autonomy.sh 's/^DG_PRE=""$/:/'
  au_kill "$(au_lg record HEF-11 --rfc --by orchestrator >/dev/null 2>&1 && echo caught)" "the DG_PRE reset removed, yet an inherited DG_PRE=1 did not skip the classifier (FR-009)"
  mut_end; fi
AU_ENV=""; AU_LG=""
# only where this bash keeps a function call's prefix assignment in POSIX mode (bash 5.3 does not; older ones did):
# elsewhere the mutant is equivalent, as the cut-under-pipefail mutant of part 11 is on macOS
if mut_begin hooks/ledger-lanes.sh "the DG_PRE reset after the pre-gate removed, in POSIX mode (FR-009, review F1)"; then
  if [ "$PC_POSIX_OK" = 1 ] && [ "$(POSIXLY_CORRECT=1 bash -c 'X=; f() { :; }; X=1 f; printf %s "$X"')" = 1 ]; then
    pc_item HEF-347; au_mut ledger-lanes.sh '/^  DG_PRE=""   # in POSIX mode/d'; AU_ENV="POSIXLY_CORRECT=1"
    au_kill "$(au_lg answer HEF-347 --file "$au_t/pc-more.md" --by orchestrator >/dev/null 2>&1 && echo caught)" "the DG_PRE reset after the pre-gate removed, yet POSIX mode did not skip the classifier (FR-009, review F1)"
  else mut_skip "equivalent on this bash: a function call's prefix assignment does not persist in POSIX mode"; fi
  AU_ENV=""; AU_LG=""; mut_end; fi
rm -rf -- "${au_md:?}"
[ "$au_fail" -eq 0 ] && ok "plan-cap controls: the real ledger refuses every mutated row's scope, names the kind 1 line, prints no control byte, admits a plan with no question line, and an inherited DG_PRE=1 never skips record --rfc's classifier (plan-review-cap-delegation/FR-016, SC-004)"

# --- T15, T16: the orchestrator text, the docs, and the fixed texts byte-identical ---------------------------------------
# plan-review-cap-delegation/FR-002 plan-review-cap-delegation/FR-013 plan-review-cap-delegation/FR-014 plan-review-cap-delegation/FR-015 plan-review-cap-delegation/FR-008
head_ "Plan-review cap: the orchestrator writes the file then classifies, the merge form shows the cap, the docs say what stays the person's (HEF-84)"
pc_texts() { # pc_texts <plancap> <hef.orchestrate.md> <install.md> <hef.review.md> → 0 when every rule holds
  local t1 t2 w c ys; t1="$(sed -n 's/^AU_CAP_A1="\(.*\)"$/\1/p' "$1")"; t2="$(sed -n 's/^AU_CAP_A2="\(.*\)"$/\1/p' "$1")"
  grep -qF 'Prefix a suggested change with `[OPTIONAL]`' "$4" || return 1
  w="$(grep -nF 'Write the fixed answer file' "$2" | head -1 | cut -d: -f1)"; c="$(grep -nF 'autonomy classify answer <id> --by orchestrator --file <f>' "$2" | head -1 | cut -d: -f1)"
  [ -n "$w" ] && [ -n "$c" ] && [ "$w" -lt "$c" ] || return 1
  grep -qF 'plan approved at the review cap by the orchestrator' "$2" || return 1
  ys="$(grep -A5 -F '**What stays yours** at the plan-review cap' "$3")"
  for w in decision 'NEEDS CLARIFICATION' '{kind: …}' vulnerability incident; do grep -qF -- "$w" <<<"$ys" || return 1; done
  grep -qF 'Under `merge_by: auto` there is no merge form' "$3" || return 1
  [ -n "$t1" ] && [ -n "$t2" ] && grep -qF -- "$t1" "$2" && grep -qF -- "$t2" "$2" && grep -qF -- "$t1" "$3" && grep -qF -- "$t2" "$3"
}
au_fail=0; PC_P="$REPO/hooks/ledger-plancap.sh"; PC_O="$REPO/commands/hef.orchestrate.md"; PC_I="$REPO/docs/install.md"; PC_R="$REPO/commands/hef.review.md"
pc_texts "$PC_P" "$PC_O" "$PC_I" "$PC_R" || { bad "the orchestrator text, install.md and hef.review.md must carry the cap rules and both fixed texts byte for byte (plan-review-cap-delegation/FR-013..FR-015)"; au_fail=1; }
pc_tmut() { # pc_tmut <which: p|o|i|r> <phrase deleted, or a sed program for p>
  local m="$au_t/pc-tmut" p="$PC_P" o="$PC_O" i="$PC_I" r="$PC_R"
  case "$1" in p) sed "$2" "$PC_P" > "$m"; p="$m" ;; o) grep -vF -- "$2" "$PC_O" > "$m"; o="$m" ;; i) grep -vF -- "$2" "$PC_I" > "$m"; i="$m" ;; r) grep -vF -- "$2" "$PC_R" > "$m"; r="$m" ;; esac
  if pc_texts "$p" "$o" "$i" "$r"; then bad "mutation survived: pc_texts still holds with '$2' applied"; fi
}
mut_helper pc_tmut
mut_run commands/hef.review.md "the [OPTIONAL] definition deleted (FR-002)" pc_tmut r 'Prefix a suggested change with `[OPTIONAL]`'
mut_run commands/hef.orchestrate.md "the write-the-file-first step deleted (FR-013)" pc_tmut o 'Write the fixed answer file'
mut_run commands/hef.orchestrate.md "the classify step deleted (FR-013)" pc_tmut o 'autonomy classify answer <id> --by orchestrator --file <f>'
mut_run commands/hef.orchestrate.md "the merge form's cap line deleted (FR-014)" pc_tmut o 'plan approved at the review cap by the orchestrator'
mut_run docs/install.md "install.md's tag clause deleted (FR-015)" pc_tmut i '`{kind: …}` tag other than `none`'
mut_run docs/install.md "install.md's merge_by: auto note deleted (FR-015)" pc_tmut i 'Under `merge_by: auto` there is no merge form'
mut_run hooks/ledger-plancap.sh "one word changed in the fixed answer (FR-008)" pc_tmut p 's/^AU_CAP_A1="apply the last/AU_CAP_A1="apply all the last/'
[ "$au_fail" -eq 0 ] && ok "hef.orchestrate.md writes the fixed answer file before it classifies, and the merge form shows the cap; install.md says what stays the person's and the merge_by: auto note; both fixed texts byte-identical in both (plan-review-cap-delegation/FR-002, FR-008, FR-013..FR-015)"
AU_LG=""; au_cfg "$AU_POL"
