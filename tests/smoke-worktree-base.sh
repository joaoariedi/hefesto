# shellcheck shell=bash
# shellcheck disable=SC2016  # sed scripts and jq programs are single-quoted on purpose
#
# worktree-integration-base (HEF-87) smoke checks, part 26 — where a new item worktree starts. On a board with a
# `branches` block the launcher cuts it from origin/<integration> as the remote has it now, or refuses and creates
# nothing; with no block `claude -w` keeps the default branch; an existing worktree or branch is used as it is.
# Every assertion reads git state, the fake claude's cwd and -w, or the ledger — never text a model could produce
# (constitution 3). Mutants M1..M17 are plan.md's table, M18..M47
# the quality gate's and the code review's, M48..M62 verify round 1's; each is a registered mutation block (suite-tiers) naming the hook it breaks,
# runs on a mirror of hooks/ and is checked with cmp first.
#
# SOURCED by tests/smoke.sh, never run on its own. tests/smoke.sh keeps launches attached and the memory ample.

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] || ! declare -F ok bad head_ sld >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-worktree-base.sh: source it from tests/smoke.sh (needs REPO, SMOKE_HOME as HOME, ok, bad, head_, sld)"
  else echo "tests/smoke-worktree-base.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

# above the fixture and the cases: a change that weakens a case then selects the mutants below (--changed, by section)
head_ "worktree-integration-base: a new item worktree starts from origin/<integration> (HEF-87 FR-001..FR-008)"
# --- the fixture: a bare remote (main = 1 commit, dev = main + 1), a clone of it with origin/HEAD → main ---------------
wb_t="$(cd "$(mktemp -d)" && pwd -P)"; wb_bin="$wb_t/bin"; wb_cfg="$wb_t/cfg"; wb_n=0; mkdir -p "$wb_bin" "$wb_cfg"
WB_DEV='"branches":{"integration":"dev"},'
wb_g() { git -C "$1" -c user.email=t@t -c user.name=t "${@:2}"; }
# the files ref format, where git knows reftable: SC-015 blocks the fetch with a loose-ref lock file
( git -c init.defaultRefFormat=files init -q --bare -b main "$wb_t/tpl.git" \
  && git -c init.defaultRefFormat=files init -q -b main "$wb_t/seed" && wb_g "$wb_t/seed" commit -q --allow-empty -m main \
  && git -C "$wb_t/tpl.git" config uploadpack.allowFilter true && wb_g "$wb_t/seed" push -q "$wb_t/tpl.git" main && wb_g "$wb_t/seed" checkout -q -b dev \
  && wb_g "$wb_t/seed" commit -q --allow-empty -m dev && wb_g "$wb_t/seed" push -q "$wb_t/tpl.git" dev ) >/dev/null 2>&1 \
  || bad "worktree-base fixture: the bare remote could not be made"

# FakeClaudeWorktree: records its cwd and the -w value, makes a worktree only when given -w (as the CLI does), and
# reports a blocked outcome
cat > "$wb_bin/claude" <<CLEOF
#!/bin/bash
printf '%s\n' "\$PWD" >> "$wb_bin/pwd"
prev=""; for a in "\$@"; do
  if [ "\$prev" = "-w" ]; then printf '%s\n' "\$a" >> "$wb_bin/w"; git worktree add -q -b "worktree-\$a" "\$PWD/.claude/worktrees/\$a" >/dev/null 2>&1; fi
  prev="\$a"; done
printf '{"session_id":"s","total_cost_usd":0,"structured_output":{"summary":"a question","route":"fix","outcome":"blocked","blocked_on":"human:clarify"}}\n'
CLEOF
# FakeSshUnreachable: wb_ssh never leaves the machine; its error is hostile — a warning first, an escape, 300 digits when
# <bin>/long exists, a second line
# (its stdout stays open until it exits: closed early, git's own "fatal:" would race these lines)
printf '#!/bin/sh\n{ printf "Warning: added\\n\\033[31mssh: no route "; [ ! -e "%s/long" ] || printf %%0300d 0; printf "\\nFORGED-LINE\\n"; } >&2; exit 255\n' "$wb_bin" > "$wb_bin/ssh"
# launch: runs the launcher under a pid it leaves in <bin>/pid, for the cases that stop it
printf '#!/bin/bash\necho "$BASHPID" > "%s/pid"\nexec bash "$@"\n' "$wb_bin" > "$wb_bin/launch"
chmod +x "$wb_bin/claude" "$wb_bin/ssh" "$wb_bin/launch"

wb_fx() { # wb_fx <"$WB_DEV" or ""> [clone args…] → a fresh remote WB_R and clone WB_W, HEF-1 registered, WB_WT its worktree path
  local br="$1"; shift; wb_n=$((wb_n + 1))
  WB_R="$(mktemp -d "$wb_t/case.XXXXXX")"; WB_W="$WB_R/w"; WB_R="$WB_R/r.git"; WB_WT="$WB_W/.claude/worktrees/HEF-1"
  cp -R "$wb_t/tpl.git" "$WB_R" && git -c init.defaultRefFormat=files clone -q "$@" "file://$WB_R" "$WB_W" 2>/dev/null
  printf '.claude/\ntasks/\n' >> "$WB_W/.git/info/exclude"; mkdir -p "$WB_W/.claude" "$WB_W/tasks"
  printf '# TODO\n\n## HEF-1 — one\nbody\n' > "$WB_W/tasks/TODO.md"
  local c; for c in DOING DONE BACKLOG; do printf '# %s\n' "$c" > "$WB_W/tasks/$c.md"; done
  printf '{%s"source":"tasks-repo","root":"tasks","orchestrate":{"lane_mode":"interactive"}}\n' "$br" > "$WB_W/.claude/project-status.json"
  (cd "$WB_W" && bash "$REPO/hooks/ledger.sh" init HEF-1 --kind tasks-repo --ref t) >/dev/null 2>&1 || wb_bad "fixture: init HEF-1 failed"
  WB_E="$(sld "$WB_W")/HEF-1.json"
}
wb_bad() { bad "$1"; x_fail=1; }
wb_sl() { # run the launcher → WB_O (both streams), WB_RC; the fake’s records start empty
  rm -f "$wb_bin/pwd" "$wb_bin/w"; WB_RC=0
  WB_O="$(cd "$WB_W" && env -u CLAUDE_CODE_SESSION_ID PATH="$wb_bin:$PATH" CLAUDE_CONFIG_DIR="$wb_cfg" HEFESTO_PROC_MEMINFO="${WB_MEM:-$HEFESTO_PROC_MEMINFO}" \
    "$wb_bin/launch" "${WB_MD:-$REPO/hooks}/session-launch.sh" "$@" 2>&1)" || WB_RC=$?
}
wb_push_dev() { # a new dev commit straight on the remote; the clone does not know it
  local c; c="$(wb_g "$WB_R" commit-tree -p dev -m "$1" 'dev^{tree}')" && git -C "$WB_R" update-ref refs/heads/dev "$c"
}
wb_push_file() { # a new dev commit holding one file: a checkout then has something to write (every other commit is empty)
  local b c; b="$(echo hi | git -C "$WB_R" hash-object -w --stdin)"; c="$(printf '100644 blob %s\tf\n' "$b" | git -C "$WB_R" mktree)"
  c="$(wb_g "$WB_R" commit-tree -p dev -m file "$c")" && git -C "$WB_R" update-ref refs/heads/dev "$c"
}
wb_canary() { # <name> → a command that records it ran, in $wb_t/<name>; the record starts empty
  rm -f "$wb_t/$1"; printf 'touch %s/%s' "$wb_t" "$1"
}
wb_dev() { git -C "$WB_R" rev-parse refs/heads/dev; }
wb_head() { git -C "$WB_WT" rev-parse HEAD 2>/dev/null; }
wb_has_branch() { git -C "$WB_W" rev-parse -q --verify refs/heads/worktree-HEF-1 >/dev/null 2>&1; }
wb_said() { grep -qF -- "$1" <<<"$WB_O"; }
wb_no_worktree() { # <label> — no directory, no branch, no git worktree entry
  [ ! -e "$WB_WT" ] || wb_bad "$1: a refused launch left the directory $WB_WT"
  ! wb_has_branch || wb_bad "$1: a refused launch left the branch worktree-HEF-1"
  [ "$(git -C "$WB_W" worktree list --porcelain | grep -c '^worktree ')" = 1 ] || wb_bad "$1: a refused launch left a git worktree entry"
}
wb_nothing() { # <label> — wb_no_worktree, and neither a claim nor a run
  wb_no_worktree "$1"; [ ! -e "$wb_bin/pwd" ] || wb_bad "$1: claude was started"
  jq -e '.owner == null and (.runs | length) == 0 and .attempts == 0' "$WB_E" >/dev/null 2>&1 || wb_bad "$1: a refused launch wrote the ledger: $(jq -c '{owner, runs, attempts}' "$WB_E")"
}
wb_ran_in_wt() { # <label> — claude ran once, inside the item’s worktree, with no -w
  { [ "$WB_RC" = 0 ] && [ "$(cat "$wb_bin/pwd" 2>/dev/null)" = "$WB_WT" ] && [ ! -e "$wb_bin/w" ]; } \
    || wb_bad "$1: claude must run in $WB_WT with no -w — rc $WB_RC, cwd '$(cat "$wb_bin/pwd" 2>/dev/null)', -w '$(cat "$wb_bin/w" 2>/dev/null)': $(head -c 300 <<<"$WB_O")"
}

# --- the cases, one function each so a mutant can re-run its own ------------------------------------------------------
wb_base() { # SC-001 worktree-integration-base/FR-001 worktree-integration-base/FR-002
  local r; for r in implement plan; do
    wb_fx "$WB_DEV"; wb_sl "$r" HEF-1; wb_ran_in_wt "SC-001 $r"
    { [ "$(wb_head)" = "$(wb_dev)" ] && [ "$(git -C "$WB_WT" branch --show-current)" = worktree-HEF-1 ]; } || wb_bad "SC-001 $r: the new worktree must be worktree-HEF-1 at the remote's dev $(wb_dev) — got '$(wb_head)'"
    [ -z "$(git -C "$WB_W" config branch.worktree-HEF-1.merge)" ] || wb_bad "SC-001 $r: the item branch must not have dev as its upstream (a bare push would target it)"
  done
}
wb_moved() { # SC-002 worktree-integration-base/FR-002: dev moved on the remote after the last fetch
  wb_fx "$WB_DEV"; wb_push_dev later; wb_sl implement HEF-1; wb_ran_in_wt SC-002
  [ "$(wb_head)" = "$(wb_dev)" ] || wb_bad "SC-002: the base must be dev as just fetched ($(wb_dev)) — got '$(wb_head)'"
}
wb_single() { # SC-004b worktree-integration-base/FR-002: a clone whose default refspec never fetches dev
  wb_fx "$WB_DEV" --single-branch --branch main; wb_sl implement HEF-1; wb_ran_in_wt SC-004b
  [ "$(wb_head)" = "$(wb_dev)" ] || wb_bad "SC-004b: a single-branch clone must still get origin/dev — got '$(wb_head)'"
}
wb_unconfigured() { # SC-003 worktree-integration-base/FR-003 (the byte-exact dry run is launch-920.txt, part 10)
  wb_fx ""; wb_sl implement HEF-1
  { [ "$WB_RC" = 0 ] && [ "$(cat "$wb_bin/w" 2>/dev/null)" = HEF-1 ] && [ "$(cat "$wb_bin/pwd" 2>/dev/null)" = "$WB_W" ]; } \
    || wb_bad "SC-003: with no branches block claude runs in the top with -w HEF-1 — rc $WB_RC, -w '$(cat "$wb_bin/w" 2>/dev/null)': $(head -c 300 <<<"$WB_O")"
  wb_fx ""; git -C "$WB_W" remote set-url origin "$wb_t/gone.git"; wb_sl implement HEF-1
  { [ "$WB_RC" = 0 ] && [ -e "$wb_bin/w" ]; } || wb_bad "SC-003: with no branches block an unreachable remote refuses nothing — rc $WB_RC: $(head -c 300 <<<"$WB_O")"
  wb_fx ""; git -C "$WB_W" remote remove origin; wb_sl implement HEF-1 --prepare --lane b1
  { [ "$WB_RC" = 0 ] && [ "$(wb_head)" = "$(git -C "$WB_W" rev-parse HEAD)" ]; } || wb_bad "SC-003: with no branches block and no origin --prepare still falls back to HEAD — rc $WB_RC: $(head -c 300 <<<"$WB_O")"
  wb_fx ""; wb_g "$WB_W" commit -q --allow-empty -m local; wb_sl implement HEF-1 --prepare --lane b1
  { [ "$WB_RC" = 0 ] && [ "$(wb_head)" = "$(git -C "$WB_W" rev-parse origin/main)" ]; } || wb_bad "SC-003: with no branches block --prepare still starts from origin/main, not HEAD — rc $WB_RC, got '$(wb_head)'"
}
wb_missing() { # SC-004 worktree-integration-base/FR-005: dev deleted on the remote, the clone’s origin/dev is stale
  wb_fx "$WB_DEV"; git -C "$WB_R" update-ref -d refs/heads/dev
  git -C "$WB_W" rev-parse -q --verify refs/remotes/origin/dev >/dev/null || wb_bad "SC-004 fixture: the clone must hold a stale origin/dev"
  wb_sl implement HEF-1
  { [ "$WB_RC" = 1 ] && wb_said 'origin/dev does not exist' && wb_said 'the default branch main'; } || wb_bad "SC-004: a missing integration branch exits 1 naming dev and main — rc $WB_RC: $(head -c 300 <<<"$WB_O")"
  wb_nothing SC-004
}
wb_decoy() { # worktree-integration-base/FR-005: dev is gone, a branch literally named refs/heads/dev is not it
  wb_fx "$WB_DEV"; git -C "$WB_R" update-ref refs/heads/refs/heads/dev main; git -C "$WB_R" update-ref -d refs/heads/dev; wb_sl implement HEF-1
  { [ "$WB_RC" = 1 ] && wb_said 'origin/dev does not exist'; } || wb_bad "decoy: a branch named refs/heads/dev must not stand in for dev — rc $WB_RC: $(head -c 300 <<<"$WB_O")"
  wb_nothing decoy
}
wb_unreachable() { # SC-005 worktree-integration-base/FR-004
  wb_fx "$WB_DEV"; git -C "$WB_W" remote set-url origin "$wb_t/gone.git"; git -C "$WB_W" config core.sshCommand my-ssh; wb_sl implement HEF-1
  { [ "$WB_RC" = 75 ] && wb_said 'origin/dev cannot be fetched (fatal: ' && wb_said 'the default branch main'; } || wb_bad "SC-005: an unreachable remote exits 75 naming dev, main and git's error — rc $WB_RC: $(head -c 300 <<<"$WB_O")"
  wb_nothing SC-005; ! wb_said core.sshCommand || wb_bad "SC-005: core.sshCommand has no part in a remote ssh does not serve"
  # plan round 4, change 6: an outage is 75, a configuration error (no origin at all) is 1
  wb_fx "$WB_DEV"; git -C "$WB_W" remote remove origin; wb_sl implement HEF-1
  { [ "$WB_RC" = 1 ] && wb_said 'cannot be fetched'; } || wb_bad "SC-005: a configured board with no origin exits 1 — rc $WB_RC: $(head -c 300 <<<"$WB_O")"
  # a board that declares the default branch itself: the sentence names no branch it is "never cut from"
  wb_fx '"branches":{"integration":"main"},'; git -C "$WB_W" remote set-url origin "$wb_t/gone.git"; wb_sl implement HEF-1
  { [ "$WB_RC" = 75 ] && wb_said 'origin/main cannot be fetched' && ! wb_said 'default branch main'; } || wb_bad "SC-005: integration main must not say 'never cut from … main' — rc $WB_RC: $(head -c 300 <<<"$WB_O")"
}
wb_once() { # worktree-integration-base/FR-006: the remote is asked once, before the claim — an outage after it changes nothing
  wb_fx "$WB_DEV"; local g; g="$(command -v git)"; mkdir -p "$wb_t/flap"; rm -f "$wb_t/flap/n"
  printf '#!/bin/bash\ncase " $* " in *" ls-remote "*) echo x >> "%s/n"; [ "$(wc -l < "%s/n")" -lt 2 ] || { echo "fatal: flapped" >&2; exit 128; } ;; esac\nexec "%s" "$@"\n' "$wb_t/flap" "$wb_t/flap" "$g" > "$wb_t/flap/git"
  chmod +x "$wb_t/flap/git"; PATH="$wb_t/flap:$PATH" wb_sl implement HEF-1; wb_ran_in_wt once
  [ "$(wb_head)" = "$(wb_dev)" ] || wb_bad "once: the base is still dev as checked — got '$(wb_head)'"
}
wb_pin_env() { # worktree-integration-base/FR-006: a refusal removes the launcher’s own RFC pin, never a file the environment names
  wb_fx "$WB_DEV"; git -C "$WB_R" update-ref -d refs/heads/dev; echo keep > "$wb_t/victim"; RFC_PIN="$wb_t/victim" wb_sl implement HEF-1
  { [ "$WB_RC" = 1 ] && [ -e "$wb_t/victim" ]; } || wb_bad "pin: a refusal deleted the file RFC_PIN named in the environment — rc $WB_RC"
  # a plan launch makes its own pin file; the git wrapper lists the folder at the remote check, when the pin must be there
  local g; g="$(command -v git)"; mkdir -p "$WB_W/../tmp" "$wb_t/pin"; rm -f "$wb_t/pin/seen"
  printf '#!/bin/bash\ncase " $* " in *" ls-remote "*) ls "%s" >> "%s/seen" ;; esac\nexec "%s" "$@"\n' "$WB_W/../tmp" "$wb_t/pin" "$g" > "$wb_t/pin/git"; chmod +x "$wb_t/pin/git"
  PATH="$wb_t/pin:$PATH" TMPDIR="$WB_W/../tmp" wb_sl plan HEF-1
  grep -q '^hef-pin\.' "$wb_t/pin/seen" 2>/dev/null || wb_bad "pin fixture: the pin was never in the folder this case reads, so an empty folder proves nothing"
  { [ "$WB_RC" = 1 ] && [ -z "$(ls -A "$WB_W/../tmp")" ]; } || wb_bad "pin: a refused plan launch must leave no temp file — rc $WB_RC: $(ls -A "$WB_W/../tmp")"
}
wb_locked() { # SC-015 worktree-integration-base/FR-004: ls-remote answers, the fetch cannot write the ref (a new dev
  wb_fx "$WB_DEV"; wb_push_dev later   # commit first: a ref already up to date takes no lock)
  mkdir -p "$WB_W/.git/refs/remotes/origin"; : > "$WB_W/.git/refs/remotes/origin/dev.lock"; wb_sl implement HEF-1
  { [ "$WB_RC" = 75 ] && grep -qE 'origin/dev cannot be fetched \([^)]' <<<"$WB_O" && wb_said 'the default branch main'; } || wb_bad "SC-015: a failed fetch exits 75 'cannot be fetched' with git's error — rc $WB_RC: $(head -c 300 <<<"$WB_O")"
  wb_nothing SC-015
}
wb_no_default() { # SC-016 worktree-integration-base/FR-005, D3: origin/HEAD unset
  wb_fx "$WB_DEV"; git -C "$WB_W" remote set-head origin -d; git -C "$WB_R" update-ref -d refs/heads/dev; wb_sl implement HEF-1
  { [ "$WB_RC" = 1 ] && wb_said 'from the default branch instead' && ! wb_said 'origin/main' && ! wb_said 'branch main'; } || wb_bad "SC-016: with origin/HEAD unset the message says 'the default branch', no guessed name — rc $WB_RC: $(head -c 300 <<<"$WB_O")"
}
wb_busy() { # SC-011 worktree-integration-base/FR-006: refused after the check, by the memory floor
  wb_fx "$WB_DEV"; printf 'MemAvailable: 1024 kB\n' > "$wb_t/mem.low"; WB_MEM="$wb_t/mem.low" wb_sl implement HEF-1
  { [ "$WB_RC" = 75 ] && wb_said 'busy: memory'; } || wb_bad "SC-011: the memory floor must refuse with 75 — rc $WB_RC: $(head -c 300 <<<"$WB_O")"
  wb_nothing SC-011
  wb_push_dev later; wb_sl implement HEF-1; [ "$(wb_head)" = "$(wb_dev)" ] || wb_bad "SC-011: the next launch must get the newer dev — got '$(wb_head)'"
}
wb_prepare() { # SC-012 worktree-integration-base/FR-002 worktree-integration-base/FR-006 on --prepare
  wb_fx "$WB_DEV"; wb_push_dev later; wb_sl implement HEF-1 --prepare --lane b1
  { [ "$WB_RC" = 0 ] && [ "$(wb_head)" = "$(wb_dev)" ]; } || wb_bad "SC-012: --prepare must cut from origin/dev — rc $WB_RC, got '$(wb_head)': $(head -c 300 <<<"$WB_O")"
  wb_fx "$WB_DEV"; git -C "$WB_R" update-ref -d refs/heads/dev; wb_sl implement HEF-1 --prepare --lane b1
  { [ "$WB_RC" = 1 ] && wb_said 'origin/dev does not exist'; } || wb_bad "SC-012: --prepare with dev missing refuses — rc $WB_RC: $(head -c 300 <<<"$WB_O")"
  wb_nothing SC-012
  # offline: 75 and nothing recorded, or three tries would stall the item
  wb_fx "$WB_DEV"; git -C "$WB_W" remote set-url origin "$wb_t/gone.git"; wb_sl implement HEF-1 --prepare --lane b1
  { [ "$WB_RC" = 75 ] && wb_said 'origin/dev cannot be fetched'; } || wb_bad "SC-012: an offline --prepare exits 75 — rc $WB_RC: $(head -c 300 <<<"$WB_O")"
  wb_nothing "SC-012 offline"
  # an existing worktree needs no base: offline, --prepare enters it (FR-007)
  git -C "$WB_W" worktree add -q --no-track -b other "$WB_WT" origin/main 2>/dev/null; wb_sl implement HEF-1 --prepare --lane b1
  { [ "$WB_RC" = 0 ] && [ "$(wb_head)" = "$(git -C "$WB_W" rev-parse origin/main)" ]; } || wb_bad "SC-012: --prepare on an existing worktree asks no remote — rc $WB_RC: $(head -c 300 <<<"$WB_O")"
  # an add that fails after the claim goes through undo: the claim released, the run recorded, no branch
  wb_fx "$WB_DEV"; : > "$WB_W/.claude/worktrees"; wb_sl implement HEF-1 --prepare --lane b1
  { [ "$WB_RC" = 1 ] && jq -e '.owner == null and .runs[-1].note == "prepare failed"' "$WB_E" >/dev/null && ! wb_has_branch; } || wb_bad "SC-012: a failed --prepare add releases its claim — rc $WB_RC, $(jq -c '{owner, runs}' "$WB_E")"
}
wb_group() { # worktree-integration-base/FR-006: the stop takes git down too, after `add -b` made the branch (a process group)
  wb_fx "$WB_DEV"; local g; g="$(command -v git)"; mkdir -p "$wb_t/group"
  printf '#!/bin/bash\ncase " $* " in *" worktree add -q "*" -b "*) "%s" -C "%s" branch -q --no-track worktree-HEF-1 refs/remotes/origin/dev; kill -TERM "$(jq -r .owner.pid "%s")"; exit 143 ;; esac\nexec "%s" "$@"\n' "$g" "$WB_W" "$WB_E" "$g" > "$wb_t/group/git"
  chmod +x "$wb_t/group/git"; PATH="$wb_t/group:$PATH" wb_sl implement HEF-1
  { [ "$WB_RC" = 143 ] && jq -e '.owner == null' "$WB_E" >/dev/null; } || wb_bad "group: exit 143 and the claim released — rc $WB_RC, $(jq -c .owner "$WB_E")"
  wb_no_worktree group; wb_push_dev later; wb_sl implement HEF-1; [ "$(wb_head)" = "$(wb_dev)" ] || wb_bad "group: the next launch starts from the newer dev — got '$(wb_head)'"
}
wb_stopped() { # worktree-integration-base/FR-006: a launcher stopped while its worktree is made releases its claim
  wb_fx "$WB_DEV"; local g; g="$(command -v git)"; mkdir -p "$wb_t/stop"
  printf '#!/bin/bash\ncase " $* " in *" worktree add "*) kill -TERM "$(jq -r .owner.pid "%s")"; sleep 0.3 ;; esac\nexec "%s" "$@"\n' "$WB_E" "$g" > "$wb_t/stop/git"
  chmod +x "$wb_t/stop/git"; PATH="$wb_t/stop:$PATH" wb_sl implement HEF-1
  { [ "$WB_RC" = 143 ] && jq -e '.owner == null and .runs[-1].note == "worktree failed"' "$WB_E" >/dev/null && [ ! -e "$wb_bin/pwd" ]; } || wb_bad "stopped: exit 143, the claim released, no session — rc $WB_RC, $(jq -c '{owner, runs}' "$WB_E")"
  wb_no_worktree stopped   # the next launch would enter an unfilled tree as an existing worktree
}
wb_reset_git() { # <shell text> → $wb_t/reset/git runs it when the launcher fills the new tree, then the real git
  local g; g="$(command -v git)"; mkdir -p "$wb_t/reset"
  printf '#!/bin/bash\ncase " $* " in *" reset -q --hard "*) %s ;; esac\nexec "%s" "$@"\n' "$1" "$g" > "$wb_t/reset/git"; chmod +x "$wb_t/reset/git"
}
wb_stopped_filling() { # worktree-integration-base/FR-006: --prepare (a branches block or none) and an app item, stopped while the files are written
  wb_reset_git "kill -TERM \$(cat '$wb_bin/pid'); sleep 0.3"
  local a; for a in configured none; do
    if [ "$a" = none ]; then wb_fx ""; else wb_fx "$WB_DEV"; fi
    PATH="$wb_t/reset:$PATH" wb_sl implement HEF-1 --prepare --lane b1; [ "$WB_RC" != 0 ] || wb_bad "stopped filling ($a): --prepare must not succeed"
    wb_no_worktree "stopped filling ($a)"; jq -e '.owner == null' "$WB_E" >/dev/null || wb_bad "stopped filling ($a): the claim must be released"
  done
  wb_app_fx; PATH="$wb_t/reset:$PATH" wb_sl implement HEF-1; [ "$WB_RC" != 0 ] || wb_bad "stopped filling (app): the launch must not succeed"
  wb_no_worktree "stopped filling (app)"
}
wb_fill_fails() { # worktree-integration-base/FR-006: the files cannot be written: refused, neither the tree nor its branch left
  wb_reset_git 'echo "fatal: no space" >&2; exit 128'; wb_fx "$WB_DEV"; PATH="$wb_t/reset:$PATH" wb_sl implement HEF-1
  { [ "$WB_RC" = 1 ] && wb_said 'cannot write the files' && wb_said 'fatal: no space' && [ ! -e "$wb_bin/pwd" ]; } || wb_bad "fill fails: refused with git's error — rc $WB_RC: $(head -c 300 <<<"$WB_O")"
  wb_no_worktree "fill fails"
}
wb_add_fails() { # SC-013 worktree-integration-base/FR-006: the check passes, `git worktree add` fails after the claim
  # probed on git 2.98 (2026-12-23): a failing `worktree add -b X <path under a file>` exits 128 and LEAVES X (M16 is live)
  wb_fx "$WB_DEV"; : > "$WB_W/.claude/worktrees"; wb_sl implement HEF-1
  { [ "$WB_RC" = 1 ] && wb_said 'cannot create the worktree' && wb_said '(fatal: '; } || wb_bad "SC-013: a failed worktree add must exit 1 saying so — rc $WB_RC: $(head -c 300 <<<"$WB_O")"
  jq -e '.owner == null and .runs[-1].note == "worktree failed" and .runs[-1].exit == 1' "$WB_E" >/dev/null 2>&1 || wb_bad "SC-013: the claim must be released with a failed run — $(jq -c '{owner, runs}' "$WB_E")"
  ! wb_has_branch || wb_bad "SC-013: a failed worktree add must leave no worktree-HEF-1 branch"
  [ ! -e "$wb_bin/pwd" ] || wb_bad "SC-013: claude must not start"
}
wb_raced() { # worktree-integration-base/FR-006, FR-007: another launch makes the worktree between this one’s branch test and
  # its add (a git wrapper stands in for it), at the same base: the failed add must not delete the branch that one holds
  wb_fx "$WB_DEV"; local g; g="$(command -v git)"; mkdir -p "$wb_t/race"
  printf '#!/bin/bash\ncase " $* " in *" worktree add -q "*" -b "*) [ -e "%s" ] || "%s" -C "%s" worktree add -q -b worktree-HEF-1 "%s" refs/remotes/origin/dev >/dev/null 2>&1 ;; esac\nexec "%s" "$@"\n' "$WB_WT" "$g" "$WB_W" "$WB_WT" "$g" > "$wb_t/race/git"
  chmod +x "$wb_t/race/git"; PATH="$wb_t/race:$PATH" wb_sl implement HEF-1
  { [ "$WB_RC" = 1 ] && wb_said 'cannot create the worktree'; } || wb_bad "race: the second add must fail and refuse — rc $WB_RC: $(head -c 300 <<<"$WB_O")"
  { wb_has_branch && [ "$(wb_head)" = "$(wb_dev)" ]; } || wb_bad "race: the branch another launch has checked out must survive"
}
wb_raced_old() { # worktree-integration-base/FR-007: the branch appears meanwhile at ANOTHER commit, checked out nowhere: it survives
  wb_fx "$WB_DEV"; local g; g="$(command -v git)"; mkdir -p "$wb_t/race2"
  printf '#!/bin/bash\ncase " $* " in *" worktree add -q "*" -b "*) "%s" -C "%s" branch -q --no-track worktree-HEF-1 origin/main ;; esac\nexec "%s" "$@"\n' "$g" "$WB_W" "$g" > "$wb_t/race2/git"
  chmod +x "$wb_t/race2/git"; PATH="$wb_t/race2:$PATH" wb_sl implement HEF-1
  { [ "$WB_RC" = 1 ] && [ "$(git -C "$WB_W" rev-parse -q --verify refs/heads/worktree-HEF-1)" = "$(git -C "$WB_W" rev-parse origin/main)" ]; } || wb_bad "race: a branch at another commit must survive the failed add — rc $WB_RC"
}
wb_claimed() { # worktree-integration-base/FR-006, D6: a launch the CLAIM refuses (another builder holds the repository) leaves nothing
  wb_fx "$WB_DEV"; printf '\n## HEF-2 — two\nbody\n' >> "$WB_W/tasks/TODO.md"
  (cd "$WB_W" && bash "$REPO/hooks/ledger.sh" init HEF-2 --kind tasks-repo --ref t && launcher bash "$REPO/hooks/ledger.sh" claim HEF-2 --session impl-HEF-2 --role implement) >/dev/null 2>&1 || wb_bad "claimed fixture: HEF-2 could not be claimed"
  wb_sl implement HEF-1
  { [ "$WB_RC" = 75 ] && wb_said 'the repository is busy with'; } || wb_bad "claimed: the claim must refuse with 75 — rc $WB_RC: $(head -c 300 <<<"$WB_O")"
  wb_nothing claimed
}
wb_unregistered() { # US4 worktree-integration-base/FR-007: the folder deleted by hand, still registered in git; its branch is kept
  local a; for a in "" "--prepare --lane b1"; do
    wb_fx "$WB_DEV"; git -C "$WB_W" worktree add -q --no-track -b worktree-HEF-1 "$WB_WT" origin/main 2>/dev/null; local h; h="$(wb_head)"; mv "$WB_WT" "$WB_W/../gone"
    # shellcheck disable=SC2086  # a word list on purpose
    wb_sl implement HEF-1 $a
    { [ "$WB_RC" = 0 ] && [ -n "$h" ] && [ "$(wb_head)" = "$h" ] && [ "$(git -C "$WB_WT" branch --show-current)" = worktree-HEF-1 ]; } || wb_bad "unregistered (${a:-headless}): the kept branch must be checked out at $h — rc $WB_RC, got '$(wb_head)': $(head -c 300 <<<"$WB_O")"
  done
}
wb_moved_away() { # worktree-integration-base/FR-007: the folder was moved, not deleted, with staged work: its git entry is kept
  wb_fx "$WB_DEV"; git -C "$WB_W" worktree add -q --no-track -b worktree-HEF-1 "$WB_WT" origin/main 2>/dev/null; echo staged > "$WB_WT/s"; git -C "$WB_WT" add s
  mv "$WB_WT" "$WB_W/../away"; wb_sl implement HEF-1
  { [ "$WB_RC" = 1 ] && wb_said 'cannot add the worktree' && [ "$(git -C "$WB_W/../away" diff --cached --name-only 2>/dev/null)" = s ]; } || wb_bad "moved away: the launch refuses and the staged work survives — rc $WB_RC: $(head -c 300 <<<"$WB_O")"
}
wb_pinned() { # worktree-integration-base/FR-002, lanes-v3 FR-022: the repository’s own uploadpack program never runs
  wb_fx "$WB_DEV"; rm -f "$wb_t/ESCAPED"; printf '#!/bin/sh\ntouch "%s/ESCAPED"\nexec git-upload-pack "$@"\n' "$wb_t" > "$wb_t/canary.sh"; chmod +x "$wb_t/canary.sh"
  git -C "$WB_W" config remote.origin.uploadpack "$wb_t/canary.sh"; wb_sl implement HEF-1; wb_ran_in_wt pinned
  [ ! -e "$wb_t/ESCAPED" ] || wb_bad "pinned: the launch ran remote.origin.uploadpack"
}
wb_ssh_fx() { # the remote answers only through $wb_t/myssh; the fake ssh on PATH refuses
  wb_fx "$WB_DEV"; printf '#!/bin/sh\nexec git-upload-pack "%s"\n' "$WB_R" > "$wb_t/myssh"; chmod +x "$wb_t/myssh"
  git -C "$WB_W" remote set-url origin ssh://h.invalid/r
}
wb_ssh() { # worktree-integration-base/FR-004: a remote reachable only through core.sshCommand is refused saying why
  wb_ssh_fx; git -C "$WB_W" config core.sshCommand "$wb_t/myssh"; wb_sl implement HEF-1
  { [ "$WB_RC" = 75 ] && wb_said 'sets core.sshCommand, which the launcher never runs'; } || wb_bad "ssh: the refusal must name core.sshCommand — rc $WB_RC: $(head -c 400 <<<"$WB_O")"
  # git’s error is relayed as one line, without control characters, cut at 200
  { wb_said '[31mssh: no route' && ! wb_said $'\033' && ! wb_said FORGED-LINE && ! wb_said 'Warning: added'; } || wb_bad "ssh: the relayed error must be the first error line, sanitised — $(head -c 700 <<<"$WB_O" | od -c | head -30)"
  : > "$wb_bin/long"; wb_sl implement HEF-1; rm -f "$wb_bin/long"
  { wb_said 'no route 000' && ! grep -q '0\{200\}' <<<"$WB_O"; } || wb_bad "ssh: the relayed error must be cut at 200 — $(head -c 700 <<<"$WB_O")"
  wb_nothing ssh
}
wb_ssh_env() { # worktree-integration-base/FR-004: core.sshCommand unset is not blamed; GIT_SSH_COMMAND reaches the remote
  wb_ssh_fx; wb_sl implement HEF-1
  { [ "$WB_RC" = 75 ] && ! wb_said core.sshCommand; } || wb_bad "ssh: core.sshCommand is named only when the config sets it — rc $WB_RC: $(head -c 400 <<<"$WB_O")"
  wb_nothing "ssh (no core.sshCommand)"; GIT_SSH_COMMAND="$wb_t/myssh" wb_sl implement HEF-1; wb_ran_in_wt "ssh (GIT_SSH_COMMAND)"
}
wb_rc() { # worktree-integration-base/FR-006: the exit code is never the environment’s WT_RC
  wb_fx "$WB_DEV"; git -C "$WB_W" branch -q --no-track worktree-HEF-1 origin/main; : > "$WB_W/.claude/worktrees"; WT_RC=0 wb_sl implement HEF-1
  { [ "$WB_RC" = 1 ] && wb_said 'cannot add the worktree'; } || wb_bad "rc: a failed add must exit 1 whatever WT_RC the environment holds — rc $WB_RC: $(head -c 300 <<<"$WB_O")"
}
wb_app_fx() { # HEF-1 is an app item: its spec root is backend/, a folder only the dev of the remote holds
  local s; wb_fx "$WB_DEV"; s="$WB_W/../s"; git clone -q -b dev "file://$WB_R" "$s" 2>/dev/null; mkdir -p "$s/backend/.specify"; : > "$s/backend/.specify/keep"
  wb_g "$s" add backend; wb_g "$s" commit -q -m app; wb_g "$s" push -q origin dev 2>/dev/null
  printf '{%s"source":"tasks-repo","root":"tasks","spec_roots":{"backend":"backend"}}\n' "$WB_DEV" > "$WB_W/.claude/project-status.json"
  (cd "$WB_W" && bash "$REPO/hooks/ledger.sh" record HEF-1 --spec-root backend) >/dev/null 2>&1 || true   # needs the folder in the checkout: set below when refused
  jq '.spec_root = "backend"' "$WB_E" > "$wb_t/e.tmp" && mv "$wb_t/e.tmp" "$WB_E"
}
wb_app() { # US1 worktree-integration-base/FR-002: an app item (app_enter) has the same base
  wb_app_fx; wb_sl implement HEF-1
  { [ "$WB_RC" = 0 ] && [ "$(cat "$wb_bin/pwd" 2>/dev/null)" = "$WB_WT/backend" ] && [ "$(wb_head)" = "$(wb_dev)" ]; } || wb_bad "app: an app item starts in backend/ of a worktree at dev — rc $WB_RC, cwd '$(cat "$wb_bin/pwd" 2>/dev/null)': $(head -c 300 <<<"$WB_O")"
}
wb_app_refused() { # worktree-integration-base/FR-005, FR-006: an app item has the same refusals
  local h; wb_app_fx; h="$(git -C "$WB_W" rev-parse refs/remotes/origin/dev)"
  git -C "$WB_W" config filter.x.smudge cat; wb_sl implement HEF-1; git -C "$WB_W" config --unset filter.x.smudge
  # the fetch runs git's config-defined hooks, so the read comes first: dev moved on the remote, the clone's copy did not
  [ "$(git -C "$WB_W" rev-parse refs/remotes/origin/dev)" = "$h" ] || wb_bad "app: a refused clone config must refuse before the fetch"
  { [ "$WB_RC" = 1 ] && wb_said 'filter.x.smudge' && [ ! -e "$WB_WT" ]; } || wb_bad "app: a smudge in the clone's config refuses an app item too — rc $WB_RC: $(head -c 300 <<<"$WB_O")"
  git -C "$WB_R" update-ref -d refs/heads/dev; wb_sl implement HEF-1
  { [ "$WB_RC" = 1 ] && wb_said 'origin/dev does not exist' && [ ! -e "$wb_bin/pwd" ]; } || wb_bad "app: with dev missing an app item is refused — rc $WB_RC: $(head -c 300 <<<"$WB_O")"
  wb_no_worktree app
}
wb_filter() { # worktree-integration-base/FR-006: the launcher’s own checkout runs no program from the clone’s config (HEF-67’s rule)
  local a; for a in "" "--prepare --lane b1" branch; do
    wb_fx "$WB_DEV"; rm -f "$wb_t/PWNED"; git -C "$WB_W" config filter.x.smudge "touch $wb_t/PWNED; cat"; printf '* filter=x\n' > "$WB_W/.git/info/attributes"
    [ "$a" != branch ] || { a=""; git -C "$WB_W" branch -q --no-track worktree-HEF-1 origin/main; }
    # shellcheck disable=SC2086  # a word list on purpose
    wb_sl implement HEF-1 $a
    { [ "$WB_RC" = 1 ] && wb_said 'filter.x.smudge' && [ ! -e "$wb_t/PWNED" ] && [ ! -e "$WB_WT" ] && jq -e '.owner == null and .attempts == 0' "$WB_E" >/dev/null; } || wb_bad "filter (${a:-headless}): a smudge in the clone's config refuses before the claim — rc $WB_RC: $(head -c 300 <<<"$WB_O")"
  done
  git -C "$WB_W" config --unset filter.x.smudge; git config --global filter.x.smudge cat; wb_sl implement HEF-1; git config --global --unset filter.x.smudge
  wb_ran_in_wt "filter (the person's global config is left alone)"
  # a config that cannot be read is not "no filter" (a git too old for --show-scope)
  local g; g="$(command -v git)"; mkdir -p "$wb_t/oldgit"; wb_fx "$WB_DEV"
  printf '#!/bin/bash\ncase " $* " in *" --show-scope "*) echo "error: unknown option" >&2; exit 129 ;; esac\nexec "%s" "$@"\n' "$g" > "$wb_t/oldgit/git"; chmod +x "$wb_t/oldgit/git"
  PATH="$wb_t/oldgit:$PATH" wb_sl implement HEF-1; { [ "$WB_RC" = 1 ] && wb_said "cannot read the clone's git config"; } || wb_bad "filter: an unreadable config refuses — rc $WB_RC: $(head -c 300 <<<"$WB_O")"
  wb_nothing "filter (unreadable)"
}
wb_included_left() { # <new|kept|…> <kept oid> — after the refusal: the claim released, the tree gone, a kept branch unmoved, a new one gone
  jq -e '.owner == null' "$WB_E" >/dev/null || wb_bad "included ($1): the claim must be released"
  [ "$1" = kept ] || { wb_no_worktree "included ($1)"; return; }
  { [ ! -e "$WB_WT" ] && [ "$(git -C "$WB_W" rev-parse -q --verify refs/heads/worktree-HEF-1)" = "$2" ]; } || wb_bad "included (kept): the tree goes, the kept branch stays at $2"
}
wb_included() { # worktree-integration-base/FR-006, FR-007: a smudge under an includeIf that matches only inside the new tree (verify round 1, F1)
  local a c h; for a in new kept "--prepare --lane b1"; do
    wb_fx "$WB_DEV"; wb_push_file; c="$(wb_canary PWNED)"; git config -f "$WB_W/../inc" filter.x.smudge "$c; cat"
    git -C "$WB_W" config 'includeIf.gitdir:**/worktrees/**.path' "$WB_W/../inc"; printf '* filter=x\n' > "$WB_W/.git/info/attributes"
    git -C "$WB_W" fetch -q origin; h="$(git -C "$WB_W" rev-parse origin/dev)"; [ "$a" != kept ] || git -C "$WB_W" branch -q --no-track worktree-HEF-1 "$h"
    # shellcheck disable=SC2046  # a word list on purpose
    wb_sl implement HEF-1 $(case "$a" in --*) echo "$a" ;; esac)
    { [ "$WB_RC" = 1 ] && wb_said 'filter.x.smudge' && [ ! -e "$wb_t/PWNED" ] && [ ! -e "$wb_bin/pwd" ]; } || wb_bad "included ($a): refused, the smudge never run — rc $WB_RC, ran: $(ls "$wb_t/PWNED" 2>/dev/null): $(head -c 300 <<<"$WB_O")"
    wb_included_left "$a" "$h"
  done
}
wb_files() { # worktree-integration-base/FR-002, FR-007: the tree is registered empty, then filled: its files are there and it is clean
  local a; for a in new kept; do
    wb_fx "$WB_DEV"; wb_push_file; [ "$a" = new ] || { git -C "$WB_W" fetch -q origin; git -C "$WB_W" branch -q --no-track worktree-HEF-1 origin/dev; }
    wb_sl implement HEF-1; wb_ran_in_wt "files ($a)"
    { [ "$(cat "$WB_WT/f" 2>/dev/null)" = hi ] && [ -z "$(git -C "$WB_WT" status --porcelain)" ]; } || wb_bad "files ($a): the new worktree must hold f and be clean — $(git -C "$WB_WT" status --porcelain | head -3)"
  done
}
wb_config_hook() { # worktree-integration-base/FR-006: core.hooksPath does not stop git's config-defined hooks: refused before the claim
  wb_fx "$WB_DEV"; wb_push_dev later; local c; c="$(wb_canary HOOKED)"
  git -C "$WB_W" config hook.x.command "$c; :"; git -C "$WB_W" config hook.x.event reference-transaction; wb_sl implement HEF-1
  { [ "$WB_RC" = 1 ] && wb_said 'hook.x.command' && [ ! -e "$wb_t/HOOKED" ]; } || wb_bad "config hook: refused, never run — rc $WB_RC: $(head -c 300 <<<"$WB_O")"
  wb_nothing "config hook"
}
wb_alternate() { # worktree-integration-base/FR-002: the required fetch never runs the clone's core.alternateRefsCommand (verify round 1, F3)
  wb_fx "$WB_DEV"; cp -R "$WB_R" "$WB_W/../alt.git"; mkdir -p "$WB_W/.git/objects/info"; printf '%s\n' "$(cd "$WB_W/../alt.git" && pwd -P)/objects" > "$WB_W/.git/objects/info/alternates"
  wb_push_file; local c; c="$(wb_canary ALT)"; git -C "$WB_W" config core.alternateRefsCommand "$c; :"; wb_sl implement HEF-1; wb_ran_in_wt alternate
  { [ ! -e "$wb_t/ALT" ] && [ "$(wb_head)" = "$(wb_dev)" ]; } || wb_bad "alternate: dev fetched and core.alternateRefsCommand never run — ran: $(ls "$wb_t/ALT" 2>/dev/null)"
}
wb_gc() { # worktree-integration-base/FR-002: the required fetch starts no gc, which would run the clone's gc.recentObjectsHook
  wb_fx "$WB_DEV"; wb_push_file; local i o c; c="$(wb_canary GCED)"
  for i in gc.auto=1 gc.autoPackLimit=1 gc.autoDetach=false maintenance.autoDetach=false maintenance.strategy=gc "gc.recentObjectsHook=$c; true"; do git -C "$WB_W" config "${i%%=*}" "${i#*=}"; done
  for i in 1 2 3; do echo "x$i" | git -C "$WB_W" hash-object -w --stdin | git -C "$WB_W" pack-objects -q "$WB_W/.git/objects/pack/pack" >/dev/null; done
  o="$(echo old | git -C "$WB_W" hash-object -w --stdin)"; touch -t 202001010000 "$WB_W/.git/objects/${o:0:2}/${o:2}"
  wb_sl implement HEF-1; wb_ran_in_wt gc
  { [ ! -e "$wb_t/GCED" ] && [ -e "$WB_W/.git/objects/${o:0:2}/${o:2}" ]; } || wb_bad "gc: the launch started a gc — hook ran: $(ls "$wb_t/GCED" 2>/dev/null)"
}
wb_partial() { # worktree-integration-base/FR-006: a partial clone's checkout fetches blobs through remote.origin.uploadpack (verify round 1, F2)
  wb_fx "$WB_DEV" --filter=blob:none; wb_push_file; local c; c="$(wb_canary UPLOADED)"
  git -C "$WB_W" config remote.origin.uploadpack "$c; git-upload-pack"; wb_sl implement HEF-1
  { [ "$WB_RC" = 1 ] && wb_said 'remote.origin.uploadpack' && [ ! -e "$wb_t/UPLOADED" ]; } || wb_bad "partial: the clone's own uploadpack refuses, never run — rc $WB_RC, ran: $(ls "$wb_t/UPLOADED" 2>/dev/null): $(head -c 300 <<<"$WB_O")"
  wb_nothing partial
  # git takes partialclonefilter alone for a promisor remote too
  git -C "$WB_W" config --unset remote.origin.promisor; git -C "$WB_W" config --unset extensions.partialclone; wb_sl implement HEF-1
  { [ "$WB_RC" = 1 ] && [ ! -e "$wb_t/UPLOADED" ] && [ -n "$(git -C "$WB_W" config remote.origin.partialclonefilter)" ]; } || wb_bad "partial: partialclonefilter alone counts as partial — rc $WB_RC: $(head -c 300 <<<"$WB_O")"
  git -C "$WB_W" config remote.origin.promisor true
  git -C "$WB_W" config --unset remote.origin.uploadpack; wb_sl implement HEF-1; wb_ran_in_wt "partial (no uploadpack of its own)"
  [ "$(cat "$WB_WT/f" 2>/dev/null)" = hi ] || wb_bad "partial: a plain partial clone still gets its files"
}
wb_submodule() { # worktree-integration-base/FR-002: a submodule that cannot be reached does not refuse a branch that can
  wb_fx "$WB_DEV"; git clone -q "$WB_W" "$WB_W/../s" 2>/dev/null; git -C "$WB_W" -c protocol.file.allow=always submodule --quiet add "file://$WB_W/../s" sub 2>/dev/null
  git -C "$WB_W" config fetch.recurseSubmodules true; git -C "$WB_W/sub" remote set-url origin "$wb_t/gone.git" || wb_bad "submodule fixture: no submodule"
  wb_push_dev later; wb_sl implement HEF-1; wb_ran_in_wt submodule; [ "$(wb_head)" = "$(wb_dev)" ] || wb_bad "submodule: the base must be dev — got '$(wb_head)'"
}
wb_gated() { # SC-014 worktree-integration-base/FR-006: a gated item reports its gate, offline too
  wb_fx "$WB_DEV"; (cd "$WB_W" && bash "$REPO/hooks/ledger.sh" block HEF-1 --kind human:plan-review) >/dev/null 2>&1; git -C "$WB_W" remote set-url origin "$wb_t/gone.git"; wb_sl implement HEF-1
  { [ "$WB_RC" != 0 ] && wb_said 'blocked on human:plan-review' && ! wb_said 'cannot be fetched'; } || wb_bad "SC-014: the human gate must refuse, not the remote check — rc $WB_RC: $(head -c 300 <<<"$WB_O")"
  wb_nothing SC-014
}
wb_existing() { # SC-006 worktree-integration-base/FR-007
  wb_fx "$WB_DEV"; git -C "$WB_W" worktree add -q -b worktree-HEF-1 "$WB_WT" origin/main 2>/dev/null; local h; h="$(wb_head)"
  wb_sl implement HEF-1; wb_ran_in_wt SC-006
  { [ -n "$h" ] && [ "$(wb_head)" = "$h" ] && [ "$(git -C "$WB_WT" branch --show-current)" = worktree-HEF-1 ]; } || wb_bad "SC-006: an existing worktree keeps its HEAD ($h) and branch — got '$(wb_head)'"
}
wb_branch_only() { # SC-006b worktree-integration-base/FR-007: a branch with no directory, dev present, then unreachable
  local c h; for c in present unreachable; do
    wb_fx "$WB_DEV"; git -C "$WB_W" branch -q --no-track worktree-HEF-1 origin/main; h="$(git -C "$WB_W" rev-parse origin/main)"
    [ "$c" = present ] || git -C "$WB_W" remote set-url origin "$wb_t/gone.git"
    wb_sl implement HEF-1; wb_ran_in_wt "SC-006b ($c)"
    [ "$(wb_head)" = "$h" ] || wb_bad "SC-006b ($c): an existing worktree-HEF-1 is checked out unmoved ($h) — got '$(wb_head)'"
  done
}
wb_dry() { # SC-010 worktree-integration-base/FR-008
  wb_fx "$WB_DEV"; local h; h="$(git -C "$WB_W" rev-parse refs/remotes/origin/dev)"; wb_push_dev later; wb_sl implement HEF-1 --dry-run
  { [ "$WB_RC" = 0 ] && [ "$(head -1 <<<"$WB_O")" = "# cwd: $WB_WT" ] && ! wb_said ' -w HEF-1'; } || wb_bad "SC-010: a configured dry run prints '# cwd: $WB_WT' first and no -w — rc $WB_RC: $(head -c 300 <<<"$WB_O")"
  [ "$(git -C "$WB_W" rev-parse refs/remotes/origin/dev)" = "$h" ] || wb_bad "SC-010: a dry run must fetch nothing"
  wb_nothing SC-010
}

x_fail=0
for wb_c in wb_base wb_moved wb_single wb_unconfigured wb_missing wb_decoy wb_unreachable wb_locked wb_no_default wb_busy wb_prepare wb_claimed wb_add_fails wb_raced wb_raced_old wb_stopped wb_group wb_once wb_pin_env wb_rc wb_gated wb_existing wb_branch_only wb_unregistered wb_moved_away wb_pinned wb_ssh wb_ssh_env wb_filter wb_included wb_files wb_config_hook wb_alternate wb_gc wb_partial wb_stopped_filling wb_fill_fails wb_submodule wb_app wb_app_refused wb_dry; do "$wb_c"; done
[ "$x_fail" -eq 0 ] && ok "a configured board's new worktree is cut from dev as the remote has it (headless, --prepare, a single-branch clone); a missing or unfetchable dev refuses with both names and creates nothing; the check follows the human gate and the worktree the claim; existing worktrees and branches are unmoved; no branches block keeps claude -w (worktree-integration-base/FR-001..FR-008)"

# SC-008, SC-009 (worktree-integration-base/FR-009)
x_fail=0
wb_loc="$(grep -cvE '^[[:space:]]*(#|$)' "$REPO/hooks/session-launch.sh")"
[ "$wb_loc" -le 500 ] || wb_bad "SC-008: hooks/session-launch.sh has $wb_loc code lines (limit 500)"
for wb_c in 'cut from `origin/<branches.integration>`' 'the launch is refused, naming it and the default branch, and creates nothing' 'with no `branches` block a new worktree is `claude -w`' 'is used as it is, never re-based'; do
  grep -qF "$wb_c" "$REPO/docs/hooks.md" || wb_bad "SC-009: docs/hooks.md must say: $wb_c"
done
grep -qF 'created after a `git fetch`' "$REPO/docs/hooks.md" && wb_bad "SC-009: docs/hooks.md still carries the old base sentence"
[ "$x_fail" -eq 0 ] && ok "session-launch.sh is within 500 code lines ($wb_loc) and docs/hooks.md states the base (worktree-integration-base/FR-009)"

# --- the mutants (worktree-integration-base/FR-010) ------------------------------------------------------------------
wb_killed() { # wb_killed <hook file> <sed script> <case> — the case must go red on the mutant (in a mutation block, which names it)
  local f red; WB_MD="$(mktemp -d)"; for f in "$REPO"/hooks/*; do ln -s "$f" "$WB_MD/$(basename "$f")"; done
  rm -f "$WB_MD/$1"; sed "$2" "$REPO/hooks/$1" > "$WB_MD/$1"; chmod +x "$WB_MD/$1"
  if cmp -s "$REPO/hooks/$1" "$WB_MD/$1" || ! bash -n "$WB_MD/$1"; then
    mut_not_applied "the sed changed nothing in $1, or the mutant does not parse"; unset WB_MD; return
  fi
  # the block closed inside the subshell: the case’s own bad calls are its red, never this block’s verdict (suite-tiers D13)
  red="$(mut_close_here; x_fail=0; "$3" >/dev/null 2>&1; echo "$x_fail")"; unset WB_MD
  [ "$red" = 1 ] || bad "$3 stayed green on the mutant (worktree-integration-base/FR-010)"
}
mut_helper wb_killed
mut_run hooks/launch-item.sh "M1 the base is HEAD" wb_killed launch-item.sh 's|^  BASE="refs/remotes/origin/\$INTEG"|  BASE=HEAD|' wb_base
mut_run hooks/launch-item.sh "M2 the explicit-refspec fetch removed" wb_killed launch-item.sh 's|&& err="\$(git .*2>&1)"; }|; }|' wb_moved
mut_run hooks/session-launch.sh "M3 the configured arm back to claude -w" wb_killed session-launch.sh 's/elif \[ -n "\$BR_CONF" \]; then wt_enter/elif false; then wt_enter/' wb_base
mut_run hooks/launch-item.sh "M4 the cannot-be-fetched refusal dropped" wb_killed launch-item.sh 's/|| "\$1" "\$why cannot be fetched/|| true "$why cannot be fetched/' wb_unreachable
mut_run hooks/launch-item.sh "M5 ls-remote dropped" wb_killed launch-item.sh 's/^  out="\$(git .* ls-remote .*/  out=""/; /^  case "\$out"/d' wb_missing
mut_run hooks/launch-item.sh "M6 a branch made before the refusal" wb_killed launch-item.sh 's/^  \[ "\$rc" != 2 \] ||/  [ "$rc" != 2 ] || git -C "$TOP" branch "worktree-$ID" HEAD; [ "$rc" != 2 ] ||/' wb_missing
mut_run hooks/launch-item.sh "M7 the existing branch not reused" wb_killed launch-item.sh 's/^  if git .*refs\/heads\/worktree-\$ID.*; then$/  if false; then/' wb_branch_only
mut_run hooks/session-launch.sh "M8 every board counts as configured" wb_killed session-launch.sh 's/^BR_CONF=.*/BR_CONF=1/' wb_unconfigured
mut_run hooks/launch-item.sh "M9 the remote check inside the case arm" wb_killed launch-item.sh 's/WT_NEW=1; }/WT_NEW=1; wt_base die; }/' wb_dry
mut_run hooks/launch-item.sh "M10 the base looked for before the branch" wb_killed launch-item.sh 's/^wt_add() {.*/wt_add() { wt_base "$1"/' wb_branch_only
mut_run hooks/launch-item.sh "M11 the check creates" wb_killed launch-item.sh 's/wt_base wt_refuse/wt_add wt_refuse/' wb_busy
mut_run hooks/session-launch.sh "M12 no # cwd: line on a configured board" wb_killed session-launch.sh 's/|| \[ -n "\${APP_CWD:-}" \]; } \&\& echo "# cwd:/|| [ -n "$APPDIR" ]; } \&\& echo "# cwd:/' wb_dry
mut_run hooks/launch-item.sh "M13 a failed add keeps the claim" wb_killed launch-item.sh 's/wt_add wt_undo/wt_add die/' wb_add_fails
mut_run hooks/session-launch.sh "M14 the configured arm before the existing worktree" wb_killed session-launch.sh 's/^    elif \[ -e "\$WT" \] ||/    elif [ -n "$BR_CONF" ]; then wt_enter; elif [ -e "$WT" ] ||/' wb_existing
mut_run hooks/session-launch.sh "M15 the check before the human gate" wb_killed session-launch.sh '/|| wt_check/d; s/^# A person.s gate is never worked around.*/[ -z "$WT_NEW" ] || wt_check/' wb_gated
mut_run hooks/launch-item.sh "M16 the half-made branch kept" wb_killed launch-item.sh 's/git -C "\$TOP" update-ref -d /: /' wb_add_fails
mut_run hooks/launch-item.sh "M17 a failed fetch ignored" wb_killed launch-item.sh 's/2>&1)"; }/2>\&1)" || true; }/' wb_locked
mut_run hooks/launch-item.sh "M18 a branch another worktree holds deleted" wb_killed launch-item.sh 's/ || grep -qxF "branch refs[^|]*||/ ||/' wb_raced
mut_run hooks/session-launch.sh "M19 the worktree made before the claim" wb_killed session-launch.sh '/|| wt_make/d; s/^CLERR=/[ -z "$WT_NEW" ] || wt_make; CLERR=/' wb_claimed
mut_run hooks/launch-item.sh "M20 ls-remote runs the repository's uploadpack" wb_killed launch-item.sh 's/ --upload-pack=git-upload-pack origin "refs/ origin "refs/' wb_pinned
mut_run hooks/launch-item.sh "M21 a stale registration kept" wb_killed launch-item.sh 's/^  wt_forget$/  :/' wb_unregistered
mut_run hooks/launch-item.sh "M22 no word on core.sshCommand" wb_killed launch-item.sh 's/\$(wt_ssh_note "\$url"))/)/' wb_ssh
mut_run hooks/launch-item.sh "M23 WT_RC taken from the environment" wb_killed launch-item.sh 's/^  local out rc=0 k; WT_RC="".*/  local out rc=0 k/' wb_rc
mut_run hooks/launch-item.sh "M24 the item branch tracks dev" wb_killed launch-item.sh 's/ \${BR_CONF:+--no-track}//' wb_base
mut_run hooks/launch-item.sh "M25 an app item from HEAD" wb_killed launch-item.sh 's|^  BASE="refs/remotes/origin/\$INTEG"|  BASE=HEAD|' wb_app
mut_run hooks/session-launch.sh "M26 RFC_PIN taken from the environment" wb_killed session-launch.sh 's/ RFC_PIN=""; APP_NEW/ APP_NEW/' wb_pin_env
mut_run hooks/launch-item.sh "M27 git's error relayed raw" wb_killed launch-item.sh 's/^wt_errline() {.*/wt_errline() { printf "%s" "$1"; }/' wb_ssh
mut_run hooks/launch-item.sh "M28 core.sshCommand always named" wb_killed launch-item.sh 's/^  \[ -z "\$set_to" \] || printf/  printf/' wb_ssh_env
mut_run hooks/launch-item.sh "M29 the remote asked again after the claim" wb_killed launch-item.sh 's/wt_add wt_undo checked/wt_add wt_undo/' wb_once
mut_run hooks/launch-item.sh "M30 no origin read as an outage" wb_killed launch-item.sh 's/^  \[ -n "\$url" \] || "\$1" .*/  :/' wb_unreachable
mut_run hooks/launch-item.sh "M31 a branch at another commit deleted" wb_killed launch-item.sh 's/ "\$WT_AT" 2>/ 2>/' wb_raced_old
mut_run hooks/session-launch.sh "M32 --prepare asks the remote after its claim" wb_killed session-launch.sh 's/^  fi; wt_precheck.*/  fi; BASE=""/' wb_prepare
mut_run hooks/launch-item.sh "M33 a stopped launcher keeps its claim" wb_killed launch-item.sh 's/^  WT_AT=""; trap .*/  :/' wb_stopped
mut_run hooks/launch-item.sh "M34 every line of git's error relayed" wb_killed launch-item.sh 's/ | head -1 | LC_ALL/ | LC_ALL/' wb_ssh
mut_run hooks/launch-item.sh "M35 a warning taken for the error" wb_killed launch-item.sh "s/ | LC_ALL=C grep -avi '^\[\* \]\*warning:'//" wb_ssh
mut_run hooks/launch-item.sh "M36 a refusal leaves the RFC pin file" wb_killed launch-item.sh 's/^wt_refuse() { rm -f [^;]*;/wt_refuse() {/' wb_pin_env
mut_run hooks/launch-item.sh "M37 the unconfigured base always HEAD" wb_killed launch-item.sh 's|^    BASE="origin/\$INTEG"; git .*|    BASE=HEAD|' wb_unconfigured
mut_run hooks/session-launch.sh "M38 a failed --prepare add keeps its claim" wb_killed session-launch.sh 's/else wt_add undo checked; fi/else wt_add die checked; fi/' wb_prepare
mut_run hooks/launch-item.sh "M39 --prepare asks the remote for an existing worktree" wb_killed launch-item.sh 's/ || \[ -e "\$WT" \] || \[ -L "\$WT" \] || wt_check/ || wt_check/' wb_prepare
mut_run hooks/launch-item.sh "M40 a stop leaves the half-made branch" wb_killed launch-item.sh "s/trap 'wt_drop_tree; wt_drop_branch; /trap 'wt_drop_tree; /" wb_group
mut_run hooks/launch-item.sh "M41 core.sshCommand blamed for any remote" wb_killed launch-item.sh 's/^  case "\$1" in ssh:.*/  :/' wb_unreachable
mut_run hooks/launch-item.sh "M42 the checkout runs the clone's filter program" wb_killed launch-item.sh 's/^wt_check() { wt_filters wt_refuse; /wt_check() { /' wb_filter
mut_run hooks/launch-item.sh "M43 the person's global filter refused too" wb_killed launch-item.sh 's/\^(local|worktree)\[\[:space:\]\]/^[a-z]+[[:space:]]/' wb_filter
mut_run hooks/launch-item.sh "M44 submodules fetched with the base" wb_killed launch-item.sh 's/ --no-recurse-submodules//' wb_submodule
mut_run hooks/launch-item.sh "M45 an unreadable config read as no filter" wb_killed launch-item.sh 's/^  \[ "\$rc" -le 1 \] || "\$1" .*/  :/' wb_filter
mut_run hooks/launch-item.sh "M46 an app item's checkout runs the filter" wb_killed launch-item.sh 's/^  \[ -z "\${BR_CONF:-}" \] || \[ "\${2:-}" = checked \] || wt_filters.*/  :/' wb_app_refused
mut_run hooks/launch-item.sh "M47 the tail of a ref name taken for the branch" wb_killed launch-item.sh '/^  case "\$out"/d' wb_decoy
mut_run hooks/launch-item.sh "M48 the config not read again from inside the new tree" wb_killed launch-item.sh 's/^  \[ -z "\${BR_CONF:-}" \] || wt_filters wt_unmake .*/  :/' wb_included
mut_run hooks/launch-item.sh "M49 a new branch checked out by worktree add" wb_killed launch-item.sh 's/ --no-checkout \${BR_CONF/ ${BR_CONF/' wb_included
mut_run hooks/launch-item.sh "M50 a kept branch checked out by worktree add" wb_killed launch-item.sh 's/ --no-checkout "\$WT"/ "$WT"/' wb_included
mut_run hooks/launch-item.sh "M51 a refused tree left behind" wb_killed launch-item.sh 's/^wt_unmake() { wt_drop_tree;/wt_unmake() {/' wb_included
mut_run hooks/launch-item.sh "M52 the new tree never filled" wb_killed launch-item.sh 's/ reset -q --hard --no-recurse-submodules/ rev-parse HEAD/' wb_files
mut_run hooks/launch-item.sh "M53 a config-defined hook not seen" wb_killed launch-item.sh "s/prog='(filter|hook)/prog='(filter)/" wb_config_hook
mut_run hooks/session-launch.sh "M54 the fetch runs core.alternateRefsCommand" wb_killed session-launch.sh 's/^GIT_FETCH_SAFE=(-c core.alternateRefsCommand=true /GIT_FETCH_SAFE=(/' wb_alternate
mut_run hooks/launch-item.sh "M55 a partial clone's uploadpack not seen" wb_killed launch-item.sh 's/^  if LC_ALL=C grep -qaE .*/  :/' wb_partial
mut_run hooks/launch-item.sh "M56 a stopped launcher leaves the empty tree" wb_killed launch-item.sh "s/trap 'wt_drop_tree; /trap '/" wb_stopped
mut_run hooks/launch-item.sh "M57 a moved folder's staged work dropped" wb_killed launch-item.sh 's/ git diff-index --cached .* && git -C/ true; git -C/' wb_moved_away
mut_run hooks/launch-item.sh "M58 an uploadpack refused in a full clone" wb_killed launch-item.sh "s/^  local prog=.*/  local prog='((filter|hook)|remote)'/" wb_pinned
mut_run hooks/session-launch.sh "M59 the fetch starts a gc" wb_killed session-launch.sh 's/^\(GIT_FETCH_SAFE=.*\) -c maintenance.auto=false /\1 /' wb_gc
mut_run hooks/launch-item.sh "M60 partialclonefilter alone not read as partial" wb_killed launch-item.sh 's/(promisor|partialclonefilter)/(promisor)/' wb_partial
mut_run hooks/launch-item.sh "M61 a stop while --prepare or an app item fills its tree not handled" wb_killed launch-item.sh 's/^  wt_guard "\$1"$/  WT_FAIL="$1"; WT_MADE=""; WT_TRAP=""/' wb_stopped_filling
mut_run hooks/launch-item.sh "M62 a failed fill ignored" wb_killed launch-item.sh 's/^    || wt_unmake "session-launch .*/    || true/' wb_fill_fails
rm -rf -- "${wb_t:?}"
