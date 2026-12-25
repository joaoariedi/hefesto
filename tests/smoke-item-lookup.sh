# shellcheck shell=bash
# shellcheck disable=SC2016,SC2034,SC2154  # sed scripts are single-quoted on purpose; the np_ fixture's variables are its file's
#
# item-heading-owner (HEF-90) smoke checks: on a tasks board an id answers with the heading it OWNS (its first id), never
# with one that only mentions it (FR-001, FR-002); two owned headings are refused by place (FR-003); --mark and --locate
# use the same lookup (FR-004); the bytes, a done item and a file under two column keys stay as they were (FR-005,
# FR-009, FR-010); a board edited between the lookup and the read is refused (FR-011); an entry holding another item's
# hash shows as drift (FR-007); the docs say so (FR-008). FR-006 is in tests/smoke-github-board.sh.
#
# SOURCED by tests/smoke-next-priority.sh before its cleanup, never run on its own: it reuses that part's np_ boards,
# runners and mutant helper.

if ! declare -F np_cols np_run np_sb np_mut np_unmut np_killed np_dirsha np_set head_ ok bad >/dev/null || [ -z "${np_w:-}" ] || [ -z "${np_kb:-}" ]; then
  if declare -F bad >/dev/null; then bad "tests/smoke-item-lookup.sh: source it from tests/smoke-next-priority.sh (needs its np_ fixture)"
  else echo "tests/smoke-item-lookup.sh: source it from tests/smoke-next-priority.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

# AB-2 mentions AB-1 in its heading, and carries the 🐞 and P0: a wrong heading gives a wrong text, kind and priority
IL_TWO=$'## 🐞 AB-2 — P0 the follow-up of AB-1\nbody two\n\n'
IL_ONE=$'## AB-1 — P3 the first one\nbody one\n\n'
IL_READS="--item --item-raw --item-kind --item-rfc --item-app --item-steer --item-priority --item-position --item-owner"
il_board() { NP_TODO="${1:-}"; NP_DOING="${2:-}"; NP_BACKLOG="${3:-}"; NP_DONE="${4:-}"; np_cols; }   # todo doing backlog done
il_kboard() { # $1 the external board's todo column; the other three are empty
  local c; for c in DOING BACKLOG DONE; do printf '# %s\n' "$c" > "$np_kb/tasks/$c.md"; done
  printf '# TODO\n%s' "$1" > "$np_kb/tasks/TODO.md"
}
il_ksb() { (cd "$np_kb" && bash "${NP_SB:-$REPO/hooks/status-board.sh}" "$@"); }
il_red() { bad "$1"; x_fail=1; }
il_no() { # $1 label, $2 the text the refusal holds, then status-board's arguments — non-zero, nothing on stdout
  local l="$1" need="$2" o rc=0; shift 2
  o="$(np_sb "$@" 2>"$np_t/err")" || rc=$?
  { [ "$rc" -ne 0 ] && [ -z "$o" ] && grep -qF -- "$need" "$np_t/err"; } \
    || il_red "$l: $1 must refuse with '$need' and an empty stdout — rc $rc '$(head -c 150 <<<"$o")' $(head -c 250 "$np_t/err")"
}
il_first() { # $1 --item|--item-kind|--mark → the sed that gives that reader its old lookup: the first line that mentions the id
  printf '%s' 's#at="\$(owned_heading "\$1" '"$1"')" || exit 1#at="$(printf "todo\\t%s\\t%s" "$TROOT/TODO.md" "$(grep -n -- "$1" "$TROOT/TODO.md" | head -1 | cut -d: -f1)")"#'
}

# --- FR-001, FR-002: the id's own heading, or no such item -----------------------------------------------------------------
# item-heading-owner/FR-001 item-heading-owner/FR-002
head_ "item-heading-owner: an id answers with the heading it owns, a mention is no item (item-heading-owner FR-001, FR-002, SC-001, SC-002)"
x_fail=0
il_is_one() { # $1 where AB-1 is, $2 nokind when it is in done — text, priority and kind are AB-1's own
  local o
  o="$(np_sb --item-raw AB-1 2>&1)"; [ "$o" = $'## AB-1 — P3 the first one\nbody one' ] || il_red "$1: --item-raw AB-1 is its own text (item-heading-owner/FR-001) — got $(head -c 200 <<<"$o")"
  o="$(np_sb --item AB-1 2>&1)"; { grep -qxF 'body one' <<<"$o" && ! grep -qF 'AB-2' <<<"$o" && ! grep -qF 'body two' <<<"$o"; } \
    || il_red "$1: --item AB-1 shows nothing of AB-2 (item-heading-owner/FR-001) — got $(head -c 200 <<<"$o")"
  o="$(np_sb --item-priority AB-1 2>&1)"; [ "$o" = 3 ] || il_red "$1: AB-1's priority is its own, 3 (item-heading-owner/FR-001) — got $(head -c 200 <<<"$o")"
  [ "${2:-}" = nokind ] && return 0
  o="$(np_sb --item-kind AB-1 2>&1)"; [ "$o" = feature ] || il_red "$1: AB-1's kind is its own, feature (item-heading-owner/FR-001) — got $(head -c 200 <<<"$o")"
}
il_own() {
  local o
  il_board "$IL_TWO$IL_ONE"; il_is_one "AB-2 above"
  il_board "$IL_ONE$IL_TWO"; il_is_one "AB-2 below"
  il_board "$IL_TWO" "$IL_ONE"; il_is_one "AB-1 in doing"
  il_board "$IL_TWO" "" "$IL_ONE"; il_is_one "AB-1 in backlog"
  il_board "$IL_TWO" "" "" "$IL_ONE"; il_is_one "AB-1 in done" nokind
  il_kboard $'## AB-2 — the follow-up of AB-1\nrepo: ops\n\n## AB-1 — the first one\nrepo: app\n'
  o="$(il_ksb --item-repo AB-1 2>&1)"; [ "$o" = "$(printf 'app\t%s' "$np_t/app")" ] || il_red "--item-repo AB-1 is AB-1's repo: line (item-heading-owner/FR-001) — got $o"
}
il_list() { # the list and the reads share one id rule: each heading once, under its first id
  local o; il_board "$IL_TWO$IL_ONE"; o="$(np_sb --list todo 2>&1)"
  [ "$o" = $'AB-2\nAB-1' ] || il_red "--list todo names each heading once, by its first id (item-heading-owner/FR-001) — got $(tr '\n' ' ' <<<"$o")"
}
il_mention() {
  local m o rc
  il_board "$IL_TWO"; rm -f "$np_wd"/*.json "$np_kd"/*.json
  for m in $IL_READS; do il_no "AB-1 is only mentioned (item-heading-owner/FR-002)" "AB-1: no such item" "$m" AB-1; done
  o="$(np_run "$np_w" register AB-1 --ref todo#AB-1 2>&1)"; rc=$?
  { [ "$rc" -ne 0 ] && [ ! -e "$np_wd/AB-1.json" ]; } || il_red "register of a mentioned id leaves no entry, in-repo (item-heading-owner/FR-002) — rc $rc $o"
  il_kboard $'## AB-2 — the follow-up of AB-1\nrepo: app\n'
  o="$(il_ksb --item-repo AB-1 2>"$np_t/err")"; rc=$?
  { [ "$rc" -ne 0 ] && [ -z "$o" ] && grep -qF 'AB-1: no such item' "$np_t/err"; } || il_red "--item-repo of a mentioned id refuses (item-heading-owner/FR-002) — rc $rc '$o' $(head -c 200 "$np_t/err")"
  o="$(np_run "$np_kb" register AB-1 --ref todo#AB-1 2>&1)"; rc=$?
  { [ "$rc" -ne 0 ] && [ ! -e "$np_kd/AB-1.json" ]; } || il_red "register of a mentioned id leaves no entry, external (item-heading-owner/FR-002) — rc $rc $o"
  il_board $'## ab-3 — an id outside id_pattern\n'; il_no "an id the board never lists (item-heading-owner/FR-002)" "ab-3: no such item" --item-raw ab-3
}
il_own; il_list; il_mention
IL_M1='s/ && !seen\[k\]++ {/ {/'
mut_run hooks/status-board.sh "a later id in a heading owns it too: the reads (item-heading-owner/FR-001)" np_killed status-board.sh "$IL_M1" il_own
mut_run hooks/status-board.sh "a later id in a heading owns it too: a mention answers (item-heading-owner/FR-002)" np_killed status-board.sh "$IL_M1" il_mention
mut_run hooks/status-board.sh "a later id in a heading owns it too: the list (item-heading-owner/FR-001)" np_killed status-board.sh "$IL_M1" il_list
mut_run hooks/status-board.sh "item_body back on the first mention (item-heading-owner/FR-001)" np_killed status-board.sh "$(il_first --item)" il_own
mut_run hooks/status-board.sh "item_kind back on the first mention (item-heading-owner/FR-001)" np_killed status-board.sh "$(il_first --item-kind)" il_own
[ "$x_fail" -eq 0 ] && ok "a tasks item reads its own text, priority, kind and repo in both orders and in every column; a mentioned id is no such item in every mode and registers nothing (item-heading-owner/FR-001, FR-002)"

# --- FR-003: two owned headings --------------------------------------------------------------------------------------------
# item-heading-owner/FR-003
head_ "item-heading-owner: an id that owns two headings is refused by place (item-heading-owner FR-003, SC-003)"
x_fail=0
il_two_modes() { # $1 the count, $2 the places — every mode refuses with exactly this one line, so no heading text
  local m opt o rc want
  for m in $IL_READS --mark --locate; do
    case "$m" in --item-kind) opt=--item-kind ;; --mark|--locate) opt=--mark ;; *) opt=--item ;; esac
    want="status-board $opt AB-1: $1 headings have AB-1 as their first id — $2 — only one may; reword the others"; rc=0
    if [ "$m" = --mark ]; then o="$(np_sb --mark AB-1 🔨 2>"$np_t/err")" || rc=$?; else o="$(np_sb "$m" AB-1 2>"$np_t/err")" || rc=$?; fi
    { [ "$rc" -ne 0 ] && [ -z "$o" ] && [ "$(cat "$np_t/err")" = "$want" ]; } \
      || il_red "$m AB-1 with $1 owned headings refuses naming $2 (item-heading-owner/FR-003) — rc $rc '$(head -c 150 <<<"$o")' $(head -c 300 "$np_t/err")"
  done
}
il_two() {
  local seven="" i
  il_board "$IL_ONE$IL_ONE"; il_two_modes 2 "TODO.md:2, TODO.md:5"
  il_board "$IL_ONE" "" "" $'\n'"$IL_ONE"; il_two_modes 2 "TODO.md:2, DONE.md:3"
  for i in 1 2 3 4 5 6 7; do seven+="## AB-1 — copy $i"$'\n'; done
  il_board "$seven"; il_two_modes 7 "TODO.md:2, TODO.md:3, TODO.md:4, TODO.md:5, TODO.md:6, +2 more"
}
il_two
mut_run hooks/status-board.sh "two owned headings no longer refused (item-heading-owner/FR-003)" np_killed status-board.sh 's/^  \[ "\$n" -eq 1 \] || die/  true || die/' il_two
mut_run hooks/status-board.sh "the lookup stops at the first column with a hit (item-heading-owner/FR-003)" np_killed status-board.sh 's/done < <(column_headings "\$f")$/&; [ -z "$hits" ] || break/' il_two
[ "$x_fail" -eq 0 ] && ok "two owned headings, in one column or in todo and done: every read mode, --mark and --locate refuse with the places only, five at most (item-heading-owner/FR-003)"

# --- FR-004: the marker goes on the owned heading ----------------------------------------------------------------------------
# item-heading-owner/FR-004
head_ "item-heading-owner: --mark, --locate and publish use the same lookup (item-heading-owner FR-004)"
x_fail=0
IL_MARKED=$'## 🔨 AB-1 — P3 the first one\nbody one\n\n'
il_todo_is() { [ "$(cat "$np_w/tasks/TODO.md"; echo x)" = "$(printf '# TODO\n%s' "$2"; echo x)" ] || il_red "$1 (item-heading-owner/FR-004) — got $(head -c 300 "$np_w/tasks/TODO.md")"; }
il_mark_refused() { # $1 label, $2 the refusal's text, $3 marker — and no column file changes
  local s; s="$(np_dirsha "$np_w/tasks")"
  il_no "$1 (item-heading-owner/FR-004)" "$2" --mark AB-1 "$3"
  [ "$s" = "$(np_dirsha "$np_w/tasks")" ] || il_red "$1: a refused --mark changes no column file (item-heading-owner/FR-004)"
}
il_mark() {
  local o
  il_board "$IL_TWO$IL_ONE"
  o="$(np_sb --locate AB-1 2>&1)"; [ "$o" = "$(printf 'TODO.md\t%s' "$np_w/tasks/TODO.md")" ] || il_red "--locate keeps its two fields (item-heading-owner/FR-004) — got $o"
  np_sb --mark AB-1 🔨 >/dev/null 2>&1; il_todo_is "AB-2 above: --mark AB-1 changes AB-1's line only" "$IL_TWO$IL_MARKED"
  il_board "$IL_ONE$IL_TWO"; np_sb --mark AB-1 🔨 >/dev/null 2>&1; il_todo_is "AB-2 below: --mark AB-1 changes AB-1's line only" "$IL_MARKED$IL_TWO"
  il_board "$IL_TWO" "$IL_ONE"
  o="$(np_sb --locate AB-1 2>&1)"; [ "$o" = "$(printf 'DOING.md\t%s' "$np_w/tasks/DOING.md")" ] || il_red "--locate names the owner's column, not the mention's (item-heading-owner/FR-004) — got $o"
  np_sb --mark AB-1 🔨 >/dev/null 2>&1; il_todo_is "AB-1 in doing: todo is untouched" "$IL_TWO"
  grep -qxF '## 🔨 AB-1 — P3 the first one' "$np_w/tasks/DOING.md" || il_red "--mark lands in doing (item-heading-owner/FR-004) — $(head -c 200 "$np_w/tasks/DOING.md")"
  il_board "$IL_TWO"; il_mark_refused "a mentioned id" "AB-1: no such item" 🔨
  il_board "$IL_ONE$IL_ONE"; il_mark_refused "a doubly owned id" "2 headings have AB-1" 🔨
}
il_mark_id() { # a marker that is itself an id would own the heading it is put on
  il_board "$IL_ONE"; il_mark_refused "a marker that matches id_pattern" "marker 'IN-REVIEW' matches id_pattern" IN-REVIEW
}
il_marked_by_id() { # an id-shaped marker written before --mark refused one: the refusal names the place, and how to repair it
  local cfg="$np_w/.claude/project-status.json" m s why="a publish marker that matches id_pattern stands before AB-1 and owns the heading; delete that marker by hand"
  il_board $'## 🔨 IN-REVIEW 🐞 AB-1 — P3 the first one\nbody one\n\n## IN-REVIEW AB-2 — the follow-up of AB-3\n'; s="$(np_dirsha "$np_w/tasks")"
  cp "$cfg" "$np_t/cfg.bak"; jq '.orchestrate.publish_markers = {"pr": "IN-REVIEW"}' "$np_t/cfg.bak" > "$cfg"
  for m in --item-raw --item-kind --locate; do il_no "an id-shaped marker (item-heading-owner/FR-002)" " — TODO.md:2: $why" "$m" AB-1; done
  il_no "an id-shaped marker (item-heading-owner/FR-004)" " — TODO.md:2: $why" --mark AB-1 -
  il_no "a mention behind an id-shaped marker (item-heading-owner/FR-002)" "AB-3: no such item" --item-raw AB-3
  ! grep -qF 'publish marker' "$np_t/err" || il_red "AB-3 is only mentioned: nothing to repair (item-heading-owner/FR-002) — $(head -c 300 "$np_t/err")"
  mv "$np_t/cfg.bak" "$cfg"
  il_no "a marker the config no longer names, from --was (item-heading-owner/FR-004)" " — TODO.md:5: a publish marker" --mark AB-2 - --was IN-REVIEW
  [ "$s" = "$(np_dirsha "$np_w/tasks")" ] || il_red "an id-shaped marker: a refusal changes no column file (item-heading-owner/FR-004)"
}
il_publish() { # publish hashes AB-1's text and marks AB-1
  local o
  il_board "$IL_TWO$IL_ONE"; rm -f "$np_wd"/*.json; cp "$np_w/.claude/project-status.json" "$np_t/cfg.bak"
  jq '.orchestrate.publish = true' "$np_t/cfg.bak" > "$np_w/.claude/project-status.json"
  np_run "$np_w" register AB-1 --ref todo#AB-1 >/dev/null 2>&1; np_set "$np_wd" AB-1 '.phase = "implement"'
  o="$(np_run "$np_w" publish AB-1 2>&1)" || il_red "publish AB-1 passes (item-heading-owner/FR-004) — $o"
  mv "$np_t/cfg.bak" "$np_w/.claude/project-status.json"
  il_todo_is "publish AB-1 marks AB-1's own heading" "$IL_TWO$IL_MARKED"
}
il_mark; il_mark_id; il_marked_by_id; il_publish
mut_run hooks/status-board.sh "an id-shaped marker's place is not named (item-heading-owner/FR-004)" np_killed status-board.sh 's/{hits:+ — .*}"$/{hits:+}"/' il_marked_by_id
mut_run hooks/board-mark.sh "any id behind an id-shaped marker counts as its item (item-heading-owner/FR-002)" np_killed board-mark.sh 's/^      \[ "\${ids%%.*" != "\$1" \] ||/      ! grep -qxF -- "$1" <<<"$ids" ||/' il_marked_by_id
mut_run hooks/board-mark.sh "the marker --was names is not looked for (item-heading-owner/FR-004)" np_killed board-mark.sh 's/publish_marker_set "\${WAS:-}"/publish_marker_set/' il_marked_by_id
mut_run hooks/board-mark.sh "item_column back on the first mention (item-heading-owner/FR-004)" np_killed board-mark.sh "$(il_first --mark)" il_mark
mut_run hooks/board-mark.sh "item_column back on the first mention: publish (item-heading-owner/FR-004)" np_killed board-mark.sh "$(il_first --mark)" il_publish
mut_run hooks/board-mark.sh "a marker that matches id_pattern gets no refusal of its own (item-heading-owner/FR-004)" np_killed board-mark.sh '/matches id_pattern — choose another marker/d' il_mark_id
[ "$x_fail" -eq 0 ] && ok "--mark and publish change the owned heading only, --locate names its column; a mentioned or doubly owned id, or a marker that is an id, changes no file (item-heading-owner/FR-004)"

# --- FR-011: the board edited between the lookup and the read ------------------------------------------------------------------
# item-heading-owner/FR-011
head_ "item-heading-owner: a board that changed during the read is refused (item-heading-owner FR-011)"
x_fail=0
# No timing: a hooks copy whose lookup answers one line too far. np_mut changes one file, so --mark's own copy shifts in
# board-mark.sh when the check removed is board-mark.sh's.
IL_SHIFT='s/"\$at"\$/"$((at + 1))"$/'
IL_SHIFT_MARK='s/"\$f" "\$n"$/"$f" "$((n + 1))"/'
IL_LOOSE='s/^  \[ "\$(column_headings - .*/  grep -qF -- "$1" <<<"$5" \\/'
il_stale() { # the arguments: one mode. The shifted line is AB-1's body, then another item's heading that mentions AB-1
  local t s
  for t in "$IL_ONE" $'## AB-1 — P3 the first one\n## 🐞 AB-2 — P0 the follow-up of AB-1\nbody two\n'; do
    il_board "$t"; s="$(np_dirsha "$np_w/tasks")"
    il_no "the line moved (item-heading-owner/FR-011)" "AB-1: TODO.md:3 no longer holds its heading" "$@"
    [ "$s" = "$(np_dirsha "$np_w/tasks")" ] || il_red "$1: a moved line changes no column and leaves no temp file (item-heading-owner/FR-011) — $(ls -A "$np_w/tasks" | tr '\n' ' ')"
  done
}
il_stale_raw() { il_stale --item-raw AB-1; }
il_stale_kind() { il_stale --item-kind AB-1; }
il_stale_mark() { il_stale --mark AB-1 🔨; }
if np_mut status-board.sh "$IL_SHIFT"; then il_stale_raw; il_stale --item AB-1; il_stale_kind; il_stale_mark; else x_fail=1; fi; np_unmut
if np_mut board-mark.sh "$IL_SHIFT_MARK"; then il_stale_mark; else x_fail=1; fi; np_unmut
mut_run hooks/status-board.sh "check_owned accepts any line (item-heading-owner/FR-011)" np_killed status-board.sh "$IL_SHIFT; "'s/^  \[ "\$(column_headings - .*/  true \\/' il_stale_raw
mut_run hooks/status-board.sh "check_owned accepts a mention: --item-raw (item-heading-owner/FR-011)" np_killed status-board.sh "$IL_SHIFT; $IL_LOOSE" il_stale_raw
mut_run hooks/status-board.sh "check_owned accepts a mention: --item-kind (item-heading-owner/FR-011)" np_killed status-board.sh "$IL_SHIFT; $IL_LOOSE" il_stale_kind
mut_run hooks/status-board.sh "check_owned accepts a mention: --mark (item-heading-owner/FR-011)" np_killed status-board.sh "$IL_SHIFT; $IL_LOOSE" il_stale_mark
mut_run hooks/status-board.sh "item_body does not check its line (item-heading-owner/FR-011)" np_killed status-board.sh "$IL_SHIFT; "'s/^  check_owned "\$1" --item "\$(col .*$//' il_stale_raw
mut_run hooks/status-board.sh "item_kind does not check its line (item-heading-owner/FR-011)" np_killed status-board.sh "$IL_SHIFT; "'s/check_owned "\$1" --item-kind .*$//' il_stale_kind
mut_run hooks/board-mark.sh "mark_item does not check its line (item-heading-owner/FR-011)" np_killed board-mark.sh "$IL_SHIFT_MARK; "'/^  ( check_owned /d' il_stale_mark
[ "$x_fail" -eq 0 ] && ok "a line that no longer holds the id's heading is refused by --item, --item-raw, --item-kind and --mark, with no file changed and no temp file left (item-heading-owner/FR-011)"

# --- FR-005, FR-009, FR-010: what stays as it was -------------------------------------------------------------------------------
# item-heading-owner/FR-005 item-heading-owner/FR-009 item-heading-owner/FR-010
head_ "item-heading-owner: the bytes, one file under two column keys, a done item (item-heading-owner FR-005, FR-009, FR-010)"
x_fail=0
il_raw_is() { # $1 id, $2 the exact bytes: the hash the ledger stores is taken over them
  np_sb --item-raw "$1" > "$np_t/raw" 2>&1; printf '%s' "$2" > "$np_t/want"
  cmp -s "$np_t/raw" "$np_t/want" || il_red "--item-raw $1 is byte-exact (item-heading-owner/FR-005) — got $(head -c 200 "$np_t/raw")"
}
il_bytes() { # the item ends at the next item heading, one with no id included; the last one at the end of the file
  il_board $'## 🐞 AB-1 — one\t\n\n- a \\n b\n#### deeper\n\n\n## Notes with no id\nnotes\n\n### AB-4 — last\nno newline at the end'
  il_raw_is AB-1 $'## 🐞 AB-1 — one\t\n\n- a \\n b\n#### deeper\n'
  il_raw_is AB-4 $'### AB-4 — last\nno newline at the end\n'
}
il_broken() { # item-heading-owner/FR-005: the next heading holds a byte that is no UTF-8 — the item keeps its text, both ways
  local o LC_ALL; LC_ALL="$(locale -a 2>/dev/null | grep -iE '^(C|en_US)\.utf-?8$' | head -n 1)"; export LC_ALL   # in the C locale the old cut worked
  il_board $'## AB-1 — P3 the first one\nbody one\n\n## AB-2 — P0 caf\xe9 follow-up\nbody two\n\n'
  o="$(np_sb --item-raw AB-1 2>"$np_t/err")" || il_red "a broken byte in the next heading: --item-raw AB-1 must answer (item-heading-owner/FR-005) — $(head -c 200 "$np_t/err")"
  [ "$o" = $'## AB-1 — P3 the first one\nbody one' ] || il_red "a broken byte in the next heading leaves AB-1 its text (item-heading-owner/FR-005) — got '$(head -c 200 <<<"$o")'"
  grep -qxF 'body one' <<<"$(np_sb --item AB-1 2>/dev/null)" || il_red "a broken byte in the next heading: --item AB-1 shows its body (item-heading-owner/FR-005)"
}
il_escape() { # an item_heading with a backslash: the item ends where the list starts the next one (review of HEF-90)
  local cfg="$np_w/.claude/project-status.json"
  il_board $'## (AB-1) one\nbody one\n\n## (AB-2) two\nbody two\n'; cp "$cfg" "$np_t/cfg.bak"
  jq '.item_heading = "^## \\("' "$np_t/cfg.bak" > "$cfg"
  il_raw_is AB-1 $'## (AB-1) one\nbody one\n'; il_raw_is AB-2 $'## (AB-2) two\nbody two\n'
  mv "$np_t/cfg.bak" "$cfg"
}
# Decision O1: grep -E finds the end as well as the start. "##tag:" is a heading only to a grep that reads [ \t] as a
# blank, a backslash or a t, so the expected end is taken from this machine's own grep, not written here.
il_escape_blank() { # $1 the item_heading
  local cfg="$np_w/.claude/project-status.json" e n
  il_board $'## AB-1 — one\nbody one\n##tag: a body line\nstill one\n## AB-2 — two\nbody two\n'; cp "$cfg" "$np_t/cfg.bak"
  jq --arg h "$1" '.item_heading = $h' "$np_t/cfg.bak" > "$cfg"
  e="$(grep -nE -- "$1" "$np_w/tasks/TODO.md" | sed -n '2s/:.*//p')"
  n="$(np_sb --list todo 2>&1)"; [ "$n" = $'AB-1\nAB-2' ] || il_red "item_heading '$1' lists both items (item-heading-owner/FR-005) — got $n"
  il_raw_is AB-1 "$(sed -n "2,$((${e:-99} - 1))p" "$np_w/tasks/TODO.md")"$'\n'; il_raw_is AB-2 $'## AB-2 — two\nbody two\n'
  mv "$np_t/cfg.bak" "$cfg"
}
il_escape_s() { il_escape_blank '^##\s'; }
il_escape_t() { il_escape_blank '^##[ \t]'; }
il_same_file() { # item-heading-owner/FR-009
  local cfg="$np_w/.claude/project-status.json" o
  il_board "$IL_ONE"; cp "$cfg" "$np_t/cfg.bak"
  jq '.columns.backlog = "TODO.md"' "$np_t/cfg.bak" > "$cfg"; o="$(np_sb --item-kind AB-1 2>&1)"; mv "$np_t/cfg.bak" "$cfg"
  [ "$o" = feature ] || il_red "backlog configured as TODO.md: its headings count once (item-heading-owner/FR-009) — got $o"
  rm -f "$np_w/tasks/BACKLOG.md"; ln -s TODO.md "$np_w/tasks/BACKLOG.md"; o="$(np_sb --item-kind AB-1 2>&1)"; rm -f "$np_w/tasks/BACKLOG.md"; np_cols
  [ "$o" = feature ] || il_red "BACKLOG.md linked to TODO.md: its headings count once (item-heading-owner/FR-009) — got $o"
}
il_done() { # item-heading-owner/FR-010
  local o s
  il_board "" "" "" "$IL_ONE"; s="$(np_dirsha "$np_w/tasks")"
  il_no "a done item has no kind (item-heading-owner/FR-010)" "status-board --item-kind AB-1: no such item in TODO.md, DOING.md or BACKLOG.md under" --item-kind AB-1
  o="$(np_sb --mark AB-1 🔨 2>&1)"; { [ "$o" = "AB-1 is in DONE.md — the column says it; not marked" ] && [ "$s" = "$(np_dirsha "$np_w/tasks")" ]; } \
    || il_red "--mark leaves a done item unmarked, with its message (item-heading-owner/FR-010) — got $o"
  o="$(np_sb --locate AB-1 2>&1)"; [ "$o" = "$(printf 'done\t-')" ] || il_red "--locate of a done item (item-heading-owner/FR-010) — got $o"
  o="$(np_sb --item AB-1 2>&1)"; grep -qxF 'body one' <<<"$o" || il_red "--item still prints a done item (item-heading-owner/FR-010) — got $o"
}
il_bytes; il_broken; il_escape; il_escape_s; il_escape_t; il_same_file; il_done
mut_run hooks/status-board.sh "an item runs past the next heading (item-heading-owner/FR-005)" np_killed status-board.sh 's/^  \[ -z "\$e" \] || body=/  true || body=/' il_bytes
mut_run hooks/status-board.sh "the next heading's line number cut in the locale (item-heading-owner/FR-005)" np_killed status-board.sh 's/| LC_ALL=C sed -n .2s/| sed -n '"'"'2s/' il_broken
# The mutant prints "<n>:" as grep does and drops awk's escape warning, so it is right on a pattern with no backslash
# (il_awk_plain) and goes red only on the text of a pattern awk rewrites.
IL_AWK='s/e="\$(grep -naE -- "\$ITEM_HEADING" <<<"\$body"/e="$(awk -v h="$ITEM_HEADING" "\\$0 ~ h { print NR \\":\\" }" <<<"$body" 2>\/dev\/null/'
il_awk_plain() { np_mut status-board.sh "$IL_AWK" || { np_unmut; return 0; }; il_escape_blank '^## '; np_unmut; }
il_awk_plain
mut_run hooks/status-board.sh "the end of an item found by awk -v again (item-heading-owner/FR-005)" np_killed status-board.sh "$IL_AWK" il_escape_s
mut_run hooks/status-board.sh "one file under two column keys counted twice (item-heading-owner/FR-009)" np_killed status-board.sh 's/\[ "\$f" -ef "\$s" \] \&\& continue 2/:/' il_same_file
mut_run hooks/status-board.sh "item_kind answers for a done item (item-heading-owner/FR-010)" np_killed status-board.sh 's/^  \[ "\$c" != .done. \] || die/  true || die/' il_done
[ "$x_fail" -eq 0 ] && ok "--item-raw keeps its bytes, a file under two column keys counts once, a done item has no kind and takes no marker (item-heading-owner/FR-005, FR-009, FR-010)"

# --- FR-007: an entry registered from the wrong text ------------------------------------------------------------------------------
# item-heading-owner/FR-007
head_ "item-heading-owner: an entry holding another item's hash shows as drift (item-heading-owner FR-007)"
x_fail=0
il_drift() {
  local o rc sl; sl="$(dirname "${NP_LG:-$REPO/hooks/ledger.sh}")/session-launch.sh"; mkdir -p "$np_t/cc"
  il_launch() { (cd "$np_w" && env -u CLAUDE_CODE_SESSION_ID CLAUDE_CONFIG_DIR="$np_t/cc" bash "$sl" implement AB-1 --dry-run 2>&1); }
  il_board "$IL_TWO$IL_ONE"; rm -f "$np_wd"/*.json
  np_run "$np_w" register AB-1 --ref todo#AB-1 >/dev/null 2>&1
  printf '%s\n' "${IL_TWO%%$'\n\n'}" > "$np_t/two.raw"; np_set "$np_wd" AB-1 ".source.body_sha256 = \"$(np_sha "$np_t/two.raw")\""
  o="$(il_launch)"; rc=$?
  { [ "$rc" -ne 0 ] && grep -qF 'AB-1: item text changed since claim' <<<"$o"; } || il_red "an entry with AB-2's hash is refused at launch (item-heading-owner/FR-007) — rc $rc $(head -c 300 <<<"$o")"
  np_sb --item-raw AB-1 > "$np_t/one.raw" 2>/dev/null; np_run "$np_w" record AB-1 --body-file "$np_t/one.raw" >/dev/null 2>&1
  o="$(il_launch)"; rc=$?; [ "$rc" = 0 ] || il_red "re-hashed from AB-1's own text, the launch passes (item-heading-owner/FR-007) — rc $rc $(head -c 300 <<<"$o")"
}
il_drift
mut_run hooks/status-board.sh "item_body back on the first mention: the launch (item-heading-owner/FR-007)" np_killed status-board.sh "$(il_first --item)" il_drift
rm -f "$np_wd"/*.json
[ "$x_fail" -eq 0 ] && ok "an entry registered from another item's text is refused at launch as changed since claim, and passes once re-hashed (item-heading-owner/FR-007)"

# --- FR-008: the docs ----------------------------------------------------------------------------------------------------------------
# item-heading-owner/FR-008
head_ "item-heading-owner: the docs state the rule and the refusal (item-heading-owner FR-008)"
x_fail=0
# the changelog entry that holds this change: [Unreleased], or the release that shipped it
il_cl="$(awk '/^## \[/ { if (hit) exit; e = "" } { e = e $0 "\n" } /HEF-90/ { hit = 1 } END { if (hit) printf "%s", e }' "$REPO/CHANGELOG.md")"
for il_w in 'first id' 'two headings' 'reword' 'changed since claim' 'backslash escape' '[[:space:]]' 'Delete that marker by hand'; do
  grep -qF -- "$il_w" <<<"$il_cl" || il_red "CHANGELOG.md: the HEF-90 entry says '$il_w' (item-heading-owner/FR-008)"
done
il_row="$(grep -F '`status-board.sh` | `/hefesto:hef.status`' "$REPO/docs/hooks.md")"
for il_w in 'the heading in which it is the first id' 'an id that owns two headings is refused' 'a marker that itself matches `id_pattern`'; do
  grep -qF -- "$il_w" <<<"$il_row" || il_red "docs/hooks.md: the status-board.sh row says '$il_w' (item-heading-owner/FR-008)"
done
grep -qF 'write `[[:space:]]`, never a backslash escape' "$REPO/commands/hef.status.md" \
  || il_red "commands/hef.status.md: the configuration says how item_heading names a blank (item-heading-owner/FR-008)"
[ "$x_fail" -eq 0 ] && ok "docs/hooks.md and the changelog state the ownership rule, the two-heading refusal and what to do (item-heading-owner/FR-008)"
