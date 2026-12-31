# shellcheck shell=bash
# shellcheck disable=SC2016,SC2154  # jq programs and sed scripts are single-quoted on purpose; the nr_ names are smoke-not-run.sh's
#
# not-run-checks (HEF-71) security checks, part 30s: no word of a refused command is stored, printed or put in a message
# (NR-002); a worker's reason stays out of the merge moment (NR-001); no odd value stops a run's record (NR-003); a row of an
# older release gains no sentence (NR-004); and only the launcher records checks, from the closed list (FR-004).
#
# SOURCED by tests/smoke.sh right after tests/smoke-not-run.sh, whose fixture it uses and removes.

if ! declare -F nr_entry nr_result nr_sl nr_l nr_ll nr_mut nr_is nr_note nr_row nr_rows nr_lane nr_red ok bad head_ >/dev/null || [ -z "${nr_t:-}" ]; then
  if declare -F bad >/dev/null; then bad "tests/smoke-not-run-security.sh: source it right after tests/smoke-not-run.sh (needs its nr_ fixture)"
  else echo "tests/smoke-not-run-security.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

# --- NR-002: no word of a refused command -----------------------------------------------------------------------------------
# not-run-checks/NR-002 not-run-checks/FR-005
head_ "not-run checks security: no word of a refused command is stored, printed or put in a message (not-run-checks NR-002, FR-005)"
x_fail=0
# Each word may be a secret: S3CRET is one, CMDW stands for the program behind it
nr_hostile() {
  cat <<'EOF'
curl -H "Authorization: S3CRET"
TOKEN=S3CRET CMDW
TOKEN="a S3CRET b" CMDW
TOKEN='a S3CRET b' CMDW
TOKEN="a"S3CRET CMDW
TOKEN="a\" S3CRET" CMDW
curl u:S3CRET@h/r
git push https://u:S3CRET@h/r
mysql -pS3CRET
redis-cli AUTH S3CRET
TOKEN=$(echo S3CRET | base64) CMDW
TOKEN=`echo S3CRET` CMDW
TOKEN=a\ S3CRET CMDW
T="$(echo " S3CRET ")" CMDW
TOKEN="a; S3CRET b" CMDW
cd "a; S3CRET b"
2>"my S3CRET log" CMDW
> "a S3CRET b" CMDW
T="x>$(echo " S3CRET ")" CMDW
timeout "5 S3CRET x" CMDW
PW="a$/env S3CRET b" CMDW
S3CRET x
pytest S3CRET --cov=S3CRET
TOKEN=S3CRET pytest
EOF
}
nr_hostile_calls() { nr_hostile | jq -Rnc '[inputs | {tool_name: "Bash", tool_use_id: "t", tool_input: {command: ., description: "CMDW"}}]'; }
nr_clean() { # <label> — neither marker is in the entry, in the launcher's output, or in anything the ledger or a verify brief prints
  { nr_l show HEF-1; nr_l list; nr_l decisions --json; nr_l runs HEF-1 --json; } > "$nr_t/reads" 2>&1
  cp "$nr_e" "$nr_t/entry.after"; cp "$nr_t/out" "$nr_t/out.after"; cp "$nr_t/err" "$nr_t/err.after"; nr_stage verify; nr_sl verify HEF-1 --dry-run
  local f; for f in entry.after out.after err.after reads out err; do ! grep -qE 'S3CRET|CMDW' "$nr_t/$f" || nr_red "$1: a word of a refused command is in $f (not-run-checks/NR-002) — $(grep -oE '.{0,60}(S3CRET|CMDW).{0,20}' "$nr_t/$f" | head -2)"; done
}
nr_hostile_row='.runs[0].denied | sort_by(.count) == [{tool: "Bash", checks: ["tests"], count: 1}, {tool: "Bash", checks: ["tests", "coverage"], count: 1}, {tool: "Bash", count: 22}]'
nr_words_build() {
  nr_entry implement; nr_run implement "$NR_T1" "$(nr_hostile_calls)"
  nr_is "a build: the calls are counted under Bash, the two pytest lines name their checks (not-run-checks/FR-005)" "$nr_hostile_row"; nr_clean "a build with an outcome"
}
nr_words_crash() { # the message of a crash prints the result: without its refused calls, wherever they stand in it
  nr_entry implement; jq -nc --argjson d "$(nr_hostile_calls)" '{type: "result", permission_denials: $d, subtype: "error", session_id: "s1"}' > "$nr_t/result.json"; nr_sl implement HEF-1
  [ "$NR_RC" = 1 ] && grep -qF 'no structured_output in the result (exit 0) — stdout: {"type":"result"' "$nr_t/err" || nr_red "a crash still prints the start of its result (not-run-checks/NR-002) — $(head -c 300 "$nr_t/err")"
  nr_is "a crash: the calls are counted (not-run-checks/FR-005)" "$nr_hostile_row"; nr_clean "a crash"
}
nr_words_limit() {
  nr_entry implement; jq -nc --argjson d "$(nr_hostile_calls)" '{type: "result", api_error_status: 429, permission_denials: $d, result: "limit · resets 3pm", session_id: "s1", total_cost_usd: 0}' > "$nr_t/result.json"; nr_sl implement HEF-1
  nr_is "a usage limit: the calls are counted (not-run-checks/FR-005)" ".blocked_on.cause == \"usage-limit\" and ($nr_hostile_row)"; nr_clean "a usage limit"
}
nr_words_lost() { # a filter that fails says nothing of its input
  local NR_PLUGIN="${NR_PLUGIN:-}"; nr_break; nr_entry implement; nr_run implement '[]' "$(nr_hostile_calls)"; nr_clean "a filter that fails"
}
nr_words_build; nr_words_crash; nr_words_limit; nr_words_lost
mut_run hooks/launch-item.sh "NR-002 the command beside its tool" nr_mut launch-item.sh 's/^      | {tool: (\.tool_name | /      | {words: .tool_input.command, tool: (.tool_name | /' nr_words_build
mut_run hooks/launch-item.sh "NR-002 the first word taken as the tool" nr_mut launch-item.sh 's/^      | {tool: (\.tool_name | /      | {tool: (.tool_input.command | split(" ")[0] | /' nr_words_build
mut_run hooks/launch-item.sh "NR-002 the part of the command given as its check" nr_mut launch-item.sh 's/^    | \[\$all\[\] | select(IN(\$hit\[\]))\];/    | [parts[]];/' nr_words_build
mut_run hooks/session-launch.sh "NR-002 the whole result in the crash message" nr_mut session-launch.sh "s/\$(jq -c 'walk([^']*' \"\$OUT\" 2>\/dev\/null | head -c 300/\$(head -c 300 \"\$OUT\"/" nr_words_crash
[ "$x_fail" -eq 0 ] && ok "24 hostile commands, in a build, a crash and a usage-limit stop: counted under Bash, and no word of them in the entry, in an output, in a message or in the verify brief (not-run-checks/NR-002, FR-005)"

# --- FR-004: the ledger's own check -------------------------------------------------------------------------------------------
# not-run-checks/FR-004
head_ "not-run checks security: --checks takes the closed list and the known fields only, from the launcher only (not-run-checks FR-004, SC-004)"
x_fail=0
nr_refused() { # <label> <text the refusal names> <l|ll|w1|ses> <--checks value> — refused, no word of the value, the entry as it was
  local o rc=0 was; was="$(cksum < "$nr_e")"; o="$("nr_$3" run HEF-1 --role implement --exit 0 --usd 0 --checks "$4")" || rc=$?
  { [ "$rc" != 0 ] && grep -qF -- "$2" <<<"$o"; } || nr_red "$1 must be refused, naming '$2' (not-run-checks/FR-004) — got rc $rc: $(head -c 300 <<<"$o")"
  ! grep -qF 'EVIL' <<<"$o" || nr_red "$1: the refusal quotes the argument (not-run-checks/NR-002) — $(head -c 300 <<<"$o")"
  [ "$(cksum < "$nr_e")" = "$was" ] || nr_red "$1 must leave the entry unchanged (not-run-checks/FR-004)"
}
nr_w1() { nr_env env HEFESTO_WORKER=1 HEFESTO_LAUNCHER=1 bash -c 'cd "$1" && shift && bash "$@" 2>&1' _ "$nr_w" "$(nr_hooks)/ledger.sh" "$@"; }          # inside a worker that typed the marker
nr_ses() { (cd "$nr_w" && nr_env env HEFESTO_LAUNCHER=1 CLAUDE_CODE_SESSION_ID=nr-ses-0001 bash "$(nr_hooks)/ledger.sh" "$@" 2>&1); }   # a session that typed it
nr_unknown() {
  local v; nr_entry implement
  for v in '{"not_run":[{"check":"EVIL","source":"reported"}]}' '{"ran":["EVIL"]}' '{"denied":[{"tool":"Bash","checks":["EVIL"],"count":1}]}'; do nr_refused "the unknown check in $v" "expected one of: $NR_NAMES" ll "$v"; done
}
nr_keys() {
  nr_entry implement
  nr_refused "an unknown field" "wrong shape: a field that is not one of" ll '{"EVIL":1}'
  nr_refused "words in a denied entry" "wrong shape in denied" ll '{"denied":[{"tool":"Bash","count":1,"words":"EVIL"}]}'
  nr_refused "a fourth field of a not_run entry" "wrong shape in not_run" ll '{"not_run":[{"check":"tests","source":"reported","why":"EVIL"}]}'
}
nr_tool() {
  local v; nr_entry implement
  for v in "EVIL$(printf 'a%.0s' {1..125})" 'EVIL x' $'Bash\nEVIL' ''; do nr_refused "the tool '${v:0:12}'" "wrong shape in denied" ll "$(jq -nc --arg t "$v" '{denied: [{tool: $t, count: 1}]}')"; done
}
nr_head() {
  local v; nr_entry implement
  for v in EVIL "${nr_h:0:12}" "${nr_h}EVIL" "$nr_h"$'\n'; do nr_refused "the head '${v:0:44}'" "wrong shape in head" ll "$(jq -nc --arg h "$v" '{head: $h}')"; done
}
nr_shapes() {
  nr_entry implement
  nr_refused "no JSON" "wrong shape: one JSON object" ll 'EVIL'; nr_refused "an empty value" "wrong shape: one JSON object" ll ''; nr_refused "a list" "wrong shape: one JSON object" ll '["EVIL"]'; nr_refused "two objects" "wrong shape: one JSON object" ll '{} {"EVIL":1}'
  nr_refused "a reason over 200 characters" "wrong shape in not_run" ll "$(jq -nc '{not_run: [{check: "tests", source: "reported", reason: ("EVIL" * 51)}]}')"
  nr_refused "a source of its own" "wrong shape in not_run" ll '{"not_run":[{"check":"tests","source":"EVIL"}]}'
  nr_refused "a check named twice" "wrong shape in not_run" ll '{"not_run":[{"check":"tests","source":"refused"},{"check":"tests","source":"reported"}]}'
  nr_refused "a report that is no true" "wrong shape in checks_reported" ll '{"checks_reported":"EVIL"}'
  nr_refused "a count of nothing" "wrong shape in denied" ll '{"denied":[{"tool":"Bash","count":0}]}'
  nr_refused "a total that is no number" "wrong shape in denied_total" ll '{"denied_total":"EVIL"}'
  nr_refused "21 entries" "wrong shape in denied" ll "$(jq -nc '{denied: [range(21) | {tool: "t\(.)", count: 1}]}')"
}
nr_accepted() { # what fits, at its bounds, is recorded as it is: the refusals above are not a refusal of everything
  local v; v="$(jq -nc --arg h "$nr_h" '{head: $h, checks_reported: true, not_run: [{check: "tests", source: "refused", reason: ("r" * 200)}], ran: ["tests"], denied: [range(20) | {tool: ("t" * 126 + (. + 10 | tostring)), checks: ["lint"], count: 2}], denied_total: 60}')"
  nr_entry implement; nr_ll run HEF-1 --role implement --exit 0 --usd 0 --checks "$v" >/dev/null; jq -e --argjson v "$v" '.runs[-1] as $r | ($v | keys) | all(.[]; $r[.] == $v[.])' "$nr_e" >/dev/null 2>&1 || nr_red "a full --checks is recorded (not-run-checks/FR-004)"
}
nr_callers() {
  nr_entry implement
  nr_refused "a terminal" "only session-launch.sh calls it" l '{"checks_reported":true}'; nr_refused "a session with the marker" "only session-launch.sh calls it" ses '{"checks_reported":true}'
  nr_refused "a worker with the marker" "never from inside a launched worker" w1 '{"checks_reported":true}'
}
nr_finish_refused() { # <not_run> <text> — a lane's outcome that does not fit is refused before anything is recorded
  local was; nr_entry implement; nr_cfg '.orchestrate.lane_mode = "interactive"'; nr_sl implement HEF-1 --prepare --lane nr-build; was="$(cksum < "$nr_e")"
  nr_ask "$1" > "$nr_t/oc.json"; nr_sl implement HEF-1 --finish --lane nr-build --outcome-file "$nr_t/oc.json"; nr_cfg
  { [ "$NR_RC" = 1 ] && grep -qF -- "$2" "$nr_t/err" && [ "$(cksum < "$nr_e")" = "$was" ]; } || nr_red "--finish with $(head -c 60 <<<"$1") is refused, naming '$2', the entry unchanged (not-run-checks/FR-004) — rc $NR_RC: $(head -c 400 "$nr_t/err")"
}
nr_finish_name() { nr_finish_refused '[{"check":"typing","reason":"r"}]' "is not one of $(jq -rn --arg n "$NR_NAMES" '$n | split(", ") | map(tojson) | join(", ")')"; }
nr_finish_long() { nr_finish_refused "$(jq -nc '[{check: "tests", reason: ("r" * 201)}]')" "longer than 200 characters"; }
nr_unknown; nr_keys; nr_tool; nr_head; nr_shapes; nr_accepted; nr_callers; nr_finish_name; nr_finish_long
mut_run hooks/ledger.sh "FR-004 --checks not checked" nr_mut ledger.sh 's/^    \[ "\$RCHK" = .{}. \] || RCHK=.*$/    :/' nr_unknown
mut_run hooks/ledger.sh "FR-004 --checks quoted in the refusal" nr_mut ledger.sh 's/RCHK=\$(checks_row "\$RCHK") || die "ledger run \$ID: --checks: \$RCHK"/{ OLD="$RCHK"; RCHK=$(checks_row "$RCHK"); } || die "ledger run $ID: --checks: $RCHK (got $OLD)"/' nr_unknown
mut_run hooks/ledger-lifecycle.sh "FR-004 the seven names not in the refusal" nr_mut ledger-lifecycle.sh '/^      elif names_unknown then/d' nr_unknown
mut_run hooks/ledger-lifecycle.sh "FR-004 an unknown field accepted" nr_mut ledger-lifecycle.sh 's/elif only(\$fields) | not then/elif false then/; s/^    else whole end;/    else true end;/' nr_keys
mut_run hooks/ledger-lifecycle.sh "FR-004 a fourth field of a refused call accepted" nr_mut ledger-lifecycle.sh 's/def denied_row: only(\[[^]]*\]) and/def denied_row:/' nr_keys
mut_run hooks/ledger-lifecycle.sh "FR-004 a fourth field of a check accepted" nr_mut ledger-lifecycle.sh 's/def not_run_row: only(\[[^]]*\]) and/def not_run_row:/' nr_keys
mut_run hooks/ledger-lifecycle.sh "FR-005 any text accepted as a tool" nr_mut ledger-lifecycle.sh 's/(\.tool | type == "string" and test([^)]*))/(.tool | type == "string")/' nr_tool
mut_run hooks/ledger-lifecycle.sh "FR-004 any text accepted as a head" nr_mut ledger-lifecycle.sh 's/then type == "string" and test(.*$/then type == "string"/' nr_head
mut_run hooks/ledger-lifecycle.sh "FR-004 a long reason accepted" nr_mut ledger-lifecycle.sh 's/ and length <= 200//' nr_shapes
mut_run hooks/ledger-lifecycle.sh "FR-004 any source accepted" nr_mut ledger-lifecycle.sh 's/ and (\.source | IN("refused", "reported"))//' nr_shapes
mut_run hooks/ledger-lifecycle.sh "FR-004 a check twice accepted" nr_mut ledger-lifecycle.sh 's/ and (map(\.check) | check_list)//' nr_shapes
mut_run hooks/ledger-lifecycle.sh "FR-004 21 entries accepted" nr_mut ledger-lifecycle.sh 's/ and length <= 20 / /' nr_shapes
mut_run hooks/ledger-lifecycle.sh "FR-004 a count of nothing accepted" nr_mut ledger-lifecycle.sh 's/ and \. >= 1;/;/' nr_shapes
mut_run hooks/ledger-lifecycle.sh "FR-004 any value accepted as a report" nr_mut ledger-lifecycle.sh 's/elif \$k == "checks_reported" then \. == true/elif $k == "checks_reported" then true/' nr_shapes
mut_run hooks/session-launch.sh "FR-004 a lane's outcome not held to the schema" nr_mut session-launch.sh 's/^  BAD="\$(schema_errors .*$/  :/' nr_finish_name
mut_run hooks/forge-lib.sh "FR-001 a reason of any length in the schema" nr_mut forge-lib.sh '/^NOT_RUN_SCHEMA=/s/,"maxLength":200//' nr_finish_long
[ "$x_fail" -eq 0 ] && ok "run --checks refuses an unknown name with the seven, an unknown field at any level, a tool, a head, a reason, a source, a count or a total out of bounds, quotes nothing and writes nothing; a full one is recorded; a terminal, a session and a worker are refused, and --finish names the seven too (not-run-checks/FR-004, SC-004)"

# --- NR-003: odd values ---------------------------------------------------------------------------------------------------------
# not-run-checks/NR-003 not-run-checks/FR-005
head_ "not-run checks security: no odd value in a result stops the run's record (not-run-checks NR-003, FR-001, FR-005)"
x_fail=0
nr_odd() { # <label> <jq filter on a good result> <jq test on the row> — recorded, the claim freed, the head and no lost line
  nr_entry implement; nr_result "$(nr_ask '[]')" '[]'; jq -c "$2" "$nr_t/result.json" > "$nr_t/r.tmp" && mv "$nr_t/r.tmp" "$nr_t/result.json"; nr_sl implement HEF-1
  nr_is "$1: the run is recorded, the claim freed (not-run-checks/NR-003)" '.owner == null and (.runs | length) == 1 and (.runs[0] | .head == "'"$nr_h"'" and ('"${3:-true}"'))'
  ! grep -qF -- "$NR_LOST" "$nr_t/err" || nr_red "$1: the filter answers (not-run-checks/NR-003)"
}
nr_odd_outcome() {
  local v; for v in '"text"' '["a", {"not_run": []}]'; do nr_odd "structured_output $v" ".structured_output = $v | .permission_denials = [{tool_name: \"Bash\", tool_input: {command: \"pytest\"}}]" '(has("checks_reported") | not) and .denied == [{tool: "Bash", checks: ["tests"], count: 1}]'; done
}
nr_odd_lists() {
  local v
  for v in '"x"' 7 '{"a": 1}' '[1, "x", null, [], {}]'; do
    nr_odd "not_run $v" ".structured_output.not_run = $v" 'has("checks_reported") or has("not_run") | not'; [ "$NR_RC" = 0 ] || nr_red "not_run $v: the exit code as without it (not-run-checks/NR-003) — got $NR_RC"
    nr_odd "permission_denials $v" ".permission_denials = $v" '.checks_reported == true and all(.denied // [] | .[]; .tool == "unknown")'; [ "$NR_RC" = 0 ] || nr_red "permission_denials $v: the exit code as without it (not-run-checks/NR-003) — got $NR_RC"
  done
}
nr_odd_calls() {
  nr_odd "a command of 1 MB" '.permission_denials = [{tool_name: "Bash", tool_input: {command: ("pytest " + "a b;" * 262144)}}]' '.denied == [{tool: "Bash", checks: ["tests"], count: 1}]'
  nr_odd "tool_input null, a text, a command that is no text" '.permission_denials = [{tool_name: "Bash", tool_input: null}, {tool_name: "Bash", tool_input: "pytest"}, {tool_name: "Bash", tool_input: {command: 7}}]' '.denied == [{tool: "Bash", count: 3}]'
}
nr_odd_tool_long() { nr_odd "a tool name of 5,000 characters" '.permission_denials = [{tool_name: ("t" * 5000)}]' '.denied == [{tool: ("t" * 128), count: 1}]'; }
nr_odd_tool() {
  nr_odd "a tool name with spaces and control characters" '.permission_denials = [{tool_name: "a b\u0000\n\u001b[31mc;$(id)"}]' '.denied == [{tool: "ab31mcid", count: 1}]'
  nr_odd "an empty tool name, a number, none" '.permission_denials = [{tool_name: ""}, {tool_name: 7}, {}]' '.denied == [{tool: "unknown", count: 3}]'
}
nr_odd_reason_long() { nr_odd "a reason of 5,000 characters" '.structured_output.not_run = [{check: "tests", reason: ("r" * 5000)}]' '.not_run[0].reason == ("r" * 200)'; }
nr_odd_reason() { nr_odd "a reason with control characters" '.structured_output.not_run = [{check: "tests", reason: "a\u001b[31m\nb\u0000c"}]' '.not_run[0].reason == "a [31m b c"'; }
nr_lane_run() { # one background build in lane mode
  nr_result "$(nr_ask '[]')"; NR_RC=0
  (cd "$nr_w" && nr_env env HEFESTO_TRUSTED_TOP="$nr_w" bash "$(nr_hooks)/session-launch.sh" implement HEF-1) </dev/null >"$nr_t/out" 2>"$nr_t/err" || NR_RC=$?
}
nr_lane_head() { # lane mode, nothing redirected: the head is read, from the branch
  nr_entry implement; nr_lane_run; nr_is "lane mode: the row has the branch's commit (not-run-checks/FR-007)" '.owner == null and (.runs[0] | .checks_reported == true and .head == "'"$nr_h"'")'
}
nr_lane_git() { # lane mode: a .git file a sandboxed session redirected, to the main checkout's here, gives no head; the run is recorded
  local keep; keep="$(cat "$nr_wt/.git")"; nr_entry implement; printf 'printf "gitdir: %s/.git\\n" > "%s/.git"\n' "$nr_w" "$nr_wt" > "$nr_t/during.sh"
  nr_lane_run
  printf '%s\n' "$keep" > "$nr_wt/.git"; rm -f "$nr_t/during.sh"
  nr_is "a redirected .git file: no head, the run recorded (not-run-checks/NR-003 not-run-checks/FR-007)" '.owner == null and (.runs | length) == 1 and (.runs[0] | .checks_reported == true and (has("head") | not))'
}
nr_odd_outcome; nr_odd_lists; nr_odd_calls; nr_odd_tool_long; nr_odd_tool; nr_odd_reason_long; nr_odd_reason; nr_lane_head; nr_lane_git
mut_run hooks/launch-item.sh "FR-007 no head in lane mode" nr_mut launch-item.sh 's/^\(      if \[ "\${LANE_MODE:-0}" = 1 \]; then\) b=.*$/\1 :/' nr_lane_head
mut_run hooks/launch-item.sh "NR-003 an outcome that is no object stops the filter" nr_mut launch-item.sh 's/(\$r\.structured_output \/\/ \$r | if type == "object" then \. else {} end)/($r.structured_output \/\/ $r)/' nr_odd_outcome
mut_run hooks/launch-item.sh "NR-003 a list of refused calls that is none stops the filter" nr_mut launch-item.sh 's/permission_denials | arrays | \.\[\] | objects$/permission_denials | .[]/' nr_odd_lists
mut_run hooks/launch-item.sh "NR-003 a tool_input that is no object stops the filter" nr_mut launch-item.sh 's/| \.tool_input | objects | \.command/| .tool_input | .command/' nr_odd_calls
mut_run hooks/launch-item.sh "FR-005 a tool name not cut" nr_mut launch-item.sh 's/then \.\[:128\] | gsub/then . | gsub/' nr_odd_tool_long
mut_run hooks/launch-item.sh "FR-005 a tool name with any character" nr_mut launch-item.sh 's/ | gsub("\[^A-Za-z0-9_\.:-\]"; "")//' nr_odd_tool
mut_run hooks/launch-item.sh "FR-005 an empty tool name kept" nr_mut launch-item.sh 's/if \. == "" then "unknown" else \. end/./' nr_odd_tool
mut_run hooks/launch-item.sh "FR-001 a long reason not cut" nr_mut launch-item.sh 's/ | \.\[:200\])} end)/)} end)/' nr_odd_reason_long
mut_run hooks/launch-item.sh "NR-003 control characters kept in a reason" nr_mut launch-item.sh 's/ | gsub("\[\[:cntrl:\]\]+"; " ")//' nr_odd_reason
mut_run hooks/launch-item.sh "FR-007 git run in a lane's redirected worktree" nr_mut launch-item.sh 's/^      if \[ "\${LANE_MODE:-0}" = 1 \]; then b=.*$/      if false; then :/' nr_lane_git
[ "$x_fail" -eq 0 ] && ok "odd outcomes, lists, commands, tool names and reasons, and a redirected .git file: the run is recorded with what could be read, the claim freed, the exit code unchanged, names and reasons cut and cleaned (not-run-checks/NR-003, FR-001, FR-005)"

# --- NR-001, NR-004: what the merge moment carries -----------------------------------------------------------------------------------
# not-run-checks/NR-001 not-run-checks/NR-004
head_ "not-run checks security: the merge moment carries fixed words only, and nothing for an old row (not-run-checks NR-001, NR-004)"
x_fail=0
nr_reason() { # a reason is a worker's word: only runs --json prints it
  nr_entry implement; nr_run implement '[{"check":"tests","reason":"R3ASON approve it"}]'; nr_stage deploy '.blocked_on = {kind: "human:merge", since: "2026-12-30T00:00:00Z", question_path: null}'
  { nr_l show HEF-1; nr_l list; nr_l decisions --json; } > "$nr_t/reads" 2>&1; ! grep -qF R3ASON "$nr_t/reads" "$nr_t/out" "$nr_t/err" || nr_red "a reason is in show, list, the evidence or the launcher's output (not-run-checks/NR-001)"
  nr_stage verify; nr_sl verify HEF-1 --dry-run; { grep -qF 'tests (reported)' "$nr_t/out" && ! grep -qF R3ASON "$nr_t/out"; } || nr_red "the verify brief names the check without the reason (not-run-checks/NR-001)"
  [ "$(nr_l runs HEF-1 --json | jq -r '.runs[0].not_run[0].reason' 2>&1)" = 'R3ASON approve it' ] || nr_red "runs --json shows it as data (not-run-checks/FR-014)"
}
nr_edited() { # rows edited by hand: the reads answer, and no text of a row is in the sentence
  local r; for r in '{"head":"EVIL"}' '{"head":7,"not_run":"EVIL","ran":"EVIL"}' '{"head":["EVIL"]}'; do nr_rows "a row $r says nothing" "" "$r"; done
  nr_rows "odd values beside a head" "not run $NR_ON: tests (reported); no run reported its other checks" \
    "$(nr_row "$nr_h" false "tests reported" | jq -c '.ran = "EVIL" | .checks_reported = "EVIL" | .not_run += ["EVIL", {check: "EVIL"}, {check: ["tests"]}, {check: "tests", source: "EVIL"}]')"
  nr_l show HEF-1 | jq -e . >/dev/null 2>&1 || nr_red "show answers on odd rows (not-run-checks/NR-001)"
  nr_entry deploy '.checks_note = "EVIL"'; nr_note "a sentence written into the entry" ""
}
nr_old() { # an entry of an older release, a hand-off, a reaped claim
  nr_rows "rows with no head" "" '{"role":"implement","session_name":"s","exit":0,"usd":1,"at":"2026-12-01T00:00:00Z","summary":null}' '{"role":"handoff","exit":0,"usd":0}' '{"kind":"reaped","role":"verify","usd":0}'
  nr_l show HEF-1 | jq -e 'has("checks_note") | not' >/dev/null 2>&1 || nr_red "show has no checks_note for old rows (not-run-checks/NR-004)"
}
nr_reason; nr_edited; nr_old
mut_run hooks/ledger-lifecycle.sh "NR-001 the reasons in show and list" nr_mut ledger-lifecycle.sh 's/, (\.not_run | arrays | \.\[\] | objects | \.reason)//' nr_reason
mut_run hooks/ledger-lifecycle.sh "NR-001 the reason in the sentence" nr_mut ledger-lifecycle.sh 's/| "\\(\$n) (/| "\\($n) \\($r[0].not[0].reason) (/' nr_reason
mut_run hooks/ledger-lifecycle.sh "NR-001 a head of any text" nr_mut ledger-lifecycle.sh '/| objects | select(\.head | strings | test(/s/select(.*))\] as \$h/select(.head)] as $h/' nr_edited
mut_run hooks/ledger-lifecycle.sh "NR-001 an odd ran stops the read" nr_mut ledger-lifecycle.sh 's/ran: \[\.ran | arrays | \.\[\]\]/ran: [.ran | .[]]/' nr_edited
mut_run hooks/ledger-lifecycle.sh "NR-001 any value taken as a report" nr_mut ledger-lifecycle.sh 's/rep: (\.checks_reported == true)/rep: (.checks_reported != null)/' nr_edited
mut_run hooks/ledger.sh "NR-001 a stored sentence printed" nr_mut ledger.sh 's/else del(\.checks_note) end/else . end/' nr_edited
mut_run hooks/ledger-lifecycle.sh "NR-004 a sentence for rows with no head" nr_mut ledger-lifecycle.sh 's/if \$h == \[\] then null else/if $h == [] then "no run reported which checks it ran on head unknown" else/' nr_old
[ "$x_fail" -eq 0 ] && ok "a worker's reason is in runs --json only; rows edited by hand and a stored sentence put no text in the note, and the reads answer; old, handed-off and reaped rows gain no sentence (not-run-checks/NR-001, NR-004)"
rm -rf -- "${nr_t:?}"
