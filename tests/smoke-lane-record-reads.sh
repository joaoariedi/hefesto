# shellcheck shell=bash
# shellcheck disable=SC2016,SC2154  # jq programs and sed scripts are single-quoted on purpose; the lr names are smoke-lane-record.sh's
#
# lane-record (HEF-100) smoke checks, part 30r: how a pass is read — run-follow.sh, `ledger.sh runs` and `watch` — a pass that
# keeps no record, what a pass cost, and a new conversation of the lane, each rule with its mutant.
#
# SOURCED by tests/smoke.sh after tests/smoke-lane-record.sh, whose fixture it uses, and before the security part, which removes it.

if ! declare -F lr_fresh lr_prep lr_fin lr_call lr_mut lr_is head_ ok bad >/dev/null || [ -z "${lrt:-}" ]; then
  if declare -F bad >/dev/null; then bad "tests/smoke-lane-record-reads.sh: source it after tests/smoke-lane-record.sh (needs its fixture)"
  else echo "tests/smoke-lane-record-reads.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

lr_rf() { (cd "$lrw" && lr_env RUN_FOLLOW_WAIT="${LR_WAIT:-4}" bash "$(lr_hooks)/run-follow.sh" "$@") 2>"$lrt/err"; }   # RC is run-follow's
lr_lg() { (cd "$lrw" && lr_env bash "$(lr_hooks)/ledger.sh" "$@") 2>"$lrt/err"; }
lr_set() { jq "$2" "$lrl/$1.json" > "$lrt/e" && mv "$lrt/e" "$lrl/$1.json"; }   # <id> <jq filter>
lr_j() { jq -es "$2" <<<"$3" >/dev/null 2>&1 || lr_red "$1 — got $(head -c 900 <<<"$3") $(head -c 300 "$lrt/err")"; }   # <label> <jq test on all the values> <JSON lines>
lr_claim_by_hand() { (cd "$lrw" && lr_env HEFESTO_LAUNCHER=1 bash "$(lr_hooks)/ledger.sh" claim "$1" --session lr-build --role implement --mode interactive) >/dev/null 2>"$lrt/err"; }   # <id> → a claim with no record

# --- the steps, live and as a replay ---------------------------------------------------------------------------------------------------
# lane-record/FR-007
head_ "lane record: run-follow.sh gives a pass's steps, live and as a replay (lane-record FR-007, SC-001)"
x_fail=0
lr_follow() {
  local o r tag; lr_fresh; lr_prep HEF-1; tag="$(sed -n 's/^record: //p' "$lrt/out")"
  (cd "$lrw" && lr_env RUN_FOLLOW_WAIT=60 bash "$(lr_hooks)/run-follow.sh" HEF-1 --live --json) > "$lrt/live" 2>"$lrt/live.err" & local p=$!
  lr_six; sleep 3; lr_fin HEF-1; wait "$p" || lr_red "the live follow ends at done, exit 0 (lane-record/FR-007) — $(head -c 300 "$lrt/live.err")"
  o="$(cat "$lrt/live")"; r="$(lr_rf HEF-1 --run "$tag" --json)"
  lr_j "a pass of 6 calls gives 8 lines (lane-record/FR-007, SC-001)" 'map(.event) == ["started", "run", "edit", "write", "edit", "skill", "agent", "done"]' "$o"
  lr_is "the replay gives the same events, texts and times (lane-record/FR-007, SC-001)" "$(jq -c '[.at, .event, .text]' <<<"$o")" "$(jq -c '[.at, .event, .text]' <<<"$r")"
  lr_j "each line has its version, its own time, and whether it is a replay (lane-record/FR-007)" 'all(.[]; .schema_version == 1 and .replay == true and (.at | fromdate) > 0 and (has("mark") | not)) and (.[-1] | .outcome == "failed" and has("usd") and .usd == null)' "$r"
  lr_is "the text form narrates the same (lane-record/FR-007)" "$(jq -r '(if .event == "done" then "■ " else "· " end) + .text' <<<"$r")" "$(lr_rf HEF-1)"
}
lr_after_done() { # a hook that was writing when the pass closed; a text that looks like the end; a line of another shape
  local f o; lr_fresh; lr_prep HEF-1; f="$(lr_of HEF-1)"
  lr_call Edit "$(jq -nc --arg p "$lrw/.claude/worktrees/HEF-1/\"event\":\"done\"" '{file_path: $p}')"
  printf '%s\n' '{"type":"step","at":"2026-12-31T00:00:00Z","event":"says","text":"odd"}' 'not json' >> "$f"; lr_bash 'git status'; lr_fin HEF-1
  printf '%s\n' '{"type":"step","at":"2026-12-31T00:00:00Z","event":"run","text":"run: ls"}' >> "$f"
  o="$(lr_rf HEF-1 --json)"; lr_j "nothing after done; a text that holds the word ends nothing (lane-record/FR-007)" 'map(.event) == ["started", "edit", "run", "done"] and (.[1].text | contains("event"))' "$o"
  grep -qF '2 line(s) of the stream could not be read' "$lrt/err" || lr_red "a step of another shape is skipped and counted (lane-record/FR-007, NR-002) — $(head -c 300 "$lrt/err")"
  lr_j "the live form ends there too (lane-record/FR-007)" 'map(.event) == ["started", "edit", "run", "done"]' "$(lr_rf HEF-1 --live --json --run "$(sed -n 's/^HEF-1\.\(.*\)\.events\.jsonl$/\1/p' <<<"${f##*/}")")"
}
lr_ends() { # a pass that is released: the plain live follow of it ends, though the item is held again. $1: how it is held again
  local o p; lr_fresh; lr_prep HEF-1; rm -f "$lrt/live"   # what an earlier follow left would end the wait below at once
  (cd "$lrw" && lr_env RUN_FOLLOW_WAIT=4 bash "$(lr_hooks)/run-follow.sh" HEF-1 --live --json) > "$lrt/live" 2>"$lrt/live.err" & p=$!
  for _ in {1..100}; do [ ! -s "$lrt/live" ] || break; sleep 0.1; done
  lr_set HEF-1 '.owner = null'; sleep 1; "$1" HEF-1
  for _ in {1..150}; do kill -0 "$p" 2>/dev/null || break; sleep 0.1; done
  if kill -0 "$p" 2>/dev/null; then kill "$p"; lr_red "the follow of a pass that is over ends ($1; lane-record/FR-007)"; fi; wait "$p" 2>/dev/null
  o="$(cat "$lrt/live")"; lr_j "ended without a result ($1; lane-record/FR-007)" 'map(.event) == ["started", "done"] and .[-1].text == "ended without a result"' "$o"
}
lr_ends_unrecorded() { lr_ends lr_claim_by_hand; }
lr_ends_recorded() { lr_ends lr_prep; }
lr_ends_same_claim() { lr_ends lr_other_run; }
lr_other_run() { lr_set HEF-1 ".owner = {session_name: \"lr-build\", role: \"implement\", mode: \"interactive\", started: \"$(jq -r .started "$lrr/HEF-1.current")\"}"; jq '.file = "HEF-1.implement.20261231T000000Z.lane9.events.jsonl"' "$lrr/HEF-1.current" > "$lrt/c" && mv "$lrt/c" "$lrr/HEF-1.current"; }
lr_follow; lr_after_done; lr_ends_unrecorded; lr_ends_recorded; lr_ends_same_claim
mut_run hooks/run-follow.sh "FR-007 one event left out" lr_mut run-follow.sh 's/IN("started", "run", "edit", "write", "skill"/IN("started", "run", "edit", "write"/' lr_follow
mut_run hooks/run-follow.sh "FR-007 the step's own time dropped" lr_mut run-follow.sh 's/, at: ((\.at | strings | short(20)) \/\/ null)}/}/' lr_follow
mut_run hooks/run-follow.sh "FR-007 the steps after done printed" lr_mut run-follow.sh "s/ sed '\/\"event\":\"done\"\/q' ;;/ cat ;;/" lr_after_done
mut_run hooks/run-follow.sh "FR-007 an item claimed again with no record goes on" lr_mut run-follow.sh 's/^run_over() { \[ "\$(owner_started)" != "\$START" \] ||/run_over() { [ -z "$(owner_started)" ] ||/' lr_ends_unrecorded
mut_run hooks/run-follow.sh "FR-007 another run in the item's place goes on" lr_mut run-follow.sh 's/^\(run_over() { .*\) || \[ "\$(current \.file)" != .*$/\1; }/' lr_ends_same_claim
[ "$x_fail" -eq 0 ] && ok "a pass's steps live and as a replay, each with its time; the end is the first done, or 'ended without a result' once the claim is released, also when the item is held again (lane-record/FR-007, SC-001)"

# --- a pass with no record -------------------------------------------------------------------------------------------------------------------
# lane-record/FR-008 lane-record/FR-009 lane-record/FR-010 lane-record/FR-011
head_ "lane record: a pass with no record says so; runs and watch list a lane's claim (lane-record FR-008..FR-011, SC-003)"
x_fail=0
lr_earlier() { # an earlier background run of HEF-1, then a claim nothing records
  lr_fresh; mkdir -p "$lrr"; printf '%s\n' '{"type":"system","subtype":"init","model":"opus"}' > "$lrr/HEF-1.implement.20261201T000000Z.7.events.jsonl"
  printf '%s\n' '{"file": "HEF-1.implement.20261201T000000Z.7.events.jsonl", "started": "2026-12-01T00:00:00Z", "role": "implement"}' > "$lrr/HEF-1.current"; lr_claim_by_hand HEF-1
}
lr_unrecorded() {
  local f o rc t; lr_earlier
  for f in "" --live; do
    t=$SECONDS; rc=0; o="$(LR_WAIT=60 lr_rf HEF-1 $f)" || rc=$?   # $f unquoted: no argument when empty
    { [ "$rc" = 0 ] && grep -qF 'keeps no record' <<<"$o" && [ "$(wc -l <<<"$o" | tr -d ' ')" = 1 ] && ! grep -qF started <<<"$o"; } || lr_red "one line, never an earlier run's steps (lane-record/FR-008, SC-003) '$f' — rc $rc: $o"
    rc=0; o="$(LR_WAIT=60 lr_rf HEF-1 $f --json)" || rc=$?
    { [ "$rc" != 0 ] && [ -z "$o" ] && grep -qF 'keeps no record' "$lrt/err"; } || lr_red "--json: a failure with the reason on stderr (lane-record/FR-008, SC-003) '$f' — rc $rc: $o $(head -c 200 "$lrt/err")"
    [ $((SECONDS - t)) -le 25 ] || lr_red "it does not wait for a run to start (lane-record/FR-008) '$f' — $((SECONDS - t)) s for two reads"
  done
  lr_is "--run still replays the earlier run (lane-record/FR-008)" "· started (opus)" "$(lr_rf HEF-1 --run implement.20261201T000000Z.7)"
}
lr_waiting() { # a follow that waits already when --prepare claims: the record that opens a second later is followed, not said to be missing
  local p s f=HEF-1.implement.20261231T100000Z.lane1.events.jsonl; lr_fresh; mkdir -p "$lrr"; rm -f "$lrt/live"
  (cd "$lrw" && lr_env RUN_FOLLOW_WAIT="$1" bash "$(lr_hooks)/run-follow.sh" HEF-1 --live) > "$lrt/live" 2>&1 & p=$!
  sleep "$2"; lr_claim_by_hand HEF-1; s="$(jq -r .owner.started "$lrl/HEF-1.json")"; sleep 2.2
  lr_lib lr_step started "started (lr-build)" > "$lrr/$f"; lr_lib lr_step 'done' "done" >> "$lrr/$f"
  jq -nc --arg f "$f" --arg s "$s" '{file: $f, started: $s, role: "implement"}' > "$lrr/HEF-1.current"; wait "$p"
  lr_is "a follow that waited before the claim follows its record (lane-record/FR-008, US1)" $'· started (lr-build)\n■ done' "$(cat "$lrt/live")"
}
lr_waiting_long() { lr_waiting 60 6; }
lr_waiting_last() { lr_waiting 4 3; }   # the claim comes as the wait runs out
lr_runs() { # kept, gone, none, a launch that has its claim and not yet its stream
  local o tag; lr_fresh; lr_prep HEF-1; tag="$(sed -n 's/^record: //p' "$lrt/out")"
  lr_j "a lane's pass is a running run, with its record (lane-record/FR-009, FR-010)" ".[0].runs | length == 1 and (.[0] | .state == \"running\" and .role == \"implement\" and .session_name == \"lr-build\" and .tag == \"$tag\" and .record == \"kept\" and .events != null and .exit == null)" "$(lr_lg runs HEF-1 --json)"
  lr_fin HEF-1; lr_set HEF-1 '.runs += [{role: "plan", exit: 0, usd: 2, tag: "plan.20260101T000000Z.lane1"}, {role: "plan", exit: 0, usd: 2}]'; o="$(lr_lg runs HEF-1 --json)"
  lr_j "kept, gone and none (lane-record/FR-010)" '.[0].runs | map(.record) == ["kept", "gone", "none"] and .[0].tag != null' "$o"
  sleep 1; lr_claim_by_hand HEF-1; lr_j "a claim nothing records (lane-record/FR-009, FR-010)" '.[0].runs[-1] | .state == "running" and .tag == null and .record == "none"' "$(lr_lg runs HEF-1 --json)"
  lr_set HEF-1 '.owner.pid = 77 | del(.owner.mode)'; lr_j "a launch that is starting (lane-record/FR-010)" '.[0].runs[-1] | .state == "running" and .record == null and has("record")' "$(lr_lg runs HEF-1 --json)"
}
lr_watched() { # started when the lane claims, ended with the tag when its row is written
  local p tag; lr_fresh; rm -f "$lrt/w.out"; (cd "$lrw" && exec env -u CLAUDE_CODE_SESSION_ID HEFESTO_WATCH_TICK=1 bash "$(lr_hooks)/ledger.sh" watch --json) > "$lrt/w.out" 2>"$lrt/err.w" & p=$!
  for _ in {1..100}; do [ ! -s "$lrt/w.out" ] || break; sleep 0.1; done
  lr_prep HEF-1; tag="$(sed -n 's/^record: //p' "$lrt/out")"; sleep 3; lr_fin HEF-1
  for _ in {1..80}; do grep -qF '"ended"' "$lrt/w.out" && break; sleep 0.1; done; kill "$p" 2>/dev/null; wait "$p" 2>/dev/null
  lr_j "watch: started, with no tag yet, then ended with it (lane-record/FR-011)" "[.[] | select(.event == \"run\")] | map([.id, .change, .role, .tag]) == [[\"HEF-1\", \"started\", \"implement\", null], [\"HEF-1\", \"ended\", \"implement\", \"$tag\"]]" "$(cat "$lrt/w.out")"
}
lr_released() { # a person releases the claim: the row names the record, its cost is not known
  local tag; lr_fresh; lr_prep HEF-1; tag="$(sed -n 's/^record: //p' "$lrt/out")"; lr_lg release HEF-1 --reviewed-by-human --by Ana >/dev/null
  lr_e HEF-1 ".owner == null and (.runs[-1] | .tag == \"$tag\" and has(\"usd\") and .usd == null and .note == \"released by Ana\")" "a released claim's row has the pass's tag (lane-record/FR-005)"
}
lr_old_rows() { # rows of an earlier release
  local n='{role: "implement", exit: 0, usd: 0}'; lr_fresh
  lr_set HEF-1 ".runs = [$n + {note: \"in-lane\"}, $n + {note: \"released by Ana\"}, $n, $n + {note: \"launch failed\"}, $n + {note: \"in-lane\", tag: \"implement.a.lane1\"}, $n + {note: \"in-lane\", usd: 2}]"
  lr_j "0 was no cost for an in-lane run or a released claim, and is one for the others (lane-record/FR-019)" '.[0].runs | map(.usd) == [null, null, 0, 0, 0, 2]' "$(lr_lg runs HEF-1 --json)"
}
lr_unrecorded; lr_waiting_long; lr_waiting_last; lr_runs; lr_watched; lr_released; lr_old_rows
mut_run hooks/run-follow.sh "FR-008 the start of the claim not compared" lr_mut run-follow.sh 's/^  ! { \[ "\$(current \.started)" = "\$st" \] \&\& /  ! { /' lr_unrecorded
mut_run hooks/run-follow.sh "FR-008 the four seconds counted from the start of the follow" lr_mut run-follow.sh 's/^\(seen_for() { .*\)\$((waited - since))/\1$((waited))/' lr_waiting_long
mut_run hooks/run-follow.sh "FR-008 a claim seen as the wait ends given no time" lr_mut run-follow.sh 's/ \[ "\$waited" -le "\$WAIT" \] || seen_for 4; }; do$/ [ "$waited" -le "$WAIT" ]; }; do/' lr_waiting_last
mut_run hooks/ledger-reads-live.sh "FR-009 a claim with no launcher left out of runs" lr_mut ledger-reads-live.sh 's/if (\$o | type) != "object" then empty/if ($o | type) != "object" or $o.pid == null then empty/' lr_runs
mut_run hooks/ledger-reads-live.sh "FR-011 a claim with no launcher left out of watch" lr_mut ledger-reads-live.sh 's/if \.gone or \.seen\.owner == null or/if .gone or .seen.owner.pid == null or/' lr_watched
mut_run hooks/ledger-reads-live.sh "FR-010 a record that is gone said to be none" lr_mut ledger-reads-live.sh 's/ elif \.tag != null then "gone"//' lr_runs
mut_run hooks/ledger-notes.sh "FR-005 a released claim's row without its tag" lr_mut ledger-notes.sh 's/|| tag=\$(lv_claim_tag .*$/|| :/' lr_released
mut_run hooks/ledger-reads-live.sh "FR-019 the note not looked at" lr_mut ledger-reads-live.sh 's/ and ((\.note \/\/ "") | \. == "in-lane" or startswith("released by "))//' lr_old_rows
[ "$x_fail" -eq 0 ] && ok "a pass with no record is said to have none, in both forms, live or not; runs lists a lane's claim, with kept, gone, none or null; watch gives started and ended; a released claim keeps its tag; 0 is null for an old in-lane row (lane-record/FR-005, FR-008..FR-011, FR-019, SC-003)"

# --- the cost, and a new conversation -----------------------------------------------------------------------------------------------------------
# lane-record/FR-006 lane-record/FR-017 lane-record/FR-018
head_ "lane record: what a pass cost, or that it is not known; the lane goes on after /clear (lane-record FR-006, FR-017, FR-018, SC-006)"
x_fail=0
lr_gauge() { jq -nc --arg s "${LR_AS-$LR_A}" --argjson u "$1" '{session_id: $s, cost: {total_cost_usd: $u}, context_window: {used_percentage: 5}}' | HEFESTO_LANE=build bash "$(lr_hooks)/context-gauge.sh" >"$lrt/gauge" 2>&1; }   # <usd, JSON>
lr_start() { # <source> <title> <sid> → the session start, as Claude Code calls it
  jq -nc --arg c "$lrw" --arg s "$1" --arg t "$2" --arg i "$3" '{cwd: $c, source: $s, session_title: $t, session_id: $i, permission_mode: "default"}' | lr_env bash "$(lr_hooks)/session-start-context.sh" >"$lrt/start" 2>&1
}
jq -n --arg t "$lrw" '{env: {HEFESTO_TRUSTED_TOP: $t, HEFESTO_LANES: "1", HEFESTO_LANE_MAP: ({"lr-build": "build", "lr-dep": "deploy"} | tojson)}}' > "$lrw/.claude/settings.local.json"
lr_usd() { lr_e "$1" ".owner == null and .runs[-1].usd == $2 and (.runs[-1] | has(\"usd\")) and .budget.usd_spent == ($2 // 0)" "$3"; }   # <id> <usd or null> <label>
lr_cost() {
  lr_fresh; lr_gauge 1; lr_prep HEF-1; lr_gauge 1.75; [ "$(cat "$lrt/gauge")" = "ctx 5%" ] || lr_red "the gauge prints what it did (lane-record/FR-017) — $(cat "$lrt/gauge")"
  lr_fin HEF-1; lr_usd HEF-1 0.75 "1.00 to 1.75 is 0.75, on the row and in the spending (lane-record/FR-017, SC-006)"
  lr_is "and in the last step (lane-record/FR-005)" "done|done · \$0.75 · failed" "$(lr_said "$(lr_of HEF-1)" | tail -n 1)"
}
lr_no_start() { lr_fresh; lr_prep HEF-1; lr_gauge 1.75; lr_fin HEF-1; lr_usd HEF-1 null "no value at the start (lane-record/FR-018)"; }
lr_no_end() { # nothing stored since the pass started; no value at all; text for a number
  lr_fresh; jq -n '{usd: 1, at: "2026-01-01T00:00:00Z"}' > "$lrs/$LR_A.cost.json"; lr_prep HEF-1; lr_fin HEF-1; lr_usd HEF-1 null "no value since the start (lane-record/FR-018)"
  lr_fresh; lr_gauge 1; lr_prep HEF-1; rm -f "$lrs/$LR_A.cost.json"; lr_fin HEF-1; lr_usd HEF-1 null "no value at the end (lane-record/FR-018)"
}
lr_odd_value() { lr_fresh; lr_gauge 1; lr_prep HEF-1; jq -n '{usd: "9", at: (now | todate)}' > "$lrs/$LR_A.cost.json"; lr_fin HEF-1; lr_usd HEF-1 null "a text for a number (lane-record/FR-018)"; }
lr_smaller() { lr_fresh; lr_gauge 2; lr_prep HEF-1; lr_gauge 0.5; lr_fin HEF-1; lr_usd HEF-1 null "a smaller value (lane-record/FR-018)"; }
lr_resumed() { # a session that is no lane of the map: resumed, then compacted
  lr_fresh; lr_gauge 1; lr_prep HEF-1; lr_start resume other "$LR_A"; lr_session "$LR_A" lr-build; lr_gauge 1.75; lr_fin HEF-1; lr_usd HEF-1 null "a resumed session (lane-record/FR-018)"
  lr_fresh; lr_gauge 1; lr_prep HEF-1; lr_start compact other "$LR_A"; lr_session "$LR_A" lr-build; lr_gauge 1.75; lr_fin HEF-1; lr_usd HEF-1 0.75 "a compaction changes no cost (lane-record/FR-006, FR-018)"
}
lr_two() { # A, then B, in one session: the steps and the cost go to the pass prepared last
  local a b; lr_fresh; lr_gauge 1; lr_prep HEF-1; sleep 1; lr_prep HEF-2; a="$(lr_of HEF-1)"; b="$(lr_of HEF-2)"; lr_bash 'git add'; lr_gauge 3
  lr_fin HEF-1; lr_usd HEF-1 null "the pass that another one followed (lane-record/FR-018)"; lr_bash 'git commit'; lr_fin HEF-2; lr_usd HEF-2 2 "the second pass's own cost (lane-record/FR-018)"
  lr_is "both calls are the second pass's (lane-record/FR-004)" $'started|started (lr-build)\nrun|run: git add\nrun|run: git commit\ndone|done · $2 · failed' "$(lr_said "$b")"
  lr_is "and none is the first's (lane-record/FR-004)" $'started|started (lr-build)\ndone|done · cost unknown · failed' "$(lr_said "$a")"
  lr_fresh; lr_prep HEF-1; sleep 1; lr_prep HEF-2; a="$(lr_of HEF-1)"; lr_fin HEF-2; lr_bash 'git log'
  lr_is "in the other order, a call after the second's finish is the first's (lane-record/FR-004)" "run|run: git log" "$(lr_said "$a" | tail -n 1)"
}
lr_two_unrecorded() { # the second pass gets no record: its cost and its steps are not the first's, in this conversation nor after /clear
  local a; lr_fresh; lr_gauge 1; lr_prep HEF-1; a="$(lr_of HEF-1)"; touch -t "$(lr_ago 660)" "$lrs/$LR_A.alive.json"; sleep 1; lr_prep HEF-2
  grep -qF 'record: none' "$lrt/out" || lr_red "the fixture's second pass must have no record — $(grep record "$lrt/out")"
  lr_bash 'git add'; lr_is "a step of the pass with no record is not the earlier pass's (lane-record/FR-004)" "started|started (lr-build)" "$(lr_said "$a")"
  lr_start clear lr-build "$LR_B"; LR_AS="$LR_B" lr_bash 'git add'; lr_is "nor after /clear (lane-record/FR-004, FR-006)" "started|started (lr-build)" "$(lr_said "$a")"
  lr_fin HEF-2; lr_bash 'git log'; lr_is "once it finished, a call is the earlier pass's again (lane-record/FR-004)" "run|run: git log" "$(lr_said "$a" | tail -n 1)"
  lr_gauge 9; lr_fin HEF-1; lr_usd HEF-1 null "a pass another one followed, though that one had no record (lane-record/FR-018)"
}
lr_two_clear() { # both held, then /clear: the order stays
  local b; lr_fresh; lr_prep HEF-2; sleep 1; lr_prep HEF-1; b="$(lr_of HEF-1)"; lr_start clear lr-build "$LR_B"; LR_AS="$LR_B" lr_bash 'git log'
  lr_is "after /clear a call is still the last pass's (lane-record/FR-004, FR-006)" "run|run: git log" "$(lr_said "$b" | tail -n 1)"
}
lr_other_tag() { # a pass file of another pass of the item is not this one's
  lr_fresh; lr_gauge 1; lr_prep HEF-1; jq '.file = "HEF-1.implement.20260101T000000Z.lane1.events.jsonl" | .usd0 = 0' "$lrs/$LR_A.HEF-1.pass.json" > "$lrt/p"; cp "$lrt/p" "$lrs/$LR_A.HEF-1.pass.json"
  lr_gauge 5; lr_fin HEF-1; lr_usd HEF-1 null "another pass's file (lane-record/FR-005, FR-018)"
}
lr_new_session() { # a new session id with the lane's title goes on in the same record; another title does not
  local f; lr_fresh; lr_gauge 1; lr_prep HEF-1; f="$(lr_of HEF-1)"; lr_start clear lr-dep "$LR_B"; LR_AS="$LR_B" lr_bash 'git add'
  lr_is "another lane's session does not write (lane-record/FR-006)" "started|started (lr-build)" "$(lr_said "$f")"
  lr_start clear lr-build "$LR_B"; LR_AS="$LR_B" lr_bash 'git add'; lr_is "after /clear the lane goes on in the same record (lane-record/FR-006)" "run|run: git add" "$(lr_said "$f" | tail -n 1)"
  LR_AS="$LR_B" lr_gauge 9; LR_AS="$LR_B" lr_fin HEF-1; lr_usd HEF-1 null "a cleared session's cost (lane-record/FR-018)"
  lr_is "and closes it (lane-record/FR-005, FR-006)" "done|done · cost unknown · failed" "$(lr_said "$f" | tail -n 1)"
}
lr_unknown_usd() { # the ledger's own word for it
  lr_fresh; (cd "$lrw" && lr_env HEFESTO_LAUNCHER=1 bash "$(lr_hooks)/ledger.sh" run HEF-1 --role plan --exit 0 --usd unknown) >/dev/null 2>"$lrt/err"; lr_usd HEF-1 null "run --usd unknown (lane-record/FR-018)"
  (cd "$lrw" && lr_env HEFESTO_LAUNCHER=1 bash "$(lr_hooks)/ledger.sh" run HEF-1 --role plan --exit 0 --usd unknown1) >/dev/null 2>&1 && lr_red "any other word is refused (lane-record/FR-018)"
  return 0
}
lr_start_prunes() { # the session start applies the age limit
  lr_fresh; mkdir -p "$lrr"; echo x > "$lrr/HEF-1.plan.20260101T000000Z.lane1.events.jsonl"; touch -t "$(lr_ago 2678400)" "$lrr/HEF-1.plan.20260101T000000Z.lane1.events.jsonl"
  lr_start startup lr-build "$LR_B"; [ -z "$(ls "$lrr")" ] || lr_red "the session start removes an old record (lane-record/FR-014) — $(ls "$lrr")"
}
lr_cost; lr_no_start; lr_no_end; lr_odd_value; lr_smaller; lr_resumed; lr_two; lr_two_unrecorded; lr_two_clear; lr_other_tag; lr_new_session; lr_unknown_usd; lr_start_prunes
mut_run hooks/lane-record-lib.sh "FR-018 a value older than the pass taken" lr_mut lane-record-lib.sh 's/ and \$c\.at >= \$p\.at and/ and/' lr_no_end
mut_run hooks/lane-record-lib.sh "FR-018 a smaller value taken" lr_mut lane-record-lib.sh 's/ and \$c\.usd >= \$p\.usd0$//' lr_smaller
mut_run hooks/lane-record-lib.sh "FR-018 no value at the start counted as 0" lr_mut lane-record-lib.sh 's/if (\$p\.usd0 | type) == "number" and/if true and/; s/(\$c\.usd - \$p\.usd0)/($c.usd - ($p.usd0 \/\/ 0))/' lr_no_start
mut_run hooks/lane-record-lib.sh "FR-018 a text at the end taken" lr_mut lane-record-lib.sh 's/ and (\$c\.usd | type) == "number" and/ and/; s/((\$c\.usd - \$p\.usd0)/((($c.usd | tonumber) - $p.usd0)/' lr_odd_value
mut_run hooks/lane-record-lib.sh "FR-018 the other passes' cost kept" lr_mut lane-record-lib.sh '/^  lr_forget_cost "\$CALLER_SID"   #/d' lr_two
mut_run hooks/lane-record-lib.sh "FR-018 the other passes' cost kept when this one gets no record" lr_mut lane-record-lib.sh '/^  lr_forget_cost "\$CALLER_SID"   #/d; s/^  LR_EV="\$LR_RD\//  lr_forget_cost "$CALLER_SID"; &/' lr_two_unrecorded
mut_run hooks/lane-record-lib.sh "FR-004 a pass with no record leaves no word of it" lr_mut lane-record-lib.sh 's/RUNTAG=""; lr_mark_unrecorded; }$/RUNTAG=""; }/' lr_two_unrecorded
mut_run hooks/lane-record-lib.sh "FR-004 a pass with no record forgotten after /clear" lr_mut lane-record-lib.sh 's/ && lr_record_ok "\$rd\/\$file" || file=""$/ \&\& lr_record_ok "$rd\/$file" || continue/' lr_two_unrecorded
mut_run hooks/lane-record-lib.sh "FR-005 the tag not compared" lr_mut lane-record-lib.sh 's/^  if \[ "\$(jq .* "\$LR_PASS" 2>\/dev\/null)" = "\$ID\.\$RUNTAG\.events\.jsonl" \]; then/  if true; then/' lr_other_tag
mut_run hooks/lane-record-lib.sh "FR-004 the order lost after /clear" lr_mut lane-record-lib.sh 's/file: \$f, at: \$s, usd0/file: $f, at: (now | todate), usd0/' lr_two_clear
mut_run hooks/lane-record-lib.sh "FR-006 another lane's claim relinked" lr_mut lane-record-lib.sh 's/ and \.owner\.session_name == \$n and/ and/' lr_new_session
mut_run hooks/session-start-context.sh "FR-018 the cost forgotten for a lane of the map only" lr_mut session-start-context.sh 's/\[ "\$SOURCE" = compact \] || lr_forget_cost/[ "$SOURCE" = compact ] || [ -z "$LANE" ] || lr_forget_cost/' lr_resumed
mut_run hooks/session-start-context.sh "FR-018 the cost forgotten at a compaction" lr_mut session-start-context.sh 's/\[ "\$SOURCE" = compact \] || lr_forget_cost/lr_forget_cost/' lr_resumed
mut_run hooks/ledger.sh "FR-018 an unknown cost recorded as 0" lr_mut ledger.sh 's/\${USD\/unknown\/null}/${USD\/unknown\/0}/' lr_unknown_usd
[ "$x_fail" -eq 0 ] && ok "a pass costs the difference the gauge saw, on the row, in the spending and in done; each unknown case is null and adds nothing; two passes in one session; after /clear the lane goes on in the same record and another lane does not (lane-record/FR-004, FR-006, FR-017, FR-018, SC-006)"
