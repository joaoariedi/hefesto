# shellcheck shell=bash
# shellcheck disable=SC2016  # bash -c bodies and sed scripts are single-quoted on purpose
#
# merge-forward-fixes (HEF-60) item 8 — an undefined command in a test part fails the suite. tests/smoke.sh has no `-e`
# and counts only what ok/bad record, so a part calling a function nobody defined printed `command not found`, ran
# nothing and left the run green (HEF-58 verify round 4: two tests never ran, 647 passed / 0 failed).
#
# Two writers, one log (merge-forward-fixes/FR-011, spec D7): on bash ≥ 4 a command_not_found_handle — it runs in a
# forked child, so it only appends to the log, and it sees a call whose stderr is redirected or captured; on every bash,
# macOS /bin/bash 3.2 included (no such hook), the suite's stderr teed into the log and scanned for bash's own
# `<file under tests/>: line N: <cmd>: command not found`. cnf_finish turns each logged hit into one `bad`.
# Stated limitation: on bash 3.2 a call whose stderr is redirected or captured is not seen, nor a call in smoke.sh's own
# body when the suite runs as `cd tests && bash smoke.sh` (bash's prefix is then `smoke.sh: line N`, no tests/ segment).
#
# SOURCED by tests/smoke.sh (needs ok, bad, head_, REPO, SMOKE_TMP); defines functions only. fd 8 holds the real stderr.

cnf_start() { # cnf_start <log> — stderr teed into the log; on bash ≥ 4 the handler appends every undefined call
  CNF_LOG="$1"; : > "$CNF_LOG"
  exec 8>&2 2> >(tee -a "$CNF_LOG" >&8)
  if [ "${BASH_VERSINFO[0]}" -ge 4 ]; then
    command_not_found_handle() { printf 'cnf-handler: %s: line %s: %s: command not found\n' "${BASH_SOURCE[1]:-?}" "${BASH_LINENO[0]:-?}" "$1" >> "$CNF_LOG"
      printf 'bash: %s: command not found\n' "$1" >&2; return 127; }
  fi
}
cnf_scan() { # cnf_scan <log> → one line per hit: every handler line (the suite's own shell only), and bash's own message
  # for a file under tests/ (the tee also sees the hooks' stderr, which is not the suite's to count)
  grep -E '^cnf-handler: ' "$1"
  grep -E '(^|/)tests/[^:]*: line [0-9?]+: .+: command not found$' "$1" | sed 's/^/tee: /'
}
cnf_finish() { # close the tee, wait for its tail (no $! for a process substitution on 3.2: a marker is polled), count the hits
  local m="cnf-end-$$-$RANDOM" i=0 l
  echo "$m" >&2; exec 2>&8 8>&-
  while ! grep -qF -- "$m" "$CNF_LOG" 2>/dev/null && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i + 1)); done
  [ "$i" -lt 50 ] || bad "cnf_finish: the stderr log never drained — the command-not-found scan did not run"
  cnf_scan "$CNF_LOG" | sort -u > "$CNF_LOG.hits"
  while IFS= read -r l; do bad "a test called an undefined command — it never ran: $l"; done < "$CNF_LOG.hits"
}

cnf_wired() { # cnf_wired <smoke.sh> → 0 when cnf_start comes before the first part's source and cnf_finish before the summary
  local s p f r
  s=$(grep -n '^cnf_start ' "$1" | head -1 | cut -d: -f1); f=$(grep -n '^cnf_finish' "$1" | head -1 | cut -d: -f1)
  # the tier library (suite-tiers) is sourced before SMOKE_TMP exists and defines functions only: no part either
  p=$(grep -n '^\. "\$REPO/tests/smoke-' "$1" | grep -v -e 'smoke-cnf\.sh' -e 'smoke-tiers' | head -1 | cut -d: -f1)
  r=$(grep -nF "printf '\\n%s passed" "$1" | head -1 | cut -d: -f1)
  [ -n "$s" ] && [ -n "$p" ] && [ -n "$f" ] && [ -n "$r" ] && [ "$s" -lt "$p" ] && [ "$f" -lt "$r" ]
}

cnf_child() { # cnf_child <part> [smoke-cnf.sh copy] [code run after cnf_start] → the child's stdout (its FAIL lines)
  LC_ALL=C "$BASH" -c '. "$1"; ok() { :; }; bad() { echo "FAIL $1"; }; cnf_start "$2/log"; eval "$4"; . "$3"; cnf_finish' \
    _ "${2:-$REPO/tests/smoke-cnf.sh}" "$cnf_t" "$1" "${3:-}" 2>"$cnf_t/child.err"
}
cnf_hit() { grep -q 'FAIL a test called an undefined command.*hef_undefined_fn_xyz' <<<"$1"; }   # the FAIL names the command (FR-011)
cnf_mut() { # cnf_mut <sed> → a mutated copy of this file at $cnf_t/cnf.mut (0), or bad + 1
  sed "$1" "$REPO/tests/smoke-cnf.sh" > "$cnf_t/cnf.mut"
  ! cmp -s "$cnf_t/cnf.mut" "$REPO/tests/smoke-cnf.sh" || { bad "smoke-cnf mutation did not apply: $1"; return 1; }
}

cnf_selftest() { # merge-forward-fixes/FR-012: fixture parts under a tests/ segment, each in a child bash whose stderr is captured
  local f=0 o
  head_ "An undefined command in a test part is one FAIL; a stub's exit 127 is none; the mechanism is wired (merge-forward-fixes FR-011 FR-012)"
  cnf_t="$SMOKE_TMP/cnf/tests"; mkdir -p "$cnf_t/bin"
  printf 'hef_undefined_fn_xyz\n' > "$cnf_t/part-bad.sh"; printf 'true\n' > "$cnf_t/part-ok.sh"
  printf 'hef_undefined_fn_xyz >/dev/null 2>&1\n' > "$cnf_t/part-redir.sh"
  printf '#!/bin/sh\nexit 127\n' > "$cnf_t/bin/hef_stub127"; chmod +x "$cnf_t/bin/hef_stub127"
  printf 'PATH="%s/bin:$PATH" hef_stub127 || true\n' "$cnf_t" > "$cnf_t/part-stub.sh"
  cnf_hit "$(cnf_child "$cnf_t/part-bad.sh")" || { bad "an undefined call in a part must be one FAIL (merge-forward-fixes/FR-011)"; f=1; }
  cnf_hit "$(cnf_child "$cnf_t/part-bad.sh" "" 'unset -f command_not_found_handle')" || { bad "with no handler, the stderr scan alone must see the undefined call (merge-forward-fixes/FR-011)"; f=1; }
  o="$(cnf_child "$cnf_t/part-stub.sh")"; [ -z "$o" ] || { bad "a stub program's own exit 127 is no undefined command — got: $o"; f=1; }
  o="$(cnf_child "$cnf_t/part-ok.sh")"; [ -z "$o" ] || { bad "a part with no undefined call must record no FAIL — got: $o"; f=1; }
  if [ "${BASH_VERSINFO[0]}" -ge 4 ]; then
    cnf_hit "$(cnf_child "$cnf_t/part-redir.sh")" || { bad "on bash ≥ 4 an undefined call with its stderr redirected must still be one FAIL (merge-forward-fixes/FR-011)"; f=1; }
  else printf '  (bash %s: no command_not_found_handle — the redirected-call fixture is skipped)\n' "$BASH_VERSION"; fi
  # suite-tiers: each mutant is a registered block (the handler one is skipped where bash has no handler, D10)
  if mut_begin tests/smoke-cnf.sh "cnf: the command_not_found_handle deleted"; then
    if [ "${BASH_VERSINFO[0]}" -lt 4 ]; then mut_skip "bash $BASH_VERSION has no command_not_found_handle"
    elif cnf_mut 's/^    command_not_found_handle() {/    hef_cnf_gone() {/'; then
      cnf_hit "$(cnf_child "$cnf_t/part-redir.sh" "$cnf_t/cnf.mut")" && bad "mutation survived: the handler deleted, yet a redirected call was caught"
    fi
    mut_end; fi
  if mut_begin tests/smoke-cnf.sh "cnf: the scan emptied"; then
    cnf_mut 's/^  cnf_scan "\$CNF_LOG" | sort -u > "\$CNF_LOG.hits"$/  : > "$CNF_LOG.hits"/' \
      && { cnf_hit "$(cnf_child "$cnf_t/part-bad.sh" "$cnf_t/cnf.mut")" && bad "mutation survived: the scan emptied, yet the undefined call was a FAIL"; }
    mut_end; fi
  if mut_begin tests/smoke-cnf.sh "cnf: the tee deleted"; then
    cnf_mut 's/^  exec 8>&2 2> >(tee -a "\$CNF_LOG" >&8)$/  exec 8>\&2/' \
      && { cnf_hit "$(cnf_child "$cnf_t/part-bad.sh" "$cnf_t/cnf.mut" 'unset -f command_not_found_handle')" && bad "mutation survived: the tee deleted, yet the unhandled call was a FAIL"; }
    mut_end; fi
  # the wiring in tests/smoke.sh is static (the suite cannot run itself); each removal must be caught
  cnf_wired "$REPO/tests/smoke.sh" || { bad "tests/smoke.sh must call cnf_start before its first part and cnf_finish before its summary (merge-forward-fixes/FR-012)"; f=1; }
  if mut_begin tests/smoke-cnf.sh "cnf: cnf_start removed from smoke.sh"; then
    sed '/^cnf_start /d' "$REPO/tests/smoke.sh" > "$cnf_t/smoke.mut"; cnf_wired "$cnf_t/smoke.mut" && bad "mutation survived: cnf_start removed from smoke.sh, yet the wiring check passed"
    mut_end; fi
  if mut_begin tests/smoke-cnf.sh "cnf: cnf_finish removed from smoke.sh"; then
    sed '/^cnf_finish/d' "$REPO/tests/smoke.sh" > "$cnf_t/smoke.mut"; cnf_wired "$cnf_t/smoke.mut" && bad "mutation survived: cnf_finish removed from smoke.sh, yet the wiring check passed"
    mut_end; fi
  [ "$f" -eq 0 ] && ok "an undefined call is one FAIL (handler, and the stderr scan alone); a redirected one too on bash ≥ 4; a stub's exit 127 and a clean part are none; cnf_start and cnf_finish are wired (merge-forward-fixes/FR-011 merge-forward-fixes/FR-012)"
}
