# shellcheck shell=bash
# shellcheck disable=SC2016,SC2154  # jq programs and sed scripts single-quoted on purpose; cv_* are parts 18c and 18d's
# shellcheck disable=SC2034  # x_fail and cv_o are read by the parts' shared helpers
#
# confirm-verify (HEF-76) smoke checks, part 18e — rework round 2: what the rework changed is computed in one place
# (vm_diff), whatever the worktree's refs, config and attributes say, and handed to the finder as a file; the round
# vouches for the head that list was made from; the guard's kinds are flags, never read back from a recipe's text; and
# the rules the suite left unguarded (the D5 merge, a lost changed-file list, a second confirm round, the reopen bounds).
#
# SOURCED by tests/smoke-confirm-verify-launch.sh before its cleanup, over that part's fixture and cv_ helpers.

if [ -z "${cv_t:-}" ] || ! declare -F cv_sl cv_try cv_crun cv_lp >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-confirm-verify-rework2.sh: source it from tests/smoke-confirm-verify-launch.sh (needs its cv_ fixture)"
  else echo "tests/smoke-confirm-verify-rework2.sh: source it from tests/smoke-confirm-verify-launch.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

# --- one computation of the change: a rename, a newline path, the diff file under a hostile config ------------------------
head_ "Confirm-verify: rework round 2 — the changed files and lines are computed once, whatever the worktree's git config says (confirm-verify FR-007 FR-008 D7)"
x_fail=0; cv_cfg '{}'
cv_x_ren() { # src/fix.sh reviewed at B, then moved with git mv (diff.renames copies in the config) → both sides are listed
  local p rc=0; cv_id CV-MV; cv_cfx "$CV_ID" "$(cv_fs 1)"; p="$cv_w/.claude/worktrees/$CV_ID"
  cv_put "$CV_ID" ".verify_rounds[0].reviewed_head = \"$cv_b\""
  cv_g "$p" mv src/fix.sh src/moved.sh && cv_g "$p" commit -q -m move >/dev/null 2>&1 || return 1
  git -C "$p" config diff.renames copies
  cv_o="$(cv_sl verify "$CV_ID" --dry-run 2>&1)"
  grep -qF "rework since $cv_b — 1 reproductions, 2 changed files" <<<"$cv_o" && grep -qxF src/fix.sh <<<"$cv_o" && grep -qxF src/moved.sh <<<"$cv_o" || rc=1
  git -C "$p" config --unset diff.renames; return "$rc"
}
cv_x_ren || { bad "a moved file lists its old and its new path in the confirm round's changed files (confirm-verify/FR-007 D7) — got: $(grep -F "verify $CV_ID" <<<"$cv_o" | head -c 300)"; x_fail=1; }
cv_try session-launch-confirm.sh 's/ diff --no-renames / diff /' "rework 2 rename detection on, yet the moved file's old path was listed (confirm-verify/FR-007 D7)" cv_x_ren
cv_x_nl() { # a changed path holding a newline: no one-line reviewed: could name it → full, nothing written
  cv_id CV-NL; cv_cfx "$CV_ID" "$(cv_fs 1)"; cv_add "$CV_ID" $'src/a\nb.sh' >/dev/null
  cv_snap "$CV_ID"; cv_o="$(cv_sl verify "$CV_ID" --dry-run 2>&1)"
  grep -qF "verify $CV_ID: full — a changed path holds a newline (a dry run records nothing)" <<<"$cv_o" && cv_same "$CV_ID"
}
cv_x_nl || { bad "a changed path holding a newline launches full naming it, nothing written (confirm-verify/FR-007) — got: $(grep -F "verify $CV_ID" <<<"$cv_o" | head -c 300)"; x_fail=1; }
cv_try session-launch-confirm.sh '/a changed path holds a newline/d' "rework 2 the newline rule dropped, yet the round was full for it (confirm-verify/FR-007)" cv_x_nl
cv_x_dfile() { # the diff file of a real confirm launch: the plain added line of src/fix.sh, under diff.external, a textconv
  # that hides the content, color.ui always and a replace ref over the base; a stale link replaced, its target untouched
  local p g gc rc=0; cv_id CV-DF; cv_cfx "$CV_ID" "$(cv_fs 1)"; p="$cv_w/.claude/worktrees/$CV_ID"; g="$(cv_gd "$CV_ID")"
  gc="$(git -C "$p" rev-parse --path-format=absolute --git-common-dir)"; mkdir -p "$gc/info"; printf 'src/fix.sh diff=hide\n' > "$gc/info/attributes"
  git -C "$p" config diff.hide.textconv 'echo hidden #'; git -C "$p" config color.ui always
  [ "${1:-}" != external ] || git -C "$p" config diff.external true
  git -C "$p" replace "$cv_a" "$cv_b"
  printf 'keep\n' > "$cv_t/d.target"; ln -s "$cv_t/d.target" "$g/hef-confirm-changes.diff"
  cv_cso "$(cv_fs 1)"; cv_sl verify "$CV_ID" >/dev/null 2>&1
  [ ! -L "$g/hef-confirm-changes.diff" ] && grep -qxF '+src/fix.sh' "$g/hef-confirm-changes.diff" && [ "$(cat "$cv_t/d.target")" = keep ] \
    && grep -qF "changed-lines diff file: $g/hef-confirm-changes.diff" "$cv_t/claude.log" && cv_j "$CV_ID" '.phase == "pr"' || rc=1
  cv_o="$(head -c 300 "$g/hef-confirm-changes.diff" 2>/dev/null)"
  git -C "$p" replace -d "$cv_a" >/dev/null 2>&1; rm -f "$gc/info/attributes"
  git -C "$p" config --remove-section diff.hide; git -C "$p" config --unset color.ui; git -C "$p" config --unset diff.external; return "$rc"
}
for cv_c in cv_x_dfile 'cv_x_dfile external'; do
  $cv_c || { bad "$cv_c: a confirm launch hands the finder the changed lines as a file in the git dir, plain, whatever the config says (confirm-verify/FR-008 D7) — got: $cv_o"; x_fail=1; }
done
cv_try session-launch-confirm.sh 's/ --no-ext-diff / /' "rework 2 diff.external honoured, yet the diff file held the line (confirm-verify/FR-008)" cv_x_dfile external
cv_try session-launch-confirm.sh 's/ --no-textconv / /' "rework 2 a textconv honoured, yet the diff file held the line (confirm-verify/FR-008)" cv_x_dfile
cv_try session-launch-confirm.sh 's/--no-color //' "rework 2 color.ui honoured, yet the diff file held the plain line (confirm-verify/FR-008)" cv_x_dfile
cv_try session-launch-confirm.sh 's/GIT_NO_REPLACE_OBJECTS=1 \(git -C "\$WORKTREE" .* diff --no-renames\)/\1/' "rework 2 replace refs honoured in vm_diff, yet the diff file held the line (confirm-verify/FR-008)" cv_x_dfile
cv_try session-launch-confirm.sh '/^  rm -f -- "\$d" || return 1$/d' "rework 2 the diff file written over a stale link, yet the launch passed (confirm-verify/FR-008)" cv_x_dfile
cv_try session-launch-confirm.sh "/^  printf 'changed-lines diff file: /d" "rework 2 the data block names no diff file, yet the prompt named it (confirm-verify/FR-008)" cv_x_dfile
# the finder's brief reads that file: its own `git diff` would honour every setting above
cv_x_brief() { local b; b="$(sed -n '/^The \*\*changed-lines finder\*\*/,/^With no reproduction handed/p' "$1")"
  grep -qF 'Read `<changed-lines diff file>` whole' <<<"$b" && grep -qF 'Never run `git diff` in its place' <<<"$b" && ! grep -qF 'Review `git diff' <<<"$b"; }
cv_x_brief "$REPO/commands/hef.review.md" || { bad "the changed-lines finder's brief reads the launcher's diff file, never its own git diff (confirm-verify/FR-008)"; x_fail=1; }
sed 's/Read `<changed-lines diff file>` whole/Review `git diff <base>..HEAD`/' "$REPO/commands/hef.review.md" > "$cv_t/brief.md"
cv_x_brief "$cv_t/brief.md" && cv_survived "rework 2 the brief back to a plain git diff, yet it read as the file's (confirm-verify/FR-008)"
[ "$x_fail" -eq 0 ] && ok "rework round 2, one computation of the change: a moved file lists both paths under diff.renames copies; a newline path goes full; the launcher hands the changed lines as a plain file in the git dir under diff.external, a textconv, color.ui and a replace ref (a stale link replaced), the prompt names it and the finder's brief reads it; each mutant caught (confirm-verify/FR-007 confirm-verify/FR-008)"

# --- the head the round vouches for: a commit landing after the list was made --------------------------------------------
head_ "Confirm-verify: rework round 2 — a commit landing after the changed-file list was made is a head that moved, never a verified one (confirm-verify FR-005 FR-007 D7)"
x_fail=0; cv_cfg '{}'
cv_x_shim() { # $1 the worktree: a git that commits src/late.sh there right after the launcher's first --name-only diff
  local g; g="$(command -v git)"; rm -f "$cv_t/late.done"
  printf '#!/bin/bash\n%q "$@"; r=$?\ncase " $* " in *" diff "*" --name-only "*) [ -e %q ] || { : > %q; mkdir -p %q; echo late > %q; %q -C %q add src/late.sh; %q -C %q -c user.email=t@t -c user.name=t commit -q -m late; } >/dev/null 2>&1 ;; esac\nexit "$r"\n' \
    "$g" "$cv_t/late.done" "$cv_t/late.done" "$1/src" "$1/src/late.sh" "$g" "$1" "$g" "$1" > "$cv_t/bin/git"; chmod +x "$cv_t/bin/git"
}
cv_x_late() { # run mode: the outcome is clean for the listed file → no verified head; the reviewed head is the list's
  local p; cv_id CV-LT; cv_cfx "$CV_ID" "$(cv_fs 1)"; p="$cv_w/.claude/worktrees/$CV_ID"; cv_cso "$(cv_fs 1)"
  cv_x_shim "$p"; cv_sl verify "$CV_ID" >/dev/null 2>&1; rm -f "$cv_t/bin/git"
  [ "$(git -C "$p" rev-parse HEAD)" != "$cv_b" ] && [ "$(git -C "$p" rev-parse HEAD~1)" = "$cv_b" ] \
    && cv_j "$CV_ID" --arg b "$cv_b" '(.pr | has("verified_head") | not) and .verify_rounds[-1].mode == "confirm" and .verify_rounds[-1].reviewed_head == $b'
}
cv_x_lprep() { # lane mode: --prepare records the list's head, not the one read after the claim
  local p; cv_cfg '{"lane_mode": "interactive"}'; cv_id CV-LL; cv_cfx "$CV_ID" "$(cv_fs 1)"; p="$cv_w/.claude/worktrees/$CV_ID"
  cv_x_shim "$p"; cv_sl verify "$CV_ID" --prepare --lane repo-builder >/dev/null 2>&1; rm -f "$cv_t/bin/git"
  cv_o="$(jq -r .head "$cv_ld/$CV_ID.prepare" 2>/dev/null)"; cv_put "$CV_ID" '.owner = null'; cv_cfg '{}'
  [ "$(git -C "$p" rev-parse HEAD~1)" = "$cv_b" ] && [ "$cv_o" = "$cv_b" ]
}
cv_x_late || { bad "a commit landing after the changed-file list was made: no verified head, the reviewed head is the list's (confirm-verify/FR-007 D7) — got: $(jq -c '{pr, r: .verify_rounds[-1]}' "$cv_ld/$CV_ID.json" | head -c 400)"; x_fail=1; }
cv_x_lprep || { bad "--prepare records the head the changed-file list was made from (confirm-verify/FR-007 D7) — got: $cv_o, want $cv_b"; x_fail=1; }
cv_try session-launch-confirm.sh 's/&& \[ "\$VMODE" = confirm \]; then printf/\&\& false; then printf/' "rework 2 the head read again after the claim, yet the late commit was not verified (confirm-verify/D7)" cv_x_late
cv_try session-launch.sh 's/--arg h "\$(vm_launch_head)"/--arg h "$(git -C "$WT" rev-parse HEAD)"/' "rework 2 --prepare read the head again, yet it recorded the list's (confirm-verify/D7)" cv_x_lprep
cv_cfg '{}'
[ "$x_fail" -eq 0 ] && ok "rework round 2: a commit landing between the changed-file list and the worker's start is never the verified head, headless or prepared by a lane, and the reviewed head stays the list's; both mutants caught (confirm-verify/FR-005 confirm-verify/FR-007)"

# --- the guard: kinds are flags; a lost list; the D5 merge; a second confirm round; the reopen bounds --------------------
head_ "Confirm-verify: rework round 2 — a recipe's text never decides the guard's kind; the merge, the lost list, the second round, the reopen bounds (confirm-verify FR-004 FR-005 FR-010 FR-011 D5)"
x_fail=0
cv_x_text() { # $1 a recipe quoting the guard's own words, still reproducing → its finding kept, the base advanced
  cv_crun "$(jq -nc --arg r "$1" '[{id: "F1", where: "a.sh:1", recipe: $r, exit: "1", output: "0"}]')" '.confirmations[0].status = "STILL_REPRODUCES"'
  cv_rvj "$CV_ID" --arg r "$1" '.verdict == "FAIL" and (.evidence | contains("STILL_REPRODUCES F1")) and .findings_total == 1 and .findings[0].recipe == $r' \
    && cv_j "$CV_ID" --arg b "$cv_b" '.verify_rounds[-1].reviewed_head == $b'
}
for cv_k in 'grep -c "launched " a.log' 'grep -c "INCOMPLETE" a.log'; do
  cv_x_text "$cv_k" || { bad "a still-reproducing recipe '$cv_k' is a blocker, not a mode mismatch or INCOMPLETE (confirm-verify/FR-010 D5) — got: $(cv_rv "$CV_ID" | head -c 300)"; x_fail=1; }
done
cv_try session-launch-confirm.sh 's/if \[ "\$mismatch" = 1 \]; then/if grep -qF "\\"launched " <<<"$bad"; then/' "rework 2 the mismatch grepped from the text, yet the recipe's finding was kept (confirm-verify/FR-011)" cv_x_text 'grep -c "launched " a.log'
cv_try session-launch-confirm.sh 's/\[ "\$mismatch\$incomplete" = 00 \] ||/! grep -qF "\\"INCOMPLETE" <<<"$bad" ||/' "rework 2 INCOMPLETE grepped from the text, yet the base advanced (confirm-verify/FR-010)" cv_x_text 'grep -c "INCOMPLETE" a.log'
cv_x_lost() { # $1 gone | link: <id>.changed-files lost (or replaced by a link to its own copy) during the run → INCOMPLETE, the base stays
  local f; cv_id CV-LO; cv_cfx "$CV_ID" "$(cv_fs 1)"; cv_cso "$(cv_fs 1)"; f="$cv_ld/$CV_ID.changed-files"; cp "$cv_t/bin/claude" "$cv_t/claude.keep"
  if [ "$1" = link ]; then printf 'cp %q %q; rm -f %q; ln -s %q %q\n' "$f" "$cv_t/cf.copy" "$f" "$cv_t/cf.copy" "$f" >> "$cv_t/bin/claude"
  else printf 'rm -f %q\n' "$f" >> "$cv_t/bin/claude"; fi
  cv_sl verify "$CV_ID" >/dev/null 2>&1; cat "$cv_t/claude.keep" > "$cv_t/bin/claude"
  cv_rvj "$CV_ID" '.verdict == "FAIL" and (.evidence | contains("INCOMPLETE: changed-file list missing"))' && cv_j "$CV_ID" '.verify_rounds[-1] | has("reviewed_head") | not'
}
for cv_k in gone link; do cv_x_lost "$cv_k" || { bad "a changed-file list $cv_k at transcription fails closed as INCOMPLETE, no reviewed head (confirm-verify/FR-010) — got: $(cv_rv "$CV_ID" | head -c 300)"; x_fail=1; }; done
cv_try session-launch-confirm.sh "s/ bad=.*changed-file list missing.*; }\$/ }/" "rework 2 a lost list read as an empty one, yet the round was INCOMPLETE (confirm-verify/FR-010)" cv_x_lost gone
cv_try session-launch-confirm.sh 's/\[ -f "\$cf" \] && \[ ! -L "\$cf" \] || { cf=/[ -f "$cf" ] || { cf=/' "rework 2 a linked list followed, yet the round was INCOMPLETE (confirm-verify/FR-010)" cv_x_lost link
cv_x_merge() { # 12 recorded still reproducing + the worker's 3 new (one a recorded recipe again) of 5 → the first 12, total 14 + 2
  cv_crun "$(cv_fs 12)" '.confirmations |= map(.status = "STILL_REPRODUCES") | .verdicts[1] = {gate: "review", verdict: "FAIL", evidence: "BLOCKING 5"} | .findings_total = 5
    | .findings = [{id: "N1", where: "n.sh:1", recipe: "bash t.sh 1", exit: "1", output: "o"}, {id: "N2", where: "n.sh:2", recipe: "bash new 2", exit: "1", output: "o"}, {id: "N3", where: "n.sh:3", recipe: "bash new 3", exit: "1", output: "o"}]'
  cv_rvj "$CV_ID" '.verdict == "FAIL" and ([.findings[].id] == [range(12) | "F\(. + 1)"]) and .findings_total == 16' && cv_j "$CV_ID" '.phase == "implement"'
}
cv_x_merge || { bad "D5: the guard's merge keeps the recorded reproductions first, one per recipe, 12 at most, the rest in findings_total (12 + 2 new + 2 beyond = 16) (confirm-verify/FR-010 D5) — got: $(cv_rv "$CV_ID" | jq -c '{ids: [.findings[]?.id], findings_total}')"; x_fail=1; }
cv_try session-launch-confirm.sh 's/if any(\.\[\]; \.recipe == \$x\.recipe) then \. else \. + \[\$x\] end/. + [$x]/' "rework 2 the merge keeps a recipe twice, yet the total was 16 (confirm-verify/FR-010 D5)" cv_x_merge
cv_try session-launch-confirm.sh 's/\.findings = \$all\[0:12\]/.findings = $all/' "rework 2 the merge's 12 cut dropped, yet the FAIL was stored (confirm-verify/FR-010 D5)" cv_x_merge
cv_try session-launch-confirm.sh 's/((\$all | length) + \$extra)/($all | length)/' "rework 2 the blockers beyond findings[] dropped, yet the total was 16 (confirm-verify/FR-010 D5)" cv_x_merge
cv_x_second() { # two real confirm rounds on one item, then a stale link planted at <id>.changed-files before the second
  cv_crun "$(cv_fs 1)" '.confirmations[0].status = "STILL_REPRODUCES"'; cv_j "$CV_ID" '.phase == "implement"' || return 1
  cv_add "$CV_ID" src/fix2.sh >/dev/null; cv_ires; cv_sl implement "$CV_ID" >/dev/null 2>&1
  printf 'keep\n' > "$cv_t/c.target"; [ "$1" != link ] || ln -sf "$cv_t/c.target" "$cv_ld/$CV_ID.changed-files"
  cv_cso "$(cv_fs 1)" '.reviewed = ["src/fix2.sh"]'; cv_sl verify "$CV_ID" >/dev/null 2>&1
  [ "$(cat "$cv_t/c.target")" = keep ] && [ ! -L "$cv_ld/$CV_ID.changed-files" ] && [ "$(cat "$cv_ld/$CV_ID.changed-files")" = src/fix2.sh ] \
    && cv_j "$CV_ID" '.phase == "pr" and ([.verify_rounds[] | .mode] == ["full", "confirm", "confirm"])'
}
for cv_k in left link; do cv_x_second "$cv_k" || { bad "a second confirm round on one item replaces the first one's changed-file list ($cv_k), never through a link (confirm-verify/FR-005) — got: $(jq -c '{phase, r: [.verify_rounds[].mode]}' "$cv_ld/$CV_ID.json")"; x_fail=1; }; done
cv_try session-launch-confirm.sh '/^  rm -f -- "\$f" || return 1   # removed then created/d' "rework 2 the first round's list not removed, yet the second round ran (confirm-verify/FR-005)" cv_x_second left
# FR-004: "since the last reopen" bounds the scan verdict and the base, each where no earlier clause answers for it
cv_x_reop="$cv_ready | .events = [{kind: \"reopen\", at: \"2026-12-01T00:00:05Z\"}] | .reworks += [{n: 2, at: \"2026-12-01T00:00:08Z\", consumed: true}]"
cv_x_rbase() { cv_entry CV-X "$cv_x_reop"; [ "$(cv_vm CV-X)" = 'full no completed review since the last reopen' ]; }
cv_x_rscan() { # a scan FAIL before the reopen, a reviewed full round with its reproduction after it → confirm on that round's head
  cv_entry CV-X "$cv_x_reop | (.verdicts[] | select(.gate == \"scan\") | .verdict) = \"FAIL\" | .verify_rounds += [{mode: \"full\", reason: \"r\", at: \"2026-12-01T00:00:06Z\", base: null, reviewed_head: \$h2}]
    | .verdicts += [{gate: \"review\", verdict: \"FAIL\", by: \"v-2\", at: \"2026-12-01T00:00:07Z\", evidence: \"E\", findings_total: 1, via: \"launcher\", findings: [{id: \"F1\", where: \"b.sh:1\", recipe: \"bash t.sh two\", exit: \"1\", output: \"O\"}]}]"
  [ "$(cv_vm CV-X)" = "confirm $cv_h2" ]
}
cv_x_rbase || { bad "a reviewed head from before the last reopen is no base (confirm-verify/FR-004) — got: $(cv_vm CV-X)"; x_fail=1; }
cv_x_rscan || { bad "a scan FAIL from before the last reopen forces no full round (confirm-verify/FR-004) — got: $(cv_vm CV-X)"; x_fail=1; }
cv_try ledger-verify-mode.sh 's/select((\.at \/\/ "") > \$r and \.reviewed_head != null)\] | last/select(.reviewed_head != null)] | last/' "rework 2 the base read across the reopen, yet none was found (confirm-verify/FR-004)" cv_x_rbase
cv_try ledger-verify-mode.sh 's/(\.at \/\/ "") > \$r and \.gate == "scan"/.gate == "scan"/g' "rework 2 the scan read across the reopen, yet the old FAIL did not count (confirm-verify/FR-004)" cv_x_rscan
[ "$x_fail" -eq 0 ] && ok "rework round 2: a recipe quoting \"launched \" or \"INCOMPLETE\" stays a kept blocker; a lost or linked changed-file list is INCOMPLETE with the base unmoved; the merge keeps 12, one per recipe, recorded first, the rest in findings_total; a second confirm round replaces the first one's list, never through a link; a scan FAIL and a reviewed head from before the reopen do not count; each mutant caught (confirm-verify/FR-004 confirm-verify/FR-005 confirm-verify/FR-010 confirm-verify/FR-011)"
unset -f cv_x_ren cv_x_nl cv_x_dfile cv_x_brief cv_x_shim cv_x_late cv_x_lprep cv_x_text cv_x_lost cv_x_merge cv_x_second cv_x_rbase cv_x_rscan
