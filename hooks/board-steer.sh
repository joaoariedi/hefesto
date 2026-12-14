# shellcheck shell=bash
# board-steer.sh — an item's steering, read from the board (next-priority, HEF-40): its priority, its position in the
# column, its `owner:` lane line, and whether its text may steer at all (the intake trust read on a github board).
# Sourced by status-board.sh, functions only (status-board.sh is at its size limit); uses its SOURCE, TROOT, die,
# body_of, column_items, col, safe_name, safe_list and board-github.sh's gh_issue_q / ghb_trust.
#
# status-board.sh runs under `set -uo pipefail`: a grep with no match that ends a pipeline makes the function return 1,
# so every such grep carries `|| true`, and every parser is captured into a variable with `|| exit 1` BEFORE jq builds
# the line — `--arg p "$(steer_priority …)"` would lose a refusal's exit code (plan review 2, #1).

# `<key>: value` lines of a body (bulleted or not, CR-tolerant, case-insensitive key) → the values, one per line
key_lines() { { tr -d '\r' | grep -iE "^[[:space:]]*([-*][[:space:]]+)?$1:" | sed -E "s/^[[:space:]]*([-*][[:space:]]+)?[A-Za-z]+:[[:space:]]*//; s/[[:space:]]+\$//"; } || true; }

# The text outside HTML comments, line for line (a line wholly inside one comes out empty). status-board.sh's
# strip_comments is not used for steering (review F2): it keeps a comment opened on the line that closes the previous
# one, and its one-line pattern stops at the first `>`, so `<!-- a > b -->` hid every later visible line.
steer_uncomment() {
  awk '{ s = $0; out = ""
    while (s != "") {
      if (inc) { i = index(s, "-->"); if (i == 0) { s = "" } else { s = substr(s, i + 3); inc = 0 } }
      else { i = index(s, "<!--"); if (i == 0) { out = out s; s = "" } else { out = out substr(s, 1, i - 1); s = substr(s, i + 4); inc = 1 } }
    }
    print out }'
}

steer_priority() { # $1 id, $2 raw text → 0-9, or "" at exit 0; dies on a malformed or conflicting priority: line
  local v n h tok
  v="$(steer_uncomment <<<"$2" | key_lines priority | tr 'A-Z' 'a-z' | sed '/^$/d' | sort -u)"   # p1 and P1 are one value
  n="$(grep -c . <<<"$v" || true)"
  [ "$n" -le 1 ] || die "status-board --item-priority $1: $n different priority: lines ($(safe_list <<<"$v")) — keep one, P0–P9"
  if [ -n "$v" ]; then
    [[ "$v" =~ ^p([0-9])$ ]] || die "status-board --item-priority $1: priority: '$(safe_name "$v")' is not P0–P9"
    echo "${BASH_REMATCH[1]}"; return 0
  fi
  h="$(head -n 1 <<<"$2")"; h="${h//"$1"/ }"                    # the item's own id never counts as a P-level
  tok="$(grep -oE '(^|[^A-Za-z0-9])P[0-9]([^A-Za-z0-9]|$)' <<<"$h" || true)"
  tok="${tok%%$'\n'*}"; printf '%s\n' "${tok//[^0-9]/}"
}

steer_owners() { # $1 raw text → every distinct owner: value, one per line ("" when none). Never refuses: which of them
  # name a build lane is register's question (spec Decisions: an owner: that is not a build lane is ignored — review F13)
  { steer_uncomment <<<"$1" | key_lines owner | sed '/^$/d' | sort -u; } || true
}

steer_position() { # $1 id → "<doing|todo|backlog>\t<n>" on a tasks board; "" for an item only in done, or on github
  [ "$SOURCE" = tasks-repo ] || return 0
  local c n
  for c in doing todo backlog; do
    n="$( { column_items "$TROOT/$(col "$c")" 2>/dev/null | cut -f1 | grep -nxF -- "$1" | head -1 | cut -d: -f1; } || true)"
    [ -z "$n" ] || { printf '%s\t%s\n' "$c" "$n"; return 0; }
  done
}

steer_trust() { # $1 id → {"trusted":bool,"why":…}; tasks are the person's own file; github: the intake rule (ghb_trust)
  [ "$SOURCE" = github-project ] || { echo '{"trusted":true,"why":""}'; return 0; }
  local t rc=0; t="$(ghb_trust "$1")" || rc=$?
  case "$rc" in
    0) echo '{"trusted":true,"why":""}' ;;
    3) jq -nc --arg w "${t#untrusted: }" '{trusted: false, why: $w}' ;;
    *) return 1 ;;
  esac
}

item_steer() { # $1 id → one JSON line {priority, column, index, owner, owners, trusted, why}, or exit 1 with nothing on stdout
  # owner: the one value, null when none or several; owners: every distinct value (register refuses two BUILD lanes)
  local t="" p="" o="" pos tr
  [ "$SOURCE" != github-project ] || gh_issue_q "$1"               # fill GQ_JSON HERE: the $(…) below inherit it, never refill it
  tr="$(steer_trust "$1")" || exit 1                                # FIRST (round 4 #1): untrusted text neither steers nor refuses
  pos="$(steer_position "$1")" || exit 1                            # the person's column — applied whatever the trust
  if [ "$(jq -r .trusted <<<"$tr")" = true ]; then
    t="$(body_of "$1")" || exit 1                                   # also the "no such item" refusal on a tasks board
    p="$(steer_priority "$1" "$t")" || exit 1
    o="$(steer_owners "$t")" || exit 1
  fi
  jq -nc --arg p "$p" --arg o "$o" --arg pos "$pos" --argjson tr "$tr" '($pos | split("\t")) as $ps
    | ($o | split("\n") | map(select(. != ""))) as $os
    | {priority: (if $p == "" then null else ($p | tonumber) end), column: (if $pos == "" then null else $ps[0] end),
       index: (if $pos == "" then null else ($ps[1] | tonumber) end), owner: (if ($os | length) == 1 then $os[0] else null end),
       owners: $os, trusted: $tr.trusted, why: $tr.why}'
}

steer_print() { # $1 mode (item-steer|item-priority|item-position|item-owner), $2 id → that mode's answer
  local j n; j="$(item_steer "$2")" || exit 1
  case "$1" in
    item-steer) printf '%s\n' "$j" ;;
    item-priority) jq -r '.priority // empty' <<<"$j" ;;
    item-position) jq -r 'if .column then "\(.column)\t\(.index)" else empty end' <<<"$j" ;;
    item-owner) n="$(jq '.owners | length' <<<"$j")"                    # FR-003: two different values exit non-zero
      [ "$n" -le 1 ] || die "status-board --item-owner $2: $n different owner: lines ($(jq -r '.owners[]' <<<"$j" | safe_list)) — keep one owner: line"
      jq -r '.owner // empty' <<<"$j" ;;
  esac
}
