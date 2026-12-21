# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs are single-quoted on purpose
#
# Lane questions smoke checks, part 22 (#184): a lane's blocked finish on a human:* kind leaves its question in the
# ledger — `<ledger>/<id>.question-<n>.md`, pointed to by blocked_on.question_path — for every role, so
# `ledger.sh questions <id>` prints it (exit 0) and the orchestrator never reads another session's scratchpad.
#
# SOURCED by tests/smoke.sh, never run on its own. Self-contained: a tasks-repo board in interactive lane mode, the
# launcher's lane --prepare/--finish path driven with fixture outcomes (no model — constitution 3: assertions sit on
# the ledger JSON and the output of ledger.sh questions).

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] || ! declare -F ok bad head_ >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-lane-questions.sh: source it from tests/smoke.sh (needs REPO, SMOKE_HOME as HOME, ok, bad, head_)"
  else echo "tests/smoke-lane-questions.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

lq_t="$(cd "$(mktemp -d)" && pwd -P)"
lq_git() { git -c user.email=t@t -c user.name=t "$@"; }
lq_env() { env -u CLAUDE_CODE_SESSION_ID -u HEFESTO_TRUSTED_TOP -u HEFESTO_TRUSTED_BOARD -u HEFESTO_LANE_MAP -u HEFESTO_WORKER -u HEFESTO_LANES "$@"; }
lq_l() { local t="$1"; shift; (cd "$t" && lq_env bash "${LQ_HOOKS:-$REPO/hooks}/ledger.sh" "$@" 2>&1); }
lq_sl() { local t="$1"; shift; (cd "$t" && unset XDG_CACHE_HOME && lq_env bash "${LQ_HOOKS:-$REPO/hooks}/session-launch.sh" "$@" 2>&1); }
lq_hmut() { # label file sed-expr test-fn — a mutant of hooks/<file>, run from a folder of links to every hook, must turn test-fn red
  local md h red; md="$(mktemp -d "$lq_t/mut.XXXXXX")"; for h in "$REPO"/hooks/*.sh; do ln -s "$h" "$md/$(basename "$h")"; done
  rm "$md/$2"; sed "$3" "$REPO/hooks/$2" > "$md/$2"
  if cmp -s "$REPO/hooks/$2" "$md/$2"; then bad "mutant did not apply to $2: $1"; rm -rf "$md"; return; fi
  # the block closed inside the subshell (MUT_OPEN/TIERS_D empty): test-fn's own bad calls are its red, never this
  # block's verdict (suite-tiers D13)
  red="$(mut_close_here; x_fail=0; LQ_HOOKS="$md" "$4" >/dev/null 2>&1; echo "$x_fail")"; rm -rf "$md"
  [ "$red" = 1 ] || bad "mutant survived: $1"
}
mut_helper lq_hmut
lq_finish() { # board id outcome-json → $lq_rc and $lq_o of the builder lane's implement --finish after its --prepare
  local f="$lq_t/oc-$2-$RANDOM.json"; printf '%s\n' "$3" > "$f"
  lq_o="$(lq_sl "$1" implement "$2" --prepare --lane repo-builder)" || { lq_rc=99; return 0; }
  lq_rc=0; lq_o="$(lq_sl "$1" implement "$2" --finish --lane repo-builder --outcome-file "$f")" || lq_rc=$?
}
lq_board() { # → a fresh tasks-repo board in interactive lane mode, HEF-1..HEF-3 in its ledger; prints its path
  local t i c; t="$(cd "$(mktemp -d "$lq_t/board.XXXXXX")" && pwd -P)"
  ( cd "$t" && git init -q -b main . && mkdir -p tasks .claude && printf '.claude/\n' >> .git/info/exclude \
    && { printf '# TODO\n'; for i in 1 2 3; do printf '\n## HEF-%s — item %s\nbody %s\n' "$i" "$i" "$i"; done; } > tasks/TODO.md \
    && for c in DOING DONE BACKLOG; do printf '# %s\n' "$c" > "tasks/$c.md"; done \
    && lq_git add tasks && lq_git commit -q -m board \
    && printf '{"source":"tasks-repo","root":"tasks","orchestrate":{"lane_mode":"interactive"}}\n' > .claude/project-status.json ) >/dev/null 2>&1
  for i in 1 2 3; do lq_l "$t" init "HEF-$i" --kind tasks-repo --ref "tasks/TODO.md#HEF-$i" >/dev/null; done
  printf '%s\n' "$t"
}

head_ "Lane questions: a blocked implement finish on human:clarify leaves its question in the ledger, read by ledger.sh questions (#184)"
x_fail=0
# one case per kind, so each mutant re-runs only the launcher finish that catches it (the suite's time budget)
lq_case_clarify() { # #184 acceptance: after any lane's blocked finish, ledger.sh questions <id> prints the question, exit 0
  local t o rc qp
  t="$(lq_board)"
  lq_finish "$t" HEF-1 '{"summary":"the fix route needs a decision. Question for the person: keep the stray star directory or drop it?","route":"fix","outcome":"blocked","blocked_on":"human:clarify"}'
  [ "$lq_rc" = 0 ] || { bad "#184 implement --prepare/--finish with blocked human:clarify must pass (rc=$lq_rc): $(head -c 400 <<<"$lq_o")"; x_fail=1; }
  qp="$(lq_l "$t" show HEF-1 | jq -r '.blocked_on.question_path // empty')"
  { lq_l "$t" show HEF-1 | jq -e '.blocked_on.kind == "human:clarify"' >/dev/null && [ -n "$qp" ] && [ -f "$qp" ] && grep -qF 'keep the stray star directory or drop it?' "$qp"; } \
    || { bad "#184 a blocked implement finish on human:clarify must write the summary to <ledger>/<id>.question-<n>.md and set question_path — got: $(lq_l "$t" show HEF-1 | jq -c '.blocked_on')"; x_fail=1; }
  rc=0; o="$(lq_l "$t" questions HEF-1)" || rc=$?
  { [ "$rc" = 0 ] && grep -qF 'keep the stray star directory or drop it?' <<<"$o"; } \
    || { bad "#184 ledger.sh questions after a blocked implement finish must print the lane's question, exit 0 (rc=$rc): $(head -c 400 <<<"$o")"; x_fail=1; }
  return 0
}
lq_case_intake() { # every human:* kind, not only human:clarify: blocked with no kind is human:intake, its summary the reason a person reads
  local t o rc qp
  t="$(lq_board)"
  lq_finish "$t" HEF-2 '{"summary":"the item contradicts the spec: which one wins?","route":"light","outcome":"blocked","blocked_on":null}'
  qp="$(lq_l "$t" show HEF-2 | jq -r '.blocked_on.question_path // empty')"
  { [ "$lq_rc" = 0 ] && lq_l "$t" show HEF-2 | jq -e '.blocked_on.kind == "human:intake"' >/dev/null && [ -n "$qp" ] && grep -qF 'which one wins?' "$qp" 2>/dev/null; } \
    || { bad "#184 a blocked implement finish on human:intake must keep its summary as the question file too (rc=$lq_rc): $(lq_l "$t" show HEF-2 | jq -c '.blocked_on')"; x_fail=1; }
  rc=0; o="$(lq_l "$t" questions HEF-2)" || rc=$?
  { [ "$rc" = 0 ] && grep -qF 'which one wins?' <<<"$o"; } \
    || { bad "#184 ledger.sh questions on a human:intake block with a question file must print it, exit 0 (rc=$rc): $(head -c 400 <<<"$o")"; x_fail=1; }
  return 0
}
lq_case_ci() { # a block that is not a person's (ci) carries no question file
  local t
  t="$(lq_board)"
  lq_finish "$t" HEF-3 '{"summary":"checks are red","route":"fix","outcome":"blocked","blocked_on":"ci"}'
  lq_l "$t" show HEF-3 | jq -e '.blocked_on.kind == "ci" and .blocked_on.question_path == null' >/dev/null \
    || { bad "#184 a blocked implement finish on ci writes no question file (rc=$lq_rc): $(lq_l "$t" show HEF-3 | jq -c '.blocked_on')"; x_fail=1; }
  return 0
}
lq_case_clarify; lq_case_intake; lq_case_ci
# one line per registration, so the call site mut_run records is the line --list reads (D9a)
mut_run hooks/session-launch-forward.sh "the question file only on a merge-forward or rework run again (#184)" lq_hmut "the question file only on a merge-forward or rework run again (#184)" session-launch-forward.sh 's/^  case "\$1" in human:\*) ;; \*) return 0 ;; esac$/  [ -n "${FWR:-}${RWR:-}" ] \&\& [ "$1" = human:clarify ] || return 0/' lq_case_clarify
mut_run hooks/session-launch-forward.sh "the question file on every kind, ci too (#184)" lq_hmut "the question file on every kind, ci too (#184)" session-launch-forward.sh 's/^  case "\$1" in human:\*) ;; \*) return 0 ;; esac$/  :/' lq_case_ci
[ "$x_fail" -eq 0 ] && ok "lane questions: a blocked implement finish on human:clarify or human:intake writes <id>.question-<n>.md, sets question_path, and ledger.sh questions prints it, exit 0; a ci block writes none (#184)"
rm -rf -- "${lq_t:?}"
