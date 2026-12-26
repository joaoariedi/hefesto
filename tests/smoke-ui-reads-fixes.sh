# shellcheck shell=bash
# shellcheck disable=SC2016,SC2154  # jq programs and sed scripts are single-quoted on purpose; the ur_ names are smoke-ui-reads.sh's
#
# ui-reads-fixes (HEF-93) smoke checks of the board read: which headings a comment may hide (D3 to D6), the value lines a
# comment left open hides, a board that changes while it is read (D7), and the contract's text. Each rule has its mutant.
# D1 and D2, the evidence files, are in tests/smoke-ui-reads-security.sh.
#
# SOURCED by tests/smoke.sh after tests/smoke-ui-reads.sh, whose fixture and helpers it uses, and before
# tests/smoke-ui-reads-security.sh, which removes that fixture.

if ! declare -F ur_sb ur_col ur_clean ur_killed ur_is ur_no ur_red head_ ok bad >/dev/null || [ -z "${ur_t:-}" ] || [ ! -d "${ur_t:-}" ]; then
  if declare -F bad >/dev/null; then bad "tests/smoke-ui-reads-fixes.sh: source it after tests/smoke-ui-reads.sh and before its security part (needs the ur_ fixture)"
  else echo "tests/smoke-ui-reads-fixes.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

# --- FR-004, FR-005, FR-006: a heading that may be commented ---------------------------------------------------------------------
# ui-reads-fixes/FR-004 ui-reads-fixes/FR-005 ui-reads-fixes/FR-006
head_ "ui-reads fixes: a heading that may be commented is listed by its id alone, and no text of a comment is shown (ui-reads-fixes FR-004..006, SC-003, SC-005)"
x_fail=0
ur_only() { # $1 label, $2 the text of TODO → UR_O, the board with that one column filled; no SECRET in it, and --list's ids
  UR_O=""; ur_clean; ur_col "$ur_w" TODO "$2"; ur_col "$ur_w" DOING ''; ur_col "$ur_w" BACKLOG ''; ur_col "$ur_w" DONE ''
  UR_O="$(ur_sb "$ur_w" --json 2>"$ur_t/err")"
  ! grep -qF SECRET <<<"$UR_O" || ur_red "$1: text from inside a comment is shown (ui-reads-fixes/FR-004)"
  ur_ids "$1"
}
ur_ids() { # $1 label: the ids in items are those --list prints (SC-003)
  local a b; a="$(ur_sb "$ur_w" --list todo 2>/dev/null | sort -u | tr '\n' ' ')"; b="$(jq -r '.items[] | select(.column == "todo") | .id' <<<"$UR_O" 2>/dev/null | sort -u | tr '\n' ' ')"
  { [ -n "$a" ] && [ "$a" = "$b" ]; } || ur_red "$1: items holds the ids --list prints (ui-reads-fixes/FR-006, SC-003) — '$b' and '$a'"
}
UR_BARE='def bare: .title == .id and ([.category, .priority, .kind, .repo, .app, .rfc, .subject, .size] | all(. == null)); '   # a row by its id alone
ur_fence_heading() { # D3: a `## ` line in a code block, then a parked item
  ur_only D3 $'## HEF-1 — a\n```\ncode\n## x\n```\n<!-- parked\n## 🐞 HEF-9 — SECRET plan [P0]\npriority: P0\n-->\n\n## HEF-2 — b\npriority: P2\n'
  ur_is "D3: the parked item is there by its id alone, the others whole (ui-reads-fixes/FR-005)" "$UR_BARE"'[.items[] | [.id, .title, .priority, .position]] == [["HEF-1", "a", null, 1], ["HEF-9", "HEF-9", null, 2], ["HEF-2", "b", 2, 3]] and (.items[1] | bare)' "$UR_O"
  ur_is "D3: one problem, with the line of the <!-- (ui-reads-fixes/FR-005)" '[.problems[] | "\(.id) \(.field)"] == ["HEF-9 column"] and (.problems[0].why | contains("on line 7 of the todo column"))' "$UR_O"
}
ur_fence_mark() { # D4: a <!-- in the code block after that line, and a note in a later item
  ur_only D4 $'## HEF-1 — a\n```\n## x\n<!--\n```\n\n## HEF-2 — live\npriority: P2\n\n## HEF-3 — c\n<!-- note -->\npriority: P3\n'
  ur_is "D4: a live item after a mark in a code block is in items (ui-reads-fixes/FR-005, FR-006)" "$UR_BARE"'[.items[].id] == ["HEF-1", "HEF-2", "HEF-3"] and (.items[1:3] | all(bare)) and [.problems[] | "\(.id) \(.field)"] == ["HEF-2 column", "HEF-3 column"]' "$UR_O"
}
ur_crlf() { # D5: the closing fence of a CRLF file
  local t=$'## HEF-1 — a\n```\ncode\n```\n<!-- parked\n## HEF-9 — SECRET plan\n-->\n\n## HEF-2 — b\npriority: P2\n'
  ur_only D5 "$(sed $'s/$/\r/' <<<"$t")"$'\n'
  ur_is "D5: CRLF line ends change nothing (ui-reads-fixes/FR-004)" '[.items[] | [.id, .title, .priority]] == [["HEF-1", "a", null], ["HEF-9", "HEF-9", null], ["HEF-2", "b", 2]] and [.problems[] | "\(.id) \(.field)"] == ["HEF-9 column"]' "$UR_O"
}
ur_long_fence() { # D6: a four-backtick fence that holds a three-backtick line
  ur_only D6 $'## HEF-1 — a\n````\n```\n````\n<!-- parked\n## HEF-9 — SECRET plan\n-->\n\n## HEF-2 — b\npriority: P2\n'
  ur_is "D6: a fence of any length changes nothing (ui-reads-fixes/FR-004)" '[.items[] | [.id, .title, .priority]] == [["HEF-1", "a", null], ["HEF-9", "HEF-9", null], ["HEF-2", "b", 2]] and [.problems[] | "\(.id) \(.field)"] == ["HEF-9 column"]' "$UR_O"
}
ur_quoted() { # SC-005: the three sentences of this repository's own tasks/TODO.md that quote a mark, which nothing closes
  ur_only quoted $'## HEF-1 — a\npriority: P1\noutside `forward_open_row`; a branch name holding `<!--` makes the conflict block\'s reason unreadable in\n\n## HEF-2 — b\npriority: P2\n- A `<!-->` comment hides a kind-1 question (`:292`).\n\n## HEF-3 — c\npriority: P3\n   - A `## ` line inside a code block ends the block, and a later comment is missed, or a `<!--` in the block opens one.\n\n## 🐞 HEF-4 — d\npriority: P4\nsize: S\n'
  ur_is "a mark quoted in a sentence costs no title and no value (ui-reads-fixes/FR-004, SC-005)" '[.items[] | [.id, .title, .priority, .kind, .size]] == [["HEF-1", "a", 1, "feature", null], ["HEF-2", "b", 2, "feature", null], ["HEF-3", "c", 3, "feature", null], ["HEF-4", "d", 4, "incident", "S"]] and .problems == []' "$UR_O"
  # the words before a closed comment are not before the next mark: the look back ends at the last --> of the line
  ur_only "two marks" $'## HEF-1 — a\nword <!-- a --> <!-- b\n\n## HEF-9 — SECRET\n'
  ur_is "the second mark of a line counts when only a closed comment stands before it (ui-reads-fixes/FR-004)" '[.items[] | [.id, .title]] == [["HEF-1", "a"], ["HEF-9", "HEF-9"]] and [.problems[] | "\(.id) \(.field)"] == ["HEF-9 column"]' "$UR_O"
}
ur_all_commented() { # an id whose headings are all commented keeps the one problem that names the places
  ur_only "all commented" $'<!-- parked\n## HEF-9 — SECRET one\n\n## HEF-9 — SECRET two\n-->\n\n## HEF-2 — b\n'
  ur_is "an id with two commented headings: one row, one problem (ui-reads-fixes/FR-005)" "$UR_BARE"'[.items[].id] == ["HEF-9", "HEF-2"] and (.items[0] | bare) and (.problems | length) == 1 and (.problems[0] | .id == "HEF-9" and .field == "column" and (.why | startswith("2 headings have HEF-9 as their first id (todo 1, todo 2)")))' "$UR_O"
}
ur_closed_value() { # a value in a closed comment is not lost: the visible one counts, also when a parked item follows
  ur_only "closed value" $'## HEF-1 — a\n<!-- was:\npriority: P0\n-->\npriority: P3\n\n<!-- parked\n## HEF-9 — SECRET\n-->\n'
  ur_is "a value in a closed comment is not named (ui-reads-fixes/FR-006)" '.items[0].priority == 3 and [.problems[] | "\(.id) \(.field)"] == ["HEF-9 column"]' "$UR_O"
}
ur_lost_line() { # a value line hidden by the item's own open mark is named, also when a later item's text closes it
  ur_only "lost line" $'## HEF-1 — a\nthe <!-- token is lost\npriority: P1\n\n## HEF-2 — b\nA --> B\n'
  ur_is "a value line that a later item's arrow hides is null and named (ui-reads-fixes/FR-006)" '.items[0].title == "a" and .items[0].priority == null and [.problems[] | "\(.id) \(.field)"] == ["HEF-1 text", "HEF-2 column"] and (.problems[0].why | contains("hides its priority: line"))' "$UR_O"
}
ur_id_in_comment() { # the id --list gives the heading stands in a comment, and the visible one only starts like it
  ur_only "id in a comment" $'## HEF-2 — b\n\n## <!-- HEF-1 --> HEF-12 fix login\npriority: P1\n'
  ur_is "HEF-1 in a comment is not the visible HEF-12 (ui-reads-fixes/FR-005)" "$UR_BARE"'[.items[].id] == ["HEF-2", "HEF-1"] and (.items[1] | bare) and [.problems[] | "\(.id) \(.field)"] == ["HEF-1 column"]' "$UR_O"
}
ur_id_in_comment; ur_fence_heading; ur_fence_mark; ur_crlf; ur_long_fence; ur_quoted; ur_all_commented; ur_closed_value; ur_lost_line
UR_NO_CLOSED='s/then .spans += \[\[(.from \/\/ .line), (.line + (\$c\[0\] | nl))\]\] | .from = null/then .from = null/'
mut_run hooks/board-json.sh "D3: the range of a closed comment not kept (ui-reads-fixes/FR-004)" ur_killed board-json.sh "$UR_NO_CLOSED" ur_fence_heading
mut_run hooks/board-json.sh "D5: the same on a CRLF file (ui-reads-fixes/FR-004)" ur_killed board-json.sh "$UR_NO_CLOSED" ur_crlf
mut_run hooks/board-json.sh "D6: the same after a long fence (ui-reads-fixes/FR-004)" ur_killed board-json.sh "$UR_NO_CLOSED" ur_long_fence
mut_run hooks/board-json.sh "the id of a heading looked for as a piece of text (ui-reads-fixes/FR-005)" ur_killed board-json.sh 's/(if \$shown\[\$n | tostring\] == \$id then/(if $l[$n - 1] | visible | contains($id) then/' ur_id_in_comment
mut_run hooks/board-json.sh "D4: a commented row dropped from items (ui-reads-fixes/FR-006)" ur_killed board-json.sh 's/\[\$rows\[\].item\]/[$rows[] | select(any(.problems[]; .field == "column") | not) | .item]/' ur_fence_mark
mut_run hooks/board-json.sh "a mark quoted in a sentence comments out the items after it (ui-reads-fixes/FR-004)" ur_killed board-json.sh 's/ and (\$p\[\$k - 1\] | in_words | not) then/ then/' ur_quoted
mut_run hooks/board-json.sh "the look back past a closed comment (ui-reads-fixes/FR-004)" ur_killed board-json.sh 's/def in_words: split("-->") | last/def in_words: ./' ur_quoted
mut_run hooks/board-json.sh "a commented heading's values read (ui-reads-fixes/FR-005)" ur_killed board-json.sh 's/ and .places == null and .commented == null) as \$readable/ and .places == null) as $readable/' ur_fence_heading
mut_run hooks/board-json.sh "a commented heading's kind read (ui-reads-fixes/FR-005)" ur_killed board-json.sh 's/(if .places != null or .commented != null then {} elif has("kind")/(if .places != null then {} elif has("kind")/' ur_fence_heading
mut_run hooks/board-json.sh "the title of an id whose headings are all commented read from its text (ui-reads-fixes/FR-005)" ur_killed board-json.sh 's/title: (if .commented != null then .id/title: (if .commented != null and .places == null then .id/' ur_all_commented
mut_run hooks/board-json.sh "a value in a closed comment named as lost (ui-reads-fixes/FR-006)" ur_killed board-json.sh 's/def stray_problem(\$id): \[/def stray_problem($id): . as $t | [/; s/select(any(\$lost\[\]; \[lines_in(\$k)\] != \[\]))/select($lost != [] and [$t | lines_in($k)] != [$t | lines_of($k)])/' ur_closed_value
mut_run hooks/board-json.sh "nothing named when a later item closes the comment (ui-reads-fixes/FR-006)" ur_killed board-json.sh 's/^\( *\)commented: (first/\1parks: any($spans[]; .[0] >= $n and .[0] < $stop and .[1] >= $stop), commented: (first/; s/\[if \$readable then .text | stray_problem/[if $readable and (.parks | not) then .text | stray_problem/' ur_lost_line
[ "$x_fail" -eq 0 ] && ok "code blocks with a heading, CRLF ends and long fences hide nothing and show nothing of a comment; a heading that may be commented is a row by its id with one problem; a quoted mark costs no value (ui-reads-fixes/FR-004..006)"

# --- FR-007: a board that changes while it is read -----------------------------------------------------------------------------------
# ui-reads-fixes/FR-007
head_ "ui-reads fixes: an item that moves between two columns during the read is listed once, a board that never holds still refuses (ui-reads-fixes FR-007)"
x_fail=0
ur_moved() { # D7: the fake `cat` edits the board right after it read DOING, once or at every read
  local d="$ur_t/moved" cat o; cat="$(command -v cat)"; rm -rf "${d:?}"; mkdir -p "$d/bin"
  ur_clean; ur_col "$ur_w" TODO $'## HEF-1 — stays\n\n## HEF-2 — moves\n'; ur_col "$ur_w" DOING ''; ur_col "$ur_w" BACKLOG ''; ur_col "$ur_w" DONE ''
  { printf '#!/bin/bash\nfor f; do :; done\n%s "$@" || exit 1\n' "$cat"
    printf 'case "$f" in */tasks/DOING.md) ;; *) exit 0 ;; esac\n[ ! -e "%s/once" ] || exit 0; : > "%s/once"\n' "$d" "$d"
    printf 'printf "# DOING\\n## HEF-2 — moves\\n" > "$f"; printf "# TODO\\n## HEF-1 — stays\\n" > "${f%%/*}/TODO.md"\n'; } > "$d/bin/cat"; chmod +x "$d/bin/cat"
  o="$(PATH="$d/bin:$PATH" ur_sb "$ur_w" --json 2>"$ur_t/err")"
  [ -e "$d/once" ] || ur_red "the fixture must move the item during the read"
  ur_is "D7: the moved item is listed once, in its new column (ui-reads-fixes/FR-007)" '[.items[] | "\(.column) \(.id)"] == ["todo HEF-1", "doing HEF-2"] and .problems == []' "$o"
  { printf '#!/bin/bash\nfor f; do :; done\n%s "$@" || exit 1\n' "$cat"
    printf 'case "$f" in */tasks/DOING.md) printf "a line more\\n" >> "$f" ;; esac\n'; } > "$d/bin/cat"
  UR_PATH="$d/bin:$PATH"; ur_no "D7: a board that changes at every read (ui-reads-fixes/FR-007)" "the board changed during the read" ur_sb_fake --json
}
ur_sb_fake() { PATH="$UR_PATH" ur_sb "$ur_w" "$@"; }
ur_moved
mut_run hooks/board-json.sh "D7: the two passes not compared (ui-reads-fixes/FR-007)" ur_killed board-json.sh 's/|| same=0$/|| :/' ur_moved
mut_run hooks/board-json.sh "D7: the first pass taken as the board (ui-reads-fixes/FR-007)" ur_killed board-json.sh 's/^    \[ "\$same" = 0 \] || return 0/    return 0/' ur_moved
[ "$x_fail" -eq 0 ] && ok "a move between two column reads is read again and listed once; columns that change at every read refuse with an empty stdout (ui-reads-fixes/FR-007)"

# --- FR-002: what the private copy keeps -----------------------------------------------------------------------------------------------
# ui-reads-fixes/FR-002
head_ "ui-reads fixes: a question file outside the spec folder is still judged as outside (ui-reads-fixes FR-002)"
x_fail=0
ur_granted() { # $1 on → a matching grant for the fixture; off → the config as it was
  local cfg="$ur_w/.claude/project-status.json"
  if [ "$1" = off ]; then mv "$ur_t/cfg.bak" "$cfg"; return; fi
  cp "$cfg" "$ur_t/cfg.bak"; jq '.orchestrate.autonomy = {reversible: ["make read-logs"]}' "$ur_t/cfg.bak" > "$cfg"; ur_grant || ur_red "the fixture's grant must pass"
}
ur_linked_question() { # inside by its name, elsewhere by a link: at rest, and only while a path is being resolved
  local o d="$ur_w/.specify/specs/s13" b="$ur_t/lbin" rp; rp="$(command -v realpath || echo false)"; ur_clean; mkdir -p "$ur_wd" "$ur_w/beside" "$b"; ur_granted on
  ur_spec s13 $'# Spec\n\nNEEDS CLARIFICATION: which name? {kind: none}'; printf 'Q1: which name? {kind: none}\n' > "$ur_w/beside/q.md"; ln -s "$ur_w/beside" "$d/.questions"
  ur_put "$ur_wd" HEF-4 "$(ur_block human:clarify "\"$d/.questions/q.md\"") | .spec_dir = \".specify/specs/s13\" | .phase = \"spec\""
  ur_is "a question file behind a link in the spec folder is the person's (ui-reads-fixes/FR-002)" '.delegated == 0 and .decisions[0].kind.id == 4' "$(ur_dec)"
  # FakeRealpath: the file beside the spec folder is a link into it for as long as realpath runs, and a plain file again after
  rm -f "$d/.questions"; cp "$ur_w/beside/q.md" "$d/in.md"
  printf '#!/bin/bash\nq="%s"\ncase "$*" in *beside/q.md) mv "$q" "$q.kept"; ln -s "%s" "$q"; "%s" "$@"; r=$?; rm -f "$q"; mv "$q.kept" "$q"; : > "%s/ran"; exit "$r" ;; esac\nexec "%s" "$@"\n' "$ur_w/beside/q.md" "$d/in.md" "$rp" "$b" "$rp" > "$b/realpath"; chmod +x "$b/realpath"
  ur_put "$ur_wd" HEF-4 "$(ur_block human:clarify "\"$ur_w/beside/q.md\"") | .spec_dir = \".specify/specs/s13\" | .phase = \"spec\""
  o="$(PATH="$b:$PATH" ur_dec)"; ur_is "a question file that is a link only while its path is resolved is the person's (ui-reads-fixes/FR-002)" '.delegated == 0 and .decisions[0].kind.id == 4' "$o"
  rm -rf "${ur_w:?}/beside"; ur_granted off
}
ur_refused_base() { # a refused worktree leaves no folder to read a question from: the recorded one is a link to `/`
  local d="$ur_t/nowhere" o; ur_clean; mkdir -p "$ur_wd" "$d"; d="$(cd "$d" && pwd -P)"; rm -f "$ur_t/rootlink"; ln -s / "$ur_t/rootlink"; printf 'Q1: which store? {kind: 2}\n' > "$d/q.md"
  ur_put "$ur_wd" HEF-4 "$(ur_block human:clarify "\"$ur_t/rootlink$d/q.md\"") | .worktree = \"$ur_t/rootlink\" | .spec_dir = \"${d#/}\" | .phase = \"spec\""
  o="$(ur_dec)"; ur_is "a question outside every worktree does not set the row's kind (ui-reads-fixes/FR-002, FR-003)" '.delegated == 0 and .decisions[0].kind.id == 4' "$o"
}
ur_outside_question() { # under a matching grant a question of the spec folder is delegated, the same one beside it is the person's
  local o q; ur_clean; mkdir -p "$ur_wd"; ur_granted on
  ur_spec s12 $'# Spec\n\nNEEDS CLARIFICATION: which name? {kind: none}'
  for q in "$ur_w/.specify/specs/s12/q.md" "$ur_w/q12.md"; do
    printf 'Q1: which name? {kind: none}\n' > "$q"
    ur_put "$ur_wd" HEF-4 "$(ur_block human:clarify "\"$q\"") | .spec_dir = \".specify/specs/s12\" | .phase = \"spec\""; o="$(ur_dec)"
    case "$q" in */s12/*) ur_is "a question file of the spec folder (ui-reads-fixes/FR-002)" '.delegated == 1 and .decisions == []' "$o" ;;
      *) ur_is "a question file outside the spec folder stays the person's (ui-reads-fixes/FR-002)" '.delegated == 0 and (.decisions | length) == 1' "$o" ;; esac
  done
  rm -f "$ur_w/q12.md"; ur_granted off
}
ur_outside_question; ur_linked_question; ur_refused_base
mut_run hooks/ledger-reads.sh "an outside question copied into the spec folder (ui-reads-fixes/FR-002)" ur_killed ledger-reads.sh 's/^  case "\$1" in "\${2%\/}"\/\*) ;; \*) return 1 ;; esac$/  :/; s/^    (DIR="\$3\/none"; dc_copy_file "\$qp" "\$b" /    (dc_copy_file "$qp" "$2" /' ur_outside_question
mut_run hooks/ledger-reads.sh "a refused worktree taken as the root folder (ui-reads-fixes/FR-003)" ur_killed ledger-reads.sh 's/ \[ -n "\$s" \] && \[ -n "\$4" \] || return 1$/ [ -n "$s" ] || return 1/' ur_refused_base
mut_run hooks/ledger-reads.sh "a question inside by its name read from anywhere in the worktree (ui-reads-fixes/FR-002)" ur_killed ledger-reads.sh 's/^    (DIR="\$3\/none"; dc_copy_file "\$qp" "\$b" /    (dc_copy_file "$qp" "$2" /' ur_linked_question
mut_run hooks/ledger-reads.sh "inside or outside asked of a resolved path (ui-reads-fixes/FR-002)" ur_killed ledger-reads.sh 's/^  if b=\$(dc_in_spec "\$qp" "\$sd" "\$1" "\$2"); then$/  if b="$2"; f=$(au_realpath "$qp"); d=$(au_realpath "$sd"); [ "${f#"$d"\/}" != "$f" ]; then/' ur_linked_question
[ "$x_fail" -eq 0 ] && ok "the copy the classifiers read keeps a question file inside or outside the spec folder, so an outside one is never delegated (ui-reads-fixes/FR-002)"

# --- FR-008: the contract's text ----------------------------------------------------------------------------------------------------------
# ui-reads-fixes/FR-008
head_ "ui-reads fixes: docs/hooks.md states the new rules and none of the old ones (ui-reads-fixes FR-008)"
x_fail=0
UR_FIX_NEW=('the folder git lists for that repository' 'A heading that may stand inside an HTML comment is listed by its `id` alone' 'when the columns change at every try')
UR_FIX_OLD=('A heading inside an HTML comment is not an item' 'starts its line, outside a')
ur_fix_docs() { # each text is searched for as it stands on one line of the read contract's section
  local s t; s="$(sed -n '/^### The read contract/,/^### The framework lints itself/p' "${UR_DOC:-$REPO/docs/hooks.md}")"
  for t in "${UR_FIX_NEW[@]}"; do grep -qF -- "$t" <<<"$s" || ur_red "docs/hooks.md does not say '$t' (ui-reads-fixes/FR-008)"; done
  for t in "${UR_FIX_OLD[@]}"; do ! grep -qF -- "$t" <<<"$s" || ur_red "docs/hooks.md still says '$t' (ui-reads-fixes/FR-008)"; done
}
ur_fix_docs
ur_fix_doc_mut() { # $1 sed on docs/hooks.md → ur_fix_docs must notice
  local red; sed "$1" "$REPO/docs/hooks.md" > "$ur_t/doc"; cmp -s "$REPO/docs/hooks.md" "$ur_t/doc" && { bad "mutation did not apply: $1"; return; }
  red="$(mut_close_here; x_fail=0; UR_DOC="$ur_t/doc" ur_fix_docs >/dev/null 2>&1; echo "$x_fail")"; [ "$red" = 1 ] || bad "mutation survived: ur_fix_docs stayed green on docs/hooks.md changed"
}
mut_helper ur_fix_doc_mut
mut_run docs/hooks.md "the rule for a commented heading deleted (ui-reads-fixes/FR-008)" ur_fix_doc_mut 's/A heading that may stand inside an HTML comment is listed by its `id` alone//'
mut_run docs/hooks.md "the old rule back in the text (ui-reads-fixes/FR-008)" ur_fix_doc_mut 's/^### The read contract.*/&\nA heading inside an HTML comment is not an item/'
[ "$x_fail" -eq 0 ] && ok "docs/hooks.md: evidence from a listed worktree, a heading that may be commented by its id alone, a board that changes refused (ui-reads-fixes/FR-008)"
