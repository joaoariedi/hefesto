# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs and sed scripts are single-quoted on purpose
#
# board-pause (HEF-72) smoke checks, part 30: a board-wide pause holds every new claim and launch, lets running work
# finish, says so wherever work is handed out, and is lifted by `resume` or by its end time. Who may set it, the
# damaged record and forged lines are in tests/smoke-pause-security.sh. Every check reads exit codes, the ledger's files
# or whether FakeClaude or FakeGh was started, never a text a model wrote (constitution 3).
#
# SOURCED by tests/smoke.sh, before tests/smoke-pause-security.sh, which uses this fixture and removes it.

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] || ! declare -F ok bad head_ sld >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-pause.sh: source it from tests/smoke.sh (needs REPO, SMOKE_HOME as HOME, ok, bad, head_, sld)"
  else echo "tests/smoke-pause.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

# --- the fixture: a clone-shaped repository with a tasks board; PB-1 has a worktree and a branch merged into dev, PB-2 a dead
# claim, PB-3 nothing yet; FakeClaude and FakeGh log each start; the grants of merge_by auto and of the orchestrator --------
pz_t="$(cd "$(mktemp -d)" && pwd -P)"; pz_w="$pz_t/w"; pz_wt="$pz_w/.claude/worktrees/PB-1"
pz_g() { git -C "$1" -c user.email=t@t -c user.name=t "${@:2}"; }
mkdir -p "$pz_t/bin" "$pz_t/cfg" "$pz_w/tasks" "$pz_w/.claude"
cat > "$pz_t/bin/claude" <<EOF
#!/bin/bash
n=""; p=""; for a in "\$@"; do [ "\$p" = --name ] && n="\$a"; p="\$a"; done
printf '%s\n' "\$n" >> "$pz_t/claude.log"
[ ! -f "$pz_t/during.sh" ] || bash "$pz_t/during.sh"
printf '{"type":"result","session_id":"pz","total_cost_usd":0,"structured_output":%s}\n' "\$(cat "$pz_t/def.\${n%%-*}")"
EOF
cat > "$pz_t/bin/gh" <<EOF
#!/bin/bash
echo "\$*" >> "$pz_t/gh.log"
exit 1
EOF
chmod +x "$pz_t"/bin/*
printf '{"summary":"built","route":"fix","outcome":"pr","pr_url":"https://github.com/acme/app/pull/9","blocked_on":null,"spec_dir":null}' > "$pz_t/def.impl"
printf '{"summary":"ok","verdicts":[{"gate":"review","verdict":"PASS"},{"gate":"quality","verdict":"PASS"},{"gate":"scan","verdict":"PASS"}]}' > "$pz_t/def.verify"
printf '{"summary":"a question","outcome":"blocked","blocked_on":"human:clarify","spec_dir":null}' > "$pz_t/def.plan"
printf '# TODO\n' > "$pz_w/tasks/TODO.md"
for pz_i in 1 2 3; do printf '\n## PB-%s — item %s\nbody\n' "$pz_i" "$pz_i" >> "$pz_w/tasks/TODO.md"; done
for pz_c in DOING DONE BACKLOG; do printf '# %s\n' "$pz_c" > "$pz_w/tasks/$pz_c.md"; done
printf '%s\n' '{"name":"app","source":"tasks-repo","root":"tasks","branches":{"integration":"dev","environments":["dev","main"]},"orchestrate":{"merge_by":"auto","merge":{"checks":["true"]},"lane_mode":"interactive"}}' > "$pz_w/.claude/project-status.json"
( git init -q --bare -b main "$pz_t/origin.git" && git init -q -b main "$pz_w" && pz_g "$pz_w" commit -q --allow-empty -m init \
  && printf '.claude/\ntasks/\n' >> "$pz_w/.git/info/exclude" && git -C "$pz_w" remote add origin https://github.com/acme/app.git \
  && git -C "$pz_w" config "url.$pz_t/origin.git.insteadOf" https://github.com/acme/app.git && git -C "$pz_w" branch dev \
  && git -C "$pz_w" worktree add -q -b worktree-PB-1 "$pz_wt" dev && pz_g "$pz_wt" commit -q --allow-empty -m work \
  && git -C "$pz_w" checkout -q dev && pz_g "$pz_w" merge -q --no-ff -m "Merge PB-1" worktree-PB-1 \
  && git -C "$pz_w" push -q origin main dev ) >/dev/null 2>&1 || bad "pause fixture: the repository could not be made"
pz_ld="$(sld "$pz_w")"; mkdir -p "$pz_ld"; pz_f="$pz_ld/pause/state.json"

pz_red() { bad "$1"; x_fail=1; }
pz_env() { env -u CLAUDE_CODE_SESSION_ID -u HEFESTO_LAUNCHER -u HEFESTO_WORKER PATH="$pz_t/bin:$PATH" CLAUDE_CONFIG_DIR="$pz_t/cfg" HEFESTO_GH_BIN="$pz_t/bin/gh" "$@"; }
pz_in() { (cd "${PZ_AT:-$pz_w}" && pz_env "$@"); }                                       # a command as a terminal in the project runs it
pz_l() { pz_in bash "${PZ_HK:-$REPO/hooks}/ledger.sh" "$@"; }                             # the ledger under test
pz_ll() { pz_in env HEFESTO_LAUNCHER=1 bash "${PZ_HK:-$REPO/hooks}/ledger.sh" "$@"; }     # … as the launcher calls it
pz_r() { pz_in bash "$REPO/hooks/ledger.sh" "$@"; }                                       # the real one, to set a case up
pz_sl() { PZ_RC=0; : > "$pz_t/claude.log"; : > "$pz_t/gh.log"; pz_in bash "${PZ_HK:-$REPO/hooks}/session-launch.sh" "$@" </dev/null >"$pz_t/out" 2>"$pz_t/err" || PZ_RC=$?; }
pz_sum() { cksum 2>/dev/null < "$1" || echo absent; }
pz_put() { # <id> <role> [jq filter] → the entry as that role's launch expects it
  local p=implement wt=null; case "$2" in plan) p=queued ;; verify) p=verify ;; deploy) p="pr" ;; esac
  [ "$1" != PB-1 ] || wt="\"$pz_wt\""
  jq -n --arg id "$1" --arg p "$p" --argjson wt "$wt" '{id: $id, item_kind: "feature", phase: $p, owner: null, route: "fix", blocked_on: null, attempts: 0, runs: [], verdicts: [], events: [], prs: [], pr: null,
      worktree: $wt, branch: (if $wt == null then null else "worktree-\($id)" end), spec_dir: null, budget: {usd_cap: null, usd_spent: 0}, source: {kind: "tasks-repo", ref: "tasks/TODO.md#\($id)", url: null, body_sha256: null},
      created: "2026-12-01T00:00:00Z", updated: "2026-12-01T00:00:00Z"} | if $p == "verify" or $p == "pr" then .pr = {url: "https://github.com/acme/app/pull/9", number: 9} | .prs = [.pr] else . end' \
    | jq "${3:-.}" > "$pz_ld/$1.json"
}
pz_clean() { rm -f "$pz_ld"/*.json "$pz_ld"/*.lease "$pz_ld"/*.prepare "$pz_ld"/*.prompt.md "$pz_t/during.sh"; chmod u+rwx "$pz_ld/pause" 2>/dev/null; rm -rf "$pz_ld/pause" "$pz_ld/driver.lock" "$pz_ld/.claim.lock"; }
pz_say() { printf '%s' "$1" > "$pz_t/reason.md"; }
pz_hold() { pz_say "${1:-the 1.2 release cut}"; pz_r pause --reason-file "$pz_t/reason.md" --reviewed-by-human --by Ana >/dev/null 2>&1 || pz_red "fixture: the board could not be paused"; }   # [reason]
pz_lift() { pz_r resume --reviewed-by-human --by Ana >/dev/null 2>&1 || pz_red "fixture: the pause could not be lifted"; }
pz_grant() { # [hooks folder] → the person's standing grant of that folder's preview
  local h="${1:-$REPO/hooks}" s; s="$(pz_in bash "$h/ledger.sh" autonomy preview 2>/dev/null | sed -n 's/^sha256: //p')"
  pz_in bash "$h/ledger.sh" autonomy grant --sha "${s:0:12}" --reviewed-by-human --by Ana >/dev/null 2>&1 || pz_red "fixture: the autonomy grant could not be given"
}
pz_mirror() { # <plugin folder> <source hooks folder> <hook file> <sed script> → the plugin folder, that one file changed; 1 when it is not
  local f; rm -rf "$1"; mkdir -p "$1/hooks" "$1/agents"; ln -s "$REPO/agents/code-reviewer.md" "$1/agents/code-reviewer.md"
  for f in "$2"/*; do ln -s "$f" "$1/hooks/$(basename "$f")"; done
  # executable: the launcher runs "$LEDGER" itself, so a mode-644 copy would fail every case whatever the change
  rm -f "$1/hooks/$3"; sed "$4" "$2/$3" > "$1/hooks/$3"; chmod +x "$1/hooks/$3"; ! cmp -s "$2/$3" "$1/hooks/$3"
}
pz_mut() { # <hook file> <sed script> <test fn> — the test fn must go red on a hooks folder with that one file changed
  local red; pz_mirror "$pz_t/mut" "$REPO/hooks" "$1" "$2" || { mut_not_applied "hooks/$1 is unchanged by: $2"; return 0; }
  red="$(mut_close_here; x_fail=0; PZ_HK="$pz_t/mut/hooks" "$3" >/dev/null 2>&1; echo "$x_fail")"
  [ "$red" = 1 ] || bad "$3 stayed green on the changed hooks/$1"
}
mut_helper pz_mut
x_fail=0; pz_grant
pz_s="$(pz_r merge-auto preview 2>/dev/null | sed -n 's/^sha256: //p')"; pz_r merge-auto grant --sha "${pz_s:0:12}" --reviewed-by-human --by Ana >/dev/null 2>&1 || pz_red "pause fixture: the merge grant could not be given"
[ "$(pz_r merge-by 2>/dev/null)" = auto ] || pz_red "pause fixture: merge_by must resolve to auto — got $(pz_r merge-by 2>&1 | head -c 300)"

# --- the record ------------------------------------------------------------------------------------------------------------
# board-pause/FR-001 board-pause/FR-004 board-pause/FR-005
head_ "pause: the record holds the reason, who, when and until when; a second pause replaces it, resume clears it, each logged (board-pause FR-001, FR-004, FR-005)"
x_fail=0
pz_record() {
  local o rc s
  pz_clean; pz_say 'the 1.2 release cut'
  o="$(pz_l pause --reason-file "$pz_t/reason.md" --by orchestrator 2>&1)"; rc=$?
  { [ "$rc" = 0 ] && grep -qxE 'paused: the 1\.2 release cut \(by orchestrator, since [0-9]{4}-[0-9-]+T[0-9:]+Z\)' <<<"$o"; } || pz_red "pause says what it recorded (board-pause/FR-001) — rc $rc: $o"
  jq -e '(.pause | .reason == "the 1.2 release cut" and .until == null and .by == "orchestrator" and .decider == "orchestrator" and .autonomy_class == "hold" and (.at | fromdateiso8601 > 0))
      and (.log | length == 1 and (.[0] | .event == "paused" and .reason == "the 1.2 release cut" and .by == "orchestrator" and .decider == "orchestrator" and (.at | length) > 0))' "$pz_f" >/dev/null 2>&1 \
    || pz_red "the record holds reason, decider, time and a log row (board-pause/FR-001 board-pause/FR-005) — $(head -c 500 "$pz_f" 2>&1)"
  pz_say 'an upgrade'; o="$(pz_l pause --until 2099-01-01T10:00Z --reason-file "$pz_t/reason.md" --reviewed-by-human --by Ana --decision-kind 3 2>&1)"; rc=$?
  { [ "$rc" = 0 ] && grep -qE '^paused: an upgrade \(by Ana, since .*, until 2099-01-01T10:00:00Z\)$' <<<"$o"; } || pz_red "the person's pause with an end time (board-pause/FR-001) — rc $rc: $o"
  jq -e '(.pause | .reason == "an upgrade" and .until == "2099-01-01T10:00:00Z" and .by == "Ana" and .decider == "person") and ([.log[].event] == ["paused", "paused"])' "$pz_f" >/dev/null 2>&1 \
    || pz_red "a second pause replaces the first and both are in the log (board-pause/FR-001 board-pause/FR-005) — $(head -c 600 "$pz_f" 2>&1)"
  o="$(pz_l resume --by orchestrator 2>&1)"; rc=$?
  { [ "$rc" = 0 ] && grep -qF 'resumed by orchestrator — was paused: an upgrade (by Ana' <<<"$o"; } || pz_red "resume names what it lifted (board-pause/FR-004) — rc $rc: $o"
  jq -e '.pause == null and ([.log[].event] == ["paused", "paused", "resumed"]) and (.log[2] | .by == "orchestrator" and .decider == "orchestrator" and (.at | length) > 0)' "$pz_f" >/dev/null 2>&1 \
    || pz_red "resume clears the pause and logs who and when (board-pause/FR-004 board-pause/FR-005) — $(head -c 600 "$pz_f" 2>&1)"
  s="$(pz_sum "$pz_f")"; o="$(pz_l resume --by orchestrator 2>&1)"; rc=$?
  { [ "$rc" = 0 ] && [ "$o" = "not paused — nothing to clear" ] && [ "$(pz_sum "$pz_f")" = "$s" ]; } || pz_red "resume with no pause says so, writes nothing, exits 0 (board-pause/FR-004) — rc $rc: $o"
  pz_clean; o="$(pz_l resume --by orchestrator 2>&1)"; rc=$?
  { [ "$rc" = 0 ] && [ ! -e "$pz_f" ]; } || pz_red "resume with no record at all writes none (board-pause/FR-004) — rc $rc: $o"
}
pz_record
mut_run hooks/ledger-priority.sh "board-pause FR-005 the log row dropped" pz_mut ledger-priority.sh 's/| \.log += \[{event: \$ev} + \$what + \$who\]/| ./' pz_record
mut_run hooks/ledger-priority.sh "board-pause FR-004 resume writes with no pause set" pz_mut ledger-priority.sh 's/^    3) echo "not paused/    3) pause_write resumed; echo "not paused/' pz_record
mut_run hooks/ledger-priority.sh "board-pause FR-004 resume leaves the pause" pz_mut ledger-priority.sh 's/then \$what + \$who else null end/then $what + $who else .pause end/' pz_record
[ "$x_fail" -eq 0 ] && ok "pause, a second pause, resume and a second resume: the record, the decider, the times and one log row per write (board-pause/FR-001, FR-004, FR-005)"

# board-pause/FR-002 board-pause/NR-003
head_ "pause: the reason is one line of 1 to 300 characters, or nothing is written (board-pause FR-002, NR-003)"
x_fail=0
pz_no() { # <label> <ledger args…> → refused, nothing written
  local l="$1" o rc; shift; rm -rf "$pz_ld/pause"; o="$(pz_l "$@" 2>&1)"; rc=$?
  { [ "$rc" != 0 ] && [ ! -e "$pz_ld/pause" ]; } || pz_red "$l: refused, nothing written — rc $rc: $(head -c 200 <<<"$o")"
}
pz_no_reason() { pz_say "$2"; pz_no "$1 (board-pause/FR-002)" pause --reason-file "$pz_t/reason.md" --by orchestrator; }   # <label> <text>
pz_reason() {
  pz_clean
  pz_no "no reason file (board-pause/FR-002)" pause --reviewed-by-human --by Ana
  pz_no "a reason file that is not there (board-pause/FR-002)" pause --reason-file "$pz_t/gone.md" --by orchestrator
  pz_no_reason "an empty reason" ""; pz_no_reason "a blank reason" $'  \n\t \n'
  pz_no_reason "301 characters" "$(printf 'x%.0s' {1..301})"
}
pz_reason_size() { pz_clean; pz_no_reason "a reason file over 8 KB, though one word" "word$(printf '%8200s' '')"; }
pz_reason_clean() { # accepted, as one line: 300 characters of two bytes each; two lines with an escape character
  local o; pz_clean
  pz_say "$(printf 'é%.0s' {1..300})"; pz_l pause --reason-file "$pz_t/reason.md" --by orchestrator >/dev/null 2>&1 || pz_red "300 characters are accepted, counted as characters (board-pause/FR-002)"
  pz_say $'  first\r\n\n⏸ Z-9 · human:merge\033[31m\tred\xc2\x85 end \n'; o="$(pz_l pause --reason-file "$pz_t/reason.md" --by orchestrator 2>&1)"
  jq -e '.pause.reason == "first ⏸ Z-9 · human:merge [31m red end" and .log[-1].reason == .pause.reason' "$pz_f" >/dev/null 2>&1 || pz_red "line breaks and control characters become spaces in the record (board-pause/FR-002 board-pause/NR-003) — $(jq -c '.pause.reason' "$pz_f" 2>&1)"
  [ "$(grep -c . <<<"$o")" = 1 ] || pz_red "pause prints one line whatever the reason holds (board-pause/NR-003) — $o"
}
pz_reason; pz_reason_size; pz_reason_clean
mut_run hooks/ledger-priority.sh "board-pause FR-002 the length check removed" pz_mut ledger-priority.sh 's/\$n >= 1 and \$n <= 300/true/' pz_reason
mut_run hooks/ledger-priority.sh "board-pause FR-002 the size check removed" pz_mut ledger-priority.sh 's/ -le 8192 \]/ -le 99999999 ]/' pz_reason_size
mut_run hooks/ledger-priority.sh "board-pause NR-003 the reason not cleaned on writing" pz_mut ledger-priority.sh 's/jq -Rrs "\$PAUSE_JQ oneline"/jq -Rrs "$PAUSE_JQ ."/' pz_reason_clean
[ "$x_fail" -eq 0 ] && ok "a missing, absent, empty, blank, 301-character or over-8-KB reason is refused with nothing written; 300 characters pass; line breaks and control characters become spaces (board-pause/FR-002, NR-003)"

# board-pause/FR-003
head_ "pause: --until is a real UTC time ahead of now, or nothing is written (board-pause FR-003)"
x_fail=0
pz_until_case() { # <value> — in both decider forms
  pz_say why
  pz_no "--until '$1' (orchestrator, board-pause/FR-003)" pause --reason-file "$pz_t/reason.md" --until "$1" --by orchestrator
  pz_no "--until '$1' (person, board-pause/FR-003)" pause --reviewed-by-human --by Ana --until "$1" --reason-file "$pz_t/reason.md"
}
pz_until_form() { local v; pz_clean; for v in tomorrow 2099-01-01 '2099-01-01 10:00Z' 2099-01-01T10:00 2099-01-01T10:00+02:00 2099-13-01T10:00Z $'2099-01-01T10:00Z\nx'; do pz_until_case "$v"; done; }
pz_until_kept() { # both forms are kept, each with its seconds
  local v; for v in 2099-01-01T10:00Z=2099-01-01T10:00:00Z 2099-01-01T10:00:07Z=2099-01-01T10:00:07Z; do
    pz_clean; pz_say why; pz_l pause --reason-file "$pz_t/reason.md" --until "${v%%=*}" --by orchestrator >/dev/null 2>&1
    [ "$(jq -r .pause.until "$pz_f" 2>/dev/null)" = "${v#*=}" ] || pz_red "--until ${v%%=*} is kept as ${v#*=} (board-pause/FR-003) — $(head -c 300 "$pz_f" 2>&1)"
  done
}
pz_until_real() { pz_clean; pz_until_case 2099-02-31T10:00Z; }
pz_until_ahead() { pz_clean; pz_until_case 2020-01-01T00:00Z; pz_until_case "$(jq -nr 'now | todate')"; }
pz_until_empty() { # an empty value, and the flag last with none: the sign of a failed $(…), never "no end time"
  pz_clean; pz_until_case ""
  pz_no "--until last with no value (orchestrator, board-pause/FR-003)" pause --reason-file "$pz_t/reason.md" --by orchestrator --until
  pz_no "--until last with no value (person, board-pause/FR-003)" pause --reason-file "$pz_t/reason.md" --reviewed-by-human --by Ana --until
}
pz_until_kept; pz_until_form; pz_until_real; pz_until_ahead; pz_until_empty
mut_run hooks/ledger-priority.sh "board-pause FR-003 a time with seconds refused" pz_mut ledger-priority.sh 's/^\(  \[\[ "\$u" =~ .* \]\] && u="\${u%Z}:00Z"\)$/\1 || u=""/' pz_until_kept
mut_run hooks/ledger-priority.sh "board-pause FR-003 a date read but not compared" pz_mut ledger-priority.sh 's/(\$u | fromdateiso8601 | todate) == \$u/$u | fromdateiso8601 | . != null/' pz_until_real
mut_run hooks/ledger-priority.sh "board-pause FR-003 a time that has passed accepted" pz_mut ledger-priority.sh 's/(\$u | fromdateiso8601) > now/true/' pz_until_ahead
mut_run hooks/ledger-priority.sh "board-pause FR-003 an empty value read as not given" pz_mut ledger-priority.sh 's/--until) timed=1; until="\${2:-}"/--until) until="${2:-}"; [ -z "$until" ] || timed=1/' pz_until_empty
[ "$x_fail" -eq 0 ] && ok "--until: a malformed text, 31 February, a past time, now, an empty value and a missing one are refused in both decider forms, nothing written (board-pause/FR-003)"

# --- claim -------------------------------------------------------------------------------------------------------------------
# board-pause/FR-006 board-pause/FR-007 board-pause/NR-004
head_ "pause: claim refuses every role with exit 75 and writes nothing, the release of dead claims included (board-pause FR-006, FR-007, NR-004)"
x_fail=0
pz_dead() { # PB-2: a claim whose launcher died, its lease long over — the next claim releases it
  pz_put PB-2 implement '.owner = {session_name: "impl-PB-2", role: "implement", started: "2026-01-01T00:00:00Z", pid: 999999}'
  : > "$pz_ld/PB-2.lease"; touch -t 202601010000 "$pz_ld/PB-2.lease"
}
pz_claim() {
  local r m o rc s1 s2
  pz_clean; pz_dead; pz_hold
  for r in plan implement verify deploy; do for m in "--pid $$" "--mode interactive"; do
    pz_put PB-1 "$r"; s1="$(pz_sum "$pz_ld/PB-1.json")"; s2="$(pz_sum "$pz_ld/PB-2.json")"
    # shellcheck disable=SC2086  # an option and its value, two words on purpose
    o="$(pz_ll claim PB-1 --session s --role "$r" $m 2>&1)"; rc=$?
    { [ "$rc" = 75 ] && grep -qE '^ledger claim PB-1: paused: the 1\.2 release cut \(by Ana, since [^)]*\) — nothing claimed$' <<<"$o"; } || pz_red "claim --role $r $m under a pause exits 75 with the reason (board-pause/FR-006) — rc $rc: $o"
    [ "$(pz_sum "$pz_ld/PB-1.json")" = "$s1" ] || pz_red "claim --role $r $m leaves the entry byte-identical: no attempt, no block (board-pause/FR-006 board-pause/NR-004)"
    [ "$(pz_sum "$pz_ld/PB-2.json")" = "$s2" ] || pz_red "claim --role $r $m releases no other entry's dead claim (board-pause/FR-006)"
  done; done
  pz_lift; pz_put PB-1 plan; pz_ll claim PB-1 --session s --role plan --pid $$ >/dev/null 2>&1 || pz_red "after resume the same claim passes (board-pause/FR-004)"
  jq -e '.owner == null' "$pz_ld/PB-2.json" >/dev/null 2>&1 || pz_red "control: without a pause that claim releases the dead one"
}
pz_lock() { # pause waits for claim's lock, so no claim that passed the check can still be writing when pause returns
  local o rc; pz_clean; mkdir "$pz_ld/.claim.lock"; pz_say why
  o="$(pz_l pause --reason-file "$pz_t/reason.md" --by orchestrator 2>&1)"; rc=$?
  { [ "$rc" = 1 ] && [ ! -e "$pz_f" ]; } || pz_red "pause while the claim lock is held is refused, nothing written (board-pause/FR-007) — rc $rc: $o"
  rmdir "$pz_ld/.claim.lock" 2>/dev/null; pz_l pause --reason-file "$pz_t/reason.md" --by orchestrator >/dev/null 2>&1; [ ! -e "$pz_ld/.claim.lock" ] || pz_red "pause frees the lock (board-pause/FR-007)"
  pz_put PB-1 implement; pz_ll claim PB-1 --session s --role implement >/dev/null 2>&1; [ ! -e "$pz_ld/.claim.lock" ] || pz_red "a refused claim frees the lock (board-pause/FR-007)"
}
pz_order() { # a claim that waits for the lock while the pause is written sees it: claim asks under the lock, never before it
  local p i=0 rc s; pz_clean; pz_put PB-1 implement; s="$(pz_sum "$pz_ld/PB-1.json")"; pz_hold; mv "$pz_f" "$pz_t/later.json"
  # FakeSleep: claim_lock sleeps only while the lock is held, so its first call says that the claim is waiting there
  mkdir -p "$pz_t/wait"; printf '#!/bin/bash\n: > "%s"\nexec %s "$@"\n' "$pz_t/waiting" "$(command -v sleep)" > "$pz_t/wait/sleep"; chmod +x "$pz_t/wait/sleep"
  rm -f "$pz_t/waiting"; mkdir "$pz_ld/.claim.lock"
  pz_in env PATH="$pz_t/wait:$PATH" HEFESTO_LAUNCHER=1 bash "${PZ_HK:-$REPO/hooks}/ledger.sh" claim PB-1 --session s --role implement --pid $$ >"$pz_t/o1" 2>&1 & p=$!
  until [ -e "$pz_t/waiting" ] || [ "$i" -ge 300 ]; do sleep 0.1; i=$((i + 1)); done
  [ -e "$pz_t/waiting" ] || pz_red "fixture: the claim never waited for the lock"
  mv "$pz_t/later.json" "$pz_f"; rmdir "$pz_ld/.claim.lock"; wait "$p"; rc=$?
  { [ "$rc" = 75 ] && [ "$(pz_sum "$pz_ld/PB-1.json")" = "$s" ]; } || pz_red "a claim that waited for the lock obeys a pause written meanwhile (board-pause/FR-007) — rc $rc: $(head -c 300 "$pz_t/o1")"
}
pz_lock_resume() { # resume takes it too: a claim and a resume at the same moment never both write
  local o rc s; pz_clean; pz_hold; s="$(pz_sum "$pz_f")"; mkdir "$pz_ld/.claim.lock"
  o="$(pz_l resume --by orchestrator 2>&1)"; rc=$?; rmdir "$pz_ld/.claim.lock" 2>/dev/null
  { [ "$rc" = 1 ] && [ "$(pz_sum "$pz_f")" = "$s" ]; } || pz_red "resume while the claim lock is held is refused, nothing written (board-pause/FR-007) — rc $rc: $o"
}
pz_claim; pz_lock; pz_lock_resume; pz_order
mut_run hooks/ledger-priority.sh "board-pause FR-007 resume without the claim lock" pz_mut ledger-priority.sh 's/^  claim_lock resume$/  :/' pz_lock_resume
mut_run hooks/ledger.sh "board-pause FR-007 claim asks before it has the lock" pz_mut ledger.sh 's/^    pause_refuse_claim "\$ID" .*$/    :/; s/^    claim_lock$/    pause_refuse_claim "$ID"; claim_lock/' pz_order
mut_run hooks/ledger.sh "board-pause FR-006 claim does not ask" pz_mut ledger.sh 's/^    pause_refuse_claim "\$ID" .*$/    :/' pz_claim
mut_run hooks/ledger.sh "board-pause FR-006 claim asks after the reaper" pz_mut ledger.sh 's/^    pause_refuse_claim "\$ID" .*$/    :/; s/^    reap_dead_owners$/    reap_dead_owners; pause_refuse_claim "$ID"/' pz_claim
mut_run hooks/ledger-priority.sh "board-pause FR-006 exit 1 instead of 75" pz_mut ledger-priority.sh '/ledger claim \$1: \$l/s/exit 75/exit 1/' pz_claim
mut_run hooks/ledger-priority.sh "board-pause FR-007 pause without the claim lock" pz_mut ledger-priority.sh 's/^  claim_lock pause .*$/  :/' pz_lock
[ "$x_fail" -eq 0 ] && ok "claim under a pause: 75 with the reason for the four roles, launched and interactive; the entry and a dead claim's entry byte-identical; pause takes claim's lock (board-pause/FR-006, FR-007, NR-004)"

# --- the launcher -------------------------------------------------------------------------------------------------------------
# board-pause/FR-008 board-pause/NR-004 board-pause/SC-001
head_ "pause: a launch and a --prepare of each role exit 75 before anything is written, merged or started (board-pause FR-008, SC-001)"
x_fail=0
PZ_MERGE='.blocked_on = {kind: "human:merge", since: "2026-12-30T00:00:00Z", question_path: null}'
pz_held() { # <label> <role> <id> [--prepare] — the last launch was refused as paused, and left nothing
  local m="$1 ($2 $3 ${4:-launch})"
  { [ "$PZ_RC" = 75 ] && grep -qE "^session-launch $2 $3: paused: the 1\.2 release cut \(.*\) — nothing claimed; it can start after ledger\.sh resume$" "$pz_t/err"; } || pz_red "$m: exit 75 naming the pause (board-pause/FR-008) — rc $PZ_RC: $(head -c 300 "$pz_t/err")"
  [ "$(pz_sum "$pz_ld/$3.json")" = "$PZ_S" ] || pz_red "$m: the entry is byte-identical (board-pause/FR-008 board-pause/NR-004) — $(jq -c '{phase, owner, blocked_on, attempts}' "$pz_ld/$3.json")"
  [ ! -s "$pz_t/claude.log" ] || pz_red "$m: no session is started (board-pause/FR-008)"
  [ ! -s "$pz_t/gh.log" ] || pz_red "$m: GitHub is never asked, so nothing is merged (board-pause/FR-008) — $(head -3 "$pz_t/gh.log")"
  [ ! -e "$pz_w/.claude/worktrees/PB-3" ] && [ ! -e "$pz_ld/$3.prompt.md" ] || pz_red "$m: no worktree and no prompt are made (board-pause/FR-008)"
}
pz_launch_one() { # <label> <role> <id> <jq filter> <mode words…>
  local l="$1" r="$2" i="$3"; pz_put "$i" "$r" "$4"; PZ_S="$(pz_sum "$pz_ld/$i.json")"; shift 4
  pz_sl "$r" "$i" "$@"; pz_held "$l" "$r" "$i" "${1:-}"
}
pz_launch_run() {
  pz_clean; pz_hold
  pz_launch_one "a new plan" plan PB-3 .; pz_launch_one "a new build" implement PB-3 '.phase = "tasks"'; pz_launch_one "a verify" verify PB-1 .
  pz_launch_one "a deploy whose branch is merged" deploy PB-1 "$PZ_MERGE"; pz_launch_one "a deploy under merge_by auto" deploy PB-1 .
}
pz_launch_prepare() {
  pz_clean; pz_hold
  pz_launch_one "a new plan" plan PB-3 . --prepare --lane pz-plan; pz_launch_one "a new build" implement PB-3 '.phase = "tasks"' --prepare --lane pz-build
  pz_launch_one "a verify" verify PB-1 . --prepare --lane pz-build; pz_launch_one "a deploy whose branch is merged" deploy PB-1 "$PZ_MERGE" --prepare --lane pz-deploy
}
pz_launch_control() { # with no pause the two deploy launches do record the merge and do ask GitHub: the cases above mean something
  pz_clean; pz_put PB-1 deploy "$PZ_MERGE"; pz_sl deploy PB-1; jq -e '.phase == "merged"' "$pz_ld/PB-1.json" >/dev/null 2>&1 || pz_red "control: without a pause a deploy launch records the merge — $(head -c 300 "$pz_t/err")"
  git -C "$pz_w" worktree list | grep -qF "$pz_wt" || git -C "$pz_w" worktree add -q "$pz_wt" worktree-PB-1 >/dev/null 2>&1   # that pass removes the worktree
  pz_put PB-1 deploy; pz_sl deploy PB-1; [ -s "$pz_t/gh.log" ] || pz_red "control: without a pause a deploy launch under merge_by auto asks GitHub — $(head -c 300 "$pz_t/err")"
  pz_hold; pz_put PB-1 implement; pz_sl implement PB-1 --dry-run; { [ "$PZ_RC" = 0 ] && grep -qF -- '--name impl-PB-1' "$pz_t/out"; } || pz_red "--dry-run starts nothing, so a pause does not stop it (board-pause/FR-008) — rc $PZ_RC: $(head -c 300 "$pz_t/err")"
}
pz_launch_run; pz_launch_prepare; pz_launch_control
mut_run hooks/session-launch.sh "board-pause FR-008 the gate not called" pz_mut session-launch.sh 's/^launch_pause_gate; E=/E=/' pz_launch_run
mut_run hooks/launch-item.sh "board-pause FR-008 the gate skips --prepare" pz_mut launch-item.sh 's/^  \[ "\$MODE" != finish \] && \[ "\$DRY" = 0 \]/  [ "$MODE" = run ] \&\& [ "$DRY" = 0 ]/' pz_launch_prepare
mut_run hooks/launch-item.sh "board-pause FR-008 the gate stops a dry run" pz_mut launch-item.sh 's/^  \[ "\$MODE" != finish \] && \[ "\$DRY" = 0 \]/  [ "$MODE" != finish ]/' pz_launch_control
# claim's own 75, for a pause that lands after the gate: the gate is taken out of the folder under test, whatever else is changed there
pz_race_folder() { pz_mirror "$pz_t/race" "${PZ_HK:-$REPO/hooks}" launch-item.sh 's/^launch_pause_gate() {$/launch_pause_gate() { return 0/' || pz_red "fixture: the gate could not be taken out"; }
pz_race_one() { # <mode words…> — implement PB-1
  pz_clean; pz_race_folder; pz_put PB-1 implement; PZ_S="$(pz_sum "$pz_ld/PB-1.json")"; pz_hold; PZ_HK="$pz_t/race/hooks" pz_sl implement PB-1 "$@"
  { [ "$PZ_RC" = 75 ] && grep -qF 'ledger claim PB-1: paused: the 1.2 release cut' "$pz_t/err" && [ ! -s "$pz_t/claude.log" ] && [ "$(pz_sum "$pz_ld/PB-1.json")" = "$PZ_S" ]; } \
    || pz_red "claim's exit 75 is passed on as 75, nothing started (implement ${1:-launch}, board-pause/FR-008) — rc $PZ_RC: $(head -c 300 "$pz_t/err")"
}
pz_race_run() { pz_race_one; }
pz_race_prepare() { pz_race_one --prepare --lane pz-build; }
pz_race_run; pz_race_prepare
mut_run hooks/session-launch.sh "board-pause FR-008 claim's 75 lost by a launch" pz_mut session-launch.sh '/^CLERR=/s/\[ "\$CLRC" != 75 \] || exit 75; //' pz_race_run
mut_run hooks/session-launch.sh "board-pause FR-008 claim's 75 lost by --prepare" pz_mut session-launch.sh '/--mode interactive/s/\[ "\$CLRC" != 75 \] || exit 75; //' pz_race_prepare
[ "$x_fail" -eq 0 ] && ok "a launch and a --prepare of plan, implement, verify and deploy under a pause: exit 75, the entry byte-identical, no session, no merge recorded or asked for, no worktree; claim's own 75 is passed on; --dry-run works (board-pause/FR-008, NR-004, SC-001)"

# board-pause/FR-009 board-pause/NR-002 board-pause/SC-001
head_ "pause: a run already claimed finishes and is recorded (board-pause FR-009, NR-002)"
x_fail=0
pz_running() { # the board is paused in the middle of a build
  pz_clean; pz_put PB-1 implement; pz_say 'the 1.2 release cut'
  printf 'cd "%s" && env -u HEFESTO_WORKER -u CLAUDE_CODE_SESSION_ID CLAUDE_CONFIG_DIR="%s" bash "%s/hooks/ledger.sh" pause --reason-file "%s" --reviewed-by-human --by Ana >/dev/null 2>&1\n' "$pz_w" "$pz_t/cfg" "$REPO" "$pz_t/reason.md" > "$pz_t/during.sh"
  pz_sl implement PB-1; rm -f "$pz_t/during.sh"
  pz_r paused >/dev/null 2>&1 || pz_red "fixture: the build did not pause the board"
  { [ "$PZ_RC" = 0 ] && jq -e '.phase == "verify" and .owner == null and .blocked_on == null and .attempts == 1 and (.runs | length) == 1 and .runs[0].exit == 0' "$pz_ld/PB-1.json" >/dev/null 2>&1; } \
    || pz_red "the build's run is recorded and the item is at verify, no attempt lost (board-pause/FR-009 board-pause/NR-002) — rc $PZ_RC: $(jq -c '{phase, owner, blocked_on, attempts, runs}' "$pz_ld/PB-1.json" | head -c 400) $(head -c 300 "$pz_t/err")"
}
pz_finish() { # a lane that prepared before the pause finishes under it
  pz_clean; pz_put PB-1 implement; pz_sl implement PB-1 --prepare --lane pz-build; [ "$PZ_RC" = 0 ] || pz_red "fixture: --prepare failed — $(head -c 300 "$pz_t/err")"
  pz_hold; pz_sl implement PB-1 --finish --lane pz-build --outcome-file "$pz_t/def.impl"
  { [ "$PZ_RC" = 0 ] && jq -e '.phase == "verify" and .owner == null and .blocked_on == null and (.runs | length) == 1 and .runs[0].note == "in-lane"' "$pz_ld/PB-1.json" >/dev/null 2>&1; } \
    || pz_red "a lane's --finish under a pause records its run (board-pause/FR-009 board-pause/NR-002) — rc $PZ_RC: $(head -c 300 "$pz_t/err")"
}
pz_running; pz_finish
mut_run hooks/launch-item.sh "board-pause FR-009 the gate stops --finish" pz_mut launch-item.sh 's/^  \[ "\$MODE" != finish \] && \[ "\$DRY" = 0 \]/  [ "$DRY" = 0 ]/' pz_finish
[ "$x_fail" -eq 0 ] && ok "a build that finishes under a pause set in its middle, and a lane's --finish under a pause: the run recorded, the item at verify, no block, no attempt lost (board-pause/FR-009, NR-002, SC-001)"

# --- the end of a pause --------------------------------------------------------------------------------------------------------
# board-pause/FR-004 board-pause/FR-010 board-pause/SC-002
head_ "pause: after resume, or once its end time has passed, everything is as with no pause (board-pause FR-004, FR-010, SC-002)"
x_fail=0
pz_after_resume() {
  pz_clean; pz_put PB-1 implement; pz_hold; pz_sl implement PB-1; [ "$PZ_RC" = 75 ] || pz_red "control: held before resume — rc $PZ_RC"
  pz_l resume --by orchestrator >/dev/null 2>&1; pz_sl implement PB-1
  { [ "$PZ_RC" = 0 ] && grep -qx 'impl-PB-1' "$pz_t/claude.log"; } || pz_red "after resume the same launch runs (board-pause/FR-004) — rc $PZ_RC: $(head -c 300 "$pz_t/err")"
}
pz_expired() { # an end time that has passed, written into the file: pause itself refuses one
  local o rc
  pz_clean; pz_put PB-1 implement; pz_hold; jq '.pause.until = "2026-01-01T00:00:00Z"' "$pz_f" > "$pz_t/p.tmp" && mv "$pz_t/p.tmp" "$pz_f"
  o="$(pz_l paused 2>&1)"; rc=$?; { [ "$rc" = 3 ] && [ -z "$o" ]; } || pz_red "paused: a pause that is over is none (board-pause/FR-010) — rc $rc: $o"
  o="$(pz_l next --stage build 2>&1)"; rc=$?; { [ "$rc" = 0 ] && [ "$o" = PB-1 ]; } || pz_red "next says nothing of a pause that is over (board-pause/FR-010) — rc $rc: $o"
  o="$(pz_l resume --by orchestrator 2>&1)"; [ "$o" = "not paused — nothing to clear" ] || pz_red "resume of a pause that is over clears nothing (board-pause/FR-010) — $o"
  o="$(pz_ll claim PB-1 --session s --role implement --pid $$ 2>&1)" || pz_red "claim passes once the pause is over (board-pause/FR-010) — $o"
  pz_put PB-1 implement; pz_sl implement PB-1; { [ "$PZ_RC" = 0 ] && grep -qx 'impl-PB-1' "$pz_t/claude.log"; } || pz_red "a launch runs once the pause is over (board-pause/FR-010) — rc $PZ_RC: $(head -c 300 "$pz_t/err")"
}
pz_after_resume; pz_expired
mut_run hooks/ledger-priority.sh "board-pause FR-010 the end time ignored" pz_mut ledger-priority.sh 's/elif \.until != null and (\.until | when) <= now then "none" else line end/else line end/' pz_expired
[ "$x_fail" -eq 0 ] && ok "after resume the held launch runs; a pause whose end time has passed holds nothing in claim, paused, next, resume and a launch (board-pause/FR-004, FR-010, SC-002)"

# --- who says so ------------------------------------------------------------------------------------------------------------------
# board-pause/FR-011
head_ "pause: paused prints one line and exits 0, or nothing and exits 3 (board-pause FR-011)"
x_fail=0
pz_paused() {
  local o rc n="$pz_t/new" d; pz_clean
  o="$(pz_l paused 2>&1)"; rc=$?; { [ "$rc" = 3 ] && [ -z "$o" ]; } || pz_red "paused with no record: nothing, exit 3 (board-pause/FR-011) — rc $rc: $o"
  pz_hold; o="$(pz_l paused 2>/dev/null)"; rc=$?
  { [ "$rc" = 0 ] && [ "$(grep -c '' <<<"$o")" = 1 ] && grep -qE '^paused: the 1\.2 release cut \(by Ana, since [0-9T:Z-]+\)$' <<<"$o"; } || pz_red "paused under a pause: its one line, exit 0 (board-pause/FR-011) — rc $rc: $o"
  pz_lift; o="$(pz_l paused 2>&1)"; rc=$?; { [ "$rc" = 3 ] && [ -z "$o" ]; } || pz_red "paused after resume: nothing, exit 3 (board-pause/FR-011) — rc $rc: $o"
  pz_l paused now >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || pz_red "paused takes no argument: exit 2 (board-pause/FR-011) — rc $rc"
  rm -rf "$n"; git init -q -b main "$n" && pz_g "$n" commit -q --allow-empty -m init; mkdir -p "$n/.claude"; cp "$pz_w/.claude/project-status.json" "$n/.claude/"
  d="$(PZ_AT="$n" pz_r dir)"; rm -rf "${d:?}"; o="$(PZ_AT="$n" pz_l paused 2>&1)"; rc=$?
  { [ "$rc" = 3 ] && [ -z "$o" ] && [ -n "$d" ] && [ ! -e "$d" ]; } || pz_red "paused on a board with no ledger yet: exit 3, and it makes none (board-pause/FR-011) — rc $rc: $o"
}
pz_paused
mut_run hooks/ledger-priority.sh "board-pause FR-011 exit 0 without a pause" pz_mut ledger-priority.sh 's/^  \[ "\$l" != none \] || return 3$/  [ "$l" != none ] || return 0/' pz_paused
mut_run hooks/ledger.sh "board-pause FR-011 paused makes the ledger folder" pz_mut ledger.sh 's/|runs|watch|paused|next|/|runs|watch|next|/' pz_paused
[ "$x_fail" -eq 0 ] && ok "paused: the line and exit 0 under a pause, nothing and exit 3 without one, no ledger folder made (board-pause/FR-011)"

# board-pause/FR-012
head_ "pause: next and list answer as before and say on stderr that the board is paused (board-pause FR-012)"
x_fail=0
pz_kb="$pz_t/kb"; mkdir -p "$pz_kb/.claude" "$pz_kb/tasks" "$pz_t/app/.claude"   # an external board feeding one repository
printf '%s\n' '{"name":"kb","source":"tasks-repo","root":"tasks","repos":{"app":"../app"}}' > "$pz_kb/.claude/project-status.json"; printf '{"board":"../kb"}\n' > "$pz_t/app/.claude/project-status.json"
for pz_c in "$pz_kb" "$pz_t/app"; do git init -q -b main "$pz_c" && pz_g "$pz_c" commit -q --allow-empty -m init; done
pz_kd="$(sld "$pz_kb")"; mkdir -p "$pz_kd"; pz_put PB-1 implement '.repo = "app"'; mv "$pz_ld/PB-1.json" "$pz_kd/PB-1.json"
pz_notice_one() { # <label> <folder> <ledger args…> → the same answer and exit code with and without a pause, and the line on stderr only with one
  local l="$1" at="$2" r0 r1; shift 2
  PZ_AT="$at" pz_r resume --reviewed-by-human --by Ana >/dev/null 2>&1
  PZ_AT="$at" pz_l "$@" >"$pz_t/n0" 2>"$pz_t/e0"; r0=$?; pz_say 'the 1.2 release cut'
  PZ_AT="$at" pz_r pause --reason-file "$pz_t/reason.md" --reviewed-by-human --by Ana >/dev/null 2>&1; PZ_AT="$at" pz_l "$@" >"$pz_t/n1" 2>"$pz_t/e1"; r1=$?
  { [ "$r0" = "$r1" ] && cmp -s "$pz_t/n0" "$pz_t/n1"; } || pz_red "$l: the same standard output and exit code (board-pause/FR-012) — $r0/$r1: $(head -c 200 "$pz_t/n1")"
  { [ "$(grep -c '^paused: the 1\.2 release cut (by Ana, since .*)$' "$pz_t/e1")" = 1 ] && ! grep -q '^paused:' "$pz_t/e0"; } || pz_red "$l: the line once on stderr under a pause, and only then (board-pause/FR-012) — $(head -c 200 "$pz_t/e1")"
}
pz_notice_next() {
  pz_clean; pz_put PB-1 implement; pz_put PB-3 implement '.phase = "tasks"'
  pz_notice_one "next" "$pz_w" next --stage build; pz_notice_one "next --all" "$pz_w" next --stage build --all
  pz_notice_one "next with nothing to hand out" "$pz_w" next --stage plan; pz_notice_one "next on an external board" "$pz_kb" next --stage build
}
pz_notice_list() { pz_clean; pz_notice_one "list with no entry" "$pz_w" list; pz_put PB-1 implement; pz_notice_one "list" "$pz_w" list; pz_notice_one "list --undecided-app" "$pz_w" list --undecided-app; }
pz_notice_next; pz_notice_list
mut_run hooks/ledger.sh "board-pause FR-012 next says nothing" pz_mut ledger.sh 's/^    pause_note   # board-pause.*$/    :/' pz_notice_next
mut_run hooks/ledger.sh "board-pause FR-012 list says nothing" pz_mut ledger.sh 's/^    pause_note$/    :/' pz_notice_list
mut_run hooks/ledger-priority.sh "board-pause FR-012 the line on standard output" pz_mut ledger-priority.sh "/^pause_note()/,/^}/s/ >&2; fi/; fi/" pz_notice_next
[ "$x_fail" -eq 0 ] && ok "next (in-repo, --all, nothing to hand out, an external board) and list: standard output and exit code as with no pause, the line once on stderr (board-pause/FR-012)"

# --- the driver -------------------------------------------------------------------------------------------------------------------
# board-pause/FR-014 board-pause/NR-004 board-pause/SC-003
head_ "pause: the lane driver launches nothing, says so once, and waits while an item is held (board-pause FR-014, NR-004, SC-003)"
x_fail=0
pz_trace="$XDG_CACHE_HOME/hefesto/runs/$(printf '%s' "$pz_ld" | cksum | cut -d' ' -f1)/driver.trace"
pz_dbg() { : > "$pz_t/claude.log"; rm -f "$pz_trace"; (cd "$pz_w" && exec env -u CLAUDE_CODE_SESSION_ID -u HEFESTO_LAUNCHER -u HEFESTO_WORKER PATH="$pz_t/bin:$PATH" CLAUDE_CONFIG_DIR="$pz_t/cfg" HEFESTO_GH_BIN="$pz_t/bin/gh" \
  bash "${PZ_HK:-$REPO/hooks}/lane-driver.sh" run "$@") >"$pz_t/dout" 2>"$pz_t/derr" & PZ_PID=$!; }
pz_dwait() { # <tenths> → PZ_RC the driver's exit code, 124 when it had to be stopped
  local i=0; while kill -0 "$PZ_PID" 2>/dev/null && [ "$i" -lt "$1" ]; do sleep 0.1; i=$((i + 1)); done
  PZ_RC=124; if kill -0 "$PZ_PID" 2>/dev/null; then kill -TERM "$PZ_PID" 2>/dev/null; wait "$PZ_PID" 2>/dev/null; else wait "$PZ_PID"; PZ_RC=$?; fi
}
pz_till() { local i=0 n="$1"; shift; until "$@"; do [ "$i" -lt "$n" ] && kill -0 "$PZ_PID" 2>/dev/null || return 1; sleep 0.1; i=$((i + 1)); done; }   # <tenths> <test…>
pz_passes() { [ -f "$pz_trace" ] && [ "$(grep -c ' ledger\.sh paused$' "$pz_trace")" -ge "$1" ]; }
pz_why() { printf 'rc %s; out: %s; err: %s' "$PZ_RC" "$(head -c 400 "$pz_t/dout")" "$(head -c 300 "$pz_t/derr")"; }
pz_drv_once() {
  local r s
  for r in implement verify plan; do   # each of the driver's three candidates
    pz_clean; pz_put PB-1 "$r"; pz_hold; s="$(pz_sum "$pz_ld/PB-1.json")"; pz_dbg --once --interval 5; pz_dwait 600
    { [ "$PZ_RC" = 0 ] && [ "$(grep -c '^paused: the 1\.2 release cut (by Ana, since ' "$pz_t/dout")" = 1 ]; } || pz_red "--once under a pause ($r) prints the line and exits 0 (board-pause/FR-014) — $(pz_why)"
    ! grep -qE '^(launch|idle|✖|busy)' "$pz_t/dout" || pz_red "--once under a pause ($r): no launch, and a held item is not idle, busy or ✖ (board-pause/FR-014 board-pause/NR-004) — $(pz_why)"
    { [ ! -s "$pz_t/claude.log" ] && [ "$(pz_sum "$pz_ld/PB-1.json")" = "$s" ]; } || pz_red "--once under a pause ($r) starts nothing and writes nothing (board-pause/FR-014 board-pause/NR-004)"
  done
}
pz_drv_waits() { # two passes, then resume
  pz_clean; pz_put PB-1 implement; pz_hold; pz_dbg --interval 5
  pz_till 300 pz_passes 2 || pz_red "the driver goes on waiting while an item is held (board-pause/FR-014) — $(pz_why)"
  ! grep -q '^launch' "$pz_t/dout" || pz_red "over two passes nothing is launched (board-pause/FR-014) — $(pz_why)"
  pz_lift; pz_till 300 grep -qx 'launch implement PB-1' "$pz_t/dout" || pz_red "after resume the driver launches the held item (board-pause/FR-014) — $(pz_why)"
  # counted here, not above: a pass is in the trace before its line is on stdout
  [ "$(grep -c '^paused: ' "$pz_t/dout")" = 1 ] || pz_red "over two passes the line is printed once (board-pause/FR-014) — $(pz_why)"
  if [ "$x_fail" = 0 ]; then pz_dwait 900; else pz_dwait 5; fi
  { [ "$PZ_RC" = 0 ] && grep -qx 'impl-PB-1' "$pz_t/claude.log" && ! grep -q '^✖' "$pz_t/dout"; } || pz_red "the run goes to its end with no ✖ (board-pause/FR-014 board-pause/NR-004) — $(pz_why)"
  ! grep -q '^$' "$pz_t/dout" || pz_red "after resume no empty line stands for the pause (board-pause/FR-014) — $(pz_why)"
}
pz_drv_free() { # no pause and nothing to do: --once is idle, so "held" is said only of a held item
  pz_clean; pz_dbg --once --interval 5; pz_dwait 300
  { [ "$PZ_RC" = 0 ] && [ "$(cat "$pz_t/dout")" = idle ]; } || pz_red "--once with no pause and an empty board prints idle, and nothing else (board-pause/FR-014) — $(pz_why)"
}
pz_drv_text() { # another reason while the driver waits: a new text, so a new line
  pz_clean; pz_put PB-1 implement; pz_hold "the first reason"; pz_dbg --interval 5
  pz_till 300 grep -q '^paused: the first reason ' "$pz_t/dout" || pz_red "fixture: the driver did not print the first pause — $(pz_why)"
  pz_hold "the second reason"; pz_till 300 grep -q '^paused: the second reason ' "$pz_t/dout" || pz_red "a pause with another text is printed too (board-pause/FR-014) — $(pz_why)"
  [ "$(grep -c '^paused: ' "$pz_t/dout")" = 2 ] || pz_red "each pause text is printed once (board-pause/FR-014) — $(pz_why)"
  pz_dwait 1
}
pz_drv_empty() { # nothing it could launch: it stops and reports, as without a pause
  pz_clean; pz_put PB-1 plan '.phase = "plan" | .blocked_on = {kind: "human:clarify", since: "2026-12-30T00:00:00Z", question_path: null}'; pz_hold; pz_dbg --interval 5; pz_dwait 150
  { [ "$PZ_RC" = 0 ] && grep -q '^⏸ PB-1 · human:clarify' "$pz_t/dout"; } || pz_red "with nothing to launch the driver stops and reports (board-pause/FR-014) — $(pz_why)"
}
pz_drv_damaged() {
  pz_clean; pz_put PB-1 implement; mkdir -p "$pz_ld/pause"; : > "$pz_f"; pz_dbg --once --interval 5; pz_dwait 600
  { [ "$PZ_RC" = 1 ] && grep -qF "ledger: the pause record $pz_f is damaged" "$pz_t/derr" && grep -qF 'lane-driver: ledger.sh paused exited 1' "$pz_t/derr" && ! grep -q '^launch' "$pz_t/dout"; } \
    || pz_red "a pause that cannot be read stops the driver with exit 1 and the ledger's message (board-pause/FR-014 board-pause/NR-001) — $(pz_why)"
}
pz_drv_race() { # the pause lands between the driver's check and its launch: a ledger that answers the first `paused` with 3
  local src="${PZ_HK:-$REPO/hooks}"
  pz_mirror "$pz_t/late" "$src" ledger.sh '1,$d' || pz_red "fixture: no wrapper"; rm -f "$pz_t/asked"
  printf '#!/bin/bash\nif [ "$1" = paused ] && [ ! -e "%s" ]; then : > "%s"; exit 3; fi\nexec bash "%s/ledger.sh" "$@"\n' "$pz_t/asked" "$pz_t/asked" "$src" > "$pz_t/late/hooks/ledger.sh"
  pz_clean; pz_put PB-1 implement; pz_hold; PZ_HK="$pz_t/late/hooks" pz_dbg --once --interval 5; pz_dwait 600
  { [ "$PZ_RC" = 0 ] && grep -qx 'launch implement PB-1' "$pz_t/dout" && grep -qx 'busy PB-1 — retry in 5s' "$pz_t/dout" && ! grep -qE '^(✖|idle)' "$pz_t/dout" && [ ! -s "$pz_t/claude.log" ]; } \
    || pz_red "a pause that lands after the driver's check is a busy retry, never ✖ (board-pause/FR-014 board-pause/NR-004) — $(pz_why)"
}
pz_drv_chain() { # the pause lands while the build runs: the build ends and is recorded, its chained verify is held
  pz_clean; pz_put PB-1 implement; pz_say "held during a build"
  printf 'cd "%s" && env -u HEFESTO_WORKER -u CLAUDE_CODE_SESSION_ID CLAUDE_CONFIG_DIR="%s" bash "%s/hooks/ledger.sh" pause --reason-file "%s" --reviewed-by-human --by Ana >/dev/null 2>&1\n' "$pz_w" "$pz_t/cfg" "$REPO" "$pz_t/reason.md" > "$pz_t/during.sh"
  pz_dbg --once --interval 5; pz_dwait 900; rm -f "$pz_t/during.sh"
  { [ "$PZ_RC" = 0 ] && [ -e "$pz_f" ] && grep -qx 'launch implement PB-1' "$pz_t/dout" && [ "$(jq -r .phase "$pz_ld/PB-1.json")" = verify ]; } || pz_red "a build that is running when the pause lands ends as before (board-pause/FR-009 board-pause/FR-014) — $(pz_why)"
  [ "$(grep -c '^paused: held during a build (by Ana, since ' "$pz_t/dout")" = 1 ] || pz_red "--once says why the verify is held (board-pause/FR-014) — $(pz_why)"
  { ! grep -qE '^(launch verify|busy|✖|idle)' "$pz_t/dout" && [ "$(wc -l < "$pz_t/claude.log" | tr -d ' ')" = 1 ]; } || pz_red "its chained verify is not launched under the pause (board-pause/FR-014) — $(pz_why)"
}
pz_drv_chain_damaged() { # the record is damaged while the build runs: --once has no next pass to say it
  pz_clean; pz_put PB-1 implement
  printf 'mkdir -p "%s/pause"; : > "%s"\n' "$pz_ld" "$pz_f" > "$pz_t/during.sh"
  pz_dbg --once --interval 5; pz_dwait 900; rm -f "$pz_t/during.sh"
  { [ "$PZ_RC" = 1 ] && grep -qF 'lane-driver: ledger.sh paused exited 1' "$pz_t/derr" && ! grep -qE '^(launch verify|idle)' "$pz_t/dout"; } \
    || pz_red "a record damaged during a --once build ends it with exit 1 and the message (board-pause/FR-014 board-pause/NR-001) — $(pz_why)"
}
pz_drv_mixed() { # one item fails, another is held: not only ✖ remain
  pz_clean; pz_put PB-1 implement; pz_put PB-3 plan '.item_kind = "none"'; pz_say "held during a build"   # a launch of PB-3 dies before its claim
  printf 'cd "%s" && env -u HEFESTO_WORKER -u CLAUDE_CODE_SESSION_ID CLAUDE_CONFIG_DIR="%s" bash "%s/hooks/ledger.sh" pause --reason-file "%s" --reviewed-by-human --by Ana >/dev/null 2>&1\n' "$pz_w" "$pz_t/cfg" "$REPO" "$pz_t/reason.md" > "$pz_t/during.sh"
  pz_dbg --once --interval 5; pz_dwait 900; rm -f "$pz_t/during.sh"
  { grep -q '^✖ PB-3 ' "$pz_t/dout" && grep -q '^paused: held during a build' "$pz_t/dout"; } || pz_red "fixture: one item fails and one is held — $(pz_why)"
  [ "$PZ_RC" = 0 ] || pz_red "--once with a held item exits 0, a failed one beside it too (board-pause/FR-014) — $(pz_why)"
}
pz_drv_once; pz_drv_free; pz_drv_waits; pz_drv_text; pz_drv_empty; pz_drv_damaged; pz_drv_race; pz_drv_chain; pz_drv_chain_damaged; pz_drv_mixed
mut_run hooks/lane-driver.sh "board-pause FR-014 an empty line printed after resume" pz_mut lane-driver.sh 's/^  \[ -z "\$PAUSED" \] || \[ "\$PAUSED" = /  [ "$PAUSED" = /' pz_drv_waits
mut_run hooks/lane-driver.sh "board-pause FR-014 --once takes every item for held" pz_mut lane-driver.sh '/^  \[ -e "\$CHDIR\/held" \] || return 0$/d' pz_drv_free
mut_run hooks/lane-driver.sh "board-pause FR-014 only the first pause text printed" pz_mut lane-driver.sh 's/\[ "\$PAUSED" = "\$SAID" \]/[ -n "$SAID" ]/' pz_drv_text
mut_run hooks/lane-driver.sh "board-pause FR-014 --once drops a record damaged during a build" pz_mut lane-driver.sh 's/held_after || { echo "\$DRV_ERR" >&2; exit 1; }/held_after || true/' pz_drv_chain_damaged
mut_run hooks/lane-driver.sh "board-pause FR-014 a held item beside a failed one exits 1" pz_mut lane-driver.sh 's/ || \[ "\$HELD" = 1 \] || exit 1 / || exit 1 /' pz_drv_mixed
mut_run hooks/lane-driver.sh "board-pause FR-014 --once says idle for a held chained verify" pz_mut lane-driver.sh 's/ held_after || { echo "\$DRV_ERR" >&2; exit 1; };//' pz_drv_chain
mut_run hooks/lane-driver.sh "board-pause FR-014 the chained verify launched under a pause" pz_mut lane-driver.sh 's/^  drv_call "\$LEDGER" paused .*$/  :/' pz_drv_chain
mut_run hooks/lane-driver.sh "board-pause FR-014 the driver launches under a pause" pz_mut lane-driver.sh 's/^  \[ -z "\$PAUSED" \] || { HELD=1; return 0; }$/  :/' pz_drv_once
mut_run hooks/lane-driver.sh "board-pause FR-014 idle for a held item" pz_mut lane-driver.sh 's/ || \[ "\$HELD" = 1 \] || echo idle/ || echo idle/' pz_drv_once
mut_run hooks/lane-driver.sh "board-pause FR-014 the driver stops while an item is held" pz_mut lane-driver.sh 's/^should_stop() { \[ "\$HELD" = 0 \] && /should_stop() { /' pz_drv_waits
mut_run hooks/lane-driver.sh "board-pause FR-014 the line printed on every pass" pz_mut lane-driver.sh 's/ || \[ "\$PAUSED" = "\$SAID" \] || printf/ || printf/' pz_drv_waits
mut_run hooks/lane-driver.sh "board-pause FR-014 the driver never stops under a pause" pz_mut lane-driver.sh 's/^should_stop() { \[ "\$HELD" = 0 \]/should_stop() { [ -z "$PAUSED" ]/' pz_drv_empty
mut_run hooks/lane-driver.sh "board-pause NR-001 the driver reads a damaged record as none" pz_mut lane-driver.sh 's/^    3) PAUSED="" ;;$/    1|3) PAUSED="" ;;/' pz_drv_damaged
mut_run hooks/launch-item.sh "board-pause FR-014 the launcher's 75 as 1" pz_mut launch-item.sh '/^launch_pause_gate()/,/^}/s/exit 75/exit 1/' pz_drv_race
[ "$x_fail" -eq 0 ] && ok "the driver under a pause: --once launches nothing, exit 0, never idle or ✖ for a held item; it waits over two passes with the line printed once and launches after resume; with nothing to launch it stops; a damaged record stops it; a late pause is a busy retry; one that lands during a build holds its chained verify (board-pause/FR-014, NR-004, SC-003)"

# --- the commands and the documents --------------------------------------------------------------------------------------------------
# board-pause/FR-013 board-pause/FR-018
head_ "pause: the two commands and the documents say what a pause does (board-pause FR-013, FR-018)"
x_fail=0
pz_says() { grep -qF -- "$2" <<<"$(tr '\n' ' ' < "${PZ_DOCS:-$REPO}/$1" | tr -s ' ')" || pz_red "$1 must say: $2 (board-pause/$3)"; }   # <file> <text> <requirement>
PZ_FILES="commands/hef.orchestrate.md commands/hef.status.md docs/hooks.md docs/install.md docs/quickstart.md docs/quickstart.pt-BR.md CHANGELOG.md hooks/ledger.sh"
pz_doc_orch() {
  pz_says commands/hef.orchestrate.md 'ledger.sh paused`' FR-013
  pz_says commands/hef.orchestrate.md 'Paused → launch nothing, start no driver, ring no lane for new work' FR-013
  pz_says commands/hef.orchestrate.md 'opens with the `paused: …` line' FR-013
  pz_says commands/hef.orchestrate.md 'reports it as paused' FR-013
}
pz_doc_status() { pz_says commands/hef.status.md 'ledger.sh paused`' FR-013; pz_says commands/hef.status.md 'opens with the `paused: …` line' FR-013; }
pz_doc_hooks() { pz_says docs/hooks.md '`ledger.sh pause --reason-file <f> [--until <UTC time>]`' FR-018; pz_says docs/hooks.md '`delegable:hold`' FR-018; }
pz_doc_install() { pz_says docs/install.md '`pause` and `resume`' FR-018; pz_says docs/install.md 'signed before the board-wide pause' FR-018; }
pz_doc_quick() { pz_says docs/quickstart.md 'ledger.sh pause --reason-file' FR-018; pz_says docs/quickstart.md 'ledger.sh resume' FR-018; }
pz_doc_quick_pt() { pz_says docs/quickstart.pt-BR.md 'ledger.sh pause --reason-file' FR-018; pz_says docs/quickstart.pt-BR.md 'ledger.sh resume' FR-018; }
pz_doc_log() { pz_says CHANGELOG.md 'a board-wide pause' FR-018; }
pz_doc_usage() { grep -qE '^  pause --reason-file <f>' "${PZ_DOCS:-$REPO}/hooks/ledger.sh" && grep -qE '^  paused  ' "${PZ_DOCS:-$REPO}/hooks/ledger.sh" || pz_red "ledger.sh's usage lists pause, resume and paused (board-pause/FR-018)"; }
pz_doc_orch; pz_doc_status; pz_doc_hooks; pz_doc_install; pz_doc_quick; pz_doc_quick_pt; pz_doc_log; pz_doc_usage
pz_doc_mut() { # <file> <text on one line> <check> — a copy without the lines that hold the text must turn the check red
  local d="$pz_t/docs" f red; rm -rf "$d"; mkdir -p "$d/docs" "$d/commands" "$d/hooks"
  for f in $PZ_FILES; do cp "$REPO/$f" "$d/$f"; done
  grep -vF -- "$2" "$REPO/$1" > "$d/$1"; ! cmp -s "$REPO/$1" "$d/$1" || { mut_not_applied "no line of $1 holds: $2"; return 0; }
  red="$(mut_close_here; x_fail=0; PZ_DOCS="$d" "$3" >/dev/null 2>&1; echo "$x_fail")"; [ "$red" = 1 ] || bad "$3 stayed green without that line of $1"
}
mut_helper pz_doc_mut
mut_run commands/hef.orchestrate.md "board-pause FR-013 the pass without the pause rule" pz_doc_mut commands/hef.orchestrate.md 'Paused → launch nothing' pz_doc_orch
mut_run commands/hef.orchestrate.md "board-pause FR-013 the brief without the line" pz_doc_mut commands/hef.orchestrate.md 'opens with the `paused: …` line' pz_doc_orch
mut_run commands/hef.orchestrate.md "board-pause FR-013 a lane's exit 75 without the pause" pz_doc_mut commands/hef.orchestrate.md 'reports it as paused' pz_doc_orch
mut_run commands/hef.status.md "board-pause FR-013 the status brief without the line" pz_doc_mut commands/hef.status.md 'opens with the `paused: …` line' pz_doc_status
mut_run docs/hooks.md "board-pause FR-018 hooks.md without the pause" pz_doc_mut docs/hooks.md 'ledger.sh pause --reason-file' pz_doc_hooks
mut_run docs/install.md "board-pause FR-018 install.md without the pause" pz_doc_mut docs/install.md 'signed before the board-wide pause' pz_doc_install
mut_run docs/quickstart.md "board-pause FR-018 the quickstart without the pause" pz_doc_mut docs/quickstart.md 'ledger.sh pause --reason-file' pz_doc_quick
mut_run docs/quickstart.pt-BR.md "board-pause FR-018 the Portuguese quickstart without the pause" pz_doc_mut docs/quickstart.pt-BR.md 'ledger.sh pause --reason-file' pz_doc_quick_pt
mut_run CHANGELOG.md "board-pause FR-018 no changelog entry" pz_doc_mut CHANGELOG.md 'a board-wide pause' pz_doc_log
mut_run hooks/ledger.sh "board-pause FR-018 the usage without the pause" pz_doc_mut hooks/ledger.sh '  pause --reason-file <f>' pz_doc_usage
[ "$x_fail" -eq 0 ] && ok "hef.orchestrate.md, hef.status.md, hooks.md, install.md, both quickstarts, the changelog and ledger.sh's usage describe the pause (board-pause/FR-013, FR-018)"
