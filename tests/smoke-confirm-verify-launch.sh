# shellcheck shell=bash
# shellcheck disable=SC2016,SC2154  # jq programs and sed scripts single-quoted on purpose; cv_* are part 18c's fixture
#
# confirm-verify (HEF-76) smoke checks, part 18d — the launcher level (T011–T013, T016): the real session-launch.sh with
# the fake claude over part 18c's fixture. The mode computed read-only before the claim and recorded after it, the confirm
# prompt and its data block, the transcription guard (FR-010, FR-011), the refused-findings block (FR-003), the reviewed
# head (D7), the budgets, and the mutations M5 M8 M9 M10a M10b M11b M19 M27 M28 M29 M32 M33 M34 M35 M36 M39 M40.
#
# SOURCED by tests/smoke.sh right after smoke-confirm-verify.sh, whose fixture and cv_ helpers it reuses; it removes them
# at its end. Every case takes a fresh id; order-dependent fixtures carry explicit, distinct `at` stamps.

if [ -z "${cv_t:-}" ] || ! declare -F cv_sl cv_mut cv_entry cv_wt cv_res >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-confirm-verify-launch.sh: source it from tests/smoke.sh after smoke-confirm-verify.sh (needs its cv_ fixture)"
  else echo "tests/smoke-confirm-verify-launch.sh: source it from tests/smoke.sh after smoke-confirm-verify.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

head_ "Confirm-verify: through the real launcher — a full FAIL records its reproductions, the rework's verify is a confirm round (confirm-verify FR-001 FR-005 FR-007 SC-001)"

# --- launcher helpers ------------------------------------------------------------------------------------------------
cv_n=0
cv_id() { cv_n=$((cv_n + 1)); CV_ID="$1$cv_n"; }   # a fresh id per case: worktrees and entries never collide
cv_sha() { printf '%s' "$1" | sha256sum | cut -c1-64; }
cv_add() { # cv_add <id> <path> → the path committed in the worktree of the item; prints the new head
  local p="$cv_w/.claude/worktrees/$1"; mkdir -p "$(dirname "$p/$2")" && printf '%s\n' "$2" > "$p/$2"
  cv_g "$p" add -A >/dev/null 2>&1 && cv_g "$p" commit -q -m "add $2" >/dev/null 2>&1; git -C "$p" rev-parse HEAD
}
cv_fs() { jq -nc --argjson n "$1" '[range($n) | {id: "F\(. + 1)", where: "f\(. + 1).sh:1", recipe: "bash t.sh \(. + 1)", exit: "1", output: "OUT-\(. + 1)"}]'; }
CV_PASS='[{gate: "verify", verdict: "PASS"}, {gate: "review", verdict: "PASS", evidence: "APPROVE"}, {gate: "quality", verdict: "PASS"}, {gate: "scan", verdict: "PASS"}]'
# the program single-quoted, never "{a, b}" with escaped quotes inside "$( )": bash 3.2 (macOS) brace-expands that one
cv_fso() { cv_res "$(jq -nc --argjson v "$(jq -nc "$CV_PASS")" '{summary: "V", mode: "full", verdicts: $v}' | jq -c "${@:2}" "${1:-.}")"; }   # cv_fso [filter [args]] → a full outcome
cv_cso() { # cv_cso <findings JSON> [filter] → a confirm outcome: every gate PASS, each recipe FIXED, src/fix.sh reviewed
  local c="[]" r
  while IFS= read -r r; do [ -z "$r" ] || c="$(jq -c --arg s "$(cv_sha "$r")" '. + [{recipe_sha: $s, status: "FIXED", exit: "0", output: "fixed"}]' <<<"$c")"; done < <(jq -r '.[].recipe' <<<"$1")
  cv_res "$(jq -nc --argjson c "$c" --argjson v "$(jq -nc "$CV_PASS")" '{summary: "V", mode: "confirm", verdicts: $v, confirmations: $c, reviewed: ["src/fix.sh"]}' | jq -c "${2:-.}")"
}
cv_ires() { cv_res "$(jq -nc --arg u "$cv_url" '{summary: "fixed", route: "full", outcome: "pr", pr_url: $u, blocked_on: null, spec_dir: null}')"; }
cv_cfx() { # cv_cfx <id> <findings JSON> [filter] → confirm-ready: a full round reviewed at A, its review FAIL with <findings>, the
  # rework consumed; the worktree then gains src/fix.sh at B (cv_a, cv_b)
  cv_a="$(cv_wt "$1")"; cv_b="$(cv_add "$1" src/fix.sh)"
  jq -n --arg id "$1" --arg u "$cv_url" --arg wt "$cv_w/.claude/worktrees/$1" --arg a "$cv_a" --argjson f "$2" '{id: $id, item_kind: "feature",
    phase: "verify", owner: null, route: "full", pr: {url: $u, number: 7}, prs: [{url: $u, number: 7}], branch: "b-\($id)", worktree: $wt, runs: [],
    attempts: 0, blocked_on: null, updated: "2026-12-01T00:00:00Z",
    verify_rounds: [{mode: "full", reason: "first verify since the last reopen", at: "2026-12-02T00:00:01Z", base: null, reviewed_head: $a}],
    verdicts: [{gate: "review", verdict: "FAIL", by: "v-1", at: "2026-12-02T00:00:02Z", evidence: "E", findings: $f, findings_total: ($f | length), via: "launcher"}],
    reworks: [{n: 1, pr_url: $u, head_sha: $a, sha256: "s", at: "2026-12-02T00:00:03Z", by: null, consumed: true, asked: [], ruling: []}]}' \
    | jq "${3:-.}" > "$cv_ld/$1.json"
}
cv_rv() { jq -c '[.verdicts[] | select(.gate == "review")][-1]' "$cv_ld/$1.json"; }   # the newest review row
cv_rvj() { jq -e "${@:2}" <<<"$(cv_rv "$1")" >/dev/null 2>&1; }                     # cv_rvj <id> [--arg …] <jq test on it>
cv_try() { # cv_try <hook file> <sed> <label> <case function> [args]: the case under the mutant must fail, else survived
  cv_mut "$1" "$2" || return 0; "${@:4}" && cv_survived "$3"; cv_unmut
}

# --- SC-001: full FAIL with findings → rework → confirm launch → clean confirm outcome → pr, verified_mode confirm ------
x_fail=0; cv_cfg '{}'
cv_id CV-S; cv_s="$CV_ID"; cv_a="$(cv_wt "$cv_s")"; cv_entry "$cv_s" '.verdicts = []'
cv_f1='[{"id": "F1", "where": "a.sh:12", "recipe": "bash t.sh s1", "exit": "1", "output": "S1-OUT⏎two"}]'
cv_fso '.verdicts[1] = {gate: "review", verdict: "FAIL", evidence: "BLOCKING 1: F1"} | .findings = $f | .findings_total = 1' --argjson f "$cv_f1"
cv_o="$(cv_sl verify "$cv_s" 2>&1)"
cv_j "$cv_s" --arg a "$cv_a" --argjson f "$cv_f1" '.phase == "implement" and (.reworks | length) == 1 and .verify_rounds == [.verify_rounds[0]]
  and (.verify_rounds[0] | .mode == "full" and .reason == "first verify since the last reopen" and .base == null and .reviewed_head == $a)
  and ([.verdicts[] | select(.gate == "review")][-1] | .verdict == "FAIL" and .findings == $f and .findings_total == 1)' \
  || { bad "the first verify is full, recorded after the claim with the head it reviewed; its review FAIL stores the reproduction (confirm-verify/FR-001 confirm-verify/FR-005) — got: $(tail -c 300 <<<"$cv_o") / $(jq -c '{phase, verify_rounds}' "$cv_ld/$cv_s.json")"; x_fail=1; }
cv_b="$(cv_add "$cv_s" src/fix.sh)"; cv_ires; cv_sl implement "$cv_s" >/dev/null 2>&1
cv_o="$(cv_sl verify "$cv_s" --dry-run 2>&1)"
for cv_k in '/hefesto:hef.review --confirm' "confirm-data-begin $cv_s" 'reproductions: 1' '#### F1 at a.sh:12' 'recorded output: S1-OUT⏎two' "$(cv_sha 'bash t.sh s1')" \
  "diff base: $cv_a" 'src/fix.sh' 'Report mode "confirm"' "verify $cv_s: confirm — rework since $cv_a — 1 reproductions, 1 changed files"; do
  grep -qF -- "$cv_k" <<<"$cv_o" || { bad "the confirm launch must carry '$cv_k' (confirm-verify/FR-007 SC-001) — got: $(head -c 300 <<<"$cv_o")"; x_fail=1; }
done
grep -qF -e 'exhaustive round' -e '(code mode)' <<<"$cv_o" && { bad "the confirm prompt carries no exhaustive-round instruction and no code-mode review (confirm-verify/FR-007 SC-001)"; x_fail=1; }
cv_cso "$cv_f1"; cv_sl verify "$cv_s" >/dev/null 2>&1
cv_j "$cv_s" --arg a "$cv_a" --arg b "$cv_b" '.phase == "pr" and .blocked_on.kind == "human:merge" and .pr.verified_head == $b and .pr.verified_mode == "confirm"
  and (.verify_rounds | length) == 2 and (.verify_rounds[1] | .mode == "confirm" and .base == $a and .reviewed_head == $b)' \
  || { bad "SC-001: a clean confirm outcome → pr with verified_mode confirm, the round's base A and reviewed head B (confirm-verify/FR-005 confirm-verify/FR-014 SC-001) — got: $(jq -c '{phase, blocked_on, pr, verify_rounds}' "$cv_ld/$cv_s.json" | head -c 500)"; x_fail=1; }
grep -qF 'Report mode "full"' "$cv_t/claude.log" && grep -qF 'exhaustive round' "$cv_t/claude.log" || { bad "the full launch carries FR-001's instruction (confirm-verify/FR-001 confirm-verify/FR-015)"; x_fail=1; }
# rework round 1: FR-015 — the full chain itself, exactly as before this feature: verify (with a spec), review, quality, scan
cv_c_chain() { # $1 a spec_dir filter or "." → the full dry run's chain sentence, word for word
  local c='/hefesto:hef.review (code mode), then /hefesto:hef.quality, then /hefesto:hef.scan'
  cv_id CV-F; cv_wt "$CV_ID" >/dev/null; cv_entry "$CV_ID" ".verdicts = [] | $1"
  [ "$1" = . ] || c="/hefesto:hef.verify (spec at $cv_w/.claude/worktrees/$CV_ID/specs/x), then $c"
  cv_o="$(cv_sl verify "$CV_ID" --dry-run 2>&1)"
  grep -qF "Run in order: $c. Report one verdict per gate (PASS, FAIL, or SKIPPED with the reason) with the command output as evidence, and a summary ≤2000 chars." <<<"$cv_o"
}
cv_c_chain_s() { cv_c_chain '.spec_dir = "specs/x"'; }
for cv_c in 'cv_c_chain .' cv_c_chain_s; do $cv_c || { bad "FR-015: the full verify's chain is today's, word for word ($cv_c) (confirm-verify/FR-015) — got: $(grep -F 'Run in order' <<<"$cv_o" | head -c 400)"; x_fail=1; }; done
cv_try session-launch.sh 's/CHAIN="\/hefesto:hef.review (code mode), then \/hefesto:hef.quality, then \/hefesto:hef.scan"/CHAIN="\/hefesto:hef.review (code mode)"/' \
  "FR-015 quality and scan cut from the full chain, yet the chain read as today's (confirm-verify/FR-015)" cv_c_chain .
cv_try session-launch.sh 's/CHAIN="\/hefesto:hef.review (code mode), then \/hefesto:hef.quality, then \/hefesto:hef.scan"/CHAIN="\/hefesto:hef.review (code mode)"/' \
  "FR-015 quality and scan cut from the full chain, yet the spec chain read as today's (confirm-verify/FR-015)" cv_c_chain_s
[ "$x_fail" -eq 0 ] && ok "SC-001 through the real launcher: the first verify is full (recorded after the claim with its reviewed head; the review FAIL's reproduction stored), the rework's verify is a confirm round whose prompt holds /hefesto:hef.review --confirm, the data block (id, where, recipe_sha, recorded output, base, changed files) and no exhaustive-round instruction; a clean confirm outcome reaches pr with verified_mode confirm (confirm-verify/FR-001 confirm-verify/FR-005 confirm-verify/FR-007 confirm-verify/FR-014)"

# --- SC-002, FR-010, FR-011: the guard — still reproducing, identical output, missing, mode mismatch, reviewed[] -------
head_ "Confirm-verify: the transcription guard fails a confirm round naming the reproduction, whatever the verifier said (confirm-verify FR-010 FR-011 SC-002)"
x_fail=0; cv_cfg '{}'
cv_crun() { # cv_crun <findings JSON> <outcome filter> → a fresh confirm-ready entry (CV_ID) run through the launcher with that outcome
  cv_id CV-G; cv_cfx "$CV_ID" "$1"; cv_cso "$1" "$2"; cv_sl verify "$CV_ID" >/dev/null 2>&1
}
cv_c_still() { cv_crun "$(cv_fs 3)" '.confirmations[1].status = "STILL_REPRODUCES"'
  cv_rvj "$CV_ID" '.verdict == "FAIL" and (.evidence | contains("STILL_REPRODUCES F2 (bash t.sh 2)")) and any(.findings[]; .recipe == "bash t.sh 2")' \
    && cv_j "$CV_ID" --arg b "$cv_b" '.phase == "implement" and .verify_rounds[-1].reviewed_head == $b'; }
cv_c_ident() { cv_crun '[{"id": "F1", "where": "a.sh:1", "recipe": "bash t.sh id", "exit": "1", "output": "line one  \nline two\n"}]' '.confirmations[0] += {exit: "1", output: "line one⏎line two "}'
  cv_rvj "$CV_ID" '.verdict == "FAIL" and (.evidence | contains("STILL_REPRODUCES (identical output) F1 (bash t.sh id)"))'; }
cv_c_missing() { cv_crun "$(cv_fs 2)" '.confirmations = [.confirmations[0]]'; cv_rvj "$CV_ID" '.verdict == "FAIL" and (.evidence | contains("UNCONFIRMED F2 (bash t.sh 2)"))'; }
cv_c_clean() { cv_crun "$(cv_fs 2)" .; cv_j "$CV_ID" '.phase == "pr" and .pr.verified_mode == "confirm" and ([.verdicts[] | select(.gate == "review")][-1].verdict == "PASS")'; }
cv_c_m10a() { cv_crun "$(cv_fs 1)" '.mode = "full"'; cv_rvj "$CV_ID" '.verdict == "FAIL" and (.evidence | contains("launched confirm, reported full"))'; }
cv_c_m10b() { cv_id CV-G; cv_wt "$CV_ID" >/dev/null; cv_entry "$CV_ID" '.verdicts = []'; cv_cso '[]'; cv_sl verify "$CV_ID" >/dev/null 2>&1
  cv_rvj "$CV_ID" '.verdict == "FAIL" and (.evidence | contains("launched full, reported confirm"))' && cv_j "$CV_ID" '.verify_rounds[-1] | has("reviewed_head") | not'; }
cv_c_rev() { cv_crun "$(cv_fs 1)" '.reviewed = []'; cv_rvj "$CV_ID" '.verdict == "FAIL" and (.evidence | contains("INCOMPLETE: src/fix.sh not reviewed"))'; }
cv_c_err() { cv_crun "$(cv_fs 1)" '.confirmations = "x"'; cv_rvj "$CV_ID" '.verdict == "FAIL" and (.evidence | startswith("confirm guard error: "))' \
  && cv_j "$CV_ID" '.verify_rounds[-1] | has("reviewed_head") | not'; }   # D7: a guard error never advances the base
cv_c_broken() { # M36: INCOMPLETE + STILL_REPRODUCES → findings merged, no reviewed_head; the next list still holds the unreviewed file
  cv_crun "$(cv_fs 1)" '.reviewed = [] | .confirmations[0].status = "STILL_REPRODUCES"'
  cv_rvj "$CV_ID" '.verdict == "FAIL" and any(.findings[]; .recipe == "bash t.sh 1")' && cv_j "$CV_ID" '.verify_rounds[-1] | has("reviewed_head") | not' || return 1
  cv_put "$CV_ID" '.phase = "verify" | .reworks[-1].consumed = true'
  cv_o="$(cv_sl verify "$CV_ID" --dry-run 2>&1)"; grep -qF 'changed files (1, one per line):' <<<"$cv_o"
}
for cv_c in cv_c_still cv_c_ident cv_c_missing cv_c_clean cv_c_m10a cv_c_m10b cv_c_rev cv_c_err cv_c_broken; do
  cv_o=""; "$cv_c" || { bad "$cv_c: the guard's verdict, as the case states (confirm-verify/FR-010 confirm-verify/FR-011 SC-002) — got: $(cv_rv "$CV_ID" | head -c 400) $(grep -F "verify $CV_ID" <<<"$cv_o" | head -c 300)"; x_fail=1; }
done
cv_try session-launch-confirm.sh 's/(\$c.output | vm_norm)/$c.output/' "M8 vm_norm dropped on the confirmation, yet identical output still reproduced (confirm-verify/FR-010)" cv_c_ident
cv_try session-launch-confirm.sh 's/(\$x.output | vm_norm)/$x.output/' "M8 vm_norm dropped on the recorded output, yet identical output still reproduced (confirm-verify/FR-010)" cv_c_ident
cv_try session-launch-confirm.sh 's/if \$c == null then {s: "UNCONFIRMED", x: \$x, l: \$l}/if $c == null then empty/' "M9 the UNCONFIRMED rule removed, yet a missing confirmation failed (confirm-verify/FR-010)" cv_c_missing
cv_try session-launch-confirm.sh 's/if (.mode \/\/ "") != \$m then/if false then/' "M10a the mode check removed, yet confirm→full was named (confirm-verify/FR-011)" cv_c_m10a
cv_try session-launch-confirm.sh 's/if (.mode \/\/ "") != \$m then/if false then/' "M10b the mode check removed, yet full→confirm failed (confirm-verify/FR-011)" cv_c_m10b
cv_try session-launch-confirm.sh 's/select(any(\$rv\[\]; \. == \$p) | not)/select(false)/' "M11b the launcher's reviewed[] check removed, yet an unreviewed file failed (confirm-verify/FR-010)" cv_c_rev
cv_try session-launch-confirm.sh 's/((\$o\[0\] \/\/ \[\]) | map(del(.recipe_sha))) + /[] + /' "M27 the old failing reproductions dropped from the merge, yet F2 was kept (confirm-verify/FR-010)" cv_c_still
cv_try session-launch-confirm.sh '/# M29: never read as clean/s/|| { vm_guard_fail .*; return; }/|| { VGUARD=clean; return; }/' "M29 a guard jq error read as clean, yet it failed (confirm-verify/FR-010)" cv_c_err
cv_try session-launch-confirm.sh 's/changed-files" || return 0; fi$/changed-files"; fi/' "the failed confirm step no longer ends the guard, yet the base stayed (confirm-verify/FR-010 D7)" cv_c_err
cv_try session-launch-confirm.sh 's/case "\$VGUARD" in clean|blockers)/case "$VGUARD" in clean|blockers|broken)/' "M36 reviewed_head recorded on a broken guard, yet the base stayed (confirm-verify/FR-010 D7)" cv_c_broken
cv_try session-launch-confirm.sh '/^  E="\$("\$LEDGER" show "\$ID")" || { vm_guard_fail/d' "M39 the guard read the stale entry, yet the clean confirm round passed (confirm-verify/FR-011)" cv_c_clean
[ "$x_fail" -eq 0 ] && ok "the guard: STILL_REPRODUCES names F2 and its recipe (kept in the merged findings, the base advanced), identical output through the ⏎ form is STILL_REPRODUCES though FIXED, a missing confirmation UNCONFIRMED, confirm→full and full→confirm fail naming both, an unreviewed changed file INCOMPLETE, a jq error 'confirm guard error'; INCOMPLETE leaves the base; M8×2 M9 M10a M10b M11b M27 M29 M36 M39 caught (confirm-verify/FR-010 confirm-verify/FR-011)"

# --- SC-005, FR-003: refused findings → the FAIL written --findings-refused, blocked verdict naming the blockers ----------
head_ "Confirm-verify: a review FAIL whose blocker lacks a reproduction is refused and blocks on verdict, no rework (confirm-verify FR-002 FR-003 SC-005)"
x_fail=0; cv_cfg '{}'
cv_c_refused() { # $1 the number of blockers lacking an output (the rest whole)
  cv_id CV-R; cv_wt "$CV_ID" >/dev/null; cv_entry "$CV_ID" '.verdicts = []'
  cv_fso '.verdicts[1] = {gate: "review", verdict: "FAIL", evidence: "BLOCKING"} | .findings = ([{id: "F0", where: "a.sh:1", recipe: "r0", exit: "1", output: "o"}]
    + [range($k) | {id: "F\(. + 1)", where: "b.sh:\(. + 3)", recipe: "r\(. + 1)", exit: "", output: ""}]) | .findings_total = ($k + 1)' --argjson k "$1"
  cv_sl verify "$CV_ID" >/dev/null 2>&1
  cv_rvj "$CV_ID" '.verdict == "FAIL" and has("findings") == false' && cv_j "$CV_ID" '.blocked_on.kind == "verdict" and (.blocked_on.question_path | type) == "string"
    and (.reworks // []) == [] and (.pr.verified_head // null) == null and .verify_rounds[-1].reviewed_head == null'
}
cv_c_refused 1 && grep -qF 'F1 at b.sh:3' "$(jq -r .blocked_on.question_path "$cv_ld/$CV_ID.json")" && ! grep -qF 'F0 at' "$(jq -r .blocked_on.question_path "$cv_ld/$CV_ID.json")" \
  || { bad "SC-005: a blocker without exit/output → the review FAIL with no findings, blocked verdict naming F1 only, no rework, no head (confirm-verify/FR-003) — got: $(jq -c '{blocked_on, reworks}' "$cv_ld/$CV_ID.json")"; x_fail=1; }
cv_c_refused 11 && cv_q="$(cat "$(jq -r .blocked_on.question_path "$cv_ld/$CV_ID.json")")" && grep -qF 'F10 at b.sh:12' <<<"$cv_q" && ! grep -qF 'F11 at' <<<"$cv_q" && grep -qF '… +1 more' <<<"$cv_q" \
  || { bad "the refusal question names at most 10 blockers then '… +k more' (confirm-verify/FR-003) — got: $(head -c 300 <<<"${cv_q:-}")"; x_fail=1; }
cv_try session-launch.sh 's/if \[ "\$FREFUSED" = 1 \]; then findings_refused_block || exit 1; elif/if/' "M19 the refused path routed a rework, yet it blocked verdict (confirm-verify/FR-003)" cv_c_refused 1
[ "$x_fail" -eq 0 ] && ok "SC-005 through the launcher: refused findings → review FAIL written --findings-refused, blocked verdict with a question naming each blocker without a reproduction (10, then '… +k more'), no rework, no verified or reviewed head; M19 caught (confirm-verify/FR-002 confirm-verify/FR-003)"

# --- SC-004: --dry-run per full reason; reproductions none; non-ancestor in-repo and external; dry-run/busy write nothing --
head_ "Confirm-verify: each full reason launches full naming it; a dry run or a busy launch writes nothing (confirm-verify FR-004 FR-006 SC-004)"
x_fail=0; cv_wt CV-O >/dev/null
# clause k's condition alone over the confirm-ready entry (the ruling clause, 4, needs real ruling files: the ledger-level
# case above and part 18b's ruled verify cover it)
for cv_k in 0 1 2 3 5 6 7 8 9 10; do
  if [ "$cv_k" = 0 ]; then cv_cfg '{"verify_mode": "full"}'; cv_entry CV-O "$cv_ready"; else cv_cfg '{}'; cv_entry CV-O "$cv_ready | ${cv_conds[$((cv_k - 1))]}"; fi
  cv_snap CV-O; cv_o="$(cv_sl verify CV-O --dry-run 2>&1)"
  { grep -qF "verify CV-O: full — ${cv_why[$cv_k]} (a dry run records nothing)" <<<"$cv_o" && grep -qF '(code mode)' <<<"$cv_o" && grep -qF 'Report mode "full"' <<<"$cv_o" \
    && ! grep -qF -- '--confirm' <<<"$cv_o" && cv_same CV-O; } || { bad "SC-004: clause $cv_k launches full naming '${cv_why[$cv_k]}', the ledger byte-identical (confirm-verify/FR-004) — got: $(grep -F 'verify CV-O' <<<"$cv_o" | head -c 300)"; x_fail=1; }
done
cv_cfg '{"verify_mode": 7}'; cv_o="$(cv_sl verify CV-O --dry-run 2>&1)" && { bad "verify_mode 7 must stop the launch (confirm-verify/FR-006)"; x_fail=1; }
grep -qF "session-launch verify CV-O: orchestrate.verify_mode must be confirm or full (default confirm) — got 'bad: 7'" <<<"$cv_o" || { bad "the launch dies naming verify_mode 7 (confirm-verify/FR-006) — got: $(head -c 300 <<<"$cv_o")"; x_fail=1; }
cv_cfg '{}'; cv_id CV-N; cv_cfx "$CV_ID" '[]' '.verdicts = [{gate: "review", verdict: "PASS", by: "v-1", at: "2026-12-02T00:00:02Z", via: "launcher"}, {gate: "quality", verdict: "FAIL", by: "v-1", at: "2026-12-02T00:00:02Z", evidence: "Q"}]'
cv_snap "$CV_ID"; cv_o="$(cv_sl verify "$CV_ID" --dry-run 2>&1)"
grep -qF -- '--confirm' <<<"$cv_o" && grep -qF 'reproductions: none' <<<"$cv_o" && cv_same "$CV_ID" || { bad "review PASS + quality FAIL → confirm with reproductions: none, nothing written (confirm-verify/FR-004 SC-004)"; x_fail=1; }
cv_try session-launch.sh 's/verify_mode_compute; CHAIN/verify_mode_compute; DRY=0 verify_mode_record; CHAIN/' "M28 the mode recorded before the claim, yet the dry run left the ledger byte-identical (confirm-verify/FR-005)" \
  eval 'cv_snap "$CV_ID"; cv_sl verify "$CV_ID" --dry-run >/dev/null 2>&1; cv_same "$CV_ID"'
# busy: the run cap is one and another run is live — exit 75 before the claim, nothing written; M28 records before it
cv_cfg '{"max_concurrent_runs": 1}'; cv_entry CV-BZ '.phase = "implement" | .owner = {session_name: "impl-x", role: "implement", pid: 4242, started: (now | todate)}'   # a fresh claim: never reaped
cv_c_busy() { cv_snap "$CV_ID"; cv_o="$(cv_sl verify "$CV_ID" 2>&1)"; [ $? = 75 ] && cv_same "$CV_ID"; }
cv_c_busy || { bad "a busy launch (exit 75) leaves the entry and the ledger folder byte-identical (confirm-verify/FR-005 SC-004) — got: $(tail -c 300 <<<"$cv_o")"; x_fail=1; }
cv_try session-launch.sh 's/^CLERR="\$(HEFESTO_LAUNCHER=1/verify_mode_record; CLERR="$(HEFESTO_LAUNCHER=1/' "M28 the mode recorded before the claim, yet the busy launch wrote nothing (confirm-verify/FR-005)" cv_c_busy
rm -f "$cv_ld/CV-BZ.json"; cv_cfg '{}'
# M5: a reviewed head that is no ancestor of HEAD (an unrelated commit, so the diff itself computes) → full
cv_c_anc() { cv_id CV-A; cv_cfx "$CV_ID" "$(cv_fs 1)"; cv_x="$(cv_g "$cv_w" commit-tree -m orphan "$(git -C "$cv_w" rev-parse 'main^{tree}')")"
  cv_put "$CV_ID" '.verify_rounds[0].reviewed_head = "'"$cv_x"'"'
  cv_o="$(cv_sl verify "$CV_ID" --dry-run 2>&1)"; grep -qF "full — the last reviewed head ($cv_x) is not an ancestor of $cv_b" <<<"$cv_o"; }
cv_c_anc || { bad "a non-ancestor reviewed head launches full naming it (confirm-verify/FR-004 SC-004) — got: [$cv_x] $(grep -F "verify $CV_ID" <<<"$cv_o" | head -c 300)"; x_fail=1; }
cv_try session-launch-confirm.sh 's/git -C "\$WORKTREE" merge-base --is-ancestor "\$VBASE" "\$h" 2>\/dev\/null ||/true ||/' "M5 the ancestor test skipped, yet a non-ancestor went full (confirm-verify/FR-004)" cv_c_anc
# M32: an external board — the entry's repo is not the board's; the ancestor test and the diff run in the item's worktree
cv_xb="$cv_t/xb/board"; cv_xr="$cv_t/xb/app"; mkdir -p "$cv_xb/.claude"; git init -q -b main "$cv_xb" && cv_g "$cv_xb" commit -q --allow-empty -m init
git init -q -b main "$cv_xr" && cv_g "$cv_xr" commit -q --allow-empty -m init && mkdir -p "$cv_xr/.claude"
jq -n '{source: "tasks-repo", root: "tasks", name: "b", repos: {app: "../app"}, orchestrate: {}}' > "$cv_xb/.claude/project-status.json"
cv_xld="$(sld "$cv_xb")"; mkdir -p "$cv_xld"; git -C "$cv_xr" worktree add -q "$cv_xr/.claude/worktrees/CV-X1" -b b-CV-X1 main 2>/dev/null
cv_g "$cv_xr/.claude/worktrees/CV-X1" commit -q --allow-empty -m A; cv_xa="$(git -C "$cv_xr/.claude/worktrees/CV-X1" rev-parse HEAD)"
printf 'x\n' > "$cv_xr/.claude/worktrees/CV-X1/x.sh"; cv_g "$cv_xr/.claude/worktrees/CV-X1" add -A && cv_g "$cv_xr/.claude/worktrees/CV-X1" commit -q -m B
jq --arg a "$cv_xa" --arg wt "$cv_xr/.claude/worktrees/CV-X1" '.id = "CV-X1" | .repo = "app" | .branch = "b-CV-X1" | .worktree = $wt | .verify_rounds[0].reviewed_head = $a | .reworks[0].head_sha = $a' \
  "$cv_ld/$CV_ID.json" > "$cv_xld/CV-X1.json"
cv_c_ext() { cv_o="$(cd "$cv_xb" && env -u CLAUDE_CODE_SESSION_ID PATH="$cv_t/bin:$PATH" HEFESTO_GH_BIN="$CV_GH" CLAUDE_CONFIG_DIR="$cv_t/cfg" bash "${CV_SL:-$REPO/hooks/session-launch.sh}" verify CV-X1 --dry-run 2>&1)"
  grep -qF "verify CV-X1: confirm — rework since $cv_xa — 1 reproductions, 1 changed files" <<<"$cv_o"; }
cv_c_ext || { bad "on an external board the confirm candidate is tested in the item's worktree: confirm, x.sh changed (confirm-verify/FR-004 SC-004) — got: $(tail -c 400 <<<"$cv_o")"; x_fail=1; }
cv_try session-launch-confirm.sh 's/git -C "\$WORKTREE" merge-base/git merge-base/' "M32 the ancestor test run outside the item's worktree, yet the external board confirmed (confirm-verify/FR-004)" cv_c_ext
[ "$x_fail" -eq 0 ] && ok "SC-004: each full reason but the ruling (covered at the ledger level and in part 18b) launches full naming it, the ledger byte-identical; verify_mode 7 dies naming it; review PASS + quality FAIL confirms with reproductions: none; a dry run and a busy launch (exit 75) write nothing; a non-ancestor head goes full; an external board confirms from the item's worktree; M5 M28×2 M32 caught (confirm-verify/FR-004 confirm-verify/FR-005 confirm-verify/FR-006)"

# --- D7, D2: a tier-1 FAIL in a confirm round writes no review row and no reviewed head; the next base is the older one --
head_ "Confirm-verify: a tier-1 FAIL leaves the confirm base at the last completed review (confirm-verify FR-004 D2 D7)"
x_fail=0
cv_c_t1() { # full FAIL at A → fix B → confirm round fails tier 1 → fix C → the next confirm lists A..C (b.sh and c.sh)
  cv_cfg '{}'; cv_id CV-T; cv_a="$(cv_wt "$CV_ID")"; cv_entry "$CV_ID" '.verdicts = []'
  cv_fso '.verdicts[1] = {gate: "review", verdict: "FAIL", evidence: "B"} | .findings = $f | .findings_total = 1' --argjson f "$(cv_fs 1)"; cv_sl verify "$CV_ID" >/dev/null 2>&1
  cv_add "$CV_ID" src/b.sh >/dev/null; cv_ires; cv_sl implement "$CV_ID" >/dev/null 2>&1
  cv_cfg '{"tests": "exit 3"}'; cv_sl verify "$CV_ID" >/dev/null 2>&1
  cv_j "$CV_ID" '.phase == "implement" and ([.verdicts[] | select(.gate == "review")] | length) == 1 and any(.verdicts[]; .gate == "tests" and .verdict == "FAIL")
    and .verify_rounds[-1].mode == "confirm" and (.verify_rounds[-1] | has("reviewed_head") | not)' || return 1
  cv_add "$CV_ID" src/c.sh >/dev/null; cv_ires; cv_sl implement "$CV_ID" >/dev/null 2>&1; cv_cfg '{}'
  cv_c_t1b
}
cv_c_t1b() { cv_o="$(cv_sl verify "$CV_ID" --dry-run 2>&1)"; grep -qF "diff base: $cv_a" <<<"$cv_o" && grep -qF 'src/b.sh' <<<"$cv_o" && grep -qF 'src/c.sh' <<<"$cv_o"; }
cv_c_t1 || { bad "a confirm round's tier-1 FAIL: no review row, no reviewed_head; the next confirm's list is A..C (confirm-verify/FR-004 D7) — got: $(jq -c '{phase, verify_rounds}' "$cv_ld/$CV_ID.json" | head -c 400)"; x_fail=1; }
cv_try ledger-verify-mode.sh 's/(\[(.verify_rounds \/\/ \[\])\[\] | select((.at \/\/ "") > \$r and .reviewed_head != null)\] | last | .reviewed_head?) as \$base/($rows | last | .head_sha) as $base/' \
  "M35 the base read from the rework row's head_sha, yet the list held A..C (confirm-verify/FR-004 D7)" cv_c_t1b
cv_try session-launch-confirm.sh 's/^  \[ "\${TESTS_ONLY:-0}" = 0 \] || return 0   # round 3/  : # round 3/' "M34 the guard ran on TESTS_ONLY, yet no review row was written (confirm-verify/FR-010 D2)" cv_c_t1
[ "$x_fail" -eq 0 ] && ok "a tier-1 FAIL in a confirm round writes no review row and no reviewed_head; after the next fix the confirm base is still the full round's head (A..C listed); M34 M35 caught (confirm-verify/FR-004 confirm-verify/FR-010)"

# --- lane --prepare/--finish: the record cross-check (M33), the temp folder (M40); sizes; budgets ---------------------
head_ "Confirm-verify: a lane's confirm round — --finish checks the prepared mode and cleans its temp folder; the size budgets (confirm-verify FR-005 FR-010 FR-001)"
x_fail=0
cv_lp() { cv_cfg '{"lane_mode": "interactive"}'; cv_id CV-L; cv_cfx "$CV_ID" "$(cv_fs 1)"; cv_sl verify "$CV_ID" --prepare --lane repo-builder >/dev/null 2>&1
  cv_cso "$(cv_fs 1)"; jq .structured_output "$cv_t/result.json" > "$cv_t/ov.json"; }
cv_lf() { cv_sl verify "$CV_ID" --finish --lane repo-builder --outcome-file "${1:-$cv_t/ov.json}" 2>&1; }
cv_c_lclean() { cv_lp; cv_lf >/dev/null; cv_j "$CV_ID" '.phase == "pr" and .pr.verified_mode == "confirm" and .pr.verified_in == "lane"' && ! compgen -G "$cv_ld/.guard.*" >/dev/null; }
cv_c_lmis() { cv_lp; printf 'evil.sh\n' >> "$cv_ld/$CV_ID.changed-files"; cv_snap "$CV_ID"; cv_o="$(cv_lf)" && return 1
  grep -qF "is not the one --prepare launched" <<<"$cv_o" && cv_same "$CV_ID"; }
cv_c_lclean || { bad "a lane's clean confirm --finish → pr, verified_mode confirm, verified in the lane, no .guard.* left (confirm-verify/FR-010)"; x_fail=1; }
cv_c_lmis || { bad "--finish dies naming a changed-file list that is not the prepared one, nothing written (confirm-verify/FR-005)"; x_fail=1; }
cv_try session-launch.sh 's/WT="\$WORKTREE"; verify_prepare_check ;;/WT="$WORKTREE" ;;/' "M33 --finish skipped verify_prepare_check, yet the mismatch died (confirm-verify/FR-005)" cv_c_lmis
cv_try session-launch-confirm.sh 's/"\${RUNDIR:-\$d}\/.guard/"${RUNDIR:-}\/.guard/' "M40 the guard's temp folder taken from RUNDIR on --finish, yet the lane round passed (confirm-verify/FR-010)" cv_c_lclean
cv_mut session-launch-confirm.sh 's/"\${RUNDIR:-\$d}\/.guard/"\/nonexistent-hef76\/.guard/' && { cv_lp; cv_lf >/dev/null
  cv_rvj "$CV_ID" '.verdict == "FAIL" and .evidence == "confirm guard error: no temp folder"' || { bad "an unwritable temp folder fails closed: 'confirm guard error: no temp folder' (confirm-verify/FR-010)"; x_fail=1; }; }; cv_unmut
# --finish caps: 96 KB for verify (a ≈ 90 KB outcome accepted), 32 KB for every other role (33 KB refused for implement)
cv_lp; jq -c --argjson f "$(jq -nc '[range(12) | {id: "F\(. + 1)", where: "w.sh:1", recipe: ("\\" * 1200), exit: "1", output: ("\\" * 600)}]')" \
  --argjson c "$(jq -nc '[range(32) | {recipe_sha: ("0" * 64), status: "FIXED", exit: "0", output: ("\\" * 600)}]')" \
  '.findings = $f | .findings_total = 12 | .confirmations = $c | .reviewed = [range(20) | "r\(.)/" + ("x" * 140)]' "$cv_t/ov.json" > "$cv_t/big.json"
cv_sz="$(wc -c < "$cv_t/big.json" | tr -d ' ')"; cv_o="$(cv_lf "$cv_t/big.json")"
[ "$cv_sz" -gt 86000 ] && [ "$cv_sz" -le 98304 ] && ! grep -qF 'must name a JSON file of at most' <<<"$cv_o" && grep -qF "finished: $CV_ID verify" <<<"$cv_o" \
  || { bad "a $cv_sz-byte verify outcome is accepted by --finish (96 KB cap, confirm-verify/FR-001) — got: $(head -c 300 <<<"$cv_o")"; x_fail=1; }
cv_id CV-I; cv_wt "$CV_ID" >/dev/null; cv_entry "$CV_ID" '.verdicts = [{gate: "quality", verdict: "FAIL", by: "v-1", at: "2026-12-02T00:00:02Z", evidence: "Q"}]'
cvl rework "$CV_ID" >/dev/null 2>&1; cv_sl implement "$CV_ID" --prepare --lane repo-builder >/dev/null 2>&1
jq -nc --arg s "$(head -c 33000 /dev/zero | tr '\0' x)" '{summary: $s}' > "$cv_t/big33.json"
cv_o="$(cv_sl implement "$CV_ID" --finish --lane repo-builder --outcome-file "$cv_t/big33.json" 2>&1)" && { bad "a 33 KB implement outcome must be refused (confirm-verify/FR-001)"; x_fail=1; }
grep -qF 'must name a JSON file of at most 32 KB' <<<"$cv_o" || { bad "--finish refuses a 33 KB implement outcome naming 32 KB (confirm-verify/FR-001) — got: $(head -c 300 <<<"$cv_o")"; x_fail=1; }
cv_put "$CV_ID" '.owner = null'; rm -f "$cv_ld/$CV_ID.prepare" "$cv_ld/$CV_ID.prompt.md"
# the confirm budgets: 24 recorded reproductions over three rounds (≈ 47 KB) confirm; 26 (> 48 KB) go full; a > 100 KB prompt goes full
cv_cfg '{}'
cv_fbig() { jq -nc --argjson n "$1" --argjson o "$2" '[range($n) | {id: "F\(. + 1)", where: "w\(. + $o).sh:1", recipe: ("bash t.sh \(. + $o) " + ("r" * 1180)), exit: "1", output: ("o" * 600)}]'; }
cv_bud() { # cv_bud <items in rounds 2 and 3 each> → the dry run's mode lines, over three review FAIL rounds since the full one
  cv_id CV-B; cv_cfx "$CV_ID" "$(cv_fbig 12 0)" ".verdicts += [{gate: \"review\", verdict: \"FAIL\", by: \"v-2\", at: \"2026-12-02T00:00:04Z\", evidence: \"E\", findings: $(cv_fbig "$1" 100), findings_total: $1, via: \"launcher\"},
    {gate: \"review\", verdict: \"FAIL\", by: \"v-3\", at: \"2026-12-02T00:00:05Z\", evidence: \"E\", findings: $(cv_fbig "$1" 200), findings_total: $1, via: \"launcher\"}]"
  cv_sl verify "$CV_ID" --dry-run 2>&1 | grep -F "verify $CV_ID: "
}
cv_o="$(cv_bud 6)"; grep -qF ': confirm — rework since' <<<"$cv_o" && grep -qF '24 reproductions' <<<"$cv_o" || { bad "24 recorded reproductions (≈ 47 KB) fit the confirm budget (confirm-verify/FR-007) — got: $cv_o"; x_fail=1; }
cv_o="$(cv_bud 7)"; grep -qF ': full — the reproductions exceed the confirm budget (48 KB)' <<<"$cv_o" || { bad "26 recorded reproductions (> 48 KB) launch full naming the budget (confirm-verify/FR-007) — got: $cv_o"; x_fail=1; }
# 12 large reproductions (≈ 23 KB) and 110 paths of ≈ 807: a longer path passes macOS's 1024-byte limit under its temp folder
cv_id CV-P; cv_cfx "$CV_ID" "$(cv_fbig 12 0)"; cv_dd="$(head -c 200 /dev/zero | tr '\0' d)"; cv_dp="$cv_dd/$cv_dd/$cv_dd/$cv_dd"; cv_p="$cv_w/.claude/worktrees/$CV_ID"
mkdir -p "$cv_p/$cv_dp" && for cv_i in $(seq 110); do printf '%s\n' "$cv_i" > "$cv_p/$cv_dp/f$cv_i"; done; cv_g "$cv_p" add -A >/dev/null 2>&1; cv_g "$cv_p" commit -q -m long >/dev/null 2>&1
# review round 1, F6: a changed path over 150 characters now makes the round full before the prompt is built, so this
# defence-in-depth arm is reached through a scratch copy with the path rule lifted (the long-path case below covers F6)
cv_mut session-launch-confirm.sh 's/VM_PATH_MAX=150/VM_PATH_MAX=99999/' && cv_o="$(cv_sl verify "$CV_ID" --dry-run 2>&1)"; cv_unmut
grep -qF "verify $CV_ID: full — the confirm prompt is over 100 KB" <<<"$cv_o" && grep -qF '(code mode)' <<<"$cv_o" && ! grep -qF 'confirm-data-begin' <<<"$cv_o" \
  || { bad "a confirm prompt over 100 KB (111 long changed paths) launches full with the full prompt (confirm-verify/FR-007) — got: $(grep -F "verify $CV_ID" <<<"$cv_o" | head -c 300)"; x_fail=1; }
[ "$x_fail" -eq 0 ] && ok "a lane's clean confirm --finish passes, verified in the lane, no .guard.* left; a changed-file list unlike the prepared one dies before any write; an unwritable temp folder is 'confirm guard error'; a ≈ 90 KB verify outcome is accepted, a 33 KB implement one refused; 24 reproductions over three rounds confirm, 26 go full, a > 100 KB prompt goes full; M33 M40 caught (confirm-verify/FR-001 confirm-verify/FR-005 confirm-verify/FR-007 confirm-verify/FR-010)"

# --- review round 1: F3 the check files, F4 > 32 reproductions, F5 a broken full round, F6 a long path, F8 a cut-independent
# identical output, F11 > 120 changed files ------------------------------------------------------------------------------
head_ "Confirm-verify: the launcher writes the verifier's check files; the reproduction, path and file budgets; a broken full round keeps the window (confirm-verify FR-004 FR-007 FR-008 FR-010 SC-001)"
x_fail=0; cv_cfg '{}'
cv_gd() { git -C "$cv_w/.claude/worktrees/$1" rev-parse --absolute-git-dir; }
cv_c_files() { # F3: a dry run names both files and writes neither; the run writes them (a stale link replaced, its target
  # untouched) with the changed files and the recipe_sha list, and code-review-check --confirm reads them
  local g o; cv_id CV-K; cv_cfx "$CV_ID" "$(cv_fs 2)"; g="$(cv_gd "$CV_ID")"
  printf 'keep\n' > "$cv_t/k.target"; ln -s "$cv_t/k.target" "$g/hef-confirm-recipes"
  cv_o="$(cv_sl verify "$CV_ID" --dry-run 2>&1)"
  grep -qF "changed-files check file: $g/hef-confirm-changed-files" <<<"$cv_o" && grep -qF "recipe_sha check file: $g/hef-confirm-recipes" <<<"$cv_o" \
    && [ ! -e "$g/hef-confirm-changed-files" ] && [ -L "$g/hef-confirm-recipes" ] || return 1
  cv_cso "$(cv_fs 2)"; cv_sl verify "$CV_ID" >/dev/null 2>&1
  [ "$(cat "$g/hef-confirm-changed-files")" = src/fix.sh ] && [ ! -L "$g/hef-confirm-recipes" ] && [ "$(cat "$cv_t/k.target")" = keep ] \
    && [ "$(cat "$g/hef-confirm-recipes")" = "$(cv_sha 'bash t.sh 1')"$'\n'"$(cv_sha 'bash t.sh 2')" ] \
    && grep -qF "recipe_sha check file: $g/hef-confirm-recipes" "$cv_t/claude.log" && cv_j "$CV_ID" '.phase == "pr"' || return 1
  o="$(printf 'Finders: changed-lines (opus) · confirm verifier (fable)\n## Confirmations\nC1 %s: FIXED — exit: 0 — ok\nC2 %s: FIXED — exit: 0 — (no output)\n## Reviewed\nreviewed: src/fix.sh\n## Lens: all four (changed lines)\nnone — checked: src/fix.sh\n## Open questions\nnone\n' \
    "$(cv_sha 'bash t.sh 1')" "$(cv_sha 'bash t.sh 2')" | bash "$REPO/hooks/speckit-helper.sh" code-review-check --confirm "$g/hef-confirm-changed-files" "$g/hef-confirm-recipes" 2>&1)"
  grep -qx '## Verdict: APPROVE' <<<"$o"
}
cv_c_files || { bad "F3: a confirm launch writes <git dir>/hef-confirm-changed-files and hef-confirm-recipes after the claim (never through a link, a dry run writes neither), the prompt names them, code-review-check --confirm approves on them (confirm-verify/FR-008 SC-001) — got: $(grep -F 'check file' <<<"$cv_o" | head -c 300)"; x_fail=1; }
cv_try session-launch-confirm.sh 's/\[ -n "\$VGD" \] \&\& rm -f -- "\$c" "\$r" || return 1/[ -n "$VGD" ] || return 1/' "F3 the check files written over a stale link, yet the launch passed (confirm-verify/FR-008)" cv_c_files
cv_try session-launch-confirm.sh '/check file: %s/d' "F3 the data block names no check file, yet the prompt named them (confirm-verify/FR-008)" cv_c_files
cv_fo() { jq -nc --argjson n "$1" --argjson o "$2" '[range($n) | {id: "F\(. + 1)", where: "w.sh:1", recipe: "bash t.sh o\(. + $o)", exit: "1", output: "o"}]'; }
cv_c_many() { # F4: 12 + 12 + $1 reproductions over three review FAIL rounds since the full one → the dry run, nothing written
  cv_id CV-M; cv_cfx "$CV_ID" "$(cv_fo 12 0)" ".verdicts += [{gate: \"review\", verdict: \"FAIL\", by: \"v-2\", at: \"2026-12-02T00:00:04Z\", evidence: \"E\", findings: $(cv_fo 12 100), findings_total: 12, via: \"launcher\"},
    {gate: \"review\", verdict: \"FAIL\", by: \"v-3\", at: \"2026-12-02T00:00:05Z\", evidence: \"E\", findings: $(cv_fo "$1" 200), findings_total: $1, via: \"launcher\"}]"
  cv_snap "$CV_ID"; cv_o="$(cv_sl verify "$CV_ID" --dry-run 2>&1)"; cv_same "$CV_ID"
}
cv_c_33() { cv_c_many 9 && grep -qF "verify $CV_ID: full — more than 32 reproductions since the last full round (a dry run records nothing)" <<<"$cv_o"; }
cv_c_33 || { bad "F4: 33 reproductions since the last full round launch full naming it, nothing written (confirm-verify/FR-007) — got: $(grep -F "verify $CV_ID" <<<"$cv_o" | head -c 300)"; x_fail=1; }
cv_c_many 8 && grep -qF "verify $CV_ID: confirm — rework since $cv_a — 32 reproductions" <<<"$cv_o" || { bad "F4: 32 reproductions still confirm (confirm-verify/FR-007) — got: $(grep -F "verify $CV_ID" <<<"$cv_o" | head -c 300)"; x_fail=1; }
cv_try session-launch-confirm.sh '/more than \$VM_REPROS_MAX reproductions/d' "F4 the 32-reproduction budget dropped, yet 33 went full (confirm-verify/FR-007)" cv_c_33
cv_c_bfull() { # F5: full reviewed at A (F1) → a full round whose review did not stand (no reviewed_head) FAILs with "nine" → the
  # next verify still carries F1 (the broken round never resets the window). Rework round 1: a guard error — a mode
  # mismatch stores no findings since (cv_c_mm), so it no longer makes this fixture
  cv_id CV-W; cv_cfx "$CV_ID" "$(cv_fs 1)" '.verify_rounds += [{mode: "full", reason: "the owner asked (Ana)", at: "2026-12-02T00:00:04Z", base: null}]
    | .verdicts += [{gate: "review", verdict: "FAIL", by: "v-2", at: "2026-12-02T00:00:05Z", evidence: "confirm guard error: cannot re-read the entry", via: "launcher",
        findings: [{id: "F1", where: "n.sh:1", recipe: "bash t.sh nine", exit: "1", output: "N"}], findings_total: 1}] | .reworks += [{n: 2, at: "2026-12-02T00:00:06Z", consumed: true}]'
  cv_o="$(cv_sl verify "$CV_ID" --dry-run 2>&1)"
  grep -qF "verify $CV_ID: confirm — rework since $cv_a — 2 reproductions" <<<"$cv_o" && grep -qxF 'bash t.sh 1' <<<"$cv_o" && grep -qxF 'bash t.sh nine' <<<"$cv_o"
}
cv_c_bfull || { bad "F5: a full round whose review did not stand keeps the last reviewed full round's reproductions (confirm-verify/FR-004 D5) — got: $(grep -F "verify $CV_ID" <<<"$cv_o" | head -c 300)"; x_fail=1; }
cv_try ledger-verify-mode.sh 's/select(.mode == "full" and .reviewed_head != null and/select(.mode == "full" and/' "F5 every launched full row resets the window, yet F1 was still carried (confirm-verify/FR-004)" cv_c_bfull
cv_c_long() { # F6: a file at a path of $1 characters ($2, default q) added past the reviewed head → the dry run, nothing written
  local n; n="$(printf "${2:-q}%.0s" $(seq "$1"))"; cv_id CV-H; cv_cfx "$CV_ID" "$(cv_fs 1)"; cv_add "$CV_ID" "$n" >/dev/null
  cv_snap "$CV_ID"; cv_o="$(cv_sl verify "$CV_ID" --dry-run 2>&1)"; cv_same "$CV_ID"
}
cv_c_151() { cv_c_long 151 && grep -qF "verify $CV_ID: full — a changed path is longer than 150 characters (a dry run records nothing)" <<<"$cv_o"; }
cv_c_151 || { bad "F6: a changed path of 151 characters launches full naming it, nothing written (confirm-verify/FR-010) — got: $(grep -F "verify $CV_ID" <<<"$cv_o" | head -c 300)"; x_fail=1; }
for cv_k in '150 q' '120 é'; do   # 120 two-byte characters: 240 bytes, under NAME_MAX, over 150 if bytes were counted
  cv_c_long $cv_k && grep -qF "verify $CV_ID: confirm — rework since $cv_a — 1 reproductions, 2 changed files" <<<"$cv_o" \
    || { bad "F6: a changed path of ${cv_k% *} characters ('${cv_k#* }', counted as characters, not bytes) still confirms (confirm-verify/FR-010) — got: $(grep -F "verify $CV_ID" <<<"$cv_o" | head -c 300)"; x_fail=1; }
done
cv_try session-launch-confirm.sh '/a changed path is longer than/d' "F6 the path rule dropped, yet a 151-character path went full (confirm-verify/FR-010)" cv_c_151
cv_c_cut() { # F8: one long output recorded as a hard 600 cut and confirmed FIXED as a 593 cut + "… (cut)" → identical output
  local o; o="$(jq -nr '[range(300)] | map(tostring) | join(" ")')"
  cv_crun "$(jq -nc --arg o "${o:0:600}" '[{id: "F1", where: "a.sh:1", recipe: "bash t.sh cut", exit: "1", output: $o}]')" \
    ".confirmations[0] += {exit: \"1\", output: $(jq -n --arg o "${o:0:593}… (cut)" '$o')}"
  cv_rvj "$CV_ID" '.verdict == "FAIL" and (.evidence | contains("STILL_REPRODUCES (identical output) F1 (bash t.sh cut)"))'
}
cv_c_cut || { bad "F8: a 593 + marker cut and a hard 600 cut of one output compare identical → STILL_REPRODUCES (confirm-verify/FR-010) — got: $(cv_rv "$CV_ID" | head -c 300)"; x_fail=1; }
grep -qF '"output":{"type":"string","maxLength":610}' "$cv_t/claude.log" && ! grep -qF '"output":{"type":"string","maxLength":600}' "$cv_t/claude.log" \
  || { bad "F8: the outcome schema caps findings[].output and confirmations[].output at 610, room for 600 + '… (cut)' (confirm-verify/FR-001)"; x_fail=1; }
cv_try session-launch-confirm.sh 's/ | \.\[0:593\];/;/' "F8 the comparison key keeps the cut's length, yet two cuts compared identical (confirm-verify/FR-010)" cv_c_cut
cv_c_121() { # F11: 120 more files past the reviewed head (121 changed) → full naming the budget, nothing written
  local p i; cv_id CV-E; cv_cfx "$CV_ID" "$(cv_fs 1)"; p="$cv_w/.claude/worktrees/$CV_ID"; mkdir -p "$p/many"
  for i in $(seq 120); do printf '%s\n' "$i" > "$p/many/f$i"; done; cv_g "$p" add -A >/dev/null 2>&1; cv_g "$p" commit -q -m many >/dev/null 2>&1
  cv_snap "$CV_ID"; cv_o="$(cv_sl verify "$CV_ID" --dry-run 2>&1)"
  grep -qF "verify $CV_ID: full — more than 120 changed files since $cv_a (a dry run records nothing)" <<<"$cv_o" && cv_same "$CV_ID"
}
cv_c_121 || { bad "F11: 121 changed files launch full naming the 120-file budget, nothing written (confirm-verify/FR-007) — got: $(grep -F "verify $CV_ID" <<<"$cv_o" | head -c 300)"; x_fail=1; }
cv_try session-launch-confirm.sh '/more than \$VM_FILES_BUDGET changed files/d' "F11 the 120-file budget dropped, yet 121 files went full (confirm-verify/FR-007)" cv_c_121
[ "$x_fail" -eq 0 ] && ok "review round 1: the launcher writes both check files in the git dir after the claim (a stale link replaced, a dry run none) and names them, code-review-check approves on them; 33 reproductions go full, 32 confirm; a broken full round keeps F1; a 151-character path goes full, 150 and 120 two-byte characters confirm; a 593 + marker cut equals a hard 600 cut, the schema caps output at 610; 121 changed files go full; each guard's mutant caught (confirm-verify/FR-004 confirm-verify/FR-007 confirm-verify/FR-008 confirm-verify/FR-010)"

# --- review round 2: R3 no *.json beside the entries, R6 the worker's own review verdict, R8 [] beside a total, R9a the
# same exit with another output ------------------------------------------------------------------------------------------
head_ "Confirm-verify: review round 2 through the launcher — the findings file is no ledger entry; a review the worker never gave records no reviewed head; [] beside a total blocks (confirm-verify FR-002 FR-003 FR-010 D7)"
x_fail=0; cv_cfg '{}'
cv_wrap() { # a scratch hooks copy whose ledger.sh, before each verdict, logs the ledger folder's listing and whether `list` parses
  local l="$REPO/hooks/ledger.sh"; cv_mkmut; rm -f "$cv_t/mut/ledger.sh"; : > "$cv_t/ls.log"
  printf '#!/bin/bash\nif [ "$1" = verdict ]; then ls -a "$(bash %q dir)" >> %q; bash %q list >/dev/null 2>&1 || echo LIST-FAILED >> %q; fi\nexec bash %q "$@"\n' \
    "$l" "$cv_t/ls.log" "$l" "$cv_t/ls.log" "$l" > "$cv_t/mut/ledger.sh" && chmod +x "$cv_t/mut/ledger.sh"
}
cv_c_r3() { # $1 a findings JSON — a review FAIL written through the wrapper: the findings file was there, no *.json but entries, list parsed
  cv_id CV-J; cv_wt "$CV_ID" >/dev/null; cv_entry "$CV_ID" '.verdicts = []'
  cv_fso '.verdicts[1] = {gate: "review", verdict: "FAIL", evidence: "B"} | .findings = $f | .findings_total = ($f | length)' --argjson f "$1"
  cv_sl verify "$CV_ID" >/dev/null 2>&1
  grep -qxF "$CV_ID.findings" "$cv_t/ls.log" && ! grep -qF LIST-FAILED "$cv_t/ls.log" && ! grep -qE '\..*\.json$' "$cv_t/ls.log" && [ ! -e "$cv_ld/$CV_ID.findings" ]
}
cv_r3dash='[{"id": "F1", "where": "a.sh:1", "recipe": "r", "exit": "-", "output": "reproduction unavailable"}]'
cv_wrap; cv_c_r3 "$(cv_fs 1)" && cv_j "$CV_ID" '.phase == "implement"' \
  || { bad "R3: while an accepted review FAIL's findings are written, the ledger folder holds no *.json but entries and list parses (confirm-verify/FR-002) — got: $(tr '\n' ' ' < "$cv_t/ls.log" | head -c 300)"; x_fail=1; }
cv_wrap; cv_c_r3 "$cv_r3dash" && cv_j "$CV_ID" '.blocked_on.kind == "verdict"' \
  || { bad "R3: while a refused review FAIL's findings are written, the ledger folder holds no *.json but entries and list parses (confirm-verify/FR-003) — got: $(tr '\n' ' ' < "$cv_t/ls.log" | head -c 300)"; x_fail=1; }
cv_wrap; cv_mut_add session-launch-confirm.sh 's/\$ID.findings" || return 1/$ID.findings.json" || return 1/' \
  && { cv_c_r3 "$(cv_fs 1)" && cv_survived "R3 the findings file named *.json again, yet no *.json beside the entries (confirm-verify/FR-002)"; }; cv_unmut
cv_unmut
# R6 (a): a confirm round whose worker gave no review verdict (or SKIPPED) and whose guard finds UNCONFIRMED — the review FAIL
# is the guard's, not the worker's: no reviewed_head, the base stays
cv_c_r6a() { cv_crun "$(cv_fs 2)" ".confirmations = [.confirmations[0]] | $1"
  cv_rvj "$CV_ID" '.verdict == "FAIL" and (.evidence | contains("UNCONFIRMED F2"))' && cv_j "$CV_ID" '.verify_rounds[-1] | .mode == "confirm" and (has("reviewed_head") | not)'; }
cv_c_r6n() { cv_c_r6a '.verdicts |= map(select(.gate != "review"))'; }
cv_c_r6s() { cv_c_r6a '.verdicts |= map(if .gate == "review" then .verdict = "SKIPPED" else . end)'; }
# R6 (b): a full round whose worker gave no review verdict — the synthesized FAIL records no reviewed_head
cv_c_r6b() { cv_id CV-Y; cv_wt "$CV_ID" >/dev/null; cv_entry "$CV_ID" '.verdicts = []'; cv_fso '.verdicts |= map(select(.gate != "review"))'
  cv_sl verify "$CV_ID" >/dev/null 2>&1
  cv_rvj "$CV_ID" '.verdict == "FAIL" and .evidence == "no review verdict was reported" and .findings == []' && cv_j "$CV_ID" '.verify_rounds[-1] | .mode == "full" and (has("reviewed_head") | not)'; }
for cv_c in cv_c_r6n cv_c_r6s cv_c_r6b; do "$cv_c" || { bad "R6 $cv_c: no review verdict of the worker's own → no reviewed_head (confirm-verify/FR-010 D7) — got: $(cv_rv "$CV_ID" | head -c 200) / $(jq -c '.verify_rounds[-1]' "$cv_ld/$CV_ID.json")"; x_fail=1; }; done
cv_try session-launch-confirm.sh '/<<<"\$SO" >\/dev\/null 2>&1 || VSYNTH=1$/d' "R6 the worker's own review verdict no longer read before the guard, yet no reviewed_head (confirm-verify/D7 confirm-verify/FR-010)" cv_c_r6n
cv_try session-launch-confirm.sh '/<<<"\$SO" >\/dev\/null 2>&1 || VSYNTH=1$/d' "R6 a SKIPPED review read as the worker's, yet no reviewed_head (confirm-verify/D7 confirm-verify/FR-010)" cv_c_r6s
cv_try session-launch-confirm.sh 's/ && \[ "\$VSYNTH" = 0 \]//' "R6 the VSYNTH check dropped, yet the synthesized FAIL recorded no reviewed_head (confirm-verify/D7)" cv_c_r6b
# R8: the worker's review FAIL with findings [] and findings_total 3 → refused, blocked on verdict naming the count, no rework
cv_c_r8() { cv_id CV-Z; cv_wt "$CV_ID" >/dev/null; cv_entry "$CV_ID" '.verdicts = []'
  cv_fso '.verdicts[1] = {gate: "review", verdict: "FAIL", evidence: "BLOCKING 3"} | .findings = [] | .findings_total = 3'; cv_sl verify "$CV_ID" >/dev/null 2>&1
  cv_rvj "$CV_ID" '.verdict == "FAIL" and has("findings") == false' && cv_j "$CV_ID" '.blocked_on.kind == "verdict" and (.reworks // []) == []' \
    && grep -qF '3 blockers reported, none with a reproduction' "$(jq -r '.blocked_on.question_path // "/nonexistent"' "$cv_ld/$CV_ID.json")"; }
cv_c_r8 || { bad "R8: a review FAIL of 3 blockers with findings [] blocks on verdict naming '3 blockers reported, none with a reproduction', no rework (confirm-verify/FR-003) — got: $(jq -c '{blocked_on, reworks}' "$cv_ld/$CV_ID.json")"; x_fail=1; }
cv_try ledger-verify-mode.sh '/none with a reproduction/s/|| die/|| true/' "R8 [] beside a positive total accepted, yet the round blocked (confirm-verify/FR-003)" cv_c_r8
# R9 (a): the same exit with another output is no identical output — FIXED stands
cv_c_r9() { cv_crun '[{"id": "F1", "where": "r.sh:2", "recipe": "bash t.sh cnt", "exit": "0", "output": "count: 0"}]' '.confirmations[0] += {exit: "0", output: "count: 3"}'
  cv_j "$CV_ID" '.phase == "pr" and ([.verdicts[] | select(.gate == "review")][-1].verdict == "PASS")'; }
cv_c_r9 || { bad "R9: recorded exit 0 'count: 0', confirmed exit 0 'count: 3' FIXED → not STILL_REPRODUCES, the round passes (confirm-verify/FR-010) — got: $(cv_rv "$CV_ID" | head -c 300)"; x_fail=1; }
cv_try session-launch-confirm.sh 's/(\$c.exit | vm_exit) == (\$x.exit | vm_exit) and/($c.exit | vm_exit) == ($x.exit | vm_exit) or/' "R9 the identical-output floor's 'and' made 'or', yet the same exit with another output passed (confirm-verify/FR-010)" cv_c_r9
[ "$x_fail" -eq 0 ] && ok "review round 2 through the launcher: the findings file (<id>.findings) is never *.json — list parses while it exists, accepted or refused; a confirm round with no review verdict of the worker's own (none, SKIPPED) and a guard finding records no reviewed_head, nor does a synthesized FAIL; [] beside 3 blockers blocks on verdict naming them; the same exit with another output is FIXED; each mutant caught (confirm-verify/FR-002 confirm-verify/FR-003 confirm-verify/FR-010)"

# --- review round 3: G1 replace refs, G2 a confirmation that never ran, G3 "no output" respelled, G4 the refusal's names,
# G5 the scan's severity, G6 one recipe confirmed twice, G7 BLOCKING <n> beyond the findings ------------------------------
head_ "Confirm-verify: review round 3 through the launcher — replace refs, exit \"-\", respelled outputs, the refusal's names, the scan severity, a double confirmation, BLOCKING <n> (confirm-verify FR-003 FR-004 FR-007 FR-008 FR-010)"
x_fail=0; cv_cfg '{}'
cv_c_g1() { # G1: `git replace <reviewed head> <HEAD>` in the item's worktree — the confirm diff still lists src/fix.sh
  local p rc=0; cv_id CV-RP; cv_cfx "$CV_ID" "$(cv_fs 1)"; p="$cv_w/.claude/worktrees/$CV_ID"
  git -C "$p" replace "$cv_a" "$cv_b" || return 1
  cv_o="$(cv_sl verify "$CV_ID" --dry-run 2>&1)"
  grep -qF "verify $CV_ID: confirm — rework since $cv_a — 1 reproductions, 1 changed files" <<<"$cv_o" && grep -qxF src/fix.sh <<<"$cv_o" || rc=1
  git -C "$p" replace -d "$cv_a" >/dev/null 2>&1; return "$rc"
}
cv_c_g1 || { bad "G1: a replace ref (reviewed head → HEAD) in the worktree leaves the changed-file list intact: 1 changed file, src/fix.sh (confirm-verify/FR-007) — got: $(grep -F "verify $CV_ID" <<<"$cv_o" | head -c 300)"; x_fail=1; }
cv_try session-launch-confirm.sh 's/GIT_NO_REPLACE_OBJECTS=1 //g' "G1 replace refs honoured, yet the replaced base still listed src/fix.sh (confirm-verify/FR-007)" cv_c_g1
cv_c_g2() { cv_crun "$(cv_fs 2)" '.confirmations[1] += {exit: "-"}'; cv_rvj "$CV_ID" '.verdict == "FAIL" and (.evidence | contains("UNCONFIRMED F2 (bash t.sh 2)"))'; }
cv_c_g2 || { bad "G2: a FIXED confirmation with exit \"-\" (never run) is no confirmation → UNCONFIRMED F2 (confirm-verify/FR-010) — got: $(cv_rv "$CV_ID" | head -c 300)"; x_fail=1; }
cv_try session-launch-confirm.sh 's/ | select(.exit | vm_exit | test("^\[0-9\]+\$"))//' "G2 a confirmation's exit - accepted, yet F2 was UNCONFIRMED (confirm-verify/FR-010)" cv_c_g2
cv_c_g3() { # G3: $1 the confirmed exit, $2 the confirmed output (FIXED) against the recorded exit "1", output "(no output)"
  cv_crun '[{"id": "F1", "where": "a.sh:1", "recipe": "bash t.sh none", "exit": "1", "output": "(no output)"}]' \
    ".confirmations[0] += {exit: $(jq -nc --arg v "$1" '$v'), output: $(jq -nc --arg v "$2" '$v')}"
  cv_rvj "$CV_ID" '.verdict == "FAIL" and (.evidence | contains("STILL_REPRODUCES (identical output) F1 (bash t.sh none)"))'
}
cv_c_g3e() { cv_c_g3 1 ''; }; cv_c_g3w() { cv_c_g3 1 '   '; }; cv_c_g3z() { cv_c_g3 01 '(no output)'; }; cv_c_g3x() { cv_c_g3 'Exit: 1' '(no output)'; }
for cv_c in cv_c_g3e cv_c_g3w cv_c_g3z cv_c_g3x; do "$cv_c" || { bad "G3 $cv_c: a respelled 'no output' or exit is the identical output → STILL_REPRODUCES (confirm-verify/FR-010) — got: $(cv_rv "$CV_ID" | head -c 300)"; x_fail=1; }; done
cv_try session-launch-confirm.sh 's/ | (if \. == "" then "(no output)" else \. end)//' "G3 an empty output not read as (no output), yet it compared identical (confirm-verify/FR-010)" cv_c_g3e
cv_try session-launch-confirm.sh 's/ | (if \. == "" then "(no output)" else \. end)//' "G3 a whitespace output not read as (no output), yet it compared identical (confirm-verify/FR-010)" cv_c_g3w
cv_try session-launch-confirm.sh 's/^def vm_exit: .*$/def vm_exit: tostring;'"'"'/' "G3 vm_exit reduced to tostring, yet exit 01 compared identical (confirm-verify/FR-010)" cv_c_g3z
cv_try session-launch-confirm.sh 's/^def vm_exit: .*$/def vm_exit: tostring;'"'"'/' "G3 vm_exit reduced to tostring, yet exit 'Exit: 1' compared identical (confirm-verify/FR-010)" cv_c_g3x
cv_c_g4() { # G4: the refusal question names each item the ledger refuses — exit "-", "exit: 1", a blank recipe, a blank output
  cv_id CV-R; cv_wt "$CV_ID" >/dev/null; cv_entry "$CV_ID" '.verdicts = []'
  cv_fso '.verdicts[1] = {gate: "review", verdict: "FAIL", evidence: "BLOCKING 5"} | .findings = [{id: "F0", where: "a.sh:1", recipe: "r0", exit: "1", output: "o"},
    {id: "F1", where: "d.sh:1", recipe: "r1", exit: "-", output: "o"}, {id: "F2", where: "e.sh:2", recipe: "r2", exit: "exit: 1", output: "o"},
    {id: "F3", where: "w.sh:3", recipe: "  ", exit: "1", output: "o"}, {id: "F4", where: "o.sh:4", recipe: "r4", exit: "1", output: " \n "}] | .findings_total = 5'
  cv_sl verify "$CV_ID" >/dev/null 2>&1; cv_q="$(cat "$(jq -r '.blocked_on.question_path // "/nonexistent"' "$cv_ld/$CV_ID.json")" 2>/dev/null)"
  cv_j "$CV_ID" '.blocked_on.kind == "verdict"' && grep -qF 'F1 at d.sh:1, F2 at e.sh:2, F3 at w.sh:3, F4 at o.sh:4' <<<"$cv_q" && ! grep -qF 'F0 at' <<<"$cv_q"
}
cv_c_g4 || { bad "G4: the refusal question names F1..F4 (exit -, exit: 1, blank recipe, blank output), never F0 (confirm-verify/FR-003) — got: $(head -c 400 <<<"${cv_q:-}")"; x_fail=1; }
cv_try session-launch-confirm.sh 's#('"'"'"\$VM_ITEM_BAD_JQ"'"'"')#(.[] | select(type != "object" or ([.recipe, .exit, .output] | any(type != "string" or . == ""))))#' \
  "G4 the refusal names only empty fields again, yet F1..F4 were named (confirm-verify/FR-003)" cv_c_g4
cv_c_g5() { # G5 (D9): the worker's scan PASS with severity high → the launcher's scan row carries it; the next verify is full for it
  cv_id CV-SV; cv_wt "$CV_ID" >/dev/null; cv_entry "$CV_ID" '.verdicts = []'; cv_fso '.verdicts[3] += {severity: "high"}'; cv_sl verify "$CV_ID" >/dev/null 2>&1
  cv_j "$CV_ID" '[.verdicts[] | select(.gate == "scan")][-1] | .verdict == "PASS" and .severity == "high" and .via == "launcher"' && [ "$(cv_vm "$CV_ID")" = 'full last scan PASS high' ]
}
cv_c_g5 || { bad "G5: a scan PASS of severity high is stored with it (via launcher) and the next verify is 'full last scan PASS high' (confirm-verify/FR-004) — got: $(jq -c '[.verdicts[] | select(.gate == "scan")]' "$cv_ld/$CV_ID.json") / $(cv_vm "$CV_ID")"; x_fail=1; }
cv_try session-launch-confirm.sh 's/ \${s:+--severity "\$s"}//' "G5 the scan severity not passed through, yet the row carried high (confirm-verify/FR-004)" cv_c_g5
cv_c_g6() { cv_crun "$(cv_fs 1)" '.confirmations += [.confirmations[0] + {status: "STILL_REPRODUCES", exit: "1", output: "still"}]'
  cv_rvj "$CV_ID" '.verdict == "FAIL" and (.evidence | contains("STILL_REPRODUCES F1 (confirmed twice) (bash t.sh 1)"))'; }
cv_c_g6f() { cv_crun "$(cv_fs 1)" '.confirmations += .confirmations'; cv_rvj "$CV_ID" '.verdict == "FAIL" and (.evidence | contains("UNCONFIRMED F1 (confirmed twice) (bash t.sh 1)"))'; }
for cv_c in cv_c_g6 cv_c_g6f; do "$cv_c" || { bad "G6 $cv_c: two confirmations of one recipe_sha never read clean (confirm-verify/FR-010) — got: $(cv_rv "$CV_ID" | head -c 300)"; x_fail=1; }; done
cv_try session-launch-confirm.sh 's/if (\$all | length) > 1 then/if false then/' "G6 the first confirmation decided alone, yet FIXED then STILL_REPRODUCES failed (confirm-verify/FR-010)" cv_c_g6
cv_try session-launch-confirm.sh 's/if (\$all | length) > 1 then/if false then/' "G6 the first confirmation decided alone, yet FIXED twice failed (confirm-verify/FR-010)" cv_c_g6f
cv_c_g7() { # G7: evidence BLOCKING 3, two findings, no findings_total → stored total 3; after the rework the next verify is full
  cv_id CV-BT; cv_wt "$CV_ID" >/dev/null; cv_entry "$CV_ID" '.verdicts = []'
  cv_fso '.verdicts[1] = {gate: "review", verdict: "FAIL", evidence: "BLOCKING 3: F1, F2, F3"} | .findings = $f | del(.findings_total)' --argjson f "$(cv_fs 2)"
  cv_sl verify "$CV_ID" >/dev/null 2>&1; cv_rvj "$CV_ID" '.verdict == "FAIL" and (.findings | length) == 2 and .findings_total == 3' || return 1
  cv_add "$CV_ID" src/fix.sh >/dev/null; cv_ires; cv_sl implement "$CV_ID" >/dev/null 2>&1
  [ "$(cv_vm "$CV_ID")" = 'full blockers beyond the recorded reproductions' ]
}
cv_c_g7 || { bad "G7: BLOCKING 3 with two findings and no findings_total stores total 3; the next verify is 'full blockers beyond the recorded reproductions' (confirm-verify/FR-004) — got: $(cv_rv "$CV_ID" | head -c 300) / $(cv_vm "$CV_ID")"; x_fail=1; }
cv_try session-launch-confirm.sh 's/(\$e | capture(/(empty | capture(/' "G7 the evidence's BLOCKING <n> ignored, yet the total was 3 (confirm-verify/FR-004)" cv_c_g7
[ "$x_fail" -eq 0 ] && ok "review round 3 through the launcher: a replace ref in the worktree leaves the changed-file list; a FIXED exit \"-\" is UNCONFIRMED; an empty, whitespace, 01 or 'Exit: 1' respelling of the recorded run is identical output; the refusal names every item the ledger refuses; a scan PASS high is stored and makes the next verify full; one recipe confirmed twice fails; BLOCKING 3 beside two findings stores total 3 and the next verify is full; each mutant caught (confirm-verify/FR-003 confirm-verify/FR-004 confirm-verify/FR-007 confirm-verify/FR-010)"

# --- rework round 1: a mismatched full round keeps the full review owed; a gitlink under diff.ignoreSubmodules; the
# "cannot read / compute" full arms ----------------------------------------------------------------------------------------
head_ "Confirm-verify: rework round 1 — a mode mismatch stores no blocker, a changed gitlink is listed, each unreadable-worktree arm is full (confirm-verify FR-004 FR-007 FR-011 D4 D7)"
x_fail=0; cv_cfg '{}'
cv_c_mm() { # a scan FAIL forces full; the worker reports confirm with a finding → review FAIL [] total 0; after the rework, full again
  cv_id CV-MM; cv_cfx "$CV_ID" "$(cv_fs 1)" '.verdicts += [{gate: "scan", verdict: "FAIL", by: "v-1", at: "2026-12-02T00:00:02Z", evidence: "S", via: "launcher"}]'
  [ "$(cv_vm "$CV_ID")" = 'full last scan FAIL' ] || return 1
  cv_fso '.mode = "confirm" | .verdicts[1] = {gate: "review", verdict: "FAIL", evidence: "BLOCKING 1: F1"} | .findings = $f | .findings_total = 1' --argjson f "$(cv_fs 1)"
  cv_sl verify "$CV_ID" >/dev/null 2>&1
  cv_rvj "$CV_ID" '.verdict == "FAIL" and (.evidence | contains("launched full, reported confirm")) and .findings == [] and .findings_total == 0' \
    && cv_j "$CV_ID" '.phase == "implement" and (.verify_rounds[-1] | .mode == "full" and (has("reviewed_head") | not))' || return 1
  cv_add "$CV_ID" src/more.sh >/dev/null; cv_ires; cv_sl implement "$CV_ID" >/dev/null 2>&1
  [ "$(cv_vm "$CV_ID")" = 'full review FAIL recorded no reproduction' ]
}
cv_c_mm || { bad "a full round (scan FAIL) whose worker reported confirm with a finding stores review FAIL [] total 0, and the next verify is 'full review FAIL recorded no reproduction' (confirm-verify/FR-011 confirm-verify/FR-004 D4) — got: $(cv_rv "$CV_ID" | head -c 300) / $(cv_vm "$CV_ID")"; x_fail=1; }
cv_try session-launch-confirm.sh '/if \[ "\$mismatch" = 1 \]; then .* synth; return 0; fi$/d' "rework 1 a mismatch kept the worker's findings, yet the next verify was full (confirm-verify/FR-011 D4)" cv_c_mm
cv_c_sub() { # a gitlink committed past the reviewed head, diff.ignoreSubmodules all in the repository's config → still listed
  local p rc=0; cv_id CV-SM; cv_cfx "$CV_ID" "$(cv_fs 1)"; p="$cv_w/.claude/worktrees/$CV_ID"
  cv_g "$p" update-index --add --cacheinfo "160000,$cv_a,sub" && cv_g "$p" commit -q -m sub >/dev/null 2>&1 || return 1
  git -C "$p" config diff.ignoreSubmodules all
  cv_o="$(cv_sl verify "$CV_ID" --dry-run 2>&1)"
  grep -qF "verify $CV_ID: confirm — rework since $cv_a — 1 reproductions, 2 changed files" <<<"$cv_o" && grep -qxF sub <<<"$cv_o" || rc=1
  git -C "$p" config --unset diff.ignoreSubmodules; return "$rc"
}
cv_c_sub || { bad "a changed gitlink under diff.ignoreSubmodules all is in the confirm round's changed files: 2 changed files, sub listed (confirm-verify/FR-007 D7) — got: $(grep -F "verify $CV_ID" <<<"$cv_o" | head -c 300)"; x_fail=1; }
cv_try session-launch-confirm.sh 's/ --ignore-submodules=none//' "rework 1 the diff honours diff.ignoreSubmodules, yet the gitlink was listed (confirm-verify/FR-007 D7)" cv_c_sub
cv_c_arm() { # $1 the git call to fail (" <words> " in its arguments) or "" , $2 lane mode, $3 the worktree → verify_mode_compute's mode line,
  # the launcher's confirm functions sourced alone over a ledger that answers "confirm <A>"
  ( HERE="${CV_HK:-$REPO/hooks}"; die() { echo "DIE $*"; exit 1; }
    # shellcheck source=hooks/session-launch-confirm.sh
    . "$HERE/session-launch-confirm.sh"
    cv_fl() { echo "confirm $cv_a"; }; vm_repros() { return 1; }   # no ledger here: the harness stops at the reproductions
    git() { if [ -n "$CV_GFAIL" ]; then case " $* " in *" $CV_GFAIL "*) return 128 ;; esac; fi; command git "$@"; }
    # shellcheck disable=SC2034  # the sourced launcher functions read them
    CV_GFAIL="$1" LEDGER=cv_fl ID=CV-ARM E='{}' LANE_MODE="$2" WORKTREE="$3"; verify_mode_compute; echo "$VMODE — $VREASON" )
}
cv_id CV-AR; cv_cfx "$CV_ID" "$(cv_fs 1)"; cv_ap="$cv_w/.claude/worktrees/$CV_ID"; ln -sfn "$cv_ap" "$cv_t/wt-link"
cv_arm_cases=("|1|$cv_t/wt-link|full — the worktree's git pointer is not usable|the worktree.s git pointer is not usable"
  "rev-parse HEAD|0|$cv_ap|full — cannot read HEAD in $cv_ap|cannot read HEAD in"
  "--absolute-git-dir|0|$cv_ap|full — cannot read the git dir of $cv_ap|cannot read the git dir of"
  "diff|0|$cv_ap|full — cannot compute the diff $cv_a..$cv_b|cannot compute the diff")
cv_arm_ok() { local f l w x; IFS='|' read -r f l w x _ <<<"$1"; [ "$(cv_c_arm "$f" "$l" "$w")" = "$x" ]; }
[ "$(cv_c_arm "" 0 "$cv_ap")" = "DIE session-launch verify CV-ARM: cannot read the recorded reproductions (verdicts[].findings)" ] \
  || { bad "the arm harness passes every git step with no git call failing, up to the reproductions it has no ledger for (confirm-verify/FR-004) — got: $(cv_c_arm "" 0 "$cv_ap")"; x_fail=1; }
for cv_k in "${cv_arm_cases[@]}"; do
  cv_arm_ok "$cv_k" || { bad "a failing '${cv_k%%|*}' in the item's worktree makes the round full naming it (confirm-verify/FR-004 SC-006) — got: $(IFS='|' read -r f l w _ <<<"$cv_k"; cv_c_arm "$f" "$l" "$w")"; x_fail=1; }
  cv_try session-launch-confirm.sh "/${cv_k##*|}/s/|| { vm_full \"[^\"]*\"; return 0; }/|| true/" "rework 1 the '${cv_k##*|}' arm turned off, yet the round was full naming it (confirm-verify/FR-004 SC-006)" cv_arm_ok "$cv_k"
done
rm -f "$cv_t/wt-link"
[ "$x_fail" -eq 0 ] && ok "rework round 1: a full round whose worker reported confirm stores review FAIL [] (total 0) and the next verify is full again; a gitlink under diff.ignoreSubmodules all is listed; an unusable worktree pointer (lane), an unreadable HEAD or git dir and an uncomputable diff each make the round full naming it; each mutant caught (confirm-verify/FR-004 confirm-verify/FR-007 confirm-verify/FR-011)"

. "$REPO/tests/smoke-confirm-verify-rework2.sh"   # rework round 2, over this fixture (this file sits near the 500-code-line limit)
. "$REPO/tests/smoke-confirm-verify-rework3.sh"   # rework round 3, the same way

# --- cleanup: part 18c's fixture and this part's, their ledgers, run folders, the lane records ---------------------------
rm -f "$HOME"/.cache/hefesto/sessions/sid-cv-*-0001.json
rm -rf -- "${XDG_CACHE_HOME:-$HOME/.cache}/hefesto/runs/$(printf '%s' "$cv_ld" | cksum | cut -d' ' -f1)" "${cv_ld:?}" "${cv_xld:?}" "${cv_t:?}"
unset -f cv cvl cvn cvw cvs cv_lane cvlb cvlo cv_sl cv_vm cv_mut cv_mkmut cv_mut_add cv_unmut cv_case cv_vmmut cv_vmis cv_step cv_want cv_ff cv_entry cv_wt \
  cv_id cv_sha cv_add cv_fs cv_fso cv_cso cv_ires cv_cfx cv_rv cv_rvj cv_try cv_crun cv_c_still cv_c_ident cv_c_missing cv_c_clean cv_c_m10a cv_c_m10b \
  cv_c_rev cv_c_err cv_c_broken cv_c_refused cv_c_busy cv_c_anc cv_c_ext cv_c_t1 cv_c_t1b cv_lp cv_lf cv_c_lclean cv_c_lmis cv_fbig cv_bud \
  cv_fx cv_f1s cv_f1r cv_f1n cv_try1 cv_gd cv_c_files cv_fo cv_c_many cv_c_33 cv_c_bfull cv_c_long cv_c_151 cv_c_cut cv_c_121 \
  cv_r2m cv_r4 cv_r4a cv_r4b cv_r4c cv_r4d cv_r7 cv_wrap cv_c_r3 cv_c_r6a cv_c_r6n cv_c_r6s cv_c_r6b cv_c_r8 cv_c_r9 \
  cv_c_g1 cv_c_g2 cv_c_g3 cv_c_g3e cv_c_g3w cv_c_g3z cv_c_g3x cv_c_g4 cv_c_g5 cv_c_g6 cv_c_g6f cv_c_g7 \
  cv_c_chain cv_c_chain_s cv_c_mm cv_c_sub cv_c_arm cv_arm_ok
