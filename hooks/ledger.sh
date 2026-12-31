#!/bin/bash
# ledger.sh — the machine-readable state of one board item as it moves through the session
# pipeline (/hefesto:hef.orchestrate, session-launch.sh). One JSON file per item, written ONLY by this
# helper, outside the repository (hefesto 9, board-lib.sh ledger_home / ledger_of_common):
#
#   ~/.cache/hefesto/ledger/<key>/<id>.json        (<key>: a hash of the board's git common dir;
#                                                   HEFESTO_LEDGER_DIR overrides, for tests only)
#
# Why there: one folder per board, whichever worktree or symlinked cwd asks; never committed, never a
# merge conflict, not under .claude/ (constitution 1), and outside every sandbox's write set, beside the
# approval store — so a lane cannot rename the ledger and rebuild a forged one, and every writer runs
# unsandboxed. hefesto ≤ 8 kept it in <git-common-dir>/hefesto/ledger; the first call that can write
# here moves it once (board-lib.sh ledger_settle).
#
# FETCHER (speckit-helper.sh contract): the answer on stdout at exit 0, or the offending value and
# the expected shape on stderr at non-zero. No exit-0 sentinel (constitution 5). Usage errors exit 2.
#
# Every guard here is a `die` the smoke suite mutation-checks: a second claim, a backwards phase,
# a review verdict by the author, a human:* block cleared without the artifact evidence the human's
# action leaves behind (a control that lives only as text is the failure class of the Replit and
# "Comment and Control" incidents — report 17 §1f).
#
# Zero-install: bash, jq, git, sha256sum (constitution 4).
set -uo pipefail

die() { echo "$*" >&2; exit 1; }
usage() {
  cat >&2 <<'EOF'
usage: ledger.sh <subcommand> …
  dir | board                                           print the ledger directory; the resolved board as JSON: mode (in-repo|external), board_top, config, ledger_dir, repos, repo
  init <id> --kind <tasks-repo|github-project> --ref <ref> [--url <u>] [--body-file <f>] [--item-kind feature|incident|vulnerability] [--repo <name>] [--intake-file <f>] [--steer-file <f>]   (--repo: required on an external board; --intake-file: born blocked human:intake; --steer-file: born with its priority, board_pos, lane_affinity)
  claim <id> --session <name> --role <role> [--pid <launcher pid>]   exclusive; implement attempts > 2, plan or verify attempts > 3 → stall (a person's clear starts the count again); releases claims whose lease (<id>.lease, renewed by the launcher) is over 5 min old; exit 75 while the board is paused
  advance <id> <phase>                                  forward-only along the phase enum
  verdict <id> --gate <g> --verdict <PASS|FAIL|SKIPPED> --by <session> [--evidence <text>] [--tier <haiku|sonnet|opus|fable>]   (--tier: the model tier that made it)
  block <id> --kind <kind> [--question <path>] [--cause push-refused|host-denied|credential-helper-missing [--host <h>]]   (--cause/--host: stall only; the reason is rendered from the plugin's fix table)
  block <id> --kind stall --cause usage-limit --tier <t> --role <r> [--resets <time>]   the launcher's own: a usage limit stopped the run; a block that is there stays
  unblock <id> [--reviewed-by-human --by <name>] [--merge-sha <sha> <decider>]   human:* kinds need artifact evidence (intake and plan-approval: a person's name; merge: the branch, or the PR's merge commit once the branch is deleted)
    <decider> (HEF-61) is exactly one of: --reviewed-by-human --by <name> [--decision-kind <1-4|name>] (the person, a dialog) or --by orchestrator (delegated: classified, under the autonomy grant)
  run <id> --role <role> --exit <n> --usd <x> [--session-id <s>] [--tag <t>] [--summary-stdin] [--tier <t>] [--reviewer-tier <t>] [--limit]   records the run, releases owner (--limit: a usage limit stopped it, its attempt does not count)
  record <id> [--worktree w] [--branch b] [--route r] [--pr url] [--spec-dir d] [--body-file f] [--item-kind k [--reviewed-by-human --by <name>]] [--rfc <decider>] [--body-from-board] [--spec-root <app|.>]   (--spec-root: the owning app, or . for the top, until spec_dir is recorded; --body-file / --body-from-board re-hash the item, person-only; --rfc pins its RFC; one person form signs --rfc --item-kind)
  record <id> --repo <name> --reviewed-by-human --by <name> [--decision-kind k]   external board: re-file the entry under another board repo, alone and person-only; clears its verified head and withdraws its open merge actions
  register <id> --ref <column>#<id> | register --board   route, detect the kind and init in one call; an existing entry's steering (priority, position, owner lane) follows the board, nothing else; --board: the todo/doing/backlog columns in one call (exit 4 = one or more refused)
  prioritize <id> [--first] --reviewed-by-human --by <name> [--decision-kind 2]   the person pins the id into the next-up list (end, or front with --first)
  pause --reason-file <f> [--until <YYYY-MM-DDTHH:MM[:SS]Z>] <decider> | resume <decider>   hold every new claim on the board, or lift the hold; running work finishes
  paused                                                the pause in force, on one line (exit 0), or nothing (exit 3 = not paused, 1 = the record cannot be read)
  decisions --json [--commands]                         every decision waiting on the person, one row each, safe to show in a browser; --commands adds each option's command lines (the orchestrator, or a terminal; never a worker or a stage lane)
  runs <id> --json | watch --json                       what each run of an entry left; or one line per change, until the reader stops
  questions <id>                                        the planner's or builder's open questions (a human:* block but human:merge), delimited as data
  answer <id> <decider> [--file f]                       the answers (stdin or --file) → copied, hashed; clears clarify / plan-review
  revise <id> <decider> [--notes-file f]                 a plan waiting on approval goes back to the planner with the notes
  request <id> --to <lane> (--scope-file f [--supersedes <aid>] | --recipe <env> --version v [--sha s] | --merge | --train <name> --env <env> --pr <repo>=<n> …)   the orchestrator's proposed action, pending the person
  approve <aid> --sha <s> --to <lane> --title <t> [--irreversible-confirmed] <decider>   the approval of an action (the person's form is their signature)
  action <take|heads|step|done|stop|show> <aid> [<n>|--step n] [--evidence-file f|--reason-file f] [--block conflict]   the named lane works an approved action
  actions [--to <lane>] [--status s] [--since d]        list the actions
  op new --title <t> | op close <OP-n> --outcome-file f <decider> | op drop <OP-n> --reason-file f <decider>   an op entry, which holds approved actions only
  direct <id> --to <lane> [--file f] | directives [--to <lane>] [--open] | directive <id> <n> (--done | --refused-file f)   the orchestrator's directive to a lane (stdin or --file)
  note <id> [--file f]                                  the claiming lane's progress note (stdin or --file), read back at its next start
  park --all | release <id> --reviewed-by-human --by <name> | lanes [--modes | --json]   before an upgrade, the claims that need a fresh note; a person frees an interactive claim; the lane map (--json: what each lane does now)
  show <id> | list [--phase p] [--blocked] [--active] [--today] | list --undecided-app | next [--stage plan|build|deploy] [--skip <id>[,<id>…]] [--lane <name>] [--all]   (next: exit 3 = nothing to dispatch, 1 = an error; --lane: a build lane's own items; --all: the whole order)
  reap                                                  release every launched claim whose lease ran out: reaped <id> per release; exit 1 when a release write failed
  spec-roots <id>                                       the apps declared by the entry repository, and its spec_root (the app form)
  metrics [--since YYYY-MM-DD] [--json]                 delivery numbers from the entries (report 17 §7)
  drop <id> --reason-file <f> | fold <id> --into <id2> --reason-file <f> | supersede <id> --with <id2> --reason-file <f>, each with --reviewed-by-human --by <name> [--decision-kind k]   a terminal phase (person-only)
  reopen <id> --reason-file <f> --reviewed-by-human --by <name> [--decision-kind k]   a merged item back to implement for a follow-up PR (person-only)
  forward <id> --verdict conflict|behind [--past-cap --by <name>]   a pr entry whose PR is behind or conflicting back to implement, with a merge-forward brief (--past-cap: person-only)
  rework <id> [--summary-file <f>] [--head <sha>] [--past-cap --by <name>]   a verify entry whose latest verdicts FAIL back to implement with a rework brief, or at orchestrate.verify_rounds one verdict block (the plain form: the verify launcher's; --past-cap: person-only)
  deployed <id> --env <env> --commit <sha>              record that the commit is in that environment; the final env releases a merged item
  handoff <id> --pr <url> [--branch <b>]                a hand-run item into the release queue (run, record, pr, human:merge)
  publish <id>                                          mirror the entry's state to the board (opt-in: orchestrate.publish; external board: + publish_commit commits it)
  escalate [--record <id>]                              old human:* blocks as one-line pointers (opt-in: orchestrate.escalate_after_hours)
  branches [--configured | --json] [--repo <name>]     the resolved branch model as JSON with .source (repo file | board | default; defaults = trunk on main); --json: what each environment holds
  where <id>                                            per environment: does it contain the entry's branch (local, then origin/)
  merge-by [--explain] [--entry <id>]                   orchestrate.merge_by resolved: person | lane | auto (auto only with a matching grant; --entry: and only when it pins the entry's repo)
  merge-auto preview | merge-auto grant --sha <s> --reviewed-by-human --by <name> | merge-auto revoke --reviewed-by-human --by <name> | merge-auto show   the standing auto-merge grant a person gives
  autonomy preview | autonomy grant --sha <s> --reviewed-by-human --by <name> | autonomy revoke --reviewed-by-human --by <name> | autonomy show | autonomy classify <subcommand> <args…>   who decides: the person's standing grant (HEF-61)
  automerge <id> [--if-merged] [--before-babysit]       merge a green PR into the integration branch under the grant (0 merged, 2 skipped, 3 blocked, 4 pending, 5 open)
EOF
  exit 2
}

command -v jq >/dev/null 2>&1 || die "ledger: jq not found — install jq: https://jqlang.org"
HERE="$(cd "$(dirname "$0")" && pwd)"

# The kind → pane map (stage-roles FR-010) — byte-identical to session-start-context.sh's copy; the smoke
# suite compares the two strings (ledger-surfaces FR-005). Config `orchestrate.panes` wins per pane.
PANES_DEFAULT='{"orchestrator":["human:intake","human:plan-approval","human:clarify","human:plan-review","human:merge"],"plan":[],"build":["verdict","stall","budget","conflict"],"deploy":["ci"]}'
# The publish state markers (ledger-surfaces FR-003) — byte-identical to status-board.sh's copy, which
# `--mark` uses to know which leading heading tokens are ITS markers (replace, never stack).
PUBLISH_MARKERS_DEFAULT='{"human_block":"⏸","block":"⛔","plan":"📐","build":"🔨","pr":"🔀","done":"✅"}'

# The board resolution (external-board FR-001) lives in board-lib.sh: project_config, repo_config, board_ctx
# and the helpers the arms below use (is_external, repo_names, cd_entry_repo). Sourced, never run.
[ -f "$HERE/board-lib.sh" ] || die "ledger: $HERE/board-lib.sh not found — the plugin install is incomplete (reinstall it, or copy board-lib.sh beside ledger.sh)"
# shellcheck source=hooks/board-lib.sh
. "$HERE/board-lib.sh"
# register, the person-only plan approval and the RFC pin (lanes-v2) — sourced for the same size reason.
[ -f "$HERE/ledger-lanes.sh" ] || die "ledger: $HERE/ledger-lanes.sh not found — the plugin install is incomplete (reinstall it)"
# shellcheck source=hooks/ledger-lanes.sh
. "$HERE/ledger-lanes.sh"
# an item's owning app and its worktree-relative spec_dir (monorepo-spec-roots, #172)
[ -f "$HERE/spec-root-lib.sh" ] || die "ledger: $HERE/spec-root-lib.sh not found — the plugin install is incomplete (reinstall it)"
# shellcheck source=hooks/spec-root-lib.sh
. "$HERE/spec-root-lib.sh"
# shellcheck source=hooks/lane-lib.sh
. "$HERE/lane-lib.sh"
# the forge rules: the infra stall's cause enum, hostname check and fix table (forge-setup, HEF-22). A copy run without
# it beside (the mutation fixtures) still works; block --cause then refuses, naming it (FORGE_CAUSES empty).
# shellcheck source=hooks/forge-lib.sh
[ ! -f "$HERE/forge-lib.sh" ] || . "$HERE/forge-lib.sh"
# One gh resolution, at entry (FR-027; lane-lib.sh says why never inline). A copy run without lane-lib.sh beside it
# (the mutation fixtures) keeps the 9.0 seam — unless the eval seam is set, which only gh_bin may resolve.
if declare -F gh_bin >/dev/null; then GH=$(gh_bin) || exit 1
elif [ -z "${EVAL_GH_BIN:-}" ]; then GH="${HEFESTO_GH_BIN:-gh}"
else die "ledger: EVAL_GH_BIN=$EVAL_GH_BIN is set but $HERE/lane-lib.sh is missing — refusing to fall back to the real gh"; fi
# shellcheck source=hooks/ledger-actions.sh
. "$HERE/ledger-actions.sh"
# shellcheck source=hooks/ledger-notes.sh
. "$HERE/ledger-notes.sh"
# The item lifecycle (terminal phases, .prs[], deployed, .events) and the deploy recipes (lanes-parity, 9.1).
[ -f "$HERE/ledger-lifecycle.sh" ] || die "ledger: $HERE/ledger-lifecycle.sh not found — the plugin install is incomplete (reinstall it)"
# shellcheck source=hooks/ledger-lifecycle.sh
. "$HERE/ledger-lifecycle.sh"
[ -f "$HERE/ledger-recipes.sh" ] || die "ledger: $HERE/ledger-recipes.sh not found — the plugin install is incomplete (reinstall it)"
# shellcheck source=hooks/ledger-recipes.sh
. "$HERE/ledger-recipes.sh"
# merge_by auto: the person's standing grant, merge-by, automerge (HEF-30)
[ -f "$HERE/ledger-automerge.sh" ] || die "ledger: $HERE/ledger-automerge.sh not found — the plugin install is incomplete (reinstall it)"
# shellcheck source=hooks/ledger-automerge.sh
. "$HERE/ledger-automerge.sh"
# who decides: the decider forms, the person's standing autonomy grant, the classifier (HEF-61); after ledger-automerge.sh
[ -f "$HERE/ledger-autonomy.sh" ] || die "ledger: $HERE/ledger-autonomy.sh not found — the plugin install is incomplete (reinstall it)"
# shellcheck source=hooks/ledger-autonomy.sh
. "$HERE/ledger-autonomy.sh"
[ -f "$HERE/ledger-autonomy-cmds.sh" ] || die "ledger: $HERE/ledger-autonomy-cmds.sh not found — the plugin install is incomplete (reinstall it)"
# shellcheck source=hooks/ledger-autonomy-cmds.sh
. "$HERE/ledger-autonomy-cmds.sh"   # approve's classifier, its own part so ledger-autonomy.sh stays under the limit
[ -f "$HERE/ledger-plancap.sh" ] || die "ledger: $HERE/ledger-plancap.sh not found — the plugin install is incomplete (reinstall it)"
# shellcheck source=hooks/ledger-plancap.sh
. "$HERE/ledger-plancap.sh"   # the plan-review cap arm of answer (HEF-84), its own part for the same reason
# publish_commit: publish commits the marked column on an external board (HEF-16)
[ -f "$HERE/ledger-publish.sh" ] || die "ledger: $HERE/ledger-publish.sh not found — the plugin install is incomplete (reinstall it)"
# shellcheck source=hooks/ledger-publish.sh
. "$HERE/ledger-publish.sh"
# rework: a verify FAIL back to the build stage with its findings (verify-fix-loop, HEF-57); after ledger-automerge.sh,
# whose launcher gate its record arms reuse
[ -f "$HERE/ledger-rework.sh" ] || die "ledger: $HERE/ledger-rework.sh not found — the plugin install is incomplete (reinstall it)"
# shellcheck source=hooks/ledger-rework.sh
. "$HERE/ledger-rework.sh"
# the hand-out order, the lane filter, the steering refresh and prioritize (next-priority, HEF-40)
[ -f "$HERE/ledger-priority.sh" ] || die "ledger: $HERE/ledger-priority.sh not found — the plugin install is incomplete (reinstall it)"
# shellcheck source=hooks/ledger-priority.sh
. "$HERE/ledger-priority.sh"
# the pending decisions as JSON (ui-read-contract, HEF-73). A copy run without it beside (the mutation fixtures) works on.
# shellcheck source=hooks/ledger-reads.sh
[ ! -f "$HERE/ledger-reads.sh" ] || . "$HERE/ledger-reads.sh"
# what goes on now: runs, lanes --json, branches --json, watch (ui-live-reads, HEF-91); may be absent, as above
# shellcheck source=hooks/ledger-reads-live.sh
[ ! -f "$HERE/ledger-reads-live.sh" ] || . "$HERE/ledger-reads-live.sh"
live_part() { declare -F "$1" >/dev/null || die "ledger $SUB: $HERE/ledger-reads-live.sh not found — the plugin install is incomplete (reinstall it)"; }
cfgp() { # jq over the project config; empty output when there is no config (callers decide what absent means)
  local c; c=$(project_config) || return 0
  jq -r "$@" "$c" 2>/dev/null
}

# The branch model (branch-model FR-001): ONE place applies the defaults and validates; every consumer
# (session-launch, pr-watch, speckit-helper, merge-tree-probe, the commands) asks `ledger.sh branches`.
# `jq -n … input?`: an absent config must still run the program — jq never runs one over EMPTY input
# (plan review 2026-10-05: `jq -ce … /dev/null` printed nothing and exited 4).
# shellcheck disable=SC2120  # the argument is passed by board-lib.sh and ledger-automerge.sh, which a per-file run does not follow
branches_model() { # [$1 a branches_block line] → the model + .source; no argument = the repo we stand in NOW
  local blk="${1:-}" src lbl raw out   # the CURRENT repo's model: ops integrates on dev, ui on trunk (external-board)
  [ $# -gt 0 ] || { blk=$(branches_block); [ $? -ne 2 ] || return 1; }   # board-lib.sh: repo file → board → default
  IFS="$BR_SEP" read -r src lbl raw <<<"$blk"
  out=$(jq -nce --arg src "$src" --argjson raw "${raw:-null}" '
    def nm: type == "string" and test("^[A-Za-z0-9._][A-Za-z0-9._/-]*$") and (test("\\.\\.") | not);
    ($raw // {}) as $b
    | if ($b | type) != "object" then error("branches must be an object like {\"integration\": \"dev\"}")
      else ($b.integration // "main") as $i | ($b.environments // [$i]) as $e | ($b.protected // []) as $p
      | if ($i | nm | not) then error("branches.integration must be a branch name (got \($i | tojson))")
        elif ($p | type) != "array" or ($p | any(type != "string" or length == 0 or test("[[:cntrl:]\\s]"))) then error("branches.protected must be a list of branch names or globs (got \($p | tojson))")
        elif ($e | type) != "array" or ($e | length) == 0 or ($e | any(nm | not)) or $e[0] != $i then error("branches.environments must be a list of branch names starting with the integration branch \($i | tojson) (got \($e | tojson))")
        else {integration: $i, protected: (["main", "master", $i] + $e + $p | unique), environments: $e, final: $e[-1], source: $src} end end' \
    2>&1 </dev/null) || die "ledger branches: $lbl: ${out#jq: error*: }"
  echo "$out"
}
# in_branch <branch> <target> → prints the ref that contains it. Source and target are each tried
# local first, then origin/ (a checkout often has no local `dev`, only origin/dev). Exit 0 = contained;
# 1 = a target resolved and does not contain it ("not merged"); 3 = the branch resolves nowhere;
# 4 = the target resolves nowhere. 3 and 4 are never "not merged" (plan reviews 2026-10-05).
in_branch() {
  local src t found=0
  if git rev-parse --verify -q "$1^{commit}" >/dev/null 2>&1; then src="$1"
  elif git rev-parse --verify -q "origin/$1^{commit}" >/dev/null 2>&1; then src="origin/$1"
  else return 3; fi
  for t in "$2" "origin/$2"; do
    git rev-parse --verify -q "$t^{commit}" >/dev/null 2>&1 || continue
    found=1
    git merge-base --is-ancestor "$src" "$t" 2>/dev/null && { echo "$t"; return 0; }
  done
  [ "$found" = 1 ] && return 1
  return 4
}
gh_present() { command -v "$GH" >/dev/null 2>&1; }   # a HEFESTO_GH_BIN at a missing path is "absent"
gh_pr_fact() { # $1 PR url → "<state> <headRefName> <mergeCommit oid>" or non-zero (no gh, unreadable)
  gh_present || return 1
  "$GH" pr view "$1" --json state,headRefName,mergeCommit -q '"\(.state) \(.headRefName) \(.mergeCommit.oid // "-")"' 2>/dev/null
}
# merge_evidence <entry> <sha or ""> <flag|recorded> → prints how the entry is merged — "branch", or
# "commit <sha> <verified|unverified> <reason>" — or dies naming what is missing. The ONE check behind `unblock human:merge` and any `advance` into merged:
#   1. the recorded branch inside the integration branch (local or origin/) — a merge-commit merge;
#   2. a sha (--merge-sha from a person, or .pr.merge_sha recorded by an earlier unblock) inside the
#      integration branch — cross-checked against the PR when gh can read it: MERGED, the entry's branch
#      as head, the sha a prefix of its merge commit (code review 2026-10-13: an unchecked sha was a claim).
#      Fail closed (user decision 2026-10-13): gh installed but unable to read the PR → refused; gh absent →
#      accepted as "unverified", which unblock records (.pr.merge_unverified) and prints as UNVERIFIED;
#   3. the branch deleted (GitHub deletes it on merge) → the recorded PR's merge commit through gh.
# A --merge-sha is refused inside a launched worker: a worker never asserts a person's merge.
merge_evidence() {
  local E="$1" sha="$2" from="$3" br url fact st head oid int rc ver=verified why
  br=$(jq -r '.branch // empty' <<<"$E"); url=$(jq -r '.pr.url // empty' <<<"$E")
  [ -n "$br" ] || die "ledger: no branch recorded — ledger.sh record <id> --branch <b>"
  if [ "$from" = flag ] && [ -n "$sha" ] && [ -n "${HEFESTO_WORKER:-}" ] && [ "$HEFESTO_WORKER" != 0 ]; then
    die "ledger: --merge-sha is never given from inside a launched worker — a person supplies the merge commit"
  fi
  cd_entry_repo "$E" || exit 1   # external-board: the merge is checked in the entry's repo
  int=$(branches_model | jq -r .integration) || exit 1
  if [ -n "$sha" ]; then
    [[ "$sha" =~ ^[0-9a-fA-F]{7,40}$ ]] || die "ledger: merge commit '$sha' is not a commit sha (7–40 hex characters)"
    sha=$(tr 'A-F' 'a-f' <<<"$sha")
    if [ -n "$url" ] && gh_present; then
      fact=$(gh_pr_fact "$url") || die "ledger: gh could not read $url — fix gh (\`gh auth status\`) or retry; the merge gate is not cleared on an unchecked sha"
      read -r st head oid <<<"$fact"
      [ "$st" = MERGED ] || die "ledger: $url is $st, not MERGED — the gate stays"
      [ "$head" = "$br" ] || die "ledger: $url merged branch '$head', not this entry's '$br' — the gate stays (that sha is another branch's merge)"
      [[ "$oid" == "$sha"* ]] || die "ledger: $sha is not $url's merge commit ($oid) — the gate stays"
    else
      ver=unverified   # nothing to check the sha against: gh absent, or no PR recorded at all
    fi
    in_branch "$sha" "$int" >/dev/null; rc=$?
    [ "$rc" -ne 3 ] || die "ledger: merge commit $sha is not in this clone — git fetch origin first"
    [ "$rc" -ne 4 ] || die "ledger: the integration branch '$int' resolves nowhere (no $int, no origin/$int) — git fetch origin first"
    [ "$rc" -eq 0 ] || die "ledger: merge commit $sha is in neither $int nor origin/$int"
    in_branch "$br" "$int" >/dev/null; rc=$?
    case "$rc" in
      3) why="the branch is deleted" ;;
      1) why="squash/rebase: the branch is not an ancestor" ;;
      *) why="the branch is merged" ;;
    esac
    [ "$from" = flag ] && why="given by --merge-sha; $why" || why="recorded .pr.merge_sha; $why"
    echo "commit $sha $ver $why"; return 0
  fi
  in_branch "$br" "$int" >/dev/null; rc=$?
  case "$rc" in
    0) echo branch; return 0 ;;
    4) die "ledger: the integration branch '$int' resolves nowhere (no $int, no origin/$int) — git fetch origin first" ;;
    1) die "ledger: '$br' is in neither $int nor origin/$int (git fetch --prune origin first if it was merged remotely; a squash or rebase merge needs --merge-sha <the PR's merge commit>)" ;;
  esac
  # rc 3: the branch is gone — the recorded PR's merge commit, read through gh
  [ -n "$url" ] || die "ledger: branch '$br' resolves to no commit (local or origin/) — git fetch origin; if it was deleted after the merge, pass --merge-sha <the merge commit> (no PR is recorded to look it up)"
  fact=$(gh_pr_fact "$url") || die "ledger: branch '$br' resolves to no commit (local or origin/) and gh cannot read $url — git fetch origin, or pass --merge-sha <the merge commit>"
  read -r st head oid <<<"$fact"
  [ "$st" = MERGED ] || die "ledger: $url is $st, not MERGED — the gate stays"
  [ "$head" = "$br" ] || die "ledger: $url merged branch '$head', not this entry's '$br' — the gate stays"
  [ "$oid" != - ] || die "ledger: $url reports no merge commit — pass --merge-sha <the merge commit>"
  in_branch "$oid" "$int" >/dev/null; rc=$?
  [ "$rc" -ne 3 ] || die "ledger: merge commit $oid is not in this clone — git fetch origin first"
  [ "$rc" -eq 0 ] || die "ledger: merge commit $oid is in neither $int nor origin/$int"
  echo "commit $oid verified the branch is deleted (read from gh)"
}
is_protected() { # $1 branch, $2 model JSON — glob match over the effective protected set
  local p; while IFS= read -r p; do
    # shellcheck disable=SC2254  # the pattern IS a glob, on purpose (release/*)
    case "$1" in $p) return 0 ;; esac
  done < <(jq -r '.protected[]' <<<"$2"); return 1
}

# Sort ids by prefix then NUMERIC suffix: lexical order would dispatch HEF-10 before HEF-9 (review 2026-09-27).
ID_SORT='sort_by(.id | tostring | (capture("^(?<p>.*?)(?<n>[0-9]+)$") // {p: ., n: "0"}) | [.p, (.n | tonumber)])'
PHASES=(queued intake spec plan plan-review tasks implement verify quality security pr merged released)
KINDS="human:clarify human:plan-review human:plan-approval human:merge human:intake ci conflict budget stall verdict"
GATES="verify review quality scan mutate incident vulnerability tests"   # incident, vulnerability: item-kinds FR-002; tests: tier 1 (single-lane-driver FR-015)

ledger_dir() { # the folder, computed (board-lib) — never created here: a read must work where nothing can write
  local l; l=$(jq -r '.ledger_dir // empty' <<<"$BCTX")
  [ -n "$l" ] || die "ledger: not inside a git repository (cwd: $PWD)"
  printf '%s\n' "$l"
}
ledger_mkdir() { # the first write: create the folder, or say why this shell cannot
  [ -d "$DIR" ] && return 0
  mkdir -p "$DIR" 2>/dev/null || die "ledger: cannot create the ledger folder $DIR — hefesto 9 keeps it outside the project, and a sandboxed shell cannot write there; $SETUP_HINT"
}
# A set-up project (HEFESTO_TRUSTED_TOP from its settings) runs this helper outside the sandbox
# (sandbox.excludedCommands), so what a sandboxed session can write is hostile input here — the launcher's rule
# (lanes-v3 FR-022), now this helper's too: git ignores the two keys that run a program on a plain read, and
# the board this call resolved must be the trusted one.
trusted_check() {
  [ -n "${HEFESTO_TRUSTED_TOP:-}" ] || return 0
  local want got
  if is_external; then
    [ -n "${HEFESTO_TRUSTED_BOARD:-}" ] || die "ledger: this project points at an external board, but its setup did not record one — run hefesto-setup.sh again"
    want=$(cd -P "$HEFESTO_TRUSTED_BOARD" 2>/dev/null && pwd -P); got=$(jq -r .board_top <<<"$BCTX")
  else
    want=$(cd -P "$HEFESTO_TRUSTED_TOP/.git" 2>/dev/null && pwd -P); got=$(cd -P "$(jq -r '.git_common // empty' <<<"$BCTX")" 2>/dev/null && pwd -P)
  fi
  [ -n "$want" ] && [ "$want" = "$got" ] || die "ledger: this call resolved the board at '$got', not the project's trusted one '$want' (its settings) — run it from the project's folder; a changed .board or git dir is refused"
}
# The second gate (lanes-interactive): the hook that guards these calls fails open if it errors, so this helper
# checks the caller itself. Claude Code sets CLAUDE_CODE_SESSION_ID in every Bash command (documented; lane-guard
# denies a command line that sets it), and the session's record says which lane it is. No record (a terminal, a
# project without --lanes) → 8.0's rule: the permission dialog of the ask rule is the gate.
in_lanes_session() { # 0 when the caller is a Claude session whose record says lanes (lifted from caller_gate, HEF-27)
  local sid="${CLAUDE_CODE_SESSION_ID:-}" f
  valid_sid "$sid" || return 1; f=$(session_file "$sid"); [ -f "$f" ] || return 1
  [ "$(jq -r '.lanes' "$f" 2>/dev/null)" = true ]
}
caller_gate() {
  local f
  in_lanes_session || return 0; f=$(session_file "$CLAUDE_CODE_SESSION_ID")
  is_launcher_sub "$SUB" "$@" && die "ledger $SUB: the launcher's own record — a lane uses session-launch.sh --prepare/--finish, a person ledger.sh release"
  if is_person_sub "$SUB" "$@" && [ "$(jq -r '.role // empty' "$f")" != orchestrator ]; then
    die "ledger $SUB: this records a person's decision, so it runs only in the orchestrator lane (this session is '$(jq -r 'if .name != "" then .name else .title end' "$f")')"
  fi
  return 0
}
# HEF-27 FR-010: claim and run are the launcher's own record in EVERY project, lanes or not — no permission rule is
# written for them, so this refusal is the brake where lane-guard's lane rule stands down. session-launch.sh (and
# handoff's own re-entry below) call them with HEFESTO_LAUNCHER=1 and no session id. A Claude session always carries
# CLAUDE_CODE_SESSION_ID, and in a set-up project lane-guard.sh denies the `env -u …`/assignment that would drop it.
# The marker is a brake against sessions, not a secret: a person in a terminal could type it — `release` is theirs.
launcher_gate() { # the arguments too: rework is the launcher's except its person form, --past-cap (HEF-57 FR-007, P2)
  is_launcher_sub "$SUB" "$@" || return 0
  [ "${HEFESTO_LAUNCHER:-}" = 1 ] && [ -z "${CLAUDE_CODE_SESSION_ID:-}" ] && return 0
  die "ledger $SUB: the launcher's own record — only session-launch.sh calls it (a lane: session-launch.sh --prepare/--finish); a person frees a claim with ledger.sh release <id> --reviewed-by-human --by <name>"
}
hef_git_neutral  # lane-lib.sh: the git config keys that run a program are pinned for every git call below

phase_index() { # name → index, or die
  local i; for i in "${!PHASES[@]}"; do [ "${PHASES[$i]}" = "$1" ] && { echo "$i"; return; }; done
  die "ledger: unknown phase '$1' (expected one of: ${PHASES[*]})"
}
in_list() { local w; for w in $2; do [ "$w" = "$1" ] && return 0; done; return 1; }

valid_id() { # ids become file names, worktree names and regex atoms: one shape, checked once
  [[ "$1" =~ ^[A-Za-z][A-Za-z0-9_-]*$ ]] || die "ledger: invalid id '$1' (expected [A-Za-z][A-Za-z0-9_-]*, e.g. HEF-12)"
}
entry() { # $1 id → JSON on stdout, or die
  valid_id "$1" || exit 1
  local f="$DIR/$1.json"
  [ -f "$f" ] || die "ledger: no entry '$1' (expected $f — run: ledger.sh init $1 --kind … --ref …)"
  cat "$f"
}
write_entry() { # $1 id; stdin = new JSON. temp + mv in the same dir: a reader never sees a torn file
  # Callers MUST append `|| exit 1`: this runs as the last stage of a pipeline, i.e. in a subshell,
  # so a `die` here ends only that subshell — pipefail carries the failure to the caller, which must
  # act on it. Quality gate 2026-09-27 reproduced both a wiped entry (empty jq output, exit 0) and a
  # failed write reported as success; the -s test and the `|| exit 1` convention are the fixes.
  local f="$DIR/$1.json" t
  t=$(mktemp "$DIR/.$1.XXXXXX") || die "ledger: cannot write in $DIR"
  # jq -e exits 4 on EMPTY input (a failed upstream jq) and 1 on null — plain jq would exit 0 and
  # replace the entry with an empty file.
  if ! jq -e '.updated = (now | todate)' > "$t" 2>/dev/null; then rm -f "$t"; die "ledger: refusing to write empty or invalid JSON for $1"; fi
  mv "$t" "$f" || { rm -f "$t"; die "ledger: cannot replace $f"; }
}

# --- metrics (plan-review-and-metrics FR-105): compute in jq, render in bash --------------------
# The Phase 1 numbers report 17 §7 committed to, from what the launcher wrote — never from memory.
# Two figures are approximations and say so: implement→verify uses the first run of each role;
# verify→merge uses the merged entry's `updated` (normally the `advance merged` write). `median` on
# an even count returns the upper-middle value.
metrics_compute() { # $1 since (or ""), $@ files → one JSON object on stdout
  local since="$1"; shift
  jq -s --arg since "$since" --argjson tp "$TERMINAL_PHASES" '
      def hours($a; $b): (($b | fromdate) - ($a | fromdate)) / 3600;
      def median: if length == 0 then null else (sort | .[(length / 2) | floor]) end;
      def r1: if . == null then null else ((. * 10) | round) / 10 end;
      (map(select($since == "" or .created >= $since)) | '"$JQ_OPS_COUNT"') as $ops | map(select(($since == "" or .created >= $since) and .item_kind != "op"))
        | map(.runs = ((.runs // []) | map(select(.kind != "reaped")))) as $e   # FR-011: an op is not an item; FR-044: a reap is not a run
      | ($e | map(select(.phase == "merged" or .phase == "released"))) as $m
      | ($e | map(select((.phase == "pr" or .phase == "merged" or .phase == "released" or .pr != null) and (.phase as $x | $tp | index([$x]) | not)))) as $p
      | ($e | map(select(any(.runs[]?; .role == "verify")))) as $v
      | { entries: ($e | length),
          by_phase: ($e | group_by(.phase) | map({key: .[0].phase, value: length}) | from_entries),
          dispatched: ($e | map(select(any(.runs[]?; .role == "implement"))) | length),
          prs_opened: ($p | length),
          merged: ($m | length),
          merge_rate: (if ($p | length) > 0 then ($m | length) / ($p | length) else null end),
          verified: ($v | length),
          verify_fail_rate: (if ($v | length) > 0 then (($v | map(select(any(.verdicts[]?; .verdict == "FAIL"))) | length) / ($v | length)) else null end),
          usd_total: ($e | map(.budget.usd_spent // 0) | add // 0),
          usd_per_merged_pr: (if ($m | length) > 0 then (($m | map(.budget.usd_spent // 0) | add) / ($m | length)) else null end),
          median_hours_implement_to_verify: ($e | map(select(any(.runs[]?; .role == "implement") and any(.runs[]?; .role == "verify"))
              | hours((.runs | map(select(.role == "implement")) | .[0].at); (.runs | map(select(.role == "verify")) | .[0].at))) | median | r1),
          median_hours_verify_to_merge: ($m | map(select(any(.runs[]?; .role == "verify"))
              | hours((.runs | map(select(.role == "verify")) | .[-1].at); .updated)) | median | r1),
          blocked: ($e | map(select(.blocked_on != null)) | group_by(.blocked_on.kind)
              | map({key: .[0].blocked_on.kind, value: {count: length, oldest_since: (map(.blocked_on.since) | min)}}) | from_entries),
          stalled: ($e | map(select((.blocked_on.kind? // "") == "stall")) | length),
          terminal: ($tp | map({key: ., value: (. as $x | $e | map(select(.phase == $x)) | length)}) | from_entries), ops: $ops }' "$@"
}
metrics_render() { # stdin = the JSON object; $1 since (or "")
  local M since="$1"; M=$(cat)
  pct() { jq -r "$1 | if . == null then \"n/a\" else \"\(((. * 100) | round))%\" end" <<<"$M"; }
  usd() { local v; v=$(jq -r "$1 // \"n/a\"" <<<"$M"); [ "$v" = n/a ] && echo n/a || LC_NUMERIC=C printf '%.2f USD' "$v"; }   # LC_NUMERIC: never a decimal comma
  hrs() { local v; v=$(jq -r "$1 // \"n/a\"" <<<"$M"); [ "$v" = n/a ] && echo n/a || LC_NUMERIC=C printf '%.1f' "$v"; }
  printf '  AI delivery (ledger: %s entries%s)\n' "$(jq -r .entries <<<"$M")" "${since:+ created since $since}"
  printf '  entries   %s — %s\n' "$(jq -r .entries <<<"$M")" "$(jq -r '.by_phase | to_entries | map("\(.key) \(.value)") | join(" · ")' <<<"$M")"
  printf '  dispatched %s · PRs opened %s · merged %s · merge rate %s\n' "$(jq -r .dispatched <<<"$M")" "$(jq -r .prs_opened <<<"$M")" "$(jq -r .merged <<<"$M")" "$(pct .merge_rate)"
  printf '  verify    FAIL rate %s (%s verified)\n' "$(pct .verify_fail_rate)" "$(jq -r .verified <<<"$M")"
  printf '  spend     %s total · per merged PR %s\n' "$(usd .usd_total)" "$(usd .usd_per_merged_pr)"
  printf '  hours     implement→verify median %s · verify→merge median %s (approx.)\n' "$(hrs .median_hours_implement_to_verify)" "$(hrs .median_hours_verify_to_merge)"
  printf '  closed    %s\n' "$(jq -r '.terminal | to_entries | map("\(.key) \(.value)") | join(" · ")' <<<"$M")"
  printf '  ops       %s\n' "$(jq -r '.ops // {} | to_entries | map("\(.key) \(.value)") | join(" · ")' <<<"$M")"   # FR-011: apart from the items
  printf '  blocked   %s — %s\n' "$(jq -r '[.blocked[].count] | add // 0' <<<"$M")" "$(jq -r '.blocked | to_entries | map("\(.key) \(.value.count) (oldest \(.value.oldest_since[0:10]))") | join(" · ") | if . == "" then "none" else . end' <<<"$M")"
}

# external-board FR-003: one worker per REPOSITORY. An entry is skipped while another entry of its repo is
# owned, so ops and ui run side by side. In-repo mode keeps today's `next` (no filter; /hefesto:hef.orchestrate
# step 2 still stops on any owned entry) — the existing suite pins that. Uses SEL, ORDER, STAGE, FILES.
# shellcheck disable=SC2120  # the optional label is passed by ledger-lifecycle.sh's forward_commit, which this file sources
claim_lock() { # [<label>] one claim at a time per ledger: check-then-write must not interleave. A lock older than a minute is a crashed claim's.
  local i=0 l="$DIR/.claim.lock"   # a label (forward <id>, HEF-60 FR-005) names its caller; none keeps claim's message
  until mkdir "$l" 2>/dev/null; do
    i=$((i + 1))
    if [ "$i" -ge 50 ]; then
      [ -n "$(find "$l" -maxdepth 0 -mmin +1 2>/dev/null)" ] && rmdir "$l" 2>/dev/null && continue
      [ -z "${1:-}" ] || die "ledger $1: $l is held — a claim or a merge forward is running; nothing changed — retry (remove it only if no ledger.sh is running)"
      die "ledger claim: $l is held — another claim is running; retry (remove it only if no ledger.sh is running)"
    fi
    sleep 0.1
  done
  trap 'rmdir "$DIR/.claim.lock" 2>/dev/null' EXIT
}

next_external() {
  local bad n busy
  bad=$(next_jq "map(select($SEL) | select((.repo // \"\") == \"\") | .id) | join(\", \")" "${FILES[@]}") \
    || die "ledger next: an entry in $DIR is not valid JSON — repair or remove it"
  [ -z "$bad" ] || die "ledger next: the board is external and these entries record no repo: $bad — re-register each with ledger.sh init <id> … --repo <name> (the board feeds: $(repo_names))"
  n=$(next_jq "$JQ_LIVE_OWNER [.[] | select(live_owner) | (.repo // \"\")] as \$busy | map(select($SEL) | select((.repo // \"\") as \$r | \$busy | any(. == \$r) | not)) | $ORDER | ${PICK:-.[0].id // empty}" "${FILES[@]}") \
    || die "ledger next: an entry in $DIR is not valid JSON — repair or remove it"
  if [ -z "$n" ] && [ -n "$(next_jq "map(select($SEL)) | .[0].id // empty" "${FILES[@]}")" ]; then
    busy=$(jq -rs "$JQ_LIVE_OWNER"'[.[] | select(live_owner) | "\(.repo // "<none>") (owned by \(.owner.session_name) on \(.id))"] | join(", ")' "${FILES[@]}")
    [ -z "${LANE:-}" ] || lane_why >&2   # next-priority FR-012: the lane and its repos, in both exit-3 branches
    echo "ledger next: no dispatchable entry for stage $STAGE — every candidate's repo is busy (one worker per repository): $busy" >&2; exit 3
  fi
  if [ -z "$n" ]; then [ -z "${LANE:-}" ] || lane_why >&2
    echo "ledger next: no dispatchable entry for stage $STAGE in $DIR (plan: queued|intake; build: queued|tasks|implement, unowned, unblocked; deploy: pr with a PR)" >&2; exit 3; fi
  echo "$n"
}
next_skip_json() { # $1 "<id>[,<id>…]" → a JSON array of the ids (empty items ignored: "" skips nothing); 1 on a bad id
  local s a=() j='[]'
  # review round 2 S3: read stops at a newline, so the ids after one were neither checked nor skipped — refused whole
  [[ "$1" != *[[:cntrl:]]* ]] || { echo "ledger next: --skip takes one line, <id>[,<id>…] with no newline or other control character (got $(printf '%q' "$1"))" >&2; return 1; }; IFS=, read -r -a a <<<"$1"
  for s in ${a[@]+"${a[@]}"}; do
    [ -n "$s" ] || continue
    [[ "$s" =~ ^[A-Za-z][A-Za-z0-9_-]*$ ]] || { echo "ledger next: --skip takes <id>[,<id>…], each [A-Za-z][A-Za-z0-9_-]* (got '$s' in '$1')" >&2; return 1; }
    j=$(jq -c --arg s "$s" '. + [$s]' <<<"$j")
  done
  echo "$j"
}

[ $# -ge 1 ] || usage
SUB="$1"; shift
# Read-only and ledger-free: answered before ledger_dir, which would create the directory (and needs a repo).
# `branches [--configured] [--repo <name>]` resolves the board first and stays ledger-free (board-lib.sh, US6).
[ "$SUB" = branches ] && { branches_cli "$@"; exit $?; }
# The board (external-board FR-001), resolved once per call. `board` is answered here, before ledger_dir:
# side-effect free, and in-repo it never dies where status-board does not (outside git, no config).
BCTX=$(board_ctx) || exit 1
if [ "$SUB" = board ]; then [ $# -eq 0 ] || usage; echo "$BCTX"; exit 0; fi
trusted_check
caller_gate "$@"
# after caller_gate: a lane session keeps its lane message; every other caller reaches the launcher check (FR-010)
launcher_gate "$@"
DIR=$(ledger_dir) || exit 1
ledger_settle "$DIR" "$(jq -r '.git_common // empty' <<<"$BCTX")" || exit 1
case "$SUB" in dir|show|where|list|decisions|runs|watch|paused|next|metrics|questions|lanes|actions|directives|park|merge-by|-h|--help) ;; *) ledger_mkdir ;; esac

case "$SUB" in
  dir) echo "$DIR" ;;

  init)
    ID="${1:-}"; [ -n "$ID" ] || usage; shift
    KIND=""; REF=""; URL=""; BODY=""; IKIND="feature"; RNAME=""; HAVE_REPO=0; INTAKE=""; STEER=""
    while [ $# -gt 0 ]; do case "$1" in
      --kind) KIND="${2:-}"; shift ;; --ref) REF="${2:-}"; shift ;; --url) URL="${2:-}"; shift ;; --body-file) BODY="${2:-}"; shift ;;
      --item-kind) IKIND="${2:-}"; shift ;; --repo) RNAME="${2:-}"; HAVE_REPO=1; shift ;; --intake-file) INTAKE="${2:-}"; shift ;;
      --steer-file) STEER="${2:-}"; shift ;;
      *) usage ;; esac; shift; done
    valid_id "$ID" || exit 1
    # external-board FR-003: the entry's repo, checked against the board's repos map. An EMPTY --repo is the
    # signature of a failed status-board.sh --item-repo swallowed by $(…) — never "no repo".
    if is_external; then
      [ "$HAVE_REPO" = 1 ] || die "ledger init $ID: the board is external — --repo <name> is required (the board feeds: $(repo_names))"
      [ -n "$RNAME" ] || die "ledger init $ID: --repo is empty — expected one of: $(repo_names) (status-board.sh --item-repo $ID names it)"
      jq -e --arg r "$RNAME" '.repos | has($r)' <<<"$BCTX" >/dev/null || die "ledger init $ID: --repo '$RNAME' is not a repo the board feeds ($(repo_names))"
    else
      [ "$HAVE_REPO" = 0 ] || die "ledger init $ID: --repo '$RNAME' given, but the board is in-repo (no repos map in $(project_config || echo .claude/project-status.json)) — drop --repo"
    fi
    # An EMPTY --item-kind is the signature of a failed detection swallowed by $(…) — never "feature".
    in_list "$IKIND" "feature incident vulnerability" || die "ledger init $ID: --item-kind must be feature, incident or vulnerability (got '${IKIND}')"
    if [ -f "$DIR/$ID.json" ]; then echo "$DIR/$ID.json"; exit 0; fi      # idempotent: unchanged, path printed
    in_list "$KIND" "tasks-repo github-project" || die "ledger init $ID: --kind must be tasks-repo or github-project (got '${KIND:-<none>}')"
    [ -n "$REF" ] || die "ledger init $ID: --ref is required (e.g. tasks/TODO.md#$ID)"
    SHA=null
    if [ -n "$BODY" ]; then [ -f "$BODY" ] || die "ledger init $ID: body file not found: $BODY"; SHA="\"$({ sha256sum 2>/dev/null || shasum -a 256; } < "$BODY" | cut -c1-64)\""; fi
    SJ='{}'; [ -z "$STEER" ] || SJ=$(steer_file_check "$STEER") || exit 1   # next-priority FR-004: born with its steering
    # github-project-board FR-007: an untrusted author's entry is BORN blocked human:intake, in this one write — never
    # created and then blocked, which a failure in between would leave unblocked. A failed copy refuses first.
    QP=""; if [ -n "$INTAKE" ]; then QP="$DIR/$ID.intake.md"; cp "$INTAKE" "$QP" 2>/dev/null || die "ledger init $ID: cannot write the intake reason to $QP"; fi
    jq -n --arg id "$ID" --arg kind "$KIND" --arg ref "$REF" --arg url "$URL" --argjson sha "$SHA" --arg ik "$IKIND" --arg repo "$RNAME" --arg qp "$QP" --argjson sj "$SJ" '{
      id: $id, source: {kind: $kind, ref: $ref, url: (if $url == "" then null else $url end), body_sha256: $sha},
      item_kind: $ik, intake_kind: $ik, route: null, phase: "queued", owner: null, worktree: null, branch: null, spec_dir: null, pr: null,
      verdicts: [], blocked_on: (if $qp == "" then null else {kind: "human:intake", since: (now | todate), question_path: $qp} end),
      budget: {usd_cap: null, usd_spent: 0}, runs: [], attempts: 0,
      created: (now | todate), updated: (now | todate) } + (if $repo == "" then {} else {repo: $repo} end) + $sj' | write_entry "$ID" || exit 1
    echo "$DIR/$ID.json" ;;

  claim)
    ID="${1:-}"; [ -n "$ID" ] || usage; shift; SESSION=""; ROLE=""; CPID=""; CMODE=""
    while [ $# -gt 0 ]; do case "$1" in --session) SESSION="${2:-}"; shift ;; --role) ROLE="${2:-}"; shift ;; --pid) CPID="${2:-}"; shift ;;
      --mode) CMODE="${2:-}"; shift ;; *) usage ;; esac; shift; done
    # lanes-interactive FR-016: a lane doing the stage in its own conversation holds an interactive claim — no pid,
    # no lease, never reaped; it ends with --finish, or a person's ledger.sh release
    case "$CMODE" in ""|interactive) ;; *) die "ledger claim $ID: --mode must be interactive (or absent), got '$CMODE'" ;; esac
    [ -z "$CMODE" ] || [ -z "$CPID" ] || die "ledger claim $ID: an interactive claim has no --pid (it is a lane, not a launcher)"
    # FR-044 (#152): no --pid means no launcher renews a lease, so a hand claim is interactive — never reaped
    [ -n "$CPID" ] || CMODE=interactive
    [ -z "$CPID" ] || [[ "$CPID" =~ ^[0-9]+$ ]] || die "ledger claim $ID: --pid must be a process id (got '$CPID')"
    [ -n "$SESSION" ] && [ -n "$ROLE" ] || die "ledger claim $ID: --session <name> and --role <role> are required"
    in_list "$ROLE" "plan implement verify deploy" || die "ledger claim $ID: --role must be plan, implement, verify or deploy (got '$ROLE') — each stage has its own limit"
    [ "$(jq -r '.item_kind // empty' "$DIR/$ID.json" 2>/dev/null)" != op ] || die "ledger claim $ID: an op entry holds approved actions only — no stage claims it"
    # A claim whose launcher stopped renewing its lease is released here, under the lock (ledger-lanes.sh) —
    # never by list or next, which stay read-only (code review 2026-10-22).
    claim_lock
    pause_refuse_claim "$ID"   # board-pause FR-006: before the reaper, which writes other entries
    reap_dead_owners
    E=$(entry "$ID") || exit 1; claim_refuse_done "$ID" "$E"
    OWNER=$(jq -r '.owner.session_name // empty' <<<"$E")
    [ -z "$OWNER" ] || die "ledger claim $ID: already owned by $OWNER (expected owner=null; wait for its run to finish)"
    # One worker per repository (report 17 §1f), enforced here under the lock taken above: two lanes whose passes
    # started in the same second both passed /hefesto:hef.orchestrate's own check and both launched. Another owned
    # entry in this repo → busy.
    # lanes-in-lane FR-001: a limit per stage, not per repository — one planner, `max_builders` builders
    # (default 1), one deployer at a time, so the four lanes overlap; builders are the ones that change code.
    LIM=1
    if [ "$ROLE" = implement ]; then
      LIM="$(cfgp '.orchestrate.max_builders // 1')"; LIM="${LIM:-1}"
      [[ "$LIM" =~ ^[1-8]$ ]] || die "ledger claim $ID: orchestrate.max_builders must be a whole number from 1 to 8 (got '$LIM')"
    fi
    BUSY=$(jq -rs --arg id "$ID" --arg r "$(jq -r '.repo // ""' <<<"$E")" --arg role "$ROLE" --argjson lim "$LIM" \
      "$JQ_LIVE_OWNER"'[.[] | select(.id != $id and live_owner and (.repo // "") == $r and (.owner.role // "") == $role)]
       | if length >= $lim then (map("\(.id) (owned by \(.owner.session_name))") | join(", ")) else empty end' "$DIR"/*.json)
    # verify is exempt: read-only, and the second half of the SAME build pass — refusing it would strand the
    # item in phase verify, which no stage picks up again (quickstart re-review 2026-10-19).
    [ -z "$BUSY" ] || [ "$ROLE" = verify ] || die "ledger claim $ID: the repository is busy with $BUSY — at most $LIM $ROLE session(s) at a time per repository; wait for it to finish"
    # run-survival FR-004/FR-005 (HEF-25): at most max_concurrent_runs LAUNCHED runs (an owner with a pid) across the
    # whole ledger — every repo and role, verify included (the orchestrator relaunches a phase-verify entry with no
    # owner after its 10-minute window). A lane's interactive claim is no run: never counted, never refused.
    if [ -n "$CPID" ]; then
      RLIM="$(cfgp '.orchestrate.max_concurrent_runs // 2')"; RLIM="${RLIM:-2}"
      [[ "$RLIM" =~ ^[1-8]$ ]] || die "ledger claim $ID: orchestrate.max_concurrent_runs must be a whole number from 1 to 8 (got '$RLIM')"
      RUNS=$(jq -rs --arg id "$ID" --argjson lim "$RLIM" "$JQ_LIVE_OWNER"'[.[] | select(.id != $id and live_owner and .owner.pid != null)]
        | if length >= $lim then "\(length) runs at once (orchestrate.max_concurrent_runs \($lim)): " + (map("\(.id) (owned by \(.owner.session_name))") | join(", ")) else empty end' "$DIR"/*.json)
      [ -z "$RUNS" ] || die "ledger claim $ID: busy: $RUNS — retry on the next pass"
    fi
    # An intake-blocked entry is never worked on: claim → run → claim would reach the stall below and
    # overwrite the block (security re-review 2026-10-06). human:merge stays claimable — the deploy stage
    # babysits exactly that wait.
    [ "$(jq -r '.blocked_on.kind // empty' <<<"$E")" != human:intake ] \
      || die "ledger claim $ID: blocked on human:intake — a person reads the item and clears it (ledger.sh unblock $ID --reviewed-by-human --by <name>) before any session works on it"
    # attempts count IMPLEMENT claims only: a verify claim after each run would otherwise stall an
    # entry on its second implement attempt.
    INC=0; [ "$ROLE" = implement ] && INC=1
    N=$(jq --argjson i "$INC" '.attempts + $i' <<<"$E")
    if [ "$N" -gt 2 ]; then
      # never over a person's block — the stall only records when nothing a person must clear is pending
      jq 'if ((.blocked_on.kind // "") | startswith("human:")) then . else .blocked_on = {kind: "stall", since: (now | todate), question_path: null} end | .attempts += 1' <<<"$E" | write_entry "$ID" || exit 1
      K2=$(jq -r '.blocked_on.kind // empty' <<<"$E")
      if [[ "$K2" == human:* ]]; then die "ledger claim $ID: attempt $N exceeds 2 — it stays blocked on $K2 (a person's block is never overwritten by a stall)"; fi
      die "ledger claim $ID: attempt $N exceeds 2 — blocked_on: stall (a human decides whether to split or drop it)"
    fi
    # single-lane-driver FR-008: plan and verify claims count too (.role_attempts), three per segment — a driver relaunching
    # a planner or verifier that keeps dying would otherwise loop; a lane's interactive claim counts, as implement's does
    RA=0; case "$ROLE" in plan|verify) RA=$(jq --arg r "$ROLE" '((.role_attempts // {})[$r] // 0) + 1' <<<"$E") ;; esac
    if [ "$RA" -gt 3 ]; then
      # review round 3 S1 (SC-009): never over ANY block — a verdict block is the verify-rounds cap a person decides
      jq 'if .blocked_on != null then . else .blocked_on = {kind: "stall", since: (now | todate), question_path: null} end' <<<"$E" | write_entry "$ID" || exit 1
      K2=$(jq -r '.blocked_on.kind // empty' <<<"$E"); W="an existing block"; [[ "$K2" != human:* ]] || W="a person's block"
      [ -z "$K2" ] || die "ledger claim $ID: $ROLE attempt $RA exceeds 3 — it stays blocked on $K2 ($W is never overwritten by a stall)"
      die "ledger claim $ID: $ROLE attempt $RA exceeds 3 — blocked_on: stall (a person decides: Retry, split or drop)"
    fi
    # --pid: the launcher's own process, so a claim it never closed (a crash) can be released; without it no
    # pid is recorded and the claim is released only by `ledger run` (this process's own pid dies at once)
    jq --arg s "$SESSION" --arg r "$ROLE" --arg p "$CPID" --argjson i "$INC" --arg m "$CMODE" --argjson ra "$RA" \
      '.owner = ({session_name: $s, role: $r, started: (now | todate)} + (if $p != "" then {pid: ($p | tonumber)} else {} end)
         + (if $m != "" then {mode: $m} else {} end)) | .attempts += $i | (if $ra > 0 then .role_attempts[$r] = $ra else . end)' <<<"$E" | write_entry "$ID" || exit 1
    echo "$ID claimed by $SESSION (attempt $N)" ;;

  advance)
    ID="${1:-}"; TO="${2:-}"; [ -n "$ID" ] && [ -n "$TO" ] || usage
    E=$(entry "$ID") || exit 1
    CUR=$(jq -r .phase <<<"$E"); CI=$(phase_index "$CUR") || exit 1; TI=$(phase_index "$TO") || exit 1
    [ "$TI" -gt "$CI" ] || die "ledger advance $ID: '$TO' is not after '$CUR' (phases move forward only: ${PHASES[*]})"
    # A person's gate is never stepped over (field report 2026-10-13: `advance … merged` went through while
    # `unblock` refused human:merge). Every launcher path advances BEFORE it blocks, so none is affected.
    BK=$(jq -r '.blocked_on.kind // empty' <<<"$E")
    [[ "$BK" != human:* ]] || die "ledger advance $ID: blocked on $BK — clear it first with ledger.sh unblock $ID (the human gate is never stepped over)"
    # Leaving plan-review needs a person's approval on record, whatever cleared the block (lanes-v2 FR-006).
    [ "$CUR" != plan-review ] || jq -e '(.reviewed // []) | any(.kind == "human:plan-approval")' <<<"$E" >/dev/null \
      || die "ledger advance $ID: a plan at plan-review moves on only once a person approves it (ledger.sh unblock $ID --reviewed-by-human --by <name>)"
    # Reaching merged needs the merge itself, however the entry got here — re-blocking with ci and clearing
    # that, or skipping pr → released, must not walk around the human:merge gate (code review 2026-10-13).
    MI=$(phase_index merged) || exit 1
    if [ "$CI" -lt "$MI" ] && [ "$TI" -ge "$MI" ]; then
      # In a subshell: merge_evidence dies on a refusal, which would exit before this line's own message
      # (and its cd_entry_repo must not move the arms below).
      ( merge_evidence "$E" "$(jq -r '.pr.merge_sha // empty' <<<"$E")" recorded >/dev/null ) \
        || die "ledger advance $ID $TO: the merge is not evidenced (see above) — the person merges the PR, then ledger.sh unblock $ID"
      UNST=$(prs_unstamped "$E"); [ -z "$UNST" ] || die "ledger advance $ID $TO: the earlier PR $UNST carries no merged stamp — every PR before the current one is stamped when its gate clears (FR-006)"
    fi
    if [ "$TO" = released ]; then   # branch-model FR-006 — the model is loaded only on this path
      cd_entry_repo "$E" || exit 1   # external-board: the entry's repo, its own model and its own branches
      BM=$(branches_model) || exit 1
      if [ "$(jq '.environments | length' <<<"$BM")" -gt 1 ]; then
        FIN=$(jq -r .final <<<"$BM"); BR=$(jq -r '.branch // empty' <<<"$E")
        if ! released_by_record "$E" "$FIN"; then   # FR-008: a release record in $FIN stands in for ancestry (ledger-lifecycle.sh)
          [ -n "$BR" ] || die "ledger advance $ID released: no branch recorded — cannot check it reached $FIN"
          in_branch "$BR" "$FIN" >/dev/null; rc=$?
          [ "$rc" -ne 3 ] || die "ledger advance $ID released: branch '$BR' resolves to no commit (local or origin/) — git fetch first"
          [ "$rc" -ne 4 ] || die "ledger advance $ID released: the final branch '$FIN' resolves nowhere (no $FIN, no origin/$FIN) — git fetch first"
          [ "$rc" -eq 0 ] || die "ledger advance $ID released: '$BR' is in neither $FIN nor origin/$FIN — promote it first (git fetch if it was merged remotely)"
        fi
      fi
    fi
    jq --arg p "$TO" '.phase = $p' <<<"$E" | owner_release_on "$TO" | write_entry "$ID" || exit 1; lease_drop_unowned "$ID"; echo "$ID $CUR → $TO" ;;

  verdict)
    ID="${1:-}"; [ -n "$ID" ] || usage; shift; GATE=""; V=""; BY=""; EV=""; VTIER=""
    while [ $# -gt 0 ]; do case "$1" in
      --tier) VTIER="${2:-}"; shift ;;   # HEF-70 FR-010
      --gate) GATE="${2:-}"; shift ;; --verdict) V="${2:-}"; shift ;; --by) BY="${2:-}"; shift ;; --evidence) EV="${2:-}"; shift ;;
      *) usage ;; esac; shift; done
    in_list "$GATE" "$GATES" || die "ledger verdict $ID: --gate must be one of: $GATES (got '${GATE:-<none>}')"
    in_list "$V" "PASS FAIL SKIPPED" || die "ledger verdict $ID: --verdict must be PASS, FAIL or SKIPPED (got '${V:-<none>}')"
    [ -n "$BY" ] || die "ledger verdict $ID: --by <session> is required"
    [ -z "$VTIER" ] || forge_tier_ok "$VTIER" || die "ledger verdict $ID: --tier must be haiku, sonnet, opus or fable (got '$VTIER')"
    E=$(entry "$ID") || exit 1
    if [ "$GATE" = review ]; then
      # Reviewer ≠ author, structurally: the current owner AND every session that ran the implement
      # role are authors (the owner is released after a run, so the owner alone would be vacuous).
      AUTHORS=$(jq -r '[.owner.session_name // empty] + [.runs[] | select(.role == "implement") | .session_name] | .[]' <<<"$E")
      in_list "$BY" "$AUTHORS" && die "ledger verdict $ID: review by '$BY' refused — that session authored the change (reviewer must differ from: $(tr '\n' ' ' <<<"$AUTHORS"))"
    fi
    # HEF-30 (code review 2026-11-13): a non-PASS verdict drops the verified head, so a later PASS any session writes
    # over it never re-arms automerge — only the launcher's next all-PASS verify run records a head again
    jq --arg g "$GATE" --arg v "$V" --arg b "$BY" --arg e "$EV" --arg t "$VTIER" \
      '.verdicts += [{gate: $g, verdict: $v, by: $b, at: (now | todate), evidence: (if $e == "" then null else $e end)} + (if $t == "" then {} else {tier: $t} end)] | if $v == "PASS" then . else '"$(am_vh_clear_jq)"' end' <<<"$E" | write_entry "$ID" || exit 1
    echo "$ID $GATE $V by $BY" ;;

  block)
    ID="${1:-}"; [ -n "$ID" ] || usage; shift; KIND=""; Q=""; CAUSE=""; HOST=""; BTIER=""; BROLE=""; RESETS=""
    while [ $# -gt 0 ]; do case "$1" in --kind) KIND="${2:-}"; shift ;; --question) Q="${2:-}"; shift ;;
      --cause) CAUSE="${2:-}"; shift ;; --host) HOST="${2:-}"; shift ;;
      --tier) BTIER="${2:-}"; shift ;; --role) BROLE="${2:-}"; shift ;; --resets) RESETS="${2:-}"; shift ;; *) usage ;; esac; shift; done
    in_list "$KIND" "$KINDS" || die "ledger block $ID: --kind must be one of: $KINDS (got '${KIND:-<none>}')"
    # forge-setup FR-013/FR-014: an infrastructure stall carries a cause from a closed enum and a reason this ledger
    # renders from forge-lib.sh's own table — no caller passes free text, so no worker summary becomes a command (D6)
    [ -z "$CAUSE$HOST" ] || [ "$KIND" = stall ] || die "ledger block $ID: --cause and --host go with --kind stall only (got --kind $KIND)"
    [ -z "$CAUSE" ] || in_list "$CAUSE" "${FORGE_CAUSES:-}" || die "ledger block $ID: --cause must be one of: ${FORGE_CAUSES:-<forge-lib.sh missing beside ledger.sh>} (got '$CAUSE')"
    # HEF-70: a usage limit's stall names a tier, a stage and a reset time, all three checked by forge-lib.sh. Only the
    # launcher saw the limit, and a worker may call block for the other causes, so this one needs its marker (NR-002)
    [ -z "$CAUSE$BTIER$BROLE$RESETS" ] || LIMWHY="$(forge_limit_args_ok "$CAUSE" "$BTIER" "$BROLE" "$RESETS")" || die "ledger block $ID: $LIMWHY"
    if [ "$CAUSE" = usage-limit ]; then
      am_not_worker "block $ID --cause usage-limit"
      am_is_launcher || die "ledger block $ID: --cause usage-limit is the launcher's own record — only session-launch.sh, which reads the run's result, sets it"
    fi
    E=$(entry "$ID") || exit 1; refuse_closed block "$ID" "$E"
    # A launched worker never REPLACES a person's block: blocking a human:intake entry with `ci` and then
    # clearing `ci` freely was a path around the gate open to any worker, whose allowlist carries the hooks
    # directory (security review 2026-10-06, reproduced on 7.9.0). The launcher itself — the pane process,
    # never HEFESTO_WORKER — still re-blocks after a deploy pass, as it always has.
    CURK=$(jq -r '.blocked_on.kind // empty' <<<"$E")
    # human:intake is never replaced by ANY caller (user decision 2026-10-06): block-with-another-kind then
    # clear-that-kind was a route around the named clear, behind dialogs that never mention intake.
    [ "$CURK" != human:intake ] || [ "$KIND" = human:intake ] \
      || die "ledger block $ID: it is blocked on human:intake — nothing replaces it; a person clears it with ledger.sh unblock $ID --reviewed-by-human --by <name>"
    # An approval block needs a plan to approve: without spec_dir/tasks.md nothing could ever clear it.
    if [ "$KIND" = human:plan-approval ]; then
      SDA=$(entry_spec_dir "$E")
      { [ -n "$SDA" ] && [ -f "$SDA/tasks.md" ]; } || die "ledger block $ID: human:plan-approval needs a plan to approve (spec_dir with tasks.md; got '${SDA:-none}')"
    fi
    # Nor is human:plan-approval: swapping it for `ci` and clearing that would build an unapproved plan.
    [ "$CURK" != human:plan-approval ] || [ "$KIND" = human:plan-approval ] \
      || die "ledger block $ID: it waits on a person's plan approval — nothing replaces it; a person clears it with ledger.sh unblock $ID --reviewed-by-human --by <name>"
    if [ -n "${HEFESTO_WORKER:-}" ] && [ "$HEFESTO_WORKER" != 0 ] && [[ "$CURK" == human:* ]] && [ "$KIND" != "$CURK" ]; then
      die "ledger block $ID: it is blocked on $CURK — a launched worker never replaces a person's block (only the person's own command clears it)"
    fi
    REASON=""; if [ -n "$CAUSE" ]; then forge_public_host "$HOST" || HOST=""   # a host that is not public is dropped (FR-014)
      forge_limit_reset_ok "$RESETS" || RESETS=""   # so is a reset time that does not fit its grammar (HEF-70 FR-004, NR-001)
      REASON="$(forge_infra_fix "$CAUSE" "$HERE" "$(project_config || echo .claude/project-status.json)" "$HOST" "$BTIER" "$BROLE" "$RESETS")" || die "ledger block $ID: no fix line for cause '$CAUSE'"; fi
    # a usage limit never replaces a block (HEF-70 NR-003), decided in the write itself, as claim does: nothing slips in between
    jq --arg k "$KIND" --arg q "$Q" --arg c "$CAUSE" --arg r "$REASON" --arg bt "$BTIER" --arg br "$BROLE" --arg rs "$RESETS" 'if $c == "usage-limit" and .blocked_on != null then . else
      .blocked_on = ({kind: $k, since: (now | todate), question_path: (if $q == "" then null else $q end)}
      + (if $c == "" then {} else {cause: $c, reason: $r} end) + (if $bt == "" then {} else {tier: $bt, role: $br} end) + (if $rs == "" then {} else {resets: $rs} end)) end' <<<"$E" | write_entry "$ID" || exit 1
    echo "$ID blocked_on $(jq -r '.blocked_on.kind' "$DIR/$ID.json")" ;;

  unblock)
    ID="${1:-}"; [ -n "$ID" ] || usage; shift; REVIEWED=0; RBY=""; MSHA=""; DKIND=""; VARGS=("$@")
    while [ $# -gt 0 ]; do case "$1" in --reviewed-by-human) REVIEWED=1 ;; --by) au_by "${2:-}"; shift ;; --merge-sha) MSHA="${2:-}"; shift ;;
      --decision-kind) DKIND="${2:-}"; shift ;; *) usage ;; esac; shift; done
    E=$(entry "$ID") || exit 1
    KIND=$(jq -r '.blocked_on.kind // empty' <<<"$E"); [ -n "$KIND" ] || die "ledger unblock $ID: not blocked"
    [ -z "$MSHA" ] || [ "$KIND" = human:merge ] || die "ledger unblock $ID: --merge-sha applies to human:merge only — this entry is blocked on $KIND"
    # HEF-61: a decider form on human:merge goes with --merge-sha only (the branch-evidence clear names no decider)
    [ "$KIND" = human:intake ] || [ "$KIND" = human:plan-approval ] || { [ "$KIND" = human:merge ] && [ -n "$MSHA" ]; } || { [ "$REVIEWED" = 0 ] && [ -z "$RBY" ]; } \
      || die "ledger unblock $ID: --reviewed-by-human / --by apply to human:intake, human:plan-approval and human:merge with --merge-sha only — this entry is blocked on $KIND (a reviewer would not be recorded)"
    # attempts reset on a person's clear (live trial 2026-10-23): the count stops a run that keeps failing with
    # nobody looking, so a person's decision starts it again — before, an item that asked twice could never build
    # again, "Retry" on its stall re-stalled it at the next claim. A worker never resets it, nor clears a stall.
    RESET='.'; if [ -z "${HEFESTO_WORKER:-}" ] || [ "$HEFESTO_WORKER" = 0 ]; then RESET='.attempts = 0'; RESET="$RESET | .role_attempts = {}"
    elif [ "$KIND" = stall ]; then die "ledger unblock $ID: stall is never cleared from inside a launched worker — a person decides whether to retry, split or drop it"; fi
    SPEC_DIR=$(entry_spec_dir "$E")
    case "$KIND" in
      human:plan-review)
        [ -n "$SPEC_DIR" ] || die "ledger unblock $ID: $KIND needs spec_dir recorded (ledger.sh record $ID --spec-dir …)"
        grep -q '^## Reviewed' "$SPEC_DIR/plan.md" 2>/dev/null || die "ledger unblock $ID: $KIND needs a '## Reviewed' section in $SPEC_DIR/plan.md (run /hefesto:hef.review)" ;;
      human:clarify)
        [ -n "$SPEC_DIR" ] || die "ledger unblock $ID: $KIND needs spec_dir recorded"
        [ -f "$SPEC_DIR/spec.md" ] || die "ledger unblock $ID: $KIND needs $SPEC_DIR/spec.md"
        ! grep -q 'NEEDS CLARIFICATION' "$SPEC_DIR/spec.md" || die "ledger unblock $ID: $KIND — [NEEDS CLARIFICATION] markers remain in $SPEC_DIR/spec.md (run /hefesto:hef.clarify)" ;;
      human:plan-approval) plan_approval_clear; exit 0 ;;
      human:merge)
        VIA=$(merge_evidence "$E" "$MSHA" flag) || exit 1
        [ -z "$MSHA" ] || decider_gate human:merge unblock "$ID" ${VARGS[@]+"${VARGS[@]}"}   # HEF-61: merge-record, after merge_evidence (still the gate); before any write
        case "$VIA" in "commit "*) read -r _ MERGED_VIA MERGED_VER MERGED_WHY <<<"$VIA" ;; esac
        au_unverified_merge_refuse "${MERGED_VER:-}" ;;   # HEF-61 code review F11: an unverified merge is the person's, never delegated
      human:intake)
        # The prompt-injection gate. It used to test `-t 0`, which the Bash tool never has, so a person
        # who had read the item in an interactive session still had to copy the line into a terminal
        # (field report, 2026-10-06). A terminal test proves nothing about who read the item, and anything a
        # session can run, the model that read the hostile text can run too — so the gate is the
        # PERMISSION PROMPT: `unblock … --reviewed-by-human` is a signature ask rule (hefesto-setup.sh; plain
        # `unblock` is allowlisted, the flag never is — HEF-27), lane-guard.sh denies the flag spelled so that no rule
        # matches it, every clear is a dialog the person answers, and the name is recorded. A launched worker is refused outright.
        # That premise needs the pane in `default` permission mode: under auto, bypassPermissions or
        # dontAsk there is no dialog — session-start-context.sh warns when an intake block meets one.
        [ -z "${HEFESTO_WORKER:-}" ] || [ "$HEFESTO_WORKER" = 0 ] \
          || die "ledger unblock $ID: $KIND is never cleared from inside a launched worker — a person reads the item and runs it from their own session"
        # Compatibility: from a real terminal, --reviewed-by-human alone still works (as before 7.9.1), recording the login.
        [ -z "$RBY" ] && [ "$REVIEWED" = 1 ] && [ -t 0 ] && RBY="${USER:-$(id -un 2>/dev/null)}"
        [ "$REVIEWED" = 1 ] && au_person_name_ok "$RBY" \
          || die "ledger unblock $ID: $KIND needs --reviewed-by-human --by <your name> — a person read the item text (status-board.sh --item $ID) and answers the permission prompt for this command; never allowlist the --reviewed-by-human form"
        # the intake clear is a person's decision like the plan-approval clear: its record names decider person and the
        # --decision-kind the form passed — it kept {kind, by} alone and took a malformed --decision-kind (round 2 F23)
        au_person_form "$KIND" unblock ;;
    esac
    if [ "$KIND" = human:merge ] && [ -n "${MERGED_VIA:-}" ]; then
      jq --arg m "$MERGED_VIA" --arg v "$MERGED_VER" '.blocked_on = null | .pr.merge_sha = $m
        | if $v == "unverified" then .pr.merge_unverified = true else del(.pr.merge_unverified) end' <<<"$E" \
        | pr_stamp_merged commit "$MERGED_VIA" "$([ "$MERGED_VER" = unverified ] && echo true || echo false)" "$(decider_json)" | write_entry "$ID" || exit 1
      echo "$ID unblocked ($KIND, via merge commit $MERGED_VIA — $MERGED_WHY)"
      if [ "$MERGED_VER" = unverified ]; then
        U=$(jq -r '.pr.url // empty' <<<"$E")
        if [ -n "$U" ]; then echo "UNVERIFIED (gh not installed; the merge commit was not checked against $U)"
        else echo "UNVERIFIED (no PR is recorded; the merge commit was not checked against one)"; fi
      fi
    elif [ "$KIND" = human:intake ]; then
      jq --argjson d "$(decider_json)" '.blocked_on = null | .attempts = 0 | .role_attempts = {} | .reviewed = ((.reviewed // []) + [{kind: "human:intake"} + $d + {at: (now | todate)}])' <<<"$E" | write_entry "$ID" || exit 1
      echo "$ID unblocked ($KIND, reviewed by $RBY)"
    else
      jq ".blocked_on = null | $RESET" <<<"$E" | { if [ "$KIND" = human:merge ]; then pr_stamp_merged branch "" false "$(decider_json)"; else cat; fi; } \
        | write_entry "$ID" || exit 1; echo "$ID unblocked ($KIND)"
    fi ;;

  run)
    ID="${1:-}"; [ -n "$ID" ] || usage; shift; ROLE=""; RC=""; USD=""; SID=""; RPID=""; RNOTE=""; RTAG=""; RSUM=null; RTIER=""; RVTIER=""; RLIM=false
    while [ $# -gt 0 ]; do case "$1" in
      --tier) RTIER="${2:-}"; shift ;; --reviewer-tier) RVTIER="${2:-}"; shift ;; --limit) RLIM=true ;;   # HEF-70 FR-005, FR-009, FR-010
      --role) ROLE="${2:-}"; shift ;; --exit) RC="${2:-}"; shift ;; --usd) USD="${2:-}"; shift ;; --session-id) SID="${2:-}"; shift ;;
      --pid) RPID="${2:-}"; shift ;; --note) RNOTE="${2:-}"; shift ;;
      --tag) RTAG="${2:-}"; shift ;; --summary-stdin) RSUM=$(run_summary_json) ;;   # ui-live-reads FR-015; ledger-notes.sh
      *) usage ;; esac; shift; done
    [ -n "$ROLE" ] && [ -n "$RC" ] && [ -n "$USD" ] || die "ledger run $ID: --role, --exit and --usd are required"
    # only the launcher records a run: a worker that read a pid from `show` must not release a claim with it
    [ -z "${HEFESTO_WORKER:-}" ] || [ "$HEFESTO_WORKER" = 0 ] || die "ledger run $ID: never from inside a launched worker — the launcher records the run from the worker's structured output"
    # it names a file of the runs folder, so it is a tag as session-launch.sh writes them, never a path
    [ -z "$RTAG" ] || [[ "$RTAG" =~ ^[A-Za-z0-9]+(\.[A-Za-z0-9]+)*$ ]] || die "ledger run $ID: --tag must be a run tag like implement.20260101T000000Z.123 (got '$(steer_safe "$RTAG")')"
    [ -z "$RTIER" ] || forge_tier_ok "$RTIER" || die "ledger run $ID: --tier must be haiku, sonnet, opus or fable (got '$RTIER')"
    [ -z "$RVTIER" ] || forge_tier_ok "$RVTIER" || die "ledger run $ID: --reviewer-tier must be haiku, sonnet, opus or fable (got '$RVTIER')"
    E=$(entry "$ID") || exit 1
    [[ "$RC" =~ ^-?[0-9]+$ ]] && [[ "$USD" =~ ^[0-9]+(\.[0-9]+)?$ ]] || die "ledger run $ID: --exit must be an integer and --usd a non-negative number (got '$RC', '$USD')"
    jq --arg r "$ROLE" --argjson rc "$RC" --argjson usd "$USD" --arg sid "$SID" --arg p "$RPID" --arg note "$RNOTE" --arg tag "$RTAG" --argjson sum "${RSUM:-null}" --arg tier "$RTIER" --arg rvt "$RVTIER" --argjson lim "$RLIM" \
      '((.owner.pid // null) == null or ((.owner.pid | tostring) == $p)) as $mine
       # HEF-70 FR-005: a run a usage limit stopped takes back the attempt its claim counted, in the write that frees the
       # claim, and only for a claim still held. Not $mine, which is true for an entry with no owner too: a person released
       # that claim or the reaper freed it, and its count may have started again since
       | (.owner != null and (.owner.pid | tostring) == $p and .owner.role == $r) as $held
       | (if ($lim and $held) | not then .
          elif $r == "implement" then .attempts = ([.attempts - 1, 0] | max)
          elif (.role_attempts // {})[$r] != null then .role_attempts[$r] = ([.role_attempts[$r] - 1, 0] | max)
          else . end)
       | .runs += [{role: $r, session_name: (.owner.session_name // null), session_id: (if $sid == "" then null else $sid end), exit: $rc, usd: $usd, at: (now | todate),
                    # a claim released during the run took its start along: the tag has the time of the launch
                    started: ((if $mine then .owner.started else null end) // ($tag | capture("\\.(?<y>[0-9]{4})(?<m>[0-9]{2})(?<d>[0-9]{2})T(?<h>[0-9]{2})(?<i>[0-9]{2})(?<s>[0-9]{2})Z\\.") | "\(.y)-\(.m)-\(.d)T\(.h):\(.i):\(.s)Z") // null),
                    tag: (if $tag == "" then null else $tag end), summary: $sum}
                  + (if $note != "" then {note: $note} else {} end) + (if $tier != "" then {tier: $tier} else {} end)
                  + (if $rvt != "" then {reviewer_tier: $rvt} else {} end) + (if $lim then {limit: true} else {} end)]
       | .budget.usd_spent += $usd
       # a claim made by a launcher (it has a pid) is released only by that launcher (--pid) — never by a worker or a
       # later run without one; a claim made without a pid, by hand, releases as before (review 2026-10-22)
       | (if $mine then .owner = null else . end)' <<<"$E" | write_entry "$ID" || exit 1
    [ "$(jq -r '.owner == null' "$DIR/$ID.json")" = true ] && rm -f "$DIR/$ID.lease"
    echo "$ID run recorded ($ROLE exit $RC, $USD USD); owner released" ;;

  record)
    ID="${1:-}"; [ -n "$ID" ] || usage; shift; E=$(entry "$ID") || exit 1; refuse_closed record "$ID" "$E"
    setf() { E=$(jq --arg v "$2" "$1" <<<"$E") && [ -n "$E" ] || die "ledger record $ID: cannot set $1 to '$2'"; }
    NEWKIND=""; HAVE_KIND=0; REVIEWED=0; RBY=""; HAVE_SIG=0   # the kind is applied after the loop (HEF-54)
    RFC=0; RBODY=0; DKIND=""; VARGS=("$@")   # HEF-61: --rfc is pinned after the loop, once record_decider named the decider
    HAVE_REPO=0; RREPO=""   # HEF-66: --repo re-files the entry (repo_refile, ledger-lifecycle.sh); set -u needs them on every call
    while [ $# -gt 0 ]; do case "$1" in
      --body-file) [ -f "${2:-}" ] || die "ledger record $ID: body file not found: '${2:-}'"; RBODY=1; setf '.source.body_sha256 = $v' "$({ sha256sum 2>/dev/null || shasum -a 256; } < "$2" | cut -c1-64)"; shift ;;
      --worktree) setf '.worktree = $v' "${2:-}"; shift ;;
      --branch)   setf '.branch = $v' "${2:-}"; shift ;;
      --route)    in_list "${2:-}" "fix light full" || die "ledger record $ID: --route must be fix, light or full (got '${2:-}')"; setf '.route = $v' "$2"; shift ;;
      --pr)       E=$(pr_append "${2:-}" <<<"$E") && [ -n "$E" ] || die "ledger record $ID: cannot record the PR '${2:-}'"; shift ;;   # .prs[]; ledger-lifecycle.sh
      --verified-head) verified_head_set "${2:-}"; shift ;;   # the verify launcher's; ledger-automerge.sh
      --spec-dir) spec_dir_set "${2:-}"; shift ;;      # ledger-lanes.sh: relative to the worktree, no '..'
      --spec-root) spec_root_set "${2:-}"; shift ;;    # a declared app or . (the top), until spec_dir is recorded
      --item-kind) NEWKIND="${2:-}"; HAVE_KIND=1; shift ;;   # item_kind_set below: the signature may come after it
      --reviewed-by-human) REVIEWED=1; HAVE_SIG=1 ;; --by) au_by "${2:-}"; HAVE_SIG=1; shift ;; --decision-kind) DKIND="${2:-}"; shift ;;
      --body-from-board)   # the person's re-hash after reading the item: the board's raw text, no temp file
        RBODY=1; BR=$("$HERE/status-board.sh" --item-raw "$ID" | { sha256sum 2>/dev/null || shasum -a 256; } | cut -c1-64) && [ ${#BR} -eq 64 ] \
          || die "ledger record $ID: cannot read the item's raw text from the board"; setf '.source.body_sha256 = $v' "$BR" ;;
      --person-text-consumed)   # the launcher, after a plan run reported a real outcome: its answers and notes are done
        # HEF-86: an optional <answers>:<notes> count (a build prompt's snapshot) marks only the rows before it — one
        # recorded while the build ran was never shown. Rows are only ever appended, so an index is a stable identity.
        PTC="1000000000:1000000000"; [[ "${2:-}" =~ ^[0-9]+:[0-9]+$ ]] && { PTC="$2"; shift; }
        E=$(jq --arg c "$PTC" '($c | split(":") | map(tonumber)) as [$na, $nr] | (if .answers then .answers |= (to_entries | map(if .key < $na then .value.consumed = true else . end) | map(.value)) else . end)
          | (if .revisions then .revisions |= (to_entries | map(if .key < $nr then .value.consumed = true else . end) | map(.value)) else . end)' <<<"$E") \
          || die "ledger record $ID: cannot mark the answers consumed" ;;
      --followups-consumed)     # the launcher, after an implement run made the PR or asked a person: the reopen's follow-up is done
        E=$(jq 'if .followups then .followups |= map(.consumed = true) else . end' <<<"$E") || die "ledger record $ID: cannot mark the follow-ups consumed" ;;
      --forward-consumed)       # the launcher, after a merge-forward run reported pr: its brief is done (merge-forward FR-010)
        E=$(jq 'if .forwards then .forwards |= map(.consumed = true) else . end' <<<"$E") || die "ledger record $ID: cannot mark the forwards consumed" ;;
      --rework-consumed) rework_consumed_set ;;   # the implement launcher's, on a rework run's pr: rulings stamped, row closed (HEF-57 FR-010); ledger-rework.sh
      --rework-asked) rework_asked_add "${2:-}"; shift ;;   # the launcher's, after it blocks an open rework row (HEF-57 FR-010); ledger-rework.sh
      --rfc) RFC=1 ;;
      --repo) HAVE_REPO=1; case "${2:-}" in --*) RREPO="" ;; *) RREPO="${2:-}"; [ $# -lt 2 ] || shift ;; esac ;;   # HEF-66: a person's re-file, handed off below before record_decider; an option is never its value (the empty-name refusal names it)
      --rfc-snapshot) am_is_launcher || die "ledger record $ID: --rfc-snapshot is the launcher's own record — only session-launch.sh writes it (HEFESTO_LAUNCHER=1, no session id); re-pin with --rfc and a decider form"   # HEF-61: its ask is gone
        [ -f "${2:-}" ] || die "ledger record $ID: --rfc-snapshot needs the launcher's copy of the RFC"; rfc_pin "$2"; shift ;;   # the launcher's: no decider form
      *) usage ;; esac; shift; done
    # HEF-66: the re-file re-reads the entry under the lock and refuses every other option, so E's edits are dropped;
    # its status is the command's (exit $?), never a blanket 0
    [ "$HAVE_REPO" = 0 ] || { repo_refile "$RREPO" ${VARGS[@]+"${VARGS[@]}"}; exit $?; }
    record_decider "$RFC" "$HAVE_KIND" "$RBODY" ${VARGS[@]+"${VARGS[@]}"}   # ledger-lanes.sh (HEF-61): before any write
    [ "$RFC" = 0 ] || rfc_pin
    [ "$HAVE_KIND$HAVE_SIG" = 00 ] || [ "$HAVE_KIND$RFC" = 01 ] || item_kind_set "$HAVE_KIND" "$NEWKIND"   # ledger-automerge.sh: the signed downgrade
    write_entry "$ID" <<<"$E" || exit 1; echo "$ID recorded" ;;

  questions) ID="${1:-}"; [ -n "$ID" ] || usage; E=$(entry "$ID") || exit 1; questions_item ;;
  spec-roots) ID="${1:-}"; [ -n "$ID" ] || usage; E=$(entry "$ID") || exit 1; spec_roots_of_entry ;;   # the app form's inputs
  answer|revise)   # lanes-v3 FR-013/014 — a decider form (HEF-61): the person's form asks, --by orchestrator is classified
    VERB="$SUB"; ID="${1:-}"; [ -n "$ID" ] || usage; shift; REVIEWED=0; RBY=""; TXT=""; DKIND=""; VARGS=("$@")
    while [ $# -gt 0 ]; do case "$1" in --reviewed-by-human) REVIEWED=1 ;; --by) au_by "${2:-}"; shift ;; --file|--notes-file) TXT="${2:-}"; shift ;;
      --decision-kind) DKIND="${2:-}"; shift ;; *) usage ;; esac; shift; done
    E=$(entry "$ID") || exit 1
    if [ "$VERB" = answer ]; then answer_item "$TXT"; else revise_item "$TXT"; fi ;;
  request)   # lanes-interactive FR-003 — the orchestrator's proposal; ledger-actions.sh
    # shellcheck disable=SC2034 # read by ledger-actions.sh
    ID="${1:-}"; [ -n "$ID" ] || usage; shift; TO=""; SCOPE=""; SUP=""; RENV=""; RVER=""; RSHA=""; RMERGE=0; RTRAIN=""; RTENV=""; RPRS=""
    # shellcheck disable=SC2034 # read by ledger-actions.sh (a directive covers one command: this loop assigns them)
    while [ $# -gt 0 ]; do case "$1" in --to) TO="${2:-}"; shift ;; --scope-file) SCOPE="${2:-}"; shift ;; --supersedes) SUP="${2:-}"; shift ;;
      --recipe) RENV="${2:-}"; shift ;; --version) RVER="${2:-}"; shift ;; --sha) RSHA="${2:-}"; shift ;; --merge) RMERGE=1 ;;
      --train) RTRAIN="${2:-}"; shift ;; --env) RTENV="${2:-}"; shift ;; --pr) RPRS="${RPRS:+$RPRS }${2:-}"; shift ;; *) usage ;; esac; shift; done
    [ "$RMERGE" = 0 ] || [ -z "$RTRAIN$RTENV$RPRS" ] || die "ledger request $ID: --merge and --train draft different scopes — pass one"
    if [ "$RMERGE" = 1 ]; then request_merge; elif [ -n "$RTRAIN$RTENV$RPRS" ]; then request_train; elif [ -n "$RENV$RVER$RSHA" ]; then request_recipe; else request_action; fi ;;   # ledger-recipes.sh (US7, US9)
  approve)   # FR-005 — a decider form (HEF-61): the person's form asks (its dialog is the signature), --by orchestrator is classified
    # shellcheck disable=SC2034 # read by ledger-actions.sh
    AID="${1:-}"; [ -n "$AID" ] || usage; shift; SHA=""; ATO=""; ATITLE=""; IRREV=0; REVIEWED=0; RBY=""; DKIND=""
    # shellcheck disable=SC2034 # read by ledger-actions.sh (a directive covers one command: this loop assigns them)
    while [ $# -gt 0 ]; do case "$1" in --sha) SHA="${2:-}"; shift ;; --to) ATO="${2:-}"; shift ;; --title) ATITLE="${2:-}"; shift ;;
      --irreversible-confirmed) IRREV=1 ;; --reviewed-by-human) REVIEWED=1 ;; --by) au_by "${2:-}"; shift ;; --decision-kind) DKIND="${2:-}"; shift ;; *) usage ;; esac; shift; done
    approve_action ;;
  action) [ $# -ge 2 ] || usage; VERB="$1"; AID="$2"; shift 2; action_cmd "$VERB" "$@" ;;
  actions) actions_list "$@" ;;
  drop|fold|supersede) terminal_cmd "$SUB" "$@" ;;   # US1 — person-only; ledger-lifecycle.sh
  reap) reap_cmd "$@" ;;       # single-lane-driver FR-003 — the dead-launcher reaper alone; ledger-lanes.sh
  reopen) reopen_cmd "$@" ;;   # US2 — person-only; ledger-lifecycle.sh
  forward) forward_cmd "$@" ;;   # merge-forward — git decides; --past-cap person-only; ledger-lifecycle.sh
  rework) rework_cmd "$@" ;;     # verify-fix-loop (HEF-57) — the verify launcher's; --past-cap person-only; ledger-rework.sh
  merge-by) merge_by_cmd "$@" ;;        # HEF-30; ledger-automerge.sh
  merge-auto) merge_auto_cmd "$@" ;;    # grant/revoke person-only, in the ask rules
  autonomy) autonomy_cmd "$@" ;;        # HEF-61; ledger-autonomy.sh — grant/revoke person-only
  automerge) automerge_cmd "$@" ;;
  deployed) deployed_cmd "$@" ;;   # US3 — any lane, git decides; ledger-lifecycle.sh
  op) case "${1:-}" in close|drop) op_end "$@"; exit $? ;; new) ;; *) usage ;; esac; shift   # close|drop: US5, ledger-actions.sh
    # shellcheck disable=SC2034 # read by ledger-actions.sh
    OTITLE=""
    # shellcheck disable=SC2034 # read by ledger-actions.sh (a directive covers one command: this loop assigns them)
    while [ $# -gt 0 ]; do case "$1" in --title) OTITLE="${2:-}"; shift ;; *) usage ;; esac; shift; done
    op_new ;;
  direct)    # FR-012 — the orchestrator's directive; ledger-notes.sh
    ID="${1:-}"; [ -n "$ID" ] || usage; shift; TO=""; TXT=""
    while [ $# -gt 0 ]; do case "$1" in --to) TO="${2:-}"; shift ;; --file) TXT="${2:-}"; shift ;; *) usage ;; esac; shift; done
    E=$(entry "$ID") || exit 1; direct_item "$TXT" ;;
  directives) directives_list "$@" ;;
  directive) ID="${1:-}"; [ -n "$ID" ] || usage; shift; E=$(entry "$ID") || exit 1; directive_close "$@" ;;
  note) ID="${1:-}"; [ -n "$ID" ] || usage; shift; F=""
    while [ $# -gt 0 ]; do case "$1" in --file) F="${2:-}"; shift ;; *) usage ;; esac; shift; done
    E=$(entry "$ID") || exit 1; note_item "$F" ;;
  park) [ "${1:-}" = --all ] || usage; park_all ;;
  release) ID="${1:-}"; [ -n "$ID" ] || usage; shift; REVIEWED=0; RBY=""
    while [ $# -gt 0 ]; do case "$1" in --reviewed-by-human) REVIEWED=1 ;; --by) au_by "${2:-}"; shift ;; *) usage ;; esac; shift; done
    E=$(entry "$ID") || exit 1; release_item ;;
  lanes) lanes_print "$@" ;;
  decisions) declare -F decisions_cmd >/dev/null || die "ledger decisions: $HERE/ledger-reads.sh not found — the plugin install is incomplete (reinstall it)"; decisions_cmd "$@" ;;   # read-only; HEF-73
  runs) live_part runs_cmd; runs_cmd "$@" ;;       # read-only; HEF-91
  watch) live_part watch_cmd; watch_cmd "$@" ;;    # read-only; HEF-91
  prioritize) prioritize_cmd "$@" ;;   # next-priority FR-008/FR-009 — person-only; ledger-priority.sh
  pause) pause_cmd "$@" ;;             # board-pause FR-001; the three are in ledger-priority.sh
  resume) resume_cmd "$@" ;;           # board-pause FR-004
  paused) paused_cmd "$@" ;;           # board-pause FR-011; read-only
  register)
    if [ "${1:-}" = --board ]; then [ $# -eq 1 ] || usage; register_board; exit $?; fi   # FR-016; ledger-priority.sh
    ID="${1:-}"; [ -n "$ID" ] || usage; shift; REF=""
    while [ $# -gt 0 ]; do case "$1" in --ref) REF="${2:-}"; shift ;; *) usage ;; esac; shift; done
    valid_id "$ID" || exit 1
    register_item "$ID" "$REF" ;;
  show) ID="${1:-}"; [ -n "$ID" ] || usage; E=$(entry "$ID") && E=$(jq "$JQ_NO_SUMMARY" <<<"$E") || exit 1
    # HEF-70 FR-011: computed here, never stored; an entry with no flag prints what it printed before
    E=$(jq "$JQ_SAME_TIER"' same_tier_review as $n | if $n then .review_note = $n else . end' <<<"$E") || exit 1
    set -- "$DIR"/actions/"$ID"-A*.json
    if [ -f "$1" ]; then jq -s --argjson e "$E" '$e + {actions: [sort_by(.at)[] | {aid, status, to, sha256, title: .scope.title, approved_by, at, outcome}]}' "$@"; else printf '%s\n' "$E"; fi ;;
  where)   # branch-model FR-006 — computed from git, never stored
    ID="${1:-}"; [ -n "$ID" ] || usage
    E=$(entry "$ID") || exit 1; BR=$(jq -r '.branch // empty' <<<"$E")
    [ -n "$BR" ] || die "ledger where $ID: no branch recorded (ledger.sh record $ID --branch <b>)"
    cd_entry_repo "$E" || exit 1
    BM=$(branches_model) || exit 1
    UNK=0
    while IFS= read -r ENV; do
      where_deployed "$E" "$ENV" && continue   # FR-008: a recorded deployment still in ENV; ledger-lifecycle.sh
      REF=$(in_branch "$BR" "$ENV"); rc=$?
      [ "$rc" -ne 3 ] || die "ledger where $ID: branch '$BR' resolves to no commit (local or origin/) — git fetch first"
      case "$rc" in 0) echo "$ENV: yes ($REF)" ;; 4) echo "$ENV: unknown (no $ENV, no origin/$ENV)"; UNK=1 ;; *) echo "$ENV: no" ;; esac
    done < <(jq -r '.environments[]' <<<"$BM")
    [ "$UNK" = 0 ] || exit 1 ;;

  # --- ledger-surfaces (HEF-6, HEF-4, HEF-5) -------------------------------------------------------
  # handoff: the four calls a person makes for a hand-run item, through the same arms (their guards
  # apply). The temporary owner `hand` gives the run a session name, so the review guard (verdict --by ≠
  # an implement session) has something to compare. A blocked entry is refused: a handoff must never
  # clear a human:intake or stall block that only a person may clear.
  handoff)
    # HEF-27: a hand command. A lane finishes with session-launch.sh --finish; refused up front, before the entry is
    # read or written, because the inner `run` below is marked as the launcher's and would otherwise pass for a lane.
    in_lanes_session && die "ledger handoff ${1:-}: a hand command — a lane finishes with session-launch.sh --finish"
    ID="${1:-}"; [ -n "$ID" ] || usage; shift; PR=""; BR=""
    while [ $# -gt 0 ]; do case "$1" in --pr) PR="${2:-}"; shift ;; --branch) BR="${2:-}"; shift ;; *) usage ;; esac; shift; done
    [[ "$PR" =~ /pull/[0-9]+$ ]] || die "ledger handoff $ID: --pr must be a pull-request URL ending in /pull/<n> (got '$PR')"
    E=$(entry "$ID") || exit 1
    handoff_refuse_merged "$ID" "$E"   # FR-005: a follow-up on a merged item is reopened first; ledger-lifecycle.sh
    OWNER=$(jq -r '.owner.session_name // empty' <<<"$E")
    [ -z "$OWNER" ] || die "ledger handoff $ID: owned by $OWNER — a session holds it; wait for its run to finish"
    K=$(jq -r '.blocked_on.kind // empty' <<<"$E")
    [ -z "$K" ] || die "ledger handoff $ID: blocked on $K — clear it with the command it names first (a handoff never clears a block)"
    CI=$(phase_index "$(jq -r .phase <<<"$E")") || exit 1; PI=$(phase_index pr) || exit 1
    [ "$CI" -le "$PI" ] || die "ledger handoff $ID: phase $(jq -r .phase <<<"$E") is already past pr"
    # external-board FR-006: the entry records the repo the handoff runs in, matched by its main worktree path
    HREPO=""
    if is_external; then
      HREPO=$(jq -r '.repo // empty' <<<"$BCTX")
      [ -n "$HREPO" ] || die "ledger handoff $ID: this repository ($(main_top || pwd)) is not one the board feeds ($(jq -r '.repos | to_entries | map("\(.key) = \(.value)") | join(", ")' <<<"$BCTX")) — hand off from the item's repo"
      ER=$(jq -r '.repo // empty' <<<"$E")
      [ -z "$ER" ] || [ "$ER" = "$HREPO" ] || die "ledger handoff $ID: the entry records repo '$ER', this is '$HREPO' — hand off from $ER's checkout"
    fi
    [ -n "$BR" ] || BR=$(git branch --show-current 2>/dev/null)
    [ -n "$BR" ] || die "ledger handoff $ID: no branch (detached HEAD) — hand off from the feature branch (or pass --branch)"
    BM=$(branches_model) || exit 1
    ! is_protected "$BR" "$BM" || die "ledger handoff $ID: '$BR' is a protected branch ($(jq -r '.protected | join(", ")' <<<"$BM")) — hand off from the feature branch (or pass --branch)"
    jq --arg r "$HREPO" '.owner = {session_name: "hand", role: "implement", pid: null, started: (now | todate)} | if $r == "" then . else .repo = $r end' <<<"$E" | write_entry "$ID" || exit 1
    # A failure after the owner write must not strand the entry under a session that does not exist.
    unhand() { local e; e=$(entry "$ID") && jq 'if .owner.session_name == "hand" then .owner = null else . end' <<<"$e" | write_entry "$ID"; die "ledger handoff $ID: $1 failed — the entry is released; fix the cause and run handoff again"; }
    # the ledger's own record of a hand-run, so it is marked as the launcher's (FR-010); the session id is dropped
    # only because the arm already refused a lanes session above
    env -u CLAUDE_CODE_SESSION_ID HEFESTO_LAUNCHER=1 bash "$0" run "$ID" --role implement --exit 0 --usd 0 >/dev/null || unhand run
    bash "$0" record "$ID" --pr "$PR" --branch "$BR" --worktree "$PWD" >/dev/null || unhand record
    if [ "$CI" -lt "$PI" ]; then bash "$0" advance "$ID" pr >/dev/null || unhand advance; fi
    bash "$0" block "$ID" --kind human:merge >/dev/null || unhand block
    entry "$ID" ;;

  # publish: the board shows where an item is. tasks-repo: verify the item's hash BEFORE writing (a
  # person's edit is still "changed since claim"), write the state marker through status-board.sh --mark
  # (the board's one write path), re-hash after (publish's own marker is not an edit). github-project:
  # one issue comment. Nothing is written when the state did not change.
  publish)
    ID="${1:-}"; [ -n "$ID" ] || usage
    [ "$(cfgp '.orchestrate.publish // false')" = true ] || die "ledger publish $ID: publish is off — set orchestrate.publish to true in .claude/project-status.json"
    E=$(entry "$ID") || exit 1
    MAP=$(jq -c --argjson d "$PUBLISH_MARKERS_DEFAULT" '$d + ((.orchestrate.publish_markers // {}) | if type == "object" then . else {} end)' "$(project_config)") || die "ledger publish: cannot read the publish markers"
    # The state KEY first (github-project-board R1 #9): a github card moves by key; a tasks heading gets the key's marker.
    K=$(jq -r 'if .blocked_on != null then (if (.blocked_on.kind | startswith("human:")) then "human_block" else "block" end)
      else ({queued: null, intake: "plan", spec: "plan", plan: "plan", "plan-review": "plan", tasks: "plan",
             implement: "build", verify: "build", quality: "build", security: "build", pr: "pr", merged: "done", released: "done"}[.phase]) end // empty' <<<"$E")
    M=$(jq -r --argjson m "$MAP" --arg k "$K" 'if $k == "" then empty else $m[$k] // empty end' <<<"{}")
    SK=$(jq -r .source.kind <<<"$E"); ST="$M"; [ "$SK" != github-project ] || ST="$K"   # what published.state records
    if [ "$SK" = github-project ] && [ "$(jq -r '.blocked_on.kind // ""' <<<"$E")" = human:intake ] && [ "$(jq -r .phase <<<"$E")" = queued ]; then
      echo "$ID publish: skipped — it waits on a person's intake read, so its issue is left alone"; exit 0   # R2 #2: github only
    fi
    PREV=$(jq -r 'if has("published") then (.published.state // "-") else "unset" end' <<<"$E")
    if [ "$PREV" = "${ST:--}" ]; then echo "$ID publish: unchanged (${ST:-no marker})"; exit 0; fi
    case "$SK" in
      tasks-repo)
        SB="$HERE/status-board.sh"; T=$(mktemp) || die "ledger publish: mktemp failed"
        bash "$SB" --item-raw "$ID" > "$T" || { rm -f "$T"; die "ledger publish $ID: the board has no item $ID"; }
        STORED=$(jq -r '.source.body_sha256 // empty' <<<"$E"); NOW=$({ sha256sum 2>/dev/null || shasum -a 256; } < "$T" | cut -c1-64)
        if [ -n "$STORED" ] && [ "$NOW" != "$STORED" ]; then rm -f "$T"; die "ledger publish $ID: item text changed since claim (board sha256 ${NOW:0:12}…, ledger ${STORED:0:12}…) — a person re-reads it and re-hashes with ledger.sh record $ID --body-file <raw>; the board is untouched"; fi
        PREVM=$(jq -r '.published.state // empty' <<<"$E")
        BT=""; CM=""; if publish_commit_on; then BT=$(jq -r .board_top <<<"$BCTX"); publish_before_mark "$ID" "$SB" "$BT" "$T"; fi   # ledger-publish.sh
        MARKED=$(bash "$SB" --mark "$ID" "${M:--}" ${PREVM:+--was "$PREVM"}) || { rm -f "$T"; exit 1; }
        [ -z "$BT" ] || CM=$(publish_after_mark "$ID" "$M" "$BT" "$LOC" "$MARKED") || { rm -f "$T"; exit 1; }   # commit, then re-hash (D4)
        bash "$SB" --item-raw "$ID" > "$T" || { rm -f "$T"; die "ledger publish $ID: cannot re-read the item after marking"; }
        "$0" record "$ID" --body-file "$T" >/dev/null || { rm -f "$T"; exit 1; }
        rm -f "$T"; WHERE="the board"; case "$MARKED" in *"not marked"*) WHERE="not marked — the item is in DONE" ;; esac
        [ -z "$BT" ] || WHERE=$(publish_where "$CM") ;;
      github-project)   # the card's Status, then one comment, through the board's one write path (FR-010)
        URL=$(jq -r '.source.url // empty' <<<"$E")
        [ -n "$URL" ] || die "ledger publish $ID: a github-project entry needs source.url (ledger.sh init … --url <issue-url>)"
        [ -n "$K" ] || { echo "$ID publish: unchanged (no state to show)"; exit 0; }
        T=$(mktemp) || die "ledger publish: mktemp failed"
        printf 'ledger: %s phase %s blocked_on %s\n' "$ID" "$(jq -r .phase <<<"$E")" "$(jq -r '.blocked_on.kind // "none"' <<<"$E")" > "$T"
        bash "$HERE/status-board.sh" --set-status "$ID" "$K" --note-file "$T" >/dev/null || { rm -f "$T"; exit 1; }
        rm -f "$T"; WHERE="$URL" ;;
      *) die "ledger publish $ID: unknown source kind '$(jq -r .source.kind <<<"$E")'" ;;
    esac
    E=$(entry "$ID") || exit 1
    jq --arg s "$ST" '.published = {state: (if $s == "" then null else $s end), at: (now | todate)}' <<<"$E" | write_entry "$ID" || exit 1
    echo "$ID published ${ST:-no marker} ($WHERE)"
    [ "$SK" != tasks-repo ] || publish_inrepo_note "$ID" ;;

  # escalate: report 17's single message type. Lists human:* blocks older than the threshold that were
  # not yet escalated for THIS block, one `<session>\t<pointer>` line each; the command sends the
  # pointer and then records it. Empty output at exit 0 is the answer "nothing to escalate".
  escalate)
    H=$(cfgp '.orchestrate.escalate_after_hours // empty')
    [ -n "$H" ] || die "ledger escalate: escalation is off — set orchestrate.escalate_after_hours in .claude/project-status.json"
    [[ "$H" =~ ^[0-9]+$ ]] || die "ledger escalate: orchestrate.escalate_after_hours must be a whole number of hours (got '$H')"
    if [ "${1:-}" = --record ]; then
      ID="${2:-}"; [ -n "$ID" ] || usage; E=$(entry "$ID") || exit 1
      [ -n "$(jq -r '.blocked_on.since // empty' <<<"$E")" ] || die "ledger escalate --record $ID: not blocked — nothing to record"
      jq '.escalated = {since: .blocked_on.since, at: (now | todate)}' <<<"$E" | write_entry "$ID" || exit 1
      echo "$ID escalation recorded"; exit 0
    fi
    [ $# -eq 0 ] || usage
    shopt -s nullglob; FILES=("$DIR"/*.json); shopt -u nullglob
    [ "${#FILES[@]}" -gt 0 ] || exit 0
    CFG_PANES=$(cfgp -c '(.orchestrate.panes // {}) | if type == "object" then . else {} end'); [ -n "$CFG_PANES" ] || CFG_PANES='{}'
    K2P=$(jq -nc --argjson d "$PANES_DEFAULT" --argjson c "$CFG_PANES" '[$d, $c] | map(to_entries[]) | map(.key as $p | .value[] | select(type == "string") | {key: ., value: $p}) | from_entries' 2>/dev/null)
    [ -n "$K2P" ] || K2P=$(jq -nc --argjson d "$PANES_DEFAULT" '$d | to_entries | map(.key as $p | .value[] | {key: ., value: $p}) | from_entries')
    PS=$(cfgp -c '(.orchestrate.pane_sessions // {}) | if type == "object" then . else {} end'); [ -n "$PS" ] || PS='{}'
    REPO=$(cfgp '.name // empty')
    if [ -z "$REPO" ] && is_external; then REPO=$(basename "$(jq -r .board_top <<<"$BCTX")"); fi   # one board, one set of sessions
    [ -n "$REPO" ] || REPO=$(basename "$(git rev-parse --show-toplevel 2>/dev/null || pwd)")
    jq -rs --argjson k "$K2P" --argjson ps "$PS" --arg repo "$REPO" --argjson h "$H" "
      map(select(.blocked_on != null and (.blocked_on.kind | startswith(\"human:\"))
                 and ((((.blocked_on.since // \"\") | try fromdate catch null) as \$t | \$t != null and ((now - \$t) / 3600) >= \$h))
                 and ((.escalated.since // \"\") != .blocked_on.since))) | $ID_SORT | .[]
      | (\$k[.blocked_on.kind] // \"orchestrator\") as \$p
      | (if .blocked_on.kind == \"human:merge\" then (.pr.url // \"-\")
         elif .blocked_on.kind == \"human:clarify\" or .blocked_on.kind == \"human:plan-review\" or .blocked_on.kind == \"human:plan-approval\" then (.blocked_on.question_path // (if (.spec_dir // \"\") == \"\" or (.spec_dir | startswith(\"/\")) or (.worktree // \"\") == \"\" then .spec_dir else .worktree + \"/\" + .spec_dir end) // \"-\")
         elif .blocked_on.kind == \"human:intake\" then (.source.ref // \"-\")
         else \"-\" end) as \$path
      | (\"ledger \(.id) blocked_on \(.blocked_on.kind) \(\$path)\") as \$msg
      | \"\(\$ps[\$p] | if type == \"string\" then . else null end // \"\(\$repo)-\(\$p)\")\t\(if (\$msg | length) > 200 then \$msg[0:190] + \" …(cut)\" else \$msg end)\"" "${FILES[@]}" \
      || die "ledger escalate: an entry in $DIR is not valid JSON — repair or remove it" ;;

  list)
    PH=""; BLOCKED=0; ACTIVE=0; TODAY=0
    while [ $# -gt 0 ]; do case "$1" in
      --phase) PH="${2:-}"; shift ;; --blocked) BLOCKED=1 ;; --active) ACTIVE=1 ;; --today) TODAY=1 ;;
      --undecided-app) pause_note; undecided_app_list; exit $? ;; *) usage ;; esac; shift; done
    pause_note
    D=$(date -u +%Y-%m-%d)
    shopt -s nullglob; FILES=("$DIR"/*.json); shopt -u nullglob
    [ "${#FILES[@]}" -gt 0 ] || { echo '[]'; exit 0; }              # an empty ledger is an answer; an unreadable one is not
    jq -s --arg ph "$PH" --argjson b "$BLOCKED" --argjson a "$ACTIVE" --argjson t "$TODAY" --arg d "$D" "$JQ_LIVE_OWNER
      map(select((\$ph == \"\" or .phase == \$ph) and (\$b == 0 or .blocked_on != null) and (\$a == 0 or .owner != null)
                 and (\$t == 0 or (.updated | startswith(\$d))))) | $ID_SORT | $JQ_OPS_APART | $JQ_LIST_STALE | map($JQ_NO_SUMMARY)" "${FILES[@]}" \
      || die "ledger list: an entry in $DIR is not valid JSON — repair or remove it (jq . $DIR/*.json names it)" ;;

  next)
    # --stage (feature stage-roles FR-001): plan picks what has no spec yet (queued, or intake after a failed
    # or unblocked plan run); build picks queued (no plan stage), tasks (planned) or implement (a retry);
    # deploy picks a pr entry with a PR — even while blocked on human:merge, since that wait is what the
    # babysitter babysits — unblocked first, then the one babysat least recently, so a PR parked at the
    # gate never monopolises the stage.
    # single-lane-driver FR-004a: --skip ids are never returned (read-only); "nothing" exits 3, so 1 stays an error
    # next-priority: --lane <name> (a build lane's own items, FR-012..014), --all (the whole order, FR-015)
    STAGE=build; SKIPJ='[]'; LANE=""; NALL=0
    while [ $# -gt 0 ]; do case "$1" in --stage) STAGE="${2:-}"; shift ;; --skip) SKIPJ=$(next_skip_json "${2-}") || exit 2; shift ;;
      --lane) LANE="${2:-}"; [[ "$LANE" =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$ ]] || { echo "ledger next: --lane takes a session name ([A-Za-z0-9._-], ≤ 64; got '$(steer_safe "$LANE")')" >&2; exit 2; }; shift ;;
      --all) NALL=1 ;; *) usage ;; esac; shift; done
    pause_note   # board-pause FR-012: the answer is unchanged; the reason nothing starts goes to stderr
    case "$STAGE" in
      # lanes-v3 FR-017: a queued 🐞 fix is the build stage's, never planned — with plan_first or without
      plan)   SEL='.owner == null and .blocked_on == null and (.phase == "queued" or .phase == "intake") and (.phase != "queued" or .item_kind != "incident")'; ORDER="$NEXT_ORDER" ;;
      build)  SEL='.owner == null and .blocked_on == null and (.phase == "queued" or .phase == "tasks" or .phase == "implement")'; ORDER="$NEXT_ORDER"
              # orchestrate.plan_first: a plan lane runs too, so build never takes an unplanned (queued) item from it —
              # except a 🐞 incident, which is a fix and is not planned (lanes-v3 FR-017)
              [ "$(cfgp '.orchestrate.plan_first // false')" = true ] && SEL="${SEL/.phase == \"queued\" or /(.phase == \"queued\" and .item_kind == \"incident\") or }" ;;
      deploy) SEL='.owner == null and .phase == "pr" and ((.pr.url // "") != "") and (.blocked_on == null or .blocked_on.kind == "human:merge")'
              ORDER='sort_by([(if .blocked_on == null then 0 else 1 end), (([.runs[]? | select(.role == "deploy") | .at] | max) // ""), (.id | (capture("^(?<p>.*?)(?<n>[0-9]+)$") // {p: ., n: "0"}) | [.p, (.n | tonumber)])])' ;;
      *) usage ;;
    esac
    SEL="($SEL) and (.item_kind != \"op\")"   # lanes-interactive FR-004: an op entry holds actions; no stage takes it
    SEL="$SEL and (.id as \$i | $SKIPJ | any(. == \$i) | not)"   # SKIPJ: ids checked against valid_id's shape
    lane_filter_setup || exit 1; [ "$STAGE" != build ] || SEL="$SEL and $LANE_SEL"   # FR-012: build only
    # FR-007: deploy never reads the next-up list, so an invalid list file cannot change or stop the deploy hand-out
    # shellcheck disable=SC2034  # PINJ is read by ledger-priority.sh's hand-out (next_pick)
    { PINJ='[]'; [ "$STAGE" = deploy ] || PINJ=$(nextup_read) || exit 1; }
    PICK='.[0].id // empty'; [ "$NALL" = 0 ] || PICK='.[].id'
    shopt -s nullglob; FILES=("$DIR"/*.json); shopt -u nullglob
    [ "${#FILES[@]}" -gt 0 ] || { echo "ledger next: no entries in $DIR (run: ledger.sh init <id> …)" >&2; exit 3; }
    if is_external; then next_external; exit $?; fi
    N=$(next_jq "map(select($SEL)) | $ORDER | $PICK" "${FILES[@]}") \
      || die "ledger next: an entry in $DIR is not valid JSON — repair or remove it"
    if [ -z "$N" ]; then [ -z "$LANE" ] || lane_why >&2
      echo "ledger next: no dispatchable entry for stage $STAGE in $DIR (plan: queued|intake; build: queued|tasks|implement, unowned, unblocked; deploy: pr with a PR)" >&2; exit 3; fi
    echo "$N" ;;

  metrics)
    SINCE=""; JSON=0
    while [ $# -gt 0 ]; do case "$1" in
      --since) SINCE="${2:-}"; [[ "$SINCE" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || die "ledger metrics: --since takes YYYY-MM-DD (got '${SINCE:-<none>}')"; shift ;;
      --json) JSON=1 ;; *) usage ;; esac; shift; done
    shopt -s nullglob; FILES=("$DIR"/*.json); shopt -u nullglob
    [ "${#FILES[@]}" -gt 0 ] || die "ledger metrics: no entries in $DIR"
    M=$(metrics_compute "$SINCE" "${FILES[@]}") || die "ledger metrics: an entry in $DIR is not valid JSON — repair or remove it (jq . $DIR/*.json names it)"
    [ "$(jq '.entries + .ops.open + .ops.done + .ops.dropped' <<<"$M")" -gt 0 ] || die "ledger metrics: no entries${SINCE:+ created since $SINCE} in $DIR"   # an ops-only ledger shows its ops
    if [ "$JSON" = 1 ]; then jq '{schema_version: 1, as_of: (now | todate)} + .' <<<"$M"; else metrics_render "$SINCE" <<<"$M"; fi ;;

  *) echo "ledger: unknown subcommand '$SUB'" >&2; usage ;;
esac
