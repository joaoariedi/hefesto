#!/bin/bash
# ledger-autonomy.sh — who decides (HEF-61, spec autonomy-policy D1–D11): the person decides four kinds — (1)
# architecture and security choices, (2) task kind and priority, (3) promotions, (4) dangerous steps — and the
# orchestrator decides the rest, recorded as the decider (`--by orchestrator`), under a standing grant the person signs
# once. SOURCED by ledger.sh behind `[ -f ] || die`, after ledger-automerge.sh (it reuses am_not_worker, am_lane_role,
# am_sha, AM_NAME_RE); never run on its own. Uses ledger.sh's globals and helpers (DIR, BCTX, HERE, ID, die, usage,
# entry, project_config, main_top, is_external, branches_block, branches_model, store_get/store_put/store_dir,
# SCOPE_JQ_DEFS).
#
#   autonomy preview                                              the resolved policy as JSON + "sha256: <hex>"; 1 on a bad policy
#   autonomy grant --sha <12+ hex> --reviewed-by-human --by <name>  the person's standing grant (person-only)
#   autonomy revoke --reviewed-by-human --by <name>                 removes it (person-only)
#   autonomy show                                                 the grant; exit 1 without one (stderr: matches or not)
#   autonomy classify <subcommand> <args…>                        "delegable:<class>" (0) | "kind <n>[:<name>] — <why>" (3) | error (1)
#     (`classify approve <aid> …` loads the action from the ledger as approve does, and reads the grant as it stands:
#      it does not check that the grant still matches the config — the decider gate does that before it classifies)
#
# Why a grant and not the config alone (D3, merge-auto D1's rule): `.claude/project-status.json` is a file a lane can
# write, so config never delegates by itself. The grant pins the resolved policy — the config keys, the fixed `reads` and
# `tests` tables, each board repo's branch model and its sandbox exclusions — "pinned at grant, compared at decision".

# The fixed tables a delegated scope is read against (D4, D6). They are printed in the preview, so they are in the
# grant's sha: a plugin upgrade that widens either needs a new grant. The classifier that applies them (phase B,
# au_cmd_class) must read the same rows.
AU_READS='[
 {"cmd":"journalctl","options":["-u <unit>","-n <N>","--since <t>","--until <t>","-p <prio>","-o short|short-iso|json","--no-pager"],"args":"none"},
 {"cmd":"systemctl status","options":["--no-pager","-n <N>","-l"],"args":"unit names"},
 {"cmd":"docker ps","options":["-a","--tail <N>","--since <t>"],"args":"container names"},
 {"cmd":"docker logs","options":["-a","--tail <N>","--since <t>"],"args":"container names"},
 {"cmd":"docker inspect","options":["--format <f> (required)"],"format":["{{.State.Status}}","{{.State.Health.Status}}","{{.State.StartedAt}}","{{.RestartCount}}","{{.Image}}","{{.Id}}","{{.Name}}"],"args":"container names"},
 {"cmd":"kubectl get","options":["-n|--namespace <ns>","-o|--output wide|json|yaml|name","-l|--selector <sel>"],"args":"resource names, never a secret resource (any letter case)"},
 {"cmd":"kubectl describe","options":["-n|--namespace <ns>","-o|--output wide|json|yaml|name","-l|--selector <sel>"],"args":"resource names, never a secret resource (any letter case)"},
 {"cmd":"curl -I","options":["-I (required)","-s","-S","--max-time <N>"],"args":"one http(s)://<granted host>[:<port>][/<path>] URL, no userinfo"},
 {"cmd":"dig","options":["+short","A|AAAA|CNAME|MX|TXT|NS|SRV"],"args":"one name: a granted host or a subdomain of one"},
 {"cmd":"cat","options":[],"args":"absolute paths under a granted read_paths prefix, no . .. or empty component, no secret file name"},
 {"cmd":"ps","options":["aux","-ef"],"args":"none"},
 {"cmd":"df","options":["-h","-m"],"args":"none"},
 {"cmd":"free","options":["-h","-m"],"args":"none"},
 {"cmd":"git status","options":["--short","-n <N>","--oneline"],"args":"none"},
 {"cmd":"git log","options":["--short","-n <N>","--oneline"],"args":"none"}]'
AU_TESTS='[
 {"entry":["make test","make check","make e2e","make lint"],"admits":"none"},
 {"entry":["npm test","npm run test","npm run e2e","pnpm test","yarn test"],"admits":"none"},
 {"entry":["pytest"],"admits":"-q -v -x, -k <expr>, path arguments"},
 {"entry":["go test"],"admits":"-v -race -count=<N> -short, -run <regex>, package paths; never -exec -toolexec -o -c"},
 {"entry":["cargo test"],"admits":"--workspace --all-features --lib --bins, -p <crate>, test-name filters; never --config -Z"},
 {"entry":["terraform plan"],"admits":"-input=false -no-color -var-file=<path> -target=<addr>; never -out -chdir"},
 {"entry":["ansible-playbook --check"],"admits":"--diff, -i <inventory>, -l <limit>, one playbook path; never -e --extra-vars"},
 {"entry":["kubectl apply --dry-run=client","kubectl apply --dry-run=server","kubectl diff"],"admits":"-f <path>, -k <dir>, -n <ns>; never a second --dry-run or a remote-selecting option"}]'
# The plan-review cap answer (HEF-84, ledger-plancap.sh): the two fixed answers' ids and what stays the person's
AU_PLAN_CAP='{"answers":["apply-and-approve","approve-as-is"],"person_keeps":["decision","marker","tag","incident","vulnerability"]}'
# The board-wide pause (HEF-72): in the preview, so in the grant's sha — a grant signed before it is asked once more
AU_HOLD='["pause","resume"]'
# The program names setup writes into sandbox.excludedCommands for each live hefesto root: dropped from `excluded`, so a
# helper-path change after an upgrade (a new plugin-cache folder) does not stale the grant.
AU_HELPER_RE='/hooks/(session-launch|lane-driver|ledger|pr-watch|status-board)[.]sh$'
# no decider until a gate names one: an inherited DECIDER=person in the environment must never reach decider_json (code review)
DECIDER=""; AU_CLASS=""
# nor an inherited DG_PRE=1 (HEF-84): it ends decider_gate before the classifier, so only answer_item's own prefix sets it
DG_PRE=""
# nor an inherited --decision-kind (round 2 F20), nor a --by seen before this call's own (au_by)
DKIND=""; AU_BY_SET=""
au_by() { # $1 the --by value — the one --by of a call: a second is refused, never "the last one wins" (round 2 F25,
  # FR-001): `--by orchestrator --reviewed-by-human --by Ana` recorded the person, `--by Ana --by orchestrator` delegated
  [ -z "$AU_BY_SET" ] || die "ledger: --by given twice — one decider per decision: --reviewed-by-human --by <your name> (a dialog), or --by orchestrator alone (delegated)"
  RBY="$1"; AU_BY_SET=1
}

# --- the preview a grant pins (D3, FR-002, FR-014) ----------------------------------------------------------------------
au_config() { # → orchestrate.autonomy as one JSON line ({} when absent); dies when the config file is not JSON
  local c; c=$(project_config) || { echo '{}'; return 0; }
  jq -ce '.orchestrate.autonomy // {}' "$c" 2>/dev/null || die "ledger autonomy: $c is not valid JSON"
}
au_validate() { # $1 orchestrate.autonomy → the normalised five keys as one line, or dies naming the key (FR-014)
  local out
  # AU_GLOB_JQ (exact_ok) is ledger-autonomy-cmds.sh's, sourced right after this file: the classifier and the preview
  # read one definition of an exact pattern (Amendment A4)
  # shellcheck disable=SC2016  # a jq program
  out=$(jq -ce "$SCOPE_JQ_DEFS$AU_GLOB_JQ"'
    def at($k): "orchestrate.autonomy.\($k)";
    def pats($k): if type != "array" then error("\(at($k)) must be a list of command patterns (got \(type))")
      elif any(.[]; cmd_ok | not) then error("\(at($k)): \(map(select(cmd_ok | not)) | .[0] | tojson) is not a plain command pattern (one line, no shell or interpreter wrapper, no -c, no * in the program name, no hefesto helper)")
      else . end;
    def exact($k): pats($k) | if any(.[]; exact_ok | not)
      then error("\(at($k)): \(map(select(exact_ok | not)) | .[0] | tojson) is not an exact command (Amendment A5: no * at all — list each command exactly, once; a delegated command matches it word for word)")
      else . end;
    def hosts: if type != "array" or any(.[]; type != "string" or (test("^[A-Za-z0-9]([A-Za-z0-9.-]{0,251}[A-Za-z0-9])?$") | not))
      then error("\(at("hosts")) must be a list of host names (letters, digits, . and -), got \(tojson)") else . end;
    def rpath: type == "string" and test("^/[A-Za-z0-9_./:=@%+,-]+$") and (split("/") | .[1:] | all(. != "" and . != "." and . != ".."));
    def rpaths: if type != "array" or any(.[]; rpath | not)
      then error("\(at("read_paths")) must be a list of absolute paths in [A-Za-z0-9_./:=@%+,-], with no ., .. or empty component (got \(tojson))") else . end;
    def kadd: if type != "array" then error("\(at("kinds_add")) must be a list of {name, match} (got \(type))")
      elif any(.[]; type != "object" or ((keys - ["name", "match"]) | length) > 0 or (.name | type != "string" or (test("^[a-z][a-z0-9_-]{0,31}$") | not) or . == "none"))
        then error("\(at("kinds_add")): each entry is {\"name\": \"<lowercase name, not none>\", \"match\": [<command patterns>]} (got \(tojson))")
      else map(.match |= pats("kinds_add[].match")) end;
    if type != "object" then error("orchestrate.autonomy must be an object like {\"hosts\": [\"app1\"]} (got \(type))")
    else (keys - ["kinds_add", "hosts", "reversible", "channels", "read_paths"]) as $u
    | if ($u | length) > 0 then error("\(at($u[0])) is not a known key (known: kinds_add hosts reversible channels read_paths)"
        + (if $u[0] == "kinds_remove" then " — removing one of the four kinds is deferred to a follow-up board item; the four kinds are fixed" else "" end))
      else {kinds_add: (.kinds_add // [] | kadd), hosts: (.hosts // [] | hosts), reversible: (.reversible // [] | exact("reversible")),
            channels: (.channels // [] | exact("channels")), read_paths: (.read_paths // [] | rpaths)} end end' <<<"$1" 2>&1) \
    || die "ledger autonomy preview: $(printf '%s' "${out#jq: error*: }" | LC_ALL=C tr -d '\000-\037\177')"   # an unknown key is config text: no ESC or BEL reaches the terminal (verify of rework 2, F2)
  printf '%s\n' "$out"
}
au_repos() { # → "<name>\t<path>" per board repo ("." in-repo, at the main checkout)
  local t
  if is_external; then jq -r '.repos // {} | to_entries[] | "\(.key)\t\(.value)"' <<<"$BCTX"; return; fi
  t=$(main_top || git rev-parse --show-toplevel) || die "ledger autonomy preview: not in a git repository"
  printf '.\t%s\n' "$t"
}
au_branches_of() { # $1 repo name, $2 path → {final, environments, protected} of its branch model, or dies naming it
  local blk rc bm
  blk=$(cd "$2" && branches_block); rc=$?
  [ "$rc" -ne 2 ] || die "ledger autonomy preview: repo $1: its branches block is not valid JSON"
  bm=$(cd "$2" && branches_model "$blk") || die "ledger autonomy preview: repo $1: its branch model is invalid (ledger.sh branches shows why)"
  jq -c '{final, environments, protected}' <<<"$bm"
}
au_excluded_of() { # $1 repo path → its sandbox.excludedCommands program names (first word), hefesto's helpers dropped
  # An entry in the prefix form (`docker:*`, `docker *`) names the program before the `:` — kept as the word itself
  # compared for equality, `docker:*` excluded nothing (round 2 F5); a path entry adds its last component too
  local f
  # each step ends 0: ledger.sh runs under pipefail, so a last file that is absent (`[ -f ] && …` → 1) failed the whole
  # pipeline and au_policy exited 1 with no message (first smoke run, 2026-12-05); an unreadable file is skipped
  { for f in "$1/.claude/settings.json" "$1/.claude/settings.local.json" "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json"; do
      [ ! -f "$f" ] || jq -c . "$f" 2>/dev/null || :; done; } \
    | jq -sc --arg re "$AU_HELPER_RE" --arg r1 "$(dirname "$HERE")/" --arg r2 "$HOME/.claude-framework/hooks/" '
        [.[] | objects | .sandbox.excludedCommands // [] | .[] | strings | split(" ")[0] | select(length > 0)
         | select((test($re) or startswith($r1) or startswith($r2)) | not)
         | split(":")[0] | select(length > 0) | ., (split("/") | last) | select(length > 0)] | unique'
}
au_board_excluded() { # → on an external board, the board project's own exclusions (where setup writes the lanes'), as
  # one more key of `excluded`: au_repos lists the code repos only, so an excluded program there classified (round 2 F8)
  local bt; is_external || return 0
  bt=$(jq -r '.board_top // empty' <<<"$BCTX") && [ -n "$bt" ] || die "ledger autonomy preview: the board context names no board_top"
  au_excluded_of "$bt"
}
au_policy() { # → the preview object as one line, or dies naming the bad key or repo
  local pol rs name path br="{}" ex="{}" b x
  pol=$(au_validate "$(au_config)") || exit 1
  rs=$(au_repos) || exit 1
  while IFS=$'\t' read -r name path; do
    [ -n "$name" ] || continue
    b=$(au_branches_of "$name" "$path") || exit 1; x=$(au_excluded_of "$path") || exit 1
    br=$(jq -c --arg n "$name" --argjson b "$b" '. + {($n): $b}' <<<"$br"); ex=$(jq -c --arg n "$name" --argjson x "$x" '. + {($n): $x}' <<<"$ex")
  done <<<"$rs"
  # the board's key, "(board)": a repo name never has parentheses (the repos map's names are plain words)
  if is_external; then x=$(au_board_excluded) || exit 1; ex=$(jq -c --argjson x "$x" '. + {"(board)": $x}' <<<"$ex"); fi
  # plan_cap (HEF-84 FR-012): the cap answer is a widened delegation, so it is in the sha — a grant signed before it is stale
  jq -c --argjson r "$AU_READS" --argjson t "$AU_TESTS" --argjson pc "$AU_PLAN_CAP" --argjson h "$AU_HOLD" --argjson b "$br" --argjson x "$ex" \
    '{kinds: [1, 2, 3, 4]} + . + {reads: $r, tests: $t, plan_cap: $pc, hold: $h, branches: $b, excluded: $x}' <<<"$pol"
}
au_grant_match() { # $1 the command, for the message → 0 when a grant exists and pins today's policy (FR-003)
  local g p d
  g=$(store_get autonomy); [ -n "$g" ] || { echo "ledger $1: no matching autonomy grant — none was given; ask the person (one kind 1 form showing ledger.sh autonomy preview)" >&2; return 1; }
  p=$(au_policy) || return 1
  [ "$(am_sha "$p")" = "$(jq -r '.sha256 // empty' <<<"$g")" ] && return 0
  d=$(jq -nr --argjson g "$g" --argjson p "$p" '[($p | keys[]) as $k | select($g[$k] != $p[$k]) | $k] | join(", ")' 2>/dev/null)
  echo "ledger $1: no matching autonomy grant — the policy changed since it was signed (${d:-the grant record}); ask the grant form again" >&2
  return 1
}

# --- who decided: the two decider forms (D1, FR-001) --------------------------------------------------------------------
au_person_name_ok() { # $1 a name → 0 when it is a person's name: the ledger's name shape, and never "orchestrator"
  [[ "${1:-}" =~ $AM_NAME_RE ]] && [ "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')" != orchestrator ]
}
au_lane_ok() { # $1 the command — a decision runs only in the orchestrator lane or a session without lanes
  local role; role=$(am_lane_role)
  [ -z "$role" ] || [ "$role" = orchestrator ] || die "ledger $1 ${ID:-}: a decision, so it runs only in the orchestrator lane (this session is a $role lane)"
}
au_person_form() { # $1 kind, $2 the command — the person's form: --reviewed-by-human and a person's name; sets DECIDER
  # no terminal fallback to the login ($USER): a decision records the name it was given, never one it guessed — the
  # person_gate compatibility path recorded `by_person: <login>` with no --by (code review F15, FR-001, FR-009)
  [ -n "$RBY" ] || die "ledger $2 ${ID:-}: name the decider — --reviewed-by-human --by <your name> (a dialog), or --by orchestrator (delegated, where the verb allows it); --reviewed-by-human alone records nobody"
  [ "$(printf '%s' "$RBY" | tr '[:upper:]' '[:lower:]')" != orchestrator ] \
    || die "ledger $2 ${ID:-}: 'orchestrator' is not a person's name — the person's form is --reviewed-by-human --by <your name>; the delegated form is --by orchestrator alone"
  au_person_name_ok "$RBY" || die "ledger $2 ${ID:-}: $1 needs --reviewed-by-human --by <your name> — a person answers its permission prompt; never allowlist the --reviewed-by-human form"
  [ -z "${DKIND:-}" ] || [[ "$DKIND" =~ ^([1-4]|[a-z][a-z0-9_-]{0,31})$ ]] || die "ledger $2 ${ID:-}: --decision-kind must be 1-4 or an added kind's name (got '$DKIND')"
  DECIDER=person; AU_CLASS=""
}
decider_gate_person_only() { # $1 kind, $2 the command — drop|fold|supersede|reopen, plan approval, autonomy grant|revoke
  REVIEWED="${REVIEWED:-0}"; RBY="${RBY:-}"   # the caller's parsed form (set -u: a caller that parsed neither still gets a refusal)
  am_not_worker "$2"; au_lane_ok "$2"
  local k4="$2 is person-only"; [ "$2" != drop ] || k4="deletion — drop is person-only"   # US3's wording (round 2 F26)
  [ "$REVIEWED" = 1 ] || [ "$RBY" != orchestrator ] || die "ledger $2 ${ID:-}: kind 4: $k4 — ask the person in a form (--reviewed-by-human --by <their name>)"
  [ "$REVIEWED" = 1 ] || die "ledger $2 ${ID:-}: $1 needs --reviewed-by-human --by <your name> — a person answers its permission prompt (person-only: --by orchestrator is refused)"
  au_person_form "$1" "$2"
}
decider_gate() { # $1 block/decision kind, $2 the command, then the classify inputs → sets DECIDER RBY AU_CLASS (Sketch 1)
  REVIEWED="${REVIEWED:-0}"; RBY="${RBY:-}"
  am_not_worker "$2"; au_lane_ok "$2"
  if [ "$REVIEWED" = 1 ]; then au_person_form "$1" "$2"; return 0; fi
  [ "$RBY" = orchestrator ] || die "ledger $2 ${ID:-}: name the decider — --reviewed-by-human --by <your name> (a dialog), or --by orchestrator (delegated; kinds 1–4 are refused)"
  [ -z "${DKIND:-}" ] || die "ledger $2 ${ID:-}: --decision-kind goes with the person's form only (the delegated form decides no kind)"
  au_grant_match "$2" || exit 1
  [ "${DG_PRE:-0}" != 1 ] || return 0   # HEF-84 R2.5: answer's text-independent refusals first, before its text is read
  local c rc; c=$(au_classify "$2" "${@:3}"); rc=$?
  # a positive gate (D2, NR-005): exit 0 AND a delegable line; a crashed or empty classifier refuses
  [ "$rc" -eq 0 ] && [[ "$c" =~ ^delegable:[a-z-]+$ ]] \
    || die "ledger $2 ${ID:-}: ${c:-kind 4: unclassified (classifier exit $rc)} — ask the person in a form"
  DECIDER=orchestrator; AU_CLASS="${c#delegable:}"
}
au_unverified_merge_refuse() { # $1 merge_evidence's verdict (verified|unverified|"") — unblock --merge-sha, after the gate
  # merge_evidence accepts a sha in the integration branch as "unverified" when no PR is recorded or gh is absent: any
  # commit there passed, though the item's branch was never merged. The person's form keeps that path (they vouch for
  # it, UNVERIFIED printed); the delegated form is refused before any write (code review F11, D4)
  [ "${DECIDER:-}" = orchestrator ] && [ "$1" = unverified ] || return 0
  die "ledger unblock ${ID:-}: kind 3: promotion — a merge the ledger could not verify (no PR recorded, or gh absent or unable to read it) is the person's: ask them (--reviewed-by-human --by <their name>)"
}
decider_json() { # → {by, decider[, autonomy_class][, decision_kind]} of the gate that ran, or {} when none did (FR-009)
  # one shape for every record a decision writes (answers, revisions, terminal, outcome, followups, the merge stamp,
  # events, the approvals store), so SC-004's check is one jq expression
  [ -n "${DECIDER:-}" ] || { echo '{}'; return 0; }
  jq -nc --arg by "${RBY:-}" --arg d "$DECIDER" --arg c "${AU_CLASS:-}" --arg k "${DKIND:-}" \
    '{by: $by, decider: $d} + (if $c != "" then {autonomy_class: $c} else {} end) + (if $k != "" then {decision_kind: $k} else {} end)'
}

# --- the classifier (D4, FR-004): one line; rc 0 delegable, 3 a kind, 1 an internal error -------------------------------
au_line() { printf '%s\n' "$1"; case "$1" in delegable:*) return 0 ;; *) return 3 ;; esac; }
au_rest() { # the arguments → AU_REST: them minus the decider form and --decision-kind
  AU_REST=()
  while [ $# -gt 0 ]; do case "$1" in --reviewed-by-human) ;; --by|--decision-kind) shift ;; *) AU_REST+=("$1") ;; esac; [ $# -eq 0 ] || shift; done
}
au_has() { local w="$1" a; shift; for a in "$@"; do [ "$a" = "$w" ] && return 0; done; return 1; }
au_classify_unblock() { # <id> --merge-sha <sha> → merge-record (bookkeeping: merge_evidence stays the gate)
  au_rest "$@"
  au_has --merge-sha ${AU_REST[@]+"${AU_REST[@]}"} || { au_line "kind 4: unblock without --merge-sha clears a person's block — it is not delegated"; return; }
  [ "${#AU_REST[@]}" -eq 3 ] && [ "${AU_REST[1]}" = --merge-sha ] && [ -n "${AU_REST[2]}" ] \
    || { au_line "kind 4: a delegated unblock takes <id> --merge-sha <sha> and nothing else"; return; }
  au_line delegable:merge-record
}
au_classify_record() { # <id> --rfc → rfc; --item-kind / --body-file / --body-from-board are person-only, whatever else is given
  au_rest "$@"; set -- ${AU_REST[@]+"${AU_REST[@]}"}
  if au_has --body-file "$@" || au_has --body-from-board "$@"; then au_line "kind 4: re-hashing edited item text is person-only (record --body-file|--body-from-board)"; return; fi
  au_has --item-kind "$@" && { au_line "kind 4: a kind change (record --item-kind) is person-only"; return; }
  [ $# -eq 2 ] && [ "$2" = --rfc ] || { au_line "kind 4: a delegated record is <id> --rfc alone (re-pinning the RFC)"; return; }
  # never after a person approved the plan (round 2 F7): the re-pin took the changed RFC with no dialog, so rfc_drifted
  # (launch-item.sh) never fired and no plan approval followed — the RFC a person approved a plan for is theirs
  local e
  [[ "$1" =~ ^[A-Za-z][A-Za-z0-9_-]*$ ]] && [ -f "$DIR/$1.json" ] || { au_line "kind 4: unclassified — no entry '${1:0:80}' to read the plan approval from"; return; }
  e=$(entry "$1") || return 1
  [ "$(jq -r 'any((.reviewed // [])[]; .kind == "human:plan-approval")' <<<"$e")" = false ] \
    || { au_line "kind 1: architecture/security — a person approved the plan for the pinned RFC; re-pinning a changed RFC after that is theirs (and the plan approval is asked again)"; return; }
  au_line delegable:rfc
}
au_classify_revise() { # <id> [--file|--notes-file <f>] → rework (reversible: the plan goes back to the planner)
  au_rest "$@"; set -- ${AU_REST[@]+"${AU_REST[@]}"}
  { [ $# -eq 1 ] || { [ $# -eq 3 ] && { [ "$2" = --file ] || [ "$2" = --notes-file ]; }; }; } \
    || { au_line "kind 4: unclassified — a delegated revise is <id> [--file|--notes-file <f>]"; return; }
  au_line delegable:rework
}
au_classify_op() { # close|drop <id> [--outcome-file|--reason-file <f>] → owned-op on an op entry (only the orchestrator opens one)
  local e k; au_rest "$@"; set -- ${AU_REST[@]+"${AU_REST[@]}"}
  case "${1:-}" in close|drop) ;; *) au_line "kind 4: unclassified — op ${1:-} is not delegated"; return ;; esac
  { [ $# -eq 2 ] || { [ $# -eq 4 ] && { [ "$3" = --outcome-file ] || [ "$3" = --reason-file ]; }; }; } \
    || { au_line "kind 4: unclassified — a delegated op $1 is <OP-n> [--outcome-file|--reason-file <f>]"; return; }
  e=$(entry "$2") || return 1
  k=$(jq -r '.item_kind // empty' <<<"$e") || return 1
  [ "$k" = op ] || { au_line "kind 4: $2 is not an op entry (item_kind ${k:-none}) — an item is ended by the person (drop, fold, supersede)"; return; }
  au_line delegable:owned-op
}
au_classify_hold() { # pause --reason-file <f> [--until <t>], in either order | resume → hold (reversible: it only delays starts)
  local v="$1"; shift; au_rest "$@"; set -- ${AU_REST[@]+"${AU_REST[@]}"}
  case "$v:$#:${1:-}:${3:-}" in
    resume:0::|pause:2:--reason-file:|pause:4:--reason-file:--until|pause:4:--until:--reason-file) au_line delegable:hold ;;
    *) au_line "kind 4: unclassified — a delegated pause takes --reason-file <f> [--until <t>], a delegated resume nothing else" ;;
  esac
}
# approve's arm — the scope's commands against the grant (au_classify_approve and the per-verb tables) — lives in its
# own part, ledger-autonomy-cmds.sh, so this file stays under the length limit; ledger.sh sources it right after this
# one, behind the same install check as the other parts

# --- answer: a planner's questions, by their tags (D4, D5, FR-007; plan Approach 4, Sketch 4) ---------------------------
# Delegated only on a planner's human:clarify block whose every question is tagged {kind: none}, read from the FULL
# spec.md and the FULL question file (never `questions`' 40-line view). Every source restriction is a kind-4 refusal,
# so nothing is classified on a text the classifier did not fully read or that a planner did not write. The plan
# launcher writes a planner's questions (its summary) under the spec folder (`.questions/`, the owner's decision (c) on
# code review F14, Amendment A1 group H); a question file anywhere else (the ledger folder) is still kind 4.
AU_PLAN_PHASES=" queued intake spec plan plan-review tasks "   # a planner's block: the entry has not reached the build
au_realpath() { # $1 an existing file or folder → its physical path: realpath (macOS 13+), else cd … && pwd -P
  local d
  [ -e "$1" ] || return 1
  realpath "$1" 2>/dev/null && return 0
  if [ -d "$1" ]; then (cd "$1" && pwd -P); return; fi
  [ ! -L "$1" ] || return 1   # the fallback cannot resolve a linked file: unresolvable, so kind 4
  d=$(cd "$(dirname "$1")" && pwd -P) || return 1
  printf '%s/%s\n' "$d" "${1##*/}"
}
au_kinds_added() { # → the GRANT's kinds_add names, space-separated (never config's: a lane can write config, D3)
  local g; g=$(store_get autonomy) || g=""
  [ -n "$g" ] || return 0
  jq -r '[.kinds_add[]?.name | strings] | join(" ")' <<<"$g" 2>/dev/null || :
}
au_strip_comments() { # $1 a file → its text with every <!-- … --> removed, on one line or across lines (code review F3)
  # Its own stateful pass, not lanes_strip: that one's line-range sed (`/<!--/,/-->/d`) took a one-line comment holding
  # `--` as a range start and deleted the lines after it — a later {kind: 1} question was never read. Here a `--`
  # inside a comment is text; only `-->` ends it. An unterminated comment prints a question line with no tag at the
  # end, so the hidden rest of the file is asked (unclassified, kind 4) rather than silently dropped.
  # A comment spans lines only where a line's text starts with `<!--` (after blanks, or right after a comment that
  # closed on that line); a `<!--` later in a line is a comment only when its `-->` is on that line too. A `<!--` in
  # prose or a code span (`keep the marker <!-- where it is`) opened one and hid the {kind: 1} question after it, up to
  # the next `-->` (round 2 F6) — while an inline `<!-- {kind: none} -->` stays hidden, so a tag no reader sees never counts.
  awk '{ s = $0; o = ""
         while (s != "") {
           if (inc) { i = index(s, "-->"); if (!i) s = ""; else { s = substr(s, i + 3); inc = 0 } }
           else { i = index(s, "<!--")
                  if (!i) { o = o s; s = "" }
                  else if ((o substr(s, 1, i - 1)) ~ /^[[:space:]]*$/) { o = o substr(s, 1, i - 1); s = substr(s, i + 4); inc = 1 }
                  else { j = index(substr(s, i + 4), "-->")
                         if (j) { o = o substr(s, 1, i - 1); s = substr(s, i + 4 + j + 2) } else { o = o s; s = "" } } }
         }
         print o }
       END { if (inc) print "NEEDS CLARIFICATION: an unterminated <!-- comment hides the rest of the file" }' "$1"
}
au_question_tags() { # $1 spec.md or "", $2 the question file or "", $3 the granted kinds_add names → "<n> <tag|unclassified>" per question
  # D5: every NEEDS CLARIFICATION line and every Q<n>: line is a question; exactly one {kind: <v>} on it (any spacing);
  # no tag, two or more, or a value outside 1|2|3|4|none|<added> is unclassified — and the value is never echoed (it is
  # model-written text). Comments are stripped first (au_strip_comments); an absent source is skipped.
  # A question line (code review F4, F6): NEEDS CLARIFICATION in any letter case; a Q<n> marker after leading markup
  # (- * > **) ending in : . or ); or ANY line carrying a {kind: …} tag (the word kind in any case) — so a tagged line is
  # never dropped while a sibling {kind: none} decides the block. The tag value keeps its case (None is no `none`).
  # [{] and [}] rather than \{ \}: a brace after an atom is an interval in some awks; match() takes two arguments (POSIX).
  # Round 2: the leading markup also takes a heading (## Q2:), a numbered item (1. Q3:) and a table cell (| Q4: |) —
  # each dropped an untagged question while a sibling {kind: none} decided the block (F9). An answered clarification,
  # hef.clarify's `### CLR-<n>: … {kind: <v>}` record, is no open question: it made every later all-none block that
  # stale kind (F18), so a CLR heading line is skipped before the question test — unless it carries {kind: 1}
  # (HEF-63, A5.5: a kind-1 question is never dropped as answered); that one falls through to the tagged-line rule.
  # Verify review F4: an answered question is no open question either. hef.spec's clarification record is a `- Q: …
  # {kind: 1}` line whose answer follows as `→ A: …` (this spec's own Clarifications hold three), and it made every
  # later all-none block kind 1. So a question line is held until the next non-blank line: hef.spec's answer line
  # (`→ A:`, after list markup) drops it; anything else, or the end, counts it. An answer on the question's own line
  # (`… {kind: 1} → A: …`) drops it too. Amendment A4 (verify of rework 2, F1): `-> A:` and `Answer:` are no answer —
  # a planner writes them for a recommendation or "pending" under a question still open, and dropping the {kind: 1}
  # made the block delegable. A bare `A:` is no answer either: it reads as an option (A: Postgres, B: SQLite) of a
  # question still open. A boundary line between the two sources ends any hold, so a question file's first line never
  # answers spec.md's last question.
  { [ -z "$1" ] || [ ! -f "$1" ] || au_strip_comments "$1"; echo '~ source boundary ~'
    [ -z "$2" ] || [ ! -f "$2" ] || au_strip_comments "$2"; } | awk -v added=" $3 " '
    function emit(line,   s, c, t) {
      q++; s = line; c = 0; t = ""
      while (match(tolower(s), /[{][[:space:]]*kind[[:space:]]*:[^}]*[}]/)) { c++; t = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH) }
      if (c != 1) { print q, "unclassified"; return }
      sub(/^[{][[:space:]]*[Kk][Ii][Nn][Dd][[:space:]]*:/, "", t); sub(/[}]$/, "", t); gsub(/[[:space:]]/, "", t)
      if (t ~ /^(1|2|3|4|none)$/ || (t != "" && index(added, " " t " "))) print q, t
      else print q, "unclassified" }
    # Amendment A5.5 (verify of rework 3 F6): a {kind: 1} question is never dropped as answered — its answer line made
    # the block delegable:answer — so an answered line carrying a {kind: 1} tag is counted all the same
    function k1(line) { return tolower(line) ~ /[{][[:space:]]*kind[[:space:]]*:[[:space:]]*1[[:space:]]*[}]/ }
    { l = tolower($0) }
    held != "" && l ~ /^[[:space:]]*$/ { next }
    held != "" && l ~ /^[[:space:]]*([-*>]+[[:space:]]*)?→[[:space:]]*[*]*a[*]*[[:space:]]*:/ { if (k1(held)) emit(held); held = ""; next }
    held != "" { emit(held); held = "" }
    l ~ /^[[:space:]]*#+[[:space:]]*clr-[0-9]+/ && !k1($0) { next }
    l ~ /needs clarification/ || l ~ /^[[:space:]]*(([-*>#|]+|[0-9]+[.)])[[:space:]]*)*q[0-9]+[*]*[:.)]/ || l ~ /[{][[:space:]]*kind[[:space:]]*:/ {
      if (l ~ /→[[:space:]]*[*]*a[*]*[[:space:]]*:/) { if (k1($0)) emit($0); next }
      held = $0 }
    END { if (held != "") emit(held) }'
}
au_tags_verdict() { # stdin: au_question_tags' lines → one line: delegable:answer when every question is none; else the first other kind
  awk '
    function nm(t) { return t == "1" ? "1: architecture/security" : t == "2" ? "2: task kind/priority" : t == "3" ? "3: promotion" : t == "4" ? "4: dangerous" : t " — a question tagged with the added kind (orchestrate.autonomy.kinds_add)" }
    { n++; if ($2 != "none" && first == "") first = $2 }
    END { if (!n) print "kind 4: unclassified — the block names no question (no NEEDS CLARIFICATION or Q<n>: line)"
          else if (first == "unclassified") print "kind 4: unclassified — a question carries no single known {kind: …} tag (D5)"
          else if (first != "") print "kind " nm(first)
          else print "delegable:answer" }'
}
au_answer_entry() { # $1 entry JSON (answer_item, through decider_gate) or an id (autonomy classify answer <id> …) → AU_AE
  case "${1:-}" in "{"*) AU_AE="$1"; return 0 ;; esac
  [[ "${1:-}" =~ ^[A-Za-z][A-Za-z0-9_-]*$ ]] && [ -f "$DIR/$1.json" ] || return 1
  AU_AE=$(cat "$DIR/$1.json")
}
au_open_round() { # $1 entry JSON → 0 when a rework or merge-forward round is open (an unconsumed reworks[]/forwards[] row);
  # an unreadable entry counts as open (fail closed)
  [ "$(jq -r '[((.reworks // [])[], (.forwards // [])[]) | select(.consumed != true)] | length > 0' <<<"$1" 2>/dev/null)" != false ]
}
# a human:plan-review block: the cap arm, au_classify_plan_cap, lives in its own part (ledger-plancap.sh, HEF-84) —
# delegated only at the round cap with one of two fixed answers; today's kind 1 [DECISION] line is its first check
au_under_32k() { # the sources → 1 when one is over 32 KB, or unreadable; an absent one is the spec.md check's, not this one's
  local f; for f in "$@"; do [ -z "$f" ] || [ ! -e "$f" ] || [ "$(wc -c < "$f" | tr -d ' ')" -le 32768 ] 2>/dev/null || return 1; done
}
au_answer_sources() { # $1 entry JSON → AU_RSD (the spec folder, resolved), AU_RQP (the question file, resolved, or ""); 1 with AU_WHY
  local sd qp; AU_RSD=""; AU_RQP=""; AU_WHY=""
  sd=$(entry_spec_dir "$1" 2>/dev/null) || sd=""
  qp=$(jq -r '.blocked_on.question_path // empty' <<<"$1" 2>/dev/null) || { AU_WHY="kind 4: unclassified — the entry's block is unreadable"; return 1; }
  [ -n "$sd" ] || { AU_WHY="kind 4: unclassified — the entry has no spec_dir, so there is no spec.md to read"; return 1; }
  [ -f "$sd/spec.md" ] || { AU_WHY="kind 4: unclassified — the spec folder has no spec.md (spec_dir $(printf '%s' "${sd:0:200}" | LC_ALL=C tr -d '\000-\037\177'))"; return 1; }   # no ESC or BEL reaches the terminal (verify scan)
  AU_RSD=$(au_realpath "$sd") && [ -n "$AU_RSD" ] || { AU_WHY="kind 4: unclassified — the spec folder does not resolve"; return 1; }
  [ -n "$qp" ] || return 0
  { [ -f "$qp" ] && AU_RQP=$(au_realpath "$qp") && [ -n "$AU_RQP" ]; } || { AU_WHY="kind 4: unclassified — the question file does not resolve"; return 1; }
  case "$AU_RQP" in "$AU_RSD"/*) ;; *) AU_WHY="kind 4: unclassified — the question file lies outside the entry's spec folder (the launcher or the ledger wrote it, not a planner)"; return 1 ;; esac
}
au_classify_answer() { # <entry JSON> | <id> [answer's flags] → one line; rc 0 delegable:answer, 3 a kind, 1 an internal error (Sketch 4)
  # every line goes through au_line, so the positive gate's two halves are tested on this arm too (Phase A mutations)
  local e k ph l
  au_answer_entry "${1:-}" || { au_line "kind 4: unclassified — no entry '${1:0:80}'"; return; }
  e="$AU_AE"
  k=$(jq -r '.blocked_on.kind // empty' <<<"$e") && ph=$(jq -r '.phase // empty' <<<"$e") || return 1
  case "$k" in
    human:clarify) ;;
    human:plan-review) au_classify_plan_cap "$e" "${@:2}"; return ;;
    *) au_line "kind 4: unclassified — answer is delegated on a planner's human:clarify block only (this one: ${k:-none})"; return ;;
  esac
  case "$AU_PLAN_PHASES" in *" $ph "*) ;; *) au_line "kind 4: unclassified — a human:clarify block at phase ${ph:-none} is not a planner's"; return ;; esac
  ! au_open_round "$e" || { au_line "kind 4: unclassified — an open rework or merge-forward round: its question is not a planner's"; return; }
  au_answer_sources "$e" || { au_line "$AU_WHY"; return; }
  au_under_32k "$AU_RSD/spec.md" "$AU_RQP" || { au_line "kind 4: unclassified — spec.md or the question file is over 32 KB: nothing is classified on a text not fully read"; return; }
  # a command substitution, not a pipe into { …; return; }: this function's own return code is the one the gate sees
  l=$(au_question_tags "$AU_RSD/spec.md" "$AU_RQP" "$(au_kinds_added)" | au_tags_verdict)
  au_line "${l:-kind 4: unclassified}"
}
au_tags_print() { # $1 the spec folder or "", $2 the question file or "" → `ledger.sh questions`' tag column (D5): the
  # tags the classifier reads, from the FULL sources — never from the truncated text view printed above it
  local f="" l; [ -z "$1" ] || f="$1/spec.md"
  l=$(au_question_tags "$f" "$2" "$(au_kinds_added)") || :
  [ -n "$l" ] || return 0
  echo "question tags (from the full spec.md and question file, as the classifier reads them):"
  awk '{ if ($2 == "unclassified") print "question " $1 ": unclassified"; else print "question " $1 ": {kind: " $2 "}" }' <<<"$l"
}

au_classify() { # $1 the subcommand ("op close" may come as one word), then its arguments → one line; rc 0 / 3 / 1
  local sub="${1:-}"; [ $# -eq 0 ] || shift
  case "$sub" in "op close"|"op drop") set -- "${sub#op }" "$@"; sub=op ;; esac
  case "$sub" in
    unblock) au_classify_unblock "$@" ;;
    record) au_classify_record "$@" ;;
    revise) au_classify_revise "$@" ;;
    op) au_classify_op "$@" ;;
    approve) au_classify_approve "$@" ;;
    answer) au_classify_answer "$@" ;;
    pause|resume) au_classify_hold "$sub" "$@" ;;
    drop) au_line "kind 4: deletion — drop is person-only" ;;
    fold|supersede|reopen) au_line "kind 4: $sub is person-only" ;;
    *) au_line "kind 4: unclassified" ;;
  esac
}

# --- autonomy preview | grant | revoke | show | classify (FR-002, FR-004) ----------------------------------------------
au_show() {
  local g m; g=$(store_get autonomy)
  [ -n "$g" ] || die "ledger autonomy show: no grant — every delegated form is refused, so each decision is asked (ledger.sh autonomy preview, then autonomy grant)"
  jq . <<<"$g"
  if m=$(au_grant_match "autonomy show" 2>&1); then echo "the grant matches the current policy" >&2; else echo "the grant no longer matches: ${m#ledger autonomy show: }" >&2; fi
}
au_grant() { # $1 the --sha given
  local p h
  decider_gate_person_only human:autonomy "autonomy grant"
  p=$(au_policy) || exit 1; h=$(am_sha "$p")
  [[ "$1" =~ ^[0-9a-f]{12,64}$ ]] && [[ "$h" == "$1"* ]] || die "ledger autonomy grant: --sha '$1' is not the preview's sha256 (${h:0:12}…) — show the preview again and ask"
  # decider_json: the grant is a person's decision, so it records decider and decision_kind (when given) like every
  # other one (FR-009, verify of rework 3 F7)
  jq -c --arg h "$h" --argjson d "$(decider_json)" '. + {sha256: $h, at: (now | todate)} + $d' <<<"$p" | store_put autonomy || exit 1
  echo "autonomy granted by $RBY (sha256 ${h:0:12}) — the orchestrator decides what is none of the four kinds, recorded as --by orchestrator"
}
au_revoke() {
  decider_gate_person_only human:autonomy "autonomy revoke"
  if [ -f "$(store_dir)/autonomy.json" ]; then rm -f "$(store_dir)/autonomy.json" || die "ledger autonomy revoke: cannot remove the grant"; echo "autonomy revoked by $RBY — every decision is asked again"
  else echo "autonomy: no grant to revoke"; fi
}
autonomy_cmd() {
  local verb="${1:-}" sha="" p; [ $# -eq 0 ] || shift
  if [ "$verb" = classify ]; then [ $# -ge 1 ] || usage; au_classify "$@"; return $?; fi
  REVIEWED=0; RBY=""; DKIND=""
  while [ $# -gt 0 ]; do case "$1" in --sha) sha="${2:-}"; shift ;; --reviewed-by-human) REVIEWED=1 ;; --by) au_by "${2:-}"; shift ;;
    --decision-kind) DKIND="${2:-}"; shift ;; *) usage ;; esac; shift; done
  case "$verb" in
    preview) p=$(au_policy) || exit 1; jq . <<<"$p"; echo "sha256: $(am_sha "$p")" ;;
    show) au_show ;;
    grant) au_grant "$sha" ;;
    revoke) au_revoke ;;
    *) usage ;;
  esac
}
