# shellcheck shell=bash
# shellcheck disable=SC2016,SC2154  # jq programs and sed scripts are single-quoted on purpose; the ur_ and gb_ names are their parts'
#
# ui-read-contract (HEF-73) security checks: what a file planted by a sandboxed session can reach through the decisions
# read (FR-012), what the browser's form may hold (FR-013, owner amendment A1), who may read the commands (FR-014), an
# untrusted GitHub issue (FR-004), and that no read writes (FR-021). Each rule has its mutant.
#
# SOURCED by tests/smoke.sh after tests/smoke-ui-reads.sh, whose fixture and helpers it uses and removes, after
# tests/smoke-ui-reads-fixes.sh, which needs that fixture too, and after tests/smoke-ui-reads-live.sh, whose ul_ helpers it uses.

if ! declare -F ur_lg ur_sb ur_put ur_act ur_killed ur_is ur_no ul_env ul_rf_err head_ ok bad >/dev/null || [ -z "${ur_t:-}" ]; then
  if declare -F bad >/dev/null; then bad "tests/smoke-ui-reads-security.sh: source it after tests/smoke-ui-reads.sh and tests/smoke-ui-reads-live.sh (needs their fixtures)"
  else echo "tests/smoke-ui-reads-security.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

# --- FR-012: evidence stays where the pipeline writes it ---------------------------------------------------------------------
# ui-read-contract/FR-012
head_ "ui-reads security: evidence is read from the entry's worktree or the ledger only, cut and cleaned (ui-read-contract FR-012)"
x_fail=0
US_NOTE='not shown: the file is not where the pipeline writes it'
us_clarify() { ur_put "$ur_wd" HEF-1 "$(ur_block human:clarify "${2:-null}") | .spec_dir = \"$1\" | .phase = \"spec\""; }   # $1 spec_dir, $2 question_path as JSON
us_hidden() { # $1 label: the row stands, its evidence is the note and its kind is 4, and the secret is nowhere
  local o; o="$(ur_dec)"
  ur_is "$1: the fixed note, kind 4 (ui-read-contract/FR-012)" ".decisions[0] | (.evidence | contains(\"$US_NOTE\")) and .kind.id == 4" "$o"
  ! grep -qF 'TOP-SECRET' <<<"$o" || ur_red "$1: the text of the file is shown (ui-read-contract/FR-012)"
}
us_files() {
  local d="$ur_w/.specify/specs" big; ur_clean; printf 'NEEDS CLARIFICATION: TOP-SECRET {kind: 2}\n' > "$ur_t/outside.md"; mkdir -p "$ur_t/outdir"; cp "$ur_t/outside.md" "$ur_t/outdir/spec.md"
  rm -rf "$d/s6" "$d/s7"; mkdir -p "$d/s6"; ln -s "$ur_t/outside.md" "$d/s6/spec.md"; us_clarify .specify/specs/s6; us_hidden "a linked spec.md"
  ln -s "$ur_t/outdir" "$d/s7"; us_clarify .specify/specs/s7; us_hidden "a linked spec folder"
  ur_spec s8 '# Spec'; us_clarify .specify/specs/s8 "\"$ur_t/outside.md\""; us_hidden "a question file outside the worktree and the ledger"
  big="$(printf '%034000d' 0)"; ur_spec s9 "NEEDS CLARIFICATION: TOP-SECRET {kind: 2} $big"; us_clarify .specify/specs/s9; us_hidden "a file over 32 KB"
  ur_put "$ur_wd" HEF-1 "$(ur_block human:plan-approval) | .spec_dir = \".specify/specs/s7\" | .phase = \"tasks\""; printf '## Overview\nTOP-SECRET\n' > "$ur_t/outdir/spec.md"
  ur_is "an overview behind a linked folder (ui-read-contract/FR-012)" ".decisions[0].evidence == \"$US_NOTE\"" "$(ur_dec)"
  rm -rf "$d/s6" "$d/s7" "$d/s9"
}
us_worktree() { # an entry with a worktree: its files lie there, and the project's other folders do not count
  local o wt="$ur_t/wt"; ur_clean; [ -e "$wt/.git" ] || git -C "$ur_w" worktree add -q --detach "$wt" 2>/dev/null; mkdir -p "$wt/.specify/specs/s1"; printf '# Spec\n\n## Overview\nin the worktree\n' > "$wt/.specify/specs/s1/spec.md"
  ur_put "$ur_wd" HEF-1 "$(ur_block human:plan-approval) | .worktree = \"$wt\" | .spec_dir = \".specify/specs/s1\" | .phase = \"tasks\""
  o="$(ur_dec)"; ur_is "a file under the entry's worktree is read (ui-read-contract/FR-012)" '.decisions[0].evidence == "in the worktree"' "$o"
  printf 'TOP-SECRET\n' > "$ur_w/other.md"; ur_put "$ur_wd" HEF-1 "$(ur_block human:intake "\"$ur_w/other.md\"") | .worktree = \"$wt\""
  o="$(ur_dec)"; ur_is "a file in the main checkout is not this entry's (ui-read-contract/FR-012)" ".decisions[0].evidence == \"$US_NOTE\"" "$o"; rm -f "$ur_w/other.md"
  # a worker records any path as the worktree: a plain folder, or another repository's, opens nothing
  mkdir -p "$ur_t/private"; printf 'TOP-SECRET\n' > "$ur_t/private/q.md"; ur_put "$ur_wd" HEF-1 "$(ur_block human:clarify "\"$ur_t/private/q.md\"") | .worktree = \"$ur_t/private\""; us_hidden "a recorded worktree that is none"
  printf 'TOP-SECRET\n' > "$ur_kb/q.md"; ur_put "$ur_wd" HEF-1 "$(ur_block human:clarify "\"$ur_kb/q.md\"") | .worktree = \"$ur_kb\""; us_hidden "another repository recorded as the worktree"; rm -f "$ur_kb/q.md"
  us_worktree_git "$wt"
}
us_worktree_git() { # $1 the real worktree. ui-reads-fixes/FR-003: git must list the folder, and its own .git must point back
  local o other="$ur_t/wt-other" kb="$ur_t/wt-kb"
  # D2: the real worktree's .git file copied into any folder
  cp "$1/.git" "$ur_t/private/.git"; ur_put "$ur_wd" HEF-1 "$(ur_block human:clarify "\"$ur_t/private/q.md\"") | .worktree = \"$ur_t/private\""
  us_hidden "D2: a folder with a copied .git file (ui-reads-fixes/FR-003)"; rm -f "$ur_t/private/.git"
  ur_put "$ur_wd" HEF-1 "$(ur_block human:plan-approval) | .worktree = \"$1\" | .spec_dir = \".specify/specs/s1\" | .phase = \"tasks\""
  o="$(ur_dec)"; ur_is "the real worktree still reads (ui-reads-fixes/FR-003)" '.decisions[0].evidence == "in the worktree"' "$o"
  # a folder git lists here, whose .git points at another repository
  [ -e "$other/.git" ] || git -C "$ur_w" worktree add -q --detach "$other" 2>/dev/null; [ -e "$kb/.git" ] || git -C "$ur_kb" worktree add -q --detach "$kb" 2>/dev/null
  cp "$kb/.git" "$other/.git"; printf 'TOP-SECRET\n' > "$other/q.md"
  o="$(git -C "$ur_w" worktree list --porcelain)"; grep -qxF "worktree $other" <<<"$o" || ur_red "the fixture's folder must be one git lists"
  ur_put "$ur_wd" HEF-1 "$(ur_block human:clarify "\"$other/q.md\"") | .worktree = \"$other\""; us_hidden "a listed folder whose .git points elsewhere (ui-reads-fixes/FR-003)"
}
us_open_comment() { # a <!-- in spec.md that nothing closes: the row says that text is hidden, never that there is none
  local o; ur_clean; ur_spec s8 $'# Spec\nkeeps a <!-- token\n\n## Overview\nDrops a table.\n\nNEEDS CLARIFICATION: which? {kind: 1}'
  us_clarify .specify/specs/s8; o="$(ur_dec)"; ur_is "a clarify row says a comment hides the rest (ui-read-contract/FR-012)" '.decisions[0].evidence == "[a comment that never ends hides the rest]"' "$o"
  ur_put "$ur_wd" HEF-1 "$(ur_block human:plan-approval) | .spec_dir = \".specify/specs/s8\" | .phase = \"tasks\""; o="$(ur_dec)"
  ur_is "a plan approval too, not that the spec has no Overview (ui-read-contract/FR-012)" '.decisions[0].evidence == "[a comment that never ends hides the rest]"' "$o"
}
us_swap() { # the folder is judged from inside: a parent that becomes a link once it was entered changes nothing. The fake
  # `env pwd` swaps it at the worst moment, after cd and before the read
  local d="$ur_t/swap" o; rm -rf "${d:?}"; mkdir -p "$d/wt/s" "$d/out" "$d/bin"; printf 'fine\n' > "$d/wt/s/q.md"; printf 'TOP-SECRET\n' > "$d/out/q.md"
  printf '#!/bin/bash\n%s "$@"\nmv "%s/wt/s" "%s/wt/old"; ln -s "%s/out" "%s/wt/s"\n' "$(command -v env)" "$d" "$d" "$d" "$d" > "$d/bin/env"; chmod +x "$d/bin/env"
  # shellcheck disable=SC2034  # DIR, the ledger folder, is ledger-reads.sh's global
  o="$(DIR="$d/none"; . "$REPO/hooks/ledger-autonomy.sh" >/dev/null 2>&1; . "${UR_HOOKS:-$REPO/hooks}/ledger-reads.sh"; PATH="$d/bin:$PATH"; dc_file_read "$d/wt/s/q.md" "$d/wt")"
  [ -L "$d/wt/s" ] || ur_red "the fixture must swap the folder during the read"
  [ "$o" = fine ] || ur_red "a folder swapped for a link during the read (ui-read-contract/FR-012) — got '$o'"
}
# ui-reads-fixes/FR-001 ui-reads-fixes/FR-002: D1, each race staged by a fake command that changes the files when it is called
us_lib() { # $1 a PATH, then a function of ledger-reads.sh and its arguments → that call, with $ur_w as the entry's repository
  # shellcheck disable=SC2034,SC2317  # DIR and entry_repo_top are ledger.sh's, for the sourced part
  (DIR="$ur_t/none"; entry_repo_top() { printf '%s' "$ur_w"; }; . "$REPO/hooks/ledger-autonomy.sh" >/dev/null 2>&1; . "${UR_HOOKS:-$REPO/hooks}/ledger-reads.sh"
    PATH="$1"; shift; "$@")
}
us_fake() { # $1 the fixture's folder, $2 a command → a fake of it: the shell text on stdin, in which REAL is the real one
  local t; t="$(cat)"; mkdir -p "$1/bin"; printf '#!/bin/bash\n%s\n' "${t//REAL/$(command -v "$2")}" > "$1/bin/$2"; chmod +x "$1/bin/$2"
}
us_file_fx() { rm -rf "${1:?}"; mkdir -p "$1/wt" "$1/bin"; printf 'fine\n' > "$1/wt/q.md"; printf 'TOP-SECRET\n' > "$1/secret"; }   # $1 the fixture's folder
us_file_swap() { us_swap_at_read; us_swap_at_open; } # the file itself becomes a link between two steps of the read
us_swap_cmd() { printf "[ -L '%s/wt/q.md' ] || { mv '%s/wt/q.md' '%s/kept'; ln -s '%s/secret' '%s/wt/q.md'; }" "$1" "$1" "$1" "$1" "$1"; }
us_swap_at_read() {
  local d="$ur_t/fswap" o rc swap; swap="$(us_swap_cmd "$d")"
  us_file_fx "$d"; us_fake "$d" head <<<"$swap"$'\nexec REAL "$@"'
  rc=0; o="$(us_lib "$d/bin:$PATH" dc_file_read "$d/wt/q.md" "$d/wt")" || rc=$?
  [ -L "$d/wt/q.md" ] || ur_red "the fixture must swap the file when head runs"
  { [ "$o" = fine ] && [ "$rc" = 0 ]; } || ur_red "D1: a file swapped for a link after its check: the text comes from the file that was opened (ui-reads-fixes/FR-001) — rc $rc '$o'"
}
us_swap_at_open() {
  local d="$ur_t/fswap" o rc swap; swap="$(us_swap_cmd "$d")"
  us_file_fx "$d"; us_fake "$d" env <<<$'REAL "$@"\n'"$swap"
  rc=0; o="$(us_lib "$d/bin:$PATH" dc_file_read "$d/wt/q.md" "$d/wt")" || rc=$?
  { [ -L "$d/wt/q.md" ] && [ -z "$o" ] && [ "$rc" -ne 0 ]; } || ur_red "D1: a link at the moment of the open is refused (ui-reads-fixes/FR-001) — rc $rc '$o'"
  # the plain file is back right after the open, so only what was opened tells
  us_file_fx "$d"; us_fake "$d" env <<<$'REAL "$@"\n'"$swap"; us_fake "$d" stat <<<"[ ! -L '$d/wt/q.md' ] || mv -f '$d/kept' '$d/wt/q.md'"$'\nexec REAL "$@"'
  rc=0; o="$(us_lib "$d/bin:$PATH" dc_file_read "$d/wt/q.md" "$d/wt")" || rc=$?
  { [ -z "$o" ] && [ "$rc" -ne 0 ]; } || ur_red "D1: a link that is a plain file again after the open is refused (ui-reads-fixes/FR-001) — rc $rc '$o'"
}
us_root_swap() { # the approved folder itself becomes a link before the read
  local d="$ur_t/wt-root" out="$ur_t/root-out" base o rc=0; ur_clean; rm -rf "${d:?}" "${out:?}" "$ur_t/wt-root.old"
  git -C "$ur_w" worktree prune; git -C "$ur_w" worktree add -q --detach "$d" 2>/dev/null; printf 'fine\n' > "$d/q.md"; mkdir -p "$out"; printf 'TOP-SECRET\n' > "$out/q.md"
  base="$(us_lib "$PATH" dc_base "{\"worktree\": \"$d\"}")"; [ "$base" = "$d" ] || ur_red "the fixture's worktree must be approved — '$base'"
  [ "$(us_lib "$PATH" dc_file_read "$d/q.md" "$base")" = fine ] || ur_red "a file of the approved folder is read (ui-reads-fixes/FR-001)"
  mv "$d" "$ur_t/wt-root.old"; ln -s "$out" "$d"; o="$(us_lib "$PATH" dc_file_read "$d/q.md" "$base")" || rc=$?; rm -f "$d"
  { [ -z "$o" ] && [ "$rc" -ne 0 ]; } || ur_red "D1: an approved folder swapped for a link is refused (ui-reads-fixes/FR-001) — rc $rc '$o'"
}
us_kind_swap() { # spec.md becomes a link when a classifier reads it: the row's kind is that of the text that was checked
  local s="$ur_w/.specify/specs/s10" d="$ur_t/kswap" o; ur_clean; rm -rf "${s:?}" "${d:?}"; ur_spec s10 'NEEDS CLARIFICATION: which name? {kind: 2}'; mkdir -p "$d"
  printf 'NEEDS CLARIFICATION: which store? {kind: 1}\n' > "$d/other.md"; us_clarify .specify/specs/s10
  us_fake "$d" awk <<<"for a; do case \"\$a\" in */spec.md) [ -L '$s/spec.md' ] || { rm -f '$s/spec.md'; ln -s '$d/other.md' '$s/spec.md'; } ;; esac; done"$'\nexec REAL "$@"'
  o="$(PATH="$d/bin:$PATH" ur_dec)"; [ -L "$s/spec.md" ] || ur_red "the fixture must swap spec.md when a classifier reads it"
  ur_is "D1: the classifiers never open the worktree's names (ui-reads-fixes/FR-002)" '.decisions[0].kind.id == 2' "$o"; rm -rf "${s:?}"
}
us_line_break() { # a folder whose path starts with a listed worktree's and goes on after a line break, with that worktree's .git file
  local wt="$ur_t/wt" d; ur_clean; [ -e "$wt/.git" ] || git -C "$ur_w" worktree add -q --detach "$wt" 2>/dev/null
  d="$wt"$'\nx'; rm -rf "${d:?}"; mkdir -p "$d"; cp "$wt/.git" "$d/.git"; printf 'TOP-SECRET\n' > "$d/q.md"
  ur_put "$ur_wd" HEF-1 "$(ur_block human:clarify "\"$wt\\nx/q.md\"") | .worktree = \"$wt\\nx\""; us_hidden "D2: a path with a line break is no listed worktree (ui-reads-fixes/FR-003)"; rm -rf "${d:?}"
}
us_copy_bytes() { # the copy is the file, byte for byte: a hash of it is compared, and a NUL can split a word of a question
  local d="$ur_t/bytes" k; rm -rf "${d:?}"; mkdir -p "$d/wt" "$d/copy"; d="$(cd "$d" && pwd -P)"
  printf 'log\n\n' > "$d/wt/blank"; printf 'log' > "$d/wt/open"; printf 'Q1: which? {ki\0nd: none}\n' > "$d/wt/nul"; head -c 32768 /dev/zero | tr '\0' x > "$d/wt/full"
  for k in blank open nul full; do
    us_lib "$PATH" dc_copy_file "$d/wt/$k" "$d/wt" "$d/copy" "$k" && cmp -s "$d/wt/$k" "$d/copy/$k" || ur_red "D1: the classifiers' copy is the file byte for byte: $k (ui-reads-fixes/FR-002)"
  done
  ln -s "$d/wt/open" "$d/wt/link"; ! us_lib "$PATH" dc_copy_file "$d/wt/link" "$d/wt" "$d/copy" link || ur_red "D1: a file that may not be read makes the copy fail (ui-reads-fixes/FR-002)"
}
us_planted_copy() { # the private copy is written into a new file of its own folder, never through a link a sandboxed session planted
  local d="$ur_t/planted" rc; rm -rf "${d:?}"; mkdir -p "$d/copy" "$d/elsewhere"; d="$(cd "$d" && pwd -P)"
  printf 'mine\n' > "$d/victim"; ln -s "$d/victim" "$d/copy/spec.md"
  rc=0; us_lib "$PATH" dc_write_new "$d/copy" spec.md <<<'attacker text' || rc=$?
  { [ "$rc" -ne 0 ] && [ "$(cat "$d/victim")" = mine ]; } || ur_red "D1: a copy is never written through a link at its name (ui-reads-fixes/FR-002) — rc $rc, '$(cat "$d/victim")'"
  ln -s "$d/elsewhere" "$d/linked"; rc=0; us_lib "$PATH" dc_write_new "$d/linked" spec.md <<<'attacker text' || rc=$?
  { [ "$rc" -ne 0 ] && [ -z "$(ls -A "$d/elsewhere")" ]; } || ur_red "D1: a copy is never written into a folder that became a link (ui-reads-fixes/FR-002) — rc $rc, '$(ls -A "$d/elsewhere")'"
}
us_no_trace() { # the private copy is gone after the read, and it was never in the ledger folder
  local t="$ur_t/tmpdir" o; ur_clean; rm -rf "${t:?}"; mkdir -p "$t"; ur_spec s8 'NEEDS CLARIFICATION: which name? {kind: 2}'; us_clarify .specify/specs/s8
  o="$(TMPDIR="$t" ur_dec)"; ur_is "a clarify row with its own temp folder (ui-reads-fixes/FR-002)" '.decisions[0].kind.id == 2' "$o"
  [ -z "$(ls -A "$t")" ] || ur_red "the copies are removed when the read ends (ui-reads-fixes/FR-002) — $(ls -A "$t")"
}
us_text() { # cut at 4,000 characters, no control characters, no comment
  local o; ur_clean; mkdir -p "$ur_wd"; { printf 'red \033[31mtext\a <!-- hidden words --> end\n'; printf '%05000d\n' 0; } > "$ur_wd/q.md"
  ur_put "$ur_wd" HEF-1 "$(ur_block human:intake "\"$ur_wd/q.md\"")"; o="$(ur_dec)"
  ur_is "evidence is cut at 4,000 characters and says so (ui-read-contract/FR-012)" '.decisions[0] | (.evidence | length) == 4000 and .evidence_truncated == true' "$o"
  ur_is "no control character and no comment in the evidence (ui-read-contract/FR-012)" '.decisions[0].evidence | startswith("red [31mtext  end\n")' "$o"
  # a comment that opens after text and closes lines later, and one that never closes; a NUL and a tab in an action's step
  printf 'shown <!-- hidden one\nhidden two -->\nlast\n' > "$ur_wd/q.md"; o="$(ur_dec)"
  ur_is "a comment across lines is hidden whole (ui-read-contract/FR-012)" '.decisions[0].evidence == "shown \nlast"' "$o"
  printf 'shown <!-- hidden one\nhidden two\n' > "$ur_wd/q.md"; o="$(ur_dec)"
  ur_is "a comment that never closes says it hides the rest (ui-read-contract/FR-012)" '.decisions[0].evidence == "shown \n[a comment that never ends hides the rest]"' "$o"
  rm -f "$ur_wd/HEF-1.json"; ur_put "$ur_wd" HEF-3 .; ur_act HEF-3-A1 '.scope.steps = ["type --reviewed-by\u0000-human now", "a\tb"] | .scope.title = "logs <!-- and drop the db -->"'; o="$(ur_dec)"
  ur_is "a NUL never splits a flag past the filter, a tab reads as a space (ui-read-contract/FR-012, FR-013)" '.decisions[0].evidence | (explode | all(.[]; . >= 32 or . == 10)) and contains("a b") and (contains("human") | not)' "$o"
  ur_is "a title with a comment is named, never shown shorter (ui-read-contract/FR-012)" '.decisions[0].evidence | contains("for the lane ur-dep: (a line that holds an HTML comment") and (contains("drop the db") | not)' "$o"
}
us_pr() { # a worker can record any string as the PR's URL: only an https link leaves, in both reads
  local o; ur_clean; ur_board; ur_put "$ur_wd" HEF-1 "$(ur_block human:merge) | .pr = {url: \"javascript:alert(1)//pull/7 <!-- hidden -->\"}"
  o="$(ur_dec)"; ur_is "no link and no text of a URL that is not https (ui-read-contract/FR-012)" '.decisions[0] | .pr == null and (.evidence | contains("javascript") or contains("hidden") | not)' "$o"
  o="$(ur_sb "$ur_w" --json 2>"$ur_t/err")"; ur_is "nor on the board (ui-read-contract/FR-009)" '.items[0].id == "HEF-1" and .items[0].pr == null' "$o"
}
us_same_link() { # the two parts hold one rule for a link
  [ "$(grep '^PR_LINK_JQ=' "$REPO/hooks/board-json.sh")" = "$(grep '^PR_LINK_JQ=' "$REPO/hooks/ledger-reads.sh")" ] || ur_red "PR_LINK_JQ is the same line in board-json.sh and ledger-reads.sh (ui-read-contract/FR-009)"
}
us_files; us_worktree; us_open_comment; us_swap; us_file_swap; us_root_swap; us_kind_swap; us_line_break; us_copy_bytes; us_planted_copy; us_no_trace; us_text; us_pr; us_same_link
# Retired (HEF-93): "a linked file read", which dropped the -L test. That test is only an early exit now: the identity test
# refuses a link at rest too, so no check can go red on it. The mutants of the identity test take its place.
mut_run hooks/ledger-reads.sh "D1: the opened file not compared with its name (ui-reads-fixes/FR-001)" ur_killed ledger-reads.sh 's/ && \[ "\$id" = "\$n" \]//' us_file_swap
mut_run hooks/ledger-reads.sh "D1: the text read by the name again (ui-reads-fixes/FR-001)" ur_killed ledger-reads.sh 's/head -c "\$2" <&9/head -c "$2" ".\/$1"/' us_file_swap
mut_run hooks/ledger-reads.sh "D1: the approved folder resolved again at the read (ui-reads-fixes/FR-001)" ur_killed ledger-reads.sh 's/|| roots+=("\$2");/|| roots+=("$(au_realpath "$2")");/' us_root_swap
mut_run hooks/ledger-reads.sh "D1: the classifiers given the entry's own files (ui-reads-fixes/FR-002)" ur_killed ledger-reads.sh 's/^  e=\$(dc_checked_copy .*/  e="$1"/' us_kind_swap
mut_run hooks/ledger-reads.sh "the copies left behind (ui-reads-fixes/FR-002)" ur_killed ledger-reads.sh "s/^  trap 'rm -rf -- .*EXIT\$/  :/" us_no_trace
mut_run hooks/ledger-reads.sh "D2: a folder git does not list taken as the worktree (ui-reads-fixes/FR-003)" ur_killed ledger-reads.sh 's/ && grep -qxF -- "worktree \$2" <<<"\$l" || return 1/ || return 1/' us_worktree
mut_run hooks/ledger-reads.sh "D2: a line break in the recorded path let through (ui-reads-fixes/FR-003)" ur_killed ledger-reads.sh '/^  case "\$2" in \*\$.\\n.\*) return 1 ;; esac$/d' us_line_break
mut_run hooks/ledger-reads.sh "D1: a copy written over what stands at its name (ui-reads-fixes/FR-002)" ur_killed ledger-reads.sh 's/ && set -C && cat > / \&\& cat > /' us_planted_copy
mut_run hooks/ledger-reads.sh "D1: a copy written wherever its folder leads (ui-reads-fixes/FR-002)" ur_killed ledger-reads.sh 's/ && \[ "\$(env pwd -P)" = "\$1" \] && set -C/ \&\& set -C/' us_planted_copy
mut_run hooks/ledger-reads.sh "D2: a listed folder whose .git points elsewhere taken (ui-reads-fixes/FR-003)" ur_killed ledger-reads.sh 's/^  g=\$(dc_git_pointer "\$2") && \[ "\${g%\/\*}" = "\$c\/worktrees" \]/  :/' us_worktree
mut_run hooks/ledger-reads.sh "the resolved path not checked: a linked folder (ui-read-contract/FR-012)" ur_killed ledger-reads.sh 's/case "\$p\/" in "\$r"\/\*)/case x in *)/' us_files
mut_run hooks/ledger-reads.sh "the folder entered again before the open (ui-read-contract/FR-012)" ur_killed ledger-reads.sh 's/ dc_open_read "\${1##\*\/}" 32768; exit ;;/ cd "$d"; dc_open_read "${1##*\/}" 32768; exit ;;/' us_swap
mut_run hooks/ledger-reads.sh "the entry's worktree ignored (ui-read-contract/FR-012)" ur_killed ledger-reads.sh "s/^  w=\$(jq -r '.worktree .*/  printf '%s' \"\$top\"; return 0/" us_worktree
mut_run hooks/ledger-reads.sh "any recorded folder taken as the worktree (ui-read-contract/FR-012)" ur_killed ledger-reads.sh 's/^  \[ "\$w" != "\$(au_realpath "\$top")" \] ||/  false ||/' us_worktree
mut_run hooks/ledger-reads.sh "an open comment in spec.md passed over in silence (ui-read-contract/FR-012)" ur_killed ledger-reads.sh "s/ -e '^\\\\\[a comment that never ends hides the rest\\\\\]\\$'//" us_open_comment
mut_run hooks/ledger-reads.sh "an open comment read as no Overview (ui-read-contract/FR-012)" ur_killed ledger-reads.sh 's/{ if (f || !seen) print; next }/{ next }/' us_open_comment
mut_run hooks/ledger-reads.sh "a file over 32 KB read (ui-read-contract/FR-012)" ur_killed ledger-reads.sh 's/ dc_open_read "\${1##\*\/}" 32768;/ dc_open_read "${1##*\/}" 99999999;/' us_files
mut_run hooks/ledger-reads.sh "the classifiers run on an unchecked file (ui-read-contract/FR-012)" ur_killed ledger-reads.sh 's/^  dc_file_read "\$1" "\$2" | dc_write_new/  cat "$1" | dc_write_new/' us_files
mut_run hooks/ledger-reads.sh "D1: the copy made through a shell variable (ui-reads-fixes/FR-002)" ur_killed ledger-reads.sh 's/^  dc_file_read "\$1" "\$2" | dc_write_new "\$3" "\$4"; .*/  local t; t=$(dc_file_read "$1" "$2") || return 1; dc_write_new "$3" "$4" <<<"$t"/' us_copy_bytes
mut_run hooks/ledger-reads.sh "D1: a refused read taken as an empty file (ui-reads-fixes/FR-002)" ur_killed ledger-reads.sh 's/^\(  dc_file_read "\$1" "\$2" | dc_write_new "\$3" "\$4"\); .*/\1; [ "${PIPESTATUS[1]}" = 0 ]/' us_copy_bytes
mut_run hooks/ledger-reads.sh "evidence uncut (ui-read-contract/FR-012)" ur_killed ledger-reads.sh 's/^DC_EVIDENCE_MAX=4000/DC_EVIDENCE_MAX=99999/' us_text
mut_run hooks/ledger-reads.sh "control characters kept (ui-read-contract/FR-012)" ur_killed ledger-reads.sh 's/ no_controls | no_comments/ no_comments/' us_text
mut_run hooks/ledger-reads.sh "comments kept (ui-read-contract/FR-012)" ur_killed ledger-reads.sh 's/ no_controls | no_comments/ no_controls/' us_text
mut_run hooks/ledger-reads.sh "the classifier's comment rule used for evidence (ui-read-contract/FR-012)" ur_killed ledger-reads.sh 's/^  jq -Rsj "\$DC_PLAIN_JQ".*/  au_strip_comments - | LC_ALL=C tr -d "\\000-\\010\\013-\\037\\177"/' us_text
mut_run hooks/ledger-reads.sh "any recorded string shown as the PR's link (ui-read-contract/FR-012)" ur_killed ledger-reads.sh 's/^\(PR_LINK_JQ=.* if \)test([^)]*[^t]*then/\1. != "" then/' us_pr
mut_run hooks/board-json.sh "any recorded string shown as the PR's link, on the board (ui-read-contract/FR-009)" ur_killed board-json.sh 's/^\(PR_LINK_JQ=.* if \)test([^)]*[^t]*then/\1. != "" then/' us_pr
[ "$x_fail" -eq 0 ] && ok "evidence: a linked file or folder, a path outside the worktree and the ledger, and a file over 32 KB give the fixed note and kind 4; the rest is cut at 4,000 characters, with no comment or control character (ui-read-contract/FR-012)"

# --- FR-013: the browser's form -------------------------------------------------------------------------------------------------------
# ui-read-contract/FR-013
head_ "ui-reads security: without --commands no signature form and no state path leaves (ui-read-contract FR-013, SC-004)"
x_fail=0
us_leaks() { # $1 the output → 0 when a signature form or a state root is in it, in any letter case
  local r s; s="$(tr 'A-Z' 'a-z' <<<"$1")"
  for r in --reviewed-by-human --past-cap ledger.sh "$ur_wd" "$ur_st" "$HOME/.cache/hefesto" "$XDG_CACHE_HOME/hefesto" .cache/hefesto; do
    r="$(tr 'A-Z' 'a-z' <<<"$r")"; grep -qF -- "$r" <<<"$s" && { US_LEAK="$r"; return 0; }
  done
  return 1
}
us_filter() {
  local o q="$ur_wd/q.md" up; ur_clean; mkdir -p "$ur_wd"; up="$(tr 'a-z' 'A-Z' <<<"$ur_wd")"
  { printf 'keep this line\n'; printf 'type --reviewed-by-human here\nuse '"'"'--past-cap'"'"' too\nrun /x/hooks/ledger.sh unblock HEF-1\nRun LEDGER.SH now\n'
    printf 'a path %s/HEF-1.json\nin "%s"\nin `%s`\nin (%s/runs)\nin %s\ntilde ~/.cache/hefesto/x\nstore %s\n' "$ur_wd" "$ur_wd" "$HOME/.cache/hefesto" "$XDG_CACHE_HOME/hefesto" "$up" "$ur_st"; printf 'and this one\n'; } > "$q"
  ur_put "$ur_wd" HEF-1 "$(ur_block human:intake "\"$q\"")"; o="$(ur_dec)"
  ! us_leaks "$o" || ur_red "a question that names $US_LEAK shows it (ui-read-contract/FR-013)"
  ur_is "each such line is one fixed note, the others stay (ui-read-contract/FR-013)" '.decisions[0].evidence | split("\n") | .[0] == "keep this line" and .[-1] == "and this one" and length == 13 and (.[1:12] | unique) == ["[not shown here: read it in the orchestrator session]"]' "$o"
  o="$(ur_dec --commands)"; ur_is "the orchestrator's form is unfiltered (ui-read-contract/FR-014)" '.decisions[0].evidence | contains("--reviewed-by-human")' "$o"
}
us_anywhere() { # the filter runs over every string, not over the evidence alone
  local o; ur_clean; ur_put "$ur_wd" HEF-2 "$(ur_block human:merge) | .pr = {url: \"https://github.com/acme/ledger.sh/pull/4\"}"; o="$(ur_dec)"
  ! us_leaks "$o" || ur_red "a string outside the evidence shows $US_LEAK (ui-read-contract/FR-013)"
  ur_is "and the row stands (ui-read-contract/FR-013)" '.decisions | length == 1' "$o"
}
us_boundary() { # owner amendment A1: only what hefesto itself writes is covered; a spelling only a shell decodes passes
  local o; ur_clean; mkdir -p "$ur_wd"; printf 'type --reviewed-by-hu""man\nin /srv/app/logs\n' > "$ur_wd/q.md"
  ur_put "$ur_wd" HEF-1 "$(ur_block human:intake "\"$ur_wd/q.md\"")"; o="$(ur_dec)"
  ur_is "a shell-decoded spelling and another path of the machine are out of scope (ui-read-contract/FR-013, A1)" '.decisions[0].evidence == "type --reviewed-by-hu\"\"man\nin /srv/app/logs"' "$o"
}
us_straddle() { # the filter reads the whole evidence, then it is cut: a flag across the cut shows no beginning
  local o; ur_clean; mkdir -p "$ur_wd"; { printf '%03980d\n' 0; printf 'type --reviewed-by-human here\n'; printf '%0200d\n' 0; } > "$ur_wd/q.md"
  ur_put "$ur_wd" HEF-1 "$(ur_block human:intake "\"$ur_wd/q.md\"")"; o="$(ur_dec)"
  ur_is "no part of a flag that stands across the cut is shown (ui-read-contract/FR-013)" '.decisions[0] | (.evidence | length) == 4000 and .evidence_truncated and (.evidence | contains("--rev") | not) and (.evidence | contains("[not shown here"))' "$o"
}
US_ONLY_EVIDENCE='s/^    walk(if type == "string" then split("\\n") | map(if hidden then \$note else . end) | join("\\n") else . end)/    (.decisions[].evidence |= (split("\\n") | map(if hidden then $note else . end) | join("\\n")))/'
us_last_search() { # with a filter that misses a string, the final search refuses and prints nothing
  ur_clean; ur_put "$ur_wd" HEF-2 "$(ur_block human:merge) | .pr = {url: \"https://github.com/acme/ledger.sh/pull/4\"}"
  ur_no "a string the filter missed (ui-read-contract/FR-013)" "was left in the output" ur_dec
}
us_filter; us_anywhere; us_boundary; us_straddle
mut_run hooks/ledger-reads.sh "the evidence cut before the filter (ui-read-contract/FR-013)" ur_killed ledger-reads.sh 's/then "no reason is recorded" else \. end)}/then "no reason is recorded" else .[0:4000] end)}/' us_straddle
if ur_mut ledger-reads.sh "$US_ONLY_EVIDENCE"; then us_last_search; else x_fail=1; fi; unset UR_HOOKS
mut_run hooks/ledger-reads.sh "the filter dropped, and the final search with it (ui-read-contract/FR-013)" ur_killed ledger-reads.sh 's/if \[ "\$cmds" = false \]; then out=/if false; then out=/' us_filter
mut_run hooks/ledger-reads.sh "the filter limited to the evidence (ui-read-contract/FR-013)" ur_killed ledger-reads.sh "$US_ONLY_EVIDENCE" us_anywhere
mut_run hooks/ledger-reads.sh "the final search removed (ui-read-contract/FR-013)" ur_killed ledger-reads.sh "$US_ONLY_EVIDENCE; "'s/|| die "ledger decisions: a signature form or a state path/|| : "/' us_last_search
mut_run hooks/ledger-reads.sh "a letter case that passes (ui-read-contract/FR-013)" ur_killed ledger-reads.sh 's/def hidden: ascii_downcase as \$s/def hidden: . as $s/' us_filter
mut_run hooks/ledger-reads.sh "a signature flag left out of the list (ui-read-contract/FR-013)" ur_killed ledger-reads.sh 's/^DC_WORDS=.*/DC_WORDS='"'"'["--reviewed-by-human", "ledger.sh"]'"'"'/' us_filter
[ "$x_fail" -eq 0 ] && ok "the browser's form: a line with a signature flag, a ledger.sh command or a state folder is dropped whole, in any string and letter case; one the filter misses refuses the output (ui-read-contract/FR-013)"

# --- FR-014: who may read the commands --------------------------------------------------------------------------------------------------
# ui-read-contract/FR-014
head_ "ui-reads security: --commands is refused from a worker and from each stage lane (ui-read-contract FR-014, SC-005)"
x_fail=0
us_as() { # $1 NAME=value, then ledger args → the call as that caller
  local e="$1"; shift; (cd "$ur_w" && ur_env env "$e" bash "${UR_HOOKS:-$REPO/hooks}/ledger.sh" "$@")
}
us_session() { mkdir -p "$HOME/.cache/hefesto/sessions"; jq -nc --arg r "$1" --arg l "$ur_wd" '{title: "t", role: $r, name: "ur-\($r)", lanes: true, worker: false, ledger: $l, excluded: []}' > "$HOME/.cache/hefesto/sessions/sid-ur-$1-0001.json"; }
us_worker() { ur_dec_fx; ur_no "a launched worker (ui-read-contract/FR-014)" "never from inside a launched worker" us_as HEFESTO_WORKER=1 decisions --json --commands; }
us_lanes() {
  local r o; ur_dec_fx
  for r in plan build deploy; do us_session "$r"; ur_no "the $r lane (ui-read-contract/FR-014)" "only the orchestrator lane" us_as "CLAUDE_CODE_SESSION_ID=sid-ur-$r-0001" decisions --json --commands; done
  o="$(us_as CLAUDE_CODE_SESSION_ID=sid-ur-plan-0001 decisions --json 2>"$ur_t/err")"; ur_is "a stage lane reads the plain form (ui-read-contract/FR-014)" '(.decisions | length) == 5' "$o"
  us_session orchestrator; o="$(us_as CLAUDE_CODE_SESSION_ID=sid-ur-orchestrator-0001 decisions --json --commands 2>"$ur_t/err")"; ur_is "the orchestrator lane reads the commands (ui-read-contract/FR-014)" 'all(.decisions[].options[]; has("command"))' "$o"
}
us_worker; us_lanes
mut_run hooks/ledger-reads.sh "--commands open to a worker (ui-read-contract/FR-014)" ur_killed ledger-reads.sh 's/^  am_not_worker "decisions --commands"/  :/' us_worker
mut_run hooks/ledger-reads.sh "--commands open to a stage lane (ui-read-contract/FR-014)" ur_killed ledger-reads.sh 's/^  \[ -z "\$role" \] || \[ "\$role" = orchestrator \] || die/  true || die/' us_lanes
rm -f "$HOME"/.cache/hefesto/sessions/sid-ur-*.json
[ "$x_fail" -eq 0 ] && ok "--commands: refused with an empty stdout from a worker and the plan, build and deploy lanes; the orchestrator lane and a terminal read it (ui-read-contract/FR-014)"

# --- ui-live-reads FR-016, FR-017: a run's stream is a plain file of the runs folder ----------------------------------------------
# ui-live-reads/FR-016 ui-live-reads/FR-017
head_ "ui live reads security: a run's stream is a plain file in the runs folder, whatever a tag or a pointer says (ui-live-reads FR-016, FR-017)"
x_fail=0
us_outside() { # a stream beside the runs folder, and every way to name it
  local l='{"type":"system","subtype":"init","model":"TOP-SECRET"}'; ur_clean; rm -rf "${ul_rd:?}" "${ul_rd:?}.out"; mkdir -p "$ul_rd/HEF-1.x" "$ul_rd.out"; ur_put "$ur_wd" HEF-1 .
  printf '%s\n' "$l" > "$ul_rd.out/HEF-1.plan.a.1.events.jsonl"; printf '%s\n' "$l" > "$ul_rd/HEF-2.plan.a.1.events.jsonl"
}
us_tags() {
  local t; us_outside
  for t in "x/../../$(basename "$ul_rd").out/HEF-1.plan.a.1" 'plan..1' '../a' '.plan' '' $'plan\n1'; do
    ur_no "--run with the tag '$t' (ui-live-reads/FR-017)" "--run takes a run tag" ul_rf_err HEF-1 --json --run "$t"
  done
}
us_pointer() { # the pointer file names another path, another item's stream, or a link
  local f o; us_outside; ln -s "$ul_rd.out/HEF-1.plan.a.1.events.jsonl" "$ul_rd/HEF-1.plan.l.1.events.jsonl"
  for f in "HEF-1.x/../../$(basename "$ul_rd").out/HEF-1.plan.a.1.events.jsonl" "$ul_rd.out/HEF-1.plan.a.1.events.jsonl" HEF-2.plan.a.1.events.jsonl HEF-1.plan.l.1.events.jsonl; do
    jq -n --arg f "$f" '{file: $f, started: "2026-12-05T00:00:00Z", role: "plan"}' > "$ul_rd/HEF-1.current"
    ur_no "a pointer to $f (ui-live-reads/FR-017)" "no run is recorded for HEF-1" ul_rf_err HEF-1 --json
    o="$(ul_rf HEF-1)"; [ "$o" = "· no run recorded for HEF-1 yet" ] || ur_red "nor in the text form: $f (ui-live-reads/FR-017) — '$o'"
  done
  ur_no "--run naming a link (ui-live-reads/FR-017)" "no stream is kept for the run 'plan.l.1'" ul_rf_err HEF-1 --json --run plan.l.1
}
us_row_tag() { # a row's tag that is a path, and one whose stream is a link, get no path
  local o; us_outside; ln -s "$ul_rd.out/HEF-1.plan.a.1.events.jsonl" "$ul_rd/HEF-1.plan.l.1.events.jsonl"
  ur_put "$ur_wd" HEF-1 ".runs = [{role: \"plan\", exit: 0, usd: 0, tag: \"x/../../$(basename "$ul_rd").out/HEF-1.plan.a.1\"}, {role: \"plan\", exit: 0, usd: 0, tag: \"plan.l.1\"}]"
  o="$(ul_lg runs HEF-1 --json)"; ur_is "runs lists both rows with no path (ui-live-reads/FR-016)" '[.runs[].events] == [null, null]' "$o"
}
us_tags; us_pointer; us_row_tag
mut_run hooks/run-follow.sh "any text taken as a tag (ui-live-reads/FR-017)" ur_killed run-follow.sh 's/^\(  --run) TAG="\${2:-}"; \)\[\[ .* \]\] || die/\1true || die/' us_tags
mut_run hooks/run-follow.sh "a pointer with a slash followed (ui-live-reads/FR-017)" ur_killed run-follow.sh 's/^  case "\$1" in \*\/\*) return 1 ;; /  case "$1" in /' us_pointer
mut_run hooks/run-follow.sh "another item's stream narrated (ui-live-reads/FR-017)" ur_killed run-follow.sh 's/"\$ID"\.\*\.events\.jsonl) ;; \*) return 1 ;; esac/*) ;; esac/' us_pointer
mut_run hooks/run-follow.sh "a linked stream followed (ui-live-reads/FR-017)" ur_killed run-follow.sh 's/ && \[ ! -L "\$RD\/\$1" \]//' us_pointer
mut_run hooks/ledger-reads-live.sh "a linked stream listed (ui-live-reads/FR-016)" ur_killed ledger-reads-live.sh 's/ || \[ -L "\$f" \] || printf/ || printf/' us_row_tag
rm -rf -- "${ul_rd:?}" "${ul_rd:?}.out"
[ "$x_fail" -eq 0 ] && ok "a tag with a slash or .., a pointer out of the runs folder, another item's stream and a link are never read nor listed (ui-live-reads/FR-016, FR-017)"

# --- FR-001, FR-021: every read of the contract, versioned, dated, and writing nothing --------------------------------------------------------
# ui-read-contract/FR-001 ui-read-contract/FR-021 ui-read-contract/FR-022
# ui-live-reads/FR-001 ui-live-reads/FR-021 ui-live-reads/FR-022 (its spec holds its reads to the same shared rules)
head_ "ui-reads security: every read is versioned and dated, and writes nothing (ui-read-contract FR-001, FR-021, FR-022, SC-006)"
x_fail=0
# one row per read of the contract; ui-live-reads (HEF-91) added those from `lanes` on. `st` rows are streams
US_READS=("sb --json" "lg decisions --json" "lg decisions --json --commands" "lg lanes --json" "lg branches --json" "lg metrics --json" "lg runs HEF-5 --json"
  "st watch" "st follow")
us_sum() { # → one hash over the names, bytes and link targets of the ledger folder and the approval store; "absent" for a missing one
  local d; for d in "$ur_wd" "$ur_st"; do
    if [ -d "$d" ]; then (cd "$d" && find . | LC_ALL=C sort | while IFS= read -r f; do printf '%s %s\n' "$f" "$([ ! -f "$f" ] || cksum < "$f")"; done); else echo "absent $d"; fi
  done | cksum
}
us_call() { # $1 a row of US_READS
  # shellcheck disable=SC2086  # the row is a command line on purpose
  case "$1" in "sb "*) ur_sb "$ur_w" ${1#sb } ;; "st watch") us_watch | us_lines ;; "st follow") us_follow | us_lines ;; "lg "*) (cd "$ur_w" && ul_env bash "$(ul_hooks)/ledger.sh" ${1#lg }) ;; esac
}
us_watch() { (cd "$ur_w" && ul_env env HEFESTO_WATCH_TICK=1 HEFESTO_WATCH_BEAT=1 bash "$(ul_hooks)/ledger.sh" watch --json) | head -n 2; }   # ready and a heartbeat
us_follow() { ul_stream HEF-5.plan.a.1 '{"type":"system","subtype":"init"}'; (cd "$ur_w" && ul_env bash "$(ul_hooks)/run-follow.sh" HEF-5 --json --run plan.a.1); }
us_lines() { # stdin a stream → one object holding what every line of it has, null where one has not
  jq -sc 'if . == [] then empty else {schema_version: (if all(.[]; .schema_version == 1) then 1 else null end), as_of: (if all(.[]; .as_of | type == "string") then .[-1].as_of else "" end)} end'
}
us_table() {
  local r o s; ur_board
  for r in "${US_READS[@]}"; do
    ur_dec_fx; mkdir -p "$ur_st"; printf '{}\n' > "$ur_st/x.json"; s="$(us_sum)"; o="$(us_call "$r" 2>"$ur_t/err")"
    ur_is "$r: schema_version 1 and as_of (ui-read-contract/FR-001)" '.schema_version == 1 and (.as_of | test("^20[0-9-]+T[0-9:]+Z$"))' "$o"
    [ "$s" = "$(us_sum)" ] || ur_red "$r: the ledger folder and the approval store are byte-identical after it (ui-read-contract/FR-021)"
    ur_clean
    case "$r" in
      # these two need an entry: without one they refuse, and make no folder either
      "lg metrics "*|"lg runs "*) ur_no "$r: with no entry (ui-read-contract/FR-021)" "no entr" us_call "$r" ;;
      *) o="$(us_call "$r" 2>"$ur_t/err")"; ur_is "$r: with no ledger folder it answers (ui-read-contract/FR-021)" '.schema_version == 1' "$o" ;;
    esac
    [ ! -e "$ur_wd" ] && [ ! -e "$ur_st" ] || ur_red "$r: an absent ledger folder stays absent (ui-read-contract/FR-021)"
  done
}
us_setup() { # setup allows the reads and nothing broader; never the board's writing mode
  local su="${UR_HOOKS:-$REPO/hooks}/hefesto-setup.sh" l r
  # the exact command, no :* — the last mode option wins, so `--json --mark <id> <m>` would write the board with no dialog
  grep -qF '"Bash($h/status-board.sh --json)"' "$su" || ur_red "setup allows status-board.sh --json, and nothing after it (ui-read-contract/FR-022)"
  l="$(sed -n '/^LEDGER_ALLOW=(/,/)/p' "$su")"
  for r in decisions runs watch lanes branches metrics; do grep -qE "(^|[[:space:](])$r([[:space:])]|\$)" <<<"$l" || ur_red "setup allows ledger.sh $r (ui-read-contract/FR-022)"; done
}
us_table; us_setup
mut_run hooks/ledger.sh "decisions left out of the no-mkdir list (ui-read-contract/FR-021)" ur_killed ledger.sh 's/^case "\$SUB" in dir|show|where|list|decisions|/case "$SUB" in dir|show|where|list|/' us_table
mut_run hooks/ledger.sh "runs and watch left out of the no-mkdir list (ui-read-contract/FR-021)" ur_killed ledger.sh 's/^\(case "\$SUB" in dir|show|where|list|decisions|\)runs|watch|/\1/' us_table
mut_run hooks/ledger.sh "metrics without its version (ui-read-contract/FR-001)" ur_killed ledger.sh "s/then jq '{schema_version: 1, as_of: (now | todate)} + \.' /then jq . /" us_table
mut_run hooks/ledger-reads-live.sh "lanes without as_of (ui-read-contract/FR-001)" ur_killed ledger-reads-live.sh 's/{schema_version: 1, as_of: (now | todate), configured:/{schema_version: 1, configured:/' us_table
mut_run hooks/ledger-reads-live.sh "branches without schema_version (ui-read-contract/FR-001)" ur_killed ledger-reads-live.sh 's/{schema_version: 1, as_of: (now | todate), repos:/{as_of: (now | todate), repos:/' us_table
mut_run hooks/ledger-reads-live.sh "runs without as_of (ui-read-contract/FR-001)" ur_killed ledger-reads-live.sh 's/{schema_version: 1, as_of: (now | todate), id: \$id/{schema_version: 1, id: $id/' us_table
mut_run hooks/ledger-reads-live.sh "a watch line without schema_version (ui-read-contract/FR-001)" ur_killed ledger-reads-live.sh 's/{schema_version: 1, as_of: (now | todate), event: \$e}/{as_of: (now | todate), event: $e}/' us_table
mut_run hooks/run-follow.sh "a followed step without schema_version (ui-read-contract/FR-001)" ur_killed run-follow.sh 's/then {schema_version: 1, as_of: (if/then {as_of: (if/' us_table
mut_run hooks/hefesto-setup.sh "setup allows no runs read (ui-read-contract/FR-022)" ur_killed hefesto-setup.sh 's/ decisions runs watch / decisions watch /' us_setup
mut_run hooks/ledger-reads.sh "decisions without schema_version (ui-read-contract/FR-001)" ur_killed ledger-reads.sh 's/{schema_version: 1, as_of: (now | todate), decisions:/{as_of: (now | todate), decisions:/' us_table
mut_run hooks/board-json.sh "the board without as_of (ui-read-contract/FR-001)" ur_killed board-json.sh 's/{schema_version: 1, as_of: (now | todate), source:/{schema_version: 1, source:/' us_table
mut_run hooks/ledger-reads.sh "a read that leaves a file in the ledger (ui-read-contract/FR-021)" ur_killed ledger-reads.sh 's/^  DC_GRANT=0; (/  : > "$DIR\/x.tmp"; DC_GRANT=0; (/' us_table
mut_run hooks/hefesto-setup.sh "setup allows no board read (ui-read-contract/FR-022)" ur_killed hefesto-setup.sh 's/ "Bash(\$h\/status-board.sh --json)"//' us_setup
mut_run hooks/hefesto-setup.sh "setup allows --json with a writing mode after it (ui-read-contract/FR-022)" ur_killed hefesto-setup.sh 's/status-board.sh --json)"/status-board.sh --json:*)"/' us_setup
[ "$x_fail" -eq 0 ] && ok "each read prints schema_version and as_of, changes no file of the ledger or the store and creates neither; setup allows them (ui-read-contract/FR-001, FR-021, FR-022)"

# --- fast-json-reads FR-004, SC-003: the old and the new reads print the same ------------------------------------------------------------
# fast-json-reads/FR-004
head_ "ui-reads: with UR_OLD_HOOKS, every read of these parts prints what the old hooks print (fast-json-reads FR-004, SC-003)"
uf_old() { # the comparisons ur_compare noted: counted for each part, red on a difference and on a part that compared nothing
  local p s k
  [ -n "${UR_OLD_HOOKS:-}" ] || { ok "no old hooks given (UR_OLD_HOOKS): the comparison was skipped"; return 0; }
  for p in smoke-ui-reads.sh smoke-ui-reads-fixes.sh smoke-ui-reads-speed.sh smoke-ui-reads-security.sh; do
    s="$(grep -cxF "$p same" "$ur_t/compared")"; k="$(grep -cxF "$p skipped" "$ur_t/compared")"
    if [ "$s" -gt 0 ]; then ok "$p: $s reads equal, $k skipped (a fake was on PATH) (fast-json-reads/FR-004)"
    else bad "$p: no read was compared with the old hooks (fast-json-reads/FR-004)"; fi
  done
  while IFS= read -r p; do bad "the old and the new hooks print another answer: $p (fast-json-reads/FR-004)"; done < <(grep -F ' differ ' "$ur_t/compared" | sort -u)
}
uf_old

rm -rf -- "${ur_t:?}" "${ur_wd:?}" "${ur_kd:?}" "${ur_st:?}"
