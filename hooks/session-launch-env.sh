# shellcheck shell=bash
# shellcheck disable=SC2154  # ROLE, ID, DRY, MODE, CFGDIR, RFC_PIN are session-launch.sh's
# session-launch-env.sh — which variables of the launcher's shell a worker and the suite before a verifier start with
# (worker-env-allowlist, HEF-69), sourced by session-launch.sh. Functions and the allowlist (data); they read the
# launcher's ROLE, ID, DRY, MODE, CFGDIR and RFC_PIN, its die and cfg, and set WENV_EXTRA, WENV_AWS, WENV_SEEN, WENV_DROP.
#
# Variables are REMOVED by name (`env -u <name> …`), never re-listed as `env -i A=… B=…`: that would put every passed
# value, the API key included, on a command line that `ps` shows. No function here prints or stores a value.
# docs/install.md lists the same names between its worker-env markers; tests/smoke-worker-env-security.sh compares them.

WENV_NAMES=(
  # system
  HOME PATH PWD USER LOGNAME SHELL TERM TZ LANG LANGUAGE TMPDIR TMP TEMP
  # stored logins (gh, the CLI)
  XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS
  # network
  HTTP_PROXY HTTPS_PROXY ALL_PROXY NO_PROXY http_proxy https_proxy all_proxy no_proxy
  NODE_EXTRA_CA_CERTS SSL_CERT_FILE SSL_CERT_DIR
  # the CLI's login and settings. CLAUDE_* is no prefix: hefesto's own bypass switches live there (spec D3)
  CLAUDE_CONFIG_DIR CLAUDE_AUTOCOMPACT_PCT_OVERRIDE CLAUDE_STREAM_IDLE_TIMEOUT_MS API_TIMEOUT_MS API_FORCE_IDLE_TIMEOUT
  BASH_DEFAULT_TIMEOUT_MS BASH_MAX_TIMEOUT_MS BASH_MAX_OUTPUT_LENGTH MAX_THINKING_TOKENS MAX_MCP_OUTPUT_TOKENS
  MAX_STRUCTURED_OUTPUT_RETRIES MCP_TIMEOUT MCP_TOOL_TIMEOUT MCP_CONNECT_TIMEOUT_MS MCP_CONNECTION_NONBLOCKING
  DISABLE_TELEMETRY DISABLE_ERROR_REPORTING DISABLE_AUTOUPDATER DISABLE_UPDATES DISABLE_AUTO_COMPACT DISABLE_COMPACT
  DISABLE_GROWTHBOOK DISABLE_INTERLEAVED_THINKING DISABLE_PROMPT_CACHING DISABLE_PROMPT_CACHING_FABLE
  DISABLE_PROMPT_CACHING_OPUS DISABLE_PROMPT_CACHING_SONNET DISABLE_PROMPT_CACHING_HAIKU ENABLE_PROMPT_CACHING_1H
  ENABLE_PROMPT_CACHING_1H_BEDROCK FORCE_PROMPT_CACHING_5M ENABLE_TOOL_SEARCH ENABLE_CLAUDEAI_MCP_SERVERS DO_NOT_TRACK
  USE_BUILTIN_RIPGREP SLASH_COMMAND_TOOL_CHAR_BUDGET
  # git configuration: a GIT_CONFIG_COUNT without its keys makes every git command fail (spec D5)
  GIT_CONFIG_COUNT
  # hefesto: the pins its helpers apply their stricter checks with (spec D4)
  HEFESTO_WORKER HEFESTO_BOARD_TOP HEFESTO_TRUSTED_TOP HEFESTO_TRUSTED_BOARD HEFESTO_LANES HEFESTO_LANE_MAP
  HEFESTO_LANE_REPOS HEFESTO_LANE_CACHE HEFESTO_GH_BIN
)
WENV_PREFIXES=(LC_ ANTHROPIC_ CLAUDE_CODE_ GIT_CONFIG_KEY_ GIT_CONFIG_VALUE_)
# Never passed, not even when listed: hefesto's own markers, and what describes the calling session (spec D9 — its
# messaging socket and token are that session's inbox), and the person's own bypass switches: the list stands in a file a lane
# can write, and a worker with one would skip its own gate
WENV_NEVER=(HEFESTO_LAUNCHER HEFESTO_RUN_DETACHED HEFESTO_VERIFIED_IN HEFESTO_LEDGER_DIR CLAUDE_CODE_SESSION_ID
  CLAUDE_CODE_MESSAGING_TOKEN CLAUDE_CODE_MESSAGING_SOCKET CLAUDE_CODE_CHILD_SESSION CLAUDE_CODE_CHILD_NOTES_DIR
  CLAUDE_CODE_SESSION_ATTENDED CLAUDE_SKIP_VERIFY_GATE CLAUDE_ALLOW_DESTRUCTIVE)
# Withheld without a word: every shell sets the first three, and the launcher gives a worker its own of the others
WENV_QUIET=(OLDPWD SHLVL _ XDG_CACHE_HOME GOCACHE npm_config_cache)
WENV_EXTRA=(); WENV_AWS=0; WENV_SEEN=(); WENV_DROP=()

wenv_in() { local n="$1" x; shift; for x in "$@"; do [ "$x" != "$n" ] || return 0; done; return 1; }   # <name> <name>…

wenv_allowed() { # <name> → 0 when it passes. Reads WENV_EXTRA (the config) and WENV_AWS (1: an AWS login is on)
  local p
  ! wenv_in "$1" "${WENV_NEVER[@]}" || return 1
  ! wenv_in "$1" "${WENV_NAMES[@]}" ${WENV_EXTRA[@]+"${WENV_EXTRA[@]}"} || return 0
  for p in "${WENV_PREFIXES[@]}"; do case "$1" in "$p"*) return 0 ;; esac; done
  case "$1" in AWS_*) [ "$WENV_AWS" = 1 ] ;; *) return 1 ;; esac
}

wenv_aws_on() { # → 0 when a switch is on, in this environment or in the env block of the CLI's settings.json
  # (the switch in the settings and AWS_PROFILE in the shell is a common setup)
  local s v
  for s in CLAUDE_CODE_USE_BEDROCK CLAUDE_CODE_USE_MANTLE CLAUDE_CODE_USE_ANTHROPIC_AWS; do
    for v in "${!s:-}" "$(jq -r --arg s "$s" '.env[$s] // empty | tostring' "$CFGDIR/settings.json" 2>/dev/null)"; do
      case "$v" in ''|0|false) ;; *) return 0 ;; esac
    done
  done; return 1
}

worker_env_config() { # before the claim, a run and a dry run: orchestrate.worker_env → WENV_EXTRA, or die
  # A refusal gives the fault's type or position only: the malformed text may be a pasted secret (["GH_TOKEN=…"])
  local bad n; WENV_EXTRA=(); [ "$MODE" = run ] || return 0
  # \A and \z: with ^ and $ a string that holds a line break passes when one of its lines is a good name
  bad="$(cfg '.orchestrate.worker_env | if . == null then empty elif type == "object" then "an object" elif type != "array" then "a \(type)"
    else (map(type == "string" and test("\\A[A-Za-z_][A-Za-z0-9_]*\\z")) | index(false)) as $i | if $i == null then empty else "a bad entry at position \($i + 1)" end end' 2>/dev/null)" || bad="an unreadable value"
  [ -z "$bad" ] || die "session-launch $ROLE $ID: orchestrate.worker_env must be a list of variable names, e.g. [\"GH_TOKEN\", \"JAVA_HOME\"] (letters, digits and _; no pattern, no value) — got $bad"
  while IFS= read -r n; do
    [ -n "$n" ] || continue
    ! wenv_in "$n" HEFESTO_WORKER "${WENV_NEVER[@]}" || die "session-launch $ROLE $ID: orchestrate.worker_env names $n, which hefesto sets or withholds itself — remove it"
    WENV_EXTRA+=("$n")
  done <<<"$(cfg '.orchestrate.worker_env // [] | .[]')"
}

worker_env_plan() { # → WENV_SEEN and WENV_DROP=(-u NAME …), or die before the claim. Prints nothing: see worker_env_log
  local n; WENV_AWS=0; ! wenv_aws_on || WENV_AWS=1; WENV_DROP=(); WENV_SEEN=()
  # ENVIRON, not compgen -e: a name that is no shell identifier (foo.bar, BASH_FUNC_x%%) is inherited too. A name with a
  # line break would read as two. pipefail (the launcher's) makes a failing awk or sort refuse.
  n="$(LC_ALL=C awk 'BEGIN { for (k in ENVIRON) { if (k == "" || k ~ /\n/) exit 3; print k } }' | LC_ALL=C sort)" && [ -n "$n" ] \
    || { rm -f "${RFC_PIN:-}"; die "session-launch $ROLE $ID: cannot list this shell's environment (awk or sort failed, or a variable's name is empty or holds a line break) — nothing was launched"; }
  # Split in memory, never `done <<<"$n"`: bash writes a here-string to a temporary file, and when it cannot (a full disk)
  # the loop reads nothing, WENV_DROP stays empty and every variable passes (HEF-69, verify round 3)
  local IFS=$'\n'; set -f
  for n in $n; do
    # gawk adds AWKPATH and AWKLIBPATH, and the call above LC_ALL: seen only when this shell has them too
    case "$n" in AWKPATH|AWKLIBPATH|LC_ALL) [ -n "${!n+x}" ] || continue ;; esac
    WENV_SEEN+=("$n"); wenv_allowed "$n" || WENV_DROP+=(-u "$n")
  done; set +f
}

# The two log lines, on stderr, names only. A run prints them from its EXIT trap, after everything else: lane-driver.sh
# reports a failed launch by the FIRST line of this stderr (FR-011). A dry run prints the first line only (FR-007, FR-008).
worker_env_log() { wenv_log_passed; [ "$DRY" = 1 ] || wenv_log_withheld; }

wenv_secretish() { # <name> → 0 when the name looks like a secret holder's
  case "$(printf '%s' "$1" | LC_ALL=C tr '[:lower:]' '[:upper:]')" in
    *TOKEN*|*SECRET*|*PASS*|*KEY*|*CRED*|*AUTH*|*COOKIE*|*PRIVATE*|*_PAT) return 0 ;; esac
  return 1
}

wenv_log_passed() { # FR-006: what orchestrate.worker_env passed; nothing without one
  local n p="" a=""
  for n in ${WENV_EXTRA[@]+"${WENV_EXTRA[@]}"}; do
    # WENV_SEEN, never ${!n+x}: that also sees the launcher's own unexported TIER, NAME, CONFIG …
    if ! wenv_in "$n" "${WENV_SEEN[@]}"; then a="$a $n"
    elif wenv_secretish "$n"; then p="$p, $n (looks like a secret)"; else p="$p, $n"; fi
  done
  p="${p#, }"; [ -z "$p$a" ] || echo "session-launch $ROLE $ID: orchestrate.worker_env passes ${p:-nothing}${a:+; not set here:$a}" >&2
}

wenv_plain() { local LC_ALL=C; case "$1" in ''|[0-9]*|*[!A-Za-z0-9_]*) return 1 ;; esac; }   # <name> → 0 when it is safe to print

wenv_log_withheld() { # FR-007: at most 40 plain names, sorted, then the count of the rest (an odd name is only counted)
  local i n list="" shown=0 rest=0
  for ((i = 1; i < ${#WENV_DROP[@]}; i += 2)); do
    n="${WENV_DROP[i]}"
    ! wenv_in "$n" "${WENV_QUIET[@]}" || continue
    if [ "$shown" -lt 40 ] && wenv_plain "$n"; then list="$list $n"; shown=$((shown + 1)); else rest=$((rest + 1)); fi
  done
  [ "$((shown + rest))" -gt 0 ] || return 0
  [ "$rest" = 0 ] || list="$list … and $rest more"
  echo "session-launch $ROLE $ID: not passed on from this shell:$list — list a name in orchestrate.worker_env to pass it" >&2
}

worker_env_exec() { exec env ${WENV_DROP[@]+"${WENV_DROP[@]}"} "$@"; }   # call it with & only: it replaces the shell, so $! is the command's pid
