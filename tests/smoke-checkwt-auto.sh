# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs and sed scripts are single-quoted on purpose
#
# merge-check-worktree (HEF-67) smoke checks, part 13w — merge checks run in a detached worktree at the PR's pinned
# head, never in the shared clone. This part defines the fixture the next two parts reuse (ckw_fixture), then holds the
# auto-merge criteria SC-001, SC-002, SC-003, SC-011, SC-021. Lane and train: tests/smoke-checkwt-lane.sh (13wl);
# security and failure paths: tests/smoke-checkwt-security.sh (13ws).
#
# SOURCED by tests/smoke.sh, never run on its own. Every merge assertion reads the fake gh's invocation log; every
# hook assertion a marker file the planted program would write (constitution 3).
#
# Mutants (SC-008), each applied by hand to the named hook, the suite run, the criterion seen red, then restored:
#   M1  merge_scope/train_part/automerge_check_tree: {repo_path} back to the shared clone       → SC-001 or SC-003
#   M2  checkwt_add_verify: `worktree add --detach <path> HEAD` instead of the pinned sha        → SC-001
#   M3  checkwt_drop_action: removal dropped on the stop path                                   → SC-005
#   M4  checkwt_make: a creation failure returns 0 (falls through to the checks)                → SC-006
#   M5  checkwt_drop: the `${2%/*} = root` guard dropped (removes outside hefesto-checks)        → SC-007, SC-016
#   M6  automerge_check_tree: the pre-check origin fetch dropped                                → SC-003
#   M7  checkwt_commit_ensure: the refs/pull/<n>/head fetch dropped                             → SC-012
#   M8  checkwt_add_verify: the HEAD == pinned sha check dropped                                → SC-013
#   M9  checkwt_for_action: the `[ -n "$cmds" ] || return 0` guard dropped / merge_scope binds with no checks → SC-014
#   M10 checkwt_sweep: owners ignored (open actions, live pids)                                 → SC-015
#   M11 merge_scope/train_scope: merge_checks_name_repo_path not called                         → SC-010
#   M12 merge_by_resolve: check_tree left out of the compared keys                              → SC-011
#   M13 checkwt_root: the symlink refusal (`|| [ -L "$r" ]`) dropped (a dangling link accepted)  → SC-016
#   M14 checkwt_root: the directory/physical-path comparison dropped (a file at the root accepted) → SC-016
#   M15 checkwt_drop/checkwt_sweep: checkwt_name_ok not applied                                 → SC-016
#   M16 checkwt_sweep/checkwt_drop: a symlinked entry followed                                  → SC-016
#   M17 checkwt_for_action: no rollback (checkwt_drop_list) before the die                      → SC-017
#   M18 checkwt_cmds_ok: the command rule dropped (returns 0)                                   → SC-018
#   M19 ledger-actions.sh heads: checkwt_verify_action not called                               → SC-019
#   M20 checkwt_bounded: "$AM_TIMEOUT" 300 removed (git called unbounded)                       → SC-020
#   M21 checkwt_trap_chain: `trap checkwt_am_cleanup EXIT` (replaces instead of chaining)       → SC-021
#   M22 checkwt_reason_text: returns its input unchanged                                        → SC-022
#   M23 ledger.sh: hef_git_neutral not called (hooks run at take's checkout)                    → SC-023
#   M24 checkwt_make: checkwt_filters_refuse not called                                         → SC-023
#   M25 checkwt_sweep: a failed checkwt_open_heads read as "no owners"                          → SC-015
#   M26 checkwt_filters_refuse: --includes dropped                                              → SC-023
#   M27 checkwt_filters_refuse: an exit above 1 read as "none" (`[ "$rc" = 0 ] || return 0`)    → SC-023
#   M28 checkwt_train_match / checkwt_fetched_ok: the zero/many-match and not-fetched checks dropped → SC-018
#   M29 checkwt_add_verify: the in-tree checkwt_filters_found dropped (includeIf gitdir smudge)  → SC-023
#   M30 checkwt_drop_action / checkwt_make: a gone folder skipped (`[ ! -e "$p" ] ||`)            → SC-018
#   M31 checkwt_head_at: `git -C <path> rev-parse HEAD` alone (a plain folder accepted)          → SC-019
#   M32 automerge_run_checks: the `cd "$1"` into the tree dropped                                → SC-010
#   M33 checkwt_filters_found: `--local` instead of every repository scope (worktree config missed) → SC-023
#   M34 checkwt_add_verify: `-c core.symlinks=false` dropped (a PR's link reads the clone)       → SC-023
#   M35 checkwt_drop: `git worktree prune` instead of checkwt_forget                            → SC-018
#   M36 checkwt_drop_action: the no-checks guard dropped                                        → SC-014
#   M37 checkwt_open_heads: this board's "$DIR" only (another board's taken tree swept)          → SC-016
#   M38 checkwt_word_ours: the one-tree-per-word count dropped (`<own>/a:<other>` accepted)      → SC-018
#   M39 checkwt_add_verify: checkwt_links_unchanged not called (diff HEAD sees a typechange)    → SC-023
#   M40 checkwt_filters_found: every scope refused (`^[a-z]+[[:space:]]`, the global one too)   → SC-023
#   M41 automerge_check_tree: the PR number not passed to checkwt_make (no refs/pull fetch)     → SC-006

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] || ! declare -F ok bad head_ sld >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-checkwt-auto.sh: source it from tests/smoke.sh (needs REPO, SMOKE_HOME as HOME, ok, bad, head_, sld)"
  else echo "tests/smoke-checkwt-auto.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

# --- the shared fixture (ckw_*) ----------------------------------------------------------------------------------------
CKW_CL0=$'# Changelog\n\n## [Unreleased]\n\n## [1.0.0] - 2026-01-01\n- first release\n'
CKW_CL_REWORD=$'# Changelog\n\n## [Unreleased]\n\n## [1.0.0] - 2026-01-02 (reworded)\n- first release\n'
CKW_CL_ADDS=$'# Changelog\n\n## [Unreleased]\n- a new thing\n\n## [1.0.0] - 2026-01-01\n- first release\n'
CKW_CL_FORK=$'# Changelog\n\n## [Unreleased]\n- from a fork\n\n## [1.0.0] - 2026-01-01\n- first release\n'
ckw_g() { git -C "$1" -c user.email=t@t -c user.name=t "${@:2}"; }
ckw_branch() { # ckw_branch <clone> <branch> <CHANGELOG text | - (leave it, add NOTES-<branch>.md, one file per branch so two such PRs never conflict) | rm> — a PR branch off dev, pushed
  local w="$1"; git -C "$w" checkout -q -b "$2" dev || return 1
  case "$3" in -) echo "$2" > "$w/NOTES-$2.md"; ckw_g "$w" add "NOTES-$2.md" ;; rm) ckw_g "$w" rm -q CHANGELOG.md ;;
               *) printf '%s' "$3" > "$w/CHANGELOG.md"; ckw_g "$w" add CHANGELOG.md ;; esac
  ckw_g "$w" commit -q -m "$2" && git -C "$w" push -q origin "$2" 2>/dev/null && git -C "$w" checkout -q dev
}
ckw_repo() { # ckw_repo <name> — $CKW_T/<name>.git (bare) and $CKW_T/<name>, the shared clone on dev, origin acme/<name>
  # on GitHub rewritten (insteadOf) to the bare repo; PR branches reword / adds / nochg / nocl; two fork-shaped heads
  # that exist on origin only as refs/pull/40/head (adds under [Unreleased]) and refs/pull/41/head (rewords 1.0.0)
  local n="$1" w="$CKW_T/$1" f="$CKW_T/fork-$1"
  git init -q --bare -b main "$CKW_T/$n.git" && git init -q -b main "$w" || return 1
  git -C "$w" remote add origin "https://github.com/acme/$n.git" && git -C "$w" config "url.$CKW_T/$n.git.insteadOf" "https://github.com/acme/$n.git"
  printf '%s' "$CKW_CL0" > "$w/CHANGELOG.md"; ckw_g "$w" add CHANGELOG.md && ckw_g "$w" commit -q -m init && git -C "$w" push -q origin main 2>/dev/null
  git -C "$w" branch dev main && git -C "$w" branch stg main && git -C "$w" push -q origin dev stg 2>/dev/null && git -C "$w" checkout -q dev
  ckw_branch "$w" reword "$CKW_CL_REWORD"; ckw_branch "$w" adds "$CKW_CL_ADDS"; ckw_branch "$w" nochg -; ckw_branch "$w" nocl rm
  git clone -q "$CKW_T/$n.git" "$f" 2>/dev/null && git -C "$f" checkout -q dev
  printf '%s' "$CKW_CL_FORK" > "$f/CHANGELOG.md"; ckw_g "$f" commit -q -am "fork adds" && git -C "$f" push -q origin HEAD:refs/pull/40/head 2>/dev/null
  git -C "$f" rev-parse HEAD > "$CKW_T/$n.fork40"
  git -C "$f" checkout -q dev && printf '%s' "$CKW_CL_REWORD" > "$f/CHANGELOG.md" && ckw_g "$f" commit -q -am "fork rewords" \
    && git -C "$f" push -q origin HEAD:refs/pull/41/head 2>/dev/null && git -C "$f" rev-parse HEAD > "$CKW_T/$n.fork41"
}
ckw_sha() { case "$2" in fork40|fork41) cat "$CKW_T/$1.$2" ;; *) git -C "$CKW_T/$1" rev-parse "$2" ;; esac; }   # <repo> <branch>
ckw_wt() { printf '%s/%s/.git/hefesto-checks/%s\n' "$CKW_T" "$1" "$2"; }   # <repo> <sha> → the lane path
ckw_pr() { # ckw_pr <n> <repo> <branch> <head sha> [base] [mergeStateStatus] [state] [merge commit] → $CKW_T/pr-<n>.json
  jq -n --argjson n "$1" --arg r "$2" --arg b "$3" --arg h "$4" --arg base "${5:-dev}" --arg ms "${6:-CLEAN}" --arg st "${7:-OPEN}" --arg mc "${8:-}" \
    '{number: $n, url: "https://github.com/acme/\($r)/pull/\($n)", state: $st, isDraft: false, mergeable: "MERGEABLE", mergeStateStatus: $ms,
      reviewDecision: "", headRefName: $b, baseRefName: $base, headRefOid: $h, mergeCommit: (if $mc == "" then null else {oid: $mc} end)}' > "$CKW_T/pr-$1.json"
}
ckw_cfg() { # ckw_cfg <repo> <merge_by> <checks JSON> — the board config of an in-repo board, integration dev
  mkdir -p "$CKW_T/$1/.claude"
  jq -n --arg m "$2" --argjson c "$3" '{name: "app", branches: {integration: "dev", environments: ["dev", "stg", "main"]}, orchestrate: {merge_by: $m, merge: {checks: $c}}}' \
    > "$CKW_T/$1/.claude/project-status.json"
}
ckw_lg() { (cd "$CKW_T/$1" && PATH="$CKW_T/gitbin:$PATH" HEFESTO_GH_BIN="$CKW_T/bin/gh" bash "${CKW_LG:-$REPO/hooks/ledger.sh}" "${@:2}"); }   # <repo dir name> <ledger args…>
ckw_entry() { # ckw_entry <repo> <id> <PR n> <branch> <head sha> auto|lane — an entry at pr (auto: four PASS gates, verified there)
  local ld; ld="$(sld "$CKW_T/$1")"; mkdir -p "$ld"
  jq -n --arg id "$2" --argjson n "$3" --arg b "$4" --arg h "$5" --arg r "$1" --arg m "$6" '{id: $id, item_kind: "feature", phase: "pr", owner: null, branch: $b, worktree: null,
    pr: {url: "https://github.com/acme/\($r)/pull/\($n)", number: $n, verified_head: $h, verified_in: "worker"},
    prs: [{url: "https://github.com/acme/\($r)/pull/\($n)", number: $n, verified_head: $h, verified_in: "worker"}],
    verdicts: ([("verify", "review", "quality", "scan") | {gate: ., verdict: "PASS", by: "v", at: "2026-12-09T00:00:00Z", evidence: null}]),
    blocked_on: (if $m == "lane" then {kind: "human:merge", since: "2026-12-09T00:00:00Z", question_path: null} else null end),
    events: [], runs: [], attempts: 0}' > "$ld/$2.json"
}
ckw_grant() { # ckw_grant <repo> → the person's merge-auto grant on the current preview
  local s; s="$(ckw_lg "$1" merge-auto preview 2>/dev/null | sed -n 's/^sha256: //p')"
  ckw_lg "$1" merge-auto grant --sha "${s:0:12}" --reviewed-by-human --by Ana </dev/null >/dev/null 2>&1
}
ckw_approve() { # ckw_approve <repo> <aid> — the person's Merge answer (irreversible, so confirmed)
  local f; f="$(sld "$CKW_T/$1")/actions/$2.json"
  ckw_lg "$1" approve "$2" --sha "$(jq -r .sha256 "$f" | cut -c1-8)" --to repo-deployer --title "$(jq -r .scope.title "$f")" \
    --irreversible-confirmed --reviewed-by-human --by Ana </dev/null
}
ckw_act() { jq -e "$3" "$(sld "$CKW_T/$1")/actions/$2.json" >/dev/null 2>&1; }   # <repo> <aid> <jq test>
ckw_listed() { local l; l="$(git -C "$CKW_T/$1" worktree list --porcelain)"; grep -qxF "worktree $2" <<<"$l"; }   # <repo> <path> (captured: a pipe into grep -q races under pipefail)
ckw_gone() { # ckw_gone <label> <repo> <path> — the directory and its `git worktree list` entry are both gone
  { [ ! -e "$3" ] && ! ckw_listed "$2" "$3"; } || { bad "$1: the merge check worktree $3 must be gone (directory and git worktree list)"; x_fail=1; }
}
ckw_no_auto() { # ckw_no_auto <label> <repo> — no auto-* worktree is left (directory or git worktree list)
  local l; l="$(ls -d "$CKW_T/$2/.git/hefesto-checks/auto-"* 2>/dev/null; git -C "$CKW_T/$2" worktree list --porcelain | grep -F '/hefesto-checks/auto-')"
  [ -z "$l" ] || { bad "$1: auto-merge left its check worktree behind: $l"; x_fail=1; }
}
ckw_clone_state() { git -C "$CKW_T/$1" rev-parse HEAD; git -C "$CKW_T/$1" symbolic-ref -q HEAD; git -C "$CKW_T/$1" status --porcelain; }
ckw_merged() { grep -q '^pr merge' "$CKW_T/gh.log" 2>/dev/null; }
ckw_mkmut() { # ckw_mkmut [<hook> <sed script file>] — a scratch hooks folder (every hook linked, the one named a mutated copy)
  rm -rf "$CKW_T/mut"; mkdir -p "$CKW_T/mut"; local f; for f in "$REPO"/hooks/*; do ln -s "$f" "$CKW_T/mut/${f##*/}"; done
  [ -z "${1:-}" ] || { rm -f "$CKW_T/mut/$1"; sed -f "$2" "$REPO/hooks/$1" > "$CKW_T/mut/$1"; chmod +x "$CKW_T/mut/$1"
    cmp -s "$REPO/hooks/$1" "$CKW_T/mut/$1" && { bad "merge-check-worktree: the scratch edit did not apply to $1"; x_fail=1; }; }
  CKW_LG="$CKW_T/mut/ledger.sh"
}
ckw_rbshim() { # in the scratch folder: run-bounded.sh records the bound $CKW_RB_SCALE (default 300) and runs it with 1 s
  rm -f "$CKW_T/mut/run-bounded.sh" "$CKW_T/rb.args"
  printf '#!/bin/bash\nif [ "$1" = "${CKW_RB_SCALE:-300}" ]; then printf "%%s\\n" "$1" >> %q; shift; exec %q 1 "$@"; fi\nexec %q "$@"\n' \
    "$CKW_T/rb.args" "$REPO/hooks/run-bounded.sh" "$REPO/hooks/run-bounded.sh" > "$CKW_T/mut/run-bounded.sh"
  chmod +x "$CKW_T/mut/run-bounded.sh"
}
ckw_fixture() { # ckw_fixture — a new $CKW_T with the repo `app`, the fake gh and the fixture git wrapper
  CKW_T="$(cd "$(mktemp -d)" && pwd -P)"; unset CKW_LG; mkdir -p "$CKW_T/bin" "$CKW_T/gitbin"
  ckw_repo app || { bad "merge-check-worktree: the fixture repo could not be built"; x_fail=1; }
  # FakeGhPr: `pr view <n|url>` answers from pr-<n>.json (through -q/--jq), `pr merge` is logged, refuses a head that is
  # not --match-head-commit, records whether an auto-* check worktree exists at that moment, then really merges the
  # head branch into the base in up-<repo> and pushes
  cat > "$CKW_T/bin/gh" <<EOF
#!/bin/bash
echo "\$*" >> "$CKW_T/gh.log"
case "\$1 \$2" in
  "auth status") exit 0 ;;
  "pr checks") echo '[]' ;;
  "pr view") n="\${3##*/}"; q=""; while [ \$# -gt 0 ]; do case "\$1" in -q|--jq) q="\$2"; shift ;; esac; shift; done
             [ -f "$CKW_T/pr-\$n.json" ] || { echo "FakeGhPr: no PR \$n" >&2; exit 1; }
             if [ -n "\$q" ]; then jq -r "\$q" "$CKW_T/pr-\$n.json"; else cat "$CKW_T/pr-\$n.json"; fi ;;
  "pr merge") n="\$3"; f="$CKW_T/pr-\$n.json"; want=""; while [ \$# -gt 0 ]; do [ "\$1" != --match-head-commit ] || want="\$2"; shift; done
              [ "\$want" = "\$(jq -r .headRefOid "\$f")" ] || { echo "Head branch was modified" >&2; exit 1; }
              if ls -d "$CKW_T"/*/.git/hefesto-checks/auto-* >/dev/null 2>&1; then echo present >> "$CKW_T/tree-at-merge.log"; else echo absent >> "$CKW_T/tree-at-merge.log"; fi
              r="\$(jq -r .url "\$f" | sed -E 's|^https://github.com/[^/]+/([^/]+)/pull/.*|\1|')"; u="$CKW_T/up-\$r"
              [ -d "\$u" ] || git clone -q "$CKW_T/\$r.git" "\$u" 2>/dev/null
              b="\$(jq -r .baseRefName "\$f")"; h="\$(jq -r .headRefName "\$f")"
              git -C "\$u" fetch -q origin && git -C "\$u" checkout -q -B "\$b" "origin/\$b" \
                && git -C "\$u" -c user.email=t@t -c user.name=t merge -q --no-ff -m "Merge pull request #\$n" "origin/\$h" \
                && git -C "\$u" push -q origin "\$b" 2>/dev/null || exit 1
              jq --arg m "\$(git -C "\$u" rev-parse HEAD)" '.state = "MERGED" | .mergeCommit = {oid: \$m}' "\$f" > "\$f.tmp" && mv "\$f.tmp" "\$f" ;;
  *) echo "FakeGhPr: unexpected gh \$*" >&2; exit 1 ;;
esac
EOF
  # FixtureGit: every call goes to the real git, except the one call under test — CKW_GIT_HANG=prfetch sleeps on a fetch
  # naming refs/pull/, =originfetch on a fetch naming none; CKW_GIT_MISHEAD=<sha> adds a worktree at that commit;
  # CKW_GIT_CONFIG_RC=<n> makes the filter query (config … --get-regexp) exit n; CKW_GIT_ADDERR=<printf %b text> makes
  # `worktree add` fail with that text
  cat > "$CKW_T/gitbin/git" <<EOF
#!/bin/bash
a=("\$@"); i=0; while [ \$i -lt \${#a[@]} ]; do case "\${a[\$i]}" in -C|-c) i=\$((i + 2)) ;; -*) i=\$((i + 1)) ;; *) break ;; esac; done
case "\${a[\$i]:-} \${a[\$((i + 1))]:-}" in
  fetch*) case "\$*" in *refs/pull/*) [ "\${CKW_GIT_HANG:-}" != prfetch ] || sleep 20 ;; *) [ "\${CKW_GIT_HANG:-}" != originfetch ] || sleep 20 ;; esac ;;
  "worktree add") [ -z "\${CKW_GIT_ADDERR:-}" ] || { printf '%b' "\$CKW_GIT_ADDERR" >&2; exit 128; }
                  [ -z "\${CKW_GIT_MISHEAD:-}" ] || set -- "\${@:1:\$((\$# - 1))}" "\$CKW_GIT_MISHEAD" ;;
  config*) case " \$* " in *" --get-regexp "*) [ -z "\${CKW_GIT_CONFIG_RC:-}" ] || exit "\$CKW_GIT_CONFIG_RC" ;; esac ;;
esac
exec "$(type -P git)" "\$@"
EOF
  chmod +x "$CKW_T/bin/gh" "$CKW_T/gitbin/git"
}
ckw_auto() { # ckw_auto <label> <repo> <id> <exit> <block kind|none> <text the output names> — and no merge unless exit 0
  local o rc; : > "$CKW_T/gh.log"; o="$(ckw_lg "$2" automerge "$3" 2>&1 </dev/null)"; rc=$?
  [ "$rc" = "$4" ] || { bad "$1: automerge $3 must exit $4 — got $rc: $(head -c 400 <<<"$o")"; x_fail=1; }
  [ "$(jq -r '.blocked_on.kind // "none"' "$(sld "$CKW_T/$2")/$3.json")" = "$5" ] || { bad "$1: $3 must be blocked on $5"; x_fail=1; }
  grep -qF -- "$6" <<<"$o" || { bad "$1: automerge's output must name '$6' — got: $(head -c 400 <<<"$o")"; x_fail=1; }
  [ "$4" = 0 ] || ! ckw_merged || { bad "$1: gh pr merge must never be invoked"; x_fail=1; }
  [ "$4" != 0 ] || ckw_merged || { bad "$1: gh pr merge must be invoked"; x_fail=1; }
  ckw_no_auto "$1" "$2"
}

# --- SC-001, SC-002: the check reads the PR's tree, with the shared clone clean on the base ----------------------------
head_ "merge-check-worktree: auto-merge runs the checks in a worktree at the verified head (HEF-67 SC-001 SC-002)"
x_fail=0; ckw_fixture; ckw_at="$CKW_T"
ckw_cl="[\"$REPO/hooks/changelog-check.sh -C {repo_path} placement --base origin/{base}\"]"
ckw_cfg app auto "$ckw_cl"; ckw_grant app || { bad "the grant for the merge-check-worktree auto cases must pass"; x_fail=1; }
ckw_s0="$(ckw_clone_state app)"
# merge-check-worktree/FR-001 merge-check-worktree/FR-008 — US1: a reworded released section is refused, no merge
ckw_entry app HEF-1 7 reword "$(ckw_sha app reword)" auto; ckw_pr 7 app reword "$(ckw_sha app reword)"
ckw_auto "a PR that rewords a released section (SC-001)" app HEF-1 3 ci "[1.0.0]"
grep -qF 'merge check failed' <<<"$(jq -r '.events[-1].note' "$(sld "$CKW_T/app")/HEF-1.json")" || { bad "SC-001: the ci block must record the failed check"; x_fail=1; }
[ "$(ckw_clone_state app)" = "$ckw_s0" ] || { bad "SC-001: the shared clone's HEAD, branch and status must be unchanged (merge-check-worktree/FR-008)"; x_fail=1; }
# merge-check-worktree/FR-001 — US2: only [Unreleased] grew → merged; no CHANGELOG change → merged; none in the tree → refused
ckw_entry app HEF-2 8 adds "$(ckw_sha app adds)" auto; ckw_pr 8 app adds "$(ckw_sha app adds)"
ckw_auto "a PR that only adds under [Unreleased] (SC-002)" app HEF-2 0 none "merged HEF-2"
ckw_entry app HEF-3 9 nochg "$(ckw_sha app nochg)" auto; ckw_pr 9 app nochg "$(ckw_sha app nochg)"
ckw_auto "a PR that does not touch CHANGELOG.md (US2 Edge)" app HEF-3 0 none "merged HEF-3"
ckw_entry app HEF-4 10 nocl "$(ckw_sha app nocl)" auto; ckw_pr 10 app nocl "$(ckw_sha app nocl)"
ckw_auto "a PR whose tree has no CHANGELOG.md (US2 Error)" app HEF-4 3 ci "no CHANGELOG.md"
[ "$(ckw_clone_state app)" = "$ckw_s0" ] || { bad "SC-002: the shared clone's HEAD, branch and status must be unchanged (merge-check-worktree/FR-008)"; x_fail=1; }
[ "$x_fail" -eq 0 ] && ok "auto-merge: a reworded [1.0.0] blocks ci naming it with no merge, an [Unreleased]-only or CHANGELOG-free PR merges, a tree without CHANGELOG.md is refused; the shared clone untouched, no worktree left (HEF-67 SC-001 SC-002 merge-check-worktree/FR-001 FR-008)"

# --- SC-003: a stale clone no longer fails a correct PR ------------------------------------------------------------------
head_ "merge-check-worktree: a shared clone behind origin/<base> does not fail a correct PR (HEF-67 SC-003)"
x_fail=0; ckw_u="$CKW_T/up-app"
# origin's dev releases 1.1.0 (the clone never pulls it); the PR adds under [Unreleased] on top of that release
git -C "$ckw_u" fetch -q origin && git -C "$ckw_u" checkout -q -B dev origin/dev \
  && printf '# Changelog\n\n## [Unreleased]\n\n## [1.1.0] - 2026-02-01\n- a new thing\n\n## [1.0.0] - 2026-01-01\n- first release\n' > "$ckw_u/CHANGELOG.md" \
  && ckw_g "$ckw_u" commit -q -am "release 1.1.0" && git -C "$ckw_u" push -q origin dev 2>/dev/null \
  && git -C "$ckw_u" checkout -q -b adds2 && printf '# Changelog\n\n## [Unreleased]\n- after 1.1.0\n\n## [1.1.0] - 2026-02-01\n- a new thing\n\n## [1.0.0] - 2026-01-01\n- first release\n' > "$ckw_u/CHANGELOG.md" \
  && ckw_g "$ckw_u" commit -q -am adds2 && git -C "$ckw_u" push -q origin adds2 2>/dev/null || { bad "SC-003: the stale-clone fixture"; x_fail=1; }
ckw_h5="$(git -C "$ckw_u" rev-parse adds2)"
# the fixture is live: run in the clone itself, the same check fails (its CHANGELOG.md lacks [1.1.0])
git -C "$CKW_T/app" fetch -q origin 2>/dev/null
(cd "$CKW_T/app" && bash "$REPO/hooks/changelog-check.sh" placement --base origin/dev >/dev/null 2>&1) && { bad "SC-003: the stale clone must fail the check when run in the clone (the fixture is dead)"; x_fail=1; }
git -C "$CKW_T/app" update-ref refs/remotes/origin/dev "$(git -C "$CKW_T/app" rev-parse dev)"   # forget the fetch: automerge must make its own
ckw_s0="$(ckw_clone_state app)"
ckw_entry app HEF-5 11 adds2 "$ckw_h5" auto; ckw_pr 11 app adds2 "$ckw_h5"
ckw_auto "a correct PR with the shared clone behind origin/dev (SC-003)" app HEF-5 0 none "merged HEF-5"
[ "$(ckw_clone_state app)" = "$ckw_s0" ] || { bad "SC-003: the stale clone must not be fast-forwarded, checked out or reset (merge-check-worktree/FR-008)"; x_fail=1; }
! grep -qF '[1.1.0]' "$CKW_T/app/CHANGELOG.md" || { bad "SC-003: the stale clone's working tree must still lack [1.1.0]"; x_fail=1; }
[ "$x_fail" -eq 0 ] && ok "auto-merge fetches origin first and judges the PR's tree against it: a clone behind origin/dev (lacking [1.1.0]) passes a correct PR and is left exactly as it was (HEF-67 SC-003 merge-check-worktree/FR-002 FR-008)"

# --- SC-011: the grant pins the checks' tree ---------------------------------------------------------------------------
head_ "merge-check-worktree: a grant signed before check_tree no longer matches; a new grant does (HEF-67 SC-011)"
x_fail=0
jq -e '.check_tree == "worktree at the PR'"'"'s pinned head"' <<<"$(ckw_lg app merge-auto preview 2>/dev/null | sed '/^sha256: /d')" >/dev/null 2>&1 \
  || { bad "SC-011: merge-auto preview must pin check_tree (merge-check-worktree/FR-010)"; x_fail=1; }
ckw_o="$(ckw_lg app merge-auto preview 2>&1 >/dev/null)"
grep -qF "worktree of the PR's pinned head" <<<"$ckw_o" || { bad "SC-011: the preview note must say the checks run in a worktree of the PR's pinned head"; x_fail=1; }
ckw_gf="$HOME/.cache/hefesto/approvals/$(basename "$(sld "$CKW_T/app")")/merge-auto.json"
jq 'del(.check_tree)' "$ckw_gf" > "$CKW_T/g.json" && mv "$CKW_T/g.json" "$ckw_gf"   # what a pre-HEF-67 grant holds
ckw_o="$(ckw_lg app merge-by --explain 2>/dev/null)"
jq -e '.effective == "person" and (.reason | contains("no longer matches")) and (.reason | contains("checks'"'"' tree"))' <<<"$ckw_o" >/dev/null 2>&1 \
  || { bad "SC-011: a grant without check_tree must resolve to person, 'no longer matches … the checks' tree' (merge-check-worktree/FR-010) — got: $ckw_o"; x_fail=1; }
ckw_grant app; [ "$(ckw_lg app merge-by 2>/dev/null)" = auto ] || { bad "SC-011: a grant on the new preview must resolve to auto"; x_fail=1; }
[ "$x_fail" -eq 0 ] && ok "merge-auto preview pins check_tree and its note names the PR's worktree; a grant without it resolves to person ('no longer matches … the checks' tree'), a re-grant to auto (HEF-67 SC-011 merge-check-worktree/FR-010)"

# --- SC-021: the EXIT trap is chained, never replaced -------------------------------------------------------------------
head_ "merge-check-worktree: auto-merge chains its EXIT trap after a prior one and drops the tree before the merge (HEF-67 SC-021)"
x_fail=0; export CKW_PRIOR_MARK="$CKW_T/prior.mark"
printf '%s\n' 's/^  automerge_merge "\$e"$/  trap '"'"'touch "$CKW_PRIOR_MARK"'"'"' EXIT; automerge_merge "$e"/' > "$CKW_T/inj.sed"
ckw_mkmut ledger-automerge.sh "$CKW_T/inj.sed"
ckw_cfg app auto '["test ! -d {repo_path}"]'; ckw_grant app   # fails in any existing tree: an am_block exit after creation
ckw_branch "$CKW_T/app" sc21 - || { bad "SC-021: the PR branch"; x_fail=1; }
ckw_entry app HEF-6 12 sc21 "$(ckw_sha app sc21)" auto; ckw_pr 12 app sc21 "$(ckw_sha app sc21)"; rm -f "$CKW_PRIOR_MARK"
ckw_auto "a failing check after creation, with a prior EXIT trap (SC-021)" app HEF-6 3 ci "merge check failed"
[ -f "$CKW_PRIOR_MARK" ] || { bad "SC-021: the prior EXIT trap must still run on an am_block exit (merge-check-worktree/FR-004)"; x_fail=1; }
ckw_cfg app auto '["test -d {repo_path}"]'; ckw_grant app
ckw_entry app HEF-6 12 sc21 "$(ckw_sha app sc21)" auto; rm -f "$CKW_PRIOR_MARK" "$CKW_T/tree-at-merge.log"
ckw_auto "a passing check with a prior EXIT trap (SC-021)" app HEF-6 0 none "merged HEF-6"
[ "$(cat "$CKW_T/tree-at-merge.log" 2>/dev/null)" = absent ] || { bad "SC-021: the check worktree must be gone before gh pr merge runs — got: $(cat "$CKW_T/tree-at-merge.log" 2>/dev/null)"; x_fail=1; }
[ -f "$CKW_PRIOR_MARK" ] || { bad "SC-021: the prior EXIT trap must still run after a merge"; x_fail=1; }
unset CKW_LG CKW_PRIOR_MARK
[ "$x_fail" -eq 0 ] && ok "auto-merge's EXIT trap runs before a prior one and keeps it: an am_block after creation leaves no tree and the prior trap ran; on a pass the tree is gone before gh pr merge (HEF-67 SC-021 merge-check-worktree/FR-004)"
rm -rf -- "${ckw_at:?}"

# --- merge-check-worktree/FR-012: the CHANGELOG and the upgrade docs say what to do -------------------------------------
head_ "merge-check-worktree: the [Unreleased] entry and the upgrade paragraph name the re-grant and the idle upgrade (HEF-67 FR-012)"
# through the release before HEF-67 (10.0.1), never "the next heading": a release cut moves the entry under its own version
x_fail=0; ckw_un="$(sed -n '/^## \[Unreleased\]/,/^## \[10\.0\.1\]/p' "$REPO/CHANGELOG.md")"
for ckw_w in 'HEF-67' 'must now name `{repo_path}`' 're-grant once' 'upgrade with no' 'merge or train action taken' '--supersedes <aid>'; do
  grep -qF -- "$ckw_w" <<<"$ckw_un" || { bad "CHANGELOG.md [Unreleased] must say: $ckw_w (merge-check-worktree/FR-012)"; x_fail=1; }
done
grep -qF 'Upgrade with no merge or train action taken' "$REPO/docs/install.md" || { bad "docs/install.md must say to upgrade with no merge or train action taken (merge-check-worktree/FR-012)"; x_fail=1; }
for ckw_f in 'docs/quickstart.md|temporary worktree of the PR|reads the PR'"'"'s tree' 'docs/quickstart.pt-BR.md|worktree temporária do PR|lê a árvore do PR' \
  'docs/install.md|so a lane merge check must name it|reads the PR'"'"'s own files, as does a lane check'; do
  IFS='|' read -r ckw_f ckw_p1 ckw_p2 <<<"$ckw_f"
  grep -qF -- "$ckw_p1" "$REPO/$ckw_f" && grep -qF -- "$ckw_p2" "$REPO/$ckw_f" || { bad "$ckw_f must say {repo_path} is a worktree of the PR and what an --unsandboxed-command check reads (merge-check-worktree/FR-011)"; x_fail=1; }
done
[ "$x_fail" -eq 0 ] && ok "CHANGELOG [Unreleased] names the {repo_path} rule, the one re-grant, the idle upgrade and --supersedes; install.md's upgrade paragraph and both quickstarts carry the worktree wording (HEF-67 merge-check-worktree/FR-011 FR-012)"
