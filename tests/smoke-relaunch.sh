# shellcheck shell=bash
# shellcheck disable=SC2016  # sed scripts and git formats are single-quoted on purpose
# shellcheck disable=SC2154,SC2034  # wb_t, wb_bin and WB_* come from part 26 (tests/smoke-worktree-base.sh), sourced just before; its wb_fx reads WB_DIR
#
# relaunch-own-work (HEF-92) smoke checks, part 26b — a launch whose worktree folder is gone. On a board with a `branches`
# block it refuses, before the claim, to reset the item's own branch when that branch has a commit the integration branch
# lacks, and to start an app item whose app folder the integration branch does not have. Its own part because part 26 sits
# near the 500-code-line limit. Then config-lock-worktree (HEF-95): a new worktree beside a leftover .git/config.lock.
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
wb3_doc_cut() { # <variable of the copy> <file> <sentence> [case, wb3_docs when not given] — it must go red on a copy without that sentence alone
  local t="$wb_t/cut3.md"
  CUT="$3" awk '{ i = index($0, ENVIRON["CUT"]); if (i) $0 = substr($0, 1, i - 1) substr($0, i + length(ENVIRON["CUT"])); print }' "$REPO/$2" > "$t"
  cmp -s "$REPO/$2" "$t" && { mut_not_applied "the sentence is not in $2"; return; }
  [ "$(export "$1=$t"; wb_red "${4:-wb3_docs}")" = 1 ] || bad "${4:-wb3_docs} stayed green with a sentence cut from $2"
}
mut_helper wb3_doc_cut
mut_run docs/hooks.md "HEF-92 FR-007 the refusal over the item's own work cut" wb3_doc_cut WB_D1 docs/hooks.md "$WB3_D_OWN"
mut_run docs/hooks.md "HEF-92 FR-007 whose step the deletion is cut" wb3_doc_cut WB_D1 docs/hooks.md "$WB3_D_PERSON"
mut_run docs/hooks.md "HEF-92 FR-007 the app folder refusal cut" wb3_doc_cut WB_D1 docs/hooks.md "$WB3_D_APP"
mut_run CHANGELOG.md "HEF-92 FR-007 the own-work change cut" wb3_doc_cut WB_D3 CHANGELOG.md "$WB3_L_OWN"
mut_run CHANGELOG.md "HEF-92 FR-007 the reset of an unrecorded leftover cut" wb3_doc_cut WB_D3 CHANGELOG.md "$WB3_L_RESET"
mut_run CHANGELOG.md "HEF-92 FR-007 the app folder change cut" wb3_doc_cut WB_D3 CHANGELOG.md "$WB3_L_APP"
mut_run CHANGELOG.md "HEF-92 FR-007 how to clear a worktree left behind cut" wb3_doc_cut WB_D3 CHANGELOG.md "$WB3_L_CLEAR"

# --- config-lock-worktree (HEF-95): Claude Code's sandbox leaves an empty .git/config.lock behind ---------------------
head_ "config-lock-worktree: a new item worktree writes nothing to .git/config, and a failed one names the way to its reason (HEF-95 FR-001..FR-004)"
WB4_LK=refs/heads/worktree-HEF-1.lock   # beside the ref: git cannot write the item's branch
wb4_snap() { # [lock] → .git/config copied; with `lock`, the leftover empty config.lock too
  cp "$WB_W/.git/config" "$WB_W/../config.was" || wb_bad "config fixture $WB_P"
  [ -z "${1:-}" ] || : > "$WB_W/.git/config.lock" || wb_bad "lock fixture $WB_P"
}
wb4_untracked() { [ -z "$(git -C "$WB_W" config --get-regexp '^branch\.worktree-HEF-1\.' 2>/dev/null)" ] || wb_bad "$1 $WB_P: the item's branch must have no upstream"; }
wb4_same() { # <label> [lock] → .git/config as copied, the lock in place and empty (or none), no upstream
  local l="$WB_W/.git/config.lock"
  cmp -s "$WB_W/.git/config" "$WB_W/../config.was" || wb_bad "$1 $WB_P: the launch changed .git/config"
  if [ -n "${2:-}" ]; then { [ -f "$l" ] && [ ! -s "$l" ]; } || wb_bad "$1 $WB_P: config.lock must stay, empty"
  else [ ! -e "$l" ] || wb_bad "$1 $WB_P: the launch left a config.lock"; fi
  wb4_untracked "$1"
}
wb4_own_commit() { # a leftover worktree-HEF-1 with a commit of its own → WB_H
  WB_H="$(wb_g "$WB_W" commit-tree -p origin/dev -m work 'origin/dev^{tree}')" && git -C "$WB_W" branch -q --no-track worktree-HEF-1 "$WB_H" || wb_bad "leftover fixture $WB_P"
}
wb4_break() { # <cause> → `git worktree add` fails: .claude/worktrees is a file, the branch's ref is locked, or it holds no commit
  case "$1" in
    file) : > "$WB_W/.claude/worktrees" ;;
    ref) mkdir -p "$WB_W/.git/refs/heads" && : > "$WB_W/.git/$WB4_LK" ;;
    broken) mkdir -p "$WB_W/.git/refs/heads" && echo garbage > "$WB_W/.git/${WB4_LK%.lock}" ;;
  esac || wb_bad "cause fixture $1 $WB_P"
}
wb4_mend() { case "$1" in file) rm -f "$WB_W/.claude/worktrees" ;; ref) rm -f "$WB_W/.git/$WB4_LK" ;; broken) rm -f "$WB_W/.git/${WB4_LK%.lock}" ;; esac; }
wb4_cmd() { sed -n 's/.*makes the worktree: \(git .*\))$/\1/p' <<<"$WB_O"; }   # the command, as printed
wb4_quiet() { { ! wb_said 'fatal:' && ! wb_said 'error:' && ! wb_said 'warning:'; } || wb_bad "$1 $WB_P: git's own text is relayed: $(wb_short)"; }   # the launch ran under LC_ALL=C
wb4_printed() { # <label> <cause> <sha> → the printed command fails with git's reason, then makes the worktree at <sha>
  local c o; c="$(wb4_cmd)"
  case " $c " in "  "|*" -B "*|*" -f "*|*" -D "*) wb_bad "$1 $WB_P: a command with no -B, -f or deletion must be printed — got '$c': $(wb_short)"; return ;; esac
  if o="$(LC_ALL=C bash -c "$c" 2>&1)" || ! grep -q '^fatal: ' <<<"$o"; then wb_bad "$1 $WB_P: the printed command must fail with git's reason: '$c' → $o"; fi
  wb4_mend "$2"
  bash -c "$c" >/dev/null 2>&1 || wb_bad "$1 $WB_P: once the cause is gone the printed command must work: '$c'"
  { [ "$(git -C "$WB_WT" rev-parse HEAD 2>/dev/null)" = "$3" ] && [ "$(git -C "$WB_WT" branch --show-current 2>/dev/null)" = worktree-HEF-1 ]; } || wb_bad "$1 $WB_P: the printed command must make the worktree on worktree-HEF-1 at $3"
  wb4_same "$1, as printed" lock
}
wb4_decoys() { # <branch>: a local branch named origin/<branch>, and a HEAD that is not its tip: a start given short, or left out, is another commit
  { wb_g "$WB_W" commit -q --allow-empty -m ahead && git -C "$WB_W" update-ref "refs/heads/origin/$1" "$(wb_g "$WB_W" commit-tree -m decoy 'HEAD^{tree}')"; } || wb_bad "decoy fixture $WB_P"
}

wb4_locked() { wb_two wb4_locked_; }
wb4_locked_() { # SC-001 SC-002 config-lock-worktree/FR-001 config-lock-worktree/FR-002: beside the lock, on both boards; then without it
  local b t; for b in "$WB_DEV" ""; do
    t=main; [ -z "$b" ] || t=dev
    wb_new "$b"; wb4_snap lock; wb_go implement; wb_made "SC-001 [$t]" "$(wb_tip "$t")"; wb4_same "SC-002 [$t]" lock
  done
  wb_new "$WB_DEV"; wb4_snap; wb_go implement; wb_made "SC-002 no lock" "$(wb_tip dev)"; wb4_same "SC-002 no lock"
}
wb4_config() { wb_two wb4_config_; }
wb4_config_() { # SC-002 config-lock-worktree/FR-002: git told to record an upstream always, also for a branch cut from HEAD
  wb_new ""; wb_g "$WB_W" commit -q --allow-empty -m local; git -C "$WB_W" remote set-head origin -d; git -C "$WB_W" update-ref -d refs/remotes/origin/main
  git -C "$WB_W" config branch.autoSetupMerge always; wb_offline; wb4_snap lock; wb_go implement
  wb_made "SC-002 from HEAD" "$(git -C "$WB_W" rev-parse HEAD)"; wb4_same "SC-002 from HEAD" lock
  wb_new "$WB_DEV"; git -C "$WB_W" config branch.autoSetupMerge always; wb4_snap lock; wb_go implement
  wb_made "SC-002 always" "$(wb_tip dev)"; wb4_same "SC-002 always" lock
}
wb4_relative() { wb_two wb4_relative_; }
wb4_relative_() { # SC-002 config-lock-worktree/FR-001 config-lock-worktree/FR-002: git told to link worktrees by relative paths, which it records
  # in .git/config too (git 2.48 on): each of the three calls, the last on a leftover branch
  local b t; for b in "$WB_DEV" "" leftover; do
    t=main; [ "$b" != "$WB_DEV" ] || t=dev
    wb_new "${b#leftover}"; [ "$b" != leftover ] || git -C "$WB_W" branch -q --no-track worktree-HEF-1 origin/main
    git -C "$WB_W" config worktree.useRelativePaths true; wb4_snap lock; wb_go implement
    wb_made "SC-002 relative paths [${b:-no block}]" "$(wb_tip "$t")"; wb4_same "SC-002 relative paths [${b:-no block}]" lock
  done
}
wb4_by_hand() { git -C "$WB_W" worktree add -q --no-track -b worktree-HEF-1 "$WB_WT" "$1" 2>/dev/null || wb_bad "by-hand fixture: no worktree from $1"; }   # as `claude -w` makes it: no upstream
wb4_items() { local f; for f in item1 item2; do { echo x > "$WB_WT/$f" && wb_g "$WB_WT" add "$f" && wb_g "$WB_WT" commit -q -m "$f"; } || wb_bad "$1: the item's $f could not be committed"; done; }
wb4_helper() { (cd "$WB_WT" && bash "${WB_MD:-$REPO/hooks}/speckit-helper.sh" "$1" 2>&1); }
wb4_files() { # <label> <a file that is not the item's> → two item files in two commits; pr-files lists both and not the other
  local o; wb4_items "$1"; o="$(wb4_helper pr-files)"
  { grep -q '[[:space:]]item1$' <<<"$o" && grep -q '[[:space:]]item2$' <<<"$o" && ! grep -q "[[:space:]]$2\$" <<<"$o"; } || wb_bad "$1: pr-files must list item1 and item2, not $2 — got: $(tr '\n' '|' <<<"$o")"
}
wb4_base() { # SC-003 config-lock-worktree/FR-003: no branches block, a branch with no upstream
  local WB_P=prepare how; for how in launcher hand master; do   # the local main (then master) is behind: f was merged since
    wb_new ""; wb_push main f
    if [ "$how" = launcher ]; then wb_go implement; wb_made "SC-003 launcher" "$(wb_tip main)"
    else git -C "$WB_W" fetch -q origin 2>/dev/null; wb4_by_hand origin/main; fi
    if [ "$how" = master ]; then
      { git -C "$WB_W" remote set-head origin -d; git -C "$WB_W" branch -m main master && git -C "$WB_W" update-ref refs/remotes/origin/master origin/main \
        && git -C "$WB_W" update-ref -d refs/remotes/origin/main; } >/dev/null 2>&1 || wb_bad "SC-003 fixture: main could not become master"
    fi
    wb4_files "SC-003 $how" f
  done
  # the local main is ahead of origin/main, and the branch was cut from it
  wb_new ""; { echo x > "$WB_W/lead" && wb_g "$WB_W" add lead && wb_g "$WB_W" commit -q -m lead; } || wb_bad "SC-003 fixture: no local commit"
  wb4_by_hand main; wb4_files "SC-003 main ahead" lead
  # a local branch named origin/main, at the item's own tip
  wb_new ""; wb4_by_hand refs/remotes/origin/main; wb4_files "SC-003 before the decoy" none; git -C "$WB_W" update-ref refs/heads/origin/main worktree-HEF-1
  how="$(wb4_helper pr-files)"; { grep -q 'item1$' <<<"$how" && grep -q 'item2$' <<<"$how"; } || wb_bad "SC-003: a local branch named origin/main must not hide the item's files — got: $(tr '\n' '|' <<<"$how")"
}
wb4_named() { # config-lock-worktree/FR-003: a board with a branches block, a local branch called origin/dev and a tag called dev at the item's tip
  local WB_P=prepare o; wb_new "$WB_DEV"; wb4_by_hand refs/remotes/origin/dev; wb4_files "SC-003 dev" none
  git -C "$WB_W" update-ref refs/heads/origin/dev worktree-HEF-1; git -C "$WB_W" update-ref refs/tags/dev worktree-HEF-1; o="$(wb4_helper pr-files)"
  { grep -q 'item1$' <<<"$o" && grep -q 'item2$' <<<"$o"; } || wb_bad "SC-003: a local branch origin/dev or a tag dev must not hide the item's files — got: $(tr '\n' '|' <<<"$o")"
}
wb4_pull() { # config-lock-worktree/FR-005: the command pr-watch prints names the branch, and stays one command whatever the branch is called
  local WB_P=prepare b='fix/a;touch${IFS}PWNED' h o; wb_new ""; h="$(wb_g "$WB_W" commit-tree -m ahead 'HEAD^{tree}')"
  git -C "$WB_W" update-ref "refs/heads/$b" HEAD && git -C "$WB_W" symbolic-ref HEAD "refs/heads/$b" || wb_bad "FR-005 fixture: no branch '$b'"
  # FakeGh: the one PR, whose head is a commit this checkout has not
  jq -n --arg b "$b" --arg h "$h" '{number: 7, state: "OPEN", url: "https://github.com/acme/app/pull/7", headRefName: $b, baseRefName: "main", headRefOid: $h, isDraft: false, mergeStateStatus: "CLEAN", mergeable: "MERGEABLE"}' > "$WB_W/../pr.json"
  printf '#!/bin/sh\ncat "%s"\n' "$WB_W/../pr.json" > "$WB_W/../gh"; chmod +x "$WB_W/../gh"
  o="$(cd "$WB_W" && HEFESTO_GH_BIN="$WB_W/../gh" bash "${WB_MD:-$REPO/hooks}/pr-watch.sh" resolve 7 --local 2>&1)"
  o="${o##* — }"; (cd "$WB_W" && git() { printf '%s\n' "$#" "$@"; } && eval "$o") > "$WB_W/../ran" 2>&1
  [ "$(cat "$WB_W/../ran")" = "$(printf '%s\n' 4 pull --ff-only origin "$b")" ] && [ ! -e "$WB_W/PWNED" ] || wb_bad "FR-005: 'git pull --ff-only origin <branch>' as one command — printed: $o"
}
wb4_unrelated() { # config-lock-worktree/FR-003: a main with no merge base (a shallow clone) keeps the answer of before, never HEAD~1 in silence
  local WB_P=prepare o; wb_new ""; wb4_by_hand "$(wb_g "$WB_W" commit-tree -m root 'main^{tree}')"; wb4_items "no merge base"; o="$(wb4_helper pr-commits)"
  { grep -q ' item1$' <<<"$o" && grep -q ' item2$' <<<"$o"; } || wb_bad "no merge base with main: pr-commits must list the whole branch, not its last commit — got: $(tr '\n' '|' <<<"$o")"
  git -C "$WB_W" update-ref -d refs/heads/main; o="$(wb4_helper pr-commits)"   # and with origin's main only
  { grep -q ' item1$' <<<"$o" && grep -q ' item2$' <<<"$o"; } || wb_bad "no merge base with origin/main: pr-commits must list the whole branch — got: $(tr '\n' '|' <<<"$o")"
}
wb4_reason() { wb_two wb4_reason_; }
wb4_reason_() { # SC-004 config-lock-worktree/FR-004: the branch made and no folder (file), then no branch either (ref, broken); a path with a space
  local t cause WB_DIR; for t in dev main; do for cause in file ref broken; do for WB_DIR in w "w w"; do
    [ "$WB_DIR" = w ] || [ "$t" = dev ] || continue   # the space asked once per form of the command
    [ "$cause" != broken ] || [ "$t" = main ] || continue   # on a configured board the check before the claim warns about the ref itself
    if [ "$t" = dev ]; then wb_new "$WB_DEV"; else wb_new ""; fi
    # the lock and relative links too: what is printed must do as the launcher does (verify round 2)
    wb4_decoys "$t"; git -C "$WB_W" config worktree.useRelativePaths true; wb4_snap lock; wb4_break "$cause"; LC_ALL=C wb_go implement
    wb_undone "SC-004 $t $cause $WB_P" "cannot create the worktree $WB_WT from origin/$t"; wb4_quiet "SC-004 $t $cause"
    wb4_printed "SC-004 $t $cause [$WB_DIR]" "$cause" "$(wb_tip "$t")"
  done; done; done
}
wb4_reused() { wb_two wb4_reused_; }
wb4_reused_() { # SC-004 config-lock-worktree/FR-004: no branches block, the call that checks out a leftover branch where it is
  wb_new ""; wb4_own_commit; git -C "$WB_W" config worktree.useRelativePaths true; wb4_snap lock; wb4_break file; LC_ALL=C wb_go implement
  wb_undone "SC-004 reused $WB_P" "cannot add the worktree $WB_WT on worktree-HEF-1"; wb4_quiet "SC-004 reused"; wb4_printed "SC-004 reused" file "$WB_H"
}
wb4_hook() { wb_two wb4_hook_; }
wb4_hook_() { # config-lock-worktree/FR-004: a post-checkout hook that fails would fail the add with the worktree made, a cause no
  # printed command could show; the launcher runs none, so the worktree is simply made
  local h; wb_new "$WB_DEV"; h="$WB_W/.git/hooks/post-checkout"; mkdir -p "${h%/*}"; printf '#!/bin/sh\nexit 1\n' > "$h"; chmod +x "$h"
  wb_go implement; wb_made "a failing post-checkout hook" "$(wb_tip dev)"
}
wb4_unmoved() { wb_two wb4_unmoved_; }
wb4_unmoved_() { # SC-004 config-lock-worktree/FR-004: a leftover git could not move to dev: no command that would check out the old commit
  local why was; for why in ref live gone; do
    wb_new "$WB_DEV"; git -C "$WB_W" branch -q --no-track worktree-HEF-1 origin/main; was="$(git -C "$WB_W" rev-parse worktree-HEF-1)"
    case "$why" in
      ref) wb4_break ref ;;
      live) git -C "$WB_W" worktree add -q "$WB_W/../live" worktree-HEF-1 2>/dev/null || wb_bad "SC-004 live fixture $WB_P" ;;
      gone) wb3_by_hand ;;
    esac
    LC_ALL=C wb_go implement; wb_undone "SC-004 unmoved $why $WB_P" "cannot create the worktree $WB_WT from origin/dev"; wb4_quiet "SC-004 unmoved $why"
    { wb_said 'worktree list' && wb_said 'worktree prune' && wb_said 'worktree-HEF-1.lock' && ! wb_said 'worktree add'; } || wb_bad "SC-004 unmoved $why $WB_P: name the three ways out and no worktree add: $(wb_short)"
    [ "$(git -C "$WB_W" rev-parse refs/heads/worktree-HEF-1)" = "$was" ] || wb_bad "SC-004 unmoved $why $WB_P: the branch must stay at $was"
    case "$why" in ref) wb4_mend ref ;; live) git -C "$WB_W" worktree remove "$WB_W/../live" ;; gone) git -C "$WB_W" worktree prune ;; esac
    wb_go implement; wb_made "SC-004 unmoved $why, cleared" "$(wb_tip dev)"
  done
}

x_fail=0
for wb_c in wb4_locked wb4_config wb4_relative wb4_base wb4_named wb4_pull wb4_unrelated wb4_reason wb4_reused wb4_hook wb4_unmoved; do "$wb_c"; done
[ "$x_fail" -eq 0 ] && ok "beside an empty .git/config.lock an app item and --prepare get their worktree from the integration branch, .git/config and the lock untouched, no upstream; pr-files without one leaves out what main gained since; a failed git worktree add names a command that shows why, or what holds a leftover branch (config-lock-worktree/FR-001..FR-004)"

# --- the mutants (SC-005) --------------------------------------------------------------------------------------------
mut_run hooks/launch-item.sh "HEF-95 FR-001 -B records an upstream" wb_killed launch-item.sh 's/ worktree add -q --no-track -B / worktree add -q -B /' wb4_locked
mut_run hooks/launch-item.sh "HEF-95 FR-001 -B links by relative paths" wb_killed launch-item.sh 's/ -c worktree.useRelativePaths=false\( worktree add -q --no-track -B \)/\1/' wb4_relative
mut_run hooks/launch-item.sh "HEF-95 FR-001 -b links by relative paths" wb_killed launch-item.sh 's/ -c worktree.useRelativePaths=false\( worktree add -q --no-track -b \)/\1/' wb4_relative
mut_run hooks/launch-item.sh "HEF-95 FR-001 a leftover linked by relative paths" wb_killed launch-item.sh 's/ -c worktree.useRelativePaths=false\( worktree add -q "\$WT" \)/\1/' wb4_relative
mut_run hooks/launch-item.sh "HEF-95 FR-002 -b records an upstream" wb_killed launch-item.sh 's/ worktree add -q --no-track -b / worktree add -q -b /' wb4_config
mut_run hooks/launch-item.sh "HEF-95 FR-004 the command not printed" wb_killed launch-item.sh 's/^  why="this command shows why.*/  why="git refused"/' wb4_reason
mut_run hooks/launch-item.sh "HEF-95 FR-004 the command always makes the branch" wb_killed launch-item.sh 's/^    || add=(/    ; add=(/' wb4_reason
mut_run hooks/launch-item.sh "HEF-95 FR-004 the command never makes the branch" wb_killed launch-item.sh 's/^    || add=(.*/    || :/' wb4_reason
mut_run hooks/launch-item.sh "HEF-95 FR-004 the command not quoted" wb_killed launch-item.sh "s/printf ' %q' \"\\\${add/printf ' %s' \"\${add/" wb4_reason
mut_run hooks/launch-item.sh "HEF-95 FR-004 the printed command records an upstream" wb_killed launch-item.sh 's/^\(    || add=(.*\) --no-track /\1 /' wb4_reason
mut_run hooks/launch-item.sh "HEF-95 FR-004 the printed command links by relative paths" wb_killed launch-item.sh 's/^\(    || add=(git -C "\$TOP"\) -c worktree.useRelativePaths=false /\1 /' wb4_reason
mut_run hooks/launch-item.sh "HEF-95 FR-004 the plain printed command links by relative paths" wb_killed launch-item.sh 's/^\(  local at why add; add=(git -C "\$TOP"\) -c worktree.useRelativePaths=false /\1 /' wb4_reused
mut_run hooks/launch-item.sh "HEF-95 FR-004 the start left out of the refusal" wb_killed launch-item.sh 's/\(wt_add_refuse .*from \$BASE"\) "\$start"$/\1/' wb4_reason
mut_run hooks/launch-item.sh "HEF-95 FR-004 the start refused by its short name" wb_killed launch-item.sh 's/\(wt_add_refuse .*from \$BASE"\) "refs\/remotes\/\$BASE"$/\1 "$BASE"/' wb4_reason
mut_run hooks/launch-item.sh "HEF-95 FR-001 a worktree cut from the short name" wb_killed launch-item.sh 's/start="refs\/remotes\/\$BASE"/start="$BASE"/' wb4_reason
mut_run hooks/launch-item.sh "HEF-95 FR-004 git's text relayed by -B" wb_killed launch-item.sh 's/^\(.* -q --no-track -B .*\) >\/dev\/null 2>&1 /\1 /' wb4_reason
mut_run hooks/launch-item.sh "HEF-95 FR-004 git's text relayed by -b" wb_killed launch-item.sh 's/^\(.* -q --no-track -b .*\) >\/dev\/null 2>&1 /\1 /' wb4_reason
mut_run hooks/launch-item.sh "HEF-95 FR-004 a reused branch's refusal names no command" wb_killed launch-item.sh 's/wt_add_refuse "\$1" "cannot add /"$1" "cannot add /' wb4_reused
mut_run hooks/launch-item.sh "HEF-95 FR-004 git's text relayed for a reused branch" wb_killed launch-item.sh 's/^\(.* worktree add -q "\$WT" "worktree-\$ID"\) >\/dev\/null 2>&1 /\1 /' wb4_reused
mut_run hooks/launch-item.sh "HEF-95 FR-004 an unmoved leftover gets the plain command" wb_killed launch-item.sh 's/^  if \[ -n "\$at" \] && .*/  if false; then/' wb4_unmoved
mut_run hooks/launch-item.sh "HEF-95 FR-004 git's warning about a broken ref relayed" wb_killed launch-item.sh '/^wt_add_refuse() {/,/^}/s/ 2>\/dev\/null//g' wb4_reason
mut_run hooks/session-launch.sh "HEF-95 FR-004 the repository's hooks run on the add" wb_killed session-launch.sh 's/^\(for kv in .*\) core.hooksPath=\/dev\/null /\1 /' wb4_hook
mut_run hooks/speckit-helper.sh "HEF-95 FR-003 origin's integration branch by its short name" wb_killed speckit-helper.sh 's/newest_merge_base "refs\/remotes\/origin\/\$i"/newest_merge_base "origin\/$i"/' wb4_named
mut_run hooks/speckit-helper.sh "HEF-95 FR-003 the integration branch by its short name" wb_killed speckit-helper.sh 's/"refs\/heads\/\$i"   #/"$i"   #/' wb4_named
mut_run hooks/pr-watch.sh "HEF-95 FR-005 the pull names no branch" wb_killed pr-watch.sh 's/ --ff-only origin \$(printf .* "\$head")"/ --ff-only"/' wb4_pull
mut_run hooks/pr-watch.sh "HEF-95 FR-005 the branch not quoted" wb_killed pr-watch.sh "s/ --ff-only origin \$(printf '%q' \"\$head\")/ --ff-only origin \$head/" wb4_pull
mut_run hooks/speckit-helper.sh "HEF-95 FR-003 a main with no merge base passed over" wb_killed speckit-helper.sh '/^    for ib in "refs\/heads\/\$b" /d' wb4_unrelated
mut_run hooks/speckit-helper.sh "HEF-95 FR-003 origin's main with no merge base passed over" wb_killed speckit-helper.sh 's/for ib in "refs\/heads\/\$b" "refs\/remotes\/origin\/\$b"/for ib in "refs\/heads\/$b"/' wb4_unrelated
mut_run hooks/speckit-helper.sh "HEF-95 FR-003 origin's branch by its short name" wb_killed speckit-helper.sh 's/newest_merge_base "refs\/remotes\/origin\/\$b"/newest_merge_base "origin\/$b"/' wb4_base
mut_run hooks/speckit-helper.sh "HEF-95 FR-003 only the local branch asked" wb_killed speckit-helper.sh 's/newest_merge_base "refs\/remotes\/origin\/\$b" /newest_merge_base /' wb4_base
mut_run hooks/speckit-helper.sh "HEF-95 FR-003 only origin's branch asked" wb_killed speckit-helper.sh 's/\(newest_merge_base "refs\/remotes\/origin\/\$b"\) "refs\/heads\/\$b"/\1/' wb4_base
mut_run hooks/speckit-helper.sh "HEF-95 FR-003 master left out" wb_killed speckit-helper.sh 's/^  for b in main master; do$/  for b in main; do/' wb4_base

# its own section: a missing sentence must not keep the mutants above from running
head_ "config-lock-worktree: the changelog names the missing upstream, the board item holds the measurement (HEF-95 FR-005 FR-006)"
WB4_L_FIX='A leftover `.git/config.lock` no longer stops a new item worktree (HEF-95'
WB4_L_PULL='has no upstream, so a bare `git pull` there names no branch: use `git pull origin <branch>`'
wb4_docs() { # config-lock-worktree/FR-005
  local w; for w in "$WB4_L_FIX" "$WB4_L_PULL"; do grep -qF -- "$w" "${WB_D3:-$REPO/CHANGELOG.md}" || wb_bad "FR-005: CHANGELOG.md must say: $w"; done
}
WB4_M_RESULT='`claude -w` made the worktree with and without the lock, on both boards, left `.git/config` unchanged and set no upstream'
WB4_M_VERSION='Claude Code 2.1.358'
wb4_measured() { # SC-007 config-lock-worktree/FR-006: in the HEF-95 item, whichever column of the board it sits in; runs no claude
  local s w; s="$(awk 'FNR == 1 { on = 0 } /^## / { on = /HEF-95([^0-9]|$)/ } on' "${WB_D4:-$REPO/tasks}"/*.md)"
  for w in "$WB4_M_RESULT" "$WB4_M_VERSION"; do grep -qF -- "$w" <<<"$s" || wb_bad "FR-006: the HEF-95 item under tasks/ must say: $w"; done
}
x_fail=0; wb4_docs; wb4_measured
[ "$x_fail" -eq 0 ] && ok "CHANGELOG.md says what is fixed and that git pull needs a branch there; the HEF-95 item holds what claude -w does beside the lock (config-lock-worktree/FR-005, FR-006)"
wb4_task_cut() { # <sentence> — wb4_measured must go red on a copy of tasks/ without it
  local t="$wb_t/tasks4" f; mkdir -p "$t"
  for f in "$REPO"/tasks/*.md; do
    CUT="$1" awk '{ while (i = index($0, ENVIRON["CUT"])) $0 = substr($0, 1, i - 1) substr($0, i + length(ENVIRON["CUT"])); print }' "$f" > "$t/${f##*/}"
  done
  ! grep -qF -- "$1" "$REPO"/tasks/*.md && { mut_not_applied "the sentence is not under tasks/"; return; }
  [ "$(export WB_D4="$t"; wb_red wb4_measured)" = 1 ] || bad "wb4_measured stayed green with a sentence cut from tasks/ (config-lock-worktree/FR-006)"
}
mut_helper wb4_task_cut
mut_run CHANGELOG.md "HEF-95 FR-005 the fix cut" wb3_doc_cut WB_D3 CHANGELOG.md "$WB4_L_FIX" wb4_docs
mut_run CHANGELOG.md "HEF-95 FR-005 the missing upstream cut" wb3_doc_cut WB_D3 CHANGELOG.md "$WB4_L_PULL" wb4_docs
mut_run tests/smoke-relaunch.sh "HEF-95 FR-006 the measured result cut" wb4_task_cut "$WB4_M_RESULT"
mut_run tests/smoke-relaunch.sh "HEF-95 FR-006 the version measured cut" wb4_task_cut "$WB4_M_VERSION"

rm -rf -- "${wb_t:?}"
