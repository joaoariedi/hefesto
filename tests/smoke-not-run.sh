# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs and sed scripts are single-quoted on purpose
#
# not-run-checks (HEF-71) smoke checks, part 30: a run's row holds the checks it did not run and the calls it was refused, and
# the merge moment names the checks no run of the current head ran. Hostile values and refused arguments are in
# tests/smoke-not-run-security.sh; the sentence in an automatic merge's event is in tests/smoke-automerge-flag.sh, beside the
# fake GitHub it needs. Every check reads the ledger's JSON, an exit code, a marker file or the launcher's own fixed lines,
# never a text a model wrote (constitution 3).
#
# SOURCED by tests/smoke.sh, before tests/smoke-not-run-security.sh, which uses this fixture and removes it.

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] || ! declare -F ok bad head_ sld >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-not-run.sh: source it from tests/smoke.sh (needs REPO, SMOKE_HOME as HOME, ok, bad, head_, sld)"
  else echo "tests/smoke-not-run.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

# --- the fixture: a tasks-repo board with HEF-1 and its worktree, FakeClaude, and a plugin folder of links ----------------
nr_t="$(cd "$(mktemp -d)" && pwd -P)"; nr_w="$nr_t/w"; nr_wt="$nr_w/.claude/worktrees/HEF-1"
mkdir -p "$nr_t/bin" "$nr_t/cfg" "$nr_w/tasks" "$nr_w/.claude"
nr_plugin() { # <folder> [source hooks folder] → a plugin folder of links, so that one file can be a mutant
  local f; rm -rf "$1"; mkdir -p "$1/hooks" "$1/agents"
  for f in "${2:-$REPO/hooks}"/*; do ln -s "$f" "$1/hooks/$(basename "$f")"; done
  ln -s "$REPO/agents/code-reviewer.md" "$1/agents/code-reviewer.md"
}
nr_plugin "$nr_t/plugin"
# FakeClaude: during.sh, when there is one, plays what happens while the run goes on; then the chosen result
printf '#!/bin/bash\n[ ! -f "%s" ] || bash "%s"\n[ ! -f "%s" ] || { echo "{\\"type\\":\\"system\\",\\"session_id\\":\\"s1\\"}"; : > "%s"; exec sleep 60; }\ncat "%s"\n' \
  "$nr_t/during.sh" "$nr_t/during.sh" "$nr_t/hang" "$nr_t/hanging" "$nr_t/result.json" > "$nr_t/bin/claude"
printf '#!/bin/bash\nexit 1\n' > "$nr_t/bin/gh"   # FakeGh: no login
chmod +x "$nr_t"/bin/*
printf '# TODO\n\n## HEF-1 — one\nbody\n' > "$nr_w/tasks/TODO.md"
for nr_c in DOING DONE BACKLOG; do printf '# %s\n' "$nr_c" > "$nr_w/tasks/$nr_c.md"; done
nr_cfg() { jq -n '{source: "tasks-repo", root: "tasks", orchestrate: {lanes: {orchestrator: "nr-orch", plan: "nr-plan", build: ["nr-build"], deploy: "nr-dep"}}} | '"${1:-.}" > "$nr_w/.claude/project-status.json"; }   # [jq filter]
nr_cfg
nr_git() { git -C "$1" -c user.email=t@t -c user.name=t "${@:2}"; }
( git init -q -b main "$nr_w" && nr_git "$nr_w" commit -q --allow-empty -m init \
  && printf '.claude/\ntasks/\n' >> "$nr_w/.git/info/exclude" && git -C "$nr_w" worktree add -q -b worktree-HEF-1 "$nr_wt" main \
  && nr_git "$nr_wt" commit -q --allow-empty -m work \
  && cd "$nr_w" && bash "$REPO/hooks/ledger.sh" init HEF-1 --kind tasks-repo --ref t ) >/dev/null 2>&1 || bad "not-run fixture: the repository could not be made"
mkdir -p "$nr_wt/.claude"; nr_ld="$(sld "$nr_w")"; nr_e="$nr_ld/HEF-1.json"; cp "$nr_e" "$nr_t/entry.json" || bad "not-run fixture: no ledger entry"
nr_h="$(git -C "$nr_wt" rev-parse HEAD)"; nr_h2="$(git -C "$nr_w" rev-parse HEAD)"; NR_ON="on head ${nr_h:0:12}"
NR_NAMES="tests, lint, complexity, secrets, mutants, coverage, graph"

nr_red() { bad "$1"; x_fail=1; }
nr_stage() { # <role> [jq filter] → the entry as that role's launch expects it, its runs kept
  local p="implement"; case "$1" in plan) p="queued" ;; verify) p="verify" ;; deploy) p="pr" ;; esac
  jq --arg p "$p" --arg wt "$nr_wt" '.phase = $p | .owner = null | .blocked_on = null | .verdicts = [] | .attempts = 0 | .role_attempts = {} | .route = "fix" | .worktree = $wt
    | .branch = "worktree-HEF-1" | if $p == "verify" or $p == "pr" then .pr = {url: "https://github.com/acme/app/pull/9", number: 9} | .prs = [.pr] else . end' "$nr_e" | jq "${2:-.}" > "$nr_t/e.tmp" && mv "$nr_t/e.tmp" "$nr_e"
}
nr_entry() { cp "$nr_t/entry.json" "$nr_e"; nr_stage "$1" ".runs = [] | ${2:-.}"; }   # <role> [jq filter] → the same, with no runs
nr_env() { env -u CLAUDE_CODE_SESSION_ID -u HEFESTO_LAUNCHER -u HEFESTO_WORKER PATH="$nr_t/bin:$PATH" CLAUDE_CONFIG_DIR="$nr_t/cfg" HEFESTO_GH_BIN="$nr_t/bin/gh" "$@"; }
nr_hooks() { printf '%s/hooks' "${NR_PLUGIN:-$nr_t/plugin}"; }
nr_l() { (cd "$nr_w" && nr_env bash "$(nr_hooks)/ledger.sh" "$@" 2>&1); }                            # ledger.sh as a terminal runs it
nr_ll() { (cd "$nr_w" && nr_env env HEFESTO_LAUNCHER=1 bash "$(nr_hooks)/ledger.sh" "$@" 2>&1); }     # … as the launcher does
nr_sl() { NR_RC=0; (cd "$nr_w" && nr_env bash "$(nr_hooks)/session-launch.sh" "$@") </dev/null >"$nr_t/out" 2>"$nr_t/err" || NR_RC=$?; }
nr_ask() { jq -nc --argjson n "${1:-null}" '{summary: "s", route: "fix", outcome: "blocked", blocked_on: "human:clarify"} + (if $n == null then {} else {not_run: $n} end)'; }   # [not_run]
nr_pass() { jq -nc --argjson n "${1:-null}" '{summary: "s", verdicts: [("verify", "review", "quality", "scan") | {gate: ., verdict: "PASS"}]} + (if $n == null then {} else {not_run: $n} end)'; }   # [not_run]
nr_outcome() { if [ "$1" = verify ]; then nr_pass "${2:-}"; else nr_ask "${2:-}"; fi; }   # <role> [not_run]
nr_result() { jq -nc --argjson o "${1:-null}" --argjson d "${2:-null}" '{type: "result", subtype: "success", session_id: "s1", total_cost_usd: 0} + (if $o == null then {} else {structured_output: $o} end)
  + (if $d == null then {} else {permission_denials: $d} end)' > "$nr_t/result.json"; }   # <outcome or null> [permission_denials]
nr_calls() { jq -nc '[$ARGS.positional[] | {tool_name: "Bash", tool_use_id: "t", tool_input: {command: .}}]' --args "$@"; }   # <command…> → refused Bash calls
nr_run() { nr_result "$(nr_outcome "$1" "${2:-}")" "${3:-}"; nr_sl "$1" HEF-1; }   # <role> [not_run] [permission_denials] → one background run
nr_is() { jq -e "$2" "$nr_e" >/dev/null 2>&1 || nr_red "$1 — got $(jq -c '{phase, owner, blocked_on, runs}' "$nr_e" | head -c 900) stderr: $(head -c 300 "$nr_t/err")"; }   # <label> <jq test on the entry>
nr_note() { # <label> <the sentence, or ""> — show and the merge decision agree on it
  local s d; s="$(nr_l show HEF-1 | jq -r '.checks_note // empty' 2>&1)"; [ "$s" = "$2" ] || nr_red "$1: show says '$2' (not-run-checks/FR-010) — got '$s'"
  cp "$nr_e" "$nr_t/e.keep"; nr_stage deploy '.blocked_on = {kind: "human:merge", since: "2026-12-30T00:00:00Z", question_path: null}'
  d="$(nr_l decisions --json | jq -r '.decisions[] | select(.entry == "HEF-1") | .evidence | tostring' 2>&1)"; mv "$nr_t/e.keep" "$nr_e"
  if [ -n "$2" ]; then grep -qF -- "$2" <<<"$d" || nr_red "$1: the merge evidence says it too (not-run-checks/FR-010) — got $(head -c 400 <<<"$d")"
  else { [ -n "$d" ] && ! grep -qE 'on head|of head' <<<"$d"; } || nr_red "$1: the merge evidence has nothing new (not-run-checks/FR-010) — got $(head -c 400 <<<"$d")"; fi
}
nr_mut() { # <hook file> <sed script> <test fn> [args…] — the test fn must go red on a plugin folder with that one file changed
  local md="$nr_t/mut" f="$1" s="$2" red; shift 2; nr_plugin "$md"
  # executable: the launcher runs "$LEDGER" itself, so a mode-644 copy would fail every case whatever the change
  rm -f "$md/hooks/$f"; sed "$s" "$REPO/hooks/$f" > "$md/hooks/$f"; chmod +x "$md/hooks/$f"
  if cmp -s "$REPO/hooks/$f" "$md/hooks/$f"; then mut_not_applied "hooks/$f is unchanged by: $s"; return 0; fi
  if ! bash -n "$md/hooks/$f" 2>/dev/null; then mut_not_applied "hooks/$f does not parse after: $s"; return 0; fi
  red="$(mut_close_here; x_fail=0; NR_PLUGIN="$md" "$@" >/dev/null 2>&1; echo "$x_fail")"
  [ "$red" = 1 ] || bad "$1 stayed green on the changed hooks/$f"
}
mut_helper nr_mut
nr_lib() { (. "$REPO/hooks/forge-lib.sh"; printf '%s' "${!1}"); }   # <name> → a constant of the repository's own forge-lib.sh
NR_RULE="$(nr_lib NOT_RUN_RULE)"; NR_SCHEMA="$(nr_lib NOT_RUN_SCHEMA)"
NR_T1='[{"check":"tests","reason":"refused by the sandbox"}]'

# --- US1: the worker's report ---------------------------------------------------------------------------------------------
# not-run-checks/FR-001 not-run-checks/FR-003 not-run-checks/FR-004 not-run-checks/FR-010
head_ "not-run checks: what a worker says it did not run is on its row, and at the merge moment (not-run-checks FR-001, FR-003, FR-004, FR-010, SC-001)"
x_fail=0
nr_list() { # one closed list behind the schema, the sentence and the ledger
  local names; names="$(. "$(nr_hooks)/forge-lib.sh"; printf '%s' "$CHECK_NAMES")"
  [ "$(. "$(nr_hooks)/forge-lib.sh"; jq -rn "{$NOT_RUN_SCHEMA} | .not_run.items.properties.check.enum | join(\" \")")" = "$names" ] || nr_red "the schema's enum is CHECK_NAMES (not-run-checks/FR-001)"
  grep -qF ": ${names// /, }. " <<<"$(. "$(nr_hooks)/forge-lib.sh"; printf '%s' "${NOT_RUN_RULE//lint (type checks too)/lint}")" || nr_red "the prompt's sentence names CHECK_NAMES, in its order (not-run-checks/FR-002)"
  [ "${names// /, }" = "$NR_NAMES" ] || nr_red "the list is the spec's seven names (not-run-checks/FR-001) — got $names"
}
nr_rule_says() { # what FR-002 wants the sentence to say, in its own words here: the prompt tests below compare with the constant
  local r s; r="$(. "$(nr_hooks)/forge-lib.sh"; printf '%s' "$NOT_RUN_RULE")"
  for s in 'Always set not_run in the structured output: every check of this list that this run did not execute to its end, refused calls included, each with a reason of at most 200 characters:' \
    'Leave out a check this project has no command for.' 'An empty list says that every one of them ran.'; do grep -qF -- "$s" <<<"$r" || nr_red "the prompt's sentence says: $s (not-run-checks/FR-002)"; done
}
nr_report() { # <role>
  nr_entry "$1"; nr_run "$1" "$NR_T1"
  nr_is "$1: the row holds the head, the report and the check (not-run-checks/FR-003)" '.owner == null and (.runs | length) == 1 and (.runs[0] | .head == "'"$nr_h"'" and .checks_reported == true and .not_run == [{check: "tests", source: "reported", reason: "refused by the sandbox"}] and (has("ran") or has("denied") or has("denied_total") | not))'
  nr_note "$1: a reported check" "not run $NR_ON: tests (reported)"
}
nr_empty() { # <role>
  nr_entry "$1"; nr_run "$1" '[]'
  nr_is "$1: an empty list is a report that every check ran (not-run-checks/FR-003)" '.runs[0] | .checks_reported == true and (has("not_run") | not) and .head == "'"$nr_h"'"'; nr_note "$1: nothing missing" ""
}
nr_absent() { # <role>
  nr_entry "$1"; nr_run "$1"
  nr_is "$1: no list is no report (not-run-checks/FR-003)" '.runs[0] | .head == "'"$nr_h"'" and (has("checks_reported") or has("not_run") | not)'
  nr_note "$1: nobody reported" "no run reported which checks it ran $NR_ON"
}
nr_order() { # in the order of the list, one entry per check
  nr_entry implement; nr_run implement '[{"check":"graph","reason":"g"},{"check":"lint","reason":"first"},{"check":"lint","reason":"again"}]'
  nr_is "one entry per check, in the list's order (not-run-checks/FR-003)" '.runs[0].not_run | map([.check, .reason]) == [["lint", "first"], ["graph", "g"]]'
}
nr_invalid() { # a list outside the list or the shape is no report, and stops nothing
  local n; for n in '[{"check":"tests","reason":"r"},{"check":"typing","reason":"r"}]' '[{"check":"tests"}]' '[{"check":"tests","reason":7}]' '["tests"]' '{"check":"tests","reason":"r"}' '"tests"'; do
    nr_entry implement; nr_run implement "$n"
    nr_is "not_run $n counts as no report, and the run is recorded (not-run-checks/FR-003 not-run-checks/NR-003)" '.owner == null and .blocked_on.kind == "human:clarify" and (.runs | length) == 1 and (.runs[0] | .head != null and (has("checks_reported") or has("not_run") | not))'
  done
}
nr_lane() { # <role> <outcome> → a lane's --prepare and --finish
  nr_cfg '.orchestrate.lane_mode = "interactive"'"${NR_CFG:+ | $NR_CFG}"; nr_sl "$1" HEF-1 --prepare --lane nr-build; cp "$nr_ld/HEF-1.prompt.md" "$nr_t/prompt.md" 2>/dev/null
  printf '%s\n' "$2" > "$nr_t/oc.json"; nr_sl "$1" HEF-1 --finish --lane nr-build --outcome-file "$nr_t/oc.json"; nr_cfg
}
nr_finish() { # <role>
  nr_entry "$1"; nr_lane "$1" "$(nr_outcome "$1" "$NR_T1")"
  nr_is "$1: --finish records the same row (not-run-checks/FR-003)" '.owner == null and (.runs[-1] | .note == "in-lane" and .head == "'"$nr_h"'" and .checks_reported == true and .not_run == [{check: "tests", source: "reported", reason: "refused by the sandbox"}])'
  nr_note "$1: a lane's report" "not run $NR_ON: tests (reported)"
}
nr_no_forge() { # ledger.sh with no forge-lib.sh beside it: every read answers, the record refuses
  local src was o rc=0; src="$(nr_hooks)"; local NR_PLUGIN="$nr_t/noforge"; nr_plugin "$NR_PLUGIN" "$src"; rm -f "$NR_PLUGIN/hooks/forge-lib.sh"
  nr_entry deploy '.runs = [{role: "implement", exit: 0, usd: 0, head: "'"$nr_h"'", not_run: [{check: "tests", source: "refused"}]}]'
  nr_note "no forge-lib.sh" "the checks of head ${nr_h:0:12} cannot be listed: hooks/forge-lib.sh is missing"
  [ "$(nr_l list | jq -r '.[0].id' 2>&1)" = HEF-1 ] || nr_red "list answers without forge-lib.sh (not-run-checks/FR-004)"
  was="$(cksum < "$nr_e")"; o="$(nr_ll run HEF-1 --role implement --exit 0 --usd 0 --checks '{"checks_reported":true}')" || rc=$?
  { [ "$rc" != 0 ] && grep -qF 'hooks/forge-lib.sh is missing' <<<"$o" && [ "$(cksum < "$nr_e")" = "$was" ]; } || nr_red "run --checks refuses and names the missing file (not-run-checks/FR-004) — rc $rc: $(head -c 300 <<<"$o")"
}
nr_list; nr_rule_says; nr_order; nr_invalid; nr_no_forge
for nr_c in implement verify; do nr_report "$nr_c"; nr_empty "$nr_c"; nr_absent "$nr_c"; nr_finish "$nr_c"; done
mut_run hooks/forge-lib.sh "FR-001 a name of the list left out of the schema" nr_mut forge-lib.sh '/^NOT_RUN_SCHEMA=/s/,"graph"//' nr_list
mut_run hooks/forge-lib.sh "FR-002 a name of the list left out of the sentence" nr_mut forge-lib.sh '/^NOT_RUN_RULE=/s/, graph\././' nr_list
mut_run hooks/forge-lib.sh "FR-002 the rule reversed" nr_mut forge-lib.sh '/^NOT_RUN_RULE=/s/Always set not_run in the structured output: /Leave not_run out: /' nr_rule_says
mut_run hooks/forge-lib.sh "FR-002 a check with no command not left out" nr_mut forge-lib.sh '/^NOT_RUN_RULE=/s/ Leave out a check this project has no command for\.//' nr_rule_says
mut_run hooks/forge-lib.sh "FR-002 the meaning of an empty list left out" nr_mut forge-lib.sh '/^NOT_RUN_RULE=/s/ An empty list says .* ran\.//' nr_rule_says
mut_run hooks/launch-item.sh "FR-003 the worker's list not recorded" nr_mut launch-item.sh 's/then \$o\.not_run else null end/then null else null end/' nr_report implement
mut_run hooks/launch-item.sh "FR-003 a verifier's list not recorded" nr_mut launch-item.sh 's/IN("implement", "verify")) as \$judged/IN("implement")) as $judged/' nr_report verify
mut_run hooks/launch-item.sh "FR-003 no --checks on a run with an outcome" nr_mut launch-item.sh '/--summary-stdin$/s/ \${ck:+--checks "\$ck"}//' nr_report implement
mut_run hooks/launch-item.sh "FR-003 the reason dropped" nr_mut launch-item.sh 's/else {reason: .* end)\],$/else {} end)],/' nr_report implement
mut_run hooks/launch-item.sh "FR-003 a lane's outcome not read" nr_mut launch-item.sh 's/ -) text="\$SO" ;;/ -) ;;/' nr_finish implement
mut_run hooks/launch-item.sh "FR-003 a missing list read as a report" nr_mut launch-item.sh 's/checks_reported: (if \$told == null then null else true end)/checks_reported: true/' nr_absent implement
mut_run hooks/launch-item.sh "FR-003 an unknown name kept" nr_mut launch-item.sh 's/type == "object" and (\.check | IN(\$all\[\])) and/type == "object" and/' nr_invalid
mut_run hooks/launch-item.sh "FR-003 a reason that is no text kept" nr_mut launch-item.sh 's/ and (\.reason | type) == "string") then/) then/' nr_invalid
mut_run hooks/ledger.sh "FR-010 show without the sentence" nr_mut ledger.sh 's/if \$c then \.checks_note = \$c else/if false then . else/' nr_report implement
mut_run hooks/ledger-reads.sh "FR-010 the merge evidence without the sentence" nr_mut ledger-reads.sh 's/(checks_note | select(\. != null)), //' nr_report implement
mut_run hooks/ledger-lifecycle.sh "FR-010 silence read as a report" nr_mut ledger-lifecycle.sh 's/elif \$told then null else "no run reported.*" end end;/else null end end;/' nr_absent implement
mut_run hooks/ledger-lifecycle.sh "FR-010 a report that nothing is missing not heard" nr_mut ledger-lifecycle.sh 's/elif \$told then null else/else/' nr_empty implement
mut_run hooks/ledger-lifecycle.sh "FR-004 the missing list not named" nr_mut ledger-lifecycle.sh 's/if \$names == \[\] then "the checks .* is missing"/if false then ""/' nr_no_forge
mut_run hooks/ledger-lifecycle.sh "FR-004 the missing list no refusal" nr_mut ledger-lifecycle.sh 's/^  \[ -n "\${CHECK_NAMES:-}" \] || { echo "hooks\/forge-lib.*$/  :/' nr_no_forge
[ "$x_fail" -eq 0 ] && ok "implement and verify, in the background and through --finish: the reported checks are on the row with the head, an empty list says that all ran, no list or an odd one is no report; show and the merge evidence name the head and the checks; without forge-lib.sh the reads answer and the record refuses (not-run-checks/FR-001, FR-003, FR-004, FR-010, SC-001)"

# --- US2: the refused calls -------------------------------------------------------------------------------------------------
# not-run-checks/FR-005 not-run-checks/FR-006
head_ "not-run checks: the CLI's own list of refused calls, as tools and checks (not-run-checks FR-005, FR-006, SC-003)"
x_fail=0
NR_TWO="$(nr_calls 'bash tests/smoke.sh --changed' 'shellcheck hooks/ledger.sh')"
NR_TWO_ROW='(.denied | sort_by(.checks)) == [{tool: "Bash", checks: ["lint"], count: 1}, {tool: "Bash", checks: ["tests"], count: 1}] and .not_run == [{check: "tests", source: "refused"}, {check: "lint", source: "refused"}]'
nr_two() { # an outcome that names neither; then no word from the worker at all
  nr_entry implement; nr_run implement '[]' "$NR_TWO"; nr_is "both refused calls are on the row, whatever the worker reported (not-run-checks/FR-005 not-run-checks/FR-006)" ".runs[0] | $NR_TWO_ROW and .checks_reported == true"
  nr_note "two refused calls" "not run $NR_ON: tests (refused), lint (refused)"
  nr_entry implement; nr_run implement '' "$NR_TWO"; nr_note "two refused calls and no report" "not run $NR_ON: tests (refused), lint (refused); no run reported its other checks"
}
nr_crash() { # no outcome: they are recorded all the same, and the run counts as having run nothing
  nr_entry implement; nr_result null "$NR_TWO"; nr_sl implement HEF-1; [ "$NR_RC" = 1 ] || nr_red "a crash exits 1 (not-run-checks/FR-005) — got $NR_RC"
  nr_is "a crash records its refused calls (not-run-checks/FR-005)" ".owner == null and (.runs[0] | $NR_TWO_ROW and (has(\"checks_reported\") | not))"
}
nr_both() { # a refused call and a report on the same check
  nr_entry verify; nr_run verify "$NR_T1" "$(nr_calls pytest)"
  nr_is "one entry, refused, the reason kept (not-run-checks/FR-006)" '.runs[0].not_run == [{check: "tests", source: "refused", reason: "refused by the sandbox"}]'
}
nr_many() { # 24 tools refused twice, a check refused once: it is past the 20 kept, and still named
  nr_entry implement; nr_run implement '[]' "$(jq -c '. + [range(24) as $i | (1, 2) | {tool_name: "mcp__x__t\($i)", tool_use_id: "t", tool_input: {}}]' <<<"$(nr_calls 'eslint .')")"
  nr_is "20 entries, the most refused first, and the total (not-run-checks/FR-005)" '.runs[0] | (.denied | length) == 20 and all(.denied[]; .count == 2 and .tool != "Bash") and .denied_total == 49'
  nr_is "a check past the 20 kept is still named (not-run-checks/FR-005 not-run-checks/FR-006)" '.runs[0].not_run == [{check: "lint", source: "refused"}]'
}
nr_same() {
  nr_entry implement; nr_run implement '[]' "$(nr_calls pytest pytest pytest 'pytest -q' 'pytest x')"
  nr_is "the same tool and checks are one entry with a count, and no total (not-run-checks/FR-005)" '.runs[0] | .denied == [{tool: "Bash", checks: ["tests"], count: 5}] and (has("denied_total") | not)'
  nr_entry implement; nr_run implement '[]' "$(nr_calls 'git push' 'curl x')"
  nr_is "calls that are no check are counted under their tool (not-run-checks/FR-005)" '.runs[0] | .denied == [{tool: "Bash", count: 2}] and (has("not_run") | not)'
}
nr_not_bash() { # only a Bash call has a command to place
  nr_entry implement; nr_run implement '[]' '[{"tool_name":"WebFetch","tool_input":{"command":"pytest"}}]'
  nr_is "another tool's call names no check (not-run-checks/FR-006)" '.runs[0] | .denied == [{tool: "WebFetch", count: 1}] and (has("not_run") | not)'
}
nr_other_roles() {
  nr_entry plan; nr_result '{"summary":"s","outcome":"blocked","blocked_on":"human:clarify"}' "$(nr_calls pytest)"; nr_sl plan HEF-1
  nr_is "a plan run: its refused calls, no head and no check (not-run-checks/FR-005 not-run-checks/FR-007)" '.runs[0] | .denied == [{tool: "Bash", checks: ["tests"], count: 1}] and (has("head") or has("not_run") or has("checks_reported") | not)'
  nr_entry deploy; nr_result '{"summary":"s","verdict":"pending","fixes":0,"questions":0}' "$(nr_calls pytest)"; nr_sl deploy HEF-1
  nr_is "a deploy run: its refused calls and its head, no check (not-run-checks/FR-005 not-run-checks/FR-007)" '.runs[0] | .role == "deploy" and .denied == [{tool: "Bash", checks: ["tests"], count: 1}] and .head == "'"$nr_h"'" and (has("not_run") | not)'
}
nr_names() { # <command> [orchestrate.tests] → the checks the filter gives, by comma
  # shellcheck disable=SC2034  # the launcher's globals, for the sourced part
  (HERE="$(nr_hooks)"; ROLE=implement; LANE_MODE=0; WT=/nonexistent; SO="$(jq -nc --argjson d "$(nr_calls "$1")" '{permission_denials: $d}')"; NR_OWN="${2:-}"
    cfg() { printf '%s\n' "$NR_OWN"; }; . "$HERE/forge-lib.sh"; . "$HERE/launch-item.sh"; run_checks - | jq -r '.denied[0].checks // [] | join(",")' 2>&1)
}
nr_places() { # stdin: command~checks[~orchestrate.tests]
  local c want own got; while IFS='~' read -r c want own; do
    c="${c//@NL@/$'\n'}"; got="$(nr_names "$c" "$own")"; [ "$got" = "$want" ] || nr_red "'$c'${own:+ with orchestrate.tests '$own'} is a call of '$want' (not-run-checks/FR-006) — got '$got'"
  done
}
nr_each() { # stdin: checks~command~command…, one row per answer
  local want rest; while IFS='~' read -r want rest; do tr '~' '\n' <<<"$rest" | sed "s/\$/~$want/"; done > "$nr_t/each"; nr_places < "$nr_t/each"
}
nr_table() { # every program of the table
  nr_each <<'EOF'
tests~pytest -q~./node_modules/.bin/jest~vitest run~rspec~phpunit~ctest~npm test~npm run test~pnpm test~yarn test~bun test~go test ./...~cargo test~cargo nextest run
tests~dotnet test~mix test~deno test~node --test~make test~make tests~make check~./gradlew test~mvn -q test~mvnw verify~bash tests/smoke.sh --changed~./tests/run.py~test/unit.js~tests/a.ts
lint~shellcheck hooks/ledger.sh~eslint .~ruff check~flake8~pylint x~golangci-lint run~biome check~mypy .~pyright~tsc -p .~cargo clippy~go vet ./...~npm run lint~yarn lint~make lint
complexity~lizard -C 10~radon cc~gocyclo .
secrets~gitleaks detect~trufflehog git x~detect-secrets scan
mutants~stryker run~mutmut run~cosmic-ray exec~gremlins unleash~cargo mutants
coverage~coverage run x~c8 node x~nyc mocha~cargo tarpaulin~cargo llvm-cov
tests,coverage~pytest --cov=src~go test -cover ./...
graph~graphify update .
EOF
}
nr_near() { # a check's name inside another command, or a program that only looks like one
  nr_places <<'EOF'
grep x tests/smoke.sh~
git commit -m "fix pytest"~
make checkout~
cat lizard~
git push~
echo npm test~
bash -c "pytest"~
pytest-watch x~
npm install~
go build~
node test.js~
make verify~
EOF
}
nr_wrapped() { # what may stand before the program
  nr_each <<'EOF'
tests~   pytest~FOO=1 pytest~FOO="a b" pytest~FOO='a b' pytest~sh tests/x.sh~zsh tests/x.sh~env A=1 pytest~time pytest~nice pytest~exec pytest~bunx vitest~sudo pytest~timeout 60 pytest
tests~timeout -k 5 60 pytest~uv run pytest~poetry run pytest~pipenv run pytest~bundle exec rspec~python -m pytest~/x/hooks/run-bounded.sh -k 30 600 pytest~/x/hooks/lane-build.sh cargo test
mutants~npx stryker run
lint~python3 -m mypy .
EOF
}
nr_parts() { # a line of several commands, and redirections
  nr_places <<'EOF'
cd x && pytest~tests
true; pytest~tests
true || pytest~tests
cat x | pytest~tests
sleep 1 & pytest~tests
true@NL@pytest~tests
pytest 2>&1 | tail -5~tests
pytest>out.txt~tests
shellcheck x && pytest~tests,lint
EOF
}
nr_own() { # the board's own test command
  nr_places <<'EOF'
make verify~tests~make verify
make verify FAST=1~tests~make verify
make verify~tests~cd app && make verify
make verify~tests~make verify 2>&1
make verify~tests~make verify | tail -40
make verifyx~~make verify
make other~~make verify
true~~cd app
EOF
}
nr_two; nr_crash; nr_both; nr_many; nr_same; nr_not_bash; nr_other_roles; nr_table; nr_near; nr_wrapped; nr_parts; nr_own
mut_run hooks/launch-item.sh "FR-005 the refused calls not recorded" nr_mut launch-item.sh 's/denied: \$kinds\[:20\]/denied: null/' nr_two
mut_run hooks/launch-item.sh "FR-006 a refused check left to the worker's word" nr_mut launch-item.sh 's/then \[\$calls\[\]\.checks\[\]\] else/then [] else/' nr_two
mut_run hooks/launch-item.sh "FR-005 no --checks without an outcome" nr_mut launch-item.sh 's/^  jq -Rsc --arg role/  jq -e .structured_output <<<"$text" >\/dev\/null || { echo "{}"; return; }; &/' nr_crash
mut_run hooks/launch-item.sh "FR-006 the refusal not marked" nr_mut launch-item.sh 's/(if \$no then "refused" else "reported" end)/"reported"/' nr_both
mut_run hooks/launch-item.sh "FR-005 more than 20 entries kept" nr_mut launch-item.sh 's/denied: \$kinds\[:20\]/denied: $kinds[:25]/' nr_many
mut_run hooks/launch-item.sh "FR-005 the first 20 kept, not the most refused" nr_mut launch-item.sh 's/ | sort_by(-\.count)//' nr_many
mut_run hooks/launch-item.sh "FR-005 the total left off" nr_mut launch-item.sh 's/> 20 then (\$calls | length) else null end/> 20 then null else null end/' nr_many
mut_run hooks/launch-item.sh "FR-005 the checks read after the cut to 20" nr_mut launch-item.sh 's/then \[\$calls\[\]\.checks\[\]\] else/then [$kinds[:20][] | .checks \/\/ [] | .[]] else/' nr_many
mut_run hooks/launch-item.sh "FR-005 the same calls not counted together" nr_mut launch-item.sh 's/group_by(\[\.tool, \.checks\])/map([.])/' nr_same
mut_run hooks/launch-item.sh "FR-006 any tool's command read" nr_mut launch-item.sh 's/select(\.tool_name == "Bash") | //' nr_not_bash
mut_run hooks/launch-item.sh "FR-006 a plan's refused call named a missing check" nr_mut launch-item.sh 's/(\$role | IN("implement", "verify")) as/true as/' nr_other_roles
mut_run hooks/launch-item.sh "FR-006 a program anywhere in the command" nr_mut launch-item.sh "/^CHECK_COMMANDS=/,/^ \[\"graph\"/s/\\^//g" nr_near
mut_run hooks/launch-item.sh "FR-006 a program's name as a beginning" nr_mut launch-item.sh '/^CHECK_COMMANDS=/,/^ \["graph"/s/(\\\\s|\$)//g' nr_near
mut_run hooks/launch-item.sh "FR-006 a row of the table dropped" nr_mut launch-item.sh '/^ \["secrets",/d' nr_table
mut_run hooks/launch-item.sh "FR-006 what stands before the program not skipped" nr_mut launch-item.sh 's/| if \. == \$s then \. else bare end;/| $s;/' nr_wrapped
mut_run hooks/launch-item.sh "FR-006 only one wrapper skipped" nr_mut launch-item.sh 's/| if \. == \$s then \. else bare end;/;/' nr_wrapped
mut_run hooks/launch-item.sh "FR-006 a line read as one command" nr_mut launch-item.sh 's/\[splits("[^)]*) | sub/[. | sub/' nr_parts
mut_run hooks/launch-item.sh "FR-006 a redirection left on" nr_mut launch-item.sh 's/ | sub("(\\\\s+\[0-9\]\*)?\[<>\]\.\*"; "")//' nr_parts
mut_run hooks/launch-item.sh "FR-006 the board's own command not known" nr_mut launch-item.sh 's/select(\$own != "" and /select(false and /' nr_own
mut_run hooks/launch-item.sh "FR-006 the board's own command as a beginning" nr_mut launch-item.sh 's/startswith(\$own + " ")/startswith($own)/' nr_own
mut_run hooks/launch-item.sh "FR-006 a cd taken as the board's command" nr_mut launch-item.sh 's/ | map(select(test("^cd(\\\\s|\$)") | not))//' nr_own
mut_run hooks/launch-item.sh "FR-006 a trailing blank kept on the board's command" nr_mut launch-item.sh 's/ | bare | sub("\\\\s+\$"; "")/ | bare/' nr_own
[ "$x_fail" -eq 0 ] && ok "a run's refused calls are on its row as tool, checks and count, at most 20 with the total, after a crash too; each program of the table names its check behind wrappers, assignments, pipes and redirections, the board's own command too; a near miss, another tool, a plan or a deploy run names none (not-run-checks/FR-005, FR-006, SC-003)"

# --- US3: what no run of the head ran -----------------------------------------------------------------------------------------
# not-run-checks/FR-007 not-run-checks/FR-008 not-run-checks/FR-009
head_ "not-run checks: a check is missing until a run of the same head ran it (not-run-checks FR-007..FR-009, SC-002)"
x_fail=0
nr_later() { # end to end: the builder names two, the verifier of the same head one
  nr_entry implement; nr_run implement '[{"check":"tests","reason":"r"},{"check":"lint","reason":"r"}]'; nr_note "after the build" "not run $NR_ON: tests (reported), lint (reported)"
  nr_stage verify; nr_run verify '[{"check":"lint","reason":"r"}]'; nr_note "after the verifier ran the tests" "not run $NR_ON: lint (reported)"
}
nr_row() { # <head> <reported: true|false> <"check source" …> → a run's row
  local h="$1" r="$2"; shift 2
  jq -nc --arg h "$h" --argjson r "$r" '{role: "implement", session_name: "s", exit: 0, usd: 0, at: "2026-12-30T00:00:00Z", head: $h} + (if $r then {checks_reported: true} else {} end)
    + (if $ARGS.positional == [] then {} else {not_run: [$ARGS.positional[] | split(" ") | {check: .[0], source: .[1]}]} end)' --args "$@"
}
nr_rows() { # <label> <the sentence, or ""> <row…>
  local l="$1" w="$2" r; shift 2; r="$(IFS=,; printf '%s' "$*")"; nr_entry deploy ".runs = [$r]"; nr_note "$l" "$w"
}
NR_RAN="$(nr_row "$nr_h" false | jq -c '.ran = ["tests"]')"
nr_same_head() {
  nr_rows "the reverse order" "not run $NR_ON: lint (reported)" "$(nr_row "$nr_h" true "lint reported")" "$(nr_row "$nr_h" true "tests reported" "lint reported")"
  nr_rows "a refused call, then a run that ran it" "" "$(nr_row "$nr_h" true "tests refused")" "$(nr_row "$nr_h" true)"
}
nr_silent_run() { nr_rows "a later run with no report clears nothing" "not run $NR_ON: tests (reported)" "$(nr_row "$nr_h" true "tests reported")" "$(nr_row "$nr_h" false)"; }
nr_other_head() {
  nr_rows "a run of another head clears nothing" "not run $NR_ON: tests (reported)" "$(nr_row "$nr_h2" true)" "$(nr_row "$nr_h" true "tests reported")"
}
nr_newest() {
  nr_rows "the newest head is the current one" "no run reported which checks it ran on head ${nr_h2:0:12}" "$(nr_row "$nr_h" true "tests reported")" "$(nr_row "$nr_h2" false)"
  nr_rows "a row with no head changes nothing" "not run $NR_ON: tests (reported)" "$(nr_row "$nr_h" true "tests reported")" '{"role":"plan","exit":0,"usd":0}'
}
nr_source() { nr_rows "reported by one, refused to another" "not run $NR_ON: tests (refused)" "$(nr_row "$nr_h" true "tests refused")" "$(nr_row "$nr_h" true "tests reported")"; }
nr_ran() { # the launcher's own run of the suite
  nr_rows "tests ran before the verifier" "" "$(nr_row "$nr_h" true "tests reported")" "$NR_RAN"
}
nr_ran_no_report() { nr_rows "a green suite is no report" "no run reported which checks it ran $NR_ON" "$(nr_row "$nr_h" false)" "$NR_RAN"; }
nr_suite() { # <orchestrate.tests> [result…] → a verify launch of a build that reported tests
  nr_cfg '.orchestrate.tests = "'"$1"'"'; nr_entry verify ".runs = [$(nr_row "$nr_h" true "tests reported")]"; nr_result "${2:-$(nr_pass)}"; nr_sl verify HEF-1; nr_cfg
}
nr_suite_ends() { # it ran to its end: pass or fail
  local c; for c in 0 1 123; do nr_suite "exit $c"
    nr_is "orchestrate.tests ended with $c: tests ran (not-run-checks/FR-009)" '(.runs | length) == 2 and .runs[-1].ran == ["tests"] and .runs[-1].head == "'"$nr_h"'"'; nr_note "after exit $c" ""; done
}
nr_suite_not() { # <exit code or command>: the time limit, a command that could not start, a signal
  nr_suite "$1"; nr_is "orchestrate.tests '$1': tests did not run (not-run-checks/FR-009)" '(.runs | length) == 2 and (.runs[-1] | has("ran") | not)'; nr_note "after '$1'" "not run $NR_ON: tests (reported)"
}
nr_suite_limit() { nr_suite_not "exit 124"; }
nr_suite_start() { nr_suite_not "exit 125"; nr_suite_not "exit 126"; nr_suite_not "no-such-command-nr"; }
nr_suite_signal() { nr_suite_not 'kill -KILL $$'; nr_suite_not "exit 143"; }
nr_suite_crash() { # the suite passed, then the verifier crashed; and a build that had reported nothing
  nr_suite "exit 0" null; [ "$NR_RC" = 1 ] || nr_red "the verifier crashed (not-run-checks/FR-009) — rc $NR_RC"; nr_note "a green suite, then a crash" ""
  nr_cfg '.orchestrate.tests = "exit 0"'; nr_entry verify ".runs = [$(nr_row "$nr_h" false)]"; nr_result null; nr_sl verify HEF-1; nr_cfg
  nr_is "the crashed verifier's row still says that tests ran (not-run-checks/FR-009)" '.runs[-1].ran == ["tests"]'; nr_note "nobody reported, a green suite, a crash" "no run reported which checks it ran $NR_ON"
}
nr_suite_env() { # never the caller's variable
  nr_entry verify; nr_result "$(nr_pass)"; (export TESTS_RAN=tests; nr_sl verify HEF-1); nr_is "no suite: nothing ran, whatever the caller's TESTS_RAN (not-run-checks/FR-009)" '.runs[0] | has("ran") | not'
}
nr_moved() { # a commit that lands during the run
  printf 'git -C "%s" -c user.email=t@t -c user.name=t commit -q --allow-empty -m during\n' "$nr_wt" > "$nr_t/during.sh"
  nr_entry verify; nr_run verify '[]'; nr_is "a verify row has the commit it was given (not-run-checks/FR-007)" '.runs[0].head == "'"$nr_h"'"'
  nr_entry implement; nr_run implement '[]'; rm -f "$nr_t/during.sh"
  nr_is "an implement row has the branch's commit when the run ended (not-run-checks/FR-007)" '.runs[0].head == "'"$(git -C "$nr_wt" rev-parse HEAD)"'" and .runs[0].head != "'"$nr_h"'"'
  git -C "$nr_wt" reset -q --soft "$nr_h"
}
nr_elsewhere() { # <role> <outcome> — the entry's worktree is not the default folder (a hand-off records one): its commit is the row's
  local d="$nr_t/elsewhere"; git -C "$nr_w" worktree add -q --detach "$d" "$nr_h2" 2>/dev/null; nr_entry "$1" ".worktree = \"$d\""; nr_result "$2"; nr_sl "$1" HEF-1
  nr_is "$1 in a worktree elsewhere: the row has the commit of that worktree (not-run-checks/FR-007)" '.runs[0].head == "'"$nr_h2"'"'; git -C "$nr_w" worktree remove -f "$d" 2>/dev/null
}
nr_else_verify() { nr_elsewhere verify "$(nr_pass '[]')"; }
nr_else_deploy() { nr_elsewhere deploy '{"summary":"s","verdict":"pending","fixes":0,"questions":0}'; }
nr_else_verify; nr_else_deploy; nr_later; nr_same_head; nr_silent_run; nr_other_head; nr_newest; nr_source; nr_ran; nr_ran_no_report; nr_suite_ends; nr_suite_limit; nr_suite_start; nr_suite_signal; nr_suite_crash; nr_suite_env; nr_moved
mut_run hooks/ledger-lifecycle.sh "FR-008 a later run clears nothing" nr_mut ledger-lifecycle.sh 's/ or (\.rep and (\.not | any(\.check == \$n) | not))//' nr_same_head
mut_run hooks/ledger-lifecycle.sh "FR-008 a run with no report clears a check" nr_mut ledger-lifecycle.sh 's/ or (\.rep and (\.not/ or (true and (.not/' nr_silent_run
mut_run hooks/ledger-lifecycle.sh "FR-008 a run of another head counted" nr_mut ledger-lifecycle.sh 's/select(\.head == \$c) | {rep/{rep/' nr_other_head
mut_run hooks/ledger-lifecycle.sh "FR-008 the oldest head taken as the current one" nr_mut ledger-lifecycle.sh 's/(\$h\[-1\]\.head) as \$c/($h[0].head) as $c/' nr_newest
mut_run hooks/ledger-lifecycle.sh "FR-010 a refusal shown as a report" nr_mut ledger-lifecycle.sh 's/then "refused" else "reported" end))"\] as \$miss/then "reported" else "reported" end))"] as $miss/' nr_source
mut_run hooks/ledger-lifecycle.sh "FR-010 the other checks not mentioned" nr_mut ledger-lifecycle.sh 's/else "; no run reported its other checks" end/else "" end/' nr_two
mut_run hooks/ledger-lifecycle.sh "FR-009 the launcher's own run not counted" nr_mut ledger-lifecycle.sh 's/(\.ran | index(\[\$n\])) != null or //' nr_ran
mut_run hooks/ledger-lifecycle.sh "FR-010 a green suite taken as a report" nr_mut ledger-lifecycle.sh 's/rep: (\.checks_reported == true)/rep: (.checks_reported == true or .ran != null)/' nr_ran_no_report
mut_run hooks/session-launch-tests.sh "FR-009 the suite's end not recorded" nr_mut session-launch-tests.sh 's/|| TESTS_RAN=tests$/|| :/' nr_suite_ends
mut_run hooks/session-launch-tests.sh "FR-009 a red suite not counted" nr_mut session-launch-tests.sh 's/\[ "\$trc" -ge 124 \] ||/[ "$trc" -ne 0 ] ||/' nr_suite_ends
mut_run hooks/session-launch-tests.sh "FR-009 a suite the time limit stopped counted" nr_mut session-launch-tests.sh 's/\[ "\$trc" -ge 124 \] ||/[ "$trc" -ge 125 ] ||/' nr_suite_limit
mut_run hooks/session-launch-tests.sh "FR-009 a suite that could not start counted" nr_mut session-launch-tests.sh 's/\[ "\$trc" -ge 124 \] ||/[ "$trc" -eq 124 ] || [ "$trc" -ge 128 ] ||/' nr_suite_start
mut_run hooks/session-launch-tests.sh "FR-009 a suite a signal killed counted" nr_mut session-launch-tests.sh 's/\[ "\$trc" -ge 124 \] ||/{ [ "$trc" -ge 124 ] \&\& [ "$trc" -lt 128 ]; } ||/' nr_suite_signal
mut_run hooks/session-launch-tests.sh "FR-009 the caller's TESTS_RAN believed" nr_mut session-launch-tests.sh 's/^\(TESTS_CMD="".*\) TESTS_RAN="" .*$/\1/' nr_suite_env
mut_run hooks/launch-item.sh "FR-009 ran not passed on" nr_mut launch-item.sh 's/ran: (\$ran | split(" "))/ran: null/' nr_suite_crash
mut_run hooks/launch-item.sh "FR-007 a verify row on the branch's new commit" nr_mut launch-item.sh 's/^    verify) h="[^"]*" ;;/    verify) h="$(git -C "$WT" rev-parse HEAD)" ;;/' nr_moved
mut_run hooks/session-launch.sh "FR-007 a verifier's commit read in the default folder" nr_mut session-launch.sh 's/HEAD_GIVEN="\$(git -C "\$WORKTREE"/HEAD_GIVEN="$(git -C "$WT"/' nr_else_verify
mut_run hooks/launch-item.sh "FR-007 a deploy pass's commit read in the default folder" nr_mut launch-item.sh 's/^  \[ "\$ROLE" != deploy \] || w=.*$/  :/' nr_else_deploy
mut_run hooks/launch-item.sh "FR-007 an implement row on the commit it started from" nr_mut launch-item.sh 's/else h="\$(git -C "\$w" rev-parse HEAD 2>\/dev\/null)"; fi ;;/else h="${VH0:-}"; fi ;;/' nr_moved
mut_run hooks/launch-item.sh "FR-007 no head on the row" nr_mut launch-item.sh 's/{head: \$head, /{/' nr_moved
[ "$x_fail" -eq 0 ] && ok "a later run of the same head clears a check, in either order; a silent one, another head or a green suite taken as a report does not; orchestrate.tests counts when it ended, pass or fail, not after the time limit, a failed start or a signal; each row has its own head (not-run-checks/FR-007..FR-009, SC-002)"

# --- US4: the prompts --------------------------------------------------------------------------------------------------------------
# not-run-checks/FR-001 not-run-checks/FR-002 not-run-checks/FR-012
head_ "not-run checks: the build and verify prompts ask for the list, and the verifier is told what is missing (not-run-checks FR-001, FR-002, FR-012)"
x_fail=0
NR_TOLD="What the ledger holds on the checks so far"
nr_asks() { # <label> <file> — the sentence and the schema's field, once each
  { [ "$(grep -oF -- "$NR_RULE" "$2" | wc -l | tr -d ' ')" = 1 ] && [ "$(grep -oF -- "$NR_SCHEMA" <<<"$(sed 's/"not_run": /"not_run":/' "$2")" | wc -l | tr -d ' ')" = 1 ]; } || nr_red "$1: the prompt has the rule and the schema has not_run, once each (not-run-checks/FR-001 not-run-checks/FR-002) — $(head -c 300 "$nr_t/err")"
}
nr_build_prompts() { # the four implement prompts meet at one line: planned, routed, merge forward, rework
  local b s; nr_entry implement; nr_sl implement HEF-1 --dry-run; nr_asks "routed" "$nr_t/out"
  mkdir -p "$nr_wt/.specify/specs/x"; : > "$nr_wt/.specify/specs/x/tasks.md"; nr_entry implement '.spec_dir = ".specify/specs/x"'; nr_sl implement HEF-1 --dry-run; rm -rf "$nr_wt/.specify"
  grep -qF 'was planned by a separate session' "$nr_t/out" || nr_red "fixture: the planned prompt"; nr_asks "planned" "$nr_t/out"
  for b in forward rework; do printf 'brief\n' > "$nr_ld/HEF-1.$b-1.md"; done; s="$(sha256sum < "$nr_ld/HEF-1.forward-1.md" | cut -c1-64)"
  b='{n: 1, pr_url: "https://github.com/acme/app/pull/9", head_sha: "'"$nr_h"'", head_branch: "worktree-HEF-1", base: "main", verdict: "behind", sha256: "'"$s"'", at: "2026-12-30T00:00:00Z", by: null, consumed: false, asked: [], ruling: []}'
  nr_entry implement ".forwards = [$b]"; nr_sl implement HEF-1 --dry-run; grep -qF 'This is a MERGE FORWARD' "$nr_t/out" || nr_red "fixture: the merge-forward prompt — $(head -c 300 "$nr_t/err")"; nr_asks "merge forward" "$nr_t/out"
  nr_entry implement ".reworks = [$b] | .pr = {url: \"https://github.com/acme/app/pull/9\", number: 9} | .prs = [.pr]"; nr_sl implement HEF-1 --dry-run; grep -qF 'Rework board item' "$nr_t/out" || nr_red "fixture: the rework prompt — $(head -c 300 "$nr_t/err")"; nr_asks "rework" "$nr_t/out"
  rm -f "$nr_ld/HEF-1.forward-1.md" "$nr_ld/HEF-1.rework-1.md"
}
nr_verify_prompt() {
  nr_entry verify; nr_sl verify HEF-1 --dry-run; nr_asks "verify" "$nr_t/out"
  ! grep -qF "$NR_TOLD" "$nr_t/out" || nr_red "nothing missing: the brief has no such sentence (not-run-checks/FR-012)"
}
nr_verify_told() {
  nr_entry verify ".runs = [$(nr_row "$nr_h" true "tests reported" "lint refused")]"; nr_sl verify HEF-1 --dry-run
  grep -qF "$NR_TOLD: not run $NR_ON: tests (reported), lint (refused). Run yourself, where you can" "$nr_t/out" || nr_red "the verifier is told which checks are missing (not-run-checks/FR-012) — $(head -c 300 "$nr_t/err")"
  ! grep -qF 'before you start.' "$nr_t/out" || nr_red "no test command: the brief promises none (not-run-checks/FR-012)"
  nr_cfg '.orchestrate.tests = "true"'; nr_sl verify HEF-1 --dry-run; nr_cfg
  grep -qF 'test command on this head before you start.' "$nr_t/out" || nr_red "with a test command, the brief says that the launcher runs it (not-run-checks/FR-012)"
}
nr_lane_prompts() { # a lane gets both, and no promise that the launcher runs the suite
  nr_entry implement; nr_lane implement "$(nr_ask '[]')"; nr_asks "implement --prepare" "$nr_t/prompt.md"
  nr_entry verify ".runs = [$(nr_row "$nr_h" true "tests reported")]"; NR_CFG='.orchestrate.tests = "true"' nr_lane verify "$(nr_pass '[]')"; nr_asks "verify --prepare" "$nr_t/prompt.md"
  { grep -qF "$NR_TOLD" "$nr_t/prompt.md" && ! grep -qF 'before you start.' "$nr_t/prompt.md"; } || nr_red "a lane's verify brief names the missing check, and promises no suite (not-run-checks/FR-012)"
}
nr_others_prompts() {
  local r; for r in plan deploy; do nr_entry "$r"; nr_sl "$r" HEF-1 --dry-run
    { [ "$NR_RC" = 0 ] && ! grep -qF 'not_run' "$nr_t/out"; } || nr_red "$r: neither the rule nor the field (not-run-checks/FR-001) — rc $NR_RC"; done
}
nr_not_skipped() { # what a build reported never skips the board's own command
  rm -f "$nr_t/ran.marker"; nr_suite "touch $nr_t/ran.marker"; [ -e "$nr_t/ran.marker" ] || nr_red "orchestrate.tests runs after a build that reported tests (not-run-checks/FR-012)"
}
nr_build_prompts; nr_verify_prompt; nr_verify_told; nr_lane_prompts; nr_others_prompts; nr_not_skipped
mut_run hooks/session-launch.sh "FR-002 the build prompts without the rule" nr_mut session-launch.sh '/HEF-71 FR-002: the four build prompts/s/ PROMPT="\$PROMPT\$(checks_rule)"//' nr_build_prompts
mut_run hooks/session-launch.sh "FR-002 only a plain build has the rule" nr_mut session-launch.sh '/HEF-71 FR-002: the four build prompts/s/ PROMPT="\$PROMPT\$(checks_rule)"/ [ -n "$FWP$RWP" ] || PROMPT="$PROMPT$(checks_rule)"/' nr_build_prompts
mut_run hooks/session-launch.sh "FR-001 the build schema without the field" nr_mut session-launch.sh '/"required":\["summary","route","outcome"\]/s/,'"'"'"\$NOT_RUN_SCHEMA"'"'"'//' nr_build_prompts
mut_run hooks/session-launch.sh "FR-001 the verify schema without the field" nr_mut session-launch.sh '/"required":\["summary","verdicts"\]/s/,'"'"'"\$NOT_RUN_SCHEMA"'"'"'//' nr_verify_prompt
mut_run hooks/session-launch.sh "FR-002 the verify prompt without the rule" nr_mut session-launch.sh '/^    RB="\$(verify_ruling_block)"/s/ PROMPT="\$PROMPT\$(checks_rule)"//' nr_verify_prompt
mut_run hooks/launch-item.sh "FR-012 the verifier not told" nr_mut launch-item.sh 's/^  printf .\\nWhat the ledger holds/  return 0; &/' nr_verify_told
mut_run hooks/launch-item.sh "FR-012 the sentence with nothing missing" nr_mut launch-item.sh 's/<<<"\$E")" \&\& \[ -n "\$n" \] || return 0$/<<<"$E")" || return 0/' nr_verify_prompt
mut_run hooks/launch-item.sh "FR-012 a suite promised that no command runs" nr_mut launch-item.sh 's/^  \[ -z "\$TESTS_CMD" \] || \[ "\$MODE" != run \] || printf/  printf/' nr_verify_told
mut_run hooks/launch-item.sh "FR-012 a suite promised to a lane" nr_mut launch-item.sh 's/^  \[ -z "\$TESTS_CMD" \] || \[ "\$MODE" != run \] || printf/  [ -z "$TESTS_CMD" ] || printf/' nr_lane_prompts
mut_run hooks/session-launch-tests.sh "FR-012 the suite skipped on a build's report" nr_mut session-launch-tests.sh 's/^  \[ -n "\$TESTS_CMD" \] || return 0$/  [ -n "$TESTS_CMD" ] \&\& ! grep -qF "not run on head" <<<"$E" || return 0/' nr_not_skipped
[ "$x_fail" -eq 0 ] && ok "the planned, routed, merge-forward and rework prompts, the verify prompt and a lane's --prepare ask for not_run and their schema takes it, plan's and deploy's do not; the verifier is told what is missing, and orchestrate.tests runs whatever a build reported (not-run-checks/FR-001, FR-002, FR-012)"

# --- FR-016: the filter fails --------------------------------------------------------------------------------------------------------
# not-run-checks/FR-016
head_ "not-run checks: when the checks cannot be worked out, the run is recorded without them and one line says so (not-run-checks FR-016)"
x_fail=0
NR_LOST="session-launch: the checks of this run could not be worked out; its row holds none"
nr_break() { # → NR_PLUGIN: the current plugin folder, with a program jq refuses
  local src; src="$(nr_hooks)"; nr_plugin "$nr_t/broken" "$src"; rm -f "$nr_t/broken/hooks/launch-item.sh"
  sed "s/^RUN_CHECKS_JQ='/&no such program /" "$src/launch-item.sh" > "$nr_t/broken/hooks/launch-item.sh"; NR_PLUGIN="$nr_t/broken"
}
nr_lost() { # <label> <exit code> <file> [a text that must stand before the line]
  [ "$NR_RC" = "$2" ] || nr_red "$1: the exit code is $2, as with a filter that works (not-run-checks/FR-016) — got $NR_RC"
  [ "$(grep -cxF -- "$NR_LOST" "$3")" = 1 ] || nr_red "$1: the fixed line is printed once (not-run-checks/FR-016) — got $(head -c 400 "$3")"
  [ -z "${4:-}" ] || grep -qF -- "$4" <<<"$(head -1 "$3")" || nr_red "$1: the first line still names the cause (not-run-checks/FR-016) — got $(head -c 400 "$3")"
  nr_is "$1: the run is recorded without the fields, the claim freed (not-run-checks/FR-016)" '.owner == null and (.runs | length) == 1 and (.runs[0] | has("head") or has("not_run") or has("denied") or has("checks_reported") | not)'
}
nr_lost_run() { local NR_PLUGIN="${NR_PLUGIN:-}"; nr_break; nr_entry implement; nr_run implement "$NR_T1" "$NR_TWO"; nr_lost "a good run" 0 "$nr_t/err"; }
nr_lost_crash() { local NR_PLUGIN="${NR_PLUGIN:-}"; nr_break; nr_entry implement; nr_result null "$NR_TWO"; nr_sl implement HEF-1; nr_lost "a crash" 1 "$nr_t/err" "no structured_output"; }
nr_lost_stop() { # the stop trap
  local NR_PLUGIN="${NR_PLUGIN:-}" p i=0; nr_break; rm -f "$nr_t/hanging"; : > "$nr_t/hang"; nr_entry implement
  (cd "$nr_w" && exec env -u CLAUDE_CODE_SESSION_ID -u HEFESTO_LAUNCHER -u HEFESTO_WORKER PATH="$nr_t/bin:$PATH" CLAUDE_CONFIG_DIR="$nr_t/cfg" HEFESTO_GH_BIN="$nr_t/bin/gh" \
    bash "$(nr_hooks)/session-launch.sh" implement HEF-1) </dev/null >/dev/null 2>"$nr_t/err" & p=$!
  until [ -e "$nr_t/hanging" ] || [ "$i" -ge 300 ]; do sleep 0.1; i=$((i + 1)); done
  kill -TERM "$p" 2>/dev/null; NR_RC=0; wait "$p" 2>/dev/null || NR_RC=$?; rm -f "$nr_t/hang"; nr_lost "a stopped run" 143 "$nr_t/err"
}
nr_lost_finish() { local NR_PLUGIN="${NR_PLUGIN:-}"; nr_break; nr_entry implement; nr_lane implement "$(nr_ask "$NR_T1")"; nr_lost "--finish" 0 "$nr_t/err"; }
nr_lost_finish_dies() { # the transcription ends the script: an outcome of "failed"
  local NR_PLUGIN="${NR_PLUGIN:-}"; nr_break; nr_entry implement; nr_lane implement '{"summary":"s","route":"fix","outcome":"failed","not_run":[]}'; nr_lost "--finish that dies" 1 "$nr_t/err" "reported outcome 'failed'"
}
nr_lost_never() { # a filter that works says nothing, whatever the caller's variable
  nr_entry implement; nr_result "$(nr_ask "$NR_T1")"; (export CHECKS_LOST=1; nr_sl implement HEF-1); ! grep -qF -- "$NR_LOST" "$nr_t/err" || nr_red "a filter that works prints no such line (not-run-checks/FR-016)"
}
nr_lost_run; nr_lost_crash; nr_lost_stop; nr_lost_finish; nr_lost_finish_dies; nr_lost_never
mut_run hooks/launch-item.sh "FR-016 the failure not noticed" nr_mut launch-item.sh 's/ \[ -n "\$ck" \] || CHECKS_LOST=1;//' nr_lost_run
mut_run hooks/session-launch.sh "FR-016 a background run says nothing" nr_mut session-launch.sh 's/ checks_lost_note; worker_env_log. EXIT/ worker_env_log'"'"' EXIT/' nr_lost_stop
mut_run hooks/launch-item.sh "FR-016 the line printed before the cause" nr_mut launch-item.sh 's/|| CHECKS_LOST=1;/|| { CHECKS_LOST=1; checks_lost_note; CHECKS_LOST=""; };/' nr_lost_crash
mut_run hooks/session-launch.sh "FR-016 --finish says nothing" nr_mut session-launch.sh 's/ trap checks_lost_note EXIT   # HEF-71 FR-016: a trap/ :   # a trap/' nr_lost_finish
mut_run hooks/session-launch.sh "FR-016 --finish says it only at its end" nr_mut session-launch.sh 's/ trap checks_lost_note EXIT   # HEF-71 FR-016: a trap/ :   # a trap/; s/^  rm -f "\$PF" "\$LDF\/\$ID\.prompt\.md"$/&; checks_lost_note/' nr_lost_finish_dies
mut_run hooks/launch-item.sh "FR-016 the caller's CHECKS_LOST believed" nr_mut launch-item.sh 's/^CHECKS_LOST="" /: /' nr_lost_never
[ "$x_fail" -eq 0 ] && ok "a filter that fails, on a good run, a crash, a stop, --finish and a --finish that dies: the run recorded without the fields, the claim freed, the same exit code, one fixed line after the cause (not-run-checks/FR-016)"

# --- FR-014: runs --json ----------------------------------------------------------------------------------------------------------------
# not-run-checks/FR-014
head_ "not-run checks: ledger.sh runs --json shows the head, the checks with their reasons and the refused calls (not-run-checks FR-014)"
x_fail=0
nr_runs() {
  local o; nr_entry implement '.runs = [{role: "plan", session_name: "p", exit: 0, usd: 0, at: "2026-12-01T00:00:00Z"}]'; nr_run implement "$NR_T1" "$(nr_calls pytest 'git push')"; o="$(nr_l runs HEF-1 --json)"
  jq -e --arg h "$nr_h" '.runs[1] | .head == $h and .not_run == [{check: "tests", source: "refused", reason: "refused by the sandbox"}] and (.denied | sort_by(.checks)) == [{tool: "Bash", checks: null, count: 1}, {tool: "Bash", checks: ["tests"], count: 1}] and .denied_total == null' <<<"$o" >/dev/null 2>&1 \
    || nr_red "a new row's four fields (not-run-checks/FR-014) — got $(jq -c '.runs[1]' <<<"$o" 2>&1 | head -c 500)"
  jq -e '.runs[0] | [has("head", "not_run", "denied", "denied_total")] == [true, true, true, true] and [.head, .not_run, .denied, .denied_total] == [null, null, null, null]' <<<"$o" >/dev/null 2>&1 || nr_red "an old row's are null (not-run-checks/FR-014) — got $(jq -c '.runs[0]' <<<"$o" 2>&1)"
}
nr_runs_total() { nr_many; [ "$(nr_l runs HEF-1 --json | jq -c '.runs[0] | [(.denied | length), .denied_total]' 2>&1)" = '[20,49]' ] || nr_red "the total of the refused calls (not-run-checks/FR-014)"; }
nr_runs; nr_runs_total
mut_run hooks/ledger-reads-live.sh "FR-014 no head" nr_mut ledger-reads-live.sh 's/, head: (\.head | text),/, head: null,/' nr_runs
mut_run hooks/ledger-reads-live.sh "FR-014 no reason" nr_mut ledger-reads-live.sh 's/, reason: (\.reason | text)//' nr_runs
mut_run hooks/ledger-reads-live.sh "FR-014 no refused calls" nr_mut ledger-reads-live.sh 's/denied: (\.denied | listed/denied: (null | listed/' nr_runs
mut_run hooks/ledger-reads-live.sh "FR-014 no total" nr_mut ledger-reads-live.sh 's/denied_total: ((\.denied_total | numbers) \/\/ null)/denied_total: null/' nr_runs_total
[ "$x_fail" -eq 0 ] && ok "runs --json: head, not_run with its reasons, denied and denied_total, each null on a row that has none (not-run-checks/FR-014)"

# --- FR-011, FR-015: the documents and the command ----------------------------------------------------------------------------------------
# not-run-checks/FR-011 not-run-checks/FR-015
head_ "not-run checks: the documents and the orchestrator's command name the field and the sentence (not-run-checks FR-011, FR-015)"
x_fail=0
nr_doc_has() { grep -qF -- "$2" <<<"$(tr '\n' ' ' < "${NR_DOCS:-$REPO}/$1" | tr -s ' ')" || nr_red "$1 must say: $2 (not-run-checks/FR-015)"; }   # <file> <text>
nr_docs() {
  local f; for f in docs/install.md docs/hooks.md commands/hef.orchestrate.md CHANGELOG.md; do nr_doc_has "$f" 'not run on head'; done
  for f in docs/install.md docs/hooks.md CHANGELOG.md; do nr_doc_has "$f" '`not_run`'; nr_doc_has "$f" '`permission_denials`'; done
  nr_doc_has docs/install.md "the worker's word"; nr_doc_has docs/hooks.md '`--checks <json>`'; nr_doc_has docs/hooks.md '`denied_total`'
}
nr_command() { # the form a person answers, and the brief
  nr_doc_has commands/hef.orchestrate.md 'its `checks_note`, word for word, when `ledger.sh show <id>` prints one'
  nr_doc_has commands/hef.orchestrate.md '"no run recorded on this head"'
  nr_doc_has commands/hef.orchestrate.md 'merge PR #63 on GitHub — not run on head 5f3c0a9b1c2d: tests (refused)'
}
nr_board_text() { nr_doc_has tasks/TODO.md 'and no word of the command'; ! grep -qF "command's first words" "${NR_DOCS:-$REPO}/tasks/TODO.md" || nr_red "the item's text no longer says that a command's first words are stored (not-run-checks/FR-015)"; }
nr_docs; nr_command
# the item leaves TODO.md when it is done: its sentence is checked while it is there
! grep -qF '## HEF-71' "$REPO/tasks/TODO.md" || nr_board_text
nr_doc_mut() { # <file> <text> <check> — a copy of the file without the lines that hold the text must turn the check red
  local d="$nr_t/docs" f red; rm -rf "$d"; mkdir -p "$d/docs" "$d/commands"
  for f in docs/install.md docs/hooks.md commands/hef.orchestrate.md CHANGELOG.md; do cp "$REPO/$f" "$d/$f"; done
  grep -vF -- "$2" "$REPO/$1" > "$d/$1"; ! cmp -s "$REPO/$1" "$d/$1" || { mut_not_applied "no line of $1 holds: $2"; return 0; }
  red="$(mut_close_here; x_fail=0; NR_DOCS="$d" "$3" >/dev/null 2>&1; echo "$x_fail")"; [ "$red" = 1 ] || bad "$3 stayed green without that line of $1"
}
mut_helper nr_doc_mut
mut_run commands/hef.orchestrate.md "FR-011 the merge form without the sentence" nr_doc_mut commands/hef.orchestrate.md 'its `checks_note`, word for word' nr_command
mut_run commands/hef.orchestrate.md "FR-011 the brief without the sentence" nr_doc_mut commands/hef.orchestrate.md 'not run on head 5f3c0a9b1c2d' nr_command
mut_run docs/hooks.md "FR-015 --checks not documented" nr_doc_mut docs/hooks.md '`--checks <json>`' nr_docs
mut_run docs/install.md "FR-015 the field not explained" nr_doc_mut docs/install.md '`permission_denials`' nr_docs
[ "$x_fail" -eq 0 ] && ok "docs/install.md, docs/hooks.md, hef.orchestrate.md and CHANGELOG.md name the field, its two sources and the sentence; the merge form and the brief show it word for word (not-run-checks/FR-011, FR-015)"
