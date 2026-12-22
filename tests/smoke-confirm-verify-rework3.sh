# shellcheck shell=bash
# shellcheck disable=SC2016,SC2154  # jq programs and sed scripts single-quoted on purpose; cv_* are parts 18c and 18d's
# shellcheck disable=SC2034  # x_fail and cv_o are read by the parts' shared helpers
#
# confirm-verify (HEF-76) smoke checks, part 18f — rework round 3: a confirm round only over working files that are the
# commit it vouches for; a `-diff` attribute and core.quotePath never hide or respell a changed line; the guard's own FAIL
# keeps the count of the blockers the worker reported.
#
# SOURCED by tests/smoke-confirm-verify-launch.sh before its cleanup, over that part's fixture and cv_ helpers.

if [ -z "${cv_t:-}" ] || ! declare -F cv_sl cv_try cv_crun >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-confirm-verify-rework3.sh: source it from tests/smoke-confirm-verify-launch.sh (needs its cv_ fixture)"
  else echo "tests/smoke-confirm-verify-rework3.sh: source it from tests/smoke-confirm-verify-launch.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

head_ "Confirm-verify: rework round 3 — the working files are the commit's, no attribute hides a line, no blocker is lost from the count (confirm-verify FR-004 FR-007 FR-008 FR-010 D7)"
x_fail=0; cv_cfg '{}'
cv_y_dirty() { # $1 edited | untracked | hidden (assume-unchanged) | skipped (skip-worktree) | filtered (a clean filter that prints
  # the committed text) | named | submodule | mode | link | forced | ignored: the state of the working files → full, or confirm
  # when ignored; no configured filter ever runs. The config and info/ files are the fixture repository's: put back at the end
  local p want x rc=0; rm -f "$cv_t/filter.ran"; cv_id CV-DT; cv_cfx "$CV_ID" "$(cv_fs 1)"; p="$cv_w/.claude/worktrees/$CV_ID"
  x="$(git -C "$p" rev-parse --path-format=absolute --git-common-dir)/info/exclude"; mkdir -p "${x%/*}"
  want="full — the working files are not those of $cv_b (an uncommitted or untracked change)"
  case "$1" in
    edited) echo later > "$p/src/fix.sh" ;;
    untracked) echo later > "$p/src/helper.sh" ;;
    hidden) git -C "$p" update-index --assume-unchanged src/fix.sh; echo later > "$p/src/fix.sh" ;;
    skipped) git -C "$p" update-index --skip-worktree src/fix.sh; echo later > "$p/src/fix.sh" ;;
    filtered) echo later > "$p/src/fix.sh"; echo 'src/fix.sh filter=cvhide' > "$(git -C "$p" rev-parse --path-format=absolute --git-path info/attributes)"
      git -C "$p" config filter.cvhide.clean "touch '$cv_t/filter.ran'; echo src/fix.sh"; git -C "$p" config filter.cvhide.required true ;;
    named) git -C "$p" config 'filter.a=b.clean' true ;;   # no -c flag can turn this one off
    submodule) git init -q "$p/sub"; echo '* filter=own' > "$p/sub/.gitattributes"; echo one > "$p/sub/f"
      cv_g "$p/sub" add -A >/dev/null 2>&1; cv_g "$p/sub" commit -q -m s >/dev/null 2>&1; cv_add "$CV_ID" src/more.sh >/dev/null
      git -C "$p/sub" config filter.own.clean "touch '$cv_t/filter.ran'; cat"; echo two > "$p/sub/f"
      want="full — the working files are not those of $(git -C "$p" rev-parse HEAD) (" ;;
    mode) git -C "$p" config core.fileMode false; chmod +x "$p/src/fix.sh" ;;
    link) ln -s fix.sh "$p/src/l"; cv_add "$CV_ID" src/more.sh >/dev/null; rm "$p/src/l"; printf fix.sh > "$p/src/l"; git -C "$p" config core.symlinks false
      want="full — the working files are not those of $(git -C "$p" rev-parse HEAD) (" ;;
    forced) echo built.o > "$x"; echo x > "$p/built.o"; git -C "$p" add -f built.o ;;   # ignored, only in the own index: a recipe gets it
    ignored) echo built.o > "$x"; echo x > "$p/built.o"
      want="confirm — rework since $cv_a — 1 reproductions, 1 changed files" ;;
  esac
  cv_snap "$CV_ID"; cv_o="$(cv_sl verify "$CV_ID" --dry-run 2>&1)"
  grep -qF "verify $CV_ID: $want" <<<"$cv_o" && cv_same "$CV_ID" && [ ! -e "$cv_t/filter.ran" ] || rc=1
  if [ "$1" = filtered ]; then rm -f "$(git -C "$p" rev-parse --path-format=absolute --git-path info/attributes)"; git -C "$p" config --remove-section filter.cvhide; fi
  [ "$1" != named ] || git -C "$p" config --remove-section 'filter.a=b'
  [ "$1" != mode ] || git -C "$p" config core.fileMode true
  [ "$1" != link ] || git -C "$p" config --unset core.symlinks
  : > "$x"; return "$rc"
}
for cv_k in edited untracked hidden skipped filtered named submodule mode link forced ignored; do
  cv_y_dirty "$cv_k" || { bad "working files $cv_k: a confirm round only when they are the commit's, an ignored build output aside (confirm-verify/FR-004 confirm-verify/FR-007) — got: $(grep -F "verify $CV_ID" <<<"$cv_o" | head -c 300)"; x_fail=1; }
done
for cv_k in edited untracked hidden; do
  cv_try session-launch-confirm.sh '/the working files are not those of/d' "rework 3 the working files not compared, yet $cv_k went full (confirm-verify/FR-004)" cv_y_dirty "$cv_k"
done
cv_try session-launch-confirm.sh 's/ --untracked-files=all / --untracked-files=no /' "rework 3 untracked files not listed, yet one went full (confirm-verify/FR-004)" cv_y_dirty untracked
cv_try session-launch-confirm.sh 's/GIT_INDEX_FILE="\$d\/index" //g; s/ read-tree "\$1"/ rev-parse "$1"/' "rework 3 the worktree's own index read, yet an assume-unchanged edit went full (confirm-verify/FR-004)" cv_y_dirty hidden
cv_try session-launch-confirm.sh 's/^    off+=(.*$/    :/' "rework 3 a configured clean filter left on, yet the edit it hides went full and it never ran (confirm-verify/FR-004)" cv_y_dirty filtered
cv_try session-launch-confirm.sh 's/ case "\$n" in \*=\*) return 1 ;; esac$//' "rework 3 a filter name no flag can name let through, yet the round went full (confirm-verify/FR-004)" cv_y_dirty named
cv_try session-launch-confirm.sh 's/ && vm_submodules_empty "\$1" || return 1/ || return 1/' "rework 3 a populated submodule let through, yet the round went full (confirm-verify/FR-004)" cv_y_dirty submodule
cv_try session-launch-confirm.sh 's/ && vm_submodules_empty "\$1" || return 1/ || return 1/; s/--untracked-files=all --ignore-submodules=all/--untracked-files=all --ignore-submodules=none/' \
  "rework 3 git status entered a populated submodule, yet its own filter never ran (confirm-verify/FR-004)" cv_y_dirty submodule
cv_try session-launch-confirm.sh 's/ -c core.fileMode=true / /' "rework 3 core.fileMode honoured, yet a changed mode went full (confirm-verify/FR-004)" cv_y_dirty mode
cv_try session-launch-confirm.sh 's/ -c core.symlinks=true / /' "rework 3 core.symlinks honoured, yet a replaced link went full (confirm-verify/FR-004)" cv_y_dirty link
cv_try session-launch-confirm.sh '/^    && \[ "\$(git -C "\$WORKTREE" "\${off\[@\]}" ls-files -s)" = /d' "rework 3 the own index not compared, yet a file only there went full (confirm-verify/FR-004)" cv_y_dirty forced

cv_y_attr() { # a rework that commits `*.sh -diff` and a non-ASCII path → the diff file still holds the added lines, the path as listed
  local g; cv_id CV-AT; cv_cfx "$CV_ID" "$(cv_fs 1)"; g="$(cv_gd "$CV_ID")"
  printf '*.sh -diff\n' > "$cv_w/.claude/worktrees/$CV_ID/.gitattributes"; cv_add "$CV_ID" 'src/café.sh' >/dev/null
  cv_cso "$(cv_fs 1)" '.reviewed = ["src/fix.sh", "src/café.sh", ".gitattributes"]'; cv_sl verify "$CV_ID" >/dev/null 2>&1
  cv_o="$(cat "$g/hef-confirm-changes.diff" 2>/dev/null)"
  grep -qxF '+src/fix.sh' <<<"$cv_o" && grep -qxF '+++ b/src/café.sh' <<<"$cv_o" && grep -qxF 'src/café.sh' "$g/hef-confirm-changed-files" \
    && cv_j "$CV_ID" '.phase == "pr"'
}
cv_y_attr || { bad "a committed -diff attribute hides no line of the finder's diff file, and a non-ASCII path reads there as in the list (confirm-verify/FR-007 confirm-verify/FR-008) — got: $(head -c 300 <<<"$cv_o")"; x_fail=1; }
cv_try session-launch-confirm.sh 's/ --text / /' "rework 3 the -diff attribute honoured, yet the diff file held the line (confirm-verify/FR-008)" cv_y_attr
cv_try session-launch-confirm.sh 's/ -c core.quotePath=false / /' "rework 3 core.quotePath honoured, yet the diff file named the path as listed (confirm-verify/FR-008)" cv_y_attr

cv_y_count() { # F1 still reproduces and the worker reports BLOCKING 3 new with no findings[] and no total → total 4; the next verify is full
  cv_crun "$(cv_fs 1)" '.confirmations[0].status = "STILL_REPRODUCES" | .verdicts[1] = {gate: "review", verdict: "FAIL", evidence: "BLOCKING 3: n1; n2; n3"} | .findings = []'
  cv_rvj "$CV_ID" '.verdict == "FAIL" and (.findings | length) == 1 and .findings_total == 4' || return 1
  cv_add "$CV_ID" src/more.sh >/dev/null; cv_ires; cv_sl implement "$CV_ID" >/dev/null 2>&1
  [ "$(cv_vm "$CV_ID")" = 'full blockers beyond the recorded reproductions' ]
}
cv_y_count || { bad "the guard's own FAIL counts the 3 new blockers of the evidence it replaces: total 4, the next verify full (confirm-verify/FR-004 confirm-verify/FR-010) — got: $(cv_rv "$CV_ID" | head -c 300) / $(cv_vm "$CV_ID")"; x_fail=1; }
cv_try session-launch-confirm.sh 's/((vm_total(\$e) | /(((.findings_total \/\/ 0) | /' "rework 3 the replaced evidence's count dropped, yet the total was 4 (confirm-verify/FR-010)" cv_y_count
[ "$x_fail" -eq 0 ] && ok "rework round 3: an edited, untracked, assume-unchanged, skip-worktree or filter-hidden working file makes the round full (the filter never runs), as do a filter name no flag can name, a populated submodule (never entered), a mode or link change the config passes over and an ignored file added by force, an ignored one does not; a committed -diff attribute and a non-ASCII path leave the finder's diff file whole and named as listed; the guard's FAIL keeps the count of the blockers it did not store and the next verify is full; each mutant caught (confirm-verify/FR-004 confirm-verify/FR-007 confirm-verify/FR-008 confirm-verify/FR-010)"
unset -f cv_y_dirty cv_y_attr cv_y_count
