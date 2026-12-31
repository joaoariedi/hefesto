# shellcheck shell=bash
# shellcheck disable=SC2154  # ROLE, ID, LEDGER, HERE, NAME, OUT, CHILDF, HB, WORKER_ENV, LANE_MODE, MODE are session-launch.sh's
# session-launch-tests.sh — tier 1 of the verify launch (single-lane-driver FR-014, FR-015; plan Sketch 6), sourced by
# session-launch.sh (which sits at its 500-code-line limit). Functions only; they read the launcher's ROLE, ID, LEDGER,
# HERE, NAME, OUT, CHILDF, HB and WORKER_ENV, its die, cfg and transcribe, and set CHILD, SO and RC.
#
# orchestrate.tests is opt-in and comes from the board config the launcher resolved (cfg), never from the worktree's
# copy: a branch never chooses what runs on the host. It runs the branch's code OUTSIDE the worker sandbox, as the
# person's user — HEFESTO_WORKER=1 makes the ledger refuse a suite that calls a person's or the launcher's subcommand
# carelessly, and that is all: a marker, not containment (spec D4, the quickstart's trust note).

TESTS_CMD=""; TESTS_MIN=30; TESTS_RAN=""   # TESTS_RAN: "tests" once the suite ran to its end, never the caller's

# Review round 2, B1 (spec D4: the command is the PERSON's): the board config is a file a sandboxed lane can write, and
# this launcher is the one command a lane runs outside its sandbox — so in lane mode (HEFESTO_TRUSTED_TOP set, from
# settings.local.json, which no sandboxed session can write) the command runs only when its sha256 is the one
# hefesto-setup.sh recorded there (HEFESTO_TESTS_SHA). Only a run executes the suite; a terminal or the suite needs no pin.
tests_pin_check() { # after the shape check, before the claim → 0, or die naming the cause and the fix
  local h
  [ "$LANE_MODE" = 1 ] && [ "$MODE" = run ] || return 0
  # review round 3 B2: a pin with no command is the key deleted from the board config — tier 1 silently gone
  if [ -z "$TESTS_CMD" ]; then
    [ -z "${HEFESTO_TESTS_SHA:-}" ] \
      || die "session-launch $ROLE $ID: orchestrate.tests was removed after hefesto-setup.sh recorded it (HEFESTO_TESTS_SHA $HEFESTO_TESTS_SHA) — a sandboxed session can write the board config; re-run hefesto-setup.sh to accept it"
    return 0
  fi
  h="$(printf '%s' "$TESTS_CMD" | { sha256sum 2>/dev/null || shasum -a 256 2>/dev/null; } | cut -c1-64)"
  # fail closed: with no hash tool the empty hash would equal an absent pin
  [ -n "$h" ] || die "session-launch $ROLE $ID: cannot check orchestrate.tests against its pin — no SHA-256 tool on PATH (coreutils' sha256 sum, or perl's shasum)"
  [ "$h" = "${HEFESTO_TESTS_SHA:-}" ] \
    || die "session-launch $ROLE $ID: orchestrate.tests is not the command hefesto-setup.sh recorded (HEFESTO_TESTS_SHA ${HEFESTO_TESTS_SHA:-absent}) — a sandboxed session can write the board config; re-run hefesto-setup.sh to accept it"
}

tests_config_check() { # FR-015, before the claim → TESTS_CMD (empty: no step) and TESTS_MIN, or die naming the value
  local t
  # not `// …`: false must be refused, not read as absent; a control character (a newline above all) is refused
  t="$(cfg '.orchestrate.tests | if . == null then "none" elif type == "string" and (test("^\\s*$") | not) and (explode | all(. >= 32)) then "ok" else "bad" end')"
  [ "$t" = none ] || [ "$t" = ok ] \
    || die "session-launch $ROLE $ID: orchestrate.tests must be a non-empty single-line string — the test command, e.g. \"tests/smoke.sh\" (absent: no tests step) — got $(cfg '.orchestrate.tests | tojson' 2>/dev/null)"
  TESTS_CMD=""; [ "$t" = none ] || TESTS_CMD="$(cfg '.orchestrate.tests')"
  tests_pin_check
  TESTS_MIN="$(cfg '.orchestrate.tests_timeout_min | if . == null then "30" elif type == "number" then tostring else tojson end')"
  [[ "$TESTS_MIN" =~ ^[0-9]{1,3}$ ]] && [ "$TESTS_MIN" -ge 1 ] && [ "$TESTS_MIN" -le 240 ] \
    || die "session-launch $ROLE $ID: orchestrate.tests_timeout_min must be a whole number of minutes from 1 to 240 (default 30) — got '$TESTS_MIN'"
}

tests_fail_outcome() { # $1 the suite's exit code, $2 its output → the verify outcome (SO) of a tests FAIL: gate tests,
  # the last 40 lines as evidence, at most 500 characters (the verify schema's evidence cap; the rework brief delimits it)
  local why="exit $1"; [ "$1" != 124 ] || why="timed out after $TESTS_MIN min (exit 124)"
  jq -Rsc --arg w "$why" '{summary: ("orchestrate.tests failed (" + $w + ") — no verifier session ran; the suite'"'"'s last lines are in the tests gate"),
    verdicts: [{gate: "tests", verdict: "FAIL", evidence: ($w + "\n" + .[-440:])}]}' < <(tail -n 40 "$2" 2>/dev/null)
}

tests_run_step() { # FR-014, from the verifier's cwd under the run block's trap and heartbeat → 0: no command, or PASS
  # (the verifier starts); 1: FAIL or timeout, already recorded and transcribed (the launcher exits 0)
  local trc
  [ -n "$TESTS_CMD" ] || return 0
  # the worker's environment (the allowlist of session-launch-env.sh, no git neutralisers, its own caches, the marker);
  # -k 30: a suite that ignores the timeout's TERM is KILLed 30 s later, so it cannot hold a fresh lease forever
  worker_env_exec env "${WORKER_ENV[@]}" HEFESTO_WORKER=1 "$HERE/run-bounded.sh" -k 30 "$((TESTS_MIN * 60))" bash -c "$TESTS_CMD" > "$OUT.tests" 2>&1 &
  CHILD=$!; echo "$CHILD" > "$CHILDF"; wait "$CHILD"; trc=$?; CHILD=""
  # HEF-71 FR-009: 124 is the time limit, 125 to 127 a command that could not start, 128 and up one that a signal killed
  # shellcheck disable=SC2034  # read by run_checks (launch-item.sh)
  [ "$trc" -ge 124 ] || TESTS_RAN=tests
  if [ "$trc" -eq 0 ]; then
    "$LEDGER" verdict "$ID" --gate tests --verdict PASS --by "$NAME" --evidence "orchestrate.tests exited 0" >/dev/null || exit 1
    return 0
  fi
  trap - TERM INT HUP; kill "$HB" 2>/dev/null   # as after the worker: heartbeat and trap gone before `run` drops the lease
  # the outcome goes through a file, for the run's summary (HEF-91). One that cannot be written is passed over until the run
  # is recorded, which frees the claim; only then is it missed, below. It is parsed there: a file cut short holds no FAIL
  # verdict, and an outcome without one would move the entry on to pr
  { tests_fail_outcome "$trc" "$OUT.tests" > "$OUT.sum"; } 2>/dev/null || true
  record_run "$OUT.sum" --exit "$trc" --usd 0 --pid "$$" >/dev/null || exit 1
  # shellcheck disable=SC2034  # RC is read by the launcher's transcribe
  SO="$(jq -ce 'select(.verdicts[0].verdict == "FAIL")' "$OUT.sum" 2>/dev/null)" && RC="$trc" || die "session-launch verify $ID: cannot read the tests output $OUT.tests"
  TESTS_ONLY=1 transcribe   # an ordinary verify FAIL: rework_route, or the cap's block — no kind gate, no review synthesis
  return 1
}
