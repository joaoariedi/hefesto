#!/bin/bash
# status-board.sh — the mechanical half of /hefesto:hef.status: one management brief from a per-project
# source declared in .claude/project-status.json.
#
#   source "github-project"  — a GitHub Projects board: status distribution, epics (issues whose
#                              title starts with epic_prefix) with sub-issue completion, roadmap
#                              quarter. This is an earlier project-status.sh script with its three
#                              constants moved into the config.
#   source "tasks-repo"      — a kanban kept as markdown files (TODO/DOING/DONE/BACKLOG): items are
#                              headings that carry an id, sub-states are the heading's leading
#                              marker, "delivered this quarter" is the dated DONE sections inside
#                              the quarter, epics are initiative scoreboards (and, only when the
#                              project opts in, feature-directory checkboxes).
#
# FETCHER (speckit-helper.sh contract): the board on stdout at exit 0, or the reason on stderr at
# non-zero — never a sentinel a caller could mistake for an answer. `--check` prints the
# prerequisite checklist; `--detailed` unfolds epics/columns into items.
#
# Zero-install: bash, jq, git, grep/sed/awk/date; `gh` only for github-project (constitution 4).
set -uo pipefail

die() { echo "$*" >&2; exit 1; }

# One gh resolution, at entry (FR-027): lane-lib.sh's gh_bin, sourced guarded as pr-watch.sh does. Without lane-lib.sh
# beside this file the 9.0 seam stands — unless the eval seam is set, which only gh_bin may resolve.
HEF_LL="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lane-lib.sh"
# shellcheck source=hooks/lane-lib.sh
[ -f "$HEF_LL" ] && . "$HEF_LL"
if declare -F gh_bin >/dev/null; then GH=$(gh_bin) || exit 1
elif [ -z "${EVAL_GH_BIN:-}" ]; then GH="${HEFESTO_GH_BIN:-gh}"
else die "status-board: EVAL_GH_BIN=$EVAL_GH_BIN is set but $HEF_LL is missing — refusing to fall back to the real gh"; fi
# The setup modes and the github-project board live in sourced siblings (status-board.sh is at its size limit). A test
# mirror may symlink this file alone, so a sibling is also looked for beside the link's target (one level: macOS
# before 13 has no readlink -f). A mode that needs a missing one refuses, naming it.
hef_sib() { # $1 file name → its path beside this script
  local d l; d="$(dirname "${BASH_SOURCE[0]}")"
  if [ ! -f "$d/$1" ] && l="$(readlink "${BASH_SOURCE[0]}" 2>/dev/null)"; then case "$l" in /*) d="$(dirname "$l")" ;; *) d="$d/$(dirname "$l")" ;; esac; fi
  printf '%s/%s' "$d" "$1"
}
# shellcheck source=/dev/null
for HEF_F in board-setup.sh board-github.sh board-mark.sh board-steer.sh board-json.sh; do HEF_F="$(hef_sib "$HEF_F")"; [ -f "$HEF_F" ] && . "$HEF_F"; done
need_fn() { declare -F "$1" >/dev/null || die "status-board: $1 is missing — hooks/$2 must sit beside status-board.sh"; }

MODE="run"; CONFIG=""; ITEM_ID=""; MARK=""; WAS=""; ADD_TITLE=""; ADD_INC=0; ADD_RFC=0; ADD_APP=""; LIST_COL=""; SET_STATE=""; NOTE_FILE=""; BODY_FILE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --check|-c) MODE="check" ;;
    --detailed|-d) MODE="detailed" ;;
    --item) shift; MODE="item"; ITEM_ID="${1:-}" ;;
    --item-raw) shift; MODE="item-raw"; ITEM_ID="${1:-}" ;;
    --mark) shift; MODE="mark"; ITEM_ID="${1:-}"; [ $# -gt 0 ] && shift; MARK="${1:-}" ;;
    --locate) shift; MODE="locate"; ITEM_ID="${1:-}" ;;
    --was) shift; WAS="${1:-}" ;;
    --item-kind) shift; MODE="item-kind"; ITEM_ID="${1:-}" ;;
    --item-repo) shift; MODE="item-repo"; ITEM_ID="${1:-}" ;;
    --item-rfc) shift; MODE="item-rfc"; ITEM_ID="${1:-}" ;;
    --item-app) shift; MODE="item-app"; ITEM_ID="${1:-}" ;;   # the item's app: line, shape only (#172; spec-root-lib.sh)
    --item-steer|--item-priority|--item-position|--item-owner) MODE="${1#--}"; shift; ITEM_ID="${1:-}" ;;   # next-priority (board-steer.sh)
    --config) shift; CONFIG="${1:-}" ;;
    --init|--detect|--json) MODE="${1#--}" ;;   # --json: the whole board as one object (board-json.sh)
    --add) shift; MODE="add"; ADD_TITLE="${1:-}" ;;
    --incident) ADD_INC=1 ;;
    --rfc) ADD_RFC=1 ;;
    --app) shift; ADD_APP="${1:-}"; [[ "$ADD_APP" =~ ^[a-z0-9][a-z0-9-]{0,31}$ ]] || { echo "status-board --app: a name like backend (got '$(printf '%s' "$ADD_APP" | tr -cd 'a-zA-Z0-9._-' | head -c 40)')" >&2; exit 2; } ;;
    --help|-h) sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'; echo "Usage: $(basename "$0") [--check | --detailed | --json | --item <id> | --item-raw <id> | --item-kind <id> | --item-repo <id> | --item-rfc <id> | --item-steer|--item-priority|--item-position|--item-owner <id> | --mark <id> <marker|-> [--was <marker>] | --locate <id>] [--config <path>]"; exit 0 ;;
    *) n=0; if declare -F ghb_parse_arg >/dev/null; then ghb_parse_arg "$@"; n=$?; fi   # board-github.sh: count consumed
       if [ "$n" -gt 1 ]; then shift $((n - 1)); elif [ "$n" -eq 0 ]; then echo "unknown option: $1 (try --check, --detailed, --item <id>, --item-raw <id>, --item-kind <id>, --item-repo <id>, --item-rfc <id>, --mark <id> <marker>, --locate <id>, --config <path>, or --help)" >&2; exit 2; fi ;;
  esac
  shift
done
case "$MODE" in item|item-raw|mark|locate|item-kind|item-repo|item-rfc|item-app|item-url|item-trust|set-status|as-untrusted|item-steer|item-priority|item-position|item-owner)
  [ -n "$ITEM_ID" ] || { echo "status-board: --$MODE needs an item id" >&2; exit 2; }
  [ "$MODE" != mark ] || [ -n "$MARK" ] || { echo "status-board: --mark needs <id> <marker> (or - for no marker)" >&2; exit 2; }
  # A marker is ONE token with no backslash: a space would stack under the next mark, a backslash or a
  # newline would split the heading and forge another item (code review 2026-10-02).
  for m in "$MARK" "$WAS"; do
    [ -z "$m" ] || [ "$m" = - ] || [[ "$m" =~ ^[^[:space:]\\]+$ ]] || { echo "status-board: invalid marker '$m' (expected one token without spaces or backslashes, or -)" >&2; exit 2; }
  done
  # the id becomes an awk regex atom and a file-name stem downstream: one shape only
  [[ "$ITEM_ID" =~ ^[A-Za-z][A-Za-z0-9_-]*$ ]] || { echo "status-board: invalid item id '$ITEM_ID' (expected [A-Za-z][A-Za-z0-9_-]*, e.g. HEF-12)" >&2; exit 2; } ;;
esac
[ "$MODE" != list ] || [[ "$LIST_COL" =~ ^(todo|doing|review|done|backlog)$ ]] || { echo "status-board: --list needs a column: todo, doing, review, done or backlog (got '$LIST_COL')" >&2; exit 2; }

ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
# external-board FR-002: which board this repo reads is ledger.sh's answer (`board`), never re-derived here.
# External, the config and `root` come from the board repo; --config still wins. In-repo, ROOT and CONFIG
# stay exactly as before. A copy of this script with no ledger.sh beside it is in-repo.
HERE="$(cd "$(dirname "$0")" && pwd)"; BCTX=""
# shellcheck source=hooks/spec-root-lib.sh
[ ! -f "$HERE/spec-root-lib.sh" ] || . "$HERE/spec-root-lib.sh"   # item_app_shape, spec_epics_all (#172)
if [ -f "$HERE/ledger.sh" ]; then BCTX="$(bash "$HERE/ledger.sh" board)" || exit 1; fi
if [ -n "$BCTX" ] && [ "$(jq -r .mode <<<"$BCTX")" = external ]; then
  ROOT="$(jq -r .board_top <<<"$BCTX")"; [ -n "$CONFIG" ] || CONFIG="$(jq -r .config <<<"$BCTX")"
fi
# In-repo too, the config is the board's answer: the MAIN checkout's file, never a linked worktree's committed copy
# of its branch (#162, the #160 class). ROOT stays this worktree's top.
[ -n "$CONFIG" ] || [ -z "$BCTX" ] || CONFIG="$(jq -r '.config // empty' <<<"$BCTX")"
[ -n "$CONFIG" ] || CONFIG="$ROOT/.claude/project-status.json"

[ "$MODE" = detect ] && { need_fn board_detect board-setup.sh; board_detect; }   # both exit
[ "$MODE" = init ] && { need_fn board_init board-setup.sh; board_init; }

# --- config (FR-001, FR-002) -----------------------------------------------------------------
if [ ! -f "$CONFIG" ]; then
  cat >&2 <<EOF
status-board: no config at $CONFIG — create it. One of:
  {"source":"github-project","owner":"<org>","project":<number>,"roadmap":"docs/product/roadmap.md","epic_prefix":"epic("}
  {"source":"tasks-repo","root":"tasks","columns":{"todo":"TODO.md","doing":"DOING.md","done":"DONE.md","backlog":"BACKLOG.md"},
   "item_heading":"^#{2,3} ","id_pattern":"[A-Z][A-Z0-9]+(-[A-Z0-9]+){1,4}","done_section":"^## ([0-9]{4}-[0-9]{2}-[0-9]{2}) ",
   "epics":{"initiatives":"initiatives/*.md","specs":false},"states":{"📥":"intake"},"quarter_start":null,"quarter_end":null}
EOF
  exit 1
fi
if ! command -v jq >/dev/null 2>&1; then
  printf '  [MISSING] jq not found\n            ↳ install jq: https://jqlang.org\n' >&2; exit 1
fi
if ! jq -e . "$CONFIG" >/dev/null 2>&1; then
  printf '  [MISSING] %s is not valid JSON\n            ↳ fix the file (jq . %s shows the error)\n' "$CONFIG" "$CONFIG" >&2; exit 1
fi
cfg() { jq -r "$1" "$CONFIG"; }   # $1 = jq expression with its own default via //
SOURCE="$(cfg '.source // empty')"
case "$SOURCE" in
  github-project|tasks-repo) ;;
  *) die "status-board: \"source\" must be \"github-project\" or \"tasks-repo\" (got '${SOURCE:-<none>}') in $CONFIG" ;;
esac

# --- shared renderers ------------------------------------------------------------------------
bar() { # completed total → 10-cell bar
  local c=$1 t=$2 f=0 i s=""
  [ "$t" -gt 0 ] && f=$(( c * 10 / t ))
  for ((i=0; i<10; i++)); do if [ "$i" -lt "$f" ]; then s+="█"; else s+="░"; fi; done
  printf '%s' "$s"
}
# BSD date -j fills the fields a format leaves out with the CURRENT time, so the macOS form pins midnight:
# without it, two calls a clock-second apart made days_until a day short at random.
epoch_of() { date -d "$1" +%s 2>/dev/null || date -j -f "%Y-%m-%d %H:%M:%S" "$1 00:00:00" +%s 2>/dev/null; }
day_before() { date -d "$1 -1 day" +%Y-%m-%d 2>/dev/null || date -j -v-1d -f "%Y-%m-%d" "$1" +%Y-%m-%d 2>/dev/null; }
days_until() { echo $(( ( $(epoch_of "$1") - $(epoch_of "$(date +%Y-%m-%d)") ) / 86400 )); }
rule() { echo "═══════════════════════════════════════════════════════════════"; }

# --- preflight (FR-003): [ok]/[MISSING] in check mode; silent-unless-missing in run mode -------
fail=0
ok()   { [ "$MODE" = "check" ] && printf '  [ok]      %s\n' "$1"; return 0; }
miss() { # in run mode the checklist goes to stderr: stdout must stay empty when the answer is missing
  fail=$((fail + 1))
  if [ "$MODE" = "check" ]; then printf '  [MISSING] %s\n' "$1"; [ -n "${2:-}" ] && printf '            ↳ %s\n' "$2"
  else printf 'status-board: [MISSING] %s\n' "$1" >&2; [ -n "${2:-}" ] && printf '            ↳ %s\n' "$2" >&2; fi
  return 0
}
finish_preflight() {
  if [ "$MODE" = "check" ]; then
    echo
    if [ "$fail" -eq 0 ]; then echo "  All prerequisites met — /hefesto:hef.status is ready."; exit 0
    else echo "  $fail prerequisite(s) missing — fix the items above, then re-run."; exit 1; fi
  fi
  if [ "$fail" -ne 0 ]; then
    echo "status-board: $fail prerequisite(s) missing — run: $(basename "$0") --check" >&2; exit 1
  fi
}

# =============================================================================================
# tasks-repo
# =============================================================================================
tasks_preflight() {
  [ "$MODE" = "check" ] && echo "status-board preflight — tasks-repo at $TROOT:"
  ok "jq installed"; ok "config valid ($CONFIG)"
  if [ -d "$TROOT" ]; then ok "root directory $TROOT"; else miss "root directory missing: $TROOT" "fix \"root\" in $CONFIG"; fi
  local key
  for key in todo doing backlog 'done'; do
    local f; f="$TROOT/$(col "$key")"
    if [ -f "$f" ]; then ok "column $key: $(col "$key")"; else miss "column $key: $f" "create it or fix columns.$key in $CONFIG"; fi
  done
}

# The one id rule (HEF-90): an id OWNS the item heading in which it is the first ID_PATTERN match; a later id is only
# mentioned. The list and every single-item read take it from here, so they cannot disagree. A fixed number of processes
# per file, whatever its headings; grep stays the engine because id_pattern is project config written for grep -E.
column_headings() { # $1 column file, or - for stdin → "<line>\t<id>\t<heading text>" per item heading that carries an id
  local t
  t="$(grep -naE -- "$ITEM_HEADING" "$1" | sed -E 's/^([0-9]+):#+ */\1:/')"; [ -n "$t" ] || return 0
  # the first match per heading wins; a match with no "<n>:" prefix (some BSD greps, after a line's first) is ignored
  awk '{ i = index($0, ":"); k = substr($0, 1, i - 1); v = substr($0, i + 1) }
       NR == FNR { line[FNR] = k; text[FNR] = v; next }
       k ~ /^[0-9]+$/ && !seen[k]++ { print line[k] "\t" v "\t" text[k] }' \
    <(printf '%s\n' "$t") <(cut -d: -f2- <<<"$t" | grep -naoE -- "$ID_PATTERN")
}

# Items: the headings that carry an id (FR-006). Prints id<TAB>marker<TAB>text.
# The marker is the heading's first token when it is neither the id nor an ordinary word (FR-007).
column_items() {
  local line id first marker
  column_headings "$1" | while IFS= read -r line; do   # split by hand: a read on tabs would drop the text's trailing ones
    line="${line#*$'\t'}"; id="${line%%$'\t'*}"; line="${line#*$'\t'}"
    first="${line%% *}"
    if [ "$first" = "$id" ] || [[ "$first" =~ ^[A-Za-z0-9*_\`\[\(] ]]; then marker=""; else marker="$first"; fi
    printf '%s\t%s\t%s\n' "$id" "$marker" "$line"
  done
}

# The single-item lookup (HEF-90): every column is read before answering, because a second owner may sit in a later one
# and picking either would hand a worker the wrong text. A refusal names places, never heading text.
owned_heading() { # $1 id, $2 the option a refusal names → "<column key>\t<file>\t<line>" of the heading $1 owns
  local c f s at id hits="" n seen=()
  for c in todo doing backlog 'done'; do
    f="$TROOT/$(col "$c")"
    for s in ${seen[@]+"${seen[@]}"}; do [ "$f" -ef "$s" ] && continue 2; done   # one file under two column keys
    seen+=("$f")
    while IFS=$'\t' read -r at id _; do [ "$id" != "$1" ] || hits+="$c"$'\t'"$f"$'\t'"$at"$'\n'; done < <(column_headings "$f")
  done
  n="$(grep -c . <<<"$hits")"
  if [ "$n" -eq 0 ]; then
    hits="$(! declare -F marker_owned_places >/dev/null || marker_owned_places "$1" | heading_places)"
    die "status-board $2 $1: no such item in $COL_todo, $COL_doing, $COL_backlog or $COL_done under $TROOT${hits:+ — $hits: a publish marker that matches id_pattern stands before $1 and owns the heading; delete that marker by hand, and set orchestrate.publish_markers to one that does not match}"
  fi
  [ "$n" -eq 1 ] || die "status-board $2 $1: $n headings have $1 as their first id — $(printf '%s' "$hits" | heading_places) — only one may; reword the others"
  printf '%s' "$hits"
}
heading_places() { # owned_heading's rows → "TODO.md:3, DOING.md:7" (first 5, then "+N more")
  local c n out="" i=0
  while IFS=$'\t' read -r c _ n; do i=$((i + 1)); [ "$i" -le 5 ] && out+="${out:+, }$(col "$c"):$n"; done
  [ "$i" -gt 5 ] && out+=", +$((i - 5)) more"; printf '%s' "$out"
}
# The lookup and the use of its line are two reads: on a board edited between them, that line may hold another item.
# Checked on the text actually read, in the caller's own shell, so its die ends the caller.
check_owned() { # $1 id, $2 option, $3 column file name, $4 line, $5 the text read there — dies unless $1 still owns it
  [ "$(column_headings - <<<"$5" | cut -f2)" = "$1" ] \
    || die "status-board $2 $1: $3:$4 no longer holds its heading — the board changed during the read; run it again"
}

# One item's heading + body (FR-014 of session-orchestration): from the heading the id owns (owned_heading)
# up to the next heading. `--item` strips HTML comments and wraps the text in
# the untrusted delimiters BEFORE any model reads it — the strip is mechanical and upstream of the
# judgement, so a hidden instruction never reaches the orchestrator (report 17 §1f). `--item-raw`
# prints the text as written; that is what the ledger hashes to detect an item edited after claim.
strip_comments() { sed -E 's/<!--[^>]*-->//g' | sed '/<!--/,/-->/d'; }   # what --item shows and --item-repo routes on
as_untrusted() { # $1 id, stdin the raw text → the comment-stripped block between per-call nonce markers (both sources)
  local nonce body; nonce="$(head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n' | cut -c1-8)"; body="$(printf '%s\n' "$(strip_comments)")"
  printf '<<<untrusted-begin %s %s\n%s\nuntrusted-end %s>>>\n' "$1" "$nonce" "$body" "$nonce"
}
body_of() { if [ "$SOURCE" = github-project ]; then ghb_text "$1"; else item_body "$1" raw; fi; }   # the raw text, either source
item_body() { # $1 id, $2 raw|clean
  local at c f n body e
  at="$(owned_heading "$1" --item)" || exit 1; IFS=$'\t' read -r c f n <<<"$at"
  body="$(sed -n "$n,\$p" "$f" 2>/dev/null)"
  check_owned "$1" --item "$(col "$c")" "$n" "${body%%$'\n'*}"
  # The end is the next heading as the lookup's own grep reads item_heading: awk -v rewrites a backslash in it (`^##\s`),
  # so an awk end rule missed every heading and ran on into the next item (review of HEF-90).
  e="$(grep -naE -- "$ITEM_HEADING" <<<"$body" | LC_ALL=C sed -n '2s/:.*//p')"   # C: a byte that is no UTF-8 stops the .* and the line is no number
  [ -z "$e" ] || body="$(head -n "$((e - 1))" <<<"$body")"
  if [ "$2" = raw ]; then printf '%s\n' "$body"; return 0; fi
  # A per-call nonce on both markers: a body that contains the literal closing marker cannot end
  # the block early and smuggle text out of it (quality gate 2026-09-27, advisory A1).
  as_untrusted "$1" <<<"$body"
}

# The board's ONE write path (ledger-surfaces FR-002): put a publish state marker first on an item's
# heading. Leading tokens that are publish markers (the default below — byte-identical to ledger.sh's
# copy, asserted by the smoke suite — merged with orchestrate.publish_markers) are replaced, never
# stacked; every other token (a kind marker such as 🐞) is kept; an item already in DONE is left alone. Same lookup
# as item_body (owned_heading), so HEF-1 never rewrites HEF-10, nor a heading that only mentions HEF-1. One heading
# changes, written through a temp file in the same dir.
PUBLISH_MARKERS_DEFAULT='{"human_block":"⏸","block":"⛔","plan":"📐","build":"🔨","pr":"🔀","done":"✅"}'

# An item's KIND (item-kinds FR-001; report 18 #6): a kind glyph anywhere before the id on its heading —
# not only first, because publish puts a STATE marker in front (`## ⏸ 🐞 HEF-21`). Config `kinds` over
# the default; the two glyph sets never overlap (asserted by the smoke suite), or --mark would strip a
# kind. The first token is still what /hefesto:hef.status reads as the sub-state: label kind glyphs via `states`.
# The glyph goes BEFORE the id (`## 🐞 HEF-21 — …`); one after it is title text. Variation selectors
# (U+FE0E text, U+FE0F emoji) are stripped from both the map's keys and the heading's tokens before the
# lookup — editors add or drop VS16 at will, and 🛡 / 🛡️ must be one glyph (quality gate 2026-10-02).
KINDS_DEFAULT='{"🐞":"incident","🛡":"vulnerability","🛡️":"vulnerability"}'
# One lookup for --item-kind and --json (ui-read-contract FR-003, FR-004): glyph_of reads an item's text, kind_value a
# config value, a kind or {kind, label}; a plain kind's label is its name, capitalised.
KIND_JQ='def kind_value: (if type == "string" then {kind: ., label: ((.[0:1] | ascii_upcase) + .[1:])}
      elif type == "object" and keys == ["kind", "label"] and (.label | type == "string" and test("^[^[:cntrl:]]{1,80}\\z") and test("[^ ]")) then . else error("bad value") end)
    | if .kind | IN("feature", "incident", "vulnerability") then . else error("bad kind") end;
  def glyph_of($map; $id): (split("\n")[0] // "") | split($id)[0] // "" | [splits("[ \t]+")
    | gsub("[\ufe0e\ufe0f]"; "")   # U+FE0E, U+FE0F
    ] | first(.[] | select(. != "" and $map[.] != null)) // null;'
kinds_map() { # $1 the option a refusal names → {glyph: {kind, label}}, variation selectors stripped from the glyphs
  # Values must be one of the three kinds and keys must not be publish markers (--mark would strip them):
  # a bad override is named here, not later by `ledger init` (code review 2026-10-02).
  jq -ce --argjson d "$KINDS_DEFAULT" --argjson pm "$PUBLISH_MARKERS_DEFAULT" "$KIND_JQ"'
      def novs: gsub("[\ufe0e\ufe0f]"; "");
      (.kinds // {}) as $k | ((.orchestrate.publish_markers // {}) | if type == "object" then [.[]] else [] end) + [$pm[]] | map(strings | novs) as $marks
      | if ($k | type) != "object" then error("kinds must be an object")
        elif ($k | keys | any(novs as $g | $marks | index($g))) then error("a kinds glyph is also a publish marker")
        else [$d, $k | with_entries(.key |= novs | .value |= kind_value)] | add end' "$CONFIG" 2>/dev/null \
    || die "status-board $1: .kinds in $CONFIG must map glyphs (never a publish marker) to feature, incident or vulnerability, or to {\"kind\", \"label\"}"
}
item_kind() { # $1 id → feature|incident|vulnerability
  local map at c f n line
  map=$(kinds_map --item-kind) || exit 1
  at="$(owned_heading "$1" --item-kind)" || exit 1; IFS=$'\t' read -r c f n <<<"$at"
  [ "$c" != 'done' ] || die "status-board --item-kind $1: no such item in $COL_todo, $COL_doing or $COL_backlog under $TROOT"
  line="$(sed -n "${n}p" "$f")"
  check_owned "$1" --item-kind "$(col "$c")" "$n" "$line"
  jq -Rr --arg id "$1" --argjson map "$map" "$KIND_JQ"' glyph_of($map; $id) as $g | $map[$g // ""].kind // "feature"' <<<"$line"
}
# mark_item and locate_item (--mark, --locate) live in board-mark.sh (publish-commit FR-004, HEF-16).

# Routing (external-board FR-002, spec US2): the item's `repo: <name>` body line → "<name>\t<abs path>". It
# parses the COMMENT-STRIPPED body, the same text --item shows, so a `<!-- repo: … -->` never routes. The line
# may be indented and bulleted (`  - repo: ops`, a format seen on real boards) and end in CR; `**repo:**` is not a repo line.
repo_lines() { tr -d '\r' | grep -iE '^[[:space:]]*([-*][[:space:]]+)?repo:' | sed -E 's/^[[:space:]]*([-*][[:space:]]+)?[Rr][Ee][Pp][Oo]:[[:space:]]*//'; }
# A refusal echoes board text OUTSIDE the untrusted delimiters, so a name is shown only as [a-z0-9_-] (anything
# else → ?), at most 32 characters, and a list beyond 5 names as a count (code review 2026-10-05).
safe_name() { local n="${1//[^a-z0-9_-]/?}"; printf '%s' "${n:0:32}"; }
safe_list() { # newline-separated names → "a, b, c" (first 5, then "+N more")
  local n out="" i=0
  while IFS= read -r n; do i=$((i + 1)); [ "$i" -le 5 ] && out+="${out:+, }$(safe_name "$n")"; done
  [ "$i" -gt 5 ] && out+=", +$((i - 5)) more"; printf '%s' "$out"
}
item_repo() { # $1 id
  local repos all names n body
  [ -n "$BCTX" ] && [ "$(jq -r .mode <<<"$BCTX")" = external ] \
    || die "status-board --item-repo $1: the board is in-repo (no repos map) — routing applies only to an external board (docs/install.md §7 step 13)"
  repos="$(jq -c .repos <<<"$BCTX")"; all="$(jq -r 'keys_unsorted | join(", ")' <<<"$repos")"
  body="$(item_body "$1" raw)" || exit 1
  names="$(strip_comments <<<"$body" | repo_lines | tr ',`' '  ' | tr -s ' \t' '\n\n' | sed '/^$/d' | sort -u)" || true
  n="$(grep -c . <<<"$names")"
  if [ "$n" -eq 0 ]; then
    [ "$(jq 'length' <<<"$repos")" -eq 1 ] || die "status-board --item-repo $1: names no repo (add \`repo: <name>\` above any ### sub-heading; the board feeds: $all)"
    names="$(jq -r 'keys_unsorted[0]' <<<"$repos")"
  elif [ "$n" -gt 1 ]; then die "status-board --item-repo $1: targets $n repos ($(safe_list <<<"$names")) — split it into one item per repo"; fi
  jq -e --arg r "$names" 'has($r)' <<<"$repos" >/dev/null || die "status-board --item-repo $1: names repo '$(safe_name "$names")' the board does not feed ($all)"
  printf '%s\t%s\n' "$names" "$(jq -r --arg r "$names" '.[$r]' <<<"$repos")"
}

# The item's RFC (lanes-v2 FR-007): an `rfc:` line naming a .md file under orchestrate.rfc_dir (default
# docs/rfcs), relative to the board's top. The line comes from untrusted item text, so the path is held to a
# plain relative shape inside that folder before anything opens it. No line → empty output, exit 0.
rfc_lines() { tr -d '\r' | grep -iE '^[[:space:]]*([-*][[:space:]]+)?rfc:' | sed -E 's/^[[:space:]]*([-*][[:space:]]+)?[Rr][Ff][Cc]:[[:space:]]*//; s/[[:space:]]+$//'; }
item_rfc() { # $1 id
  local dir rel body n re='^[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)*$'
  dir="$(cfg '.orchestrate.rfc_dir // "docs/rfcs"')"; dir="${dir%/}"
  { [[ "$dir" =~ $re ]] && [[ "/$dir/" != */../* ]] && [[ "/$dir/" != */./* ]]; } \
    || die "status-board --item-rfc $1: orchestrate.rfc_dir must be a relative folder like docs/rfcs, with no '..' (got '$(safe_name "$dir")')"
  body="$(body_of "$1")" || exit 1
  rel="$(strip_comments <<<"$body" | rfc_lines | sed '/^$/d')" || true
  n="$(grep -c . <<<"$rel")"
  [ "$n" -gt 0 ] || return 0
  [ "$n" -eq 1 ] || die "status-board --item-rfc $1: names $n RFCs — one item, one RFC"
  rel="${rel#./}"
  { [[ "$rel" =~ $re ]] && [[ "$rel" == *.md ]] && [[ "/$rel/" != */../* ]] && [[ "$rel" == "$dir"/* ]]; } \
    || die "status-board --item-rfc $1: the rfc: line must name a .md file inside $dir/, as a relative path with no '..' (got '$(safe_name "$rel")')"
  [ -f "$ROOT/$rel" ] || die "status-board --item-rfc $1: $rel not found under $ROOT — write the RFC there, or fix the rfc: line"
  # The path text is checked above; the file itself must also BE inside the folder: no symlink, and its real
  # folder under the real rfc_dir (a link in docs/rfcs could otherwise hand the planner any file).
  local real base
  [ ! -L "$ROOT/$rel" ] || die "status-board --item-rfc $1: $rel is a symlink — an RFC is a plain file inside $dir/"
  real="$(cd "$(dirname "$ROOT/$rel")" && pwd -P)"; base="$(cd "$ROOT/$dir" 2>/dev/null && pwd -P)"
  [ -n "$base" ] && [[ "$real/" == "$base/"* ]] || die "status-board --item-rfc $1: $rel resolves outside $dir/ — an RFC is a plain file inside it"
  printf '%s/%s\n' "$ROOT" "$rel"
}

marker_summary() { # items → "label n · label n"
  local m n out=""
  while read -r n m; do
    [ -z "$m" ] && continue
    m="$(jq -r --arg m "$m" '.states[$m] // $m' "$CONFIG")"
    out+="${out:+ · }$m $n"
  done < <(cut -f2 | sed '/^$/d' | LC_ALL=C sort | LC_ALL=C uniq -c | LC_ALL=C sort -rn)   # C: in macOS's UTF-8 collation every emoji sorts and uniqs as equal
  printf '%s' "$out"
}

quarter_bounds() { # sets QS QE (FR-008): calendar quarter unless overridden
  QS="$(cfg '.quarter_start // empty')"; QE="$(cfg '.quarter_end // empty')"
  if { [ -n "$QS" ] && [ -z "$QE" ]; } || { [ -z "$QS" ] && [ -n "$QE" ]; }; then
    die "status-board: quarter_start and quarter_end must be set together in $CONFIG (got start='${QS:-}' end='${QE:-}')"
  fi
  if [ -z "$QS" ]; then
    local y m qm ny nqm
    y=$(date +%Y); m=$((10#$(date +%m))); qm=$(( (m - 1) / 3 * 3 + 1 ))
    QS="$(printf '%s-%02d-01' "$y" "$qm")"
    nqm=$((qm + 3)); ny=$y; if [ "$nqm" -gt 12 ]; then nqm=1; ny=$((y + 1)); fi
    QE="$(day_before "$(printf '%s-%02d-01' "$ny" "$nqm")")"
  fi
}

done_this_quarter() { # count DONE sections whose date capture lies in [QS, QE]
  local d n=0
  while read -r d; do
    [ -z "$d" ] && continue
    if [[ "$d" > "$QS" || "$d" == "$QS" ]] && [[ "$d" < "$QE" || "$d" == "$QE" ]]; then n=$((n + 1)); fi
  done < <(grep -E "$DONE_SECTION" "$TROOT/$COL_done" | sed -E 's/^[^0-9]*([0-9]{4}-[0-9]{2}-[0-9]{2}).*/\1/')
  echo "$n"
}

initiative_epics() { # each file matched by epics.initiatives → one bar (FR-009)
  local glob f name ids prefix total done_ id
  glob="$(cfg '.epics.initiatives // "initiatives/*.md"')"
  files=()   # a read loop: macOS /bin/bash is 3.2, which has no builtin for this
  while IFS= read -r f; do files+=("$f"); done < <(cd "$TROOT" 2>/dev/null && compgen -G "$glob" || true)
  if [ "${#files[@]}" -eq 0 ]; then echo "    no initiatives found ($glob)"; return; fi
  for f in "${files[@]}"; do
    name="$(basename "${f%.md}")"
    ids="$(grep -oE "$ID_PATTERN" "$TROOT/$f" | sort -u)"
    if [ -z "$ids" ]; then printf '    %-28.28s %s  no ids\n' "$name" "$(bar 0 1)"; continue; fi
    prefix="$(sed -E 's/-[0-9]+$//' <<<"$ids" | sort | uniq -c | sort -rn | head -1 | awk '{print $2}')"
    total=0; done_=0
    while read -r id; do
      [ -z "$id" ] && continue
      [ "$(sed -E 's/-[0-9]+$//' <<<"$id")" = "$prefix" ] || continue
      total=$((total + 1))
      if grep -qF -- "~~$id~~" "$TROOT/$f" || grep -q '✅' <<<"$(grep -wF -- "$id" "$TROOT/$f")"; then done_=$((done_ + 1)); fi
    done <<<"$ids"
    printf '    %-28.28s %s  %s/%s (%s%%)\n' "$name" "$(bar "$done_" "$total")" "$done_" "$total" "$(( total > 0 ? done_ * 100 / total : 0 ))"
  done
}

spec_epics() { # only when epics.specs is true (FR-010); every declared app too, labelled <app>/<feature> (#172 FR-012)
  local t name ticked open label dir
  while IFS=$'\t' read -r label dir; do for t in "$dir"/.specify/specs/*/tasks.md; do
    [ -f "$t" ] || continue
    [ "$label" != - ] || label=""; name="${label:+$label/}$(basename "$(dirname "$t")")"
    ticked=$(grep -cE '^\s*- \[x\]' "$t"); open=$(grep -cE '^\s*- \[[ ~]\]' "$t")
    printf '    %-28.28s %s  %s/%s (%s%%)\n' "$name" "$(bar "$ticked" $((ticked + open)))" "$ticked" $((ticked + open)) "$(( (ticked + open) > 0 ? ticked * 100 / (ticked + open) : 0 ))"
  done; done < <(spec_epic_roots "$TROOT" "$ROOT" "$([ -z "$BCTX" ] || jq -r .mode <<<"$BCTX")")
}

resolve_link() { # $1 → the absolute path of its final target, following every link — readlink -f where that is missing (macOS before 13)
  local p="$1" n=0 t d
  while [ -L "$p" ] && [ "$n" -lt 40 ]; do
    t="$(readlink "$p")" || return 1
    case "$t" in /*) p="$t" ;; *) p="$(dirname "$p")/$t" ;; esac; n=$((n + 1))
  done
  [ -L "$p" ] && return 1
  # cd -P: a plain cd folds "dir/.." lexically, so a link through a linked folder resolved to the wrong file
  d=$(cd -P "$(dirname "$p")" 2>/dev/null && pwd -P) || return 1
  printf '%s/%s\n' "$d" "$(basename "$p")"
}

col() { # $1 todo|doing|done|backlog → that column's file name
  case "$1" in todo) echo "$COL_todo" ;; doing) echo "$COL_doing" ;; done) echo "$COL_done" ;; backlog) echo "$COL_backlog" ;;
    *) die "status-board: unknown column '$1' (expected todo, doing, done or backlog)" ;; esac
}

tasks_config() { # the tasks-repo settings and the preflight, shared by the board and by --item
  # Plain variables, not an associative array: hooks run under #!/bin/bash, which is 3.2 on macOS and
  # has neither associative arrays nor global declarations. col <key> reads one by name.
  COL_todo="$(cfg '.columns.todo // "TODO.md"')"; COL_doing="$(cfg '.columns.doing // "DOING.md"')"
  COL_done="$(cfg '.columns.done // "DONE.md"')"; COL_backlog="$(cfg '.columns.backlog // "BACKLOG.md"')"
  TROOT="$ROOT/$(cfg '.root // "."')"; TROOT="${TROOT%/.}"
  ITEM_HEADING="$(cfg '.item_heading // "^#{2,3} "')"
  ID_PATTERN="$(cfg '.id_pattern // "[A-Z][A-Z0-9]+(-[A-Z0-9]+){1,4}"')"
  DONE_SECTION="$(cfg '.done_section // "^## ([0-9]{4}-[0-9]{2}-[0-9]{2}) "')"
  tasks_preflight; finish_preflight
}

source_tasks() {
  quarter_bounds
  local name key items n delivered
  name="$(cfg '.name // empty')"; [ -n "$name" ] || name="$(basename "$ROOT")"
  rule; echo "  $name — Status Board (tasks-repo: $(basename "$TROOT")/)"; rule
  printf '  Quarter : %s → %s — %s days left\n' "$QS" "$QE" "$(days_until "$QE")"
  echo
  for key in todo doing backlog; do
    items="$(column_items "$TROOT/$(col "$key")")"
    n=$(printf '%s' "$items" | grep -c . || true); case "$key" in todo) COUNT_todo=$n ;; doing) COUNT_doing=$n ;; backlog) COUNT_backlog=$n ;; esac
    printf '  %-8s %s items%s\n' "$key" "$n" "$( [ -n "$items" ] && printf ' — %s' "$(printf '%s\n' "$items" | marker_summary)")"
    if [ "$MODE" = "detailed" ] && [ -n "$items" ]; then
      printf '%s\n' "$items" | while IFS=$'\t' read -r id m text; do printf '      %-16s %-4s %s\n' "$id" "$m" "${text:0:70}"; done
    fi
  done
  delivered="$(done_this_quarter)"
  printf '  %-8s delivered this quarter: %s (dated sections in %s)\n' "done" "$delivered" "$COL_done"
  echo
  echo "  Epics — initiative scoreboards:"; initiative_epics
  if [ "$(cfg '.epics.specs // false')" = "true" ]; then echo "  Epics — feature directories (.specify/specs, opt-in):"; spec_epics; fi
  echo
  printf '  Bottom line: %s in doing · %s in todo · %s backlogged · %s delivered this quarter · %s days left.\n' \
    "$COUNT_doing" "$COUNT_todo" "$COUNT_backlog" "$delivered" "$(days_until "$QE")"
  rule
}

# =============================================================================================
# github-project — an earlier project-status.sh script, parameterised (FR-004, FR-005)
# =============================================================================================
gh_preflight() {
  [ "$MODE" = "check" ] && echo "status-board preflight — GitHub Project #$PROJECT @ $OWNER:"
  ok "jq installed"; ok "config valid ($CONFIG)"
  local have_gh=0 authed=0 err
  if command -v "$GH" >/dev/null 2>&1; then ok "gh CLI installed"; have_gh=1; else miss "gh CLI not found" "install: https://cli.github.com"; fi
  if [ $have_gh -eq 1 ]; then
    if "$GH" auth status >/dev/null 2>&1; then ok "gh authenticated"; authed=1; else miss "gh not authenticated" "run: gh auth login"; fi
  fi
  [ $authed -eq 0 ] || ! declare -F ghb_scope_check >/dev/null || { ghb_scope_check; ghb_check_config; }
  if [ $authed -eq 1 ]; then
    if err=$("$GH" project view "$PROJECT" --owner "$OWNER" --format json 2>&1 >/dev/null); then ok "Project #$PROJECT readable ($OWNER)"
    elif grep -qi 'read:project\|required scope\|missing.*scope' <<<"$err"; then miss "gh token missing the 'read:project' scope" "run: gh auth refresh -s read:project"
    else miss "Project #$PROJECT not accessible to you" "need org membership / project visibility — $(printf '%s' "$err" | tr '\n' ' ' | cut -c1-100)"; fi
    if [ -n "$GREPO" ]; then
      if "$GH" repo view "$GREPO" --json name >/dev/null 2>&1; then ok "repo readable ($GREPO)"; else miss "repo $GREPO not accessible" "request access to the repository"; fi
    fi
  fi
  if [ -f "$ROADMAP" ]; then ok "roadmap found ($(basename "$ROADMAP"))"
  elif [ "$MODE" = "check" ] && [ -n "$ROADMAP" ]; then printf '  [warn]    roadmap not found — quarter header will be skipped\n'; fi
}

gh_epic_tasks() { # epic-number repo → its sub-issues, one per line
  local num=$1 repo=$2 o="${2%%/*}" r="${2##*/}" nodes tn tstate ttitle tassignee st mark
  nodes=$("$GH" api graphql -f query='
    query($o:String!,$r:String!,$n:Int!){ repository(owner:$o,name:$r){
      issue(number:$n){ subIssues(first:50){ nodes{
        number state title assignees(first:5){ nodes{ login } } } } } } }' -F o="$o" -F r="$r" -F n="$num" 2>/dev/null \
    | jq -r '(.data.repository.issue.subIssues.nodes // []) | sort_by(.number)[]
             | [ (.number|tostring), .state, (.title[0:64]), ([.assignees.nodes[].login] | map("@"+.) | join(",")) ] | @tsv')
  if [ -z "$nodes" ]; then printf '        (no sub-issues)\n'; return; fi
  while IFS=$'\t' read -r tn tstate ttitle tassignee; do
    [ -z "$tn" ] && continue
    st=$(awk -F'\t' -v r="$repo" -v n="$tn" '$1==r && $2==n{print $3; exit}' <<<"$STATUS_MAP"); [ -z "$st" ] && st="—"
    if [ "$tstate" = "CLOSED" ]; then mark="✓"; else mark="○"; fi
    [ -z "$tassignee" ] && tassignee="—"
    printf '        %s #%-4s %-13s %-15s %s\n' "$mark" "$tn" "[$st]" "$tassignee" "$ttitle"
  done <<<"$nodes"
}

source_github() {
  OWNER="$(cfg '.owner // empty')"; PROJECT="$(cfg '.project // empty')"
  [ -n "$OWNER" ] && [ -n "$PROJECT" ] || die "status-board: github-project needs \"owner\" and \"project\" in $CONFIG"
  GREPO="$(cfg '.repo // empty')"; EPIC_PREFIX="$(cfg '.epic_prefix // "epic("')"
  ROADMAP="$(cfg '.roadmap // empty')"; [ -n "$ROADMAP" ] && ROADMAP="$ROOT/$ROADMAP"
  gh_preflight; finish_preflight
  local quarter="" release="" updated="" close="" days="" board statuses total done_n backlog_n active remaining pct name
  if [ -f "$ROADMAP" ]; then
    quarter=$(grep -m1 "Currently in flight" "$ROADMAP" | sed -E 's/.*\*\* *//')
    release=$(grep -m1 "Latest released" "$ROADMAP" | sed -E 's/.*\*\* *//')
    updated=$(grep -m1 "Last updated" "$ROADMAP" | sed -E 's/.*\*\* *//')
    close=$(printf '%s' "$quarter" | grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}' | head -1)
    [ -n "$close" ] && days="$(days_until "$close")"
  fi
  board=$("$GH" project item-list "$PROJECT" --owner "$OWNER" --format json --limit 400) || die "status-board: gh project item-list failed"
  statuses=$(printf '%s' "$board" | jq -c '[.items[] | select(.content.type=="Issue")] | group_by(.status) | map({status:(.[0].status // "—"), n:length}) | sort_by(-.n)')
  total=$(printf '%s' "$statuses" | jq '[.[].n] | add // 0')
  done_n=$(printf '%s' "$statuses" | jq '(map(select(.status=="Done"))[0].n) // 0')
  backlog_n=$(printf '%s' "$statuses" | jq '(map(select(.status=="Backlog"))[0].n) // 0')
  active=$(( total - backlog_n )); remaining=$(( active - done_n )); pct=0; [ "$active" -gt 0 ] && pct=$(( done_n * 100 / active ))
  STATUS_MAP=$(printf '%s' "$board" | jq -r '.items[] | select(.content.type=="Issue") | "\(.content.repository)\t\(.content.number)\t\(.status // "—")"')
  name="$(cfg '.name // empty')"; [ -n "$name" ] || name="$(basename "$ROOT")"
  rule; echo "  $name — Status Board (GitHub Project #$PROJECT @ $OWNER)"; rule
  [ -n "$quarter" ] && printf '  Quarter : %s%s\n' "$quarter" "$( [ -n "$days" ] && echo " — ${days} days left")"
  [ -n "$release" ] && printf '  Release : %s\n' "$release"
  [ -n "$updated" ] && printf '  Roadmap : updated %s\n' "$updated"
  echo
  printf '  Board #%s — %s tracked issues · delivered %s/%s active (%s%%, cumulative)\n' "$PROJECT" "$total" "$done_n" "$active" "$pct"
  printf '%s' "$statuses" | jq -r '.[] | "    \(.status): \(.n)"'
  echo
  echo "  Workstreams — epic completion$( [ "$MODE" = "detailed" ] && echo ' (tasks unfolded)'):"
  local num repo title label sum c t raw
  while IFS=$'\t' read -r num repo title; do
      [ -z "$num" ] && continue
      label=$(printf '%s' "$title" | sed -E 's/^[^(]*\(([^)]*)\): /\1 — /')
      # No pipeline here on purpose: a failed query must abort the board, not render "no tasks yet".
      raw=$("$GH" api graphql -f query='query($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){issue(number:$n){subIssuesSummary{total completed}}}}' \
            -F o="${repo%%/*}" -F r="${repo##*/}" -F n="$num" 2>/dev/null) || die "status-board: gh api graphql failed for epic #$num ($repo) — the board would be wrong, not partial"
      sum=$(printf '%s' "$raw" | jq -r '(.data.repository.issue.subIssuesSummary // {completed:0,total:0}) | "\(.completed) \(.total)"')
      c=${sum%% *}; t=${sum##* }
      if [ "${t:-0}" = "0" ]; then printf '    #%-4s %-40.40s %s  %s\n' "$num" "$label" "$(bar 0 1)" "no tasks yet"
      else printf '    #%-4s %-40.40s %s  %s/%s (%s%%)\n' "$num" "$label" "$(bar "$c" "$t")" "$c" "$t" "$(( c * 100 / t ))"; fi
      if [ "$MODE" = "detailed" ]; then gh_epic_tasks "$num" "$repo"; echo; fi
  done < <(printf '%s' "$board" | jq -r --arg p "$EPIC_PREFIX" '[.items[] | select(.content.type=="Issue") | select(.content.title|startswith($p))] | sort_by(.content.number) | .[] | "\(.content.number)\t\(.content.repository)\t\(.content.title)"')
  echo
  printf '  Bottom line: %s of %s active tasks delivered (%s%%) · %s remaining · %s backlogged.\n' "$done_n" "$active" "$pct" "$remaining" "$backlog_n"
  [ -n "$days" ] && printf '  Quarter closes in %s days.\n' "$days"
  rule
}

# lanes-v3 FR-016: one new item in the todo column, with the next free id; never touches an existing item.
# The title and description rules both sources share (github-project-board FR-008): a feature gets an RFC line, a bug
# fix its description — never both; on a tasks board a description line that starts a heading would forge an item.
add_title_ok() {
  # a github board sets no ID_PATTERN; a default inside ${…:-} would end at the regex's own '}'
  [ -n "${ID_PATTERN:-}" ] || ID_PATTERN='[A-Z][A-Z0-9]+(-[A-Z0-9]+){1,4}'
  [[ "$ADD_TITLE" =~ ^[^#$'\r\n']{3,120}$ ]] || die "status-board --add: the title must be one line of 3–120 characters with no '#' (got '$(safe_name "$ADD_TITLE")')"
  ! grep -qE "$ID_PATTERN" <<<"$ADD_TITLE" || die "status-board --add: the title names an item id ($(grep -oE "$ID_PATTERN" <<<"$ADD_TITLE" | head -1)) — that would make two items answer to it; reword it"
  [ "$ADD_RFC" = 0 ] || [ -z "$BODY_FILE" ] || die "status-board --add: --rfc and --body-file are exclusive (a feature gets an RFC line, a bug fix its description)"
  [ -z "$BODY_FILE" ] || [ -f "$BODY_FILE" ] || die "status-board --add: --body-file $BODY_FILE not found"
  [ -z "$BODY_FILE" ] || [ "$SOURCE" != tasks-repo ] || ! grep -qE "$ITEM_HEADING" "$BODY_FILE" \
    || die "status-board --add: a --body-file line starts a heading (item_heading) — it would forge a second item; indent it"
}
add_item() {
  local f ids prefix n
  add_title_ok
  # ids on the board AND in the ledger: an entry outlives its board item (merged, pruned), and reusing its id
  # would leave the new item behind the old entry, never run (code review 2026-10-22)
  local ld; ld="$( [ -f "$HERE/ledger.sh" ] && bash "$HERE/ledger.sh" dir 2>/dev/null)" || ld=""
  ids="$( { for f in todo doing "done" backlog; do grep -hE "$ITEM_HEADING" "$TROOT/$(col "$f")" 2>/dev/null; done | grep -oE "$ID_PATTERN"
            [ -n "$ld" ] && for f in "$ld"/*.json; do [ -f "$f" ] && basename "$f" .json; done; } | grep -E -- '-[0-9]+$')" || true
  if [ -n "$ids" ]; then prefix="$(sed -E 's/-[0-9]+$//' <<<"$ids" | sort | uniq -c | sort -rn | head -1 | awk '{print $2}')"
  else prefix="$(cfg '.id_prefix // empty')"
    [ -n "$prefix" ] || prefix="$(basename "$ROOT" | tr '[:lower:]' '[:upper:]' | tr -cd 'A-Z0-9' | cut -c1-3)"
    [[ "$prefix" =~ ^[A-Z][A-Z0-9]+$ ]] || prefix="IT"
  fi
  n="$( { grep -E "^$prefix-[0-9]+$" <<<"$ids" || true; } | sed -E 's/.*-//' | sort -n | tail -1)"; n=$(( ${n:-0} + 1 ))
  f="$TROOT/$(col todo)"; [ -f "$f" ] || die "status-board --add: no todo column at $f — run status-board.sh --init"
  { printf '\n## %s%s — %s\n' "$([ "$ADD_INC" = 1 ] && printf '🐞 ')" "$prefix-$n" "$ADD_TITLE"
    if [ "$ADD_RFC" = 1 ]; then printf 'rfc: %s/%s.md\n' "$(cfg '.orchestrate.rfc_dir // "docs/rfcs"' | sed 's:/*$::')" "$prefix-$n"; fi
    [ -z "$ADD_APP" ] || printf 'app: %s\n' "$ADD_APP"
    [ -z "$BODY_FILE" ] || tr -d '\r' < "$BODY_FILE"; } >> "$f" || die "status-board --add: cannot write $f"
  echo "$prefix-$n"
}

[ "$MODE" != as-untrusted ] || { as_untrusted "$ITEM_ID"; exit $?; }
case "$SOURCE" in
  tasks-repo)
    tasks_config
    [ "$MODE" = list ] && { [ "$LIST_COL" != review ] || die "status-board --list review: a tasks board has no review column"; column_items "$TROOT/$(col "$LIST_COL")" | cut -f1; exit 0; }
    [ "$MODE" = json ] && { need_fn board_json board-json.sh; board_json; exit $?; }
    case "$MODE" in item-url|item-trust|set-status) die "status-board --$MODE: a github-project board mode (this board is tasks-repo)" ;; esac
    [ "$MODE" = add ] && { add_item; exit $?; }
    case "$MODE" in item-steer|item-priority|item-position|item-owner) need_fn steer_print board-steer.sh; steer_print "$MODE" "$ITEM_ID"; exit $? ;; esac
    case "$MODE" in item-app) A="$(body_of "$ITEM_ID")" || exit 1; item_app_shape "status-board --item-app $ITEM_ID" "$(strip_comments <<<"$A")"; exit $? ;; esac
    case "$MODE" in item) item_body "$ITEM_ID" clean; exit $? ;; item-raw) item_body "$ITEM_ID" raw; exit $? ;; mark|locate) need_fn mark_item board-mark.sh; [ "$MODE" = mark ] || { locate_item "$ITEM_ID"; exit $?; }; mark_item "$ITEM_ID" "$MARK" "$WAS"; exit $? ;; item-rfc) item_rfc "$ITEM_ID"; exit $? ;; item-kind) item_kind "$ITEM_ID"; exit $? ;; item-repo) item_repo "$ITEM_ID"; exit $? ;; esac
    source_tasks ;;
  github-project)
    case "$MODE" in
      list|json|item|item-raw|item-kind|item-rfc|item-app|item-url|item-trust|add|set-status|item-steer|item-priority|item-position|item-owner) need_fn ghb_config board-github.sh; ghb_config ;;
      item-repo) die "status-board --item-repo: a github-project board is in-repo only — there is no repo to route to" ;;
      mark|locate) die "status-board --$MODE: a github-project board is published with ledger.sh publish (--set-status), not by editing a file" ;;
    esac
    case "$MODE" in
      json) need_fn board_json board-json.sh; board_json; exit $? ;;
      list) ghb_list "$LIST_COL"; exit $? ;; item) GT="$(ghb_text "$ITEM_ID")" || exit 1; as_untrusted "$ITEM_ID" <<<"$GT"; exit $? ;;
      item-raw) ghb_text "$ITEM_ID"; exit $? ;; item-kind) ghb_kind "$ITEM_ID"; exit $? ;; item-rfc) item_rfc "$ITEM_ID"; exit $? ;;
      item-app) A="$(ghb_text "$ITEM_ID")" || exit 1; item_app_shape "status-board --item-app $ITEM_ID" "$(strip_comments <<<"$A")"; exit $? ;;
      item-url) ghb_url "$ITEM_ID"; exit $? ;; item-trust) ghb_trust "$ITEM_ID"; exit $? ;;
      item-steer|item-priority|item-position|item-owner) need_fn steer_print board-steer.sh; steer_print "$MODE" "$ITEM_ID"; exit $? ;;
      add) ghb_add; exit $? ;; set-status) ghb_set_status "$ITEM_ID" "$SET_STATE" "$NOTE_FILE"; exit $? ;;
    esac
    source_github ;;
esac
