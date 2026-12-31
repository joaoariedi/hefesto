#!/bin/bash
# lane-driver.sh — the single-lane driver (single-lane-driver, HEF-59): passes over the ledger that reap dead
# claims, launch the next plan / build / verify runs while the host and the stage have room, chain
# implement → verify, retry a busy host, and stop only when every remaining item waits on a person (or on deploy).
#
#   lane-driver.sh run [--once] [--interval <5..3600>] [--dry-run]
#
# It writes no ledger entry itself: it reads (list, next, show, board, dir), reaps (`ledger.sh reap`) and launches
# (`session-launch.sh <role> <id>`); every state change stays in the helper that owns it (spec D1). The deploy stage is
# never launched (D2). Every ledger and launcher call goes through drv_call, which appends its argv to
# <runs dir>/driver.trace — an audit log, not a seam: the driver never reads it back and no variable redirects it (FR-011).
#
# stdout, one line per event: reaped <id> | launch <role> <id> | busy <id> — retry in <n>s | exit <role> <id> <rc> |
#   ✖ <id> · exit <rc> — <first stderr line> | ⏸ <id> · <kind>[ — <reason>] | ▷ <id> · awaiting deploy (PR <url>) | idle |
#   paused: <reason> (…), once per pause text: it launches nothing, and waits while an item it could launch is held (HEF-72)
# exit 0 stopped (or --once done) · 1 a refusal, a ledger error, or only ✖ entries remain · 75 another driver holds the lock
#
# Zero-install: bash 3.2 (no wait -n, no associative arrays), jq, coreutils/BSD tools (constitution 4).
set -uo pipefail

usage() { echo "usage: lane-driver.sh run [--once] [--interval <5..3600>] [--dry-run]" >&2; exit 2; }
die() { echo "$*" >&2; exit 1; }
# driver-stderr-relay FR-001: the one cleaning rule — cfg_q, relay_err and fail_add all go through it, so no second copy
# drifts. LC_ALL=C on both: BSD cut refuses a character the byte cut splits.
clean_lines() { LC_ALL=C tr -d '\000-\011\013-\037\177' | LC_ALL=C cut -c1-"$1"; }   # stdin → no control character but \n, each line ≤ $1 bytes
# verifier round 2, blocker 1: a config value quoted in a refusal is stripped of control characters (newlines too) and
# cut to 40 bytes ($2: another length) — a multi-line max_concurrent_runs printed raw could forge a `⏸ <id> · human:merge` report line
cfg_q() { printf '%s' "$1" | LC_ALL=C tr -d '\n' | clean_lines "${2:-40}"; }
relay_err() { # $1 role or program, $2 id or call, [$3 err file, else stdin] → its last 20 lines on stderr (FR-007), each prefixed, no control character
  # verifier round 1, blocker 1: the launcher's stderr quotes config values a sandboxed session can write (a multi-line
  # min_free_mb) — relayed raw, a line of it could read `⏸ <id> · human:merge` to whoever reads the driver's output
  tail -n 20 ${3:+"$3"} 2>/dev/null | clean_lines 500 \
    | while IFS= read -r l || [ -n "$l" ]; do printf 'lane-driver: %s %s stderr | %s\n' "$1" "$2" "$l"; done >&2
  return 0   # relayed_call runs under pipefail: the relay never decides the command's exit code
}
relayed_call() { # $1 program, $2 call, then the command → its stdout and exit code; its stderr, a warning too, through relay_err
  # driver-stderr-relay FR-002: start-up has no scratch folder yet (it is made after the lock), so a pipe, not a file
  local prog="$1" what="$2"; shift 2
  { "$@" 2>&1 1>&3 3>&- | relay_err "$prog" "$what"; } 3>&1
}

HERE="$(cd "$(dirname "$0")" && pwd)"; LEDGER="$HERE/ledger.sh"; SL="$HERE/session-launch.sh"
# FR-011: never from inside a launched worker — a worker that could start the driver could launch its own reviewer
[ -z "${HEFESTO_WORKER:-}" ] || [ "$HEFESTO_WORKER" = 0 ] || die "lane-driver: never from inside a launched worker (HEFESTO_WORKER=$HEFESTO_WORKER) — the orchestrator or a person starts it"
[ "${1:-}" = run ] || usage; shift
ONCE=0; DRY=0; INTERVAL=60
while [ $# -gt 0 ]; do case "$1" in
  --once) ONCE=1 ;; --dry-run) DRY=1 ;;
  --interval) INTERVAL="${2-}"; shift ;;
  *) usage ;; esac; shift; done
{ [[ "$INTERVAL" =~ ^[1-9][0-9]{0,3}$ ]] &&[ "$INTERVAL" -ge 5 ] && [ "$INTERVAL" -le 3600 ]; } \
  || die "lane-driver: --interval takes whole seconds from 5 to 3600 (got '$INTERVAL')"
command -v jq >/dev/null 2>&1 || die "lane-driver: jq not found — install jq: https://jqlang.org"

TRACE=""
drv_trace() { # one trace line: the UTC time, the program's name, its arguments
  [ -n "$TRACE" ] || return 0
  # the line is built first and written by ONE printf (one O_APPEND write): the children append concurrently, and a
  # line written in pieces interleaved with theirs (review round 3 verification)
  local line; line="$(date -u +%Y-%m-%dT%H:%M:%SZ) $(basename "$1")"; [ $# -lt 2 ] || line="$line$(printf ' %s' "${@:2}")"
  printf '%s\n' "$line" >> "$TRACE" 2>/dev/null
}
drv_call() { drv_trace "$@"; "$@"; }   # the one door to ledger.sh and session-launch.sh (FR-011)
trace_trim() { # the last 1000 lines kept, chmod 600
  # review round 3 B3: never while a child of this driver lives — its drv_trace appends between the tail and the mv
  # would be lost; the trace may pass 1000 lines while children run and is trimmed at the next quiet pass, or at exit
  [ -z "$CHILDREN" ] || return 0
  [ "$(wc -l < "$TRACE" | tr -d ' ')" -le 1000 ] && return 0
  tail -n 1000 "$TRACE" > "$TRACE.$$" && mv "$TRACE.$$" "$TRACE"; chmod 600 "$TRACE" 2>/dev/null
}

# --- the lock (FR-010; plan Sketch 7) -----------------------------------------------------------------------------
lock_mine() { [ "$(cat "$L/pid" 2>/dev/null)" = "$$" ]; }   # in a child subshell $$ is still the driver's pid
lock_drop() { lock_mine && rm -rf "$L"; rm -rf "${CHDIR:-}"; }
lock_renew() { lock_mine || { echo "lane-driver: $L was taken over — stopping; runs continue" >&2; exit 75; }; touch "$L"; }
lock_take() {
  # verifier round 2, blocker 2: a TERM during the takeover (the `sleep 1`) killed the driver before its traps existed,
  # leaving a fresh lock that made every later driver exit 75 — signals are held until the pid is written, then acted on
  DRV_SIG=0; trap 'DRV_SIG=1' TERM INT HUP
  if ! mkdir "$L" 2>/dev/null; then
    [ -n "$(find "$L" -maxdepth 0 -mmin +5 2>/dev/null)" ] \
      || { echo "lane-driver: another driver holds $L (pid $(cat "$L/pid" 2>/dev/null || echo unknown)) — one driver per ledger" >&2; exit 75; }
    { mv "$L" "$L.stale.$$" 2>/dev/null && mkdir "$L" 2>/dev/null; } || { rm -rf "$L.stale.$$"; echo "lane-driver: lost the takeover of $L to another driver" >&2; exit 75; }
    echo "$$" > "$L/pid"; rm -rf "$L.stale.$$"; sleep 1
    lock_mine || { echo "lane-driver: lost the takeover of $L to another driver" >&2; exit 75; }
    echo "lane-driver: took over $L — its driver stopped renewing it over five minutes ago" >&2
  else echo "$$" > "$L/pid"; fi
  trap 'lock_drop' EXIT; trap 'lock_drop; exit 143' TERM INT HUP   # explicit: the holder removes its lock on a kill it can trap
  [ "$DRV_SIG" = 0 ] || { lock_drop; exit 143; }   # a signal held during the takeover
}

# --- setup: the ledger, the runs folder, the board config ------------------------------------------------------------
drv_setup() {
  local cfgf
  LDIR="$(relayed_call ledger.sh dir drv_call "$LEDGER" dir)" || exit 1
  # FR-012 (review round 2 B2): a board with no ledger folder yet has no entries — idle, not a lock that cannot be made
  [ -d "$LDIR" ] || { echo idle; exit 0; }
  # the launcher's RUNDIR rule (session-launch.sh): the same folder, so the trace sits beside the runs it launched
  RUNDIR="${XDG_CACHE_HOME:-$HOME/.cache}/hefesto/runs/$(printf '%s' "$LDIR" | cksum | cut -d' ' -f1)"
  mkdir -p "$RUNDIR" && chmod 700 "$RUNDIR" 2>/dev/null || die "lane-driver: cannot create $RUNDIR for the trace"
  TRACE="$RUNDIR/driver.trace"; ( umask 077; touch "$TRACE" ) && chmod 600 "$TRACE" || die "lane-driver: cannot write $TRACE"
  drv_trace "$LEDGER" dir; trace_trim   # the dir call ran before the trace had a path
  cfgf="$(relayed_call ledger.sh board drv_call "$LEDGER" board | relayed_call jq board jq -r '.config // empty')" || die "lane-driver: ledger.sh board failed — the board could not be resolved"
  RUN_CAP=2; MAX_BUILDERS=1   # claim's defaults (ledger.sh), read from the same resolved board config
  if [ -n "$cfgf" ] && [ -f "$cfgf" ]; then
    RUN_CAP="$(relayed_call jq 'board config' jq -r '.orchestrate.max_concurrent_runs // 2' "$cfgf")" || die "lane-driver: $(cfg_q "$cfgf" 300) is not valid JSON"
    MAX_BUILDERS="$(relayed_call jq 'board config' jq -r '.orchestrate.max_builders // 1' "$cfgf")" || die "lane-driver: $(cfg_q "$cfgf" 300) is not valid JSON"
  fi
  [[ "$RUN_CAP" =~ ^[1-8]$ ]] || die "lane-driver: orchestrate.max_concurrent_runs must be a whole number from 1 to 8 (got '$(cfg_q "$RUN_CAP")')"
  [[ "$MAX_BUILDERS" =~ ^[1-8]$ ]] || die "lane-driver: orchestrate.max_builders must be a whole number from 1 to 8 (got '$(cfg_q "$MAX_BUILDERS")')"
  L="$LDIR/driver.lock"
}

# --- the state: in-flight children, the busy set, the ✖ list (strings — bash 3.2 has no associative arrays) -----------
CHILDREN=""   # "pid|kind|id|seq" records
BUSY=""       # "id:stamp" tokens (FR-006)
FAILED=""     # ids this driver never launches again (FR-007)
SEQ=0; EARLY=0; NEXT_AT=0; LAUNCHED=0; DRV_ERR=""
PAUSED=""     # the board-wide pause's line, read once per pass (board-pause FR-014, HEF-72)
SAID=""       # the pause line already printed
HELD=0        # 1: this pass would have launched something, and the pause held it
in_words() { case " $2 " in *" $1 "*) return 0 ;; esac; return 1; }   # in_words <word> <list>
inflight_ids() { local r; for r in $CHILDREN; do r="${r#*|}"; r="${r#*|}"; printf '%s ' "${r%%|*}"; done; }
busy_stamp() { local t; for t in $BUSY; do [ "${t%%:*}" = "$1" ] && { echo "${t#*:}"; return 0; }; done; return 1; }
busy_del() { local t n=""; for t in $BUSY; do [ "${t%%:*}" = "$1" ] || n="$n $t"; done; BUSY="${n# }"; }
busy_add() { busy_del "$1"; BUSY="${BUSY:+$BUSY }$1:$2"; }
busy_young() { local s; s="$(busy_stamp "$1")" || return 1; [ $(( $(date +%s) - s )) -lt "$INTERVAL" ]; }
busy_prune() { # at pass start: an id that is no longer a candidate (owned, blocked, out of the stages) leaves the set
  local t keep=""
  for t in $BUSY; do
    jq -e --arg i "${t%%:*}" 'any(.[]; .id == $i and .owner == null and .blocked_on == null
      and (.phase == "queued" or .phase == "intake" or .phase == "tasks" or .phase == "implement" or .phase == "verify"))' <<<"$ALL" >/dev/null \
      && keep="$keep $t"
  done
  BUSY="${keep# }"
}
skip_csv() { # in-flight, ✖ and busy-too-young ids, for next --skip
  local i out=""
  for i in $(inflight_ids) $FAILED; do out="$out,$i"; done
  for i in $BUSY; do busy_young "${i%%:*}" && out="$out,${i%%:*}"; done
  echo "${out#,}"
}

# --- reading the pass's lists (ACTIVE = list --active, ALL = list) ----------------------------------------------------
repo_of() { jq -r --arg i "$1" '[.[] | select(.id == $i) | (.repo // "")][0] // ""' <<<"$ALL"; }
live_runs() { jq '[.[] | select(.owner.pid != null and .owner.stale != true)] | length' <<<"$ACTIVE"; }   # launched owners
owners_in_repo() { # $1 owner role, $2 repo → live owners of that role in the repo (claim's per-repository count)
  jq --arg r "$1" --arg p "$2" '[.[] | select(.owner != null and .owner.stale != true and .owner.role == $r and (.repo // "") == $p)] | length' <<<"$ACTIVE"
}
unclaimed_children() { # $1 kind or any, $2 repo or any → this driver's in-flight children whose entry shows no owner yet
  local r kind id n=0
  for r in $CHILDREN; do
    IFS='|' read -r _ kind id _ <<<"$r"
    [ "$1" = any ] || [ "$kind" = "$1" ] || continue
    [ "$2" = any ] || [ "$(repo_of "$id")" = "$2" ] || continue
    jq -e --arg i "$id" 'any(.[]; .id == $i)' <<<"$ACTIVE" >/dev/null || n=$((n + 1))
  done
  echo "$n"
}
slots_taken() { echo $(( $(owners_in_repo "$1" "$3") + $(unclaimed_children "$2" "$3") )); }   # $1 role, $2 kind, $3 repo
verify_candidate() { # the first unowned, unblocked phase-verify entry with no child of ours, not ✖, not busy-too-young
  local id
  for id in $(jq -r '.[] | select(.phase == "verify" and .owner == null and .blocked_on == null and (.item_kind // "") != "op") | .id' <<<"$ALL"); do
    in_words "$id" "$(inflight_ids) $FAILED" && continue
    busy_young "$id" && continue
    echo "$id"; return 0
  done
  return 1
}
entry_digest() { drv_call "$LEDGER" show "$1" 2>/dev/null | cksum; }   # FR-007: content, not `updated` (1 s resolution)

# --- children (FR-005, FR-013; plan Sketch 3) ------------------------------------------------------------------------
run_launch() { # $1 role, $2 id, $3 seq → the launcher's exit; writes role, rc, err file, digest before — one per line
  local err d rc
  err="$RUNDIR/$2.driver.$1.$(date -u +%Y%m%dT%H%M%SZ).$3.err"; d="$(entry_digest "$2")"
  echo "launch $1 $2"
  drv_call "$SL" "$1" "$2" >/dev/null 2>"$err"; rc=$?
  # one value per line (review B4): the err path holds a space when the runs folder does, and cksum's digest always does
  printf '%s\n%s\n%s\n%s\n' "$1" "$rc" "$err" "$d" > "$CHDIR/$3.res" 2>/dev/null
  ls -1t "$RUNDIR/$2".driver.*.err 2>/dev/null | sed -n '6,$p' | while IFS= read -r old; do rm -f "$old"; done   # the last five per item
  return "$rc"
}
build_child() { # $1 id, $2 seq: implement, then — exit 0, the entry at verify unblocked, the lock still ours — verify
  local st
  run_launch implement "$1" "$2" || return $?
  st="$(drv_call "$LEDGER" show "$1" 2>/dev/null | jq -r '.phase + "/" + (.blocked_on.kind // "")')"
  [ "$st" = "verify/" ] || return 0
  lock_mine || return 0   # FR-013: stopped or taken over — no verify; the next driver's verify candidate picks it up
  # board-pause FR-014: a pause that came while it was built holds the chained verify too; the next pass says so. 3 = not paused
  drv_call "$LEDGER" paused >/dev/null 2>&1; [ $? -eq 3 ] || { : > "$CHDIR/held"; return 0; }
  run_launch verify "$1" "$2"
}
pause_read() { # → 0 with PAUSED the line in force, or ""; 1 with DRV_ERR when the record cannot be read, never "no pause"
  local out rc=0
  out="$(drv_call "$LEDGER" paused 2>"$CHDIR/paused.err")" || rc=$?
  case "$rc" in
    0) PAUSED="$(cfg_q "$out" 1500)" ;;
    3) PAUSED="" ;;
    *) relay_err ledger.sh paused "$CHDIR/paused.err"; DRV_ERR="lane-driver: ledger.sh paused exited $rc"; return 1 ;;
  esac
  [ -z "$PAUSED" ] || [ "$PAUSED" = "$SAID" ] || printf '%s\n' "$PAUSED"
  SAID="$PAUSED"
}
launch_kind() { # $1 kind (verify|build|plan), $2 id → a background child (or, --dry-run, the line only)
  # board-pause FR-014: held here, after every limit and ✖ was applied, so "held" is exactly "would have been launched now"
  [ -z "$PAUSED" ] || { HELD=1; return 0; }
  local role="$1"; [ "$1" != build ] || role=implement
  LAUNCHED=1; SEQ=$((SEQ + 1))
  if [ "$DRY" = 1 ]; then echo "launch $role $2 (dry run)"; CHILDREN="${CHILDREN:+$CHILDREN }dry|$1|$2|$SEQ"; return 0; fi
  if [ "$1" = build ]; then ( trap - EXIT TERM INT HUP; build_child "$2" "$SEQ" ) &
  else ( trap - EXIT TERM INT HUP; run_launch "$role" "$2" "$SEQ" ) & fi
  CHILDREN="${CHILDREN:+$CHILDREN }$!|$1|$2|$SEQ"
}
fail_add() { # $1 id, $2 rc, $3 err file → never launched again by this driver, reported ✖
  FAILED="${FAILED:+$FAILED }$1"
  printf '✖ %s · exit %s — %s\n' "$1" "$2" "$(head -n 1 "$3" 2>/dev/null | clean_lines 500)" >> "$CHDIR/failed"   # one line: no CR (round 3 B1), no ESC or VT
}
child_exit() { # $1 "pid|kind|id|seq" of an exited child → its code handled (FR-006, FR-007)
  local pid kind id seq rc role err="" dig=""
  IFS='|' read -r pid kind id seq <<<"$1"
  wait "$pid"; rc=$?
  role="$kind"; [ "$kind" != build ] || role=implement
  [ ! -f "$CHDIR/$seq.res" ] || { IFS= read -r role; IFS= read -r _; IFS= read -r err; IFS= read -r dig; } < "$CHDIR/$seq.res"   # the code is wait's; the file names the last launch
  echo "exit $role $id $rc"
  case "$rc" in
    0)  busy_del "$id"; EARLY=1 ;;
    75) busy_add "$id" "$(date +%s)"; echo "busy $id — retry in ${INTERVAL}s"   # never EARLY: one launch per interval
        [ "$NEXT_AT" -ge $(( $(date +%s) + INTERVAL )) ] || NEXT_AT=$(( $(date +%s) + INTERVAL )) ;;
    *)  busy_del "$id"; EARLY=1; [ -z "$err" ] || relay_err "$role" "$id" "$err"
        if [ -n "$dig" ] && [ "$(entry_digest "$id")" = "$dig" ]; then fail_add "$id" "$rc" "$err"; fi ;;
  esac
}
children_poll() { # the exited children handled; CHILDREN keeps the live ones (kill -0: they are this shell's own)
  local r keep=""
  for r in $CHILDREN; do
    if kill -0 "${r%%|*}" 2>/dev/null; then keep="$keep $r"; else child_exit "$r"; fi
  done
  CHILDREN="${keep# }"
}

# --- the pass (FR-002, FR-004, FR-004a; plan Sketch 2) ----------------------------------------------------------------
drv_list() { # $1 the variable to fill, then list's flags → 0, or DRV_ERR and 1 (a failing list is an error, never "none")
  local v="$1" out; shift   # not $(drv_list …): DRV_ERR set in a command substitution would be lost with its subshell
  if out="$(drv_call "$LEDGER" list "$@" 2>"$CHDIR/list.err")"; then printf -v "$v" '%s' "$out"; return 0; fi
  # driver-stderr-relay FR-003: DRV_ERR is the driver's own text only; the helper's goes out through relay_err
  relay_err ledger.sh "list${*:+ $*}" "$CHDIR/list.err"; DRV_ERR="lane-driver: ledger.sh list${*:+ $*} failed"; return 1
}
pick() { # $1 stage, $2 owner role, $3 per-repository limit → 0 launched; 1 not (DRV_ERR set on a ledger error)
  local id rc
  id="$(drv_call "$LEDGER" next --stage "$1" --skip "$(skip_csv)" 2>"$CHDIR/next.err")"; rc=$?
  case "$rc" in 0) ;; 3) return 1 ;; *) relay_err ledger.sh "next --stage $1" "$CHDIR/next.err"; DRV_ERR="lane-driver: ledger.sh next --stage $1 exited $rc"; return 1 ;; esac
  [ "$(slots_taken "$2" "$1" "$(repo_of "$id")")" -lt "$3" ] || return 1   # claim's per-repository stage limit
  launch_kind "$1" "$id"
}
drive_pass() { # one pass: reap, the lists, then at most one launch per kind while there is room → 0, or 1 with DRV_ERR
  local room id out
  LAUNCHED=0; HELD=0; DRV_ERR=""
  [ "$DRY" = 1 ] || lock_renew   # no pass launches anything without first proving it holds the lock
  trace_trim
  if [ "$DRY" = 0 ]; then
    out="$(drv_call "$LEDGER" reap 2>"$CHDIR/reap.err")" || { relay_err ledger.sh reap "$CHDIR/reap.err"; DRV_ERR="lane-driver: ledger.sh reap failed — nothing launched"; return 1; }
    [ -z "$out" ] || printf '%s\n' "$out"
  fi
  drv_list ACTIVE --active || return 1
  drv_list ALL || return 1
  busy_prune
  pause_read || return 1
  room=$(( RUN_CAP - $(live_runs) - $(unclaimed_children any any) ))
  [ "$room" -gt 0 ] || return 0
  if id="$(verify_candidate)"; then launch_kind verify "$id"; room=$((room - 1)); fi
  [ "$room" -gt 0 ] || return 0
  if pick build implement "$MAX_BUILDERS"; then room=$((room - 1)); fi
  [ -z "$DRV_ERR" ] || return 1
  [ "$room" -gt 0 ] || return 0
  pick plan plan 1
  [ -z "$DRV_ERR" ] || return 1
  return 0
}

# --- the loop, the stop rule and the report (FR-001, FR-006, FR-012) -------------------------------------------------
held_after() { # --once has no next pass: a chained verify held while its build ran is told here → 1 with DRV_ERR as in a pass
  [ -e "$CHDIR/held" ] || return 0
  HELD=1; pause_read
}
should_stop() { [ "$HELD" = 0 ] && [ "$LAUNCHED" = 0 ] && [ -z "$CHILDREN" ] && [ -z "$BUSY" ] && [ "$(live_runs)" = 0 ]; }
wait_round() { # 1 s steps until a non-75 child exit (EARLY) or NEXT_AT; the lock renewed every 5 s
  local n=0
  EARLY=0
  while :; do
    children_poll
    [ "$EARLY" = 0 ] || return 0
    [ "$(date +%s)" -lt "$NEXT_AT" ] || return 0
    sleep 1; n=$((n + 1))
    [ $((n % 5)) -ne 0 ] || lock_renew
  done
}
wait_all() { # --once: the pass's children to their end, the lock renewed every 5 s
  local n=0
  children_poll
  while [ -n "$CHILDREN" ]; do
    sleep 1; n=$((n + 1)); [ $((n % 5)) -ne 0 ] || lock_renew
    children_poll
  done
}
report() { # one line per entry waiting on a person or on deploy, then the ✖ lines; exit 0, or 1 when only ✖ remain
  local all="" lines
  drv_list all || die "$DRV_ERR"
  trace_trim   # after the driver's last traced call, no child left: the trim a busy pass skipped (review round 3 B3)
  # review round 3 B1 (FR-012): every value is entry data a worker can write (record --pr takes a newline) — control
  # characters become spaces, so one entry is always one line and no value forges a ⏸ line the orchestrator acts on
  lines="$(jq -r 'def one: tostring | explode | map(if . < 32 or . == 127 then 32 else . end) | implode;
    .[] | select((.item_kind // "") != "op" and .terminal == null
      and ((.phase // "") as $p | ["merged", "released", "dropped", "folded", "superseded"] | any(. == $p) | not))
    | if .blocked_on != null then "⏸ \(.id | one) · \(.blocked_on.kind | one)" + (if (.blocked_on.reason // "") != "" then " — \(.blocked_on.reason | one)" else "" end)
      elif .phase == "pr" then "▷ \(.id | one) · awaiting deploy (PR \((.pr.url // "none") | one))" else empty end' <<<"$all")" \
    || die "lane-driver: the ledger list could not be read for the stop report"
  [ -z "$lines" ] || printf '%s\n' "$lines"
  [ ! -s "$CHDIR/failed" ] || cat "$CHDIR/failed"
  [ -n "$lines" ] || [ -s "$CHDIR/failed" ] || [ -n "$BUSY" ] || [ "$HELD" = 1 ] || echo idle
  [ -n "$lines" ] || [ ! -s "$CHDIR/failed" ] || [ "$HELD" = 1 ] || exit 1   # HELD: only a pause keeps an item, so not only ✖ remain
  exit 0
}
drive() {
  while :; do
    NEXT_AT=$(( $(date +%s) + INTERVAL ))
    drive_pass || { echo "$DRV_ERR" >&2; exit 1; }
    if [ "$ONCE" = 1 ]; then wait_all; held_after || { echo "$DRV_ERR" >&2; exit 1; }; break; fi
    should_stop && break
    wait_round
  done
  report
}

mk_chdir() { CHDIR="$(mktemp -d "$RUNDIR/driver.XXXXXX")" || die "lane-driver: cannot create a scratch folder in $RUNDIR"; }
drv_setup
if [ "$DRY" = 1 ]; then mk_chdir; trap 'rm -rf "$CHDIR"' EXIT; drive_pass || die "$DRV_ERR"; exit 0; fi
lock_take
mk_chdir   # after the lock (review round 2 S1): a start refused with 75 leaves no scratch folder behind
drive
