# shellcheck shell=bash
# shellcheck disable=SC2016  # sed programs and jq programs are single-quoted on purpose
#
# merge-commit-delta-gates (HEF-68) smoke checks, part 22: the commit hook's two delta gates (complexity, file length)
# in a merge commit. HEAD is the branch there, so a file only the base changed was judged against the branch's old
# copy and the base's own debt blocked the merge ("0 → 3 functions over the limits", "543 lines of code … it had 457").
# Covers FR-001..FR-005, FR-007, FR-008: a file identical to a MERGE_HEAD copy is skipped, any other is compared with
# the worse parent, nothing changes outside a merge — on REAL conflicted merges (a stub lizard counts
# LIZARD_VIOLATION markers, fl_gen writes lines of code), plus the `git -C` and linked-worktree edges and fourteen mutants.
#
# SOURCED by tests/smoke.sh after part 21r3, never run on its own. Uses fl_gen from the "File length delta gate"
# block and QBC. Every fixture asserts its own size and that MERGE_HEAD exists, so a fixture that builds the wrong
# thing fails loudly instead of letting a case pass vacuously.

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] || [ -z "${QBC:-}" ] || ! declare -F ok bad head_ fl_gen >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-merge-gates.sh: source it from tests/smoke.sh (needs REPO, SMOKE_HOME as HOME, QBC, ok, bad, head_, fl_gen)"
  else echo "tests/smoke-merge-gates.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

head_ "Delta gates in a merge commit (HEF-68 merge-commit-delta-gates)"
# merge-commit-delta-gates/FR-007 — the fixture helpers
mg_t="$(cd "$(mktemp -d)" && pwd -P)"; mg_b="$mg_t/bin"; mg_elsewhere="$mg_t/elsewhere"; mg_fail=0; mg_caught=0
mkdir -p "$mg_b" "$mg_elsewhere"
# the stub lizard of the "Complexity delta gate" block: one warning per LIZARD_VIOLATION marker
printf '#!/bin/bash\nf="${@: -1}"; n=$(grep -c LIZARD_VIOLATION "$f" 2>/dev/null || true); i=0; while [ "$i" -lt "${n:-0}" ]; do i=$((i+1)); echo "$f:$i: warning: fn$i has 60 NLOC, 12 CCN"; done; exit 0\n' > "$mg_b/lizard"
chmod +x "$mg_b/lizard"
mg_cmd='git commit -m "feat: m"'
mg_g() { git -c user.email=s@t -c user.name=s "$@"; }
mg_commit() { mg_g commit -q -m "$1"; }
mg_marks() { # $1 file, $2 lines of code in all, $3 markers among them, $4 marker tag — fl_gen writes "$1" itself, so the markers are appended after it
  local i=0; fl_gen "$1" $(($2 - $3)); while [ "$i" -lt "$3" ]; do i=$((i + 1)); echo "$4$i = $i  # LIZARD_VIOLATION" >> "$1"; done
}
mg_expect_lines() { # $1 file, $2 lines of code — counted like the hook's code_lines: neither blank nor a # comment
  local n; n="$(grep -cvE '^[[:space:]]*($|#)' "$1" 2>/dev/null || true)"
  [ "${n:-0}" = "$2" ] && return 0
  bad "fixture: $1 holds ${n:-0} lines of code, want $2 (a wrong fixture must not pass quietly)"; mg_fail=1; return 1
}
mg_expect_merge() { # $1 dir — the merge must have stopped on the conflict with MERGE_HEAD written
  ( cd "$1" && [ -f "$(git rev-parse --git-path MERGE_HEAD)" ] ) && return 0
  bad "fixture: the merge in $1 must stop on the conflict with MERGE_HEAD written"; mg_fail=1; return 1
}
mg_run() { # $1 cwd, $2 hook copy (default the hook), $3 command (default a plain commit)
  rc=0; mg_o="$(jq -nc --arg d "$1" --arg c "${3:-$mg_cmd}" '{tool_input:{command:$c},cwd:$d}' \
    | PATH="$mg_b:/usr/bin:/bin" bash "${2:-$QBC}" 2>&1)" || rc=$?
}
mg_run_c() { mg_run "$mg_elsewhere" "${2:-$QBC}" "git -C $1 commit -m \"feat: m\""; }   # T2: -C, the cwd an unrelated dir

# merge-commit-delta-gates/FR-007 — main has big.py (3 markers, 543 lines of code); feat never touched it (0, 457);
# both edit c.txt → a real conflicted `git merge main` on feat, c.txt resolved and staged. Branch `side` (from main:
# big.py 4 markers, 560 lines) is committed BEFORE the merge starts, for T4: git refuses to switch branches mid-merge.
mg_repo() { # $1 dir, $2 "wt" to run the merge in a linked worktree, "link" for main to also add link.py → big.py; sets mg_dir
  local r="$1/r"; mg_dir="$r"; [ "${2:-}" = wt ] && mg_dir="$1/w"
  mkdir -p "$r"
  ( cd "$r" && git init -q . && git checkout -q -b main && fl_gen big.py 457 && printf 'c\n' > c.txt && git add . && mg_commit base \
    && git checkout -q -b feat && printf 'feat\n' > c.txt && git add c.txt && mg_commit feat-c \
    && git checkout -q main && mg_marks big.py 543 3 v && printf 'main\n' > c.txt && { [ "${2:-}" != link ] || ln -s big.py link.py; } \
    && git add . && mg_commit base-grew \
    && git checkout -q -b side && mg_marks big.py 560 4 s && git add big.py && mg_commit side \
    && git checkout -q feat ) >/dev/null 2>&1
  if [ "${2:-}" = wt ]; then git -C "$r" checkout -q main >/dev/null 2>&1; git -C "$r" worktree add -q "$mg_dir" feat >/dev/null 2>&1; fi
  ( cd "$mg_dir" && { mg_g merge -q main || true; } && printf 'resolved\n' > c.txt && git add c.txt ) >/dev/null 2>&1
  mg_expect_lines "$mg_dir/big.py" 543; mg_expect_merge "$mg_dir"
}
# merge-commit-delta-gates/FR-007 — both parents changed x.py (and c.txt, so the merge always stops); the resolution
# is written with its own marker tag, so its staged blob differs from every parent's and the identity rule cannot
# skip it (the trap tests/smoke.sh's "Complexity delta gate" records: identical content runs no gate)
mg_xrepo() { # $1 dir, then lines/markers for HEAD (feat), MERGE_HEAD (main) and the resolution; sets mg_dir
  mg_dir="$1"; mkdir -p "$1"
  ( cd "$1" && git init -q . && git checkout -q -b main && printf 'base = 0\n' > x.py && printf 'c\n' > c.txt && git add . && mg_commit base \
    && git checkout -q -b feat && mg_marks x.py "$2" "$3" h && printf 'feat\n' > c.txt && git add . && mg_commit feat \
    && git checkout -q main && mg_marks x.py "$4" "$5" m && printf 'main\n' > c.txt && git add . && mg_commit main \
    && git checkout -q feat && { mg_g merge -q main || true; } \
    && mg_marks x.py "$6" "$7" r && printf 'resolved\n' > c.txt && git add x.py c.txt ) >/dev/null 2>&1
  mg_expect_lines "$1/x.py" "$6"; mg_expect_merge "$1" || return 0
  local i; i="$(git -C "$1" rev-parse -q --verify :x.py 2>/dev/null || true)"
  if [ -z "$i" ] || [ "$i" = "$(git -C "$1" rev-parse -q --verify HEAD:x.py 2>/dev/null || true)" ] \
      || [ "$i" = "$(git -C "$1" rev-parse -q --verify MERGE_HEAD:x.py 2>/dev/null || true)" ]; then
    bad "fixture: the staged x.py in $1 must differ from HEAD's and MERGE_HEAD's copies"; mg_fail=1
  fi
}
# merge-commit-delta-gates/FR-007 — as mg_xrepo, but the resolution of x.py is left in the working tree, never
# `git add`ed: x.py stays unmerged in the index, the file `commit -a` records and STAGED does not list (review F4)
mg_urepo() { # $1 dir, then lines/markers for HEAD, MERGE_HEAD and the unstaged resolution; sets mg_dir
  mg_dir="$1"; mkdir -p "$1"
  ( cd "$1" && git init -q . && git checkout -q -b main && printf 'base = 0\n' > x.py && printf 'c\n' > c.txt && git add . && mg_commit base \
    && git checkout -q -b feat && mg_marks x.py "$2" "$3" h && printf 'feat\n' > c.txt && git add . && mg_commit feat \
    && git checkout -q main && mg_marks x.py "$4" "$5" m && printf 'main\n' > c.txt && git add . && mg_commit main \
    && git checkout -q feat && { mg_g merge -q main || true; } \
    && mg_marks x.py "$6" "$7" r && printf 'resolved\n' > c.txt && git add c.txt ) >/dev/null 2>&1
  mg_expect_lines "$1/x.py" "$6"; mg_expect_merge "$1" || return 0
  [ -n "$(git -C "$1" ls-files -u -- x.py 2>/dev/null)" ] || { bad "fixture: x.py in $1 must still be unmerged in the index"; mg_fail=1; }
}
mg_check() { # $1 what must hold, then the case function — run against the real hook
  local w="$1"; shift
  "$@" "$QBC" || { bad "$w (rc=$rc: ${mg_o:0:400})"; mg_fail=1; }
}

# --- the fixtures ---
mg_repo "$mg_t/t1"; mg_r1="$mg_dir"
mg_repo "$mg_t/t3" wt; mg_r3="$mg_dir"
mg_repo "$mg_t/t4"; mg_r4="$mg_dir"
( cd "$mg_r4" && git checkout side -- big.py && git rev-parse side >> "$(git rev-parse --git-path MERGE_HEAD)" ) >/dev/null 2>&1
[ "$(grep -c . "$(cd "$mg_r4" && git rev-parse --absolute-git-dir)/MERGE_HEAD" 2>/dev/null || true)" = 2 ] \
  || { bad "fixture: T4's MERGE_HEAD must list two commits (main, then side)"; mg_fail=1; }
mg_repo "$mg_t/t13"; mg_r13="$mg_dir"
# T13: the index still holds main's big.py (the merged-in copy) but the working tree grew it — what `commit -a` records
( cd "$mg_r13" && mg_marks big.py 560 4 w ) >/dev/null 2>&1
[ "$(git -C "$mg_r13" rev-parse -q --verify :big.py 2>/dev/null || true)" = "$(git -C "$mg_r13" rev-parse -q --verify MERGE_HEAD:big.py 2>/dev/null || true)" ] \
  && mg_expect_lines "$mg_r13/big.py" 560 || { bad "fixture: T13's index must hold MERGE_HEAD's big.py while the working tree holds 560 lines"; mg_fail=1; }
# T15: main also adds link.py, a symlink to big.py — a base-only symlink, whose blob is its target string
mg_repo "$mg_t/t15" link; mg_r15="$mg_dir"
[ -L "$mg_r15/link.py" ] && [ "$(git -C "$mg_r15" rev-parse -q --verify :link.py 2>/dev/null || true)" = "$(git -C "$mg_r15" rev-parse -q --verify MERGE_HEAD:link.py 2>/dev/null || true)" ] \
  || { bad "fixture: T15's link.py must be a symlink staged as MERGE_HEAD's copy"; mg_fail=1; }
mg_xrepo "$mg_t/t7" 3 1 3 1 3 2; mg_r7="$mg_dir"
mg_xrepo "$mg_t/t8" 480 0 490 0 501 0; mg_r8="$mg_dir"
mg_xrepo "$mg_t/t9" 480 1 490 1 490 1; mg_r9="$mg_dir"
mg_xrepo "$mg_t/t10" 3 0 3 2 3 2; mg_r10="$mg_dir"
mg_xrepo "$mg_t/t11" 3 2 3 0 3 2; mg_r11="$mg_dir"
mg_urepo "$mg_t/t19" 3 1 3 1 3 2; mg_r19="$mg_dir"
# T21: own.py on the base of both branches, never changed by either; mid-merge its working tree gains an over-limit
# function without `git add`, so the index (and STAGED) still hold HEAD's copy
mg_r21="$mg_t/t21"; mkdir -p "$mg_r21"
( cd "$mg_r21" && git init -q . && git checkout -q -b main && printf 'own = 0\n' > own.py && printf 'c\n' > c.txt && git add . && mg_commit base \
  && git checkout -q -b feat && printf 'feat\n' > c.txt && git add c.txt && mg_commit feat \
  && git checkout -q main && printf 'main\n' > c.txt && git add c.txt && mg_commit main \
  && git checkout -q feat && { mg_g merge -q main || true; } && printf 'resolved\n' > c.txt && git add c.txt \
  && mg_marks own.py 3 1 o ) >/dev/null 2>&1
mg_expect_merge "$mg_r21"
{ [ -n "$(git -C "$mg_r21" diff --name-only -- own.py 2>/dev/null)" ] && [ -z "$(git -C "$mg_r21" diff --cached --name-only -- own.py 2>/dev/null)" ]; } \
  || { bad "fixture: T21's own.py must be changed in the working tree only"; mg_fail=1; }

# --- the cases: each takes the hook to run and succeeds when the case holds ---
# merge-commit-delta-gates/FR-002 — T1 (and T12): the base's own file passes, with no error and no advisory naming it
mg_c1() { mg_run "$mg_r1" "$1"; [ "$rc" = 0 ] && ! grep -qE 'got worse|now has|big\.py' <<<"$mg_o"; }
# merge-commit-delta-gates/FR-001 — T2: `git -C <dir> commit` from an unrelated cwd; T3: in a linked worktree
mg_c2() { mg_run_c "$mg_r1" "$1"; [ "$rc" = 0 ] && ! grep -qF 'big.py' <<<"$mg_o"; }
mg_c3() { mg_run "$mg_r3" "$1"; [ "$rc" = 0 ] && ! grep -qF 'big.py' <<<"$mg_o"; }
# merge-commit-delta-gates/FR-001 — T4: an octopus-style MERGE_HEAD, big.py identical to its SECOND commit's copy
mg_c4() { mg_run "$mg_r4" "$1"; [ "$rc" = 0 ] && ! grep -qF 'big.py' <<<"$mg_o"; }
# merge-commit-delta-gates/FR-003 merge-commit-delta-gates/FR-004 — T7–T11: a file both parents changed, judged on the worse parent
mg_c7() { mg_run "$mg_r7" "$1"; [ "$rc" = 2 ] && grep -qF 'x.py (1 → 2 functions over the limits' <<<"$mg_o"; }
mg_c8() { mg_run "$mg_r8" "$1"; [ "$rc" = 2 ] && grep -qF 'x.py now has 501 lines of code (limit 500, rules/code-quality.md; it had 490)' <<<"$mg_o"; }
mg_c9() { mg_run "$mg_r9" "$1"; [ "$rc" = 0 ]; }
mg_c10() { mg_run "$mg_r10" "$1"; [ "$rc" = 0 ]; }
mg_c11() { mg_run "$mg_r11" "$1"; [ "$rc" = 0 ]; }
# merge-commit-delta-gates/FR-002 — T13: `git commit -a` in a merge with the merged-in copy staged and a grown working
# tree is judged, not skipped: the identity rule holds only when the working tree is that same copy (code review F1)
mg_c13() { mg_run "$mg_r13" "$1" 'git commit -a -m "feat: m"'; [ "$rc" = 2 ] && grep -qF 'big.py (3 → 4 functions over the limits' <<<"$mg_o"; }
# merge-commit-delta-gates/FR-002 — T14: the same tree, a plain `git commit` (no -a): it records the staged copy, the
# base's own, so it passes whatever the unstaged working tree holds (spec D3, plan.md; code review F5)
mg_c14() { mg_run "$mg_r13" "$1"; [ "$rc" = 0 ] && ! grep -qE 'got worse|now has|big\.py' <<<"$mg_o"; }
# merge-commit-delta-gates/FR-002 — T15: `commit -a` with a base-only symlink: its working-tree blob is the link's
# target string, not big.py's 543 lines, so it is the merged-in copy and passes (code review F3)
mg_c15() { mg_run "$mg_r15" "$1" 'git commit -am "feat: m"'; [ "$rc" = 0 ] && ! grep -qE 'got worse|now has|link\.py|big\.py' <<<"$mg_o"; }
# merge-commit-delta-gates/FR-002 — T16: the -a the shell passes is what counts — a quoted "-a", and git's own
# abbreviation --inc naming big.py, each record the grown working tree and are judged (code review round 2, F1)
mg_c16() { mg_run "$mg_r13" "$1" 'git commit "-a" -m "feat: m"'; [ "$rc" = 2 ] && grep -qF 'big.py (3 → 4 functions over the limits' <<<"$mg_o" \
  && mg_run "$mg_r13" "$1" 'git commit --inc -m "feat: m" big.py' && [ "$rc" = 2 ] && grep -qF 'big.py (3 → 4 functions over the limits' <<<"$mg_o" \
  && mg_run "$mg_r13" "$1" 'git commit --all -m "feat: m"' && [ "$rc" = 2 ] && grep -qF 'big.py (3 → 4 functions over the limits' <<<"$mg_o"; }
# merge-commit-delta-gates/FR-002 — T17: an -a after a multi-line message, inline and as the repo's heredoc style with
# an odd quote in its body, is still read (code review round 2, F2)
mg_c17() { mg_run "$mg_r13" "$1" $'git commit -m "feat: m\n\nbody" -a'; [ "$rc" = 2 ] && grep -qF 'big.py (3 → 4 functions over the limits' <<<"$mg_o" \
  && mg_run "$mg_r13" "$1" $'git commit -m "$(cat <<\'EOF\'\nfeat: m\n\nit\'s a "quote\nEOF\n)" -a' && [ "$rc" = 2 ] && grep -qF 'big.py (3 → 4 functions over the limits' <<<"$mg_o"; }
# merge-commit-delta-gates/FR-002 — T18: `commit -i c.txt` records c.txt's working tree only; big.py's commit copy is
# the staged base's own, so it passes whatever its working tree holds (code review round 2, F3)
mg_c18() { mg_run "$mg_r13" "$1" 'git commit -i -m "feat: m" c.txt'; [ "$rc" = 0 ] && ! grep -qE 'got worse|now has|big\.py' <<<"$mg_o"; }
# merge-commit-delta-gates/FR-003 — T19: `commit -a` with x.py still unmerged records its working tree (2 functions
# where each parent had 1), so it is judged and blocked (code review round 2, F4)
mg_c19() { mg_run "$mg_r19" "$1" 'git commit -a -m "feat: m"'; [ "$rc" = 2 ] && grep -qF 'x.py (1 → 2 functions over the limits' <<<"$mg_o"; }
# merge-commit-delta-gates/FR-002 — T20: what the split cannot read for certain counts as -a (code review round 3):
# &>file before -a, an ANSI-C $'…' message, a here-document whose delimiter holds a dash and whose body an apostrophe,
# a process substitution, and an -i pathspec that is an expansion — each blocked 3 → 4
mg_c20() { local c
  for c in 'git commit -m "feat: m" &>/dev/null -a' $'git commit -m $\'feat: it\\\'s\' -a' \
      $'git commit -m "$(cat <<\'END-MSG\'\nfeat: m\n\nit\'s done\nEND-MSG\n)" -a' 'git commit -F <(echo feat: m) -a' \
      'git commit -i -m "feat: m" c.txt "$(echo big.py)"'; do
    mg_run "$mg_r13" "$1" "$c"; { [ "$rc" = 2 ] && grep -qF 'big.py (3 → 4 functions over the limits' <<<"$mg_o"; } || return 1
  done; }
# merge-commit-delta-gates/FR-003 — T21: `commit -a` records own.py, a tracked file changed only in the working tree
# (index = HEAD, so not staged), and it is judged 0 → 1; a plain commit of the same tree records the index and passes
mg_c21() { mg_run "$mg_r21" "$1" 'git commit -a -m "feat: m"'; [ "$rc" = 2 ] && grep -qF 'own.py (0 → 1 functions over the limits' <<<"$mg_o" \
  && mg_run "$mg_r21" "$1" && [ "$rc" = 0 ] && ! grep -qF 'own.py' <<<"$mg_o"; }

mg_check "T1: a merge commit passes the base's over-limit file (3 markers, 543 lines) with no error and no advisory" mg_c1
mg_check "T2: the same merge passes when committed with git -C <dir> from an unrelated folder" mg_c2
mg_check "T3: the same merge passes in a linked worktree" mg_c3
mg_check "T4: a file identical to the second commit of an octopus MERGE_HEAD passes" mg_c4
mg_check "T7: a resolution with 2 over-limit functions where each parent had 1 is blocked (1 → 2)" mg_c7
mg_check "T8: a resolution of 501 lines where the parents had 480 and 490 is blocked, naming 490" mg_c8
mg_check "T9: a resolution equal to the worse parent (1 function, 490 lines) passes" mg_c9
mg_check "T10: HEAD 0 / MERGE_HEAD 2 functions, resolution 2 — passes" mg_c10
mg_check "T11: HEAD 2 / MERGE_HEAD 0 functions, resolution 2 — passes" mg_c11
mg_check "T13: git commit -a in a merge, merged-in copy staged but the working tree grown 3 → 4 — blocked" mg_c13
mg_check "T14: a plain git commit of the same tree records the merged-in copy — passes" mg_c14
mg_check "T15: git commit -am with a base-only symlink (link.py → big.py) — passes" mg_c15
mg_check "T16: a quoted \"-a\" and the abbreviation --inc <big.py> are read as options — blocked 3 → 4" mg_c16
mg_check "T17: an -a after a multi-line message (inline, and a heredoc with an odd quote) is read — blocked 3 → 4" mg_c17
mg_check "T18: commit -i c.txt records big.py's staged base copy — passes" mg_c18
mg_check "T19: commit -a with x.py still unmerged is judged on the worse parent — blocked 1 → 2" mg_c19
mg_check "T20: &>file -a, \$'…' -a, a dashed here-document delimiter, <( ) and an expanded -i path each count as -a — blocked" mg_c20
mg_check "T21: commit -a judges a file changed only in the working tree (0 → 1); a plain commit passes" mg_c21

# --- the mutants: each on its own copy beside the hook's sourced helpers, each proven applied, each must go red ---
# merge-commit-delta-gates/FR-008
# merge-commit-delta-gates/FR-006 — M1–M3 each edit the ONE DG_PARENTS line, and M1 deletes the one identity call in
# each gate: the parent list and the identity check are stated once, for both gates; the hook's bash 3.2 portability
# and its lint are checked by the suite's own macOS guard and shellcheck blocks
mg_md="$mg_t/mut"; mkdir -p "$mg_md"
for mg_h in speckit-helper.sh lane-lib.sh host-limits.sh; do ln -s "$REPO/hooks/$mg_h" "$mg_md/$mg_h"; done
mg_mut() { # $1 name, $2 input, $3 output, $4 sed program, $5 case function that must go red
  sed "$4" "$2" > "$3"
  if cmp -s "$2" "$3"; then bad "mutant $1 did not apply"; mg_fail=1; return 1; fi
  if "$5" "$3"; then bad "mutant survived: $1 — $5 still passed (rc=$rc)"; mg_fail=1; return 1; fi
  mg_caught=$((mg_caught + 1))
}
# M1 (spec D9): the identity rule off AND the maximum at HEAD only — two staged copies, each checked against its input
sed '/dg_from_merge "\$f" && continue/d' "$QBC" > "$mg_md/m1a.sh"
if cmp -s "$QBC" "$mg_md/m1a.sh"; then bad "mutant M1 (identity off) did not apply"; mg_fail=1
else mg_mut "M1 (identity off, parents HEAD only)" "$mg_md/m1a.sh" "$mg_md/m1.sh" 's/^DG_PARENTS="HEAD \$DG_MERGE"$/DG_PARENTS="HEAD"/' mg_c1; fi
mg_mut "M2 (parents HEAD only)" "$QBC" "$mg_md/m2.sh" 's/^DG_PARENTS="HEAD \$DG_MERGE"$/DG_PARENTS="HEAD"/' mg_c10
# T12 (spec D9), the other half: with the parents at HEAD only and the identity rule INTACT, the base's file still
# passes — only the identity rule can pass it there, so a dg_from_merge that never matches turns this red
if [ ! -f "$mg_md/m2.sh" ] || ! mg_c1 "$mg_md/m2.sh"; then
  bad "T12: with the parents at HEAD only and the identity rule intact, the base's own big.py must still pass (rc=$rc: ${mg_o:0:400})"; mg_fail=1
fi
mg_mut "M3 (parents MERGE_HEAD only)" "$QBC" "$mg_md/m3.sh" 's/^DG_PARENTS="HEAD \$DG_MERGE"$/DG_PARENTS="$DG_MERGE"/' mg_c11
mg_mut "M4 (merge detection off)" "$QBC" "$mg_md/m4.sh" 's/^if \[ -n "\$dg_mh" \] && \[ -f "\$dg_mh" \]; then/if false; then/' mg_c1
mg_mut "M5 (first MERGE_HEAD line only)" "$QBC" "$mg_md/m5.sh" 's/grep -E "\$DG_HEX" "\$dg_mh"/head -n 1 "$dg_mh" | grep -E "$DG_HEX"/' mg_c4
mg_mut "M6 (identity on the index alone, working tree ignored)" "$QBC" "$mg_md/m6.sh" '/^  ! dg_records_wt "\$1" || \[ "\$(dg_wt_blob/d' mg_c13
mg_mut "M7 (working tree compared on every commit)" "$QBC" "$mg_md/m7.sh" 's/^    \*) return 1 ;;$/    *) return 0 ;;/' mg_c14
mg_mut "M9 (a split it cannot read is trusted)" "$QBC" "$mg_md/m9.sh" 's/^  \[ -z "\$DG_LOST" \] || { DG_WT=all; return 0; }$/  :/' mg_c20
mg_mut "M10 (-i records every file)" "$QBC" "$mg_md/m10.sh" 's/^    list) grep -qxF -- "\$1" <<<"\$DG_WT_LIST" ;;$/    list) return 0 ;;/' mg_c18
mg_mut "M11 (unmerged files not measured)" "$QBC" "$mg_md/m11.sh" 's/^if \[ -n "\$DG_MERGE" \] && \[ -n "\$DG_WT" \]; then$/if false; then/' mg_c19
mg_mut "M13 (--all not read)" "$QBC" "$mg_md/m13.sh" '/^  case "--all" in "\$1"\*) DG_WT=all ;; esac$/d' mg_c16
mg_mut "M14 (working-tree-only files not measured)" "$QBC" "$mg_md/m14.sh" 's/{ git -C "\$CWD" diff --name-only 2>\/dev\/null; /{ /' mg_c21
mg_mut "M12 (quotes kept on the words)" "$QBC" "$mg_md/m12.sh" "s/^    '\"') DG_STACK=d; DGH=1 ;;\$/    '\"') DGW+='\"'; DG_STACK=d; DGH=1 ;;/" mg_c16
mg_mut "M8 (symlink read through)" "$QBC" "$mg_md/m8.sh" 's/^  if \[ -L "\$CWD\/\$1" \]; then/  if false; then/' mg_c15

# --- US2: after the merge is committed, the branch's own growth is judged exactly as before ---
# merge-commit-delta-gates/FR-004 merge-commit-delta-gates/FR-005 — T5 complexity blocks 3 → 4; T6 the length gate
# advises 543 → 560: outside a merge the parent list is HEAD alone, and the existing "Complexity delta gate" and "File
# length delta gate" blocks of tests/smoke.sh run unmodified against the changed hook
( cd "$mg_r1" && mg_g commit -q --no-edit ) >/dev/null 2>&1
( cd "$mg_r1" && [ ! -f "$(git rev-parse --git-path MERGE_HEAD)" ] && [ "$(git rev-list --parents -n 1 HEAD | wc -w)" -eq 3 ] ) \
  || { bad "fixture: T1's merge must be committed (two parents, no MERGE_HEAD left)"; mg_fail=1; }
( cd "$mg_r1" && mg_marks big.py 543 4 w && git add big.py ) >/dev/null 2>&1
mg_run "$mg_r1"
{ [ "$rc" = 2 ] && grep -qF 'big.py (3 → 4 functions over the limits' <<<"$mg_o"; } \
  || { bad "T5: after the merge, one more over-limit function in big.py must block 3 → 4 (rc=$rc: ${mg_o:0:400})"; mg_fail=1; }
( cd "$mg_r1" && mg_marks big.py 560 3 v && git add big.py ) >/dev/null 2>&1
mg_run "$mg_r1"
{ [ "$rc" = 0 ] && grep -qF 'big.py is over the 500-line code limit and grew (543 → 560)' <<<"$mg_o"; } \
  || { bad "T6: after the merge, big.py growing 543 → 560 must pass with the advisory (rc=$rc: ${mg_o:0:400})"; mg_fail=1; }

# merge-commit-delta-gates/FR-009 — the rule file's delta-gate paragraph, the hook's two gate comments and CHANGELOG
# [Unreleased] state the merge rule (worse parent; a file identical to its merged-in copy is skipped)
mg_doc="$(sed -n '/^## \[Unreleased\]/,/^## \[[0-9]/p' "$REPO/CHANGELOG.md")"
[ "$(grep -c 'In a merge commit' "$QBC")" -ge 2 ] && grep -q 'HEF-68' <<<"$mg_doc" && grep -q 'MERGE_HEAD' <<<"$mg_doc" \
  || { bad "FR-009: both gate comments in the hook ('In a merge commit') and CHANGELOG [Unreleased] (HEF-68, MERGE_HEAD) must state the merge rule"; mg_fail=1; }
{ grep -qiF 'merge commit' "$REPO/.claude/rules/code-quality.md" && grep -qF 'worse' "$REPO/.claude/rules/code-quality.md" \
    && grep -qF 'merged-in' "$REPO/.claude/rules/code-quality.md"; } \
  || { bad "FR-009: .claude/rules/code-quality.md's delta-gate paragraph must state the merge rule (a merge commit, the worse parent, a file identical to its merged-in copy skipped)"; mg_fail=1; }

rm -rf -- "${mg_t:?}"
[ "$mg_fail" -eq 0 ] && [ "$mg_caught" -eq 14 ] && ok "merge commit delta gates: the base's own file passes (T1, git -C T2, linked worktree T3, octopus T4); the branch's growth is still judged (T5 3 → 4 blocks, T6 543 → 560 advises); a resolution is judged on the worse parent (T7–T11); identity proven with parents at HEAD (T12); commit -a with a grown working tree is judged (T13), a plain commit of the staged base copy is not (T14); a base-only symlink passes commit -a (T15); options read as the shell splits them (quoted -a, --inc T16; -a after a multi-line message T17); -i judges only its paths (T18); an unmerged file under commit -a is judged (T19); what the split cannot read counts as -a (T20); a working-tree-only file under commit -a is judged (T21); 14 mutants caught"
[ "$mg_fail" -eq 0 ] && [ "$mg_caught" -ne 14 ] && bad "merge commit delta gates: $mg_caught of 14 mutants caught"
