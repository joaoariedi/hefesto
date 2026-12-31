# shellcheck shell=bash
# shellcheck disable=SC2016,SC2154  # jq programs and sed scripts are single-quoted on purpose; the ur_ names are smoke-ui-reads.sh's
#
# ui-live-reads (HEF-91) smoke checks: what a run leaves on its row and `ledger.sh runs`, `run-follow.sh --json`,
# `ledger.sh lanes --json`, `branches --json` and `watch --json`, each rule with its mutant. That no read writes, the version
# and time of each, and the paths a tag may name are in tests/smoke-ui-reads-security.sh.
#
# SOURCED by tests/smoke.sh after tests/smoke-ui-reads.sh, whose fixture and helpers it uses, and before
# tests/smoke-ui-reads-security.sh, which removes that fixture.

if ! declare -F ur_lg ur_put ur_act ur_killed ur_is ur_no ur_board head_ ok bad >/dev/null || [ -z "${ur_t:-}" ]; then
  if declare -F bad >/dev/null; then bad "tests/smoke-ui-reads-live.sh: source it after tests/smoke-ui-reads.sh and before its security part (needs the ur_ fixture)"
  else echo "tests/smoke-ui-reads-live.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

# --- the fixture: FakeClaude (a worker that prints a stream, and the session list), the runs folder ----------------------------
ul_t="$ur_t/live"; mkdir -p "$ul_t/bin" "$ul_t/cfg"
cat > "$ul_t/bin/claude" <<EOF
#!/bin/bash
if [ "\$*" = "agents --json" ]; then [ ! -f "$ul_t/agents.sleep" ] || exec sleep 60; cat "$ul_t/agents.json"; exit "\$(cat "$ul_t/agents.rc" 2>/dev/null || echo 0)"; fi
prev=""; for a in "\$@"; do [ "\$prev" != -w ] || git worktree add -q "\$PWD/.claude/worktrees/\$a" -b "worktree-\$a" >/dev/null 2>&1; prev="\$a"; done
if [ -f "$ul_t/claude.sleep" ]; then echo \$\$ > "$ul_t/claude.pid"; sleep 60; fi
cat "$ul_t/stream.jsonl"
EOF
chmod +x "$ul_t/bin/claude"
ul_rd="$XDG_CACHE_HOME/hefesto/runs/$(printf '%s' "$ur_wd" | cksum | cut -d' ' -f1)"   # session-launch.sh's folder for ur_w
ul_hooks() { printf '%s' "${UR_HOOKS:-$REPO/hooks}"; }
ul_env() { ur_env env PATH="$ul_t/bin:$PATH" CLAUDE_CONFIG_DIR="$ul_t/cfg" "$@"; }
ul_sl() { (cd "$ur_w" && ul_env bash "$(ul_hooks)/session-launch.sh" "$@") </dev/null >"$ul_t/sl.out" 2>"$ur_t/err"; }
ul_lg() { (cd "${UL_IN:-$ur_w}" && ul_env bash "$(ul_hooks)/ledger.sh" "$@") 2>"$ur_t/err"; }
ul_rf() { (cd "$ur_w" && ul_env env RUN_FOLLOW_WAIT="${UL_WAIT:-4}" bash "$(ul_hooks)/run-follow.sh" "$@") 2>"$ur_t/err"; }
ul_e() { jq -e "$2" "$ur_wd/$1.json" >/dev/null 2>&1 || ur_red "$3 — got $(jq -c '{phase, owner, runs}' "$ur_wd/$1.json" 2>&1 | head -c 700) $(tail -c 300 "$ur_t/err")"; }   # <id> <jq test> <label>
ul_set() { jq "$2" "$ur_wd/$1.json" > "$ul_t/e.tmp" && mv "$ul_t/e.tmp" "$ur_wd/$1.json"; }
ul_conf() { ur_cfg | jq "${1:-.}" > "$ur_w/.claude/project-status.json"; }   # the board config, changed by a jq filter
ul_result() { # $1 the summary, a jq expression → the stream of a run that reports it, outcome failed (the phase stays)
  printf '%s\n' '{"type":"system","subtype":"init","model":"opus"}' > "$ul_t/stream.jsonl"
  jq -nc '{type: "result", subtype: "success", total_cost_usd: 0.5, session_id: "s1", structured_output: {summary: ('"$1"'), route: "fix", outcome: "failed", pr_url: null, blocked_on: null}}' >> "$ul_t/stream.jsonl"
}
ul_until() { # $1 tenths of a second at most, then a command → 0 as soon as it answers 0
  local i=0 n="$1"; shift; until "$@" >/dev/null 2>&1; do [ "$i" -lt "$n" ] || return 1; sleep 0.1; i=$((i + 1)); done
}

# --- FR-015: the run's row ------------------------------------------------------------------------------------------------------
# ui-live-reads/FR-015
head_ "ui live reads: a run leaves its summary, start and tag on its row (ui-live-reads FR-015, SC-007)"
x_fail=0
ul_six() { # six launches: six summaries, five kept streams
  local n o; ur_clean; ur_board; ur_put "$ur_wd" HEF-4 .
  for n in 1 2 3 4 5 6; do
    ul_result "\"run $n: did\\tit\\u0007 \\u009bok\\n\" + (\"x\" * 2500)"; ul_set HEF-4 '.phase = "implement" | .attempts = 0'; ul_sl implement HEF-4
  done
  ul_e HEF-4 '.owner == null and (.runs | length) == 6 and ([.runs[].summary[0:16]] == [range(1; 7) | "run \(.): did it ok\n"[0:16]]) and all(.runs[]; (.summary | length) == 2000)' "six runs leave six summaries, cut at 2,000 characters, without control characters (ui-live-reads/FR-015, SC-007)"
  ul_e HEF-4 'all(.runs[]; (.tag | test("^implement\\.[0-9TZ]+\\.[0-9]+$")) and (.started | fromdate) <= (.at | fromdate))' "each row has its start and its run tag (ui-live-reads/FR-015)"
  o="$(ul_lg runs HEF-4 --json)"
  ur_is "the pruned stream is null, the five kept ones are there (ui-live-reads/FR-016, SC-007)" '[.runs[].events | . == null] == [true, false, false, false, false, false]' "$o"
  while IFS= read -r n; do [ -f "$n" ] || ur_red "a listed stream exists (ui-live-reads/FR-016) — '$n'"; done < <(jq -r '.runs[1:][].events' <<<"$o")
}
ul_none() { # a crash with no result, and an outcome that is no object: recorded, the claim released, no summary
  ur_clean; ur_board; ur_put "$ur_wd" HEF-4 .
  printf '%s\n' '{"type":"system","subtype":"init"}' '{"type":"assistant","message":{"content":[]}}' > "$ul_t/stream.jsonl"; ul_sl implement HEF-4
  ul_e HEF-4 '.owner == null and (.runs | length) == 1 and .runs[0].summary == null and .runs[0].tag != null' "a run with no structured output is recorded with a null summary (ui-live-reads/FR-015)"
}
ul_finish() { # an interactive lane's outcome
  ur_clean; ur_board; ul_conf '.orchestrate.lane_mode = "interactive"'; ur_put "$ur_wd" HEF-5 '.phase = "implement"'
  printf '{"summary": "done in the lane", "route": "fix", "outcome": "failed"}\n' > "$ul_t/out.json"
  ul_sl implement HEF-5 --prepare --lane ur-build; ul_sl implement HEF-5 --finish --lane ur-build --outcome-file "$ul_t/out.json"
  ul_e HEF-5 '.owner == null and .runs[-1].summary == "done in the lane" and .runs[-1].tag == null and .runs[-1].started != null and .runs[-1].note == "in-lane"' "--finish stores the lane's summary (ui-live-reads/FR-015)"
  # a worker's words are no output of the launcher, nor of what a session reads: only `runs` prints them (forge-setup SC-004)
  ! grep -qF 'done in the lane' "$ul_t/sl.out" || ur_red "--finish does not print the summary (ui-live-reads/FR-015)"
  { [ "$(ul_lg show HEF-5 | jq -c '[.id, (.runs | length), (.runs[-1] | has("summary"))]')" = '["HEF-5",1,false]' ] && [ "$(ul_lg list | jq -c '[.[] | .id, (.runs[-1] | has("summary"))]')" = '["HEF-5",false]' ]; } \
    || ur_red "show and list leave the summary out, and nothing else (ui-live-reads/FR-015) — $(ul_lg show HEF-5 | head -c 400)"
  ur_is "runs prints it (ui-live-reads/FR-015)" '.runs[-1].summary == "done in the lane"' "$(ul_lg runs HEF-5 --json)"
  ul_conf
}
ul_record() { # record_run on its own, with a ledger that prints its arguments and its stdin
  local o rc=0; printf '#!/bin/bash\nprintf "%%s\\n" "$*"; cat\n' > "$ul_t/bin/echo-ledger"; chmod +x "$ul_t/bin/echo-ledger"
  # shellcheck disable=SC2034,SC2317  # the launcher's globals, for the sourced part
  o="$(set -o pipefail; HERE="$(ul_hooks)" LEDGER="$ul_t/bin/echo-ledger" ID=HEF-1 ROLE=plan RUNTAG=plan.x.1; . "$HERE/launch-item.sh"; record_run "$ul_t/not-there.json" --exit 3)" || rc=$?
  { [ "$rc" = 0 ] && [ "$o" = "run HEF-1 --role plan --exit 3 --tag plan.x.1 --summary-stdin" ]; } || ur_red "an outcome that cannot be read stops nothing (ui-live-reads/FR-015) — rc $rc '$o'"
}
ul_tier1() { # a red suite before the verifier: the run's summary is the outcome's. $1 set: the outcome file cannot be written
  local wt="$ur_w/.claude/worktrees/HEF-4" c='echo RED; exit 3'; ur_clean; ur_board
  [ -e "$wt/.git" ] || git -C "$ur_w" worktree add -q "$wt" -b worktree-HEF-4 >/dev/null 2>&1
  [ -z "${1:-}" ] || c="for f in $ul_rd/HEF-4.verify.*.result.json.tests; do mkdir \"\${f%.tests}.sum\"; done; exit 3"
  ur_put "$ur_wd" HEF-4 ".phase = \"verify\" | .route = \"fix\" | .worktree = \"$wt\" | .branch = \"worktree-HEF-4\""
  ur_cfg | jq --arg c "$c" '.orchestrate.tests = $c' > "$ur_w/.claude/project-status.json"; ul_sl verify HEF-4; ul_conf
}
ul_tests() {
  ul_tier1; ul_e HEF-4 '.owner == null and .runs[-1].exit == 3 and (.runs[-1].summary | startswith("orchestrate.tests failed (exit 3)"))' "a red suite leaves its summary (ui-live-reads/FR-015)"
  ul_tier1 unwritable; ul_e HEF-4 '.owner == null and .runs[-1].exit == 3 and .runs[-1].summary == null' "an outcome file that cannot be written: the run is recorded and the claim released (ui-live-reads/FR-015)"
  grep -qF 'cannot read the tests output' "$ur_t/err" || ur_red "and the launch then says so (ui-live-reads/FR-015) — $(tail -c 300 "$ur_t/err")"
}
UL_CUT='s/^\(.*< <(tail -n 40 "\$2" 2>\/dev\/null)\)$/\1 | head -c 60/'   # an outcome file cut short, as a full disk leaves it
ul_cut() { # it holds no FAIL verdict: the entry must not move on to pr
  ul_tier1; ul_e HEF-4 '.phase == "verify" and .owner == null and .runs[-1].exit == 3 and .verdicts == []' "an outcome file cut short is refused, never read as a pass (ui-live-reads/FR-015)"
}
ul_stop() { # a stopped launcher whose stdin nobody closes: the trap records the run without reading it. $1 tenths to wait for the end
  local lp op; ur_clean; ur_board; ur_put "$ur_wd" HEF-4 '.phase = "implement"'; ul_result '"never"'
  rm -f "$ul_t/in" "$ul_t/claude.pid"; mkfifo "$ul_t/in"; exec 6<>"$ul_t/in"; : > "$ul_t/claude.sleep"
  (cd "$ur_w" && ul_env bash "$(ul_hooks)/session-launch.sh" implement HEF-4) <"$ul_t/in" >/dev/null 2>"$ur_t/err" & lp=$!
  ul_until 300 test -s "$ul_t/claude.pid" || ur_red "the fixture's worker must start"
  op="$(jq -r '.owner.pid // empty' "$ur_wd/HEF-4.json")"; [ -z "$op" ] || kill -TERM "$op" 2>/dev/null
  ul_until "${1:-300}" jq -e '.owner == null' "$ur_wd/HEF-4.json"
  ul_e HEF-4 '.owner == null and .runs[-1].exit == 143 and .runs[-1].summary == null and .runs[-1].tag != null' "a stopped launcher records its run and never waits on its stdin (ui-live-reads/FR-015)"
  exec 6>&-; [ -z "$op" ] || kill -9 "$op" 2>/dev/null; wait "$lp" 2>/dev/null; rm -f "$ul_t/claude.sleep"
}
ul_stop_quick() { ul_stop 80; }
ul_released() { # the claim is released while its run goes on (dropped, folded): the row still has a start, the launch's
  local r=(ul_env env HEFESTO_LAUNCHER=1 bash -c 'cd "$1" && bash "$2/ledger.sh" run HEF-4 --role implement --exit 0 --usd 1 --pid 77 --tag "$3"' _ "$ur_w" "$(ul_hooks)")
  ur_clean; ur_put "$ur_wd" HEF-4 '.owner = null'; "${r[@]}" implement.20261201T000001Z.77 >/dev/null 2>"$ur_t/err"
  ul_e HEF-4 '.runs[-1].started == "2026-12-01T00:00:01Z" and .runs[-1].tag == "implement.20261201T000001Z.77"' "a run whose claim was released meanwhile keeps its start (ui-live-reads/FR-015)"
  "${r[@]}" implement.a.1 >/dev/null 2>"$ur_t/err"; ul_e HEF-4 '.runs[-1] | .tag == "implement.a.1" and has("started") and .started == null' "a tag with no time gives none, and the run is recorded (ui-live-reads/FR-015)"
}
ul_tag() { # what names a file is held to its shape
  ur_clean; ur_put "$ur_wd" HEF-4 .
  ur_no "a run tag with a path (ui-live-reads/FR-015)" "--tag must be a run tag" ul_env env HEFESTO_LAUNCHER=1 bash -c 'cd "$1" && bash "$2/ledger.sh" run HEF-4 --role plan --exit 0 --usd 0 --tag ../x' _ "$ur_w" "$(ul_hooks)"
}
ul_six; ul_none; ul_finish; ul_record; ul_tests; ul_stop; ul_released; ul_tag
mut_run hooks/ledger.sh "no start once the claim is released (ui-live-reads/FR-015)" ur_killed ledger.sh 's/^\( *started: ((if .* else null end)\) \/\/ (\$tag .*$/\1),/' ul_released
if ur_mut session-launch-tests.sh "$UL_CUT"; then ul_cut; else x_fail=1; fi; unset UR_HOOKS
mut_run hooks/session-launch-tests.sh "an outcome file cut short taken as it is (ui-live-reads/FR-015)" ur_killed session-launch-tests.sh "$UL_CUT; "'s/^  SO="\$(jq -ce .* "\$OUT\.sum" 2/  SO="$(cat "$OUT.sum" 2/' ul_cut
mut_run hooks/ledger-notes.sh "the summary uncut (ui-live-reads/FR-015)" ur_killed ledger-notes.sh 's/^    | \.\[0:2000\] |/    |/' ul_six
mut_run hooks/ledger-notes.sh "control characters kept in the summary (ui-live-reads/FR-015)" ur_killed ledger-notes.sh "s/^  head -c 16384 | jq -Rsc 'explode .* | implode\$/  head -c 16384 | jq -Rsc './" ul_six
mut_run hooks/ledger.sh "the start left off the row (ui-live-reads/FR-015)" ur_killed ledger.sh '/^ *started: ((if \$mine then/d' ul_six
mut_run hooks/session-launch.sh "the outcome not handed to the record (ui-live-reads/FR-015)" ur_killed session-launch.sh 's/^record_run "\$OUT" /record_run "" /' ul_six
mut_run hooks/session-launch.sh "--finish without its summary (ui-live-reads/FR-015)" ur_killed session-launch.sh 's/{ record_run - --exit 0/{ record_run "" --exit 0/' ul_finish
mut_run hooks/launch-item.sh "an unreadable summary stops the record (ui-live-reads/FR-015)" ur_killed launch-item.sh 's/"\$src" 2>\/dev\/null || true; }/"$src" 2>\/dev\/null; }/' ul_record
mut_run hooks/session-launch-tests.sh "an unwritable outcome file stops the record (ui-live-reads/FR-015)" ur_killed session-launch-tests.sh 's/> "\$OUT\.sum"; } 2>\/dev\/null || true/> "$OUT.sum"; } 2>\/dev\/null || exit 1/' ul_tests
mut_run hooks/session-launch.sh "the summary read in the stop trap (ui-live-reads/FR-015)" ur_killed session-launch.sh 's/record_run "" --exit 143/record_run - --exit 143/' ul_stop_quick
mut_run hooks/ledger.sh "show prints a run's summary (ui-live-reads/FR-015)" ur_killed ledger.sh 's/ \&\& E=\$(jq "\$JQ_NO_SUMMARY" <<<"\$E") || exit 1$/ || exit 1/' ul_finish
mut_run hooks/ledger.sh "list prints a run's summary (ui-live-reads/FR-015)" ur_killed ledger.sh 's/ | map(\$JQ_NO_SUMMARY)"/"/' ul_finish
mut_run hooks/ledger.sh "any text taken as a run tag (ui-live-reads/FR-015)" ur_killed ledger.sh 's/^    \[ -z "\$RTAG" \] || .*$/    :/' ul_tag
[ "$x_fail" -eq 0 ] && ok "a run's row: summary (at most 2,000 characters, no control characters), start and tag, from a launch, a red suite and --finish; one that cannot be read, a crash and a stopped launcher still record the run and free the claim (ui-live-reads/FR-015, SC-007)"

# --- FR-016: the runs of an entry ---------------------------------------------------------------------------------------------------
# ui-live-reads/FR-016
head_ "ui live reads: ledger.sh runs lists each run, the one going on too (ui-live-reads FR-016)"
x_fail=0
ul_stream() { mkdir -p "$ul_rd"; printf '%s\n' "${2:-{\}}" > "$ul_rd/$1.events.jsonl"; }   # $1 <id>.<tag>, $2 its text
ul_runs_fx() {
  ur_clean; rm -rf "${ul_rd:?}"; ul_stream HEF-1.implement.b.2; ul_stream HEF-1.verify.c.3
  ur_put "$ur_wd" HEF-1 '.owner = {session_name: "verify-HEF-1", role: "verify", started: "2026-12-05T00:00:00Z", pid: 77} | .runs = [
    {role: "plan", session_name: "plan-HEF-1", exit: 0, usd: 1.5, at: "2026-12-01T00:00:00Z"},
    {role: "implement", session_name: "impl-HEF-1", exit: 1, usd: 0, at: "2026-12-02T00:00:00Z", started: "2026-12-01T23:00:00Z", tag: "implement.a.1", summary: "gone", note: "n"},
    "odd",
    {role: "implement", session_name: "impl-HEF-1", exit: 0, usd: 0, at: "2026-12-03T00:00:00Z", started: "2026-12-02T23:00:00Z", tag: "implement.b.2", summary: "kept \u0007here", session_id: "s"}]'
  jq -n '{file: "HEF-1.verify.c.3.events.jsonl", started: "2026-12-05T00:00:00Z", role: "verify"}' > "$ul_rd/HEF-1.current"
}
ul_runs() {
  local o; ul_runs_fx; o="$(ul_lg runs HEF-1 --json)"
  ur_is "every row, oldest first, then the run going on (ui-live-reads/FR-016)" '[.runs[] | [.role, .state, .exit, .tag]] == [["plan", "ended", 0, null], ["implement", "ended", 1, "implement.a.1"], ["implement", "ended", 0, "implement.b.2"], ["verify", "running", null, "verify.c.3"]]' "$o"
  ur_is "the documented fields and no other (ui-live-reads/FR-016)" 'all(.runs[]; keys_unsorted == ["role", "session_name", "state", "exit", "usd", "started", "at", "summary", "note", "tag", "events", "record"]) and .id == "HEF-1"' "$o"
  ur_is "a row of an earlier release has a null summary and tag (ui-live-reads/FR-016)" '.runs[0] | .summary == null and .tag == null and .started == null and .events == null and .usd == 1.5' "$o"
  ur_is "a stream's path only while it is there (ui-live-reads/FR-016)" "[.runs[].events] == [null, null, \"$ul_rd/HEF-1.implement.b.2.events.jsonl\", \"$ul_rd/HEF-1.verify.c.3.events.jsonl\"]" "$o"
  ur_is "a row that is no run is named, and hides no other (ui-live-reads/FR-016)" '.problems == [{run: 3, why: "its run 3 is not an object"}] and .runs[2].summary == "kept here"' "$o"
}
ul_runs_other() { # .current belongs to another claim; a lane's own claim has no launcher; an unknown id
  local o; ul_runs_fx; ul_set HEF-1 '.owner.started = "2026-12-06T00:00:00Z"'; o="$(ul_lg runs HEF-1 --json)"
  ur_is "another claim's stream is not this run's (ui-live-reads/FR-016)" '.runs[-1] | .state == "running" and .tag == null and .events == null' "$o"
  ul_set HEF-1 'del(.owner.pid)'; o="$(ul_lg runs HEF-1 --json)"; ur_is "a claim with no launcher is a run too, with no record (ui-live-reads/FR-016, lane-record/FR-009)" '.runs[-1] | .state == "running" and .role == "verify" and .tag == null and .events == null and .record == "none"' "$o"
  ur_no "an unknown id (ui-live-reads/FR-016)" "no entry 'HEF-9'" ur_lg runs HEF-9 --json
}
ul_runs_reaped() { # the launcher died: `reap` writes the row, which keeps the claim's start and stream; not another claim's stream
  local o; ul_runs_fx; ul_set HEF-1 '.owner.pid = null | .owner.mode = "headless"'; TZ=UTC touch -t 202612050000.00 "$ur_wd/HEF-1.lease"
  ul_lg reap >/dev/null; o="$(ul_lg runs HEF-1 --json)"
  ur_is "a run whose launcher died keeps its start and its stream (ui-live-reads/FR-016)" ".runs[-1] | .state == \"ended\" and .started == \"2026-12-05T00:00:00Z\" and .tag == \"verify.c.3\" and .events == \"$ul_rd/HEF-1.verify.c.3.events.jsonl\" and (.note | contains(\"lease\"))" "$o"
  ul_runs_fx; ul_set HEF-1 '.owner.pid = null | .owner.mode = "headless" | .owner.started = "2026-12-04T00:00:00Z"'; TZ=UTC touch -t 202612050000.00 "$ur_wd/HEF-1.lease"
  ul_lg reap >/dev/null; o="$(ul_lg runs HEF-1 --json)"
  ur_is "and never another claim's stream (ui-live-reads/FR-016)" '.runs[-1] | .state == "ended" and .started == "2026-12-04T00:00:00Z" and .tag == null and .events == null' "$o"
}
ul_runs; ul_runs_other; ul_runs_reaped
mut_run hooks/ledger-lanes.sh "a dead launcher's run without its start (ui-live-reads/FR-016)" ur_killed ledger-lanes.sh 's/ started: (\.owner\.started \/\/ null),//' ul_runs_reaped
mut_run hooks/ledger-reads-live.sh "a dead launcher's run given any stream of the item (ui-live-reads/FR-016)" ur_killed ledger-reads-live.sh 's/select(\$s != "" and \.started == \$s) | //' ul_runs_reaped
mut_run hooks/ledger-reads-live.sh "a pruned stream still given a path (ui-live-reads/FR-016)" ur_killed ledger-reads-live.sh 's/if \.tag != null and (\$kept | index(\[\$f\])) then/if .tag != null then/' ul_runs
mut_run hooks/ledger-reads-live.sh "a running run left out (ui-live-reads/FR-016)" ur_killed ledger-reads-live.sh 's/if (\$o | type) != "object" then empty/if true then empty/' ul_runs
mut_run hooks/ledger-reads-live.sh "any stream of the item taken for the run going on (ui-live-reads/FR-016)" ur_killed ledger-reads-live.sh 's/ and \$cur\.started == \$o\.started and/ and/' ul_runs_other
mut_run hooks/ledger-reads-live.sh "an odd run dropped without a word (ui-live-reads/FR-016)" ur_killed ledger-reads-live.sh 's/(\$rows + \$now)\[\] | select(\.why != null)/empty/' ul_runs
[ "$x_fail" -eq 0 ] && ok "runs --json: each row oldest first and the one going on, a stream's path only while it is kept, an odd row named (ui-live-reads/FR-016)"

# --- FR-017: the stream as JSON lines -------------------------------------------------------------------------------------------------
# ui-live-reads/FR-017 ui-read-contract/FR-001
head_ "ui live reads: run-follow.sh --json gives the steps the text form narrates (ui-live-reads FR-017, SC-008)"
x_fail=0
UL_TEXT='· started (opus)
· /hefesto:hef.spec
· write src/a.go
· edit src/b.go
· run: go test ./...
· agent: Explore
· agent: look around
· says: two words
■ done (success) · $0.42 · pr'
ul_follow_fx() { # a stream with every event type, and an earlier run of the same item
  ur_clean; rm -rf "${ul_rd:?}"; ur_put "$ur_wd" HEF-1 .
  ul_stream HEF-1.implement.b.2 '{"type":"system","subtype":"init","model":"opus"}
{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"hefesto:hef.spec"}},{"type":"tool_use","name":"Write","input":{"file_path":"/x/.claude/worktrees/HEF-1/src/a.go"}}]}}
{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Edit","input":{"file_path":"/x/.claude/worktrees/HEF-1/src/b.go"}},{"type":"tool_use","name":"Bash","input":{"command":"go test ./..."}}]}}
{"type":"user","message":{"content":[{"type":"tool_result","content":"ok"}]}}
{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Agent","input":{"subagent_type":"Explore"}},{"type":"tool_use","name":"Task","input":{"description":"look around"}},{"type":"tool_use","name":"StructuredOutput","input":{}}]}}
{"type":"assistant","message":{"content":[{"type":"text","text":"two\u0007  words"},{"type":"text","text":""}]}}
{"type":"result","subtype":"success","total_cost_usd":0.4242,"structured_output":{"outcome":"pr"}}'
  ul_stream HEF-1.plan.a.1 '{"type":"system","subtype":"init","model":"haiku"}'
  jq -n '{file: "HEF-1.implement.b.2.events.jsonl", started: "2026-12-05T00:00:00Z", role: "implement"}' > "$ul_rd/HEF-1.current"
  TZ=UTC touch -t 202612050102.03 "$ul_rd/HEF-1.implement.b.2.events.jsonl"
}
ul_follow() {
  local o t; ul_follow_fx
  t="$(ul_rf HEF-1)"; [ "$t" = "$UL_TEXT" ] || ur_red "the text form is what it was, byte for byte (ui-live-reads/FR-017, SC-008) — got: $t"
  o="$(ul_rf HEF-1 --json | jq -sc .)"
  [ "$(jq -r '.[].text' <<<"$o")" = "$(sed 's/^[^ ]* //' <<<"$UL_TEXT")" ] || ur_red "one object per narrated line, with its text (ui-live-reads/FR-017, SC-008) — got $(head -c 700 <<<"$o")"
  ur_is "the event names (ui-live-reads/FR-017)" '[.[].event] == ["started", "skill", "write", "edit", "run", "agent", "agent", "says", "done"]' "$o"
  ur_is "done has the cost and the outcome (ui-live-reads/FR-017)" '.[-1] | .usd == 0.4242 and .outcome == "pr"' "$o"
  ur_is "a replay says so, with the time of the file (ui-live-reads/FR-017, ui-read-contract/FR-001)" 'all(.[]; .schema_version == 1 and .replay == true and .as_of == "2026-12-05T01:02:03Z")' "$o"
}
ul_text_was() { # today's text form against the program of 11.2.0 itself, on the fixture and on odd events; the two exceptions of the
  # spec's amendment A3 (a C1 control character, a line that is no JSON) are held by ul_live
  local was now; ul_follow_fx
  jq -nc '("word " * 60) as $long | {type: "assistant", message: {content: .}} as $_ | def said: {type: "assistant", message: {content: .}};
    {type: "system", subtype: "init"}, {type: "system", subtype: "other"}, 5, null, [], "text", {}, {type: "assistant"}, {type: "assistant", message: {content: "a string"}},
    ([{type: "tool_use", name: ("Skill", "Write", "Edit", "Bash", "Agent", "Task", "Read")}] | said),
    ([{type: "tool_use", name: "Skill", input: {command: $long}}, {type: "tool_use", name: "Bash", input: {command: ("a\nb\tc  d " + $long)}}, {type: "tool_use", name: "Edit", input: {file_path: ("/elsewhere/" + $long)}}] | said),
    ([{type: "text", text: $long}, {type: "text", text: " \u00e9\u4e16 \u001b[31m "}, {type: "text", text: 7}, {type: "text"}, {type: "text", text: "after"}] | said),
    {type: "result"}, {type: "result", subtype: $long, total_cost_usd: "free", structured_output: {verdict: "PASS"}}, {type: "result", total_cost_usd: 12.999, structured_output: {outcome: 3}}' >> "$ul_rd/HEF-1.implement.b.2.events.jsonl"
  was="$(jq -r -f "$REPO/tests/fixtures/run-follow-11.2.0.jq" "$ul_rd/HEF-1.implement.b.2.events.jsonl" 2>/dev/null; echo x)"; now="$(ul_rf HEF-1; echo x)"
  [ "$(wc -l <<<"$was")" -gt 25 ] || ur_red "control: the old program narrates the odd events too — $was"
  [ "$was" = "$now" ] || ur_red "the text form is 11.2.0's, byte for byte (ui-live-reads/FR-017, SC-008) — $(diff <(printf '%s' "$was") <(printf '%s' "$now") | head -c 600)"
}
ul_follow_run() { # one kept run by its tag; one that is gone; no run at all; a line that is no JSON
  local o; ul_follow_fx
  o="$(ul_rf HEF-1 --json --run plan.a.1 | jq -sc .)"; ur_is "--run replays that run, not the last one (ui-live-reads/FR-017)" 'map(.text) == ["started (haiku)"]' "$o"
  [ "$(ul_rf HEF-1 --run plan.a.1)" = "· started (haiku)" ] || ur_red "--run in the text form too (ui-live-reads/FR-017)"
  ur_no "a run whose stream is gone (ui-live-reads/FR-017)" "'plan.z.9'" ul_rf_err HEF-1 --json --run plan.z.9
  ur_put "$ur_wd" HEF-2 .; ur_no "no run at all is no empty answer (ui-live-reads/FR-017)" "no run is recorded for HEF-2" ul_rf_err HEF-2 --json
  [ "$(ul_rf HEF-2)" = "· no run recorded for HEF-2 yet" ] || ur_red "the text form's line for it is what it was (ui-live-reads/FR-017)"
  ul_stream HEF-1.plan.a.1 $'{"type":"system","subtype":"init","model":"haiku"}\nnot json\n{"type":"result"}\n{"type":"sys'
  o="$(ul_rf HEF-1 --json --run plan.a.1 | jq -sc .)"; ur_is "a line that is no JSON hides no later one (ui-live-reads/FR-017)" 'map(.event) == ["started", "done"]' "$o"
  grep -qF '2 line(s) of the stream could not be read' "$ur_t/err" || ur_red "and is counted (ui-live-reads/FR-017) — $(cat "$ur_t/err")"
}
ul_rf_err() { (cd "$ur_w" && ul_env env RUN_FOLLOW_WAIT=2 bash "$(ul_hooks)/run-follow.sh" "$@"); }   # its stderr left for ur_no
ul_live() { # a stream that grows, to its result; a named run that ended without one while another goes on; nobody runs
  local o; ul_follow_fx; ul_set HEF-1 '.owner = {session_name: "impl-HEF-1", role: "implement", started: "2026-12-05T00:00:00Z", pid: 77}'
  : > "$ul_rd/HEF-1.implement.b.2.events.jsonl"
  ( sleep 1; printf '{"type":"system","subtype":"init","model":"opus"}\n' >> "$ul_rd/HEF-1.implement.b.2.events.jsonl"; sleep 2; printf '{"type":"result","subtype":"success"}\n' >> "$ul_rd/HEF-1.implement.b.2.events.jsonl" ) &
  o="$(ul_rf HEF-1 --live --json | jq -sc .)"; wait $!
  ur_is "--live --json follows to the result (ui-live-reads/FR-017)" 'map(.event) == ["started", "done"] and all(.[]; .replay == false and .as_of > "2026-12-05T01:02:03Z")' "$o"
  o="$(UL_WAIT=2 ul_rf HEF-1 --live --json --run plan.a.1 | jq -sc .)"
  ur_is "a run that ended without a result ends the follow, though another one goes on (ui-live-reads/FR-017)" 'map([.event, .text]) == [["started", "started (haiku)"], ["done", "ended without a result"]] and .[1].usd == null and .[1].outcome == null' "$o"
  # an unreadable line in the same read as the result: one `done`, and no wait
  ul_stream HEF-1.plan.a.1 $'not json\n{"type":"assistant","message":{"content":[{"type":"text","text":"a\\u009bb"}]}}\n{"type":"result","subtype":"success","total_cost_usd":2}'
  o="$(UL_WAIT=2 ul_rf HEF-1 --live --json --run plan.a.1 | jq -sc .)"
  ur_is "a bad line beside the result: the follow ends at it, once (ui-live-reads/FR-017)" 'map(.event) == ["says", "done"] and .[1].usd == 2 and .[0].text == "says: a b"' "$o"
  o="$(UL_WAIT=2 ul_rf HEF-1 --live --run plan.a.1)"; [ "$o" = $'· says: a b\n■ done (success) · $2 · no outcome' ] || ur_red "and the text form narrates the same (ui-live-reads/FR-017) — got: $o"
  ul_set HEF-1 '.owner = null'; ur_no "--live with no run going (ui-live-reads/FR-017)" "no run of HEF-1 is going" ul_rf_err HEF-1 --live --json
}
ul_follow; ul_text_was; ul_follow_run; ul_live
mut_run hooks/run-follow.sh "the text form changed for an odd event (ui-live-reads/FR-017)" ur_killed run-follow.sh 's/\/\/ "no outcome" | short(30)/\/\/ "no outcome" | short(40)/; s/"says: " + short(120)/"says: " + short(119)/' ul_text_was
mut_run hooks/run-follow.sh "a narrated event missing from --json (ui-live-reads/FR-017)" ur_killed run-follow.sh 's/(try steps catch "skipped")/(try (steps | select(.event != "agent")) catch "skipped")/' ul_follow
mut_run hooks/run-follow.sh "a replay that gives the time of the read (ui-live-reads/FR-017)" ur_killed run-follow.sh 's/as_of: (if \$at == "" then (now | todate) else \$at end)/as_of: (now | todate)/' ul_follow
mut_run hooks/run-follow.sh "--run ignored (ui-live-reads/FR-017)" ur_killed run-follow.sh 's/^if \[ -n "\$TAG" \]; then EV=/if false; then EV=/' ul_follow_run
mut_run hooks/run-follow.sh "the result missed beside a bad line (ui-live-reads/FR-017)" ur_killed run-follow.sh 's/any(inputs | fromjson?;/any(inputs | fromjson;/' ul_live
mut_run hooks/run-follow.sh "the text form stopped by a bad line (ui-live-reads/FR-017)" ur_killed run-follow.sh 's/jq -Rr \(--unbuffered .*\) (fromjson? \/\/ empty) | (try steps catch empty)/jq -r \1 steps/' ul_live
mut_run hooks/run-follow.sh "a C1 control character narrated (ui-live-reads/FR-017)" ur_killed run-follow.sh 's/-\\u009f\]/]/' ul_live
mut_run hooks/run-follow.sh "a bad line dropped without a word (ui-live-reads/FR-017)" ur_killed run-follow.sh 's/END { if (n) print/END { if (0) print/' ul_follow_run
[ "$x_fail" -eq 0 ] && ok "run-follow: the text form unchanged from 11.2.0 but for the two named exceptions; --json gives one object per narrated line, a replay dated by its file, --run a kept run, --live to the result (ui-live-reads/FR-017, SC-008)"

# --- FR-018: the lanes --------------------------------------------------------------------------------------------------------------------
# ui-live-reads/FR-018
head_ "ui live reads: ledger.sh lanes --json, what each lane does now (ui-live-reads FR-018)"
x_fail=0
ul_agents() { # the names → FakeClaude's answer to `agents --json`: the fields measured on 2.1.357
  rm -f "$ul_t/agents.rc" "$ul_t/agents.sleep"
  jq -nc '[$ARGS.positional[] | {pid: 4242, cwd: "/srv/app", kind: "interactive", startedAt: 1766600000000, sessionId: "0b0b0b0b-0000", name: ., status: "idle"}] | if length > 0 then .[0] += {status: "waiting", waitingFor: "permission"} else . end' --args "$@" > "$ul_t/agents.json"
}
ul_owner() { # $1 id, $2 session, $3 role, $4 pid or null, $5 minutes since the claim
  ur_put "$ur_wd" "$1" ".owner = ({session_name: \"$2\", role: \"$3\", started: (now - $5 * 60 | todate)} + (if $4 == null then {mode: \"interactive\"} else {pid: $4} end))"
}
UL_LANE='def lane($n): .lanes[] | select(.name == $n);'
ul_lanes() {
  local o; ur_clean; ul_conf; ul_agents ur-orch ur-plan other
  ul_owner HEF-1 ur-plan plan null 120; ul_owner HEF-2 impl-HEF-2 implement 999999 1; ul_owner HEF-3 deploy-HEF-3 deploy 999999 30; ur_put "$ur_wd" HEF-4 .
  : > "$ur_wd/HEF-2.lease"; : > "$ur_wd/HEF-3.lease"; touch -t 202601010000 "$ur_wd/HEF-3.lease"
  o="$(ul_lg lanes --json)"
  ur_is "a row per lane of the map, the orchestrator too (ui-live-reads/FR-018)" '[.lanes[] | [.name, .role, .running]] | sort == [["ur-build", "build", false], ["ur-dep", "deploy", false], ["ur-orch", "orchestrator", true], ["ur-plan", "plan", true]]' "$o"
  ur_is "the claim that carries the lane's name, stale after an hour, with no lease (ui-live-reads/FR-018)" "$UL_LANE"' lane("ur-plan").holds | .entry == "HEF-1" and .stage == "plan" and .stale == true and .lease == "none" and (.since | fromdate) < now' "$o"
  ur_is "a background run is the lane's when the map has one of its stage; live and dead leases (ui-live-reads/FR-018)" "$UL_LANE"' (lane("ur-build").holds | .entry == "HEF-2" and .stage == "implement" and .stale == false and .lease == "live") and (lane("ur-dep").holds | .entry == "HEF-3" and .lease == "dead") and lane("ur-orch").holds == null and .unattributed == []' "$o"
  ur_is "the list was read (ui-live-reads/FR-018)" '.sessions == {read: true, why: null} and .problems == []' "$o"
  ul_conf '.orchestrate.stale_claim_minutes = 180'; ur_is "orchestrate.stale_claim_minutes (ui-live-reads/FR-018)" "$UL_LANE"' lane("ur-plan").holds.stale == false' "$(ul_lg lanes --json)"
  ul_conf '.orchestrate.stale_claim_minutes = "soon"'; ur_no "a bad stale_claim_minutes (ui-live-reads/FR-018)" "orchestrate.stale_claim_minutes must be" ur_lg lanes --json; ul_conf
}
ul_shared() { # two builders: the one that runs, or nobody
  local o; ur_clean; ul_conf '.orchestrate.lanes.build = ["ur-build", "ur-b2"]'; ul_agents ur-b2; ul_owner HEF-2 verify-HEF-2 verify 999999 1; ul_owner HEF-5 impl-HEF-5 implement 999999 0
  o="$(ul_lg lanes --json)"; ur_is "a shared stage: the one lane of it that runs, every run it holds (ui-live-reads/FR-018)" "$UL_LANE"' lane("ur-b2") | .holds.entry == "HEF-2" and .holds.stage == "verify" and [.holds_more[].entry] == ["HEF-5"]' "$o"
  ul_agents ur-b2 ur-build; o="$(ul_lg lanes --json)"
  ur_is "two that run: unattributed, never a guess (ui-live-reads/FR-018)" '[.lanes[].holds] == [null, null, null, null, null] and [.unattributed[].entry] == ["HEF-2", "HEF-5"]' "$o"; ul_conf
}
ul_no_list() { # $1 label, $2 a text of the reason: every lane unknown, never "not running"
  ur_is "$1: running is null, with the reason (ui-live-reads/FR-018)" "all(.lanes[]; .running == null) and (.lanes | length) == 4 and .sessions.read == false and (.sessions.why | contains(\"$2\")) and ([.lanes[] | select(.name == \"ur-build\")][0].holds.entry == \"HEF-2\")" "$(ul_lg lanes --json)"
}
ul_unread() {
  ur_clean; ul_conf; ul_owner HEF-2 impl-HEF-2 implement 999999 1
  ul_agents ur-build; echo 1 > "$ul_t/agents.rc"; ul_no_list "a command that fails" "failed (exit 1)"
  ul_agents ur-build; printf '{"sessions": []}\n' > "$ul_t/agents.json"; ul_no_list "an answer that is no array" "a shape this version does not know"
  printf '[{"name": "ur-build"}, {"pid": 1}]\n' > "$ul_t/agents.json"; ul_no_list "a row without a name" "a shape this version does not know"
  : > "$ul_t/agents.json"; ul_no_list "an empty answer" "a shape this version does not know"
}
ul_slow_list() { ur_clean; ul_conf; ul_owner HEF-2 impl-HEF-2 implement 999999 1; ul_agents; : > "$ul_t/agents.sleep"; ul_no_list "a list that never comes" "did not answer in 5 seconds"; ul_agents; }
ul_odd_owner() { # an odd owner is named, an odd block hides nothing
  local o; ur_clean; ul_agents; ul_owner HEF-1 ur-plan plan null 1; ul_set HEF-1 '.blocked_on = "x"'; ur_put "$ur_wd" HEF-2 '.owner = {session_name: "impl", role: "cook"}'
  o="$(ul_lg lanes --json)"; ur_is "an odd owner is named and hides no other (ui-live-reads/FR-018)" '[.problems[] | [.id, .source]] == [["HEF-2", "entry"]] and any(.lanes[]; .holds.entry == "HEF-1")' "$o"
  printf '{"id": ' > "$ur_wd/HEF-3.json"; ur_no "a file that is no JSON (ui-live-reads/FR-018)" "the entry file HEF-3.json is not valid JSON" ur_lg lanes --json
}
ul_map() { [ "$(ul_lg lanes | jq -c .)" = '{"ur-orch":"orchestrator","ur-plan":"plan","ur-build":"build","ur-dep":"deploy"}' ] || ur_red "lanes without --json prints the map as before (ui-live-reads/FR-018)"; }
ul_lanes; ul_shared; ul_unread; ul_slow_list; ul_odd_owner; ul_map
mut_run hooks/ledger-reads-live.sh "running false for a list that cannot be read (ui-live-reads/FR-018)" ur_killed ledger-reads-live.sh 's/running: (if \$live == null then null else/running: (if false then null else/' ul_unread
mut_run hooks/ledger-reads-live.sh "a claim no single lane can own assigned (ui-live-reads/FR-018)" ur_killed ledger-reads-live.sh 's/ | if length == 1 then \.\[0\] else null end end end;/ | .[0] end end;/' ul_shared
mut_run hooks/ledger-reads-live.sh "a nameless session read as an answer (ui-live-reads/FR-018)" ur_killed ledger-reads-live.sh 's/ and all(\.\[0\]\[\]; type == "object" and (\.name | type) == "string")//' ul_unread
mut_run hooks/ledger-reads-live.sh "a dead lease read as live (ui-live-reads/FR-018)" ur_killed ledger-reads-live.sh 's/ then s=dead; fi/ then s=live; fi/' ul_lanes
mut_run hooks/ledger-reads.sh "an odd owner dropped without a word (ui-live-reads/FR-018)" ur_killed ledger-reads.sh 's/then "its owner names no session, or no stage this version knows"/then null/' ul_odd_owner
[ "$x_fail" -eq 0 ] && ok "lanes --json: each lane's session, claim, age and lease; an unreadable session list is unknown, never 'not running'; a run several lanes could have started is unattributed (ui-live-reads/FR-018)"

# --- FR-019: the environments ----------------------------------------------------------------------------------------------------------------
# ui-live-reads/FR-019
head_ "ui live reads: ledger.sh branches --json, what each environment holds, with no fetch (ui-live-reads FR-019)"
x_fail=0
ul_g() { git -C "$1" -c user.email=t@t -c user.name=t -c tag.gpgSign=false "${@:2}" >/dev/null 2>&1; }
ul_b="$ul_t/b"; UL_MODEL='{"integration":"dev","protected":["dev","main","master","staging"],"environments":["dev","staging","main"],"final":"main","source":"repo file"}'
git init -q --bare -b main "$ul_t/b.git"; ur_repo "$ul_b" '{"source": "tasks-repo", "root": "tasks", "branches": {"integration": "dev", "environments": ["dev", "staging", "main"]}}'
ul_g "$ul_b" remote add origin "$ul_t/b.git"; ul_g "$ul_b" push origin main; ul_g "$ul_b" checkout -b dev; ul_g "$ul_b" commit --allow-empty -m one; ul_g "$ul_b" commit --allow-empty -m two
ul_g "$ul_b" push origin dev; ul_g "$ul_b" commit --allow-empty -m "not pushed"
UL_ENV='def env($n): .repos[0].environments[] | select(.name == $n);'
ul_branches() {
  local o UL_IN="$ul_b" h; h="$(git -C "$ul_b" rev-parse origin/dev)"; ul_g "$ul_b" tag -d v1.2.0; ul_g "$ul_b" tag -d 'v3$(x)'
  o="$(ul_lg branches --json)"
  ur_is "each environment in its order, with the model (ui-live-reads/FR-019)" '.repos | length == 1 and (.[0] | .integration == "dev" and .final == "main" and .source == "repo file" and [.environments[].name] == ["dev", "staging", "main"])' "$o"
  ur_is "the remote's head, and how far it is ahead of the final branch (ui-live-reads/FR-019)" "$UL_ENV env(\"dev\") | .ref == \"origin/dev\" and .head == \"$h\" and .ahead == 2 and .version == null" "$o"
  ur_is "a branch that is nowhere is null, the final one is 0 ahead (ui-live-reads/FR-019)" "$UL_ENV"' (env("staging") | .ref == null and .head == null and .ahead == null and .version == null) and env("main").ahead == 0' "$o"
  ul_g "$ul_b" tag v1.2.0 main; ur_is "the nearest release tag (ui-live-reads/FR-019)" "$UL_ENV"' env("dev").version == "v1.2.0" and .problems == []' "$(ul_lg branches --json)"
  ul_g "$ul_b" tag 'v3$(x)' origin/dev; o="$(ul_lg branches --json)"
  ur_is "a tag with an odd name is named by its place, not repeated (ui-live-reads/FR-019)" "$UL_ENV"' env("dev").version == null and env("main").version == "v1.2.0" and [.problems[] | [.repo, .branch]] == [[".", "dev"]] and (tostring | contains("$(x)") | not)' "$o"
  ul_g "$ul_b" tag -d 'v3$(x)'
}
ul_versions() { # HEF-96: the version is what the branch's own CHANGELOG released last; the tag only without one
  local o c="$ul_t/cl" UL_IN="$ul_t/cl"; ul_said() { { printf '# Changelog\n\n## Notes\n\n## [Unreleased]\n\n## [next] - soon\n'; printf '\n## [%s] - 2026-12-01\n' "$@"; } > "$c/CHANGELOG.md"; ul_g "$c" add CHANGELOG.md; ul_g "$c" commit -m log; }
  git init -q -b main "$c"; mkdir -p "$c/.claude"; printf '{"source": "tasks-repo", "branches": {"integration": "dev", "environments": ["dev", "stg", "long", "main"]}}\n' > "$c/.claude/project-status.json"
  ul_g "$c" commit --allow-empty -m one; ul_g "$c" tag v0.4.0; ul_g "$c" checkout -b stg; ul_said   # nothing released in it yet
  ul_g "$c" checkout -b long main; ul_said "$(printf '%070d' 1).0.0"; ul_g "$c" checkout -b dev main; ul_said 1.3.0 1.2.0
  # a textconv of the repository's configuration: `git show` would run it
  printf 'CHANGELOG.md diff=x\n' > "$c/.git/info/attributes"; git -C "$c" config diff.x.textconv "touch '$c/PWNED'; cat"
  o="$(ul_lg branches --json)"
  ur_is "the newest release of the branch's CHANGELOG, else the nearest tag (ui-live-reads/FR-019)" "$UL_ENV"' env("dev").version == "v1.3.0" and env("stg").version == "v0.4.0" and env("main").version == "v0.4.0" and .problems == []' "$o"
  ur_is "a version longer than any is not repeated (ui-live-reads/FR-019)" "$UL_ENV"' env("long").version == "v0.4.0"' "$o"
  [ ! -e "$c/PWNED" ] || ur_red "no program of the repository's configuration runs on the read (ui-live-reads/FR-019)"
}
ul_no_fetch() { # the remote moves on, and the read does not see it; the plain form is what it was
  # the head is taken after this fetch: a second run finds the commit the first one pushed, and would be red on any hook
  local o UL_IN="$ul_b" h; ul_g "$ul_b" fetch origin; h="$(git -C "$ul_b" rev-parse origin/dev)"; TZ=UTC touch -t 202612050102.03 "$ul_b/.git/FETCH_HEAD"
  [ -d "$ul_t/b2" ] || git clone -q "$ul_t/b.git" "$ul_t/b2" 2>/dev/null; ul_g "$ul_t/b2" checkout dev; ul_g "$ul_t/b2" commit --allow-empty -m later; ul_g "$ul_t/b2" push origin dev
  o="$(ul_lg branches --json)"
  { [ "$(git -C "$ul_b" rev-parse origin/dev)" = "$h" ] && [ "$(git -C "$ul_t/b.git" rev-parse dev)" != "$h" ]; } || ur_red "branches --json runs no fetch (ui-live-reads/FR-019)"
  ur_is "and says when the last one was (ui-live-reads/FR-019)" '.repos[0].fetched_at == "2026-12-05T01:02:03Z"' "$o"
  [ "$(ul_lg branches)" = "$UL_MODEL" ] || ur_red "branches without --json prints what it did (ui-live-reads/FR-019) — $(ul_lg branches)"
}
ul_fetched() { # a worktree's fetch moves the shared refs: the newest fetch counts, wherever it ran. In the second clone, whose refs no other check reads
  local UL_IN="$ul_t/b2" w="$ul_t/b2/.git/worktrees/b2w"
  [ -d "$ul_t/b2w" ] || ul_g "$ul_t/b2" worktree add "$ul_t/b2w" -b feat
  ul_g "$ul_t/b2" fetch origin; ul_g "$ul_t/b2w" fetch origin; [ -f "$w/FETCH_HEAD" ] || ur_red "the fixture's worktree must have its own FETCH_HEAD"
  TZ=UTC touch -t 202601010000.00 "$ul_t/b2/.git/FETCH_HEAD"; TZ=UTC touch -t 202612060102.03 "$w/FETCH_HEAD"
  ur_is "a fetch in a worktree is the last one (ui-live-reads/FR-019)" '.repos[0].fetched_at == "2026-12-06T01:02:03Z"' "$(ul_lg branches --json)"
  TZ=UTC touch -t 202612070102.03 "$ul_t/b2/.git/FETCH_HEAD"
  ur_is "and one in the main checkout when that is newer (ui-live-reads/FR-019)" '.repos[0].fetched_at == "2026-12-07T01:02:03Z"' "$(ul_lg branches --json)"
  # the main checkout's next fetch fails: git empties its FETCH_HEAD, and the worktree's fetch is the last one known
  ! git -C "$ul_t/b2" fetch "$ul_t/gone.git" 2>/dev/null && [ ! -s "$ul_t/b2/.git/FETCH_HEAD" ] || ur_red "control: a failed fetch must leave FETCH_HEAD empty"
  ur_is "a fetch that failed is not the last one (ui-live-reads/FR-019)" '.repos[0].fetched_at == "2026-12-06T01:02:03Z"' "$(ul_lg branches --json)"
}
ul_ext() { # an external board: one object per repository, or the one named
  local UL_IN="$ur_kb"
  ur_is "every repository the board feeds (ui-live-reads/FR-019)" '[.repos[].name] == ["app", "ops"] and .repos[0].environments[0].ref == "main" and .repos[0].fetched_at == null' "$(ul_lg branches --json)"
  ur_is "--repo names one (ui-live-reads/FR-019)" '[.repos[].name] == ["ops"]' "$(ul_lg branches --json --repo ops)"
  ur_no "a repository the board does not feed (ui-live-reads/FR-019)" "the board does not feed that repo" ul_lg_err branches --json --repo web
  ur_no "--configured with --json (ui-live-reads/FR-019)" "pass one" ul_lg_err branches --json --configured
}
ul_bad_repo() { # one repository's bad config is named and hides no other; asked for alone, it refuses
  local o UL_IN="$ur_kb" c="$ur_t/app/.claude/project-status.json"; printf '{"board": "../kb", "branches": {"integration": 5}}\n' > "$c"
  o="$(ul_lg branches --json)"; ur_is "a bad branch model hides no other repository (ui-live-reads/FR-019)" '[.repos[].name] == ["ops"] and [.problems[] | [.repo, .branch]] == [["app", null]]' "$o"
  ur_no "that repository alone (ui-live-reads/FR-019)" "repo app could not be read" ul_lg_err branches --json --repo app
  printf '{"board": "../kb"}\n' > "$c"
}
ul_lg_err() { (cd "${UL_IN:-$ur_w}" && ul_env bash "$(ul_hooks)/ledger.sh" "$@"); }   # its stderr left for ur_no
ul_branches; ul_versions; ul_no_fetch; ul_fetched; ul_ext; ul_bad_repo
mut_run hooks/ledger-reads-live.sh "a worktree's fetch not counted (ui-live-reads/FR-019)" ur_killed ledger-reads-live.sh 's/^  for f in "\$1\/FETCH_HEAD" .*; do$/  for f in "$1\/FETCH_HEAD"; do/' ul_fetched
mut_run hooks/ledger-reads-live.sh "the last FETCH_HEAD listed taken for the newest (ui-live-reads/FR-019)" ur_killed ledger-reads-live.sh 's/ \&\& \[ "\$t" -gt "\${last:-0}" \]//' ul_fetched
mut_run hooks/ledger-reads-live.sh "a failed fetch counted (ui-live-reads/FR-019)" ur_killed ledger-reads-live.sh 's/\[ -s "\$f" \] \&\& t=/t=/' ul_fetched
mut_run hooks/ledger-reads-live.sh "one bad repository refuses them all (ui-live-reads/FR-019)" ur_killed ledger-reads-live.sh 's/ || one=\$(lv_unread_repo "\$name" "\$list") || exit 1/ || die "ledger branches: repo $name could not be read"/' ul_bad_repo
mut_run hooks/ledger-reads-live.sh "ahead counted the other way (ui-live-reads/FR-019)" ur_killed ledger-reads-live.sh 's/rev-list --count "\$2\.\.\$head"/rev-list --count "$head..$2"/' ul_branches
mut_run hooks/ledger-reads-live.sh "the local branch before the remote's (ui-live-reads/FR-019)" ur_killed ledger-reads-live.sh 's/^  if h=\$(git rev-parse -q --verify "refs\/remotes/  if false \&\& h=$(git rev-parse -q --verify "refs\/remotes/' ul_branches
mut_run hooks/ledger-reads-live.sh "the CHANGELOG not read (ui-live-reads/FR-019)" ur_killed ledger-reads-live.sh 's/^    v=\$(lv_changelog_version .* || v=\$(git describe/    v=$(git describe/' ul_versions
mut_run hooks/ledger-reads-live.sh "no tag where there is no CHANGELOG (ui-live-reads/FR-019)" ur_killed ledger-reads-live.sh 's/^\(    v=\$(lv_changelog_version .*\) || v=\$(git describe .*/\1 || v=""/' ul_versions
mut_run hooks/ledger-reads-live.sh "an empty answer of the CHANGELOG kept (ui-live-reads/FR-019)" ur_killed ledger-reads-live.sh 's/^\(    v=\$(lv_changelog_version "\$head")\) \&\& \[ -n "\$v" \]/\1/' ul_versions
mut_run hooks/ledger-reads-live.sh "a version of any length repeated (ui-live-reads/FR-019)" ur_killed ledger-reads-live.sh 's/ \&\& \[ "\${#v}" -le 64 \]//' ul_versions
mut_run hooks/ledger-reads-live.sh "the oldest release taken (ui-live-reads/FR-019)" ur_killed ledger-reads-live.sh "s/awk '!v \&\& match/awk 'match/" ul_versions
mut_run hooks/ledger-reads-live.sh "the CHANGELOG through a textconv (ui-live-reads/FR-019)" ur_killed ledger-reads-live.sh 's/git cat-file blob "\$1:/git show --textconv "$1:/' ul_versions
mut_run hooks/ledger-reads-live.sh "an odd tag repeated (ui-live-reads/FR-019)" ur_killed ledger-reads-live.sh 's/^    \[ -z "\$v" \] || \[\[ "\$v" =~ .*$/    :/' ul_branches
mut_run hooks/ledger-reads-live.sh "a fetch added (ui-live-reads/FR-019)" ur_killed ledger-reads-live.sh 's/^  blk=\$(branches_block)/  git fetch -q origin; blk=$(branches_block)/' ul_no_fetch
[ "$x_fail" -eq 0 ] && ok "branches --json: per environment its head, version and commits ahead of the final branch, the time of the last fetch, and no fetch; the plain form unchanged (ui-live-reads/FR-019)"

# --- FR-020: following changes ------------------------------------------------------------------------------------------------------------------
# ui-live-reads/FR-020
head_ "ui live reads: ledger.sh watch --json, a line per change until nobody reads (ui-live-reads FR-020, SC-009)"
x_fail=0; UL_MAX=300; UL_WP=""
ul_watch_on() { # NAME=value… → a watch writing to w.out, once it is ready
  rm -f "$ul_t/w.out"; : > "$ul_t/w.out"
  # shellcheck disable=SC2094  # exec: $! is the watch itself
  (cd "$ur_w" && exec env -u CLAUDE_CODE_SESSION_ID -u HEFESTO_LAUNCHER -u HEFESTO_WORKER -u HEFESTO_LANES -u HEFESTO_LANE_MAP -u HEFESTO_LANE_REPOS "$@" bash "$(ul_hooks)/ledger.sh" watch --json) > "$ul_t/w.out" 2>"$ur_t/err" & UL_WP=$!
  ul_saw "the watch says it is ready" '.event == "ready"'
}
ul_watch_off() { [ -z "$UL_WP" ] || { kill "$UL_WP" 2>/dev/null; wait "$UL_WP" 2>/dev/null; }; UL_WP=""; }
ul_saw() { # $1 label, $2 a jq test of one line → red when no line passes it in time
  ul_until "$UL_MAX" jq -es "any(.[]; $2)" "$ul_t/w.out" || ur_red "$1 (ui-live-reads/FR-020) — got $(tail -n 12 "$ul_t/w.out" | cut -c1-260) $(head -c 300 "$ur_t/err")"
}
ul_changes() { # the five types
  ur_clean; ul_conf; ur_board; ur_put "$ur_wd" HEF-1 '.phase = "tasks"'; ul_watch_on HEFESTO_WATCH_TICK=1
  ur_put "$ur_wd" HEF-2 '.phase = "queued"'; ul_saw "a new entry" '.event == "entry" and .id == "HEF-2" and .change == "added" and .phase == "queued"'
  ul_set HEF-1 '.phase = "implement" | .owner = {session_name: "impl-HEF-1", role: "implement", started: "2026-12-05T00:00:00Z", pid: 77}'
  ul_saw "a phase" '.event == "entry" and .id == "HEF-1" and .change == "phase" and .phase == "implement"'
  ul_saw "a run that starts" '.event == "run" and .id == "HEF-1" and .change == "started" and .role == "implement"'
  ul_saw "what a lane holds" '.event == "lane" and .name == "ur-build" and .change == "holds" and .holds == {entry: "HEF-1", stage: "implement", since: "2026-12-05T00:00:00Z"}'
  ul_set HEF-1 '.owner = null | .blocked_on = {kind: "ci", since: "2026-12-05T01:00:00Z"} | .runs += [{role: "implement", exit: 1, tag: "implement.a.1"}]'
  ul_saw "a block" '.event == "entry" and .change == "blocked" and .blocked == "ci"'
  ul_saw "a run that ends" '.event == "run" and .change == "ended" and .exit == 1 and .tag == "implement.a.1"'
  ul_saw "a lane that is free" '.event == "lane" and .name == "ur-build" and .change == "free" and .holds == null'
  ur_act HEF-1-A1 .; ul_saw "a new action" '.event == "action" and .id == "HEF-1-A1" and .change == "added" and .status == "pending"'
  ur_act HEF-1-A1 '.status = "approved"'; ul_saw "an action's status" '.event == "action" and .change == "updated" and .status == "approved"'
  printf '\n## HEF-7 — new\n' >> "$ur_w/tasks/TODO.md"; ul_saw "a board column" '.event == "board" and .name == "todo" and .change == "updated"'
  rm -f "$ur_wd/HEF-2.json"; ul_saw "an entry that is gone" '.event == "entry" and .id == "HEF-2" and .change == "removed"'
  jq -se 'all(.[]; .schema_version == 1 and (.as_of | fromdate) > 0)' "$ul_t/w.out" >/dev/null 2>&1 || ur_red "each line has its version and time (ui-read-contract/FR-001)"
  kill -0 "$UL_WP" 2>/dev/null || ur_red "the watch goes on after every change (ui-live-reads/FR-020)"; ul_watch_off
}
ul_torn() { # a file caught half-written: the others go on, it is named once, and read again when it is whole
  ur_clean; ur_put "$ur_wd" HEF-1 '.phase = "tasks"'; ul_watch_on HEFESTO_WATCH_TICK=1
  printf '{"id": "HEF-1", ' > "$ur_wd/HEF-1.json"; ur_put "$ur_wd" HEF-3 .; ul_saw "another entry meanwhile" '.id == "HEF-3" and .change == "added"'
  ul_saw "the torn file is named" '.event == "entry" and .id == "HEF-1" and .change == "unreadable"'; sleep 3
  [ "$(jq -s 'map(select(.change == "unreadable")) | length' "$ul_t/w.out")" = 1 ] || ur_red "the torn file is named once (ui-live-reads/FR-020)"
  ur_put "$ur_wd" HEF-1 '.phase = "pr"'; ul_saw "the file is read again when it is whole" '.id == "HEF-1" and .change == "phase" and .phase == "pr"'
  # torn again, then removed with nothing else changing: that is told too
  printf '{"id": "HEF-3", ' > "$ur_wd/HEF-3.json"; ul_saw "the second torn file is named" '.id == "HEF-3" and .change == "unreadable"'
  rm -f "$ur_wd/HEF-3.json"; ul_saw "a torn file that is then removed" '.event == "entry" and .id == "HEF-3" and .change == "removed"'; ul_watch_off
}
ul_ready() { # whether the board is followed: a tasks board, not a GitHub one, which has no file
  ur_clean; ul_conf; ur_board; ul_watch_on HEFESTO_WATCH_TICK=1; ul_saw "a tasks board is watched" '.event == "ready" and .board_watched == true'; ul_watch_off
  printf '{"source": "github-project", "owner": "acme", "project": 1}\n' > "$ur_w/.claude/project-status.json"
  ul_watch_on HEFESTO_WATCH_TICK=1; ul_saw "a GitHub board is not, and the ready line says so" '.event == "ready" and .board_watched == false'; ul_watch_off; ul_conf
}
ul_ready_quick() { UL_MAX=60; ul_ready; UL_MAX=300; }
ul_torn_quick() { UL_MAX=60; ul_torn; UL_MAX=300; }
ul_beat() { ur_clean; ul_watch_on HEFESTO_WATCH_TICK=1 HEFESTO_WATCH_BEAT=1; ul_saw "a heartbeat when nothing changes" '.event == "heartbeat"'; ul_watch_off; }
ul_beat_quick() { UL_MAX=60; ul_beat; UL_MAX=300; }
ul_closed() { # the reader closes the pipe → the watch ends by itself, exit 0
  local l rc=0 i=0; ur_clean; rm -f "$ul_t/pipe"; mkfifo "$ul_t/pipe"
  (cd "$ur_w" && exec env -u CLAUDE_CODE_SESSION_ID -u HEFESTO_WORKER HEFESTO_WATCH_TICK=1 HEFESTO_WATCH_BEAT=1 bash "$(ul_hooks)/ledger.sh" watch --json) > "$ul_t/pipe" 2>/dev/null & UL_WP=$!
  exec 7<"$ul_t/pipe"; IFS= read -r l <&7; exec 7<&-
  jq -e '.event == "ready"' <<<"$l" >/dev/null 2>&1 || ur_red "the first line is ready (ui-live-reads/FR-020) — '$l'"
  while kill -0 "$UL_WP" 2>/dev/null && [ "$i" -lt "$UL_MAX" ]; do sleep 0.1; i=$((i + 1)); done
  if kill -0 "$UL_WP" 2>/dev/null; then ur_red "the watch ends when its reader is gone (ui-live-reads/FR-020)"; ul_watch_off
  else wait "$UL_WP" || rc=$?; UL_WP=""; [ "$rc" = 0 ] || ur_red "and its exit code is 0 (ui-live-reads/FR-020) — $rc"; fi
}
ul_closed_quick() { UL_MAX=60; ul_closed; UL_MAX=300; }
ul_bound() { # the default interval, on a board with no column files and a ledger of 240 entries: a change is there in five seconds
  # UTF-8, where a cut of the state by bash took 10 s of CPU at this size
  local t0 i r; ur_clean; mkdir -p "$ur_wd"; printf '{"source": "github-project", "owner": "acme", "project": 1}\n' > "$ur_w/.claude/project-status.json"
  r='{"role":"implement","exit":0,"usd":1,"tag":"implement.20261201T000000Z.1"}'; r="$r,$r,$r,$r,$r,$r,$r,$r"
  i=100; while [ "$i" -lt 340 ]; do printf '{"id":"HEF-%s","phase":"queued","owner":null,"runs":[%s]}\n' "$i" "$r" > "$ur_wd/HEF-$i.json"; i=$((i + 1)); done
  ul_watch_on LC_ALL=C.UTF-8
  ur_put "$ur_wd" HEF-1 .; t0=$SECONDS; ul_saw "an entry on a board with no column files" '.id == "HEF-1" and .change == "added"'
  [ $((SECONDS - t0)) -le 5 ] || ur_red "a change is reported in five seconds at the default interval (ui-live-reads/FR-020) — $((SECONDS - t0)) s"; ul_watch_off; ul_conf
}
ul_unopened() { # a column file is never opened: a sandboxed session can make it a pipe, or a sparse file that takes hours to read.
  # FakeCksum logs what it is given; a board with a pipe for a column goes on
  ur_clean; ur_board; mkdir -p "$ul_t/ck"; : > "$ul_t/ck.log"
  printf '#!/bin/bash\nprintf "%%s\\n" "$@" >> "%s"\nexec %s "$@"\n' "$ul_t/ck.log" "$(command -v cksum)" > "$ul_t/ck/cksum"; chmod +x "$ul_t/ck/cksum"
  rm -f "$ur_w/tasks/DONE.md"; mkfifo "$ur_w/tasks/DONE.md"; ul_watch_on HEFESTO_WATCH_TICK=1 PATH="$ul_t/ck:$PATH"
  printf '\n## HEF-8 — more\n' >> "$ur_w/tasks/TODO.md"; ul_saw "a column's change" '.event == "board" and .name == "todo" and .change == "updated"'
  ur_put "$ur_wd" HEF-1 .; ul_saw "an entry beside it" '.id == "HEF-1" and .change == "added"'; ul_watch_off; rm -f "$ur_w/tasks/DONE.md"; ur_board
  grep -qF "$ur_wd/HEF-1.json" "$ul_t/ck.log" || ur_red "the fixture's cksum must be the one the watch calls"
  ! grep -qF "$ur_w/tasks/" "$ul_t/ck.log" || ur_red "a column file is never opened (ui-live-reads/FR-020) — $(grep -F -m1 "$ur_w/tasks/" "$ul_t/ck.log")"
}
ul_tabbed() { # a column whose name holds a tab and the word "entry": what follows it is never opened. The pipe there would hang the watch
  local f="$ul_t/tab.pipe" c; c="a"$'\tentry\t'"$ul_t/tab.pipe"; ur_clean; ur_board; rm -f "$f"; mkfifo "$f"
  mkdir -p "$ur_w/tasks/${c%/*}"; echo x > "$ur_w/tasks/$c"; ur_cfg | jq --arg c "$c" '.columns = {todo: $c}' > "$ur_w/.claude/project-status.json"
  ul_watch_on HEFESTO_WATCH_TICK=1; ur_put "$ur_wd" HEF-1 .; ul_saw "an entry beside a column with a tab in its name" '.id == "HEF-1" and .change == "added"'
  ul_watch_off; exec 7<>"$f"; exec 7>&-   # frees a reader the mutant left waiting on the pipe. Never fd 8: smoke-cnf.sh keeps the suite's stderr there
  rm -f "$f"; rm -rf -- "${ur_w:?}/tasks/a"$'\tentry\t'; ul_conf
}
ul_tabbed_quick() { UL_MAX=60; ul_tabbed; UL_MAX=300; }
ul_ticks() { local v; for v in 0 61 1.5 x; do ur_no "HEFESTO_WATCH_TICK=$v (ui-live-reads/FR-020)" "HEFESTO_WATCH_TICK must be whole seconds from 1 to 60" ul_env env HEFESTO_WATCH_TICK="$v" bash -c 'cd "$1" && bash "$2/ledger.sh" watch --json' _ "$ur_w" "$(ul_hooks)"; done; }
ul_changes; ul_torn; ul_ready; ul_beat; ul_closed; ul_bound; ul_unopened; ul_tabbed; ul_ticks
mut_run hooks/ledger-reads-live.sh "a file named inside a column's name opened (ui-live-reads/FR-020)" ur_killed ledger-reads-live.sh "s/^  while IFS=.* read -r _ src _ path; do case .* esac; done < /  while IFS= read -r path; do case \"\$path\" in *\$'\\\\tentry\\\\t'*|*\$'\\\\taction\\\\t'*) paths+=(\"\${path##*\$'\\\\t'}\") ;; esac; done < /" ul_tabbed_quick
mut_run hooks/ledger-reads-live.sh "the state cut by bash, slow on a large ledger (ui-live-reads/FR-020)" ur_killed ledger-reads-live.sh "s/out=\$(tail -n +2 <<<\"\$out\")\$/out=\"\${out#*\$'\\\\n'}\"/" ul_bound
mut_run hooks/ledger-reads-live.sh "a column file read at every tick (ui-live-reads/FR-020)" ur_killed ledger-reads-live.sh "s/^  stat -L -c '%i %s %y %z' -- /  cksum /" ul_unopened
mut_run hooks/ledger-reads-live.sh "a watch that never notices its reader is gone (ui-live-reads/FR-020)" ur_killed ledger-reads-live.sh "s/^wt_emit() { printf '%s.n' \"\\\$1\" 2>.dev.null; }/wt_emit() { printf '%s\\\\n' \"\$1\" 2>\/dev\/null || :; }/" ul_closed_quick
mut_run hooks/ledger-reads-live.sh "the heartbeat dropped (ui-live-reads/FR-020)" ur_killed ledger-reads-live.sh 's/^    \[ \$((SECONDS - beat)) -ge "\$WT_BEAT" \] || continue/    continue/' ul_beat_quick
mut_run hooks/ledger-reads-live.sh "a torn file's removal not told (ui-live-reads/FR-020)" ur_killed ledger-reads-live.sh 's/{ print (\$4 in bad ? .* : \$0) }/!($4 in bad)/' ul_torn_quick
mut_run hooks/ledger-reads-live.sh "a GitHub board said to be watched (ui-live-reads/FR-020)" ur_killed ledger-reads-live.sh 's/board_watched: (\$n > 0)/board_watched: true/' ul_ready_quick
mut_run hooks/ledger-reads-live.sh "a torn file never read again (ui-live-reads/FR-020)" ur_killed ledger-reads-live.sh 's/^  if \[ -z "\$failed" \]; then/  if true; then/' ul_torn_quick
[ "$x_fail" -eq 0 ] && ok "watch --json: ready, a line per change of an entry, action, run, lane or column in five seconds, a heartbeat, a torn file retried and named once; it ends with its reader (ui-live-reads/FR-020, SC-009)"

# --- FR-023: the reads are documented ------------------------------------------------------------------------------------------------------------
# ui-live-reads/FR-023 ui-read-contract/FR-023
head_ "ui live reads: docs/hooks.md documents every field these reads print (ui-live-reads FR-023)"
x_fail=0
ul_documented() { # each field and event name is a code span of the contract's section
  local s c k; ul_runs_fx; ul_stream HEF-1.plan.a.1 '{"type":"result","subtype":"success"}'; ul_agents
  s="$(sed -n '/^### The read contract/,/^### The framework lints itself/p' "${UR_DOC:-$REPO/docs/hooks.md}")"; c="$(grep -oE '`[^`]+`' <<<"$s")"
  while IFS= read -r k; do
    grep -qE "(^|[^a-z_])$k([^a-z_]|\$)" <<<"$c" || ur_red "docs/hooks.md does not document '$k' (ui-live-reads/FR-023)"
  done < <({ ul_lg runs HEF-1 --json; ul_lg lanes --json; UL_IN="$ul_b" ul_lg branches --json; ul_rf HEF-1 --json --run plan.a.1; } \
    | jq -r '[keys[], (.runs, .lanes, .repos, .problems, .repos[0]?.environments | arrays | .[0] | objects | keys[]), (.lanes[]?.holds | objects | keys[])] | .[]' | sort -u
    printf '%s\n' started skill write edit run agent says 'done' ready entry action lane board heartbeat board_watched added phase blocked updated removed ended holds free unreadable full kept gone none)
  for k in 'runs <id> --json' 'lanes --json' 'branches --json' 'watch --json' 'metrics --json' 'run-follow.sh <id> --json'; do grep -qF -- "$k" <<<"$c" || ur_red "docs/hooks.md does not name '$k' (ui-live-reads/FR-023)"; done
  grep -qF 'orchestrate.stale_claim_minutes' "$REPO/docs/install.md" || ur_red "docs/install.md documents stale_claim_minutes (ui-live-reads/FR-023)"
}
ul_doc_mut() { # $1 sed on docs/hooks.md → ul_documented must notice
  sed "$1" "$REPO/docs/hooks.md" > "$ur_t/doc"; cmp -s "$REPO/docs/hooks.md" "$ur_t/doc" && { bad "mutation did not apply: $1"; return; }
  local red; red="$(mut_close_here; x_fail=0; UR_DOC="$ur_t/doc" ul_documented >/dev/null 2>&1; echo "$x_fail")"; [ "$red" = 1 ] || bad "mutation survived: ul_documented stayed green on docs/hooks.md changed"
}
mut_helper ul_doc_mut
ul_documented
mut_run docs/hooks.md "a field of a claim left out of the contract (ui-live-reads/FR-023)" ul_doc_mut 's/holds_more/more/g'
[ "$x_fail" -eq 0 ] && ok "docs/hooks.md names every field and event of runs, run-follow, lanes, branches and watch; docs/install.md the config key (ui-live-reads/FR-023)"
rm -rf -- "${ul_rd:?}"
