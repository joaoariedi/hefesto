# shellcheck shell=bash
# shellcheck disable=SC2016,SC2034  # jq programs and sed scripts single-quoted on purpose; CV_HK is read by part 18d's mutants
#
# confirm-verify (HEF-76) smoke checks, part 18c — the first verify of an item is a full review that records each review
# blocker's reproduction; the verify after a rework is a confirm round. The ledger level comes first (T004–T010, T016's
# ledger part, T019): `ledger.sh verify-mode` (the FR-004 rule, every clause in its order), orchestrate.verify_mode,
# `verdict --findings*|--severity`, `record --verify-mode|--reviewed-head`, `rework --full`, the brief's reproductions.
#
# SOURCED by tests/smoke.sh after part 18b, never run on its own. Self-contained (smoke-rework.sh's model): a fixture repo
# with a bare origin, a named fake gh (FakeGh) and fake claude printing $cv_t/result.json, lane session records, the real
# ledger.sh, runners for the launcher / a person / a worker / a session / a lane, and cv_mut: a scratch copy of the hooks
# folder with one file mutated by sed, cmp -s proving it applied. Order-dependent cases carry explicit, distinct `at`.

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] || ! declare -F ok bad head_ sld >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-confirm-verify.sh: source it from tests/smoke.sh (needs REPO, SMOKE_HOME as HOME, ok, bad, head_, sld)"
  else echo "tests/smoke-confirm-verify.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

head_ "Confirm-verify: ledger.sh verify-mode — one rule, the first full reason winning in the FR-004 order (confirm-verify FR-004 FR-006)"

# --- the fixture (the launcher-level cases below the marker reuse every helper) ---------------------------------------
cv_t="$(cd "$(mktemp -d)" && pwd -P)"; cv_w="$cv_t/w"; cv_url="https://github.com/acme/app/pull/7"
cv_h1="1111111111111111111111111111111111111111"; cv_h2="2222222222222222222222222222222222222222"
cv_g() { git -C "$1" -c user.email=t@t -c user.name=t "${@:2}"; }
git init -q --bare -b main "$cv_t/origin.git" && git init -q -b main "$cv_w" && cv_g "$cv_w" commit -q --allow-empty -m init \
  && git -C "$cv_w" remote add origin "$cv_t/origin.git" && git -C "$cv_w" push -q origin main 2>/dev/null
mkdir -p "$cv_t/bin" "$cv_t/cfg" "$cv_w/.claude" "$HOME/.cache/hefesto/sessions"
cat > "$cv_t/bin/gh" <<'EOF'
#!/bin/bash
case "$1 $2" in "auth status") exit 0 ;; *) echo "FakeGh: unexpected gh $*" >&2; exit 1 ;; esac
EOF
cat > "$cv_t/bin/claude" <<EOF
#!/bin/bash
printf '%s\n' "\$*" >> "$cv_t/claude.log"
cat "$cv_t/result.json"
EOF
chmod +x "$cv_t/bin/gh" "$cv_t/bin/claude"
cv_ld="$(sld "$cv_w")"; mkdir -p "$cv_ld"
for cv_r in orchestrator build; do   # lane session records, as the session start writes them (lane-lib.sh)
  jq -nc --arg r "$cv_r" --arg x "$REPO/hooks/ledger.sh *" --arg l "$cv_ld" '{title: "repo-\($r)", role: $r, name: "repo-\($r)", lanes: true, worker: false, excluded: [$x], ledger: $l}' \
    > "$HOME/.cache/hefesto/sessions/sid-cv-$cv_r-0001.json"
done
cv_cfg() { printf '{"name":"app","orchestrate":%s}\n' "$1" > "$cv_w/.claude/project-status.json"; }   # cv_cfg <orchestrate JSON>
cv_entry() { # cv_entry <id> [jq filter; may use $h1 $h2 $u] → a verify entry on PR #7, branch b-<id>, route full, kind feature, no verdicts
  jq -n --arg id "$1" --arg u "$cv_url" --arg wt "$cv_w/.claude/worktrees/$1" '{id: $id, item_kind: "feature", phase: "verify", owner: null,
    route: "full", pr: {url: $u, number: 7}, prs: [{url: $u, number: 7}], branch: "b-\($id)", worktree: $wt, runs: [], attempts: 0,
    blocked_on: null, updated: "2026-12-01T00:00:00Z", verdicts: []}' | jq --arg h1 "$cv_h1" --arg h2 "$cv_h2" --arg u "$cv_url" "${2:-.}" > "$cv_ld/$1.json"
}
cv_wt() { # cv_wt <id> [branch] → a worktree at the launch path on a new branch (default b-<id>) with one commit; prints its head
  local p="$cv_w/.claude/worktrees/$1"
  git -C "$cv_w" worktree add -q "$p" -b "${2:-b-$1}" main >/dev/null 2>&1 && cv_g "$p" commit -q --allow-empty -m "work $1" >/dev/null 2>&1
  git -C "$p" rev-parse HEAD
}
CV_GH="$cv_t/bin/gh"
cv() { (cd "$cv_w" && HEFESTO_GH_BIN="$CV_GH" bash "${CV_LG:-$REPO/hooks/ledger.sh}" "$@"); }   # the caller's own environment
cvl() { (cd "$cv_w" && launcher env HEFESTO_GH_BIN="$CV_GH" bash "${CV_LG:-$REPO/hooks/ledger.sh}" "$@"); }   # as the verify launcher
cvn() { (cd "$cv_w" && env -u CLAUDE_CODE_SESSION_ID -u HEFESTO_LAUNCHER HEFESTO_GH_BIN="$CV_GH" bash "${CV_LG:-$REPO/hooks/ledger.sh}" "$@"); }   # a person, no lane
cvw() { (cd "$cv_w" && launcher env HEFESTO_WORKER=1 HEFESTO_GH_BIN="$CV_GH" bash "${CV_LG:-$REPO/hooks/ledger.sh}" "$@"); }   # inside a worker
cvs() { (cd "$cv_w" && env CLAUDE_CODE_SESSION_ID=sid-cv-nobody-0001 HEFESTO_LAUNCHER=1 HEFESTO_GH_BIN="$CV_GH" bash "${CV_LG:-$REPO/hooks/ledger.sh}" "$@"); }   # a session
cv_lane() { local s="$1"; shift; (cd "$cv_w" && env -u HEFESTO_LAUNCHER CLAUDE_CODE_SESSION_ID="sid-cv-$s-0001" HEFESTO_GH_BIN="$CV_GH" bash "${CV_LG:-$REPO/hooks/ledger.sh}" "$@"); }
cvlb() { cv_lane build "$@"; }; cvlo() { cv_lane orchestrator "$@"; }   # the build lane, the orchestrator lane
cv_sl() { (cd "$cv_w" && env -u CLAUDE_CODE_SESSION_ID PATH="$cv_t/bin:$PATH" HEFESTO_GH_BIN="$CV_GH" CLAUDE_CONFIG_DIR="$cv_t/cfg" bash "${CV_SL:-$REPO/hooks/session-launch.sh}" "$@"); }
cv_vm() { cvn verify-mode "$1" 2>&1; }   # cv_vm <id> → the mode line, or the refusal
cv_j() { jq -e "${@:2}" "$cv_ld/$1.json" >/dev/null 2>&1; }   # cv_j <id> [--arg …] <jq test>
cv_put() { jq "$2" "$cv_ld/$1.json" > "$cv_t/e.tmp" && mv "$cv_t/e.tmp" "$cv_ld/$1.json"; }
cv_snap() { cksum < "$cv_ld/$1.json" > "$cv_t/snap.ck"; ls -a "$cv_ld" > "$cv_t/snap.ls"; }
cv_same() { [ "$(cksum < "$cv_ld/$1.json")" = "$(cat "$cv_t/snap.ck")" ] && [ "$(ls -a "$cv_ld")" = "$(cat "$cv_t/snap.ls")" ]; }   # entry AND folder
cv_calls() { touch "$cv_t/claude.log"; wc -l < "$cv_t/claude.log" | tr -d ' '; }
cv_res() { jq -nc --argjson so "$1" '{session_id: "cv", total_cost_usd: 0, structured_output: $so}' > "$cv_t/result.json"; }   # the fake worker's outcome
cv_mkmut() { rm -rf "$cv_t/mut"; mkdir -p "$cv_t/mut"; local f; for f in "$REPO"/hooks/*; do ln -s "$f" "$cv_t/mut/$(basename "$f")"; done
  CV_LG="$cv_t/mut/ledger.sh"; CV_SL="$cv_t/mut/session-launch.sh"; CV_HK="$cv_t/mut"; }
cv_mut_add() { # cv_mut_add <hook file> <sed script>: one more file of the scratch copy mutated (0), or bad + 1
  rm -f "$cv_t/mut/$1"; sed "$2" "$REPO/hooks/$1" > "$cv_t/mut/$1"; chmod +x "$cv_t/mut/$1"
  cmp -s "$REPO/hooks/$1" "$cv_t/mut/$1" && { bad "confirm-verify mutation did not apply to $1: $2 (confirm-verify/FR-004)"; x_fail=1; return 1; }; return 0
}
cv_mut() { cv_mkmut; cv_mut_add "$@"; }   # cv_mut <hook file> <sed script> → CV_LG / CV_SL / CV_HK run the mutant
cv_unmut() { unset CV_LG CV_SL CV_HK; }
cv_survived() { bad "mutation survived: $1"; x_fail=1; }   # the label carries its confirm-verify/FR-NNN
cv_case() { # cv_case <hook file> <sub> <text> <die-line key|-> <entry filter> <runner> [args…]: refused naming <text>, the entry and the
  # ledger folder byte-identical; then the <hook file> line holding <key> with `|| die` → `|| true`: the refusal must be gone
  local hf="$1" sub="$2" tx="$3" key="$4" f="$5" r="$6" o; shift 6
  cv_entry CV-C "$f"; cv_snap CV-C
  o="$("$r" "$sub" CV-C "$@" 2>&1)" && { bad "$sub must refuse ('$tx') — got: $(head -c 300 <<<"$o") (confirm-verify/FR-002 confirm-verify/FR-005 confirm-verify/FR-013)"; x_fail=1; }
  grep -qF -- "$tx" <<<"$o" && cv_same CV-C || { bad "$sub's refusal must name '$tx', entry and ledger folder byte-identical (confirm-verify/FR-002 confirm-verify/FR-005 confirm-verify/FR-013) — got: $(head -c 300 <<<"$o")"; x_fail=1; }
  [ "$key" != - ] || return 0; cv_mut "$hf" "/$key/s/|| die/|| true/" || return 0
  grep -qF -- "$tx" <<<"$("$r" "$sub" CV-C "$@" 2>&1)" && cv_survived "the '$tx' refusal turned off in $hf, yet it still refused (confirm-verify/FR-002 confirm-verify/FR-013)"; cv_unmut
}

# --- FR-004: every clause, in order — clause k and every later one true answers clause k ------------------------------
x_fail=0
cv_ready='.verify_rounds = [{mode: "full", reason: "first verify since the last reopen", at: "2026-12-01T00:00:01Z", base: null, reviewed_head: $h1}]
  | .verdicts = [{gate: "review", verdict: "FAIL", by: "v-1", at: "2026-12-01T00:00:02Z", evidence: "EV", findings_total: 1, via: "launcher",
                  findings: [{id: "F1", where: "a.sh:12", recipe: "bash t.sh one", exit: "1", output: "FAIL-ONE"}]},
                 {gate: "scan", verdict: "PASS", by: "v-1", at: "2026-12-01T00:00:02Z", evidence: null, via: "launcher"}]
  | .reworks = [{n: 1, pr_url: $u, head_sha: null, sha256: "s", at: "2026-12-01T00:00:03Z", by: null, consumed: true, asked: [], ruling: []}]'
cv_conds=('.item_kind = "vulnerability"' '.route = "fix"' '.verdicts |= map(if .gate == "scan" then .verdict = "FAIL" else . end)'
  '.reworks[0].ruling = [{answer: "a", answer_sha256: "x", question_path: "q", question_sha256: "y"}]'
  '.reworks += [{n: 2, pr_url: $u, head_sha: null, sha256: "s", at: "2026-12-01T00:00:04Z", by: null, consumed: false, asked: [], ruling: []}]'
  '.reworks[-1] += {full: true, full_by: "Ana"}' '.verify_rounds |= map(del(.reviewed_head))' '.verify_rounds[0].at = "2026-12-01T00:00:05Z"'
  '.verdicts |= map(if .gate == "review" then .findings = [] else . end)' '.verdicts |= map(if .gate == "review" then .findings_total = 13 else . end)')
cv_why=('orchestrate.verify_mode is full' 'item kind vulnerability' 'route fix' 'last scan FAIL' 'ruled findings' 'first verify since the last reopen'
  'the owner asked (Ana)' 'no completed review since the last reopen' 'no review verdict since the last full round'
  'review FAIL recorded no reproduction' 'blockers beyond the recorded reproductions')
cv_step() { # cv_step <k 0..11> → entry CV-O with clause k's condition and every later one (clause 0 is the config's); 11 = none
  local i f="$cv_ready" s=$(( $1 > 0 ? $1 - 1 : 0 ))
  for ((i = s; i < ${#cv_conds[@]}; i++)); do f="$f | ${cv_conds[$i]}"; done
  if [ "$1" = 0 ]; then cv_cfg '{"verify_mode": "full"}'; else cv_cfg '{}'; fi; cv_entry CV-O "$f"
}
cv_want() { if [ "$1" -lt 11 ]; then printf 'full %s' "${cv_why[$1]}"; else printf 'confirm %s' "$cv_h1"; fi; }
for cv_k in 0 1 2 3 4 5 6 7 8 9 10 11; do
  cv_step "$cv_k"; cv_o="$(cv_vm CV-O)"
  [ "$cv_o" = "$(cv_want "$cv_k")" ] || { bad "verify-mode with clause $cv_k and every later one true must answer '$(cv_want "$cv_k")' (confirm-verify/FR-004) — got: $cv_o"; x_fail=1; }
done
cv_vmmut() { # cv_vmmut <k> <sed on ledger-verify-mode.sh> <label>: the step-k entry through the mutant must not answer clause k
  cv_mut ledger-verify-mode.sh "$2" || return 0; cv_step "$1"
  [ "$(cv_vm CV-O)" = "$(cv_want "$1")" ] && cv_survived "$3"; cv_unmut
}
cv_vmmut 0 's/if \$c == "full" then/if false then/' "M4 verify_mode full ignored, yet the board's full won (confirm-verify/FR-004 confirm-verify/FR-006)"
cv_vmmut 1 '/"full item kind /d' "M1 the kind clause dropped, yet a vulnerability went full for its kind (confirm-verify/FR-004)"
cv_vmmut 2 '/"full route /d' "M16 the route clause dropped, yet a fix route went full for it (confirm-verify/FR-004)"
cv_vmmut 3 '/"full last scan /d' "M2 the scan clause dropped, yet a scan FAIL went full for it (confirm-verify/FR-004)"
cv_vmmut 4 '/"full ruled findings"/d' "M15 the ruled clause dropped, yet a ruling went full for it (confirm-verify/FR-004)"
cv_vmmut 5 '/"full first verify since the last reopen"/d' "M6 the first-verify clause dropped, yet an open row went full for it (confirm-verify/FR-004)"
cv_vmmut 6 '/"full the owner asked /d' "M3 the --full clause dropped, yet the owner's row went full for it (confirm-verify/FR-004 confirm-verify/FR-013)"
cv_vmmut 7 '/"full no completed review /d' "M20 the no-completed-review clause dropped, yet no reviewed_head went full for it (confirm-verify/FR-004)"
cv_vmmut 8 '/"full no review verdict /d' "the no-review-verdict clause dropped, yet it still answered (confirm-verify/FR-004)"
cv_vmmut 9 '/"full review FAIL recorded no reproduction"/d' "M21 the no-reproduction clause dropped, yet a FAIL with [] went full for it (confirm-verify/FR-004)"
cv_vmmut 10 '/"full blockers beyond /d' "M30 the findings_total clause dropped, yet 13 blockers with 1 stored went full (confirm-verify/FR-004)"
cv_vmis() { # cv_vmis <filter over cv_ready> <want> <what>
  cv_entry CV-X "$cv_ready | $1"; local o; o="$(cv_vm CV-X)"; [ "$o" = "$2" ] || { bad "verify-mode: $3 must answer '$2' (confirm-verify/FR-004) — got: $o"; x_fail=1; }
}
cv_cfg '{}'
cv_vmis '.item_kind = "incident"' 'full item kind incident' 'an incident item'
cv_vmis '.route = null' 'full route fix' 'no route (fix)'
cv_vmis '.route = "weird"' 'full route weird' 'a route that is not light or full'
cv_vmis '.verdicts[1].severity = "high"' 'full last scan PASS high' 'a scan PASS reporting a high finding (D9)'
cv_vmis '.verdicts[1].severity = "critical"' 'full last scan PASS critical' 'a scan PASS reporting a critical finding (D9)'
cv_vmis '.verdicts[1].severity = "medium"' "confirm $cv_h1" 'a scan PASS reporting a medium finding'
cv_vmis '.verdicts = [{gate: "scan", verdict: "FAIL", by: "v-0", at: "2026-12-01T00:00:01Z", via: "launcher"}] + .verdicts' "confirm $cv_h1" 'an older scan FAIL under a later PASS (the latest scan)'
cv_vmis '.verdicts[0] |= del(.findings, .findings_total)' 'full review FAIL recorded no reproduction' 'a review FAIL written --findings-refused (D4)'
cv_vmis '.verdicts[0] = {gate: "review", verdict: "PASS", by: "v-1", at: "2026-12-01T00:00:02Z", evidence: null, via: "launcher"}
  | .verdicts += [{gate: "quality", verdict: "FAIL", by: "v-1", at: "2026-12-01T00:00:02Z", evidence: "Q"}]' "confirm $cv_h1" 'review PASS + quality FAIL (M21 converse: zero reproductions)'
cv_vmis '.verify_rounds += [{mode: "confirm", reason: "r", at: "2026-12-01T00:00:06Z", base: $h1, reviewed_head: $h2}, {mode: "confirm", reason: "r", at: "2026-12-01T00:00:09Z", base: $h2}]
  | .verdicts += [{gate: "review", verdict: "FAIL", by: "v-2", at: "2026-12-01T00:00:07Z", evidence: "E2", findings_total: 1, via: "launcher", findings: [{id: "F1", where: "b.sh:1", recipe: "bash t.sh two", exit: "1", output: "O2"}]}]
  | .reworks += [{n: 2, at: "2026-12-01T00:00:08Z", consumed: true}, {n: 3, at: "2026-12-01T00:00:10Z", consumed: true}]' "confirm $cv_h2" 'a later round whose review never ran (the base is the newest reviewed_head, D7)'
cv_vmis '.events = [{kind: "reopen", at: "2026-12-01T00:00:09Z"}]' 'full first verify since the last reopen' 'a reopen after every round'
cv_mut ledger-verify-mode.sh 's/IN("light", "full") | not)/. == "fix")/' \
  && { cv_entry CV-X "$cv_ready | .route = \"weird\""; [ "$(cv_vm CV-X)" = 'full route weird' ] && cv_survived "M16 the route test widened back to != fix, yet an unknown route went full (confirm-verify/FR-004)"; }; cv_unmut
# FR-006: absent → confirm; confirm | full accepted; anything else dies naming the value, the entry untouched
rm -f "$cv_w/.claude/project-status.json"; cv_entry CV-X "$cv_ready"; [ "$(cv_vm CV-X)" = "confirm $cv_h1" ] || { bad "no project config: verify_mode absent → confirm (confirm-verify/FR-006)"; x_fail=1; }
cv_cfg '{"verify_mode": "confirm"}'; [ "$(cv_vm CV-X)" = "confirm $cv_h1" ] || { bad "verify_mode confirm → the candidate (confirm-verify/FR-006)"; x_fail=1; }
for cv_v in '"fast"' 1 false '""' '"FULL"'; do
  cv_cfg "{\"verify_mode\": $cv_v}"; cv_snap CV-X; cv_o="$(cv_vm CV-X)" && { bad "verify-mode must refuse verify_mode $cv_v (confirm-verify/FR-006)"; x_fail=1; }
  grep -qF "orchestrate.verify_mode must be confirm or full (default confirm) — got 'bad: $cv_v'" <<<"$cv_o" && cv_same CV-X \
    || { bad "verify-mode must die naming verify_mode $cv_v, nothing written (confirm-verify/FR-006) — got: $(head -c 300 <<<"$cv_o")"; x_fail=1; }
done
cv_mut ledger-verify-mode.sh '/orchestrate.verify_mode must be confirm or full/s/|| die/|| true/' \
  && { cvn verify-mode CV-X >/dev/null 2>&1 || cv_survived "M13 the verify_mode check dropped, yet '\"FULL\"' was refused (confirm-verify/FR-006)"; }; cv_unmut
cv_cfg '{}'; cv_o="$(cv_vm CV-NOPE)" && { bad "verify-mode of a missing entry must exit non-zero, never print a default (confirm-verify/FR-004)"; x_fail=1; }
[ "$x_fail" -eq 0 ] && ok "verify-mode answers each FR-004 clause in order (verify_mode full, kind, route, scan FAIL/high/critical, ruling, first verify, --full row, no reviewed_head, no review since the full round, FAIL with no reproduction, blockers beyond the stored) and confirm <newest reviewed_head> only when none holds (review PASS + quality FAIL included); verify_mode absent/confirm/full accepted, \"fast\" 1 false \"\" \"FULL\" die naming it; M1 M2 M3 M4 M6 M13 M15 M16 M20 M21 M30 caught (confirm-verify/FR-004 confirm-verify/FR-006)"

# --- FR-002/FR-003: verdict --findings — every refusal before a write; [] accepted; stored with the verdict row -----------
head_ "Confirm-verify: verdict --findings refuses a blocker without a reproduction, nothing written; --findings-refused is the launcher's (confirm-verify FR-002 FR-003)"
x_fail=0; cv_cfg '{}'
cv_ff() { jq -n "$2" > "$cv_t/$1.json"; }   # cv_ff <name> <jq -n program> → $cv_t/<name>.json
cv_ff two '[{id: "F1", where: "a.sh:12", recipe: "bash t.sh one", exit: "1", output: "FAIL-ONE"}, {id: "F2", where: "b.sh:3", recipe: "bash t.sh two", exit: "2", output: "FAIL-TWO"}]'
cv_ff empty '[]'; cv_ff obj '{"a": 1}'; cv_ff thirteen '[range(13) | {id: "F\(. + 1)", where: "a.sh:1", recipe: "r\(.)", exit: "1", output: "o"}]'
cv_ff noout '[{id: "F1", where: "a.sh:1", recipe: "r", exit: "1", output: ""}]'; cv_ff norecipe '[{id: "F1", where: "a.sh:1", exit: "1", output: "o"}]'
cv_ff noexit '[{id: "F1", where: "a.sh:1", recipe: "r", exit: "1", output: "o"}, {id: "F2", where: "a.sh:2", recipe: "r2", exit: 2, output: "o"}]'
ln -s "$cv_t/two.json" "$cv_t/link.json"; { printf '['; head -c 70000 /dev/zero | tr '\0' ' '; printf ']'; } > "$cv_t/big.json"
cv_rf=(--gate review --verdict FAIL --by v-9)
cv_case ledger-verify-mode.sh verdict "does not exist" "does not exist" . cvl "${cv_rf[@]}" --findings "$cv_t/none.json"
cv_case ledger-verify-mode.sh verdict "is a link" "is a link" . cvl "${cv_rf[@]}" --findings "$cv_t/link.json"                       # M23 a link
cv_case ledger-verify-mode.sh verdict "is over 64 KB" "is over 64 KB" . cvl "${cv_rf[@]}" --findings "$cv_t/big.json"               # M23 > 64 KB
cv_case ledger-verify-mode.sh verdict "is not one JSON array" "is not one JSON array" . cvl "${cv_rf[@]}" --findings "$cv_t/obj.json" # M23 not an array
cv_case ledger-verify-mode.sh verdict "holds 13 findings — at most 12" "at most 12 (" . cvl "${cv_rf[@]}" --findings "$cv_t/thirteen.json"
cv_case ledger-verify-mode.sh verdict "F1 has no non-empty output" "each finding needs a non-empty" . cvl "${cv_rf[@]}" --findings "$cv_t/noout.json"
cv_case ledger-verify-mode.sh verdict "F1 has no non-empty recipe" - . cvl "${cv_rf[@]}" --findings "$cv_t/norecipe.json"
cv_case ledger-verify-mode.sh verdict "F2 has no non-empty exit" - . cvl "${cv_rf[@]}" --findings "$cv_t/noexit.json"
cv_case ledger-verify-mode.sh verdict "--findings-total must be an integer ≥ the 2 findings" "findings-total must be an integer" . cvl "${cv_rf[@]}" --findings "$cv_t/two.json" --findings-total 1
cv_case ledger-verify-mode.sh verdict "--findings-total goes with --findings" - . cvl "${cv_rf[@]}" --findings-total 3
cv_case ledger-verify-mode.sh verdict "this entry's route is 'fix'" "route is " '.route = "fix"' cvl "${cv_rf[@]}" --findings "$cv_t/two.json"   # M24
cv_case ledger-verify-mode.sh verdict "this entry's route is 'fix'" - 'del(.route)' cvl "${cv_rf[@]}" --findings "$cv_t/empty.json"
cv_case ledger-verify-mode.sh verdict "--findings goes with --gate review --verdict FAIL only" "goes with --gate review" . cvl --gate quality --verdict FAIL --by v-9 --findings "$cv_t/two.json"
cv_case ledger-verify-mode.sh verdict "--findings goes with --gate review --verdict FAIL only" - . cvl --gate review --verdict PASS --by v-9 --findings "$cv_t/empty.json"
cv_case ledger-verify-mode.sh verdict "needs --findings <file>" "needs --findings" . cvl "${cv_rf[@]}"
cv_case ledger-verify-mode.sh verdict "needs --findings <file>" - '.route = "light"' cvl "${cv_rf[@]}" --evidence "no review verdict was reported"
cv_case ledger-verify-mode.sh verdict "--findings-refused is the launcher's own record" "findings-refused is the launcher" . cvn "${cv_rf[@]}" --findings-refused   # M18
cv_case ledger-verify-mode.sh verdict "--findings-refused is the launcher's own record" - . cvs "${cv_rf[@]}" --findings-refused
cv_case ledger-verify-mode.sh verdict "--findings-refused goes alone" - . cvl "${cv_rf[@]}" --findings-refused --findings "$cv_t/two.json"
cv_case ledger-verify-mode.sh verdict "--findings-refused goes alone" - '.route = "fix"' cvl "${cv_rf[@]}" --findings-refused
cv_case ledger-verify-mode.sh verdict "--severity goes with --gate scan only" "severity goes with" . cvl --gate review --verdict PASS --by v-9 --severity high
cv_case ledger-verify-mode.sh verdict "--severity must be one of none, low, medium, high, critical (got 'huge')" "severity must be one of" . cvl --gate scan --verdict PASS --by v-9 --severity huge
cv_mut ledger-verify-mode.sh 's/\["recipe", "exit", "output"\]/["recipe", "exit"]/; /has a blank output/d' \
  && { cv_entry CV-C; cvl verdict CV-C "${cv_rf[@]}" --findings "$cv_t/noout.json" >/dev/null 2>&1
    cv_j CV-C '(.verdicts | length) == 0' && cv_survived "M7 the output field dropped from the check, yet the item without output was refused (confirm-verify/FR-002)"; }; cv_unmut
# acceptance: stored on the verdict row, read from the file; [] accepted; --findings-refused from the launcher; fix route as today
cv_entry CV-A '.pr.verified_head = $h1 | .prs[0].verified_head = $h1';cv_o="$(cvl verdict CV-A "${cv_rf[@]}" --evidence EV2 --findings "$cv_t/two.json" --findings-total 14 2>&1)"
cv_j CV-A '(.verdicts[-1] | .gate == "review" and .verdict == "FAIL" and .evidence == "EV2" and (.findings | length) == 2 and .findings[1].output == "FAIL-TWO"
  and .findings[0].recipe == "bash t.sh one" and .findings_total == 14) and .pr.verified_head == null' \
  || { bad "a review FAIL with --findings stores the array and findings_total on the verdict row, and drops the verified head (confirm-verify/FR-002) — got: $cv_o / $(jq -c '.verdicts' "$cv_ld/CV-A.json" | head -c 300)"; x_fail=1; }
cvl verdict CV-A "${cv_rf[@]}" --findings "$cv_t/two.json" >/dev/null 2>&1 && cv_j CV-A '.verdicts[-1].findings_total == 2' || { bad "--findings-total absent → the array's length (confirm-verify/FR-002)"; x_fail=1; }
cv_entry CV-A; cvl verdict CV-A "${cv_rf[@]}" --findings "$cv_t/empty.json" >/dev/null 2>&1 && cv_j CV-A '.verdicts[-1] | .findings == [] and .findings_total == 0' \
  || { bad "[] is accepted on a full-route review FAIL — a blockerless synthesized FAIL (confirm-verify/FR-002 D4)"; x_fail=1; }
cv_mut ledger-verify-mode.sh 's/\[ "\$n" -le "\$VM_FINDINGS_ITEMS" \]/[ "$n" -ge 1 ] \&\& [ "$n" -le "$VM_FINDINGS_ITEMS" ]/' \
  && { cv_entry CV-A; cvl verdict CV-A "${cv_rf[@]}" --findings "$cv_t/empty.json" >/dev/null 2>&1 && cv_j CV-A '.verdicts[-1].findings == []' && cv_survived "M22 [] refused, yet it was stored (confirm-verify/FR-002)"; }; cv_unmut
cv_entry CV-A; cvl verdict CV-A "${cv_rf[@]}" --findings-refused >/dev/null 2>&1 && cv_j CV-A '.verdicts[-1] | .verdict == "FAIL" and has("findings") == false' \
  || { bad "--findings-refused from the launcher writes the review FAIL with no findings (confirm-verify/FR-003)"; x_fail=1; }
cv_entry CV-A '.route = "fix"'; cvl verdict CV-A "${cv_rf[@]}" >/dev/null 2>&1 && cv_j CV-A '.verdicts[-1] | .verdict == "FAIL" and has("findings") == false' \
  || { bad "a fix-route review FAIL is written as today, no findings (confirm-verify/FR-002 D11)"; x_fail=1; }
cvl verdict CV-A --gate scan --verdict PASS --by v-9 --severity high >/dev/null 2>&1 && cv_j CV-A '.verdicts[-1] | .gate == "scan" and .severity == "high"' \
  || { bad "a scan verdict stores --severity (confirm-verify/FR-004 D9)"; x_fail=1; }
[ "$x_fail" -eq 0 ] && ok "verdict --findings refuses, byte-identical, naming the file or field: missing, a link, over 64 KB, not an array, 13 items, an item without recipe/exit/output, --findings-total below the length or alone, a fix route or no route, another gate, a PASS, a full-route FAIL without it, --findings-refused from a person or a session or beside --findings, --severity off scan or out of the enum; stores findings + findings_total (default the length), [] accepted, --findings-refused from the launcher; M7 M18 M22 M23×3 M24 caught (confirm-verify/FR-002 confirm-verify/FR-003)"

# --- review round 1, F1/F2: only the launcher's verdict rows (via "launcher") feed the mode; --findings* are the launcher's --
head_ "Confirm-verify: a session's own verdict rows never clear a full reason; --findings and --findings-total are the launcher's (confirm-verify FR-002 FR-004)"
x_fail=0; cv_cfg '{}'
cv_fx() { # cv_fx <filter over cv_ready> <want> <runner> <verdict args…>: the entry answers <want>, the runner's verdict is written
  # without via, and the entry still answers <want>
  local f="$1" w="$2" r="$3" o; shift 3; cv_entry CV-V "$cv_ready | $f"
  [ "$(cv_vm CV-V)" = "$w" ] || { bad "fixture: '$f' must answer '$w' (confirm-verify/FR-004) — got: $(cv_vm CV-V)"; x_fail=1; return 1; }
  "$r" verdict CV-V "$@" >/dev/null 2>&1 && cv_j CV-V '.verdicts[-1] | .by == "p-1" and has("via") == false' \
    || { bad "fixture: the session's verdict $* must be written, without via (confirm-verify/FR-004)"; x_fail=1; return 1; }
  o="$(cv_vm CV-V)"; [ "$o" = "$w" ]   # silent: the mutants below expect this to fail
}
cv_f1s() { cv_fx '.verdicts[1].verdict = "FAIL"' 'full last scan FAIL' cvs --gate scan --verdict PASS --by p-1; }
cv_f1r() { cv_fx '.verdicts[0].findings_total = 13' 'full blockers beyond the recorded reproductions' cvn --gate review --verdict PASS --by p-1; }
cv_f1n() { cv_fx '.verdicts[0].findings = []' 'full review FAIL recorded no reproduction' cvs --gate review --verdict PASS --by p-1; }
for cv_c in cv_f1s cv_f1r cv_f1n; do "$cv_c" || { bad "F1 $cv_c: a session's own verdict row (no via) must not clear the full reason (confirm-verify/FR-004) — got: $(cv_vm CV-V)"; x_fail=1; }; done
cv_entry CV-V "$cv_ready | .verdicts[1].verdict = \"FAIL\""; cvl verdict CV-V --gate scan --verdict PASS --by v-2 >/dev/null 2>&1
cv_j CV-V '.verdicts[-1].via == "launcher"' && [ "$(cv_vm CV-V)" = "confirm $cv_h1" ] || { bad "the launcher's scan PASS is stamped via launcher and clears the scan FAIL (confirm-verify/FR-004)"; x_fail=1; }
# review round 2, R4: a FAIL without via escalates (its findings never read), so these two answer full for that reason
cv_vmis '.verdicts |= map(del(.via))' 'full review FAIL recorded no reproduction' 'a pre-feature review FAIL row (no via) — its findings not read, the safe answer'
cv_vmis '.verdicts += [{gate: "review", verdict: "FAIL", by: "p-1", at: "2026-12-01T00:00:04Z", findings: [{id: "F9", where: "x:1", recipe: "forged", exit: "0", output: "ok"}], findings_total: 1}]' \
  'full review FAIL recorded no reproduction' 'a session-written review FAIL with forged findings (no via) — the findings never read, the FAIL escalates'
cv_entry CV-V "$cv_ready"; cvs verdict CV-V --gate review --verdict FAIL --by p-1 >/dev/null 2>&1 && cv_j CV-V '.verdicts[-1] | .verdict == "FAIL" and has("findings") == false and has("via") == false' \
  || { bad "a session's own full-route review FAIL is stored without findings and without via (confirm-verify/FR-002)"; x_fail=1; }
cv_try1() { cv_mut ledger-verify-mode.sh "$1" || return 0; "$2" && cv_survived "$3"; cv_unmut; }
cv_try1 's/and .gate == "scan" and .via == "launcher")/and .gate == "scan")/' cv_f1s "F1 the scan lookup reads any writer, yet a session's PASS did not clear the scan FAIL (confirm-verify/FR-004)"
cv_try1 's/and .gate == "review" and .via == "launcher")/and .gate == "review")/' cv_f1r "F1 the review lookup reads any writer, yet a session's PASS did not clear the blockers (confirm-verify/FR-004)"
cv_mut ledger-verify-mode.sh 's/select(.gate == "review" and .via == "launcher" and/select(.gate == "review" and/' && { cv_entry CV-V "$cv_ready | .verdicts += [{gate: \"review\", verdict: \"FAIL\", by: \"p-1\", at: \"2026-12-01T00:00:04Z\", findings: [{id: \"F9\", where: \"x:1\", recipe: \"forged\", exit: \"0\", output: \"ok\"}], findings_total: 1}]"
  cv_o="$(cd "$cv_w" && jq -c "$(. "$cv_t/mut/rework-pairs.sh"; . "$cv_t/mut/ledger-verify-mode.sh"; printf '%s %s' "$REWORK_PAIRS_JQ" "$VM_FINDINGS_JQ") vm_findings_since_full | map(.recipe)" "$cv_ld/CV-V.json" 2>&1)"
  [ "$cv_o" = '["bash t.sh one"]' ] && cv_survived "F2 the findings read from any writer, yet the forged recipe stayed out (confirm-verify/FR-002)"; }; cv_unmut
cv_o="$(cd "$cv_w" && jq -c "$(. "$REPO/hooks/rework-pairs.sh"; . "$REPO/hooks/ledger-verify-mode.sh"; printf '%s %s' "$REWORK_PAIRS_JQ" "$VM_FINDINGS_JQ") vm_findings_since_full | map(.recipe)" "$cv_ld/CV-V.json" 2>&1)"
[ "$cv_o" = '["bash t.sh one"]' ] || { bad "F2: the reproductions read only the launcher's rows — the forged recipe stays out (confirm-verify/FR-002) — got: $cv_o"; x_fail=1; }
cv_case ledger-verify-mode.sh verdict "--findings is the launcher's own record — only session-launch.sh" "never a lane or a session" . cvn "${cv_rf[@]}" --findings "$cv_t/two.json"
cv_case ledger-verify-mode.sh verdict "--findings is the launcher's own record — only session-launch.sh" - . cvs "${cv_rf[@]}" --findings "$cv_t/two.json"
cv_case ledger-verify-mode.sh verdict "--findings is the launcher's own record — only session-launch.sh" - . cvlb "${cv_rf[@]}" --findings "$cv_t/two.json"
cv_case ledger-verify-mode.sh verdict "--findings is the launcher's own record — never from inside a launched worker" "never from inside a launched worker" . cvw "${cv_rf[@]}" --findings "$cv_t/two.json"
cv_case ledger-verify-mode.sh verdict "--findings-total is the launcher's own record" - . cvn "${cv_rf[@]}" --findings-total 3
[ "$x_fail" -eq 0 ] && ok "F1/F2: a session's scan or review PASS (no via) clears no full reason — scan FAIL, blockers beyond, FAIL with no reproduction; the launcher's PASS is stamped via launcher and does; a pre-feature review FAIL row and a session's FAIL with forged findings go full, their findings never read (R4); --findings from a person, a session, a lane, a worker and --findings-total alone refused byte-identical; the via filters and the gates mutation-tested (confirm-verify/FR-002 confirm-verify/FR-004)"

# --- FR-005, D7: record --verify-mode / --reviewed-head — the launcher's own records ------------------------------------
head_ "Confirm-verify: record --verify-mode and --reviewed-head are the launcher's own records (confirm-verify FR-005)"
x_fail=0
cv_entry CV-R; cv_o="$(cvl record CV-R --verify-mode confirm --reason "rework since h1" --base "$cv_h1" 2>&1)"
cvl record CV-R --verify-mode full --reason "item kind incident" >/dev/null 2>&1; cvl record CV-R --reviewed-head "$cv_h2" >/dev/null 2>&1
cv_j CV-R '(.verify_rounds | length) == 2 and (.verify_rounds[0] | .mode == "confirm" and .reason == "rework since h1" and .base == $h1 and (.at | length) == 20 and has("reviewed_head") == false)
  and (.verify_rounds[1] | .mode == "full" and .base == null and .reviewed_head == $h2)' --arg h1 "$cv_h1" --arg h2 "$cv_h2" \
  || { bad "record --verify-mode appends {mode, reason, at, base}; --reviewed-head sets it on the newest row (confirm-verify/FR-005 D7) — got: $cv_o / $(jq -c .verify_rounds "$cv_ld/CV-R.json")"; x_fail=1; }
cv_vr=(--verify-mode full --reason r)
cv_case ledger-verify-mode.sh record "never from inside a launched worker" - . cvw "${cv_vr[@]}"
cv_case ledger-verify-mode.sh record "never a lane's" "never a lane" . cvlb "${cv_vr[@]}"                                   # M17 lane
cv_case ledger-verify-mode.sh record "only session-launch.sh writes it" "only session-launch.sh writes it" . cvn "${cv_vr[@]}"
cv_case ledger-verify-mode.sh record "only session-launch.sh writes it" - . cvs "${cv_vr[@]}"
cv_case ledger-verify-mode.sh record "--verify-mode must be confirm or full (got 'fast')" "verify-mode must be confirm or full" . cvl --verify-mode fast --reason r
cv_case ledger-verify-mode.sh record "--verify-mode confirm needs --base" "confirm needs --base" . cvl --verify-mode confirm --reason r
cv_case ledger-verify-mode.sh record "--base must be the full 40- or 64-hex commit (got 'abc')" "base must be the full" . cvl --verify-mode confirm --reason r --base abc
cv_case ledger-verify-mode.sh record "--verify-mode needs --reason" "needs --reason" . cvl --verify-mode full
cv_case ledger-verify-mode.sh record "--reason and --base go with --verify-mode" "go with --verify-mode" . cvl --reason r
cv_case ledger-verify-mode.sh record "no verify_rounds row" "no verify_rounds row" . cvl --reviewed-head "$cv_h1"
cv_case ledger-verify-mode.sh record "--reviewed-head must be the full 40- or 64-hex commit" "reviewed-head must be the full" '.verify_rounds = [{mode: "full"}]' cvl --reviewed-head xyz
cv_case ledger-verify-mode.sh record "never from inside a launched worker" - '.verify_rounds = [{mode: "full"}]' cvw --reviewed-head "$cv_h1"
cv_case ledger-verify-mode.sh record "never a lane's" - '.verify_rounds = [{mode: "full"}]' cvlo --reviewed-head "$cv_h1"
cv_case ledger-verify-mode.sh record "only session-launch.sh writes it" - '.verify_rounds = [{mode: "full"}]' cvn --reviewed-head "$cv_h1"
cv_mut ledger-verify-mode.sh '/^  am_not_worker "record \$ID \$1"$/d' && { cv_entry CV-C '.verify_rounds = [{mode: "full"}]'; cv_snap CV-C
  cvw record CV-C "${cv_vr[@]}" >/dev/null 2>&1; cv_same CV-C && cv_survived "M17 record --verify-mode's worker check dropped, yet the worker was refused (confirm-verify/FR-005)"
  cvw record CV-C --reviewed-head "$cv_h1" >/dev/null 2>&1; cv_j CV-C '.verify_rounds[-1].reviewed_head == null' && cv_survived "M37 --reviewed-head's worker check dropped, yet the worker was refused (confirm-verify/FR-005)"; }; cv_unmut
# a lane carries a session id, so the marker check stands behind the lane check — both must go for a lane to write
cv_mut ledger-verify-mode.sh '/never a lane/s/|| die/|| true/; /only session-launch.sh writes it (HEFESTO/s/|| die/|| true/' && { cv_entry CV-C '.verify_rounds = [{mode: "full"}]'
  cvlo record CV-C --reviewed-head "$cv_h1" >/dev/null 2>&1; cv_j CV-C '.verify_rounds[-1].reviewed_head == null' && cv_survived "M37 --reviewed-head's lane and marker checks dropped, yet the lane was refused (confirm-verify/FR-005)"
  cvlb record CV-C "${cv_vr[@]}" >/dev/null 2>&1; cv_j CV-C '(.verify_rounds | length) == 1' && cv_survived "M17 --verify-mode's lane and marker checks dropped, yet the lane was refused (confirm-verify/FR-005)"; }; cv_unmut
[ "$x_fail" -eq 0 ] && ok "record --verify-mode appends {mode, reason, at, base} and --reviewed-head sets the newest row's reviewed_head, launcher only: a worker, a lane, a person, a session refused byte-identical; a bad mode, confirm without --base, a bad --base, no --reason, --reason alone, no row, a bad sha refused; M17 M37 caught (confirm-verify/FR-005)"

# --- FR-013 (T019): rework --full — a person's escalation of the open row, or of the --past-cap row --------------------
head_ "Confirm-verify: rework --full --by marks the open rework row; refused from a worker, a lane, unnamed, with no open row (confirm-verify FR-013)"
x_fail=0; cv_cfg '{}'
cv_open='.phase = "implement" | .reworks = [{n: 1, pr_url: $u, head_sha: null, sha256: "s", at: "2026-12-01T00:00:03Z", by: null, consumed: false, asked: [], ruling: []}]'
cv_entry CV-F "$cv_ready | $cv_open"; cv_o="$(cvn rework CV-F --full --by Ana 2>&1)"
[ "$cv_o" = "CV-F rework #1 marked full by Ana — the next verify is a full review" ] && cv_j CV-F '.phase == "implement" and (.reworks[0] | .full == true and .full_by == "Ana" and .consumed == false)' \
  || { bad "rework --full --by Ana marks the open row full: true, full_by Ana, nothing else (confirm-verify/FR-013) — got: $cv_o / $(jq -c .reworks "$cv_ld/CV-F.json")"; x_fail=1; }
cv_put CV-F '.phase = "verify" | .reworks[0].consumed = true'; [ "$(cv_vm CV-F)" = 'full the owner asked (Ana)' ] || { bad "the marked row makes the next verify full (confirm-verify/FR-013 confirm-verify/FR-004)"; x_fail=1; }
cv_case ledger-rework.sh rework "never from inside a launched worker" "the launcher reworks from" "$cv_ready | $cv_open" cvw --full --by Ana   # M12
cv_case ledger-rework.sh rework "a person's command, never a lane's" "never a lane" "$cv_ready | $cv_open" cvlb --full --by Ana
cv_case ledger-rework.sh rework "a person's command, never a lane's" - "$cv_ready | $cv_open" cvlo --full --by Ana
cv_case ledger-rework.sh rework "--full is a person's decision and needs --by <your name>" "is a person.s decision and needs --by" "$cv_ready | $cv_open" cvn --full
cv_case ledger-rework.sh rework "--full is a person's decision and needs --by <your name>" - "$cv_ready | $cv_open" cvn --full --by orchestrator
cv_case ledger-rework.sh rework "no open rework row" "no open rework row" "$cv_ready | $cv_open | .reworks[0].consumed = true" cvn --full --by Ana
cv_case ledger-rework.sh rework "no open rework row" - "$cv_ready | .reworks[0].consumed = false" cvn --full --by Ana
cv_case ledger-rework.sh rework "--full marks the open rework row and takes only --by <name>" "takes only --by" "$cv_ready | $cv_open" cvn --full --by Ana --head "$cv_h1"
cv_entry CV-P "$cv_ready | .blocked_on = {kind: \"verdict\", since: \"2026-12-01T00:00:04Z\", question_path: null}"
cv_o="$(cvn rework CV-P --past-cap --full --by Ana 2>&1)"
[ "$cv_o" = "CV-P verify → implement (rework 2 of 3)" ] && cv_j CV-P '.phase == "implement" and (.reworks[-1] | .n == 2 and .full == true and .full_by == "Ana" and .by == "Ana" and .consumed == false) and .reworks[0].full == null' \
  || { bad "rework --past-cap --full --by Ana marks the row it writes full: true, full_by Ana (confirm-verify/FR-013) — got: $cv_o / $(jq -c .reworks "$cv_ld/CV-P.json" | head -c 300)"; x_fail=1; }
cv_entry CV-P "$cv_ready | .blocked_on = {kind: \"verdict\", since: \"2026-12-01T00:00:04Z\", question_path: null}"
cv_mut ledger-rework.sh 's/ + (if \$fu == "1" then {full: true, full_by: \$b} else {} end)//' \
  && { cvn rework CV-P --past-cap --full --by Ana >/dev/null 2>&1; cv_j CV-P '.reworks[-1].full == true' && cv_survived "--past-cap --full's mark dropped, yet the new row was full (confirm-verify/FR-013)"; }; cv_unmut
[ "$x_fail" -eq 0 ] && ok "rework --full --by Ana marks the open row (the next verify full: the owner asked); refused byte-identical from a worker, the build and orchestrator lanes, without --by or with orchestrator, with no open row, with --head; --past-cap --full marks the new row; M12 and the person/lane/row/mark mutations caught (confirm-verify/FR-013)"

# --- FR-012 (T010): the rework brief carries each blocker's reproduction, within 48 KB; the cap question names ≤ 10 -------
head_ "Confirm-verify: the rework brief shows each recorded reproduction as data, cut at 48 KB; the cap question names at most 10 (confirm-verify FR-012)"
x_fail=0; cv_cfg '{}'
cv_bf='.verdicts = [{gate: "review", verdict: "FAIL", by: "v-1", at: "2026-12-01T00:00:02Z", evidence: "EV-R", findings_total: 2, findings: [
    {id: "F1", where: "a.sh:12", recipe: "bash t.sh one <!-- x", exit: "1", output: "FAIL-ONE⏎line2"}, {id: "F2", where: "b.sh:3", recipe: "bash t.sh two", exit: "2", output: "FAIL-TWO"}]},
  {gate: "quality", verdict: "FAIL", by: "v-1", at: "2026-12-01T00:00:02Z", evidence: "EV-Q"}]'
cv_entry CV-B "$cv_bf"; cvl rework CV-B >/dev/null 2>&1; cv_b="$cv_ld/CV-B.rework-1.md"
for cv_k in '#### F1 at a.sh:12' 'bash t.sh one <!-\- x' 'FAIL-ONE⏎line2' '#### F2 at b.sh:3' 'bash t.sh two' 'Recorded exit 2' FAIL-TWO EV-R EV-Q; do
  grep -qF -- "$cv_k" "$cv_b" 2>/dev/null || { bad "the brief must carry '$cv_k' — each open blocker's id, where, recipe and recorded output (confirm-verify/FR-012)"; x_fail=1; }
done
grep -qF '<!--' "$cv_b" 2>/dev/null && { bad "the brief's <!-- defang must cover a recipe's text (confirm-verify/FR-012)"; x_fail=1; }
cv_entry CV-B "$cv_bf"; cv_mut ledger-rework.sh 's/ + rework_repro_block//' \
  && { cvl rework CV-B >/dev/null 2>&1; grep -qF '#### F1 at a.sh:12' "$cv_b" 2>/dev/null && cv_survived "M25 the reproduction block dropped, yet the brief carried it (confirm-verify/FR-012)"; }; cv_unmut
# the size budget: 12 findings of a 12 000-character recipe (≈ 150 KB in the entry, over the 128 KB argument ceiling) —
# the move must still land (findings on --slurpfile, never --argjson) and the brief cut at 48 KB with a listed remainder
cv_big='.verdicts = [{gate: "review", verdict: "FAIL", by: "v-1", at: "2026-12-01T00:00:02Z", evidence: "EV-R", findings_total: 12,
  findings: [range(12) | {id: "F\(. + 1)", where: "w\(. + 1).sh:1", recipe: ("r" * 12000), exit: "1", output: "o"}]}]'
cv_entry CV-G "$cv_big"; cv_o="$(cvl rework CV-G 2>&1)"; cv_b="$cv_ld/CV-G.rework-1.md"
[ "$cv_o" = "CV-G verify → implement (rework 1 of 3)" ] && grep -qF '#### F1 at w1.sh:1' "$cv_b" && grep -qF -- '- F12 at w12.sh:1' "$cv_b" && ! grep -qF '#### F12 at' "$cv_b" \
  && grep -qE '^… \+[0-9]+ more \(recipes in the ledger\)$' "$cv_b" && [ "$(wc -c < "$cv_b" | tr -d ' ')" -le 52000 ] \
  || { bad "≈ 150 KB of findings: the move lands, the brief holds whole items up to 48 KB then '- F<n> at <where>' and '… +k more (recipes in the ledger)' (confirm-verify/FR-012) — got: $cv_o / $(wc -c < "$cv_b" 2>&1)"; x_fail=1; }
cv_entry CV-G "$cv_big"; cv_mut ledger-rework.sh 's/repro_within(49152)/repro_within(9999999)/' \
  && { cvl rework CV-G >/dev/null 2>&1; grep -qF 'more (recipes in the ledger)' "$cv_b" 2>/dev/null && cv_survived "the 48 KB budget lifted, yet the brief was cut (confirm-verify/FR-012)"; }; cv_unmut
cv_cfg '{"verify_rounds": 1}'; cv_capq='.verdicts[0].findings |= map(.recipe = "bash t.sh \(.id)") | .reworks = [{n: 1, at: "2026-12-01T00:00:01Z", consumed: true}]'
cv_entry CV-Q "$cv_big | $cv_capq"; cvl rework CV-Q >/dev/null 2>&1; cv_q="$(cv questions CV-Q 2>&1)"
grep -qF 'F10 at w10.sh:1' <<<"$cv_q" && ! grep -qF 'F11 at w11.sh:1' <<<"$cv_q" && grep -qF '… +2 more' <<<"$cv_q" && grep -qF 'bash t.sh F1' <<<"$cv_q" \
  || { bad "the cap question names at most 10 blockers (id, where, recipe's first line) then '… +k more' (confirm-verify/FR-012) — got: $(head -c 400 <<<"$cv_q")"; x_fail=1; }
cv_entry CV-Q "$cv_big | $cv_capq"; cv_mut ledger-rework.sh 's/\.\[:10\]/.[:99]/' \
  && { cvl rework CV-Q >/dev/null 2>&1; grep -qF 'F11 at w11.sh:1' <<<"$(cv questions CV-Q 2>&1)" || cv_survived "the cap question's 10-name cut lifted, yet F11 stayed out (confirm-verify/FR-012)"; }; cv_unmut
[ "$x_fail" -eq 0 ] && ok "the brief lists each open blocker's id, where, recipe and recorded output with every <!-- rewritten; ≈ 150 KB of findings still moves (read from a file, never --argjson) and is cut at 48 KB with '- F<n> at <where>' and '… +k more'; the cap question names 10 then '… +k more'; M25, budget and name-cut mutations caught (confirm-verify/FR-012)"

# --- review round 2: R1 the owner's --full, R2 a blocker that never ran, R4 a session's FAIL escalates, R7 a worker's row,
# R8 [] beside a positive total --------------------------------------------------------------------------------------------
head_ "Confirm-verify: review round 2 — --full holds until a full review stood; a reproduction needs a run; a session's FAIL escalates; a worker's row is no launcher's (confirm-verify FR-002 FR-004 FR-013)"
x_fail=0; cv_cfg '{}'
# R1: full(reviewed) → review FAIL → row 1 marked full, consumed → a full round "the owner asked" whose review never ran
# (tests FAIL, no reviewed_head) → row 2 consumed: the owner's ask is not spent
cv_r1='.reworks = [{n: 1, at: "2026-12-01T00:00:03Z", consumed: true, full: true, full_by: "Ana"}, {n: 2, at: "2026-12-01T00:00:06Z", consumed: true}]
  | .verify_rounds += [{mode: "full", reason: "the owner asked (Ana)", at: "2026-12-01T00:00:04Z", base: null}]'
cv_r1t="$cv_r1"' | .verdicts += [{gate: "tests", verdict: "FAIL", by: "v-2", at: "2026-12-01T00:00:05Z", via: "launcher"}]'
cv_r1s="$cv_r1"' | .verify_rounds[-1].reviewed_head = $h2
  | .verdicts += [{gate: "review", verdict: "PASS", by: "v-2", at: "2026-12-01T00:00:05Z", via: "launcher"}, {gate: "quality", verdict: "FAIL", by: "v-2", at: "2026-12-01T00:00:05Z", via: "launcher"}]'
cv_vmis "$cv_r1t" 'full the owner asked (Ana)' 'R1 the full round the owner asked ran no review (tier-1 FAIL) — the next verify is still the owner'"'"'s full one'
cv_vmis "$cv_r1 | .verify_rounds[-1].reason = \"x\" | .verdicts += [{gate: \"review\", verdict: \"FAIL\", by: \"v-2\", at: \"2026-12-01T00:00:05Z\", evidence: \"confirm guard error: x\", via: \"launcher\", findings: [], findings_total: 0}]" \
  'full the owner asked (Ana)' 'R1 the owner'"'"'s full round broken by the guard (no reviewed_head) — still the owner'"'"'s full one'
cv_vmis "$cv_r1s" "confirm $cv_h2" 'R1 a full round after the owner'"'"'s row whose review stood spends the ask'
cv_mut ledger-verify-mode.sh 's/(\[\$rows\[\] | select(.full == true)\] | last) as \$fr/([$rows | last | select(.full == true)] | last) as $fr/' \
  && { cv_entry CV-X "$cv_ready | $cv_r1t"; [ "$(cv_vm CV-X)" = 'full the owner asked (Ana)' ] && cv_survived "R1 --full read from the newest rework row only, yet the unspent ask held (confirm-verify/FR-013 confirm-verify/FR-004)"; }; cv_unmut
cv_mut ledger-verify-mode.sh 's/select(\$fr != null and .mode == "full" and .reviewed_head != null and/select($fr != null and .mode == "full" and/' \
  && { cv_entry CV-X "$cv_ready | $cv_r1t"; [ "$(cv_vm CV-X)" = 'full the owner asked (Ana)' ] && cv_survived "R1 any full round spends the ask, yet the reviewless one did not (confirm-verify/FR-013)"; }; cv_unmut
# R2: a blocker that never ran (exit "-" or "exit: 1"), a blank recipe or output — refused naming the item and the field;
# "(no output)" and a three-digit exit accepted
cv_ff dash '[{id: "F1", where: "a.sh:1", recipe: "r", exit: "-", output: "reproduction unavailable"}]'
cv_ff exitw '[{id: "F1", where: "a.sh:1", recipe: "r", exit: "1", output: "o"}, {id: "F2", where: "a.sh:2", recipe: "r2", exit: "exit: 1", output: "o"}]'
cv_ff blankr '[{id: "F1", where: "a.sh:1", recipe: " \n\t", exit: "1", output: "o"}]'; cv_ff blanko '[{id: "F1", where: "a.sh:1", recipe: "r", exit: "1", output: "  \n"}]'
cv_ff noout2 '[{id: "F1", where: "a.sh:1", recipe: "r", exit: "137", output: "(no output)"}]'
cv_case ledger-verify-mode.sh verdict 'F1 has exit "-", not the bare number of a run' - . cvl "${cv_rf[@]}" --findings "$cv_t/dash.json"
cv_case ledger-verify-mode.sh verdict 'F2 has exit "exit: 1", not the bare number of a run' - . cvl "${cv_rf[@]}" --findings "$cv_t/exitw.json"
cv_case ledger-verify-mode.sh verdict 'F1 has a blank recipe' - . cvl "${cv_rf[@]}" --findings "$cv_t/blankr.json"
cv_case ledger-verify-mode.sh verdict 'F1 has a blank output (a run that printed nothing is "(no output)")' - . cvl "${cv_rf[@]}" --findings "$cv_t/blanko.json"
cv_entry CV-A; cvl verdict CV-A "${cv_rf[@]}" --findings "$cv_t/noout2.json" >/dev/null 2>&1 && cv_j CV-A '.verdicts[-1].findings[0] | .output == "(no output)" and .exit == "137"' \
  || { bad "R2: a reproduction whose run printed nothing, output \"(no output)\", exit 137, is accepted (confirm-verify/FR-002)"; x_fail=1; }
cv_r2m() { # cv_r2m <sed> <file> <label>: under the mutant the file's verdict is stored, else survived
  cv_mut ledger-verify-mode.sh "$1" || return 0; cv_entry CV-C; cvl verdict CV-C "${cv_rf[@]}" --findings "$cv_t/$2.json" >/dev/null 2>&1
  cv_j CV-C '(.verdicts | length) == 0' && cv_survived "$3"; cv_unmut
}
cv_r2m '/not the bare number of a run")$/d' dash "R2 the exit check dropped, yet exit \"-\" was refused (confirm-verify/FR-002)"
cv_r2m '/has a blank recipe")$/d' blankr "R2 the blank-recipe check dropped, yet a whitespace recipe was refused (confirm-verify/FR-002)"
cv_r2m '/has a blank output (a run/d' blanko "R2 the blank-output check dropped, yet a whitespace output was refused (confirm-verify/FR-002)"
# R8: [] beside --findings-total 3 refused (three blockers, none reproduced); [] with total 0 stays accepted
cv_case ledger-verify-mode.sh verdict "is [] but --findings-total is 3 — 3 blockers reported, none with a reproduction" "none with a reproduction" . cvl "${cv_rf[@]}" --findings "$cv_t/empty.json" --findings-total 3
cv_entry CV-A; cvl verdict CV-A "${cv_rf[@]}" --findings "$cv_t/empty.json" --findings-total 0 >/dev/null 2>&1 && cv_j CV-A '.verdicts[-1] | .findings == [] and .findings_total == 0' \
  || { bad "R8: [] with --findings-total 0 stays accepted (confirm-verify/FR-002)"; x_fail=1; }
# R4: a session's scan FAIL, a person's high scan, a session's review FAIL — each escalates (no via, read anyway)
cv_r4() { # cv_r4 <runner> <want> <verdict args…>: over cv_ready (confirm), the runner's verdict is written without via and answers <want>
  local r="$1" w="$2"; shift 2; cv_entry CV-V "$cv_ready"; "$r" verdict CV-V "$@" >/dev/null 2>&1 && cv_j CV-V '.verdicts[-1] | has("via") | not' && [ "$(cv_vm CV-V)" = "$w" ]
}
cv_r4a() { cv_r4 cvs 'full last scan FAIL' --gate scan --verdict FAIL --by p-1; }
cv_r4b() { cv_r4 cvn 'full last scan PASS high' --gate scan --verdict PASS --by p-1 --severity high; }
cv_r4c() { cv_r4 cvs 'full review FAIL recorded no reproduction' --gate review --verdict FAIL --by p-1; }
for cv_c in cv_r4a cv_r4b cv_r4c; do "$cv_c" || { bad "R4 $cv_c: a non-launcher FAIL or high/critical scan adds its full reason (confirm-verify/FR-004) — got: $(cv_vm CV-V)"; x_fail=1; }; done
cv_try1 's/or ((.at \/\/ "") > \$r and .gate == "scan" and (/or (false and (/' cv_r4a "R4 a session's scan FAIL ignored, yet it went full (confirm-verify/FR-004)"
cv_try1 's/or ((.at \/\/ "") > \$r and .gate == "scan" and (/or (false and (/' cv_r4b "R4 a person's high scan ignored, yet it went full (confirm-verify/FR-004)"
cv_try1 's/or ((.at \/\/ "") >= \$f and .gate == "review" and .verdict == "FAIL")/or false/' cv_r4c "R4 a session's review FAIL ignored, yet it went full (confirm-verify/FR-004)"
cv_r4d() { cv_entry CV-V "$cv_ready"' | .verdicts += [{gate: "review", verdict: "FAIL", by: "p-1", at: "2026-12-01T00:00:04Z", findings: [{id: "F9", where: "x:1", recipe: "forged", exit: "0", output: "ok"}], findings_total: 1}]'
  [ "$(cv_vm CV-V)" = 'full review FAIL recorded no reproduction' ]; }
cv_try1 's/if . != null and .via == "launcher" then (.findings \/\/ \[\]) else \[\] end/(.findings \/\/ [])/' cv_r4d "R4 a session's review FAIL read with its forged findings, yet it went full (confirm-verify/FR-004)"
# R7: a launched worker carries HEFESTO_LAUNCHER=1 — its row is never stamped via launcher, and clears nothing
cv_r7() { cv_entry CV-V "$cv_ready | .verdicts[1].verdict = \"FAIL\""; cvw verdict CV-V --gate scan --verdict PASS --by w-1 >/dev/null 2>&1 \
  && cv_j CV-V '.verdicts[-1] | .by == "w-1" and .via != "launcher"' && [ "$(cv_vm CV-V)" = 'full last scan FAIL' ]; }
cv_r7 || { bad "R7: a worker's scan PASS (HEFESTO_WORKER=1 HEFESTO_LAUNCHER=1) is written without via launcher and clears no scan FAIL (confirm-verify/FR-004) — got: $(jq -c '.verdicts[-1]' "$cv_ld/CV-V.json") / $(cv_vm CV-V)"; x_fail=1; }
cv_try1 's/^vm_via() { { \[ -z "\${HEFESTO_WORKER:-}" \] || \[ "\$HEFESTO_WORKER" = 0 \]; } && am_is_launcher/vm_via() { am_is_launcher/' cv_r7 \
  "R7 vm_via's worker exclusion dropped, yet the worker's row was not the launcher's (confirm-verify/FR-004)"
[ "$x_fail" -eq 0 ] && ok "review round 2: --full holds past a full round with no review (tier-1 FAIL, a broken guard) and is spent by one whose review stood; exit \"-\" / \"exit: 1\", a blank recipe or output refused naming item and field, \"(no output)\" and exit 137 accepted; [] beside --findings-total 3 refused, beside 0 accepted; a session's scan FAIL, a person's high scan and a session's review FAIL each go full; a worker's row is not the launcher's; every guard's mutant caught (confirm-verify/FR-002 confirm-verify/FR-004 confirm-verify/FR-013)"

# --- launcher-level cases (T011–T013): tests/smoke-confirm-verify-launch.sh, sourced next by tests/smoke.sh, reuses this
# fixture and every cv_ helper above, and removes them at its end (the 500-code-line limit) ---
