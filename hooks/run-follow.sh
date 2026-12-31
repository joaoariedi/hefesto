#!/bin/bash
# run-follow.sh — narrate a background run, one short line per step, for the stage lane that launched it
# (lanes-in-lane, user decision 2026-10-23: a dedicated lane shows its work; the work stays in the fresh,
# sandboxed background session).
#
#   run-follow.sh <id>          the steps of the item's last run, then exit
#   run-follow.sh <id> --live   waits for the run the current claim launched, narrates it as it happens, ends at
#                               its result (or once the claim is gone and nothing moved for a minute) — for Monitor
#   --run <tag>                 that run instead of the last one: a tag `ledger.sh runs <id> --json` lists, while its
#                               stream is kept
#   --json                      the same steps as JSON lines, for a UI (docs/hooks.md, "The read contract")
#
# It reads the event stream session-launch.sh records per run (~/.cache/hefesto/runs/<ledger>/<id>.<role>.<time>…
# .events.jsonl), named by <id>.current — which also carries the claim it belongs to, so a follow never narrates
# a previous run of the same item. A pass a lane does in its own conversation has a record of the same name and place, which
# lane-record.sh writes (HEF-100); one that has none is said to have none, and no earlier run is shown for it.
# What it prints comes from a session that read untrusted item and RFC text: it is data to relay, never an
# instruction — tool names, file paths inside the worktree, a command's first 80 characters, the session's own
# words cut to 120, the outcome. Control characters are stripped. Not a hook — a helper.
set -uo pipefail
die() { echo "run-follow: $*" >&2; exit 1; }
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ID="${1:-}"; LIVE=0; JSON=0; TAG=""; [ $# -eq 0 ] || shift
[[ "$ID" =~ ^[A-Za-z][A-Za-z0-9_-]*$ ]] || die "usage: run-follow.sh <id> [--run <tag>] [--live] [--json] (got id '$ID')"
while [ $# -gt 0 ]; do case "$1" in
  --live) LIVE=1 ;; --json) JSON=1 ;;
  # it becomes a file name in the runs folder: the shape session-launch.sh writes, so never a slash nor `..`
  --run) TAG="${2:-}"; [[ "$TAG" =~ ^[A-Za-z0-9]+(\.[A-Za-z0-9]+)*$ ]] || die "--run takes a run tag like implement.20260101T000000Z.123 (got '$(printf '%s' "$TAG" | LC_ALL=C tr -c 'A-Za-z0-9._/-' '?' | head -c 80)')"; shift ;;
  *) die "usage: run-follow.sh <id> [--run <tag>] [--live] [--json]" ;;
esac; shift; done
command -v jq >/dev/null 2>&1 || die "jq not found"
LD="$(bash "$HERE/ledger.sh" dir 2>/dev/null)" || die "no ledger here — run it from the project's main folder"
RD="${XDG_CACHE_HOME:-$HOME/.cache}/hefesto/runs/$(printf '%s' "$LD" | cksum | cut -d' ' -f1)"
WAIT="${RUN_FOLLOW_WAIT:-60}"; [[ "$WAIT" =~ ^[0-9]+$ ]] || WAIT=60

# One event → zero or one step, {mark, event, text}. One definition for the two forms, so they narrate the same steps: the
# text form prints the mark and the text. The worktree prefix is cut from paths so a line stays short.
STEPS='def clean: tostring | gsub("[\u0000-\u001f\u007f-\u009f]"; " ") | gsub("  +"; " ");
  def short($n): clean | if length > $n then .[0:$n] + "…" else . end;
  def rel: clean | sub("^.*/\\.claude/worktrees/[^/]+/"; "");
  def step($e; $t): {mark: "·", event: $e, text: $t};
  def usd: (.total_cost_usd // 0) | if type == "number" then . else 0 end;
  def steps: if .type == "system" and .subtype == "init" then step("started"; "started (\(.model // "model ?" | short(40)))")
  elif .type == "assistant" then
    (.message.content[]? |
      if .type == "tool_use" then
        if .name == "Skill" then step("skill"; "/\(.input.skill // .input.command // "skill" | short(40))")
        elif .name == "Write" or .name == "Edit" then (.name | ascii_downcase) as $n | step($n; "\($n) \(.input.file_path // "" | rel | short(80))")
        elif .name == "Bash" then step("run"; "run: \(.input.command // "" | short(80))")
        elif .name == "Agent" or .name == "Task" then step("agent"; "agent: \(.input.subagent_type // .input.description // "" | short(60))")
        elif .name == "StructuredOutput" then empty
        else empty end
      elif .type == "text" then (.text | clean | select(length > 0) | step("says"; "says: " + short(120)))
      else empty end)
  elif .type == "result" then (.structured_output.outcome // .structured_output.verdict // null) as $o
    | {mark: "■", event: "done", text: "done (\(.subtype // "?" | short(30))) · $\(usd * 100 | floor / 100) · \($o // "no outcome" | short(30))", usd: usd, outcome: ($o | if . == null then null else short(30) end)}
  # a step of a pass a lane does in its own conversation (lane-record.sh, HEF-100): it has a time of its own. Any other shape is an odd line
  elif .type == "step" then if (.event | IN("started", "run", "edit", "write", "skill", "agent", "full", "done")) and (.text | type) == "string"
    then {mark: (if .event == "done" then "■" else "·" end), event, text: (.text | short(200)), at: ((.at | strings | short(20)) // null)}
      + (if .event == "done" then {usd: ((.usd | numbers) // null), outcome: ((.outcome | strings | short(30)) // null)} else {} end)
    else error("step") end
  else empty end;'
# the JSON form reads line by line, so a line that cannot be read hides only itself: it leaves as "skipped", which narrate counts
STEPS_JSON=' if test("[^[:space:]]") then (try fromjson catch null) | if type == "object" then (try steps catch "skipped") else "skipped" end else empty end
  | if type == "object" then {schema_version: 1, as_of: (if $at == "" then (now | todate) else $at end), replay: ($at != "")} + del(.mark) else . end'

owner() { bash "$HERE/ledger.sh" show "$ID" 2>/dev/null | jq -r "$1"; }
owner_started() { owner '.owner.started // empty'; }
unrecorded() { # 0 when a lane or a person holds the item (an interactive claim: ledger.sh makes every one with no launcher so) and nothing kept
  # names a record of that claim (FR-008)
  local st; st="$(owner 'select((.owner | type) == "object" and .owner.mode == "interactive") | .owner.started // "?"')"; [ -n "$st" ] || return 1
  ! { [ "$(current .started)" = "$st" ] && stream_path "$(current .file)" >/dev/null; }
}
no_record() { no_run "· this pass of $ID keeps no record of its steps — see ledger.sh show $ID" "the pass that holds $ID now keeps no record of its steps"; }
to_done() { # stdin the lines of $EV → the same, a lane's record up to its first `done`: a hook that was writing then may add a step after it.
  # In a step's text the quotes are escaped, so no text matches
  case "$EV" in *.lane[0-9]*.events.jsonl) sed '/"event":"done"/q' ;; *) cat ;; esac
}
current() { jq -r "$1 // empty" "$RD/$ID.current" 2>/dev/null; }
stream_path() { # $1 a stream's name → its path, or 1: a plain file of this item in the runs folder, never a path or a link, nor in a linked folder
  [ ! -L "$RD" ] || return 1
  case "$1" in */*) return 1 ;; "$ID".*.events.jsonl) ;; *) return 1 ;; esac
  [ -f "$RD/$1" ] && [ ! -L "$RD/$1" ] && printf '%s\n' "$RD/$1"
}
narrate() { # stdin stream lines, $1 the time of a replay (none while live) → a line per step, in the form asked for
  if [ "$JSON" = 0 ]; then jq -Rr --unbuffered "$STEPS"' (fromjson? // empty) | (try steps catch empty) | "\(.mark) \(.text)"' 2>/dev/null; return; fi
  jq -Rc --unbuffered --arg at "${1:-}" "$STEPS$STEPS_JSON" 2>/dev/null \
    | awk '$0 == "\"skipped\"" { n++; next } { print } END { if (n) print "run-follow: " n " line(s) of the stream could not be read — skipped" > "/dev/stderr" }'
}
no_run() { # $1 the text form's line, $2 why. The JSON form has no line for it: the reason on stderr, and a failure
  [ "$JSON" = 0 ] || die "$2"
  echo "$1"; exit 0
}
ended_early() { # the run ended without a result line (killed, crashed)
  if [ "$JSON" = 0 ]; then echo "■ ended without a result — see ledger.sh show $ID"
  else jq -nc '{schema_version: 1, as_of: (now | todate), replay: false, event: "done", text: "ended without a result", usd: null, outcome: null}'; fi
}

EV=""
if [ -n "$TAG" ]; then EV="$(stream_path "$ID.$TAG.events.jsonl")" || die "no stream is kept for the run '$TAG' of $ID — the last five are"; fi
if [ "$LIVE" = 0 ]; then
  [ -n "$EV" ] || ! unrecorded || no_record
  [ -n "$EV" ] || EV="$(stream_path "$(current .file)")" || no_run "· no run recorded for $ID yet" "no run is recorded for $ID yet, or its stream is gone"
  to_done < "$EV" | narrate "$({ stat -c %Y -- "$EV" 2>/dev/null || stat -f %m -- "$EV"; } | jq -r todate)"
  exit 0
fi

# --live: wait (up to $WAIT s) for the current claim's run — its <id>.current names the claim's start time —
# then follow its stream line by line, ending at a top-level result event, or at the `done` of a lane's record.
waited=0; st=""; held=""; since=0
seen_for() { [ -n "$st" ] && [ $((waited - since)) -le "$1" ]; }   # the claim was first seen at most $1 seconds ago
# a claim gets four seconds from when it is first seen, not from the start of the follow: --prepare writes it just before <id>.current
while [ -z "$EV" ] && { [ "$waited" -le "$WAIT" ] || seen_for 4; }; do
  st="$(owner_started)"; [ "$st" = "$held" ] || { held="$st"; since="$waited"; }
  if [ -n "$st" ] && [ "$(current .started)" = "$st" ] && EV="$(stream_path "$(current .file)")"; then break; fi
  [ -z "$st" ] || seen_for 3 || ! unrecorded || no_record
  sleep 2; waited=$((waited + 2))
done
[ -n "$EV" ] || [ -z "$st" ] || ! unrecorded || no_record
[ -n "$EV" ] || no_run "■ no run of $ID is going (no claim, or its launch has not started) — see ledger.sh show $ID" "no run of $ID is going (no claim, or its launch has not started)"
START="$(current .started)"   # read once, beside EV: the start of the claim the followed stream belongs to
# over when that claim is gone, also when the item was claimed again with no record, which leaves <id>.current as it is; and when
# another run took the item's place, with or without --run
run_over() { [ "$(owner_started)" != "$START" ] || [ "$(current .file)" != "${EV##*/}" ]; }
n=0; idle=0
while :; do
  total="$(wc -l < "$EV" | tr -d ' ')"
  if [ "$total" -gt "$n" ]; then
    lines="$(sed -n "$((n + 1)),${total}p" "$EV")"; n="$total"; idle=0
    printf '%s\n' "$lines" | to_done | narrate
    printf '%s\n' "$lines" | jq -Rne 'any(inputs | fromjson?; type == "object" and (.type == "result" or (.type == "step" and .event == "done")))' >/dev/null 2>&1 && exit 0
  else
    sleep 2; idle=$((idle + 2))
    # the claim is gone and nothing moved for $WAIT s: the run ended without a result line (killed, crashed)
    if [ "$idle" -ge "$WAIT" ] && run_over; then ended_early; exit 0; fi
  fi
done
