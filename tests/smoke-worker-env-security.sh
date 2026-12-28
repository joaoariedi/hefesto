# shellcheck shell=bash
# shellcheck disable=SC2016  # sed scripts and jq programs are single-quoted on purpose
#
# worker-env-allowlist (HEF-69) smoke checks, part 28s — which variables of the launcher's shell a worker, and the suite
# before a verifier, start with. The checks read what a started process received (a fake claude and a fake suite that
# record their environment), never what the launcher says it did (constitution 3). Every launch starts from `env -i` and
# a known list, so the result does not depend on the shell that runs the suite.
#
# SOURCED by tests/smoke.sh, never run on its own. tests/smoke.sh keeps launches attached and the memory ample.

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] || ! declare -F ok bad head_ sld >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-worker-env-security.sh: source it from tests/smoke.sh (needs REPO, SMOKE_HOME as HOME, ok, bad, head_, sld)"
  else echo "tests/smoke-worker-env-security.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

head_ "worker-env-allowlist: a worker and the suite start with the allowlisted variables only (HEF-69 FR-001..FR-011)"
# --- the fixture: a tasks-repo board with HEF-1, its worktree, FakeClaude and the suite command -----------------------
we_t="$(cd "$(mktemp -d)" && pwd -P)"; we_w="$we_t/w"; we_wt="$we_w/.claude/worktrees/HEF-1"
WE_CANARY="canary-7f3a-never-print"
mkdir -p "$we_t/bin" "$we_t/cfg" "$we_t/envbin" "$we_t/badawk" "$we_t/badsort" "$we_w/tasks" "$we_w/.claude"
# envrec <prefix>: the names this process got (a line break in one shown as <NL>), and the values of two of them
cat > "$we_t/bin/envrec" <<EOF
#!/bin/bash
awk 'BEGIN { for (k in ENVIRON) { gsub(/\\n/, "<NL>", k); print k } }' > "$we_t/\$1.names"
printf '%s' "\${GH_TOKEN-}" > "$we_t/\$1.GH_TOKEN"; printf '%s' "\${JAVA_HOME-}" > "$we_t/\$1.JAVA_HOME"
EOF
printf '#!/bin/bash\necho call >> "%s"\nenvrec worker\ncat "%s"\n' "$we_t/calls" "$we_t/result.json" > "$we_t/bin/claude"   # FakeClaude
printf '#!/bin/bash\nexit 1\n' > "$we_t/bin/gh"                                                       # FakeGh: no login
printf '#!/bin/bash\nprintf "%%s\\n" "$@" >> "%s"\nexec "%s" "$@"\n' "$we_t/env.args" "$(command -v env)" > "$we_t/envbin/env"   # FakeEnv: its command line
printf '#!/bin/bash\necho HOME\nexit 1\n' > "$we_t/badawk/awk"                                        # an awk that fails half way
printf '#!/bin/bash\ncat\nexit 1\n' > "$we_t/badsort/sort"
chmod +x "$we_t"/bin/* "$we_t"/envbin/* "$we_t"/badawk/* "$we_t"/badsort/*
# one result that fits every role: a question (plan, implement), four PASSes (verify), pending (deploy)
WE_RESULT='{"session_id":"we","total_cost_usd":0,"structured_output":{"summary":"a question","route":"fix","outcome":"blocked","blocked_on":"human:clarify","verdicts":[{"gate":"verify","verdict":"PASS"},{"gate":"review","verdict":"PASS"},{"gate":"quality","verdict":"PASS"},{"gate":"scan","verdict":"PASS"}],"verdict":"pending","fixes":0,"questions":0}}'
printf '%s\n' "$WE_RESULT" > "$we_t/result.json"
printf '# TODO\n\n## HEF-1 — one\nbody\n' > "$we_w/tasks/TODO.md"
for we_c in DOING DONE BACKLOG; do printf '# %s\n' "$we_c" > "$we_w/tasks/$we_c.md"; done
we_cfg() { printf '{"source":"tasks-repo","root":"tasks","orchestrate":%s}\n' "$1" > "$we_w/.claude/project-status.json"; }   # <orchestrate JSON>
we_cfg '{}'
( git init -q -b main "$we_w" && git -C "$we_w" -c user.email=t@t -c user.name=t commit -q --allow-empty -m init \
  && printf '.claude/\ntasks/\n' >> "$we_w/.git/info/exclude" && git -C "$we_w" worktree add -q -b worktree-HEF-1 "$we_wt" main \
  && cd "$we_w" && bash "$REPO/hooks/ledger.sh" init HEF-1 --kind tasks-repo --ref t ) >/dev/null 2>&1 || bad "worker-env fixture: the repository could not be made"
mkdir -p "$we_wt/.claude"; we_ld="$(sld "$we_w")"; cp "$we_ld/HEF-1.json" "$we_t/entry.json" || bad "worker-env fixture: no ledger entry"

we_bad() { bad "$1"; x_fail=1; }
we_entry() { # <role> [jq filter] → HEF-1 as that role's launch expects it, its worktree recorded
  local p="queued"; case "$1" in verify) p="verify" ;; deploy) p="pr" ;; esac
  jq --arg p "$p" --arg wt "$we_wt" '.phase = $p | .owner = null | .blocked_on = null | .runs = [] | .attempts = 0 | .route = "fix" | .worktree = $wt
    | .branch = "worktree-HEF-1" | if $p == "verify" or $p == "pr" then .pr = {url: "https://github.com/acme/app/pull/9", number: 9} | .prs = [.pr] else . end' \
    "$we_t/entry.json" | jq "${2:-.}" > "$we_ld/HEF-1.json"
}
WE_ENV=()   # the case's own variables, NAME=value
we_clean() { # <command…> in the known environment: what a launch needs, then WE_ENV. HEFESTO_RUN_DETACH and _PROC_*: smoke.sh's seams
  env -i HOME="$HOME" PATH="${WE_PATH:-}$we_t/bin:$PATH" TMPDIR="$TMPDIR" XDG_CACHE_HOME="$XDG_CACHE_HOME" CLAUDE_CONFIG_DIR="$we_t/cfg" HEFESTO_GH_BIN="$we_t/bin/gh" \
    HEFESTO_RUN_DETACH=0 HEFESTO_PROC_MEMINFO="$HEFESTO_PROC_MEMINFO" HEFESTO_PROC_PRESSURE="$HEFESTO_PROC_PRESSURE" ${WE_ENV[@]+"${WE_ENV[@]}"} "$@"
}
we_run() { # <role> [--dry-run] → WE_RC, $we_t/out, $we_t/err; the entry as it stands. The records of the fakes start empty
  rm -f "$we_t"/worker.* "$we_t"/suite.* "$we_t/calls" "$we_t/env.args"; WE_RC=0
  cksum < "$we_ld/HEF-1.json" > "$we_t/snap.ck"; ls -a "$we_ld" > "$we_t/snap.ls"
  (cd "$we_w" && we_clean bash "${WE_MD:-$REPO/hooks}/session-launch.sh" "$1" HEF-1 "${@:2}") > "$we_t/out" 2> "$we_t/err" || WE_RC=$?
}
we_launch() { we_entry "$1"; we_cfg "$2"; we_run "$1" "${@:3}"; }   # <role> <orchestrate JSON> [--dry-run]
we_has() { grep -qxF -- "$2" "$we_t/$1.names" 2>/dev/null; }        # <worker|suite|control> <name>
we_err() { head -c 500 "$we_t/err"; }
we_untouched() { [ "$(cksum < "$we_ld/HEF-1.json")" = "$(cat "$we_t/snap.ck")" ] && [ "$(ls -a "$we_ld")" = "$(cat "$we_t/snap.ls")" ] && [ ! -e "$we_t/calls" ]; }
we_no_canary() { # <label> → the canary is in no output, run file or ledger file
  local f; f="$(grep -rlF -- "$WE_CANARY" "$we_t/out" "$we_t/err" "$we_ld" "$XDG_CACHE_HOME/hefesto/runs" 2>/dev/null)"
  [ -z "$f" ] || we_bad "$1: a value was written to $f (worker-env-allowlist/FR-003)"
}

# --- the cases, one function each so a mutant can re-run its own ------------------------------------------------------
WE_NEVER="HEFESTO_LAUNCHER HEFESTO_RUN_DETACHED HEFESTO_VERIFIED_IN HEFESTO_LEDGER_DIR CLAUDE_CODE_SESSION_ID CLAUDE_CODE_MESSAGING_TOKEN CLAUDE_CODE_MESSAGING_SOCKET CLAUDE_CODE_CHILD_SESSION CLAUDE_CODE_CHILD_NOTES_DIR CLAUDE_CODE_SESSION_ATTENDED CLAUDE_SKIP_VERIFY_GATE CLAUDE_ALLOW_DESTRUCTIVE"
WE_OUT="ACME_DEPLOY_TOKEN GH_TOKEN GITHUB_TOKEN SSH_AUTH_SOCK AWS_SECRET_ACCESS_KEY CLAUDE_SKIP_VERIFY_GATE CLAUDE_ALLOW_DESTRUCTIVE HEFESTO_TESTS_SHA MCP_CLIENT_SECRET foo.bar"
WE_IN="HOME PATH TMPDIR CLAUDE_CONFIG_DIR HEFESTO_GH_BIN LANG LC_TIME TERM https_proxy NO_PROXY ANTHROPIC_MODEL CLAUDE_CODE_MAX_OUTPUT_TOKENS DISABLE_TELEMETRY GIT_CONFIG_COUNT GIT_CONFIG_KEY_0 GIT_CONFIG_VALUE_0"
we_canaries() { # → WE_ENV: every withheld name with the canary as its value, and the allowlisted names of WE_IN
  local n; WE_ENV=(LANG=C LC_TIME=C TERM=dumb https_proxy=http://127.0.0.1:9 NO_PROXY=x ANTHROPIC_MODEL=x CLAUDE_CODE_MAX_OUTPUT_TOKENS=1 DISABLE_TELEMETRY=1
    GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=we.key GIT_CONFIG_VALUE_0=v "BASH_FUNC_we_x%%=() { echo $WE_CANARY; }")
  # HEFESTO_LEDGER_DIR moves the ledger outside lane mode, so it holds the real folder; the others the canary
  for n in $WE_NEVER $WE_OUT; do case "$n" in HEFESTO_LEDGER_DIR) WE_ENV+=("$n=$we_ld") ;; *) WE_ENV+=("$n=$WE_CANARY") ;; esac; done
}
we_only_allowed() { # <worker|suite> <label>: every withheld name absent, every allowlisted one present
  local n
  [ -s "$we_t/$1.names" ] || { we_bad "$2: the $1 never started — rc $WE_RC: $(we_err)"; return; }
  for n in $WE_NEVER $WE_OUT 'BASH_FUNC_we_x%%'; do ! we_has "$1" "$n" || we_bad "$2: $n reached the $1 (worker-env-allowlist/FR-001 worker-env-allowlist/FR-002)"; done
  for n in $WE_IN; do we_has "$1" "$n" || we_bad "$2: the allowlisted $n is missing in the $1 (worker-env-allowlist/FR-001 worker-env-allowlist/FR-002)"; done
}
we_control() { # beside every absence: the same variables do arrive through a bash that does not remove them
  local n; we_canaries; we_clean bash -c 'envrec control'
  for n in $WE_NEVER $WE_OUT $WE_IN 'BASH_FUNC_we_x%%'; do we_has control "$n" || we_bad "control: $n does not reach a plain child, so its absence proves nothing (worker-env-allowlist/FR-001)"; done
}
we_roles() { # SC-001 SC-005 worker-env-allowlist/FR-001 worker-env-allowlist/FR-003: the four roles, launched for real
  local r; we_canaries
  for r in plan implement verify deploy; do we_launch "$r" '{}'; we_only_allowed worker "$r"; we_no_canary "$r"; done
  we_has worker HEFESTO_WORKER || we_bad "the launcher's own HEFESTO_WORKER is set for a worker as before (worker-env-allowlist/FR-001)"
}
we_suite() { # SC-001 worker-env-allowlist/FR-002: orchestrate.tests, before the verifier
  we_canaries; we_launch verify '{"tests": "envrec suite"}'; we_only_allowed suite suite; we_only_allowed worker "the verifier after the suite"; we_no_canary suite
}
we_argv() { # SC-005 worker-env-allowlist/FR-003: no value on the command line of the env that removes the names
  local WE_PATH="$we_t/envbin:"; WE_ENV=("ANTHROPIC_API_KEY=$WE_CANARY" "GH_TOKEN=$WE_CANARY"); we_launch implement '{"worker_env": ["GH_TOKEN"]}'
  { [ -s "$we_t/env.args" ] && we_has worker ANTHROPIC_API_KEY; } || we_bad "argv: the worker must start through env, with the key — rc $WE_RC: $(we_err)"
  ! grep -qF -- "$WE_CANARY" "$we_t/env.args" || we_bad "argv: a passed value stands on a command line (worker-env-allowlist/FR-003)"
}
we_listing() { # SC-004 worker-env-allowlist/FR-003: a name with a line break refuses, a run and a dry run; so does a failing awk or sort
  local d; WE_ENV=($'A\nB=x'); we_clean bash -c 'envrec control'; we_has control 'A<NL>B' || we_bad "control: a name with a line break does not reach a child (worker-env-allowlist/FR-003)"
  for d in "" --dry-run; do
    we_launch implement '{}' ${d:+"$d"}
    { [ "$WE_RC" = 1 ] && grep -qF "cannot list this shell's environment" "$we_t/err" && we_untouched; } || we_bad "a name with a line break${d:+, $d}: refused with exit 1 before the claim, nothing written, no session — rc $WE_RC: $(we_err)"
  done
  for d in awk sort; do
    we_broken "$d"; { [ "$WE_RC" = 1 ] && ! grep -qF ACCEPTED "$we_t/out" && grep -qF 'nothing was launched' "$we_t/err"; } || we_bad "a failing $d must refuse, never pass for a short list — rc $WE_RC: $(we_err) (worker-env-allowlist/FR-003)"
  done
}
we_broken() { # <awk|sort>: worker_env_plan alone, as session-launch.sh sources it, with that tool failing after some output
  WE_RC=0; WE_ENV=(); WE_PATH="$we_t/bad$1:" we_clean bash -c 'set -uo pipefail; die() { echo "$*" >&2; exit 1; }; . "$1/session-launch-env.sh"
    ROLE=implement ID=HEF-1 CFGDIR=/nonexistent; worker_env_plan; echo ACCEPTED' _ "${WE_MD:-$REPO/hooks}" > "$we_t/out" 2> "$we_t/err" || WE_RC=$?
}
we_no_file() { # worker-env-allowlist/FR-003: where bash can write no temporary file, the plan withholds all the same
  # 1500 long names: a short here-string goes through a pipe on bash 5.1+, a long one always needs a file
  local i out; WE_ENV=("ACME_DEPLOY_TOKEN=x"); for ((i = 0; i < 1500; i++)); do WE_ENV+=("ACME_$(printf '%060d' "$i")=x"); done
  out="$(WE_PATH="" we_clean bash -c 'set -uo pipefail; die() { echo "$*"; exit 1; }; . "$1/session-launch-env.sh"
    ROLE=implement ID=HEF-1 CFGDIR=/nonexistent; trap "" XFSZ; ulimit -S -f 0
    # by cat, not by echo: on macOS the text of an echo that could not be written came out on stdout later (CI, 2026-12-28)
    printf x | cat 2>/dev/null > "$2" && echo "control: a file can be written"
    worker_env_plan; case " ${WENV_DROP[*]-} " in *" ACME_DEPLOY_TOKEN "*) echo WITHHELD ;; *) echo PASSED ;; esac' _ "${WE_MD:-$REPO/hooks}" "$we_t/nofile" 2>/dev/null)"
  [ "$out" = WITHHELD ] || we_bad "no temporary file can be written: every name off the list must still be withheld — got '$out' (worker-env-allowlist/FR-003)"
}
we_refused() { # <label> <worker_env JSON> <the words of the refusal>: a run and a dry run, exit 1, nothing written, no canary
  local d; for d in "" --dry-run; do
    we_launch implement "{\"worker_env\": $2}" ${d:+"$d"}
    { [ "$WE_RC" = 1 ] && grep -qF -- "$3" "$we_t/err" && we_untouched; } || we_bad "worker_env $1${d:+, $d}: exit 1 saying '$3' before the claim, entry and folder byte-identical, no session (worker-env-allowlist/FR-004) — rc $WE_RC: $(we_err)"
    we_no_canary "worker_env $1${d:+, $d}"
  done
}
we_shapes() { # SC-004 SC-005 worker-env-allowlist/FR-004
  local s='must be a list of variable names, e.g. ["GH_TOKEN", "JAVA_HOME"]' v; WE_ENV=()
  we_refused "a string" '"GH_TOKEN"' "$s"; we_refused "a string's type" '"GH_TOKEN"' 'got a string'
  we_refused "a number" 42 'got a number'; we_refused false false 'got a boolean'; we_refused "an object" '{}' 'got an object'
  for v in '"A B"' '"A*"' '"A=1"' '"A\nB"' '"A\n"' '""' 1 '"1A"'; do we_refused "a second entry $v" "[\"JAVA_HOME\", $v]" 'got a bad entry at position 2'; done
  we_refused "a pasted value" "[\"GH_TOKEN=$WE_CANARY\"]" 'got a bad entry at position 1'
  we_refused "a pasted object" "{\"GH_TOKEN\": \"$WE_CANARY\"}" 'got an object'
}
we_reserved() { # SC-004 worker-env-allowlist/FR-004: hefesto's own markers and the calling session's names
  local n; WE_ENV=(); for n in HEFESTO_WORKER $WE_NEVER; do we_refused "naming $n" "[\"JAVA_HOME\", \"$n\"]" "orchestrate.worker_env names $n,"; done
}
WE_VALUE=$'two  spaces\nand a line'
we_passed() { # SC-002 worker-env-allowlist/FR-001 worker-env-allowlist/FR-002: a listed name, its value unchanged, in the worker and the suite
  local p; WE_ENV=("GH_TOKEN=$WE_VALUE" JAVA_HOME=/j); we_launch verify '{"tests": "envrec suite", "worker_env": ["GH_TOKEN", "JAVA_HOME"]}'
  for p in worker suite; do
    { [ "$(cat "$we_t/$p.GH_TOKEN" 2>/dev/null)" = "$WE_VALUE" ] && [ "$(cat "$we_t/$p.JAVA_HOME" 2>/dev/null)" = /j ]; } || we_bad "a name in worker_env arrives in the $p with its value unchanged — rc $WE_RC: $(we_err)"
  done
}
we_foreign() { # SC-002 worker-env-allowlist/FR-004: a list that only the worktree's copy of the config holds is never read
  WE_ENV=(GH_TOKEN=x); printf '{"orchestrate":{"worker_env":["GH_TOKEN"]}}\n' > "$we_wt/.claude/project-status.json"
  we_launch implement '{}'; rm -f "$we_wt/.claude/project-status.json"
  { [ -s "$we_t/worker.names" ] && ! we_has worker GH_TOKEN; } || we_bad "a worker_env in the worktree's own config must pass nothing (worker-env-allowlist/FR-004) — rc $WE_RC: $(we_err)"
}
we_aws_case() { # <on|off> <label> [NAME=value]
  WE_ENV=(AWS_PROFILE=p AWS_SECRET_ACCESS_KEY=k ${3:+"$3"}); we_launch implement '{}'; [ -s "$we_t/worker.names" ] || we_bad "$2: no worker — rc $WE_RC: $(we_err)"
  local n; for n in AWS_PROFILE AWS_SECRET_ACCESS_KEY; do
    if [ "$1" = on ]; then we_has worker "$n" || we_bad "$2: $n must pass (worker-env-allowlist/FR-005)"
    else ! we_has worker "$n" || we_bad "$2: $n must be withheld (worker-env-allowlist/FR-005)"; fi
  done
}
we_aws() { # SC-003 worker-env-allowlist/FR-005
  local s v; rm -f "$we_t/cfg/settings.json"; we_aws_case off "no switch"
  for v in "" 0 false; do we_aws_case off "the switch '$v'" "CLAUDE_CODE_USE_BEDROCK=$v"; done
  for s in BEDROCK MANTLE ANTHROPIC_AWS; do we_aws_case on "CLAUDE_CODE_USE_$s" "CLAUDE_CODE_USE_$s=1"; done
  printf '{"env":{"CLAUDE_CODE_USE_BEDROCK":"1"}}\n' > "$we_t/cfg/settings.json"; we_aws_case on "the switch in settings.json"
  printf '{"env":{"CLAUDE_CODE_USE_BEDROCK":"0"}}\n' > "$we_t/cfg/settings.json"; we_aws_case off "a 0 in settings.json"
  rm -f "$we_t/cfg/settings.json"
}
we_logins() { # SC-003 worker-env-allowlist/FR-001: the stored login (HOME, CLAUDE_CONFIG_DIR), the key and token variables
  local n; WE_ENV=(ANTHROPIC_API_KEY=a ANTHROPIC_AUTH_TOKEN=a CLAUDE_CODE_OAUTH_TOKEN=a CLAUDE_CODE_USE_BEDROCK=1); we_launch implement '{}'
  for n in HOME CLAUDE_CONFIG_DIR ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN CLAUDE_CODE_OAUTH_TOKEN CLAUDE_CODE_USE_BEDROCK; do we_has worker "$n" || we_bad "a login needs $n (worker-env-allowlist/FR-001) — rc $WE_RC: $(we_err)"; done
}
WE_LINE="session-launch implement HEF-1: orchestrate.worker_env passes"
we_named() { # worker-env-allowlist/FR-006: the line on a run and a dry run; TIER is the launcher's own unexported variable; none without worker_env
  local d; for d in "" --dry-run; do
    WE_ENV=("GH_TOKEN=$WE_CANARY" JAVA_HOME=/j); we_launch implement '{"worker_env": ["GH_TOKEN", "JAVA_HOME", "TIER", "WE_UNSET"]}' ${d:+"$d"}
    { [ "$WE_RC" = 0 ] && grep -qxF -- "$WE_LINE GH_TOKEN (looks like a secret), JAVA_HOME; not set here: TIER WE_UNSET" "$we_t/err"; } || we_bad "the names passed, marked, and the ones not set${d:+, $d} (worker-env-allowlist/FR-006) — rc $WE_RC: $(we_err)"
    we_no_canary "the FR-006 line${d:+, $d}"
    we_launch implement '{"worker_env": ["WE_UNSET"]}' ${d:+"$d"}; grep -qxF -- "$WE_LINE nothing; not set here: WE_UNSET" "$we_t/err" || we_bad "nothing passed${d:+, $d} (worker-env-allowlist/FR-006): $(we_err)"
    we_launch implement '{"worker_env": []}' ${d:+"$d"}; ! grep -qF 'orchestrate.worker_env passes' "$we_t/err" || we_bad "an empty list prints no line${d:+, $d} (worker-env-allowlist/FR-006): $(we_err)"
  done
}
we_withheld() { # worker-env-allowlist/FR-007: 3 of smoke.sh's seams and W01..W45 → 40 in order, then 8 more and the odd name
  local i want; WE_ENV=(GOCACHE=g npm_config_cache=n OLDPWD=/ foo.bar=1); want="HEFESTO_PROC_MEMINFO HEFESTO_PROC_PRESSURE HEFESTO_RUN_DETACH"
  for i in {1..45}; do [ "$i" -gt 9 ] || i="0$i"; WE_ENV+=("W$i=1"); [ "${i#0}" -gt 37 ] || want="$want W$i"; done
  want="session-launch implement HEF-1: not passed on from this shell: $want … and 9 more — list a name in orchestrate.worker_env to pass it"
  we_launch implement '{}'; { [ "$WE_RC" = 0 ] && grep -qxF -- "$want" "$we_t/err"; } || we_bad "the withheld names, sorted, 40 at most, the rest counted (worker-env-allowlist/FR-007) — expected: $want — got: $(head -c 900 "$we_t/err")"
  we_launch implement '{}' --dry-run; { [ "$WE_RC" = 0 ] && ! grep -qF 'not passed on' "$we_t/err"; } || we_bad "a dry run names no withheld variable (worker-env-allowlist/FR-007 worker-env-allowlist/FR-008) — rc $WE_RC: $(we_err)"
}
we_odd() { # worker-env-allowlist/FR-007: far from the bound of 40, so only its shape keeps the odd name out of the line
  WE_ENV=(GOCACHE=g npm_config_cache=n OLDPWD=/ foo.bar=1 1ABC=1 W01=1); we_launch implement '{}'
  { [ "$WE_RC" = 0 ] && grep -qxF -- "session-launch implement HEF-1: not passed on from this shell: HEFESTO_PROC_MEMINFO HEFESTO_PROC_PRESSURE HEFESTO_RUN_DETACH W01 … and 2 more — list a name in orchestrate.worker_env to pass it" "$we_t/err"; } \
    || we_bad "a name that is no shell identifier is counted, never printed (worker-env-allowlist/FR-007) — rc $WE_RC: $(we_err)"
}
we_last() { # worker-env-allowlist/FR-011: a refused claim prints its refusal alone; a run's cause stays first and the two lines last
  WE_ENV=(GH_TOKEN=x ACME_DEPLOY_TOKEN=x); we_entry implement '.owner = {session_name: "b1", role: "implement", mode: "interactive", started: (now | todate)}'
  we_cfg '{"worker_env": ["GH_TOKEN"]}'; we_run implement
  { [ "$WE_RC" = 1 ] && grep -qF 'already owned by b1' <<<"$(head -n 1 "$we_t/err")" && ! grep -qE 'worker_env passes|not passed on' "$we_t/err"; } || we_bad "a launch the claim refuses prints its refusal first and neither line (worker-env-allowlist/FR-011) — rc $WE_RC: $(we_err)"
  printf '{"session_id":"we","total_cost_usd":0}\n' > "$we_t/result.json"; we_launch implement '{"worker_env": ["GH_TOKEN"]}'; printf '%s\n' "$WE_RESULT" > "$we_t/result.json"
  { [ "$WE_RC" = 1 ] && grep -qF 'no structured_output in the result' <<<"$(head -n 1 "$we_t/err")"; } || we_bad "a worker with no outcome keeps exit 1, its cause the first line (worker-env-allowlist/FR-011) — rc $WE_RC: $(we_err)"
  { grep -qF 'orchestrate.worker_env passes GH_TOKEN' <<<"$(tail -n 2 "$we_t/err" | head -n 1)" && grep -qF 'not passed on from this shell: ACME_DEPLOY_TOKEN' <<<"$(tail -n 1 "$we_t/err")"; } || we_bad "the two lines come last (worker-env-allowlist/FR-011): $(we_err)"
}
we_code_names() { bash -c '. "$1"; printf "%s\n" "${WENV_NAMES[@]}"; printf "%s*\n" "${WENV_PREFIXES[@]}"' _ "${WE_MD:-$REPO/hooks}/session-launch-env.sh" | LC_ALL=C sort; }
we_doc_names() { sed -n '/<!-- worker-env:begin -->/,/<!-- worker-env:end -->/p' "${WE_DOC:-$REPO/docs/install.md}" | grep -oE '`[^`]+`' | tr -d '`' | LC_ALL=C sort; }
we_docs() { # worker-env-allowlist/FR-009: the document and the code list the same names, both ways
  local d; d="$(diff <(we_doc_names) <(we_code_names))"
  [ -z "$d" ] || we_bad "docs/install.md (<) and hooks/session-launch-env.sh (>) list different names (worker-env-allowlist/FR-009): $(tr '\n' ' ' <<<"$d")"
  [ "$(we_doc_names | grep -c .)" -gt 60 ] || we_bad "docs/install.md holds no allowlist between its markers (worker-env-allowlist/FR-009)"
}

x_fail=0
for we_c in we_control we_roles we_suite we_argv we_listing we_no_file we_shapes we_reserved we_passed we_foreign we_aws we_logins we_named we_withheld we_odd we_last; do "$we_c"; done
[ "$x_fail" -eq 0 ] && ok "a worker of every role and the suite start with the allowlist, the AWS group when an AWS login is on, and orchestrate.worker_env, values unchanged; every other name is absent; a bad list or an environment that cannot be listed refuses before the claim; the log names what passed and what did not, last, and no value (worker-env-allowlist/FR-001..FR-008, FR-011)"

# --- the mutants (worker-env-allowlist/FR-010) ------------------------------------------------------------------------
we_red() { ( mut_close_here; x_fail=0; "$1" >/dev/null 2>&1; echo "$x_fail" ); }   # <case> → 1 when it goes red
we_killed() { # we_killed <hook file> <sed script> <case>: the case must go red on a hooks folder with that file mutated
  local f red; WE_MD="$(mktemp -d)"; for f in "$REPO"/hooks/*; do ln -s "$f" "$WE_MD/$(basename "$f")"; done
  rm -f "$WE_MD/$1"; sed "$2" "$REPO/hooks/$1" > "$WE_MD/$1"; chmod +x "$WE_MD/$1"
  if cmp -s "$REPO/hooks/$1" "$WE_MD/$1" || ! bash -n "$WE_MD/$1"; then
    mut_not_applied "the sed changed nothing in $1, or the mutant does not parse"; unset WE_MD; return
  fi
  red="$(we_red "$3")"; unset WE_MD
  [ "$red" = 1 ] || bad "$3 stayed green on the mutant (worker-env-allowlist/FR-010)"
}
mut_helper we_killed
mut_run hooks/session-launch.sh "FR-001 the worker started without the wrapper" we_killed session-launch.sh 's/^worker_env_exec "\${CMD/"${CMD/' we_roles
mut_run hooks/session-launch-env.sh "FR-001 HEFESTO_ passed by prefix" we_killed session-launch-env.sh 's/^WENV_PREFIXES=(/&HEFESTO_ /' we_roles
mut_run hooks/session-launch-env.sh "FR-001 the messaging token no longer withheld" we_killed session-launch-env.sh 's/^  CLAUDE_CODE_MESSAGING_TOKEN /  /' we_roles
mut_run hooks/session-launch-env.sh "FR-001 the ANTHROPIC_ prefix gone" we_killed session-launch-env.sh '/^WENV_PREFIXES=/s/ ANTHROPIC_//' we_logins
mut_run hooks/session-launch-env.sh "FR-001 the CLAUDE_CODE_ prefix gone" we_killed session-launch-env.sh '/^WENV_PREFIXES=/s/ CLAUDE_CODE_//' we_logins
mut_run hooks/session-launch-env.sh "FR-001 a listed name withheld all the same" we_killed session-launch-env.sh 's/^\(  ! wenv_in "\$1" "\${WENV_NAMES\[@\]}"\) \${WENV_EXTRA.* || return 0$/\1 || return 0/' we_passed
mut_run hooks/session-launch-tests.sh "FR-002 the suite started without the wrapper" we_killed session-launch-tests.sh 's/^  worker_env_exec env /  env /' we_suite
mut_run hooks/session-launch-env.sh "FR-003 compgen in place of awk" we_killed session-launch-env.sh "s/LC_ALL=C awk 'BEGIN .* }' |/compgen -e |/" we_roles
mut_run hooks/session-launch-env.sh "FR-003 a line break in a name not looked for" we_killed session-launch-env.sh 's/ || k ~ \/\\n\///' we_listing
mut_run hooks/session-launch-env.sh "FR-003 a failed listing ignored" we_killed session-launch-env.sh 's/^\(  n="\$(LC_ALL=C awk .*)"\) && \[/\1; [/' we_listing
mut_run hooks/session-launch-env.sh "FR-003 the names read from a temporary file" we_killed session-launch-env.sh 's/^  for n in \$n; do/  while read -r n; do/; s/^  done; set +f$/  done <<<"$n"; set +f/' we_no_file
mut_run hooks/session-launch-env.sh "FR-003 a value printed" we_killed session-launch-env.sh 's/^    WENV_SEEN+=("\$n");/& echo "${!n:-}" >\&2;/' we_named
mut_run hooks/session-launch-env.sh "FR-003 a value on the command line" we_killed session-launch-env.sh 's/^\(worker_env_exec() {.*"}\) "\$@"/\1 "ANTHROPIC_API_KEY=${ANTHROPIC_API_KEY:-}" "$@"/' we_argv
mut_run hooks/session-launch-env.sh "FR-004 the refusal repeats the value" we_killed session-launch-env.sh 's/ — got \$bad"/ — got $bad $(cfg .orchestrate.worker_env)"/' we_shapes
mut_run hooks/session-launch-env.sh "FR-004 the name's shape not checked" we_killed session-launch-env.sh 's/ and test("[^"]*")//' we_shapes
mut_run hooks/session-launch-env.sh "FR-004 the shape matched per line" we_killed session-launch-env.sh 's/test("\\\\A/test("^/; s/\\\\z")/$")/' we_shapes
mut_run hooks/session-launch-env.sh "FR-004 hefesto's own names accepted" we_killed session-launch-env.sh 's/^    ! wenv_in "\$n" HEFESTO_WORKER [^|]*||/    true ||/' we_reserved
mut_run hooks/session-launch-env.sh "FR-004 the list read from the worktree's copy" we_killed session-launch-env.sh "s/<<<\"\$(cfg '.orchestrate.worker_env/<<<\"\$(CONFIG=\"\$TOP\/.claude\/worktrees\/\$ID\/.claude\/project-status.json\" cfg '.orchestrate.worker_env/" we_foreign
mut_run hooks/session-launch.sh "FR-004 the config checked after the claim" we_killed session-launch.sh $'s/; worker_env_config   # /   # /\n/^CLERR=/a\\\nworker_env_config' we_shapes
mut_run hooks/session-launch-env.sh "FR-005 AWS_* always passed" we_killed session-launch-env.sh 's/WENV_AWS=0; ! wenv_aws_on || WENV_AWS=1/WENV_AWS=1/' we_aws
mut_run hooks/session-launch-env.sh "FR-005 the switch in settings.json not read" we_killed session-launch-env.sh 's/"\${!s:-}" "\$(jq .*)"; do$/"${!s:-}"; do/' we_aws
mut_run hooks/session-launch-env.sh "FR-005 a switch at 0 counted as on" we_killed session-launch-env.sh "s/''|0|false)/''|false)/" we_aws
mut_run hooks/session-launch-env.sh "FR-006 a secret's name not marked" we_killed session-launch-env.sh 's/ (looks like a secret)"/"/' we_named
mut_run hooks/session-launch-env.sh "FR-006 the names not set left out" we_killed session-launch-env.sh 's/\${a:+; not set here:\$a}//' we_named
mut_run hooks/session-launch-env.sh "FR-006 the launcher's own variables counted as set" we_killed session-launch-env.sh 's/^    if ! wenv_in "\$n" "\${WENV_SEEN\[@\]}"; then/    if [ -z "${!n+x}" ]; then/' we_named
mut_run hooks/session-launch-env.sh "FR-007 the line not bounded" we_killed session-launch-env.sh 's/if \[ "\$shown" -lt 40 \] && /if /' we_withheld
mut_run hooks/session-launch-env.sh "FR-007 an odd name printed" we_killed session-launch-env.sh '/-lt 40 \]/s/ && wenv_plain "\$n"//' we_odd
mut_run hooks/session-launch-env.sh "FR-007 a name that starts with a digit printed" we_killed session-launch-env.sh "s/''|\[0-9\]\*|/''|/" we_odd
mut_run hooks/session-launch-env.sh "FR-007 a name with a dot printed" we_killed session-launch-env.sh 's/|\*\[!A-Za-z0-9_\]\*) return 1/) return 1/' we_odd
mut_run hooks/session-launch-env.sh "FR-007 the quiet names logged" we_killed session-launch-env.sh 's/^WENV_QUIET=(.*/WENV_QUIET=(NONE)/' we_withheld
mut_run hooks/session-launch-env.sh "FR-007 the line in a dry run" we_killed session-launch-env.sh 's/\[ "\$DRY" = 1 \] || wenv_log_withheld/wenv_log_withheld/' we_withheld
mut_run hooks/session-launch.sh "FR-011 the lines printed before the claim" we_killed session-launch.sh 's/^\(  \[ "\${#PRE.*unset HEFESTO_RUN_DETACHED; worker_env_plan\)/\1; worker_env_log/' we_last
mut_run hooks/session-launch.sh "FR-011 the trap changes the exit code" we_killed session-launch.sh "s/; worker_env_log' EXIT/; worker_env_log; exit 0' EXIT/" we_last

# its own section: the launcher's mutants above do not wait on the document
head_ "worker-env-allowlist: docs/install.md lists the allowlist the code holds (HEF-69 FR-009)"
x_fail=0; we_docs
[ "$x_fail" -eq 0 ] && ok "the names between the worker-env markers of docs/install.md are the ones of hooks/session-launch-env.sh, both ways (worker-env-allowlist/FR-009)"
we_doc_cut() { # a name taken from a copy of the document: we_docs must go red
  sed 's/ `SSL_CERT_DIR`//' "$REPO/docs/install.md" > "$we_t/install.md"
  cmp -s "$REPO/docs/install.md" "$we_t/install.md" && { mut_not_applied "SSL_CERT_DIR is not in docs/install.md"; return; }
  [ "$(WE_DOC="$we_t/install.md" we_red we_docs)" = 1 ] || bad "we_docs stayed green with a name cut from the document (worker-env-allowlist/FR-009)"
}
mut_helper we_doc_cut
mut_run hooks/session-launch-env.sh "FR-009 a name added to the code only" we_killed session-launch-env.sh 's/^  HOME PATH /  HOME WE_EXTRA PATH /' we_docs
mut_run docs/install.md "FR-009 a name cut from the document" we_doc_cut
rm -rf "$we_t"
