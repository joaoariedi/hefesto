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
cv_add() { # cv_add <id> <path> → the path committed in the item's worktree; prints the new head
  local p="$cv_w/.claude/worktrees/$1"; mkdir -p "$(dirname "$p/$2")" && printf '%s\n' "$2" > "$p/$2"
  cv_g "$p" add -A >/dev/null 2>&1 && cv_g "$p" commit -q -m "add $2" >/dev/null 2>&1; git -C "$p" rev-parse HEAD
}
cv_fs() { jq -nc --argjson n "$1" '[range($n) | {id: "F\(. + 1)", where: "f\(. + 1).sh:1", recipe: "bash t.sh \(. + 1)", exit: "1", output: "OUT-\(. + 1)"}]'; }
CV_PASS='[{gate: "verify", verdict: "PASS"}, {gate: "review", verdict: "PASS", evidence: "APPROVE"}, {gate: "quality", verdict: "PASS"}, {gate: "scan", verdict: "PASS"}]'
cv_fso() { cv_res "$(jq -nc "{summary: \"V\", mode: \"full\", verdicts: $CV_PASS}" | jq -c "${@:2}" "${1:-.}")"; }   # cv_fso [filter [args]] → a full outcome
cv_cso() { # cv_cso <findings JSON> [filter] → a confirm outcome: every gate PASS, each recipe FIXED, src/fix.sh reviewed
  local c="[]" r
  while IFS= read -r r; do [ -z "$r" ] || c="$(jq -c --arg s "$(cv_sha "$r")" '. + [{recipe_sha: $s, status: "FIXED", exit: "0", output: "fixed"}]' <<<"$c")"; done < <(jq -r '.[].recipe' <<<"$1")
  cv_res "$(jq -nc --argjson c "$c" "{summary: \"V\", mode: \"confirm\", verdicts: $CV_PASS, confirmations: \$c, reviewed: [\"src/fix.sh\"]}" | jq -c "${2:-.}")"
}
cv_ires() { cv_res "$(jq -nc --arg u "$cv_url" '{summary: "fixed", route: "full", outcome: "pr", pr_url: $u, blocked_on: null, spec_dir: null}')"; }
cv_cfx() { # cv_cfx <id> <findings JSON> [filter] → confirm-ready: a full round reviewed at A, its review FAIL with <findings>, the
  # rework consumed; the worktree then gains src/fix.sh at B (cv_a, cv_b)
  cv_a="$(cv_wt "$1")"; cv_b="$(cv_add "$1" src/fix.sh)"
  jq -n --arg id "$1" --arg u "$cv_url" --arg wt "$cv_w/.claude/worktrees/$1" --arg a "$cv_a" --argjson f "$2" '{id: $id, item_kind: "feature",
    phase: "verify", owner: null, route: "full", pr: {url: $u, number: 7}, prs: [{url: $u, number: 7}], branch: "b-\($id)", worktree: $wt, runs: [],
    attempts: 0, blocked_on: null, updated: "2026-12-01T00:00:00Z",
    verify_rounds: [{mode: "full", reason: "first verify since the last reopen", at: "2026-12-02T00:00:01Z", base: null, reviewed_head: $a}],
    verdicts: [{gate: "review", verdict: "FAIL", by: "v-1", at: "2026-12-02T00:00:02Z", evidence: "E", findings: $f, findings_total: ($f | length)}],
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
cv_c_err() { cv_crun "$(cv_fs 1)" '.confirmations = "x"'; cv_rvj "$CV_ID" '.verdict == "FAIL" and (.evidence | startswith("confirm guard error: "))'; }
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
cv_cfg '{}'; cv_id CV-N; cv_cfx "$CV_ID" '[]' '.verdicts = [{gate: "review", verdict: "PASS", by: "v-1", at: "2026-12-02T00:00:02Z"}, {gate: "quality", verdict: "FAIL", by: "v-1", at: "2026-12-02T00:00:02Z", evidence: "Q"}]'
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
  cv_id CV-B; cv_cfx "$CV_ID" "$(cv_fbig 12 0)" ".verdicts += [{gate: \"review\", verdict: \"FAIL\", by: \"v-2\", at: \"2026-12-02T00:00:04Z\", evidence: \"E\", findings: $(cv_fbig "$1" 100), findings_total: $1},
    {gate: \"review\", verdict: \"FAIL\", by: \"v-3\", at: \"2026-12-02T00:00:05Z\", evidence: \"E\", findings: $(cv_fbig "$1" 200), findings_total: $1}]"
  cv_sl verify "$CV_ID" --dry-run 2>&1 | grep -F "verify $CV_ID: "
}
cv_o="$(cv_bud 6)"; grep -qF ': confirm — rework since' <<<"$cv_o" && grep -qF '24 reproductions' <<<"$cv_o" || { bad "24 recorded reproductions (≈ 47 KB) fit the confirm budget (confirm-verify/FR-007) — got: $cv_o"; x_fail=1; }
cv_o="$(cv_bud 7)"; grep -qF ': full — the reproductions exceed the confirm budget (48 KB)' <<<"$cv_o" || { bad "26 recorded reproductions (> 48 KB) launch full naming the budget (confirm-verify/FR-007) — got: $cv_o"; x_fail=1; }
cv_id CV-P; cv_cfx "$CV_ID" "$(cv_fs 1)"; cv_dd="$(head -c 240 /dev/zero | tr '\0' d)"; cv_dp="$cv_dd/$cv_dd/$cv_dd/$cv_dd"; cv_p="$cv_w/.claude/worktrees/$CV_ID"
mkdir -p "$cv_p/$cv_dp" && for cv_i in $(seq 110); do printf '%s\n' "$cv_i" > "$cv_p/$cv_dp/f$cv_i"; done; cv_g "$cv_p" add -A >/dev/null 2>&1; cv_g "$cv_p" commit -q -m long >/dev/null 2>&1
cv_o="$(cv_sl verify "$CV_ID" --dry-run 2>&1)"
grep -qF "verify $CV_ID: full — the confirm prompt is over 100 KB" <<<"$cv_o" && grep -qF '(code mode)' <<<"$cv_o" && ! grep -qF 'confirm-data-begin' <<<"$cv_o" \
  || { bad "a confirm prompt over 100 KB (111 long changed paths) launches full with the full prompt (confirm-verify/FR-007) — got: $(grep -F "verify $CV_ID" <<<"$cv_o" | head -c 300)"; x_fail=1; }
[ "$x_fail" -eq 0 ] && ok "a lane's clean confirm --finish passes, verified in the lane, no .guard.* left; a changed-file list unlike the prepared one dies before any write; an unwritable temp folder is 'confirm guard error'; a ≈ 90 KB verify outcome is accepted, a 33 KB implement one refused; 24 reproductions over three rounds confirm, 26 go full, a > 100 KB prompt goes full; M33 M40 caught (confirm-verify/FR-001 confirm-verify/FR-005 confirm-verify/FR-007 confirm-verify/FR-010)"

# --- cleanup: part 18c's fixture and this part's, their ledgers, run folders, the lane records ---------------------------
rm -f "$HOME"/.cache/hefesto/sessions/sid-cv-*-0001.json
rm -rf -- "${XDG_CACHE_HOME:-$HOME/.cache}/hefesto/runs/$(printf '%s' "$cv_ld" | cksum | cut -d' ' -f1)" "${cv_ld:?}" "${cv_xld:?}" "${cv_t:?}"
unset -f cv cvl cvn cvw cvs cv_lane cvlb cvlo cv_sl cv_vm cv_mut cv_mkmut cv_mut_add cv_unmut cv_case cv_vmmut cv_vmis cv_step cv_want cv_ff cv_entry cv_wt \
  cv_id cv_sha cv_add cv_fs cv_fso cv_cso cv_ires cv_cfx cv_rv cv_rvj cv_try cv_crun cv_c_still cv_c_ident cv_c_missing cv_c_clean cv_c_m10a cv_c_m10b \
  cv_c_rev cv_c_err cv_c_broken cv_c_refused cv_c_busy cv_c_anc cv_c_ext cv_c_t1 cv_c_t1b cv_lp cv_lf cv_c_lclean cv_c_lmis cv_fbig cv_bud
