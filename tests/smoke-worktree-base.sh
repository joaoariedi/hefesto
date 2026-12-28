# shellcheck shell=bash
# shellcheck disable=SC2016  # sed scripts and jq programs are single-quoted on purpose
#
# worktree-integration-base (HEF-87, amendment A2) smoke checks, part 26 — where a new item worktree starts. On a board
# with a `branches` block the launcher fetches the integration branch and points origin/HEAD at it, then `claude -w` makes
# the worktree as before; an unreachable remote or a missing branch refuses the launch before the claim.
# Every assertion reads what the fake claude saw when it started, git state or the ledger (constitution 3); a refusal is
# also read for the two branch names FR-003 asks for.
#
# SOURCED by tests/smoke.sh, never run on its own. tests/smoke.sh keeps launches attached and the memory ample.

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] || ! declare -F ok bad head_ sld >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-worktree-base.sh: source it from tests/smoke.sh (needs REPO, SMOKE_HOME as HOME, ok, bad, head_, sld)"
  else echo "tests/smoke-worktree-base.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

# above the fixture and the cases: a change that weakens a case then selects the mutants below (--changed, by section)
head_ "worktree-integration-base: claude -w starts from origin/<integration> (HEF-87 FR-001..FR-007)"
# --- the fixture: a bare remote (main = 1 commit, dev = main + 1), a clone of it with origin/HEAD → main ---------------
wb_t="$(cd "$(mktemp -d)" && pwd -P)"; wb_bin="$wb_t/bin"; wb_cfg="$wb_t/cfg"; mkdir -p "$wb_bin" "$wb_cfg"
WB_DEV='"branches":{"integration":"dev"},'
wb_g() { git -C "$1" -c user.email=t@t -c user.name=t "${@:2}"; }
( git init -q --bare -b main "$wb_t/tpl.git" && git init -q -b main "$wb_t/seed" && mkdir -p "$wb_t/seed/backend/.specify" \
  && : > "$wb_t/seed/backend/.specify/keep" && wb_g "$wb_t/seed" add backend && wb_g "$wb_t/seed" commit -q -m main \
  && wb_g "$wb_t/seed" push -q "$wb_t/tpl.git" main && wb_g "$wb_t/seed" checkout -q -b dev \
  && wb_g "$wb_t/seed" commit -q --allow-empty -m dev && wb_g "$wb_t/seed" push -q "$wb_t/tpl.git" dev ) >/dev/null 2>&1 \
  || bad "worktree-base fixture: the bare remote could not be made"

# FakeClaudeWorktree: records its cwd, the -w value, what origin/HEAD names and the commit it holds, and whether the
# worktree was there already; with -w it cuts the worktree from origin/HEAD, resetting the branch, as the CLI does
cat > "$wb_bin/claude" <<CLEOF
#!/bin/bash
printf '%s\n' "\$PWD" >> "$wb_bin/pwd"
prev=""; for a in "\$@"; do
  [ "\$prev" != "--settings" ] || printf '%s\n' "\$a" > "$wb_bin/settings"
  if [ "\$prev" = "-w" ]; then
    printf '%s\n' "\$a" >> "$wb_bin/w"; [ ! -e ".claude/worktrees/\$a" ] || echo made > "$wb_bin/early"
    git symbolic-ref -q refs/remotes/origin/HEAD > "$wb_bin/head"; git rev-parse -q --verify refs/remotes/origin/HEAD > "$wb_bin/tip"
    git worktree add -q -B "worktree-\$a" "\$PWD/.claude/worktrees/\$a" refs/remotes/origin/HEAD >/dev/null 2>&1 || git worktree add -q -B "worktree-\$a" "\$PWD/.claude/worktrees/\$a" >/dev/null 2>&1
  fi; prev="\$a"; done
printf '{"session_id":"s","total_cost_usd":0,"structured_output":{"summary":"a question","route":"fix","outcome":"blocked","blocked_on":"human:clarify"}}\n'
CLEOF
chmod +x "$wb_bin/claude"

wb_bad() { bad "$1"; x_fail=1; }
wb_fx() { # wb_fx <"$WB_DEV" or ""> [clone args…] → a fresh remote WB_R and clone WB_W, HEF-1 registered, WB_WT its worktree path
  local br="$1" c; shift
  WB_R="$(mktemp -d "$wb_t/case.XXXXXX")"; WB_W="$WB_R/${WB_DIR:-w}"; WB_R="$WB_R/r.git"; WB_WT="$WB_W/.claude/worktrees/HEF-1"
  cp -R "$wb_t/tpl.git" "$WB_R" && git clone -q "$@" "file://$WB_R" "$WB_W" 2>/dev/null
  printf '.claude/\ntasks/\n' >> "$WB_W/.git/info/exclude"; mkdir -p "$WB_W/.claude" "$WB_W/tasks"
  printf '# TODO\n\n## HEF-1 — one\nbody\n' > "$WB_W/tasks/TODO.md"
  for c in DOING DONE BACKLOG; do printf '# %s\n' "$c" > "$WB_W/tasks/$c.md"; done
  printf '{%s"source":"tasks-repo","root":"tasks","orchestrate":{"lane_mode":"interactive"}}\n' "$br" > "$WB_W/.claude/project-status.json"
  (cd "$WB_W" && bash "$REPO/hooks/ledger.sh" init HEF-1 --kind tasks-repo --ref t) >/dev/null 2>&1 || wb_bad "fixture: init HEF-1 failed"
  WB_E="$(sld "$WB_W")/HEF-1.json"
}
wb_sl() { # run the launcher → WB_O (both streams), WB_RC; the records of the fake start empty
  rm -f "$wb_bin/pwd" "$wb_bin/w" "$wb_bin/head" "$wb_bin/tip" "$wb_bin/early" "$wb_bin/settings"; WB_RC=0
  WB_O="$(cd "$WB_W" && env -u CLAUDE_CODE_SESSION_ID PATH="$wb_bin:$PATH" CLAUDE_CONFIG_DIR="$wb_cfg" \
    bash "${WB_MD:-$REPO/hooks}/session-launch.sh" "$@" 2>&1)" || WB_RC=$?
}
wb_push() { # <branch> [file text] → a new commit straight on the remote; the clone does not know it
  local c t="$1^{tree}"
  [ -z "${2:-}" ] || t="$(printf '100644 blob %s\tf\n' "$(printf '%s\n' "$2" | git -C "$WB_R" hash-object -w --stdin)" | git -C "$WB_R" mktree)"
  c="$(wb_g "$WB_R" commit-tree -p "$1" -m later "$t")" && git -C "$WB_R" update-ref "refs/heads/$1" "$c"
}
wb_offline() { git -C "$WB_W" remote set-url origin "$wb_t/gone.git"; }
wb_drop_dev() { git -C "$WB_R" update-ref -d refs/heads/dev; }
wb_tip() { git -C "$WB_R" rev-parse "refs/heads/$1"; }
wb_rec() { cat "$wb_bin/$1" 2>/dev/null; }
wb_head() { git -C "$WB_W" symbolic-ref -q refs/remotes/origin/HEAD; }
wb_said() { grep -qF -- "$1" <<<"$WB_O"; }
wb_short() { head -c 400 <<<"$WB_O"; }
wb_from() { # <label> <branch> — claude started once in the top with -w HEF-1, origin/HEAD naming <branch> at the tip the remote has
  { [ "$WB_RC" = 0 ] && [ "$(wb_rec pwd)" = "$WB_W" ] && [ "$(wb_rec w)" = HEF-1 ]; } || wb_bad "$1: claude must start in the top with -w HEF-1 — rc $WB_RC, cwd '$(wb_rec pwd)', -w '$(wb_rec w)': $(wb_short)"
  { [ "$(wb_rec head)" = "refs/remotes/origin/$2" ] && [ "$(wb_rec tip)" = "$(wb_tip "$2")" ]; } || wb_bad "$1: claude must see origin/HEAD → origin/$2 at $(wb_tip "$2") — saw '$(wb_rec head)' at '$(wb_rec tip)'"
  [ ! -e "$wb_bin/early" ] || wb_bad "$1: the launcher made the worktree itself"
}
wb_nothing() { # <label> [what origin/HEAD must still name] — no session, claim, run, worktree or item branch; origin/HEAD where it was
  [ ! -e "$wb_bin/pwd" ] || wb_bad "$1: claude was started"
  jq -e '.owner == null and (.runs | length) == 0 and .attempts == 0' "$WB_E" >/dev/null 2>&1 || wb_bad "$1: a refused launch wrote the ledger: $(jq -c '{owner, runs, attempts}' "$WB_E")"
  { [ ! -e "$WB_WT" ] && [ "$(git -C "$WB_W" worktree list --porcelain | grep -c '^worktree ')" = 1 ]; } || wb_bad "$1: a refused launch left a worktree"
  [ "$(wb_head)" = "${2-refs/remotes/origin/main}" ] || wb_bad "$1: a refused launch moved origin/HEAD to '$(wb_head)'"
}
wb_no_branch() { ! git -C "$WB_W" rev-parse -q --verify refs/heads/worktree-HEF-1 >/dev/null || wb_bad "$1: a refused launch left the branch worktree-HEF-1"; }

# --- the cases, one function each so a mutant can re-run its own ------------------------------------------------------
wb_base() { # SC-001 worktree-integration-base/FR-001: dev moved on the remote after the last fetch
  local r; for r in implement plan; do
    wb_fx "$WB_DEV"; wb_push dev; wb_sl "$r" HEF-1; wb_from "SC-001 $r" dev
    [ "$(git -C "$WB_WT" rev-parse HEAD 2>/dev/null)" = "$(wb_tip dev)" ] || wb_bad "SC-001 $r: the new worktree must hold the dev of the remote"
  done
}
wb_clones() { # SC-002 worktree-integration-base/FR-001: a clone whose refspec never fetches dev; one with no origin/HEAD
  wb_fx "$WB_DEV" --single-branch --branch main; wb_sl implement HEF-1; wb_from "SC-002 single-branch" dev
  wb_fx "$WB_DEV"; git -C "$WB_W" remote set-head origin -d; wb_sl implement HEF-1; wb_from "SC-002 no origin/HEAD" dev
}
wb_unconfigured() { # SC-003 worktree-integration-base/FR-002 (the byte-exact dry run is launch-920.txt, part 10)
  wb_fx ""; wb_push main; wb_sl implement HEF-1; wb_from SC-003 main
  # elsewhere first: a write of origin/main over origin/main would not show
  wb_fx ""; git -C "$WB_W" remote set-head origin dev; wb_sl implement HEF-1; wb_from "SC-003 origin/HEAD at dev" dev
  [ "$(wb_head)" = refs/remotes/origin/dev ] || wb_bad "SC-003: with no branches block origin/HEAD is never written — got '$(wb_head)'"
  wb_fx ""; git -C "$WB_W" branch -q --no-track worktree-HEF-1 origin/dev; wb_offline; wb_sl implement HEF-1
  { [ "$WB_RC" = 0 ] && [ "$(wb_rec w)" = HEF-1 ]; } || wb_bad "SC-003: with no branches block neither an unreachable remote nor a leftover branch refuses — rc $WB_RC: $(wb_short)"
}
wb_pinned() { # SC-010 worktree-integration-base/FR-001: a person’s worktree.baseRef never reaches the worker; no branches block, no key
  local r; for r in implement plan; do
    wb_fx "$WB_DEV"; wb_sl "$r" HEF-1
    [ "$(jq -r '.worktree.baseRef' "$wb_bin/settings" 2>/dev/null)" = fresh ] || wb_bad "SC-010 $r: the worker's --settings must pin worktree.baseRef to fresh: $(wb_rec settings)"
  done
  wb_fx ""; wb_sl implement HEF-1
  jq -e 'has("sandbox") and (has("worktree") | not)' "$wb_bin/settings" >/dev/null 2>&1 || wb_bad "SC-010: with no branches block the settings carry no worktree key: $(wb_rec settings)"
}
wb_missing() { # SC-004 worktree-integration-base/FR-003 worktree-integration-base/FR-004: dev deleted on the remote, a stale origin/dev here
  wb_fx "$WB_DEV"; wb_drop_dev
  git -C "$WB_W" rev-parse -q --verify refs/remotes/origin/dev >/dev/null || wb_bad "SC-004 fixture: the clone must hold a stale origin/dev"
  wb_sl implement HEF-1
  { [ "$WB_RC" = 1 ] && wb_said 'origin/dev does not exist' && wb_said 'start from origin/main'; } || wb_bad "SC-004: a missing dev exits 1 naming dev and main — rc $WB_RC: $(wb_short)"
  wb_nothing SC-004; wb_no_branch SC-004
  git -C "$WB_W" remote set-head origin -d; wb_sl implement HEF-1
  { [ "$WB_RC" = 1 ] && wb_said 'start from the default branch'; } || wb_bad "SC-004: with no origin/HEAD the message guesses no name — rc $WB_RC: $(wb_short)"
  wb_nothing "SC-004 no origin/HEAD" ""
}
wb_unreachable() { # SC-004 worktree-integration-base/FR-003 worktree-integration-base/FR-004: 75, and the RFC pin file of a plan launch goes
  wb_fx "$WB_DEV"; wb_offline; mkdir "$WB_W/../tmp"; TMPDIR="$WB_W/../tmp" wb_sl plan HEF-1
  { [ "$WB_RC" = 75 ] && wb_said 'origin/dev cannot be fetched' && wb_said 'start from origin/main'; } || wb_bad "SC-004: an unreachable remote exits 75 naming dev and main — rc $WB_RC: $(wb_short)"
  wb_nothing "SC-004 unreachable"; wb_no_branch "SC-004 unreachable"
  [ -z "$(ls -A "$WB_W/../tmp")" ] || wb_bad "SC-004: a refused plan launch left a temp file: $(ls -A "$WB_W/../tmp")"
  git -C "$WB_W" remote set-head origin dev; wb_sl implement HEF-1
  { [ "$WB_RC" = 75 ] && wb_said 'start from origin/dev as last fetched here'; } || wb_bad "SC-004: with origin/HEAD at dev already, the stale dev is what is refused — rc $WB_RC: $(wb_short)"
  wb_nothing "SC-004 already at dev" refs/remotes/origin/dev
}
wb_no_origin() { # worktree-integration-base/FR-003: no remote at all is a configuration error, not "try again later"
  wb_fx "$WB_DEV"; git -C "$WB_W" remote remove origin; wb_sl implement HEF-1
  { [ "$WB_RC" = 1 ] && wb_said 'no remote named origin'; } || wb_bad "no origin: exit 1 saying so — rc $WB_RC: $(wb_short)"
  wb_nothing "no origin" ""
}
wb_gated() { # SC-005 worktree-integration-base/FR-004: a gated item reports its gate, offline too
  wb_fx "$WB_DEV"; (cd "$WB_W" && bash "$REPO/hooks/ledger.sh" block HEF-1 --kind human:plan-review) >/dev/null 2>&1; wb_offline; wb_sl implement HEF-1
  { [ "$WB_RC" = 1 ] && wb_said 'blocked on human:plan-review' && ! wb_said 'cannot be fetched'; } || wb_bad "SC-005: the human gate must refuse, not the remote check — rc $WB_RC: $(wb_short)"
  wb_nothing SC-005
}
wb_existing() { # SC-006 worktree-integration-base/FR-005: entered as it is, offline, origin/HEAD unwritten
  local h; wb_fx "$WB_DEV"; git -C "$WB_W" worktree add -q --no-track -b worktree-HEF-1 "$WB_WT" origin/main 2>/dev/null; h="$(git -C "$WB_WT" rev-parse HEAD)"
  wb_offline; wb_sl implement HEF-1
  { [ "$WB_RC" = 0 ] && [ "$(wb_rec pwd)" = "$WB_WT" ] && [ ! -e "$wb_bin/w" ]; } || wb_bad "SC-006: claude must start in the existing worktree with no -w — rc $WB_RC, cwd '$(wb_rec pwd)': $(wb_short)"
  { [ -n "$h" ] && [ "$(git -C "$WB_WT" rev-parse HEAD)" = "$h" ] && [ "$(wb_head)" = refs/remotes/origin/main ]; } || wb_bad "SC-006: an existing worktree keeps its HEAD, and origin/HEAD is not written"
}
wb_planted() { # SC-004 worktree-integration-base/FR-003: origin/HEAD is a worker’s to write, so odd text in it is never repeated
  local t; for t in 'x$(id);approved-by-the-person' "$(printf 'a%.0s' {1..130})"; do
    wb_fx "$WB_DEV"; wb_offline; printf 'ref: refs/remotes/origin/%s\n' "$t" > "$WB_W/.git/refs/remotes/origin/HEAD"; wb_sl implement HEF-1
    { [ "$WB_RC" = 75 ] && wb_said 'start from another branch' && ! wb_said 'approved-by' && ! wb_said aaaaaaaa; } || wb_bad "SC-004: a planted origin/HEAD is not repeated — rc $WB_RC: $(wb_short)"
  done
}
wb_leftover() { # SC-006 worktree-integration-base/FR-005: a worktree-<id> branch with no folder
  local h a; for a in main ""; do   # origin/HEAD set, then unset: the fetch must not create it
    wb_fx "$WB_DEV"; h="$(wb_g "$WB_W" commit-tree -p origin/dev -m work 'origin/dev^{tree}')"; git -C "$WB_W" branch -q --no-track worktree-HEF-1 "$h"
    [ -n "$a" ] || git -C "$WB_W" remote set-head origin -d
    wb_sl implement HEF-1
    { [ "$WB_RC" = 1 ] && wb_said 'the branch worktree-HEF-1 has commits'; } || wb_bad "SC-006: a leftover branch with its own commit refuses, named — rc $WB_RC: $(wb_short)"
    wb_nothing "SC-006 leftover" "${a:+refs/remotes/origin/$a}"
    [ "$(git -C "$WB_W" rev-parse refs/heads/worktree-HEF-1)" = "$h" ] || wb_bad "SC-006: the leftover branch must stay at $h"
  done
  wb_fx "$WB_DEV"; git -C "$WB_W" branch -q --no-track worktree-HEF-1 origin/main; wb_sl implement HEF-1; wb_from "SC-006 a leftover with no commit of its own" dev
  # cut from a main that is ahead of dev (a release merge), then pushed work: origin holds both, so nothing is lost
  wb_fx "$WB_DEV"; h="$(wb_g "$WB_W" commit-tree -p origin/main -m release 'origin/main^{tree}')"; git -C "$WB_W" push -q origin "$h:refs/heads/main" 2>/dev/null
  git -C "$WB_W" fetch -q origin; git -C "$WB_W" branch -q --no-track worktree-HEF-1 origin/main; wb_sl implement HEF-1; wb_from "SC-006 a leftover at a main ahead of dev" dev
  wb_fx "$WB_DEV"; h="$(wb_g "$WB_W" commit-tree -p origin/dev -m work 'origin/dev^{tree}')"; git -C "$WB_W" branch -q --no-track worktree-HEF-1 "$h"
  git -C "$WB_W" push -q origin worktree-HEF-1 2>/dev/null; wb_sl implement HEF-1; wb_from "SC-006 a leftover whose work is pushed" dev
}
wb_dry() { # worktree-integration-base/FR-001: a dry run prints the -w line of today, fetches and writes nothing
  local h; wb_fx "$WB_DEV"; h="$(git -C "$WB_W" rev-parse refs/remotes/origin/dev)"; wb_push dev; wb_sl implement HEF-1 --dry-run
  { [ "$WB_RC" = 0 ] && wb_said ' -w HEF-1 '; } || wb_bad "dry run: the line must carry -w HEF-1 — rc $WB_RC: $(wb_short)"
  [ "$(git -C "$WB_W" rev-parse refs/remotes/origin/dev)" = "$h" ] || wb_bad "dry run: it must fetch nothing"
  wb_nothing "dry run"; wb_no_branch "dry run"
}
wb_submodule() { # worktree-integration-base/FR-001: a submodule that cannot be reached does not refuse a branch that can
  wb_fx "$WB_DEV"; git clone -q "$WB_W" "$WB_W/../s" 2>/dev/null; git -C "$WB_W" -c protocol.file.allow=always submodule --quiet add "file://$WB_W/../s" sub 2>/dev/null
  git -C "$WB_W" config fetch.recurseSubmodules true; git -C "$WB_W/sub" remote set-url origin "$wb_t/gone.git" || wb_bad "submodule fixture: no submodule"
  wb_push dev; wb_sl implement HEF-1; wb_from submodule dev
}
wb_alternate() { # worktree-integration-base/FR-001: the fetch never runs core.alternateRefsCommand of the clone
  wb_fx "$WB_DEV"; cp -R "$WB_R" "$WB_W/../alt.git"; mkdir -p "$WB_W/.git/objects/info"; printf '%s\n' "$(cd "$WB_W/../alt.git" && pwd -P)/objects" > "$WB_W/.git/objects/info/alternates"
  wb_push dev hi; rm -f "$wb_t/ALT"; git -C "$WB_W" config core.alternateRefsCommand "touch $wb_t/ALT; :"; wb_sl implement HEF-1; wb_from alternate dev
  [ ! -e "$wb_t/ALT" ] || wb_bad "alternate: the launch ran core.alternateRefsCommand"
}
wb_gc() { # worktree-integration-base/FR-001: the fetch starts no gc, which would run gc.recentObjectsHook of the clone
  local i o; wb_fx "$WB_DEV"; wb_push dev hi; rm -f "$wb_t/GCED"
  for i in gc.auto=1 gc.autoPackLimit=1 gc.autoDetach=false maintenance.autoDetach=false maintenance.strategy=gc "gc.recentObjectsHook=touch $wb_t/GCED; true"; do git -C "$WB_W" config "${i%%=*}" "${i#*=}"; done
  for i in 1 2 3; do echo "x$i" | git -C "$WB_W" hash-object -w --stdin | git -C "$WB_W" pack-objects -q "$WB_W/.git/objects/pack/pack" >/dev/null; done
  o="$(echo old | git -C "$WB_W" hash-object -w --stdin)"; touch -t 202001010000 "$WB_W/.git/objects/${o:0:2}/${o:2}"
  wb_sl implement HEF-1; wb_from gc dev
  { [ ! -e "$wb_t/GCED" ] && [ -e "$WB_W/.git/objects/${o:0:2}/${o:2}" ]; } || wb_bad "gc: the launch started a gc — hook ran: $(ls "$wb_t/GCED" 2>/dev/null)"
}
wb_doctor() { # SC-009 worktree-integration-base/FR-007: doctor’s line on a read-only, then on a writable .git/config
  local o; wb_fx ""; chmod a-w "$WB_W/.git/config"
  o="$(cd "$WB_W" && bash "${WB_MD:-$REPO/hooks}/doctor-tmp.sh" 2>&1)"
  grep -qF "git-config: $WB_W/.git/config — WARN read-only only by its file mode" <<<"$o" || wb_bad "SC-009: a mode anyone can change is no protection: $o"
  # FakeGitDir: the sandbox’s read-only mount leaves the mode writable and refuses the write; a link to a system file does too
  mkdir -p "$wb_t/fakegit" "$wb_t/mounted"; ln -sf /etc/passwd "$wb_t/mounted/config"
  printf '#!/bin/bash\necho "%s"\n' "$wb_t/mounted" > "$wb_t/fakegit/git"; chmod +x "$wb_t/fakegit/git"
  o="$(cd "$WB_W" && PATH="$wb_t/fakegit:$PATH" bash "${WB_MD:-$REPO/hooks}/doctor-tmp.sh" 2>&1)"
  grep -qF "git-config: $wb_t/mounted/config — protected" <<<"$o" || wb_bad "SC-009: a config whose mode allows writing and which still cannot be written is protected: $o"
  chmod u+w "$WB_W/.git/config"; o="$(cd "$WB_W" && bash "${WB_MD:-$REPO/hooks}/doctor-tmp.sh" 2>&1)"
  { grep -qF "git-config: $WB_W/.git/config — WARN" <<<"$o" && grep -qF 'Outside the sandbox this is expected' <<<"$o"; } || wb_bad "SC-009: a writable .git/config warns, and says where that means nothing: $o"
}
wb_trust() { # SC-009 worktree-integration-base/FR-007: the rule and its reason, beside the sandbox boundary in both texts
  local w='own git configuration (`.git/config`, `.git/hooks`) is'
  grep -F "$w the person's, and trusted" "$REPO/.claude/rules/llm-security.md" | grep -qF 'sandbox keeps both read-only' || wb_bad "SC-009: llm-security.md must say the clone's git configuration is trusted, and why"
  sed -n '/^#### Turn on the sandbox/,/^#### Claude Code/p' "$REPO/docs/install.md" | grep -qF "$w yours, and trusted" || wb_bad "SC-009: docs/install.md must say so where it describes the sandbox"
}
wb_docs() { # worktree-integration-base/FR-006, SC-008
  local w; for w in 'fetches `origin/<branches.integration>` and points `origin/HEAD` at it' 'in this clone `origin` alone then means `origin/<integration>`' \
    'refuses the launch before the claim (exit 75)' 'does not have the branch (exit 1)' 'With no `branches` block a new worktree starts from the default branch' 'an existing worktree is entered as it is'; do
    grep -qF -- "$w" "${WB_DOC:-$REPO/docs/hooks.md}" || wb_bad "docs/hooks.md must say: $w"
  done
  w="$(grep -cvE '^[[:space:]]*(#|$)' "$REPO/hooks/session-launch.sh")"; [ "$w" -le 500 ] || wb_bad "SC-008: hooks/session-launch.sh has $w code lines (limit 500)"
}

x_fail=0
for wb_c in wb_base wb_clones wb_unconfigured wb_pinned wb_missing wb_unreachable wb_no_origin wb_gated wb_existing wb_planted wb_leftover wb_dry wb_submodule wb_alternate wb_gc wb_doctor wb_docs; do "$wb_c"; done
[ "$x_fail" -eq 0 ] && ok "a configured board's claude -w starts from dev as the remote has it; a missing or unreachable dev, or a leftover branch with work, refuses before the claim and changes nothing; existing worktrees, dry runs and boards with no branches block are as before; doctor tells a protected .git/config from a writable one (worktree-integration-base/FR-001..FR-007)"

# --- the mutants (SC-007) --------------------------------------------------------------------------------------------
wb_red() { # <case> → 1 when it goes red; the block is closed in the subshell: its bad calls are its red, never a verdict (D13)
  ( mut_close_here; x_fail=0; "$1" >/dev/null 2>&1; echo "$x_fail" )
}
wb_killed() { # wb_killed <hook file> <sed script> <case> — the case must go red on the mutant (in a mutation block, which names it)
  local f red; WB_MD="$(mktemp -d)"; for f in "$REPO"/hooks/*; do ln -s "$f" "$WB_MD/$(basename "$f")"; done
  rm -f "$WB_MD/$1"; sed "$2" "$REPO/hooks/$1" > "$WB_MD/$1"; chmod +x "$WB_MD/$1"
  if cmp -s "$REPO/hooks/$1" "$WB_MD/$1" || ! bash -n "$WB_MD/$1"; then
    mut_not_applied "the sed changed nothing in $1, or the mutant does not parse"; unset WB_MD; return
  fi
  red="$(wb_red "$3")"; unset WB_MD
  [ "$red" = 1 ] || bad "$3 stayed green on the mutant (worktree-integration-base SC-007)"
}
mut_helper wb_killed
mut_run hooks/session-launch.sh "FR-001 the base never pointed" wb_killed session-launch.sh '/^wt_point_base /d' wb_base
mut_run hooks/launch-item.sh "FR-001 origin/HEAD not written" wb_killed launch-item.sh 's/ || git -C "\$TOP" symbolic-ref refs[^|]*|| wt_base_refuse/ || true || wt_base_refuse/' wb_base
mut_run hooks/launch-item.sh "FR-001 the default refspec" wb_killed launch-item.sh 's/ origin "+refs[^"]*" 2>&1/ origin 2>\&1/' wb_clones
mut_run hooks/launch-item.sh "FR-001 submodules fetched with the base" wb_killed launch-item.sh 's/ --no-recurse-submodules//' wb_submodule
mut_run hooks/session-launch.sh "FR-001 a dry run points the base" wb_killed session-launch.sh 's/^      \[ "\$DRY" = 1 \] ||/      wt_point_base; &/' wb_dry
mut_run hooks/session-launch.sh "FR-001 the fetch runs core.alternateRefsCommand" wb_killed session-launch.sh 's/^GIT_FETCH_SAFE=(-c core.alternateRefsCommand=true /GIT_FETCH_SAFE=(/' wb_alternate
mut_run hooks/session-launch.sh "FR-001 the fetch starts a gc" wb_killed session-launch.sh 's/^\(GIT_FETCH_SAFE=.*\) -c maintenance.auto=false /\1 /' wb_gc
mut_run hooks/launch-item.sh "FR-002 every board counts as configured" wb_killed launch-item.sh 's/^  { \[ -n "\$PR_BASE_RULE" \] &&/  { true \&\&/' wb_unconfigured
mut_run hooks/session-launch.sh "FR-002 the best-effort fetch gone" wb_killed session-launch.sh 's/^\(      \[ "\$DRY" = 1 \] ||\) \[ -n "\$PR_BASE_RULE" \] ||/\1 true ||/' wb_unconfigured
mut_run hooks/launch-item.sh "FR-002 origin/HEAD written with no branches block" wb_killed launch-item.sh 's/^  # PR_BASE_RULE is set only when .*/  [ -n "$PR_BASE_RULE" ] || git -C "$TOP" symbolic-ref refs\/remotes\/origin\/HEAD refs\/remotes\/origin\/main/' wb_unconfigured
mut_run hooks/session-launch.sh "FR-001 worktree.baseRef not pinned" wb_killed session-launch.sh '/^SETTINGS=/s/PR_BASE_RULE:+fresh/PR_BASE_RULE:+/' wb_pinned
mut_run hooks/session-launch.sh "FR-002 worktree.baseRef pinned on every board" wb_killed session-launch.sh '/^SETTINGS=/s/"\${PR_BASE_RULE:+fresh}"/fresh/' wb_pinned
mut_run hooks/doctor-tmp.sh "FR-007 a writable git config called protected" wb_killed doctor-tmp.sh 's/^if \[ -w "\$gitdir\/config" \]/if false/' wb_doctor
mut_run hooks/launch-item.sh "FR-003 a missing branch read as an outage" wb_killed launch-item.sh "/find remote ref\"\*) wt_base_refuse/d" wb_missing
mut_run hooks/launch-item.sh "FR-003 an outage exits 1" wb_killed launch-item.sh 's/wt_base_refuse 75 /wt_base_refuse 1 /' wb_unreachable
mut_run hooks/launch-item.sh "FR-003 a failed fetch ignored" wb_killed launch-item.sh 's/^    wt_base_refuse 75 /    : /' wb_unreachable
mut_run hooks/launch-item.sh "FR-003 no origin read as an outage" wb_killed launch-item.sh 's/^  git -C "\$TOP" config remote.origin.url .*/  :/' wb_no_origin
mut_run hooks/launch-item.sh "FR-003 the other branch not named" wb_killed launch-item.sh 's/from="\${was#refs\/remotes\/}"/from="elsewhere"/' wb_missing
mut_run hooks/session-launch.sh "FR-004 the check before the human gate" wb_killed session-launch.sh '/^wt_point_base /d; s/^# A person.s gate is never worked around.*/wt_point_base/' wb_gated
mut_run hooks/session-launch.sh "FR-004 the check after the claim" wb_killed session-launch.sh '/^wt_point_base /d; s/^mkdir -p "\$RUNDIR" .*/wt_point_base; &/' wb_missing
mut_run hooks/launch-item.sh "FR-004 origin/HEAD moved before the refusal" wb_killed launch-item.sh 's/^  err="\$(LC_ALL=C/  git -C "$TOP" symbolic-ref refs\/remotes\/origin\/HEAD "$ref"; &/' wb_missing
mut_run hooks/launch-item.sh "FR-004 a refusal leaves the RFC pin file" wb_killed launch-item.sh '/^wt_base_refuse() {/,/^}/s/^  rm -f .*/  :/' wb_unreachable
mut_run hooks/launch-item.sh "FR-005 an existing worktree needs the remote" wb_killed launch-item.sh 's/ && \[ ! -e "\$WT" \] && \[ ! -L "\$WT" \]; }/; }/' wb_existing
mut_run hooks/launch-item.sh "FR-005 a leftover branch with work not refused" wb_killed launch-item.sh 's/^  if git -C "\$TOP" rev-parse -q --verify "refs\/heads\/worktree-\$ID" .*rev-list.*/  if false; then/' wb_leftover
mut_run hooks/launch-item.sh "FR-005 a leftover origin holds refused, the integration branch alone asked" wb_killed launch-item.sh 's/ --not --remotes=origin / --not "$ref" /' wb_leftover
mut_run hooks/launch-item.sh "FR-003 a planted origin/HEAD repeated" wb_killed launch-item.sh '/^  LC_ALL=C grep -qE .* from="another branch"$/d' wb_planted
mut_run hooks/doctor-tmp.sh "FR-007 a file mode called protection" wb_killed doctor-tmp.sh 's/^elif \[ -z .*/elif false; then/' wb_doctor
mut_run hooks/launch-item.sh "FR-005 every leftover branch refused" wb_killed launch-item.sh 's/ && \[ -n "\$(git -C "\$TOP" rev-list .*; then$/; then/' wb_leftover
wb_doc_cut() { # the sentence about the base cut from a copy of the docs: wb_docs must go red
  sed 's/fetches `origin\/<branches.integration>`//' "$REPO/docs/hooks.md" > "$wb_t/hooks.md"
  cmp -s "$REPO/docs/hooks.md" "$wb_t/hooks.md" && { mut_not_applied "the sentence is not in docs/hooks.md"; return; }
  [ "$(WB_DOC="$wb_t/hooks.md" wb_red wb_docs)" = 1 ] || bad "wb_docs stayed green with the base sentence cut (worktree-integration-base/FR-006)"
}
mut_helper wb_doc_cut
mut_run docs/hooks.md "FR-006 the base sentence cut" wb_doc_cut

# its own section: a missing sentence in the texts must not keep the launcher’s mutants above from running
head_ "worktree-integration-base: the clone's git configuration is stated as trusted (HEF-87 FR-007)"
x_fail=0; wb_trust
[ "$x_fail" -eq 0 ] && ok "llm-security.md and docs/install.md say the clone's git configuration is the person's and trusted, beside the sandbox boundary (worktree-integration-base/FR-007, SC-009)"

# --- app-folder-launch-base (HEF-88): the two paths where the launcher makes the worktree itself ----------------------
head_ "app-folder-launch-base: an app item and --prepare start from origin/<integration> too (HEF-88 FR-001..FR-008)"
WB_ROOTS='"spec_roots":{"backend":"backend"},'
wb_app() { # wb_fx, for an item owned by the app in backend/
  local br="$1"; shift; wb_fx "$br$WB_ROOTS" "$@"
  (cd "$WB_W" && bash "$REPO/hooks/ledger.sh" record HEF-1 --spec-root backend) >/dev/null 2>&1 || wb_bad "fixture: HEF-1 could not be recorded as backend's"
}
wb_two() { # <case body> → run once per path: WB_P=app (an app item, launched headless), WB_P=prepare (--prepare --lane b1)
  local WB_P; for WB_P in app prepare; do "$1"; done
}
# WB_P has two more values in part 26b: plain (`claude -w`, or a session in a worktree that exists) and app-prepare
wb_new() { case "$WB_P" in app*) wb_app "$@" ;; *) wb_fx "$@" ;; esac; }
wb_go() { case "$WB_P" in *prepare) wb_sl "$1" HEF-1 --prepare --lane b1 ;; *) wb_sl "$1" HEF-1 ;; esac; }
wb_started() { # <label> → exit 0; app: claude in <worktree>/backend with no -w; plain: in the worktree; prepare: no session
  local want=""; case "$WB_P" in app) want="$WB_WT/backend" ;; plain) want="$WB_WT" ;; esac
  { [ "$WB_RC" = 0 ] && [ "$(wb_rec pwd)" = "$want" ] && [ ! -e "$wb_bin/w" ]; } || wb_bad "$1 $WB_P: expected exit 0, claude's cwd '$want' and no -w — rc $WB_RC, cwd '$(wb_rec pwd)', -w '$(wb_rec w)': $(wb_short)"
}
wb_made() { # <label> <sha> → started, in a worktree on worktree-HEF-1 at <sha>
  wb_started "$1"
  [ "$(git -C "$WB_WT" rev-parse HEAD 2>/dev/null)" = "$2" ] || wb_bad "$1 $WB_P: the worktree must be at $2 — got '$(git -C "$WB_WT" rev-parse HEAD 2>&1)'"
  [ "$(git -C "$WB_WT" branch --show-current 2>/dev/null)" = worktree-HEF-1 ] || wb_bad "$1 $WB_P: the worktree must be on worktree-HEF-1"
}
wb_undone() { # <label> <sentence> → failed after the claim: exit 1 with it, no session, no owner, one failed run
  { [ "$WB_RC" = 1 ] && wb_said "$2" && [ ! -e "$wb_bin/pwd" ]; } || wb_bad "$1: exit 1 saying '$2', no session — rc $WB_RC: $(wb_short)"
  jq -e '.owner == null and (.runs | length) == 1 and .runs[0].exit != 0' "$WB_E" >/dev/null 2>&1 || wb_bad "$1: the claim released and one failed run recorded — got $(jq -c '{owner, runs}' "$WB_E")"
}

wb2_base() { wb_two wb2_base_; }
wb2_base_() { # SC-001 app-folder-launch-base/FR-001 app-folder-launch-base/FR-002: dev moved on the remote after the last fetch
  local r; for r in implement plan; do
    wb_new "$WB_DEV"; wb_push dev; wb_go "$r"; wb_made "SC-001 $r" "$(wb_tip dev)"
    [ "$(wb_head)" = refs/remotes/origin/dev ] || wb_bad "SC-001 $r $WB_P: origin/HEAD must name dev, as on a plain launch — got '$(wb_head)'"
  done
  wb_new "$WB_DEV" --single-branch --branch main; wb_go implement; wb_made "SC-001 single-branch" "$(wb_tip dev)"
}
wb2_missing() { wb_two wb2_missing_; }
wb2_missing_() { # SC-002 app-folder-launch-base/FR-001 app-folder-launch-base/FR-003: dev deleted on the remote, a stale origin/dev here
  wb_new "$WB_DEV"; wb_drop_dev; wb_go implement
  { [ "$WB_RC" = 1 ] && wb_said 'origin/dev does not exist' && wb_said 'start from origin/main'; } || wb_bad "SC-002 $WB_P: a missing dev exits 1 with HEF-87's sentence — rc $WB_RC: $(wb_short)"
  wb_nothing "SC-002 missing $WB_P"; wb_no_branch "SC-002 missing $WB_P"
}
wb2_unreachable() { wb_two wb2_unreachable_; }
wb2_unreachable_() { # SC-002 app-folder-launch-base/FR-001 app-folder-launch-base/FR-003
  wb_new "$WB_DEV"; wb_offline; wb_go implement
  { [ "$WB_RC" = 75 ] && wb_said 'origin/dev cannot be fetched'; } || wb_bad "SC-002 $WB_P: an unreachable remote exits 75 with HEF-87's sentence — rc $WB_RC: $(wb_short)"
  wb_nothing "SC-002 unreachable $WB_P"; wb_no_branch "SC-002 unreachable $WB_P"
}
wb2_leftover() { wb_two wb2_leftover_; }
wb2_leftover_() { # SC-003 app-folder-launch-base/FR-001 app-folder-launch-base/FR-002: a worktree-<id> branch with no folder
  local h; wb_new "$WB_DEV"; git -C "$WB_W" branch -q --no-track worktree-HEF-1 origin/main; wb_go implement; wb_made "SC-003 nothing of its own" "$(wb_tip dev)"
  wb_new "$WB_DEV"; h="$(wb_g "$WB_W" commit-tree -p origin/dev -m work 'origin/dev^{tree}')"; git -C "$WB_W" branch -q --no-track worktree-HEF-1 "$h"; wb_go implement
  { [ "$WB_RC" = 1 ] && wb_said 'the branch worktree-HEF-1 has commits'; } || wb_bad "SC-003 $WB_P: a leftover branch with its own commit refuses — rc $WB_RC: $(wb_short)"
  wb_nothing "SC-003 $WB_P"; [ "$(git -C "$WB_W" rev-parse refs/heads/worktree-HEF-1)" = "$h" ] || wb_bad "SC-003 $WB_P: the leftover branch must stay at $h"
}
wb2_planned() { # [board, dev's when not given] → a fresh item planned on a pushed worktree-HEF-1 whose folder is gone; WB_H the commit with the spec
  local s=.specify/specs/x; case "$WB_P" in app*) s="backend/$s" ;; esac
  wb_new "${1-$WB_DEV}"
  git -C "$WB_W" worktree add -q --no-track -b worktree-HEF-1 "$WB_WT" origin/dev >/dev/null 2>&1
  { mkdir -p "$WB_WT/$s" && echo spec > "$WB_WT/$s/spec.md" \
    && wb_g "$WB_WT" add "$s" && wb_g "$WB_WT" commit -q -m spec && git -C "$WB_WT" push -q origin worktree-HEF-1 \
    && (cd "$WB_W" && bash "$REPO/hooks/ledger.sh" record HEF-1 --worktree "$WB_WT" --branch worktree-HEF-1 --spec-dir "$s") \
    && WB_H="$(git -C "$WB_WT" rev-parse HEAD)" && git -C "$WB_W" worktree remove "$WB_WT"; } >/dev/null 2>&1 || wb_bad "spec fixture $WB_P: the planned branch could not be made"
}
wb2_spec() { wb_two wb2_spec_; }
wb2_spec_() { # app-folder-launch-base/FR-001: a reset would take the item’s spec from under it, though origin holds the commit
  wb2_planned; wb_go plan
  { [ "$WB_RC" = 1 ] && wb_said 'holds work of this item that origin/dev does not have' && wb_said "worktree add -f -f $WB_WT worktree-HEF-1"; } || wb_bad "$WB_P: a leftover branch with the item's spec refuses and says how to restore it — rc $WB_RC: $(wb_short)"
  wb_nothing "a planned item $WB_P"; [ "$(git -C "$WB_W" rev-parse refs/heads/worktree-HEF-1)" = "$WB_H" ] || wb_bad "$WB_P: the branch with the spec must stay at $WB_H"
  # the remedy it names works
  git -C "$WB_W" worktree add -q "$WB_WT" worktree-HEF-1 >/dev/null 2>&1; wb_go plan; wb_made "the restored worktree" "$WB_H"
}
wb2_spec_on_dev() { wb_two wb2_spec_on_dev_; }
wb2_spec_on_dev_() { # app-folder-launch-base/FR-002 relaunch-own-work/FR-005: a recorded branch the integration branch fully contains is reset
  wb2_planned; git -C "$WB_R" update-ref refs/heads/dev "$WB_H"; wb_push dev; wb_go plan; wb_made "a spec dev holds" "$(wb_tip dev)"
}
wb2_tag() { wb_two wb2_tag_; }
wb2_tag_() { # app-folder-launch-base/FR-002: a local branch named origin/dev is not the base
  wb_new "$WB_DEV"; git -C "$WB_W" branch -q --no-track origin/dev refs/remotes/origin/main; wb_go implement; wb_made "a local origin/dev" "$(wb_tip dev)"
}
wb2_gated() { wb_two wb2_gated_; }
wb2_gated_() { # SC-004 app-folder-launch-base/FR-001 app-folder-launch-base/FR-004: the person’s block speaks, offline too, on both boards
  local b; for b in "$WB_DEV" ""; do
    wb_new "$b"; (cd "$WB_W" && bash "$REPO/hooks/ledger.sh" block HEF-1 --kind human:plan-review) >/dev/null 2>&1; wb_offline; wb_go implement
    { [ "$WB_RC" = 1 ] && wb_said 'blocked on human:plan-review' && ! wb_said 'cannot be fetched'; } || wb_bad "SC-004 $WB_P [$b]: the human gate must refuse, not the remote check — rc $WB_RC: $(wb_short)"
    wb_nothing "SC-004 gated $WB_P [$b]"; wb_no_branch "SC-004 gated $WB_P [$b]"
  done
}
wb2_busy() { # SC-004 app-folder-launch-base/FR-004: HEF-2 holds the only builder slot; both boards
  local b h; for b in "$WB_DEV" ""; do
    wb_app "$b"
    (cd "$WB_W" && bash "$REPO/hooks/ledger.sh" init HEF-2 --kind tasks-repo --ref t && launcher bash "$REPO/hooks/ledger.sh" claim HEF-2 --session s --role implement --pid "$$") >/dev/null 2>&1 || wb_bad "SC-004 fixture: HEF-2 could not be claimed"
    wb_sl implement HEF-1
    { [ "$WB_RC" = 75 ] && wb_said 'the repository is busy with'; } || wb_bad "SC-004 busy [$b]: exit 75 — rc $WB_RC: $(wb_short)"
    h=main; [ -z "$b" ] || h=dev   # the check came before the claim and had pointed origin/HEAD at dev
    wb_nothing "SC-004 busy [$b]" "refs/remotes/origin/$h"; wb_no_branch "SC-004 busy [$b]"
  done
}
wb2_memory() { # app-folder-launch-base/FR-004: the memory floor refuses, and leaves no worktree either
  wb_app "$WB_DEV"; printf 'MemTotal: 8388608 kB\nMemAvailable: 1024 kB\n' > "$WB_W/../mem"; HEFESTO_PROC_MEMINFO="$WB_W/../mem" wb_sl implement HEF-1
  [ "$WB_RC" = 75 ] || wb_bad "low memory: exit 75 — rc $WB_RC: $(wb_short)"
  wb_nothing "low memory"; wb_no_branch "low memory"
}
wb2_unmade() { # SC-005 app-folder-launch-base/FR-004: .claude/worktrees is a file, so the worktree cannot be made
  wb_app "$WB_DEV"; : > "$WB_W/.claude/worktrees"; wb_sl implement HEF-1; wb_undone SC-005 'cannot create the worktree'
}
wb2_vanished() { # app-folder-launch-base/FR-004: git says the worktree was made and there is none: no session in the top instead
  wb_app "$WB_DEV"
  # FakeGitNoWorktree: `worktree add` exits 0 and makes nothing; everything else is the real git
  printf '#!/bin/bash\ncase " $* " in *" worktree add "*) exit 0 ;; esac\nexec "%s" "$@"\n' "$(command -v git)" > "$wb_bin/git"; chmod +x "$wb_bin/git"
  wb_sl implement HEF-1; rm -f "$wb_bin/git"; wb_undone "a worktree that vanished" 'has no .specify/'
}
wb2_existing() { wb_two wb2_existing_; }
wb2_existing_() { # SC-006 app-folder-launch-base/FR-005: used as it is, offline, origin/HEAD unwritten
  local h; wb_new "$WB_DEV"; git -C "$WB_W" worktree add -q --no-track -b worktree-HEF-1 "$WB_WT" origin/main 2>/dev/null; h="$(git -C "$WB_WT" rev-parse HEAD)"
  wb_offline; wb_go implement; wb_made SC-006 "$h"
  [ "$(wb_head)" = refs/remotes/origin/main ] || wb_bad "SC-006 $WB_P: origin/HEAD is not written for an existing worktree — got '$(wb_head)'"
}
wb2_unconfigured() { wb_two wb2_unconfigured_; }
wb2_unconfigured_() { # SC-007 app-folder-launch-base/FR-006: no branches block → the base, the fall back and the reuse of before
  local h; wb_new ""; wb_push main; wb_go implement; wb_made "SC-007 origin/main, fetched" "$(wb_tip main)"
  wb_new ""; h="$(wb_g "$WB_W" commit-tree -p origin/dev -m work 'origin/dev^{tree}')"; git -C "$WB_W" branch -q --no-track worktree-HEF-1 "$h"
  wb_offline; wb_go implement; wb_made "SC-007 a leftover branch reused" "$h"
  wb_new ""; wb_g "$WB_W" commit -q --allow-empty -m local; git -C "$WB_W" remote set-head origin -d; git -C "$WB_W" update-ref -d refs/remotes/origin/main
  wb_offline; wb_go implement; wb_made "SC-007 no origin/main: HEAD" "$(git -C "$WB_W" rev-parse HEAD)"
}
wb2_dry() { # app-folder-launch-base/FR-007: the line of today, nothing fetched, nothing made
  local h; wb_app "$WB_DEV"; h="$(git -C "$WB_W" rev-parse refs/remotes/origin/dev)"; wb_push dev; wb_sl implement HEF-1 --dry-run
  { [ "$WB_RC" = 0 ] && [ "$(head -1 <<<"$WB_O")" = "# cwd: $WB_WT/backend" ]; } || wb_bad "FR-007: the dry run names the app folder first — rc $WB_RC: $(wb_short)"
  [ "$(git -C "$WB_W" rev-parse refs/remotes/origin/dev)" = "$h" ] || wb_bad "FR-007: the dry run must fetch nothing"
  wb_nothing FR-007; wb_no_branch FR-007
}
WB2_HOOKS='An item with an app folder, whose worktree the launcher makes after the claim, and `--prepare` follow the same rule and refuse with the same codes (HEF-88)'
WB2_LANE='Exit 75 from `--prepare` means the remote of the integration branch cannot be reached and nothing was claimed'
WB2_LOG='neither path starts a new item offline any more (exit 75, nothing claimed)'
wb2_docs() { # app-folder-launch-base/FR-008
  grep -qF -- "$WB2_HOOKS" "${WB_D1:-$REPO/docs/hooks.md}" || wb_bad "FR-008: docs/hooks.md must say: $WB2_HOOKS"
  grep -qF -- "$WB2_LANE" "${WB_D2:-$REPO/commands/hef.orchestrate.md}" || wb_bad "FR-008: commands/hef.orchestrate.md must say: $WB2_LANE"
  grep -qF -- "$WB2_LOG" "${WB_D3:-$REPO/CHANGELOG.md}" || wb_bad "FR-008: CHANGELOG.md must say: $WB2_LOG"
}

x_fail=0
for wb_c in wb2_base wb2_missing wb2_unreachable wb2_leftover wb2_spec wb2_spec_on_dev wb2_tag wb2_gated wb2_busy wb2_memory wb2_unmade wb2_vanished wb2_existing wb2_unconfigured wb2_dry wb2_docs; do "$wb_c"; done
[ "$x_fail" -eq 0 ] && ok "an app item's launch and --prepare start from the integration branch as the remote has it, or refuse before the claim; an app item's worktree is made only after its claim, which a failure releases; existing worktrees, dry runs and boards with no branches block are as before (app-folder-launch-base/FR-001..FR-008)"

mut_run hooks/session-launch.sh "HEF-88 FR-001 --prepare never checks the base" wb_killed session-launch.sh '/^  wt_point_base /d' wb2_base
mut_run hooks/launch-item.sh "HEF-88 FR-001 app items skip the check" wb_killed launch-item.sh 's/^  { \[ -n "\$PR_BASE_RULE" \] &&/& [ -z "$APPDIR" ] \&\&/' wb2_base
mut_run hooks/session-launch.sh "HEF-88 FR-004 the worktree never made after the claim" wb_killed session-launch.sh '/^\[ -z "\$APP_LATER" \] ||/d' wb2_base
mut_run hooks/session-launch.sh "HEF-88 FR-003 --prepare checks after its claim" wb_killed session-launch.sh '/^  wt_point_base /d; s/^  # the RFC pin, recorded after the claim here too.*/  wt_point_base/' wb2_missing
mut_run hooks/session-launch.sh "HEF-88 FR-003 an app launch checks after the worktree is made" wb_killed session-launch.sh '/^wt_point_base /d; s/^mkdir -p "\$RUNDIR" .*/wt_point_base; &/' wb2_missing
mut_run hooks/launch-item.sh "HEF-88 FR-003 a failed fetch ignored" wb_killed launch-item.sh 's/^    wt_base_refuse 75 /    : /' wb2_unreachable
mut_run hooks/launch-item.sh "HEF-88 FR-002 a leftover branch reused, not reset" wb_killed launch-item.sh 's/ worktree add -q --no-track -B "worktree-\$ID" "\$WT" "refs\/remotes\/\$BASE"/ worktree add -q "$WT" "worktree-$ID"/' wb2_leftover
mut_run hooks/launch-item.sh "HEF-88 FR-001 a leftover branch with work reset" wb_killed launch-item.sh 's/^  if git -C "\$TOP" rev-parse -q --verify "refs\/heads\/worktree-\$ID" .*rev-list.*/  if false; then/' wb2_leftover
mut_run hooks/launch-item.sh "HEF-88 FR-001 a leftover branch with the item’s spec reset" wb_killed launch-item.sh '/^  \[ "\$BRANCH" != "worktree-\$ID" \] /d' wb2_spec
mut_run hooks/launch-item.sh "HEF-92 FR-005 a recorded branch the integration branch contains refused" wb_killed launch-item.sh 's/ ! wt_ahead "\$ref" || / /' wb2_spec_on_dev
mut_run hooks/launch-item.sh "HEF-88 FR-002 a local origin/dev taken as the base" wb_killed launch-item.sh 's/"refs\/remotes\/\$BASE"/"$BASE"/' wb2_tag
mut_run hooks/session-launch.sh "HEF-88 FR-001 --prepare checks before its human gate" wb_killed session-launch.sh '/^  wt_point_base /d; s/^  EBK="\$(jq -r/  wt_point_base; &/' wb2_gated
mut_run hooks/launch-item.sh "HEF-88 FR-004 the worktree made before the claim" wb_killed launch-item.sh 's/^  APP_LATER=1; .*/  wt_add die; return 1/' wb2_busy
mut_run hooks/launch-item.sh "HEF-88 FR-004 the worktree made before the claim on an unconfigured board" wb_killed launch-item.sh 's/^  \[ -z "\$APP_LATER" \] && /  [ -n "$PR_BASE_RULE" ] || [ "$DRY" = 1 ] || [ -e "$1" ] || wt_add die; &/' wb2_busy
mut_run hooks/launch-item.sh "HEF-88 FR-004 the worktree made before the memory floor" wb_killed launch-item.sh 's/^  APP_LATER=1; .*/  wt_add die; return 1/' wb2_memory
mut_run hooks/launch-item.sh "HEF-88 FR-004 the failed run not recorded" wb_killed launch-item.sh 's/HEFESTO_LAUNCHER=1 "\$LEDGER" run "\$ID"/true run "$ID"/' wb2_unmade
mut_run hooks/session-launch.sh "HEF-88 FR-004 a missing app folder keeps the claim" wb_killed session-launch.sh 's/app_enter "\$WT" launch_undo/app_enter "$WT"/' wb2_vanished
mut_run hooks/launch-item.sh "HEF-88 FR-005 an existing worktree needs the remote" wb_killed launch-item.sh 's/ && \[ ! -e "\$WT" \] && \[ ! -L "\$WT" \]; }/; }/' wb2_existing
mut_run hooks/launch-item.sh "HEF-88 FR-006 every board counts as configured in wt_add" wb_killed launch-item.sh 's/^  if \[ -n "\$PR_BASE_RULE" \]; then/  if true; then/' wb2_unconfigured
mut_run hooks/launch-item.sh "HEF-88 FR-007 a dry run defers the worktree" wb_killed launch-item.sh 's/ && \[ "\$DRY" = 0 \] && \[ ! -e "\$1" \]/ \&\& [ ! -e "$1" ]/' wb2_dry
mut_run hooks/launch-item.sh "HEF-88 FR-004 a missing worktree deferred twice" wb_killed launch-item.sh 's/^  \[ -z "\$APP_LATER" \] && /  /' wb2_vanished
wb2_doc_cut() { # <variable of the copy> <file> <sentence> — wb2_docs must go red on a copy without the sentence’s line
  local t="$wb_t/cut.md"
  grep -vF -- "$3" "$REPO/$2" > "$t"
  cmp -s "$REPO/$2" "$t" && { mut_not_applied "the sentence is not in $2"; return; }
  [ "$(export "$1=$t"; wb_red wb2_docs)" = 1 ] || bad "wb2_docs stayed green with the sentence cut from $2 (app-folder-launch-base/FR-008)"
}
mut_helper wb2_doc_cut
mut_run docs/hooks.md "HEF-88 FR-008 the rule for app items and --prepare cut" wb2_doc_cut WB_D1 docs/hooks.md "$WB2_HOOKS"
mut_run commands/hef.orchestrate.md "HEF-88 FR-008 the lane's exit 75 cut" wb2_doc_cut WB_D2 commands/hef.orchestrate.md "$WB2_LANE"
mut_run CHANGELOG.md "HEF-88 FR-008 the behaviour change cut" wb2_doc_cut WB_D3 CHANGELOG.md "$WB2_LOG"
# the fixture stays for part 26b (tests/smoke-relaunch.sh, sourced next), which removes it last
