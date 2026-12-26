# shellcheck shell=bash
# shellcheck disable=SC2016  # sed scripts and git formats are single-quoted on purpose
# shellcheck disable=SC2154,SC2034  # wb_t, wb_bin and WB_* come from part 26 (tests/smoke-worktree-base.sh), sourced just before; its wb_fx reads WB_DIR
#
# relaunch-own-work (HEF-92) smoke checks, part 26b — a launch whose worktree folder is gone. On a board with a `branches`
# block it refuses, before the claim, to reset the item's own branch when that branch has a commit the integration branch
# lacks, and to start an app item whose app folder the integration branch does not have. Its own part because part 26 sits
# near the 500-code-line limit.
# Every assertion reads git state, the ledger or what the fake claude saw (constitution 3); the remedies a refusal prints
# are taken from its own output and run as printed.
#
# SOURCED by tests/smoke.sh right after tests/smoke-worktree-base.sh, whose fixture and helpers (wb_*, $wb_t) it reuses and
# then removes: the fixture's cleanup lives here, last.

if [ -z "${REPO:-}" ] || [ -z "${wb_t:-}" ] || ! declare -F ok bad head_ wb_bad wb_go wb_made wb_undone wb2_planned wb_killed >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-relaunch.sh: source it from tests/smoke.sh right after tests/smoke-worktree-base.sh"
  else echo "tests/smoke-relaunch.sh: source it from tests/smoke.sh after tests/smoke-worktree-base.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

head_ "relaunch-own-work: a relaunch keeps the item's own work, and leaves no worktree it cannot use (HEF-92 FR-001..FR-007)"
wb_three() { # <case body> → once per path that makes a worktree: plain (`claude -w`), app (an app item), prepare
  local WB_P; for WB_P in plain app prepare; do "$1"; done
}
wb_apps() { # <case body> → once per path of an app item: app (launched headless), app-prepare
  local WB_P; for WB_P in app app-prepare; do "$1"; done
}

# --- the fixture helpers ----------------------------------------------------------------------------------------------
wb3_ahead() { # [board] → wb2_planned, its commit merged into dev (the older copy); then plan.md, pushed on the item's branch only → WB_H
  local s=.specify/specs/x; case "$WB_P" in app*) s="backend/$s" ;; esac
  wb2_planned "$@"; git -C "$WB_R" update-ref refs/heads/dev "$WB_H"
  { git -C "$WB_W" worktree add -q "$WB_WT" worktree-HEF-1 && echo plan > "$WB_WT/$s/plan.md" && wb_g "$WB_WT" add "$s" \
    && wb_g "$WB_WT" commit -q -m plan && git -C "$WB_WT" push -q origin worktree-HEF-1 \
    && WB_H="$(git -C "$WB_WT" rev-parse HEAD)" && git -C "$WB_W" worktree remove "$WB_WT"; } >/dev/null 2>&1 || wb_bad "ahead fixture $WB_P: plan.md could not be pushed on the item's branch"
}
wb3_by_hand() { # the folder deleted by hand (moved away): git still lists the worktree
  { git -C "$WB_W" worktree add -q "$WB_WT" worktree-HEF-1 && mv "$WB_WT" "$WB_W/../moved"; } >/dev/null 2>&1 || wb_bad "by-hand fixture $WB_P: the folder could not be moved away"
}
wb3_elsewhere() { # .claude/worktrees becomes a link to a folder outside the checkout
  rmdir "$WB_W/.claude/worktrees" 2>/dev/null
  { mkdir "$WB_W/../disk" && ln -s "$WB_W/../disk" "$WB_W/.claude/worktrees" && [ -L "$WB_W/.claude/worktrees" ]; } 2>/dev/null || wb_bad "link fixture $WB_P: .claude/worktrees could not be made a link"
}
wb3_dotlink() { # .claude itself becomes a link, and its worktrees folder is gone: the path git lists cannot be worked out from $WB_WT
  { rmdir "$WB_W/.claude/worktrees" && mv "$WB_W/.claude" "$WB_W/../dot" && ln -s "$WB_W/../dot" "$WB_W/.claude"; } 2>/dev/null || wb_bad "link fixture $WB_P: .claude could not be made a link"
}
wb3_lose() { # <how> → the folder of the item's worktree is gone: removed, or missing while git still lists it
  case "$1" in
    removed) return 0 ;;
    linked) wb3_elsewhere; wb3_by_hand ;;
    dotlink) wb3_dotlink; wb3_by_hand; rmdir "$WB_W/../dot/worktrees" || wb_bad "link fixture $WB_P: the worktrees folder could not be removed" ;;
    locked) wb3_by_hand; git -C "$WB_W" worktree lock "$WB_WT" || wb_bad "locked fixture $WB_P" ;;
    *) wb3_by_hand ;;
  esac
}
wb3_push_tree() { # <mktree lines> → a commit with that tree on the remote's dev
  local t c; t="$(printf '%s\n' "$1" | git -C "$WB_R" mktree)" && c="$(wb_g "$WB_R" commit-tree -p dev -m tree "$t")" \
    && git -C "$WB_R" update-ref refs/heads/dev "$c" || wb_bad "tree fixture $WB_P: dev could not be moved"
}
wb3_link() { printf '120000 blob %s\t%s' "$(printf %s "$2" | git -C "$WB_R" hash-object -w --stdin)" "$1"; }   # <name> <target> → a mktree line
wb3_dir() { printf '040000 tree %s\t%s' "$(printf '%s\n' "$2" | git -C "$WB_R" mktree)" "$1"; }                  # <name> <mktree lines> → a mktree line
wb3_file() { printf '100644 blob %s\tkeep' "$(git -C "$WB_R" hash-object -w --stdin </dev/null)"; }              # → a mktree line
wb3_cmd() { sed -n 's/.*(restore it: \(git [^;]*\);.*/\1/p' <<<"$WB_O"; }                # the restore command, as printed
wb3_prune() { sed -n 's/.*delete the branch after \(git [^)]*\)).*/\1/p' <<<"$WB_O"; }   # the prune command, as printed

# --- the shared judgements --------------------------------------------------------------------------------------------
WB3_SAYS="the branch worktree-HEF-1 holds work of this item that origin/dev does not have"
wb3_refused() { # <label> → exit 1 with the new sentence; no session, claim, run, attempt or folder; the branch and origin/HEAD where they were
  { [ "$WB_RC" = 1 ] && wb_said "$WB3_SAYS" && wb_said 'delete the branch' && ! wb_said 'would start from'; } || wb_bad "$1 $WB_P: exit 1 naming the branch and both remedies, and no other base — rc $WB_RC: $(wb_short)"
  [ ! -e "$wb_bin/pwd" ] || wb_bad "$1 $WB_P: claude was started"
  jq -e '.owner == null and (.runs | length) == 0 and .attempts == 0' "$WB_E" >/dev/null 2>&1 || wb_bad "$1 $WB_P: a refused launch wrote the ledger: $(jq -c '{owner, runs, attempts}' "$WB_E")"
  { [ ! -e "$WB_WT" ] && [ "$(wb_head)" = refs/remotes/origin/main ]; } || wb_bad "$1 $WB_P: a refused launch made the folder, or moved origin/HEAD to '$(wb_head)'"
  [ "$(git -C "$WB_W" rev-parse refs/heads/worktree-HEF-1)" = "$WB_H" ] || wb_bad "$1 $WB_P: the branch must stay at $WB_H"
}
wb3_fresh() { # <label> → started in a new worktree at the remote's dev
  if [ "$WB_P" != plain ]; then wb_made "$1" "$(wb_tip dev)"; return; fi
  wb_from "$1 plain" dev
  [ "$(git -C "$WB_WT" rev-parse HEAD 2>/dev/null)" = "$(wb_tip dev)" ] || wb_bad "$1 plain: the new worktree must hold the dev of the remote"
}

# --- the cases, one function each so a mutant can re-run its own ------------------------------------------------------
wb3_own() { wb_three wb3_own_; }
wb3_own_() { # SC-001 relaunch-own-work/FR-001 relaunch-own-work/FR-004: dev has an older copy of the spec folder
  local r; for r in implement plan; do
    wb3_ahead; wb_go "$r"; wb3_refused "SC-001 $r"; wb_nothing "SC-001 $r $WB_P"
  done
}
wb3_command() { wb_three wb3_command_; }
wb3_command_() { # SC-002 relaunch-own-work/FR-002: the printed command restores a removed folder, and one git still lists —
  # also when it is locked, when .claude/worktrees or .claude is a link, and when the repository's path has a space (asked
  # once: every path prints the same message)
  local c gone more="" WB_DIR; [ "$WB_P" != plain ] || more="linked spaced locked dotlink"
  for gone in removed listed $more; do
    WB_DIR=w; [ "$gone" != spaced ] || WB_DIR="w w"
    wb3_ahead; wb3_lose "$gone"
    wb_go plan; wb3_refused "SC-002 $gone"; c="$(wb3_cmd)"
    bash -c "${c:-false}" >/dev/null 2>&1 || wb_bad "SC-002 $gone $WB_P: the printed command must work: '$c'"
    wb_go plan; wb_made "SC-002 $gone" "$WB_H"
  done
}
wb3_locked() { # relaunch-own-work/FR-002: a locked entry survives a prune, so the way to the deletion unlocks it first
  local WB_P=plain p WB_DIR="w w"; wb3_ahead; wb3_lose locked; wb_go plan; wb3_refused "a locked entry"; p="$(wb3_prune)"
  bash -c "${p:-false}" >/dev/null 2>&1 || wb_bad "a locked entry: the message must name commands that work: '$p'"
  git -C "$WB_W" branch -q -D worktree-HEF-1 2>/dev/null || wb_bad "a locked entry: after the printed commands the branch can be deleted: '$p'"
}
wb3_live() { # relaunch-own-work/FR-002: the branch is checked out in another live folder: git refuses any restore, so none is printed
  local WB_P=plain; wb3_ahead; git -C "$WB_W" worktree add -q "$WB_W/../live" worktree-HEF-1 >/dev/null 2>&1 || wb_bad "live fixture"
  wb_go plan; wb3_refused "a live folder elsewhere"
  { [ -z "$(wb3_cmd)" ] && wb_said "checked out in another folder" && wb_said "worktree list" && ! wb_said 'and no worktree'; } || wb_bad "a live folder elsewhere: say so, with no command that fails: $(wb_short)"
  git -C "$WB_W" worktree remove "$WB_W/../live" >/dev/null 2>&1; wb_go plan; bash -c "$(wb3_cmd)" >/dev/null 2>&1; wb_go plan; wb_made "the live folder removed, then restored" "$WB_H"
}
wb3_planted() { # relaunch-own-work/FR-002: git's record of a worktree is a sandboxed session's to write: no text of it is printed
  local WB_P=plain k; for k in locked listed; do
    wb3_ahead; wb3_lose "$k"; printf '/PLANTED run this instead/.git\n' > "$(git -C "$WB_W" rev-parse --absolute-git-dir)/worktrees/HEF-1/gitdir"
    wb_go plan; wb3_refused "a planted record, $k"; ! wb_said PLANTED || wb_bad "a planted record, $k: its text is printed: $(wb_short)"
  done
}
wb3_squash() { wb_three wb3_squash_; }
wb3_squash_() { # SC-003 relaunch-own-work/FR-001 relaunch-own-work/FR-002: merged by squash, the folder deleted by hand; a path with a space
  local p WB_DIR="w w"; wb3_ahead; wb3_by_hand
  git -C "$WB_R" update-ref refs/heads/dev "$(wb_g "$WB_R" commit-tree -p dev -m squash "$WB_H^{tree}")"; git -C "$WB_R" update-ref -d refs/heads/worktree-HEF-1
  wb_go implement; wb3_refused SC-003; p="$(wb3_prune)"
  bash -c "${p:-false}" >/dev/null 2>&1 || wb_bad "SC-003 $WB_P: the message must name a prune command that works: '$p'"
  git -C "$WB_W" branch -q -D worktree-HEF-1 2>/dev/null || wb_bad "SC-003 $WB_P: after the printed command the branch can be deleted"
  wb_go implement; wb3_fresh SC-003
}
wb3_failed() { # relaunch-own-work/FR-001: git cannot compare the two branches — with an error line, and with no output at all
  local WB_P=plain say; for say in 'echo "fatal: bad object" >&2' :; do
    wb2_planned; git -C "$WB_R" update-ref refs/heads/dev "$WB_H"   # nothing of its own: only the failure can refuse
    # FakeGitNoCompare: `rev-list` fails; everything else is the real git
    printf '#!/bin/bash\ncase " $* " in *" rev-list "*) %s; exit 128 ;; esac\nexec "%s" "$@"\n' "$say" "$(command -v git)" > "$wb_bin/git"; chmod +x "$wb_bin/git"
    wb_go implement; rm -f "$wb_bin/git"; wb3_refused "a failed comparison [$say]"
  done
}
wb3_unrecorded() { wb_three wb3_unrecorded_; }
wb3_unrecorded_() { # SC-005 relaunch-own-work/FR-005: origin holds the work, and the entry records another branch, or none
  local h; wb3_ahead
  (cd "$WB_W" && bash "$REPO/hooks/ledger.sh" record HEF-1 --branch feature/x) >/dev/null 2>&1 || wb_bad "SC-005 fixture $WB_P: another branch could not be recorded"
  wb_go plan; wb3_fresh "SC-005 another branch recorded"
  wb_new "$WB_DEV"; h="$(wb_g "$WB_W" commit-tree -p origin/dev -m work 'origin/dev^{tree}')"; git -C "$WB_W" branch -q --no-track worktree-HEF-1 "$h"
  git -C "$WB_W" push -q origin worktree-HEF-1 2>/dev/null; wb_go implement; wb3_fresh "SC-005 no branch recorded"
}
wb3_noapp() { wb_apps wb3_noapp_; }
wb3_noapp_() { # SC-004 relaunch-own-work/FR-003 relaunch-own-work/FR-004: dev without backend/.specify, with a link that leaves
  # the repository, and with .specify, then backend itself, a link to the repository's own top, which app_check refuses too
  local k; for k in missing link top-specify top-app; do
    wb_new "$WB_DEV"
    case "$k" in
      missing) wb_push dev hi ;;
      link) wb3_push_tree "$(wb3_dir backend "$(wb3_link .specify ../../outside)")" ;;
      top-specify) wb3_push_tree "$(wb3_dir backend "$(wb3_link .specify ..)")" ;;
      # by way of another folder: git calls a plain link to "." dangling, and so refuses it by itself
      top-app) wb3_push_tree "$(wb3_dir .specify "$(wb3_file)")"$'\n'"$(wb3_dir shared "$(wb3_file)")"$'\n'"$(wb3_link backend shared/..)" ;;
    esac
    wb_go implement
    { [ "$WB_RC" = 1 ] && wb_said 'the app folder backend has no .specify/ folder inside the repository on origin/dev' && ! wb_said 'would start from'; } || wb_bad "SC-004 $k $WB_P: exit 1 naming the app folder and the branch — rc $WB_RC: $(wb_short)"
    wb_nothing "SC-004 $k $WB_P"; wb_no_branch "SC-004 $k $WB_P"
    wb3_push_tree "$(wb3_dir backend "$(wb3_dir .specify "$(wb3_file)")")"; wb_go implement; wb_made "SC-004 $k, then the folder on dev" "$(wb_tip dev)"
  done
}
wb3_inlink() { wb_apps wb3_inlink_; }
wb3_inlink_() { # SC-004 relaunch-own-work/FR-003: .specify, then the app folder itself, as a link to a folder inside the repository
  local spec; wb_new "$WB_DEV"
  wb3_push_tree "$(wb3_dir backend "$(wb3_link .specify ../shared)")"$'\n'"$(wb3_dir shared "$(wb3_file)")"
  wb_go implement; wb_made "SC-004 .specify a link inside" "$(wb_tip dev)"
  wb_new "$WB_DEV"; spec="$(wb3_dir .specify "$(wb3_file)")"
  wb3_push_tree "$(wb3_link backend real)"$'\n'"$(wb3_dir real "$spec")"
  wb_go implement; wb_made "SC-004 the app folder a link inside" "$(wb_tip dev)"
}
wb3_both() { # relaunch-own-work/FR-001 relaunch-own-work/FR-003: recorded work and no app folder on dev → restoring is the remedy
  local WB_P=app; wb3_ahead; wb_push dev hi; wb_go implement; wb3_refused "both hold"
}
wb3_existing() { wb_apps wb3_existing_; }
wb3_existing_() { # relaunch-own-work/FR-006: an existing worktree is judged by its own content, never by dev's
  local h; wb_new "$WB_DEV"; git -C "$WB_W" worktree add -q --no-track -b worktree-HEF-1 "$WB_WT" origin/main 2>/dev/null; h="$(git -C "$WB_WT" rev-parse HEAD)"
  wb_push dev hi; wb_go implement; wb_made "an existing worktree" "$h"
}
wb3_unconfigured() { # SC-006 relaunch-own-work/FR-006: no branches block → a recorded leftover launches; a missing app folder fails after the claim
  wb_three wb3_unconfigured_
  local WB_P=app; wb_new ""; wb_push main hi; wb_go implement; wb_undone "SC-006 no app folder on main" 'has no .specify/'
}
wb3_unconfigured_() {
  wb3_ahead ""; wb_go plan
  if [ "$WB_P" = plain ]; then wb_from "SC-006 plain" main; else wb_made "SC-006 the branch reused" "$WB_H"; fi
}
wb3_dry() { # relaunch-own-work/FR-006: over the same work a dry run prints its line and changes nothing
  local WB_P want; for WB_P in plain app; do
    wb3_ahead; wb_sl implement HEF-1 --dry-run; want=' -w HEF-1 '; [ "$WB_P" = plain ] || want="# cwd: $WB_WT/backend"
    { [ "$WB_RC" = 0 ] && wb_said "$want"; } || wb_bad "FR-006 $WB_P: the dry run must print '$want' — rc $WB_RC: $(wb_short)"
    wb_nothing "FR-006 dry run $WB_P"; [ "$(git -C "$WB_W" rev-parse refs/heads/worktree-HEF-1)" = "$WB_H" ] || wb_bad "FR-006 $WB_P: a dry run must leave the branch at $WB_H"
  done
}

x_fail=0
for wb_c in wb3_own wb3_command wb3_locked wb3_live wb3_planted wb3_squash wb3_failed wb3_unrecorded wb3_noapp wb3_inlink wb3_both wb3_existing wb3_unconfigured wb3_dry; do "$wb_c"; done
[ "$x_fail" -eq 0 ] && ok "a relaunch whose folder is gone refuses, before the claim, to reset the item's own branch while it has work dev lacks, and its printed remedies work; an app item whose folder dev lacks refuses there too; unrecorded leftovers, existing worktrees, dry runs and boards with no branches block are as before (relaunch-own-work/FR-001..FR-006)"

# --- the mutants (SC-007) --------------------------------------------------------------------------------------------
mut_run hooks/launch-item.sh "HEF-92 FR-001 the item's own branch reset" wb_killed launch-item.sh '/^  \[ "\$BRANCH" != "worktree-\$ID" \] /d' wb3_own
mut_run hooks/launch-item.sh "HEF-92 FR-001 work any branch of origin holds not counted" wb_killed launch-item.sh 's/ ! wt_ahead "\$ref" / ! wt_ahead --remotes=origin /' wb3_own
mut_run hooks/launch-item.sh "HEF-92 FR-004 the refusal names another base" wb_killed launch-item.sh 's/\${3:+\(: a new worktree would start from \)\$3 instead}/\1elsewhere instead/' wb3_own
mut_run hooks/launch-item.sh "HEF-92 FR-004 origin/HEAD moved before the refusal" wb_killed launch-item.sh 's/^  err="\$(LC_ALL=C/  git -C "$TOP" symbolic-ref refs\/remotes\/origin\/HEAD "$ref"; &/' wb3_own
mut_run hooks/launch-item.sh "HEF-92 FR-002 deleting the branch not offered" wb_killed launch-item.sh 's/ or, when that work is merged or not wanted, delete the branch\$p//' wb3_own
mut_run hooks/launch-item.sh "HEF-92 FR-002 a plain add for a folder git still lists" wb_killed launch-item.sh 's/ worktree add -f -f \$wt / worktree add $wt /' wb3_command
mut_run hooks/launch-item.sh "HEF-92 FR-002 one -f, which a locked entry refuses" wb_killed launch-item.sh 's/ worktree add -f -f \$wt / worktree add -f $wt /' wb3_command
mut_run hooks/launch-item.sh "HEF-92 FR-002 a restore command for a branch that is live elsewhere" wb_killed launch-item.sh 's/^  if \[ -n "\$held" \] && \[ -e "\$at" \]; then$/  if false; then/' wb3_live
mut_run hooks/launch-item.sh "HEF-92 FR-002 the path of git's record printed" wb_killed launch-item.sh 's/ worktree unlock \$wt && / worktree unlock $at \&\& /' wb3_planted
mut_run hooks/launch-item.sh "HEF-92 FR-002 the prune before the deletion not named" wb_killed launch-item.sh 's/^    p=" after git -C \$top worktree prune"$/    p=""/' wb3_squash
mut_run hooks/launch-item.sh "HEF-92 FR-002 a locked entry not unlocked first" wb_killed launch-item.sh '/^    ! grep -q .\^locked. /d' wb3_locked
mut_run hooks/launch-item.sh "HEF-92 FR-002 the restore command not quoted" wb_killed launch-item.sh 's/ wt="\$(printf %q /  wt="$(printf %s /' wb3_command
mut_run hooks/launch-item.sh "HEF-92 FR-002 the prune command not quoted" wb_killed launch-item.sh 's/^  top="\$(printf %q /  top="$(printf %s /' wb3_squash
mut_run hooks/launch-item.sh "HEF-92 FR-001 a comparison that fails read as no work" wb_killed launch-item.sh 's/^\(  own=.*\) || return 0$/\1/' wb3_failed
mut_run hooks/launch-item.sh "HEF-92 FR-005 a branch the entry does not record refused" wb_killed launch-item.sh 's/^  \[ "\$BRANCH" != "worktree-\$ID" \] || //' wb3_unrecorded
mut_run hooks/launch-item.sh "HEF-92 FR-003 the app folder not checked before the claim" wb_killed launch-item.sh '/^  wt_app_refuse$/d' wb3_noapp
mut_run hooks/launch-item.sh "HEF-92 FR-003 any answer about the app folder accepted" wb_killed launch-item.sh 's/^    case "\$at" in "tree \$root") ;; "tree "\*) continue ;; esac$/    [ -z "$at" ] || continue/' wb3_noapp
mut_run hooks/launch-item.sh "HEF-92 FR-003 a link to the repository's own top accepted" wb_killed launch-item.sh 's/^    case "\$at" in "tree \$root") ;; /    case "$at" in /' wb3_noapp
mut_run hooks/launch-item.sh "HEF-92 FR-003 the app folder itself not asked" wb_killed launch-item.sh 's/^  for folder in "\$APPDIR" "/  for folder in "/' wb3_noapp
mut_run hooks/session-launch.sh "HEF-92 FR-004 a headless launch checks after its claim" wb_killed session-launch.sh '/^wt_point_base /d; s/^mkdir -p "\$RUNDIR" .*/wt_point_base; &/' wb3_noapp
mut_run hooks/session-launch.sh "HEF-92 FR-004 --prepare checks after its claim" wb_killed session-launch.sh '/^  wt_point_base /d; s/^  # the RFC pin, recorded after the claim here too.*/  wt_point_base/' wb3_noapp
mut_run hooks/launch-item.sh "HEF-92 FR-003 a link inside the repository refused" wb_killed launch-item.sh 's/ --follow-symlinks//' wb3_inlink
mut_run hooks/launch-item.sh "HEF-92 FR-001 the app folder asked before the work" wb_killed launch-item.sh 's/^  wt_leftover_refuse$/  wt_app_refuse; wt_leftover_refuse/' wb3_both
mut_run hooks/launch-item.sh "HEF-92 FR-006 an existing worktree judged by the integration branch" wb_killed launch-item.sh 's/ && \[ ! -e "\$WT" \] && \[ ! -L "\$WT" \]; }/; }/' wb3_existing
mut_run hooks/launch-item.sh "HEF-92 FR-006 every board counts as configured" wb_killed launch-item.sh 's/^  { \[ -n "\$PR_BASE_RULE" \] &&/  { true \&\&/' wb3_unconfigured
mut_run hooks/session-launch.sh "HEF-92 FR-006 a dry run refuses" wb_killed session-launch.sh 's/^      \[ "\$DRY" = 1 \] ||/      wt_point_base; &/' wb3_dry

# its own section: a missing sentence in the texts must not keep the launcher's mutants above from running
head_ "relaunch-own-work: the texts name both refusals and what changed (HEF-92 FR-007)"
WB3_D_OWN='A recorded `worktree-<id>` branch whose folder is gone is refused too (exit 1, HEF-92) while it has a commit `origin/<branches.integration>` lacks'
WB3_D_PERSON='deleting the branch instead is a step for the person, since a session is denied `git branch -D`'
WB3_D_APP='an item with an app folder is refused before the claim when `origin/<branches.integration>` has no `.specify/` in that folder (exit 1, HEF-92)'
WB3_L_OWN='is never reset while it has a commit the integration branch lacks'
WB3_L_RESET='is reset even when it holds the spec of the item, provided `origin` holds its commits'
WB3_L_APP='has no `.specify/` on the integration branch is refused before the claim'
WB3_L_CLEAR='A worktree an earlier version left behind that way'
wb3_docs() { # relaunch-own-work/FR-007
  local w
  for w in "$WB3_D_OWN" "$WB3_D_PERSON" "$WB3_D_APP"; do grep -qF -- "$w" "${WB_D1:-$REPO/docs/hooks.md}" || wb_bad "FR-007: docs/hooks.md must say: $w"; done
  for w in "$WB3_L_OWN" "$WB3_L_RESET" "$WB3_L_APP" "$WB3_L_CLEAR"; do grep -qF -- "$w" "${WB_D3:-$REPO/CHANGELOG.md}" || wb_bad "FR-007: CHANGELOG.md must say: $w"; done
}
x_fail=0; wb3_docs
[ "$x_fail" -eq 0 ] && ok "docs/hooks.md names both refusals and whose step the deletion is; CHANGELOG.md says what changed and how to clear a worktree left behind (relaunch-own-work/FR-007)"
wb3_doc_cut() { # <variable of the copy> <file> <sentence> — wb3_docs must go red on a copy without that sentence alone
  local t="$wb_t/cut3.md"
  CUT="$3" awk '{ i = index($0, ENVIRON["CUT"]); if (i) $0 = substr($0, 1, i - 1) substr($0, i + length(ENVIRON["CUT"])); print }' "$REPO/$2" > "$t"
  cmp -s "$REPO/$2" "$t" && { mut_not_applied "the sentence is not in $2"; return; }
  [ "$(export "$1=$t"; wb_red wb3_docs)" = 1 ] || bad "wb3_docs stayed green with a sentence cut from $2 (relaunch-own-work/FR-007)"
}
mut_helper wb3_doc_cut
mut_run docs/hooks.md "HEF-92 FR-007 the refusal over the item's own work cut" wb3_doc_cut WB_D1 docs/hooks.md "$WB3_D_OWN"
mut_run docs/hooks.md "HEF-92 FR-007 whose step the deletion is cut" wb3_doc_cut WB_D1 docs/hooks.md "$WB3_D_PERSON"
mut_run docs/hooks.md "HEF-92 FR-007 the app folder refusal cut" wb3_doc_cut WB_D1 docs/hooks.md "$WB3_D_APP"
mut_run CHANGELOG.md "HEF-92 FR-007 the own-work change cut" wb3_doc_cut WB_D3 CHANGELOG.md "$WB3_L_OWN"
mut_run CHANGELOG.md "HEF-92 FR-007 the reset of an unrecorded leftover cut" wb3_doc_cut WB_D3 CHANGELOG.md "$WB3_L_RESET"
mut_run CHANGELOG.md "HEF-92 FR-007 the app folder change cut" wb3_doc_cut WB_D3 CHANGELOG.md "$WB3_L_APP"
mut_run CHANGELOG.md "HEF-92 FR-007 how to clear a worktree left behind cut" wb3_doc_cut WB_D3 CHANGELOG.md "$WB3_L_CLEAR"

rm -rf -- "${wb_t:?}"
