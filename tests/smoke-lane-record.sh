# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs and sed scripts are single-quoted on purpose
#
# lane-record (HEF-100) smoke checks, part 30: the record of a pass a lane does in its own conversation — opened by --prepare,
# written by the recorder hook, closed by --finish — and what a step may say, each rule with its mutant. How it is read, the
# cost and a new conversation are in tests/smoke-lane-record-reads.sh; what it must never hold in tests/smoke-lane-record-security.sh.
# The hook is called directly: whether Claude Code runs it is the live check's (SC-007).
#
# SOURCED by tests/smoke.sh, before those two parts, which use this fixture; the security part removes it.

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] || ! declare -F ok bad head_ sld >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-lane-record.sh: source it from tests/smoke.sh (needs REPO, SMOKE_HOME as HOME, ok, bad, head_, sld)"
  else echo "tests/smoke-lane-record.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

# --- the fixture: a tasks board with two items, a build lane that works in its own conversation, FakeGit and FakeClaude ------------
lrt="$(cd "$(mktemp -d)" && pwd -P)"; lrw="$lrt/w"; lrs="$HOME/.cache/hefesto/sessions"
mkdir -p "$lrt/bin" "$lrw/tasks" "$lrw/.claude" "$lrs"
for lr_c in DOING DONE BACKLOG; do printf '# %s\n' "$lr_c" > "$lrw/tasks/$lr_c.md"; done
printf '# TODO\n\n## HEF-1 — one\nbody\n\n## HEF-2 — two\nbody\n' > "$lrw/tasks/TODO.md"
printf '%s\n' '{"source": "tasks-repo", "root": "tasks", "orchestrate": {"lane_mode": "interactive", "max_builders": 2,
  "lanes": {"orchestrator": "lr-orch", "plan": "lr-plan", "build": ["lr-build"], "deploy": "lr-dep"}}}' > "$lrw/.claude/project-status.json"
git init -q -b main "$lrw" && git -C "$lrw" -c user.email=t@t -c user.name=t commit -q --allow-empty -m init || bad "lane-record fixture: no repository"
for lr_c in git claude; do printf '#!/bin/bash\necho "%s $*" >> "%s"\n' "$lr_c" "$lrt/called" > "$lrt/bin/$lr_c"; chmod +x "$lrt/bin/$lr_c"; done
lrl="$(sld "$lrw")"; lrr="$XDG_CACHE_HOME/hefesto/runs/$(printf '%s' "$lrl" | cksum | cut -d' ' -f1)"
LR_A=lr-session-aaaa; LR_B=lr-session-bbbb
printf '{"summary": "done", "route": "fix", "outcome": "failed"}\n' > "$lrt/out.json"   # failed: the phase stays, and --finish exits 1 once it recorded the run
LR_DONE='.owner == null and .runs[-1].note == "in-lane" and .runs[-1].exit == 0'   # what a --finish that went to its end leaves

lr_red() { bad "$1"; x_fail=1; }
lr_hooks() { printf '%s' "${LR_HOOKS:-$REPO/hooks}"; }
lr_env() { env -u CLAUDE_CODE_SESSION_ID -u HEFESTO_LAUNCHER -u HEFESTO_WORKER -u HEFESTO_LANES -u HEFESTO_LANE_MAP -u HEFESTO_LANE_REPOS "$@"; }
lr_session() { jq -n --arg n "$2" '{title: $n, role: "build", name: $n, lanes: true, worker: false}' > "$lrs/$1.json"; }   # <sid> <lane>
lr_entry() { # <id> [jq filter] → its entry, ready for a build pass
  jq -n --arg id "$1" '{id: $id, item_kind: "feature", phase: "implement", route: "fix", owner: null, worktree: null, branch: null, spec_dir: null, pr: null, blocked_on: null,
    runs: [], verdicts: [], attempts: 0, budget: {usd_cap: null, usd_spent: 0}, created: "2026-12-01T00:00:00Z", updated: "2026-12-01T00:00:00Z"}' | jq "${2:-.}" > "$lrl/$1.json"
}
lr_fresh() { # an empty ledger and runs folder, two entries, and session A as the lane, its recorder alive
  # what the run steps said, for the security part, which holds each to the finite set of the lists
  cat "$lrr"/*.events.jsonl 2>/dev/null | jq -Rr 'fromjson? | objects | select(.type == "step" and .event == "run") | .text' >> "$lrt/said" 2>/dev/null
  rm -rf "${lrr:?}" "$lrs"/lr-session-*; mkdir -p "$lrl"; rm -rf "${lrl:?}"/HEF-*; lr_entry HEF-1; lr_entry HEF-2
  lr_session "$LR_A" lr-build; : > "$lrs/$LR_A.alive.json"
}
lr_sl() { LR_RC=0; (cd "$lrw" && lr_env CLAUDE_CODE_SESSION_ID="${LR_AS-$LR_A}" bash "$(lr_hooks)/session-launch.sh" "$@") </dev/null >"$lrt/out" 2>"$lrt/err" || LR_RC=$?; }
lr_prep() { lr_sl "${2:-implement}" "$1" --prepare --lane "${3:-lr-build}"; }                                   # <id> [role] [lane]
lr_fin() { lr_sl "${2:-implement}" "$1" --finish --lane "${3:-lr-build}" --outcome-file "$lrt/out.json"; }      # <id> [role] [lane]
lr_call() { # <tool> <tool_input, JSON> [agent id] → FakeToolCall: the hook's input, as Claude Code writes it
  jq -nc --arg t "$1" --argjson i "$2" --arg a "${3:-}" --arg s "${LR_AS-$LR_A}" --arg c "$lrw" '{hook_event_name: "PreToolUse", session_id: $s, cwd: $c, tool_name: $t, tool_input: $i} + (if $a == "" then {} else {agent_id: $a} end)' \
    | lr_env HEFESTO_WORKER="${LR_WORKER:-}" PATH="$lrt/bin:$PATH" bash "$(lr_hooks)/lane-record.sh" >> "$lrt/hook.out" 2>&1
}
lr_bash() { lr_call Bash "$(jq -nc --arg c "$1" '{command: $c}')"; }
lr_of() { local f; f="$(jq -r .file "$lrr/$1.current" 2>/dev/null)"; printf '%s\n' "$lrr/${f:-none}"; }   # <id> → the record <id>.current names
lr_said() { jq -r '"\(.event)|\(.text)"' "$1" 2>/dev/null; }                                                 # <record> → event|text lines
lr_is() { [ "$2" = "$3" ] || lr_red "$1 — expected: $(head -c 700 <<<"$2") got: $(head -c 700 <<<"$3") $(tail -c 200 "$lrt/err" 2>/dev/null)"; }   # <label> <expected> <got>
lr_e() { jq -e "$2" "$lrl/$1.json" >/dev/null 2>&1 || lr_red "$3 — got $(jq -c '{phase, owner, runs, budget}' "$lrl/$1.json" 2>&1 | head -c 700) $(tail -c 300 "$lrt/err")"; }   # <id> <jq test> <label>
lr_lib() { ( . "$(lr_hooks)/lane-record-lib.sh"; "$@" ); }   # a function of the library, on its own
lr_mut() { # <hook file> <sed script> <test fn> — the test fn must go red on a copy of hooks/ with that one file changed
  local md="$lrt/mut" f red; rm -rf "$md"; mkdir -p "$md"; for f in "$REPO"/hooks/*; do ln -s "$f" "$md/$(basename "$f")"; done
  rm -f "$md/$1"; sed "$2" "$REPO/hooks/$1" > "$md/$1"; chmod +x "$md/$1"
  if cmp -s "$REPO/hooks/$1" "$md/$1"; then mut_not_applied "hooks/$1 is unchanged by: $2"; return 0; fi
  red="$(mut_close_here; x_fail=0; LR_HOOKS="$md"; "$3" >/dev/null 2>&1; echo "$x_fail")"
  [ "$red" = 1 ] || bad "$3 stayed green on the changed hooks/$1"
}
mut_helper lr_mut

# --- a pass, from --prepare to --finish ----------------------------------------------------------------------------------------------
# lane-record/FR-001 lane-record/FR-002 lane-record/FR-005 lane-record/FR-015
head_ "lane record: --prepare opens it, the hook writes a step per call, --finish closes it (lane-record FR-001, FR-002, FR-005)"
x_fail=0
lr_six() { # the six tools, one call of them a subagent's
  local wt="$lrw/.claude/worktrees/HEF-1"
  lr_bash 'git push origin x'; lr_call Edit "{\"file_path\": \"$wt/src/b.go\"}" sub-1; lr_call Write "{\"file_path\": \"$wt/src/a.go\", \"content\": \"x\"}"
  lr_call NotebookEdit "{\"notebook_path\": \"$wt/n.ipynb\"}"; lr_call Skill '{"skill": "hefesto:quality-tooling", "args": "x"}'; lr_call Agent '{"subagent_type": "Explore", "prompt": "x"}'
}
LR_SIX='started|started (lr-build)
run|run: git push …
edit|edit src/b.go
write|write src/a.go
edit|edit n.ipynb
skill|/hefesto:quality-tooling
agent|agent: Explore'
lr_open_close() {
  local f tag s; lr_fresh; lr_prep HEF-1; f="$(lr_of HEF-1)"; tag="$(sed -n 's/^record: //p' "$lrt/out")"
  [[ "$LR_RC $tag" =~ ^0\ implement\.[0-9]{8}T[0-9]{6}Z\.lane[0-9]+$ ]] || lr_red "--prepare prints the pass's tag (lane-record/FR-001) — rc $LR_RC, '$tag' $(head -c 300 "$lrt/err")"
  lr_is "the record is named by the tag, and .current names it (lane-record/FR-001)" "$lrr/HEF-1.$tag.events.jsonl" "$f"
  s="$(jq -r .owner.started "$lrl/HEF-1.json")"; lr_is ".current has the claim's start (lane-record/FR-001)" "$s implement" "$(jq -r '"\(.started) \(.role)"' "$lrr/HEF-1.current")"
  [ -n "$(find "$f" -perm 600 2>/dev/null)" ] || lr_red "the record is its owner's alone, mode 600 (lane-record/FR-001) — $(ls -l "$f" 2>&1)"
  lr_six; lr_is "one step per call, a subagent's too (lane-record/FR-002)" "$LR_SIX" "$(lr_said "$f")"
  jq -es 'all(.[]; .type == "step" and (.at | fromdate) > 0) and ([.[].at] | . == sort)' "$f" >/dev/null 2>&1 || lr_red "each step has its type and its own time, which never goes back (lane-record/FR-002)"
  lr_fin HEF-1; lr_e HEF-1 ".owner == null and (.runs | length) == 1 and .runs[0].tag == \"$tag\" and .runs[0].note == \"in-lane\"" "the run's row has the tag (lane-record/FR-005)"
  jq -es '.[-1] | .event == "done" and .outcome == "failed" and has("usd") and .usd == null and .text == "done · cost unknown · failed"' "$f" >/dev/null 2>&1 || lr_red "the last step is done, with the outcome and the cost (lane-record/FR-005) — $(tail -n 1 "$f")"
  [ -z "$(ls "$lrs"/lr-session-*.pass.json 2>/dev/null)" ] || lr_red "the session holds no pass any more (lane-record/FR-005)"
}
lr_failed() { # a --prepare that fails after its claim
  local f; lr_fresh; mkdir "$lrl/HEF-1.prompt.md"; lr_prep HEF-1; f="$(ls "$lrr"/HEF-1.*.events.jsonl 2>/dev/null)"
  [ "$LR_RC" = 1 ] || lr_red "the fixture's --prepare must fail — rc $LR_RC"
  lr_is "a failed --prepare ends its record (lane-record/FR-005)" "done|done · \$0 · prepare failed" "$(lr_said "$f" | tail -n 1)"
  lr_e HEF-1 '.owner == null and .runs[-1].note == "prepare failed" and (.runs[-1].tag | startswith("implement."))' "and its row names it (lane-record/FR-005)"
  [ -z "$(ls "$lrs"/lr-session-*.pass.json 2>/dev/null)" ] || lr_red "and the session holds no pass (lane-record/FR-005)"
}
lr_forwarded() { # a deploy lane that handed its entry back: no run row, and the record ends
  local f; lr_fresh; lr_session "$LR_A" lr-dep; [ -d "$lrw/.claude/worktrees/HEF-2" ] || git -C "$lrw" worktree add -q "$lrw/.claude/worktrees/HEF-2" -b worktree-HEF-2 >/dev/null 2>&1
  lr_entry HEF-2 ".phase = \"pr\" | .worktree = \"$lrw/.claude/worktrees/HEF-2\" | .branch = \"worktree-HEF-2\" | .pr = {url: \"https://github.com/acme/app/pull/9\", number: 9} | .prs = [.pr]"
  lr_prep HEF-2 deploy lr-dep; f="$(lr_of HEF-2)"; [ "$LR_RC" = 0 ] || lr_red "the fixture's deploy --prepare must pass — $(head -c 300 "$lrt/err")"
  jq '.owner = null | .phase = "implement" | .forwards = [{consumed: false, pr_url: .pr.url, at: (now | todate)}]' "$lrl/HEF-2.json" > "$lrt/e" && mv "$lrt/e" "$lrl/HEF-2.json"
  printf '{"summary": "s", "verdict": "conflict", "fixes": 0, "questions": 0}\n' > "$lrt/dep.json"
  lr_sl deploy HEF-2 --finish --lane lr-dep --outcome-file "$lrt/dep.json"
  lr_is "a forwarded deploy pass closes its record (lane-record/FR-005)" "done|done · cost unknown · handed back" "$(lr_said "$f" | tail -n 1)"
  lr_e HEF-2 '.runs == []' "and adds no run row (lane-record/FR-005)"
}
lr_finish_again() { # the run cannot be recorded: nothing changed, and a second --finish finds everything as it was
  local f; lr_fresh; printf '{"usd": 1, "at": "2026-01-01T00:00:00Z"}' > "$lrs/$LR_A.cost.json"; lr_prep HEF-1; f="$(lr_of HEF-1)"
  jq -n '{usd: 1.75, at: (now | todate)}' > "$lrs/$LR_A.cost.json"
  chmod a-w "$lrl"; lr_fin HEF-1; chmod u+w "$lrl"; lr_e HEF-1 '.owner != null and .runs == []' "the fixture's first --finish must fail"
  lr_is "no done while the run is not recorded (lane-record/FR-005)" "started|started (lr-build)" "$(lr_said "$f")"
  lr_fin HEF-1; lr_e HEF-1 '.owner == null and (.runs | length) == 1 and .runs[0].usd == 0.75' "the second --finish has the pass's cost (lane-record/FR-005, FR-017)"
  lr_is "and one done (lane-record/FR-005)" "done|done · \$0.75 · failed" "$(lr_said "$f" | tail -n +2)"
}
lr_no_pass_file() { # a restart outside the lane map: the tag and done are written all the same, the cost is not known
  local f; lr_fresh; lr_prep HEF-1; f="$(lr_of HEF-1)"; rm -f "$lrs"/lr-session-*.pass.json; lr_fin HEF-1
  lr_e HEF-1 '.owner == null and .runs[0].tag != null and .runs[0].usd == null' "a --finish with no pass file puts the tag on the row (lane-record/FR-005)"
  lr_is "and closes the record (lane-record/FR-005)" "done|done · cost unknown · failed" "$(lr_said "$f" | tail -n 1)"
}
lr_registered() { # its own entry, asynchronous
  jq -e '[.hooks.PreToolUse[] | select(any(.hooks[]; .command | contains("lane-record.sh")))] | length == 1 and .[0].matcher == "Bash|Edit|Write|NotebookEdit|Skill|Agent|Task" and (.[0].hooks | length) == 1 and .[0].hooks[0].async == true' \
    "$(lr_hooks)/hooks.json" >/dev/null 2>&1 || lr_red "the hook has a PreToolUse entry of its own with async: true (lane-record/FR-015)"
}
lr_open_close; lr_failed; lr_forwarded; lr_finish_again; lr_no_pass_file; lr_registered
{ [ ! -e "$lrt/called" ] && [ ! -s "$lrt/hook.out" ]; } || lr_red "the hook calls no git and no claude, and prints nothing (lane-record/FR-015) — $(head -c 300 "$lrt/called" 2>/dev/null) $(head -c 300 "$lrt/hook.out")"
mut_run hooks/hooks.json "FR-015 the hook made synchronous" lr_mut hooks.json 's/"async": true/"async": false/' lr_registered
mut_run hooks/session-launch.sh "FR-005 a forwarded pass left open" lr_mut session-launch.sh 's/^  \[ "\$FWD" = 0 \] || lr_close "handed back" "\$LR_USD"; /  /' lr_forwarded
mut_run hooks/session-launch.sh "FR-005 a failed --prepare left open" lr_mut session-launch.sh 's/ lr_close "prepare failed" 0;//' lr_failed
mut_run hooks/session-launch.sh "FR-005 done written before the run is recorded" lr_mut session-launch.sh 's/lr_end "\$PF"   #/lr_end "$PF"; lr_close failed "$LR_USD"   #/' lr_finish_again
mut_run hooks/lane-record-lib.sh "FR-001 the record readable by others" lr_mut lane-record-lib.sh 's/( umask 077; set -C; lr_step/( umask 022; set -C; lr_step/' lr_open_close
[ "$x_fail" -eq 0 ] && ok "a pass: its record opened with the claim's start, mode 600, a step per call, closed with the outcome after the run is recorded; a failed --prepare and a forwarded deploy pass close theirs; the hook is asynchronous, calls no git and prints nothing (lane-record/FR-001, FR-002, FR-005, FR-015)"

# --- when nothing is recorded ------------------------------------------------------------------------------------------------------------
# lane-record/FR-004 lane-record/FR-012 lane-record/FR-016 lane-record/NR-004
head_ "lane record: no sign of life, no record; no claim of this pass, no step; a failure stops nothing (lane-record FR-004, FR-012, FR-016, NR-004)"
x_fail=0
lr_ago() { jq -rn --argjson s "$1" 'now - $s | localtime | strftime("%Y%m%d%H%M.%S")'; }   # <seconds> → touch -t's form
lr_none() { # <label> <a text of the reason>: the pass goes on without a record
  [ "$LR_RC" = 0 ] && grep -qF "record: none ($2" "$lrt/out" && [ -z "$(ls "$lrr"/*.events.jsonl 2>/dev/null)" ] && [ -z "$(cat "$lrs"/lr-session-*.pass.json 2>/dev/null | jq -r '.file | strings')" ] \
    || lr_red "$1: record: none and why, no file, exit 0 (lane-record/FR-012) — rc $LR_RC $(grep record "$lrt/out") $(ls "$lrr" 2>/dev/null | head -3) $(head -c 200 "$lrt/err")"
}
lr_alive_rules() {
  lr_fresh; rm -f "$lrs/$LR_A.alive.json"; lr_prep HEF-1; lr_none "no sign of life" "the recorder gave no sign of life"
  lr_fin HEF-1; lr_e HEF-1 '.owner == null and .runs[0].tag == null and .runs[0].usd == null' "and its row has no tag (lane-record/FR-012)"
  [ -z "$(ls "$lrs"/lr-session-*.pass.json 2>/dev/null)" ] || lr_red "and the session holds no pass any more (lane-record/FR-012)"
  lr_fresh; touch -t "$(lr_ago 660)" "$lrs/$LR_A.alive.json"; lr_prep HEF-1; lr_none "a sign eleven minutes old" "the recorder gave no sign of life"
}
lr_alive_again() { # the hook runs again on an old sign file: its time moves, and the record opens
  lr_fresh; touch -t "$(lr_ago 660)" "$lrs/$LR_A.alive.json"; lr_bash 'ls'; lr_prep HEF-1
  grep -q '^record: implement\.' "$lrt/out" || lr_red "a new call renews the sign (lane-record/FR-012) — $(grep record "$lrt/out")"
}
lr_no_session() { lr_fresh; LR_AS="" lr_prep HEF-1; lr_none "no session id" "this session is not known"; }
lr_silent() { # <label>: the record holds what it held
  lr_bash 'git status'; lr_is "$1: no step (lane-record/FR-004)" "started|started (lr-build)" "$(lr_said "$2")"
}
lr_claims() { # released; claimed again by the same lane; a claim with a pid
  local f j="$lrl/HEF-1.json"; lr_fresh; lr_prep HEF-1; f="$(lr_of HEF-1)"; cp "$j" "$lrt/held"
  jq '.owner = null' "$lrt/held" > "$j"; lr_silent "a claim that was released" "$f"
  jq '.owner.started = "2026-12-30T00:00:00Z"' "$lrt/held" > "$j"; lr_silent "another claim of the item" "$f"
  jq '.owner.pid = 77' "$lrt/held" > "$j"; lr_silent "a claim with a launcher" "$f"
  jq '.owner.mode = "headless"' "$lrt/held" > "$j"; lr_silent "a claim that is no lane's" "$f"
  cp "$lrt/held" "$j"; lr_bash 'git status'; lr_is "control: the claim itself (lane-record/FR-004)" "run|run: git status" "$(lr_said "$f" | tail -n +2)"
}
lr_worker() { # a launched worker, and a session with no pass
  local f; lr_fresh; lr_prep HEF-1; f="$(lr_of HEF-1)"; LR_WORKER=1 lr_silent "a launched worker (lane-record/NR-004)" "$f"
  lr_session "$LR_B" lr-build; LR_AS="$LR_B" lr_silent "a session with no pass (lane-record/NR-004)" "$f"; [ -f "$lrs/$LR_B.alive.json" ] || lr_red "which still gives its sign of life (lane-record/FR-012)"
  LR_AS=lr-session-cccc lr_bash ls; [ ! -e "$lrs/lr-session-cccc.alive.json" ] || lr_red "a session of no set-up project leaves nothing (lane-record/NR-004)"
}
lr_failures() { # FR-016: a folder that cannot be made, torn files, a read-only record
  local f; lr_fresh; mkdir -p "${lrr%/*}"; : > "$lrr"; lr_prep HEF-1; lr_none "a runs folder that cannot be made" "the record could not be written"
  lr_fin HEF-1; lr_e HEF-1 "$LR_DONE" "and --finish goes on (lane-record/FR-016)"
  lr_fresh; lr_prep HEF-1; f="$(lr_of HEF-1)"; cp "$lrl/HEF-1.json" "$lrt/held"; printf '{"id": ' > "$lrl/HEF-1.json"
  lr_bash ls || lr_red "a torn entry: the hook exits 0 (lane-record/FR-016)"; cp "$lrt/held" "$lrl/HEF-1.json"
  printf '{"id": ' > "$lrs/$LR_A.HEF-1.pass.json"; lr_bash ls || lr_red "a torn pass file: the hook exits 0 (lane-record/FR-016)"
  chmod a-w "$f"; lr_fin HEF-1; lr_e HEF-1 "$LR_DONE" "a record that cannot be written: --finish goes on (lane-record/FR-016)"
  printf 'no json' | lr_env bash "$(lr_hooks)/lane-record.sh" >> "$lrt/hook.out" 2>&1 || lr_red "an input that is no JSON: the hook exits 0 (lane-record/FR-016)"
  [ ! -s "$lrt/hook.out" ] || lr_red "and the hook prints nothing (lane-record/FR-015) — $(head -c 300 "$lrt/hook.out")"
}
lr_names() { # the library's own two names against lane-lib.sh's
  local s a b; for s in abcdefgh lr-session-aaaa A_b-1234 short "" 'a b c d e f' '../../../x' "$(printf 'a%.0s' {1..81})" $'abcdefgh\n'; do
    a=0; b=0; lr_lib lr_sid_ok "$s" || a=1; ( . "$REPO/hooks/lane-lib.sh"; valid_sid "$s" ) || b=1; [ "$a" = "$b" ] || lr_red "lr_sid_ok answers as valid_sid (lane-record/FR-004) — '$s': $a and $b"
  done
  lr_is "lr_sessions is session_file's folder (lane-record/FR-004)" "$( . "$REPO/hooks/lane-lib.sh"; dirname "$(session_file x)" )" "$(lr_lib lr_sessions)"
  lr_is "lr_runs_dir is the launcher's folder (lane-record/FR-001)" "$lrr" "$(lr_lib lr_runs_dir "$lrl")"
}
lr_alive_rules; lr_alive_again; lr_no_session; lr_claims; lr_worker; lr_failures; lr_names
mut_run hooks/lane-record-lib.sh "FR-012 the age of the sign not checked" lr_mut lane-record-lib.sh 's/ -mmin -10 2>/ 2>/' lr_alive_rules
mut_run hooks/lane-record.sh "FR-012 the sign not renewed" lr_mut lane-record.sh 's/^touch "\(.*alive\.json\)"/[ -e "\1" ] || touch "\1"/' lr_alive_again
mut_run hooks/lane-record-lib.sh "FR-004 the claim's start not compared" lr_mut lane-record-lib.sh 's/ and \.started == \$s and \.mode/ and .mode/' lr_claims
mut_run hooks/lane-record-lib.sh "FR-004 a launcher's claim taken for the lane's" lr_mut lane-record-lib.sh 's/ and \.mode == "interactive" and \.pid == null'"'"' "\$(lr_entry_of/ and .mode == "interactive"'"'"' "$(lr_entry_of/' lr_claims
mut_run hooks/lane-record.sh "NR-004 a worker recorded" lr_mut lane-record.sh '/^\[ -z "\${HEFESTO_WORKER:-}" \]/d' lr_worker
mut_run hooks/lane-record-lib.sh "FR-016 a record that cannot be opened stops --prepare" lr_mut lane-record-lib.sh 's/RUNTAG=""; lr_mark_unrecorded; }$/die "no record"; }/' lr_failures
mut_run hooks/lane-record-lib.sh "FR-004 a wider session id" lr_mut lane-record-lib.sh 's/^\(lr_sid_ok() .*\){8,80}/\1{1,80}/' lr_names
[ "$x_fail" -eq 0 ] && ok "no record without a sign of life in ten minutes or a known session, and the reason said; no step for a claim that is not this pass's, a worker or a session with no pass; a read-only folder and torn files stop nothing (lane-record/FR-004, FR-012, FR-016, NR-004)"

# --- what a step says ------------------------------------------------------------------------------------------------------------------------
# lane-record/FR-003
head_ "lane record: a step says words of hefesto's own lists, and names (lane-record FR-003)"
x_fail=0
lr_texts() { lr_lib eval 'jq -r --arg wt /r/wt "$LR_STEP_JQ | .text"'; }   # stdin hook inputs → their texts
lr_table() { # stdin <JSON string of a command><TAB><its text>
  local rows got; rows="$(cat)"
  got="$(cut -f1 <<<"$rows" | jq -c '{tool_name: "Bash", tool_input: {command: .}}' | lr_texts)"
  lr_is "the text of each command (lane-record/FR-003)" "$(cut -f2 <<<"$rows")" "$got"
}
lr_commands() {
  lr_table <<'EOF'
"A=1 git push x"	run: git push …
"/usr/bin/git status"	run: git status
"git"	run: git
"  git   status  "	run: git status
"git status; rm x"	run: git status …
"git;status"	run: git …
"git -C /x status"	run: git …
"git\nstatus"	run: git …
"\"git\" x"	run: a command
"# text"	run: a command
"cd x && y"	run: cd …
"gh pr view 7"	run: gh pr …
"make deploy"	run: make …
"python secret.py"	run: python …
"frobnicate --now"	run: a command
"git s3cr3t"	run: git …
"git tmp/push"	run: git …
"npm run s3cr3t"	run: npm run …
"bash tests/smoke.sh --changed"	run: bash smoke.sh …
"bash hooks/ledger.sh show HEF-1"	run: bash ledger.sh show …
"/x/hooks/ledger.sh next"	run: ledger.sh next
"bash other.sh"	run: a command
"bash -c \"x\""	run: a command
"bash"	run: a command
""	run: a command
7	run: a command
null	run: a command
EOF
}
lr_scripts() { # each script of the list is one of hefesto's own
  local s; s="$(lr_lib eval 'jq -rn "${LR_STEP_JQ%%def tools:*} scripts[]"')"; [ "$(wc -w <<<"$s")" -ge 10 ] || lr_red "the list of scripts is read — '$s'"
  for s in $s; do [ -f "$REPO/hooks/$s" ] || [ -f "$REPO/tests/$s" ] || lr_red "'$s' is a file of hooks/ or tests/ (lane-record/FR-003)"; done
}
lr_files() { # paths, a skill's and an agent's name
  local got; got="$(jq -nc '("/r/wt/src/a.go", "/r/wt/../../x", "/r/wt/a/../b", "/r/wtx/a", "/etc/passwd", "src/a.go", 7, null, "/r/wt/a\nb\u001b", "/r/wt/a..b") | {tool_name: "Edit", tool_input: {file_path: .}}' | lr_texts)"
  lr_is "a file's path in the worktree, or that it is outside (lane-record/FR-003)" "$(printf 'edit %s\n' src/a.go 'a file outside the worktree' 'a file outside the worktree' 'a file outside the worktree' 'a file outside the worktree' 'a file outside the worktree' \
    'a file outside the worktree' 'a file outside the worktree' 'a b ' a..b)" "$got"
  got="$(jq -nc '{tool_name: "Skill", tool_input: ({skill: ("hefesto:hef.spec", "x y", 7)}, {})}, (("Agent", "Task") as $t | {tool_name: $t, tool_input: ({subagent_type: ("Explore", "a b")}, {prompt: "p", description: "d"})}), {tool_name: "Read", tool_input: {}}, {tool_name: "Bash"}' | lr_texts)"
  lr_is "a skill's and an agent's name, or that it is one (lane-record/FR-003)" "$(printf '%s\n' /hefesto:hef.spec 'a skill' 'a skill' 'a skill' 'agent: Explore' 'an agent' 'an agent' 'agent: Explore' 'an agent' 'an agent' 'run: a command')" "$got"
}
lr_commands; lr_scripts; lr_files
mut_run hooks/lane-record-lib.sh "FR-003 the command's own word when the list has none" lr_mut lane-record-lib.sh 's/first(\$l\[\] | select(\. == \$x)) \/\/ null;/first($l[] | select(. == $x)) \/\/ (if $x == "" then null else $x end);/' lr_commands
mut_run hooks/lane-record-lib.sh "FR-003 an unknown second word shown" lr_mut lane-record-lib.sh 's/then \$n\.w | listed(programs\[\$p\] \/\/ \[\]) else null end/then $n.w else null end/' lr_commands
mut_run hooks/lane-record-lib.sh "FR-003 the second word read by its base name" lr_mut lane-record-lib.sh 's/then \$n\.w | listed(programs/then $n.w | base | listed(programs/' lr_commands
mut_run hooks/lane-record-lib.sh "FR-003 a path with .. taken for the worktree's" lr_mut lane-record-lib.sh 's/ and (split("\/") | index(\[".."\]) | not)$//' lr_files
[ "$x_fail" -eq 0 ] && ok "a step's text: a program and its subcommand from the lists, 'a command' for any other, a path inside the worktree only, a skill's and an agent's name (lane-record/FR-003)"

# --- what is kept -------------------------------------------------------------------------------------------------------------------------------
# lane-record/FR-013 lane-record/FR-014
head_ "lane record: a record has a limit in size, in number and in age (lane-record FR-013, FR-014)"
x_fail=0
mkdir -p "$lrt/slow"; printf '#!/bin/bash\n%s "$@"; sleep 1\n' "$(command -v wc)" > "$lrt/slow/wc"; chmod +x "$lrt/slow/wc"   # SlowWc: every caller has the size before any writes
lr_pad() { head -c "$(($2 - $(wc -c < "$1") - 1))" /dev/zero | tr '\0' x >> "$1"; echo >> "$1"; }   # <record> <size> → the record filled to that size
lr_full() { # calls in a row, calls at the same moment, then --finish
  local f i; lr_fresh; lr_prep HEF-1; f="$(lr_of HEF-1)"; lr_pad "$f" 507900
  for i in 1 2 3; do lr_bash 'git status'; done
  for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do lr_bash 'git status' & done; wait
  lr_fin HEF-1; lr_is "one full, then nothing but done (lane-record/FR-013)" "full|the record is full — later steps are not kept
done|done · cost unknown · failed" "$(tail -n 2 "$f" | lr_said /dev/stdin)"
  [ "$(grep -c '"event":"full"' "$f")" = 1 ] && [ "$(wc -c < "$f")" -le 524288 ] || lr_red "at most 512 KB, with one full (lane-record/FR-013, SC-004) — $(wc -c < "$f") bytes, $(grep -c '"event":"full"' "$f") full"
}
lr_append_all() { local i; PATH="$lrt/slow:$PATH"; for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do lr_append "$1" "$(lr_step run "run: git status")" & done; wait; }
lr_crowd() { # twenty that all read the size at the same moment
  local f="$lrt/crowd.events.jsonl"; rm -f "$lrt"/crowd.*; : > "$f"; lr_pad "$f" 507900; lr_lib lr_append_all "$f"
  [ "$(grep -c '"event":"full"' "$f")" = 1 ] || lr_red "one full from calls at the same moment (lane-record/FR-013) — $(grep -c '"event":"full"' "$f")"
}
lr_short_after() { # a long step that does not fit, then a short one that would
  local f="$lrt/short.events.jsonl"; rm -f "$lrt"/short.*; : > "$f"; lr_pad "$f" 507554
  lr_lib lr_append "$f" "$(printf 'y%.0s' {1..400})"; lr_lib lr_append "$f" '{"type":"step","event":"run","text":"run: ls"}'
  lr_is "nothing after full, however short (lane-record/FR-013)" "full" "$(tail -n 1 "$f" | jq -r .event)"
}
lr_longest() { # the longest line there can be: 80 characters of 4 bytes
  local n; n="$(jq -nc '{tool_name: "Write", tool_input: {file_path: ("/r/wt/" + ("𝒳" * 90))}}' | lr_lib eval 'LC_ALL=C; jq -c --arg wt /r/wt "$LR_STEP_JQ" | wc -c')"
  { [ "$n" -gt 380 ] && [ "$n" -le 400 ]; } || lr_red "a step is at most 400 bytes (lane-record/FR-013) — $n"
}
lr_kept() { # five streams and records together, and a sixth
  local i; lr_fresh; mkdir -p "$lrr"
  for i in 1 2 3; do echo x > "$lrr/HEF-1.implement.2026010${i}T000000Z.lane$i.events.jsonl"; : > "$lrr/HEF-1.implement.2026010${i}T000000Z.lane$i.full"; touch -t "2026010${i}0000" "$lrr/HEF-1.implement.2026010${i}T000000Z.lane$i.events.jsonl"; done
  for i in 4 5; do echo x > "$lrr/HEF-1.verify.2026010${i}T000000Z.$i.events.jsonl"; touch -t "2026010${i}0000" "$lrr/HEF-1.verify.2026010${i}T000000Z.$i.events.jsonl"; done
  lr_prep HEF-1; lr_is "an item keeps its five newest streams and records together (lane-record/FR-014)" 5 "$(find "$lrr" -name 'HEF-1.*.events.jsonl' | wc -l | tr -d ' ')"
  [ ! -e "$lrr/HEF-1.implement.20260101T000000Z.lane1.events.jsonl" ] && [ ! -e "$lrr/HEF-1.implement.20260101T000000Z.lane1.full" ] && [ -f "$(lr_of HEF-1)" ] || lr_red "the oldest goes, with its marker (lane-record/FR-014) — $(ls "$lrr")"
}
lr_old() { # 31 days, 29 days, a background stream of 31 days, a name that is no record's
  local f; lr_fresh; mkdir -p "$lrr"; for f in HEF-1.plan.20260101T000000Z.lane1.events.jsonl HEF-1.plan.20260101T000000Z.lane1.full HEF-1.plan.20260102T000000Z.22.events.jsonl HEF-1.x.lane1.y.events.jsonl; do echo x > "$lrr/$f"; touch -t "$(lr_ago 2678400)" "$lrr/$f"; done
  echo x > "$lrr/HEF-1.plan.20260103T000000Z.lane3.events.jsonl"; touch -t "$(lr_ago 2505600)" "$lrr/HEF-1.plan.20260103T000000Z.lane3.events.jsonl"; lr_lib lr_prune_old
  lr_is "a lane's record goes 30 days after its last step, a background stream stays (lane-record/FR-014)" "$(printf '%s\n' HEF-1.plan.20260102T000000Z.22.events.jsonl HEF-1.plan.20260103T000000Z.lane3.events.jsonl HEF-1.x.lane1.y.events.jsonl)" "$(ls "$lrr")"
}
lr_full; lr_crowd; lr_short_after; lr_longest; lr_kept; lr_old
mut_run hooks/lane-record-lib.sh "FR-013 no limit" lr_mut lane-record-lib.sh 's/-le "\$LR_STEPS_MAX" \]/-ge 0 ]/' lr_full
mut_run hooks/lane-record-lib.sh "FR-013 a full from each call at the same moment" lr_mut lane-record-lib.sh 's/( set -C; : > "/( : > "/' lr_crowd
mut_run hooks/lane-record-lib.sh "FR-013 a short step after full" lr_mut lane-record-lib.sh 's/ \[ ! -e "\${1%\.events\.jsonl}\.full" \] || return 0 / /' lr_short_after
mut_run hooks/lane-record-lib.sh "FR-014 a background stream removed by its age" lr_mut lane-record-lib.sh "s/ -name '\*\.lane\*\.events\.jsonl' / /; s/^    \[\[ \"\${f##\*\/}\" =~ \^\${LR_FILE_RE}\\\$ \]\] && rm/    rm/" lr_old
mut_run hooks/lane-record-lib.sh "FR-014 every record kept" lr_mut lane-record-lib.sh "s/^  lr_prune_item \"\\\$LR_RD\" \"\\\$ID\"\$/  :/" lr_kept
lr_time() { # SC-005: the hook's own time over 50 calls, as it is printed; it depends on the host, so it never fails the suite
  local i t; lr_fresh; lr_prep HEF-1; : > "$lrt/times"
  for i in {1..50}; do t="$(jq -n now)"; lr_bash 'git status'; jq -n --argjson t "$t" '(now - $t) * 1000' >> "$lrt/times"; done
  t="$(jq -s 'sort | .[25] | floor' "$lrt/times")"
  if [ "$t" -le 150 ]; then ok "SC-005: the hook's median time over 50 calls is $t ms (lane-record/FR-015)"
  else printf '  \033[33mWARN\033[0m SC-005: the hook took a median of %s ms over 50 calls, over 150 ms (measured, not gating: no call waits for it)\n' "$t"; fi
}
[ "$SMOKE_TIER" = mutants ] || lr_time
[ "$x_fail" -eq 0 ] && ok "a record stops at its limit with one full step, also when calls come at the same moment; five per item, 30 days, and a background stream keeps its own rule (lane-record/FR-013, FR-014, SC-004)"
