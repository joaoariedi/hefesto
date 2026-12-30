#!/usr/bin/env bash
# HEF-95 FR-006: what a headless launch does beside an empty .git/config.lock. There `claude -w` makes the worktree, as
# session-launch.sh starts it: on a board with a `branches` block (origin/HEAD at dev, worktree.baseRef pinned) and on one
# without. Each runs in two scratch clones, one with the lock and one without (the control). It starts Claude Code four
# times, one short haiku turn each. Run it in a terminal outside the sandbox; nothing is deleted.
# Usage: bash .specify/specs/config-lock-worktree/measure.sh
set -u
T="$(mktemp -d)" || exit 1
echo "git: $(git --version); claude: $(claude --version); scratch folder: $T"
git init -q --bare -b main "$T/r.git" && git init -q -b main "$T/seed" || exit 1
git -C "$T/seed" -c user.email=t@t -c user.name=t commit -q --allow-empty -m a || exit 1
git -C "$T/seed" push -q "$T/r.git" main main:dev || exit 1
for c in block-control block-locked plain-control plain-locked; do
  w="$T/$c"; rc=0; pin=()
  git clone -q "$T/r.git" "$w" || exit 1
  case "$c" in block-*)
    git -C "$w" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/dev   # as wt_point_base leaves it
    pin=(--settings '{"worktree":{"baseRef":"fresh"}}') ;;
  esac
  cp "$w/.git/config" "$T/$c.config"
  case "$c" in *-locked) : > "$w/.git/config.lock" ;; esac
  (cd "$w" && claude -p 'Answer with the word ok.' --model haiku ${pin[@]+"${pin[@]}"} -w HEF-1) \
    > "$T/$c.out" 2>&1 < /dev/null || rc=$?
  echo "== $c: claude exit $rc"
  case "$c" in *-control) [ -e "$w/.claude/worktrees/HEF-1/.git" ] || echo "NO RESULT: claude -w made no worktree even without the lock (signed in? outside the sandbox?); ignore ${c%-control}-locked" ;; esac
  echo "worktree: $([ -e "$w/.claude/worktrees/HEF-1/.git" ] && echo made || echo none)"
  echo "branch: $(git -C "$w" rev-parse -q --verify refs/heads/worktree-HEF-1 || echo none)"
  echo "config: $(cmp -s "$w/.git/config" "$T/$c.config" && echo unchanged || echo changed)"
  echo "upstream: $(git -C "$w" config --get-regexp '^branch\.worktree-HEF-1\.' || echo none)"
  echo "lock: $([ -e "$w/.git/config.lock" ] && echo there || echo none)"
  echo "output:"; head -c 600 "$T/$c.out"; echo
done
