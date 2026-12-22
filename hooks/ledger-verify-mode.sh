# shellcheck shell=bash
# shellcheck disable=SC2154,SC2016,SC2034  # DIR, HERE, ID, E come from ledger.sh, which sources this file (and reads VM_* back); jq programs single-quoted
# ledger-verify-mode.sh — confirm-verify (HEF-76): the first verify of an item is a full review that records each review
# blocker's reproduction, and the verify after a rework is a confirm round. SOURCED by ledger.sh behind `[ -f ] || die`,
# after ledger-rework.sh (REWORK_PAIRS_JQ, VERIFY_RULED_JQ); never run on its own. Uses ledger.sh's globals and helpers
# (DIR, ID, E, die, usage, entry, cfgp, am_not_worker, am_lane_role, am_is_launcher). Defines only — sourcing it runs
# nothing, so a reader of the jq texts below (the launcher's confirm prompt and guard) may source it too.
#
#   verify-mode <id>                                       → "confirm <base sha>" (a candidate) | "full <reason>"; read-only
#   verdict <id> … --findings <file> [--findings-total <n>] | --findings-refused   [--severity <s>]   (findings_read)
#   record <id> --verify-mode confirm|full --reason <text> [--base <sha>] | --reviewed-head <sha>   (the launcher's own)
#
# Every refusal exits non-zero before any write and names the value and the expected shape (constitution 5).

VM_FINDINGS_MAX=65536   # FR-002: one round's findings are ≤ 12 × ~2 KB; a file over 64 KB is not one
VM_FINDINGS_ITEMS=12    # FR-001: the outcome schema's maxItems; the rest count in findings_total
VM_SEVERITIES="none low medium high critical"   # D9: the scan's worst reported finding

# D5: "the last full verify" is the newest verify_rounds row with mode full after the last reopen WHOSE REVIEW STOOD
# (a reviewed_head: a mode mismatch, INCOMPLETE or a guard error records none, so a broken full round never resets the
# window and drops older reproductions — review round 1, F5); none → the reopen. The reproductions since it are the
# findings of every LAUNCHER-written review verdict (via "launcher", F1/F2: a session's own `verdict` row never feeds
# the confirm data) at or after it, keyed by recipe (ids renumber per round), a later verdict's item replacing an
# earlier one. Prepend "$REWORK_PAIRS_JQ" (rework_reopen_at).
VM_FINDINGS_JQ='
def vm_last_full_at: rework_reopen_at as $r
  | ([(.verify_rounds // [])[] | select(.mode == "full" and .reviewed_head != null and (.at // "") > $r) | .at] | max) // $r;
def vm_findings_since_full: vm_last_full_at as $f
  | [reduce ((.verdicts // [])[] | select(.gate == "review" and .via == "launcher" and (.at // "") >= $f) | (.findings // [])[]) as $x
      ({}; .[$x.recipe] = $x) | to_entries[] | .value];
'
# FR-004 (Sketch 2): one rule, the first full reason winning, in the spec's order. Needs $c (the board's verify_mode),
# verify_ruled (VERIFY_RULED_JQ as a def) and VM_FINDINGS_JQ. `confirm <base>` is a candidate: the ancestor test, the diff
# and the budgets run in the launcher, in the item's worktree. The base is the newest reviewed_head since the reopen —
# recorded only when a round's own review verdict stood (D7) — never the rework row's head_sha. The scan and review rows
# read are the launcher's (via "launcher"): a session's `verdict … PASS` cannot clear a full reason (F1). Escalation only
# (review round 2, R4): a session's scan FAIL or high|critical scan, or its review FAIL ($rvf: its findings never read —
# a session cannot write them, so any there are forged), is read too — it can add a full reason, never clear one.
# The --full clause (R1): the newest rework row marked full since the reopen holds until a full round after it whose review
# stood (a reviewed_head) — a full round that ran no review (tier-1 FAIL, a broken guard) never spends the owner's ask.
VM_RULE_JQ='rework_reopen_at as $r
| [(.reworks // [])[] | select((.at // "") > $r)] as $rows
| ([(.verdicts // [])[] | select(((.at // "") > $r and .gate == "scan" and .via == "launcher")
    or ((.at // "") > $r and .gate == "scan" and (.verdict == "FAIL" or ((.severity // "") | IN("high", "critical")))))] | last) as $scan
| vm_last_full_at as $f
| ([(.verdicts // [])[] | select(((.at // "") >= $f and .gate == "review" and .via == "launcher")
    or ((.at // "") >= $f and .gate == "review" and .verdict == "FAIL"))] | last) as $rv
| ($rv | if . != null and .via == "launcher" then (.findings // []) else [] end) as $rvf
| ([(.verify_rounds // [])[] | select((.at // "") > $r and .reviewed_head != null)] | last | .reviewed_head?) as $base
| ([$rows[] | select(.full == true)] | last) as $fr
| ([(.verify_rounds // [])[] | select($fr != null and .mode == "full" and .reviewed_head != null and (.at // "") > ($fr.at // ""))] | length) as $frdone
| if $c == "full" then "full orchestrate.verify_mode is full"
  elif (.item_kind // "feature") != "feature" then "full item kind \(.item_kind)"
  elif ((.route // "fix") | IN("light", "full") | not) then "full route \(.route // "fix")"
  elif $scan != null and ($scan.verdict == "FAIL" or ($scan.severity | IN("high", "critical"))) then "full last scan \($scan.verdict)\(if $scan.severity then " " + $scan.severity else "" end)"
  elif (verify_ruled | length) > 0 then "full ruled findings"
  elif ($rows | length) == 0 or ($rows | last | .consumed != true) then "full first verify since the last reopen"
  elif $fr != null and $frdone == 0 then "full the owner asked (\($fr.full_by // "?"))"
  elif $base == null then "full no completed review since the last reopen"
  elif $rv == null then "full no review verdict since the last full round"
  elif $rv.verdict == "FAIL" and ($rvf | length) == 0 then "full review FAIL recorded no reproduction"
  elif $rv.verdict == "FAIL" and ($rv.findings_total // 0) > ($rvf | length) then "full blockers beyond the recorded reproductions"
  else "confirm \($base)" end'
# FR-002: the first item of a findings file lacking a reproduction, named with its field; nothing when all hold. Review
# round 2, R2: a recipe with a non-blank character, exit the bare number of a run (`-`, a blocker that never ran, is
# none), an output with a non-blank character or exactly `(no output)` (a run that printed nothing)
VM_ITEM_BAD_JQ='[to_entries[] | .key as $k | .value as $i
  | if ($i | type) != "object" then "item \($k + 1) is not an object"
    else "\($i.id // "item \($k + 1)")" as $n
      | (["recipe", "exit", "output"][] as $f | select(($i[$f] | type) != "string" or $i[$f] == "") | "\($n) has no non-empty \($f)")
        , (select($i.recipe | tostring | test("\\S") | not) | "\($n) has a blank recipe")
        , (select($i.exit | tostring | test("^[0-9]{1,3}$") | not) | "\($n) has exit \($i.exit | tojson), not the bare number of a run")
        , (select($i.output | tostring | test("\\S") | not) | "\($n) has a blank output (a run that printed nothing is \"(no output)\")")
    end] | first // empty'
# the verdict row's additions (ledger.sh verdict): $f the slurped file ([] for none), $fp its path, $ft, $s, $via (vm_via)
VM_VERDICT_EXTRA_JQ='(if $fp == "" then {} else {findings: $f[0], findings_total: (if $ft == "" then ($f[0] | length) else ($ft | tonumber) end)} end)
  + (if $s == "" then {} else {severity: $s} end) + (if $via == "" then {} else {via: $via} end)'

verify_mode_value() { # → orchestrate.verify_mode: confirm (absent) or full; anything else dies naming it (FR-006)
  local v; v=$(cfgp '.orchestrate.verify_mode | if . == null then "confirm" elif . == "confirm" or . == "full" then . else "bad: " + tojson end')
  v="${v:-confirm}"   # no project config: absent
  [[ "$v" =~ ^(confirm|full)$ ]] || die "ledger verify-mode: orchestrate.verify_mode must be confirm or full (default confirm) — got '$v'"
  printf '%s\n' "$v"
}

verify_mode_cmd() { # verify-mode <id> → "confirm <base>" | "full <reason>" (Sketch 1); read-only, no git — the launcher owns the worktree
  local id="${1:-}" e cfg
  [ -n "$id" ] && [ $# -eq 1 ] || usage
  cfg=$(verify_mode_value) || exit 1
  e=$(entry "$id") || exit 1
  jq -er --arg c "$cfg" "$REWORK_PAIRS_JQ def verify_ruled: $VERIFY_RULED_JQ; $VM_FINDINGS_JQ $VM_RULE_JQ" <<<"$e" \
    || die "ledger verify-mode $id: cannot read the entry's verify state (verdicts, reworks, verify_rounds)"
}

# --- verdict <id> … --findings / --findings-refused / --findings-total / --severity (FR-002, FR-003, D9; Sketch 3) ------
vm_severity_ok() { # $1 id, $2 gate, $3 severity or "" — D9: the scan's worst finding, on gate scan only
  [ -n "$3" ] || return 0
  [ "$2" = scan ] || die "ledger verdict $1: --severity goes with --gate scan only (got --gate $2)"
  in_list "$3" "$VM_SEVERITIES" || die "ledger verdict $1: --severity must be one of none, low, medium, high, critical (got '$3')"
}

# review round 1, F1/F2: the verdict rows the confirm data reads are the launcher's alone. A row written under its marker
# (not a worker, HEFESTO_LAUNCHER=1, no session id — launcher_gate's, as --findings-refused) is stamped via "launcher"
vm_via() { { [ -z "${HEFESTO_WORKER:-}" ] || [ "$HEFESTO_WORKER" = 0 ]; } && am_is_launcher && echo launcher; return 0; }

vm_findings_gate() { # $1 id, $2 the flag — --findings / --findings-total are the launcher's own (F2): a session could forge a reproduction
  [ -z "${HEFESTO_WORKER:-}" ] || [ "$HEFESTO_WORKER" = 0 ] || die "ledger verdict $1: $2 is the launcher's own record — never from inside a launched worker"
  am_is_launcher || die "ledger verdict $1: $2 is the launcher's own record — only session-launch.sh writes it (HEFESTO_LAUNCHER=1, no session id), never a lane or a session"
}

findings_read() { # $1 id, $2 entry, $3 gate, $4 verdict, $5 findings file|"", $6 refused 0|1, $7 total|"" → the checked file, or nothing (store none)
  local fr ff="$5"
  fr=$(jq -r '(.route // "fix") | IN("light", "full")' <<<"$2")   # D11: the exhaustive round's routes, as crc_route_from_entry
  if [ -n "$ff$7" ]; then
    if [ -n "$ff" ]; then vm_findings_gate "$1" --findings; else vm_findings_gate "$1" --findings-total; fi
    [ "$fr" = true ] || die "ledger verdict $1: --findings is for a light or full-route entry's review FAIL — this entry's route is '$(jq -r '.route // "fix"' <<<"$2")' (a fix-route review FAIL stores none, D11)"
    [ "$3 $4" = "review FAIL" ] || die "ledger verdict $1: --findings goes with --gate review --verdict FAIL only (got --gate $3 --verdict $4)"
    [ -n "$ff" ] || die "ledger verdict $1: --findings-total goes with --findings <file> (got --findings-total '$7' alone)"
  fi
  if [ "$6" = 1 ]; then   # D4: the launcher's own write after ledger.sh refused the findings — the gate's result is never lost
    am_is_launcher || die "ledger verdict $1: --findings-refused is the launcher's own record — only session-launch.sh writes it (HEFESTO_LAUNCHER=1, no session id), after the findings were refused"
    [ "$fr $3 $4" = "true review FAIL" ] && [ -z "$ff" ] || die "ledger verdict $1: --findings-refused goes alone with a light or full-route --gate review --verdict FAIL (got --gate $3 --verdict $4${ff:+ --findings $ff})"
    return 0
  fi
  # the launcher's light/full-route review FAIL must carry them; anyone else's is stored without (and read by no confirm rule)
  [ "$fr $3 $4" != "true review FAIL" ] || [ -n "$ff" ] || [ -z "$(vm_via)" ] \
    || die "ledger verdict $1: a light or full-route review FAIL needs --findings <file> — a JSON array of {id, where, recipe, exit, output}, [] when the round reported no blocker"
  [ -n "$ff" ] || return 0
  findings_file_ok "$1" "$ff" "$7"
  printf '%s\n' "$ff"
}

findings_file_ok() { # $1 id, $2 file, $3 total|"" — FR-002's file refusals, each naming the file and the expected shape
  local n bad
  [ ! -L "$2" ] || die "ledger verdict $1: --findings '$2' is a link — the launcher writes a plain file"
  [ -f "$2" ] || die "ledger verdict $1: --findings '$2' does not exist"
  [ "$(wc -c < "$2" | tr -d ' ')" -le "$VM_FINDINGS_MAX" ] || die "ledger verdict $1: --findings '$2' is over 64 KB — one round's findings are at most 12 of about 2 KB"
  n=$(jq -se 'if length == 1 and (.[0] | type) == "array" then .[0] | length else error("not one array") end' "$2" 2>/dev/null) \
    || die "ledger verdict $1: --findings '$2' is not one JSON array (expected [{id, where, recipe, exit, output}, …])"
  [ "$n" -le "$VM_FINDINGS_ITEMS" ] || die "ledger verdict $1: --findings '$2' holds $n findings — at most 12 (--findings-total counts the rest)"
  bad=$(jq -r "$VM_ITEM_BAD_JQ" "$2") || die "ledger verdict $1: --findings '$2': cannot read its items"
  [ -z "$bad" ] || die "ledger verdict $1: --findings '$2': $bad — each finding needs a non-empty string recipe, exit (the bare number of its run) and output (\"(no output)\" when it printed nothing)"
  [ -z "$3" ] || { [[ "$3" =~ ^[0-9]+$ ]] && [ "$3" -ge "$n" ]; } || die "ledger verdict $1: --findings-total must be an integer ≥ the $n findings in the file (got '$3')"
  # review round 2, R8: [] beside a positive total is blockers without one reproduction — refused like an item without
  # one (FR-003: the launcher blocks on verdict); [] with no total or 0 is the launcher's synthesized blockerless FAIL
  [ "$n" != 0 ] || [ -z "$3" ] || [ "$3" -eq 0 ] || die "ledger verdict $1: --findings '$2' is [] but --findings-total is $3 — $3 blockers reported, none with a reproduction (expected one {id, where, recipe, exit, output} per blocker)"
}

# --- record <id> --verify-mode … | --reviewed-head <sha> (FR-005, D7): the launcher's own records -----------------------
# A session that could write the mode would choose its own verify; one that could move reviewed_head would move the
# confirm diff's base past lines nobody reviewed. So: not a worker, not a lane, launcher_gate's marker.
vm_record_gate() { # $1 the flag
  am_not_worker "record $ID $1"
  [ -z "$(am_lane_role)" ] || die "ledger record $ID: $1 is the launcher's own record (session-launch.sh writes it at a verify), never a lane's"
  am_is_launcher || die "ledger record $ID: $1 is the launcher's own record — only session-launch.sh writes it (HEFESTO_LAUNCHER=1, no session id)"
}

vm_round_arg() { # $1 --verify-mode|--reason|--base, $2 its value — collected; vm_round_add applies them after record's loop
  VM_HAVE=1
  case "$1" in --verify-mode) VM_MODE="$2"; VM_SEEN=1 ;; --reason) VM_REASON="$2" ;; --base) VM_BASE="$2" ;; esac
}

vm_round_add() { # updates E (record's entry): appends {mode, reason, at, base} to verify_rounds[] (FR-005)
  vm_record_gate --verify-mode
  [ "${VM_SEEN:-}" = 1 ] || die "ledger record $ID: --reason and --base go with --verify-mode (got them alone)"
  [[ "${VM_MODE:-}" =~ ^(confirm|full)$ ]] || die "ledger record $ID: --verify-mode must be confirm or full (got '${VM_MODE:-}')"
  [ -n "${VM_REASON:-}" ] && [ ${#VM_REASON} -le 300 ] && [[ "$VM_REASON" != *$'\n'* ]] \
    || die "ledger record $ID: --verify-mode needs --reason <text> (one line, ≤ 300 characters)"
  [ -z "${VM_BASE:-}" ] || [[ "$VM_BASE" =~ ^[0-9a-f]{40}([0-9a-f]{24})?$ ]] || die "ledger record $ID: --base must be the full 40- or 64-hex commit (got '$VM_BASE')"
  [ "$VM_MODE" = full ] || [ -n "${VM_BASE:-}" ] || die "ledger record $ID: --verify-mode confirm needs --base <the last reviewed head>"
  E=$(jq --arg m "$VM_MODE" --arg r "$VM_REASON" --arg b "${VM_BASE:-}" \
    '.verify_rounds = ((.verify_rounds // []) + [{mode: $m, reason: $r, at: (now | todate), base: (if $b == "" then null else $b end)}])' <<<"$E") \
    && [ -n "$E" ] || die "ledger record $ID: cannot append the verify round"
}

vm_reviewed_head_set() { # $1 the sha → updates E: reviewed_head on the newest verify_rounds row (D7)
  vm_record_gate --reviewed-head
  [[ "$1" =~ ^[0-9a-f]{40}([0-9a-f]{24})?$ ]] || die "ledger record $ID: --reviewed-head must be the full 40- or 64-hex commit the verifier reviewed (got '$1')"
  [ "$(jq '.verify_rounds // [] | length' <<<"$E")" -gt 0 ] || die "ledger record $ID: --reviewed-head: the entry has no verify_rounds row — the verify launch records one first"
  E=$(jq --arg h "$1" '.verify_rounds[-1].reviewed_head = $h' <<<"$E") && [ -n "$E" ] || die "ledger record $ID: cannot set the reviewed head"
}
