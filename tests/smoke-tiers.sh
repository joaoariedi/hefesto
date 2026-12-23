# shellcheck shell=bash
# shellcheck disable=SC2016  # sed scripts are single-quoted on purpose
#
# suite-tiers (HEF-85) — the two tiers of the suite. Tier 1 runs as the behaviour tier (default) or the mutation tier
# (--mutants), or both (--all); Tier 2 (SMOKE_LIVE=1) adds live on top of whichever runs. A mutation check is a
# registered block — `mut_run <target> "<label>" <cmd…>` or `if mut_begin <target> "<label>"; then …; mut_end; fi` —
# written literally at its call site, so a static scan of the call sites IS the registry (--list, the registry check).
# The behaviour tier skips every block; the mutation tier runs the fixtures silently and every block; a block whose
# fixture (the section since the last head_) already failed is reported "not run", never caught nor survived. A block's
# result waits until its section closes (the next head_, or the end of the run): a section usually prints its fixture's
# own check after its blocks, so a fixture that goes red after a block ran turns that block "not run" too (review F2).
#
# Verdicts, fixture failures, registrations and results go through files under $SMOKE_TMP/tiers (D13): a `bad` raised
# in a ( … ) subshell inside a block still makes its mutant survive, and a block wholly inside a subshell is still
# counted. An empty verdict reads `caught` — sound only because tiers_judge_check refuses, statically, a block with no
# judge (D15). The per-assertion paths (ok, bad, head_) use only `case` and parameter expansion: they run thousands of
# times, and bash 3.2 forks are slow (D3a). bash 3.2, bash/git/sed/grep/sort/comm only (constitution principle 4).
#
# SOURCED by tests/smoke.sh before SMOKE_TMP exists (tiers_parse refuses before anything is created); needs REPO.

SMOKE_TIER=behaviour SMOKE_FOR="" SMOKE_FOR_SET=0 SMOKE_CHANGED="" SMOKE_SECTIONS=""
MUT_OPEN="" MUT_TARGET="" MUT_FX="" MUT_SITE="" FX_TITLE="" MUT_HELPERS="" TIERS_D="" TIERS_FX_T0=$SECONDS
# FX_N: behaviour assertions since the last head_; FX_FILE, FX_LINE: where it was called; FX_OF: the file named by
# mut_fixture_of, if any. A block whose section asserts nothing itself re-runs the fixture of an earlier section, so a
# failed fixture anywhere earlier in the declared file (or in its own) gates it (review F4).
FX_N=0 FX_FILE="" FX_LINE=0 FX_OF=""
# The registering files: the entry and its parts. The library and its self-test (which holds scratch parts as text) are
# never registrations.
TIERS_REG_RE='[;&|({:[:space:]]mut_(run|begin)[[:space:]]'

tiers_usage() { # <why> → the usage on stderr, exit 2: nothing has run and nothing was created (FR-009, FR-011)
  printf 'tests/smoke.sh: %s\n' "$1" >&2
  printf 'usage: tests/smoke.sh [--mutants [--for PATH…] | --all | --changed [REF] | --list]\n' >&2
  exit 2
}
tiers_set() { [ "$SMOKE_TIER" = behaviour ] || tiers_usage "$1 conflicts with --$SMOKE_TIER"; SMOKE_TIER="${1#--}"; }
tiers_parse() { # "$@" of smoke.sh → SMOKE_TIER/SMOKE_FOR/SMOKE_CHANGED, or a refusal (exit 2)
  while [ $# -gt 0 ]; do
    case "$1" in
      --mutants|--all|--list) tiers_set "$1" ;;
      --changed) tiers_set "$1"
        case "${2:-}" in ""|-*) SMOKE_CHANGED=origin/main ;; *) SMOKE_CHANGED="$2"; shift ;; esac ;;
      --for) SMOKE_FOR_SET=1; shift
        while [ $# -gt 0 ] && [ "${1#-}" = "$1" ]; do
          [ -n "$1" ] || tiers_usage "--for: an empty path selects nothing"   # e.g. an unset variable (review F3)
          SMOKE_FOR="$SMOKE_FOR ${1#./}"; shift
        done; continue ;;
      *) tiers_usage "unknown argument '$1'" ;;
    esac; shift
  done
  tiers_for_valid
  [ -z "$SMOKE_CHANGED" ] || tiers_changed_paths "$SMOKE_CHANGED"
}
tiers_for_valid() { # --for was given → it goes with --mutants and names a path, or a refusal (exit 2)
  [ "$SMOKE_FOR_SET" = 1 ] || return 0
  [ "$SMOKE_TIER" = mutants ] || tiers_usage "--for needs --mutants (and never goes with --changed)"
  [ -n "$SMOKE_FOR" ] || tiers_usage "--for needs at least one path"
}

tiers_init() { # after SMOKE_TMP exists: the tier files of the run, made before any test can chmod a folder read-only
  TIERS_D="$SMOKE_TMP/tiers"; mkdir -p "$TIERS_D"
  : > "$TIERS_D/verdict"; : > "$TIERS_D/fx.failed"; : > "$TIERS_D/fx.files"; : > "$TIERS_D/fx.titles"
  : > "$TIERS_D/reg"; : > "$TIERS_D/results"; : > "$TIERS_D/open"; : > "$TIERS_D/pending"
  : > "$TIERS_D/open.lost"
}

# --- the result vocabulary ---------------------------------------------------------------------------------------
tiers_is_result() { # <text> → 0 when it reads as a mutant result (D16: such a line belongs inside a block)
  case "$1" in
    *"mutant caught"*|*"mutants caught"*|*"mutant survived"*|*"mutants survived"*) return 0 ;;
    *"mutation caught"*|*"mutations caught"*|*"mutation survived"*|*"mutations survived"*) return 0 ;;
    *"mutant killed"*|*"mutants killed"*|*"did not apply"*) return 0 ;;
  esac
  return 1
}
ok() { # a behaviour pass; inside a block it is chatter of the mutant and is dropped (the verdict file decides)
  [ -z "$MUT_OPEN" ] || return 0
  if tiers_is_result "$1"; then bad "$1"; return 0; fi
  FX_N=$((FX_N + 1)); PASS=$((PASS + 1)); [ "$SMOKE_TIER" = mutants ] || printf '  \033[32mok\033[0m   %s\n' "$1"
}
bad() { # inside a block: the verdict of the mutant; outside: a FAIL that also marks the fixture failed (FR-005)
  if [ -n "$MUT_OPEN" ]; then printf '%s\n' "$1" >> "$TIERS_D/verdict"; return 0; fi
  if tiers_is_result "$1"; then set -- "a mutant result outside a registered mutation block (suite-tiers D16): $1"; fi
  printf '  \033[31mFAIL\033[0m %s\n' "$1"; FAIL=$((FAIL + 1)); FX_N=$((FX_N + 1))
  [ -z "$TIERS_D" ] || { printf '%s\n' "$FX_TITLE" >> "$TIERS_D/fx.failed"; printf '%s\n' "${FX_FILE##*/}" >> "$TIERS_D/fx.files"; }
}
head_() { # the fixture boundary (D2): a fixture passed when no behaviour bad happened since its head_
  mut_open_check "head_ \"$1\""
  tiers_flush
  if [ "${SMOKE_TIMES:-0}" = 1 ] && [ -n "$FX_TITLE" ]; then
    printf '  \033[2mtime %ss  %s\033[0m\n' $((SECONDS - TIERS_FX_T0)) "$FX_TITLE"
  fi
  TIERS_FX_T0=$SECONDS; FX_TITLE="$1"; FX_N=0; FX_FILE="${BASH_SOURCE[1]}"; FX_LINE="${BASH_LINENO[0]}"; FX_OF=""
  [ -z "$TIERS_D" ] || printf '%s\n' "$1" >> "$TIERS_D/fx.titles"
  [ "$SMOKE_TIER" = mutants ] || printf '\n\033[1m%s\033[0m\n' "$1"
}
mut_open_check() { # <where> → a block still open is a FAIL, and is closed (D14). A block opened in a ( … ) that never
  # reached mut_end left no variable behind, so mut_begin also writes a marker file that only mut_end empties (review F3)
  local l="$MUT_OPEN" t="$MUT_TARGET"
  if [ -z "$l" ] && [ -n "$TIERS_D" ] && [ -s "$TIERS_D/open" ]; then IFS=$'\037' read -r l t < "$TIERS_D/open"; fi
  [ -n "$l$t" ] || return 0
  MUT_OPEN="" MUT_TARGET=""; [ -z "$TIERS_D" ] || : > "$TIERS_D/open"
  bad "mutation block '$l' [$t] was still open at $1 — mut_end was missed on some path (suite-tiers D14)"
  # read in a ( … ), the FAIL above dies with the subshell: tiers_finish counts it from this file (rework 2 review)
  [ "$BASH_SUBSHELL" = 0 ] || [ -z "$TIERS_D" ] || printf '%s\n' "$l" >> "$TIERS_D/open.lost"
}
mut_result() { # <kind> <label> <target> [<detail>] → one counted, printed result (D10)
  printf '%s\t%s\t%s\n' "$1" "$3" "$2" >> "$TIERS_D/results"
  case "$1" in
    caught)   printf '  \033[32mok\033[0m   mutant caught: %s [%s]\n' "$2" "$3" ;;
    survived) printf '  \033[31mFAIL\033[0m mutant survived: %s [%s] — %s\n' "$2" "$3" "$4" ;;
    noapply)  printf '  \033[31mFAIL\033[0m mutant did not apply: %s [%s] — %s\n' "$2" "$3" "$4" ;;
    notrun)   printf '  \033[31mFAIL\033[0m mutant not run: %s [%s] — %s\n' "$2" "$3" "$4" ;;
    skipped)  printf '  \033[33mskip\033[0m mutant skipped: %s [%s] — %s\n' "$2" "$3" "$4" ;;
  esac
}
tiers_pend() { printf '%s\037%s\037%s\037%s\037%s\n' "$1" "$2" "$3" "$MUT_FX" "${4:-}" >> "$TIERS_D/pending"; }   # mut_end's result, held
tiers_flush() { # the section closed: each held result is printed and counted, or reads "not run" when the block's fixture
  # went red after the block ran (FR-005, FR-006; review F2). Through a file, so a block in a ( … ) is held too (D13)
  [ -n "$TIERS_D" ] && [ -s "$TIERS_D/pending" ] || return 0
  local k l t fx d
  while IFS=$'\037' read -r k l t fx d; do
    if grep -qxF -- "$fx" "$TIERS_D/fx.failed"; then mut_result notrun "$l" "$t" "its fixture \"$fx\" went red after the block ran"
    else mut_result "$k" "$l" "$t" "$d"; fi
  done < "$TIERS_D/pending"
  : > "$TIERS_D/pending"
}

# --- the gate -----------------------------------------------------------------------------------------------------
mut_begin() { # [--fixture <title>] <target> <label> → 0 run the block now (then mut_end); 1 skip it
  local fx="$FX_TITLE" site="$MUT_SITE" own=0
  [ -n "$site" ] || site="tests/${BASH_SOURCE[1]##*/}:${BASH_LINENO[0]}"   # D9a: the call site, file:line
  MUT_SITE=""
  mut_open_check "mut_begin at $site"
  if [ "${1:-}" = --fixture ]; then
    fx="${2:-}"; own=1; shift 2
    mut_fixture_known "$fx" "$site"
  fi
  mut_target_ok "${1:-}" "${2:-}" "$site" || return 1
  printf '%s\n' "$site" >> "$TIERS_D/reg"
  [ "$SMOKE_TIER" = behaviour ] && return 1
  tiers_selected "$1" "$site" || return 1
  [ -s "$TIERS_D/fx.failed" ] && mut_gated "$1" "$2" "$fx" "$own" && return 1
  MUT_OPEN="$2" MUT_TARGET="$1" MUT_FX="$fx"; : > "$TIERS_D/verdict"
  printf '%s\037%s\n' "$2" "$1" > "$TIERS_D/open"
}
mut_target_ok() { # <target> <label> <site> → 0 when the target is an existing file, spelled as git prints it; a FAIL in
  # every tier otherwise. --for and --changed match a target by whole path, so a folder or a path spelled another way
  # (./x, a//b, a/../b) is never selected by a change to its file (FR-007, FR-013; review F1 and its rework)
  if [ -z "$1" ] || [ ! -e "$REPO/$1" ]; then
    bad "the mutation check '$2' at $3 declares no existing target '$1' (suite-tiers FR-013)"; return 1
  fi
  case "/$1/" in */./*|*/../*|*//*)
    bad "the mutation check '$2' at $3 declares '$1', not a repository-relative path as git prints it (suite-tiers FR-007, FR-013)"; return 1 ;;
  esac
  if [ -d "$REPO/$1" ]; then
    bad "the mutation check '$2' at $3 declares the folder '$1': name the file whose guard it tests (suite-tiers FR-007, FR-013)"; return 1
  fi
}
mut_fixture_known() { # <title> <site> → a --fixture title no head_ of this run had is a FAIL, every tier, and gates its block:
  # a retitled section would otherwise leave the block running, ungated, behind its red fixture (review of T021)
  grep -qxF -- "$1" "$TIERS_D/fx.titles" && return 0
  bad "the mutation check at $2 names a fixture no head_ before it has: '$1' (suite-tiers FR-005)"
  printf '%s\n' "$1" >> "$TIERS_D/fx.failed"
}
mut_gated() { # <target> <label> <fixture title> <1: given by --fixture> → 0 when a failed fixture gates the block,
  # reported "not run" (FR-005, FR-006)
  local f
  if grep -qxF -- "$3" "$TIERS_D/fx.failed"; then mut_result notrun "$2" "$1" "fixture \"$3\" failed"; return 0; fi
  [ "$4" = 0 ] || return 1
  f="$(mut_fixture_file)"; [ -n "$f" ] || return 1
  grep -qxF -- "$f" "$TIERS_D/fx.files" || return 1
  mut_result notrun "$2" "$1" "an earlier fixture of $f failed, and section \"$3\" re-runs it"
}
mut_fixture_of() { # <part> → after head_: this section re-runs the fixtures of tests/<part>, so any of them failing gates
  # its blocks. For a mutation section split from its fixture, or one whose own ok covers only its controls:
  #   head_ "part 21 mutations"; mut_fixture_of smoke-autonomy.sh
  if [ ! -f "$REPO/tests/$1" ]; then bad "mut_fixture_of names no file under tests/: '$1' (suite-tiers FR-005)"; return 0; fi
  FX_OF="$1"
}
mut_fixture_file() { # → the file whose earlier fixtures gate this section: the declared one, its own when it asserts
  # nothing itself, or nothing
  if [ -n "$FX_OF" ]; then printf '%s\n' "$FX_OF"; return 0; fi
  [ "$FX_N" = 0 ] && ! tiers_section_asserts "$FX_FILE" "$FX_LINE" && printf '%s\n' "${FX_FILE##*/}"
  return 0
}
tiers_section_asserts() { # <file> <head_ line> → 0 when that section holds an ok call. Read from the source: the usual
  # section calls bad on failure and prints its one ok after its blocks, so nothing was counted yet when they run
  local body
  body="$(sed -n "$(($2 + 1)),\$p" "$1" | sed -e '/^[[:space:]]*head_[[:space:]]/,$d' -e '/^[[:space:]]*#/d')"
  grep -qE '(^|[;&|({[:space:]])ok[[:space:]]+"' <<<"$body"
}
tiers_verdict() { # → the line that decides the block, nothing when no judge fired: the first judgement, whatever was
  # skipped before it; a judge that fired with an empty message still decides
  local v
  [ -s "$TIERS_D/verdict" ] || return 0
  if ! v="$(grep -vE '^(#skip .*)?$' "$TIERS_D/verdict")"; then
    if grep -q '^$' "$TIERS_D/verdict"; then v="(the judge gave no message)"; else v="$(cat "$TIERS_D/verdict")"; fi
  fi
  printf '%s\n' "${v%%$'\n'*}"
}
mut_end() { # close the open block: an empty verdict is caught; the line that decides it names anything else. The result
  # is held until the section closes (tiers_flush)
  if [ -z "$MUT_OPEN" ]; then bad "mut_end with no open mutation block (suite-tiers D14)"; return 0; fi
  local v l="$MUT_OPEN" t="$MUT_TARGET"; MUT_OPEN="" MUT_TARGET=""; : > "$TIERS_D/open"
  v="$(tiers_verdict)"
  case "$v" in
    "") tiers_pend caught "$l" "$t" ;;
    "#noapply "*) tiers_pend noapply "$l" "$t" "${v#\#noapply }" ;;
    "#skip "*) tiers_pend skipped "$l" "$t" "${v#\#skip }" ;;
    *"did not apply"*) tiers_pend noapply "$l" "$t" "$v" ;;
    *) tiers_pend survived "$l" "$t" "$v" ;;
  esac
}
mut_run() { # [--fixture <title>] <target> <label> <command…> → one block around one command; closes on every path
  MUT_SITE="tests/${BASH_SOURCE[1]##*/}:${BASH_LINENO[0]}"
  if [ "${1:-}" = --fixture ]; then mut_begin --fixture "$2" "$3" "$4" || return 0; shift 4
  else mut_begin "$1" "$2" || return 0; shift 2; fi
  "$@"; mut_end
}
mut_not_applied() { # <why> → the mutant of the open block did not apply (a FAIL)
  if [ -z "$MUT_OPEN" ]; then bad "mut_not_applied outside a mutation block: $1"; return 0; fi
  printf '#noapply %s\n' "$1" >> "$TIERS_D/verdict"
}
mut_skip() { # <precondition> → the platform lacks it: the block is reported skipped, with the reason
  if [ -z "$MUT_OPEN" ]; then bad "mut_skip outside a mutation block: $1"; return 0; fi
  printf '#skip %s\n' "$1" >> "$TIERS_D/verdict"
}
mut_close_here() { # in a ( … ) or $( … ) inside a block: close the block for the commands that follow, so a behaviour
  # test run against the mutant counts its own bad calls (its red signal) instead of writing the verdict of the mutant
  MUT_OPEN="" TIERS_D=""
}
mut_helper() { # <name>…→ helpers that judge a mutant themselves (call bad on survival); checked by tiers_helper_check
  MUT_HELPERS="$MUT_HELPERS $*"
}

# --- selection: --for and --changed (D9, static) -----------------------------------------------------------------
tiers_selected() { # <target> <site> → 0 when this run selects the block
  [ "$SMOKE_FOR_SET" = 0 ] && [ -z "$SMOKE_CHANGED" ] && return 0
  case " $SMOKE_FOR " in *" $1 "*) return 0 ;; esac
  [ -n "$SMOKE_CHANGED" ] && tiers_in_section "$2"
}
tiers_in_section() { # <file:line> → 0 when a changed section range of that file holds the line
  local f="${1%:*}" l="${1##*:}" r s e
  for r in $SMOKE_SECTIONS; do
    case "$r" in "$f":*) s="${r#"$f":}"; e="${s#*-}"; s="${s%-*}"
      [ "$l" -ge "$s" ] && [ "$l" -le "$e" ] && return 0 ;; esac
  done
  return 1
}
tiers_changed_paths() { # <ref> → SMOKE_FOR = the files changed since merge-base(ref, HEAD), SMOKE_SECTIONS their sections
  local mb f changed new hit
  mb="$(git -C "$REPO" merge-base "$1" HEAD 2>/dev/null)" && [ -n "$mb" ] \
    || tiers_usage "--changed: cannot resolve '$1' against HEAD — run 'git fetch origin main', or pass a ref: --changed <ref>"
  # each git call on its own: in a pipeline its failure would read as "nothing changed" (FR-011)
  changed="$(git -C "$REPO" diff --name-only "$mb" --)" || tiers_git_failed
  new="$(git -C "$REPO" ls-files --others --exclude-standard)" || tiers_git_failed
  SMOKE_FOR="$(printf '%s\n%s\n' "$changed" "$new" | sort -u | tr '\n' ' ')"
  for f in $SMOKE_FOR; do
    case "$f" in tests/smoke*.sh)
      hit="$(tiers_hit_sections "$mb" "$f")" || tiers_git_failed
      SMOKE_SECTIONS="$SMOKE_SECTIONS $hit" ;; esac
  done
}
tiers_git_failed() { tiers_usage "--changed: git could not list the changes (its error is above) — check 'git status' in $REPO"; }
tiers_hit_sections() { # <merge-base> <file> → "file:S-E" per section a hunk touches; a section runs from a head_ call
  # line to the line before the next one; +c,len hits [c, c+len-1]; a deletion-only +c,0 hits the section holding c
  local mb="$1" f="$2" starts hunks h c n lo hi s e out=""
  if ! git -C "$REPO" cat-file -e "$mb:$f" 2>/dev/null; then printf '%s:1-999999999' "$f"; return 0; fi
  starts="$(grep -nE '^[[:space:]]*head_[[:space:]]' "$REPO/$f" 2>/dev/null | cut -d: -f1 | tr '\n' ' ')"
  # --no-color/--no-ext-diff: a user config with color.ui=always or diff.external would hide every @@ header (review F2)
  hunks="$(git -C "$REPO" diff -U0 --no-color --no-ext-diff "$mb" -- "$f")" || return 2
  hunks="$(sed -nE 's/^@@ -[0-9,]+ \+([0-9]+)(,([0-9]+))? @@.*/\1,\3/p' <<<"$hunks" | tr '\n' ' ')"
  for h in $hunks; do
    c="${h%%,*}"; n="${h#*,}"; [ -n "$n" ] || n=1
    lo=$c; hi=$((c + n - 1))
    [ "$lo" -ge 1 ] || lo=1
    [ "$hi" -ge "$lo" ] || hi=$lo   # a deletion-only hunk (+c,0) is the one line c
    s=1
    for e in $starts 999999999; do
      [ "$e" -le "$s" ] && continue
      [ "$lo" -le $((e - 1)) ] && [ "$hi" -ge "$s" ] && out="$out $f:$s-$((e - 1))"
      s=$e
    done
  done
  printf '%s' "$out"
}

# --- the static scans (D3, D3a, D15): code lines only, one pipeline, no read loop over source lines --------------
tiers_files() { # → the registering files, repository-relative, one per line (run inside $REPO)
  local f
  for f in tests/smoke.sh tests/smoke-*.sh; do
    case "$f" in tests/smoke-tiers.sh|tests/smoke-tiers-selftest.sh) ;; *) [ -f "$f" ] && printf '%s\n' "$f" ;; esac
  done
}
tiers_numbered() { # → every code line of the registering files as "file:N:text"; whole-line comments dropped
  ( cd "$REPO" && for f in $(tiers_files); do grep -n '' "$f" | sed "s|^|$f:|"; done ) \
    | grep -vE '^[^:]*:[0-9]+:[[:space:]]*#'
}
tiers_list() { # → target<TAB>file:line<TAB>fixture<TAB>label per registration; a non-literal one is NONLITERAL<TAB>site
  local t; t="$(printf '\t')"
  tiers_numbered | grep -E "^[^:]*:[0-9]+:(.*$TIERS_REG_RE|[[:space:]]*mut_(run|begin)[[:space:]])" \
    | sed -E -e "s/^([^:]+):([0-9]+):.*mut_(run|begin)[[:space:]]+(--fixture[[:space:]]+\"([^\"\$]*)\"[[:space:]]+)?([^[:space:]\"'\$]+)[[:space:]]+\"([^\"\$]*)\".*/\\6$t\\1:\\2$t\\5$t\\7/" \
      -e t -e "s/^([^:]+:[0-9]+):.*/NONLITERAL$t\\1/"
}
tiers_list_main() { # --list: the static registry; a registration that is not literal is refused (exit 1)
  local l; l="$(tiers_list)"
  [ -z "$l" ] || printf '%s\n' "$l"
  case "$l" in NONLITERAL*|*"
NONLITERAL"*) printf 'tests/smoke.sh --list: a mutation check is not registered literally (NONLITERAL lines above)\n' >&2; return 1 ;; esac
  return 0
}
tiers_judgeable() { # → tiers_numbered with each registration's label emptied and trailing comments dropped: words there
  # judge nothing. A ` #` starts a comment only outside quotes, so a sed program or a message holding one keeps its line;
  # a comment that names mut_end or ends in a backslash is still a comment (review F1: its `bad` read as a judge)
  tiers_numbered | sed -E \
    -e 's/(mut_(run|begin)[[:space:]]+(--fixture[[:space:]]+"[^"]*"[[:space:]]+)?[^[:space:]]+[[:space:]]+)"[^"]*"/\1""/' \
    -e 's/^(([^'\''"#[:space:]]#*|[[:space:]]|'\''[^'\'']*'\''|"([^"\\]|\\.)*")*)[[:space:]]#.*$/\1/'
}
tiers_spans() { # → each mut_begin…mut_end span joined onto one line, and each mut_run with its continuations
  tiers_judgeable | sed -nE \
    -e '/[;&|({:[:space:]]mut_begin[[:space:]]/{' -e ':a' -e '/[;&|({:[:space:]]mut_end([^A-Za-z0-9_]|$)/!{' -e 'N' -e 'ba' -e '}' \
    -e 's/\n[^:]*:[0-9]+:/ ; /g' -e 'p' -e 'd' -e '}' \
    -e '/[;&|({:[:space:]]mut_run[[:space:]]/{' -e ':b' -e '/\\$/{' -e 'N' -e 'bb' -e '}' \
    -e 's/\\\n[^:]*:[0-9]+:/ /g' -e 'p' -e '}'
}
tiers_judge_re() { local r=bad h; for h in $MUT_HELPERS; do r="$r|$h"; done; printf '%s' "$r"; }   # bad|helper…
tiers_judge_check() { # D15: every block has a judge — `bad` in command position, or a helper named by mut_helper
  local re sites s
  re="$(tiers_judge_re)"; re="${re#bad}"; re="${re#|}"
  # a judge follows a separator or keyword, or — the helper of mut_run — the closing quote of a label and a space; an opening
  # quote ("bad … label) or a no-op `: bad` is no judge (review F1), nor is the word bad inside a message: the call has a
  # quoted or expanded argument (review of T021)
  sites="$(tiers_spans | grep -vE "(([;&|({]|then|do|else)[[:space:]]*|\"[[:space:]]+)(bad[[:space:]]+[\"'\$]|(${re:-no_mut_helper})([[:space:]]|;|$))" | cut -d: -f1,2)"
  for s in $sites; do bad "the mutation block at $s has no judge: no bad in command position and no mut_helper call (suite-tiers D15)"; done
}
tiers_judges_in() { # <ERE of the helpers> <text> → 0 when the text calls bad (with an argument) or a helper in command
  # position — the judge check's rule, so the word bad in a helper's message is no judge (review F6)
  grep -qE "(^|[;&|({]|then|do|else)[[:space:]]*(bad[[:space:]]+[\"'\$]|(${1:-no_mut_helper})([[:space:]]|;|\$))" <<<"$2"
}
tiers_helper_check() { # every call of a mut_helper name sits in a block; a listed helper must itself judge
  local h re hits s
  [ -n "${MUT_HELPERS// /}" ] || return 0
  re="$(tiers_judge_re)"; re="${re#bad|}"
  for h in $MUT_HELPERS; do
    declare -F "$h" >/dev/null || { bad "mut_helper '$h' is defined nowhere (suite-tiers D15)"; continue; }
    tiers_judges_in "$re" "$(declare -f "$h" | sed 1,2d)" \
      || bad "mut_helper '$h' never calls bad: a block judged by it could not survive (suite-tiers D15)"
  done
  hits="$(tiers_numbered | sed -E \
      -e ':c' -e '/\\$/{' -e 'N' -e 'bc' -e '}' \
      -e '/[;&|({:[:space:]]mut_begin[[:space:]].*mut_end([^A-Za-z0-9_]|$)/d' \
      -e '/[;&|({:[:space:]]mut_begin[[:space:]]/,/[;&|({:[:space:]]mut_end([^A-Za-z0-9_]|$)/d' \
      -e '/^[^:]*:[0-9]+:[[:space:]]*[A-Za-z_][A-Za-z0-9_]*\(\)[[:space:]]*\{.*\}[[:space:]]*(#.*)?$/d' \
      -e '/^[^:]*:[0-9]+:[[:space:]]*[A-Za-z_][A-Za-z0-9_]*\(\)[[:space:]]*\{/,/^[^:]*:[0-9]+:[[:space:]]*\}/d' \
      -e '/[;&|({:[:space:]]mut_run[[:space:]]/d' \
    | grep -E "([;&|({:]|then|do|else)[[:space:]]*($re)([[:space:]]|;|$)" | cut -d: -f1,2)"
  for s in $hits; do bad "a mutant helper is called outside a registered mutation block at $s (suite-tiers D3)"; done
}
tiers_nonliteral_check() { # FR-013 / D3: a registration --list cannot read is a FAIL in every tier
  local s
  for s in $(tiers_list | grep '^NONLITERAL' | cut -f2); do
    bad "the mutation check at $s is not registered literally: mut_run|mut_begin [--fixture \"<title>\"] <path> \"<label>\" (suite-tiers D3)"
  done
}
tiers_registry_check() { # D3: a full --mutants/--all run registered exactly the listed call sites, each once
  case "$SMOKE_TIER" in mutants|all) ;; *) return 0 ;; esac
  [ "$SMOKE_FOR_SET" = 0 ] && [ -z "$SMOKE_CHANGED" ] || return 0
  local s
  tiers_list | cut -f2 | sort -u > "$TIERS_D/listed"
  sort "$TIERS_D/reg" > "$TIERS_D/reg.s"; sort -u "$TIERS_D/reg" > "$TIERS_D/reg.u"
  for s in $(uniq -d "$TIERS_D/reg.s"); do bad "a mutation check was registered twice at $s — a block in a loop or a re-sourced part (suite-tiers D3)"; done
  for s in $(comm -23 "$TIERS_D/listed" "$TIERS_D/reg.u"); do bad "the mutation check at $s is listed but this run never registered it (suite-tiers D3)"; done
  for s in $(comm -13 "$TIERS_D/listed" "$TIERS_D/reg.u"); do bad "a mutation check registered at $s is not listed — register it literally at its call site (suite-tiers D3)"; done
}

# --- the shape checks (D18, FR-015) --------------------------------------------------------------------------------
tiers_line() { grep -nE "$1" "$2" | head -1 | cut -d: -f1; }   # <ERE> <file> → the first matching line number
tiers_ascending() { # <n>… → 0 when every argument is a number and each is less than the next
  local prev="" n
  for n in "$@"; do
    case "$n" in ""|*[!0-9]*) return 1 ;; esac
    [ -z "$prev" ] || [ "$prev" -lt "$n" ] || return 1
    prev=$n
  done
}
tiers_wired() { # <smoke.sh> → 0 when the tiers are wired (the run order, then the self-test's fixture, D18/D17)
  tiers_wired_run "$1" && tiers_wired_selftest "$1"
}
tiers_wired_run() { # <smoke.sh> → 0 when parse comes before SMOKE_TMP, init after it, and finish before the totals
  local f="$1"
  tiers_ascending "$(tiers_line '^tiers_parse ' "$f")" "$(tiers_line '^SMOKE_TMP=' "$f")" "$(tiers_line '^tiers_init' "$f")" \
    && tiers_ascending "$(tiers_line '^tiers_finish' "$f")" "$(grep -nF "printf '\\n%s passed" "$f" | head -1 | cut -d: -f1)"
}
tiers_wired_selftest() { # <smoke.sh> → 0 when head_ "tier machinery self-test" → tiers_selftest → its mut_run lines, no
  # head_ in between (D17)
  local f="$1" h m
  h=$(tiers_line '^head_ "tier machinery self-test' "$f"); m=$(grep -nE '^mut_run tests/smoke-tiers\.sh ' "$f" | tail -1 | cut -d: -f1)
  tiers_ascending "$h" "$(tiers_line '^tiers_selftest([[:space:]]|$)' "$f")" "$(tiers_line '^mut_run tests/smoke-tiers\.sh ' "$f")" \
    || return 1
  [ -z "$(sed -n "$((h + 1)),${m}p" "$f" | grep -E '^[[:space:]]*head_[[:space:]]')" ]
}
tiers_ci_check() { # <smoke.yml> → 0 when CI runs four jobs: the two behaviour jobs (names kept) and two on --mutants
  local y="$1" j body
  for j in smoke smoke-mutants smoke-macos smoke-macos-mutants; do
    body="$(sed -n "/^  $j:/,/^  [A-Za-z]/p" "$y")"; [ -n "$body" ] || return 1
    case "$j" in
      *-mutants) grep -qE 'tests/smoke\.sh --mutants' <<<"$body" || return 1 ;;
      *) grep -qE 'tests/smoke\.sh' <<<"$body" && ! grep -qE 'tests/smoke\.sh --(mutants|all)' <<<"$body" || return 1 ;;
    esac
  done
  grep -qF 'node --test' <<<"$(sed -n '/^  smoke:/,/^  [A-Za-z]/p' "$y")"
}

# --- the end of a run ------------------------------------------------------------------------------------------------
tiers_count() { grep -c "^$1$(printf '\t')" "$TIERS_D/results"; }   # <kind> → how many results of that kind
tiers_finish() { # the static checks, the registry check, the per-tier summary; mutant results join PASS/FAIL here
  local bp bf c s a r k reg lst
  mut_open_check "the end of the run"
  tiers_flush
  FAIL=$((FAIL + $(grep -c . "$TIERS_D/open.lost")))   # open blocks found inside a subshell, whose FAIL died there
  tiers_nonliteral_check; tiers_judge_check; tiers_helper_check; tiers_registry_check
  bp=$PASS bf=$FAIL
  c=$(tiers_count caught) s=$(tiers_count survived) a=$(tiers_count noapply) r=$(tiers_count notrun) k=$(tiers_count skipped)
  reg=$(sort -u "$TIERS_D/reg" | grep -c .) lst=$(tiers_list | grep -c .)
  PASS=$((PASS + c + k)); FAIL=$((FAIL + s + a + r))
  if [ "$SMOKE_FOR_SET" = 1 ] || [ -n "$SMOKE_CHANGED" ]; then
    [ $((c + s + a + r + k)) -gt 0 ] || printf '\n  no mutation check targets %s\n' "${SMOKE_FOR:-the change}"
  fi
  printf '\nbehaviour: %s ok, %s fail · mutants: %s caught, %s survived, %s not applied, %s not run, %s skipped (registered %s of %s listed)\n' \
    "$bp" "$bf" "$c" "$s" "$a" "$r" "$k" "$reg" "$lst"
}
