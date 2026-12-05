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
 {"cmd":"kubectl get","options":["-n <ns>","-A","-l <sel>","-o wide|json|yaml|name","--tail <N>","-c <container>"],"args":"resource or pod names, never a secret resource (any letter case)"},
 {"cmd":"kubectl logs","options":["-n <ns>","-A","-l <sel>","-o wide|json|yaml|name","--tail <N>","-c <container>"],"args":"pod names"},
 {"cmd":"curl -I","options":["-I (required)","-s","-S","--max-time <N>"],"args":"one http(s)://<granted host|localhost|127.0.0.1>[:<port>][/<path>] URL, no userinfo"},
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
# The program names setup writes into sandbox.excludedCommands for each live hefesto root: dropped from `excluded`, so a
# helper-path change after an upgrade (a new plugin-cache folder) does not stale the grant.
AU_HELPER_RE='/hooks/(session-launch|lane-driver|ledger|pr-watch|status-board)[.]sh$'

# --- the preview a grant pins (D3, FR-002, FR-014) ----------------------------------------------------------------------
au_config() { # → orchestrate.autonomy as one JSON line ({} when absent); dies when the config file is not JSON
  local c; c=$(project_config) || { echo '{}'; return 0; }
  jq -ce '.orchestrate.autonomy // {}' "$c" 2>/dev/null || die "ledger autonomy: $c is not valid JSON"
}
au_validate() { # $1 orchestrate.autonomy → the normalised five keys as one line, or dies naming the key (FR-014)
  local out
  # shellcheck disable=SC2016  # a jq program
  out=$(jq -ce "$SCOPE_JQ_DEFS"'
    def at($k): "orchestrate.autonomy.\($k)";
    def pats($k): if type != "array" then error("\(at($k)) must be a list of command patterns (got \(type))")
      elif any(.[]; cmd_ok | not) then error("\(at($k)): \(map(select(cmd_ok | not)) | .[0] | tojson) is not a plain command pattern (one line, no shell or interpreter wrapper, no -c, no * in the program name, no hefesto helper)")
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
      else {kinds_add: (.kinds_add // [] | kadd), hosts: (.hosts // [] | hosts), reversible: (.reversible // [] | pats("reversible")),
            channels: (.channels // [] | pats("channels")), read_paths: (.read_paths // [] | rpaths)} end end' <<<"$1" 2>&1) \
    || die "ledger autonomy preview: ${out#jq: error*: }"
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
  local f
  # each step ends 0: ledger.sh runs under pipefail, so a last file that is absent (`[ -f ] && …` → 1) failed the whole
  # pipeline and au_policy exited 1 with no message (first smoke run, 2026-12-05); an unreadable file is skipped
  { for f in "$1/.claude/settings.json" "$1/.claude/settings.local.json" "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json"; do
      [ ! -f "$f" ] || jq -c . "$f" 2>/dev/null || :; done; } \
    | jq -sc --arg re "$AU_HELPER_RE" --arg r1 "$(dirname "$HERE")/" --arg r2 "$HOME/.claude-framework/hooks/" '
        [.[] | objects | .sandbox.excludedCommands // [] | .[] | strings | split(" ")[0] | select(length > 0)
         | select((test($re) or startswith($r1) or startswith($r2)) | not)] | unique'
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
  jq -c --argjson r "$AU_READS" --argjson t "$AU_TESTS" --argjson b "$br" --argjson x "$ex" \
    '{kinds: [1, 2, 3, 4]} + . + {reads: $r, tests: $t, branches: $b, excluded: $x}' <<<"$pol"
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
  # compatibility (as person_gate): from a real terminal, --reviewed-by-human alone records the login
  [ -z "$RBY" ] && [ "$REVIEWED" = 1 ] && [ -t 0 ] && RBY="${USER:-$(id -un 2>/dev/null)}"
  [ "$(printf '%s' "$RBY" | tr '[:upper:]' '[:lower:]')" != orchestrator ] \
    || die "ledger $2 ${ID:-}: 'orchestrator' is not a person's name — the person's form is --reviewed-by-human --by <your name>; the delegated form is --by orchestrator alone"
  au_person_name_ok "$RBY" || die "ledger $2 ${ID:-}: $1 needs --reviewed-by-human --by <your name> — a person answers its permission prompt; never allowlist the --reviewed-by-human form"
  [ -z "${DKIND:-}" ] || [[ "$DKIND" =~ ^([1-4]|[a-z][a-z0-9_-]{0,31})$ ]] || die "ledger $2 ${ID:-}: --decision-kind must be 1-4 or an added kind's name (got '$DKIND')"
  DECIDER=person; AU_CLASS=""
}
decider_gate_person_only() { # $1 kind, $2 the command — drop|fold|supersede|reopen, plan approval, autonomy grant|revoke
  REVIEWED="${REVIEWED:-0}"; RBY="${RBY:-}"   # the caller's parsed form (set -u: a caller that parsed neither still gets a refusal)
  am_not_worker "$2"; au_lane_ok "$2"
  [ "$REVIEWED" = 1 ] || [ "$RBY" != orchestrator ] || die "ledger $2 ${ID:-}: kind 4: $2 is person-only — ask the person in a form (--reviewed-by-human --by <their name>)"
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
  local c rc; c=$(au_classify "$2" "${@:3}"); rc=$?
  # a positive gate (D2, NR-005): exit 0 AND a delegable line; a crashed or empty classifier refuses
  [ "$rc" -eq 0 ] && [[ "$c" =~ ^delegable:[a-z-]+$ ]] \
    || die "ledger $2 ${ID:-}: ${c:-kind 4: unclassified (classifier exit $rc)} — ask the person in a form"
  DECIDER=orchestrator; AU_CLASS="${c#delegable:}"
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
au_classify() { # $1 the subcommand ("op close" may come as one word), then its arguments → one line; rc 0 / 3 / 1
  local sub="${1:-}"; [ $# -eq 0 ] || shift
  case "$sub" in "op close"|"op drop") set -- "${sub#op }" "$@"; sub=op ;; esac
  case "$sub" in
    unblock) au_classify_unblock "$@" ;;
    record) au_classify_record "$@" ;;
    revise) au_classify_revise "$@" ;;
    op) au_classify_op "$@" ;;
    approve|answer) au_line "kind 4: unclassified — $sub is asked until its classifier lands" ;;   # phase B (FR-005..FR-007)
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
  jq -c --arg h "$h" --arg by "$RBY" '. + {sha256: $h, by: $by, at: (now | todate)}' <<<"$p" | store_put autonomy || exit 1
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
  while [ $# -gt 0 ]; do case "$1" in --sha) sha="${2:-}"; shift ;; --reviewed-by-human) REVIEWED=1 ;; --by) RBY="${2:-}"; shift ;;
    --decision-kind) DKIND="${2:-}"; shift ;; *) usage ;; esac; shift; done
  case "$verb" in
    preview) p=$(au_policy) || exit 1; jq . <<<"$p"; echo "sha256: $(am_sha "$p")" ;;
    show) au_show ;;
    grant) au_grant "$sha" ;;
    revoke) au_revoke ;;
    *) usage ;;
  esac
}
