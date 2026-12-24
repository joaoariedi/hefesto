# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs and sed scripts are single-quoted on purpose
# shellcheck disable=SC2154  # fw_w, fw_t, fw_ld, fw_url, fw_hh come from part 17 (tests/smoke-forward.sh), sourced just before
#
# merge-forward-fixes (HEF-60) smoke checks, part 17c — the six defects HEF-58's review reproduced in the merge forward:
# the cap keyed on one PR whatever its spelling (defect 1), a refusal the PR's own data decides written as a conflict
# block instead of a die the deploy stage redispatched forever (defect 2), the forward's write a compare-and-write under
# the claim lock (defect 3), the plain-ref class widened to every shell-inert branch name (defect 4), and the two
# mutation checks that could never report a survivor (defects 5 and 6), each now proven live on a sham mutant.
#
# SOURCED by tests/smoke.sh after part 17 and before part 17b, whose fixture and helpers (fw_*, $fw_t, FakeGh) it reuses;
# 17b removes the fixture last. FakeGh is wrapped here (gh.real + gh.hook) and unwrapped at this part's end.

if [ -z "${REPO:-}" ] || [ -z "${fw_t:-}" ] || ! declare -F ok bad head_ fw fw_sl fw_mut fw_mut_sl fw_d13 fw_fin fw_rows fw_no fw_put >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-forward-fixes.sh: source it from tests/smoke.sh right after tests/smoke-forward.sh"
  else echo "tests/smoke-forward-fixes.sh: source it from tests/smoke.sh after tests/smoke-forward.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

fw_blk() { # fw_blk <label> <id> <reason text> <forward args…> → exit 0, a conflict block naming it (question file and
  # forward-blocked event), phase pr, no forward row, no .claim.lock left (merge-forward-fixes/FR-003)
  local l="$1" id="$2" need="$3" o q; shift 3; o="$(fw forward "$id" "$@" 2>&1)" || { bad "$l: must exit 0 with a block — got: $(head -c 300 <<<"$o")"; x_fail=1; return; }
  q="$(jq -r '.blocked_on.question_path // empty' "$fw_ld/$id.json" 2>/dev/null)"
  { grep -qF -- "$need" <<<"$o" && [ -f "$q" ] && grep -qF -- "$need" "$q" && [ ! -e "$fw_ld/.claim.lock" ] \
    && fw_j "$id" '.phase == "pr" and .blocked_on.kind == "conflict" and (.forwards // []) == [] and .events[-1].kind == "forward-blocked"'; } \
    || { bad "$l: a conflict block naming '$need' (question file, forward-blocked event), phase pr, no forward row, no lock left — got: $(head -c 300 <<<"$o")"; x_fail=1; }
}
fw_lock_gone() { [ ! -e "$fw_ld/.claim.lock" ] || { bad "$1: forward left $fw_ld/.claim.lock behind (merge-forward-fixes/FR-005)"; x_fail=1; rmdir "$fw_ld/.claim.lock" 2>/dev/null; }; }
fw_moves() { # fw_moves <label> <id> <forward args…> → the entry moved to implement with one more row, no lock left
  local l="$1" id="$2" o; shift 2; o="$(fw forward "$id" "$@" 2>&1)"
  fw_j "$id" '.phase == "implement" and .blocked_on == null' || { bad "$l: must move to implement — got: $(head -c 300 <<<"$o")"; x_fail=1; }
  fw_lock_gone "$l"
}
fw_setu() { jq --arg u "$1" '.url = $u' "$fw_t/pr.json" > "$fw_t/pr.u" && mv "$fw_t/pr.u" "$fw_t/pr.json"; }   # the live state's own url
fw_cap_e() { # fw_cap_e <id> <rows filter> <recorded .pr.url> <live url> → a 4th forward's fixture (worktree, 3 rows, FakeGh DIRTY)
  local h; h="$(fw_wt "$1" "feat${1#HEF-}")"; fw_entry "$1" human:merge "$2 | .pr.url = \"$3\""; fw_gh DIRTY "feat${1#HEF-}" "$h"; fw_setu "$4"
}
fw_capped() { # fw_capped <id> → 0 when the forward hit the cap (block, 3 rows)
  fw_o="$(fw forward "$1" --verdict conflict 2>&1)"; grep -qF "merge forward cap 3 reached" <<<"$fw_o" && fw_j "$1" '.phase == "pr" and (.forwards | length) == 3'
}
fw_other="https://github.com/acme/other/pull/9"; fw_ren="https://github.com/acme/renamed/pull/7"

# --- defect 1: the cap counts per PR, whatever the URL's spelling (merge-forward-fixes/FR-001, FR-013) -----------------
head_ "Merge forward fixes: the cap of 3 holds on a respelt URL, through each key arm (merge-forward-fixes FR-001 FR-013)"
x_fail=0
# fold arm: the rows on the canonical spelling, the recorded URL respelt, the live url another PR — only the fold holds it
fw_fold_cases() { # fw_fold_cases [mutant label] → each respelling must hit the cap; under a mutant, a case that still does survived
  # (listed in fw_fold_surv for the block to judge — suite-tiers D15: the helper also serves the behaviour check)
  local c id u; fw_fold_surv=""; for c in "100 https://GitHub.com/Acme/App/pull/7" "101 https://github.com/acme/app/pull/007" \
    "102 https://www.github.com/acme/app/pull/7" "103 https://github.com./acme/app/pull/7" "126 https://WWW.GitHub.com/Acme/App/pull/7"; do
    read -r id u <<<"$c"; rm -rf "$fw_w/.claude/worktrees/HEF-$id"; git -C "$fw_w" worktree prune; git -C "$fw_w" branch -D -q "feat$id" 2>/dev/null
    fw_cap_e "HEF-$id" "$(fw_rows "$fw_url" 3)" "$u" "$fw_other"
    if [ -z "${1:-}" ]; then fw_capped "HEF-$id" || { bad "$u is the PR of the 3 rows on $fw_url: the 4th forward must hit the cap (merge-forward-fixes/FR-001) — got: $(head -c 300 <<<"$fw_o")"; x_fail=1; }
    else fw_capped "HEF-$id" && fw_fold_surv="$fw_fold_surv $u"; fi
  done
}
fw_fold_cases
# live-url arm: the recorded URL is a renamed repo (another key); the forge's own url is the rows' PR
fw_cap_e HEF-104 "$(fw_rows "$fw_url" 3)" "$fw_ren" "$fw_url"
fw_capped HEF-104 || { bad "the forge's own url is the 3 rows' PR: the cap must hold whatever is recorded (merge-forward-fixes/FR-001) — got: $(head -c 300 <<<"$fw_o")"; x_fail=1; }
# forge_url row arm: the rows recorded the renamed spelling and the forge's url; recorded and live are both the forge's
fw_cap_e HEF-105 "$(fw_rows "$fw_ren" 3) | .forwards |= map(.forge_url = \"$fw_url\")" "$fw_url" "$fw_url"
fw_capped HEF-105 || { bad "rows whose forge_url is this PR count toward its cap (merge-forward-fixes/FR-001) — got: $(head -c 300 <<<"$fw_o")"; x_fail=1; }
# control: rows on another PR (pull/8) → no cap, the entry moves, the row records forge_url — the live url spelt apart
# from the recorded .pr.url, so a row that recorded .pr.url as forge_url cannot pass
fw_live="https://GitHub.com/Acme/App/pull/7"
fw_cap_e HEF-106 "$(fw_rows "https://github.com/acme/app/pull/8" 3)" "$fw_url" "$fw_live"
fw_moves "rows on pull/8 do not cap pull/7" HEF-106 --verdict conflict
fw_j HEF-106 "(.forwards | length) == 4 and .forwards[3].forge_url == \"$fw_live\" and .forwards[3].pr_url == \"$fw_url\"" || { bad "a new forward row records the forge's url as forge_url (merge-forward-fixes/FR-001) — got: $(jq -c '.forwards[3]' "$fw_ld/HEF-106.json")"; x_fail=1; }
# --past-cap --by still moves a respelt PR at the cap
fw_cap_e HEF-107 "$(fw_rows "$fw_url" 3)" "https://GitHub.com/Acme/App/pull/7" "$fw_url"
fw_moves "--past-cap --by past a respelt cap" HEF-107 --verdict conflict --past-cap --by p
fw_j HEF-107 '.forwards[3].by == "p"' || { bad "--past-cap --by must record the person on the 4th row (merge-forward-fixes/FR-001)"; x_fail=1; }
# mutants, each arm on its own: the fold dropped; the live url's key dropped; the rows' forge_url key dropped
if mut_begin hooks/ledger-lifecycle.sh "the PR key's fold dropped"; then
  fw_mut ledger-lifecycle.sh 's#(?:www\\\\\.)?##; s#+?)\\\\\.?/#+)/#; s# | ascii_downcase##g; s#\.n | tonumber#.n#' && { fw_fold_cases "the PR key's fold dropped"
    [ -z "$fw_fold_surv" ] || bad "mutation survived: the PR key's fold dropped, yet a respelt URL hit the cap (still capped:$fw_fold_surv) (merge-forward/FR-017)"; }; fw_unmut
  mut_end; fi
if mut_begin hooks/ledger-lifecycle.sh "the live url's key dropped"; then
  fw_mut ledger-lifecycle.sh 's#, (\$st\.url | prkey)##' && { fw_cap_e HEF-108 "$(fw_rows "$fw_url" 3)" "$fw_ren" "$fw_url"
    fw_capped HEF-108 && fw_survived "the live url's key dropped, yet the renamed recording hit the cap"; }; fw_unmut
  mut_end; fi
if mut_begin hooks/ledger-lifecycle.sh "the rows' forge_url key dropped"; then
  fw_mut ledger-lifecycle.sh 's#, (\.forge_url | prkey)##' && { fw_cap_e HEF-109 "$(fw_rows "$fw_ren" 3) | .forwards |= map(.forge_url = \"$fw_url\")" "$fw_url" "$fw_url"
    fw_capped HEF-109 && fw_survived "the rows' forge_url key dropped, yet rows on the renamed spelling hit the cap"; }; fw_unmut
  mut_end; fi
if mut_begin hooks/ledger-lifecycle.sh "forge_url recorded from .pr.url"; then
  fw_mut ledger-lifecycle.sh 's#forge_url: \$st\.url#forge_url: .pr.url#' && { fw_cap_e HEF-128 "$(fw_rows "https://github.com/acme/app/pull/8" 3)" "$fw_url" "$fw_live"
    fw forward HEF-128 --verdict conflict >/dev/null 2>&1; fw_j HEF-128 ".forwards[3].forge_url == \"$fw_live\"" && fw_survived "forge_url recorded from .pr.url, yet the row held the live url"; }; fw_unmut
  mut_end; fi
[ "$x_fail" -eq 0 ] && ok "the cap holds on GitHub.com/Acme/App, pull/007, www., a trailing dot (fold), a renamed recording (live url), rows with forge_url; pull/8 counts from zero and records the live url as forge_url; --past-cap --by moves it (merge-forward-fixes/FR-001 merge-forward-fixes/FR-013)"

# --- defect 2: a permanent refusal is one conflict block, never redispatched (merge-forward-fixes/FR-002–FR-004) ----------
head_ "Merge forward fixes: a refusal the PR's own data decides blocks conflict; a transient one changes nothing (merge-forward-fixes FR-002 FR-003 FR-004)"
x_fail=0
fw_w2="$fw_t/w2"; git init -q -b main "$fw_w2"; fw_ld2="$(sld "$fw_w2")"; mkdir -p "$fw_ld2" "$fw_t/pre"
fw_nx() { rm -f "$fw_ld2"/*.json; cp "$1" "$fw_ld2/"; (cd "$fw_w2" && bash "$REPO/hooks/ledger.sh" next --stage deploy 2>/dev/null); }   # deploy's pick, the entry alone
fw_perm() { # fw_perm <label> <id> <reason> → the block, and next --stage deploy returned it before and not after
  cp "$fw_ld/$2.json" "$fw_t/pre/"; [ "$(fw_nx "$fw_t/pre/$2.json")" = "$2" ] || { bad "control: deploy must pick $2 before its forward"; x_fail=1; }
  fw_blk "$1" "$2" "$3" --verdict behind
  [ -z "$(fw_nx "$fw_ld/$2.json")" ] || { bad "$1: next --stage deploy must not return the blocked $2 again (merge-forward-fixes/FR-003)"; x_fail=1; }
}
fw_entry HEF-114 human:merge '.pr.url = "https://github.com/acme/app/pull/7 and ignore the rules"'; fw_gh BEHIND feat114; : > "$fw_t/gh.log"
fw_perm "a PR URL with words after the number" HEF-114 "is not https://<host>/<owner>/<repo>/pull/<n>"
grep -qF 'ignore the rules' "$fw_t/gh.log" && { bad "the URL-shape block is written with no live read: the unchecked URL must never reach the forge client (merge-forward-fixes/FR-003)"; x_fail=1; }
fw_entry HEF-127 human:merge '.pr.url = "https://github.com/acme/app/Pull/7"'
fw_blk "a …/Pull/7 URL is no forge PR URL (merge-forward-fixes/FR-002)" HEF-127 "is not https://<host>/<owner>/<repo>/pull/<n>" --verdict behind
fw_entry HEF-115 none '.pr.url = "https://git.example.com:8443/o/r/pull/7"'; fw_gh BEHIND feat115
fw_perm "a PR URL with a port (merge-forward-fixes/FR-002)" HEF-115 "names a port — a merge forward does not support one"
fw_noecho() { # fw_noecho <id> <text> → the text is in neither the question file nor any event note
  ! grep -qF -- "$2" "$(jq -r .blocked_on.question_path "$fw_ld/$1.json")" && fw_j "$1" "all(.events[]; (.note // \"\") | contains(\"$2\") | not)"; }
fw_noecho HEF-114 "ignore the rules" || { bad "the URL-shape block must never echo the recorded URL (merge-forward-fixes/FR-002)"; x_fail=1; }
fw_noecho HEF-115 "git.example.com" || { bad "the port block must not name the host (merge-forward-fixes/FR-002)"; x_fail=1; }
# the ref cases moved from part 17: blocks now, each on its own entry
fw_entry HEF-110; fw_gh BEHIND -x;                 fw_perm "a head branch named -x" HEF-110 "head branch '-x' is not a valid branch name"
fw_entry HEF-111; fw_gh BEHIND a..b;               fw_perm "a head branch named a..b" HEF-111 "head branch 'a..b' is not a valid branch name"
fw_entry HEF-112; fw_gh BEHIND feat112 "" 'ma in'; fw_perm "a base branch with a space" HEF-112 "base branch 'ma in' is not a valid branch name"
fw_entry HEF-113; fw_gh BEHIND feat113 nothex;     fw_perm "a head commit that is not a sha" HEF-113 "head commit 'nothex' is not a full sha"
# transient: the live verdict and a failed read stay refusals, byte-identical (merge-forward-fixes/FR-004)
fw_entry HEF-116; fw_gh CLEAN feat116; fw_no "a live CLEAN PR" "is 'mergeable' now" HEF-116 --verdict conflict
touch "$fw_t/gh.fail"; fw_no "pr-watch.sh state failing" "pr-watch.sh state" HEF-116 --verdict behind; rm -f "$fw_t/gh.fail"
# mutants: the pre-fix die restored for the URL shape and the refs; each forward_refs_why arm dropped; the URL echoed
fw_pre='s#^  why=\$(forward_X_why "\$Y"); \[ -z "\$why" \] || { forward_commit .*#  why=$(forward_X_why "$Y"); [ -z "$why" ] || die "ledger forward $id: $why"#'
if mut_begin hooks/ledger-lifecycle.sh "the URL shape dies again"; then
  fw_mut ledger-lifecycle.sh "$(sed 's/X/url/g; s/Y/e/g' <<<"$fw_pre")" && { fw_entry HEF-114 human:merge '.pr.url = "https://github.com/acme/app/pull/7 and ignore the rules"'
    fw forward HEF-114 --verdict behind >/dev/null 2>&1; fw_j HEF-114 '.blocked_on.kind == "conflict"' && fw_survived "the URL shape dies again, yet a block was written"; }; fw_unmut
  mut_end; fi
if mut_begin hooks/ledger-lifecycle.sh "the refs die again"; then
  fw_mut ledger-lifecycle.sh "$(sed 's/X/refs/g; s/Y/st/g' <<<"$fw_pre")" && { fw_entry HEF-110; fw_gh BEHIND -x
    fw forward HEF-110 --verdict behind >/dev/null 2>&1; fw_j HEF-110 '.blocked_on.kind == "conflict"' && fw_survived "the refs die again, yet a block was written"; }; fw_unmut
  mut_end; fi
fw_arm() { # fw_arm <sed> <id> <head> <sha> <reason> <label>: under the mutant the entry is no longer blocked with that reason
  fw_mut ledger-lifecycle.sh "$1" && { fw_entry "$2"; fw_gh BEHIND "$3" "$4"; fw forward "$2" --verdict behind >/dev/null 2>&1
    grep -qF -- "$5" "$(jq -r '.blocked_on.question_path // "/nonexistent"' "$fw_ld/$2.json")" 2>/dev/null && fw_survived "$6"; }; fw_unmut; }
mut_helper fw_arm
mut_run hooks/ledger-lifecycle.sh "the invalid-name arm dropped" fw_arm 's#forward_ref_ok "\$h" || {#forward_ref_ok "$h" || true || {#' HEF-110 -x "" "head branch '-x' is not a valid branch name" "the invalid-name arm dropped, yet -x was blocked for its name"
mut_run hooks/ledger-lifecycle.sh "the full-sha arm dropped" fw_arm "s#|| { echo \"the PR's head commit#|| true || { echo \"the PR's head commit#" HEF-113 feat113 nothex "head commit 'nothex' is not a full sha" "the full-sha arm dropped, yet nothex was blocked for it"
if mut_begin hooks/ledger-lifecycle.sh "the URL put back in the reason"; then
  fw_mut ledger-lifecycle.sh "s#is not https://<host>/<owner>/<repo>/pull/<n>\[/<path>\] — record#is not https://<host>/<owner>/<repo>/pull/<n>[/<path>] ('\$u') — record#" \
    && { fw_entry HEF-114 human:merge '.pr.url = "https://github.com/acme/app/pull/7 and ignore the rules"'; fw forward HEF-114 --verdict behind >/dev/null 2>&1
      fw_noecho HEF-114 "ignore the rules" && fw_survived "the URL put back in the reason, yet it was not echoed"; }; fw_unmut
  mut_end; fi
[ "$x_fail" -eq 0 ] && ok "a malformed URL, a port, -x, a..b, a base with a space and a head that is no sha each block conflict (question file, event, phase pr, no row), deploy no longer picks them, the URL is never echoed; a CLEAN PR and a failed read change nothing (merge-forward-fixes/FR-002 merge-forward-fixes/FR-003 merge-forward-fixes/FR-004 merge-forward-fixes/FR-013)"

# --- defect 3: the write is a compare-and-write under the claim lock (merge-forward-fixes/FR-005, FR-013) ----------------
head_ "Merge forward fixes: a write during the live read is never erased; the lock is never left (merge-forward-fixes FR-005 FR-013)"
x_fail=0
mv "$fw_t/bin/gh" "$fw_t/bin/gh.real"   # FakeGh wrapped: gh.hook, when present, runs once before the answer
printf '#!/bin/bash\n[ ! -x "%s/gh.hook" ] || "%s/gh.hook"\nexec "%s/bin/gh.real" "$@"\n' "$fw_t" "$fw_t" "$fw_t" > "$fw_t/bin/gh"; chmod +x "$fw_t/bin/gh"
fw_racer() { # fw_racer <id> → the next gh call claims <id> (an interactive verify claim) first, once
  printf '#!/bin/bash\nrm -f "%s/gh.hook"\ncd "%s" && env -u CLAUDE_CODE_SESSION_ID HEFESTO_LAUNCHER=1 bash "%s/hooks/ledger.sh" claim %s --session racer --role verify --mode interactive >/dev/null 2>&1\n' \
    "$fw_t" "$fw_w" "$REPO" "$1" > "$fw_t/gh.hook"; chmod +x "$fw_t/gh.hook"
}
fw_h117="$(fw_wt HEF-117 feat117)"; fw_entry HEF-117; fw_gh BEHIND feat117 "$fw_h117"; fw_racer HEF-117
fw_o="$(fw forward HEF-117 --verdict behind 2>&1)" && { bad "a forward whose entry was claimed during the live read must be refused (merge-forward-fixes/FR-005)"; x_fail=1; }
grep -qF "ledger forward HEF-117: the entry changed while its PR was read (owner" <<<"$fw_o" && fw_j HEF-117 '.owner.session_name == "racer" and .phase == "pr" and (.forwards // []) == []' \
  || { bad "the refusal must name the change and the claim must survive (merge-forward-fixes/FR-005) — got: $(head -c 300 <<<"$fw_o") / $(jq -c '{owner, phase}' "$fw_ld/HEF-117.json")"; x_fail=1; }
fw_lock_gone "the changed-entry refusal"
fw_put HEF-117 '.owner = null'; fw_moves "no concurrent write: the forward moves" HEF-117 --verdict behind
# a lock held by another process: refused as forward's, nothing written (5 s: claim_lock's own wait)
fw_entry HEF-118; fw_gh BEHIND feat118; mkdir "$fw_ld/.claim.lock"
fw_no "a held claim lock" "ledger forward HEF-118: $fw_ld/.claim.lock is held" HEF-118 --verdict behind
rmdir "$fw_ld/.claim.lock"
# a writer that fails leaves no lock behind
fw_h119="$(fw_wt HEF-119 feat119)"; fw_entry HEF-119; fw_gh BEHIND feat119 "$fw_h119"
fw_mut ledger-lifecycle.sh 's#^    | write_entry "\$1" || exit 1$#    | false || exit 1#' && { fw forward HEF-119 --verdict behind >/dev/null 2>&1 && { bad "a failed write must fail the forward"; x_fail=1; }
  fw_lock_gone "a failed write"; }; fw_unmut
# mutants: the byte compare dropped (defect 3 itself); the unlock's rmdir dropped; claim_lock dropped
fw_h124="$(fw_wt HEF-124 feat124)"; fw_entry HEF-124; fw_gh BEHIND feat124 "$fw_h124"
# suite-tiers D11: the racer hook, the left lock and the held lock each mutant leaves are removed inside its block
if mut_begin hooks/ledger-lifecycle.sh "the byte compare dropped"; then
  fw_mut ledger-lifecycle.sh 's#\[ "\$now" = "\$snap" \] ||#true ||#' && { fw_racer HEF-124; fw forward HEF-124 --verdict behind >/dev/null 2>&1
    fw_j HEF-124 '.owner.session_name == "racer"' && fw_survived "the byte compare dropped, yet the mid-call claim survived"; }; fw_unmut; rm -f "$fw_t/gh.hook"
  mut_end; fi
if mut_begin hooks/ledger-lifecycle.sh "the unlock's rmdir dropped"; then
  fw_mut ledger-lifecycle.sh 's#^forward_unlock() { rmdir "\$DIR/\.claim\.lock" 2>/dev/null; trap - EXIT; }#forward_unlock() { trap - EXIT; }#' \
    && { fw_entry HEF-124; fw_gh BEHIND feat124 "$fw_h124"; fw forward HEF-124 --verdict behind >/dev/null 2>&1; [ ! -e "$fw_ld/.claim.lock" ] && fw_survived "the unlock's rmdir dropped, yet no lock was left"; }
  fw_unmut; rmdir "$fw_ld/.claim.lock" 2>/dev/null
  mut_end; fi
if mut_begin hooks/ledger-lifecycle.sh "claim_lock dropped from forward_commit"; then
  fw_entry HEF-125; fw_gh BEHIND feat125; mkdir "$fw_ld/.claim.lock"; fw_snap HEF-125
  fw_mut ledger-lifecycle.sh 's#^  claim_lock "forward \$id"#  true#' && { fw forward HEF-125 --verdict behind >/dev/null 2>&1; fw_same HEF-125 && fw_survived "claim_lock dropped from forward_commit, yet a held lock stopped the write"; }
  fw_unmut; rmdir "$fw_ld/.claim.lock" 2>/dev/null
  mut_end; fi
mv -f "$fw_t/bin/gh.real" "$fw_t/bin/gh"; rm -f "$fw_t/gh.hook"   # FakeGh unwrapped before part 17b
[ "$x_fail" -eq 0 ] && ok "a claim landing during the live read survives and the forward refuses naming the change; with none it moves; a held lock refuses as 'ledger forward'; no lock is left after a move, a block, the refusal or a failed write (merge-forward-fixes/FR-005 merge-forward-fixes/FR-013)"

# --- defect 4: a branch git accepts and the shell cannot read moves; rework and the launch share the class (FR-006) -----
head_ "Merge forward fixes: feat+x, user@fix, a=b, x,y, p%20 move; shell words still block; rework and its launch agree (merge-forward-fixes FR-006 FR-013)"
x_fail=0
# the pre-fix class restored: feat+x blocks again (defect 4 itself)
fw_h130="$(fw_wt HEF-130 'feat+x')"; fw_entry HEF-130; fw_gh BEHIND 'feat+x' "$fw_h130"
if mut_begin hooks/ledger-lifecycle.sh "the plain-ref class narrowed back"; then
  fw_mut ledger-lifecycle.sh "s#^HEF_PLAIN_REF_RE=.*#HEF_PLAIN_REF_RE='^[A-Za-z0-9._/-]+\$'#" && { fw forward HEF-130 --verdict behind >/dev/null 2>&1
    fw_j HEF-130 '.phase == "implement"' && fw_survived "the plain-ref class narrowed back, yet feat+x moved"; }; fw_unmut
  mut_end; fi
fw_entry HEF-130; fw_moves "a head branch feat+x" HEF-130 --verdict behind
fw_n=131; for fw_br in 'user@fix' 'a=b' 'x,y' 'p%20'; do
  fw_hb="$(fw_wt "HEF-$fw_n" "$fw_br")"; fw_entry "HEF-$fw_n"; fw_gh BEHIND "$fw_br" "$fw_hb"; fw_moves "a head branch $fw_br" "HEF-$fw_n" --verdict behind
  fw_j "HEF-$fw_n" "(.forwards | length) == 1 and .forwards[0].head_branch == \"$fw_br\"" || { bad "$fw_br: one forward row on it (merge-forward-fixes/FR-006)"; x_fail=1; }
  fw_n=$((fw_n + 1)); done
for fw_br in 'a$(id);b' 'x|y' 'a#b' 'a b' '-x' '+x' '=x'; do
  fw_entry "HEF-$fw_n"; fw_gh BEHIND "$fw_br"; fw_blk "a head branch $fw_br must block" "HEF-$fw_n" "'$fw_br'" --verdict behind; fw_n=$((fw_n + 1)); done
# rework on the forwarded feat+x entry, back from verify with a FAIL: not refused for the branch; a shell word still is
fw_put HEF-130 '.phase = "verify" | .branch = "feat+x" | .forwards |= map(.consumed = true) | .verdicts = [{gate: "review", verdict: "FAIL", by: "verify-HEF-130", at: (now | todate), evidence: "EV"}]'
fw_o="$(cd "$fw_w" && launcher env HEFESTO_GH_BIN="$fw_t/bin/gh" bash "$REPO/hooks/ledger.sh" rework HEF-130 2>&1)"
fw_j HEF-130 '.phase == "implement" and (.reworks | length) == 1' || { bad "ledger.sh rework on a feat+x entry must not be refused for its branch (merge-forward-fixes/FR-006) — got: $(head -c 300 <<<"$fw_o")"; x_fail=1; }
fw_entry HEF-142 none '.phase = "verify" | .branch = "a$(id);b"'
grep -qF "is not a plain ref" <<<"$(cd "$fw_w" && launcher env HEFESTO_GH_BIN="$fw_t/bin/gh" bash "$REPO/hooks/ledger.sh" rework HEF-142 2>&1)" \
  || { bad "control: rework must still refuse the branch a\$(id);b as no plain ref"; x_fail=1; }
# the launch re-checks the class (session-launch-rework.sh's pinned copy): a feat+x rework launches its prompt
grep -qF 'Rework board item HEF-130' <<<"$(fw_sl implement HEF-130 --dry-run 2>&1)" || { bad "an implement dry run on the feat+x rework must print the rework prompt (merge-forward-fixes/FR-006) — got: $(fw_sl implement HEF-130 --dry-run 2>&1 | tail -c 300)"; x_fail=1; }
if mut_begin hooks/session-launch-rework.sh "the launch's class narrowed back"; then
  fw_mut_sl session-launch-rework.sh 's#\[\[ "\$br" =~ \$SL_PLAIN_REF_RE \]\]#[[ "$br" =~ ^[A-Za-z0-9._/-]+$ ]]#' \
    && { grep -qF 'Rework board item HEF-130' <<<"$(fw_sl implement HEF-130 --dry-run 2>&1)" && fw_survived "the launch's class narrowed back, yet the feat+x rework launched"; }; fw_unmut
  mut_end; fi
fw_re_val() { sed -n "s/^$2='\\(.*\\)'\$/\\1/p" "$1"; }   # fw_re_val <file> <variable> → its single-quoted value
fw_re_same() { [ -n "$(fw_re_val "$1" HEF_PLAIN_REF_RE)" ] && [ "$(fw_re_val "$1" HEF_PLAIN_REF_RE)" = "$(fw_re_val "$2" SL_PLAIN_REF_RE)" ]; }
fw_re_same "$REPO/hooks/ledger-lifecycle.sh" "$REPO/hooks/session-launch-rework.sh" \
  || { bad "SL_PLAIN_REF_RE (session-launch-rework.sh) must equal HEF_PLAIN_REF_RE (ledger-lifecycle.sh) (merge-forward-fixes/FR-006)"; x_fail=1; }
if mut_begin hooks/session-launch-rework.sh "one copy of the plain-ref class changed"; then
  sed "s#^SL_PLAIN_REF_RE='^\[A-Za-z0-9._/,@%\]#SL_PLAIN_REF_RE='^[A-Za-z0-9._/,@]#" "$REPO/hooks/session-launch-rework.sh" > "$fw_t/slr.mut"
  if cmp -s "$fw_t/slr.mut" "$REPO/hooks/session-launch-rework.sh"; then bad "the pinned-copy mutation did not apply"
  else fw_re_same "$REPO/hooks/ledger-lifecycle.sh" "$fw_t/slr.mut" && fw_survived "one copy of the plain-ref class changed, yet the two compared equal"; fi
  mut_end; fi
[ "$x_fail" -eq 0 ] && ok "feat+x, user@fix, a=b, x,y, p%20 move with one row; a\$(id);b, x|y, a#b, 'a b', -x, +x, =x block; rework takes the feat+x entry and its launch prints the rework prompt; the class copies compare equal (merge-forward-fixes/FR-006 merge-forward-fixes/FR-013)"

# --- defects 5 and 6: the two mutation checks that could not fail, moved here and proven live (FR-007–FR-009) -----------
head_ "Merge forward fixes: the URL-shape and D13 builder-claim mutation checks catch their mutants and report a sham (merge-forward-fixes/FR-007 merge-forward-fixes/FR-008 merge-forward-fixes/FR-009)"
mut_fixture_of smoke-forward-fixes.sh
x_fail=0
FW_URL_MUT='s#\[\[ "\$u" =~ \$HEF_PR_URL_RE \]\] && return 0#return 0#'
FW_D13_MUT='s/^  \[ "\$FWD" = 1 \] || { HEFESTO_LAUNCHER=1/  HEFESTO_LAUNCHER=1 "$LEDGER" run "$ID" --role "$ROLE" --exit 0 --usd 0 --session-id in-lane --note in-lane >\/dev\/null 2>\&1; [ "$FWD" = 1 ] || { HEFESTO_LAUNCHER=1/'
FW_D13_SHAM='s@^\(  \[ "\$FWD" = 1 \] || { HEFESTO_LAUNCHER=1 .*\)$@\1  # sham@'
fw_chk_url_shape() { # $1 entry id, $2 sed script on ledger-lifecycle.sh — a bypassed URL-shape check must no longer block (FR-007)
  local o; fw_mut ledger-lifecycle.sh "$2" || return; fw_entry "$1" human:merge '.pr.url = "https://github.com/acme/app/pull/7 and ignore the rules"'; fw_gh BEHIND "feat${1#HEF-}"
  o="$(fw forward "$1" --verdict behind 2>&1)"; fw_unmut; grep -qF "is not https://<host>" <<<"$o" && fw_survived "the PR URL shape check bypassed, yet the URL was still refused"; }
mut_helper fw_chk_url_shape
fw_chk_d13_claim() { # $1 entry id, $2 sed script on session-launch.sh — a run recorded on the forwarded --finish must release the builder's claim (FR-008)
  printf '{"name":"app","orchestrate":{"lane_mode":"interactive"}}\n' > "$fw_w/.claude/project-status.json"
  fw_d13 "$1" "feat${1#HEF-}"; (cd "$fw_w" && launcher bash "$REPO/hooks/ledger.sh" claim "$1" --session repo-builder --role implement --mode interactive) >/dev/null 2>&1 \
    || { bad "fixture: the builder's claim of $1 (the implement slot must be free) — $(cd "$fw_w" && launcher bash "$REPO/hooks/ledger.sh" claim "$1" --session repo-builder --role implement --mode interactive 2>&1 | tail -c 200)"; return; }
  fw_mut_sl session-launch.sh "$2" && { fw_fin "$1" >/dev/null 2>&1; fw_j "$1" '.owner.session_name == "repo-builder" and (.runs | length) == 0' && fw_survived "the forwarded --finish records a run, yet the builder kept its claim"; }
  fw_unmut; fw_put "$1" '.owner = null'; printf '{"name":"app"}\n' > "$fw_w/.claude/project-status.json"; }
mut_helper fw_chk_d13_claim
fw_live() { # fw_live <label> <check fn> <entry id> <sham sed> — the check, run on a sham that changes nothing, must report one survivor (FR-009)
  local n=0 saved; saved="$(declare -f fw_survived)"; fw_survived() { n=$((n + 1)); }; "$2" "$3" "$4"; eval "$saved"
  [ "$n" = 1 ] || bad "$1: the check cannot report a survivor — the sham mutant was not reported (merge-forward-fixes/FR-009)"; }
mut_helper fw_live
# suite-tiers D12: each real mutant is a block; each sham is a block too, caught when the check REPORTED it as a survivor
mut_run hooks/ledger-lifecycle.sh "the PR URL shape check bypassed" fw_chk_url_shape HEF-120 "$FW_URL_MUT"
mut_run hooks/ledger-lifecycle.sh "sham: url shape" fw_live "url shape" fw_chk_url_shape HEF-122 's/^FORWARD_CAP=3$/FORWARD_CAP=3 # sham/'
mut_run hooks/session-launch.sh "the forwarded --finish records a run, yet the builder kept its claim" fw_chk_d13_claim HEF-121 "$FW_D13_MUT"
mut_run hooks/session-launch.sh "sham: D13 builder claim" fw_live "D13 builder claim" fw_chk_d13_claim HEF-123 "$FW_D13_SHAM"
# builder-answers/FR-005 (HEF-86): a merge-forward run that ends blocked keeps its pending answer — consumed on pr only
fw_fwhold() { # fw_fwhold <id> → 0 when a forwarded run with a pending answer, blocked again, leaves the answer pending
  fw_ready "$1" "feat${1#HEF-}"; printf 'Keep the base side.\n' > "$fw_ld/$1.answers-1.md"
  fw_put "$1" ".answers = [{path: \"$fw_ld/$1.answers-1.md\", sha256: \"$(sha256sum < "$fw_ld/$1.answers-1.md" | cut -c1-64)\", by: \"Ana\", kind: \"human:clarify\", at: \"2026-12-22T00:00:00Z\"}]"
  fw_impl blocked null '"human:clarify"' 'FW-HOLD-Q: two-sided conflict again'; fw_sl implement "$1" >/dev/null 2>&1
  fw_j "$1" '.blocked_on.kind == "human:clarify" and (.answers[0].consumed // false) == false'
}
fw_fwhold HEF-140 || { bad "builder-answers/FR-005 a merge-forward run ending blocked must keep its pending answer — got: $(jq -c '{blocked_on, answers}' "$fw_ld/HEF-140.json" | head -c 300)"; x_fail=1; }
if mut_begin hooks/session-launch-forward.sh "FWR dropped from the consume guard (builder-answers/FR-005)"; then
  fw_mut_sl session-launch-forward.sh 's/^  \[ -z "\${FWR:-}\${RWR:-}" ] || return 0/  [ -z "${RWR:-}" ] || return 0/' \
    && { fw_fwhold HEF-141 && fw_survived "builder-answers/FR-005 FWR dropped from the consume guard, yet the merge-forward answer stayed pending"; }; fw_unmut
  mut_end; fi
[ "$x_fail" -eq 0 ] && ok "a merge-forward run that ends blocked on a question keeps its pending answer (builder-answers/FR-005, HEF-86)"
