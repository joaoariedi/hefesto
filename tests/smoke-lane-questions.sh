# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs are single-quoted on purpose
#
# Lane questions smoke checks, part 21 (#184): a lane's blocked finish on a human:* kind leaves its question in the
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
lq_l() { local t="$1"; shift; (cd "$t" && lq_env bash "$REPO/hooks/ledger.sh" "$@" 2>&1); }
lq_sl() { local t="$1"; shift; (cd "$t" && unset XDG_CACHE_HOME && lq_env bash "$REPO/hooks/session-launch.sh" "$@" 2>&1); }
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
lq_case_implement() { # #184 acceptance: after any lane's blocked finish, ledger.sh questions <id> prints the question, exit 0
  local t f o rc qp
  t="$(lq_board)"; f="$lq_t/oc-implement.json"
  printf '%s\n' '{"summary":"the fix route needs a decision. Question for the person: keep the stray star directory or drop it?","route":"fix","outcome":"blocked","blocked_on":"human:clarify"}' > "$f"
  o="$(lq_sl "$t" implement HEF-1 --prepare --lane repo-builder)" || { bad "#184 implement --prepare must pass — got: $(head -c 400 <<<"$o")"; x_fail=1; return 0; }
  rc=0; o="$(lq_sl "$t" implement HEF-1 --finish --lane repo-builder --outcome-file "$f")" || rc=$?
  [ "$rc" = 0 ] || { bad "#184 implement --finish with blocked human:clarify must pass (rc=$rc): $(head -c 400 <<<"$o")"; x_fail=1; }
  qp="$(lq_l "$t" show HEF-1 | jq -r '.blocked_on.question_path // empty')"
  { lq_l "$t" show HEF-1 | jq -e '.blocked_on.kind == "human:clarify"' >/dev/null && [ -n "$qp" ] && [ -f "$qp" ] && grep -qF 'keep the stray star directory or drop it?' "$qp"; } \
    || { bad "#184 a blocked implement finish on human:clarify must write the summary to <ledger>/<id>.question-<n>.md and set question_path — got: $(lq_l "$t" show HEF-1 | jq -c '.blocked_on')"; x_fail=1; }
  rc=0; o="$(lq_l "$t" questions HEF-1)" || rc=$?
  { [ "$rc" = 0 ] && grep -qF 'keep the stray star directory or drop it?' <<<"$o"; } \
    || { bad "#184 ledger.sh questions after a blocked implement finish must print the lane's question, exit 0 (rc=$rc): $(head -c 400 <<<"$o")"; x_fail=1; }
  return 0
}
lq_case_implement
[ "$x_fail" -eq 0 ] && ok "lane questions: a blocked implement finish on human:clarify writes <id>.question-<n>.md, sets question_path, and ledger.sh questions prints it, exit 0 (#184)"
rm -rf -- "${lq_t:?}"
