# shellcheck shell=bash
# shellcheck disable=SC2016  # part bodies and sed scripts are single-quoted on purpose
#
# suite-tiers (HEF-85) — the tier library proven on scratch suites. Each scratch repository holds a minimal
# tests/smoke.sh driver wired like the real one and a few parts; it runs in a child bash under a flag, and a case
# asserts its output lines, counters, exit code and that its temp folder is gone. tiers_selftest runs every case
# against the real library (behaviour checks); tiers_selftest_mut runs one case against a mutated copy of the library,
# which must turn it red — tests/smoke.sh registers one such block per rule, right after tiers_selftest (D17).
# This file holds literal mut_begin/mut_run text inside the scratch parts, so the static scans of the library skip it.
#
# SOURCED by tests/smoke.sh (needs ok, bad, REPO, SMOKE_TMP, mut_helper).

ST="" ST_LIB="" st_out="" st_rc=0 st_tmp=""

st_driver() { # the scratch tests/smoke.sh: the real wiring order, the real command-not-found scan, a stubbed tier 2
  cat <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$TIERS_LIB"
tiers_parse "$@"
if [ "$SMOKE_TIER" = list ]; then tiers_list_main; exit $?; fi
SMOKE_TMP="$(mktemp -d "${TMPDIR:-/tmp}/hefesto-smoke.XXXXXXXX")" || exit 1
trap 'chmod -R u+w "$SMOKE_TMP" 2>/dev/null; rm -rf -- "$SMOKE_TMP"' EXIT
tiers_init
PASS=0 FAIL=0
. "$ST_CNF"; cnf_start "$SMOKE_TMP/stderr.log"
for st_p in "$REPO"/tests/smoke-*.sh; do . "$st_p"; done
if [ "${SMOKE_LIVE:-0}" = 1 ]; then : > "$ST_LIVE_MARK"; fi
cnf_finish
tiers_finish
printf '\n%s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
EOF
}

st_part_a() { # part a of st_part, alone: lizard counts the || in its text as branches (line numbers asserted by c_changed and c_list)
  cat <<'EOF'
st_h() { [ "$1" = ok ] || bad "the helper judged a survivor"; }
mut_helper st_h
head_ "fixture one"
ok "behaviour one"
mut_run tgt/a.sh "run form" st_h ok
if mut_begin tgt/b.sh "begin form"; then
  [ 1 = 1 ] || bad "never"
  mut_end; fi
( if mut_begin tgt/b.sh "wholly in a subshell"; then [ 1 = 1 ] || bad "never"; mut_end; fi )
if mut_begin tgt/a.sh "platform skip"; then mut_skip "needs a platform feature"; [ 1 = 1 ] || bad "never"; mut_end; fi
# mut_begin tgt/a.sh "a comment is not a registration"
head_ "behaviour only"
ok "behaviour two"
EOF
}
st_part() { # <id> → the text of one scratch part (line numbers of part a are asserted by c_changed and c_list)
  case "$1" in
    a) st_part_a ;;
    b) printf '%s\n' 'if mut_begin --fixture "fixture one" tgt/c.sh "fixture override"; then [ 1 = 1 ] || bad "never"; mut_end; fi' ;;
    c) cat <<'EOF'
st_hc() { [ "$1" = ok ] || bad "the helper judged a survivor"; }
mut_helper st_hc
head_ "fixture two"
bad "fixture two is red"
mut_run tgt/a.sh "behind a red fixture" st_hc ok
head_ "later section"
if mut_begin --fixture "fixture two" tgt/b.sh "override behind red"; then [ 1 = 1 ] || bad "never"; mut_end; fi
EOF
    ;;
    d) printf '%s\n' 'head_ "sham"' 'if mut_begin tgt/a.sh "sham no-op mutant"; then' \
         '  ( [ 1 = 2 ] || bad "the check reported the sham as a survivor" )' '  mut_end; fi' ;;
    e) printf '%s\n' 'head_ "no apply"' \
         'if mut_begin tgt/a.sh "no apply"; then mut_not_applied "sed matched nothing"; [ 1 = 1 ] || bad "x"; mut_end; fi' \
         'if mut_begin tgt/b.sh "legacy text"; then bad "#1 mutant did not apply: old helper"; mut_end; fi' ;;
    *) st_part_more "$1" ;;
  esac
}
st_part_g() { # part g of st_part: its text is data in tests/fixtures/tiers-part-g.txt, which lizard would parse as code
  cat "$REPO/tests/fixtures/tiers-part-g.txt"
}
st_part_more() { # <id> → the parts of st_part from f on (one function would pass the complexity limit)
  case "$1" in
    f) printf '%s\n' 'head_ "open"' 'if mut_begin tgt/a.sh "forgets mut_end"; then [ 1 = 1 ] || bad "x"; fi' 'head_ "next"' ;;
    g) st_part_g ;;
    h) printf '%s\n' 'head_ "stray"' 'ok "#9 mutant caught: ungated"' 'ok "mutant killed: ungated too"' ;;
    i) printf '%s\n' 'st_hi() { [ "$1" = ok ] || bad "x"; }' 'mut_helper st_hi' 'head_ "twice"' \
         'for st_i in 1 2; do mut_run tgt/a.sh "in a loop" st_hi ok; done' ;;
    j) printf '%s\n' 'st_hj() { [ "$1" = ok ] || bad "x"; }' 'mut_helper st_hj' 'head_ "unreached"' \
         'if false; then mut_run tgt/a.sh "never reached" st_hj ok; fi' ;;
    k) printf '%s\n' 'head_ "no target"' 'if mut_begin tgt/missing.sh "missing target"; then [ 1 = 1 ] || bad "x"; mut_end; fi' ;;
    l) printf '%s\n' 'st_hl() { [ "$1" = ok ] || bad "x"; }' 'mut_helper st_hl' 'head_ "helper outside"' 'st_hl ok' ;;
    m) printf '%s\n' 'head_ "non-literal"' 'st_t=tgt/a.sh' 'if mut_begin "$st_t" "a variable target"; then [ 1 = 1 ] || bad "x"; mut_end; fi' ;;
    n) printf '%s\n' 'head_ "an undefined command"' 'hef_undefined_tiers_xyz' ;;
    o) printf '%s\n' 'st_ho() { [ "$1" = ok ] || bad "x"; }' 'mut_helper st_ho' 'head_ "unlisted"' \
         "eval 'mut_run tgt/a.sh \"hidden from the list\" st_ho ok'" ;;
    p) printf '%s\n' 'head_ "behaviour p"' 'bad "behaviour p is red"' 'head_ "mutations of p, no assertion of their own"' \
         'if mut_begin tgt/a.sh "behind an earlier red section"; then [ 1 = 1 ] || bad "never"; mut_end; fi' ;;
    q) printf '%s\n' 'head_ "mutations of p, split into their own file"' 'mut_fixture_of smoke-p.sh' 'ok "a control of its own"' \
         'if mut_begin tgt/a.sh "split from its red fixture"; then [ 1 = 1 ] || bad "never"; mut_end; fi' ;;
    r) printf '%s\n' 'head_ "unrelated"' 'bad "unrelated red"' 'head_ "healthy, its ok printed last"' '[ 1 = 1 ] || bad "never"' \
         'if mut_begin tgt/a.sh "behind its own green fixture"; then [ 1 = 1 ] || bad "never"; mut_end; fi' 'ok "healthy holds"' ;;
    s) printf '%s\n' 'head_ "a fixture file that does not exist"' 'mut_fixture_of smoke-none.sh' 'ok "s"' ;;
    t) printf '%s\n' 'head_ "real fixture"' 'bad "real fixture is red"' 'head_ "later"' 'ok "later ok"' \
         'if mut_begin --fixture "real fixture, retitled" tgt/a.sh "behind a stale title"; then [ 1 = 1 ] || bad "never"; mut_end; fi' ;;
    u) printf '%s\n' 'head_ "verdict order"' 'ok "u"' \
         'if mut_begin tgt/a.sh "skip then survive"; then mut_skip "one probe of several"; bad "a real survivor"; mut_end; fi' \
         'if mut_begin tgt/b.sh "an empty message"; then bad ""; mut_end; fi' ;;
    v) printf '%s\n' 'st_hw() { echo "a bad $1" >/dev/null; }' 'mut_helper st_hw st_nodef' 'head_ "helper checks"' 'ok "v"' \
         'mut_run tgt/a.sh "judged by a helper that never judges" st_hw ok' ;;
    z) printf '%s\n' 'head_ "a part the branch adds"' 'if mut_begin tgt/a.sh "in a new part"; then [ 1 = 1 ] || bad "never"; mut_end; fi' ;;
    *) st_part_review "$1" ;;
  esac
}
st_part_review() { # <id> → the parts of the HEF-85 review round 2 (F1–F3)
  case "$1" in
    w) printf '%s\n' 'head_ "fixture red after its block"' \
         'if mut_begin tgt/a.sh "ran before its fixture went red"; then [ 1 = 1 ] || bad "never"; mut_end; fi' \
         'bad "the fixture check, printed after its blocks, is red"' 'head_ "next section"' ;;
    x) printf '%s\n' 'head_ "open in a subshell"' \
         '( if mut_begin tgt/a.sh "opened in a subshell, never closed"; then [ 1 = 1 ] || bad "x"; exit 0; mut_end; fi )' 'ok "x"' ;;
    y) printf '%s\n' 'head_ "a folder target"' 'if mut_begin tgt "a folder"; then [ 1 = 1 ] || bad "x"; mut_end; fi' ;;
    x2) printf '%s\n' 'head_ "green one"' 'ok "one"' 'head_ "two subshells"' 'ok "two"' \
          '( if mut_begin tgt/a.sh "left open in a subshell"; then [ 1 = 1 ] || bad "x"; exit 0; mut_end; fi )' \
          '( if mut_begin --fixture "green one" tgt/b.sh "the next block, in a subshell"; then [ 1 = 1 ] || bad "x"; mut_end; fi )' ;;
    y2) printf '%s\n' 'head_ "paths spelled another way"' \
          'if mut_begin ./tgt/a.sh "dot-slash"; then [ 1 = 1 ] || bad "x"; mut_end; fi' \
          'if mut_begin tgt//b.sh "double slash"; then [ 1 = 1 ] || bad "x"; mut_end; fi' \
          'if mut_begin tgt/../tgt/c.sh "dot-dot"; then [ 1 = 1 ] || bad "x"; mut_end; fi' ;;
    w2) printf '%s\n' 'head_ "same title"' 'ok "first holds"' \
          'if mut_begin tgt/a.sh "green before a same-titled red section"; then [ 1 = 1 ] || bad "never"; mut_end; fi' \
          'head_ "same title"' 'bad "the second section of that title is red"' ;;
  esac
}

st_repo() { # <name> <part id>… → a scratch repository $ST/<name> with the driver, the parts and three targets
  local d="$ST/$1" p; shift
  rm -rf "$d"; mkdir -p "$d/tests" "$d/tgt"
  st_driver > "$d/tests/smoke.sh"
  for p in a b c; do printf 'echo %s\n' "$p" > "$d/tgt/$p.sh"; done
  for p in "$@"; do st_part "$p" > "$d/tests/smoke-$p.sh"; done
}
st_run() { # <name> [flag…] → st_out (stdout+stderr), st_rc, st_tmp (the TMPDIR of the run, must end empty)
  local d="$ST/$1"; shift
  st_tmp="$ST/tmp.$RANDOM$RANDOM"; mkdir -p "$st_tmp"; rm -f "$st_tmp.live"
  st_rc=0
  st_out="$(cd "$d" && TMPDIR="$st_tmp" TIERS_LIB="$ST_LIB" ST_CNF="$REPO/tests/smoke-cnf.sh" ST_LIVE_MARK="$st_tmp.live" \
    SMOKE_LIVE="${ST_LIVE:-0}" LC_ALL=C "$BASH" tests/smoke.sh "$@" 2>&1)" || st_rc=$?
}
st_has() { grep -qF -- "$1" <<<"$st_out"; }
st_line() { grep -qxF -- "$1" <<<"$st_out"; }   # <text> → 0 when a whole output line is the text (a count, not a suffix)
st_results() { grep -cE 'mutant (caught|survived|did not apply|not run|skipped):' <<<"$st_out"; }
st_clean() { [ -z "$(ls -A "$st_tmp" 2>/dev/null)" ]; }   # the run removed its SMOKE_TMP (FR-019)
st_red() { # <name> <text> [flag…] → 0 when the run exits 1, names the text, and cleaned up
  local n="$1" t="$2"; shift 2
  st_run "$n" "$@"; [ "$st_rc" = 1 ] && st_has "$t" && st_clean
}
st_red_every() { # <name> <text> → 0 when st_red holds under the behaviour tier, --mutants and --all (an every-tier rule)
  local f
  for f in "" --mutants --all; do
    # shellcheck disable=SC2086  # an empty flag is no argument
    st_red "$1" "$2" $f || return 1
  done
}

# --- the cases: each returns 0 when the library behaves as the rule says -----------------------------------------
c_behaviour() { # suite-tiers/FR-001: no flag → behaviour printed, no block run
  st_run pass; [ "$st_rc" = 0 ] && st_has "behaviour one" && ! st_has "mutant " && st_clean
}
c_mutants() { # suite-tiers/FR-002, FR-014: --mutants → every block, behaviour ok silent but counted; the per-tier
  # summary, and the totals where caught and skipped are the green results (2 ok + 4 caught + 1 skipped)
  st_run pass --mutants
  [ "$st_rc" = 0 ] && ! st_has "behaviour one" && [ "$(grep -c 'mutant caught:' <<<"$st_out")" = 4 ] \
    && st_has "mutant skipped: platform skip [tgt/a.sh] — needs a platform feature" \
    && st_line "behaviour: 2 ok, 0 fail · mutants: 4 caught, 0 survived, 0 not applied, 0 not run, 1 skipped (registered 5 of 5 listed)" \
    && st_line "7 passed, 0 failed"
}
c_all() { # suite-tiers/FR-003, SC-008: --all → behaviour printed, the same mutant counters as --mutants
  local m a
  st_run pass --mutants; m="$(grep -o 'mutants: [^(]*' <<<"$st_out")"
  st_run pass --all; a="$(grep -o 'mutants: [^(]*' <<<"$st_out")"
  [ "$st_rc" = 0 ] && st_has "behaviour one" && [ -n "$m" ] && [ "$m" = "$a" ]
}
c_for() { # suite-tiers/FR-008: whole-path selection, ./ normalised, a substring selects nothing
  st_run pass --mutants --for tgt/b.sh
  [ "$st_rc" = 0 ] && [ "$(st_results)" = 2 ] && [ "$(grep -c 'mutant caught:.*\[tgt/b.sh\]' <<<"$st_out")" = 2 ] || return 1
  st_run pass --mutants --for ./tgt/b.sh; [ "$st_rc" = 0 ] && [ "$(st_results)" = 2 ] || return 1
  st_run pass --mutants --for b.sh tgt/b.sh.bak
  [ "$st_rc" = 0 ] && [ "$(st_results)" = 0 ] && st_has "no mutation check targets"
}
c_refuse() { # suite-tiers/FR-009: every conflicting or incomplete command line → exit 2, nothing created
  local a
  for a in "--for tgt/a.sh" "--mutants --for" "--changed --for tgt/a.sh" "--mutants --all" "--list --mutants" "--all --changed" "--bogus"; do
    # shellcheck disable=SC2086  # the flags are split on purpose
    st_run pass $a; [ "$st_rc" = 2 ] && st_has "usage:" && st_clean || return 1
  done
  st_run pass --mutants --for ""; [ "$st_rc" = 2 ] && st_has "an empty path" && st_clean || return 1
}
c_badref() { # suite-tiers/FR-011: an unresolvable --changed base → exit 2 naming it and the fix, nothing run
  st_run pass --changed no-such-ref-xyz
  [ "$st_rc" = 2 ] && st_has "no-such-ref-xyz" && st_has "git fetch origin main" && ! st_has "behaviour one" && st_clean
}
c_redfx() { # suite-tiers/FR-005, FR-006, SC-005: the blocks of a failed fixture are "not run", never caught nor survived
  st_run redfx --mutants
  [ "$st_rc" = 1 ] && [ "$(grep -c 'mutant not run:' <<<"$st_out")" = 2 ] && st_has 'fixture "fixture two" failed' \
    && ! st_has "mutant caught" && ! st_has "mutant survived" && st_has "FAIL" && st_clean \
    && st_line "0 passed, 3 failed"   # FR-006: each not-run block is a failure of the run, beside its red fixture
}
c_redsec() { # suite-tiers/FR-005, FR-006: a section with no assertion of its own is gated by an earlier red fixture
  st_run redsec --mutants
  [ "$st_rc" = 1 ] && st_has "mutant not run: behind an earlier red section" && st_has "an earlier fixture of smoke-p.sh failed" \
    && ! st_has "mutant caught" && st_clean
}
c_splitfx() { # suite-tiers/FR-005, FR-006: a section naming its fixture file is gated by a failure there, its own ok or not
  st_run splitfx --mutants
  [ "$st_rc" = 1 ] && st_has "mutant not run: split from its red fixture" && ! st_has "mutant caught" && st_clean
}
c_lateok() { # suite-tiers/FR-005 (US3 edge): a section printing its ok after its blocks is not gated by an unrelated red one
  st_run lateok --mutants
  [ "$st_rc" = 1 ] && st_has "mutant caught: behind its own green fixture" && ! st_has "mutant not run" && st_clean
}
c_nofxfile() { st_red_every nofxfile "mut_fixture_of names no file under tests/: 'smoke-none.sh'"; }   # suite-tiers/FR-005
c_badtitle() { # suite-tiers/FR-005, FR-006: a --fixture title no section has is a FAIL in every tier, and its block never runs
  st_red_every badtitle "names a fixture no head_ before it has: 'real fixture, retitled'" || return 1
  st_red badtitle "mutant not run: behind a stale title" --mutants && ! st_has "mutant caught"
}
c_verdict() { # suite-tiers/FR-014: a survivor after a skip, or judged with an empty message, reads survived
  st_red verdict "mutant survived: skip then survive" --mutants && st_has "mutant survived: an empty message"
}
c_latered() { # suite-tiers/FR-005, FR-006 (review F2): a block run before its fixture's own check went red is "not run"
  st_red latered "mutant not run: ran before its fixture went red [tgt/a.sh] — its fixture \"fixture red after its block\" went red" --mutants \
    && ! st_has "mutant caught" && st_line "0 passed, 2 failed"
}
c_opensub() { # D14 (review F3): found at the end of the run, once; found by a block in the next subshell, still counted
  st_red opensub "mutation block 'opened in a subshell, never closed' [tgt/a.sh] was still open" --mutants \
    && [ "$(grep -c 'was still open' <<<"$st_out")" = 1 ] || return 1
  st_red opensub2 "mutation block 'left open in a subshell' [tgt/a.sh] was still open at mut_begin" --mutants
}
c_dirtarget() { # suite-tiers/FR-013, FR-007 (review F1), every tier: a folder, or a path spelled another way than git's
  st_red_every dirtarget "declares the folder 'tgt'" || return 1
  st_red_every pathspell "declares './tgt/a.sh', not a repository-relative path" \
    && st_has "declares 'tgt//b.sh', not" && st_has "declares 'tgt/../tgt/c.sh', not"
}
c_flushhead() { # suite-tiers/FR-005: a block's result is settled when its section closes, not by a later same-titled one
  st_red flushhead "mutant caught: green before a same-titled red section" --mutants && ! st_has "mutant not run"
}
c_sham() { st_red sham "mutant survived: sham no-op mutant" --mutants; }          # D12, D13: a judged no-op survives
c_noapply() { st_red noapply "mutant did not apply: no apply" --mutants && st_has "mutant did not apply: legacy text"; }
c_open() { st_red open "was still open" --mutants && [ "$(grep -c 'was still open' <<<"$st_out")" = 1 ]; }   # D14, once
c_nojudge() { st_red nojudge "has no judge" && [ "$(grep -c 'has no judge' <<<"$st_out")" = 8 ]; }   # D15, D3a: 8 of 9
c_stray() { # D16, behaviour tier: either wording
  st_red stray "outside a registered mutation block (suite-tiers D16)" && [ "$(grep -c 'suite-tiers D16' <<<"$st_out")" = 2 ]
}
c_twice() { st_red twice "registered twice" --mutants; }                          # D3
c_unreached() { st_red unreached "listed but this run never registered" --mutants; }   # D3
c_unlisted() { st_red unlisted "is not listed" --mutants; }                       # D3
c_notarget() { st_red_every notarget "declares no existing target 'tgt/missing.sh'"; }   # suite-tiers/FR-013, every tier
c_helper() { st_red helper "mutant helper is called outside a registered mutation block"; }
c_helpercheck() { # D15: a helper defined nowhere, or one whose body says bad only in a message, is a FAIL
  st_red helpercheck "mut_helper 'st_nodef' is defined nowhere" && st_has "mut_helper 'st_hw' never calls bad"
}
c_nonlit() { # suite-tiers/FR-013, D3: a variable target is no literal registration — a FAIL in every tier, and --list refuses
  st_red_every nonlit "not registered literally" || return 1
  st_run nonlit --list; [ "$st_rc" = 1 ]
}
c_list() { # suite-tiers/FR-012: --list is static — one line per block, comments skipped, nothing run or created
  local t; t="$(printf '\t')"
  st_run pass --list
  [ "$st_rc" = 0 ] && [ "$(grep -c . <<<"$st_out")" = 5 ] && st_has "tgt/a.sh${t}tests/smoke-a.sh:5${t}${t}run form" \
    && st_has "tgt/c.sh${t}tests/smoke-b.sh:1${t}fixture one${t}fixture override" && ! st_has "a comment is not" \
    && ! st_has "behaviour one" && st_clean
}
st_git() { git -C "$ST/chg" -c user.name=st -c user.email=st@example.invalid -c core.hooksPath=/dev/null -c commit.gpgsign=false "$@"; }
st_edit() { sed "$2" "$ST/chg/$1" > "$ST/chg/.e" && mv "$ST/chg/.e" "$ST/chg/$1"; }   # <file> <sed>
st_changed() { # <file> <sed> <expected result count> [text] → one --changed run on a scratch branch, then reset
  st_edit "$1" "$2"; st_run chg --changed HEAD; st_git checkout -q -- .
  [ "$st_rc" = 0 ] && st_has "behaviour only" && [ "$(st_results)" = "$3" ] && { [ -z "${4:-}" ] || st_has "$4"; }
}
c_changed() { # suite-tiers/FR-010: target or changed call-site section, statically; deletion-only hunks; --fixture
  st_repo chg a b; st_git init -q && st_git add -A && st_git commit -qm init || return 1
  st_changed tests/smoke-a.sh '7s/1 = 1/2 = 2/' 4 || return 1           # a hunk inside the section of fixture one
  GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=color.ui GIT_CONFIG_VALUE_0=always \
    st_changed tests/smoke-a.sh '7s/1 = 1/2 = 2/' 4 || return 1           # the same with color.ui=always in the caller
  ! st_has "fixture override" || return 1
  st_changed tests/smoke-a.sh '13s/two/2/' 0 "no mutation check targets" || return 1   # the behaviour-only section
  st_changed tests/smoke-a.sh '4d' 4 || return 1                         # deletion-only: +3,0 hits the section of 3
  st_changed tests/smoke-a.sh '2,3s/^/ /' 4 || return 1                  # +2,2: its last line is in fixture one's section
  st_changed tests/smoke-b.sh '$a\
# one more line' 1 "fixture override" || return 1                       # another file than the executing head_
  st_changed tgt/b.sh 's/b/B/' 2 "[tgt/b.sh]"                            # by target
}
st_selects() { # <count> <--changed arguments…> → 0 when that --changed run is green with <count> mutant results
  local n="$1"; shift
  st_run chg "$@"; [ "$st_rc" = 0 ] && [ "$(st_results)" = "$n" ]
}
c_scope() { # suite-tiers/FR-010: which changes count — untracked files, since the merge-base, from origin/main by default
  c_scope_own && c_scope_sides
}
c_scope_own() { # c_scope, first half: an untracked file, then a commit since origin/main with no ref given
  st_repo chg a b; st_git init -q && st_git add tests tgt/a.sh tgt/b.sh && st_git commit -qm init || return 1
  st_git update-ref refs/remotes/origin/main HEAD; st_git branch up; st_git checkout -q -b work
  st_selects 1 --changed HEAD && st_has "fixture override" || return 1   # tgt/c.sh, untracked
  st_edit tgt/b.sh 's/b/B/'; st_git commit -qam work || return 1
  st_selects 3 --changed                                                 # no ref: the commit since origin/main counts
}
c_scope_sides() { # c_scope, second half: a change only on the other side, and a new part
  st_git checkout -q up; st_edit tgt/a.sh 's/a/A/'; st_git commit -qam up || return 1; st_git checkout -q work
  st_selects 3 --changed up && ! st_has "[tgt/a.sh]" || return 1         # a change only on the other side does not count
  st_part z > "$ST/chg/tests/smoke-z.sh"
  st_selects 2 --changed HEAD && st_has "in a new part"                  # a new part is one changed section
}
st_fakegit() { # FakeGit: $ST/fakegit/git fails when its arguments hold $ST_GIT_FAIL, and is the real git otherwise
  mkdir -p "$ST/fakegit"
  printf '#!/bin/bash\ncase " $* " in *" $ST_GIT_FAIL "*) echo "fakegit: refused" >&2; exit 128 ;; esac\nexec "%s" "$@"\n' \
    "$(command -v git)" > "$ST/fakegit/git"
  chmod +x "$ST/fakegit/git"
}
c_gitfail() { # suite-tiers/FR-011: git failing after the merge-base resolved is exit 2, never "nothing changed"
  local call
  st_repo chg a b; st_git init -q && st_git add -A && st_git commit -qm init || return 1
  st_edit tests/smoke-a.sh '7s/1 = 1/2 = 2/'; st_fakegit
  for call in --name-only ls-files -U0; do   # one failing call at a time, so each guard is proven on its own
    ST_GIT_FAIL="$call" PATH="$ST/fakegit:$PATH" st_run chg --changed HEAD
    [ "$st_rc" = 2 ] && st_has "could not list the changes" && ! st_has "behaviour one" && st_clean || return 1
  done
}
c_cnf() { # suite-tiers/FR-019: the undefined-command FAIL, the cleanup and the exit code hold in every tier
  local f
  st_red_every cnf "a test called an undefined command" || return 1
  ST_LIVE=1 st_run pass --mutants; [ "$st_rc" = 0 ] && [ -e "$st_tmp.live" ]   # tier 2 still reached
}

st_real_refuses() { # <empty TMPDIR> → 0 when the real tests/smoke.sh refuses each bad command line and creates nothing
  local d="$1" a rc out
  for a in "--mutants --all" "--for tests/smoke-tiers.sh" "--changed no-such-ref-xyz" "--bogus"; do
    rc=0
    # shellcheck disable=SC2086  # the flags are split on purpose
    out="$(TMPDIR="$d" LC_ALL=C "$BASH" "$REPO/tests/smoke.sh" $a 2>&1)" || rc=$?
    [ "$rc" = 2 ] && grep -qF 'usage:' <<<"$out" && [ -z "$(ls -A "$d")" ] || { st_rc=$rc st_out="$a: $out"; return 1; }
  done
}
c_real_entry() { # suite-tiers/FR-009, FR-011, FR-012 through the real tests/smoke.sh: refusals exit 2, --list reads the
  # real registrations; neither creates a hefesto-smoke.* folder (D18)
  local d="$ST/real.$RANDOM" rc out t; t="$(printf '\t')"; mkdir -p "$d"
  st_real_refuses "$d" || return 1
  rc=0; out="$(TMPDIR="$d" LC_ALL=C "$BASH" "$REPO/tests/smoke.sh" --list 2>&1)" || rc=$?
  st_rc=$rc st_out="--list: $(tail -c 300 <<<"$out")"
  [ "$rc" = 0 ] && grep -qF "tests/smoke-tiers.sh${t}tests/smoke.sh:" <<<"$out" && [ -z "$(ls -A "$d")" ]
}

tiers_selftest() { # the behaviour cases against the real library, each its own ok line
  ST="$SMOKE_TMP/tiers-selftest"; ST_LIB="$REPO/tests/smoke-tiers.sh"; mkdir -p "$ST"
  st_repo pass a b; st_repo redfx c; st_repo sham d; st_repo noapply e; st_repo open f; st_repo nojudge g
  st_repo stray h; st_repo twice i; st_repo unreached j; st_repo notarget k; st_repo helper l; st_repo nonlit m
  st_repo cnf a n; st_repo unlisted o; st_repo redsec p
  st_repo splitfx p q; st_repo lateok r; st_repo nofxfile s
  st_repo badtitle t; st_repo verdict u; st_repo helpercheck v; st_repo latered w; st_repo opensub x; st_repo dirtarget y
  st_repo opensub2 x2; st_repo pathspell y2; st_repo flushhead w2
  local c
  for c in "c_behaviour:the behaviour tier prints behaviour and runs no block (suite-tiers/FR-001 suite-tiers/FR-019)" \
    "c_mutants:--mutants runs every block, behaviour ok counted not printed; caught and skipped counted (suite-tiers/FR-002 suite-tiers/FR-014)" \
    "c_all:--all prints both tiers with the same mutant counters as --mutants (suite-tiers/FR-003)" \
    "c_for:--mutants --for selects by whole path, ./ normalised, a substring selects nothing (suite-tiers/FR-008 suite-tiers/FR-007)" \
    "c_refuse:conflicting or incomplete flags, and an empty --for path, exit 2 and create nothing (suite-tiers/FR-009)" \
    "c_badref:an unresolvable --changed base exits 2 naming the ref and the fix (suite-tiers/FR-011)" \
    "c_redfx:a failed fixture's blocks are reported not run, never caught or survived (suite-tiers/FR-005 suite-tiers/FR-006)" \
    "c_redsec:a section with no assertion of its own is not run after an earlier fixture of its file failed (suite-tiers/FR-005 suite-tiers/FR-006)" \
    "c_splitfx:a section that names its fixture's file is not run when a fixture there failed (suite-tiers/FR-005 suite-tiers/FR-006)" \
    "c_lateok:a section printing its ok after its blocks runs them behind an unrelated red section (suite-tiers/FR-005)" \
    "c_nofxfile:mut_fixture_of naming a file that does not exist is a FAIL in every tier (suite-tiers/FR-005)" \
    "c_badtitle:a --fixture title no section has is a FAIL in every tier, its block not run (suite-tiers/FR-005 suite-tiers/FR-006)" \
    "c_verdict:a survivor after a skip, or judged with an empty message, reads survived (suite-tiers/FR-014)" \
    "c_scope:--changed counts untracked files, new parts and commits since the merge-base, from origin/main by default (suite-tiers/FR-010)" \
    "c_gitfail:git failing to list the changes exits 2, never a run that selects nothing (suite-tiers/FR-011)" \
    "c_sham:a judged no-op mutant and a verdict raised in a subshell read survived (suite-tiers/FR-002)" \
    "c_noapply:mut_not_applied, and a helper's legacy not-applied verdict text, read not applied (suite-tiers/FR-014)" \
    "c_open:a block left open is a FAIL (suite-tiers/FR-005)" \
    "c_opensub:a block opened in a subshell that never reaches mut_end is a counted FAIL, wherever it is found (suite-tiers/FR-005)" \
    "c_latered:a block run before its fixture's own check went red is reported not run (suite-tiers/FR-005 suite-tiers/FR-006)" \
    "c_flushhead:a block's result is settled when its section closes, never by a later section of the same title (suite-tiers/FR-005)" \
    "c_dirtarget:a block declaring a folder, or a path spelled another way than git's, is a FAIL in every tier (suite-tiers/FR-013 suite-tiers/FR-007)" \
    "c_nojudge:a block with no judge, one judged only in a comment, a message, a no-op or by words in its label, is a FAIL in the behaviour tier (suite-tiers/FR-012)" \
    "c_stray:a mutant result printed outside a block is a FAIL in the behaviour tier (suite-tiers/FR-001)" \
    "c_twice:a block registered twice is a FAIL (suite-tiers/FR-012)" \
    "c_unreached:a listed block a full run never registers is a FAIL (suite-tiers/FR-012)" \
    "c_unlisted:a registration the list does not hold is a FAIL (suite-tiers/FR-012)" \
    "c_notarget:a block declaring a target that does not exist is a FAIL in every tier (suite-tiers/FR-013 suite-tiers/FR-007)" \
    "c_helper:a mutant helper called outside a block is a FAIL (suite-tiers/FR-004)" \
    "c_helpercheck:a mut_helper defined nowhere, or one saying bad only in a message, is a FAIL (suite-tiers/FR-012)" \
    "c_nonlit:a non-literal registration is a FAIL and --list refuses it (suite-tiers/FR-013 suite-tiers/FR-012)" \
    "c_list:--list prints target, call site, fixture, label per block, skips comments, runs nothing (suite-tiers/FR-012)" \
    "c_changed:--changed selects by target and by changed call-site section, deletion-only hunks and --fixture included, under a caller's color.ui=always too (suite-tiers/FR-010)" \
    "c_cnf:the undefined-command FAIL, the cleanup and tier 2 hold under every tier (suite-tiers/FR-019)" \
    "c_real_entry:the real tests/smoke.sh refuses with exit 2 and lists its registrations, creating no temp folder (suite-tiers/FR-009 suite-tiers/FR-011 suite-tiers/FR-012)"; do
    if "${c%%:*}"; then ok "tier self-test: ${c#*:}"; else bad "tier self-test: ${c#*:} — ${c%%:*} failed (rc=$st_rc): $(tail -c 300 <<<"$st_out")"; fi
  done
}
tiers_selftest_mut() { # <sed> <case> → the case run against a mutated copy of the library must fail
  sed "$1" "$REPO/tests/smoke-tiers.sh" > "$ST/lib.mut"
  if cmp -s "$ST/lib.mut" "$REPO/tests/smoke-tiers.sh"; then mut_not_applied "sed matched nothing: $1"; return 0; fi
  ST_LIB="$ST/lib.mut" "$2" && bad "the case $2 still passed against the mutated library: $1"
  ST_LIB="$REPO/tests/smoke-tiers.sh"; return 0
}
tiers_wired_mut() { # <sed> → a mutated copy of tests/smoke.sh must fail tiers_wired
  sed "$1" "$REPO/tests/smoke.sh" > "$ST/smoke.mut"
  if cmp -s "$ST/smoke.mut" "$REPO/tests/smoke.sh"; then mut_not_applied "sed matched nothing: $1"; return 0; fi
  tiers_wired "$ST/smoke.mut" && bad "tiers_wired still passed with the wiring broken: $1"
  return 0
}
tiers_ci_mut() { # <sed> → a mutated copy of the CI workflow must fail tiers_ci_check
  sed "$1" "$REPO/.github/workflows/smoke.yml" > "$ST/smoke.yml.mut"
  if cmp -s "$ST/smoke.yml.mut" "$REPO/.github/workflows/smoke.yml"; then mut_not_applied "sed matched nothing: $1"; return 0; fi
  tiers_ci_check "$ST/smoke.yml.mut" && bad "tiers_ci_check still passed with the CI shape broken: $1"
  return 0
}
mut_helper tiers_selftest_mut tiers_wired_mut tiers_ci_mut
