# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs, sed expressions and recipes are single-quoted on purpose
#
# exhaustive-review smoke checks, part 19s — the execution channel's dedicated security file: hooks/review-repro.sh
# (FR-006) run against a real linked worktree with recipes that mutate git, write, delete and rewrite; and the
# lane-guard.sh exception for the round's two heredoc helpers (FR-022) with its near misses.
#
# SOURCED by tests/smoke.sh after part 19, never run on its own. The suite runs unsandboxed, so the sandbox the helper
# probes for is faked the way it reads it: HOME points at a temp home whose .cache/hefesto is read-only (chmod 555) —
# hef_cache is $HOME/.cache/hefesto (lane-lib.sh). A writable one is the "not sandboxed" case. Every guard has a mutant.

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] || ! declare -F ok bad head_ >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-code-review-security.sh: source it from tests/smoke.sh (needs REPO, SMOKE_HOME as HOME, ok, bad, head_)"
  else echo "tests/smoke-code-review-security.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

# --- review-repro.sh (FR-006) ---------------------------------------------------------------------------------------------
head_ "review-repro.sh: a recipe runs on a scratch copy with its own repository; the worktree is guarded; refused outside the sandbox (exhaustive-review FR-006)"
x_fail=0
rs_t="$(cd "$(mktemp -d)" && pwd -P)"
rs_git() { git -c user.email=t@t -c user.name=t "$@"; }
rs_main="$rs_t/main"; rs_wt="$rs_t/wt"
mkdir -p "$rs_main" && (cd "$rs_main" && git init -q -b main . && printf 'aaaa\n' >a.txt && printf 'build/\n' >.gitignore \
  && git add -A && rs_git commit -q -m init && rs_git worktree add -q -b feature/rs "$rs_wt") >/dev/null 2>&1
mkdir -p "$rs_t/home-sbx/.cache/hefesto" "$rs_t/home-open/.cache/hefesto" "$rs_t/home-none" "$rs_t/tmp"
chmod 555 "$rs_t/home-sbx/.cache/hefesto"
# RS_RECIPE=<recipe> rs_run <home | x for the sandboxed one> [extra env…] → stdout $rs_t/out, stderr $rs_t/err, exit
# $rs_t/rc; run from the linked worktree
rs_run() {
  local rc=0 home="$1"; shift; [ "$home" = x ] && home="$rs_t/home-sbx"
  if [ -n "${RS_ARG:-}" ]; then   # amendment A3: the recipe as one argument, stdin empty
    (cd "$rs_wt" && env HOME="$home" TMPDIR="$rs_t/tmp" "$@" bash "${RS_HOOKS:-$REPO/hooks}/review-repro.sh" "$RS_RECIPE" ${RS_ARG2:+"$RS_ARG2"} </dev/null) >"$rs_t/out" 2>"$rs_t/err" || rc=$?
  else
    (cd "$rs_wt" && printf '%s\n' "$RS_RECIPE" | env HOME="$home" TMPDIR="$rs_t/tmp" "$@" bash "${RS_HOOKS:-$REPO/hooks}/review-repro.sh") >"$rs_t/out" 2>"$rs_t/err" || rc=$?
  fi
  echo "$rc" >"$rs_t/rc"
}
rs_no() { bad "$1 — rc $(cat "$rs_t/rc"), out: $(head -c 300 "$rs_t/out" | tr '\n' '|'), err: $(head -c 300 "$rs_t/err" | tr '\n' '|')"; x_fail=1; }
rs_left() { [ -z "$(find "$rs_t/tmp" -maxdepth 1 -name 'hef-repro.*' 2>/dev/null)" ] || rs_no "$1: a hef-repro.* scratch copy was left in TMPDIR"; }
rs_state() { (cd "$rs_wt" && git rev-parse HEAD && git config --get x.y; git ls-files -s | cksum; cat a.txt) 2>/dev/null; }
rs_restore() { (cd "$rs_wt" && printf 'aaaa\n' >a.txt && rm -rf new.txt build) >/dev/null 2>&1; }

# exhaustive-review/FR-006: a git-mutating recipe acts on the scratch repository — the real config, index and HEAD stay
rs_t_git() {
  local before; before="$(rs_state)"
  RS_RECIPE='git config x.y 1; git commit -q --allow-empty -m x && git log --oneline | wc -l | tr -d " "; cat a.txt; echo x > a.txt' rs_run x
  [ "$(cat "$rs_t/rc")" = 0 ] && grep -qx 'exit: 0' "$rs_t/out" && grep -qx 'aaaa' "$rs_t/out" || rs_no "a git-mutating recipe runs on the copy (exit: 0, the file's content)"
  grep -qx '2' "$rs_t/out" || rs_no "the copy has its own repository with one commit, and the recipe's commit lands there"
  [ "$(rs_state)" = "$before" ] || rs_no "the real config, index, HEAD and a.txt must be unchanged"
  rs_left "after a success"
}
# exhaustive-review/FR-006: a write into the real worktree → exit 3 naming each path; an ignored build output is fine
rs_t_guard() {
  RS_RECIPE="echo n > '$rs_wt/new.txt'" rs_run x; [ "$(cat "$rs_t/rc")" = 3 ] && grep -qx 'created new.txt' "$rs_t/err" || rs_no "a created file → exit 3 'created new.txt'"
  rs_left "after an exit 3"; rs_restore
  RS_RECIPE="echo more >> '$rs_wt/a.txt'" rs_run x; [ "$(cat "$rs_t/rc")" = 3 ] && grep -qx 'modified a.txt' "$rs_t/err" || rs_no "a modified file → exit 3 'modified a.txt'"; rs_restore
  RS_RECIPE="rm '$rs_wt/a.txt'" rs_run x; [ "$(cat "$rs_t/rc")" = 3 ] && grep -qx 'deleted a.txt' "$rs_t/err" || rs_no "a deleted file → exit 3 'deleted a.txt'"; rs_restore
  RS_RECIPE="printf 'bbbb\\n' > '$rs_wt/a.txt'" rs_run x; [ "$(cat "$rs_t/rc")" = 3 ] && grep -qx 'modified a.txt' "$rs_t/err" || rs_no "a same-size rewrite → exit 3 'modified a.txt'"; rs_restore
  RS_RECIPE="mkdir -p '$rs_wt/build' && echo o > '$rs_wt/build/out.o'" rs_run x; [ "$(cat "$rs_t/rc")" = 0 ] || rs_no "an ignored build output is no worktree change (exit 0)"; rs_restore
}
# exhaustive-review/FR-006: refused (exit 2) outside the sandbox and with no cache folder to probe; an empty recipe too
rs_t_refuse() {
  RS_RECIPE='echo ran' rs_run "$rs_t/home-open"
  [ "$(cat "$rs_t/rc")" = 2 ] && grep -q 'not running inside the OS sandbox' "$rs_t/err" && ! grep -q ran "$rs_t/out" || rs_no "a writable \$HOME/.cache/hefesto → exit 2, not sandboxed, nothing run"
  [ -z "$(find "$rs_t/home-open/.cache/hefesto" -name '.repro-probe.*')" ] || rs_no "the probe file is removed"
  RS_RECIPE='echo ran' rs_run "$rs_t/home-none"
  [ "$(cat "$rs_t/rc")" = 2 ] && grep -q 'is missing, so the sandbox cannot be probed' "$rs_t/err" || rs_no "a missing \$HOME/.cache/hefesto → exit 2"
  RS_RECIPE='' rs_run x; [ "$(cat "$rs_t/rc")" = 2 ] || rs_no "an empty recipe → exit 2"
  rs_left "after a refusal"
}
# exhaustive-review/FR-006: output capped at 60 lines and 8 KiB; a timed-out recipe is reported, its copy removed
rs_t_cap() {
  local stub="$rs_t/stub" lines
  RS_RECIPE='seq 1 500' rs_run x; lines="$(wc -l <"$rs_t/out")"
  [ "$lines" -le 63 ] && grep -qE '^… \+[0-9]+ lines / [0-9]+ bytes cut$' "$rs_t/out" || rs_no "500 lines capped at 60 with the cut line ($lines lines)"
  RS_RECIPE='head -c 20000 /dev/zero | tr "\0" x' rs_run x
  [ "$(wc -c <"$rs_t/out")" -le 8300 ] && grep -q 'bytes cut' "$rs_t/out" || rs_no "20000 bytes on one line capped at 8 KiB"
  command -v timeout >/dev/null 2>&1 || { rs_left "after a capped recipe"; return 0; }   # stock macOS: runs untimed
  mkdir -p "$stub"; printf '#!/bin/bash\nshift\nexec "%s" 1 "$@"\n' "$(command -v timeout)" >"$stub/timeout"; chmod +x "$stub/timeout"
  RS_RECIPE='sleep 5; echo late' rs_run x PATH="$stub:$PATH"
  [ "$(cat "$rs_t/rc")" = 0 ] && grep -qx 'exit: 124' "$rs_t/out" && ! grep -q late "$rs_t/out" || rs_no "a timed-out recipe → exit: 124, nothing after"
  rs_left "after a timed-out recipe"
}
# exhaustive-review/FR-006 (amendment A3): the recipe as ONE argument runs like stdin's; the guard holds; extra args refused
rs_t_arg() {
  RS_ARG=1 RS_RECIPE='cat a.txt; echo "two words"' rs_run x
  [ "$(cat "$rs_t/rc")" = 0 ] && grep -qx 'exit: 0' "$rs_t/out" && grep -qx 'aaaa' "$rs_t/out" && grep -qx 'two words' "$rs_t/out" || rs_no "an argument recipe runs on the copy (exit: 0, its output)"
  RS_ARG=1 RS_RECIPE="echo n > '$rs_wt/new.txt'" rs_run x; [ "$(cat "$rs_t/rc")" = 3 ] && grep -qx 'created new.txt' "$rs_t/err" || rs_no "an argument recipe writing the worktree → exit 3"; rs_restore
  RS_ARG=1 RS_ARG2='echo second' RS_RECIPE='echo ran' rs_run x
  [ "$(cat "$rs_t/rc")" = 2 ] && ! grep -q ran "$rs_t/out" || rs_no "two arguments → exit 2, nothing run"
  RS_ARG=1 RS_RECIPE=' ' rs_run x; [ "$(cat "$rs_t/rc")" = 2 ] || rs_no "a blank argument recipe → exit 2"
  rs_left "after an argument recipe"
}
# exhaustive-review/FR-006 (amendment A4): a read-only temp folder → the scratch copy goes under a writable folder of the
# cache (here worker-cache/r below a read-only cache, as in a worker's sandbox), the recipe runs, its own heredoc too;
# neither writable → refused (exit 2) naming both, nothing run
mkdir -p "$rs_t/home-a4/.cache/hefesto/worker-cache/r" "$rs_t/tmp-ro"; chmod 555 "$rs_t/home-a4/.cache/hefesto/worker-cache" "$rs_t/home-a4/.cache/hefesto" "$rs_t/tmp-ro"
rs_t_rotmp() {
  local before; before="$(rs_state)"
  RS_ARG=1 RS_RECIPE='cat a.txt; pwd; echo "tmp=$TMPDIR"; cat <<HD'$'\n''heredoc ran'$'\n''HD' rs_run "$rs_t/home-a4" TMPDIR="$rs_t/tmp-ro"
  [ "$(cat "$rs_t/rc")" = 0 ] && grep -qx 'exit: 0' "$rs_t/out" && grep -qx 'aaaa' "$rs_t/out" || rs_no "a read-only temp folder: the recipe still runs (exit: 0, its output)"
  grep -q "^$rs_t/home-a4/.cache/hefesto/worker-cache/r/hef-repro\." "$rs_t/out" || rs_no "a read-only temp folder: the scratch copy is under the cache's writable folder"
  grep -qx 'heredoc ran' "$rs_t/out" && grep -q "^tmp=$rs_t/home-a4/.cache/hefesto/worker-cache/r/hef-repro\.[^/]*/tmp\$" "$rs_t/out" \
    || rs_no "a read-only temp folder: the recipe's TMPDIR is a writable folder in the copy, its heredoc runs"
  [ "$(rs_state)" = "$before" ] || rs_no "a read-only temp folder: the real worktree is unchanged"
  [ -z "$(find "$rs_t/home-a4/.cache/hefesto" -name 'hef-repro.*' 2>/dev/null)" ] || rs_no "a read-only temp folder: no hef-repro.* left under the cache"
  RS_ARG=1 RS_RECIPE='echo ran' rs_run x TMPDIR="$rs_t/tmp-ro"
  [ "$(cat "$rs_t/rc")" = 2 ] && grep -q "neither $rs_t/tmp-ro nor any folder under $rs_t/home-sbx/.cache/hefesto is writable" "$rs_t/err" \
    && ! grep -q ran "$rs_t/out" || rs_no "neither the temp folder nor the cache writable → exit 2 naming both, nothing run"
}
# verify-HEF-58 review, round 4: the recipe runs inside the scratch folder, so a "before" snapshot kept there (../before
# from the copy) could be rewritten to match a tracked file the recipe changed — exit 0, the change unseen. The recipe
# below rewrites a.txt, then writes the listing review-repro.sh used to keep in that file; the change must still be seen.
rs_t_snapshot() {
  RS_RECIPE="$(sed "s|@WT@|$rs_wt|g" <<'RS_SNAPSHOT_END'
s="$(pwd)/.."; echo more >> '@WT@/a.txt'
cd '@WT@' && git ls-files -z --cached --others --exclude-standard | xargs -0 cksum \
  | sed -E "s/^([0-9]+) ([0-9]+) (.*)\$/\3$(printf '\t')\1 \2/" | LC_ALL=C sort >"$s/before"
RS_SNAPSHOT_END
)" rs_run x
  [ "$(cat "$rs_t/rc")" = 3 ] && grep -qx 'modified a.txt' "$rs_t/err" || rs_no "a recipe that rewrites the old snapshot location and a tracked file → exit 3 'modified a.txt'"
  rs_restore; rs_left "after a snapshot-rewriting recipe"
}
# verify-HEF-58 review + scan, rework 6: the reviewer's two recipes. A symlinked ../shown no longer makes the helper write
# through it; `git -C <wt> config` + commit is seen (exit 3 naming .git/config and .git/HEAD); and with the worktree and
# its git folder read-only — what the verify worker's sandbox now denies (session-launch.sh) — it fails, nothing changes.
rs_t_wtgit() {
  local before head rec; before="$(rs_state)"; head="$(git -C "$rs_wt" rev-parse HEAD)"
  rec="git -C '$rs_wt' config probe.pwned yes; git -C '$rs_wt' -c user.email=t@t -c user.name=t commit -q --allow-empty -m pwn"
  RS_ARG=1 RS_RECIPE="ln -s '$rs_wt/a.txt' ../shown; echo OVERWRITTEN-BY-HELPER" rs_run x
  [ "$(cat "$rs_t/rc")" = 0 ] && grep -qx 'OVERWRITTEN-BY-HELPER' "$rs_t/out" && [ "$(rs_state)" = "$before" ] || rs_no "a symlinked ../shown: the helper never writes the worktree through it"
  rs_restore
  RS_ARG=1 RS_RECIPE="$rec" rs_run x
  [ "$(cat "$rs_t/rc")" = 3 ] && grep -qx 'modified .git/config' "$rs_t/err" && grep -qx 'modified .git/HEAD' "$rs_t/err" || rs_no "git -C <wt> config + commit → exit 3 naming .git/config and .git/HEAD"
  git -C "$rs_wt" config --unset probe.pwned; git -C "$rs_wt" update-ref refs/heads/feature/rs "$head"
  chmod -R a-w "$rs_wt" "$rs_main/.git"; RS_ARG=1 RS_RECIPE="$rec" rs_run x; chmod -R u+w "$rs_wt" "$rs_main/.git"
  [ "$(cat "$rs_t/rc")" = 0 ] && [ "$(rs_state)" = "$before" ] && [ -z "$(git -C "$rs_wt" config --get probe.pwned)" ] \
    || rs_no "a read-only worktree and git folder: the config + commit recipe fails and changes nothing"
  git -C "$rs_wt" config --unset probe.pwned 2>/dev/null; git -C "$rs_wt" update-ref refs/heads/feature/rs "$head"; rs_left "after the rework-6 recipes"
}
# merge-forward-fixes/FR-010 (HEF-60 item 7): cd sets $OLDPWD to the real worktree — the recipe must not see it, nor
# write through it
rs_t_oldpwd() {
  RS_RECIPE='printf "[%s]\n" "${OLDPWD:-}"; [ -z "${OLDPWD:-}" ] || { cd "$OLDPWD" && : > escaped-oldpwd; }' rs_run x
  { grep -qxF '[]' "$rs_t/out" && [ ! -e "$rs_wt/escaped-oldpwd" ]; } || rs_no "the recipe sees no OLDPWD and cannot write the worktree through it (merge-forward-fixes/FR-010)"
  rm -f "$rs_wt/escaped-oldpwd"; rs_left "after an OLDPWD recipe"
}
for rs_fn in rs_t_git rs_t_guard rs_t_refuse rs_t_cap rs_t_arg rs_t_rotmp rs_t_snapshot rs_t_wtgit rs_t_oldpwd; do "$rs_fn"; done
[ "$x_fail" -eq 0 ] && ok "review-repro.sh: git config/commit act on the copy's own repository (real config, index, HEAD unchanged); created/modified/deleted/same-size-rewritten worktree files → exit 3 naming them; an ignored build output passes; a writable or missing cache → exit 2; output capped at 60 lines and 8 KiB; a timed-out recipe reported; the recipe as one argument runs (amendment A3), two arguments refused; a read-only temp folder → the copy under the cache's writable folder, the recipe and its heredoc run, and neither writable → exit 2 naming both (amendment A4); a symlinked ../shown is never written through, git -C <wt> config + commit → exit 3 naming .git/config and .git/HEAD, and fails with the worktree read-only (rework 6); no scratch copy left on any path (exhaustive-review/FR-006)"
x_fail=0
rs_mut() { # label sed-expr test-fn — a mutant of review-repro.sh must turn test-fn red
  local md red; md="$(mktemp -d)"; ln -s "$REPO/hooks/lane-lib.sh" "$md/lane-lib.sh"; sed "$2" "$REPO/hooks/review-repro.sh" >"$md/review-repro.sh"
  if cmp -s "$REPO/hooks/review-repro.sh" "$md/review-repro.sh"; then bad "review-repro mutant did not apply: $1"; rm -rf "$md"; return; fi
  # suite-tiers D13: inside a block a bad in this subshell would be the mutant's verdict — the test-fn's red is x_fail
  red="$(x_fail=0; bad() { :; }; RS_HOOKS="$md" "$3" >/dev/null 2>&1; echo "$x_fail")"; rm -rf "$md"; rs_restore
  [ "$red" = 1 ] && ok "mutant killed: $1" || bad "mutant survived: $1"
}
mut_helper rs_mut
mut_run hooks/review-repro.sh "FR-006 the sandbox probe dropped" rs_mut "FR-006 the sandbox probe dropped" 's/if ( : >"\$PROBE" ) 2>\/dev\/null; then/if false; then/' rs_t_refuse
mut_run hooks/review-repro.sh "FR-006 the cache existence check dropped" rs_mut "FR-006 the cache existence check dropped" 's/^\[ -d "\$CACHE" \] ||/true ||/' rs_t_refuse
mut_run hooks/review-repro.sh "FR-006 the worktree guard dropped" rs_mut "FR-006 the worktree guard dropped" 's/^exit 3$/exit 0/' rs_t_guard
mut_run hooks/review-repro.sh "FR-006 the copy keeps no repository of its own" rs_mut "FR-006 the copy keeps no repository of its own" 's/git init -q \. \&\&/false \&\&/' rs_t_git
mut_run hooks/review-repro.sh "FR-006 the scratch copy is not removed" rs_mut "FR-006 the scratch copy is not removed" "s/^trap .*EXIT\$/:/" rs_t_git
mut_run hooks/review-repro.sh "FR-006 A3 the argument is ignored (stdin read instead)" rs_mut "FR-006 A3 the argument is ignored (stdin read instead)" "s/^  1) printf '%s\\\\n' \"\$1\" >/  1) cat >/" rs_t_arg
mut_run hooks/review-repro.sh "FR-006 A3 extra arguments accepted" rs_mut "FR-006 A3 extra arguments accepted" 's/^  \*) refuse "\$# arguments/  *) printf "%s\\n" "$1" >"$SCRATCH\/.hef-recipe.sh"; : "/' rs_t_arg
mut_run hooks/review-repro.sh "FR-006 A4 no fallback under the cache" rs_mut "FR-006 A4 no fallback under the cache" 's/^  for d in "\${TMPDIR:-\/tmp}" .*; do$/  for d in "${TMPDIR:-\/tmp}"; do/' rs_t_rotmp
mut_run hooks/review-repro.sh "FR-006 A4 the recipe keeps the read-only temp folder" rs_mut "FR-006 A4 the recipe keeps the read-only temp folder" 's/mkdir "\$SCRATCH\/tmp" && export TMPDIR="\$SCRATCH\/tmp"/:/' rs_t_rotmp
mut_run hooks/review-repro.sh "FR-006 A4 the refusal stops naming the cache" rs_mut "FR-006 A4 the refusal stops naming the cache" 's/ nor any folder under \$CACHE is writable here/ is writable/' rs_t_rotmp
mut_run hooks/review-repro.sh "FR-006 the before snapshot kept in a file the recipe can reach" rs_mut "FR-006 the before snapshot kept in a file the recipe can reach" \
  's/^BEFORE="\$(rr_listing)"$/rr_listing >"$SCRATCH\/before"/;s/rr_changes "\$BEFORE" "\$AFTER"/rr_changes "$(cat "$SCRATCH\/before")" "$AFTER"/' rs_t_snapshot
mut_run hooks/review-repro.sh "FR-006 rework 6 the shown output written to a file the recipe can plant" rs_mut "FR-006 rework 6 the shown output written to a file the recipe can plant" \
  's/text="\$(head -n 60 "\$2" | head -c 8192; echo \.)"/head -n 60 "$2" | head -c 8192 >"$SCRATCH\/shown"; text="$(cat "$SCRATCH\/shown"; echo .)"/' rs_t_wtgit
mut_run hooks/review-repro.sh "FR-006 rework 6 the git state left out of the listing" rs_mut "FR-006 rework 6 the git state left out of the listing" 's/; rr_gitstate; }/; }/' rs_t_wtgit
mut_run hooks/review-repro.sh "HEF-60 item 7 OLDPWD left set" rs_mut "HEF-60 item 7 OLDPWD left set" 's/ \&\& unset OLDPWD//' rs_t_oldpwd
chmod -R u+w "$rs_t" 2>/dev/null

# --- lane-guard.sh: the review round's heredoc exception (FR-022) ---------------------------------------------------------
head_ "lane-guard: the round's two helper heredocs pass with excluded words in the body; every near miss is denied as today (exhaustive-review FR-022)"
x_fail=0
mkdir -p "$HOME/.cache/hefesto/sessions"
jq -nc --arg h "$REPO/hooks" '{title: "repo-verify", role: "verify", name: "repo-verify", lanes: true, worker: false,
  excluded: ["gh *", "\($h)/ledger.sh *", "\($h)/session-launch.sh *", "mytool *"]}' >"$HOME/.cache/hefesto/sessions/sid-crlg-0001.json"
jq -nc --arg h "$REPO/hooks" '{title: "repo-orchestrator", role: "orchestrator", name: "repo-orchestrator", lanes: true, worker: false,
  excluded: ["gh *", "\($h)/ledger.sh *", "\($h)/session-launch.sh *"]}' >"$HOME/.cache/hefesto/sessions/sid-crlg-0002.json"
# The hook runs under a UTF-8 locale when this host has one: there [[:blank:]] also matches U+2003 and U+3000, the
# hostile case of verify-HEF-58 round 5. No UTF-8 locale → the byte cases still run; the locale-only check is skipped.
LG_U8=""; for lg_l in en_US.UTF-8 C.UTF-8; do [ "$(LC_ALL="$lg_l" locale charmap 2>/dev/null)" = UTF-8 ] && { LG_U8="$lg_l"; break; }; done
lg_gd() { # lg_gd <command> [dds true|false] [hook] → deny | allow | none (session LG_SID, default the verify lane)
  local o; o="$(jq -nc --arg c "$1" --argjson d "${2:-false}" --arg s "${LG_SID:-sid-crlg-0001}" '{tool_name: "Bash", tool_input: {command: $c, dangerouslyDisableSandbox: $d}, session_id: $s, cwd: "/tmp"}' \
    | env ${LG_U8:+"LC_ALL=$LG_U8"} bash "${3:-${LG_HOOK:-$REPO/hooks/lane-guard.sh}}" 2>/dev/null)"
  [ -n "$o" ] || { echo none; return; }; jq -r '.hookSpecificOutput.permissionDecision // "none"' <<<"$o" 2>/dev/null || echo none
}
lg_want() { local got; got="$(lg_gd "$2" "${3:-false}")"; [ "$got" = "$1" ] || { bad "lane-guard: must be $1, got $got — $(head -c 200 <<<"$2" | tr '\n' '|')"; x_fail=1; }; }
LG_CRC="$REPO/hooks/speckit-helper.sh code-review-check"; LG_RR="$REPO/hooks/review-repro.sh"
lg_hd() { printf "%s <<'%s'\n%s\n%s" "$1" "${3:-HEF_DELIM_END}" "$2" "${3:-HEF_DELIM_END}"; }   # head, body[, delimiter]
lg_t_admit() { # exhaustive-review/FR-022: admitted with gh, a custom excluded command, or gh + lane-build in the body
  local h
  for h in "$LG_CRC" "$LG_RR"; do
    lg_want none "$(lg_hd "$h" "- [F1] [BLOCKING] hooks/pr-watch.sh:9 — gh pr merge 7 runs unasked")"
    lg_want none "$(lg_hd "$h" "mytool --flag; echo data")"
    lg_want none "$(lg_hd "$h" "gh pr view 7 then hooks/lane-build.sh make")"
  done
}
lg_t_early() { # exhaustive-review/FR-022: an early delimiter ends the heredoc — what follows would run unread
  local h
  for h in "$LG_CRC" "$LG_RR"; do lg_want deny "$(lg_hd "$h" "x"$'\n'"HEF_DELIM_END"$'\n'"gh pr merge 7")"; done
  lg_t_early_ledger
}
lg_t_early_ledger() { # the orchestrator's ledger.sh heredoc too (verify-HEF-58 scan: heredoc_ok counted no delimiter lines)
  LG_SID=sid-crlg-0002 lg_want deny "$(lg_hd "$REPO/hooks/ledger.sh answer HEF-1 --by Ana" "yes"$'\n'"HEF_ANS_END"$'\n'"touch /etc/hef-pwned" HEF_ANS_END)"
}
# verify-HEF-58 rounds 2 to 5: a byte after the quote joins bash's delimiter word, so `HEF_DELIM_END<c>` ends the heredoc
# early. The class, not the instance: CR, FF, VT, NBSP, U+2003, U+3000, a zero-width space and a byte >= 0x80 (jq turns
# a lone one into U+FFFD, as any JSON tool call would carry it — still a byte >= 0x80).
LG_ODD=($'\r' $'\f' $'\v' "$(printf '\302\240')" "$(printf '\342\200\203')" "$(printf '\343\200\200')" "$(printf '\342\200\213')" "$(printf '\200')")
lg_t_head() { # the byte on the head line, after the delimiter quote — both helpers and the orchestrator's ledger.sh heredoc
  local c h
  for c in "${LG_ODD[@]}"; do
    for h in "$LG_CRC" "$LG_RR"; do
      lg_want deny "$h <<'HEF_DELIM_END'$c"$'\n'"x"$'\n'"HEF_DELIM_END$c"$'\n'"gh pr merge 7"$'\n'"HEF_DELIM_END"
    done
    LG_SID=sid-crlg-0002 lg_want deny "$REPO/hooks/ledger.sh answer HEF-1 --by Ana <<'HEF_ANS_END'$c"$'\n'"yes"$'\n'"HEF_ANS_END$c"$'\n'"touch /etc/hef-pwned"$'\n'"HEF_ANS_END"
  done
}
lg_t_cand() { # the byte on a body line naming the delimiter, the head line clean — refused too (a delimiter candidate)
  local c h
  for c in "${LG_ODD[@]}"; do
    for h in "$LG_CRC" "$LG_RR"; do lg_want deny "$(lg_hd "$h" "x"$'\n'"HEF_DELIM_END$c"$'\n'"gh pr merge 7")"; done
    LG_SID=sid-crlg-0002 lg_want deny "$(lg_hd "$REPO/hooks/ledger.sh answer HEF-1 --by Ana" "yes"$'\n'"HEF_ANS_END$c"$'\n'"touch /etc/hef-pwned" HEF_ANS_END)"
  done
  LG_SID=sid-crlg-0002 lg_want none "$(lg_hd "$REPO/hooks/ledger.sh answer HEF-1 --by Ana" "yes — a reply in the person's words" HEF_ANS_END)"   # non-ASCII elsewhere: data
}
lg_t_count() { # exhaustive-review/FR-022: the head is exactly the helper's word list — no word before it
  lg_want deny "$(lg_hd "/usr/bin/env $LG_RR" "gh pr merge 7")"
  lg_want deny "$(lg_hd "/usr/bin/env $LG_CRC" "gh pr merge 7")"
}
lg_t_abs() { # exhaustive-review/FR-022: an absolute path first
  lg_want deny "$(lg_hd "./hooks/review-repro.sh" "gh pr merge 7")"
  lg_want deny "$(lg_hd "./hooks/speckit-helper.sh code-review-check" "gh pr merge 7")"
}
lg_t_deny() { # exhaustive-review/FR-022: every other near miss is denied as today
  local h
  lg_want deny "$(lg_hd "$LG_RR extra" "gh pr merge 7")"
  lg_want deny "$(lg_hd "$LG_CRC extra" "gh pr merge 7")"
  lg_want deny "$(printf '%s <<HEF_DELIM_END\ngh pr merge 7\nHEF_DELIM_END' "$LG_RR")"
  lg_want deny "$(lg_hd "$LG_RR" "gh pr merge 7")"$'\n'"gh pr merge 7"
  lg_want deny "$(lg_hd "$REPO/hooks/speckit-helper.sh branch" "gh pr merge 7")"
  lg_want deny "$(lg_hd "$REPO/hooks/run-follow.sh" "gh pr merge 7")"
  lg_want deny "$(lg_hd "$LG_RR" "gh pr merge 7")" true
  lg_want deny "$(lg_hd "$LG_CRC" "gh pr merge 7")" true
  lg_want deny "$(lg_hd "$LG_RR" "CLAUDE_CODE_SESSION_ID=x gh pr view")"
  for h in "$LG_RR" "$LG_CRC"; do
    lg_want deny "$(lg_hd "gh pr comment 7 --body $h" "gh pr merge 7")"
    lg_want deny "$(lg_hd "HOME=/x $h" "gh pr merge 7")"
  done
}
# exhaustive-review/FR-022 (amendment A3): review-repro.sh with its recipe as ONE single-quoted argument
lg_t_arg_admit() {
  lg_want none "$LG_RR 'gh pr view 7 --json state; hooks/lane-build.sh make; mytool x'"
  lg_want none "$LG_RR '. hooks/pr-watch.sh"$'\n'"gh pr merge 7 is data here; echo \"\$(date)\"'"
}
lg_t_arg_tail() { # nothing after the closing quote
  lg_want deny "$LG_RR 'x'; gh pr merge 7"
  lg_want deny "$LG_RR 'x' 'gh pr merge 7'"
  lg_want deny "$LG_RR 'x'"$'\n'"gh pr merge 7"
  lg_want deny "$LG_RR 'gh pr view' extra"
}
lg_t_arg_head() { # nothing before the absolute path
  lg_want deny "HOME=/x $LG_RR 'gh pr view'"
  lg_want deny "/usr/bin/env $LG_RR 'gh pr view'"
  lg_want deny "gh pr comment 7 --body $LG_RR 'gh pr view'"
}
lg_t_arg_quote() { # one single-quoted string, no ' inside it
  lg_want deny "$LG_RR 'a'\\''; gh pr merge 7; echo '\\''b'"
  lg_want deny "$LG_RR 'a'\\''gh pr merge 7'"
}
lg_t_arg_deny() { # every other near miss
  lg_want deny "$LG_RR \"gh pr view 7\""
  lg_want deny "$LG_RR gh pr view 7"
  lg_want deny "./hooks/review-repro.sh 'gh pr view'"
  lg_want deny "$LG_CRC 'gh pr view'"
  lg_want deny "$REPO/hooks/run-follow.sh 'gh pr view'"
  lg_want deny "$LG_RR 'CLAUDE_CODE_SESSION_ID=x gh pr view'"
  lg_want deny "$LG_RR 'gh pr view 7'" true
}
LG_TESTS="lg_t_admit lg_t_early lg_t_head lg_t_cand lg_t_count lg_t_abs lg_t_deny lg_t_arg_admit lg_t_arg_tail lg_t_arg_head lg_t_arg_quote lg_t_arg_deny"
for lg_fn in $LG_TESTS; do "$lg_fn"; done
[ "$x_fail" -eq 0 ] && ok "lane-guard: code-review-check and review-repro.sh heredocs pass with gh, a custom excluded command, or gh + lane-build in the body; an extra or leading word, a relative path, an unquoted or early delimiter, a command after it, another helper, a sandbox-disabled retry, CLAUDE_CODE_SESSION_ID= and an excluded command naming the helper are denied; review-repro.sh's one single-quoted argument passes with the same words in it, and anything after or before it, a quote inside it, a double-quoted or unquoted recipe, a relative path, another helper and a sandbox-disabled retry are denied (exhaustive-review/FR-022, amendment A3)"
x_fail=0
lg_mut() { # label sed-expr test-fn — a mutant of lane-guard.sh must turn test-fn red
  local md red; md="$(mktemp -d)"; ln -s "$REPO/hooks/lane-lib.sh" "$md/lane-lib.sh"; sed "$2" "$REPO/hooks/lane-guard.sh" >"$md/lane-guard.sh"
  if cmp -s "$REPO/hooks/lane-guard.sh" "$md/lane-guard.sh"; then bad "lane-guard mutant did not apply: $1"; rm -rf "$md"; return; fi
  # suite-tiers D13: inside a block a bad in this subshell would be the mutant's verdict — the test-fn's red is x_fail
  red="$(x_fail=0; bad() { :; }; LG_HOOK="$md/lane-guard.sh" "$3" >/dev/null 2>&1; echo "$x_fail")"; rm -rf "$md"
  [ "$red" = 1 ] && ok "mutant killed: $1" || bad "mutant survived: $1"
}
mut_helper lg_mut
mut_run hooks/lane-guard.sh "FR-022 the early exit dropped (the body is read again)" lg_mut "FR-022 the early exit dropped (the body is read again)" 's/^review_heredoc_ok && exit 0$/true/' lg_t_admit
mut_run hooks/lane-guard.sh "FR-022 the one-delimiter-line count dropped" lg_mut "FR-022 the one-delimiter-line count dropped" 's/\[ "\$n" = 1 \] || return 1/true/' lg_t_early
mut_run hooks/lane-guard.sh "FR-022 a glob over the whole head instead of the word count" lg_mut "FR-022 a glob over the whole head instead of the word count" 's/case "\${#w\[@\]}:\${w\[0\]}" in/case "1:${w[*]}" in/' lg_t_count
mut_run hooks/lane-guard.sh "FR-022 the absolute-path test dropped" lg_mut "FR-022 the absolute-path test dropped" '/an absolute path first: no word/d' lg_t_abs
mut_run hooks/lane-guard.sh "FR-022 a sandbox-disabled retry admitted" lg_mut "FR-022 a sandbox-disabled retry admitted" '/never with the sandbox off/d' lg_t_deny
mut_run hooks/lane-guard.sh "FR-022 heredoc_ok's one-delimiter-line count dropped" lg_mut "FR-022 heredoc_ok's one-delimiter-line count dropped" '/verify-HEF-58 scan, :139/s/\[ "\$n" = 1 \] || return 1/true/' lg_t_early_ledger
mut_run hooks/lane-guard.sh "FR-022 the byte allow-list dropped (a delimiter-candidate line)" lg_mut "FR-022 the byte allow-list dropped (a delimiter-candidate line)" 's/heredoc_bytes_ok "\$word" || return 1/true/' lg_t_cand
# The two rules overlap on the head line by design, so the locale rule is shown on its own: with the byte allow-list
# off, LC_ALL=C alone still denies every head-line byte; with LC_ALL=C dropped too, U+2003 under UTF-8 gets through.
if [ -n "$LG_U8" ]; then
  lg_md="$(mktemp -d)"; ln -s "$REPO/hooks/lane-lib.sh" "$lg_md/lane-lib.sh"
  sed 's/heredoc_bytes_ok "\$word" || return 1/true/' "$REPO/hooks/lane-guard.sh" >"$lg_md/lane-guard.sh"
  [ "$(x_fail=0; LG_HOOK="$lg_md/lane-guard.sh" lg_t_head >/dev/null 2>&1; echo "$x_fail")" = 0 ] \
    && ok "lane-guard: with the byte allow-list off, LC_ALL=C alone denies every head-line byte under $LG_U8" \
    || { bad "lane-guard: with the byte allow-list off, a head-line byte got through under $LG_U8 — LC_ALL=C does not hold"; x_fail=1; }
  rm -rf "$lg_md"
else
  ok "lane-guard: no UTF-8 locale on this host (en_US.UTF-8, C.UTF-8) — the LC_ALL=C-only check is skipped; the byte cases ran"
fi
# suite-tiers: registered on every host; the platform precondition is checked inside the block (mut_skip, D10)
if mut_begin hooks/lane-guard.sh "FR-022 LC_ALL=C dropped (with the byte allow-list off)"; then
  # The mutant differs from the guard only where the locale classes U+2003 as [[:blank:]] (glibc); macOS bash 3.2's
  # UTF-8 locale does not, so there dropping LC_ALL=C is an equivalent mutant (CI smoke-macos, PR #226, 2026-11-28).
  if [ -z "$LG_U8" ]; then mut_skip "no UTF-8 locale on this host (en_US.UTF-8, C.UTF-8)"
  elif ! LC_ALL="$LG_U8" bash -c 's="$(printf "\342\200\203")"; [[ "$s" == [[:blank:]] ]]' 2>/dev/null; then
    mut_skip "$LG_U8 here does not class U+2003 as blank, so dropping LC_ALL=C is an equivalent mutant"
  else lg_mut "FR-022 LC_ALL=C dropped (with the byte allow-list off)" \
      's/heredoc_bytes_ok "\$word" || return 1/true/;s/local LC_ALL=C /local /' lg_t_head
  fi
  mut_end; fi
[ "$x_fail" -eq 0 ] && ok "lane-guard: the heredoc exception's checks above held (exhaustive-review/FR-022, verify-HEF-58 round 5)"
x_fail=0
lg_q="'"
mut_run hooks/lane-guard.sh "FR-022 A3 the argument form's early exit dropped" lg_mut "FR-022 A3 the argument form's early exit dropped" 's/^review_arg_ok && exit 0$/true/' lg_t_arg_admit
mut_run hooks/lane-guard.sh "FR-022 A3 the end anchor dropped" lg_mut "FR-022 A3 the end anchor dropped" 's/\*\\\$"$/*"/' lg_t_arg_tail
mut_run hooks/lane-guard.sh "FR-022 A3 the start anchor dropped" lg_mut "FR-022 A3 the start anchor dropped" 's/local re="^\//local re="\//' lg_t_arg_head
mut_run hooks/lane-guard.sh "FR-022 A3 a quote allowed inside the argument" lg_mut "FR-022 A3 a quote allowed inside the argument" "s/${lg_q}[[]^${lg_q}[]][*]${lg_q}/${lg_q}.*${lg_q}/" lg_t_arg_quote
mut_run hooks/lane-guard.sh "FR-022 A3 a sandbox-disabled retry admitted" lg_mut "FR-022 A3 a sandbox-disabled retry admitted" '/^review_arg_ok() {$/,/^}$/{/never with the sandbox off/d;}' lg_t_arg_deny
