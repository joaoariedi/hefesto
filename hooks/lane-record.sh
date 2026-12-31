#!/bin/bash
# lane-record.sh — PreToolUse, asynchronous: one short step per tool call into the record of the pass this session holds
# (lane-record, HEF-100). lane-record-lib.sh says what a step may show, and why.
#
# PreToolUse and not PostToolUse: a test run of ten minutes must show while it runs. A call that is then denied leaves its step
# too: the step says what the lane asked for. It prints nothing, calls no git, no network and no ledger.sh, and always exits 0.
# With no pass open it only gives its sign of life, which --prepare asks for (FR-012).
set -uo pipefail
[ -z "${HEFESTO_WORKER:-}" ] || [ "$HEFESTO_WORKER" = 0 ] || exit 0   # a launched worker has its stream (NR-004)
LRL="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lane-record-lib.sh"; [ -f "$LRL" ] || exit 0
# shellcheck source=hooks/lane-record-lib.sh
. "$LRL"
IN="$(cat)"; SID="$(jq -r '.session_id | strings' <<<"$IN" 2>/dev/null)"
lr_sid_ok "$SID" && [ -f "$(lr_sessions)/$SID.json" ] || exit 0       # not a session of a set-up project
touch "$(lr_sessions)/$SID.alive.json" 2>/dev/null                    # touch, not `: >`, moves the time on every filesystem
while IFS= read -r P; do
  lr_claim_holds "$P" || continue
  EV="$(lr_event_file "$P")" || break   # the pass prepared last keeps no record: its steps are not an earlier pass's
  LINE="$(jq -c --arg wt "$(lr_worktree "$P")" "$LR_STEP_JQ" <<<"$IN" 2>/dev/null)"
  [ -z "$LINE" ] || lr_append "$EV" "$LINE"
  break   # nothing tells which item a call is for: the pass prepared last gets it
done < <(lr_session_passes "$SID")
exit 0
