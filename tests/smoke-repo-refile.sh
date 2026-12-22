# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs and sed programs are single-quoted on purpose
#
# ledger-repo-refile (HEF-66) smoke checks — part 2r. A person re-files an entry under another board repo with
# `ledger.sh record <id> --repo <name> --reviewed-by-human --by <name>`: the move clears what the old repo derived
# (the verified head, the entry's pending/approved merge actions and their approvals) and records a repo-changed
# event; every refusal writes nothing. Each guard has a mutant that asserts its own flipped outcome.
#
# SOURCED by tests/smoke.sh beside the lifecycle parts, never run on its own. Self-contained: an external board
# feeding two code repos, `fleet` and `security`; branch `b` is merged with a merge commit into security's main only;
# gh is absent (smoke.sh points HEFESTO_GH_BIN nowhere), so a --merge-sha is checked against the entry repo's
# integration branch. Entry ids start with X-; action files and approval records are written by hand.

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] || ! declare -F ok bad head_ sld >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-repo-refile.sh: source it from tests/smoke.sh (needs REPO, SMOKE_HOME as HOME, ok, bad, head_, sld)"
  else echo "tests/smoke-repo-refile.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

# --- the fixture (ledger-repo-refile/FR-009) ------------------------------------------------------------------------------
rr_t="$(cd "$(mktemp -d)" && pwd -P)"; rr_g() { git -C "$1" -c user.email=t@t -c user.name=t "${@:2}"; }
for rr_r in fleet security board inrepo; do git init -q -b main "$rr_t/$rr_r" && rr_g "$rr_t/$rr_r" commit -q --allow-empty -m "init $rr_r"; done
git -C "$rr_t/security" checkout -q -b b && rr_g "$rr_t/security" commit -q --allow-empty -m "the fix" \
  && git -C "$rr_t/security" checkout -q main && rr_g "$rr_t/security" merge -q --no-ff -m "merge b" b
rr_msha="$(git -C "$rr_t/security" rev-parse main)"
rr_b="$rr_t/board"; mkdir -p "$rr_b/.claude"
jq -n '{name: "board", repos: {fleet: {path: "../fleet"}, security: {path: "../security"}}}' > "$rr_b/.claude/project-status.json"
rr_ld="$(sld "$rr_b")"; rr_st=""   # the approval store: set once the ledger exists
RR_ENV=""; RR_LG=""
rr() { # rr <ledger args…> — the board's ledger.sh (RR_LG: a mutant), with RR_ENV (NAME=VALUE …) as the only caller state
  # shellcheck disable=SC2086  # RR_ENV is a list of NAME=VALUE words on purpose
  (cd "$rr_b" && env -u HEFESTO_WORKER -u CLAUDE_CODE_SESSION_ID -u HEFESTO_LAUNCHER -u HEFESTO_TRUSTED_TOP -u HEFESTO_TRUSTED_BOARD \
    -u HEFESTO_LEDGER_DIR -u HEFESTO_LANES -u HEFESTO_LANE_MAP $RR_ENV bash "${RR_LG:-$REPO/hooks/ledger.sh}" "$@" </dev/null)
}
x_fail=0
rr init X-0 --kind tasks-repo --ref tasks#X-0 --repo fleet >/dev/null 2>&1 || { bad "the refile fixture: init on the external board must pass"; x_fail=1; }
[ -f "$rr_ld/X-0.json" ] || bad "the refile fixture: the ledger is not at $rr_ld"
rr_st="$HOME/.cache/hefesto/approvals/$(basename "$rr_ld")"; mkdir -p "$rr_ld/actions" "$rr_st"
rr_vh="$(printf 'a%.0s' $(seq 40))"
rr_entry() { # rr_entry <id> <repo> [jq] — a fresh entry from X-0's shape: phase pr, branch b, blocked on human:merge, no owner
  jq --arg id "$1" --arg r "$2" '.id = $id | .repo = $r | .phase = "pr" | .branch = "b" | .owner = null | .events = []
    | .blocked_on = {kind: "human:merge", at: "2026-12-09T00:00:00Z"} | del(.pr, .prs, .worktree, .spec_root, .terminal)
    | '"${3:-.}" "$rr_ld/X-0.json" > "$rr_ld/$1.json" || bad "rr_entry $1: the fixture jq failed"
}
rr_pr='(.prs = [{url: "https://github.com/acme/security/pull/3", verified_head: "'"$rr_vh"'", verified_in: "verify-1"}] | .pr = .prs[-1])'
rr_act() { # rr_act <aid> <entry> <scope kind> <status> [approval: 1] — an action file, and its approval record when asked
  jq -n --arg a "$1" --arg e "$2" --arg k "$3" --arg s "$4" \
    '{aid: $a, entry: $e, to: "deployer", status: $s, scope: {kind: $k, commands: [{cmd: "git -C /x/fleet status", after_step: null}]}}' > "$rr_ld/actions/$1.json"
  [ "${5:-}" != 1 ] || jq -n --arg a "$1" '{aid: $a, sha: "abcdef12", by: "Ana"}' > "$rr_st/$1.json"
}
rr_snap() { cat "$rr_ld"/*.json "$rr_ld"/actions/*.json "$rr_st"/*.json 2>/dev/null; }   # every entry, action and approval
rr_ok() { # rr_ok <label> <ledger args…> → RR_O, the output; the call must pass
  local l="$1"; shift
  RR_O="$(rr "$@" 2>&1)" || { bad "$l must pass — got: $(head -c 300 <<<"$RR_O")"; x_fail=1; }
}
rr_refused() { # rr_refused <label> <text the refusal names> <ledger args…> — exit non-zero, its own message, nothing written
  local l="$1" need="$2" o; shift 2
  rr_snap > "$rr_t/before"
  o="$(rr "$@" 2>&1)" && { bad "$l must be refused (ledger-repo-refile/FR-005)"; x_fail=1; return; }
  grep -qF -- "$need" <<<"$o" || { bad "$l: the refusal must name '$need' — got: $(head -c 300 <<<"$o")"; x_fail=1; }
  rr_snap > "$rr_t/after"
  cmp -s "$rr_t/before" "$rr_t/after" || { bad "$l: a refusal must leave every entry, action and approval byte-identical (FR-005)"; x_fail=1; }
}
rr_sign=(--reviewed-by-human --by Ana)

# --- SC-001: the round trip ------------------------------------------------------------------------------------------------
head_ "ledger-repo-refile: an entry filed under the wrong repo is re-filed by the person, then its merge is found (HEF-66 FR-001 FR-009 SC-001)"
# ledger-repo-refile/FR-001 ledger-repo-refile/FR-009
rr_entry X-1 fleet "$rr_pr | .worktree = \"$rr_t/fleet/.claude/worktrees/X-1\""
rr_refused "before the move, --merge-sha checked in the fleet clone" "not in this clone" unblock X-1 --merge-sha "$rr_msha" "${rr_sign[@]}"
jq -S '{branch, worktree, prs: [.prs[].url], phase, blocked_on}' "$rr_ld/X-1.json" > "$rr_t/x1.kept"
rr_ok "the signed re-file of X-1 to security" record X-1 --repo security "${rr_sign[@]}"
[ "$(jq -r .repo "$rr_ld/X-1.json")" = security ] || { bad "after the re-file .repo must be security (FR-001) — got $(jq -r .repo "$rr_ld/X-1.json")"; x_fail=1; }
jq -S '{branch, worktree, prs: [.prs[].url], phase, blocked_on}' "$rr_ld/X-1.json" | cmp -s - "$rr_t/x1.kept" \
  || { bad "the re-file must not change .branch, .worktree, .prs[].url, .phase or .blocked_on (US1 Must NOT)"; x_fail=1; }
rr_ok "after the move, --merge-sha checked in the security clone" unblock X-1 --merge-sha "$rr_msha" "${rr_sign[@]}"
jq -e '.blocked_on == null' "$rr_ld/X-1.json" >/dev/null 2>&1 || { bad "after the move, unblock --merge-sha must clear human:merge (FR-009) — got $(jq -c .blocked_on "$rr_ld/X-1.json")"; x_fail=1; }
grep -qF 'record <id> --repo <name>' <<<"$(bash "$REPO/hooks/ledger.sh" 2>&1)" || { bad "the usage text must list record <id> --repo <name> (FR-001)"; x_fail=1; }
[ "$x_fail" -eq 0 ] && ok "before the re-file --merge-sha is refused in fleet ('not in this clone'); the signed re-file moves .repo to security and keeps branch/worktree/prs/phase/blocked_on; then --merge-sha clears human:merge in security; usage lists the form (ledger-repo-refile/FR-001 ledger-repo-refile/FR-009)"

# --- US2: the reset ----------------------------------------------------------------------------------------------------------
head_ "ledger-repo-refile: the move clears the verified head and withdraws the entry's open merge actions, nothing else (HEF-66 FR-006 FR-007 FR-008)"
x_fail=0
# ledger-repo-refile/FR-006 ledger-repo-refile/FR-007 ledger-repo-refile/FR-008
rr_entry X-3 fleet "$rr_pr | .worktree = \"/w/X-3\" | .spec_root = \"api\""
rr_act X-3-A1 X-3 merge pending; rr_act X-3-A2 X-3 merge approved 1
rr_act X-3-A3 X-3 recipe approved 1; rr_act X-3-A4 X-3 merge "done" 1; rr_act X-3-A5 X-3 merge stopped 1
rr_act OP-9-A1 OP-9 train approved 1
rr_entry X-3-A7 fleet; rr_act X-3-A7-A1 X-3-A7 merge pending
for rr_f in actions/X-3-A3 actions/X-3-A4 actions/X-3-A5 actions/OP-9-A1 actions/X-3-A7-A1 X-3-A7; do cp "$rr_ld/$rr_f.json" "$rr_t/keep-${rr_f##*/}"; done
for rr_f in X-3-A3 X-3-A4 X-3-A5 OP-9-A1; do cp "$rr_st/$rr_f.json" "$rr_t/keepst-$rr_f"; done
rr_ok "the signed re-file of X-3" record X-3 --repo security --reviewed-by-human --by Ana --decision-kind 2
jq -e '[.pr, .prs[-1]] | all(has("verified_head") or has("verified_in") | not)' "$rr_ld/X-3.json" >/dev/null 2>&1 \
  || { bad "verified_head/verified_in must be gone from .pr and .prs[-1] (FR-007) — got $(jq -c '[.pr, .prs[-1]]' "$rr_ld/X-3.json")"; x_fail=1; }
jq -e '[.events[] | select(.kind == "repo-changed")] | length == 1 and (.[0] | .from == "fleet" and .to == "security" and .by == "Ana"
  and .decider == "person" and .decision_kind == "2" and (.at | length) > 0 and (.note | startswith("cleared: ") and contains("verified head")
  and contains("X-3-A1") and contains("X-3-A2")))' "$rr_ld/X-3.json" >/dev/null 2>&1 \
  || { bad "one repo-changed event with from/to/by/decider and a note listing the cleared items (FR-006) — got $(jq -c .events "$rr_ld/X-3.json")"; x_fail=1; }
for rr_a in X-3-A1 X-3-A2; do
  jq -e '.status == "withdrawn" and .withdrawn.by == "Ana" and .withdrawn.decider == "person" and (.withdrawn.at | length) > 0 and (.withdrawn.reason | contains("fleet") and contains("security"))' \
    "$rr_ld/actions/$rr_a.json" >/dev/null 2>&1 || { bad "$rr_a must be withdrawn with a reason naming the move (FR-008) — got $(jq -c '{status, withdrawn}' "$rr_ld/actions/$rr_a.json")"; x_fail=1; }
done
jq -e '.consumed_at | length > 0' "$rr_st/X-3-A2.json" >/dev/null 2>&1 || { bad "the withdrawn X-3-A2's approval must be consumed (FR-008, the race's bound)"; x_fail=1; }
for rr_f in actions/X-3-A3 actions/X-3-A4 actions/X-3-A5 actions/OP-9-A1 actions/X-3-A7-A1 X-3-A7; do
  cmp -s "$rr_ld/$rr_f.json" "$rr_t/keep-${rr_f##*/}" || { bad "$rr_f must be byte-identical after X-3's re-file (US2 Must NOT)"; x_fail=1; }
done
for rr_f in X-3-A3 X-3-A4 X-3-A5 OP-9-A1; do cmp -s "$rr_st/$rr_f.json" "$rr_t/keepst-$rr_f" || { bad "the approval of $rr_f must be untouched (FR-008)"; x_fail=1; }; done
grep -qF "X-3 re-filed: fleet → security (cleared: verified head, withdrew X-3-A1, X-3-A2)" <<<"$RR_O" || { bad "the success line must name the move and what was cleared — got: $RR_O"; x_fail=1; }
for rr_k in "kept: worktree (re-record: ledger.sh record X-3 --worktree <w>)" "branch (--branch <b>)" "spec_root (--spec-root <app|.>"; do
  grep -qF -- "$rr_k" <<<"$RR_O" || { bad "the success line must name the kept field '$rr_k' — got: $RR_O"; x_fail=1; }
done
rr_entry X-4 fleet 'del(.branch)'
rr_ok "a re-file with nothing to clear" record X-4 --repo security "${rr_sign[@]}"
grep -qF "X-4 re-filed: fleet → security (cleared: nothing to clear)" <<<"$RR_O" || { bad "an entry with nothing to clear must say so — got: $RR_O"; x_fail=1; }
grep -qF "kept:" <<<"$RR_O" && { bad "an entry that records no worktree/branch/spec_root names nothing kept — got: $RR_O"; x_fail=1; }
jq -e '.events[-1].note == "cleared: nothing to clear"' "$rr_ld/X-4.json" >/dev/null 2>&1 || { bad "the event's note must say nothing to clear (FR-006)"; x_fail=1; }
[ "$x_fail" -eq 0 ] && ok "the re-file clears verified_head/verified_in on .pr and .prs[-1], withdraws the pending and approved merge actions (approval consumed), leaves a non-merge, a train, a done, a stopped and X-3-A7's actions byte-identical, records one repo-changed event, and names what it kept (ledger-repo-refile/FR-006 ledger-repo-refile/FR-007 ledger-repo-refile/FR-008)"

# --- US3: the refusals ---------------------------------------------------------------------------------------------------------
head_ "ledger-repo-refile: every refusal names its problem and writes nothing (HEF-66 FR-002 FR-003 FR-004 FR-005 SC-002)"
x_fail=0
# ledger-repo-refile/FR-002 ledger-repo-refile/FR-003 ledger-repo-refile/FR-004 ledger-repo-refile/FR-005
rr_entry X-2 fleet "$rr_pr"
rr_refused "an unknown repo name" "is not a repo the board feeds (fleet, security)" record X-2 --repo nosuch "${rr_sign[@]}"
rr_refused "an empty --repo" "--repo is empty — expected one of: fleet, security" record X-2 --repo '' "${rr_sign[@]}"
rr_refused "the unsigned form" "needs --reviewed-by-human --by" record X-2 --repo security
rr_refused "the delegated form" "person-only" record X-2 --repo security --by orchestrator
RR_ENV="HEFESTO_WORKER=1" rr_refused "the signed form inside a launched worker" "launched worker" record X-2 --repo security "${rr_sign[@]}"
mkdir -p "$HOME/.cache/hefesto/sessions"
jq -nc --arg l "$rr_ld" '{title: "repo-builder", role: "build", name: "builder", lanes: true, worker: false, ledger: $l}' > "$HOME/.cache/hefesto/sessions/sid-rr-build-0001.json"
RR_ENV="CLAUDE_CODE_SESSION_ID=sid-rr-build-0001" rr_refused "the signed form from a stage lane" "orchestrator lane" record X-2 --repo security "${rr_sign[@]}"
rm -f "$HOME/.cache/hefesto/sessions/sid-rr-build-0001.json"
rr_refused "--branch beside --repo" "--repo stands alone" record X-2 --repo security --branch b "${rr_sign[@]}"
rr_refused "the same repo" "already filed under fleet" record X-2 --repo fleet "${rr_sign[@]}"
rr_entry X-5 fleet '.phase = "dropped" | .terminal = {at: "2026-12-09T00:00:00Z", by: "Ana"}'
rr_refused "a closed entry" "closed item" record X-5 --repo security "${rr_sign[@]}"
rr_entry X-6 fleet '.owner = {session_name: "build-X-6", role: "implement"}'; rr_act X-6-A1 X-6 merge approved 1
cp "$rr_st/X-6-A1.json" "$rr_t/x6a1.before"
rr_refused "an owned entry" "release the claim first" record X-6 --repo security "${rr_sign[@]}"
cmp -s "$rr_st/X-6-A1.json" "$rr_t/x6a1.before" || { bad "a refused re-file must not consume the approval of X-6-A1 (FR-005)"; x_fail=1; }
rr_entry X-7 fleet; rr_act X-7-A1 X-7 merge taken 1
rr_refused "a taken merge action" "X-7-A1 is taken — stop it first" record X-7 --repo security "${rr_sign[@]}"
# an action file whose .aid would word-split, or names another entry's action file: refused, nothing written there
rr_entry X-10 fleet; rr_act X-10-A1 X-10 merge pending; jq '.aid = "X-10-A1 OP-9-A1"' "$rr_ld/actions/X-10-A1.json" > "$rr_t/a" && mv "$rr_t/a" "$rr_ld/actions/X-10-A1.json"
rr_refused "an action whose .aid holds two ids" "not its own name" record X-10 --repo security "${rr_sign[@]}"
rm -f "$rr_ld/actions/X-10-A1.json"
rr_entry X-11 fleet; rr_entry X-12 fleet; rr_act X-12-A1 X-12 merge pending
rr_act X-11-A1 X-11 merge pending; jq '.aid = "X-12-A1"' "$rr_ld/actions/X-11-A1.json" > "$rr_t/a" && mv "$rr_t/a" "$rr_ld/actions/X-11-A1.json"
rr_refused "an action whose .aid names another entry's action" "not its own name" record X-11 --repo security "${rr_sign[@]}"
# a good approved action sorted BEFORE the bad one: the refusal still writes nothing — no withdrawal, no consumed approval
rr_entry X-13 fleet; rr_act X-13-A1 X-13 merge approved 1; rr_act X-13-A2 X-13 merge pending
jq '.aid = "X-13-A9"' "$rr_ld/actions/X-13-A2.json" > "$rr_t/a" && mv "$rr_t/a" "$rr_ld/actions/X-13-A2.json"
rr_refused "a good approved action, then a file whose .aid is another's" "not its own name" record X-13 --repo security "${rr_sign[@]}"
# two files of the entry with the same .aid: refused, never one action withdrawn twice and the other left open
rr_act X-13-A2 X-13 merge pending; jq '.aid = "X-13-A1"' "$rr_ld/actions/X-13-A2.json" > "$rr_t/a" && mv "$rr_t/a" "$rr_ld/actions/X-13-A2.json"
rr_refused "two action files of the entry with one .aid" "not its own name" record X-13 --repo security "${rr_sign[@]}"
rm -f "$rr_ld/actions/X-13-A1.json" "$rr_ld/actions/X-13-A2.json" "$rr_st/X-13-A1.json"
rr_refused "--repo given twice" "--repo given twice" record X-2 --repo nosuch --repo security "${rr_sign[@]}"
rr_refused "--repo followed by an option, no name" "--repo is empty" record X-2 --repo "${rr_sign[@]}"
printf '{' > "$rr_ld/actions/ZZ-1-A1.json"
rr_refused "an action file that is not valid JSON" "not valid JSON" record X-2 --repo security "${rr_sign[@]}"
rm -f "$rr_ld/actions/ZZ-1-A1.json"
# an empty (0-byte) and a whitespace-only action file: jq reads neither as an error, so each is refused by name (US3 #10)
rr_entry X-14 fleet; : > "$rr_ld/actions/ZZ-1-A2.json"
rr_refused "an empty action file" "ZZ-1-A2.json holds no action (empty)" record X-14 --repo security "${rr_sign[@]}"
printf ' \n' > "$rr_ld/actions/ZZ-1-A2.json"
rr_refused "a whitespace-only action file" "ZZ-1-A2.json holds no action (empty)" record X-14 --repo security "${rr_sign[@]}"
rm -f "$rr_ld/actions/ZZ-1-A2.json"
# a directory or a broken link sorted FIRST among the action files, beside a taken merge action: refused, never read as
# "no actions" and the entry moved (HEF-66 verify round 2, F1 / US3 #10)
rr_entry X-15 fleet; rr_act X-15-A1 X-15 merge taken 1; mkdir "$rr_ld/actions/00-A1.json"
rr_refused "a directory as the first action file" "00-A1.json is not a regular file" record X-15 --repo security "${rr_sign[@]}"
rmdir "$rr_ld/actions/00-A1.json"; ln -s "$rr_t/nosuch" "$rr_ld/actions/00-A1.json"
rr_refused "a broken link as the first action file" "00-A1.json is not a regular file" record X-15 --repo security "${rr_sign[@]}"
rm -f "$rr_ld/actions/00-A1.json" "$rr_ld/actions/X-15-A1.json" "$rr_st/X-15-A1.json"
# a good approved action, then one whose approval record is corrupt or unreadable: refused before the first write —
# X-16-A1 stays approved and its approval unconsumed (HEF-66 verify round 2, F2 / FR-005)
rr_entry X-16 fleet; rr_act X-16-A1 X-16 merge approved 1; rr_act X-16-A2 X-16 merge approved; printf '{' > "$rr_st/X-16-A2.json"
rr_refused "a later action's corrupt approval" "the approval of X-16-A2" record X-16 --repo security "${rr_sign[@]}"
: > "$rr_st/X-16-A2.json"
rr_refused "a later action's empty approval" "the approval of X-16-A2" record X-16 --repo security "${rr_sign[@]}"
if [ "$(id -u)" != 0 ]; then
  jq -n '{aid: "X-16-A2", sha: "abcdef12", by: "Ana"}' > "$rr_st/X-16-A2.json"; chmod 000 "$rr_st/X-16-A2.json"
  rr_refused "a later action's unreadable approval" "the approval of X-16-A2" record X-16 --repo security "${rr_sign[@]}"
  chmod 600 "$rr_st/X-16-A2.json"
fi
printf '{' > "$rr_st/X-16-A2.json"   # left corrupt for M15
# HEF-66 verify round 3: an actions folder it cannot list, an approval store it cannot enter — refused, never read as
# none (F1, F2); an entry whose .prs is malformed — refused before the withdrawal, not after it (F1 of state/spec)
if [ "$(id -u)" != 0 ]; then
  rr_entry X-17 fleet; rr_act X-17-A1 X-17 merge taken 1; chmod 300 "$rr_ld/actions"
  rr_refused "an actions folder it cannot list" "actions is not a folder this user can read" record X-17 --repo security "${rr_sign[@]}"
  chmod 700 "$rr_ld/actions"; rr_act X-17-A1 X-17 merge approved 1; chmod 000 "$rr_st"
  rr_refused "an approval store it cannot enter" "is not a folder this user can read" record X-17 --repo security "${rr_sign[@]}"
  chmod 700 "$rr_st"
  jq -e '.status == "approved"' "$rr_ld/actions/X-17-A1.json" >/dev/null 2>&1 || { bad "X-17-A1 must stay approved after the store refusal (FR-005)"; x_fail=1; }
  rm -f "$rr_ld/actions/X-17-A1.json" "$rr_st/X-17-A1.json"
fi
rr_entry X-18 fleet '.pr = {url: "u"} | .prs = {a: 1}'; rr_act X-18-A1 X-18 merge approved 1
rr_refused "an entry whose .prs is malformed" "is malformed) — nothing written" record X-18 --repo security "${rr_sign[@]}"
# HEF-66 verify round 3 review, B1: a folder the withdrawal writes in that it can read but not write — refused before the
# approval is consumed, never consumed and then refused at the action write (FR-005)
if [ "$(id -u)" != 0 ]; then
  rr_entry X-19 fleet; rr_act X-19-A1 X-19 merge approved 1; chmod 500 "$rr_ld/actions"
  rr_refused "an actions folder it cannot write" "actions is not a folder this user can write" record X-19 --repo security "${rr_sign[@]}"
  chmod 700 "$rr_ld/actions"; chmod 500 "$rr_st"
  rr_refused "an approval store it cannot write" "is not a folder this user can write" record X-19 --repo security "${rr_sign[@]}"
  chmod 700 "$rr_st"
fi
# the in-repo board: no repos map, so --repo is refused there (its own ledger)
rr_in() { (cd "$rr_t/inrepo" && env -u HEFESTO_WORKER -u CLAUDE_CODE_SESSION_ID -u HEFESTO_LAUNCHER -u HEFESTO_TRUSTED_TOP -u HEFESTO_TRUSTED_BOARD \
  -u HEFESTO_LEDGER_DIR bash "$REPO/hooks/ledger.sh" "$@" </dev/null); }
rr_in init X-8 --kind tasks-repo --ref tasks#X-8 >/dev/null 2>&1 || { bad "the in-repo fixture: init must pass"; x_fail=1; }
cp "$(sld "$rr_t/inrepo")/X-8.json" "$rr_t/x8.before"
rr_o="$(rr_in record X-8 --repo security "${rr_sign[@]}" 2>&1)" && { bad "--repo on an in-repo board must be refused (FR-002)"; x_fail=1; }
grep -qF "the board is in-repo" <<<"$rr_o" || { bad "the in-repo refusal must say the board is in-repo — got: $(head -c 300 <<<"$rr_o")"; x_fail=1; }
cmp -s "$(sld "$rr_t/inrepo")/X-8.json" "$rr_t/x8.before" || { bad "the in-repo refusal must leave X-8 byte-identical (FR-005)"; x_fail=1; }
[ "$x_fail" -eq 0 ] && ok "an unknown or empty name, the unsigned and the delegated form, a worker, a stage lane, --branch beside --repo, the same repo, a closed entry, an owned entry (its approval unconsumed), a taken merge action, an action .aid that splits or names another entry's file, an unreadable or empty action file, a directory or broken link as the first action file, a later action's corrupt, empty or unreadable approval, an actions folder or approval store it cannot read or write, a malformed entry and an in-repo board are each refused with their own message, nothing written (ledger-repo-refile/FR-002 ledger-repo-refile/FR-003 ledger-repo-refile/FR-004 ledger-repo-refile/FR-005)"

# --- FR-012: the docs name the form where a person and the orchestrator look for it -----------------------------------------
head_ "ledger-repo-refile: the CHANGELOG, hooks.md, install.md and the orchestrator name the re-file (HEF-66 FR-012)"
x_fail=0
# ledger-repo-refile/FR-012
rr_docs() { # rr_docs <repo root> → one line per doc that does not name the form (empty: all do)
  # [Unreleased] through the release before HEF-66 (10.0.1), never "the next heading": a release cut moves the entry
  # under its own version heading and must not fail its own suite
  local u; u="$(sed -n '/^## \[Unreleased\]/,/^## \[10\.0\.1\]/p' "$1/CHANGELOG.md")"
  { grep -qF 'HEF-66' <<<"$u" && grep -qF -- '--repo <name> --reviewed-by-human' <<<"$u"; } || echo "CHANGELOG.md [Unreleased]: no HEF-66 entry naming the --repo form"
  grep -qF 'record <id> --repo <name>' "$1/docs/hooks.md" && grep -qF 're-record with `--worktree`/`--branch`/`--spec-root`' "$1/docs/hooks.md" \
    || echo "docs/hooks.md: the ledger.sh row does not name record <id> --repo <name> and what it keeps"
  grep -qF 'record --body-file|--body-from-board|--item-kind|--repo' "$1/docs/install.md" || echo "docs/install.md: record's person-only forms do not name --repo"
  grep -qF 'not in this clone' "$1/commands/hef.orchestrate.md" && grep -qF 'record <id> --repo <name> --reviewed-by-human' "$1/commands/hef.orchestrate.md" \
    || echo "commands/hef.orchestrate.md: no re-file option where --merge-sha is refused 'not in this clone'"
}
rr_r="$(rr_docs "$REPO")"
[ -z "$rr_r" ] || { bad "FR-012: $rr_r"; x_fail=1; }
mkdir -p "$rr_t/docmut/docs" "$rr_t/docmut/commands"; cp "$REPO/CHANGELOG.md" "$rr_t/docmut/"; cp "$REPO/docs/hooks.md" "$REPO/docs/install.md" "$rr_t/docmut/docs/"
if mut_begin commands/hef.orchestrate.md "FR-012 the orchestrator's re-file line dropped"; then
  sed 's/record <id> --repo <name> --reviewed-by-human/record <id> --reviewed-by-human/' "$REPO/commands/hef.orchestrate.md" > "$rr_t/docmut/commands/hef.orchestrate.md"
  grep -qF 'hef.orchestrate.md' <<<"$(rr_docs "$rr_t/docmut")" || bad "mutation survived (FR-012): the orchestrator's re-file line dropped, yet the docs check passed"
  mut_end; fi
[ "$x_fail" -eq 0 ] && ok "the CHANGELOG's [Unreleased] names HEF-66, hooks.md names the form and what it keeps, install.md lists --repo among record's person-only forms, the orchestrator offers the re-file when --merge-sha is refused 'not in this clone' (ledger-repo-refile/FR-012)"

# --- SC-004: each guard, mutated, flips its own outcome ----------------------------------------------------------------------
head_ "ledger-repo-refile mutations: every guard of the re-file and each half of the reset (HEF-66 FR-011 SC-004)"
mut_fixture_of smoke-repo-refile.sh
# ledger-repo-refile/FR-011
# suite-tiers: each mutant below is its own registered block; RR_LG is put back inside each block (D11). M12 and M15–M17
# consume the refusal section's fixtures (X-11/X-12, X-16, X-18, X-19), so that section's fixture gates them (--fixture).
rr_mutant() { # rr_mutant <name> <file> <sed program> → RR_LG: a ledger.sh whose <file> is mutated (a temp hooks folder)
  local d="$rr_t/mut-$1" f
  mkdir -p "$d"; for f in "$REPO"/hooks/*; do ln -sf "$f" "$d/${f##*/}"; done
  rm -f "$d/ledger.sh" "$d/$2"; cp "$REPO/hooks/ledger.sh" "$d/ledger.sh"
  sed "$3" "$REPO/hooks/$2" > "$d/$2"
  if cmp -s "$REPO/hooks/$2" "$d/$2"; then   # R0 (the race seam) is a behaviour fixture, outside any block
    if [ -n "$MUT_OPEN" ]; then mut_not_applied "refile mutation $1: the sed matched nothing"; else bad "refile seam $1: the sed matched nothing"; x_fail=1; fi
  fi
  RR_LG="$d/ledger.sh"
}
rr_mut_passes() { # rr_mut_passes <label> <ledger args…> — the mutant's own outcome: the call the real helper refuses passes
  local l="$1"; shift
  RR_O="$(rr "$@" 2>&1)" || bad "mutation survived ($l): the mutant still refused it — got: $(head -c 300 <<<"$RR_O")"
}
mut_helper rr_mut_passes
rr_lcy=ledger-lifecycle.sh
if mut_begin hooks/ledger-lifecycle.sh "M1 the repos-key check removed"; then
  rr_mutant M1 "$rr_lcy" '/^repo_refile()/,/^}/{/\.repos | has/d;}'
  rr_entry X-9 fleet; rr_mut_passes "M1: the repos-key check removed" record X-9 --repo nosuch "${rr_sign[@]}"
  RR_LG=""; mut_end; fi
if mut_begin hooks/ledger-lifecycle.sh "M2 the person gate removed"; then
  rr_mutant M2 "$rr_lcy" '/^repo_refile()/,/^}/{/decider_gate_person_only human:repo record/d;}'
  rr_entry X-9 fleet; rr_mut_passes "M2: the person gate removed" record X-9 --repo security
  RR_LG=""; mut_end; fi
if mut_begin hooks/ledger-autonomy.sh "M3 the worker check removed"; then
  rr_mutant M3 ledger-autonomy.sh '/^decider_gate_person_only()/,/^}/s/am_not_worker "\$2"; //'
  rr_entry X-9 fleet; RR_ENV="HEFESTO_WORKER=1" rr_mut_passes "M3: the worker check removed" record X-9 --repo security "${rr_sign[@]}"
  RR_LG=""; mut_end; fi
if mut_begin hooks/ledger-lifecycle.sh "M4 the verified-head reset removed"; then
  rr_mutant M4 "$rr_lcy" 's/"\$(am_vh_clear_jq)"/"."/'
  rr_entry X-9 fleet "$rr_pr"; rr_mut_passes "M4: the verified-head reset removed" record X-9 --repo security "${rr_sign[@]}"
  jq -e '.pr.verified_head' "$rr_ld/X-9.json" >/dev/null 2>&1 || bad "mutation survived (M4): verified_head was cleared without am_vh_clear_jq"
  RR_LG=""; mut_end; fi
if mut_begin hooks/ledger-lifecycle.sh "M5 the withdrawal removed"; then
  rr_mutant M5 "$rr_lcy" '/^repo_refile()/,/^}/s/^  w=\$(refile_withdraw_merges .*$/  w=""/'
  rr_entry X-9 fleet; rr_act X-9-A1 X-9 merge approved 1; rr_mut_passes "M5: the withdrawal removed" record X-9 --repo security "${rr_sign[@]}"
  jq -e '.status == "approved"' "$rr_ld/actions/X-9-A1.json" >/dev/null 2>&1 || bad "mutation survived (M5): X-9-A1 was withdrawn without refile_withdraw_merges"
  rm -f "$rr_ld/actions/X-9-A1.json" "$rr_st/X-9-A1.json"
  RR_LG=""; mut_end; fi
if mut_begin hooks/ledger-lifecycle.sh "M6 the owner check removed"; then
  rr_mutant M6 "$rr_lcy" '/^refile_preconditions()/,/^}/{/\.owner == null/d;}'
  rr_entry X-9 fleet '.owner = {session_name: "build-X-9", role: "implement"}'; rr_mut_passes "M6: the owner check removed" record X-9 --repo security "${rr_sign[@]}"
  RR_LG=""; mut_end; fi
if mut_begin hooks/ledger-lifecycle.sh "M7 the taken precondition removed"; then
  rr_mutant M7 "$rr_lcy" '/^refile_preconditions()/,/^}/{/is taken — stop it first/d;}'
  rr_entry X-9 fleet; rr_act X-9-A1 X-9 merge taken 1
  RR_O="$(rr record X-9 --repo security "${rr_sign[@]}" 2>&1)" && bad "M7: with the taken precondition gone, the post-write re-read must still exit non-zero"
  [ "$(jq -r .repo "$rr_ld/X-9.json")" = security ] || bad "mutation survived (M7): the entry with a taken merge action did not move"
  grep -qF "X-9-A1" <<<"$RR_O" && grep -qF "action stop" <<<"$RR_O" || bad "M7: the post-write re-read must name the taken aid and action stop — got: $(head -c 300 <<<"$RR_O")"
  rm -f "$rr_ld/actions/X-9-A1.json" "$rr_st/X-9-A1.json"
  RR_LG=""; mut_end; fi
if mut_begin hooks/ledger-lifecycle.sh "M11 the precondition and the post-write re-read both removed"; then
  rr_mutant M11 "$rr_lcy" '/^refile_preconditions()/,/^}/{/is taken — stop it first/d;};/^repo_refile()/,/^}/{/taken meanwhile/d;}'
  rr_entry X-9 fleet; rr_act X-9-A1 X-9 merge taken 1   # the taken merge action M7 used to leave behind, made here (D11)
  rr_mut_passes "M11: the precondition and the post-write re-read both removed" record X-9 --repo security "${rr_sign[@]}"
  rm -f "$rr_ld/actions/X-9-A1.json" "$rr_st/X-9-A1.json"
  RR_LG=""; mut_end; fi
if mut_begin hooks/ledger-lifecycle.sh "M8 the standalone (--branch) check removed"; then
  rr_mutant M8 "$rr_lcy" '/^repo_refile()/,/^}/{/^  refile_args_ok "\$@"$/d;}'
  rr_entry X-9 fleet; rr_mut_passes "M8: the standalone check removed" record X-9 --repo security --branch b "${rr_sign[@]}"
  RR_LG=""; mut_end; fi
if mut_begin hooks/ledger-lifecycle.sh "M9 the same-repo check removed"; then
  rr_mutant M9 "$rr_lcy" '/^refile_preconditions()/,/^}/{/already filed under/d;}'
  rr_entry X-9 fleet; rr_mut_passes "M9: the same-repo check removed" record X-9 --repo fleet "${rr_sign[@]}"
  RR_LG=""; mut_end; fi
if mut_begin --fixture "ledger-repo-refile: every refusal names its problem and writes nothing (HEF-66 FR-002 FR-003 FR-004 FR-005 SC-002)" hooks/ledger-lifecycle.sh "M12 the .aid-is-its-file check removed"; then
  rr_mutant M12 "$rr_lcy" '/^refile_merge_actions()/,/^}/{/not its own name/d;}'
  rr_mut_passes "M12: the .aid-is-its-file check removed" record X-11 --repo security "${rr_sign[@]}"
  jq -e '.status == "withdrawn"' "$rr_ld/actions/X-12-A1.json" >/dev/null 2>&1 || bad "mutation survived (M12): X-12-A1 was not withdrawn through X-11-A1's .aid"
  rm -f "$rr_ld/actions/X-11-A1.json" "$rr_ld/actions/X-12-A1.json"
  RR_LG=""; mut_end; fi
if mut_begin hooks/ledger-lifecycle.sh "M13 the empty-action-file check removed"; then
  rr_mutant M13 "$rr_lcy" '/^refile_merge_actions()/,/^}/{/holds no action (empty)/d;}'
  rr_entry X-9 fleet; : > "$rr_ld/actions/ZZ-1-A2.json"
  rr_mut_passes "M13: the empty-action-file check removed" record X-9 --repo security "${rr_sign[@]}"
  rm -f "$rr_ld/actions/ZZ-1-A2.json"
  RR_LG=""; mut_end; fi
if mut_begin hooks/ledger-lifecycle.sh "M10 the .entry filter dropped, the glob back"; then
  rr_mutant M10 "$rr_lcy" '/^refile_merge_actions()/,/^}/{s/"\$DIR"\/actions\/\*\.json/"$DIR"\/actions\/"$1"-A*.json/;s/\.entry == \$id and //;}'
  rr_entry X-9 fleet; rr_entry X-9-A7 fleet; rr_act X-9-A7-A1 X-9-A7 merge pending
  rr_mut_passes "M10: the .entry filter dropped, the glob back" record X-9 --repo security "${rr_sign[@]}"
  jq -e '.status == "withdrawn"' "$rr_ld/actions/X-9-A7-A1.json" >/dev/null 2>&1 || bad "mutation survived (M10): X-9-A7's action was not withdrawn by the glob"
  RR_LG=""; mut_end; fi
if mut_begin hooks/ledger-lifecycle.sh "M14 the first-match test back to -f"; then
  rr_mutant M14 "$rr_lcy" '/^refile_merge_actions()/,/^}/s/^  \[ -e "\$3" \] || \[ -L "\$3" \] || return 0$/  [ -f "${3:-}" ] || return 0/'
  rr_entry X-9 fleet; rr_act X-9-A1 X-9 merge taken 1; mkdir "$rr_ld/actions/00-A1.json"
  rr_mut_passes "M14: the first-match test back to -f" record X-9 --repo security "${rr_sign[@]}"
  rmdir "$rr_ld/actions/00-A1.json"; rm -f "$rr_ld/actions/X-9-A1.json" "$rr_st/X-9-A1.json"
  RR_LG=""; mut_end; fi
if mut_begin --fixture "ledger-repo-refile: every refusal names its problem and writes nothing (HEF-66 FR-002 FR-003 FR-004 FR-005 SC-002)" hooks/ledger-lifecycle.sh "M15 the approvals check moved after the write"; then
  rr_mutant M15 "$rr_lcy" '/^refile_withdraw_merges()/,/^}/{/refile_approvals_ok/d;}'
  RR_O="$(rr record X-16 --repo security "${rr_sign[@]}" 2>&1)" && bad "M15: the corrupt approval must still end the re-file non-zero"
  jq -e '.status == "withdrawn"' "$rr_ld/actions/X-16-A1.json" >/dev/null 2>&1 || bad "mutation survived (M15): X-16-A1 was not withdrawn before X-16-A2's corrupt approval refused"
  RR_LG=""; mut_end; fi
if mut_begin --fixture "ledger-repo-refile: every refusal names its problem and writes nothing (HEF-66 FR-002 FR-003 FR-004 FR-005 SC-002)" hooks/ledger-lifecycle.sh "M16 the entry-build check moved after the write"; then
  rr_mutant M16 "$rr_lcy" '/^refile_preconditions()/,/^}/{/refile_entry_build/d;/is malformed/d;}'
  RR_O="$(rr record X-18 --repo security "${rr_sign[@]}" 2>&1)" && bad "M16: the malformed entry must still end the re-file non-zero"
  jq -e '.status == "withdrawn"' "$rr_ld/actions/X-18-A1.json" >/dev/null 2>&1 || bad "mutation survived (M16): X-18-A1 was not withdrawn before the entry build refused"
  RR_LG=""; mut_end; fi
if mut_begin --fixture "ledger-repo-refile: every refusal names its problem and writes nothing (HEF-66 FR-002 FR-003 FR-004 FR-005 SC-002)" hooks/ledger-lifecycle.sh "M17 the writable check moved after the write"; then
  if [ "$(id -u)" = 0 ]; then mut_skip "a folder root cannot write (root writes a mode-500 folder; X-19 is not built as root)"
  else
    rr_mutant M17 "$rr_lcy" '/^refile_withdraw_merges()/,/^}/{/refile_writable_ok/d;}'
    chmod 500 "$rr_ld/actions"
    RR_O="$(rr record X-19 --repo security "${rr_sign[@]}" 2>&1)" && bad "M17: the read-only actions folder must still end the re-file non-zero"
    chmod 700 "$rr_ld/actions"
    jq -e '.consumed_at | length > 0' "$rr_st/X-19-A1.json" >/dev/null 2>&1 || bad "mutation survived (M17): X-19-A1's approval was not consumed before the action write refused"
  fi
  RR_LG=""; mut_end; fi
RR_LG=""

# --- approve racing the re-file (HEF-66 verify round 3 review, B2 B3) ----------------------------------------------------------
head_ "ledger-repo-refile: an approve racing the re-file never re-approves a withdrawn action (HEF-66 FR-005 FR-008 FR-011)"
x_fail=0
# ledger-repo-refile/FR-008 ledger-repo-refile/FR-011
printf '%s\n' '{"title": "a deploy step", "steps": ["run it"]}' > "$rr_t/sc.json"
cat > "$rr_t/race.sh" <<'EOF'
jq '.status = "withdrawn"' "$1" > "$1.t" && mv "$1.t" "$1"
EOF
rr_req() { # rr_req <entry> → a pending non-merge action <entry>-A1 drafted by request; RR_S, its hash
  rr_entry "$1" fleet
  RR_O="$(rr request "$1" --to deployer --scope-file "$rr_t/sc.json" 2>&1)" || { bad "the approve fixture: request $1 must pass — got: $(head -c 300 <<<"$RR_O")"; x_fail=1; }
  RR_S="$(jq -r .sha256 "$rr_ld/actions/$1-A1.json")"
}
rr_appr=(--to deployer --title "a deploy step" "${rr_sign[@]}")
# the re-file's withdrawal lands between approve's first read and its writes: RR_RACE runs there, in a copy of the helper
# whose only change is that hook (R0) — the real guard refuses; with the guard removed (M18) the withdrawn action is approved
rr_race_sed='/^  claim_lock "approve /i\
  [ -z "${RR_RACE:-}" ] || bash "$RR_RACE" "$(action_file "$AID")"
'
rr_mutant R0 ledger-actions.sh "$rr_race_sed"
rr_req X-20
RR_O="$(RR_ENV="RR_RACE=$rr_t/race.sh" rr approve X-20-A1 --sha "$RR_S" "${rr_appr[@]}" 2>&1)" && { bad "an approve whose action was withdrawn meanwhile must be refused"; x_fail=1; }
grep -qF "it changed while it was checked (now withdrawn)" <<<"$RR_O" || { bad "the racing approve's refusal must name the change — got: $(head -c 300 <<<"$RR_O")"; x_fail=1; }
[ ! -e "$rr_st/X-20-A1.json" ] || { bad "an approve refused after a withdrawal must write no approval (FR-005)"; x_fail=1; }
jq -e '.status == "withdrawn"' "$rr_ld/actions/X-20-A1.json" >/dev/null 2>&1 || { bad "the racing approve must leave X-20-A1 withdrawn — got $(jq -c .status "$rr_ld/actions/X-20-A1.json")"; x_fail=1; }
if mut_begin hooks/ledger-actions.sh "M18 approve's status re-read removed"; then
  rr_mutant M18 ledger-actions.sh "$rr_race_sed"'/^approve_action()/,/^}/{/= pending \] \\$/d;/changed while it was checked/d;}'
  rr_req X-21
  RR_ENV="RR_RACE=$rr_t/race.sh" rr_mut_passes "M18: approve's status re-read removed" approve X-21-A1 --sha "$RR_S" "${rr_appr[@]}"
  jq -e '.status == "approved"' "$rr_ld/actions/X-21-A1.json" >/dev/null 2>&1 || bad "mutation survived (M18): the withdrawn X-21-A1 was not re-approved without the re-read"
  RR_LG=""; mut_end; fi
# the re-read and the writes sit under the claim lock the re-file holds across its withdrawal (B2): while it is held,
# approve waits, then is refused and writes nothing; with the lock removed (M19) it approves under a running re-file
RR_LG=""; rr_req X-22; mkdir "$rr_ld/.claim.lock"
rr_refused "an approve while a re-file holds the claim lock" "is held" approve X-22-A1 --sha "$RR_S" "${rr_appr[@]}"
if mut_begin hooks/ledger-actions.sh "M19 approve's claim lock removed"; then
  rr_mutant M19 ledger-actions.sh '/^approve_action()/,/^}/{/claim_lock "approve/d;}'
  mkdir -p "$rr_ld/.claim.lock"
  rr_mut_passes "M19: approve's claim lock removed" approve X-22-A1 --sha "$RR_S" "${rr_appr[@]}"
  RR_LG=""; mut_end; fi
rmdir "$rr_ld/.claim.lock" 2>/dev/null   # outside the block: it also frees the lock the behaviour check above made (D11)
# the re-file's own side of that lock (HEF-66 verify round 4, B1): while a claim, a forward or an approve holds it, the
# re-file waits, then is refused as `ledger record <id> --repo` with nothing written — no withdrawal, no consumed approval,
# no move; with its claim_lock removed (M20) it re-files under the held lock
RR_LG=""; rr_entry X-23 fleet "$rr_pr"; rr_act X-23-A1 X-23 merge approved 1; mkdir "$rr_ld/.claim.lock"
rr_refused "a re-file while another writer holds the claim lock" "ledger record X-23 --repo: $rr_ld/.claim.lock is held" record X-23 --repo security "${rr_sign[@]}"
[ -d "$rr_ld/.claim.lock" ] || { bad "a re-file refused on a held lock must leave that lock to its holder"; x_fail=1; }
if mut_begin hooks/ledger-lifecycle.sh "M20 the re-file's claim lock removed"; then
  rr_mutant M20 "$rr_lcy" '/^repo_refile()/,/^}/s/^  claim_lock "record \$ID --repo"; /  /'
  mkdir -p "$rr_ld/.claim.lock"
  rr_mut_passes "M20: the re-file's claim lock removed" record X-23 --repo security "${rr_sign[@]}"
  [ "$(jq -r .repo "$rr_ld/X-23.json")" = security ] || bad "mutation survived (M20): X-23 did not move under the held lock without claim_lock"
  RR_LG=""; mut_end; fi
rmdir "$rr_ld/.claim.lock" 2>/dev/null   # outside the block: it also frees the lock the behaviour check above made (D11)
RR_LG=""
[ "$x_fail" -eq 0 ] && ok "approve re-reads the status under the claim lock: a withdrawal that landed after its first read is refused with nothing written, and it waits out a held lock then refuses; the re-file waits out a held lock then refuses as 'ledger record <id> --repo', nothing written (ledger-repo-refile/FR-008 ledger-repo-refile/FR-011)"
rm -rf "$rr_t"
