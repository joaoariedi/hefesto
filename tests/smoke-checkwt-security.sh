# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs are single-quoted on purpose
#
# merge-check-worktree (HEF-67) smoke checks, part 13ws — the security and failure paths: a worktree that cannot be
# made is a refusal (never the shared clone), the root and its entries are hefesto's own, the command rule, the bound,
# the sanitiser, and the checkout's neutralisation. Criteria SC-006, SC-013, SC-016, SC-018, SC-020, SC-022, SC-023.
# The fixture (ckw_*) and the mutant list are in tests/smoke-checkwt-auto.sh.
#
# SOURCED by tests/smoke.sh after smoke-checkwt-lane.sh, never run on its own.

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] || ! declare -F ok bad head_ sld ckw_fixture ckw_ok >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-checkwt-security.sh: source it from tests/smoke.sh after smoke-checkwt-lane.sh (needs ckw_fixture, ckw_ok)"
  else echo "tests/smoke-checkwt-security.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

ckw_rehash() { # ckw_rehash <repo> <aid> <jq edit> — a pending draft edited and its hash recomputed (a hand-written or old scope)
  local f; f="$(sld "$CKW_T/$1")/actions/$2.json"; jq "$3" "$f" > "$f.tmp" || return 1
  jq --arg h "$(jq -cS '{entry, to, scope}' "$f.tmp" | sha256sum | cut -d' ' -f1)" '.sha256 = $h' "$f.tmp" > "$f" && rm -f "$f.tmp"
}
ckw_sn=0   # the merge drafts of HEF-1 on app, each superseding the last (one merging action per repository)
ckw_sdraft() { # ckw_sdraft <PR head sha> [jq edit] → CKW_AID drafted (superseding the previous), edited, approved
  ckw_pr 21 app pr "$1"; local sup=(); [ "$ckw_sn" = 0 ] || sup=(--supersedes "HEF-1-A$ckw_sn")
  ckw_lg app request HEF-1 --to repo-deployer --merge ${sup[@]+"${sup[@]}"} >/dev/null 2>&1 || { bad "the HEF-1 draft for $1 must pass"; x_fail=1; }
  ckw_sn=$((ckw_sn + 1)); CKW_AID="HEF-1-A$ckw_sn"
  [ -z "${2:-}" ] || ckw_rehash app "$CKW_AID" "$2" || { bad "the edit of $CKW_AID"; x_fail=1; }
  ckw_approve app "$CKW_AID" >/dev/null 2>&1 || { bad "approve $CKW_AID must pass"; x_fail=1; }
}
ckw_refused() { # ckw_refused <label> <text> <repo> <aid> [path] — take refused naming it and --supersedes <aid>; approval unused; no tree
  local o; o="$(ckw_lg "$3" action take "$4" 2>&1 </dev/null)" && { bad "$1: take must be refused"; x_fail=1; return; }
  grep -qF -- "$2" <<<"$o" || { bad "$1: the refusal must name '$2' — got: $(head -c 400 <<<"$o")"; x_fail=1; }
  grep -qF -- "--supersedes $4" <<<"$o" || { bad "$1: the refusal must name the way out, --supersedes $4 (merge-check-worktree/FR-013)"; x_fail=1; }
  ckw_act "$3" "$4" '.status == "approved"' || { bad "$1: a refused take must leave the action approved"; x_fail=1; }
  jq -e '.consumed_at == null' "$HOME/.cache/hefesto/approvals/$(basename "$(sld "$CKW_T/$3")")/$4.json" >/dev/null 2>&1 || { bad "$1: a refused take must not use the approval"; x_fail=1; }
  [ -z "${5:-}" ] || ckw_gone "$1" "$3" "$5"
  CKW_LAST="$o"
}
ckw_sstop() { ckw_ok "action stop $CKW_AID" app action stop "$CKW_AID" --step 0 --reason-file "$ckw_rf"; }

# --- SC-006, SC-013, SC-022: a worktree that cannot be made is a refusal ---------------------------------------------------
head_ "merge-check-worktree: an unfetchable head, a failed add or a wrong HEAD refuses — lane and auto — with one sanitised line (HEF-67 SC-006 SC-013 SC-022)"
x_fail=0; ckw_fixture; ckw_sct="$CKW_T"; ckw_rf="$CKW_T/reason.md"; printf 'stopped\n' > "$ckw_rf"
ckw_cfg app lane '["changelog-check.sh -C {repo_path} placement --base origin/{base}"]'
ckw_entry app HEF-1 21 pr "$(ckw_sha app adds)" lane
ckw_bogus=2222222222222222222222222222222222222222; ckw_sa="$(ckw_sha app adds)"; ckw_sn0="$(ckw_sha app nochg)"
# merge-check-worktree/FR-005 — lane: the pinned head cannot be fetched
ckw_sdraft "$ckw_bogus"; ckw_refused "SC-006 an unfetchable head (lane)" "merge check worktree for acme/app#21 at 222222222222" app "$CKW_AID" "$(ckw_wt app "$ckw_bogus")"
# `git worktree add` fails
export CKW_GIT_ADDERR='fatal: boom'; ckw_sdraft "$ckw_sa"
ckw_refused "SC-006 a failed git worktree add (lane)" "fatal: boom" app "$CKW_AID" "$(ckw_wt app "$ckw_sa")"; unset CKW_GIT_ADDERR
# merge-check-worktree/FR-003 — a worktree whose HEAD is not the pinned sha
export CKW_GIT_MISHEAD="$ckw_sn0"; ckw_sdraft "$ckw_sa"
ckw_refused "SC-013 a worktree at another commit (lane)" "is not the pinned head" app "$CKW_AID" "$(ckw_wt app "$ckw_sa")"; unset CKW_GIT_MISHEAD
# SC-022: control characters and a long line are relayed as one clean line of at most 300 characters
CKW_GIT_ADDERR="first line\\nfatal: \\033[31mred\\033[0m\\r$(printf '%0400d' 0 | tr 0 A)\\007"; export CKW_GIT_ADDERR; ckw_sdraft "$ckw_sa"
ckw_refused "SC-022 a noisy git error" "fatal: [31mred[0m" app "$CKW_AID"; unset CKW_GIT_ADDERR
ckw_l="$(grep -F 'merge check worktree for' <<<"$CKW_LAST")"; ckw_r="${ckw_l#*: fatal: }"; ckw_r="fatal: ${ckw_r%% — if it cannot*}"
{ [ "$(grep -c . <<<"$ckw_l")" = 1 ] && ! grep -q '[[:cntrl:]]' <<<"$ckw_l" && ! grep -qF 'first line' <<<"$CKW_LAST" && [ "${#ckw_r}" -le 300 ]; } \
  || { bad "SC-022: the git error must be relayed as its last line, no control characters, at most 300 characters (mutant M22) — got ${#ckw_r} chars: $(head -c 200 <<<"$ckw_l" | cat -v)"; x_fail=1; }
# auto-merge: the same failures block ci with "merge check worktree:", and nothing is merged or left behind
ckw_repo aut || { bad "the aut fixture repo"; x_fail=1; }
ckw_cfg aut auto '["test -d {repo_path}"]'; ckw_grant aut
ckw_entry aut HEF-1 81 pr "$ckw_bogus" auto; ckw_pr 81 aut pr "$ckw_bogus"
ckw_auto "SC-006 an unfetchable head (auto)" aut HEF-1 3 ci "merge check worktree:"
ckw_entry aut HEF-2 82 adds "$(ckw_sha aut adds)" auto; ckw_pr 82 aut adds "$(ckw_sha aut adds)"
CKW_GIT_MISHEAD="$(ckw_sha aut nochg)"; export CKW_GIT_MISHEAD; ckw_auto "SC-013 a worktree at another commit (auto)" aut HEF-2 3 ci "is not the pinned head"; unset CKW_GIT_MISHEAD
# merge-check-worktree/FR-002 — auto-merge fetches refs/pull/<n>/head for a head origin's branches lack: a fork head
# (refs/pull/41/head only) reaches its check, which fails in that tree, instead of a "merge check worktree:" refusal
# (HEF-67 review round 4: no auto case needed the PR-ref fetch, so a mutant there survived)
ckw_cfg aut auto '["test ! -f {repo_path}/CHANGELOG.md"]'; ckw_grant aut
ckw_entry aut HEF-9 41 fork "$(ckw_sha aut fork41)" auto; ckw_pr 41 aut fork "$(ckw_sha aut fork41)"
ckw_auto "FR-002 a fork head only on refs/pull/41/head (auto)" aut HEF-9 3 ci "merge check failed"
ckw_cfg aut auto '["test -d {repo_path}"]'; ckw_grant aut
[ "$x_fail" -eq 0 ] && ok "lane take dies (approval unused, way out named, no tree) and auto-merge blocks ci 'merge check worktree:' (no merge, no tree) when the head cannot be fetched, git worktree add fails, or the tree is not at the pinned head; git's error is relayed as one clean line ≤ 300 chars (HEF-67 SC-006 SC-013 SC-022 merge-check-worktree/FR-003 FR-005)"

# --- SC-020: every git call this change adds is bounded at 300 s ----------------------------------------------------------
head_ "merge-check-worktree: a hung PR-ref fetch (lane) or origin fetch (auto) times out at the 300 s bound (HEF-67 SC-020)"
x_fail=0; ckw_mkmut; ckw_rbshim
export CKW_GIT_HANG=prfetch; ckw_f40="$(ckw_sha app fork40)"; ckw_sdraft "$ckw_f40"
ckw_refused "SC-020 a hung refs/pull fetch (lane)" "git fetch timed out after 300 s" app "$CKW_AID" "$(ckw_wt app "$ckw_f40")"
grep -qx 300 "$CKW_T/rb.args" 2>/dev/null || { bad "SC-020: the lane's PR-ref fetch must run under the 300 s bound (mutant M20)"; x_fail=1; }
rm -f "$CKW_T/rb.args"; export CKW_GIT_HANG=originfetch
ckw_entry aut HEF-3 83 nocl "$(ckw_sha aut nocl)" auto; ckw_pr 83 aut nocl "$(ckw_sha aut nocl)"
ckw_auto "SC-020 a hung origin fetch (auto)" aut HEF-3 3 ci "merge check worktree: git fetch timed out after 300 s"
grep -qx 300 "$CKW_T/rb.args" 2>/dev/null || { bad "SC-020: auto-merge's origin fetch must run under the 300 s bound (mutant M20)"; x_fail=1; }
unset CKW_GIT_HANG CKW_LG
[ "$x_fail" -eq 0 ] && ok "a hung refs/pull/<n>/head fetch at take and a hung pre-check origin fetch in auto-merge both end at the 300 s bound with 'git fetch timed out after 300 s', leaving no tree (HEF-67 SC-020 merge-check-worktree/FR-015)"

# --- SC-023: the checkout of PR content runs no repository program ---------------------------------------------------------
head_ "merge-check-worktree: no post-checkout hook runs; a filter driver in the clone's local config refuses (HEF-67 SC-023)"
x_fail=0; ckw_mk="$CKW_T/hook.mark"
# take checks out with `worktree add --no-checkout` then `reset --hard`, which runs no post-checkout: a
# reference-transaction hook (it fires on both HEAD writes) is planted beside it, and the canary runs take's own
# sequence un-neutralised (HEF-67 review round 3: with post-checkout alone, mutant M23 survived)
for ckw_r in app aut; do for ckw_h in post-checkout reference-transaction; do
  printf '#!/bin/sh\ncat >/dev/null\ntouch %s\n' "$ckw_mk" > "$CKW_T/$ckw_r/.git/hooks/$ckw_h"; chmod +x "$CKW_T/$ckw_r/.git/hooks/$ckw_h"; done; done
git -C "$CKW_T/app" worktree add -q --no-checkout --detach "$CKW_T/live" "$ckw_sa" 2>/dev/null && git -C "$CKW_T/live" reset -q --hard "$ckw_sa" 2>/dev/null
git -C "$CKW_T/app" worktree remove -f "$CKW_T/live" 2>/dev/null
[ -f "$ckw_mk" ] || { bad "SC-023: the planted hooks did not fire on take's own checkout (add --no-checkout, reset --hard) un-neutralised — the fixture is dead"; x_fail=1; }; rm -f "$ckw_mk"
ckw_sdraft "$ckw_sa"; ckw_ok "take with a planted post-checkout" app action take "$CKW_AID"
[ ! -f "$ckw_mk" ] || { bad "SC-023: take's worktree add ran the clone's post-checkout hook (mutant M23)"; x_fail=1; }; ckw_sstop
ckw_entry aut HEF-4 84 nochg "$(ckw_sha aut nochg)" auto; ckw_pr 84 aut nochg "$(ckw_sha aut nochg)"
ckw_auto "SC-023 auto-merge with a planted post-checkout" aut HEF-4 0 none "merged HEF-4"
[ ! -f "$ckw_mk" ] || { bad "SC-023: auto-merge's worktree add ran the clone's post-checkout hook (mutant M23)"; x_fail=1; }
rm -f "$CKW_T"/{app,aut}/.git/hooks/{post-checkout,reference-transaction}
# merge-check-worktree/FR-016 — a smudge filter in the local config, a process filter pulled in by [include], an unreadable config
git -C "$CKW_T/app" config filter.x.smudge cat; ckw_sdraft "$ckw_sa"
ckw_refused "SC-023 a local filter.x.smudge" "filter.x.smudge" app "$CKW_AID" "$(ckw_wt app "$ckw_sa")"; git -C "$CKW_T/app" config --unset filter.x.smudge
printf '[filter "y"]\n\tprocess = cat\n' > "$CKW_T/inc.cfg"; git -C "$CKW_T/app" config include.path "$CKW_T/inc.cfg"; ckw_sdraft "$ckw_sa"
ckw_refused "SC-023 a filter.y.process through [include]" "filter.y.process" app "$CKW_AID" "$(ckw_wt app "$ckw_sa")"; git -C "$CKW_T/app" config --unset include.path
# the person's GLOBAL config is left alone: a filter there does not refuse (HEF-67 review round 4: a mutant that
# refused every scope survived)
git config --global filter.g.smudge cat && ckw_sdraft "$ckw_sa" && ckw_ok "take with a filter.g.smudge in the global config" app action take "$CKW_AID"
ckw_at_head "$(ckw_wt app "$ckw_sa")" "$ckw_sa" || { bad "SC-023: a global filter must not refuse the tree (merge-check-worktree/FR-016)"; x_fail=1; }
ckw_sstop; git config --global --unset filter.g.smudge
# a smudge reached only from a worktree's gitdir ([includeIf "gitdir:**/worktrees/**"]): the clone-side read misses it,
# so the tree's own read must refuse it before any file is written (HEF-67 review F1)
ckw_sm="$CKW_T/smudge.mark"; printf '[filter "z"]\n\tsmudge = touch %s; cat\n' "$ckw_sm" > "$CKW_T/incwt.cfg"
git -C "$CKW_T/app" config 'includeIf.gitdir:**/worktrees/**.path' "$CKW_T/incwt.cfg"; printf '* filter=z\n' > "$CKW_T/app/.git/info/attributes"
git -C "$CKW_T/app" worktree add -q --detach "$CKW_T/live" "$ckw_sa" 2>/dev/null; git -C "$CKW_T/app" worktree remove -f "$CKW_T/live" 2>/dev/null
[ -f "$ckw_sm" ] || { bad "SC-023: the includeIf smudge did not run on a plain worktree add — the F1 fixture is dead"; x_fail=1; }; rm -f "$ckw_sm"
ckw_sdraft "$ckw_sa"; ckw_refused "SC-023 a filter.z.smudge through [includeIf gitdir:**/worktrees/**]" "filter.z.smudge" app "$CKW_AID" "$(ckw_wt app "$ckw_sa")"
[ ! -f "$ckw_sm" ] || { bad "SC-023: take ran the includeIf smudge filter on PR content (review F1)"; x_fail=1; }
git -C "$CKW_T/app" config --unset 'includeIf.gitdir:**/worktrees/**.path'; rm -f "$CKW_T/app/.git/info/attributes" "$ckw_sm"
# a smudge in the clone's config.worktree (extensions.worktreeConfig): `worktree add` copies that file into the new
# tree, and `config --local` reads neither copy (HEF-67 review round 3, mutant M33)
git -C "$CKW_T/app" config extensions.worktreeConfig true && git -C "$CKW_T/app" config --worktree filter.w.smudge "touch $ckw_sm; cat" \
  && printf '* filter=w\n' > "$CKW_T/app/.git/info/attributes" || { bad "SC-023: the worktree-config filter fixture"; x_fail=1; }
ckw_sdraft "$ckw_sa"; ckw_refused "SC-023 a filter.w.smudge in the worktree config" "filter.w.smudge" app "$CKW_AID" "$(ckw_wt app "$ckw_sa")"
[ ! -f "$ckw_sm" ] || { bad "SC-023: take ran a worktree-config smudge filter on PR content (mutant M33)"; x_fail=1; }
git -C "$CKW_T/app" config --worktree --unset filter.w.smudge; git -C "$CKW_T/app" config --unset extensions.worktreeConfig; rm -f "$CKW_T/app/.git/info/attributes" "$ckw_sm"
export CKW_GIT_CONFIG_RC=3; ckw_sdraft "$ckw_sa"
ckw_refused "SC-023 a config that cannot be read" "cannot read the clone's config" app "$CKW_AID" "$(ckw_wt app "$ckw_sa")"; unset CKW_GIT_CONFIG_RC
# a PR whose CHANGELOG.md is a link to ../../../CHANGELOG.md: from <clone>/.git/hefesto-checks/<tree> that is the shared
# clone's own file, which passes the check; written as a plain file, the check fails (HEF-67 review round 3, mutant M34)
ckw_l="$CKW_T/aut"; git -C "$ckw_l" checkout -q -b lnk dev && rm -f "$ckw_l/CHANGELOG.md" && ln -s ../../../CHANGELOG.md "$ckw_l/CHANGELOG.md" \
  && ckw_g "$ckw_l" add CHANGELOG.md && ckw_g "$ckw_l" commit -q -m lnk && git -C "$ckw_l" push -q origin lnk 2>/dev/null && git -C "$ckw_l" checkout -q dev \
  && [ "$(git -C "$ckw_l" ls-tree lnk CHANGELOG.md | cut -c1-6)" = 120000 ] || { bad "SC-023: the symlink PR fixture"; x_fail=1; }
ckw_cfg aut auto "[\"$REPO/hooks/changelog-check.sh -C {repo_path} placement --base origin/{base}\"]"; ckw_grant aut
ckw_entry aut HEF-5 85 lnk "$(ckw_sha aut lnk)" auto; ckw_pr 85 aut lnk "$(ckw_sha aut lnk)"
ckw_auto "SC-023 a PR whose CHANGELOG.md links to the shared clone's" aut HEF-5 3 ci "merge check failed"
# …and the tree still reads as the pinned head to git: a check's `git diff HEAD` sees no typechange (HEF-67 review
# round 4: with the link written as a plain file and nothing else, diff HEAD exited 1)
ckw_cfg aut auto '["git -C {repo_path} diff --quiet HEAD", "test ! -L {repo_path}/CHANGELOG.md"]'; ckw_grant aut
ckw_entry aut HEF-6 86 lnk "$(ckw_sha aut lnk)" auto; ckw_pr 86 aut lnk "$(ckw_sha aut lnk)"
ckw_auto "SC-023 the symlink PR's tree is clean against its HEAD" aut HEF-6 0 none "merged HEF-6"
[ "$x_fail" -eq 0 ] && ok "take and auto-merge check out PR content with the clone's hooks neutralised (a planted post-checkout or reference-transaction hook never runs); a local or worktree-config filter.*.smudge, a filter.*.process reached through [include], or a config that cannot be read refuses creation; a PR's symlink is checked out as a plain file, never read through to the shared clone (HEF-67 SC-023 merge-check-worktree/FR-016)"

# --- SC-016: the root and its entries are hefesto's own ---------------------------------------------------------------------
head_ "merge-check-worktree: a linked or non-directory root refuses; the sweep follows no link and removes no foreign name (HEF-67 SC-016)"
x_fail=0; ckw_root="$CKW_T/app/.git/hefesto-checks"; rm -rf "$ckw_root"; git -C "$CKW_T/app" worktree prune
mkdir -p "$CKW_T/elsewhere" && touch "$CKW_T/elsewhere/keep" && ln -s "$CKW_T/elsewhere" "$ckw_root"
ckw_pr 21 app pr "$ckw_sa"; ckw_no "request --merge with hefesto-checks a link" "not hefesto's own directory" app request HEF-1 --to repo-deployer --merge --supersedes "HEF-1-A$ckw_sn"
[ -f "$CKW_T/elsewhere/keep" ] || { bad "SC-016: the link's target must survive (mutant M13)"; x_fail=1; }; rm -f "$ckw_root"
ln -s "$CKW_T/nowhere" "$ckw_root"; ckw_no "request --merge with hefesto-checks a dangling link" "not hefesto's own directory" app request HEF-1 --to repo-deployer --merge --supersedes "HEF-1-A$ckw_sn"
[ ! -e "$CKW_T/nowhere" ] || { bad "SC-016: a dangling link's target must not be created (mutant M13)"; x_fail=1; }; rm -f "$ckw_root"
: > "$ckw_root"; ckw_no "request --merge with hefesto-checks a file" "not hefesto's own directory" app request HEF-1 --to repo-deployer --merge --supersedes "HEF-1-A$ckw_sn"
rm -f "$ckw_root"; mkdir -p "$ckw_root/keepme" "$CKW_T/victim"; touch "$ckw_root/keepme/f" "$CKW_T/victim/f"; ln -s "$CKW_T/victim" "$ckw_root/$ckw_sn0"
ckw_sdraft "$ckw_sa"; ckw_ok "take (the sweep meets a foreign name and a link)" app action take "$CKW_AID"
{ [ -f "$ckw_root/keepme/f" ] && [ -L "$ckw_root/$ckw_sn0" ] && [ -f "$CKW_T/victim/f" ]; } \
  || { bad "SC-016: the sweep must leave a name that is not <sha40>/auto-<sha40>-<pid> and never follow a linked entry (mutants M15, M16)"; x_fail=1; }
ckw_sstop; rm -rf "${ckw_root:?}/keepme" "${ckw_root:?}/$ckw_sn0"
# merge-check-worktree/FR-007: the owners are every board's open actions — a clone in two boards' repos shares one
# hefesto-checks, and another board's taken tree survives this board's sweep (HEF-67 review round 4, mutant M10)
ckw_ob="$HOME/.cache/hefesto/ledger/0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b"; ckw_ot="$(ckw_wt app "$ckw_sn0")"; mkdir -p "$ckw_ob/actions"
jq -n --arg s "$ckw_sn0" '{aid: "OP-9-A1", entry: "OP-9", to: "repo-deployer", status: "taken", scope: {kind: "train", heads: {"acme/app#9": $s}}}' > "$ckw_ob/actions/OP-9-A1.json"
git -C "$CKW_T/app" worktree add -q --detach "$ckw_ot" "$ckw_sn0" 2>/dev/null || { bad "SC-016: the other board's tree fixture"; x_fail=1; }
ckw_sdraft "$ckw_sa"; ckw_ok "take (another board's taken tree in the same clone)" app action take "$CKW_AID"
ckw_at_head "$ckw_ot" "$ckw_sn0" || { bad "SC-016: this board's sweep must keep a tree another board's taken action owns (merge-check-worktree/FR-007)"; x_fail=1; }
ckw_sstop; git -C "$CKW_T/app" worktree remove --force "$ckw_ot" 2>/dev/null; rm -rf -- "${ckw_ob:?}"
# mutant M5: a hand-written taken action whose head climbs out of the root ("../<sha40>") — its stop removes nothing
# outside hefesto-checks, though the folder's name has the <sha40> shape
ckw_esc="$CKW_T/app/.git/$ckw_bogus"; ckw_hf="$(sld "$CKW_T/app")/actions/HEF-1-A99.json"; mkdir -p "$ckw_root" "$ckw_esc" && touch "$ckw_esc/keep"
jq -n --arg s "../$ckw_bogus" '{aid: "HEF-1-A99", entry: "HEF-1", to: "repo-deployer", status: "taken", scope: {kind: "merge", heads: {"acme/app#21": $s}}}' > "$ckw_hf"
ckw_ok "action stop of a taken action whose head leaves the root" app action stop HEF-1-A99 --step 0 --reason-file "$ckw_rf"
ckw_act app HEF-1-A99 '.status == "stopped"' || { bad "SC-016: the escaping action's stop must run (the M5 case is dead otherwise)"; x_fail=1; }
[ -f "$ckw_esc/keep" ] || { bad "SC-016: a drop must never remove outside hefesto-checks, even a <sha40>-named folder (mutant M5)"; x_fail=1; }
rm -rf -- "${ckw_esc:?}" "$ckw_hf"
[ "$x_fail" -eq 0 ] && ok "a hefesto-checks that is a link or a file refuses at request (the link's target untouched); the sweep leaves a foreign name and a linked entry with its target; a stop never removes outside the root (HEF-67 SC-016 merge-check-worktree/FR-006 FR-007)"

# --- SC-018: take's action-wide command rule and the train's fail-closed repo resolution -------------------------------------
head_ "merge-check-worktree: take accepts only checks naming this action's trees; a train head resolves to exactly one fetched repo (HEF-67 SC-018)"
x_fail=0
ckw_cfg app lane '["test -d {repo_path}/.", "test --flag={repo_path}"]'; ckw_sdraft "$ckw_sa"
ckw_ok "take with {repo_path}/sub and --flag={repo_path}" app action take "$CKW_AID"
ckw_at_head "$(ckw_wt app "$ckw_sa")" "$ckw_sa" || { bad "SC-018: {repo_path}/sub and --flag={repo_path} must be accepted and the tree made"; x_fail=1; }; ckw_sstop
ckw_cfg app lane '["changelog-check.sh -C {repo_path} placement --base origin/{base}"]'
ckw_sdraft "$ckw_sa" ".scope.commands[0].cmd += \" $CKW_T/app/.git/hefesto-checks/$ckw_sn0\""
ckw_refused "SC-018 a check naming another /hefesto-checks/ path" "does not own" app "$CKW_AID" "$(ckw_wt app "$ckw_sa")"
# one word that starts with an own tree but carries another after it (HEF-67 review round 4)
ckw_sdraft "$ckw_sa" ".scope.commands[0].cmd += \" $(ckw_wt app "$ckw_sa")/a:$CKW_T/app/.git/hefesto-checks/$ckw_sn0\""
ckw_refused "SC-018 one word naming an own tree and another" "does not own" app "$CKW_AID" "$(ckw_wt app "$ckw_sa")"
ckw_sdraft "$ckw_sa" ".scope.commands[0].cmd = \"changelog-check.sh -C $CKW_T/app placement --base origin/dev\""
ckw_refused "SC-018 a merge draft whose check names the shared clone" "names none of this action" app "$CKW_AID" "$(ckw_wt app "$ckw_sa")"
# <tree>/../../.. resolves to the shared clone: a word under a check tree never climbs out of it through '..'
ckw_sdraft "$ckw_sa" ".scope.commands[0].cmd = \"changelog-check.sh -C $(ckw_wt app "$ckw_sa")/../../.. placement --base origin/dev\""
ckw_refused "SC-018 a check that leaves its tree through .." "through '..'" app "$CKW_AID" "$(ckw_wt app "$ckw_sa")"
# merge-check-worktree/FR-011 as take reads it: -C{repo_path} is refused at request, never accepted there and refused at take
ckw_cfg app lane '["make -C{repo_path} check"]'; ckw_nx="$(sld "$CKW_T/app")/actions/HEF-1-A$((ckw_sn + 1)).json"
ckw_no "request --merge with -C{repo_path}" "make -C{repo_path} check' does not name {repo_path}" app request HEF-1 --to repo-deployer --merge --supersedes "HEF-1-A$ckw_sn"
[ ! -e "$ckw_nx" ] || { bad "SC-018: a request refused for -C{repo_path} must draft nothing"; x_fail=1; }
ckw_cfg app lane '["changelog-check.sh -C {repo_path} placement --base origin/{base}"]'
# a locked leftover tree of the same head is cleared at take, and a locked tree is removed at stop
ckw_sdraft "$ckw_sa"; ckw_lk="$(ckw_wt app "$ckw_sa")"
git -C "$CKW_T/app" worktree add -q --detach "$ckw_lk" "$ckw_sa" 2>/dev/null && git -C "$CKW_T/app" worktree lock "$ckw_lk" 2>/dev/null \
  || { bad "SC-018: the locked leftover fixture"; x_fail=1; }
ckw_ok "take over a locked leftover tree of the same head" app action take "$CKW_AID"
ckw_at_head "$ckw_lk" "$ckw_sa" || { bad "SC-018: take must clear a locked leftover and make the tree at the pinned head"; x_fail=1; }
git -C "$CKW_T/app" worktree lock "$ckw_lk" 2>/dev/null || { bad "SC-018: locking the taken tree"; x_fail=1; }
ckw_sstop; ckw_gone "SC-018 a locked tree at stop" app "$ckw_lk"
# a tree whose folder is gone: stop still clears its `git worktree list` entry, and take over such a stale entry of the
# same head makes the tree at once (HEF-67 review F6)
ckw_sdraft "$ckw_sa"; ckw_ok "take (the folder is then removed by hand)" app action take "$CKW_AID"; rm -rf -- "${ckw_lk:?}"
ckw_sstop; ckw_gone "SC-018 a tree whose folder was gone at stop" app "$ckw_lk"
git -C "$CKW_T/app" worktree add -q --detach "$ckw_lk" "$ckw_sa" 2>/dev/null && rm -rf -- "${ckw_lk:?}" || { bad "SC-018: the stale-entry fixture"; x_fail=1; }
ckw_sdraft "$ckw_sa"; ckw_ok "take over a stale entry of the same head (folder gone)" app action take "$CKW_AID"
ckw_at_head "$ckw_lk" "$ckw_sa" || { bad "SC-018: take must clear a stale entry and make the tree at the pinned head"; x_fail=1; }; ckw_sstop
# a person's worktree whose folder is gone (an unmounted disk) keeps its entry through a take and a stop: only the check
# tree's own entry is removed, never by an unscoped `git worktree prune` (HEF-67 review round 3, FR-007, mutant M35)
git -C "$CKW_T/app" worktree add -q --detach "$CKW_T/person" "$ckw_sa" 2>/dev/null && rm -rf -- "${CKW_T:?}/person" || { bad "SC-018: the missing-folder fixture"; x_fail=1; }
ckw_sdraft "$ckw_sa"; ckw_ok "take (a person's worktree folder is missing)" app action take "$CKW_AID"; ckw_sstop
ckw_listed app "$CKW_T/person" || { bad "SC-018: take and stop must keep a person's worktree entry whose folder is missing (FR-007, mutant M35)"; x_fail=1; }
git -C "$CKW_T/app" worktree prune
# trains: a hand-written scope with free step text, an origin that matches no board repo or two, a repo the steps never fetched
ckw_repo api && ckw_repo ui || { bad "the SC-018 train repos"; x_fail=1; }
ckw_b="$CKW_T/board"; git init -q -b main "$ckw_b" && ckw_g "$ckw_b" commit -q --allow-empty -m init; mkdir -p "$ckw_b/.claude"
ckw_bcfg() { local ex="${1:-}"; [ -n "$ex" ] || ex='{}'; jq -n --argjson extra "$ex" '{integration: "dev", environments: ["dev", "stg", "main"]} as $bm | {name: "board",
  repos: ({api: {path: "../api", branches: $bm}, ui: {path: "../ui", branches: $bm}} + $extra),
  orchestrate: {merge_by: "lane", merge: {checks: ["changelog-check.sh -C {repo_path} placement --base origin/{base}"]}, deploy: {trains: {app: {repos: ["api", "ui"], order: ["api", "ui"]}}}}}' \
  > "$ckw_b/.claude/project-status.json"; }
ckw_bcfg; ckw_ta="$(ckw_sha api adds)"; ckw_tu="$(ckw_sha ui adds)"; ckw_pr 31 api adds "$ckw_ta" stg; ckw_pr 32 ui adds "$ckw_tu" stg
[ "$(ckw_lg board op new --title "promote app to stg" 2>&1)" = OP-1 ] || { bad "op new must create OP-1 on the SC-018 board"; x_fail=1; }
ckw_tn=0
ckw_tdraft() { # ckw_tdraft [--scope-file <f>] → OP-1-A<n> drafted (superseding the previous) and approved
  local sup=() o; [ "$ckw_tn" = 0 ] || sup=(--supersedes "OP-1-A$ckw_tn")
  # the refusal's own text goes into the failure: on macOS CI (#248) every draft failed and the message said nothing
  if [ $# -gt 0 ]; then o="$(ckw_lg board request OP-1 --to repo-deployer "$@" ${sup[@]+"${sup[@]}"} 2>&1)"
  else o="$(ckw_lg board request OP-1 --to repo-deployer --train app --env stg --pr api=31 --pr ui=32 ${sup[@]+"${sup[@]}"} 2>&1)"; fi \
    || { bad "the OP-1 draft must pass ($*) — got: $(head -c 400 <<<"$o")"; x_fail=1; }
  ckw_tn=$((ckw_tn + 1)); ckw_approve board "OP-1-A$ckw_tn" >/dev/null 2>&1 || { bad "approve OP-1-A$ckw_tn must pass"; x_fail=1; }
}
ckw_hand() { # ckw_hand <steps JSON> <commands JSON> <heads JSON> → a hand-written kind train scope file
  jq -n --argjson st "$1" --argjson c "$2" --argjson h "$3" '{title: "promote by hand", kind: "train", repo: null, pr: null, steps: $st,
    heads: $h, commands: $c, irreversible: true}' > "$CKW_T/hand.json"; echo "$CKW_T/hand.json"
}
ckw_cka="changelog-check.sh -C $(ckw_wt api "$ckw_ta") placement --base origin/stg"; ckw_cku="changelog-check.sh -C $(ckw_wt ui "$ckw_tu") placement --base origin/stg"
# The JSON goes into variables first. bash 3.2 (macOS) misreads escaped quotes nested in a quoted $( ): the scope
# file's path reached `request` twice and every SC-018 draft printed the usage text (smoke-macos on #248; reproduced in
# a bash 3.2 container).
ckw_hc="[{\"cmd\": \"changelog-check.sh -C $CKW_T/api placement --base origin/stg\", \"after_step\": 1}]"; ckw_hh="{\"acme/api#31\": \"$ckw_ta\"}"
ckw_hf="$(ckw_hand '["promote api by hand"]' "$ckw_hc" "$ckw_hh")"; ckw_tdraft --scope-file "$ckw_hf"
ckw_refused "SC-018 a hand-written train with free step text naming the shared clone" "names none of this action" board "OP-1-A$ckw_tn"
ckw_tdraft
git -C "$CKW_T/api" remote set-url origin https://github.com/acme/zzz.git && git -C "$CKW_T/api" config --add "url.$CKW_T/api.git.insteadOf" https://github.com/acme/zzz.git
ckw_refused "SC-018 a train head whose origin matches no board repo" "acme/api#31 matches 0 board repos" board "OP-1-A$ckw_tn" "$(ckw_wt api "$ckw_ta")"
git -C "$CKW_T/api" remote set-url origin https://github.com/acme/api.git
git clone -q "$CKW_T/api.git" "$CKW_T/api2" 2>/dev/null && git -C "$CKW_T/api2" remote set-url origin https://github.com/acme/api.git
ckw_bcfg '{"api2": {"path": "../api2", "branches": {"integration": "dev", "environments": ["dev", "stg", "main"]}}}'
ckw_refused "SC-018 a train head whose origin matches two board repos" "acme/api#31 matches 2 board repos" board "OP-1-A$ckw_tn" "$(ckw_wt api "$ckw_ta")"
ckw_bcfg
ckw_hc="[{\"cmd\": \"$ckw_cka\", \"after_step\": 1}, {\"cmd\": \"$ckw_cku\", \"after_step\": 2}]"; ckw_hh="{\"acme/api#31\": \"$ckw_ta\", \"acme/ui#32\": \"$ckw_tu\"}"
ckw_hf="$(ckw_hand '["api: state — by hand", "ui: by hand"]' "$ckw_hc" "$ckw_hh")"; ckw_tdraft --scope-file "$ckw_hf"
ckw_refused "SC-018 a train check naming a repo its steps never fetched" "acme/ui#32's repo is not one this train's steps fetched" board "OP-1-A$ckw_tn" "$(ckw_wt api "$ckw_ta")"
ckw_gone "SC-018 no tree for the unfetched repo" ui "$(ckw_wt ui "$ckw_tu")"
[ "$x_fail" -eq 0 ] && ok "take accepts {repo_path}/sub and --flag={repo_path}; refuses (approval unused, --supersedes named, no tree) a check naming another /hefesto-checks/ path, a merge draft or a hand-written train naming the shared clone, a check leaving its tree through '..'; request refuses -C{repo_path}; a locked tree is cleared at take and removed at stop; a train head matching zero or two board origins, and a check on a repo the steps never fetched (HEF-67 SC-018 merge-check-worktree/FR-013)"
rm -rf -- "${ckw_sct:?}"
