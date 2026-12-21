# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs and sed expressions are single-quoted on purpose
# shellcheck disable=SC1090  # host-limits.sh, or a mutant of it, is sourced by variable on purpose
# shellcheck disable=SC2154  # rs_* fixture paths and helpers are part 15's (tests/smoke-run-survival.sh), sourced just before
#
# run-survival (HEF-25) smoke checks, part 15c: the shellcheck helpers, the commit hook, setup and the command text, split
# out of part 15 (tests/smoke-run-survival.sh) to keep each file under the 500-code-line limit (suite-tiers, HEF-85).
# SOURCED by tests/smoke.sh right after part 15, whose fixture and helpers it uses; never run on its own.

# --- the shellcheck helpers, the commit hook and setup (T013, T014, T016) -----------------------------------------
head_ "speckit-helper shellcheck-changed / shellcheck-files; the commit hook; setup --check's oomd note (run-survival FR-009 FR-010 FR-012 FR-014)"
rs_fail=0
rs_hp() { # dir PATH args… → stdout+stderr in rs_o, rc in rs_rc, FakeShellcheck log in RS_SC_LOG
  local d="$1" p="$2"; shift 2; : > "$RS_SC_LOG"; rs_rc=0
  rs_o="$(cd "$d" && PATH="$p" bash "$REPO/hooks/speckit-helper.sh" "$@" 2>&1)" || rs_rc=$?
}
# run-survival/FR-009: the changed files only; big.sh skipped with its note; exit 2 (incomplete) for the skip
rs_hp "$rs_g" "$rs_scf:$PATH" shellcheck-changed --base main
{ [ "$rs_rc" = 2 ] && grep -qF "shellcheck: skipped $rs_g/big.sh (3500 lines > 3000)" <<<"$rs_o" && grep -qF "args=-S warning $rs_g/a.sh" "$RS_SC_LOG" \
  && grep -qF "$rs_g/b.sh" "$RS_SC_LOG" && grep -qF "$rs_g/c.bash" "$RS_SC_LOG" && grep -qF "$rs_g/d.sh" "$RS_SC_LOG" && ! grep -qF 'big.sh' "$RS_SC_LOG" && grep -qF 'shell check incomplete' <<<"$rs_o"; } \
  || { bad "FR-009 shellcheck-changed checks a.sh b.sh c.bash, skips big.sh with the note, exits 2 — rc=$rs_rc: $rs_o / $(cat "$RS_SC_LOG")"; rs_fail=1; }
rs_hp "$rs_g" "$rs_scf:$PATH" shellcheck-changed
{ [ "$rs_rc" = 2 ] && grep -qF "$rs_g/a.sh" "$RS_SC_LOG"; } || { bad "FR-009 shellcheck-changed without --base diffs against pr_base (main) — rc=$rs_rc: $rs_o"; rs_fail=1; }
RS_SC_RC=1 rs_hp "$rs_g" "$rs_scf:$PATH" shellcheck-changed --base main
[ "$rs_rc" = 1 ] || { bad "FR-009 a finding exits 1 — rc=$rs_rc: $rs_o"; rs_fail=1; }
RS_SC_RC=137 rs_hp "$rs_g" "$rs_scf:$PATH" shellcheck-changed --base main
{ [ "$rs_rc" = 2 ] && grep -qF "shellcheck: could not check $rs_g/a.sh (exit 137" <<<"$rs_o"; } || { bad "FR-009 a shellcheck killed (137) → could not check, exit 2 — rc=$rs_rc: $rs_o"; rs_fail=1; }
rs_hp "$rs_g" "$rs_farm" shellcheck-changed --base main
{ [ "$rs_rc" = 2 ] && grep -qxF 'shellcheck: not installed — skipped' <<<"$rs_o"; } || { bad "FR-009 shellcheck not installed → 'not installed — skipped', exit 2 — rc=$rs_rc: $rs_o"; rs_fail=1; }
rs_hp "$rs_g" "$rs_scf:$PATH" shellcheck-changed --base no-such-ref
[ "$rs_rc" = 2 ] || { bad "FR-009 a base that cannot be diffed is incomplete (2), never clean — rc=$rs_rc: $rs_o"; rs_fail=1; }
rs_clean="$rs_w/clean-repo"; git init -q -b main "$rs_clean"; git -C "$rs_clean" -c user.email=t@t -c user.name=t commit -q --allow-empty -m init
rs_hp "$rs_clean" "$rs_scf:$PATH" shellcheck-changed --base HEAD
{ [ "$rs_rc" = 0 ] && grep -qxF 'shellcheck: no changed shell files' <<<"$rs_o"; } || { bad "FR-009 no changed shell file → 'shellcheck: no changed shell files', exit 0 — rc=$rs_rc: $rs_o"; rs_fail=1; }
# run-survival/FR-014: shellcheck-files — the named files, no line skip
rs_hp "$rs_g" "$rs_scf:$PATH" shellcheck-files --severity warning big.sh a.sh
{ [ "$rs_rc" = 0 ] && grep -qxF 'args=-S warning big.sh' "$RS_SC_LOG" && grep -qxF 'args=-S warning a.sh' "$RS_SC_LOG"; } \
  || { bad "FR-014 shellcheck-files checks every named file, one process each, no skip — rc=$rs_rc: $rs_o / $(cat "$RS_SC_LOG")"; rs_fail=1; }
RS_SC_RC=137 rs_hp "$rs_g" "$rs_scf:$PATH" shellcheck-files a.sh
[ "$rs_rc" = 2 ] || { bad "FR-014 shellcheck-files: could not check → 2 — rc=$rs_rc"; rs_fail=1; }

# run-survival/FR-010: the commit hook skips a staged 3500-line file with an advisory; a finding in a small one blocks
rs_q="$rs_w/qbc"; mkdir -p "$rs_q"
# big.sh is 3500 comment lines: no code to trip the hook's 500-code-line gate first, so only the shellcheck skip shows
( cd "$rs_q" && git init -q . && awk 'BEGIN { print "#!/bin/bash"; for (i = 1; i < 3500; i++) print "# line " i }' > big.sh && printf '#!/bin/bash\necho hi\n' > a.sh && git add a.sh big.sh ) >/dev/null 2>&1
rs_qbc() { rs_rc=0; : > "$RS_SC_LOG"; rs_o="$(jq -nc --arg d "$rs_q" '{tool_input:{command:"git commit -m \"feat: x\""},cwd:$d}' | RS_SC_RC="$1" PATH="$rs_scf:/usr/bin:/bin" bash "$REPO/hooks/quality-before-commit.sh" 2>&1)" || rs_rc=$?; }
rs_qbc 0
{ grep -qF 'skipped big.sh (3500 lines > 3000)' <<<"$rs_o" && ! grep -qF 'big.sh' "$RS_SC_LOG" && grep -qF 'a.sh' "$RS_SC_LOG"; } \
  || { bad "FR-010 a staged 3500-line file is skipped with an advisory, never checked; a.sh is — rc=$rs_rc: $rs_o / $(cat "$RS_SC_LOG")"; rs_fail=1; }
if [ "$rs_vm_ok" = 1 ]; then grep -qx 'ulimit=2097152' "$RS_SC_LOG" || { bad "FR-010 the commit hook's shellcheck runs under ulimit -v: $(cat "$RS_SC_LOG")"; rs_fail=1; }; fi
rs_qbc 1
{ [ "$rs_rc" = 2 ] && grep -qF 'shellcheck errors in a.sh' <<<"$rs_o"; } || { bad "FR-010 a finding in a small staged file still blocks — rc=$rs_rc: $rs_o"; rs_fail=1; }

# run-survival/FR-012 (SC-006): setup --check prints the note, with the same exit code and `setup: ok`
rs_p="$rs_w/setup-proj"; rs_sh="$rs_w/setup-home"; git init -q -b main "$rs_p"; mkdir -p "$rs_sh"
rs_su() { (cd "$rs_p" && HOME="$rs_sh" CLAUDE_CONFIG_DIR='' PATH="$rs_om:$PATH" bash "$REPO/hooks/hefesto-setup.sh" "$@" 2>&1); }
rs_su >/dev/null
rs_o1="$(RS_OOMD_ACTIVE=active RS_OOMD_LIMIT=0 rs_su --check)"; rs_rc1=$?
rs_o2="$(RS_OOMD_ACTIVE=active RS_OOMD_LIMIT=80% rs_su --check)"; rs_rc2=$?
{ grep -qF 'setup: note: systemd-oomd' <<<"$rs_o1" && grep -qF 'daemon-reload' <<<"$rs_o1" && grep -qF '90-hefesto-oomd.conf' <<<"$rs_o1" \
  && ! grep -qF 'systemctl disable' <<<"$rs_o1" && [ "$rs_rc1" = "$rs_rc2" ] && [ "$(tail -1 <<<"$rs_o1")" = "$(tail -1 <<<"$rs_o2")" ] \
  && [ "$(tail -1 <<<"$rs_o1")" = "setup: ok" ] && ! grep -qF 'systemd-oomd' <<<"$rs_o2"; } \
  || { bad "FR-012 setup --check: the oomd note at limit 0, none at 80%, same rc and 'setup: ok' — rc $rs_rc1/$rs_rc2: $rs_o1 /// $rs_o2"; rs_fail=1; }
[ "$rs_fail" -eq 0 ] && ok "shellcheck-changed: changed files only, 3000-line skip, 1 finding, 2 incomplete (skip, could not check, not installed, bad base), nothing changed → 0; shellcheck-files: named files, no skip; the commit hook skips a 3500-line file with an advisory under ulimit -v; setup --check's oomd note leaves rc and 'setup: ok' alone (run-survival FR-009 FR-010 FR-012 FR-014)"

# --- the command text (T017, T020) -------------------------------------------------------------------------------
head_ "Command text: shell checks through the helpers; exit 75, the verifier's wait and kill <owner.pid> (run-survival FR-011 FR-013 FR-014)"
rs_fail=0
# run-survival/FR-011: quality and verify check shell files only through shellcheck-changed, and call 2 incomplete
for rs_c in hef.quality.md hef.verify.md; do
  { grep -qF 'speckit-helper.sh shellcheck-changed' "$REPO/commands/$rs_c" && grep -qiF 'shell check incomplete' "$REPO/commands/$rs_c" \
    && grep -qF 'over a tree or a glob' "$REPO/commands/$rs_c"; } || { bad "FR-011 commands/$rs_c routes shell checks through shellcheck-changed, never a tree or glob, exit 2 = incomplete"; rs_fail=1; }
done
# run-survival/FR-014: the doctor no longer runs one shellcheck over hooks/*.sh
{ grep -qF 'speckit-helper.sh shellcheck-files --severity warning' "$REPO/commands/hef.doctor.md" && ! grep -qE '`shellcheck -S warning [^`]*hooks/\*\.sh`' "$REPO/commands/hef.doctor.md"; } \
  || { bad "FR-014 commands/hef.doctor.md checks the hooks through shellcheck-files, never shellcheck over the glob"; rs_fail=1; }
# run-survival/FR-013 (SC-009): orchestrate names 75 in step 3 and in the stage pass, the 10-minute wait, kill <owner.pid>
rs_omd="$REPO/commands/hef.orchestrate.md"
rs_step3="$(sed -n '/^3\. \*\*Send each stage its work/,/^4\. \*\*Publish/p' "$rs_omd")"
rs_stage="$(sed -n '/^3\. \*\*Launch\*\*/,/^4\. \*\*Narrate/p' "$rs_omd")"
{ grep -qF 'Exit 75 is busy' <<<"$rs_step3" && grep -qF '10-minute window' <<<"$rs_step3" && grep -qF 'max_concurrent_runs' <<<"$rs_step3" \
  && grep -qF 'kill <owner.pid>' <<<"$rs_step3" && grep -qF 'exits 75' <<<"$rs_stage" && grep -qF 'busy — next pass' <<<"$rs_stage" \
  && grep -qF 'done busy <id>' <<<"$rs_stage" && grep -qF 'kill <owner.pid>' <<<"$rs_stage" && ! grep -qF 'stopped stops its worker first' "$rs_omd"; } \
  || { bad "FR-013 hef.orchestrate.md: step 3 names exit 75, the run cap, the 10-minute verifier wait and kill <owner.pid>; the stage pass reports 75 as 'busy — next pass' with a done busy doorbell"; rs_fail=1; }
for rs_qs in docs/quickstart.md docs/quickstart.pt-BR.md; do
  { grep -qF 'max_concurrent_runs' "$REPO/$rs_qs" && grep -qF 'min_free_mb' "$REPO/$rs_qs" && grep -qF '**75**' "$REPO/$rs_qs" && grep -qF 'kill <owner.pid>' "$REPO/$rs_qs"; } \
    || { bad "FR-013 $rs_qs names max_concurrent_runs, min_free_mb, exit 75 and kill <owner.pid>"; rs_fail=1; }
done
{ grep -qF '`host-limits.sh`' "$REPO/docs/hooks.md" && grep -qF 'shellcheck-changed' "$REPO/docs/hooks.md"; } || { bad "FR-013 docs/hooks.md has the host-limits.sh row and shellcheck-changed"; rs_fail=1; }
[ "$rs_fail" -eq 0 ] && ok "quality/verify route shell checks through shellcheck-changed; doctor uses shellcheck-files; orchestrate and both quickstarts name exit 75, the run cap, min_free_mb, the 10-minute verifier wait and kill <owner.pid> (run-survival FR-011 FR-013 FR-014)"

chmod -R u+w "$rs_w" 2>/dev/null; rm -rf "$rs_w"
