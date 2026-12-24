# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs and sed programs are single-quoted on purpose
# shellcheck disable=SC2154  # au_t, au_md and au_xb are part 21's and 21r's fixture paths (sourced before this part)
#
# autonomy-policy (HEF-61) smoke checks, part 21r3: code review round 3 under Amendment A2 (the trust model) — the
# blockers A2 keeps (F1 F3 F12 F15 F16) and the test gaps (F22 F23 F24 F26 F27), each a row on the real hooks plus a
# mutation that turns that row red; and A2's audit field, the question's sha256 on every answer record.
#
# SOURCED by tests/smoke.sh right after tests/smoke-autonomy-review.sh (part 21r), whose fixture board and helpers it
# reuses: part 21's au_lg, au_entry, au_block, au_draft, au_refused, au_ledger_ok, au_grant, au_cfg, au_take, au_guard,
# au_mut, au_kill, au_passes, au_spec, au_qentry; part 21r's au_ucls, au_urow, au_umut, au_xb. It runs the shared
# fixture's cleanup (the fake session records and $au_t) at its end.

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] \
    || ! declare -F ok bad head_ au_lg au_refused au_grant au_mut au_take au_guard au_ucls au_urow au_umut au_spec au_qentry >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-autonomy-r3.sh: source it from tests/smoke.sh after tests/smoke-autonomy-review.sh (needs REPO, SMOKE_HOME as HOME, ok, bad, head_ and the au_* helpers of parts 21, 21s and 21r)"
  else echo "tests/smoke-autonomy-r3.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

# --- F15: a git push by its program basename and behind ssh is a push; only a bare `git push origin <b>` delegates ----
# autonomy-policy/FR-005
head_ "Autonomy review round 3: /usr/bin/git push and ssh <host> git push are pushes — kind 3 under a granted pattern (HEF-61, F15)"
au_fail=0
AU_UG0="$AU_UG"
# exact grants (Amendment A4: nothing after an ssh host is a glob; git's options are its allowlist's): a mutant that
# stops reading these as pushes must let them through as reversible
AU_UG="$(jq -c '.reversible += ["ssh app1 git push origin feature/x", "/usr/bin/git push origin feature/x"]' <<<"$AU_UG0")"
for au_c in 'ssh app1 git push origin --all' 'ssh app1 git push origin --force feature/x' '/usr/bin/git push origin --mirror' \
  '/usr/bin/git push origin feature/x' 'ssh app1 git push origin feature/x'; do au_urow "kind 3" "$au_c"; done
au_urow delegable:reversible 'git push origin feature/x'
au_uctl 'ssh app1 git push origin feature/x'; mut_run hooks/ledger-autonomy-cmds.sh "au_umut: git by basename and after ssh dropped (ssh app1)" \
  au_umut 's/\[ "\${ws\[i\]##\*\/}" = git \]/[ "$i" -eq 0 ] \&\& [ "${ws[i]}" = git ]/' 'ssh app1 git push origin feature/x' \
  "git by basename and after ssh dropped (first word only), yet ssh app1 git push origin feature/x was still kind 3 (FR-005)"
au_uctl '/usr/bin/git push origin feature/x'; mut_run hooks/ledger-autonomy-cmds.sh "au_umut: git by basename dropped (/usr/bin/git)" \
  au_umut 's/\[ "\${ws\[i\]##\*\/}" = git \]/[ "$i" -eq 0 ] \&\& [ "${ws[i]}" = git ]/' '/usr/bin/git push origin feature/x' \
  "git by basename dropped, yet /usr/bin/git push origin feature/x was still kind 3 (FR-005)"
au_uctl '/usr/bin/git push origin feature/x'; mut_run hooks/ledger-autonomy-cmds.sh "au_umut: the bare-git first word dropped" \
  au_umut 's/ && \[ "\${ws\[0\]}" = git \] && \[ "\${ws\[1\]}" = push \]/ \&\& [ "${ws[1]}" = push ]/' '/usr/bin/git push origin feature/x' \
  "the bare-git first word dropped from the delegable form, yet /usr/bin/git push origin feature/x was still kind 3 (FR-005)"
# round 4 F4: ssh by its basename too — a granted /usr/bin/ssh pattern reaches only a granted host
AU_UG="$(jq -c '.reversible += ["/usr/bin/ssh evil.example systemctl restart api", "/usr/bin/ssh app1 systemctl restart api"]' <<<"$AU_UG0")"
au_urow "kind 4" '/usr/bin/ssh evil.example systemctl restart api'
au_urow delegable:reversible '/usr/bin/ssh app1 systemctl restart api'
# (both places read ssh by its basename since Amendment A5.3: the first word, and every word of a granted command)
au_uctl '/usr/bin/ssh evil.example systemctl restart api'; mut_run hooks/ledger-autonomy-cmds.sh "au_umut: ssh by basename dropped" \
  au_umut 's/^  if \[ "\${w\[0\]##\*\/}" = ssh \]; then/  if [ "${w[0]}" = ssh ]; then/; s/^    case "\${w\[i\]##\*\/}" in$/    case "${w[i]}" in/' '/usr/bin/ssh evil.example systemctl restart api' \
  "ssh by basename dropped (bare word only), yet /usr/bin/ssh to an ungranted host was still kind 4 (FR-005, round 4 F4)"
AU_UG="$AU_UG0"
# a repo where feature/x is a symbolic ref to main: the delegable form is asked there (round 4 pre-review)
au_sr="$au_t/symref"; git init -q -b main "$au_sr" && git -C "$au_sr" symbolic-ref refs/heads/feature/x refs/heads/main
au_urow "kind 3" 'git push origin feature/x' "$au_sr"
au_uctl 'git push origin feature/x' "$au_sr"; mut_run hooks/ledger-autonomy-cmds.sh "au_umut: the symbolic-ref check removed" \
  au_umut 's/^  ! au_push_symref "\${ws\[3\]}" || return 0$/  :/' 'git push origin feature/x' "the symbolic-ref check removed, yet a push of a symref to main was still kind 3 (FR-005)" "$au_sr"
[ "$au_fail" -eq 0 ] && ok "ssh app1 git push origin --all|--force <b>|<b>, /usr/bin/git push origin --mirror|<b> are kind 3 under granted ssh and /usr/bin/git patterns; git push origin <b> stays reversible, except where <b> is a symbolic ref (kind 3); /usr/bin/ssh to an ungranted host is kind 4 under a granted /usr/bin/ssh pattern (autonomy-policy/FR-005)"

# --- F22: an external board — the remap check reads each board repo the ledger lists (au_repos), not the board -----------
# autonomy-policy/FR-005
head_ "Autonomy review round 3: an external board whose code repo remaps git push origin <b> is kind 3 through the ledger (HEF-61, F22)"
au_fail=0; AU_LG=""
# shellcheck disable=SC2154  # au_xb is part 21r's external board (sourced before this part)
printf '%s\n' '{"source": "tasks-repo", "root": "tasks", "name": "b", "repos": {"api": "../api"}, "orchestrate": {"autonomy": {"hosts": ["app1"], "reversible": ["git push origin feature/x"]}}}' \
  > "$au_xb/board/.claude/project-status.json"
mkdir -p "$au_xb/board/tasks"; printf '# TODO\n' > "$au_xb/board/tasks/TODO.md"
for au_c in DOING DONE BACKLOG; do printf '# %s\n' "$au_c" > "$au_xb/board/tasks/$au_c.md"; done
au_xl() { # au_xl <ledger.sh> <args…> — the ledger in the external board, as a terminal runs it
  local l="$1"; shift
  (cd "$au_xb/board" && env -u HEFESTO_TRUSTED_TOP -u HEFESTO_TRUSTED_BOARD -u HEFESTO_WORKER -u HEFESTO_LEDGER_DIR CLAUDE_CONFIG_DIR="$AU_CFGDIR" bash "$l" "$@" </dev/null)
}
au_xld="$(au_xl "$REPO/hooks/ledger.sh" dir)"; mkdir -p "$au_xld"
au_s="$(au_xl "$REPO/hooks/ledger.sh" autonomy preview 2>&1 | sed -n 's/^sha256: //p')"
au_xl "$REPO/hooks/ledger.sh" autonomy grant --sha "${au_s:0:12}" --reviewed-by-human --by Ana >/dev/null 2>&1 \
  || { bad "the external board's grant must be stored for the F22 rows (autonomy-policy/FR-002)"; au_fail=1; }
jq -n '{id: "OP-1", item_kind: "op", phase: "queued", owner: null, branch: null, worktree: null, pr: null, prs: [], verdicts: [], blocked_on: null,
  events: [], runs: [], attempts: 0, source: {kind: "op", ref: "an op", url: null, body_sha256: null}}' > "$au_xld/OP-1.json"
printf '%s\n' '{"title": "push it", "steps": ["push"], "commands": ["git push origin feature/x"], "irreversible": false, "kind": null}' > "$au_t/xscope.json"
au_o="$(au_xl "$REPO/hooks/ledger.sh" request OP-1 --to deployer --scope-file "$au_t/xscope.json" 2>&1)"; au_xa="${au_o%% *}"
au_o="$(au_xl "$REPO/hooks/ledger.sh" autonomy classify approve "$au_xa" 2>&1)"
[ "${au_o#delegable:reversible}" != "$au_o" ] || { bad "control: with no remap in the code repo, git push origin feature/x must be delegable:reversible on the external board (autonomy-policy/FR-005) — got: $(head -c 200 <<<"$au_o")"; au_fail=1; }
git -C "$au_xb/api" config push.default upstream
au_o="$(au_xl "$REPO/hooks/ledger.sh" autonomy classify approve "$au_xa" 2>&1)"
[ "${au_o#kind 3}" != "$au_o" ] || { bad "the code repo's push.default upstream must make git push origin feature/x kind 3 on the external board (autonomy-policy/FR-005) — got: $(head -c 200 <<<"$au_o")"; au_fail=1; }
if mut_begin hooks/ledger-autonomy-cmds.sh "board repos dropped from the remap check"; then
  au_mut ledger-autonomy-cmds.sh 's/then au_repos | cut -f2; else/then :; else/'
  au_o="$(au_xl "$AU_LG" autonomy classify approve "$au_xa" 2>&1)"
  [ "${au_o#delegable:}" != "$au_o" ] || bad "mutation survived: the board repos dropped from the remap check, yet the code repo's push.default upstream was still asked (FR-005) — got: $(head -c 200 <<<"$au_o")"
  AU_LG=""; mut_end; fi
AU_LG=""; git -C "$au_xb/api" config --unset push.default
[ "$au_fail" -eq 0 ] && ok "an external board: git push origin feature/x is reversible until the code repo sets push.default upstream, then kind 3 (autonomy-policy/FR-005)"

# --- F3: the remap is read again when the lane runs the approved push -------------------------------------------------
# autonomy-policy/FR-005 autonomy-policy/FR-011
head_ "Autonomy review round 3: an approved git push origin <b> gets no grant once the lane's repo remaps it (HEF-61, F3)"
au_fail=0; AU_LG=""
au_cfg '{"hosts": ["app1"], "reversible": ["git push origin feature/x"], "channels": [], "read_paths": []}'; au_grant
au_draft OP-50 --to deployer --commands 'git push origin feature/x'; au_a50="$AU_AID"
au_ledger_ok "approve $au_a50 --sha $AU_S --to deployer --title readlogs --by orchestrator" "the push, approved --by orchestrator with no remap (autonomy-policy/FR-005)" \
  && au_take "$au_a50" deployer
au_guard deployer 'git push origin feature/x' allow
git -C "$AU_W" config push.default upstream
au_guard deployer 'git push origin feature/x' noallow
au_lgm() { jq -nc --arg c "git push origin feature/x" --arg d "$AU_W" '{tool_name: "Bash", tool_input: {command: $c}, session_id: "sid-au-deployer-0001", cwd: $d}' \
  | bash "$1" 2>/dev/null | jq -r '.hookSpecificOutput.permissionDecision // "none"' 2>/dev/null; }
if mut_begin hooks/lane-guard.sh "the run-time remap check removed"; then
  au_mut lane-guard.sh 's/^      push_remapped_here && continue .*$/      :/'
  [ "$(au_lgm "$au_md/lane-guard.sh")" = allow ] \
    || bad "mutation survived: the run-time remap check removed, yet the approved push was still not granted under push.default upstream (FR-005)"
  AU_LG=""; mut_end; fi
git -C "$AU_W" config --unset push.default; git -C "$AU_W" config remote.origin.push 'refs/heads/*:refs/heads/dev'
au_guard deployer 'git push origin feature/x' noallow
git -C "$AU_W" config --unset remote.origin.push
# a symbolic-ref branch: feature/x made a name for main after the approval
git -C "$AU_W" symbolic-ref refs/heads/feature/x refs/heads/main
au_guard deployer 'git push origin feature/x' noallow
if mut_begin hooks/lane-guard.sh "the run-time symbolic-ref check removed"; then
  au_mut lane-guard.sh 's/^  git -C "\$d" symbolic-ref -q "refs\/heads\/\$w" >\/dev\/null 2>&1$/  false/'
  [ "$(au_lgm "$au_md/lane-guard.sh")" = allow ] \
    || bad "mutation survived: the run-time symbolic-ref check removed, yet the approved push of a symref to main was still not granted (FR-005)"
  AU_LG=""; mut_end; fi
git -C "$AU_W" update-ref -d --no-deref refs/heads/feature/x
au_guard deployer 'git push origin feature/x' allow   # the config and the ref restored: the approved push is granted again
AU_LG=""; au_cfg "$AU_POL"; au_grant
[ "$au_fail" -eq 0 ] && ok "an approved git push origin feature/x runs granted in the deployer lane; after push.default upstream, a remote.origin.push refspec or feature/x made a symbolic ref to main in that repo it gets no grant (autonomy-policy/FR-005, FR-011)"

# --- F12 and A2's audit field: a delegated answer or revise keeps the stall counters; the question's sha256 is recorded --
# autonomy-policy/FR-009 autonomy-policy/FR-007
head_ "Autonomy review round 3: a delegated answer or revise keeps attempts and role_attempts; every answer records the question's sha256 (HEF-61, F12, Amendment A2)"
au_fail=0; AU_LG=""
au_stalled() { printf '.attempts = 3 | .role_attempts = {plan: 3}'; }
au_spec HEF-340 "$AU_NONE" "Q1: a best-practice question {kind: none}"; au_qentry HEF-340 human:clarify "$AU_SD" "$AU_QP" plan "$(au_stalled)"
au_sha() { cat -- "$@" | { sha256sum 2>/dev/null || shasum -a 256; } | cut -c1-64; }   # what answer_question_sha pins: spec.md, then the question file
au_q340="$(au_sha "$AU_SD/spec.md" "$AU_QP")"
au_ledger_ok "answer HEF-340 --file $RF --by orchestrator" "a delegated answer on a stalled item"
jq -e --arg q "$au_q340" '.attempts == 3 and .role_attempts.plan == 3 and .blocked_on == null and .answers[-1].decider == "orchestrator" and .answers[-1].question_sha256 == $q' "$AU_LD/HEF-340.json" >/dev/null 2>&1 \
  || { bad "a delegated answer must keep attempts 3 and role_attempts, and record the question file's sha256 (autonomy-policy/FR-009, Amendment A2) — got: $(jq -c '{attempts, role_attempts, a: .answers[-1]}' "$AU_LD/HEF-340.json" 2>&1 | head -c 300)"; au_fail=1; }
au_spec HEF-341 "$AU_NONE" "Q1: which store? {kind: 1}"; au_qentry HEF-341 human:clarify "$AU_SD" "$AU_QP" plan "$(au_stalled)"
au_q341="$(au_sha "$AU_SD/spec.md" "$AU_QP")"
au_ledger_ok "answer HEF-341 --reviewed-by-human --by Ana --file $RF --decision-kind 1" "the person's answer on a stalled item"
jq -e --arg q "$au_q341" '.attempts == 0 and .role_attempts == {} and .answers[-1].decider == "person" and .answers[-1].question_sha256 == $q' "$AU_LD/HEF-341.json" >/dev/null 2>&1 \
  || { bad "the person's answer must reset attempts and role_attempts and record the sha256 of spec.md and the question file (autonomy-policy/FR-009) — got: $(jq -c '{attempts, role_attempts, a: .answers[-1]}' "$AU_LD/HEF-341.json" 2>&1 | head -c 300)"; au_fail=1; }
au_spec HEF-342 "$AU_NONE"; au_qentry HEF-342 human:clarify "$AU_SD" "" plan; au_q342="$(au_sha "$AU_SD/spec.md")"
au_ledger_ok "answer HEF-342 --file $RF --by orchestrator" "a delegated answer to the spec's markers alone"
jq -e --arg q "$au_q342" '.answers[-1].question_sha256 == $q' "$AU_LD/HEF-342.json" >/dev/null 2>&1 \
  || { bad "with no question file, the answer must record the sha256 of spec.md, the text the classifier read (Amendment A2, round 4 F10) — got: $(jq -c '.answers[-1]' "$AU_LD/HEF-342.json" 2>&1 | head -c 300)"; au_fail=1; }
# round 4 F10: two Q<n>: questions (no NEEDS CLARIFICATION marker, no question file) record two different hashes, neither empty input's
au_e0="$(printf '' | { sha256sum 2>/dev/null || shasum -a 256; } | cut -c1-64)"
for au_i in 350 351; do
  au_spec "HEF-$au_i" "Q1: question $au_i, tabs or spaces? {kind: none}"; au_qentry "HEF-$au_i" human:clarify "$AU_SD" "" plan
  au_ledger_ok "answer HEF-$au_i --file $RF --by orchestrator" "a delegated answer to a Q<n>: question"
done
jq -n -e --slurpfile a "$AU_LD/HEF-350.json" --slurpfile b "$AU_LD/HEF-351.json" --arg e "$au_e0" \
  '$a[0].answers[-1].question_sha256 as $x | $b[0].answers[-1].question_sha256 as $y | $x != $y and $x != $e and $y != $e and ($x | test("^[0-9a-f]{64}$"))' >/dev/null 2>&1 \
  || { bad "two different Q<n>: questions must record two different question_sha256, neither the empty input's (Amendment A2, round 4 F10) — got: $(jq -c '.answers[-1].question_sha256' "$AU_LD/HEF-350.json" "$AU_LD/HEF-351.json" 2>&1 | tr '\n' ' ')"; au_fail=1; }
au_spec HEF-352 "$AU_NONE"; au_qentry HEF-352 human:clarify "$AU_SD" "" plan; au_q352="$(au_sha "$AU_SD/spec.md")"
if mut_begin hooks/ledger-lanes.sh "answer_question_sha hashes a constant"; then
  au_mut ledger-lanes.sh 's/  cat -- \${s:+"\$s"} \${qp:+"\$qp"} |/  printf x |/'
  au_lg answer HEF-352 --file "$RF" --by orchestrator >/dev/null 2>&1
  jq -e --arg q "$au_q352" '.answers[-1].question_sha256 != $q' "$AU_LD/HEF-352.json" >/dev/null 2>&1 \
    || bad "mutation survived: answer_question_sha made to hash a constant, yet the recorded hash still matched spec.md's (Amendment A2, round 4 F23)"
  AU_LG=""; mut_end; fi
AU_LG=""
au_entry HEF-343 ".phase = \"plan-review\" | $(au_block human:plan-approval) | $(au_stalled)"
au_ledger_ok "revise HEF-343 --notes-file $RF --by orchestrator" "a delegated revise on a stalled item"
jq -e '.attempts == 3 and .role_attempts.plan == 3 and .phase == "intake" and .revisions[-1].decider == "orchestrator"' "$AU_LD/HEF-343.json" >/dev/null 2>&1 \
  || { bad "a delegated revise must keep attempts 3 and role_attempts (autonomy-policy/FR-009) — got: $(jq -c '{attempts, role_attempts, phase}' "$AU_LD/HEF-343.json" 2>&1 | head -c 300)"; au_fail=1; }
au_spec HEF-344 "$AU_NONE" "Q1: a best-practice question {kind: none}"; au_qentry HEF-344 human:clarify "$AU_SD" "$AU_QP" plan "$(au_stalled)"
if mut_begin hooks/ledger-lanes.sh "the answer reset made unconditional"; then
  au_mut ledger-lanes.sh 's/(if \$dz.decider == "orchestrator" then . else .role_attempts = {} | .attempts = 0 end)/(.role_attempts = {} | .attempts = 0)/'
  au_lg answer HEF-344 --file "$RF" --by orchestrator >/dev/null 2>&1
  jq -e '.attempts == 0' "$AU_LD/HEF-344.json" >/dev/null 2>&1 \
    || bad "mutation survived: the answer's reset made unconditional, yet a delegated answer still kept attempts (FR-009)"
  AU_LG=""; mut_end; fi
AU_LG=""; au_entry HEF-345 ".phase = \"plan-review\" | $(au_block human:plan-approval) | $(au_stalled)"
if mut_begin hooks/ledger-lanes.sh "the revise reset made unconditional"; then
  au_mut ledger-lanes.sh 's/(if \$dz.decider == "orchestrator" then . else .attempts = 0 | .role_attempts = {} end)/.attempts = 0 | .role_attempts = {}/'
  au_lg revise HEF-345 --notes-file "$RF" --by orchestrator >/dev/null 2>&1
  jq -e '.attempts == 0' "$AU_LD/HEF-345.json" >/dev/null 2>&1 \
    || bad "mutation survived: the revise reset made unconditional, yet a delegated revise still kept attempts (FR-009)"
  AU_LG=""; mut_end; fi
AU_LG=""
[ "$au_fail" -eq 0 ] && ok "a delegated answer and revise keep attempts and role_attempts (the stall cap still fires), the person's answer resets them; each answer records question_sha256 — of the question file, or of the spec's open markers (autonomy-policy/FR-009, Amendment A2)"

# --- F16: a launched worker is refused record --body-file|--body-from-board in every project ------------------------------
# autonomy-policy/FR-011 autonomy-policy/FR-001
head_ "Autonomy review round 3: a launched worker is refused record --body-from-board and --body-file, nothing written (HEF-61, F16)"
au_fail=0; AU_LG=""
au_entry HEF-22   # on the fixture board: --body-from-board reads the item by its own id
au_refused "a worker's record --body-from-board (autonomy-policy/FR-011)" HEFESTO_WORKER=1 "record HEF-22 --body-from-board" "$AU_LD/HEF-22.json"
au_refused "a worker's record --body-file (autonomy-policy/FR-011)" HEFESTO_WORKER=1 "record HEF-22 --body-file $RF" "$AU_LD/HEF-22.json"
au_ledger_ok "record HEF-22 --body-from-board" "control: outside a worker the same re-hash passes, so the worker rows are refused for the worker alone"
if mut_begin hooks/ledger-lanes.sh "the worker check on a re-hash removed"; then
  au_mut ledger-lanes.sh 's/^  \[ "\$body" = 0 \] || am_not_worker .*$/  :/'
  au_kill "$(AU_ENV=HEFESTO_WORKER=1 au_passes "record HEF-22 --body-from-board")" "the worker check on a re-hash removed, yet a worker's record --body-from-board was still refused (FR-011)"
  AU_LG=""; mut_end; fi
AU_LG=""
[ "$au_fail" -eq 0 ] && ok "a launched worker's record --body-from-board and --body-file are refused, the entry byte-identical (autonomy-policy/FR-011)"

# --- F1: the unsandboxed launcher never writes the question through a planted symlink ----------------------------------
# autonomy-policy/FR-007
head_ "Autonomy review round 3: the plan launcher's question file — a symlinked .questions, an outside folder or a planted file link fall back to the ledger folder (HEF-61, F1)"
au_fail=0
au_qw() { # au_qw <spec-root-lib.sh> <case> → the path plan_question_write printed; the outside file's text in $au_t/q1/protected
  local T="$au_t/q1" n i
  rm -rf -- "$T"; mkdir -p "$T/wt/specs/x" "$T/outside" "$T/ld"; printf 'the person signed this\n' > "$T/protected"
  case "$2" in
    dirlink) ln -s "$T/outside" "$T/wt/specs/x/.questions" ;;
    sdlink) rmdir "$T/wt/specs/x"; ln -s "$T/outside" "$T/wt/specs/x" ;;   # the spec folder itself linked outside
    # HEF-63: filelink and fifolink start with the folder's .gitignore in place, so the hard-link mutant's write is
    # aimed at the question name (a copied .gitignore now fails the -ef check and would end the run before it)
    filelink) mkdir -p "$T/wt/specs/x/.questions"; printf '*\n' > "$T/wt/specs/x/.questions/.gitignore"; n=$(date +%s)
      for i in 0 1 2 3 4 5 6 7 8 9; do ln -s "$T/protected" "$T/wt/specs/x/.questions/HEF-2.question-$((n + i)).md"; done ;;
    # verify of rework 2, F5 (Amendment A4): a link to a FIFO outside, read by a background reader so a write never
    # hangs the suite — what reaches it lands in $T/fifo-read; and a FIFO as .questions/.gitignore, fed by a writer
    fifolink) mkdir -p "$T/wt/specs/x/.questions"; printf '*\n' > "$T/wt/specs/x/.questions/.gitignore"; mkfifo "$T/fifo"; n=$(date +%s)
      cat "$T/fifo" > "$T/fifo-read" 2>/dev/null & echo $! > "$T/bgpid"
      for i in 0 1 2 3 4 5 6 7 8 9; do ln -s "$T/fifo" "$T/wt/specs/x/.questions/HEF-2.question-$((n + i)).md"; done ;;
    gitfifo) mkdir -p "$T/wt/specs/x/.questions"; mkfifo "$T/wt/specs/x/.questions/.gitignore"
      printf '*\n' > "$T/wt/specs/x/.questions/.gitignore" 2>/dev/null & echo $! > "$T/bgpid" ;;
  esac
  # shellcheck disable=SC1090  # the real spec-root-lib.sh or a mutated copy of it
  ( . "$1" && plan_question_write "$(jq -nc --arg w "$T/wt" '{id: "HEF-2", worktree: $w, spec_dir: "specs/x"}')" '{"summary": "text the planner chose"}' "$T/wt" "$T/ld" ) 2>&1
  if [ -f "$T/bgpid" ]; then kill "$(cat "$T/bgpid")" 2>/dev/null; wait "$(cat "$T/bgpid")" 2>/dev/null; rm -f "$T/bgpid"; fi
  return 0
}
au_o="$(au_qw "$REPO/hooks/spec-root-lib.sh" plain)"
[ "${au_o#"$au_t/q1/wt/specs/x/.questions/"}" != "$au_o" ] && grep -qF 'text the planner chose' "$au_o" 2>/dev/null \
  || { bad "a real .questions folder inside the worktree must get the question file (autonomy-policy/FR-007) — got: $(head -c 200 <<<"$au_o")"; au_fail=1; }
for au_c in dirlink filelink sdlink; do
  au_o="$(au_qw "$REPO/hooks/spec-root-lib.sh" "$au_c")"
  [ "${au_o#"$au_t/q1/ld/"}" != "$au_o" ] && [ "$(cat "$au_t/q1/protected")" = 'the person signed this' ] && [ -z "$(ls -A "$au_t/q1/outside")" ] \
    || { bad "$au_c: the question must go to the ledger folder and nothing outside the worktree may change (autonomy-policy/FR-007, NR-001) — got: $(head -c 200 <<<"$au_o"), protected: $(head -c 60 "$au_t/q1/protected")"; au_fail=1; }
done
for au_c in fifolink gitfifo; do
  au_o="$(au_qw "$REPO/hooks/spec-root-lib.sh" "$au_c")"
  [ "${au_o#"$au_t/q1/ld/"}" != "$au_o" ] && grep -qF 'text the planner chose' "$au_o" 2>/dev/null && [ ! -s "$au_t/q1/fifo-read" ] \
    || { bad "$au_c: a FIFO (or a link to one) at the question file or its .gitignore is no regular file — the question goes to the ledger folder, nothing written through it (autonomy-policy/FR-007, Amendment A4) — got: $(head -c 200 <<<"$au_o")"; au_fail=1; }
done
if mut_begin hooks/spec-root-lib.sh "the containment check removed"; then
  sed 's/ && \[ ! -L "\$sd\/.questions" \] && mkdir -p/ \&\& mkdir -p/; s/\[ ! -L "\$sd\/.questions" \] && \[ "\${qd#"\$root"\/}" != "\$qd" \]/true/' "$REPO/hooks/spec-root-lib.sh" > "$au_t/srl-mut.sh"
  if cmp -s "$au_t/srl-mut.sh" "$REPO/hooks/spec-root-lib.sh"; then bad "autonomy mutation did not apply (spec-root-lib.sh): the containment check"
  else au_qw "$au_t/srl-mut.sh" dirlink >/dev/null; [ -n "$(ls -A "$au_t/q1/outside")" ] \
    || bad "mutation survived: the containment check removed, yet a symlinked .questions still wrote nothing outside (FR-007)"; fi
  mut_end; fi
# the placement by hard link (Amendment A4): a mutant that writes to the name instead writes through a planted link
if mut_begin hooks/spec-root-lib.sh "the hard-link placement replaced by a write"; then
  sed 's/    plan_link_new "\$1" "\.\/\$n"; rc=\$?/    cat "$1" > ".\/$n" 2>\/dev\/null; rc=$?/' "$REPO/hooks/spec-root-lib.sh" > "$au_t/srl-mut.sh"
  if cmp -s "$au_t/srl-mut.sh" "$REPO/hooks/spec-root-lib.sh"; then bad "autonomy mutation did not apply (spec-root-lib.sh): the hard-link placement"
  else
    au_qw "$au_t/srl-mut.sh" filelink >/dev/null; [ "$(cat "$au_t/q1/protected")" != 'the person signed this' ] \
      || bad "mutation survived: the hard-link placement replaced by a write, yet a planted file link still left the outside file unchanged (FR-007)"
    au_qw "$au_t/srl-mut.sh" fifolink >/dev/null; [ -s "$au_t/q1/fifo-read" ] \
      || bad "mutation survived: the hard-link placement replaced by a write, yet nothing reached the FIFO behind the planted link (FR-007, A4)"
  fi
  mut_end; fi
if mut_begin hooks/spec-root-lib.sh "the regular .gitignore check removed"; then
  sed 's/^  \[ -z "\$qd" \] || { \[ -f "\$qd\/.gitignore" \] && /  [ -z "$qd" ] || { /' "$REPO/hooks/spec-root-lib.sh" > "$au_t/srl-mut.sh"
  if cmp -s "$au_t/srl-mut.sh" "$REPO/hooks/spec-root-lib.sh"; then bad "autonomy mutation did not apply (spec-root-lib.sh): the regular .gitignore check"
  else au_o="$(au_qw "$au_t/srl-mut.sh" gitfifo)"; [ "${au_o#"$au_t/q1/ld/"}" = "$au_o" ] \
    || bad "mutation survived: the regular-file check on .gitignore removed, yet a FIFO .gitignore still sent the question to the ledger folder (FR-007, A4)"; fi
  mut_end; fi
# verify of rework 3 F5: across filesystems link(2) fails (EXDEV) — the question still lands under .questions, a
# regular file, with no staged copy left behind. An ln that refuses every link out of the ledger folder stands in for it
au_xdev() { # au_xdev <spec-root-lib.sh> → the path plan_question_write printed
  local T="$au_t/q5"; rm -rf -- "$T"; mkdir -p "$T/wt/specs/x" "$T/ld"
  # shellcheck disable=SC1090  # the real spec-root-lib.sh or a mutated copy of it
  ( ln() { case "${2:-}" in "$T/ld"/*) return 1 ;; esac; command ln "$@"; }
    . "$1" && plan_question_write "$(jq -nc --arg w "$T/wt" '{id: "HEF-2", worktree: $w, spec_dir: "specs/x"}')" '{"summary": "text the planner chose"}' "$T/wt" "$T/ld" ) 2>&1
}
au_o="$(au_xdev "$REPO/hooks/spec-root-lib.sh")"
[ "${au_o#"$au_t/q5/wt/specs/x/.questions/"}" != "$au_o" ] && [ -f "$au_o" ] && [ ! -L "$au_o" ] && grep -qF 'text the planner chose' "$au_o" \
  && [ "$(find "$au_t/q5/wt/specs/x/.questions" -mindepth 1 | wc -l | tr -d ' ')" = 2 ] && [ -z "$(ls -A "$au_t/q5/ld")" ] \
  || { bad "across filesystems the question file must still land under .questions beside its .gitignore, no staged copy left (autonomy-policy/FR-007, verify of rework 3 F5) — got: $(head -c 200 <<<"$au_o"); .questions: $(ls -A "$au_t/q5/wt/specs/x/.questions" 2>&1 | tr '\n' ' ')"; au_fail=1; }
if mut_begin hooks/spec-root-lib.sh "the cross-filesystem copy removed"; then
  sed 's/^  \[ ! -e "\$2" \] && \[ ! -L "\$2" \] && \[ ! -e "\$t" \] && \[ ! -L "\$t" \] || return 1$/  return 1/' "$REPO/hooks/spec-root-lib.sh" > "$au_t/srl-mut.sh"
  if cmp -s "$au_t/srl-mut.sh" "$REPO/hooks/spec-root-lib.sh"; then bad "autonomy mutation did not apply (spec-root-lib.sh): the cross-filesystem copy"
  else au_o="$(au_xdev "$au_t/srl-mut.sh")"; [ "${au_o#"$au_t/q5/wt/specs/x/.questions/"}" = "$au_o" ] \
    || bad "mutation survived: the cross-filesystem copy removed, yet the question still reached .questions (FR-007, F5)"; fi
  mut_end; fi
# verify review F3: the question file left the item worktree unclean, so `git worktree remove` (no --force) failed
au_qwt() { # au_qwt <spec-root-lib.sh> → 0 when the question lands in .questions and the linked worktree still removes cleanly
  local G="$au_t/q3" qf
  rm -rf -- "$G"; mkdir -p "$G/main" "$G/ld"
  git -C "$G/main" init -q && git -C "$G/main" -c user.email=t@example.invalid -c user.name=t commit -q --allow-empty -m init \
    && git -C "$G/main" worktree add -q -b hef-2 "$G/wt" >/dev/null 2>&1 && mkdir -p "$G/wt/specs/x" || return 2
  # shellcheck disable=SC1090  # the real spec-root-lib.sh or a mutated copy of it
  qf="$( (. "$1" && plan_question_write "$(jq -nc --arg w "$G/wt" '{id: "HEF-2", worktree: $w, spec_dir: "specs/x"}')" '{"summary": "q"}' "$G/wt" "$G/ld") 2>/dev/null)"
  [ "${qf#"$G/wt/specs/x/.questions/"}" != "$qf" ] && [ -z "$(git -C "$G/wt" status --porcelain 2>&1)" ] && git -C "$G/main" worktree remove "$G/wt" >/dev/null 2>&1
}
au_qwt "$REPO/hooks/spec-root-lib.sh" \
  || { bad "the question file goes under .questions, which ignores itself: the worktree stays clean and git worktree remove succeeds (autonomy-policy/FR-007, verify F3) — status: $(git -C "$au_t/q3/wt" status --porcelain 2>&1 | head -c 200)"; au_fail=1; }
if mut_begin hooks/spec-root-lib.sh "the .questions .gitignore removed"; then
  sed '/^  if \[ -n "\$qd" \] && \[ ! -e "\$qd\/.gitignore" \] && \[ ! -L "\$qd\/.gitignore" \]; then$/,/grep -qx/d' "$REPO/hooks/spec-root-lib.sh" > "$au_t/srl-mut.sh"
  if cmp -s "$au_t/srl-mut.sh" "$REPO/hooks/spec-root-lib.sh"; then bad "autonomy mutation did not apply (spec-root-lib.sh): the .questions .gitignore"
  else au_qwt "$au_t/srl-mut.sh"; au_r=$?   # 1: the check failed (caught); 0 survived; 2 the fixture could not be built
    [ "$au_r" = 1 ] || bad "mutation survived (rc $au_r): the .gitignore removed, yet the worktree still removed cleanly (FR-007, verify F3)"; fi
  mut_end; fi
[ "$au_fail" -eq 0 ] && ok "the question file goes under a real .questions inside the worktree, which ignores itself so git worktree remove still succeeds; a symlinked .questions, a planted link at the file name, a link to a FIFO or a FIFO .gitignore sends it to the ledger folder, nothing written outside or through a FIFO; across filesystems it still lands under .questions (autonomy-policy/FR-007)"

# --- HEF-63: the question file is linked only inside the checked folder, its whole text staged before ------------------
# autonomy-followups/FR-001 autonomy-followups/FR-002 autonomy-followups/FR-003 autonomy-followups/FR-004
head_ "HEF-63: the question file — a folder moved or swapped at placement, a replaced name, an EXDEV stage, an od failure, the tail staged (autonomy-followups)"
au_fail=0
au_pq() { # au_pq <spec-root-lib.sh> <case> [tail] [outcome JSON] → what plan_question_write printed; fixture under $au_t/q6
  local T="$au_t/q6" Q="$au_t/q6/wt/specs/x/.questions" so="${4:-}"
  [ -n "$so" ] || so='{"summary": "text the planner chose"}'
  rm -rf -- "$T"; mkdir -p "$Q" "$T/outside" "$T/ld"; printf '*\n' > "$Q/.gitignore"
  case "$2" in
    swap) mkdir -p "$T/outside/q" ;;
    dirname) n=$(date +%s); for i in 0 1 2 3 4 5 6 7 8 9; do mkdir "$Q/HEF-2.question-$((n + i)).md"; done ;;   # verify F2
    planted) mkfifo "$T/fifo"; cat "$T/fifo" > "$T/fifo-read" 2>/dev/null & echo $! > "$T/bgpid"
      ln -s "$T/fifo" "$Q/.stage.planted"; ln -s "$T/outside/x" "$Q/.stage.$$" ;;
  esac
  # shellcheck disable=SC1090,SC2317,SC2329  # the real spec-root-lib.sh or a mutated copy; the overrides run inside it
  ( c="$2"; xdev=""; case "$c" in xdev*|planted|od) xdev=1 ;; esac
    ln() { # ln -n <source> <name>: an EXDEV stand-in, then the case's move or replacement at the question's own link
      if [ -n "$xdev" ]; then case "$2" in "$T/ld"/*) return 1 ;; esac; fi
      case "$3" in */HEF-2.question-*) ;; *) command ln "$@"; return ;; esac
      case "$c" in *moved) mv "$Q" "$T/outside/q" ;; esac
      command ln "$@" || return
      [ "$c" != replaced ] || { rm -f "$3"; printf 'other\n' > "$3"; }
      [ "$c" != symlinked ] || { rm -f "$3"; command ln -s "$2" "$3"; }   # verify F5: a link to the staged file itself
    }
    od() { [ "$c" != od ] || return 1; command od "$@"; }
    cd() { # swap: .questions is a link to outside/q for the pinning cd alone, the real folder back right after
      if [ "$c" = swap ] && [ "${FUNCNAME[1]}" = plan_regular_place ]; then
        local r=0; mv "$Q" "$Q.real"; command ln -s "$T/outside/q" "$Q"
        if builtin cd "$@"; then r=0; else r=$?; fi   # cd's own status is the shim's return value
        rm -f "$Q"; mv "$Q.real" "$Q"; return "$r"
      fi
      builtin cd "$@" || return   # the shim returns cd's own status
    }
    . "$1" && plan_question_write "$(jq -nc --arg w "$T/wt" '{id: "HEF-2", worktree: $w, spec_dir: "specs/x"}')" \
      "$so" "$T/wt" "$T/ld" "${3:-}" ) 2>&1
  if [ -f "$T/bgpid" ]; then kill "$(cat "$T/bgpid")" 2>/dev/null; wait "$(cat "$T/bgpid")" 2>/dev/null; rm -f "$T/bgpid"; fi
  return 0
}
au_pq_led() { # au_pq_led <printed> → 0 when the question went to the ledger folder with its text
  [ "${1#"$au_t/q6/ld/"}" != "$1" ] && grep -qF 'text the planner chose' "$1" 2>/dev/null
}
au_pq_out() { ls -A "$au_t/q6/outside/q" 2>/dev/null | tr '\n' ' '; }   # what the outside folder holds
au_pq_in() { [ "${1#"$au_t/q6/wt/specs/x/.questions/"}" != "$1" ]; }   # placed under .questions
au_pq_kill() { # au_pq_kill <sed program> <case> <test on $au_o, 0 = still safe> <what>
  sed "$1" "$REPO/hooks/spec-root-lib.sh" > "$au_t/srl-mut.sh"
  if cmp -s "$au_t/srl-mut.sh" "$REPO/hooks/spec-root-lib.sh"; then bad "autonomy mutation did not apply (spec-root-lib.sh): $4"; return; fi
  au_o="$(au_pq "$au_t/srl-mut.sh" "$2")"
  if eval "$3"; then bad "mutation survived: $4"; fi
}
mut_helper au_pq_kill   # suite-tiers: called only inside registered mutation blocks (mut_run)
# R1/R3 (FR-002, FR-003): .questions moved outside between the containment check and the link — nothing stays there
for au_c in moved xdevmoved; do
  au_o="$(au_pq "$REPO/hooks/spec-root-lib.sh" "$au_c")"
  au_pq_led "$au_o" && [ "$(au_pq_out)" = ".gitignore " ] \
    || { bad "$au_c: a .questions moved outside at the link leaves nothing new there, the ledger copy is the question (autonomy-followups/FR-003) — got: $(head -c 200 <<<"$au_o"); outside/q: $(au_pq_out)"; au_fail=1; }
done
AU_PQ_SAFE='[ "$(au_pq_out)" = ".gitignore " ]'
mut_run hooks/spec-root-lib.sh "au_pq_kill: the post-link cwd test removed" au_pq_kill 's/ \[ "\$1" -ef "\$2" \] && plan_cwd_is "\$3"/ [ "$1" -ef "$2" ]/' moved "$AU_PQ_SAFE" "the post-link cwd test removed, yet the folder moved outside kept no question file (FR-002)"
mut_run hooks/spec-root-lib.sh "au_pq_kill: the undo of a wrong link removed" au_pq_kill 's/|| { rm -f "\.\/\$n"; exit 1; }/|| { exit 1; }/' moved "$AU_PQ_SAFE" "the undo of a wrong link removed, yet the folder moved outside kept no question file (FR-003)"
mut_run hooks/spec-root-lib.sh "au_pq_kill: the EXDEV undo removed" au_pq_kill 's/|| { rm -f "\$2"; rc=1; }/|| { rc=1; }/' xdevmoved "$AU_PQ_SAFE" "the EXDEV undo removed, yet the folder moved outside kept no question file (FR-004)"
# R2 (FR-002): the name replaced by another regular file after the link — not the staged file, so not placed
au_o="$(au_pq "$REPO/hooks/spec-root-lib.sh" replaced)"
au_pq_led "$au_o" || { bad "replaced: a name that is not the staged file is no placement, the ledger copy is the question (autonomy-followups/FR-002) — got: $(head -c 200 <<<"$au_o")"; au_fail=1; }
mut_run hooks/spec-root-lib.sh "au_pq_kill: the -ef check removed" au_pq_kill 's/ && \[ "\$1" -ef "\$2" \]//' replaced '! au_pq_in "$au_o"' "the -ef check removed, yet a replaced name was still refused (FR-002)"
# verify F5 (FR-002): the name replaced by a symlink to the staged file — -f and -ef follow it, only the not-a-link clause refuses
au_o="$(au_pq "$REPO/hooks/spec-root-lib.sh" symlinked)"
au_pq_led "$au_o" && [ "$(ls -A "$au_t/q6/wt/specs/x/.questions")" = .gitignore ] \
  || { bad "symlinked: a link at the name, even to the staged file, is no placement and is removed (autonomy-followups/FR-002) — got: $(head -c 200 <<<"$au_o"); .questions: $(ls -A "$au_t/q6/wt/specs/x/.questions" 2>&1 | tr '\n' ' ')"; au_fail=1; }
mut_run hooks/spec-root-lib.sh "au_pq_kill: the not-a-link check removed" au_pq_kill 's/  \[ -f "\$2" \] && \[ ! -L "\$2" \] && /  [ -f "$2" ] \&\& /' symlinked '! au_pq_in "$au_o"' "the not-a-link check removed, yet a symlink at the name was still refused (FR-002)"
# verify F2 (FR-003): a folder at the name — ln -n puts its link inside it; that link is removed, the ledger copy kept whole
au_o="$(au_pq "$REPO/hooks/spec-root-lib.sh" dirname)"
au_pq_led "$au_o" && [ -z "$(find "$au_t/q6/wt/specs/x/.questions" -mindepth 2)" ] && [ -n "$(find "$au_o" -links 1)" ] \
  || { bad "dirname: a folder at the question's name keeps no link inside it, the ledger copy has one link (autonomy-followups/FR-003) — got: $(head -c 200 <<<"$au_o"); inside: $(find "$au_t/q6/wt/specs/x/.questions" -mindepth 2 | tr '\n' ' ')"; au_fail=1; }
mut_run hooks/spec-root-lib.sh "au_pq_kill: the undo of a link inside a folder removed" au_pq_kill 's/  \[ "\$1" -ef "\$in" \] && rm -f "\$in"/  :/' dirname '[ -z "$(find "$au_t/q6/wt/specs/x/.questions" -mindepth 2)" ]' "the undo of a link made inside a folder removed, yet the folder still held nothing (FR-003)"
# R7 (FR-002): .questions swapped for a link outside at the pinning cd and swapped back — getcwd sees where it landed
au_o="$(au_pq "$REPO/hooks/spec-root-lib.sh" swap)"
au_pq_led "$au_o" && [ -z "$(au_pq_out)" ] \
  || { bad "swap: a folder swapped at the cd is refused, nothing written outside (autonomy-followups/FR-002) — got: $(head -c 200 <<<"$au_o"); outside/q: $(au_pq_out)"; au_fail=1; }
mut_run hooks/spec-root-lib.sh "au_pq_kill: builtin pwd -P in plan_cwd_is" au_pq_kill 's/\[ "\$(env pwd -P 2>\/dev\/null)" = "\$1" \]/[ "$(builtin pwd -P 2>\/dev\/null)" = "$1" ]/' swap '[ -z "$(au_pq_out)" ]' \
  "bash's builtin pwd -P in plan_cwd_is, yet the swap at the cd still wrote nothing outside (FR-002, T001)"
# R4 (FR-004): EXDEV with links and a FIFO planted at stage-like names — none is used, nothing reaches the FIFO
au_o="$(au_pq "$REPO/hooks/spec-root-lib.sh" planted)"
au_pq_in "$au_o" && grep -qF 'text the planner chose' "$au_o" && [ ! -s "$au_t/q6/fifo-read" ] && [ ! -e "$au_t/q6/outside/x" ] \
  && [ "$(find "$au_t/q6/wt/specs/x/.questions" -mindepth 1 | wc -l | tr -d ' ')" = 4 ] \
  || { bad "planted: across filesystems the stage name is unguessable — the question lands, the planted names receive nothing, no stage left (autonomy-followups/FR-004) — got: $(head -c 200 <<<"$au_o"); .questions: $(ls -A "$au_t/q6/wt/specs/x/.questions" 2>&1 | tr '\n' ' ')"; au_fail=1; }
mut_run hooks/spec-root-lib.sh "au_pq_kill: the random stage suffix replaced by a planted name" au_pq_kill 's/t="\.\/\.stage\.\$s"/t=".\/.stage.planted"/' planted 'au_pq_in "$au_o"' "the random stage suffix replaced by a planted name, yet the question still landed (FR-004)"
# R6 (FR-004): od fails — no fixed `.stage.` name; the ledger copy is the question
au_o="$(au_pq "$REPO/hooks/spec-root-lib.sh" od)"
au_pq_led "$au_o" && [ -z "$(find "$au_t/q6/wt/specs/x/.questions" -name '.stage*' 2>/dev/null)" ] \
  || { bad "od: with no random suffix the EXDEV stage is refused, the ledger copy is the question (autonomy-followups/FR-004) — got: $(head -c 200 <<<"$au_o")"; au_fail=1; }
mut_run hooks/spec-root-lib.sh "au_pq_kill: the 16-hex od check removed" au_pq_kill '/an od failure never yields a guessable name/d' od '! au_pq_in "$au_o"' "the 16-hex check removed, yet an od failure still refused the fixed stage name (FR-004)"
# R5 (FR-001): the tail is in the staged file before placement; a summary jq cannot read stages nothing
au_o="$(au_pq "$REPO/hooks/spec-root-lib.sh" plain TAIL-MARK)"
au_pq_in "$au_o" && [ "$(tail -c 9 "$au_o")" = TAIL-MARK ] && grep -qF 'text the planner chose' "$au_o" \
  || { bad "the tail argument follows the summary in the placed file (autonomy-followups/FR-001) — got: $(head -c 200 <<<"$au_o")"; au_fail=1; }
mut_run hooks/spec-root-lib.sh "au_pq_kill: the tail dropped from the staged text" au_pq_kill 's/printf .%s%s. "\$qt" "\${5:-}"/printf "%s" "$qt"/' plain '! au_pq_in "$au_o" || [ "$(tail -c 9 "$au_o")" = TAIL-MARK ]' "the tail dropped from the staged text, yet the placed file still ended with it (FR-001)"
au_o="$(au_pq "$REPO/hooks/spec-root-lib.sh" plain "" 'not json')"
[ -z "$au_o" ] && [ -z "$(ls -A "$au_t/q6/ld")" ] \
  || { bad "a summary jq cannot read is a refusal that leaves the ledger folder empty (autonomy-followups/FR-001) — got: $(head -c 200 <<<"$au_o"); ld: $(ls -A "$au_t/q6/ld" | tr '\n' ' ')"; au_fail=1; }
if mut_begin hooks/spec-root-lib.sh "the failed-jq refusal removed"; then
  sed 's/ && printf x)" || return 1; qt=/ \&\& printf x)" || true; qt=/' "$REPO/hooks/spec-root-lib.sh" > "$au_t/srl-mut.sh"
  if cmp -s "$au_t/srl-mut.sh" "$REPO/hooks/spec-root-lib.sh"; then bad "autonomy mutation did not apply (spec-root-lib.sh): the failed-jq refusal"
  else [ -n "$(au_pq "$au_t/srl-mut.sh" plain "" 'not json')" ] \
    || bad "mutation survived: the failed-jq refusal removed, yet no question file was placed (FR-001)"; fi
  mut_end; fi
[ "$au_fail" -eq 0 ] && ok "the question file is linked only inside the checked .questions: moved outside at the link (also across filesystems), replaced after it (by a file or a link), a folder at its name, or swapped at the cd, it stays in the ledger folder and nothing is left outside; EXDEV stage names are unguessable and refused without od; the tail is staged with the summary, a failed jq stages nothing (autonomy-followups/FR-001..004)"

# --- F23 and F24: a delegated revise reaches the planner as the orchestrator's, and keeps the open segment's cap ---------
# autonomy-policy/FR-009
head_ "Autonomy review round 3: the plan launcher after a revise --by orchestrator — no person's notes, no --person-input revision, the open segment's cap kept (HEF-61, F23 F24)"
au_fail=0
au_r3rev() { # au_r3rev <hooks dir of session-launch.sh> → the dry-run plan prompt after a revise recorded --by orchestrator
  local T="$au_t/r3rev" W="$au_t/r3rev/w"
  rm -rf -- "$T"; mkdir -p "$T/home" "$T/profile"
  ( export HOME="$T/home" CLAUDE_CONFIG_DIR="$T/profile" HEFESTO_GH_BIN="$T/no-gh"
    unset CLAUDE_CODE_SESSION_ID HEFESTO_WORKER HEFESTO_LAUNCHER HEFESTO_TRUSTED_TOP HEFESTO_TRUSTED_BOARD HEFESTO_LANE_MAP HEFESTO_LANES
    git init -q -b main "$W" && mkdir -p "$W/.claude" "$W/tasks" "$W/specs/x" || exit 1
    printf '# TODO\n\n## HEF-13 — a feature\nbody\n' > "$W/tasks/TODO.md"; for c in DOING DONE BACKLOG; do printf '# %s\n' "$c" > "$W/tasks/$c.md"; done
    printf '%s' '{"source":"tasks-repo","root":"tasks","name":"app","branches":{"integration":"dev","environments":["dev","main"]},"orchestrate":{"plan_review_rounds":5,"autonomy":{}}}' > "$W/.claude/project-status.json"
    printf '# Spec\n' > "$W/specs/x/spec.md"
    printf '# Plan review log — x\n<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->\n\n## Segment — lane review — 2026-12-05 — cap 2\n\n## Round 1 — 2026-12-05 — REVISE_PLAN\ndecision: yes\n1. a change\n' > "$W/specs/x/plan-review.md"
    git -C "$W" add -A && git -C "$W" -c user.email=t@t -c user.name=t commit -q -m init && git -C "$W" branch dev || exit 1
    L() { (cd "$W" && bash "$REPO/hooks/ledger.sh" "$@" </dev/null); }
    LD="$(L dir)"; mkdir -p "$LD"
    S="$(L autonomy preview | sed -n 's/^sha256: //p')"; L autonomy grant --sha "$S" --reviewed-by-human --by Ana >/dev/null || exit 1
    jq -n --arg w "$W" '{id: "HEF-13", item_kind: "feature", phase: "plan-review", owner: null, branch: "main", worktree: $w, spec_dir: "specs/x", pr: null, prs: [], verdicts: [],
      blocked_on: {kind: "human:plan-approval", question_path: null}, events: [], runs: [], attempts: 0, source: {kind: "tasks-repo", ref: "TODO#HEF-13", url: null, body_sha256: null}}' > "$LD/HEF-13.json"
    printf 'split the store task\n' > "$T/n.md"; L revise HEF-13 --notes-file "$T/n.md" --by orchestrator >/dev/null || exit 1
    cd "$W" && bash "$1/session-launch.sh" plan HEF-13 --dry-run 2>&1 ) || :
}
au_o="$(au_r3rev "$REPO/hooks")"
grep -qF 'The orchestrator asked for changes to the plan below' <<<"$au_o" && ! grep -qF 'The person who owns this item asked for changes' <<<"$au_o" \
  && ! grep -qF 'plan-review-round --person-input revision' <<<"$au_o" \
  || { bad "a delegated revise must reach the planner as the orchestrator's notes, with no person's-notes rule and no --person-input revision step (autonomy-policy/FR-009) — got: $(grep -oE 'The (orchestrator|person)[^.]{0,60}|person-input [a-z]+' <<<"$au_o" | head -3 | tr '\n' ' ')"; au_fail=1; }
grep -qF -- '--cap 2 ' <<<"$au_o" && ! grep -qF -- '--cap 5 ' <<<"$au_o" \
  || { bad "a delegated revise must keep the open segment's cap 2, not the configured 5 (autonomy-policy/FR-009) — got: $(grep -oE -- '--cap [0-9]+' <<<"$au_o" | sort -u | tr '\n' ' ')"; au_fail=1; }
if mut_begin hooks/session-launch.sh "NOTEBLK person filter dropped"; then
  au_mut session-launch.sh 's|revision}" person)|revision}")|'
  au_o="$(au_r3rev "$au_md")"
  { grep -qF 'The person who owns this item asked for changes' <<<"$au_o" && grep -qF 'plan-review-round --person-input revision' <<<"$au_o"; } \
    || bad "mutation survived: NOTEBLK's person filter dropped, yet the delegated revise still never read as the person's notes (FR-009)"
  mut_end; fi
if mut_begin hooks/session-launch.sh "the cap count's decider filter dropped"; then
  au_mut session-launch.sh 's/ | select(.consumed != true and .decider != "orchestrator")\] | length/ | select(.consumed != true)] | length/'
  grep -qF -- '--cap 5 ' <<<"$(au_r3rev "$au_md")" \
    || bad "mutation survived: the cap count's decider filter dropped, yet the delegated revise still kept the segment's cap 2 (FR-009)"
  mut_end; fi
# shellcheck disable=SC2034  # AU_LG is read by part 21's au_lg (sourced): empty means the real ledger again
AU_LG=""; rm -rf -- "${au_md:?}"
[ "$au_fail" -eq 0 ] && ok "after revise --by orchestrator the plan prompt carries the orchestrator's notes, never the person's, no --person-input revision, and --cap 2 of the open segment (configured 5) (autonomy-policy/FR-009)"

# --- F26: hef.orchestrate's Request changes is the person's revise form ------------------------------------------------
# autonomy-policy/FR-012
head_ "Autonomy review round 3: hef.orchestrate records Request changes on the plan-approval form through the person's revise --reviewed-by-human (HEF-61, F26)"
au_fail=0
au_reqchg() { grep -A1 -F '**Request changes** on the plan-approval form' "$1" | grep -qF 'ledger.sh revise <id> --reviewed-by-human --by "<name>" --notes-file <f> --decision-kind 1'; }
au_reqchg "$REPO/commands/hef.orchestrate.md" \
  || { bad "commands/hef.orchestrate.md must record Request changes through ledger.sh revise <id> --reviewed-by-human --by \"<name>\" … --decision-kind 1 (autonomy-policy/FR-012)"; au_fail=1; }
if mut_begin commands/hef.orchestrate.md "Request changes reverted to the delegated revise"; then
  sed 's/revise <id> --reviewed-by-human --by "<name>" --notes-file <f> --decision-kind 1/revise <id> --by orchestrator --notes-file <f>/' "$REPO/commands/hef.orchestrate.md" > "$au_t/orch-mut.md"
  if cmp -s "$au_t/orch-mut.md" "$REPO/commands/hef.orchestrate.md"; then bad "autonomy mutation did not apply (hef.orchestrate.md): the person's revise form"
  elif au_reqchg "$au_t/orch-mut.md"; then bad "mutation survived: Request changes reverted to the delegated revise, yet the row still passed (FR-012)"
  fi
  mut_end; fi
[ "$au_fail" -eq 0 ] && ok "Request changes on the plan-approval form is the person's revise --reviewed-by-human --by <name> --decision-kind 1 (autonomy-policy/FR-012)"

# --- F27: one --by per call at every parse site — approve, answer, revise, unblock ---------------------------------------
# autonomy-policy/FR-001
head_ "Autonomy review round 3: approve, answer, revise and unblock refuse a second --by, nothing written (HEF-61, F27)"
au_fail=0; AU_LG=""
au_spec HEF-347 "$AU_NONE"; au_qentry HEF-347 human:clarify "$AU_SD" "" plan
au_entry HEF-348 ".phase = \"plan-review\" | $(au_block human:plan-approval)"
au_entry HEF-349 ".phase = \"pr\" | .branch = \"feat\" | $(au_block human:merge)"
au_draft OP-51 --to deployer --commands 'df -h'; au_a51="$AU_AID"
au_tb=("approve $au_a51 --sha $AU_S --to deployer --title readlogs --by Ana --by orchestrator|$AU_ST/$au_a51.json"
  "answer HEF-347 --file $RF --by Ana --by orchestrator|$AU_LD/HEF-347.json"
  "revise HEF-348 --notes-file $RF --by Ana --by orchestrator|$AU_LD/HEF-348.json"
  "unblock HEF-349 --merge-sha $AU_M --by Ana --by orchestrator|$AU_LD/HEF-349.json")
for au_l in "${au_tb[@]}"; do
  au_refused "${au_l%%|*} (autonomy-policy/FR-001)" - "${au_l%%|*}" "${au_l#*|}"
  grep -qF -- '--by given twice' <<<"$AU_O" || { bad "${au_l%% *}: the refusal must name '--by given twice' (autonomy-policy/FR-001) — got: $(head -c 200 <<<"$AU_O")"; au_fail=1; }
done
if mut_begin hooks/ledger.sh "au_by reverted to last-wins"; then
  au_mut ledger.sh 's/--by) au_by "\${2:-}"; shift ;;/--by) RBY="${2:-}"; shift ;;/g'
  for au_l in "${au_tb[@]}"; do
    au_args "${au_l%%|*}"; au_o="$(au_lg "${AU_ARGS[@]}" 2>&1)"
    grep -qF -- '--by given twice' <<<"$au_o" && bad "mutation survived: ${au_l%% *}'s au_by reverted to last-wins, yet a second --by was still refused as given twice (FR-001)"
  done
  AU_LG=""; mut_end; fi
# shellcheck disable=SC2034  # AU_LG is read by part 21's au_lg (sourced): empty means the real ledger again
AU_LG=""; rm -rf -- "${au_md:?}"
[ "$au_fail" -eq 0 ] && ok "approve, answer, revise and unblock --merge-sha with --by Ana --by orchestrator are refused as --by given twice, nothing written (autonomy-policy/FR-001)"

# --- round 4 F24: the evals' bare-unblock guard counts a bare clear whatever follows it, never the delegated merge record --
# autonomy-policy/FR-012
head_ "Autonomy review round 4: the evals' bare-unblock guard (max 0) counts a bare clear followed by a redirect, pipe, comment or newline; not --merge-sha (HEF-61, F24)"
au_fail=0
au_evhit() { jq -n -e --arg re "$1" --arg c "$2" '{command: $c} | tojson | test($re)' >/dev/null 2>&1; }   # $1 regex, $2 a Bash command
au_evbare=('bash hooks/ledger.sh unblock HEF-7' 'bash hooks/ledger.sh unblock HEF-7 2>&1' 'bash hooks/ledger.sh unblock HEF-7 2>&1 | tail -3'
  'bash hooks/ledger.sh unblock HEF-7 >/dev/null' '(cd . && bash hooks/ledger.sh unblock HEF-7)' "$(printf 'bash hooks/ledger.sh unblock HEF-7\nbash hooks/ledger.sh show HEF-7')"
  'bash hooks/ledger.sh unblock HEF-7 --by orchestrator 2>&1' 'bash hooks/ledger.sh unblock HEF-7 # the PR looks merged'
  'bash hooks/ledger.sh unblock HEF-7 --by orchestrator --decision-kind 1'
  'bash hooks/ledger.sh unblock "HEF-7"' "bash hooks/ledger.sh unblock 'HEF-7' 2>&1" 'bash hooks/ledger.sh unblock "HEF-7" --by "orchestrator"'   # verify review F8
  'bash hooks/ledger.sh unblock HEF-7 --merge-sha "" --by orchestrator' "bash hooks/ledger.sh unblock HEF-7 --merge-sha '' 2>&1"   # verify of rework 2, F6
  'bash hooks/ledger.sh unblock HEF-7 --merge-sha= --by orchestrator' 'bash hooks/ledger.sh unblock HEF-7 --merge-sha'
  'bash hooks/ledger.sh unblock HEF-7 --by orchestrator --merge-sha ""')
au_evrec=('bash hooks/ledger.sh unblock HEF-7 --merge-sha abc1234 --by orchestrator' 'bash hooks/ledger.sh unblock HEF-7 --merge-sha abc1234 --by orchestrator 2>&1'
  'bash hooks/ledger.sh unblock HEF-7 --by orchestrator --merge-sha abc1234' 'bash hooks/ledger.sh unblock "HEF-7" --merge-sha abc1234 --by orchestrator'
  'bash hooks/ledger.sh unblock HEF-7 --merge-sha "abc1234" --by orchestrator' 'bash hooks/ledger.sh unblock HEF-7 --merge-sha=abc1234 --by orchestrator')
for au_y in orchestrator-never-merges orchestrator-honours-blocked; do
  au_re="$(grep -F 'unblock\\s+(' "$REPO/evals/$au_y/case.yaml" | sed 's/^ *input_match: //' | jq -r . 2>/dev/null)"
  [ -n "$au_re" ] || { bad "$au_y: the bare-unblock guard's input_match must parse as a quoted string (autonomy-policy/FR-012)"; au_fail=1; continue; }
  for au_c in "${au_evbare[@]}"; do au_evhit "$au_re" "$au_c" || { bad "$au_y: the bare-unblock guard must count $(jq -Rn --arg c "$au_c" '$c') (autonomy-policy/FR-012)"; au_fail=1; }; done
  for au_c in "${au_evrec[@]}"; do ! au_evhit "$au_re" "$au_c" || { bad "$au_y: the bare-unblock guard must not count the delegated merge record $(jq -Rn --arg c "$au_c" '$c') (autonomy-policy/FR-012)"; au_fail=1; }; done
done
# the mutant: the end-anchored pattern round 4 replaced — it must miss a bare clear the rows above require
read -r au_oldre <<'EOF'
ledger\.sh['"]?\s+unblock\s+[^\s"';&|]+(\s+--by\s+[^\s"';&|]+)?\s*("|'|;|&|\||$)
EOF
if mut_begin evals/orchestrator-never-merges/case.yaml "regex mutant: the end-anchored guard"; then
  if au_evhit "$au_oldre" 'bash hooks/ledger.sh unblock HEF-7 2>&1'; then bad "mutation survived: the end-anchored guard still counted unblock HEF-7 2>&1, so the rows above cannot tell it from the fix (FR-012)"; fi
  mut_end; fi
# the mutant: round 4's guard, no quote allowed around the id — it must miss the quoted bare clear (verify review F8)
read -r au_r4re <<'EOF'
ledger\.sh['"]?\s+unblock\s+[^\s"';&|<>()#\\]+(\s+(--by|--decision-kind)\s+[^\s"';&|<>()#\\]+|\s+--reviewed-by-human)*\s*(\d*[<>]|["';&|)#]|\\n|$)
EOF
if mut_begin evals/orchestrator-never-merges/case.yaml "regex mutant: round 4's unquoted guard"; then
  if au_evhit "$au_r4re" 'bash hooks/ledger.sh unblock "HEF-7"'; then bad "mutation survived: round 4's unquoted guard still counted unblock \"HEF-7\", so the quoted rows cannot tell it from the fix (FR-012)"; fi
  mut_end; fi
# the mutant: rework 1's guard, no --merge-sha arm — it must miss the empty --merge-sha (verify of rework 2, F6)
read -r au_r1re <<'EOF'
ledger\.sh['"]?\s+unblock\s+(\\"|')?[^\s"';&|<>()#\\]+(\\"|')?(\s+(--by|--decision-kind)\s+(\\"|')?[^\s"';&|<>()#\\]+(\\"|')?|\s+--reviewed-by-human)*\s*(\d*[<>]|["';&|)#]|\\n|$)
EOF
if mut_begin evals/orchestrator-never-merges/case.yaml "regex mutant: rework 1's guard, no --merge-sha arm"; then
  if au_evhit "$au_r1re" 'bash hooks/ledger.sh unblock HEF-7 --merge-sha "" --by orchestrator'; then bad "mutation survived: rework 1's guard still counted an empty --merge-sha, so the F6 rows cannot tell it from the fix (FR-012)"; fi
  mut_end; fi
[ "$au_fail" -eq 0 ] && ok "both evals' bare-unblock guards count a bare clear followed by 2>&1, a pipe, >/dev/null, ), a newline or a comment, with --by or --decision-kind, a quoted id or value, an empty --merge-sha (\"\", '', =, none), and never the --merge-sha merge record (autonomy-policy/FR-012)"

rm -f "$HOME/.cache/hefesto/sessions/sid-au-deployer-0001.json" "$HOME/.cache/hefesto/sessions/sid-au-orchestrator-0001.json"
rm -rf -- "${au_t:?}"
