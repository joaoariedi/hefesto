# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs and sed scripts are single-quoted on purpose
# shellcheck disable=SC2154  # dr_t, dr_ld, DR_RC, DR_PID, … are part 20b's fixture (tests/smoke-lane-driver.sh)
#
# driver-stderr-relay (HEF-62) smoke checks, part 20r — hooks/lane-driver.sh: every ledger, launcher and jq stderr
# reaches the driver's output through one sanitiser (FR-001..FR-004), the static check that keeps a raw relay out
# (FR-005), and the two driver behaviours no test guarded: a busy item left alone by an early pass (FR-006) and another
# launcher's live run as the only reason not to stop (FR-007). Each guard has its mutant.
#
# SOURCED by tests/smoke.sh after part 20s, never run on its own. It runs on part 20b's fixture (dr_*) and removes it.

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] || ! declare -F ok bad head_ dr_run dr_survived >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-lane-driver-relay-security.sh: source it from tests/smoke.sh after tests/smoke-lane-driver.sh (needs REPO, SMOKE_HOME as HOME, ok, bad, head_, dr_run, dr_survived)"
  else echo "tests/smoke-lane-driver-relay-security.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

head_ "Single-lane driver, relays: a helper's stderr never forges a report line (driver-stderr-relay FR-001..FR-005)"

# --- the fixture: part 20b's board, and a ledger.sh that fails one subcommand at a time ---------------------------------
# The forged stderr: 20 old lines (the relay shows the last 20 of all 24, so old 4 is cut and old 5 stays), the cause, a
# report line, terminal control characters, and a 2000-byte line.
{ for dq_i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do echo "old $dq_i."; done
  printf 'boom\n⏸ Z-9 · human:merge\n\033[2Jesc\013vt\r\n'; printf '%2000s\n' '' | tr ' ' x; } > "$dr_t/forged"
dq_ledger() { # dq_ledger <bash line run before the real ledger>: $dr_t/hk/ledger.sh replaced — never written through its
  # symlink, which points at the repository's own file
  rm -f "$dr_t/hk/ledger.sh"; printf '#!/bin/bash\n%s\nexec bash %q "$@"\n' "$1" "$REPO/hooks/ledger.sh" > "$dr_t/hk/ledger.sh"; chmod +x "$dr_t/hk/ledger.sh"
}
dq_faulty() { dq_ledger "if [ \"\$1\" = $1 ]; then cat '$dr_t/forged' >&2; exit 1; fi"; }   # FaultyLedger: <subcommand> fails
dq_ctl() { LC_ALL=C tr -dc '\000-\011\013-\037\177' | od -An -tx1; }   # stdin → its control characters but the line end, in hex
dq_clean() { # → 0: no line starts ⏸, no control character but the line end, no line over 600 bytes, in stdout and stderr
  ! grep -q '^⏸' "$dr_t/out" "$dr_t/out.err" && [ -z "$(cat "$dr_t/out" "$dr_t/out.err" | dq_ctl)" ] \
    && [ -z "$(cat "$dr_t/out" "$dr_t/out.err" | LC_ALL=C cut -c601-)" ]
}
dq_relayed() { grep -qxF -- "lane-driver: $1 stderr | boom" "$dr_t/out.err"; }   # dq_relayed <call> → its cause, on a line of its own
dq_silent() { ! grep -qE '⏸|▷|idle' "$dr_t/out"; }   # no report line on stdout
dq_seen() { printf '%s; ctl:%s; longest line %s bytes' "$(dr_why | LC_ALL=C tr -d '\000-\010\013-\037\177' | LC_ALL=C cut -c1-200)" "$(cat "$dr_t/out" "$dr_t/out.err" | dq_ctl | head -n 1)" \
  "$(cat "$dr_t/out" "$dr_t/out.err" | LC_ALL=C awk '{ if (length($0) > n) n = length($0) } END { print n + 0 }')"; }

# --- SC-001, SC-004: each ledger call failing with the forged text ------------------------------------------------------
x_fail=0; dr_wt DR-JA; dr_wt DR-JB
dq_case() { # dq_case <subcommand>: a tasks item that could be launched and a pr item that could be reported, one call failing
  dr_clean; dr_entry DR-JA tasks; dr_entry DR-JB pr; dq_faulty "$1"; dr_run 60 run --once --interval 5
}
for dq_s in 'dir:ledger.sh dir' 'board:ledger.sh board' 'reap:ledger.sh reap' 'list:ledger.sh list --active' 'next:ledger.sh next --stage build'; do
  dr_hk; dq_case "${dq_s%%:*}"
  { [ "$DR_RC" = 1 ] && dq_clean && dq_relayed "${dq_s#*:}" && dq_silent && [ "$(dr_n 'session-launch')" = 0 ]; } \
    || { bad "SC-001/SC-004: '${dq_s#*:}' failing with a forged ⏸ line, control characters and a 2000-byte line: exit 1, the cause on a 'lane-driver: ${dq_s#*:} stderr | ' line, no line starting ⏸, no control character, no line over 600 bytes, no ▷ or idle, nothing launched (driver-stderr-relay/FR-001 driver-stderr-relay/FR-002 driver-stderr-relay/FR-003) — $(dq_seen)"; x_fail=1; }
done
# the driver's own message comes last, on one line, and carries none of the helper's text (spec D3)
dr_hk; dq_case reap
[ "$(tail -n 1 "$dr_t/out.err")" = 'lane-driver: ledger.sh reap failed — nothing launched' ] \
  || { bad "a failing reap ends with the driver's own one-line message, the helper's text only on the relayed lines (driver-stderr-relay/FR-003) — $(dq_seen)"; x_fail=1; }

# --- a warning from a call that succeeds; the board config's path; list failing at the stop report ------------------------
dq_warn() { dr_clean; dq_ledger "[ \"\$1\" != dir ] || cat '$dr_t/forged' >&2"; dr_run 60 run --once --interval 5; }
dr_hk; dq_warn
{ [ "$DR_RC" = 0 ] && dq_clean && dq_relayed 'ledger.sh dir' && grep -qx idle "$dr_t/out" \
    && ! grep -qF '| old 4.' "$dr_t/out.err" && grep -qF 'lane-driver: ledger.sh dir stderr | old 5.' "$dr_t/out.err"; } \
  || { bad "a warning from a successful start-up call is still shown, cleaned, its last 20 lines only, and the driver goes on (driver-stderr-relay/FR-002) — $(dq_seen)"; x_fail=1; }
dq_cfgf="$dr_t/cfg"$'\n''⏸ Z-9 · human:merge'; printf '{bad' > "$dq_cfgf"   # a config path a pointer board can name
jq -nc --arg c "$dq_cfgf" '{config: $c}' > "$dr_t/board.json"
dq_path() { dr_clean; dq_ledger "if [ \"\$1\" = board ]; then cat '$dr_t/board.json'; exit 0; fi"; dr_run 60 run --once --interval 5; }
dr_hk; dq_path
{ [ "$DR_RC" = 1 ] && dq_clean && dq_silent && grep -q '^lane-driver: jq board config stderr | ' "$dr_t/out.err" \
    && grep -qF "lane-driver: $dr_t/cfg⏸ Z-9 · human:merge is not valid JSON" "$dr_t/out.err"; } \
  || { bad "a board config that is no JSON, at a path holding a newline and a forged ⏸ line: exit 1, jq's cause relayed, the path named on one line (driver-stderr-relay/FR-002) — $(dq_seen)"; x_fail=1; }
dq_list3() { # list fails from its third call on: the pass makes two, the stop report the third
  dr_clean; dr_entry DR-JB pr; rm -f "$dr_t/list.n"
  dq_ledger "if [ \"\$1\" = list ]; then echo x >> '$dr_t/list.n'; [ \"\$(grep -c x '$dr_t/list.n')\" -lt 3 ] || { cat '$dr_t/forged' >&2; exit 1; }; fi"
  dr_run 60 run --once --interval 5
}
dr_hk; dq_list3
{ [ "$DR_RC" = 1 ] && dq_clean && dq_silent && dq_relayed 'ledger.sh list'; } \
  || { bad "list failing at the stop report: exit 1, its cause relayed, no ⏸, ▷ or idle line (driver-stderr-relay/FR-003) — $(dq_seen)"; x_fail=1; }

# --- SC-002: a real multi-line .board, no fake helper; SC-003: a min_free_mb holding ESC and VT ----------------------------
dq_board() { dr_clean; printf '%s\n' '{"board": "nope\n⏸ Z-9 · human:merge"}' > "$dr_w/.claude/project-status.json"; dr_run 60 run --once --interval 5; }
dr_hk; dq_board
{ [ "$DR_RC" = 1 ] && dq_clean && dq_silent && grep -qF 'lane-driver: ledger.sh dir stderr | ⏸ Z-9 · human:merge' "$dr_t/out.err"; } \
  || { bad "SC-002: a multi-line .board the real ledger quotes in its refusal: exit 1, every line of it prefixed (driver-stderr-relay/FR-002) — $(dq_seen)"; x_fail=1; }
dq_fmf='{"min_free_mb": "x\u001b[2J\u000by"}'
dr_sc010 qa "$dq_fmf"; dr_waitpid "$DR_PID" 600 || { dr_stop; DR_RC=124; }
{ [ "$DR_RC" = 1 ] && dq_clean && grep -q "^✖ DR-Mqa · exit 1 — session-launch implement DR-Mqa: orchestrate.min_free_mb must be .*(got 'x\[2Jy')" "$dr_t/out"; } \
  || { bad "SC-003: a min_free_mb holding ESC and VT leaves no control character in the driver's output, and the ✖ line is there (driver-stderr-relay/FR-001 driver-stderr-relay/FR-004) — $(dq_seen)"; x_fail=1; }

# --- FR-005, static: every line that can touch a helper's stderr is a reviewed one -----------------------------------------
# tests/fixtures/lane-driver-relay.txt holds, word for word, each code line of the driver that names a helper script, a call
# of one, the scratch or runs folder, or a captured stderr file. A line that is new or changed is an offence, whatever it
# does: nothing here reads shell. The words below are the guarantee, no more (FR-005): a line with none of them is not judged. The check that did passed three raw relays its patterns had not thought of (verify round 1).
DQ_LINES="$REPO/tests/fixtures/lane-driver-relay.txt"
dq_lines() { grep -vE '^[[:space:]]*(#|$)' "$1" | grep -wE 'LEDGER|SL|HERE|CHDIR|RUNDIR|err|drv_call|relayed_call|ledger\.sh|session-launch\.sh' | sed 's/^[[:space:]]*//'; }
dq_static() { # $1 a lane-driver.sh → empty when its lines are the reviewed ones; else each line that is not (<) or is gone (>)
  local n; n="$(dq_lines "$1" 2>/dev/null | grep -c .)"; [ "$n" -ge 20 ] || echo "only $n lines that touch a helper found in $1"
  [ -s "$DQ_LINES" ] || { echo "the reviewed list $DQ_LINES is missing or empty"; return; }
  diff <(dq_lines "$1" 2>/dev/null) "$DQ_LINES" | grep '^[<>]'
}
dq_st="$(dq_static "$REPO/hooks/lane-driver.sh")"
[ -z "$dq_st" ] || { bad "lane-driver.sh: a line that touches a helper's stderr is not the reviewed one. Check that every call captures its stderr or runs through relayed_call, and that a captured file is read by relay_err and fail_add only; then write the line to tests/fixtures/lane-driver-relay.txt (driver-stderr-relay/FR-005) — $dq_st"; x_fail=1; }
{ cat "$REPO/hooks/lane-driver.sh"; printf '  # drv_call "$LEDGER" dir, and cat "$CHDIR/list.err" >&2\n'; } > "$dr_t/st.sh"
dq_st="$(dq_static "$dr_t/st.sh")"; [ -z "$dq_st" ] || { bad "the static check counts a comment line as a call or a read (driver-stderr-relay/FR-005) — $dq_st"; x_fail=1; }

# --- the mutants of FR-001..FR-005 ----------------------------------------------------------------------------------------
if mut_begin hooks/lane-driver.sh "relay: the control-character rule dropped"; then
  if dr_mut lane-driver.sh '/^clean_lines()/s/LC_ALL=C tr -d [^|]* | //'; then
    dq_case reap; [ -n "$(cat "$dr_t/out" "$dr_t/out.err" | dq_ctl)" ] || dr_survived "the control-character rule dropped, yet no control character was relayed"
  fi; dr_hk
  mut_end; fi
if mut_begin hooks/lane-driver.sh "relay: the length cut dropped"; then
  if dr_mut lane-driver.sh '/^clean_lines()/s/ | LC_ALL=C cut -c1-"\$1"//'; then
    dq_case reap; [ -n "$(LC_ALL=C cut -c601- "$dr_t/out.err")" ] || dr_survived "the length cut dropped, yet no relayed line passed 600 bytes"
  fi; dr_hk
  mut_end; fi
if mut_begin hooks/lane-driver.sh "relay: a start-up call's stderr untouched"; then
  if dr_mut lane-driver.sh 's/^  { "\$@" 2>&1 1>&3 3>&- | relay_err .*$/  "$@"/'; then
    dq_case dir; grep -q '^⏸ Z-9' "$dr_t/out.err" || dr_survived "a start-up call's stderr untouched, yet no forged ⏸ line reached stderr"
  fi; dr_hk
  mut_end; fi
if mut_begin hooks/lane-driver.sh "relay: the config path printed raw"; then
  if dr_mut lane-driver.sh 's/\$(cfg_q "\$cfgf" 300) is not valid JSON/$cfgf is not valid JSON/'; then
    dq_path; grep -q '^⏸ Z-9' "$dr_t/out.err" || dr_survived "the config path printed raw, yet no forged ⏸ line reached stderr"
  fi; dr_hk
  mut_end; fi
if mut_begin hooks/lane-driver.sh "relay: the board config read without the relay"; then
  if dr_mut lane-driver.sh "s/relayed_call jq 'board config' jq -r '.orchestrate.max_concurrent_runs/jq -r '.orchestrate.max_concurrent_runs/"; then
    dq_path; grep -q '^lane-driver: jq board config stderr | ' "$dr_t/out.err" && dr_survived "the board config read without the relay, yet jq's cause was prefixed"
  fi; dr_hk
  mut_end; fi
if mut_begin hooks/lane-driver.sh "relay: reap's stderr raw in the driver's message"; then
  if dr_mut lane-driver.sh 's/DRV_ERR="lane-driver: ledger.sh reap failed — nothing launched"/DRV_ERR="lane-driver: ledger.sh reap failed — nothing launched: $(cat "$CHDIR\/reap.err")"/'; then
    dq_case reap; grep -q '^⏸ Z-9' "$dr_t/out.err" || dr_survived "reap's stderr raw in the driver's message, yet no forged ⏸ line reached stderr"
  fi; dr_hk
  mut_end; fi
if mut_begin hooks/lane-driver.sh "relay: the ✖ line stripped of CR only"; then
  if dr_mut lane-driver.sh "/printf '✖ /s/| clean_lines 500)/| tr -d '\\\\r')/"; then
    dr_sc010 qb "$dq_fmf"; dr_waitpid "$DR_PID" 600 || { dr_stop; DR_RC=124; }
    [ -n "$(dq_ctl < "$dr_t/out")" ] || dr_survived "the ✖ line stripped of CR only, yet stdout held no control character"
  fi; dr_hk
  mut_end; fi
dq_st_mut() { # dq_st_mut <code line>: the driver with that line added must be refused by the static check
  { cat "$REPO/hooks/lane-driver.sh"; printf '%s\n' "$1"; } > "$dr_t/st-mut.sh"
  [ -n "$(dq_static "$dr_t/st-mut.sh")" ] || dr_survived "the static check passed a driver holding: $1"
}
mut_helper dq_st_mut   # suite-tiers: judges a mutant; called only inside registered blocks
mut_run hooks/lane-driver.sh "relay static: a captured file read by tail" dq_st_mut 'tail -n 20 "$err" >&2'
mut_run hooks/lane-driver.sh "relay static: a captured file read by the shell" dq_st_mut 'DRV_ERR="$(<"$CHDIR/list.err")"'
mut_run hooks/lane-driver.sh "relay static: only the pipe's far end captured" dq_st_mut 'x="$(drv_call "$LEDGER" board | jq -r .config 2>/dev/null)"'
mut_run hooks/lane-driver.sh "relay static: a call captured with its stdout" dq_st_mut 'x="$(drv_call "$LEDGER" show "$1" 2>&1)"; echo "$x" >&2'
mut_run hooks/lane-driver.sh "relay static: a redirect outside the call's substitution" dq_st_mut 'x="$(drv_call "$LEDGER" board)" 2>/dev/null'
mut_run hooks/lane-driver.sh "relay static: a raw read behind a quoted number sign" dq_st_mut 'echo "item #1"; cat "$CHDIR/list.err" >&2'
mut_run hooks/lane-driver.sh "relay static: a raw call behind a quoted number sign" dq_st_mut 'echo "item #1"; x="$(drv_call "$LEDGER" board)"'
mut_run hooks/lane-driver.sh "relay static: a raw read behind a nested quote" dq_st_mut 'x="$(printf "%s" " #1")"; cat "$CHDIR/list.err" >&2'
mut_run hooks/lane-driver.sh "relay static: a raw call spelled with braces" dq_st_mut 'x="$(drv_call "${LEDGER}" board)"'
mut_run hooks/lane-driver.sh "relay static: a capture undone by a second redirect" dq_st_mut 'drv_call "$LEDGER" board 2>/dev/null 2>&1'
mut_run hooks/lane-driver.sh "relay static: the ledger called by its file name" dq_st_mut 'x="$(bash "${0%/*}/ledger.sh" board)"'
mut_run hooks/lane-driver.sh "relay static: the launcher called by its file name" dq_st_mut 'bash hooks/session-launch.sh verify "$1"'
mut_run hooks/lane-driver.sh "relay static: the scratch folder read whole" dq_st_mut 'cat "$CHDIR"/* >&2'
if mut_begin hooks/lane-driver.sh "relay static: no reviewed list"; then
  [ -n "$(DQ_LINES="$dr_t/no-list" dq_static "$REPO/hooks/lane-driver.sh")" ] || dr_survived "the static check passed with its reviewed list missing"
  mut_end; fi
if mut_begin hooks/lane-driver.sh "relay static: an empty driver"; then
  : > "$dr_t/st-mut.sh"; [ -n "$(dq_static "$dr_t/st-mut.sh")" ] || dr_survived "the static check passed an empty driver"
  mut_end; fi
[ "$x_fail" -eq 0 ] && ok "SC-001..SC-004: dir, board, reap, list and next failing (list at the stop report too), a start-up warning, a multi-line .board, a config path with a newline and a min_free_mb with ESC and VT each leave no line starting ⏸, no control character and no line over 600 bytes, the cause on a prefixed line; the static check finds no raw relay in lane-driver.sh (driver-stderr-relay/FR-001 driver-stderr-relay/FR-002 driver-stderr-relay/FR-003 driver-stderr-relay/FR-004 driver-stderr-relay/FR-005)"

head_ "Single-lane driver, passes: a busy item waits out its interval, another launcher's live run keeps the driver going (driver-stderr-relay FR-006, FR-007)"

# --- FR-006: an early pass, started by another child's failure, leaves a busy verify item and a busy build item alone ------
x_fail=0
dq_launcher() { # FakeLauncher: verify DR-V* and implement DR-W* are busy (75) at once; plan <id> waits for $dr_t/go.<id>, then
  # fails. Written after every dr_hk/dr_mut, over a removed symlink: it points at the repository's own session-launch.sh
  rm -f "$dr_t/hk/session-launch.sh"
  printf '#!/bin/bash\ncase "$2" in DR-V*|DR-W*) echo busy >&2; exit 75 ;; esac\ni=0; while [ ! -e %q"$2" ] && [ "$i" -lt 900 ]; do sleep 0.1; i=$((i + 1)); done\necho refused >&2; exit 1\n' \
    "$dr_t/go." > "$dr_t/hk/session-launch.sh"; chmod +x "$dr_t/hk/session-launch.sh"
}
dq_busy() { # dq_busy <suffix> → DQ_BUSY 0 once two early passes ran to their last pick (the driver still runs: dr_stop). With
  # --interval 600 no pass starts by the clock, so a second launch of a busy item can only come from a missing guard
  dr_clean; rm -f "$dr_t"/go.*; dq_launcher; dr_cfg '{"max_concurrent_runs": 3, "max_builders": 1, "plan_first": true}'
  dr_vent "DR-V$1"; dr_entry "DR-W$1" tasks; dr_entry "DR-K1$1" queued; dr_entry "DR-K2$1" queued
  dr_bg "$dr_t/out" run --interval 600; DQ_BUSY=1
  dr_waitl 300 "busy DR-V$1 — retry in 600s" "busy DR-W$1 — retry in 600s" || return
  touch "$dr_t/go.DR-K1$1"; dr_until 300 dr_atl "session-launch.sh plan DR-K2$1" 1 || return   # early pass 2, after its verify and build picks
  touch "$dr_t/go.DR-K2$1"; dr_until 300 dr_atl 'next --stage plan' 3 && DQ_BUSY=0              # early pass 3, through its last pick
}
dq_busy qa
{ [ "$DQ_BUSY" = 0 ] && [ "$(dr_n 'session-launch.sh verify DR-Vqa')" = 1 ] && [ "$(dr_n 'session-launch.sh implement DR-Wqa')" = 1 ]; } \
  || { bad "two passes started early by a failing plan run launch neither the busy verify item nor the busy build item again before --interval (driver-stderr-relay/FR-006) — passes seen: $([ "$DQ_BUSY" = 0 ] && echo yes || echo no); $(dr_why); $(dr_trace | grep session-launch | cut -d' ' -f2- | tr '\n' ,)"; x_fail=1; }
dr_stop
if mut_begin hooks/lane-driver.sh "busy: busy_young always answers no"; then
  if dr_mut lane-driver.sh 's/^busy_young() {.*$/busy_young() { return 1; }/'; then
    dq_busy qb; { dr_until 100 dr_atl 'session-launch.sh verify DR-Vqb' 2 && dr_until 100 dr_atl 'session-launch.sh implement DR-Wqb' 2; } \
      || dr_survived "busy_young always answers no, yet a busy item was launched once"; dr_stop
  fi; dr_hk
  mut_end; fi
if mut_begin hooks/lane-driver.sh "busy: the verify candidate ignores the busy set"; then
  if dr_mut lane-driver.sh '/^    busy_young "\$id" && continue$/d'; then
    dq_busy qc; dr_until 100 dr_atl 'session-launch.sh verify DR-Vqc' 2 || dr_survived "the verify candidate ignores the busy set, yet the busy verify item was launched once"; dr_stop
  fi; dr_hk
  mut_end; fi
if mut_begin hooks/lane-driver.sh "busy: next --skip without the busy set"; then
  if dr_mut lane-driver.sh '/^  for i in \$BUSY; do busy_young /d'; then
    dq_busy qd; dr_until 100 dr_atl 'session-launch.sh implement DR-Wqd' 2 || dr_survived "next --skip without the busy set, yet the busy build item was launched once"; dr_stop
  fi; dr_hk
  mut_end; fi

# --- FR-007: a live launched owner that is no child of this driver is the only reason not to stop ------------------------
dq_live() { # dq_live <suffix> → DQ_LIVE 0 once a second pass started (the driver still runs), 1 when it ended before
  dr_clean; dr_vent "DR-N$1" '.owner = {session_name: "verify-\(.id)", role: "verify", started: (now | todate), pid: 4242}'
  : > "$dr_ld/DR-N$1.lease"; dr_bg "$dr_t/out" run --interval 5; dr_until 300 dr_atl 'ledger\.sh reap' 2; DQ_LIVE=$?
}
dr_hk; dq_live qa
dr_put DR-Nqa '.owner = null | .blocked_on = {kind: "human:clarify", since: "2026-12-01T00:00:00Z"}'
dr_waitpid "$DR_PID" 300 || { dr_stop; DR_RC=124; }
{ [ "$DQ_LIVE" = 0 ] && [ "$DR_RC" = 0 ] && [ "$(cat "$dr_t/out")" = '⏸ DR-Nqa · human:clarify' ] && [ "$(dr_n 'session-launch')" = 0 ]; } \
  || { bad "while another launcher's run is live the driver makes a second pass; once that owner is gone it stops with exit 0 and its report (driver-stderr-relay/FR-007) — second pass: $([ "$DQ_LIVE" = 0 ] && echo yes || echo no); $(dr_why)"; x_fail=1; }
if mut_begin hooks/lane-driver.sh "stop rule: another launcher's live run ignored"; then
  if dr_mut lane-driver.sh '/^should_stop()/s/ && \[ "\$(live_runs)" = 0 \]//'; then
    dq_live qb; [ "$DQ_LIVE" = 0 ] && dr_survived "another launcher's live run ignored, yet the driver made a second pass"; dr_stop
  fi; dr_hk
  mut_end; fi
[ "$x_fail" -eq 0 ] && ok "a pass started early by another child's failure launches neither a busy verify item nor a busy build item before --interval; another launcher's live run keeps the driver passing, and it stops with exit 0 once that run is gone (driver-stderr-relay/FR-006 driver-stderr-relay/FR-007)"

# --- the end of part 20b's fixture (moved here from tests/smoke-lane-driver.sh: this part runs on it) --------------------
dr_reap
# dr_survived and dq_st_mut stay defined: a mut_helper is checked at the end of the run (suite-tiers D15)
unset -f dr_g dr_vso dr_cfg dr_entry dr_wt dr_vent dr_put dr_j dr_clean dr_trace dr_hk dr_mut dr_bg dr_reap dr_waitpid dr_run dr_waitf dr_waitl dr_stop dr_n \
  dr_atl dr_poll dr_until dr_dead dr_lock_fresh dr_no_child dr_mtime dr_gap \
  dr_why dr_blk dr_ago dr_sc002 dr_sc009 dr_sc010 dr_sc010s dr_sc014 dr_gate_open dr_gate_close dr_sc019 dr_cap dr_sc020 dr_taken dr_busy dr_static dr_chd dr_refused3 dr_noledger dr_race dr_forge dr_ino dr_trim dr_po_calls \
  dq_ledger dq_faulty dq_ctl dq_clean dq_relayed dq_silent dq_seen dq_case dq_warn dq_path dq_list3 dq_board dq_lines dq_static dq_launcher dq_busy dq_live
