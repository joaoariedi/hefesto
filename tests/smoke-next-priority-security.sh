# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs and sed scripts are single-quoted on purpose
#
# next-priority (HEF-40) security checks: `prioritize` is the person's (FR-009, FR-017), a lane takes only its own work
# (`--lane` pinning, the orchestrator exemption, a builder's implicit own lane — FR-013, FR-014), and the repo lists a
# lanes project reads are the ones setup pinned, never the lane-writable config (FR-011, SC-013). The untrusted github
# steering checks (FR-018, SC-014) sit with the github fixture in tests/smoke-github-board.sh. Each guard has its mutant.
#
# SOURCED by tests/smoke.sh after tests/smoke-next-priority.sh, never run on its own.

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] || ! declare -F ok bad head_ sld >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-next-priority-security.sh: source it from tests/smoke.sh (needs REPO, SMOKE_HOME as HOME, ok, bad, head_, sld)"
  else echo "tests/smoke-next-priority-security.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

# --- the fixture: an external board (ns_kb) feeding app and ops, its ledger, session records, runners, mutants -------------
ns_t="$(cd "$(mktemp -d)" && pwd -P)"; ns_kb="$ns_t/kb"
ns_repo() { git init -q -b main "$1" && git -C "$1" -c user.email=t@t -c user.name=t commit -q --allow-empty -m init && mkdir -p "$1/.claude" && printf '%s\n' "$2" > "$1/.claude/project-status.json"; }
NS_CFG='{"source": "tasks-repo", "root": "tasks", "repos": {"app": "../app", "ops": "../ops"},
  "orchestrate": {"lanes": {"orchestrator": "np-orch", "plan": "np-plan", "build": {"np-b1": ["app"], "np-b2": ["ops"]}, "deploy": "np-dep"}}}'
ns_repo "$ns_kb" "$NS_CFG"; mkdir -p "$ns_kb/tasks"; ns_repo "$ns_t/app" '{"board": "../kb"}'; ns_repo "$ns_t/ops" '{"board": "../kb"}'
ns_kd="$(sld "$ns_kb")"; mkdir -p "$ns_kd"
ns_sessions="$HOME/.cache/hefesto/sessions"; mkdir -p "$ns_sessions"
ns_rec() { # ns_rec <sid> <record JSON> → the session record a lanes session carries
  printf '%s\n' "$2" > "$ns_sessions/$1.json"
}
ns_rec nsbuilder01 '{"lanes": true, "role": "build", "name": "np-b1", "worker": false}'
ns_rec nsorch000001 '{"lanes": true, "role": "orchestrator", "name": "np-orch", "worker": false}'
ns_rec nsworker0001 '{"lanes": true, "role": "build", "name": "np-b1", "worker": true}'
ns_rec nsperson0001 '{"lanes": true, "name": "", "title": "a person"}'
ns_rec nsplanner001 '{"lanes": true, "role": "plan", "name": "np-plan", "worker": false}'
ns_run() { local d="$1"; shift   # a person in a terminal
  (cd "$d" && env -u CLAUDE_CODE_SESSION_ID -u HEFESTO_LAUNCHER -u HEFESTO_WORKER -u HEFESTO_LANES -u HEFESTO_LANE_MAP -u HEFESTO_LANE_REPOS \
    bash "${NS_LG:-$REPO/hooks/ledger.sh}" "$@")
}
ns_as() { local sid="$1" d="$2"; shift 2   # a Claude session whose record is <sid>
  (cd "$d" && env -u HEFESTO_LAUNCHER -u HEFESTO_WORKER -u HEFESTO_LANES -u HEFESTO_LANE_MAP -u HEFESTO_LANE_REPOS CLAUDE_CODE_SESSION_ID="$sid" \
    bash "${NS_LG:-$REPO/hooks/ledger.sh}" "$@")
}
ns_put() {
  jq -n --arg id "$2" '{id: $id, item_kind: "feature", phase: "queued", owner: null, blocked_on: null, attempts: 0, runs: [], verdicts: [],
    budget: {usd_cap: null, usd_spent: 0}, created: "2026-11-01T00:00:00Z", updated: "2026-11-01T00:00:00Z"}' | jq "${3:-.}" > "$1/$2.json"
}
ns_sha() { if [ -e "$1" ]; then { sha256sum 2>/dev/null || shasum -a 256; } < "$1" | cut -c1-64; else echo absent; fi; }
ns_killed() { # ns_killed <hook file> <sed script> <test fn> — the test must go red on the mutant (in a mutation block, which names it)
  rm -rf "$ns_t/mut"; mkdir -p "$ns_t/mut"; local f red
  for f in "$REPO"/hooks/*; do ln -s "$f" "$ns_t/mut/$(basename "$f")"; done
  rm -f "$ns_t/mut/$1"; sed "$2" "$REPO/hooks/$1" > "$ns_t/mut/$1"; chmod +x "$ns_t/mut/$1"
  if cmp -s "$REPO/hooks/$1" "$ns_t/mut/$1"; then bad "next-priority mutation did not apply to $1: $2"; return 0; fi
  # the block closed inside the subshell: the test's own bad calls are its red, never this block's verdict (suite-tiers D13)
  red="$(mut_close_here; x_fail=0; NS_LG="$ns_t/mut/ledger.sh" NS_LL="$ns_t/mut/lane-lib.sh" NS_SU="$ns_t/mut/hefesto-setup.sh" NS_GD="$ns_t/mut/lane-guard.sh" "$3" >/dev/null 2>&1; echo "$x_fail")"
  [ "$red" = 1 ] || bad "mutation survived: $3 stayed green on hooks/$1 mutated"
}
mut_helper ns_killed

# --- FR-009, FR-017: prioritize is the person's ---------------------------------------------------------------------------
# next-priority/FR-009 next-priority/FR-017
head_ "next-priority: prioritize is person-only, never a lane's or the orchestrator's (next-priority FR-009, FR-017, SC-005)"
x_fail=0
ns_prio() {
  local L="$ns_kd/next-up/list.json" s o rc e
  rm -rf "$ns_kd"/*.json "$ns_kd/next-up"
  ns_put "$ns_kd" HEF-5 '.repo = "app"'; ns_put "$ns_kd" HEF-6 '.repo = "app"'; ns_put "$ns_kd" HEF-8 '.repo = "app" | .phase = "merged"'
  ns_put "$ns_kd" HEF-7 '.repo = "ops" | .owner = {session_name: "impl", role: "implement", started: (now | todate), pid: 4242}'
  ns_run "$ns_kb" prioritize HEF-5 --reviewed-by-human --by Ana >/dev/null 2>&1 || { bad "the person's form pins (next-priority/FR-008)"; x_fail=1; }
  s="$(ns_sha "$L")"
  o="$(ns_run "$ns_kb" prioritize HEF-6 --by orchestrator 2>&1)"; rc=$?
  { [ "$rc" -ne 0 ] && grep -qF 'kind 2: priority is the person' <<<"$o" && [ "$s" = "$(ns_sha "$L")" ]; } || { bad "--by orchestrator is refused as kind 2, list unchanged (next-priority/FR-009) — rc $rc $o"; x_fail=1; }
  o="$(ns_run "$ns_kb" prioritize HEF-6 2>&1)"; rc=$?
  { [ "$rc" -ne 0 ] && [ "$s" = "$(ns_sha "$L")" ]; } || { bad "no decider form is refused, list unchanged (next-priority/FR-009) — rc $rc $o"; x_fail=1; }
  o="$(cd "$ns_kb" && env -u CLAUDE_CODE_SESSION_ID HEFESTO_WORKER=1 bash "${NS_LG:-$REPO/hooks/ledger.sh}" prioritize HEF-6 --reviewed-by-human --by Ana 2>&1)"; rc=$?
  { [ "$rc" -ne 0 ] && [ "$s" = "$(ns_sha "$L")" ]; } || { bad "a launched worker is refused, list unchanged (next-priority/FR-009) — rc $rc $o"; x_fail=1; }
  o="$(ns_as nsplanner001 "$ns_kb" prioritize HEF-6 --reviewed-by-human --by Ana 2>&1)"; rc=$?
  { [ "$rc" -ne 0 ] && [ "$s" = "$(ns_sha "$L")" ]; } || { bad "a stage lane is refused, list unchanged (next-priority/FR-009) — rc $rc $o"; x_fail=1; }
  o="$(ns_run "$ns_kb" prioritize HEF-99 --reviewed-by-human --by Ana 2>&1)"; rc=$?
  { [ "$rc" -ne 0 ] && [ "$s" = "$(ns_sha "$L")" ]; } || { bad "an unknown id is refused, list unchanged (next-priority/FR-009) — rc $rc $o"; x_fail=1; }
  o="$(ns_run "$ns_kb" prioritize HEF-8 --reviewed-by-human --by Ana 2>&1)"; rc=$?
  { [ "$rc" -ne 0 ] && grep -qF 'it is merged' <<<"$o" && [ "$s" = "$(ns_sha "$L")" ]; } || { bad "a done id is refused naming its phase, list unchanged (next-priority/FR-009) — rc $rc $o"; x_fail=1; }
  e="$(ns_sha "$ns_kd/HEF-7.json")"
  ns_run "$ns_kb" prioritize HEF-7 --reviewed-by-human --by Ana >/dev/null 2>&1 && [ "$e" = "$(ns_sha "$ns_kd/HEF-7.json")" ] \
    || { bad "an owned entry may be pinned and its entry file stays byte-identical (next-priority/FR-008, FR-009)"; x_fail=1; }
}
ns_prio
mut_run hooks/ledger-priority.sh "the kind-2 refusal removed (next-priority/FR-009)" ns_killed ledger-priority.sh 's/^  \[ "\$REVIEWED" = 1 \] || \[ "\$RBY" != orchestrator \] || die "ledger prioritize/  true || die "ledger prioritize/' ns_prio
mut_run hooks/ledger-priority.sh "the person-only gate removed (next-priority/FR-009, SC-005)" ns_killed ledger-priority.sh 's/^  decider_gate_person_only human:priority prioritize$/  :/' ns_prio
mut_run hooks/ledger-priority.sh "the done-phase refusal removed (next-priority/FR-009)" ns_killed ledger-priority.sh 's/|| die "ledger prioritize \$ID: it is/|| true "ledger prioritize $ID: it is/' ns_prio
# FR-017: a whole ask rule — the dialog is the person's signature — and never allowlisted; lane-guard refuses it in a stage lane
ns_gdec() { # ns_gdec <session id> '<command>' → lane-guard.sh's permissionDecision for that session (or none)
  jq -nc --arg c "$2" --arg s "$1" --arg d "$ns_kb" '{tool_name: "Bash", tool_input: {command: $c}, session_id: $s, cwd: $d}' \
    | bash "${NS_GD:-$REPO/hooks/lane-guard.sh}" 2>/dev/null | jq -r '.hookSpecificOutput.permissionDecision // "none"' 2>/dev/null
}
ns_sign() {
  local LEDGER_SIGN_WHOLE=() LEDGER_ALLOW=() c="$REPO/hooks/ledger.sh prioritize HEF-1 --reviewed-by-human --by Ana"
  eval "$(sed -n '/^LEDGER_SIGN_WHOLE=/,/^LEDGER_ALLOW_EXACT=/p' "${NS_SU:-$REPO/hooks/hefesto-setup.sh}")"   # the lists, as tests/smoke-signatures.sh reads them
  case " ${LEDGER_SIGN_WHOLE[*]} " in *" prioritize "*) ;; *) bad "prioritize is a whole signature ask rule in hefesto-setup.sh (next-priority/FR-017)"; x_fail=1 ;; esac
  case " ${LEDGER_ALLOW[*]} " in *" prioritize "*) bad "prioritize is never allowlisted (next-priority/FR-017)"; x_fail=1 ;; esac
  # lane-guard judges only the excluded commands setup wrote into the session record — ledger.sh is one of them
  ns_rec nsplanguard1 "$(jq -nc --arg x "$REPO/hooks/ledger.sh" '{lanes: true, role: "plan", name: "np-plan", worker: false, excluded: [$x]}')"
  ns_rec nsorchguard1 "$(jq -nc --arg x "$REPO/hooks/ledger.sh" '{lanes: true, role: "orchestrator", name: "np-orch", worker: false, excluded: [$x]}')"
  [ "$(ns_gdec nsplanguard1 "$c")" = deny ] || { bad "lane-guard.sh refuses prioritize in the plan lane (next-priority/FR-017) — $(ns_gdec nsplanguard1 "$c")"; x_fail=1; }
  [ "$(ns_gdec nsorchguard1 "$c")" != deny ] || { bad "lane-guard.sh lets the orchestrator lane run prioritize (the person's form) (next-priority/FR-017)"; x_fail=1; }
}
  # shellcheck source=hooks/lane-lib.sh
ns_psub() { (. "${NS_LL:-$REPO/hooks/lane-lib.sh}"; is_person_sub prioritize HEF-1 --reviewed-by-human --by Ana) || { bad "is_person_sub names prioritize, so lane-guard refuses it outside the orchestrator lane (next-priority/FR-017)"; x_fail=1; }; }
ns_psub; ns_sign
mut_run hooks/lane-lib.sh "prioritize dropped from is_person_sub (next-priority/FR-017)" ns_killed lane-lib.sh 's/|reopen|prioritize) return 0/|reopen) return 0/' ns_psub
mut_run hooks/lane-lib.sh "prioritize dropped from is_person_sub, seen through lane-guard.sh (next-priority/FR-017)" ns_killed lane-lib.sh 's/|reopen|prioritize) return 0/|reopen) return 0/' ns_sign
mut_run hooks/hefesto-setup.sh "prioritize dropped from LEDGER_SIGN_WHOLE (next-priority/FR-017)" ns_killed hefesto-setup.sh 's/ "autonomy revoke" prioritize)/ "autonomy revoke")/' ns_sign
grep -qF '  prioritize <id> [--first] --reviewed-by-human --by <name>' "$REPO/hooks/ledger.sh" || { bad "ledger.sh usage lists prioritize (next-priority/FR-017)"; x_fail=1; }
grep -qF 'next [--stage plan|build|deploy] [--skip <id>[,<id>…]] [--lane <name>] [--all]' "$REPO/hooks/ledger.sh" || { bad "ledger.sh usage lists next --lane/--all (next-priority/FR-017)"; x_fail=1; }
[ "$x_fail" -eq 0 ] && ok "prioritize: the orchestrator's form refused as kind 2, no form, a worker, a stage lane, an unknown or done id each refused with the list byte-identical; an owned entry pinnable untouched; a whole ask rule, never allowed, lane-guard refuses it in a stage lane (next-priority/FR-009, FR-017)"

# --- FR-013, FR-014: a lane asks only for its own work ---------------------------------------------------------------------
# next-priority/FR-013 next-priority/FR-014
head_ "next-priority: --lane is pinned to the calling lane; the orchestrator may name any build lane (next-priority FR-013, FR-014, SC-009)"
x_fail=0
ns_pin() {
  local o rc
  rm -rf "$ns_kd"/*.json "$ns_kd/next-up"; ns_put "$ns_kd" HEF-1 '.repo = "app"'; ns_put "$ns_kd" HEF-2 '.repo = "ops"'
  o="$(ns_as nsbuilder01 "$ns_kb" next --stage build --all 2>&1)"; [ "$o" = HEF-1 ] || { bad "a builder lane with no --lane is filtered as itself (next-priority/FR-014, SC-009) — got $(tr '\n' ' ' <<<"$o")"; x_fail=1; }
  o="$(ns_as nsbuilder01 "$ns_kb" next --stage build --lane np-b2 2>&1)"; rc=$?
  { [ "$rc" = 1 ] && grep -qF "is not this session ('np-b1')" <<<"$o"; } || { bad "a builder naming another lane is refused (next-priority/FR-013, SC-009) — rc $rc $o"; x_fail=1; }
  o="$(ns_as nsorch000001 "$ns_kb" next --stage build --lane np-b2 2>&1)"; [ "$o" = HEF-2 ] || { bad "the orchestrator may name any build lane (next-priority/FR-013, SC-009) — $o"; x_fail=1; }
  o="$(ns_as nsworker0001 "$ns_kb" next --stage build --all 2>&1)"; [ "$(grep -c . <<<"$o")" = 2 ] || { bad "a launched worker is not filtered (next-priority/FR-014, SC-009) — $o"; x_fail=1; }
  o="$(ns_as nsperson0001 "$ns_kb" next --stage build --lane np-b2 2>&1)"; [ "$o" = HEF-2 ] || { bad "a lanes session with no lane role is not pinned (next-priority/FR-013) — $o"; x_fail=1; }
  o="$(ns_run "$ns_kb" next --stage build --lane np-zz 2>&1)"; rc=$?
  { [ "$rc" = 1 ] && grep -qF "is no build lane (the build lanes: np-b1, np-b2)" <<<"$o"; } || { bad "an unknown lane with --stage build is refused naming the build lanes (next-priority/FR-013, SC-009) — rc $rc $o"; x_fail=1; }
  ns_run "$ns_kb" next --stage plan --lane np-zz >/dev/null 2>&1; rc=$?; [ "$rc" = 0 ] || [ "$rc" = 3 ] || { bad "--lane with --stage plan is accepted, unvalidated (next-priority/FR-013, SC-009) — rc $rc"; x_fail=1; }
  ns_run "$ns_kb" next --stage deploy --lane np-zz >/dev/null 2>&1; rc=$?; [ "$rc" = 0 ] || [ "$rc" = 3 ] || { bad "--lane with --stage deploy is accepted, unvalidated (next-priority/FR-013, SC-009) — rc $rc"; x_fail=1; }
  printf '%s\n' "$NS_CFG" | jq '.orchestrate.lanes.build["np-b2"] = ["nope"]' > "$ns_kb/.claude/project-status.json"
  o="$(ns_run "$ns_kb" next --stage build --lane np-b2 2>&1)"; rc=$?; printf '%s\n' "$NS_CFG" > "$ns_kb/.claude/project-status.json"
  { [ "$rc" = 1 ] && grep -qF 'names nope, which the board does not feed' <<<"$o"; } || { bad "a lane's repo list naming a repo the board does not feed is refused (next-priority/FR-013) — rc $rc $o"; x_fail=1; }
}
ns_pin
mut_run hooks/ledger-priority.sh "the orchestrator exemption dropped (next-priority/FR-013)" ns_killed ledger-priority.sh 's/\[ -n "\$role" \] && \[ "\$role" != orchestrator \] && \[ "\$LANE" != "\$name" \]/[ -n "$role" ] \&\& [ "$LANE" != "$name" ]/' ns_pin
mut_run hooks/ledger-priority.sh "the build-only scope dropped (next-priority/FR-013)" ns_killed ledger-priority.sh 's/if \[ "\$STAGE" != build \] || \[ -z "\$LANE" \]; then LANE=""; return 0; fi/if [ -z "$LANE" ]; then return 0; fi/' ns_pin
mut_run hooks/ledger-priority.sh "role-less lanes sessions pinned too (next-priority/FR-013)" ns_killed ledger-priority.sh 's/if \[ -n "\$LANE" \] && \[ -n "\$role" \] && /if [ -n "$LANE" ] \&\& /' ns_pin
mut_run hooks/ledger-priority.sh "no implicit own lane for a builder (next-priority/FR-014)" ns_killed ledger-priority.sh 's/then LANE="\$name"; fi/then :; fi/' ns_pin
[ "$x_fail" -eq 0 ] && ok "--lane: a builder is its own lane (implicitly too), another lane refused, the orchestrator and a person's session free, a worker unfiltered, an unknown lane refused for build only, an unfed repo refused (next-priority/FR-013, FR-014)"

# --- FR-011, SC-013: the repo lists are setup's pinned copy -----------------------------------------------------------------
# next-priority/FR-011
head_ "next-priority: a lanes project reads the pinned HEFESTO_LANE_REPOS, never the edited config (next-priority FR-011, SC-013)"
x_fail=0
ns_env() {
  local o rc m='{"np-orch": "orchestrator", "np-plan": "plan", "np-b1": "build", "np-b2": "build", "np-dep": "deploy"}'
  rm -rf "$ns_kd"/*.json "$ns_kd/next-up"; ns_put "$ns_kd" HEF-1 '.repo = "app"'; ns_put "$ns_kd" HEF-2 '.repo = "ops"'
  # setup pinned the lists swapped; the config says otherwise — the pinned copy wins
  o="$(cd "$ns_kb" && env -u CLAUDE_CODE_SESSION_ID HEFESTO_LANES=1 HEFESTO_LANE_MAP="$m" HEFESTO_LANE_REPOS='{"np-b1": ["ops"], "np-b2": ["app"]}' bash "${NS_LG:-$REPO/hooks/ledger.sh}" next --stage build --lane np-b1 2>&1)"
  [ "$o" = HEF-2 ] || { bad "the pinned repo lists win over an edited config (next-priority/FR-011, SC-013) — got $o"; x_fail=1; }
  o="$(cd "$ns_kb" && env -u CLAUDE_CODE_SESSION_ID -u HEFESTO_LANE_REPOS HEFESTO_LANES=1 HEFESTO_LANE_MAP="$m" bash "${NS_LG:-$REPO/hooks/ledger.sh}" next --stage build --lane np-b1 2>&1)"; rc=$?
  { [ "$rc" = 1 ] && grep -qF 'run hefesto-setup.sh --lanes again' <<<"$o"; } || { bad "HEFESTO_LANES=1 without HEFESTO_LANE_REPOS refuses naming the setup (next-priority/FR-011) — rc $rc $o"; x_fail=1; }
  # the pre-upgrade builder: its record, lanes on, no pinned lists, no --lane → exit 1 naming the command, never 3
  o="$(cd "$ns_kb" && env -u HEFESTO_LANE_REPOS CLAUDE_CODE_SESSION_ID=nsbuilder01 HEFESTO_LANES=1 HEFESTO_LANE_MAP="$m" bash "${NS_LG:-$REPO/hooks/ledger.sh}" next --stage build 2>&1)"; rc=$?
  { [ "$rc" = 1 ] && grep -qF 'hefesto-setup.sh --lanes' <<<"$o"; } || { bad "a builder lane set up before this release stops with exit 1 naming hefesto-setup.sh --lanes, never 3 (next-priority/FR-011) — rc $rc $o"; x_fail=1; }
}
ns_env
mut_run hooks/ledger-priority.sh "the config read instead of the pinned env (next-priority/FR-011, SC-013)" ns_killed ledger-priority.sh 's/if \[ "\${HEFESTO_LANES:-}" = 1 \]; then/if false; then/' ns_env
ns_check() { # setup --check's comparison: a changed list and a missing key are both reported
  local o c="$ns_kb/.claude/project-status.json"
  # shellcheck source=hooks/lane-lib.sh
  o="$(. "${NS_LL:-$REPO/hooks/lane-lib.sh}"; lane_repos_check "$c" '{"env": {"HEFESTO_LANE_REPOS": "{\"np-b1\": [\"app\"], \"np-b2\": [\"ops\"]}"}}')"
  [ -z "$o" ] || { bad "lane_repos_check: the pinned lists equal to the config → nothing to report (next-priority/FR-011) — $o"; x_fail=1; }
  # shellcheck source=hooks/lane-lib.sh
  o="$(. "${NS_LL:-$REPO/hooks/lane-lib.sh}"; lane_repos_check "$c" '{"env": {"HEFESTO_LANE_REPOS": "{\"np-b1\": [\"ops\"]}"}}')"
  grep -qF 'they changed since setup' <<<"$o" || { bad "lane_repos_check reports lists changed since setup (next-priority/FR-011, SC-013) — $o"; x_fail=1; }
  # shellcheck source=hooks/lane-lib.sh
  o="$(. "${NS_LL:-$REPO/hooks/lane-lib.sh}"; lane_repos_check "$c" '{"env": {"HEFESTO_LANES": "1"}}')"
  grep -qF 'HEFESTO_LANE_REPOS is not set' <<<"$o" || { bad "lane_repos_check reports the missing key of a project set up before this release (next-priority/FR-011) — $o"; x_fail=1; }
}
ns_check
mut_run hooks/lane-lib.sh "the missing-key line dropped from lane_repos_check (next-priority/FR-011)" ns_killed lane-lib.sh 's/\[ -n "\$pin" \] || { echo "HEFESTO_LANE_REPOS is not set/[ -n "$pin" ] || { return 0; echo "HEFESTO_LANE_REPOS is not set/' ns_check
# setup's side, run (T013, review F21): --lanes pins the lists, --check reports drift and a missing key, --remove and a rerun
# without --lanes take the key out
ns_setup() {
  local p="$ns_t/sp" sh="$ns_t/sh" s="$ns_t/sp/.claude/settings.local.json" o rc
  rm -rf "$p" "$sh"; mkdir -p "$sh"; ns_repo "$p" "$NS_CFG"
  ns_su() { (cd "$p" && env -u CLAUDE_CODE_SESSION_ID -u HEFESTO_LANES -u HEFESTO_LANE_MAP -u HEFESTO_LANE_REPOS HOME="$sh" CLAUDE_CONFIG_DIR='' \
    bash "${NS_SU:-$REPO/hooks/hefesto-setup.sh}" "$@" 2>&1); }
  o="$(ns_su --lanes)"
  jq -e '.env.HEFESTO_LANE_REPOS | fromjson == {"np-b1": ["app"], "np-b2": ["ops"]}' "$s" >/dev/null 2>&1 \
    || { bad "setup --lanes pins the repo lists in env.HEFESTO_LANE_REPOS (next-priority/FR-011) — $(head -c 300 <<<"$o") / $(jq -c .env "$s" 2>/dev/null | head -c 300)"; x_fail=1; }
  o="$(ns_su --check)"; grep -qF 'they changed since setup' <<<"$o" && { bad "--check right after setup reports no drift (next-priority/FR-011) — $o"; x_fail=1; }
  printf '%s\n' "$NS_CFG" | jq '.orchestrate.lanes.build["np-b2"] = ["app"]' > "$p/.claude/project-status.json"
  o="$(ns_su --check)"; rc=$?; printf '%s\n' "$NS_CFG" > "$p/.claude/project-status.json"
  { [ "$rc" -ne 0 ] && grep -qF 'they changed since setup' <<<"$o"; } || { bad "setup --check reports repo lists changed since setup (next-priority/FR-011, SC-013) — rc $rc $o"; x_fail=1; }
  jq '.env |= del(.HEFESTO_LANE_REPOS)' "$s" > "$ns_t/s.tmp" && mv "$ns_t/s.tmp" "$s"
  o="$(ns_su --check)"; rc=$?
  { [ "$rc" -ne 0 ] && grep -qF 'HEFESTO_LANE_REPOS is not set' <<<"$o"; } || { bad "setup --check reports the missing key of a project set up before this release (next-priority/FR-011) — rc $rc $o"; x_fail=1; }
  ns_su --lanes >/dev/null; ns_su >/dev/null
  jq -e '(.env.HEFESTO_LANE_REPOS // null) == null' "$s" >/dev/null 2>&1 || { bad "a rerun without --lanes takes HEFESTO_LANE_REPOS out (next-priority/FR-011)"; x_fail=1; }
  ns_su --lanes >/dev/null; ns_su --remove >/dev/null
  [ ! -e "$s" ] || jq -e '(.env.HEFESTO_LANE_REPOS // null) == null' "$s" >/dev/null 2>&1 || { bad "setup --remove takes HEFESTO_LANE_REPOS out (next-priority/FR-011)"; x_fail=1; }
}
ns_setup
mut_run hooks/hefesto-setup.sh "setup pins an empty object (next-priority/FR-011)" ns_killed hefesto-setup.sh 's/--arg lr "\$(resolve_lane_repos "\$BCFG")"/--arg lr {}/' ns_setup
mut_run hooks/hefesto-setup.sh "setup --check ignores the drift (next-priority/FR-011)" ns_killed hefesto-setup.sh 's/\[ -z "\$lrc" \] || miss=/true || miss=/' ns_setup
mut_run hooks/hefesto-setup.sh "--remove keeps HEFESTO_LANE_REPOS (next-priority/FR-011)" ns_killed hefesto-setup.sh '/\$mode == "remove" and .env/s/\.HEFESTO_LANE_CACHE, \.HEFESTO_LANE_REPOS/.HEFESTO_LANE_CACHE, .HEFESTO_LANE_REPOSX/' ns_setup
mut_run hooks/hefesto-setup.sh "a rerun without --lanes keeps HEFESTO_LANE_REPOS (next-priority/FR-011)" ns_killed hefesto-setup.sh '/\$r.lanes == 0 and .env/s/\.HEFESTO_LANE_CACHE, \.HEFESTO_LANE_REPOS/.HEFESTO_LANE_CACHE, .HEFESTO_LANE_REPOSX/' ns_setup
[ "$x_fail" -eq 0 ] && ok "the repo lists: the pinned copy wins over the config, its absence refuses (exit 1, never 3) naming the setup; setup --lanes pins them, --check reports drift and the missing key, a rerun without --lanes and --remove take the key out (next-priority/FR-011)"

rm -rf -- "${ns_t:?}" "${ns_kd:?}" "${ns_sessions:?}"/ns*.json
