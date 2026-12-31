#!/bin/bash
# ledger-priority.sh — the hand-out order and its steering (next-priority, HEF-40), SOURCED by ledger.sh; never run on
# its own (ledger.sh is past the 500-code-line limit). Uses ledger.sh's globals and helpers: DIR, HERE, BCTX, ID, STAGE,
# LANE, FILES, REVIEWED, RBY, DKIND, die, entry, claim_lock, is_external, repo_names, project_config, in_lanes_session,
# session_file, DONE_PHASES and JQ_LIVE_OWNER (ledger-lifecycle.sh), resolve_lane_map / resolve_lane_repos (lane-lib.sh),
# decider_gate_person_only / decider_json (ledger-autonomy.sh), register_item (ledger-lanes.sh).
#
#   register  an existing entry's steering — .priority, .board_pos, .lane_affinity — follows the board (FR-005); a new
#             entry is born with it (FR-004); `register --board` does the whole board in one call (FR-016)
#   next      plan/build order: the person's next-up list, then priority, column, index, age, id (FR-007); a build
#             lane is offered only its own items (FR-012..014); --all prints the whole order (FR-015)
#   prioritize  the person pins an id into the next-up list (FR-008, FR-009)
# This is ROUTING, not enforcement (plan review 2 #4): it decides what `next` offers a lane; claims are unchanged.
# One part is enforced: pause | resume | paused, the board-wide pause (board-pause, HEF-72), which `claim` obeys.

steer_safe() { local n="${1//[^A-Za-z0-9._-]/?}"; printf '%s' "${n:0:32}"; }            # a name from board text
steer_safe_text() { local n="${1//[^A-Za-z0-9 ._:()-]/?}"; printf '%s' "${n:0:120}"; }  # a reason from board text

# --- the lane map and the caller (FR-011, FR-013, FR-014) ---------------------------------------------------------------
EMPTY_OBJ='{}'
lane_map() { # → {name: role}: setup's pinned copy when set (no lane can change it), else resolved from the config
  if [ -n "${HEFESTO_LANE_MAP:-}" ]; then
    jq -ce 'if type == "object" then . else error("not an object") end' <<<"$HEFESTO_LANE_MAP" 2>/dev/null \
      || die "ledger: HEFESTO_LANE_MAP in the settings env is not a JSON object — run hefesto-setup.sh --lanes again"
    return 0
  fi
  local m; m=$(resolve_lane_map "$(project_config 2>/dev/null)" "$(jq -r '.board_top // empty' <<<"$BCTX")" 2>&1) \
    || die "ledger: the lane names in the board config: ${m#jq: error*: }"
  printf '%s\n' "$m"
}
lane_repos() { # → {lane: [repo, …]}: the pinned HEFESTO_LANE_REPOS in a lanes project (never the lane-writable config)
  if [ "${HEFESTO_LANES:-}" = 1 ]; then
    [ -n "${HEFESTO_LANE_REPOS:-}" ] || die "ledger next: this lanes project has no HEFESTO_LANE_REPOS in its settings — a project set up before this release: run hefesto-setup.sh --lanes again"
    jq -ce 'if type == "object" then . else error("not an object") end' <<<"$HEFESTO_LANE_REPOS" 2>/dev/null \
      || die "ledger next: HEFESTO_LANE_REPOS in the settings env is not a JSON object — run hefesto-setup.sh --lanes again"
    return 0
  fi
  resolve_lane_repos "$(project_config 2>/dev/null)"
}
caller_record() { # → the calling session's record (role, name, lanes, worker), or nothing
  in_lanes_session && cat "$(session_file "$CLAUDE_CODE_SESSION_ID")" 2>/dev/null
  return 0
}
lane_pin_caller() { # LANE (the flag) → LANE, after FR-014's implicit own lane and FR-013's pinning; dies on another lane
  local rec role name
  rec=$(caller_record); [ -n "$rec" ] || rec="$EMPTY_OBJ"
  role=$(jq -r '.role // empty' <<<"$rec"); name=$(jq -r '.name // empty' <<<"$rec")
  if [ -z "$LANE" ] && [ "$role" = build ] && [ "$(jq -r '.worker // false' <<<"$rec")" != true ]; then LANE="$name"; fi
  if [ -n "$LANE" ] && [ -n "$role" ] && [ "$role" != orchestrator ] && [ "$LANE" != "$name" ]; then
    die "ledger next: --lane '$LANE' is not this session ('$(steer_safe "$name")') — a lane takes only its own work"
  fi
  return 0
}
lane_filter_setup() { # STAGE, LANE → LANE, LREP (this lane's repo list or null), MAPPED (every listed repo), or die
  LREP=null; MAPPED='[]'
  lane_pin_caller
  if [ "$STAGE" != build ] || [ -z "$LANE" ]; then LANE=""; return 0; fi   # FR-013: plan/deploy filter nothing
  local lm reps bad
  lm=$(lane_map) || exit 1
  jq -e --arg l "$LANE" '.[$l] == "build"' <<<"$lm" >/dev/null \
    || die "ledger next: --lane '$LANE' is no build lane (the build lanes: $(jq -r '[to_entries[] | select(.value == "build") | .key] | join(", ")' <<<"$lm"))"
  reps=$(lane_repos) || exit 1
  LREP=$(jq -c --arg l "$LANE" '.[$l] // null' <<<"$reps"); MAPPED=$(jq -c '[.[][]] | unique' <<<"$reps")
  if is_external; then
    bad=$(jq -r --argjson b "$(jq -c '.repos // {}' <<<"$BCTX")" '(. // []) | map(select(. as $r | $b | has($r) | not)) | join(", ")' <<<"$LREP")
    [ -z "$bad" ] || die "ledger next: lane $LANE's repo list names $bad, which the board does not feed ($(repo_names))"
  elif [ "$(jq 'length' <<<"$reps")" -gt 0 ]; then
    echo "ledger next: note: repo lists have no effect on an in-repo board (lane $LANE takes every item)" >&2
  fi
}
lane_why() { # → this lane and its repos, for an exit-3 message
  printf 'ledger next: nothing for lane %s (repos: %s)\n' "$LANE" "$(jq -r 'if . == null then "any" else join(", ") end' <<<"$LREP")"
}
# FR-012: the owner: lane wins; else the lane's repo list; a repo in no lane's list is every lane's (never unreachable)
# shellcheck disable=SC2034  # read by ledger.sh next (the build stage's lane filter)
LANE_SEL='($lane == "" or (if (.lane_affinity // null) != null then .lane_affinity == $lane
  else ($lrep == null or ((.repo // "") as $r | ($lrep | index([$r])) != null or ($mapped | index([$r])) == null)) end))'

# --- the hand-out order (FR-007, Sketch 3) -------------------------------------------------------------------------------
# pinned (list order) → priority (null after P9) → column (doing < todo < backlog < none) → index → age → ID_SORT's key
# shellcheck disable=SC2034  # read by ledger.sh next (the hand-out order)
NEXT_ORDER='sort_by([ (.id as $i | ($pin | index([$i])) // 1000000),
  (.priority // 10), ({"doing": 0, "todo": 1, "backlog": 2}[.board_pos.column // ""] // 3),
  (.board_pos.index // 1000000), (.created // ""),
  (.id | (capture("^(?<p>.*?)(?<n>[0-9]+)$") // {p: ., n: "0"}) | [.p, (.n | tonumber)]) ])'
next_jq() { # every jq that evaluates SEL/ORDER in `next` goes through here, so the external paths cannot drift
  jq -rs --argjson pin "${PINJ:-[]}" --arg lane "${LANE:-}" --argjson lrep "${LREP:-null}" --argjson mapped "${MAPPED:-[]}" "$@"
}

# --- the next-up list: $DIR/next-up/list.json (FR-008, FR-010) ------------------------------------------------------------
# A sub-folder: `next` and `list` read every top-level *.json of the ledger as an entry.
nextup_file() { printf '%s/next-up/list.json\n' "$DIR"; }
nextup_read_full() { # → {ids, pins}; a missing file is the empty list, an unreadable or invalid one an error (never "no pins")
  local f; f=$(nextup_file)
  [ -e "$f" ] || { echo '{"ids":[],"pins":[]}'; return 0; }
  jq -ce 'if type == "object" and (.ids | type) == "array" and all(.ids[]; type == "string") and ((.pins // []) | type) == "array"
          then {ids, pins: (.pins // [])} else error("bad shape") end' "$f" 2>/dev/null \
    || die "ledger: the next-up list $f is not valid ({\"ids\": [<id>, …], \"pins\": […]}) — repair or remove it"
}
nextup_read() { local l; l=$(nextup_read_full) || exit 1; jq -c .ids <<<"$l"; }
nextup_prune() { # stdin {ids, pins} → the same with every id whose entry is missing or done dropped (FR-010)
  local j id keep='[]'; j=$(cat)
  while IFS= read -r id; do
    [[ "$id" =~ ^[A-Za-z][A-Za-z0-9_-]*$ ]] && [ -f "$DIR/$id.json" ] || continue
    jq -e --argjson d "$DONE_PHASES" '(.phase // "") as $p | $d | index([$p]) | not' "$DIR/$id.json" >/dev/null 2>&1 || continue
    keep=$(jq -c --arg i "$id" '. + [$i]' <<<"$keep")
  done < <(jq -r '.ids[]' <<<"$j")
  jq -c --argjson k "$keep" '.ids = $k' <<<"$j"
}
nextup_write() { # $1 {ids, pins} → written temp + mv under the caller's claim_lock, pruned first
  local d="$DIR/next-up" t j
  j=$(nextup_prune <<<"$1") || die "ledger: cannot prune the next-up list"
  mkdir -p "$d" 2>/dev/null || die "ledger: cannot create $d"
  t=$(mktemp "$d/.list.XXXXXX") || die "ledger: cannot write in $d"
  if ! jq -e '.updated = (now | todate)' > "$t" 2>/dev/null <<<"$j"; then rm -f "$t"; die "ledger: refusing to write an empty or invalid next-up list"; fi
  mv "$t" "$d/list.json" || { rm -f "$t"; die "ledger: cannot replace $d/list.json"; }
}

# --- prioritize (FR-008, FR-009, Sketch 5) -------------------------------------------------------------------------------
prioritize_cmd() { # prioritize <id> [--first] --reviewed-by-human --by <name> [--decision-kind 2]
  local first=false e l
  ID="${1:-}"; [ -n "$ID" ] || usage; shift
  # shellcheck disable=SC2034  # DKIND is read by decider_gate_person_only and decider_json (ledger-autonomy.sh)
  REVIEWED=0; RBY=""; DKIND=""
  # shellcheck disable=SC2034  # DKIND, as above
  while [ $# -gt 0 ]; do case "$1" in
    --first) first=true ;; --reviewed-by-human) REVIEWED=1 ;; --by) au_by "${2:-}"; shift ;; --decision-kind) DKIND="${2:-}"; shift ;;
    *) die "ledger prioritize $ID: unexpected '$1' (usage: prioritize <id> [--first] --reviewed-by-human --by <name>)" ;; esac; shift; done
  valid_id "$ID" || exit 1
  # kind 2 first: the generic gate words an `--by orchestrator` refusal as kind 4 (ledger-autonomy.sh)
  [ "$REVIEWED" = 1 ] || [ "$RBY" != orchestrator ] || die "ledger prioritize $ID: kind 2: priority is the person's — ask them in a form (--reviewed-by-human --by <their name>)"
  decider_gate_person_only human:priority prioritize
  claim_lock prioritize
  e=$(entry "$ID") || exit 1
  jq -e --argjson d "$DONE_PHASES" '(.phase // "") as $p | $d | index([$p]) | not' <<<"$e" >/dev/null \
    || die "ledger prioritize $ID: it is $(jq -r .phase <<<"$e") — a finished item is not pinned"
  l=$(nextup_read_full) || exit 1
  nextup_write "$(jq -c --arg i "$ID" --argjson f "$first" --argjson dz "$(decider_json)" \
    '.ids |= (map(select(. != $i)) | if $f then [$i] + . else . + [$i] end) | .pins += [{id: $i, at: (now | todate), first: $f} + $dz]' <<<"$l")" || exit 1
  nextup_read | jq -r '.[]'
}

# --- the board-wide pause: $DIR/pause/state.json (board-pause, HEF-72) ----------------------------------------------------
# While it is in force `claim` refuses every role, so no stage run starts; what is already claimed finishes as before.
# A sub-folder, as next-up is. One reader, pause_line, decides "in force" for claim, next, list, the launcher and the
# driver. The reason is cleaned on reading too: a hand-edited record cannot start a second line either (NR-003).
# shellcheck disable=SC2016  # a jq program
PAUSE_JQ='def oneline: explode | map(if . < 32 or (. > 126 and . < 160) or . == 8232 or . == 8233 then 32 else . end) | implode | gsub("  +"; " ") | sub("^ "; "") | sub(" $"; "");
  def when: fromdateiso8601;   # a value that is no UTC time fails the read
  def line: "paused: \(.reason | oneline) (by \(.by | oneline), since \(.at | oneline)\(if .until then ", until \(.until | oneline)" else "" end))";'
pause_file() { printf '%s/pause/state.json\n' "$DIR"; }
nothing_at() { [ ! -e "$1" ] && [ ! -L "$1" ]; }   # a dangling link is something: what it led to is out of reach
above_searchable() { # $1 a folder → 0 when it and each one above it can be searched or is not there: only then "does not exist" is true below
  local p="$1"
  while [ -n "$p" ]; do
    nothing_at "$p" || [ -x "$p" ] || return 1
    case "$p" in */*) p="${p%/*}" ;; *) break ;; esac
  done
}
pause_absent() { # $1 the record, $2 its folder → 0 only when it is certain that no record is there (NR-001)
  nothing_at "$1" || return 1
  above_searchable "$DIR" || return 1
  # no pause/ at all, or a folder that can be searched. A dangling link, or a file in the folder's place, is neither
  nothing_at "$2" || { [ -d "$2" ] && [ -x "$2" ]; }
}
pause_line() { # → 0 and the line in force | 3 none | dies on a damaged record, never "none" (NR-001)
  local f l; f=$(pause_file)
  ! pause_absent "$f" "${f%/*}" || return 3
  l=$(jq -ers "$PAUSE_JQ"' if length == 1 and (.[0] | type == "object" and has("pause") and (.log | type) == "array") then .[0].pause else error("shape") end
      | if . == null then "none"
        elif (.reason | oneline) == "" or (.at | when | not) then error("shape")
        elif .until != null and (.until | when) <= now then "none" else line end' "$f" 2>/dev/null) \
    || die "ledger: the pause record $f is damaged or cannot be read — nothing is claimed until it is repaired or removed"
  [ "$l" != none ] || return 3
  printf '%s\n' "$l"
}
pause_write() { # $1 paused|resumed, [$2 reason, $3 until or ""] → written temp + mv under the caller's claim_lock
  local f d t old='{"pause":null,"log":[]}'; f=$(pause_file); d="${f%/*}"
  [ ! -e "$f" ] || old=$(cat "$f") || die "ledger: cannot read $f"
  mkdir -p "$d" 2>/dev/null || die "ledger: cannot create $d"
  t=$(mktemp "$d/.state.XXXXXX") || die "ledger: cannot write in $d"
  if ! jq -e --arg ev "$1" --arg r "${2:-}" --arg u "${3:-}" --argjson dz "$(decider_json)" '
      ({at: (now | todate)} + $dz) as $who
      | (if $ev == "paused" then {reason: $r, until: (if $u == "" then null else $u end)} else {} end) as $what
      | .pause = (if $ev == "paused" then $what + $who else null end)
      | .log += [{event: $ev} + $what + $who]' > "$t" 2>/dev/null <<<"$old"; then
    rm -f "$t"; die "ledger: refusing to write an empty or invalid pause record"
  fi
  mv "$t" "$f" || { rm -f "$t"; die "ledger: cannot replace $f"; }
}
pause_reason() { # $1 the reason file → one line of 1 to 300 characters, or dies (FR-002)
  local r
  { [ -f "$1" ] && [ -r "$1" ]; } || die "ledger pause: --reason-file '$1' is not a readable file — the reason is shown wherever work is held"
  [ "$(wc -c < "$1" | tr -d ' ')" -le 8192 ] || die "ledger pause: the reason file $1 is over 8 KB — give one line of 1 to 300 characters"
  r=$(jq -Rrs "$PAUSE_JQ oneline" "$1") || die "ledger pause: the reason file $1 could not be read"
  jq -ne --arg r "$r" '($r | length) as $n | $n >= 1 and $n <= 300' >/dev/null \
    || die "ledger pause: the reason must be one line of 1 to 300 characters (got $(jq -nr --arg r "$r" '$r | length'))"
  printf '%s\n' "$r"
}
pause_until() { # $1 the --until value → it with its seconds, or dies (FR-003); an empty one is the sign of a failed $(…)
  local u="$1"
  [[ "$u" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}Z$ ]] && u="${u%Z}:00Z"
  # the round trip checks the form and the date in one: a time jq reads otherwise (31 February as 3 March) comes back changed
  jq -ne --arg u "$u" '($u | fromdateiso8601 | todate) == $u' >/dev/null 2>&1 \
    || die "ledger pause: --until takes a real UTC time, YYYY-MM-DDTHH:MM[:SS]Z (got '$(steer_safe_text "$1")')"
  jq -ne --arg u "$u" '($u | fromdateiso8601) > now' >/dev/null || die "ledger pause: --until $u is not ahead of now — a pause that is over holds nothing"
  printf '%s\n' "$u"
}
pause_cmd() { # pause --reason-file <f> [--until <t>] <decider>
  local rf="" until="" timed=0 r rc=0 args=("$@")
  # shellcheck disable=SC2034  # read by decider_gate and decider_json (ledger-autonomy.sh)
  ID=""; REVIEWED=0; RBY=""; DKIND=""
  # shellcheck disable=SC2034  # as above
  while [ $# -gt 0 ]; do case "$1" in
    --reason-file) rf="${2:-}"; shift ;; --until) timed=1; until="${2:-}"; shift ;;
    --reviewed-by-human) REVIEWED=1 ;; --by) au_by "${2:-}"; shift ;; --decision-kind) DKIND="${2:-}"; shift ;;
    *) usage ;; esac; [ $# -eq 0 ] || shift; done
  # the gate before the file is read: a refused caller learns nothing about it
  decider_gate human:pause pause ${args[@]+"${args[@]}"}
  r=$(pause_reason "$rf") || exit 1
  [ "$timed" = 0 ] || until=$(pause_until "$until") || exit 1
  claim_lock pause   # FR-007: claim's own lock, so once this returns no claim can still slip in
  (pause_line) >/dev/null || rc=$?
  case "$rc" in 0|3) ;; *) exit 1 ;; esac   # a damaged record is never replaced: its log would be lost
  pause_write paused "$r" "$until"
  pause_line || [ $? -eq 3 ]   # 3: an --until one second ahead is over already
}
resume_cmd() { # resume <decider>
  local l rc=0 args=("$@")
  # shellcheck disable=SC2034  # as in pause_cmd
  ID=""; REVIEWED=0; RBY=""; DKIND=""
  # shellcheck disable=SC2034  # as in pause_cmd
  while [ $# -gt 0 ]; do case "$1" in
    --reviewed-by-human) REVIEWED=1 ;; --by) au_by "${2:-}"; shift ;; --decision-kind) DKIND="${2:-}"; shift ;;
    *) usage ;; esac; [ $# -eq 0 ] || shift; done
  decider_gate human:pause resume ${args[@]+"${args[@]}"}
  claim_lock resume
  l=$(pause_line) || rc=$?
  case "$rc" in
    0) pause_write resumed; echo "resumed by $RBY — was $l" ;;
    3) echo "not paused — nothing to clear" ;;
    *) exit 1 ;;
  esac
}
paused_cmd() { [ $# -eq 0 ] || usage; pause_line; }   # exit 0 and the line | 3 not paused | 1 the record cannot be read (FR-011)
pause_refuse_claim() { # $1 id — under claim's lock and before the reaper, which writes other entries (FR-006)
  local l rc=0; l=$(pause_line) || rc=$?
  case "$rc" in 3) return 0 ;; 0) echo "ledger claim $1: $l — nothing claimed" >&2; exit 75 ;; *) exit 1 ;; esac
}
pause_note() { # next and list: the line, or the damaged record's error, on stderr; their own answer is unchanged (FR-012)
  local l; if l=$(pause_line); then printf '%s\n' "$l" >&2; fi
  return 0
}

# --- register: the steering fields (FR-004..006, FR-018, Sketch 2) --------------------------------------------------------
write_entry_steer() { # $1 id; stdin = the entry — write_entry's temp + mv + jq -e, but .updated kept and .steer_at stamped:
  # a reorder rewrites every entry below the moved item, and none of them is today's work (list --today, the daily cap)
  local f="$DIR/$1.json" t
  t=$(mktemp "$DIR/.$1.XXXXXX") || die "ledger: cannot write in $DIR"
  if ! jq -e '.steer_at = (now | todate)' > "$t" 2>/dev/null; then rm -f "$t"; die "ledger: refusing to write empty or invalid JSON for $1"; fi
  mv "$t" "$f" || { rm -f "$t"; die "ledger: cannot replace $f"; }
}
# what plan/build `next` cannot select — owned, blocked, or a phase other than these four — costs no board read
steer_skip() { jq -e "$JQ_LIVE_OWNER"' live_owner or .blocked_on != null or ((.phase // "") | IN("queued","intake","tasks","implement") | not)' <<<"$1" >/dev/null; }
steer_lane_map() { # → the lane map an owner: line is checked against. A project with no lane config whose folder name is
  # no session name has no lanes ({}), never a refusal (review F1: dev registered it); a configured map that is broken refuses
  local c; c=$(project_config 2>/dev/null) || c=""
  if [ -z "${HEFESTO_LANE_MAP:-}" ] && ! jq -e '.orchestrate | has("lanes") or has("lane_prefix") or has("pane_sessions")' "$c" >/dev/null 2>&1; then
    resolve_lane_map "$c" "$(jq -r '.board_top // empty' <<<"$BCTX")" 2>/dev/null || echo "$EMPTY_OBJ"
    return 0
  fi
  lane_map
}
steer_from_board() { # $1 id → {priority, board_pos, lane_affinity, ignored, trusted, why}, or exit 1 (the board said why)
  local j lm="$EMPTY_OBJ" b
  j=$("$HERE/status-board.sh" --item-steer "$1") || exit 1
  if jq -e '(.owners // []) | length > 0' <<<"$j" >/dev/null 2>&1; then lm=$(steer_lane_map) || exit 1; fi  # no owner: no map read
  b=$(jq -r --argjson lm "$lm" '[(.owners // [])[] | select($lm[.] == "build")] | "\(length) \(join(" and "))"' <<<"$j" 2>/dev/null) || b=0
  [ "${b%% *}" -le 1 ] || die "ledger register $1: names ${b%% *} lanes ($(steer_safe_text "${b#* }")) — keep one owner: line"
  jq -ce --argjson lm "$lm" '{priority, board_pos: (if .column != null then {column, index} else null end),
      lane_affinity: ([(.owners // [])[] | select($lm[.] == "build")][0] // null),
      ignored: [(.owners // [])[] | select($lm[.] != "build")], trusted, why}' <<<"$j" \
    || die "ledger register $1: status-board.sh --item-steer answered '$(steer_safe_text "$j")', not its JSON line"
}
steer_apply_trust() { # $1 the entry (or {}), $2 steer_from_board's line → untrusted text keeps the entry's own steering (FR-018)
  jq -c --argjson e "$1" 'if .trusted then . else .priority = ($e.priority // null) | .lane_affinity = ($e.lane_affinity // null) | .ignored = null end' <<<"$2"
}
steer_note() { # $1 the steer line → "; owner: '…' is not a build lane — ignored" and/or "; steering not applied: …"
  local ig why
  while IFS= read -r ig; do
    [ -z "$ig" ] || printf "; owner: '%s' is not a build lane — ignored" "$(steer_safe "$ig")"
  done < <(jq -r '(.ignored // [])[]' <<<"$1")
  why=$(jq -r 'if .trusted then empty else .why end' <<<"$1")
  [ -z "$why" ] || printf '; steering not applied: %s' "$(steer_safe_text "$why")"
  return 0
}
steer_diff() { # $1 entry, $2 steer line → "priority P3→P1, position todo#4→todo#1, lane none→x"
  jq -r --argjson s "$2" 'def p: if . == null then "none" else "P\(.)" end; def b: if . == null then "none" else "\(.column)#\(.index)" end;
    [ (if .priority != $s.priority then "priority \(.priority | p)→\($s.priority | p)" else empty end),
      (if .board_pos != $s.board_pos then "position \(.board_pos | b)→\($s.board_pos | b)" else empty end),
      (if .lane_affinity != $s.lane_affinity then "lane \(.lane_affinity // "none")→\($s.lane_affinity // "none")" else empty end) ] | join(", ")' <<<"$1"
}
steer_refresh() { # $1 id → one line; exit 1 on a refusal (the entry byte-identical)
  local e s
  e=$(entry "$1") || exit 1
  steer_skip "$e" && { echo "$1 already registered (left untouched)"; return 0; }
  s=$(steer_from_board "$1") || exit 1
  claim_lock register; e=$(entry "$1") || exit 1                     # re-read inside the lock
  steer_skip "$e" && { echo "$1 already registered (left untouched)"; return 0; }   # claimed meanwhile (review 2 #5)
  s=$(steer_apply_trust "$e" "$s")
  if jq -e --argjson s "$s" '.priority == $s.priority and .board_pos == $s.board_pos and .lane_affinity == $s.lane_affinity' <<<"$e" >/dev/null; then
    echo "$1 already registered (left untouched)$(steer_note "$s")"; return 0
  fi
  jq --argjson s "$s" '.priority = $s.priority | .board_pos = $s.board_pos | .lane_affinity = $s.lane_affinity' <<<"$e" | write_entry_steer "$1" || exit 1
  echo "$1 already registered (steering refreshed: $(steer_diff "$e" "$s"))$(steer_note "$s")"
}
steer_new() { # $1 id, $2 the steer file to write → the steer line for a NEW entry (untrusted → nulls); exit 1 on a refusal
  local s; s=$(steer_from_board "$1") || exit 1
  s=$(steer_apply_trust "$EMPTY_OBJ" "$s")
  jq -c '{priority, board_pos, lane_affinity}' <<<"$s" > "$2" || die "ledger register $1: cannot write $2"
  printf '%s\n' "$s"
}
steer_file_check() { # $1 init's --steer-file → {priority, board_pos, lane_affinity} as one line, or dies naming the field
  local j lm
  j=$(jq -ce 'if type == "object" then . else error("x") end' "$1" 2>/dev/null) || die "ledger init $ID: --steer-file $1 is not a JSON object"
  jq -e '.priority == null or ((.priority | type) == "number" and .priority == (.priority | floor) and .priority >= 0 and .priority <= 9)' <<<"$j" >/dev/null \
    || die "ledger init $ID: --steer-file priority must be an integer 0–9 or null (got $(jq -c .priority <<<"$j" | cut -c1-40))"
  jq -e '.board_pos == null or ((.board_pos | type) == "object" and (.board_pos.column | IN("doing","todo","backlog"))
          and (.board_pos.index | type) == "number" and .board_pos.index >= 1 and .board_pos.index == (.board_pos.index | floor))' <<<"$j" >/dev/null \
    || die "ledger init $ID: --steer-file board_pos must be null or {column: doing|todo|backlog, index: 1…} (got $(jq -c .board_pos <<<"$j" | cut -c1-80))"
  if [ "$(jq -r '.lane_affinity // empty' <<<"$j")" != "" ]; then
    lm=$(steer_lane_map) || exit 1
    jq -e --argjson lm "$lm" '(.lane_affinity | type) == "string" and $lm[.lane_affinity] == "build"' <<<"$j" >/dev/null \
      || die "ledger init $ID: --steer-file lane_affinity '$(steer_safe "$(jq -r '.lane_affinity | tostring' <<<"$j")")' is not a build lane of the lane map"
  fi
  jq -c '{priority: (.priority // null), board_pos: (.board_pos // null), lane_affinity: (.lane_affinity // null)}' <<<"$j"
}

# --- register --board (FR-016) --------------------------------------------------------------------------------------------
board_columns() { # → the columns register --board lists: todo, doing, and backlog on a tasks board or a mapped github one
  local c; c=$(project_config 2>/dev/null) || c=""
  printf 'todo\ndoing\n'
  if [ "$(jq -r '.source // "tasks-repo"' "$c" 2>/dev/null)" != github-project ] || jq -e '.columns.backlog // empty' "$c" >/dev/null 2>&1; then echo backlog; fi
}
board_listing() { # → "<column>\t<id>" per listed id, first column wins; exit 1 when a column cannot be listed
  local c l
  for c in $(board_columns); do
    l=$("$HERE/status-board.sh" --list "$c") || die "ledger register --board: the board's $c column could not be listed — nothing registered or refreshed"
    printf '%s\n' "$l" | awk -v c="$c" 'NF { print c "\t" $0 }'
  done | awk -F'\t' '$2 ~ /^[A-Za-z][A-Za-z0-9_-]*$/ && !seen[$2]++'
}
board_orphans() { # $1 the listed ids, one per line → one line per selectable entry none of the columns holds
  local f id
  for f in "$DIR"/*.json; do
    [ -f "$f" ] || continue
    id=$(basename "$f" .json); grep -qxF -- "$id" <<<"$1" && continue
    [ "$(jq -r '.item_kind // ""' "$f" 2>/dev/null)" != op ] || continue
    steer_skip "$(cat "$f")" && continue
    echo "$id orphaned: no longer on the board (left as is — never deleted)"
  done
}
register_board() { # register --board: exit 0 none refused, 4 one or more refused (every id processed), 1 a column unlisted
  local listing col id out rc n=0 m=0 k=0 u=0 o
  listing=$(board_listing) || exit 1
  while IFS=$'\t' read -r col id <&3; do                              # fd 3: no child can swallow the remaining ids
    [ -n "$id" ] || continue
    if [ -f "$DIR/$id.json" ]; then out=$( (steer_refresh "$id") 2>&1 ); rc=$?
    elif [ "$col" = todo ]; then out=$( (register_item "$id" "$col#$id") 2>&1 ); rc=$?
    else continue; fi                                                   # a doing/backlog id never gets an entry here
    if [ "$rc" -ne 0 ]; then k=$((k + 1)); echo "$id refused: $(tail -n 1 <<<"$out")"; continue; fi
    out=$(tail -n 1 <<<"$out")
    case "$out" in
      *"steering refreshed"*) m=$((m + 1)); echo "$out" ;;
      *"already registered (left untouched)") u=$((u + 1)) ;;
      *"already registered"*) u=$((u + 1)); echo "$out" ;;               # untouched, with a note worth relaying
      *) n=$((n + 1)); echo "$out" ;;                                    # "<id> registered (kind …)"
    esac
  done 3<<<"$listing"
  o=$(board_orphans "$(cut -f2 <<<"$listing")"); [ -z "$o" ] || echo "$o"
  echo "register --board: $n registered, $m refreshed, $k refused, $(grep -c . <<<"$o" || true) orphaned, $u unchanged"
  [ "$k" -eq 0 ] || exit 4
}
