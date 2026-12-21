# shellcheck shell=bash
# shellcheck disable=SC2016  # sed scripts are single-quoted on purpose
# shellcheck disable=SC2154  # fw_w, fw_hh, fw_t come from part 17 (tests/smoke-forward.sh), sourced just before
#
# merge-forward (HEF-31) smoke checks, part 17b — the routing mutations FR-017 lists ("the routing of deploy and merge
# conflict/behind"): each routing caller reverted to the pre-HEF-31 shape (a conflict block that leaves the entry in
# pr) must turn the suite red. The positive cases live in part 17 (tests/smoke-forward.sh); this part was split off
# because that file sits at the 500-code-line limit.
#
# SOURCED by tests/smoke.sh right after tests/smoke-forward.sh, whose fixture and helpers (fw_*, $fw_t) it reuses and
# then removes — the fixture's cleanup lives here, last.

if [ -z "${REPO:-}" ] || [ -z "${fw_t:-}" ] || ! declare -F ok bad head_ fw fw_sl fw_mut fw_mut_sl fw_take fw_pr_entry >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-forward-routing.sh: source it from tests/smoke.sh right after tests/smoke-forward.sh"
  else echo "tests/smoke-forward-routing.sh: source it from tests/smoke.sh after tests/smoke-forward.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

head_ "Merge forward: each routing caller reverted to the old conflict block turns the suite red (merge-forward FR-017 FR-006 FR-007)"
x_fail=0
fw_moved() { fw_j "$1" '.phase == "implement" and (.forwards | length) == 1'; }
# merge-forward/FR-006: the headless deploy transcription — conflict back to a plain block, then behind dropped
# suite-tiers D2: these mutants revert part 17's routing, so each is gated by the part-17 fixture whose positive cases
# it reverts (--fixture); the entries they use are made here, outside the blocks (D1)
fw_pr_entry HEF-70 feat70; fw_dep conflict
if mut_begin --fixture "Merge forward: deploy conflict/behind → ledger.sh forward; a refusal is a note on stderr, never an exit (merge-forward FR-006 D14)" hooks/session-launch.sh "the deploy route blocks conflict again"; then
  fw_mut_sl session-launch.sh 's/conflict|behind) forward_route "\$V" ;;/conflict|behind) "$LEDGER" block "$ID" --kind conflict >\/dev\/null ;;/' \
    && { fw_sl deploy HEF-70 >/dev/null 2>&1; fw_moved HEF-70 && fw_survived "the deploy route blocks conflict again, yet the entry was forwarded"; }; fw_unmut
  mut_end; fi
fw_pr_entry HEF-71 feat71; fw_gh BEHIND feat71 "$fw_hh"; fw_dep behind
if mut_begin --fixture "Merge forward: deploy conflict/behind → ledger.sh forward; a refusal is a note on stderr, never an exit (merge-forward FR-006 D14)" hooks/session-launch.sh "the deploy route drops behind"; then
  fw_mut_sl session-launch.sh 's/conflict|behind) forward_route/conflict) forward_route/' \
    && { fw_sl deploy HEF-71 >/dev/null 2>&1; fw_moved HEF-71 && fw_survived "the deploy route drops behind, yet a behind PR was forwarded"; }; fw_unmut
  mut_end; fi
# merge-forward/FR-007: the lane merge — merge_state_step and action stop --block conflict no longer forward
printf '{"name":"app","orchestrate":{"merge_by":"lane"}}\n' > "$fw_w/.claude/project-status.json"; printf 'pr-watch.sh state: conflict\n' > "$fw_t/why.md"
# suite-tiers: each take is the mutant's own set-up, inside its block — a take left open by a skipped block refuses the
# next merge action on the repository in the behaviour tier (D11)
if mut_begin --fixture "Merge forward: a lane merge that finds conflict/behind sends the entry back to the build stage (merge-forward FR-007 D14)" hooks/ledger-recipes.sh "merge_state_step no longer forwards"; then
  fw_take HEF-72 feat72 && fw_gh DIRTY feat72 "$fw_hh" && fw_mut ledger-recipes.sh 's/case "\$v" in conflict|behind) if fw=/case "$v" in NEVER) if fw=/' \
    && { fw action step HEF-72-A1 1 --evidence-file "$fw_t/why.md" >/dev/null 2>&1; fw_moved HEF-72 && fw_survived "merge_state_step no longer forwards, yet a DIRTY PR was forwarded"; }; fw_unmut
  mut_end; fi
if mut_begin --fixture "Merge forward: a lane merge that finds conflict/behind sends the entry back to the build stage (merge-forward FR-007 D14)" hooks/ledger-actions.sh "action stop --block conflict no longer forwards"; then
  fw_take HEF-73 feat73 && fw_gh DIRTY feat73 "$fw_hh" && fw_mut ledger-actions.sh 's/^              if \[ -n "\$blk" \]; then$/              if false; then/' \
    && { fw action stop HEF-73-A1 --step 1 --block conflict --reason-file "$fw_t/why.md" >/dev/null 2>&1; fw_moved HEF-73 && fw_survived "action stop --block conflict no longer forwards, yet a DIRTY PR was forwarded"; }; fw_unmut
  mut_end; fi
printf '{"name":"app"}\n' > "$fw_w/.claude/project-status.json"

# HEF-31 verify (2026-11-22): a branch git accepts but the shell would read is blocked, never moved (scan, round 1);
# the cap counts per PR, so a URL with a tail is the same PR (review, round 2)
head_ "Merge forward: only a plain ref is merged forward; the cap of 3 counts per PR, whatever the URL's tail (merge-forward FR-005)"
x_fail=0
fw_bad_ref() { # fw_bad_ref <label> <id> <ref shown>
  local o; o="$(fw forward "$2" --verdict behind 2>&1)" || { bad "$1: forward must exit 0 with a conflict block — got: $(head -c 300 <<<"$o")"; x_fail=1; return; }
  { grep -qF "is not a plain ref" <<<"$o" && grep -qF "$3" <<<"$o" && fw_j "$2" '.phase == "pr" and .blocked_on.kind == "conflict" and (.forwards // []) == []'; } \
    || { bad "$1: a branch that is no plain ref must block conflict, naming it, with no forward row — got: $o / $(jq -c '{phase, blocked_on, forwards}' "$fw_ld/$2.json")"; x_fail=1; }
}
fw_entry HEF-80; fw_gh BEHIND 'a$(id);b'; fw_bad_ref "a head branch with \$( and ;" HEF-80 'a$(id);b'
fw_entry HEF-81; fw_gh BEHIND feat81 "" 'main|x'; fw_bad_ref "a base branch with |" HEF-81 'main|x'
if mut_begin hooks/ledger-lifecycle.sh "the plain-ref check bypassed"; then
  fw_mut ledger-lifecycle.sh 's/do \[\[ "\$r" =~/do true || [[ "$r" =~/' && { fw_entry HEF-82; fw_gh BEHIND 'a$(id);b'
    fw_o="$(fw forward HEF-82 --verdict behind 2>&1)" || fw_survived "the plain-ref mutant must still run (exit 0): $(head -c 200 <<<"$fw_o")"
    grep -qF "is not a plain ref" <<<"$fw_o" && fw_survived "the plain-ref check bypassed, yet the branch was still refused"; }; fw_unmut
  mut_end; fi
fw_cap_tail() { # fw_cap_tail <id> → 3 rows on …/pull/7, the entry's PR recorded as …/pull/7/files; the forward's output in fw_o
  # the live url is another PR (HEF-60), so only the recorded URL's tail fold can hold the cap
  local h; h="$(fw_wt "$1" "feat${1#HEF-}")"; fw_entry "$1" human:merge "$(fw_rows "$fw_url" 3) | .pr.url = \"$fw_url/files\""
  fw_gh DIRTY "feat${1#HEF-}" "$h"; jq '.url = "https://github.com/acme/other/pull/9"' "$fw_t/pr.json" > "$fw_t/pr.u" && mv "$fw_t/pr.u" "$fw_t/pr.json"
  fw_o="$(fw forward "$1" --verdict conflict 2>&1)"
}
fw_cap_tail HEF-83; { grep -qF "merge forward cap 3 reached" <<<"$fw_o" && fw_j HEF-83 '.phase == "pr" and (.forwards | length) == 3'; } \
  || { bad "the PR URL with a tail (…/pull/7/files) is the same PR: the 4th forward must hit the cap — got: $(head -c 300 <<<"$fw_o")"; x_fail=1; }
if mut_begin hooks/ledger-lifecycle.sh "the cap compares raw URLs again"; then
  fw_mut ledger-lifecycle.sh 's#(?<n>\[0-9\]+)")#(?<n>[0-9]+)$")#' && { fw_cap_tail HEF-84
    grep -qF "merge forward cap 3 reached" <<<"$fw_o" && fw_survived "the cap compares raw URLs again, yet the URL with a tail still hit the cap"; }; fw_unmut
  mut_end; fi
# verify r3: a merge-forward run that ends blocked or failed records no PR URL (the PR stays #7); review, blocking
for fw_c in "HEF-85 feat85 blocked" "HEF-86 feat86 failed"; do
  read -r fw_i fw_br fw_oc <<<"$fw_c"; fw_ready "$fw_i" "$fw_br"
  if [ "$fw_oc" = blocked ]; then fw_impl blocked '"https://github.com/acme/app/pull/8"' '"human:clarify"' "a question"; else fw_impl failed '"https://github.com/acme/app/pull/8"'; fi
  fw_sl implement "$fw_i" >/dev/null 2>&1; fw_j "$fw_i" ".pr.url == \"$fw_url\" and (.prs | length) == 1" \
    || { bad "$fw_i: a merge forward ending $fw_oc must keep PR #7, not record pull/8 — got: $(jq -c '{pr, prs}' "$fw_ld/$fw_i.json" | head -c 300)"; x_fail=1; }
done
fw_ready HEF-87 feat87; fw_impl failed '"https://github.com/acme/app/pull/8"'
if mut_begin hooks/session-launch-forward.sh "the non-pr URL drop removed"; then
  fw_mut_sl session-launch-forward.sh 's/elif .outcome != "pr" then .pr_url = null /elif false then . /' \
    && { fw_sl implement HEF-87 >/dev/null 2>&1; fw_j HEF-87 ".pr.url == \"$fw_url\"" && fw_survived "the non-pr URL drop removed, yet a failed run's pull/8 was not recorded"; }; fw_unmut
  mut_end; fi
# scan r3: the recorded PR URL's shape — now a conflict block, with its mutation check — lives in part 17c (HEF-60)
# verify r4: forwarded, merged by hand, reopened — the open row is older than the reopen, so no merge forward prompt
fw_ready HEF-91 feat91
grep -qF 'MERGE FORWARD' <<<"$(fw_sl implement HEF-91 --dry-run 2>&1)" || { bad "control: an open forward row must give the merge-forward prompt"; x_fail=1; }
jq '.events += [{kind: "reopen", at: "2099-01-01T00:00:00Z", by: "p", note: "for a follow-up PR"}]' "$fw_ld/HEF-91.json" > "$fw_t/e91" && mv "$fw_t/e91" "$fw_ld/HEF-91.json"
grep -qF 'MERGE FORWARD' <<<"$(fw_sl implement HEF-91 --dry-run 2>&1)" && { bad "a forward row older than the last reopen must not make the launch a merge forward (verify r4)"; x_fail=1; }
if mut_begin hooks/session-launch-forward.sh "the reopen cut removed"; then
  fw_mut_sl session-launch-forward.sh 's/select(.consumed != true and (.at \/\/ "") > \$r)/select(.consumed != true)/' \
    && { grep -qF 'MERGE FORWARD' <<<"$(fw_sl implement HEF-91 --dry-run 2>&1)" || fw_survived "the reopen cut removed, yet the stale row gave no merge-forward prompt"; }; fw_unmut
  mut_end; fi
[ "$x_fail" -eq 0 ] && ok "a branch that is no plain ref (head or base) blocks conflict, never moves; the cap of 3 counts per PR, a URL tail does not reset it (merge-forward/FR-005 merge-forward/FR-017)"

# The fixture of parts 17 and 17b is removed last.
git -C "$fw_w" worktree prune >/dev/null 2>&1
rm -rf -- "${fw_t:?}"; rm -f "$HOME"/.cache/hefesto/sessions/sid-fw-*-0001.json
