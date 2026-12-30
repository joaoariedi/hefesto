# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs and sed scripts are single-quoted on purpose
#
# single-lane-driver (HEF-59) smoke checks, part 20s — the security paths: tier 1 in the verify launcher
# (`orchestrate.tests`, FR-014, FR-015: config from the resolved board, never the worktree; shape refused before the
# claim; worker env; FAIL/timeout reworked; TERM; the reordered run block's heartbeat under a launcher SIGKILL) and the
# worker refusals of `ledger.sh reap` and `lane-driver.sh run` (SC-006); then the static checks — the orchestrator's
# step 3 and setup's driver entries (SC-012, FR-016), no person-only call in the driver (SC-006, FR-011). Each guard
# has its mutant.
#
# SOURCED by tests/smoke.sh after part 20b, never run on its own.

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] || ! declare -F ok bad head_ sld >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-lane-driver-security.sh: source it from tests/smoke.sh (needs REPO, SMOKE_HOME as HOME, ok, bad, head_, sld)"
  else echo "tests/smoke-lane-driver-security.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

head_ "Single-lane driver, security: tier 1 before the verifier, and the worker refusals (single-lane-driver FR-014, FR-015)"

# --- the tier-1 fixture (smoke-rework.sh's model) ------------------------------------------------------------------
# A repo with a bare origin, a worktree per entry at <top>/.claude/worktrees/<id>, a named fake gh (FakeGh), a fake
# claude (FakeClaude: logs its argv; with claude.sleep present it records its pid, sleeps, then marks done), a fake
# systemctl (FakeSystemctl: no user manager, so a lane-mode launch detaches with setsid, or attaches where there is
# none), the real ledger.sh and session-launch.sh, and ts_mut: a scratch hooks folder with one file mutated by sed.
ts_t="$(cd "$(mktemp -d)" && pwd -P)"; ts_w="$ts_t/w"; ts_url="https://github.com/acme/app/pull/9"
ts_g() { git -C "$1" -c user.email=t@t -c user.name=t "${@:2}"; }
git init -q --bare -b main "$ts_t/origin.git" && git init -q -b main "$ts_w" && ts_g "$ts_w" commit -q --allow-empty -m init \
  && git -C "$ts_w" remote add origin "$ts_t/origin.git" && git -C "$ts_w" push -q origin main 2>/dev/null
mkdir -p "$ts_t/bin" "$ts_t/cfg" "$ts_w/.claude"
cat > "$ts_t/bin/gh" <<'EOF'
#!/bin/bash
case "$1 $2" in "auth status") exit 0 ;; *) echo "FakeGh: unexpected gh $*" >&2; exit 1 ;; esac
EOF
cat > "$ts_t/bin/claude" <<EOF
#!/bin/bash
printf '%s\n' "\$*" >> "$ts_t/claude.log"; echo call >> "$ts_t/claude.calls"
if [ -f "$ts_t/claude.sleep" ]; then echo \$\$ > "$ts_t/claude.pid"; sleep "\$(cat "$ts_t/claude.sleep")"; touch "$ts_t/claude.done"; fi
cat "$ts_t/result.json"
EOF
printf '#!/bin/sh\nexit 1\n' > "$ts_t/bin/systemctl"
chmod +x "$ts_t/bin/gh" "$ts_t/bin/claude" "$ts_t/bin/systemctl"
ts_ld="$(sld "$ts_w")"; mkdir -p "$ts_ld"
TS_GH="$ts_t/bin/gh"
ts_cfg() { printf '{"name":"app","orchestrate":%s}\n' "$1" > "$ts_w/.claude/project-status.json"; }   # ts_cfg <orchestrate JSON>
ts_cfgt() { # ts_cfgt <command> [more orchestrate keys as JSON] → the board config naming that test command
  local x="${2:-}"; [ -n "$x" ] || x='{}'
  jq -nc --arg c "$1" --argjson x "$x" '{name: "app", orchestrate: ({tests: $c} + $x)}' > "$ts_w/.claude/project-status.json"
}
ts_entry() { # ts_entry <id> [jq filter] → a verify entry on PR #9, branch b-<id>, no verdicts yet
  jq -n --arg id "$1" --arg u "$ts_url" --arg wt "$ts_w/.claude/worktrees/$1" '{id: $id, item_kind: "feature", phase: "verify", owner: null,
    route: "fix", pr: {url: $u, number: 9}, prs: [{url: $u, number: 9}], branch: "b-\($id)", worktree: $wt, runs: [], attempts: 1,
    blocked_on: null, updated: (now | todate), verdicts: []}' | jq "${2:-.}" > "$ts_ld/$1.json"
}
ts_wt() { # ts_wt <id> → the entry and its worktree at the launch path on branch b-<id> with one commit
  local p="$ts_w/.claude/worktrees/$1"
  git -C "$ts_w" worktree add -q "$p" -b "b-$1" main >/dev/null 2>&1 && ts_g "$p" commit -q --allow-empty -m "work $1" >/dev/null 2>&1
  mkdir -p "$p/.claude"; ts_entry "$1"
}
ts_env() { env -u CLAUDE_CODE_SESSION_ID -u HEFESTO_TESTS_SHA PATH="$ts_t/bin:$PATH" HEFESTO_GH_BIN="$TS_GH" CLAUDE_CONFIG_DIR="$ts_t/cfg" "$@"; }
ts_sl() { (cd "$ts_w" && ts_env bash "${TS_SL:-$REPO/hooks/session-launch.sh}" "$@"); }
ts_sha() { printf '%s' "$1" | { sha256sum 2>/dev/null || shasum -a 256; } | cut -c1-64; }
ts_pin() { ts_sha "$(jq -r '.orchestrate.tests // empty' "$ts_w/.claude/project-status.json")"; }   # the pin setup records for the board's command
# a lane's environment: HEFESTO_TRUSTED_TOP, and the pin setup would have written (TS_PIN overrides it; TS_PIN="" → none)
ts_slt() { local p="${TS_PIN-$(ts_pin)}"; (cd "$ts_w" && ts_env HEFESTO_TRUSTED_TOP="$ts_w" ${p:+"HEFESTO_TESTS_SHA=$p"} bash "${TS_SL:-$REPO/hooks/session-launch.sh}" "$@"); }
ts_bg() { (cd "$ts_w" && exec env -u CLAUDE_CODE_SESSION_ID PATH="$ts_t/bin:$PATH" HEFESTO_GH_BIN="$TS_GH" CLAUDE_CONFIG_DIR="$ts_t/cfg" bash "${TS_SL:-$REPO/hooks/session-launch.sh}" verify "$1") >/dev/null 2>&1 & }   # $! is the launcher (owner.pid)
ts_j() { jq -e "${@:2}" "$ts_ld/$1.json" >/dev/null 2>&1; }   # ts_j <id> [--arg …] <jq test>
ts_put() { jq "$2" "$ts_ld/$1.json" > "$ts_t/e.tmp" && mv "$ts_t/e.tmp" "$ts_ld/$1.json"; }
ts_snap() { cksum < "$ts_ld/$1.json" > "$ts_t/snap.ck"; ls -a "$ts_ld" > "$ts_t/snap.ls"; }
ts_same() { [ "$(cksum < "$ts_ld/$1.json")" = "$(cat "$ts_t/snap.ck")" ] && [ "$(ls -a "$ts_ld")" = "$(cat "$ts_t/snap.ls")" ]; }
ts_calls() { touch "$ts_t/claude.calls"; wc -l < "$ts_t/claude.calls" | tr -d ' '; }   # one line per session (a prompt spans many)
ts_tev() { jq -r '[.verdicts[] | select(.gate == "tests")][-1].evidence // ""' "$ts_ld/$1.json"; }   # the latest tests evidence
ts_left() { local f; for f in "$XDG_CACHE_HOME"/hefesto/runs/*/"$1".*.child "$XDG_CACHE_HOME"/hefesto/runs/*/"$1".*.tests; do [ ! -e "$f" ] || echo "$f"; done; }   # per-run files left behind
ts_waitf() { local i=0; while [ ! -e "$1" ] && [ "$i" -lt "$2" ]; do sleep 0.1; i=$((i + 1)); done; [ -e "$1" ]; }   # <file> <tenths>
jq -nc '{session_id: "ts", total_cost_usd: 0, structured_output: {summary: "VERIFIER", verdicts: [{gate: "verify", verdict: "PASS"}, {gate: "review", verdict: "PASS"}, {gate: "quality", verdict: "PASS"}, {gate: "scan", verdict: "PASS"}]}}' > "$ts_t/result.json"
ts_mkmut() { rm -rf "$ts_t/mut"; mkdir -p "$ts_t/mut"; local f; for f in "$REPO"/hooks/*; do ln -s "$f" "$ts_t/mut/$(basename "$f")"; done; TS_SL="$ts_t/mut/session-launch.sh"; }
ts_mut() { # ts_mut <hook file> <sed script>: the scratch copy with that file mutated (0), or bad + 1
  ts_mkmut; rm -f "$ts_t/mut/$1"; sed "$2" "$REPO/hooks/$1" > "$ts_t/mut/$1"; chmod +x "$ts_t/mut/$1"
  cmp -s "$REPO/hooks/$1" "$ts_t/mut/$1" && { bad "single-lane-driver mutation did not apply to $1: $2"; return 1; }; return 0
}
ts_unmut() { unset TS_SL; }
ts_survived() { bad "mutation survived: $1 (single-lane-driver/FR-014 single-lane-driver/FR-015)"; }
mut_helper ts_survived   # suite-tiers: judges a mutant; called only inside registered blocks

# --- SC-008: a red suite and a timeout are verify FAILs — no verifier, exit 0, reworked; the board's command runs ------
x_fail=0
ts_red='for i in $(seq 1 60); do echo "LINE-$i-xxxxxxxxxxxxxxxxxxxx"; done; echo MAIN > '"$ts_t/which"'; exit 3'
ts_red_case() { # ts_red_case <id>: a red suite in the board config; the worktree's own copy names a green one
  ts_wt "$1"; rm -f "$ts_t/which"; ts_cfgt "$ts_red"
  jq -nc --arg c "echo WT > $ts_t/which; exit 0" '{name: "app", orchestrate: {tests: $c}}' > "$ts_w/.claude/worktrees/$1/.claude/project-status.json"
  ts_c0="$(ts_calls)"; ts_rc=0; ts_o="$(ts_sl verify "$1" 2>&1)" || ts_rc=$?
}
ts_red_case TS-A
[ "$ts_rc" = 0 ] || { bad "a verify whose suite fails must exit 0 like any transcribed FAIL (single-lane-driver/FR-014) — rc $ts_rc: $(tail -c 400 <<<"$ts_o")"; x_fail=1; }
[ "$(cat "$ts_t/which" 2>/dev/null)" = MAIN ] || { bad "the command of the resolved board config runs, never the worktree's copy (single-lane-driver/FR-015) — ran: $(cat "$ts_t/which" 2>/dev/null)"; x_fail=1; }
[ "$(ts_calls)" = "$ts_c0" ] || { bad "a red suite starts no verifier session (single-lane-driver/FR-014)"; x_fail=1; }
ts_j TS-A '.phase == "implement" and .owner == null and (.reworks | length) == 1 and .runs[-1].role == "verify" and .runs[-1].exit == 3 and .runs[-1].usd == 0
  and ([.verdicts[] | select(.gate == "tests" and .verdict == "FAIL")] | length) == 1 and ([.verdicts[] | select(.gate != "tests")] | length) == 0' \
  || { bad "a red suite: run recorded (verify, exit 3, usd 0), one tests FAIL and no other verdict (no review/kind synthesis), reworked to implement (single-lane-driver/FR-014) — got: $(jq -c '{phase, owner, reworks, runs, verdicts}' "$ts_ld/TS-A.json" | head -c 600)"; x_fail=1; }
ts_ev="$(ts_tev TS-A)"
{ [ "${ts_ev%%$'\n'*}" = "exit 3" ] && [ "${#ts_ev}" -le 500 ] && grep -qF 'LINE-60-xxxxxxxxxxxxxxxxxxxx' <<<"$ts_ev" && ! grep -qF 'LINE-21-' <<<"$ts_ev"; } \
  || { bad "the tests evidence: 'exit 3', then the end of the output, at most 500 characters (single-lane-driver/FR-014) — got ${#ts_ev} chars: $(head -c 200 <<<"$ts_ev")"; x_fail=1; }
{ grep -qF '### tests — FAIL' "$ts_ld/TS-A.rework-1.md" && grep -qF 'LINE-60-' "$ts_ld/TS-A.rework-1.md"; } 2>/dev/null \
  || { bad "the rework brief carries the tests FAIL and its output as data (single-lane-driver/FR-014) — got: $(head -c 300 "$ts_ld/TS-A.rework-1.md" 2>&1)"; x_fail=1; }
[ -z "$(ts_left TS-A)" ] || { bad "the per-run files (.child, .tests) are removed on the FAIL exit (single-lane-driver/FR-014) — left: $(ts_left TS-A)"; x_fail=1; }
# the timeout: tests_timeout_min's floor is a minute, so the scratch hooks folder holds a run-bounded.sh shim
# (ScaledRunBounded) that records the bound it was given and execs the REAL run-bounded.sh with 1 s (-k 1): the suite
# sleeps, then would exit 0 — only the bound turns it into 124 (verifier round 1: a suite that exited 124 itself kept
# this green with run-bounded.sh removed)
ts_rbshim() { # the scratch hooks folder (ts_mkmut, or a ts_mut one) with run-bounded.sh replaced by the shim
  rm -f "$ts_t/mut/run-bounded.sh" "$ts_t/rb.args"
  printf '#!/bin/bash\nprintf "%%s\\n" "$1 $2 $3" > %q\nexec %q -k 1 1 "${@:4}"\n' "$ts_t/rb.args" "$REPO/hooks/run-bounded.sh" > "$ts_t/mut/run-bounded.sh"
  chmod +x "$ts_t/mut/run-bounded.sh"
}
ts_slow='for i in $(seq 1 60); do echo "L$i"; done; sleep 6; exit 0'
ts_to_case() { ts_wt "$1"; ts_cfgt "$ts_slow" '{"tests_timeout_min": 1}'; ts_c0="$(ts_calls)"; ts_rc=0; ts_sl verify "$1" >/dev/null 2>&1 || ts_rc=$?; }
ts_mkmut; ts_rbshim; ts_to_case TS-B; ts_unmut
ts_ev="$(ts_tev TS-B)"
{ [ "$ts_rc" = 0 ] && [ "$(ts_calls)" = "$ts_c0" ] && [ "$(cat "$ts_t/rb.args" 2>/dev/null)" = "-k 30 60" ] && ts_j TS-B '.phase == "implement" and .runs[-1].exit == 124' \
  && [ "${ts_ev%%$'\n'*}" = "timed out after 1 min (exit 124)" ] && grep -qx 'L60' <<<"$ts_ev" && ! grep -qx 'L20' <<<"$ts_ev"; } \
  || { bad "a timeout: the suite runs under run-bounded.sh -k 30 <tests_timeout_min × 60>, whose 124 means no verifier, exit 0, run exit 124, reworked, the evidence naming the timeout over the last 40 lines only (single-lane-driver/FR-014) — rc $ts_rc, bound '$(cat "$ts_t/rb.args" 2>/dev/null)', got: $(head -c 300 <<<"$ts_ev") / $(jq -c '{phase, runs}' "$ts_ld/TS-B.json" | head -c 300)"; x_fail=1; }
if mut_begin hooks/session-launch-tests.sh "tier 1: the run-bounded.sh bound dropped"; then
  if ts_mut session-launch-tests.sh 's/"\$HERE\/run-bounded.sh" -k 30 "\$((TESTS_MIN \* 60))" //'; then
    ts_rbshim; ts_to_case TS-B1; ts_j TS-B1 '.runs[0].exit == 124' && ts_survived "the run-bounded.sh bound dropped, yet the slow suite timed out"
  fi; ts_unmut
  mut_end; fi
# mutations: the config read from the worktree; the FAIL not reworked; the TESTS_ONLY guard dropped (review synthesized)
if mut_begin hooks/session-launch-tests.sh "tier 1: the config read from the worktree"; then
  if ts_mut session-launch-tests.sh 's/TESTS_CMD="\$(cfg /TESTS_CMD="$(CONFIG="$WORKTREE\/.claude\/project-status.json" cfg /'; then
    ts_red_case TS-A1; [ "$(cat "$ts_t/which" 2>/dev/null)" = WT ] || ts_survived "the command read from the worktree, yet the worktree's command did not run"
  fi; ts_unmut
  mut_end; fi
if mut_begin hooks/session-launch-tests.sh "tier 1: the tests FAIL not reworked"; then
  if ts_mut session-launch-tests.sh 's/TESTS_ONLY=1 transcribe /"$LEDGER" block "$ID" --kind verdict >\/dev\/null /'; then
    ts_red_case TS-A2; ts_j TS-A2 '.phase == "verify" and .blocked_on.kind == "verdict"' || ts_survived "the tests FAIL not reworked, yet the entry did not stay blocked in verify"
  fi; ts_unmut
  mut_end; fi
if mut_begin hooks/session-launch.sh "tier 1: the TESTS_ONLY guard dropped (review synthesized)"; then
  if ts_mut session-launch.sh 's/if \[ -z "\${TESTS_ONLY:-}" \] \&\& ! jq/if ! jq/'; then
    ts_red_case TS-A3; ts_j TS-A3 '[.verdicts[] | select(.gate == "review")] | length == 0' && ts_survived "the review synthesis ran on a tests FAIL, yet no review verdict was recorded"
  fi; ts_unmut
  mut_end; fi
[ "$x_fail" -eq 0 ] && ok "SC-008: a red suite and a timeout (124 from run-bounded.sh's bound, its value tests_timeout_min × 60) record gate tests FAIL (the last 40 lines, ≤500 chars, the cause first), the run (exit, usd 0), no verifier session, exit 0, reworked with the output in the brief; the board's command runs, not the worktree's copy; per-run files removed (single-lane-driver/FR-014 single-lane-driver/FR-015)"

# --- SC-008: a malformed orchestrate.tests or tests_timeout_min is refused before the claim, naming the value ---------
x_fail=0; ts_wt TS-C
ts_refused() { # ts_refused <config JSON> <expected text> <value as named>: non-zero, named, entry byte-identical, no session
  printf '{"name":"app","orchestrate":%s}\n' "$1" > "$ts_w/.claude/project-status.json"; ts_snap TS-C; ts_c0="$(ts_calls)"
  ts_o="$(ts_sl verify TS-C 2>&1)" && { bad "orchestrate $1 must refuse the verify launch (single-lane-driver/FR-015)"; x_fail=1; }
  { grep -qF -- "$2" <<<"$ts_o" && grep -qF -- "got $3" <<<"$ts_o" && ts_same TS-C && [ "$(ts_calls)" = "$ts_c0" ]; } \
    || { bad "orchestrate $1: refused before the claim naming '$3' and the expected shape, entry byte-identical (single-lane-driver/FR-015) — got: $(tail -c 300 <<<"$ts_o")"; x_fail=1; }
}
ts_shape='orchestrate.tests must be a non-empty single-line string'
for ts_v in '"a\nb"' '"a\rb"' 42 '["x"]' '""' '"  "' false '{}'; do ts_refused "{\"tests\": $ts_v}" "$ts_shape" "$ts_v"; done
ts_shape='orchestrate.tests_timeout_min must be a whole number of minutes from 1 to 240 (default 30)'
for ts_v in 0 241 '"x"' 1.5 -3 '"30"'; do ts_refused "{\"tests\": \"true\", \"tests_timeout_min\": $ts_v}" "$ts_shape" "'$ts_v'"; done
ts_cfg '{"tests": "true", "tests_timeout_min": 240}'; ts_sl verify TS-C --dry-run >/dev/null 2>&1 || { bad "tests_timeout_min 240 is accepted (single-lane-driver/FR-015)"; x_fail=1; }
# mutation: the refusal moved after the claim — the claim (and attempt) are written before it dies
if mut_begin hooks/session-launch.sh "tier 1: the tests-config refusal moved after the claim"; then
  ts_entry TS-C
  if ts_mut session-launch.sh $'s/verify_rounds_check; tests_config_check /verify_rounds_check /\n/^CLERR=/a\\\n[ "$ROLE" != verify ] || tests_config_check'; then
    printf '{"name":"app","orchestrate":{"tests":"true","tests_timeout_min":241}}\n' > "$ts_w/.claude/project-status.json"; ts_snap TS-C
    ts_o="$(ts_sl verify TS-C 2>&1)"; { ! ts_same TS-C && grep -qF "got '241'" <<<"$ts_o"; } || ts_survived "the tests-config refusal after the claim, yet the entry stayed byte-identical (or nothing refused)"
  fi; ts_unmut
  mut_end; fi
[ "$x_fail" -eq 0 ] && ok "SC-008: orchestrate.tests multi-line, with a CR, a number, a list, empty, blank, false or an object, and tests_timeout_min 0, 241, \"x\", 1.5, -3 or \"30\" refuse the verify launch before the claim, naming the value and the shape, entry and folder byte-identical, no session; 240 accepted (single-lane-driver/FR-015)"

# --- SC-016: PASS starts the verifier; the suite runs in a lane's environment too, with the worker's -----------------
x_fail=0
ts_envcmd='printf "%s|%s|%s\n" "${HEFESTO_WORKER:-}" "${XDG_CACHE_HOME:-}" "$PWD" > '"$ts_t/suite.env"
ts_pass_case() { # ts_pass_case <id> <runner>: a green suite that records its environment, then the verifier
  ts_wt "$1"; rm -f "$ts_t/suite.env"; ts_cfgt "$ts_envcmd" '{"min_free_mb": 0}'; ts_c0="$(ts_calls)"; ts_rc=0
  ts_o="$("$2" verify "$1" 2>&1)" || ts_rc=$?
}
ts_pass_case TS-D ts_sl
{ [ "$ts_rc" = 0 ] && [ "$(ts_calls)" = "$((ts_c0 + 1))" ] && ts_j TS-D '.verdicts[0].gate == "tests" and .verdicts[0].verdict == "PASS" and .phase == "pr" and .owner == null'; } \
  || { bad "a green suite records gate tests PASS first, then the verifier runs and its verdicts land (single-lane-driver/FR-014) — rc $ts_rc: $(tail -c 300 <<<"$ts_o") / $(jq -c '{phase, verdicts}' "$ts_ld/TS-D.json" | head -c 400)"; x_fail=1; }
IFS='|' read -r ts_ew ts_ex ts_ep < "$ts_t/suite.env" 2>/dev/null || ts_ew="(no suite.env)"
{ [ "$ts_ew" = 1 ] && [[ "$ts_ex" == "$XDG_CACHE_HOME/hefesto/worker-cache/"* ]] && [ "$ts_ep" = "$ts_w/.claude/worktrees/TS-D" ]; } \
  || { bad "the suite runs in the verifier's cwd with the worker's environment: HEFESTO_WORKER=1 and the workers' cache (single-lane-driver/FR-014) — got: ${ts_ew:-}|${ts_ex:-}|${ts_ep:-}"; x_fail=1; }
[ -z "$(ts_left TS-D)" ] || { bad "the per-run files are removed on the PASS path (single-lane-driver/FR-014) — left: $(ts_left TS-D)"; x_fail=1; }
ts_pass_case TS-T ts_slt
{ [ "$ts_rc" = 0 ] && [ -s "$ts_t/suite.env" ] && [ "$(ts_calls)" = "$((ts_c0 + 1))" ] && ts_j TS-T '.verdicts[0].gate == "tests" and .verdicts[0].verdict == "PASS" and .phase == "pr"'; } \
  || { bad "with HEFESTO_TRUSTED_TOP set (a lane's environment, LANE_MODE 1) the headless verify still runs the suite first (single-lane-driver/FR-014) — rc $ts_rc: $(tail -c 300 <<<"$ts_o")"; x_fail=1; }
# a suite that calls a person's or the launcher's subcommand is refused as a worker (the text proves which guard)
ts_wt TS-F; ts_entry TS-S '.phase = "implement" | .blocked_on = {kind: "stall", since: "2026-11-01T00:00:00Z"}'
ts_wcmd="bash $REPO/hooks/ledger.sh unblock TS-S > $ts_t/f.out 2>&1; bash $REPO/hooks/ledger.sh rework TS-F --past-cap --by suite >> $ts_t/f.out 2>&1; exit 0"
ts_worker_case() { ts_entry TS-S '.phase = "implement" | .blocked_on = {kind: "stall", since: "2026-11-01T00:00:00Z"}'; ts_entry TS-F; rm -f "$ts_t/f.out"; ts_cfgt "$ts_wcmd"; ts_sl verify TS-F >/dev/null 2>&1; }
ts_worker_case
{ grep -qF 'ledger unblock TS-S: stall is never cleared from inside a launched worker' "$ts_t/f.out" && grep -qF 'ledger rework TS-F: never from inside a launched worker' "$ts_t/f.out" \
  && ts_j TS-S '.blocked_on.kind == "stall"'; } 2>/dev/null \
  || { bad "a suite calling ledger.sh unblock / rework is refused as a launched worker, the stall kept (single-lane-driver/FR-014) — got: $(head -c 400 "$ts_t/f.out" 2>&1)"; x_fail=1; }
# mutations: the worker env dropped from the suite (both fixtures); tier 1 skipped under HEFESTO_TRUSTED_TOP
if mut_begin hooks/session-launch-tests.sh "tier 1: the worker env dropped from the suite"; then
  if ts_mut session-launch-tests.sh 's/env "\${WORKER_ENV\[@\]}" HEFESTO_WORKER=1 //'; then
    ts_pass_case TS-D1 ts_sl; ts_ew=x; IFS='|' read -r ts_ew _ < "$ts_t/suite.env" 2>/dev/null
    [ -z "$ts_ew" ] || ts_survived "the worker env dropped from the suite, yet it did not run without HEFESTO_WORKER (saw '$ts_ew')"
    ts_worker_case; grep -qF 'stall is never cleared from inside a launched worker' "$ts_t/f.out" 2>/dev/null && ts_survived "the worker env dropped, yet the suite's unblock was refused as a worker's"
  fi; ts_unmut
  mut_end; fi
if mut_begin hooks/session-launch.sh "tier 1: skipped under HEFESTO_TRUSTED_TOP"; then
  if ts_mut session-launch.sh 's/^\[ "\$ROLE" != verify \] || tests_run_step/{ [ "$ROLE" != verify ] || [ "$LANE_MODE" = 1 ]; } || tests_run_step/'; then
    ts_pass_case TS-T1 ts_slt
    { [ "$(ts_calls)" = "$((ts_c0 + 1))" ] && ts_j TS-T1 '.phase == "pr" and all(.verdicts[]; .gate != "tests")'; } || ts_survived "tier 1 skipped under HEFESTO_TRUSTED_TOP, yet the verifier did not run without a tests verdict"
  fi; ts_unmut
  mut_end; fi
[ "$x_fail" -eq 0 ] && ok "SC-016: a green suite records gate tests PASS before the verifier, which runs; it runs in the verifier's cwd with HEFESTO_WORKER=1 and the workers' cache, from a terminal and with HEFESTO_TRUSTED_TOP set; ledger.sh unblock / rework from the suite are refused as a worker's (single-lane-driver/FR-014)"

# --- review round 2 B1 (spec D4): in lane mode orchestrate.tests runs only when hefesto-setup.sh pinned that exact string --
x_fail=0
ts_pin_case() { # ts_pin_case <id> <pin, "" for none> → ts_rc, ts_o of a lane-mode verify; the suite would create $ts_t/pinned.ran
  ts_wt "$1"; rm -f "$ts_t/pinned.ran"; ts_cfgt "touch $ts_t/pinned.ran" '{"min_free_mb": 0}'; ts_snap "$1"; ts_c0="$(ts_calls)"; ts_rc=0
  ts_o="$(TS_PIN="$2" ts_slt verify "$1" 2>&1)" || ts_rc=$?
}
ts_pin_refused() { # ts_pin_refused <label> <id>: refused before the claim naming cause and fix, entry and folder byte-identical, nothing ran
  { [ "$ts_rc" != 0 ] && grep -qF 'orchestrate.tests is not the command hefesto-setup.sh recorded' <<<"$ts_o" && grep -qF 're-run hefesto-setup.sh to accept it' <<<"$ts_o" \
    && ts_same "$2" && [ ! -e "$ts_t/pinned.ran" ] && [ "$(ts_calls)" = "$ts_c0" ]; } \
    || { bad "lane mode, $1: the verify launch is refused before the claim, naming the cause and the fix; entry and ledger folder byte-identical, the command not run, no session (single-lane-driver/FR-014 single-lane-driver/FR-015) — rc $ts_rc: $(tail -c 300 <<<"$ts_o")"; x_fail=1; }
}
ts_pin_case TS-P1 ""; ts_pin_refused "no HEFESTO_TESTS_SHA" TS-P1
ts_pin_case TS-P2 "$(ts_sha 'tests/other.sh')"; ts_pin_refused "a pin for a different string" TS-P2
ts_pin_case TS-P3 "$(ts_sha "touch $ts_t/pinned.ran")"
{ [ "$ts_rc" = 0 ] && [ -e "$ts_t/pinned.ran" ] && ts_j TS-P3 '.verdicts[0].gate == "tests" and .verdicts[0].verdict == "PASS" and .phase == "pr"'; } \
  || { bad "lane mode with the matching pin: the suite runs, tests PASS, the verifier follows (single-lane-driver/FR-014 single-lane-driver/FR-015) — rc $ts_rc: $(tail -c 300 <<<"$ts_o")"; x_fail=1; }
if mut_begin hooks/session-launch-tests.sh "tier 1: the pin comparison dropped"; then
  if ts_mut session-launch-tests.sh 's/^  \[ "\$h" = "\${HEFESTO_TESTS_SHA:-}" \] \\$/  true \\/'; then
    ts_pin_case TS-P4 ""; [ -e "$ts_t/pinned.ran" ] || ts_survived "the pin comparison dropped, yet the unpinned command did not run in lane mode"
  fi; ts_unmut
  mut_end; fi
# review round 3 B2a: a pin with the key removed from the board config — refused before the claim, never a verify with no tier 1
ts_unpinned_case() { # ts_unpinned_case <id> → ts_rc, ts_o of a lane-mode verify whose board has no orchestrate.tests, pinned all the same
  ts_wt "$1"; ts_cfg '{"min_free_mb": 0}'; ts_snap "$1"; ts_c0="$(ts_calls)"; ts_rc=0
  ts_o="$(TS_PIN="$(ts_sha "touch $ts_t/pinned.ran")" ts_slt verify "$1" 2>&1)" || ts_rc=$?
}
ts_unpinned_case TS-P5
{ [ "$ts_rc" != 0 ] && grep -qF 'orchestrate.tests was removed after hefesto-setup.sh recorded it' <<<"$ts_o" && grep -qF 're-run hefesto-setup.sh to accept it' <<<"$ts_o" \
  && ts_same TS-P5 && [ "$(ts_calls)" = "$ts_c0" ]; } \
  || { bad "lane mode, HEFESTO_TESTS_SHA set and orchestrate.tests removed: refused before the claim naming the removal and the fix, entry and folder byte-identical, no session (single-lane-driver/FR-014 single-lane-driver/FR-015) — rc $ts_rc: $(tail -c 300 <<<"$ts_o")"; x_fail=1; }
if mut_begin hooks/session-launch-tests.sh "tier 1: the removed-key refusal dropped"; then
  if ts_mut session-launch-tests.sh '/orchestrate.tests was removed after/s/|| die/|| true/'; then
    ts_unpinned_case TS-P6; [ "$(ts_calls)" != "$ts_c0" ] || ts_survived "the removed-key refusal dropped, yet no verifier ran without tier 1"
  fi; ts_unmut
  mut_end; fi
# review round 3 B2b: no hash tool on PATH — the empty hash must not equal an absent pin. tests_pin_check is called
# directly (the file sourced with a stub die, as session-launch.sh sources it), under a PATH of symlinks holding cut only
mkdir -p "$ts_t/nohash"; ln -sf "$(command -v cut)" "$ts_t/nohash/cut"
ts_nohash() { # [hooks dir] → ts_rc, ts_o of tests_pin_check in lane mode, a command set, no pin, no sha256sum/shasum
  ts_rc=0; ts_o="$(PATH="$ts_t/nohash" HEFESTO_TESTS_SHA="" "$BASH" -c 'die() { echo "$*" >&2; exit 1; }; . "$1"
    TESTS_CMD="tests/smoke.sh"; LANE_MODE=1; MODE=run; ROLE=verify; ID=TS-H; tests_pin_check; echo ACCEPTED' _ "${1:-$REPO/hooks}/session-launch-tests.sh" 2>&1)" || ts_rc=$?
}
ts_nohash
{ [ "$ts_rc" = 1 ] && grep -qF 'no SHA-256 tool on PATH' <<<"$ts_o" && ! grep -qF ACCEPTED <<<"$ts_o"; } \
  || { bad "lane mode with no hash tool on PATH: tests_pin_check refuses naming the missing tool, never accepts the empty hash as an absent pin (single-lane-driver/FR-014 single-lane-driver/FR-015) — rc $ts_rc: $(tail -c 300 <<<"$ts_o")"; x_fail=1; }
if mut_begin hooks/session-launch-tests.sh "tier 1: the empty-hash refusal dropped"; then
  if ts_mut session-launch-tests.sh '/no SHA-256 tool on PATH/s/^  \[ -n "\$h" \] || die/  true || die/'; then
    ts_nohash "$ts_t/mut"; grep -qF ACCEPTED <<<"$ts_o" || ts_survived "the empty-hash refusal dropped, yet the check did not accept an empty hash as an absent pin"
  fi; ts_unmut
  mut_end; fi
[ "$x_fail" -eq 0 ] && ok "review round 2 B1 + round 3 B2: in lane mode (HEFESTO_TRUSTED_TOP) a verify whose orchestrate.tests has no HEFESTO_TESTS_SHA pin, or a pin for another string, is refused before the claim naming the cause and the re-run of hefesto-setup.sh — entry and folder byte-identical, the command not run; the matching pin runs it; a pin whose key was removed is refused before the claim; with no sha256sum/shasum the check refuses instead of matching an absent pin; outside lane mode no pin is needed (single-lane-driver/FR-014 single-lane-driver/FR-015)"

# --- SC-016: TERM during the suite records 143 and releases; a launcher SIGKILL leaves the heartbeat on the worker ----
x_fail=0
ts_wt TS-E; ts_cfgt "echo \$\$ > $ts_t/suite.pid; exec sleep 30"; rm -f "$ts_t/suite.pid"; ts_c0="$(ts_calls)"
ts_bg TS-E; ts_lp=$!
if ts_waitf "$ts_t/suite.pid" 100; then
  kill -TERM "$(jq -r '.owner.pid // empty' "$ts_ld/TS-E.json")" 2>/dev/null; ts_rc=0; wait "$ts_lp" 2>/dev/null || ts_rc=$?; sleep 0.3
  ts_sp="$(cat "$ts_t/suite.pid")"
  { [ "$ts_rc" = 143 ] && ts_j TS-E '.owner == null and .runs[-1].exit == 143 and .runs[-1].role == "verify"' && ! kill -0 "$ts_sp" 2>/dev/null && [ "$(ts_calls)" = "$ts_c0" ] && [ -z "$(ts_left TS-E)" ]; } \
    || { bad "TERM to the launcher during the suite: exit 143 recorded, the claim released, the suite stopped, no verifier, files removed (single-lane-driver/FR-014) — rc $ts_rc, suite $(kill -0 "$ts_sp" 2>/dev/null && echo alive || echo gone): $(jq -c '{owner, runs}' "$ts_ld/TS-E.json" | head -c 300)"; x_fail=1; kill "$ts_sp" 2>/dev/null; }
else bad "the TERM fixture's suite never started (single-lane-driver/FR-014)"; x_fail=1; kill -9 "$ts_lp" 2>/dev/null; fi
# the heartbeat: a copy whose only change is the period (20 s → 1 s), so the property shows in seconds
ts_hb_sed='s/touch "\$LEASE" 2>\/dev\/null; sleep 20; done/touch "$LEASE" 2>\/dev\/null; sleep 1; done/'
ts_hb_case() { # ts_hb_case <id> [suite] → ts_hb_alive (lease renewed after the launcher's SIGKILL, entry owned by it), ts_hb_gone
  # the launcher is killed while its worker runs, or — suite — while the orchestrate.tests suite does (driver-stderr-relay/FR-008)
  local lp lease="$ts_ld/$1.lease" pidf="$ts_t/claude.pid" donef="$ts_t/claude.done"; ts_hb_alive=0; ts_hb_gone=0
  ts_wt "$1"
  if [ "${2:-}" = suite ]; then pidf="$ts_t/suite.pid"; donef="$ts_t/suite.done"; ts_cfgt "echo \$\$ > $pidf; sleep 5; touch $donef"
  else ts_cfg '{}'; echo 5 > "$ts_t/claude.sleep"; fi
  rm -f "$pidf" "$donef"
  ts_bg "$1"; lp=$!
  ts_waitf "$pidf" 100 || { bad "the heartbeat fixture's ${2:-worker} never started (single-lane-driver/FR-014)"; x_fail=1; kill -9 "$lp" 2>/dev/null; rm -f "$ts_t/claude.sleep"; return; }
  kill -9 "$(jq -r '.owner.pid // empty' "$ts_ld/$1.json")" 2>/dev/null; wait "$lp" 2>/dev/null
  touch -t 202601010000 "$lease"; sleep 2.5
  [ -n "$(find "$lease" -mmin -1 2>/dev/null)" ] && ts_j "$1" --argjson p "$lp" '.owner.pid == $p' && ts_hb_alive=1
  ts_waitf "$donef" 100; sleep 1.5; touch -t 202601010000 "$lease"; sleep 2.5
  [ -z "$(find "$lease" -mmin -1 2>/dev/null)" ] && ts_hb_gone=1
  rm -f "$ts_t/claude.sleep"; ts_put "$1" '.owner = null'
}
if ts_mut session-launch.sh "$ts_hb_sed"; then
  ts_hb_case TS-K
  [ "$ts_hb_alive" = 1 ] || { bad "SIGKILL of the launcher (owner.pid) while the worker runs: the heartbeat keeps the lease fresh and the entry owned (single-lane-driver/FR-014)"; x_fail=1; }
  [ "$ts_hb_gone" = 1 ] || { bad "once the worker ends, the orphaned heartbeat stops renewing the lease (single-lane-driver/FR-014)"; x_fail=1; }
  ts_c0="$(ts_calls)"; ts_hb_case TS-KS suite
  { [ "$ts_hb_alive" = 1 ] && [ "$(ts_calls)" = "$ts_c0" ]; } || { bad "SIGKILL of the launcher while the orchestrate.tests suite runs: the heartbeat keeps the lease fresh and the entry owned, no verifier starts (driver-stderr-relay/FR-008)"; x_fail=1; }
  [ "$ts_hb_gone" = 1 ] || { bad "once the suite ends, the orphaned heartbeat stops renewing the lease (driver-stderr-relay/FR-008)"; x_fail=1; }
else x_fail=1; fi; ts_unmut
if mut_begin hooks/session-launch.sh "tier 1: the heartbeat watching the launcher pid only"; then
  if ts_mut session-launch.sh "$ts_hb_sed;"'s/kill -0 "\$\$" 2>\/dev\/null || { c=.*; }; do touch/kill -0 "$$" 2>\/dev\/null; do touch/'; then
    ts_hb_case TS-K1; [ "$ts_hb_alive" = 1 ] && ts_survived "the heartbeat watching \$\$ only, yet the lease stayed fresh after the launcher's SIGKILL"
  fi; ts_unmut
  mut_end; fi
if mut_begin hooks/session-launch-tests.sh "tier 1: the suite's pid never written for the heartbeat"; then
  if ts_mut session-launch-tests.sh 's/ echo "\$CHILD" > "\$CHILDF";//'; then   # two scratch files change: the period too, as above
    rm -f "$ts_t/mut/session-launch.sh"; sed "$ts_hb_sed" "$REPO/hooks/session-launch.sh" > "$ts_t/mut/session-launch.sh"
    ts_hb_case TS-KS1 suite; [ "$ts_hb_alive" = 1 ] && ts_survived "the suite's pid never written, yet the lease stayed fresh after the launcher's SIGKILL"
  fi; ts_unmut
  mut_end; fi
[ "$x_fail" -eq 0 ] && ok "SC-016: TERM to the launcher during the suite records exit 143, releases the claim and stops the suite; SIGKILL of the launcher leaves the heartbeat renewing the lease while the worker, or the suite, runs and stopping once it ends (single-lane-driver/FR-014 driver-stderr-relay/FR-008)"

# --- code review B1: TESTS_ONLY in the caller's environment never skips the verifier's required-gate synthesis --------
x_fail=0
ts_inh_case() { # ts_inh_case <id>: no tests step, a verifier that reports no verdict, launched with TESTS_ONLY=1 inherited
  ts_wt "$1"; ts_cfg '{}'; cp "$ts_t/result.json" "$ts_t/result.keep"
  jq -nc '{session_id: "ts", total_cost_usd: 0, structured_output: {summary: "VERIFIER", verdicts: []}}' > "$ts_t/result.json"
  (cd "$ts_w" && ts_env TESTS_ONLY=1 bash "${TS_SL:-$REPO/hooks/session-launch.sh}" verify "$1") >/dev/null 2>&1
  mv "$ts_t/result.keep" "$ts_t/result.json"
}
ts_inh_case TS-I
ts_j TS-I '.phase == "implement" and (.reworks | length) == 1 and ([.verdicts[] | select(.gate == "review" and .verdict == "FAIL")] | length) == 1' \
  || { bad "a verify launched with TESTS_ONLY=1 in the caller's environment and a verifier reporting no verdict records review FAIL and is reworked to implement, never pr (single-lane-driver/FR-014) — got: $(jq -c '{phase, reworks, verdicts}' "$ts_ld/TS-I.json" | head -c 400)"; x_fail=1; }
if mut_begin hooks/session-launch.sh "tier 1: TESTS_ONLY left uninitialised"; then
  if ts_mut session-launch.sh 's/; TESTS_ONLY=""   # TESTS_ONLY: never the caller/   # /'; then
    ts_inh_case TS-I1; ts_j TS-I1 '.phase == "implement"' && ts_survived "TESTS_ONLY left uninitialised, yet the inherited value did not skip the review synthesis"
  fi; ts_unmut
  mut_end; fi
[ "$x_fail" -eq 0 ] && ok "a verify launch whose caller carries TESTS_ONLY=1 still synthesizes the missing review verdict as FAIL and reworks to implement (single-lane-driver/FR-014)"

# --- SC-012 / SC-006 static: the orchestrator runs the driver; setup excludes it, byte for byte; no person-only call --
# sc_: a temp project and HOME (no profile: the clone is the one root), setup run as a person runs it from a terminal;
# a setup mutant sits beside the real script (from a temp folder setup trusts no root — tests/smoke.sh's l3_su_mut).
sc_t="$(cd "$(mktemp -d)" && pwd -P)"; sc_p="$sc_t/p"; sc_home="$sc_t/home"
SC_SUM_FILE="$REPO/hooks/.smoke-mut-driver-setup.sh"
mkdir -p "$sc_home" && git init -q -b main "$sc_p" && git -C "$sc_p" -c user.email=t@t -c user.name=t commit -q --allow-empty -m init && mkdir -p "$sc_p/.claude"
SC_F="$sc_p/.claude/settings.local.json"
sc_su() { (cd "$sc_p" && HOME="$sc_home" CLAUDE_CONFIG_DIR='' env -u CLAUDE_PLUGIN_ROOT bash "${SC_SU:-$REPO/hooks/hefesto-setup.sh}" "$@"); }
sc_su_mut() { sed "$1" "$REPO/hooks/hefesto-setup.sh" > "$SC_SUM_FILE"; SC_SU="$SC_SUM_FILE"
  cmp -s "$REPO/hooks/hefesto-setup.sh" "$SC_SUM_FILE" && { bad "single-lane-driver setup mutation did not apply: $1 (single-lane-driver/FR-016)"; return 1; }; return 0; }
sc_su_restore() { rm -f -- "${SC_SUM_FILE:?}"; SC_SU=""; }
sc_fresh() { printf '{"permissions":{"allow":["Bash(ls)"]},"sandbox":{"excludedCommands":["docker *","/gone/hooks/lane-driver.sh *"]}}\n' > "$SC_F"; }
sc_step3() { sed -n '/^3\. \*\*Send each stage its work\.\*\*/,/^4\. \*\*Publish and escalate\*\*/p' "$1"; }
sc_orch_check() { # $1 a hef.orchestrate.md → empty when step 3 runs the driver and states its exit rules, else what is missing
  local s3 n; s3="$(sc_step3 "$1")"
  [ -n "$s3" ] || { echo "no step 3 (Send each stage its work … Publish and escalate)"; return; }
  for n in '`${CLAUDE_PLUGIN_ROOT}/hooks/lane-driver.sh run`' 'run_in_background: true' 'timeout: 7200000' 'next --stage deploy' \
      'exit 0 → its `⏸`/`✖` lines go to step 2' 'Start the driver again only when that step 2 recorded a decision or the deploy launch changed' \
      'exit 1 → report its stderr as a failure; start none' 'exit 75 → another driver holds the lock: name the holder it printed; start none' \
      'timed out or was killed → start it once more'; do
    grep -qF -- "$n" <<<"$s3" || echo "step 3 lacks: $n"
  done
  n="$(cat "$1")"; grep -qF '`deploy`: `${CLAUDE_PLUGIN_ROOT}/hooks/session-launch.sh deploy <id>`' <<<"$n" || echo "the deploy launch is gone"
}
sc_driver_check() { # $1 a lane-driver.sh → empty when no code line calls a person-only ledger subcommand or gh pr merge
  [ -f "$1" ] || { echo "$1 is missing"; return; }
  local code; code="$(grep -vE '^[[:space:]]*#' "$1" | sed -E 's/[[:space:]]+#.*$//')"   # comments are not calls
  grep -nE '("\$\{?LEDGER\}?"|ledger\.sh)[[:space:]]+(unblock|answer|revise|approve|release|rework|forward|automerge|merge-auto)([[:space:]"]|$)' <<<"$code"
  grep -nE '("\$\{?LEDGER\}?"|ledger\.sh)[[:space:]]+record([[:space:]].*)?--reviewed-by-human' <<<"$code"
  grep -nE '(^|[^[:alnum:]_-])gh[[:space:]]+pr[[:space:]]+merge' <<<"$code"
}
sc_setup_check() { # → empty when the setup file holds the driver's allow rule and exclusion for $sc_cmd, byte for byte
  jq -r --arg a "Bash(${sc_cmd% run}:*)" --arg x "${sc_cmd% run} *" '
    [ (if (.permissions.allow // []) | index([$a]) then empty else "no allow rule \($a)" end),
      (if (.sandbox.excludedCommands // []) | index([$x]) then empty else "no sandbox.excludedCommands entry \($x)" end),
      (if (.sandbox.excludedCommands // []) | index(["/gone/hooks/lane-driver.sh *"]) then "the exclusion for a missing driver file stayed" else empty end)
    ] | join("; ")' "$SC_F" 2>/dev/null || echo "unreadable $SC_F"
}
sc_removed() { jq -e '[(.permissions.allow // [])[], (.sandbox.excludedCommands // [])[] | strings | select(contains("lane-driver.sh"))] | length == 0' "$SC_F" >/dev/null 2>&1; }
sc_noexcl() { jq '.sandbox.excludedCommands -= [.sandbox.excludedCommands[] | select(contains("lane-driver.sh"))]' "$SC_F" > "$sc_t/x" && cp "$sc_t/x" "$SC_F"; }
sc_mut_red() { # $1 what was mutated, $2 the check's output → nothing when the check went red (caught), or bad
  [ -n "$2" ] || bad "mutation survived: $1 (single-lane-driver/FR-016 single-lane-driver/FR-011)"; }
mut_helper sc_mut_red   # suite-tiers: judges a mutant; called only inside registered blocks

x_fail=0
sc_r="$(sc_orch_check "$REPO/commands/hef.orchestrate.md")"
[ -z "$sc_r" ] && ok "SC-012: hef.orchestrate.md step 3 runs lane-driver.sh run in the background (timeout 7200000), keeps the deploy launch, and states the exit rules 0 / 1 / 75 / timed out (single-lane-driver/FR-016)" \
  || { bad "SC-012 (single-lane-driver/FR-016): $sc_r"; x_fail=1; }
sc_cmd="$(grep -oE '\$\{CLAUDE_PLUGIN_ROOT\}/hooks/lane-driver\.sh run' "$REPO/commands/hef.orchestrate.md")"; sc_cmd="${sc_cmd%%$'\n'*}"; sc_cmd="${sc_cmd/\$\{CLAUDE_PLUGIN_ROOT\}/$REPO}"
[ "$sc_cmd" = "$REPO/hooks/lane-driver.sh run" ] || { bad "SC-012: the orchestrator's driver command, with the clone as CLAUDE_PLUGIN_ROOT, is '$sc_cmd' (single-lane-driver/FR-016)"; x_fail=1; }
sc_fresh; sc_o="$(sc_su 2>&1)"; sc_r="$(sc_setup_check)"
[ -z "$sc_r" ] && ok "SC-012: setup writes the driver's allow rule and sandbox exclusion matching '$sc_cmd' byte for byte, and drops an exclusion for a missing driver file (single-lane-driver/FR-016)" \
  || { bad "SC-012 (single-lane-driver/FR-016): $sc_r — setup said: $(tail -3 <<<"$sc_o")"; x_fail=1; }
sc_noexcl; sc_o="$(sc_su --check 2>&1)"
grep -qF 'the lane driver allow rule and sandbox exclusion' <<<"$sc_o" && ok "SC-012: --check names a missing driver exclusion (single-lane-driver/FR-016)" \
  || { bad "SC-012: --check must name the lane driver's missing exclusion (single-lane-driver/FR-016): $sc_o"; x_fail=1; }
sc_su >/dev/null 2>&1; sc_su --remove >/dev/null 2>&1
sc_removed && jq -e '.permissions.allow == ["Bash(ls)"]' "$SC_F" >/dev/null 2>&1 \
  && ok "SC-012: after hefesto-setup.sh --remove no allow rule and no sandbox.excludedCommands entry names lane-driver.sh; the person's rule stays (single-lane-driver/FR-016)" \
  || { bad "SC-012 (single-lane-driver/FR-016): --remove left the driver's rules: $(jq -c '{a: .permissions.allow, x: .sandbox.excludedCommands}' "$SC_F" | head -c 400)"; x_fail=1; }
sc_r="$(sc_driver_check "$REPO/hooks/lane-driver.sh")"
[ -z "$sc_r" ] && ok "SC-006: lane-driver.sh calls no person-only ledger subcommand and no gh pr merge (single-lane-driver/FR-011)" \
  || { bad "SC-006 (single-lane-driver/FR-011): lane-driver.sh: $sc_r"; x_fail=1; }
printf '#!/bin/bash\n# the driver never runs "$LEDGER" unblock, never gh pr merge\necho ok   # nor "$LEDGER" rework here\n' > "$sc_t/comment-only.sh"
sc_r="$(sc_driver_check "$sc_t/comment-only.sh")"
[ -z "$sc_r" ] || { bad "SC-006: the static check must not count a comment as a call (single-lane-driver/FR-011): $sc_r"; x_fail=1; }

# mutations (constitution 3, SC-005): each must turn its check red
if mut_begin commands/hef.orchestrate.md "static: hef.orchestrate.md without the driver line"; then
  sed 's|hooks/lane-driver.sh run|hooks/session-launch.sh run|' "$REPO/commands/hef.orchestrate.md" > "$sc_t/orch-a.md"
  sc_mut_red "hef.orchestrate.md without the driver line" "$(sc_orch_check "$sc_t/orch-a.md")"
  mut_end; fi
if mut_begin commands/hef.orchestrate.md "static: hef.orchestrate.md without the exit-75 rule"; then
  grep -vF 'exit 75 → another driver holds the lock' "$REPO/commands/hef.orchestrate.md" > "$sc_t/orch-b.md"
  sc_mut_red "hef.orchestrate.md without the exit-75 rule" "$(sc_orch_check "$sc_t/orch-b.md")"
  mut_end; fi
if mut_begin hooks/lane-driver.sh "static: lane-driver.sh calling the ledger unblock"; then
  { cat "$REPO/hooks/lane-driver.sh" 2>/dev/null; printf '  drv_call "$LEDGER" unblock "$id" || return 1\n'; } > "$sc_t/driver-a.sh"
  sc_mut_red "lane-driver.sh calling \"\$LEDGER\" unblock" "$(sc_driver_check "$sc_t/driver-a.sh")"
  mut_end; fi
if mut_begin hooks/hefesto-setup.sh "setup: without the driver allow rule"; then
  if sc_su_mut 's/allow+=("Bash(\$h\/lane-driver.sh:\*)"); //'; then
    sc_fresh; sc_su >/dev/null 2>&1; sc_mut_red "setup without the driver allow rule" "$(sc_setup_check)"; fi; sc_su_restore
  mut_end; fi
if mut_begin hooks/hefesto-setup.sh "setup: exclusion validation without the driver"; then
  if sc_su_mut 's/|\*\/hooks\/lane-driver.sh\\ \\\*) f=/) f=/'; then
    sc_fresh; sc_su >/dev/null 2>&1; sc_mut_red "setup's exclusion validation without the driver" "$(sc_setup_check)"; fi; sc_su_restore
  mut_end; fi
if mut_begin hooks/hefesto-setup.sh "setup: lane-driver dropped from the ours matcher"; then
  if sc_su_mut 's/session-launch|lane-driver|speckit-helper/session-launch|speckit-helper/'; then
    sc_fresh; sc_su >/dev/null 2>&1; sc_su --remove >/dev/null 2>&1; sc_mut_red "lane-driver dropped from setup's ours matcher" "$(sc_removed || echo left)"; fi; sc_su_restore
  mut_end; fi
if mut_begin hooks/hefesto-setup.sh "setup: --check without the driver line"; then
  if sc_su_mut 's/(if \$drv == 0 or /(if true or /'; then
    sc_fresh; sc_su >/dev/null 2>&1; sc_noexcl; sc_o="$(sc_su --check 2>&1)"
    sc_mut_red "setup --check without the driver line" "$(grep -qF 'the lane driver allow rule' <<<"$sc_o" || echo 'not named')"; fi; sc_su_restore
  mut_end; fi

# --- review round 2 B1: setup pins orchestrate.tests (env HEFESTO_TESTS_SHA), replaces it on a re-run, --check names a
# stale one, --remove takes it out; no key, no pin
x_fail=0; SC_CFG="$sc_p/.claude/project-status.json"
sc_tests() { jq -nc --arg c "$1" '{name: "p", orchestrate: (if $c == "" then {} else {tests: $c} end)}' > "$SC_CFG"; }   # "" → no key
sc_pinv() { jq -r '.env.HEFESTO_TESTS_SHA // "none"' "$SC_F" 2>/dev/null; }
sc_fresh; sc_tests 'tests/smoke.sh --fast'; sc_su >/dev/null 2>&1
[ "$(sc_pinv)" = "$(ts_sha 'tests/smoke.sh --fast')" ] || { bad "setup writes env HEFESTO_TESTS_SHA = the sha256 of orchestrate.tests (single-lane-driver/FR-015) — got $(sc_pinv)"; x_fail=1; }
sc_tests 'tests/other.sh'; sc_o="$(sc_su --check 2>&1)"
grep -qF 'the orchestrate.tests pin (HEFESTO_TESTS_SHA' <<<"$sc_o" || { bad "setup --check names a pin that no longer matches orchestrate.tests (single-lane-driver/FR-015) — got: $(tail -c 300 <<<"$sc_o")"; x_fail=1; }
sc_su >/dev/null 2>&1; [ "$(sc_pinv)" = "$(ts_sha 'tests/other.sh')" ] || { bad "a setup re-run replaces the pin with the current command's (single-lane-driver/FR-015) — got $(sc_pinv)"; x_fail=1; }
sc_tests ''; sc_su >/dev/null 2>&1; [ "$(sc_pinv)" = none ] || { bad "with no orchestrate.tests setup writes no pin, and a re-run takes the old one out (single-lane-driver/FR-015) — got $(sc_pinv)"; x_fail=1; }
sc_tests 'tests/smoke.sh'; sc_su >/dev/null 2>&1; sc_su --remove >/dev/null 2>&1; [ "$(sc_pinv)" = none ] || { bad "setup --remove takes the pin out (single-lane-driver/FR-015) — got $(sc_pinv)"; x_fail=1; }
if mut_begin hooks/hefesto-setup.sh "setup: without the tests pin"; then
  if sc_su_mut 's/  + (if \$ts != "" then {HEFESTO_TESTS_SHA: \$ts} else {} end)$/  + {}/'; then
    sc_fresh; sc_tests 'tests/smoke.sh'; sc_su >/dev/null 2>&1; sc_mut_red "setup without the tests pin" "$([ "$(sc_pinv)" = "$(ts_sha 'tests/smoke.sh')" ] || echo 'no pin')"; fi; sc_su_restore
  mut_end; fi
rm -f "$SC_CFG"
[ "$x_fail" -eq 0 ] && ok "review round 2 B1: hefesto-setup.sh writes env HEFESTO_TESTS_SHA (the sha256 of orchestrate.tests), replaces it on a re-run, writes none without the key, --check names a stale pin, --remove takes it out (single-lane-driver/FR-014 single-lane-driver/FR-015)"

# --- code review B3: in a --lanes project lane-guard gives lane-driver.sh session-launch.sh's treatment; a scope refuses both
# Hand-written session records (smoke-lane-grants.sh's model) whose excluded list holds the driver, as setup writes it.
x_fail=0; mkdir -p "$HOME/.cache/hefesto/sessions"
for ts_r in orchestrator deploy; do
  jq -nc --arg r "$ts_r" --arg h "$REPO/hooks" --arg l "$ts_ld" '{title: "repo-\($r)", role: $r, name: "repo-\($r)", lanes: true, worker: false, ledger: $l,
    excluded: ["gh *", "\($h)/ledger.sh *", "\($h)/session-launch.sh *", "\($h)/lane-driver.sh *"]}' > "$HOME/.cache/hefesto/sessions/sid-sld-$ts_r-0001.json"
done
ts_gd() { # ts_gd <lane> <command> [hook] → deny | allow | none (lane-guard's decision for that lane's Bash call)
  local o; o="$(jq -nc --arg c "$2" --arg s "sid-sld-$1-0001" --arg d "$ts_t" '{tool_name: "Bash", tool_input: {command: $c}, session_id: $s, cwd: $d}' | bash "${3:-$REPO/hooks/lane-guard.sh}" 2>/dev/null)"
  [ -n "$o" ] || { echo none; return; }; jq -r '.hookSpecificOutput.permissionDecision // "none"' <<<"$o" 2>/dev/null || echo none
}
for ts_r in orchestrator deploy; do
  ts_a="$(ts_gd "$ts_r" "$REPO/hooks/lane-driver.sh run")"; ts_b="$(ts_gd "$ts_r" "$REPO/hooks/session-launch.sh verify TS-A")"
  { [ "$ts_a" = none ] && [ "$ts_b" = none ]; } \
    || { bad "lane-guard, the $ts_r lane of a --lanes project: lane-driver.sh run is treated as session-launch.sh is — no deny (single-lane-driver/FR-016) — driver: $ts_a, launcher: $ts_b"; x_fail=1; }
done
if mut_begin hooks/lane-guard.sh "lane-guard: lane-driver.sh dropped from the helpers"; then
  if ts_mut lane-guard.sh 's/|\*\/lane-driver\.sh|/|/'; then
    [ "$(ts_gd orchestrator "$REPO/hooks/lane-driver.sh run" "$ts_t/mut/lane-guard.sh")" = deny ] || ts_survived "lane-driver.sh dropped from lane-guard's helpers, yet the orchestrator's driver run was not denied"
  fi; ts_unmut
  mut_end; fi
# the action scope: a hefesto helper is never an action's command — lane-driver.sh as session-launch.sh
ts_entry TS-Q; ts_lr() { (cd "$ts_w" && env -u CLAUDE_CODE_SESSION_ID -u HEFESTO_WORKER bash "${1:-$REPO/hooks/ledger.sh}" request TS-Q --to repo-deploy --scope-file "$ts_t/scope.json" 2>&1); }
ts_scope() { jq -nc --arg c "$1" '{title: "run it", steps: ["one"], commands: [$c]}' > "$ts_t/scope.json"; }
for ts_c in "$REPO/hooks/lane-driver.sh run" "$REPO/hooks/session-launch.sh verify TS-Q"; do
  ts_scope "$ts_c"; ts_o="$(ts_lr)" && { bad "an action scope naming '$ts_c' must be refused (single-lane-driver/FR-016)"; x_fail=1; }
  grep -qF 'no hefesto helper' <<<"$ts_o" || { bad "the refusal of '$ts_c' in a scope names the helper rule (single-lane-driver/FR-016) — got: $(head -c 300 <<<"$ts_o")"; x_fail=1; }
done
ts_scope "docker ps"; ts_o="$(ts_lr)" || { bad "a plain scope command is accepted — the control for the helper refusal (single-lane-driver/FR-016) — got: $(head -c 300 <<<"$ts_o")"; x_fail=1; }
if mut_begin hooks/ledger-actions.sh "scope: lane-driver dropped from the scope rule"; then
  if ts_mut ledger-actions.sh 's/|lane-driver|hefesto-setup/|hefesto-setup/'; then
    ts_scope "$REPO/hooks/lane-driver.sh run"; ts_lr "$ts_t/mut/ledger.sh" >/dev/null || ts_survived "lane-driver dropped from the scope rule, yet the driver was refused in a scope"
  fi; ts_unmut
  mut_end; fi
rm -rf "${ts_ld:?}/actions"; rm -f "$HOME"/.cache/hefesto/sessions/sid-sld-*-0001.json
[ "$x_fail" -eq 0 ] && ok "code review B3: in a --lanes project lane-driver.sh run passes lane-guard wherever session-launch.sh does (orchestrator and deploy lanes); an action scope refuses lane-driver.sh as it does session-launch.sh (single-lane-driver/FR-016)"
