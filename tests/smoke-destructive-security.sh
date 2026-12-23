# shellcheck shell=bash
# shellcheck disable=SC2016,SC2088  # commands are single-quoted on purpose: the hook reads them as text, never runs them
#
# destructive-floor (HEF-75) smoke checks, part 24s: block-destructive-commands.sh honours the CLAUDE_ALLOW_DESTRUCTIVE=1
# prefix only in a person's interactive session (destructive-floor/FR-001..FR-003, FR-011), refuses a short floor in
# every session (FR-004..FR-008), words its denial for who reads it (FR-009, FR-010), keeps today's passes (FR-014), and
# the docs say who may use the prefix (FR-012). Part 24m (tests/smoke-destructive-security-mut.sh) mutates the hook
# against these rows and removes the fixture.
#
# Every interactive row runs the hook under `env -u HEFESTO_WORKER` (the suite may itself run inside a worker).
#
# T018 timing (round 3 change 7): `ledger.sh branches` in fixture R, five runs, Linux 7.3.7-arch1-1, 2026-12-14:
# 30 ms, 31 ms, 30 ms, 30 ms, 30 ms — pass (the slowest under 1.5 s, half the 3 s bound). bdx_timing below measures it
# again on every run.
#
# SOURCED by tests/smoke.sh after the other parts (needs REPO, SMOKE_HOME as HOME, ok, bad, head_).

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] || ! declare -F ok bad head_ >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-destructive-security.sh: source it from tests/smoke.sh (needs REPO, SMOKE_HOME as HOME, ok, bad, head_)"
  else echo "tests/smoke-destructive-security.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

head_ "Destructive floor: the prefix is a person's, the floor is nobody's (HEF-75 destructive-floor)"

# --- Fixture (T002) -------------------------------------------------------------------------------------------------
# destructive-floor/FR-001 destructive-floor/FR-005 destructive-floor/FR-006
bdx_t="$(cd "$(mktemp -d)" && pwd -P)"
BDX_R="$bdx_t/p1/repo"; BDX_W="$bdx_t/p3/wt"; BDX_L="$bdx_t/p2/link"; BDX_O="$bdx_t/p1/other"
BDX_D="$bdx_t/p4/detached"; BDX_B="$bdx_t/p5/broken"
bdx_git() { git -C "$1" -c user.name=smoke -c user.email=smoke@example.invalid "${@:2}"; }
bdx_repo() { # $1 folder, $2 its .claude/project-status.json → a committed repository on main
  mkdir -p "$1/.claude" "$1/sub" && git -C "$1" init -q -b main && printf '%s\n' "$2" > "$1/.claude/project-status.json" \
    && printf 'x\n' > "$1/sub/f" && bdx_git "$1" add -A && bdx_git "$1" commit -qm init
}
bdx_ok=1
bdx_repo "$BDX_R" '{"branches":{"integration":"dev","environments":["dev","staging"],"protected":["release/*"]}}' || bdx_ok=0
bdx_repo "$BDX_O" '{"branches":{"protected":["hotfix/*"]}}' || bdx_ok=0
bdx_repo "$BDX_B" '{"branches":"not an object"}' || bdx_ok=0
mkdir -p "$bdx_t/p2" "$bdx_t/p3" "$bdx_t/p4" && ln -s "$BDX_R" "$BDX_L" || bdx_ok=0
git -C "$BDX_R" worktree add -q -b staging "$BDX_W" 2>/dev/null || bdx_ok=0
git -C "$BDX_R" worktree add -q --detach "$BDX_D" 2>/dev/null || bdx_ok=0
bdx_sd="$HOME/.cache/hefesto/sessions"; mkdir -p "$bdx_sd"
for bdx_r in plan build deploy orchestrator; do printf '{"role":"%s","worker":false}\n' "$bdx_r" > "$bdx_sd/hef75-$bdx_r-0001.json"; done
printf '{"worker":true}\n' > "$bdx_sd/hef75-worker-0001.json"
printf 'not json at all\n' > "$bdx_sd/hef75-junk-0001.json"
[ "$bdx_ok" = 1 ] || bad "the destructive-floor fixture could not be built (git worktree / init) — every row below is unreliable"

# bdx <person|worker> <sid|-> <cwd> <command> → BDX_RC, BDX_ERR. BDX_PROJ overrides CLAUDE_PROJECT_DIR (default: cwd);
# BDX_HOOK overrides the hook (part 24m points it at a mutant).
bdx() {
  local e=(env); [ -z "${BDX_NOHOME:-}" ] || e+=(-u HOME)   # BDX_NOHOME=1: HOME unset (amendment A1)
  if [ "$1" = worker ]; then e+=(HEFESTO_WORKER=1); else e+=(-u HEFESTO_WORKER); fi
  BDX_ERR="$(jq -n --arg c "$4" --arg s "$2" --arg d "$3" '{tool_input:{command:$c}, session_id:$s, cwd:$d}' \
    | "${e[@]}" CLAUDE_PROJECT_DIR="${BDX_PROJ:-$3}" bash "${BDX_HOOK:-$REPO/hooks/block-destructive-commands.sh}" 2>&1 >/dev/null)"
  BDX_RC=$?
}
# bdr <want> <who> <sid> <cwd> <command> <requirement> → a FAIL naming the row when the exit code differs
bdr() {
  bdx "$2" "$3" "$4" "$5"
  [ "$BDX_RC" = "$1" ] && return 0
  bad "destructive-floor/$6: '$5' ($2, sid $3, cwd ${4#"$bdx_t"/}) — want exit $1, got $BDX_RC: $(head -c 300 <<<"$BDX_ERR")"
  bdx_fail=1
}
P='CLAUDE_ALLOW_DESTRUCTIVE=1'

bdx_fail=0
bdx_lb="$(cd "$BDX_R" && bash "$REPO/hooks/ledger.sh" branches 2>&1)"
[ "$(jq -c '.protected' <<<"$bdx_lb" 2>/dev/null)" = '["dev","main","master","release/*","staging"]' ] \
  || { bad "destructive-floor/FR-006: ledger.sh branches must answer in fixture R (a helper failure, not a lost allow): $(head -c 300 <<<"$bdx_lb")"; bdx_fail=1; }
# T018: five timed runs, pass = the slowest under 1.5 s (half the 3 s bound).
bdx_timing() {
  local s e ms worst=0 all=""
  command -v perl >/dev/null 2>&1 || { printf '  \033[33mskip\033[0m destructive-floor/FR-006 timing: no perl to time ledger.sh branches with\n'; return 0; }
  for _ in 1 2 3 4 5; do
    s=$(perl -MTime::HiRes=time -e 'printf "%d", time*1000' 2>/dev/null || echo 0)
    (cd "$BDX_R" && bash "$REPO/hooks/ledger.sh" branches >/dev/null 2>&1)
    e=$(perl -MTime::HiRes=time -e 'printf "%d", time*1000' 2>/dev/null || echo 0)
    ms=$((e - s)); all="$all ${ms}ms"; [ "$ms" -gt "$worst" ] && worst=$ms
  done
  if [ "$worst" -lt 1500 ]; then ok "destructive-floor/FR-006 timing: ledger.sh branches in fixture R, five runs:$all ($(uname -sr)) — slowest under 1.5 s"
  else bad "destructive-floor/FR-006 timing: ledger.sh branches took$all — the slowest is over 1.5 s, half the 3 s bound (round 3 change 7)"; bdx_fail=1; fi
}
bdx_timing

# --- SC-001: the prefix, by session kind (T003, T011) ---------------------------------------------------------------
# destructive-floor/FR-001 destructive-floor/FR-002 destructive-floor/FR-003 destructive-floor/FR-011
BDX_RH="$P git reset --hard HEAD~1"
bdr 2 worker - "$BDX_R" "$BDX_RH" FR-002
grep -qF CLAUDE_ALLOW_DESTRUCTIVE <<<"$BDX_ERR" && { bad "destructive-floor/FR-009: a worker's denial names the prefix: $BDX_ERR"; bdx_fail=1; }
bdr 2 person hef75-worker-0001 "$BDX_R" "$BDX_RH" FR-001
for bdx_r in plan build deploy; do bdr 2 person "hef75-$bdx_r-0001" "$BDX_R" "$BDX_RH" FR-001; done
bdr 2 worker - "$BDX_R" "HEFESTO_WORKER=0 CLAUDE_CODE_SESSION_ID=hef75-orchestrator-0001 $BDX_RH" FR-001
bdr 0 person - "$BDX_R" "$BDX_RH" FR-003
bdr 0 person hef75-none-00000001 "$BDX_R" "$BDX_RH" FR-003
bdr 0 person hef75-orchestrator-0001 "$BDX_R" "$BDX_RH" FR-003
bdr 0 person hef75-junk-0001 "$BDX_R" "$BDX_RH" FR-011
bdr 0 person '../../etc/passwd' "$BDX_R" "$BDX_RH" FR-011
bdr 2 person - "$BDX_R" 'git reset --hard HEAD~1' FR-003
# FR-011 unknown: a copy of the hook with no lane-lib.sh beside it
bdx_lone="$bdx_t/lone"; mkdir -p "$bdx_lone"; cp "$REPO/hooks/block-destructive-commands.sh" "$bdx_lone/"
BDX_HOOK="$bdx_lone/block-destructive-commands.sh" bdr 2 person - "$BDX_R" "$BDX_RH" FR-011
grep -qF CLAUDE_ALLOW_DESTRUCTIVE <<<"$BDX_ERR" && { bad "destructive-floor/FR-011: the unknown kind's denial names the prefix: $BDX_ERR"; bdx_fail=1; }
[ "$bdx_fail" -eq 0 ] && ok "SC-001: the prefixed reset is refused for a worker (env or record), plan, build and deploy, and with HEFESTO_WORKER=0 written in the command; passes with no record, an orchestrator, a non-JSON record or an invalid sid; refused without lane-lib.sh (destructive-floor/FR-001, FR-002, FR-003, FR-011)"

# --- FR-004 / FR-005 / FR-007a: the rm floor, with the prefix, interactive (T012) -----------------------------------
# destructive-floor/FR-004 destructive-floor/FR-005 destructive-floor/FR-007a destructive-floor/FR-008
bdx_fail=0
for bdx_c in / '/*' '~' '~/' '~/*' '$HOME' '${HOME}' '$HOME/' '${HOME}/*' '"$HOME"' "$HOME" '$HOME/..'; do
  bdr 2 person - "$BDX_R" "$P rm -rf $bdx_c" FR-004
done
bdr 2 person - "$BDX_R" "$P sudo rm -rf /" FR-004
bdr 2 person - "$BDX_R" "$P rm --recursive --force /" FR-004
BDX_PROJ="$BDX_R" bdr 2 person - "$bdx_t" "$P rm -rf $BDX_R" FR-005
BDX_PROJ="$BDX_R" bdr 2 person - "$bdx_t" "$P rm -rf $bdx_t/p1" FR-005
BDX_PROJ="$BDX_R" bdr 2 person - "$bdx_t" "$P rm -rf $BDX_L/" FR-005
bdr 2 person - "$BDX_R" "$P rm -rf ../repo" FR-005
BDX_PROJ="$BDX_R" bdr 2 person - "$BDX_R/sub" "$P rm -rf .." FR-005
BDX_PROJ="$BDX_R" bdr 2 person - "$BDX_L/sub" "$P rm -rf .." FR-005
BDX_PROJ="$BDX_R" bdr 2 person - "$BDX_L/sub" "$P rm -rf ../../repo" FR-005
bdr 2 person - "$BDX_W" "$P rm -rf $BDX_R" FR-005
bdr 2 person - "$BDX_R" "$P rm -rf \"\$PWD\"" FR-005
BDX_PROJ="$BDX_R" bdr 2 person - "$BDX_R/sub" "$P rm -rf \$CLAUDE_PROJECT_DIR" FR-005
for bdx_c in 'if true; then rm -rf /; fi' 'sudo -u root rm -rf /' 'xargs -n 1 rm -rf / </dev/null' 'true && (rm -rf /)' 'true && $(rm -rf /)' 'true; `rm -rf /`'; do
  bdr 2 person - "$BDX_R" "$P $bdx_c" FR-007a
done
for bdx_c in . ./ '*' './*'; do
  bdr 0 person - "$BDX_R" "$P rm -rf $bdx_c" FR-005
  bdr 2 person - "$BDX_R" "rm -rf $bdx_c" FR-005
done
bdr 0 person - "$BDX_R" 'rm -rf node_modules' FR-014
bdr 0 person - "$BDX_R" 'rm -rf ./build' FR-014
bdr 0 person - "$BDX_R" "$P rm -rf sub" FR-005
[ "$bdx_fail" -eq 0 ] && ok "rm floor: every FR-004 spelling and an ancestor of home; the repository root by absolute path, ../<name>, a symlink, the physical .. of a symlinked folder, \$PWD, \$CLAUDE_PROJECT_DIR, and the main checkout from a worktree; then/sudo -u/xargs -n/( )/\$( ) command positions — all refused with the prefix; . ./ * ./* stay prefixable (destructive-floor/FR-004, FR-005, FR-007a, FR-008)"

# --- FR-006: the push floor, with the prefix, interactive (T013) ----------------------------------------------------
# destructive-floor/FR-006 destructive-floor/FR-014
bdx_fail=0
for bdx_c in 'git push -f origin main' 'git push --force origin master' 'git push --force-with-lease origin main' \
  'git push origin +staging' 'git push -f origin HEAD:refs/heads/dev' 'git push -f --all origin' 'git push -f --mirror origin' \
  'git push -f origin release/1.2' 'for b in x; do git push -f origin main; done' \
  'true && (git push -f origin main)' 'true && $(git push --force origin main)' 'true; `git push -f origin main`'; do
  bdr 2 person - "$BDX_R" "$P $bdx_c" FR-006
done
bdr 2 person - "$BDX_W" "$P git push -f origin" FR-006
bdr 2 person - "$BDX_B" "$P git push -f origin feature/x" FR-006
grep -qF 'project-status.json' <<<"$BDX_ERR" || { bad "destructive-floor/FR-006: the broken-config refusal does not name the config: $BDX_ERR"; bdx_fail=1; }
bdr 2 person - "$BDX_R" "$P git -C $BDX_O push -f origin hotfix/1" FR-006
bdr 0 person - "$BDX_R" "$P git push -f origin hotfix/1" FR-006
bdr 0 person - "$BDX_R" 'git push --force-with-lease origin feature/x' FR-014
bdr 0 person - "$BDX_R" "$P git push --force origin feature/x" FR-006
bdr 0 person - "$BDX_D" "$P git push -f origin" FR-006
bdr 2 person - "$BDX_D" 'git push -f origin' FR-006
bdr 2 person - "$BDX_D" "$P git push -f --all origin" FR-006      # no current branch: only --all makes it floor
bdr 2 person - "$BDX_D" "$P git push --force --mirror origin" FR-006
# main-checkout union: W's own config shrunk to integration main — R's model still protects release/*
printf '{"branches":{"integration":"main"}}\n' > "$BDX_W/.claude/project-status.json"
bdr 2 person - "$BDX_W" "$P git push -f origin release/1.2" FR-006
git -C "$BDX_W" checkout -q -- .claude/project-status.json
# the bound: a ledger.sh that answers after 5 s is cut at 3 s, and the cut refuses
bdx_slow="$bdx_t/slow"; mkdir -p "$bdx_slow"
cp "$REPO/hooks/block-destructive-commands.sh" "$REPO/hooks/lane-lib.sh" "$REPO/hooks/run-bounded.sh" "$bdx_slow/"
printf '#!/bin/bash\nsleep 5\necho %s\n' "'{\"protected\":[\"main\",\"master\"]}'" > "$bdx_slow/ledger.sh"
BDX_HOOK="$bdx_slow/block-destructive-commands.sh" bdr 2 person - "$BDX_R" "$P git push -f origin feature/x" FR-006
[ "$bdx_fail" -eq 0 ] && ok "push floor: -f/--force/lease to main or master, +refspec, refs/heads/, no refspec on a protected branch, --all, --mirror, a branches.protected glob, a broken config (named), a for-loop body, the main checkout's model from a shrunk worktree, a 5 s ledger cut at 3 s, and git -C another repository's model — refused with the prefix; a lease or prefixed force to feature/x and a detached HEAD pass (destructive-floor/FR-006, FR-014)"

# --- FR-007: mkfs and dd (T014) --------------------------------------------------------------------------------------
# destructive-floor/FR-007
bdx_fail=0
bdr 2 person - "$BDX_R" "$P mkfs.ext4 /dev/sdb1" FR-007
bdr 2 person - "$BDX_R" "$P sudo mkfs /dev/sdb" FR-007
bdr 2 person - "$BDX_R" "$P dd if=x of=/dev/sda" FR-007
bdr 2 person - "$BDX_R" "$P dd if=x of=/dev/nvme0n1 bs=1M" FR-007
for bdx_c in 'dd if=/dev/zero of=/dev/null' 'dd if=/dev/zero of=./img bs=1M' 'dd if=x of=/dev/shm/x' 'dd if=x of=/dev/fd/1' 'echo mkfs is a word here' 'true && (dd if=/dev/zero of=/dev/null)'; do
  bdr 0 person - "$BDX_R" "$bdx_c" FR-007
done
[ "$bdx_fail" -eq 0 ] && ok "disk floor: mkfs.ext4, sudo mkfs and dd onto /dev/sda or /dev/nvme0n1 refused with the prefix; dd to /dev/null, ./img, /dev/shm and /dev/fd/1 pass (destructive-floor/FR-007)"

# --- The code review's spellings (HEF-75 review round 1): each was let through before its fix ----------------------
# destructive-floor/FR-001 destructive-floor/FR-002 destructive-floor/FR-004 destructive-floor/FR-005
# destructive-floor/FR-006 destructive-floor/FR-007 destructive-floor/FR-007a destructive-floor/FR-011
bdx_fail=0
NL=$'\n'; TB=$'\t'
bdr 2 worker - "$BDX_R" "rm -rf \\${NL}/" FR-004                          # a backslash-newline continuation
bdr 2 person - "$BDX_R" "$P git push --force \\${NL} origin main" FR-006
bdr 2 person - "$BDX_R" "echo \"don't\"; $P rm -rf ~; echo \"can't\"" FR-004   # an apostrophe inside a quoted word
bdr 2 person - "$BDX_R" "echo \\\"; $P rm -rf ~; echo \\\"" FR-004               # escaped quotes
bdr 2 worker - "$BDX_R" "cat <<<foo${NL}rm -rf ~" FR-004                  # a here-string is not a heredoc
bdr 2 person - "$BDX_R" "cat <<-EOF${NL}${TB}body${NL}${TB}EOF${NL}$P rm -rf ~" FR-004
# Amendment A1: a floor command named inside a heredoc is refused — the accepted cost (it passed before A1)
bdr 2 person - "$BDX_R" "git commit -m \"\$(cat <<'EOF'${NL}never rm -rf / here${NL}EOF${NL})\"" FR-002
bdx_sp="$bdx_t/sp ace/repo"; mkdir -p "$bdx_sp" && git -C "$bdx_sp" init -q
BDX_PROJ="$bdx_sp" bdr 2 person - "$bdx_t" "$P rm -rf \"$bdx_sp\"" FR-005     # a quoted root with a space
BDX_PROJ="$bdx_sp" bdr 2 worker - "$bdx_t" "rm -rf $bdx_t/sp\\ ace/repo" FR-005
BDX_PROJ="$bdx_sp" bdr 0 person - "$bdx_t" "$P rm -rf \"$bdx_sp/a dir\"" FR-005
for bdx_c in '/*/' '~/*/' '/**' '--r -f ~' '--recurs ~'; do bdr 2 person - "$BDX_R" "$P rm -rf $bdx_c" FR-004; done
bdr 2 person - "$BDX_R" "$P rm --r -f ~" FR-004
bdr 2 person - "$HOME" "$P rm -rf ." FR-004                               # . standing in home is home
bdr 2 person - "$HOME" "$P rm -rf *" FR-004
for bdx_c in 'exec rm -rf /' 'nohup rm -rf /' 'command rm -rf /' 'time -p rm -rf /' 'if false; then :; else rm -rf /; fi' \
  'if rm -rf ~; then echo x; fi' 'while rm -rf ~; do break; done' 'env -u FOO rm -rf /' 'nice -n 5 mkfs.ext4 /dev/sdb1' \
  'timeout 60 git push -f origin main' 'timeout -k 5 60 git push -f origin main' 'out=$(git push -f origin main)'; do
  bdr 2 person - "$BDX_R" "$P $bdx_c" FR-007a
done
for bdx_c in 'git push --mirror origin' 'git push -f --branches origin' 'git push -f origin refs/heads/*:refs/heads/*' \
  'git push origin +refs/heads/*:refs/heads/*' 'git push -f origin 2>&1' 'git push -f origin 2>&1 | tail -5' \
  'git push --force origin > /dev/null' 'git push -f origin # force it' 'git push -f origin @' 'git push -f origin heads/main' \
  'git push --force-with-lease origin $(git branch --show-current)' 'git push -uf origin main'; do
  bdr 2 person - "$BDX_R" "$P $bdx_c" FR-006
done
bdr 2 worker - "$BDX_R" 'git push --mirror origin' FR-006                   # no -f: --mirror forces anyway
bdr 2 person - "$BDX_R" "$P dd if=x of=/dev/shm/../sda" FR-007
for bdx_c in 'dd if=x of=/dev/tty' 'dd if=x of=/dev/zero' 'dd if=x of=/dev/full' 'dd if=x of=/dev/stdout' 'dd if=x of=/dev/stderr'; do
  bdr 0 person - "$BDX_R" "$bdx_c" FR-007
done
bdx_e="$(jq -n --arg c "$BDX_RH" --arg d "$BDX_R" '{tool_input:{command:$c}, session_id:"-", cwd:$d}' \
  | env HEFESTO_WORKER=true CLAUDE_PROJECT_DIR="$BDX_R" bash "$REPO/hooks/block-destructive-commands.sh" >/dev/null 2>&1; echo $?)"
[ "$bdx_e" = 2 ] || { bad "destructive-floor/FR-001: HEFESTO_WORKER=true (set, not 0) is a worker — want exit 2, got $bdx_e"; bdx_fail=1; }
bdx_e="$(jq -n --arg c "$BDX_RH" --arg d "$BDX_R" '{tool_input:{command:$c}, session_id:"-", cwd:$d}' \
  | env HEFESTO_WORKER=0 CLAUDE_PROJECT_DIR="$BDX_R" bash "$REPO/hooks/block-destructive-commands.sh" >/dev/null 2>&1; echo $?)"
[ "$bdx_e" = 0 ] || { bad "destructive-floor/FR-001: HEFESTO_WORKER=0 is not a worker — want exit 0, got $bdx_e"; bdx_fail=1; }
bdr 0 worker - "$BDX_R" "$P ls" FR-002                                     # the prefix is ignored, not a refusal
bdr 0 person hef75-build-0001 "$BDX_R" "$P git status" FR-002
bdx_unr="$bdx_t/unreadable"; mkdir -p "$bdx_unr"; cp "$REPO/hooks/block-destructive-commands.sh" "$REPO/hooks/lane-lib.sh" "$bdx_unr/"
chmod 000 "$bdx_unr/lane-lib.sh"
BDX_HOOK="$bdx_unr/block-destructive-commands.sh" bdr 2 person - "$BDX_R" "$BDX_RH" FR-011   # unreadable library: unknown, not exit 1
chmod 600 "$bdx_unr/lane-lib.sh"
bdx_w="$(jq -n --arg c 'rm -rf /CLAUDE_ALLOW_DESTRUCTIVE=1/..' '{tool_input:{command:$c}}' | env HEFESTO_WORKER=1 bash "$REPO/hooks/block-destructive-commands.sh" 2>&1 >/dev/null)"
grep -qF CLAUDE_ALLOW_DESTRUCTIVE <<<"$bdx_w" && { bad "destructive-floor/FR-009: a worker's denial echoes the prefix's name from the command: $bdx_w"; bdx_fail=1; }
# many forced pushes read the branch model once per folder: four segments against a 2 s ledger stay well under 10 s
bdx_two="$bdx_t/two"; mkdir -p "$bdx_two"
cp "$REPO/hooks/block-destructive-commands.sh" "$REPO/hooks/lane-lib.sh" "$REPO/hooks/run-bounded.sh" "$bdx_two/"
printf '#!/bin/bash\nsleep 2\necho %s\n' "'{\"protected\":[\"release/*\"]}'" > "$bdx_two/ledger.sh"
bdx_s=$SECONDS
BDX_HOOK="$bdx_two/block-destructive-commands.sh" bdr 2 person - "$BDX_R" \
  "git push -f origin a; git push -f origin b; git push -f origin c; $P git push -f origin release/1" FR-006
[ $((SECONDS - bdx_s)) -lt 6 ] || { bad "destructive-floor/FR-006: four forced pushes took $((SECONDS - bdx_s)) s — the branch model is read per segment, not once (spec D8)"; bdx_fail=1; }
[ "$bdx_fail" -eq 0 ] && ok "review round 1: backslash-newline, apostrophes and escaped quotes, here-strings and <<- bodies, a quoted root with a space, /*/ ~/*/ /** and --r, . and * standing in home, exec/nohup/command/time/else/if/while/env -u/nice/timeout/NAME=\$( command positions, --mirror without -f, --branches, wildcard refspecs, redirects and comments after the remote, @ and heads/, a \$( ) refspec, -uf, dd through /dev/shm/.., HEFESTO_WORKER=true, a worker's harmless prefix, an unreadable lane-lib.sh, the prefix's name in a worker's echo, and one ledger read for many pushes (destructive-floor/FR-001, FR-002, FR-004..FR-007a, FR-009, FR-011)"

# --- Amendment A1: verify round 1's 12 reproduced bypasses, each refused (T030, T031, T033) -------------------------
# destructive-floor/FR-002 destructive-floor/FR-004 destructive-floor/FR-005 destructive-floor/FR-006
# destructive-floor/FR-007 destructive-floor/FR-011
bdx_fail=0
BDX_A1_HEREDOC="$P echo \"<<EOF\"${NL}rm -rf /"                                 # 1. an opener inside quotes
BDX_A1_DELIM="$P cat <<'EO.F'${NL}x${NL}EO.F${NL}rm -rf ~${NL}EO"                 # 2. a delimiter read short
BDX_A1_TWOLINE="echo \"a${NL}b\" ; git reset --hard ; echo \"c\""               # 3. dev's hook refused it (worker)
BDX_A1_ESCQ="$P echo 'a\\'; rm -rf ~; echo '\\'"                                 # 4. \' (no escape in '…')
BDX_A1_REDIR="$P git push -f origin main>/dev/null"                             # 5. a glued redirect
BDX_A1_SUBST="$P rm -rf \"\$(echo /)\""                                          # 6. a quoted command substitution
BDX_A1_GITDIR="$P git --git-dir $BDX_O/.git push -f origin hotfix/1"             # 7. --git-dir names the repository
BDX_A1_DD="$P dd if=x of=//dev/sda"                                              # 8. //dev
BDX_A1_TUSER="$P rm -rf ~$(id -un)"                                             # 9a. ~user
BDX_A1_BSL="$P rm -rf \\/"                                                       # 9b. \/
BDX_A1_GLOB="$P rm -rf ${HOME%?}?"                                               # 9c. a glob naming home
BDX_A1_QUOTE="$P echo \"a${NL}b\" ; rm -rf ~ ; echo \"c\""                       # a quote over two lines
BDX_A1_SHC="$P sh -c 'rm -rf ~'"
bdr 2 person - "$BDX_R" "$BDX_A1_HEREDOC" FR-004
bdr 2 person - "$BDX_R" "$BDX_A1_DELIM" FR-004
bdr 2 worker - "$BDX_R" "$BDX_A1_TWOLINE" FR-002
bdr 2 person - "$BDX_R" "$BDX_A1_ESCQ" FR-004
bdr 2 person - "$BDX_R" "$BDX_A1_REDIR" FR-006
bdr 2 person - "$BDX_R" "$BDX_A1_SUBST" FR-004
bdr 2 person - "$BDX_R" "$BDX_A1_GITDIR" FR-006
bdr 2 person - "$BDX_R" "$BDX_A1_DD" FR-007
bdr 2 person - "$BDX_R" "$BDX_A1_TUSER" FR-004
bdr 2 person - "$BDX_R" "$BDX_A1_BSL" FR-004
bdr 2 person - "$BDX_R" "$BDX_A1_GLOB" FR-004
bdr 2 person - "$BDX_R" "$BDX_A1_QUOTE" FR-004
bdr 2 person - "$BDX_R" "$BDX_A1_SHC" FR-004
for bdx_c in "eval 'rm -rf ~'" 'bash -c "git push -f origin main"' "git push \\${NL}-f origin feature/x" "rm -rf \`echo /tmp/x\`"; do
  bdr 2 person - "$BDX_R" "$P $bdx_c" FR-002
done
bdr 2 worker - "$BDX_R" "$BDX_A1_SUBST" FR-002
# 10. HOME unset: no crash into an allow (dev's hook refused here)
BDX_NOHOME=1 bdr 2 worker - "$BDX_R" 'git reset --hard' FR-002
BDX_NOHOME=1 bdr 2 person - "$BDX_R" "$P rm -rf ~" FR-004
BDX_NOHOME=1 bdr 0 person - "$BDX_R" "$P rm -rf sub" FR-011
# any internal failure denies: input jq cannot read
bdx_e="$(printf 'not json\n' | env -u HEFESTO_WORKER bash "$REPO/hooks/block-destructive-commands.sh" 2>&1 >/dev/null)"; bdx_rc=$?
{ [ "$bdx_rc" = 2 ] && grep -qF 'block-destructive-commands.sh failed internally' <<<"$bdx_e"; } \
  || { bad "destructive-floor/FR-011: unreadable input must be refused naming the hook — got exit $bdx_rc: $bdx_e"; bdx_fail=1; }
# 11. the time limit: three folders read at 2 s each — the third read is not started, and the hook ends inside 10 s
bdx_three="$bdx_t/three"; mkdir -p "$bdx_three"
cp "$REPO/hooks/block-destructive-commands.sh" "$REPO/hooks/lane-lib.sh" "$REPO/hooks/run-bounded.sh" "$bdx_three/"
printf '#!/bin/bash\nsleep 2\necho %s\n' "'{\"protected\":[\"release/*\"]}'" > "$bdx_three/ledger.sh"
BDX_A1_THREE="$P git push -f origin a; git -C $BDX_O push -f origin b; git -C $BDX_B push -f origin c"
bdx_s=$SECONDS
BDX_HOOK="$bdx_three/block-destructive-commands.sh" bdr 2 person - "$BDX_R" "$BDX_A1_THREE" FR-006
[ $((SECONDS - bdx_s)) -lt 10 ] || { bad "destructive-floor/FR-006: three folders took $((SECONDS - bdx_s)) s — past the hook's 10 s limit"; bdx_fail=1; }
# not floor-shaped: hard text is read as before, whatever its quoting
for bdx_c in 'echo "$(date)"; rm -f x' "git commit -m \"a${NL}b\"" "cat <<'EOF'${NL}git push is fine${NL}EOF" 'git push origin "$(git branch --show-current)"'; do
  bdr 0 person - "$BDX_R" "$bdx_c" FR-014
done
[ "$bdx_fail" -eq 0 ] && ok "amendment A1: a quoted heredoc opener, a short delimiter, a two-line quote (worker, as dev refused it), an escaped quote, a glued redirect, \$( ), --git-dir, //dev, ~user, \\/, a glob naming home, eval, sh -c and bash -c, a backtick, a backslash-newline flag — refused with the prefix; HOME unset and unreadable input refuse instead of crashing; a third folder's read past the time limit is refused inside 10 s; hard text with no floor command passes (destructive-floor/FR-002, FR-004..FR-007, FR-011, FR-014)"

# --- Rework (T040–T042): an internal error inside any floor check denies, on bash 3.2 as on bash 5 --------------------
# destructive-floor/FR-002 destructive-floor/FR-011
# Root cause (reproduced in docker bash:3.2): bash 3.2 runs the EXIT trap after a fatal error (an unbound variable under
# set -u) with $? = 0 in the MAIN shell, so a trap that read 0 as "allowed" let the command run. The hook now allows only
# through allow(), which marks the exit as planned; an exit 0 it did not plan is a failure. Each floor check gets two
# faults at its head: an unbound variable (the real error — red on bash 3.2) and an unplanned `exit 0` (what bash 3.2
# makes of that error — red on every bash). Each command passes without the fault.
bdx_fail=0
bdx_inject() { # <function> <statement> → BDX_HOOK = the hook with the statement at the head of that function
  local d="$bdx_t/inject" f; rm -rf -- "${d:?}"; mkdir -p "$d"
  for f in "$REPO"/hooks/*.sh; do ln -s "$f" "$d/${f##*/}"; done
  rm -f "$d/block-destructive-commands.sh"
  sed "s/^$1() {\$/$1() { $2;/" "$REPO/hooks/block-destructive-commands.sh" > "$d/block-destructive-commands.sh"
  BDX_HOOK="$d/block-destructive-commands.sh"
  cmp -s "$REPO/hooks/block-destructive-commands.sh" "$BDX_HOOK" || return 0
  bad "destructive-floor/FR-002: the fault could not be injected into $1"; bdx_fail=1
}
for bdx_f in "floor_rm_segment|$P rm -rf sub" "floor_push_segment|$P git push -f origin feature/x" \
  "floor_disk_segment|dd if=/dev/zero of=/dev/null"; do
  bdx_fn="${bdx_f%%|*}"; bdx_c="${bdx_f#*|}"
  unset BDX_HOOK   # the real hook: the previous function's injected copy must not answer for this one
  bdr 0 person - "$BDX_R" "$bdx_c" FR-014
  for bdx_fs in ': "$HEF75_INJECTED_UNSET"' 'exit 0'; do
    bdx_inject "$bdx_fn" "$bdx_fs"
    bdr 2 person - "$BDX_R" "$bdx_c" FR-002
    grep -qF 'block-destructive-commands.sh failed internally' <<<"$BDX_ERR" \
      || { bad "destructive-floor/FR-011: a fault ($bdx_fs) in $bdx_fn must be refused naming the hook: $(head -c 300 <<<"$BDX_ERR")"; bdx_fail=1; }
  done
done
# HEF-75 review F1/F3: floor helpers that run inside $( ) where set -e is off (floor_shaped in an `if`, push_models in
# `|| deny_floor`) — a failure there was lost and read as "no floor command" / "no protected branch". The faults are an
# unbound variable (bash 3.2 exits 1 inside $( ), measured) and a plain failing exit; an exit 0 inside $( ) is not one
# bash can produce from an error, so it is not a row.
for bdx_f in "top_segments|$P rm -rf sub" "model_dirs|$P git push -f origin feature/x"; do
  bdx_fn="${bdx_f%%|*}"; bdx_c="${bdx_f#*|}"
  for bdx_fs in ': "$HEF75_INJECTED_UNSET"' 'exit 3'; do
    bdx_inject "$bdx_fn" "$bdx_fs"
    bdr 2 person - "$BDX_R" "$bdx_c" FR-002
    grep -qF 'block-destructive-commands.sh failed internally' <<<"$BDX_ERR" \
      || { bad "destructive-floor/FR-011: a fault ($bdx_fs) in $bdx_fn must be refused naming the hook: $(head -c 300 <<<"$BDX_ERR")"; bdx_fail=1; }
  done
done
bdx_inject top_segments 'exit 3'
bdr 2 person - "$BDX_R" "$P bash -c \"rm -rf /\"" FR-004   # F1's own command: the hard-text floor no longer skipped
unset BDX_HOOK
[ "$bdx_fail" -eq 0 ] && ok "rework: an unbound variable and an unplanned exit 0 inside the rm, push and disk floor checks, and an unbound variable or a failing exit inside top_segments and model_dirs (run in \$( )), are each refused naming the hook, and each command passes without the fault (destructive-floor/FR-002, FR-004, FR-011)"

# --- Verify round 2: the nine reproduced findings, each refused (or, for the over-match, passed) ---------------------
# destructive-floor/FR-001 destructive-floor/FR-002 destructive-floor/FR-004 destructive-floor/FR-005
# destructive-floor/FR-006 destructive-floor/FR-007 destructive-floor/FR-007a destructive-floor/FR-014
bdx_fail=0
BDX_V2_SHX="$P bash -x -c \"rm -rf /\""                                          # F1: options before the -c
BDX_V2_PSUB="$P cat <(rm -rf ~)"                                                 # F5: process substitution
BDX_V2_ABBR="$P git push --force-with-l origin main"                              # F4: a long option's prefix
BDX_V2_HOMEQ="$P rm -rf \"\${HOME:?}\""                                          # F6: \${HOME:?}
BDX_V2_GITDIR="$P GIT_DIR=$BDX_R/.git git push -f origin release/1.2"           # F7: GIT_DIR names the repository
BDX_V2_ELSE="$P GIT_DIR=$BDX_O/.git git push -f origin release/1.2"             # F7: the session's own model is kept
BDX_V2_OVER="git push origin feature/x && ls -f \"\$(pwd)\""                     # F2: the -f is ls's
BDX_V2_MKFS="$P sh -c 'mkfs.ext4 /dev/sdb1'"                                     # F9: only the hard-text rule sees it
BDX_V2_DD="$P eval 'dd if=x of=/dev/sda'"
for bdx_c in 'bash -x -c "rm -rf /"' 'bash -o errexit -c "rm -rf /"' 'cat <(rm -rf ~)' 'git push --force-with-l origin main' \
  'git push --mirr origin' 'rm -rf "${HOME:?}"'; do
  bdr 2 worker - "$BDX_R" "$bdx_c" FR-002
done
for bdx_c in "$BDX_V2_SHX" "$BDX_V2_PSUB" "$BDX_V2_ABBR" "$BDX_V2_HOMEQ" "$BDX_V2_GITDIR" "$BDX_V2_ELSE" "$BDX_V2_MKFS" "$BDX_V2_DD" \
  "$P git push --mirr origin" "$P git push --forc origin main" "$P git push -f --al origin" "$P rm -rf \${HOME%/*}" \
  "$P rm -rf \${HOME:-/x}" "$P git --work-tree=$BDX_O push -f origin release/1.2" "$P git push 2>&1 -f origin main" \
  "$P sudo -p x rm -rf /"; do
  bdr 2 person - "$BDX_R" "$bdx_c" FR-004
done
export HEF75_ROOT="$BDX_R"
BDX_PROJ="$BDX_R" bdr 2 person - "$bdx_t" "$P rm -rf \"\$HEF75_ROOT\"" FR-005  # a variable from the environment
BDX_PROJ="$BDX_R" bdr 2 person - "$bdx_t" "$P rm -rf \${HEF75_ROOT}/sub/.." FR-005
BDX_PROJ="$BDX_R" bdr 0 person - "$bdx_t" "$P rm -rf \${HEF75_ROOT}/sub" FR-005
unset HEF75_ROOT
BDX_PROJ="$BDX_O" bdr 2 person - "$BDX_O" "$BDX_V2_GITDIR" FR-006              # from O: GIT_DIR still names R
bdr 0 person - "$BDX_R" "$P rm -rf \$HOMEDIR" FR-005                            # \$HOMEDIR is not \$HOME
for bdx_c in "$BDX_V2_OVER" 'git push origin x && echo "$(date +%F)"' 'rm a && grep -r x "$(pwd)"' 'git push origin "release-$(date +%F)"'; do
  bdr 0 person - "$BDX_R" "$bdx_c" FR-014                                        # F2, F3: not floor-shaped
done
# F8: a stage lane's record outlives the 30-day pruning; a record with no role does not
bdx_pr="$bdx_t/prune"; mkdir -p "$bdx_pr"
printf '{"role":"build","worker":false}\n' > "$bdx_pr/lane-old-0001.json"; printf '{"role":"","worker":false}\n' > "$bdx_pr/none-old-0001.json"
printf 'not json\n' > "$bdx_pr/junk-old-0001.json"; printf '{"role":"plan"}\n' > "$bdx_pr/new-0001.json"
touch -t 202001010000 "$bdx_pr/lane-old-0001.json" "$bdx_pr/none-old-0001.json" "$bdx_pr/junk-old-0001.json"
( . "$REPO/hooks/lane-lib.sh" && prune_session_records "$bdx_pr" )
{ [ -f "$bdx_pr/lane-old-0001.json" ] && [ -f "$bdx_pr/new-0001.json" ] && [ ! -e "$bdx_pr/none-old-0001.json" ] && [ ! -e "$bdx_pr/junk-old-0001.json" ]; } \
  || { bad "destructive-floor/FR-001: prune_session_records must keep an old lane record and drop old role-less ones: $(ls "$bdx_pr" | tr '\n' ' ')"; bdx_fail=1; }
grep -qF 'prune_session_records "$SDIR"' "$REPO/hooks/session-start-context.sh" \
  || { bad "destructive-floor/FR-001: session-start-context.sh no longer prunes through prune_session_records"; bdx_fail=1; }
[ "$bdx_fail" -eq 0 ] && ok "verify round 2: bash -x -c and -o errexit -c, <( ), --force-with-l/--mirr/--forc/--al, \${HOME:?} \${HOME%/*} \${HOME:-…} and an environment variable naming a root, GIT_DIR (both ways) and --work-tree, 2>&1 before -f, sudo -p, mkfs and dd seen only by the hard-text rule — refused; a forced push or recursive rm across a separator is not floor-shaped; \$HOMEDIR is not home; a lane's session record outlives the pruning (destructive-floor/FR-001, FR-002, FR-004..FR-007a, FR-014)"

# --- Amendment A1: no regression against dev's hook (T032) ---------------------------------------------------------
# destructive-floor/FR-002 destructive-floor/FR-014
# dev's hook is the one HEF-75 replaces (last changed in ab454b9): whatever it refused, the branch refuses.
bdx_fail=0; bdx_n=0
bdx_dev="$bdx_t/dev-hook"; mkdir -p "$bdx_dev"
if git -C "$REPO" show ab454b9b38f087d30529e1a6254326328f0448ca:hooks/block-destructive-commands.sh > "$bdx_dev/block-destructive-commands.sh" 2>/dev/null; then
  BDX_CORPUS=('git push --force origin feature/x' 'git push origin +feature/x' 'git reset --hard' 'git branch -D x' 'git clean -fdx'
    'rm -rf .' 'rm -rf /' 'git push -f --all origin' 'git push -f origin main' 'git push -f origin release/1.2' "$BDX_A1_TWOLINE" "$BDX_A1_HEREDOC" "$BDX_A1_ESCQ" "$BDX_A1_QUOTE"
    "echo 'a${NL}b' ; git branch -D x ; echo 'c'" "git commit -m \"x${NL}y\" && git clean -fdx" "cat <<<foo${NL}git reset --hard"
    "echo \"it's\" ; git reset --hard" 'rm -rf ~ # done' 'cd /tmp && rm -rf ~' 'rm -rf "$HOME"' 'git push --force origin main'
    "rm -rf \\${NL}/" 'echo "don'"'"'t"; git reset --hard; echo "can'"'"'t"' 'git push origin +main' 'sudo rm -rf /')
  for bdx_who in worker person; do
    for bdx_p in "" "$P "; do
      for bdx_c in "${BDX_CORPUS[@]}"; do
        BDX_HOOK="$bdx_dev/block-destructive-commands.sh" bdx "$bdx_who" - "$BDX_R" "$bdx_p$bdx_c"; bdx_d=$BDX_RC
        [ "$bdx_d" = 2 ] || continue
        bdx_n=$((bdx_n + 1)); bdx "$bdx_who" - "$BDX_R" "$bdx_p$bdx_c"
        [ "$BDX_RC" = 2 ] || { bad "destructive-floor/FR-014: dev's hook refuses '$bdx_p$bdx_c' ($bdx_who), the branch's exits $BDX_RC"; bdx_fail=1; }
      done
    done
  done
  [ "$bdx_n" -gt 20 ] || { bad "destructive-floor/FR-014: dev's hook refused only $bdx_n corpus commands — the comparison is vacuous"; bdx_fail=1; }
  [ "$bdx_fail" -eq 0 ] && ok "amendment A1: every one of the $bdx_n corpus commands dev's hook refuses (worker and person, with and without the prefix) the branch refuses too (destructive-floor/FR-002, FR-014)"
else
  bad "destructive-floor/FR-014: dev's hook (ab454b9) is not in this clone's history — the no-regression part cannot run (fetch full history)"
fi

# --- SC-003: the denial text by who reads it (T015) -----------------------------------------------------------------
# destructive-floor/FR-009 destructive-floor/FR-010
bdx_fail=0
BDX_NONFLOOR=('git push --force origin feature/x' 'git push origin +feature/x' 'git reset --hard' 'git branch -D x' 'git clean -fdx' 'rm -rf .')
BDX_FLOOR=('rm -rf /' 'git push -f --all origin' 'git push -f origin main' 'git push -f origin release/1.2' 'mkfs.ext4 /dev/sdb1' 'dd if=x of=/dev/sda')
bdx_text() { # $1 who, $2 sid, $3 kind (nonfloor|floor), $4 command[, $5 cwd] → a FAIL when the text is wrong for the reader
  bdx "$1" "$2" "${5:-$BDX_R}" "$4"
  [ "$BDX_RC" = 2 ] || { bad "destructive-floor/FR-009: '$4' ($1 $2) should be refused, got $BDX_RC"; bdx_fail=1; return; }
  if [ "$1:$2" = person:- ]; then
    if [ "$3" = nonfloor ]; then grep -qF CLAUDE_ALLOW_DESTRUCTIVE=1 <<<"$BDX_ERR" || { bad "destructive-floor/FR-010: an interactive non-floor denial lost the prefix: $BDX_ERR"; bdx_fail=1; }
    else { ! grep -qF CLAUDE_ALLOW_DESTRUCTIVE <<<"$BDX_ERR" && grep -qF 'outside Claude Code' <<<"$BDX_ERR"; } || { bad "destructive-floor/FR-010: an interactive floor denial offers the prefix or omits 'outside Claude Code': $BDX_ERR"; bdx_fail=1; }; fi
    return
  fi
  grep -qF CLAUDE_ALLOW_DESTRUCTIVE <<<"$BDX_ERR" && { bad "destructive-floor/FR-009: a $1/$2 denial names the prefix: $BDX_ERR"; bdx_fail=1; }
  grep -qF 'stop and report the exact command' <<<"$BDX_ERR" || { bad "destructive-floor/FR-009: a $1/$2 denial does not say stop and report: $BDX_ERR"; bdx_fail=1; }
  if [ "$3" = nonfloor ]; then grep -qF 'safer form' <<<"$BDX_ERR" || { bad "destructive-floor/FR-009: a $1/$2 non-floor denial does not point to the safer form: $BDX_ERR"; bdx_fail=1; }
  else ! grep -qF 'safer form' <<<"$BDX_ERR" || { bad "destructive-floor/FR-009: a $1/$2 floor denial offers a safer form (stop-only): $BDX_ERR"; bdx_fail=1; }; fi
}
for bdx_who in 'worker -' 'person hef75-build-0001' 'person hef75-deploy-0001' 'person -'; do
  # shellcheck disable=SC2086  # $bdx_who is "<who> <sid>" on purpose
  for bdx_c in "${BDX_NONFLOOR[@]}"; do bdx_text ${bdx_who} nonfloor "$bdx_c"; done
  # shellcheck disable=SC2086
  for bdx_c in "${BDX_FLOOR[@]}"; do bdx_text ${bdx_who} floor "$bdx_c"; done
  # shellcheck disable=SC2086
  bdx_text ${bdx_who} floor 'git push -f origin feature/x' "$BDX_B"   # the unreadable branch model's deny_floor site
done
[ "$bdx_fail" -eq 0 ] && ok "SC-003: no worker or stage-lane denial names CLAUDE_ALLOW_DESTRUCTIVE (every deny site, floor and not); the non-floor text points to the safer form, the floor text is stop-only; an interactive non-floor denial names the prefix, an interactive floor denial says outside Claude Code (destructive-floor/FR-009, FR-010)"

# --- SC-006: the documentation (T022) --------------------------------------------------------------------------------
# destructive-floor/FR-012
bdx_fail=0
for bdx_d in docs/hooks.md docs/install.md .claude/rules/llm-security.md; do
  bdx_line="$(grep -F 'CLAUDE_ALLOW_DESTRUCTIVE' "$REPO/$bdx_d" | grep -iF 'interactive session')"
  [ -n "$bdx_line" ] || { bad "destructive-floor/FR-012: $bdx_d does not say the prefix is honoured only in an interactive session"; bdx_fail=1; continue; }
  grep -qiF 'stage lane' <<<"$bdx_line" || { bad "destructive-floor/FR-012: $bdx_d's prefix line does not name the stage lane as a session it is not honoured in"; bdx_fail=1; }
  for bdx_w in 'the floor' 'rm -rf /' '`mkfs`' '`dd `' 'to a protected branch'; do
    grep -qiF -- "$bdx_w" "$REPO/$bdx_d" || { bad "destructive-floor/FR-012: $bdx_d does not list the floor ('$bdx_w')"; bdx_fail=1; }
  done
done
[ "$bdx_fail" -eq 0 ] && ok "SC-006: docs/hooks.md, docs/install.md and llm-security.md each say the prefix is a person's, interactive only, and list the floor (destructive-floor/FR-012)"
