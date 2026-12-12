# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs are single-quoted on purpose
#
# merge-check-worktree (HEF-67) smoke checks, part 13wl — the lane merge and the train: {repo_path} is bound at request
# to a worktree at the pinned head, `take` creates it, `heads` re-verifies it, done/stop/merge_stop remove it, and the
# sweep removes only what no open action and no live auto-merge owns. Criteria SC-004, SC-005, SC-007, SC-010, SC-012,
# SC-014, SC-015, SC-017, SC-019. The fixture (ckw_*) and the mutant list are in tests/smoke-checkwt-auto.sh.
#
# SOURCED by tests/smoke.sh after smoke-checkwt-auto.sh, never run on its own.

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] || ! declare -F ok bad head_ sld ckw_fixture >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-checkwt-lane.sh: source it from tests/smoke.sh after smoke-checkwt-auto.sh (needs ckw_fixture)"
  else echo "tests/smoke-checkwt-lane.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

ckw_ok() { local l="$1" o; shift; o="$(ckw_lg "$@" 2>&1 </dev/null)" || { bad "$l must pass — got: $(head -c 400 <<<"$o")"; x_fail=1; }; }
ckw_no() { # ckw_no <label> <text the refusal must name> <repo> <ledger args…>
  local l="$1" need="$2" o; shift 2
  o="$(ckw_lg "$@" 2>&1 </dev/null)" && { bad "$l must be refused"; x_fail=1; return; }
  grep -qF -- "$need" <<<"$o" || { bad "$l: the refusal must name '$need' — got: $(head -c 400 <<<"$o")"; x_fail=1; }
}
ckw_check() { (cd / && bash "$REPO/hooks/changelog-check.sh" -C "$1" placement --base "$2" >/dev/null 2>&1); echo $?; }   # <tree> <base ref> → exit code
ckw_merge_ready() { # ckw_merge_ready <repo> <id> <PR n> <branch> <sha> — entry + PR + request + approve + take (lane merge)
  ckw_entry "$1" "$2" "$3" "$4" "$5" lane; ckw_pr "$3" "$1" "$4" "$5"
  ckw_ok "request $2 --merge" "$1" request "$2" --to repo-deployer --merge
  ckw_approve "$1" "$2-A1" >/dev/null 2>&1 || { bad "approve $2-A1 must pass"; x_fail=1; }
  ckw_ok "take $2-A1" "$1" action take "$2-A1"
}
ckw_at_head() { [ -d "$1" ] && [ "$(git -C "$1" rev-parse HEAD 2>/dev/null)" = "$2" ]; }   # <path> <sha>

# --- SC-004, SC-005, SC-007, SC-015: the lane merge ----------------------------------------------------------------------
head_ "merge-check-worktree: a lane merge binds {repo_path} to the worktree; take makes it, every end removes it (HEF-67 SC-004 SC-005 SC-007 SC-015)"
x_fail=0; ckw_fixture; ckw_lt="$CKW_T"; ckw_ld="$(sld "$CKW_T/app")"; ckw_rf="$CKW_T/reason.md"; printf 'stopped\n' > "$ckw_rf"
ckw_cfg app lane '["changelog-check.sh -C {repo_path} placement --base origin/{base}"]'
# merge-check-worktree/FR-001 merge-check-worktree/FR-006 — US1 on the lane: the drafted check names the worktree; take
# makes it at the pinned head; the granted command refuses the reworded release; action stop removes it
ckw_s1="$(ckw_sha app reword)"; ckw_w1="$(ckw_wt app "$ckw_s1")"
ckw_entry app HEF-1 21 reword "$ckw_s1" lane; ckw_pr 21 app reword "$ckw_s1"
ckw_ok "request HEF-1 --merge" app request HEF-1 --to repo-deployer --merge
jq -e --arg c "changelog-check.sh -C $ckw_w1 placement --base origin/dev" '.scope.commands[0] == {cmd: $c, after_step: 1}' "$ckw_ld/actions/HEF-1-A1.json" >/dev/null 2>&1 \
  || { bad "SC-004: request --merge must bind {repo_path} to the worktree path $ckw_w1 — got: $(jq -c .scope.commands "$ckw_ld/actions/HEF-1-A1.json" 2>&1 | head -c 400)"; x_fail=1; }
[ ! -e "$ckw_w1" ] || { bad "SC-004: request must not create the worktree (take does)"; x_fail=1; }
ckw_approve app HEF-1-A1 >/dev/null 2>&1 || { bad "approve HEF-1-A1 must pass"; x_fail=1; }
ckw_ok "take HEF-1-A1" app action take HEF-1-A1
{ ckw_at_head "$ckw_w1" "$ckw_s1" && ckw_listed app "$ckw_w1"; } || { bad "SC-004: take must create the worktree at the pinned head $ckw_s1 (merge-check-worktree/FR-003)"; x_fail=1; }
[ "$(ckw_check "$ckw_w1" origin/dev)" = 1 ] || { bad "SC-004: the granted check in the worktree must refuse a reworded [1.0.0] (US1)"; x_fail=1; }
ckw_ok "action stop HEF-1-A1" app action stop HEF-1-A1 --step 2 --reason-file "$ckw_rf"; ckw_gone "SC-005 action stop" app "$ckw_w1"
# US2 on the lane, then a moved head at heads stops it (merge_stop) and removes the tree
ckw_s2="$(ckw_sha app adds)"; ckw_w2="$(ckw_wt app "$ckw_s2")"; ckw_merge_ready app HEF-2 22 adds "$ckw_s2"
[ "$(ckw_check "$ckw_w2" origin/dev)" = 0 ] || { bad "SC-004: the granted check in the worktree must pass an [Unreleased]-only PR (US2)"; x_fail=1; }
ckw_ok "heads HEF-2-A1" app action heads HEF-2-A1
ckw_pr 22 app adds "$(ckw_sha app nochg)"; ckw_no "heads after the head moved" "head differs" app action heads HEF-2-A1
ckw_act app HEF-2-A1 '.status == "stopped"' || { bad "SC-005: a moved head must stop the merge action"; x_fail=1; }
ckw_gone "SC-005 head moved" app "$ckw_w2"
# the state step stops the action (merge_stop): the tree goes with it
ckw_s3="$(ckw_sha app nochg)"; ckw_w3="$(ckw_wt app "$ckw_s3")"; ckw_merge_ready app HEF-3 23 nochg "$ckw_s3"
ckw_pr 23 app nochg "$ckw_s3" dev CLEAN CLOSED; printf 'mergeable\n' > "$CKW_T/ev.md"
ckw_no "step 1 on a closed PR" "not mergeable" app action step HEF-3-A1 1 --evidence-file "$CKW_T/ev.md"
ckw_act app HEF-3-A1 '.status == "stopped"' || { bad "SC-005: a non-mergeable state must stop the merge action"; x_fail=1; }
ckw_gone "SC-005 state-step stop" app "$ckw_w3"
# merge-check-worktree/FR-007 — the sweep at the next creation: stale trees go, owned ones and a person's worktree stay
ckw_root="$CKW_T/app/.git/hefesto-checks"; ckw_dead="$( (exit 0) & echo $! )"
ckw_s4="$(ckw_sha app stg)"; ckw_snc="$(ckw_sha app nocl)"
ckw_entry app HEF-4 24 adds "$ckw_s2" lane; ckw_pr 24 app adds "$ckw_s2"
ckw_ok "request HEF-4 --merge" app request HEF-4 --to repo-deployer --merge
ckw_approve app HEF-4-A1 >/dev/null 2>&1 || { bad "approve HEF-4-A1 must pass"; x_fail=1; }
for ckw_p in "$ckw_snc:$ckw_snc" "$ckw_s4:$ckw_s4" "$ckw_s3:$ckw_s3" "$ckw_s1:$ckw_s1" "auto-$ckw_s1-$ckw_dead:$ckw_s1" "auto-$ckw_s1-$$:$ckw_s1"; do
  git -C "$CKW_T/app" worktree add -q --detach "$ckw_root/${ckw_p%%:*}" "${ckw_p#*:}" 2>/dev/null || { bad "the sweep fixture: worktree ${ckw_p%%:*}"; x_fail=1; }
done
git -C "$CKW_T/app" worktree add -q "$CKW_T/mine" -b mine dev 2>/dev/null || { bad "the sweep fixture: a person's own worktree"; x_fail=1; }
jq -n --arg s "$ckw_s4" '{aid: "HEF-9-A1", entry: "HEF-9", status: "approved", scope: {kind: "merge", heads: {"acme/app#99": $s}}}' > "$ckw_ld/actions/HEF-9-A1.json"
jq -n --arg s "$ckw_s3" '{aid: "HEF-9-A2", entry: "HEF-9", status: "taken", scope: {kind: "merge", heads: {"acme/app#98": $s}}}' > "$ckw_ld/actions/HEF-9-A2.json"
ckw_ok "take HEF-4-A1 (the sweep runs)" app action take HEF-4-A1
rm -f "$ckw_ld/actions/HEF-9-A1.json" "$ckw_ld/actions/HEF-9-A2.json"
ckw_gone "SC-007 a stale tree no action owns" app "$ckw_root/$ckw_snc"
ckw_gone "SC-015 a tree whose action is stopped" app "$ckw_root/$ckw_s1"
ckw_gone "SC-015 an auto tree whose pid is dead" app "$ckw_root/auto-$ckw_s1-$ckw_dead"
ckw_at_head "$ckw_root/$ckw_s4" "$ckw_s4" || { bad "SC-015: the sweep must keep the tree of an approved action (merge-check-worktree/FR-007)"; x_fail=1; }
ckw_at_head "$ckw_root/$ckw_s3" "$ckw_s3" || { bad "SC-015: the sweep must keep the tree of a taken action (merge-check-worktree/FR-007)"; x_fail=1; }
ckw_at_head "$ckw_root/auto-$ckw_s1-$$" "$ckw_s1" || { bad "SC-015: the sweep must keep an auto tree whose pid is alive"; x_fail=1; }
{ [ -d "$CKW_T/mine" ] && ckw_listed app "$CKW_T/mine"; } || { bad "SC-007: a worktree hefesto did not create must survive the sweep"; x_fail=1; }
ckw_w4="$ckw_w2"; ckw_at_head "$ckw_w4" "$ckw_s2" || { bad "SC-004: take HEF-4-A1 must create its own worktree"; x_fail=1; }
# action done (the PR merged upstream) removes the tree
ckw_u="$CKW_T/up-app"; git clone -q "$CKW_T/app.git" "$ckw_u" 2>/dev/null; git -C "$ckw_u" checkout -q -B dev origin/dev \
  && ckw_g "$ckw_u" merge -q --no-ff -m "Merge pull request #24" origin/adds && git -C "$ckw_u" push -q origin dev 2>/dev/null
ckw_pr 24 app adds "$ckw_s2" dev CLEAN MERGED "$(git -C "$ckw_u" rev-parse HEAD)"
ckw_ok "done HEF-4-A1" app action "done" HEF-4-A1 --evidence-file "$ckw_rf"; ckw_gone "SC-005 action done" app "$ckw_w4"
# SC-015: when the open actions cannot be read, the sweep removes nothing
ckw_entry app HEF-5 25 reword "$ckw_s1" lane; ckw_pr 25 app reword "$ckw_s1"
ckw_ok "request HEF-5 --merge" app request HEF-5 --to repo-deployer --merge
ckw_approve app HEF-5-A1 >/dev/null 2>&1 || { bad "approve HEF-5-A1 must pass"; x_fail=1; }
git -C "$CKW_T/app" worktree add -q --detach "$ckw_root/$ckw_snc" "$ckw_snc" 2>/dev/null; printf '{not json\n' > "$ckw_ld/actions/ZZZ-A1.json"
ckw_ok "take HEF-5-A1 with an unreadable action file" app action take HEF-5-A1
rm -f "$ckw_ld/actions/ZZZ-A1.json"
ckw_at_head "$ckw_root/$ckw_snc" "$ckw_snc" || { bad "SC-015: an unreadable action file must make the sweep remove nothing (mutant M25)"; x_fail=1; }
ckw_ok "action stop HEF-5-A1" app action stop HEF-5-A1 --step 0 --reason-file "$ckw_rf"
for ckw_p in "$ckw_root/$ckw_snc" "$ckw_root/$ckw_s4" "$ckw_root/$ckw_s3" "$ckw_root/auto-$ckw_s1-$$" "$CKW_T/mine"; do git -C "$CKW_T/app" worktree remove -f "$ckw_p" >/dev/null 2>&1; done
[ "$x_fail" -eq 0 ] && ok "lane merge: {repo_path} is the worktree at the pinned head in the drafted scope, take creates it (the check refuses US1, passes US2), action stop / a moved head / a state-step stop / done remove it; the sweep drops unowned, stopped and dead-pid trees, keeps an approved or taken action's, a live pid's and a person's worktree, and removes nothing when an action file is unreadable (HEF-67 SC-004 SC-005 SC-007 SC-015 merge-check-worktree/FR-001 FR-004 FR-006 FR-007)"

# --- SC-010, SC-012, SC-019: the {repo_path} refusal, fork heads, heads re-verification ---------------------------------
head_ "merge-check-worktree: a lane check without {repo_path} is refused; a fork head is fetched by its PR ref; heads re-verifies (HEF-67 SC-010 SC-012 SC-019)"
x_fail=0
# merge-check-worktree/FR-011 — refused at request, naming the command and the placeholder, and no action written
ckw_cfg app lane '["changelog-check.sh placement --base origin/{base}"]'; ckw_entry app HEF-6 26 adds "$ckw_s2" lane; ckw_pr 26 app adds "$ckw_s2"
ckw_no "request --merge with a check that does not name {repo_path} (SC-010)" "changelog-check.sh placement --base origin/{base}' does not name {repo_path}" app request HEF-6 --to repo-deployer --merge
[ ! -e "$ckw_ld/actions/HEF-6-A1.json" ] || { bad "SC-010: a refused request must draft no action"; x_fail=1; }
ckw_cfg app lane '["changelog-check.sh -C {repo_path} placement --base origin/{base}"]'
# merge-check-worktree/FR-002 — a head that is on no branch is fetched by refs/pull/<n>/head (spec D3)
ckw_f40="$(ckw_sha app fork40)"; ckw_f41="$(ckw_sha app fork41)"
! git -C "$CKW_T/app" cat-file -e "$ckw_f40^{commit}" 2>/dev/null || { bad "SC-012: the fork head must not be local before take (the fixture is dead)"; x_fail=1; }
ckw_merge_ready app HEF-7 40 fork "$ckw_f40"
ckw_at_head "$(ckw_wt app "$ckw_f40")" "$ckw_f40" || { bad "SC-012: take must fetch refs/pull/40/head and check out the fork head"; x_fail=1; }
[ "$(ckw_check "$(ckw_wt app "$ckw_f40")" origin/dev)" = 0 ] || { bad "SC-012: the check must pass the fork's [Unreleased]-only change"; x_fail=1; }
ckw_ok "action stop HEF-7-A1" app action stop HEF-7-A1 --step 0 --reason-file "$ckw_rf"
ckw_merge_ready app HEF-8 41 fork "$ckw_f41"
[ "$(ckw_check "$(ckw_wt app "$ckw_f41")" origin/dev)" = 1 ] || { bad "SC-012: the check must refuse the fork's reworded [1.0.0]"; x_fail=1; }
ckw_ok "action stop HEF-8-A1" app action stop HEF-8-A1 --step 0 --reason-file "$ckw_rf"
# merge-check-worktree/FR-014 — heads stops a merge whose tree is gone or moved, and an action taken before this change
ckw_merge_ready app HEF-10 27 nochg "$ckw_s3"; git -C "$CKW_T/app" worktree remove -f "$ckw_w3" >/dev/null 2>&1
ckw_no "heads with the worktree removed (SC-019)" "merge check worktree missing or moved" app action heads HEF-10-A1
ckw_act app HEF-10-A1 '.status == "stopped" and .outcome.reason == "merge check worktree missing or moved" and (.outcome.evidence | contains("hefesto-checks"))' \
  || { bad "SC-019: a missing worktree must stop the merge action, the reason naming it (mutant M19)"; x_fail=1; }
# a plain folder where the tree was, the clone checked out at the pinned head: rev-parse in that folder answers with
# the CLONE's HEAD, which equals the pin — still not a worktree (review F7)
ckw_merge_ready app HEF-13 30 reword "$ckw_s1"; git -C "$CKW_T/app" worktree remove -f "$ckw_w1" >/dev/null 2>&1; mkdir -p "$ckw_w1"
git -C "$CKW_T/app" checkout -q --detach "$ckw_s1" 2>/dev/null; [ "$(git -C "$ckw_w1" rev-parse HEAD 2>/dev/null)" = "$ckw_s1" ] \
  || { bad "SC-019: rev-parse in the plain folder must answer the clone's HEAD (the F7 fixture is dead)"; x_fail=1; }
ckw_no "heads with a plain folder in place of the worktree (SC-019)" "merge check worktree missing or moved" app action heads HEF-13-A1
git -C "$CKW_T/app" checkout -q dev 2>/dev/null
ckw_act app HEF-13-A1 '.status == "stopped"' || { bad "SC-019: a plain folder in place of the tree must stop the merge action"; x_fail=1; }
ckw_merge_ready app HEF-11 28 nocl "$ckw_snc"; git -C "$(ckw_wt app "$ckw_snc")" checkout -q --detach "$ckw_s4" 2>/dev/null
ckw_no "heads with the worktree's HEAD moved (SC-019)" "merge check worktree missing or moved" app action heads HEF-11-A1
ckw_gone "SC-019 a stopped action's moved tree" app "$(ckw_wt app "$ckw_snc")"
ckw_merge_ready app HEF-12 29 adds "$ckw_s2"
jq --arg c "changelog-check.sh -C $CKW_T/app placement --base origin/dev" '.scope.commands[0].cmd = $c' "$ckw_ld/actions/HEF-12-A1.json" > "$CKW_T/a.json" \
  && mv "$CKW_T/a.json" "$ckw_ld/actions/HEF-12-A1.json"   # what an action taken before HEF-67 holds: the check names the shared clone
ckw_no "heads of an action whose check names the shared clone (SC-019)" "names none of this action" app action heads HEF-12-A1
ckw_act app HEF-12-A1 '.status == "stopped"' || { bad "SC-019: a pre-change action must be stopped at heads by the command rule"; x_fail=1; }
[ "$x_fail" -eq 0 ] && ok "request --merge refuses a check without {repo_path} (no draft); a fork head is fetched by refs/pull/<n>/head and judged there; heads stops a merge whose worktree is gone or moved, and one taken before this change (HEF-67 SC-010 SC-012 SC-019 merge-check-worktree/FR-002 FR-011 FR-014)"

# --- SC-005 (auto paths), SC-010 (auto), SC-014: no tree without checks ---------------------------------------------------
head_ "merge-check-worktree: auto-merge removes its tree on pass, failure and timeout; no checks, no tree on any path (HEF-67 SC-005 SC-010 SC-014)"
x_fail=0; ckw_repo svc || { bad "the svc fixture repo"; x_fail=1; }
ckw_cfg svc auto '["test -d {repo_path}"]'; ckw_grant svc
ckw_entry svc HEF-1 61 adds "$(ckw_sha svc adds)" auto; ckw_pr 61 svc adds "$(ckw_sha svc adds)"
ckw_auto "SC-005 auto-merge pass + merge" svc HEF-1 0 none "merged HEF-1"
ckw_cfg svc auto '["test ! -d {repo_path}"]'; ckw_grant svc
ckw_entry svc HEF-2 62 nochg "$(ckw_sha svc nochg)" auto; ckw_pr 62 svc nochg "$(ckw_sha svc nochg)"
ckw_auto "SC-005 auto-merge check failure" svc HEF-2 3 ci "merge check failed"
ckw_cfg svc auto '["sleep 5"]'; ckw_grant svc; ckw_mkmut; ckw_rbshim; export CKW_RB_SCALE=600
ckw_entry svc HEF-3 63 nocl "$(ckw_sha svc nocl)" auto; ckw_pr 63 svc nocl "$(ckw_sha svc nocl)"
ckw_auto "SC-005 auto-merge check timeout" svc HEF-3 3 ci "timed out after 600 s"
grep -qx 600 "$CKW_T/rb.args" 2>/dev/null || { bad "SC-005: the timeout case must run under the 600 s bound (the shim saw: $(cat "$CKW_T/rb.args" 2>/dev/null))"; x_fail=1; }
unset CKW_LG CKW_RB_SCALE
# merge-check-worktree/FR-011: auto-merge runs in the tree, so a check without {repo_path} still runs there
# — the file exists only in the PR's head, never in the shared clone (where ledger.sh runs): dropping the cd into the
# tree (ledger-automerge.sh automerge_run_checks) makes it fail (HEF-67 review F16: `test -f CHANGELOG.md` passed in both)
[ ! -e "$CKW_T/svc/NOTES-nochg.md" ] || { bad "SC-010: NOTES-nochg.md must not be in the shared clone (the fixture is dead)"; x_fail=1; }
ckw_cfg svc auto '["test -f NOTES-nochg.md"]'; ckw_grant svc
ckw_entry svc HEF-4 64 nochg "$(ckw_sha svc nochg)" auto; ckw_pr 64 svc nochg "$(ckw_sha svc nochg)"
ckw_auto "SC-010 an auto-merge check without {repo_path}" svc HEF-4 0 none "merged HEF-4"
# merge-check-worktree/FR-009 — no checks: no hefesto-checks directory and no new git worktree, lane or auto
ckw_repo plain || { bad "the plain fixture repo"; x_fail=1; }
ckw_cfg plain lane '[]'; ckw_merge_ready plain HEF-1 71 adds "$(ckw_sha plain adds)"
# FR-009 on the ends too: with no checks, stop touches no worktree — a tree at the path a check would use survives it
# (HEF-67 review round 3, mutant M36)
ckw_pl="$(ckw_wt plain "$(ckw_sha plain adds)")"; git -C "$CKW_T/plain" worktree add -q --detach "$ckw_pl" adds 2>/dev/null || { bad "SC-014: the no-checks stop fixture"; x_fail=1; }
ckw_ok "action stop (plain)" plain action stop HEF-1-A1 --step 0 --reason-file "$ckw_rf"
ckw_listed plain "$ckw_pl" || { bad "SC-014: with no merge checks, action stop must remove no worktree (FR-009, mutant M36)"; x_fail=1; }
git -C "$CKW_T/plain" worktree remove -f "$ckw_pl" 2>/dev/null; rm -rf -- "${CKW_T:?}/plain/.git/hefesto-checks"
ckw_cfg plain auto '[]'; ckw_grant plain; ckw_entry plain HEF-2 72 nochg "$(ckw_sha plain nochg)" auto; ckw_pr 72 plain nochg "$(ckw_sha plain nochg)"
ckw_auto "SC-014 auto-merge with no checks" plain HEF-2 0 none "merged HEF-2"
{ [ ! -e "$CKW_T/plain/.git/hefesto-checks" ] && [ "$(git -C "$CKW_T/plain" worktree list --porcelain | grep -c '^worktree ')" = 1 ]; } \
  || { bad "SC-014: with no merge checks, no hefesto-checks directory and no worktree may be created (mutant M9)"; x_fail=1; }
[ "$x_fail" -eq 0 ] && ok "auto-merge leaves no tree after a pass and merge, a failed check or a 600 s timeout; a check without {repo_path} still runs in the tree under auto-merge; no checks → no hefesto-checks directory and no worktree, lane or auto (HEF-67 SC-005 SC-010 SC-014 merge-check-worktree/FR-004 FR-009 FR-011)"

# --- SC-004, SC-010, SC-014, SC-017, SC-019: the train ------------------------------------------------------------------
head_ "merge-check-worktree: a train binds one worktree per repo; a failed repo rolls back the others; heads dies on a lost tree (HEF-67 SC-004 SC-010 SC-014 SC-017 SC-019)"
x_fail=0; ckw_repo api && ckw_repo ui || { bad "the train fixture repos"; x_fail=1; }
ckw_b="$CKW_T/board"; git init -q -b main "$ckw_b" && ckw_g "$ckw_b" commit -q --allow-empty -m init; mkdir -p "$ckw_b/.claude"
ckw_tcfg() { jq -n --argjson c "$1" '{branches: {integration: "dev", environments: ["dev", "stg", "main"]}} as $bm | {name: "board",
  repos: {api: {path: "../api", branches: $bm.branches}, ui: {path: "../ui", branches: $bm.branches}},
  orchestrate: {merge_by: "lane", merge: {checks: $c}, deploy: {trains: {app: {repos: ["api", "ui"], order: ["api", "ui"]}}}}}' > "$ckw_b/.claude/project-status.json"; }
ckw_tld="$(sld "$ckw_b")"; ckw_ta="$(ckw_sha api adds)"; ckw_tu="$(ckw_sha ui adds)"
ckw_pr 31 api adds "$ckw_ta" stg; ckw_pr 32 ui adds "$ckw_tu" stg
[ "$(ckw_lg board op new --title "promote app to stg" 2>&1)" = OP-1 ] || { bad "op new must create OP-1 on the train board"; x_fail=1; }
ckw_train() { ckw_lg board request OP-1 --to repo-deployer --train app --env stg --pr api=31 --pr ui=32 "$@"; }
# SC-014 on a train: no checks → no tree
ckw_tcfg '[]'; ckw_train >/dev/null 2>&1 || { bad "a train with no checks must be drafted"; x_fail=1; }
# merge-check-worktree/FR-009 — no checks, no head resolution: ui's origin renamed after the draft (it matches no board
# repo now) must not fail take, as the origin match would (mutant M9)
git -C "$CKW_T/ui" remote set-url origin https://github.com/acme/ui-moved.git && git -C "$CKW_T/ui" config --add "url.$CKW_T/ui.git.insteadOf" https://github.com/acme/ui-moved.git
ckw_approve board OP-1-A1 >/dev/null 2>&1 && ckw_ok "take OP-1-A1 (no checks, ui's origin renamed)" board action take OP-1-A1
git -C "$CKW_T/ui" remote set-url origin https://github.com/acme/ui.git
{ [ ! -e "$CKW_T/api/.git/hefesto-checks" ] && [ ! -e "$CKW_T/ui/.git/hefesto-checks" ]; } || { bad "SC-014: a train with no merge checks must create no hefesto-checks directory"; x_fail=1; }
ckw_ok "action stop OP-1-A1" board action stop OP-1-A1 --step 0 --reason-file "$ckw_rf"
# SC-010 on a train
ckw_tcfg '["changelog-check.sh placement --base origin/{base}"]'
ckw_o="$(ckw_train 2>&1)" && { bad "SC-010: request --train with a check that does not name {repo_path} must be refused"; x_fail=1; }
grep -qF '{repo_path}' <<<"$ckw_o" && [ ! -e "$ckw_tld/actions/OP-1-A2.json" ] || { bad "SC-010: the train refusal must name {repo_path} and draft nothing — got: $(head -c 300 <<<"$ckw_o")"; x_fail=1; }
# SC-017: ui's head cannot be fetched → take dies, api's tree is rolled back, the action stays approved
ckw_tcfg '["changelog-check.sh -C {repo_path} placement --base origin/{base}"]'; ckw_bogus=1111111111111111111111111111111111111111
ckw_pr 32 ui adds "$ckw_bogus" stg; ckw_train >/dev/null 2>&1 || { bad "the SC-017 train must be drafted"; x_fail=1; }
ckw_approve board OP-1-A2 >/dev/null 2>&1 || { bad "approve OP-1-A2 must pass"; x_fail=1; }
jq -e --arg a "changelog-check.sh -C $(ckw_wt api "$ckw_ta") placement --base origin/stg" --arg u "changelog-check.sh -C $(ckw_wt ui "$ckw_bogus") placement --base origin/stg" \
  '[.scope.commands[].cmd] | index($a) != null and index($u) != null' "$ckw_tld/actions/OP-1-A2.json" >/dev/null 2>&1 \
  || { bad "SC-004: the train must bind {repo_path} per repo to that repo's worktree path — got: $(jq -c '[.scope.commands[].cmd]' "$ckw_tld/actions/OP-1-A2.json" 2>&1 | head -c 500)"; x_fail=1; }
ckw_no "take with ui's head unfetchable (SC-017)" "acme/ui#32" board action take OP-1-A2
ckw_gone "SC-017 api's tree rolled back" api "$(ckw_wt api "$ckw_ta")"
ckw_act board OP-1-A2 '.status == "approved"' || { bad "SC-017: a refused take must leave the train approved (mutant M17)"; x_fail=1; }
# SC-004 on the train: both trees, the check passes in api's; SC-019: ui's tree lost → heads dies
ckw_pr 32 ui adds "$ckw_tu" stg; ckw_train --supersedes OP-1-A2 >/dev/null 2>&1 || { bad "the replacement train must be drafted"; x_fail=1; }
ckw_approve board OP-1-A3 >/dev/null 2>&1 || { bad "approve OP-1-A3 must pass"; x_fail=1; }
ckw_ok "take OP-1-A3" board action take OP-1-A3
{ ckw_at_head "$(ckw_wt api "$ckw_ta")" "$ckw_ta" && ckw_at_head "$(ckw_wt ui "$ckw_tu")" "$ckw_tu"; } || { bad "SC-004: take must create one worktree per train repo at its pinned head"; x_fail=1; }
[ "$(ckw_check "$(ckw_wt api "$ckw_ta")" origin/stg)" = 0 ] || { bad "SC-004: the train's check must pass api's [Unreleased]-only PR"; x_fail=1; }
ckw_ok "heads OP-1-A3" board action heads OP-1-A3
git -C "$CKW_T/ui" worktree remove -f "$(ckw_wt ui "$ckw_tu")" >/dev/null 2>&1
ckw_no "heads on a train whose ui tree is gone (SC-019)" "merge check worktree missing or moved" board action heads OP-1-A3
ckw_act board OP-1-A3 '.status == "taken"' || { bad "SC-019: heads on a train dies, leaving the action taken for the lane's stop"; x_fail=1; }
ckw_ok "action stop OP-1-A3" board action stop OP-1-A3 --step 0 --reason-file "$ckw_rf"; ckw_gone "SC-005 a train's stop" api "$(ckw_wt api "$ckw_ta")"
[ "$x_fail" -eq 0 ] && ok "train: no checks → no tree; a check without {repo_path} refused; {repo_path} bound per repo; a repo whose head cannot be fetched fails take and rolls back the trees already made (approval unused); take makes both trees, the check passes there; heads dies on a lost tree; stop removes them (HEF-67 SC-004 SC-010 SC-014 SC-017 SC-019 merge-check-worktree/FR-001 FR-013 FR-014)"
rm -rf -- "${ckw_lt:?}"
