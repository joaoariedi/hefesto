# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs and sed scripts are single-quoted on purpose
# shellcheck disable=SC2154  # the pz_ names are smoke-pause.sh's
#
# board-pause (HEF-72) security checks, part 30s: only the orchestrator under the person's grant, or the person, sets or
# lifts a pause; a damaged record is never "no pause"; a hand-edited record forges no line. The permission rules setup
# writes for the person's form are in tests/smoke-signatures.sh, beside the rule matcher.
#
# SOURCED by tests/smoke.sh right after tests/smoke-pause.sh, whose fixture it uses and removes at its end.

if ! declare -F pz_l pz_ll pz_r pz_sl pz_put pz_hold pz_mut pz_mirror pz_grant >/dev/null || [ -z "${pz_t:-}" ] || [ -z "${pz_ld:-}" ]; then
  if declare -F bad >/dev/null; then bad "tests/smoke-pause-security.sh: source it from tests/smoke.sh after tests/smoke-pause.sh (needs its fixture)"
  else echo "tests/smoke-pause-security.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

# --- who may ---------------------------------------------------------------------------------------------------------------
# board-pause/FR-015 board-pause/FR-016 board-pause/SC-004
head_ "pause: a worker, a stage lane, a caller with no decider or two, and no matching grant are refused both commands (board-pause FR-015, FR-016, SC-004)"
x_fail=0
pz_st="$HOME/.cache/hefesto/approvals/$(basename "$pz_ld")"; pz_sess="$HOME/.cache/hefesto/sessions"; mkdir -p "$pz_sess"
for pz_i in plan build deploy orchestrator; do
  jq -nc --arg r "$pz_i" --arg x "$REPO/hooks/ledger.sh" '{title: "pz-\($r)", role: $r, name: "pz-\($r)", lanes: true, worker: false, excluded: [$x]}' > "$pz_sess/sid-pz-$pz_i-0001.json"
done
pz_as() { pz_in env "$1" bash "${PZ_HK:-$REPO/hooks}/ledger.sh" "${@:2}"; }   # <NAME=value> <ledger args…> — a worker or a lane's session
pz_denied() { # <label> <text the refusal names, or ""> <NAME=value> <ledger args…> → refused, the record byte-identical
  local l="$1" want="$2" s o rc; shift 2; s="$(pz_sum "$pz_f")"; o="$(pz_as "$@" 2>&1)"; rc=$?
  { [ "$rc" != 0 ] && [ "$(pz_sum "$pz_f")" = "$s" ]; } || pz_red "$l: refused, the record byte-identical (board-pause/FR-015 board-pause/FR-016) — rc $rc: $(head -c 200 <<<"$o")"
  [ -z "$want" ] || grep -qF -- "$want" <<<"$o" || pz_red "$l: the refusal names '$want' — $(head -c 300 <<<"$o")"
}
pz_both() { # <label> <text> <NAME=value> <decider words…> — pause and resume, over a pause that stands
  local l="$1" t="$2" e="$3"; shift 3; pz_say other
  pz_denied "pause, $l" "$t" "$e" pause --reason-file "$pz_t/reason.md" "$@"; pz_denied "resume, $l" "$t" "$e" resume "$@"
}
pz_who_caller() {
  local r; pz_clean; pz_hold
  pz_both "a launched worker as the orchestrator" worker HEFESTO_WORKER=1 --by orchestrator; pz_both "a launched worker as a person" worker HEFESTO_WORKER=1 --reviewed-by-human --by Ana
  for r in plan build deploy; do
    pz_both "the $r lane as the orchestrator" "orchestrator lane" "CLAUDE_CODE_SESSION_ID=sid-pz-$r-0001" --by orchestrator
    pz_both "the $r lane as a person" "orchestrator lane" "CLAUDE_CODE_SESSION_ID=sid-pz-$r-0001" --reviewed-by-human --by Ana
  done
  pz_as CLAUDE_CODE_SESSION_ID=sid-pz-orchestrator-0001 resume --by orchestrator >/dev/null 2>&1 || pz_red "the orchestrator's own lane may resume (board-pause/FR-016)"
}
pz_who_decider_of() { # <pause|resume> — one command's own gate call
  local c="$1"; pz_clean; pz_hold; pz_say other; set -- "$c"; [ "$c" = resume ] || set -- pause --reason-file "$pz_t/reason.md"
  pz_denied "$c with no decider" "name the decider" A=b "$@"
  pz_denied "$c with two deciders" "--by given twice" A=b "$@" --by orchestrator --by Ana
  pz_denied "$c by the orchestrator in the person's form" "not a person's name" A=b "$@" --reviewed-by-human --by orchestrator
  pz_denied "$c with a person's name and no form" "name the decider" A=b "$@" --by Ana
}
pz_who_pause() { pz_who_decider_of pause; }
pz_who_resume() { pz_who_decider_of resume; }
pz_who_grant() { # no grant, then one signed on a preview that did not name the two commands
  pz_clean; pz_hold; mv "$pz_st/autonomy.json" "$pz_t/grant.json"; pz_both "no autonomy grant" "no matching autonomy grant" A=b --by orchestrator
  pz_mirror "$pz_t/old" "$REPO/hooks" ledger-autonomy.sh 's/ hold: \$h,//' || pz_red "fixture: hold is not in the preview"
  pz_grant "$pz_t/old/hooks"; pz_both "a grant signed before the pause" "the policy changed since it was signed (hold)" A=b --by orchestrator
  mv "$pz_t/grant.json" "$pz_st/autonomy.json"
}
pz_who_caller; pz_who_pause; pz_who_resume; pz_who_grant
mut_run hooks/ledger-priority.sh "board-pause FR-015 pause without the decider gate" pz_mut ledger-priority.sh 's/^  decider_gate human:pause pause .*$/  :/' pz_who_pause
mut_run hooks/ledger-priority.sh "board-pause FR-015 resume without the decider gate" pz_mut ledger-priority.sh 's/^  decider_gate human:pause resume .*$/  :/' pz_who_resume
mut_run hooks/ledger-autonomy.sh "board-pause FR-015 the two commands left out of the grant's preview" pz_mut ledger-autonomy.sh 's/ hold: \$h,//' pz_who_grant
pz_guard() { # lane-guard.sh, the hook in front of the ledger's own gate
  local r c d
  for c in "pause --reason-file f --by orchestrator" "pause --reviewed-by-human --by Ana --reason-file f" "resume --by orchestrator" "resume --reviewed-by-human --by Ana"; do for r in plan build deploy orchestrator; do
    d="$(jq -nc --arg c "$REPO/hooks/ledger.sh $c" --arg s "sid-pz-$r-0001" --arg d "$pz_w" '{tool_name: "Bash", tool_input: {command: $c}, session_id: $s, cwd: $d}' \
      | bash "${PZ_HK:-$REPO/hooks}/lane-guard.sh" 2>/dev/null | jq -r '.hookSpecificOutput.permissionDecision // "none"' 2>/dev/null)"
    if [ "$r" = orchestrator ]; then [ "$d" != deny ] || pz_red "lane-guard lets the orchestrator's lane run '$c' (board-pause/FR-016)"
    else [ "$d" = deny ] || pz_red "lane-guard denies '$c' in the $r lane (board-pause/FR-016) — ${d:-none}"; fi
  done; done
}
pz_guard
mut_run hooks/lane-lib.sh "board-pause FR-016 pause and resume are no person's subcommands" pz_mut lane-lib.sh 's/|supersede|pause|resume|reopen|/|supersede|reopen|/' pz_guard
[ "$x_fail" -eq 0 ] && ok "pause and resume are refused, the record byte-identical, to a worker, each stage lane (by the ledger and by lane-guard.sh), no decider, two, a name with no form, no grant and a grant signed before them; the orchestrator's lane may (board-pause/FR-015, FR-016, SC-004)"

# board-pause/FR-015
head_ "pause: the classifier delegates the exact arguments and nothing else (board-pause FR-015)"
x_fail=0
pz_classify() {
  local want line o rc a
  while IFS='|' read -r want line; do
    read -r -a a <<<"$line"; o="$(pz_l autonomy classify "${a[@]}" 2>&1)"; rc=$?
    case "$want" in hold) { [ "$rc" = 0 ] && [ "$o" = delegable:hold ]; } ;; *) { [ "$rc" = 3 ] && [[ "$o" == "kind 4: unclassified"* ]]; } ;; esac || pz_red "classify '$line' is $want (board-pause/FR-015) — rc $rc: $o"
  done <<'EOF'
hold|resume --by orchestrator
hold|pause --reason-file f --by orchestrator
hold|pause --by orchestrator --reason-file f --until 2099-01-01T00:00Z
hold|pause --until 2099-01-01T00:00Z --reason-file f
kind 4|pause
kind 4|pause --until 2099-01-01T00:00Z
kind 4|pause --reason-file f --until
kind 4|pause --reason-file f extra
kind 4|pause --reason-file f --force now
kind 4|resume PB-1
kind 4|resume --reason-file f
EOF
}
pz_classify
mut_run hooks/ledger-autonomy.sh "board-pause FR-015 any argument delegated" pz_mut ledger-autonomy.sh 's/^    resume:0::|pause:2:--reason-file:|.*) au_line delegable:hold ;;$/    *) au_line delegable:hold ;;/' pz_classify
[ "$x_fail" -eq 0 ] && ok "classify: resume alone and pause with its reason, with or without an end time in either order, are delegable:hold; anything else is kind 4 (board-pause/FR-015)"

# --- the damaged record --------------------------------------------------------------------------------------------------------
# board-pause/NR-001 board-pause/FR-011
head_ "pause: a record that is damaged or cannot be read is an error everywhere, never no pause (board-pause NR-001)"
x_fail=0
PZ_OK='{"reason":"why","by":"Ana","at":"2026-12-31T10:00:00Z","until":null}'
pz_broken_calls() { # <label> → every command that decides on the record fails naming it; the record is byte-identical
  local l="$1" s0 s1 o rc c; s0="$(pz_sum "$pz_ld/PB-1.json")"; pz_say other
  for c in claim pause resume paused; do
    case "$c" in claim) o="$(pz_ll claim PB-1 --session s --role implement --pid $$ 2>&1)" ;; pause) o="$(pz_l pause --reason-file "$pz_t/reason.md" --by orchestrator 2>&1)" ;;
      resume) o="$(pz_l resume --by orchestrator 2>&1)" ;; paused) o="$(pz_l paused 2>&1)" ;; esac; rc=$?
    { [ "$rc" = 1 ] && grep -qF "the pause record $pz_f is damaged or cannot be read" <<<"$o"; } || pz_red "$l: $c fails naming the file (board-pause/NR-001) — rc $rc: $(head -c 300 <<<"$o")"
  done
  pz_sl implement PB-1; { [ "$PZ_RC" = 1 ] && grep -qF "$pz_f" "$pz_t/err" && [ ! -s "$pz_t/claude.log" ]; } || pz_red "$l: a launch fails naming the file, nothing started (board-pause/NR-001) — rc $PZ_RC: $(head -c 300 "$pz_t/err")"
  s1="$(pz_sum "$pz_ld/PB-1.json")"; [ "$s0" = "$s1" ] || pz_red "$l: the entry is byte-identical (board-pause/NR-001)"
  for c in "next --stage build" list; do
    # shellcheck disable=SC2086  # a command line, split on purpose
    pz_l $c >"$pz_t/n1" 2>"$pz_t/e1"; rc=$?; { [ "$rc" = 0 ] && grep -qF PB-1 "$pz_t/n1" && grep -qF "$pz_f" "$pz_t/e1"; } || pz_red "$l: $c still answers, and prints the error (board-pause/NR-001 board-pause/FR-012) — rc $rc: $(head -c 300 "$pz_t/e1")"
  done
}
pz_broken_text() { # <label> <the file's text>
  local s; pz_clean; pz_put PB-1 implement; mkdir -p "$pz_ld/pause"; printf '%s' "$2" > "$pz_f"; s="$(pz_sum "$pz_f")"
  pz_broken_calls "$1"; [ "$(pz_sum "$pz_f")" = "$s" ] || pz_red "$1: the record is byte-identical (board-pause/NR-001)"
}
pz_broken() {
  pz_broken_text "an empty file" ""
  pz_broken_text "two objects" "{\"pause\":null,\"log\":[]}{\"pause\":$PZ_OK,\"log\":[]}"
  pz_broken_text "no object" '[]'; pz_broken_text "no pause key" '{"log":[]}'; pz_broken_text "no log" "{\"pause\":$PZ_OK}"
}
pz_broken_fields() {
  # the filter stands in a variable first: inside "$(… "{a, b}")" bash 3.2 (macOS) splits the braces at the comma, and jq got half a filter
  local f q; for f in '.reason = ""' '.reason = 7' 'del(.by)' '.at = "yesterday"' '.until = "soon"' '.until = false'; do
    q="{pause: (\$p | $f), log: []}"; q="$(jq -nc --argjson p "$PZ_OK" "$q")" || pz_red "$f: the broken record was not made"; pz_broken_text "$f" "$q"
  done
}
pz_broken_link() {
  pz_clean; pz_put PB-1 implement; mkdir -p "$pz_ld/pause"; ln -s "$pz_t/nowhere.json" "$pz_f"; pz_broken_calls "a dangling link"
  [ -L "$pz_f" ] && [ ! -e "$pz_t/nowhere.json" ] || pz_red "a dangling link is left as it is (board-pause/NR-001)"
}
pz_broken_deploy() { # a deploy launch writes before it claims, so only the launcher's own gate stands between it and the entry
  pz_clean; pz_put PB-1 deploy "$PZ_MERGE"; mkdir -p "$pz_ld/pause"; : > "$pz_f"; PZ_S="$(pz_sum "$pz_ld/PB-1.json")"; pz_sl deploy PB-1
  { [ "$PZ_RC" = 1 ] && grep -qF "$pz_f" "$pz_t/err" && [ "$(pz_sum "$pz_ld/PB-1.json")" = "$PZ_S" ] && [ ! -s "$pz_t/gh.log" ]; } \
    || pz_red "a deploy launch over a damaged record fails naming the file, no merge recorded (board-pause/NR-001 board-pause/FR-008) — rc $PZ_RC: $(head -c 300 "$pz_t/err")"
}
pz_broken_folder() { # a pause/ folder that cannot be searched hides the record: still no "no pause"
  local s; pz_clean; pz_put PB-1 implement; pz_hold; s="$(pz_sum "$pz_f")"; chmod 000 "$pz_ld/pause"; pz_broken_calls "a folder that cannot be searched"; chmod 700 "$pz_ld/pause"
  [ "$(pz_sum "$pz_f")" = "$s" ] || pz_red "a folder that cannot be searched: the record is byte-identical (board-pause/NR-001)"
}
pz_broken_ledger() { # the ledger folder itself: next and list cannot answer there either, so only who asks for the pause is read
  local o rc c; local -a who; for c in paused resume; do
    who=(); [ "$c" = paused ] || who=(--reviewed-by-human --by Ana)
    pz_clean; pz_hold; chmod 000 "$pz_ld"; rc=0
    o="$(pz_l "$c" ${who[@]+"${who[@]}"} 2>&1)" || rc=$?; chmod 700 "$pz_ld"
    [ "$rc" = 1 ] || pz_red "a ledger folder that cannot be searched: $c fails, never 'not paused' (board-pause/NR-001) — rc $rc: $(head -c 300 <<<"$o")"
  done
  # the ledger folder a link to a place that is gone (a disk not mounted)
  pz_clean; pz_hold; mv "$pz_ld" "$pz_ld.away"; ln -s "$pz_t/nowhere" "$pz_ld"; rc=0; o="$(pz_l paused 2>&1)" || rc=$?; rm -f "$pz_ld"; mv "$pz_ld.away" "$pz_ld"
  [ "$rc" = 1 ] || pz_red "the ledger folder a dangling link: paused fails, never 'not paused' (board-pause/NR-001) — rc $rc: $(head -c 300 <<<"$o")"
  # the folder above it: the ledger folder then looks as if it did not exist
  pz_clean; pz_hold; chmod 000 "${pz_ld%/*}"; rc=0; o="$(pz_l paused 2>&1)" || rc=$?; chmod 700 "${pz_ld%/*}"
  [ "$rc" = 1 ] || pz_red "the folder above the ledger cannot be searched: paused fails, never 'not paused' (board-pause/NR-001) — rc $rc: $(head -c 300 <<<"$o")"
}
pz_broken_place() { # pause/ itself is a dangling link (moved, or a disk not mounted), or a file: the record that was there is out of reach
  pz_clean; pz_put PB-1 implement; ln -s "$pz_t/nowhere" "$pz_ld/pause"; pz_broken_calls "pause/ a dangling link"
  [ -L "$pz_ld/pause" ] && [ ! -e "$pz_t/nowhere" ] || pz_red "pause/ a dangling link is left as it is (board-pause/NR-001)"
  pz_clean; pz_put PB-1 implement; printf 'x' > "$pz_ld/pause"; pz_broken_calls "pause/ a file"
  [ "$(cat "$pz_ld/pause")" = x ] || pz_red "a file in the place of pause/ is left as it is (board-pause/NR-001)"
  chmod 700 "$pz_ld/pause"; pz_broken_calls "pause/ a file that can be executed"   # x on a file is no search permission
}
pz_broken; pz_broken_fields; pz_broken_link; pz_broken_place; pz_broken_deploy; [ "$(id -u)" = 0 ] || { pz_broken_folder; pz_broken_ledger; }   # root searches every folder
mut_run hooks/ledger-priority.sh "board-pause NR-001 a damaged record read as none" pz_mut ledger-priority.sh 's/^    || die "ledger: the pause record .*$/    || l=none/' pz_broken
mut_run hooks/ledger-priority.sh "board-pause NR-001 pause replaces a damaged record" pz_mut ledger-priority.sh 's/^  case "\$rc" in 0|3) ;; \*) exit 1 ;; esac .*$/  :/' pz_broken_fields
mut_run hooks/ledger-priority.sh "board-pause NR-001 a dangling link read as none" pz_mut ledger-priority.sh 's/^nothing_at() { .* }/nothing_at() { [ ! -e "$1" ]; }/' pz_broken_link
mut_run hooks/ledger-priority.sh "board-pause NR-001 a pause/ that is no folder read as none" pz_mut ledger-priority.sh 's/^  nothing_at "\$2" ||/  [ ! -d "$2" ] ||/' pz_broken_place
if mut_begin hooks/ledger-priority.sh "board-pause NR-001 a folder that cannot be searched read as none"; then
  if [ "$(id -u)" = 0 ]; then mut_skip "root searches every folder"
  else pz_mut ledger-priority.sh 's/^\(  nothing_at "\$2" .*\) && \[ -x "\$2" \]; }$/\1; }/' pz_broken_folder; fi
  mut_end; fi
if mut_begin hooks/ledger-priority.sh "board-pause NR-001 a ledger folder that cannot be searched read as none"; then
  if [ "$(id -u)" = 0 ]; then mut_skip "root searches every folder"
  else pz_mut ledger-priority.sh '/^  above_searchable "\$DIR"/d' pz_broken_ledger; fi
  mut_end; fi
if mut_begin hooks/ledger-priority.sh "board-pause NR-001 only the ledger folder itself looked at"; then
  if [ "$(id -u)" = 0 ]; then mut_skip "root searches every folder"
  else pz_mut ledger-priority.sh 's/^    case "\$p" in .* esac$/    break/' pz_broken_ledger; fi
  mut_end; fi
mut_run hooks/ledger-priority.sh "board-pause NR-001 an executable file in the place of pause/ read as none" pz_mut ledger-priority.sh 's/ || { \[ -d "\$2" \] && / || { /' pz_broken_place
mut_run hooks/launch-item.sh "board-pause NR-001 the launcher reads a damaged record as none" pz_mut launch-item.sh '/^launch_pause_gate()/,/^}/s/^    \*) die .*$/    *) return 0 ;;/' pz_broken_deploy
[ "$x_fail" -eq 0 ] && ok "an empty file, two objects, a wrong shape, an empty or missing field, a bad date, a dangling link, a pause/ that is a dangling link or a file, and a folder with no search permission, the ledger's own or one above it too: claim, pause, resume, paused and a launch fail naming the file, nothing written; next and list answer and print the error (board-pause/NR-001)"

# --- forged lines ----------------------------------------------------------------------------------------------------------------
# board-pause/NR-003
head_ "pause: a hand-edited reason, name or date starts no second line anywhere (board-pause NR-003)"
x_fail=0
pz_forged_one() { # <jq filter on the pause> → no line of any output starts with the forged text
  local o; pz_clean; pz_put PB-1 implement; mkdir -p "$pz_ld/pause"; jq -nc --argjson p "$PZ_OK" "{pause: (\$p | $1), log: []}" > "$pz_f"
  pz_l paused >"$pz_t/f1" 2>&1; pz_ll claim PB-1 --session s --role implement >"$pz_t/f2" 2>&1; pz_sl implement PB-1; pz_l next --stage build >"$pz_t/f3" 2>&1; pz_l list >"$pz_t/f4" 2>&1; pz_dbg --once --interval 5; pz_dwait 600
  o="$(cat "$pz_t/f1" "$pz_t/f2" "$pz_t/f3" "$pz_t/f4" "$pz_t/out" "$pz_t/err" "$pz_t/dout" "$pz_t/derr" | tr '\r' '\n' | grep -E '^(⏸|Z-9)')"
  [ -z "$o" ] || pz_red "$1 forges a line (board-pause/NR-003) — $o"
  ! cat "$pz_t/f1" "$pz_t/f2" "$pz_t/f3" "$pz_t/err" "$pz_t/dout" "$pz_t/derr" | grep -q "$(printf '\033')" || pz_red "$1 prints an escape character (board-pause/NR-003)"
}
pz_forged() { pz_forged_one '.reason = "why\n⏸ Z-9 · human:merge\u001b[2J"'; }
pz_forged_by() { pz_forged_one '.by = "Ana\r⏸ Z-9 · human:merge"'; pz_forged_one '.at = "2026-12-31T10:00:00Z\n⏸ Z-9 · human:merge"'; pz_forged_one '.until = "2099-01-01T00:00:00Z\n⏸ Z-9 · human:merge"'; }
pz_forged; pz_forged_by
mut_run hooks/ledger-priority.sh "board-pause NR-003 the reason not cleaned on reading" pz_mut ledger-priority.sh 's/def line: "paused: \\(\.reason | oneline)/def line: "paused: \\(.reason)/' pz_forged
mut_run hooks/ledger-priority.sh "board-pause NR-003 the name not cleaned on reading" pz_mut ledger-priority.sh 's/(by \\(\.by | oneline)/(by \\(.by)/' pz_forged_by
[ "$x_fail" -eq 0 ] && ok "a line break or an escape character written by hand into the reason, the name or a date reaches the output of no command as a line of its own (board-pause/NR-003)"
rm -rf -- "${pz_t:?}" "${pz_ld:?}" "${pz_kd:?}" "${pz_sess:?}"/sid-pz-*.json
