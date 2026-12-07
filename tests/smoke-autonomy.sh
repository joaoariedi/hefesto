# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs are single-quoted on purpose
#
# autonomy-policy (HEF-61) smoke checks, part 21: who decides. The person decides four kinds — architecture/security,
# task kind/priority, promotions, dangerous steps — and the orchestrator the rest, recorded as `--by orchestrator`,
# under a standing grant the person signs once (`ledger.sh autonomy preview|grant|revoke|show|classify`).
#
# SOURCED by tests/smoke.sh, never run on its own. Self-contained: a fixture board (a tasks-repo board whose
# integration branch dev holds a merged feature branch), entries written straight into its ledger, fake lane session
# records, the real ledger.sh. Every assertion reads the ledger's exit code, its entry and store files, or the rule
# matcher over setup's own lists — never model output. Part 21s (tests/smoke-autonomy-security.sh) reuses the helpers.
#
# Phase order (tasks.md): the grant, the classifier dispatch and the person-only gates land first (T004, T005); the call
# sites (answer, revise, approve, op close|drop, unblock --merge-sha, record --rfc, the lifecycle verbs) are wired by
# T006–T009, and setup's lists by T011. Blocks marked "call sites" stay red until those land.

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] || ! declare -F ok bad head_ sld >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-autonomy.sh: source it from tests/smoke.sh (needs REPO, SMOKE_HOME as HOME, ok, bad, head_, sld)"
  else echo "tests/smoke-autonomy.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

# --- the fixture -------------------------------------------------------------------------------------------------------
au_t="$(cd "$(mktemp -d)" && pwd -P)"
AU_POL='{"hosts": ["app1"], "reversible": ["make deploy-dev"], "channels": ["tg-queue send release-notes-42"], "read_paths": ["/var/log/app"]}'
AU_BR='{"integration": "dev", "environments": ["dev", "stg", "main"]}'
AU_CFGDIR="$au_t/profile"; mkdir -p "$AU_CFGDIR"   # CLAUDE_CONFIG_DIR: the user-level settings au_policy reads — never the person's
AU_ENV=""   # NAME=value words for the next ledger call: a worker (HEFESTO_WORKER=1) or a lane (CLAUDE_CODE_SESSION_ID=…)
RF="$au_t/reason.md"; printf 'the reason, as a person or the orchestrator wrote it\n' > "$RF"
au_fail=0
au_g() { git -C "$AU_W" -c user.email=t@t -c user.name=t "$@"; }
au_cfg() { # au_cfg <orchestrate.autonomy JSON | -> [branches JSON] → the board config (tasks-repo: record --rfc and --body-from-board read items)
  jq -n --arg a "$1" --argjson b "${2:-$AU_BR}" '{source: "tasks-repo", root: "tasks", name: "app", branches: $b}
    + (if $a == "-" then {} else {orchestrate: {autonomy: ($a | fromjson)}} end)' > "$AU_W/.claude/project-status.json"
}
au_sessions() { # the fake session records: the deployer stage lane and the orchestrator lane of a --lanes project
  local d="$HOME/.cache/hefesto/sessions"; mkdir -p "$d"
  jq -nc --arg l "$AU_LD" '{title: "repo-deployer", role: "deploy", name: "deployer", lanes: true, worker: false, ledger: $l, excluded: ["journalctl *"]}' > "$d/sid-au-deployer-0001.json"
  jq -nc --arg l "$AU_LD" '{title: "repo-orchestrator", role: "orchestrator", name: "orchestrator", lanes: true, worker: false, ledger: $l, excluded: []}' > "$d/sid-au-orchestrator-0001.json"
}
au_fixture() { # au_fixture <name> → AU_W, AU_LD, AU_ST, AU_M (dev's merge of feat), AU_SIDE (a commit in no environment)
  AU_W="$au_t/$1"; git init -q -b main "$AU_W" || return 1
  au_g commit -q --allow-empty -m init && au_g branch dev && au_g checkout -q -b feat && au_g commit -q --allow-empty -m feat \
    && au_g checkout -q -b side main && au_g commit -q --allow-empty -m side && au_g checkout -q dev \
    && au_g merge -q --no-ff -m "Merge feat" feat && au_g checkout -q main || return 1
  AU_M="$(git -C "$AU_W" rev-parse dev)"; AU_SIDE="$(git -C "$AU_W" rev-parse side)"
  mkdir -p "$AU_W/.claude" "$AU_W/tasks" "$AU_W/docs/rfcs"
  printf '# TODO\n\n## HEF-11 — an RFC item\nrfc: docs/rfcs/HEF-11.md\n\n## HEF-21 — an RFC item, a kind change\nrfc: docs/rfcs/HEF-21.md\n\n## HEF-22 — person-only records\nrfc: docs/rfcs/HEF-21.md\n' > "$AU_W/tasks/TODO.md"
  for au_c in DOING DONE BACKLOG; do printf '# %s\n' "$au_c" > "$AU_W/tasks/$au_c.md"; done
  printf '# RFC HEF-11\nthe idea\n' > "$AU_W/docs/rfcs/HEF-11.md"; printf '# RFC HEF-21\nthe other idea\n' > "$AU_W/docs/rfcs/HEF-21.md"
  au_cfg "$AU_POL"; AU_LD="$(sld "$AU_W")"; mkdir -p "$AU_LD"
  AU_ST="$HOME/.cache/hefesto/approvals/$(basename "$AU_LD")"; au_sessions
}
au_lg() { # au_lg <ledger args…> — the real ledger.sh in the fixture, as a terminal runs it; AU_ENV makes it a worker or a lane
  # shellcheck disable=SC2086  # AU_ENV holds NAME=value words on purpose
  (cd "$AU_W" && env CLAUDE_CONFIG_DIR="$AU_CFGDIR" $AU_ENV bash "${AU_LG:-$REPO/hooks/ledger.sh}" "$@" </dev/null)
}
au_entry() { # au_entry <id> [jq filter] — an entry written straight into the fixture's ledger
  jq -n --arg id "$1" '{id: $id, item_kind: "feature", phase: "implement", owner: null, branch: null, worktree: null, pr: null, prs: [],
    verdicts: [], blocked_on: null, events: [], runs: [], attempts: 0, source: {kind: "tasks-repo", ref: "TODO#\($id)", url: null, body_sha256: null}}' \
    | jq "${2:-.}" > "$AU_LD/$1.json"
}
au_block() { printf '.blocked_on = {kind: "%s", since: "2026-12-05T00:00:00Z", question_path: null}' "$1"; }   # a jq filter
au_args() { eval "AU_ARGS=($1)"; }   # a row's line → AU_ARGS: its $variables expanded, split as a shell splits it
au_ledger_ok() { # au_ledger_ok '<ledger args>' [label] → the call must pass; AU_O holds its output
  au_args "$1"; AU_O="$(au_lg "${AU_ARGS[@]}" 2>&1)" && return 0
  bad "${2:-$1}: must pass — got: $(head -c 300 <<<"$AU_O")"; au_fail=1; return 1
}
au_ledger_fails() { # au_ledger_fails '<ledger args>' '<text the refusal names>' [label]
  au_args "$1"; AU_O="$(au_lg "${AU_ARGS[@]}" 2>&1)" && { bad "${3:-$1}: must be refused — it passed: $(head -c 200 <<<"$AU_O")"; au_fail=1; return 1; }
  grep -qF -- "$2" <<<"$AU_O" && return 0
  bad "${3:-$1}: the refusal must name '$2' — got: $(head -c 300 <<<"$AU_O")"; au_fail=1; return 1
}
au_sums() { local f; for f in "$@"; do printf '%s ' "$(cksum 2>/dev/null < "$f" || echo absent)"; done; }
au_refused() { # au_refused <label> <env words | -> '<ledger args>' [file…] — refused, and every file byte-identical (or still absent)
  local l="$1" ev="$2" line="$3" s0; shift 3; [ "$ev" != - ] || ev=""
  s0="$(au_sums "$@")"; au_args "$line"
  AU_O="$(AU_ENV="$ev" au_lg "${AU_ARGS[@]}" 2>&1)" && { bad "$l: must be refused — it passed: $(head -c 200 <<<"$AU_O")"; au_fail=1; return 1; }
  [ "$(au_sums "$@")" = "$s0" ] || { bad "$l: a refused form must write nothing — a file changed"; au_fail=1; return 1; }
}
au_no_store() { [ ! -f "$AU_ST/$1.json" ] || { bad "no approval may be stored for $1 — found $(head -c 200 "$AU_ST/$1.json")"; au_fail=1; }; }
au_grant() { # → the person's grant of the current preview (its sha, then grant); 1 when either step fails
  local o s; o="$(au_lg autonomy preview 2>&1)" || { bad "autonomy preview must pass before a grant — got: $(head -c 300 <<<"$o")"; au_fail=1; return 1; }
  s="$(sed -n 's/^sha256: //p' <<<"$o")"; AU_S12="${s:0:12}"
  au_ledger_ok "autonomy grant --sha $AU_S12 --reviewed-by-human --by Ana" "the grant of the current preview"
}
au_draft() { # au_draft <OP-n> --to <lane> --commands '<cmd>' [--commands …] [--irreversible] [--kind k] → AU_AID, AU_S (its sha256)
  local id="$1" to="" cs='[]' ir=false k=null f o; shift
  while [ $# -gt 0 ]; do case "$1" in --to) to="$2"; shift ;; --commands) cs="$(jq -c --arg c "$2" '. + [$c]' <<<"$cs")"; shift ;;
    --irreversible) ir=true ;; --kind) k="\"$2\""; shift ;; esac; shift; done
  [ -f "$AU_LD/$id.json" ] || au_entry "$id" '.item_kind = "op" | .phase = "queued" | .source = {kind: "op", ref: "an op", url: null, body_sha256: null}'
  f="$au_t/scope-$id.json"
  jq -n --argjson c "$cs" --argjson ir "$ir" --argjson k "$k" '{title: "readlogs", steps: ["run the commands"], commands: $c, irreversible: $ir, kind: $k}' > "$f"
  o="$(au_lg request "$id" --to "$to" --scope-file "$f" 2>&1)" || { bad "au_draft $id: request failed — $(head -c 200 <<<"$o")"; au_fail=1; return 1; }
  AU_AID="${o%% *}"
  # shellcheck disable=SC2034  # read by part 21s (tests/smoke-autonomy-security.sh, its approve rows)
  AU_S="$(jq -r .sha256 "$AU_LD/actions/$AU_AID.json")"
}
au_take() { # au_take <aid> <lane> — the lane takes the approved action (its session record)
  local o; o="$(AU_ENV="CLAUDE_CODE_SESSION_ID=sid-au-$2-0001" au_lg action take "$1" 2>&1)" || { bad "the $2 lane must take $1 — got: $(head -c 200 <<<"$o")"; au_fail=1; return 1; }
}
au_guard() { # au_guard <lane> '<command>' <allow|noallow> — lane-guard.sh's decision on the command in that lane (run-time rows)
  local o got
  o="$(jq -nc --arg c "$2" --arg s "sid-au-$1-0001" --arg d "$AU_W" '{tool_name: "Bash", tool_input: {command: $c}, session_id: $s, cwd: $d}' | bash "$REPO/hooks/lane-guard.sh" 2>/dev/null)"
  [ -n "$o" ] || o='{}'; got="$(jq -r '.hookSpecificOutput.permissionDecision // "none"' <<<"$o" 2>/dev/null)"
  case "$3:$got" in allow:allow) ;; noallow:allow) bad "lane-guard ($1) must not allow '$2' (autonomy-policy/FR-011)"; au_fail=1 ;;
    noallow:*) ;; *) bad "lane-guard ($1) must allow '$2', got $got (autonomy-policy/FR-011)"; au_fail=1 ;; esac
}
# The rule matcher over setup's own lists (SC-001, SC-002): the grammar tests/smoke-signatures.sh documents, and a flag
# entry rendered `<all words but the last> * <last word>*` (plan Sketch 6) — the lists are read from hefesto-setup.sh.
au_rule_match() { # $1 the rule's inside, $2 a command → 0 when it matches
  local p="$1" c="$2" g="" part
  if [ "${p%:\*}" != "$p" ]; then p="${p%:\*}"; [ "$c" = "$p" ] || [ "${c#"$p "}" != "$c" ]; return; fi
  while [ -n "$p" ]; do part="${p%%\**}"; g="$g$(printf '%q' "$part")"; [ "$part" = "$p" ] && break; g="$g*"; p="${p#*\*}"; [ -n "$p" ] || break; done
  eval "[[ \$c == $g ]]"
}
au_rules() { # → the signature ask rules setup writes for $REPO/hooks, one per line
  # shellcheck disable=SC2034  # emptied before the eval of setup's lists, which fills all five; two are read here
  ( LEDGER_SIGN_WHOLE=(); LEDGER_SIGN_FLAG=(); LEDGER_LAUNCHER=(); LEDGER_ALLOW=(); LEDGER_ALLOW_EXACT=()
    eval "$(sed -n '/^LEDGER_SIGN_WHOLE=/,/^LEDGER_ALLOW_EXACT=/p' "$REPO/hooks/hefesto-setup.sh")"
    for s in "${LEDGER_SIGN_WHOLE[@]}"; do printf '%s/ledger.sh %s:*\n' "$REPO/hooks" "$s"; done
    for s in "${LEDGER_SIGN_FLAG[@]}"; do printf '%s/ledger.sh %s * %s*\n' "$REPO/hooks" "${s% *}" "${s##* }"; done )
}
au_asks() { local r; while IFS= read -r r; do au_rule_match "$r" "$1" && return 0; done < <(au_rules); return 1; }
au_row() { # au_row <delegable | kind N> '<ledger args>' — SC-001's three checks: the rule matcher, the ledger, the record
  local want="$1" line="$2" id f s0 cmd
  au_args "$line"; cmd="$REPO/hooks/ledger.sh ${AU_ARGS[*]}"; id="${AU_ARGS[1]}"; [ "${AU_ARGS[0]}" != op ] || id="${AU_ARGS[2]}"
  f="$AU_LD/$id.json"; [ "${AU_ARGS[0]}" != approve ] || f="$AU_ST/$id.json"   # approve: its record is the approval in the store
  s0="$(au_sums "$f")"; { cat "$f" 2>/dev/null || echo null; } > "$au_t/row0.json"   # the file before: what the call wrote is what changed
  if [ "$want" = delegable ]; then
    ! au_asks "$cmd" || { bad "$line: a delegated form must match no ask rule — no dialog (SC-001, autonomy-policy/FR-010)"; au_fail=1; }
    au_ledger_ok "$line" "$line (delegated, autonomy-policy/FR-008)" || return 0
    # SC-004 on EVERY record the call wrote (code review F23: "any one" let an event with no decider pass) — each object,
    # the file's root included, that is new or changed and carries at or sha256: the answers/revisions row, outcome, the
    # merge stamps, the events it appended, source.rfc, the approval in the store
    jq -e --arg u "${USER:-$(id -un 2>/dev/null)}" --slurpfile b "$au_t/row0.json" '. as $a | [path(.. | objects) as $p | $a | getpath($p) | select((has("at") or has("sha256")) and . != (try ($b[0] | getpath($p)) catch null))] as $w
      | ($w | length > 0) and all($w[]; .by? == "orchestrator" and .decider? == "orchestrator") and ([.. | objects | select(.by_person? == $u)] | length == 0)' "$f" >/dev/null 2>&1 \
      || { bad "$line: every record it wrote must carry by and decider orchestrator, and no by_person from \$USER (SC-004, autonomy-policy/FR-009) — got $(jq -c '[.. | objects | select(has("at") or has("sha256"))] | .[-3:]' "$f" 2>&1 | head -c 400)"; au_fail=1; }
  else
    au_asks "${cmd/--by orchestrator/--reviewed-by-human --by Ana}" || { bad "$line: the person's form must match an ask rule — a dialog (SC-002, autonomy-policy/FR-010)"; au_fail=1; }
    au_ledger_fails "$line" "$want" "$line (refused delegated, autonomy-policy/FR-001)" || return 0
    [ "$(au_sums "$f")" = "$s0" ] || { bad "$line: a refused delegated form must write nothing (autonomy-policy/FR-001)"; au_fail=1; }
  fi
}

au_fixture p14 || bad "the autonomy fixture board could not be built (git)"

# --- FR-002 / FR-014: the preview ------------------------------------------------------------------------------------
# autonomy-policy/FR-002 autonomy-policy/FR-014
head_ "Autonomy: the preview pins the policy, the fixed tables, the branch models and the sandbox exclusions (HEF-61)"
au_fail=0
AU_O="$(au_lg autonomy preview 2>&1)"; au_pj="$(sed '/^sha256: /d' <<<"$AU_O")"
{ jq -e '.kinds == [1, 2, 3, 4] and .kinds_add == [] and .hosts == ["app1"] and .reversible == ["make deploy-dev"]
    and .channels == ["tg-queue send release-notes-42"] and .read_paths == ["/var/log/app"] and (.reads | length) > 0 and (.tests | length) > 0
    and .branches["."].final == "main" and .branches["."].environments == ["dev", "stg", "main"]
    and (.branches["."].protected | any(. == "main") and any(. == "stg")) and .excluded["."] == []' <<<"$au_pj" >/dev/null 2>&1 \
  && grep -qE '^sha256: [0-9a-f]{64}$' <<<"$AU_O"; } \
  || { bad "autonomy preview must print the four kinds, the five keys, reads, tests, each repo's branch model and exclusions, and its sha256 (autonomy-policy/FR-002) — got: $(head -c 400 <<<"$AU_O")"; au_fail=1; }
au_cfg -; AU_O="$(au_lg autonomy preview 2>&1)"
jq -e '.hosts == [] and .reversible == [] and .channels == [] and .read_paths == [] and .kinds_add == []' <<<"$(sed '/^sha256: /d' <<<"$AU_O")" >/dev/null 2>&1 \
  || { bad "with no orchestrate.autonomy the preview must still resolve, every list empty (autonomy-policy/FR-002) — got: $(head -c 300 <<<"$AU_O")"; au_fail=1; }
au_cfg "$AU_POL"
[ "$au_fail" -eq 0 ] && ok "autonomy preview: four fixed kinds, the five keys, the fixed reads/tests tables, each repo's branch model and exclusions, sha256 (autonomy-policy/FR-002)"

# autonomy-policy/FR-014
head_ "Autonomy: a malformed orchestrate.autonomy is refused naming the key (HEF-61)"
au_fail=0
while IFS='|' read -r au_bad au_need; do
  au_cfg "$au_bad"
  au_ledger_fails "autonomy preview" "$au_need" "autonomy preview with orchestrate.autonomy = $au_bad (autonomy-policy/FR-014)"
done <<'EOF'
"x"|orchestrate.autonomy must be an object
{"hosts": "app1"}|orchestrate.autonomy.hosts
{"hosts": ["app 1"]}|orchestrate.autonomy.hosts
{"foo": []}|orchestrate.autonomy.foo
{"kinds_remove": [3]}|orchestrate.autonomy.kinds_remove
{"reversible": ["sh -c make"]}|orchestrate.autonomy.reversible
{"channels": "tg-queue send *"}|orchestrate.autonomy.channels
{"kinds_add": [{"name": "billing", "match": ["bash -c x"]}]}|orchestrate.autonomy.kinds_add
{"kinds_add": [{"name": "none", "match": ["stripe *"]}]}|orchestrate.autonomy.kinds_add
{"read_paths": ["var/log/app"]}|orchestrate.autonomy.read_paths
{"read_paths": ["/var/log/../etc"]}|orchestrate.autonomy.read_paths
{"read_paths": ["/var//log"]}|orchestrate.autonomy.read_paths
{"read_paths": ["/var/log/./app"]}|orchestrate.autonomy.read_paths
EOF
au_cfg '{"kinds_remove": [3]}'; au_ledger_fails "autonomy preview" "follow-up" "kinds_remove must be refused as deferred to a follow-up (autonomy-policy/FR-014)"
au_ledger_fails "autonomy grant --sha 0123456789ab --reviewed-by-human --by Ana" "orchestrate.autonomy.kinds_remove" "a grant over a malformed policy (autonomy-policy/FR-014)"
au_no_store autonomy
au_cfg '{"kinds_add": [{"name": "billing", "match": ["stripe *"]}], "hosts": ["app1"]}'
jq -e '.kinds_add == [{name: "billing", match: ["stripe *"]}] and .kinds == [1, 2, 3, 4]' <<<"$(au_lg autonomy preview 2>/dev/null | sed '/^sha256: /d')" >/dev/null 2>&1 \
  || { bad "a well-formed kinds_add must be pinned in the preview beside the four fixed kinds (autonomy-policy/FR-014)"; au_fail=1; }
au_cfg "$AU_POL"
[ "$au_fail" -eq 0 ] && ok "a wrong type, an unknown key, kinds_remove, a pattern failing cmd_ok and a bad read_paths entry are each refused naming the key; nothing is granted (autonomy-policy/FR-014)"

# --- FR-002 / FR-003: grant, show, revoke ----------------------------------------------------------------------------
# autonomy-policy/FR-002 autonomy-policy/FR-003 autonomy-policy/FR-001
head_ "Autonomy: the grant is the person's, pinned to the preview's sha256; show and revoke (HEF-61)"
au_fail=0
au_ledger_fails "autonomy show" "no grant" "autonomy show with no grant must exit 1 (autonomy-policy/FR-002)"
AU_O="$(au_lg autonomy preview 2>&1)"; au_s="$(sed -n 's/^sha256: //p' <<<"$AU_O")"; AU_S12="${au_s:0:12}"
au_ledger_fails "autonomy grant --sha 0123456789ab --reviewed-by-human --by Ana" "not the preview's sha256" "a grant with a wrong sha (autonomy-policy/FR-002)"
au_ledger_fails "autonomy grant --sha $AU_S12 --by orchestrator" "person-only" "autonomy grant --by orchestrator (autonomy-policy/FR-001)"
au_ledger_fails "autonomy grant --sha $AU_S12 --reviewed-by-human --by orchestrator" "not a person's name" "autonomy grant --reviewed-by-human --by orchestrator (autonomy-policy/FR-001)"
au_ledger_fails "autonomy grant --sha $AU_S12 --by Ana" "--reviewed-by-human" "autonomy grant with a name and no flag (autonomy-policy/FR-001)"
au_ledger_fails "autonomy grant --sha $AU_S12" "--reviewed-by-human" "autonomy grant with neither form (autonomy-policy/FR-001)"
au_no_store autonomy
au_ledger_ok "autonomy grant --sha $AU_S12 --reviewed-by-human --by Ana --decision-kind 1" "the person's grant (autonomy-policy/FR-002)"
# verify of rework 3 F7: the grant is a decision, so it records decider person and the decision_kind given (FR-009)
jq -e --arg s "$au_s" '.sha256 == $s and .by == "Ana" and .decider == "person" and .decision_kind == "1" and .hosts == ["app1"] and (.branches | has(".")) and (.at | length) > 0' "$AU_ST/autonomy.json" >/dev/null 2>&1 \
  || { bad "the grant must store the preview with its sha256, the name, decider person, the decision_kind and the time (autonomy-policy/FR-002, FR-009) — got $(head -c 300 "$AU_ST/autonomy.json" 2>&1)"; au_fail=1; }
au_o="$(au_lg autonomy show 2>&1)"
{ grep -qF '"by": "Ana"' <<<"$au_o" && grep -qF 'matches the current policy' <<<"$au_o"; } \
  || { bad "autonomy show must print the grant and say it matches (autonomy-policy/FR-002, FR-003) — got: $(head -c 300 <<<"$au_o")"; au_fail=1; }
au_ledger_fails "autonomy revoke --by orchestrator" "person-only" "autonomy revoke --by orchestrator (autonomy-policy/FR-001)"
[ -f "$AU_ST/autonomy.json" ] || { bad "a refused revoke must keep the grant (autonomy-policy/FR-002)"; au_fail=1; }
au_ledger_ok "autonomy revoke --reviewed-by-human --by Ana" "the person's revoke (autonomy-policy/FR-002)"
au_no_store autonomy
au_ledger_fails "autonomy show" "no grant" "autonomy show after the revoke (autonomy-policy/FR-002)"
[ "$au_fail" -eq 0 ] && ok "grant needs the preview's sha and the person's form (never orchestrator); show prints it and whether it matches; revoke removes it; show exits 1 without one (autonomy-policy/FR-002)"

# --- FR-004 / FR-008: the classifier dispatch -------------------------------------------------------------------------
# autonomy-policy/FR-004 autonomy-policy/FR-008
head_ "Autonomy: autonomy classify — delegable:<class> exit 0, kind <n> exit 3, an internal error exit 1 (HEF-61)"
au_fail=0
au_entry OP-4 '.item_kind = "op" | .phase = "queued"'; au_entry HEF-12
printf '{not json' > "$AU_LD/OP-9.json"
while IFS='|' read -r au_rc au_need au_line; do
  au_args "$au_line"; au_o="$(au_lg autonomy classify "${AU_ARGS[@]}" 2>&1)"; au_r=$?
  [ "$au_r" = "$au_rc" ] && grep -qF -- "$au_need" <<<"$au_o" && [ "$(wc -l <<<"$au_o" | tr -d ' ')" = 1 ] \
    || { bad "autonomy classify $au_line must print one line naming '$au_need' and exit $au_rc — got $au_r: $(head -c 200 <<<"$au_o") (autonomy-policy/FR-004)"; au_fail=1; }
  [ "$au_r" != 0 ] || [[ "$au_o" =~ ^delegable:[a-z-]+$ ]] || { bad "a delegable answer must be exactly delegable:<class> — got '$au_o' (autonomy-policy/FR-004)"; au_fail=1; }
done <<'EOF'
0|delegable:merge-record|unblock HEF-9 --merge-sha abc1234 --by orchestrator
3|kind 4|unblock HEF-9 --by orchestrator
3|kind 4|unblock HEF-9 --merge-sha abc1234 --branch x --by orchestrator
3|kind 4: unclassified — no entry|record HEF-11 --rfc --by orchestrator
3|kind 4|record HEF-11 --rfc --item-kind incident --by orchestrator
3|person-only|record HEF-11 --rfc --body-file f --by orchestrator
3|person-only|record HEF-11 --body-from-board --by orchestrator
3|kind 4|record HEF-11 --rfc --worktree w --by orchestrator
0|delegable:rework|revise HEF-13 --file f --by orchestrator
3|kind 4|revise HEF-13 --file f --extra x --by orchestrator
0|delegable:owned-op|op close OP-4 --outcome-file f --by orchestrator
0|delegable:owned-op|op drop OP-4 --reason-file f --by orchestrator
3|not an op entry|op close HEF-12 --outcome-file f --by orchestrator
3|kind 4: unclassified|approve OP-4-A1 --sha s --to deployer --title t --by orchestrator
3|kind 4: unclassified|answer HEF-13 --file f --by orchestrator
3|drop is person-only|drop HEF-12 --reason-file f --by orchestrator
3|fold is person-only|fold HEF-12 --into HEF-14 --reason-file f --by orchestrator
3|supersede is person-only|supersede HEF-12 --with HEF-14 --reason-file f --by orchestrator
3|reopen is person-only|reopen HEF-10 --reason-file f --by orchestrator
3|kind 4: unclassified|merge-auto grant --sha 0123456789ab
EOF
au_o="$(au_lg autonomy classify op close OP-9 --outcome-file f 2>&1)"; au_r=$?
[ "$au_r" = 1 ] || { bad "a classifier arm that cannot read its input must exit 1, never 0 or 3 — got $au_r: $(head -c 200 <<<"$au_o") (autonomy-policy/FR-004)"; au_fail=1; }
au_lg autonomy classify >/dev/null 2>&1; [ $? = 2 ] || { bad "autonomy classify with no subcommand is a usage error, exit 2 (autonomy-policy/FR-004)"; au_fail=1; }
rm -f "$AU_LD/OP-9.json"
[ "$au_fail" -eq 0 ] && ok "classify: merge-record, rfc, rework and owned-op exit 0; the person-only verbs, approve of an action that does not exist, answer (until its classifier), a stray flag or an item for op exit 3; an unreadable input exits 1 (autonomy-policy/FR-004, FR-008)"

# --- call sites (T006–T009, T011): the measured mix, delegated and person-only ------------------------------------------
# autonomy-policy/FR-001 autonomy-policy/FR-008 autonomy-policy/FR-009 autonomy-policy/FR-010
head_ "Autonomy: the bookkeeping mix — delegated with no dialog and recorded as the orchestrator; person-only refused (HEF-61, call sites)"
au_fail=0
au_entry HEF-12; au_entry HEF-13 ".phase = \"plan-review\" | $(au_block human:plan-approval)"
au_entry OP-5 '.item_kind = "op" | .phase = "queued"'; au_entry OP-4 '.item_kind = "op" | .phase = "queued"'
# HEF-9: a recorded PR that gh (a fake: MERGED, head feat, dev's merge commit) verifies — a delegated merge-record on an
# unverified merge is kind 3 since code review F11 (tests/smoke-autonomy-security.sh has that row)
au_entry HEF-9 ".phase = \"pr\" | .branch = \"feat\" | .pr = {url: \"https://github.com/acme/app/pull/9\"} | .prs = [.pr] | $(au_block human:merge)"; au_entry HEF-11
printf '#!/bin/sh\necho "MERGED feat %s"\n' "$AU_M" > "$au_t/gh-merged"; chmod +x "$au_t/gh-merged"; AU_ENV="HEFESTO_GH_BIN=$au_t/gh-merged"
# HEF-10: a merged item whose recorded merge commit is dev's (reopen's merge evidence)
jq -n --arg m "$AU_M" '{id: "HEF-10", item_kind: "feature", phase: "merged", owner: null, branch: "feat", worktree: null,
  pr: {url: null, merge_sha: $m}, prs: [{url: null, merge_sha: $m}], verdicts: [], blocked_on: null, events: [], runs: [], attempts: 0,
  source: {kind: "tasks-repo", ref: "TODO#HEF-10", url: null, body_sha256: null}}' > "$AU_LD/HEF-10.json"
au_grant
while IFS='|' read -r au_want au_line; do au_row "$au_want" "$au_line"; done <<'EOF'
kind 4|drop HEF-12 --reason-file $RF --by orchestrator
kind 4|reopen HEF-10 --reason-file $RF --by orchestrator
delegable|revise HEF-13 --file $RF --by orchestrator
delegable|op drop OP-5 --reason-file $RF --by orchestrator
delegable|op close OP-4 --outcome-file $RF --by orchestrator
delegable|unblock HEF-9 --merge-sha $AU_M --by orchestrator
delegable|record HEF-11 --rfc --by orchestrator
kind 4|record HEF-11 --body-from-board --by orchestrator
EOF
AU_ENV=""
jq -e '.revisions[-1] | .by == "orchestrator" and .decider == "orchestrator" and .autonomy_class == "rework"' "$AU_LD/HEF-13.json" >/dev/null 2>&1 \
  || { bad "a delegated revise records by, decider orchestrator and autonomy_class rework (autonomy-policy/FR-009) — got $(jq -c '.revisions[-1:]' "$AU_LD/HEF-13.json" 2>&1)"; au_fail=1; }
jq -e '.outcome | .by == "orchestrator" and .decider == "orchestrator" and (has("by_person") | not)' "$AU_LD/OP-5.json" >/dev/null 2>&1 \
  || { bad "a delegated op drop records by and decider orchestrator, never by_person (autonomy-policy/FR-009) — got $(jq -c .outcome "$AU_LD/OP-5.json" 2>&1)"; au_fail=1; }
[ "$au_fail" -eq 0 ] && ok "the mix: revise, op close|drop, unblock --merge-sha and record --rfc delegated with no dialog, recorded by and decider orchestrator; drop, reopen and record --body-from-board refused naming kind 4, their person forms asked (autonomy-policy/FR-008, FR-009, FR-010)"

# --- FR-005 / FR-006 / FR-015: the approve mix (plan Sketch 9) — each scope drafted by the real ledger, then approved
# with --by orchestrator through it, and checked three times by au_row (the rule matcher, the ledger, the record) -------
# autonomy-policy/FR-005 autonomy-policy/FR-006 autonomy-policy/FR-015 autonomy-policy/FR-009 autonomy-policy/FR-010
head_ "Autonomy: the approve mix — read, test, reversible and channel scopes delegated with no dialog; promotions kind 3; irreversible, unmatched and added kinds asked (HEF-61, Sketch 9)"
au_fail=0; au_mn=0
au_amix() { # au_amix <delegable:<class> | kind …> <au_draft options…> — a fresh op and action, approved --by orchestrator via au_row
  local want="$1" cls=""; shift; au_mn=$((au_mn + 1))
  au_draft "OP-$((60 + au_mn))" --to deployer "$@" || return 0
  case "$want" in delegable:*) cls="${want#delegable:}"; want=delegable ;; esac
  au_row "$want" "approve $AU_AID --sha $AU_S --to deployer --title readlogs --by orchestrator"
  [ -z "$cls" ] || jq -e --arg c "$cls" '.autonomy_class == $c and .decider == "orchestrator" and .by == "orchestrator"' "$AU_ST/$AU_AID.json" >/dev/null 2>&1 \
    || { bad "approve [$*]: the approval records autonomy_class $cls, by and decider orchestrator (autonomy-policy/FR-009) — got $(head -c 300 "$AU_ST/$AU_AID.json" 2>&1)"; au_fail=1; }
  [ -z "$cls" ] || jq -e --arg c "$cls" '.status == "approved" and .approved_by == "orchestrator" and .decider == "orchestrator" and .autonomy_class == $c' "$AU_LD/actions/$AU_AID.json" >/dev/null 2>&1 \
    || { bad "approve [$*]: the action is approved, approved_by and decider orchestrator, autonomy_class $cls (autonomy-policy/FR-009)"; au_fail=1; }
}
au_grant
au_amix delegable:read --commands 'journalctl -u api -n 200'
au_amix delegable:read --commands 'docker inspect --format {{.State.Status}} api'
au_amix delegable:read --commands 'cat /var/log/app/x.log'
au_amix delegable:test --commands 'make test'
au_amix delegable:reversible --commands 'make deploy-dev'                         # environment dev, by whole token: deploy-dev is not dev
au_amix delegable:channel --commands 'tg-queue send release-notes-42'
au_amix delegable:reversible --commands 'df -h' --commands 'make deploy-dev'      # every command classified; the most consequential class
au_amix "kind 3" --kind train --commands 'df -h'
au_amix "kind 3" --kind merge --commands 'df -h'
au_amix "kind 3" --commands 'git push origin dev'
au_amix "kind 3" --commands 'git push origin feat:refs/heads/stg'
au_amix "kind 4" --irreversible --commands 'df -h'
au_amix "kind 4" --commands 'df -h' --commands 'systemctl restart api'           # the second command is not delegable
au_amix "kind 4: unclassified"                                                    # prose steps alone, no command
au_amix "kind 4" --commands 'journalctl -u api -n *'                             # a * in a delegated scope (D6)
# FR-015: an added kind is checked first — before the reversible class make deploy-dev would otherwise have
au_cfg '{"kinds_add": [{"name": "billing", "match": ["stripe *", "make deploy-dev"]}], "hosts": ["app1"], "reversible": ["make deploy-dev"], "channels": ["tg-queue send release-notes-42"], "read_paths": ["/var/log/app"]}'; au_grant
au_amix "kind billing" --commands 'stripe refund 42'
au_amix "kind billing" --commands 'make deploy-dev'
au_cfg "$AU_POL"; au_grant
[ "$au_fail" -eq 0 ] && ok "approve: read, test, reversible and channel scopes delegated with no dialog and recorded with their class; train, merge and a guarded branch by whole token kind 3; irreversible, a non-delegable second command, no command and a * kind 4; an added kind first (autonomy-policy/FR-005, FR-006, FR-009, FR-015)"

# autonomy-policy/FR-001 autonomy-policy/FR-009
head_ "Autonomy: the person-only verbs take the person's form and record the given name (HEF-61, call sites)"
au_fail=0
for au_i in 15 16 17 18 19 24 25; do au_entry "HEF-$au_i"; done
au_ledger_ok "drop HEF-15 --reason-file $RF --reviewed-by-human --by Ana" "drop with the person's form (autonomy-policy/FR-001)" \
  && { jq -e '.terminal.by_person == "Ana" and .terminal.decider == "person" and .events[-1].by == "Ana" and .events[-1].decider == "person"' "$AU_LD/HEF-15.json" >/dev/null 2>&1 \
    || { bad "drop records the given name in terminal.by_person and events[].by, with decider person (autonomy-policy/FR-009) — got $(jq -c '{terminal, e: .events[-1:]}' "$AU_LD/HEF-15.json")"; au_fail=1; }; }
au_ledger_ok "fold HEF-16 --into HEF-17 --reason-file $RF --reviewed-by-human --by Ana" "fold with the person's form (autonomy-policy/FR-001)" \
  && { jq -e '.terminal.into == "HEF-17" and .terminal.by_person == "Ana" and .terminal.decider == "person"' "$AU_LD/HEF-16.json" >/dev/null 2>&1 \
    || { bad "fold records its target and the given name (autonomy-policy/FR-009) — got $(jq -c .terminal "$AU_LD/HEF-16.json")"; au_fail=1; }; }
au_ledger_ok "supersede HEF-18 --with HEF-17 --reason-file $RF --reviewed-by-human --by Ana" "supersede --with and the person's form (autonomy-policy/FR-001)" \
  && { jq -e '.terminal.with == "HEF-17" and .terminal.by_person == "Ana" and .terminal.decider == "person"' "$AU_LD/HEF-18.json" >/dev/null 2>&1 \
    || { bad "supersede records terminal.with and the given name (autonomy-policy/FR-009) — got $(jq -c .terminal "$AU_LD/HEF-18.json")"; au_fail=1; }; }
au_s0="$(au_sums "$AU_LD/HEF-19.json")"
au_ledger_fails "supersede HEF-19 --by HEF-17 --reason-file $RF" "--with" "the old supersede --by <id2> spelling (autonomy-policy/FR-001)" \
  && { grep -qF -- '--reviewed-by-human' <<<"$AU_O" || { bad "the old supersede spelling's refusal must also name --reviewed-by-human --by <name> (autonomy-policy/FR-001)"; au_fail=1; }; }
[ "$(au_sums "$AU_LD/HEF-19.json")" = "$au_s0" ] || { bad "a refused supersede must write nothing (autonomy-policy/FR-001)"; au_fail=1; }
au_ledger_fails "drop HEF-24 --reason-file $RF" "--reviewed-by-human" "drop with no decider form (autonomy-policy/FR-001)"
au_ledger_ok "reopen HEF-10 --reason-file $RF --reviewed-by-human --by Ana" "reopen with the person's form (autonomy-policy/FR-001)" \
  && { jq -e '.followups[-1].by == "Ana" and .followups[-1].decider == "person" and .events[-1].by == "Ana"' "$AU_LD/HEF-10.json" >/dev/null 2>&1 \
    || { bad "reopen records the given name in followups[].by and events[].by, with decider person (autonomy-policy/FR-009) — got $(jq -c '{f: .followups, e: .events[-1:]}' "$AU_LD/HEF-10.json")"; au_fail=1; }; }
au_ledger_ok "drop HEF-25 --reason-file $RF --reviewed-by-human --by Ana --decision-kind 4" "drop with --decision-kind (autonomy-policy/FR-009)" \
  && { jq -e '.terminal.decision_kind == "4"' "$AU_LD/HEF-25.json" >/dev/null 2>&1 || { bad "the person's --decision-kind is recorded (autonomy-policy/FR-009)"; au_fail=1; }; }
[ "$au_fail" -eq 0 ] && ok "drop, fold, supersede --with and reopen take the person's form and record the given name with decider person; supersede --by <id2> is refused naming --with (autonomy-policy/FR-001, FR-009)"

# autonomy-policy/FR-001 autonomy-policy/FR-008 autonomy-policy/FR-009
head_ "Autonomy: record and unblock — the decider form belongs to --rfc and --merge-sha alone (HEF-61, call sites)"
au_fail=0
au_entry HEF-20 ".phase = \"pr\" | .branch = \"feat\" | $(au_block human:merge)"; au_entry HEF-21; au_entry HEF-22; au_entry HEF-27 ".phase = \"pr\" | .branch = \"side\" | $(au_block human:merge)"
au_refused "unblock on human:merge with --by orchestrator and no --merge-sha (autonomy-policy/FR-001)" - "unblock HEF-20 --by orchestrator" "$AU_LD/HEF-20.json"
au_refused "unblock on human:merge with the person's form and no --merge-sha (autonomy-policy/FR-001)" - "unblock HEF-20 --reviewed-by-human --by Ana" "$AU_LD/HEF-20.json"
au_refused "unblock --merge-sha of a commit in no environment (merge_evidence stays the gate, autonomy-policy/FR-008)" - "unblock HEF-27 --merge-sha $AU_SIDE --by orchestrator" "$AU_LD/HEF-27.json"
for au_line in "record HEF-22 --body-file $RF --by orchestrator" "record HEF-22 --body-from-board --by orchestrator" \
    "record HEF-22 --item-kind incident --by orchestrator" "record HEF-22 --rfc --item-kind incident --by orchestrator" "record HEF-22 --rfc --body-file $RF --by orchestrator"; do
  au_s0="$(au_sums "$AU_LD/HEF-22.json")"
  au_ledger_fails "$au_line" "person-only" "$au_line (autonomy-policy/FR-001)"
  { grep -qF 'kind 4' <<<"$AU_O" && [ "$(au_sums "$AU_LD/HEF-22.json")" = "$au_s0" ]; } || { bad "$au_line: refused naming kind 4, nothing written (autonomy-policy/FR-001)"; au_fail=1; }
done
# verify review F7: the two delegable forms with NO decider form at all — refused naming the decider, nothing written
for au_line in "record HEF-22 --rfc|$AU_LD/HEF-22.json" "unblock HEF-20 --merge-sha $AU_M|$AU_LD/HEF-20.json"; do
  au_s0="$(au_sums "${au_line#*|}")"
  au_ledger_fails "${au_line%|*}" "name the decider" "${au_line%|*} with neither decider form (autonomy-policy/FR-001)"
  [ "$(au_sums "${au_line#*|}")" = "$au_s0" ] || { bad "${au_line%|*} with neither form must write nothing (autonomy-policy/FR-001)"; au_fail=1; }
done
au_ledger_ok "record HEF-21 --rfc --item-kind incident --reviewed-by-human --by Ana" "one person form on record --rfc --item-kind (autonomy-policy/FR-001)" \
  && { jq -e '.item_kind == "incident" and (.source.rfc.sha256 | length) == 64
        and ([.. | objects | select(.by? == "Ana" and .decider? == "person")] | length) >= 2' "$AU_LD/HEF-21.json" >/dev/null 2>&1 \
    || { bad "one person form on --rfc --item-kind signs both records: the same name, decider person (autonomy-policy/FR-009) — got $(jq -c '{item_kind, source, events}' "$AU_LD/HEF-21.json" | head -c 400)"; au_fail=1; }; }
[ "$au_fail" -eq 0 ] && ok "unblock takes a decider form on human:merge only with --merge-sha (merge_evidence still gates it); --by orchestrator with --item-kind, --body-file or --body-from-board is refused; one person form signs --rfc --item-kind (autonomy-policy/FR-001, FR-008)"

# autonomy-policy/FR-001 autonomy-policy/FR-003
head_ "Autonomy: exactly one decider form, and no grant delegates nothing (HEF-61, call sites)"
au_fail=0
for au_i in 23 26; do au_entry "HEF-$au_i" ".phase = \"plan-review\" | $(au_block human:plan-approval)"; done; au_s0="$(au_sums "$AU_LD/HEF-23.json")"
au_ledger_fails "revise HEF-23 --file $RF" "--by orchestrator" "revise with neither form (autonomy-policy/FR-001)" \
  && { grep -qF -- '--reviewed-by-human' <<<"$AU_O" || { bad "the refusal of neither form names both forms (autonomy-policy/FR-001)"; au_fail=1; }; }
au_ledger_fails "revise HEF-23 --file $RF --by Ana" "--by orchestrator" "revise with a name and no flag (autonomy-policy/FR-001)"
au_ledger_fails "revise HEF-23 --file $RF --reviewed-by-human --by orchestrator" "not a person's name" "revise --reviewed-by-human --by orchestrator (autonomy-policy/FR-001)"
au_ledger_fails "revise HEF-23 --file $RF --by orchestrator --reviewed-by-human" "not a person's name" "revise --by orchestrator --reviewed-by-human (autonomy-policy/FR-001)"
au_ledger_fails "revise HEF-23 --file $RF --by orchestrator --decision-kind 2" "--decision-kind" "--decision-kind on the delegated form (autonomy-policy/FR-001)"
au_ledger_ok "autonomy revoke --reviewed-by-human --by Ana" "the revoke before the no-grant row"
au_ledger_fails "revise HEF-23 --file $RF --by orchestrator" "no matching autonomy grant" "a delegated revise with no grant (autonomy-policy/FR-003)"
[ "$(au_sums "$AU_LD/HEF-23.json")" = "$au_s0" ] || { bad "every refused revise must leave HEF-23 unchanged (autonomy-policy/FR-001)"; au_fail=1; }
au_ledger_ok "revise HEF-26 --file $RF --reviewed-by-human --by Ana" "revise with the person's form (autonomy-policy/FR-001)" \
  && { jq -e '.revisions[-1] | .by == "Ana" and .decider == "person"' "$AU_LD/HEF-26.json" >/dev/null 2>&1 \
    || { bad "the person's revise records the name and decider person (autonomy-policy/FR-009)"; au_fail=1; }; }
[ "$au_fail" -eq 0 ] && ok "neither form, both forms, a name without the flag and --decision-kind on the delegated form are refused; with no grant the delegated form is refused, the person's form still works (autonomy-policy/FR-001, FR-003)"

# --- FR-007: answer by tag (tasks.md T017, plan Sketch 4) — each entry blocked with its spec folder; part 21s reuses these --
au_spec() { # au_spec <id> <spec.md text | -> [question text] → AU_SD (the item's spec folder, no spec.md for -), AU_QP (a question file in it, or "")
  AU_SD="$AU_W/.specify/specs/$1"; AU_QP=""; mkdir -p "$AU_SD"
  [ "$2" = - ] || printf '%s\n' "$2" > "$AU_SD/spec.md"
  [ -z "${3:-}" ] || { AU_QP="$AU_SD/questions.md"; printf '%s\n' "$3" > "$AU_QP"; }
}
au_qentry() { # au_qentry <id> <block kind> <spec_dir> <question_path> [phase] [jq filter] — an entry blocked with its questions
  au_entry "$1" "${6:-.}"
  jq --arg k "$2" --arg sd "$3" --arg qp "$4" --arg ph "${5:-plan}" '.phase = $ph | .spec_dir = $sd
    | .blocked_on = {kind: $k, since: "2026-12-05T00:00:00Z", question_path: (if $qp == "" then null else $qp end)}' "$AU_LD/$1.json" > "$AU_LD/$1.tmp" \
    && mv "$AU_LD/$1.tmp" "$AU_LD/$1.json"
}
au_ans() { # au_ans <exit> <text the line names> <id> — autonomy classify answer <id>: one line naming it, that exit code
  local o r; o="$(au_lg autonomy classify answer "$3" 2>&1)"; r=$?
  [ "$r" = "$1" ] && grep -qF -- "$2" <<<"$o" && [ "$(wc -l <<<"$o" | tr -d ' ')" = 1 ] \
    || { bad "autonomy classify answer $3 must print one line naming '$2' and exit $1 — got $r: $(head -c 300 <<<"$o") (autonomy-policy/FR-007)"; au_fail=1; }
}
AU_NC='[NEEDS CLARIFICATION:'; AU_NONE="$AU_NC a best-practice question {kind: none}]"
# autonomy-policy/FR-007 autonomy-policy/FR-008
head_ "Autonomy: answer is delegated only when every planner question is tagged {kind: none}, read from the full sources (HEF-61, FR-007)"
au_fail=0
au_cfg '{"kinds_add": [{"name": "billing", "match": ["stripe *"]}], "hosts": ["app1"], "reversible": ["make deploy-dev"], "channels": ["tg-queue send release-notes-42"], "read_paths": ["/var/log/app"]}'; au_grant
au_spec HEF-80 "$AU_NONE"$'\n'"$AU_NC another {kind: none}]" "Q1: a third {kind: none}"; au_qentry HEF-80 human:clarify "$AU_SD" "$AU_QP"
au_spec HEF-85 "$AU_NONE"$'\n'"$AU_NC a priority {kind: 2}]"; au_qentry HEF-85 human:clarify "$AU_SD" ""
au_spec HEF-89 "$AU_NONE"; au_qentry HEF-89 human:merge "$AU_SD" ""
au_spec HEF-90 "$AU_NONE"; au_qentry HEF-90 human:clarify "$AU_SD" "" implement
au_spec HEF-91 "$AU_NONE" "- [DECISION] the queue: Redis or Postgres"; au_qentry HEF-91 human:plan-review "$AU_SD" "$AU_QP"
au_spec HEF-92 "$AU_NONE" "plan-review cap 3 reached"; au_qentry HEF-92 human:plan-review "$AU_SD" "$AU_QP"
au_spec HEF-93 "$AU_NONE"; au_qentry HEF-93 human:clarify "" ""
au_spec HEF-94 -; au_qentry HEF-94 human:clarify "$AU_SD" ""
au_qentry HEF-74 human:clarify "/nonexistent-hef61/.specify/specs/x" ""
au_spec HEF-95 "$AU_NONE"; au_qentry HEF-95 human:clarify "$AU_SD" "$AU_SD/gone.md"
printf 'Q1: a question {kind: none}\n' > "$AU_LD/HEF-96.question-1.md"
au_spec HEF-96 "$AU_NONE"; au_qentry HEF-96 human:clarify "$AU_SD" "$AU_LD/HEF-96.question-1.md"
au_spec HEF-97 "$AU_NONE"; ln -s "$AU_LD/HEF-96.question-1.md" "$AU_SD/linked.md"; au_qentry HEF-97 human:clarify "$AU_SD" "$AU_SD/linked.md"
au_spec HEF-98 "$AU_NONE"; au_qentry HEF-98 human:clarify "$AU_SD" "" plan '.reworks = [{n: 1, consumed: false}]'
au_spec HEF-99 "$AU_NONE"; au_qentry HEF-99 human:clarify "$AU_SD" "" plan '.forwards = [{n: 1, consumed: false}]'
au_spec HEF-79 "$AU_NONE"; au_qentry HEF-79 human:clarify "$AU_SD" "" plan '.reworks = [{n: 1, consumed: true}]'
au_spec HEF-78 -; { printf '%s\n' "$AU_NONE"; head -c 33000 /dev/zero | tr '\0' x; echo; } > "$AU_SD/spec.md"; au_qentry HEF-78 human:clarify "$AU_SD" ""
# a row is <exit>|<text>|<id>[|<spec.md, one line: a planner's clarify block made here>]
while IFS='|' read -r au_rc au_need au_id au_st; do
  [ -z "$au_st" ] || { au_spec "$au_id" "$au_st"; au_qentry "$au_id" human:clarify "$AU_SD" ""; }
  au_ans "$au_rc" "$au_need" "$au_id"
done <<'EOF'
0|delegable:answer|HEF-80
3|kind 1: architecture/security|HEF-81|[NEEDS CLARIFICATION: the session store {kind: 1}]
3|kind 4: unclassified|HEF-82|[NEEDS CLARIFICATION: no tag]
3|kind 4: unclassified|HEF-83|[NEEDS CLARIFICATION: two tags {kind: none} {kind: none}]
3|kind 4: unclassified|HEF-84|[NEEDS CLARIFICATION: an unknown value {kind: 7}]
3|kind 2: task kind/priority|HEF-85
3|kind billing|HEF-86|[NEEDS CLARIFICATION: a refund policy {kind: billing}]
3|kind 1: architecture/security|HEF-87|[NEEDS CLARIFICATION: tight spacing {kind:1}]
0|delegable:answer|HEF-88|[NEEDS CLARIFICATION: loose spacing { kind : none }]
3|kind 4: unclassified|HEF-75|[NEEDS CLARIFICATION: a tag in a comment <!-- {kind: none} -->]
3|human:clarify block only|HEF-89
3|not a planner's|HEF-90
3|kind 1: architecture/security|HEF-91
3|kind 4: unclassified|HEF-92
3|no spec_dir|HEF-93
3|no spec.md|HEF-94
3|no spec.md|HEF-74
3|does not resolve|HEF-95
3|outside the entry's spec folder|HEF-96
3|outside the entry's spec folder|HEF-97
3|open rework or merge-forward round|HEF-98
3|open rework or merge-forward round|HEF-99
0|delegable:answer|HEF-79
3|over 32 KB|HEF-78
3|no entry|HEF-73
EOF
grep -qF 7 <<<"$(au_lg autonomy classify answer HEF-84 2>&1)" && { bad "an unknown tag value is never echoed into the refusal (D5, autonomy-policy/FR-007)"; au_fail=1; }
au_row "kind 1" "answer HEF-81 --file \$RF --by orchestrator"
au_row delegable "answer HEF-80 --file \$RF --by orchestrator"
jq -e '.blocked_on == null and (.answers[-1] | .by == "orchestrator" and .decider == "orchestrator" and .autonomy_class == "answer")' "$AU_LD/HEF-80.json" >/dev/null 2>&1 \
  || { bad "a delegated answer clears the block and records by, decider orchestrator and autonomy_class answer (autonomy-policy/FR-009) — got $(jq -c '{blocked_on, a: .answers[-1:]}' "$AU_LD/HEF-80.json" 2>&1)"; au_fail=1; }
[ "$au_fail" -eq 0 ] && ok "answer: every question {kind: none} (any spacing, spec.md and a question file in the spec folder) is delegated and recorded; {kind: 1}, 2, an added kind, no tag, two tags, an unknown value (not echoed), a tag in a comment, another block, a builder's block, plan-review with or without [DECISION], no or a missing spec folder, an unresolvable or outside question file (also through a link), an open round and a source over 32 KB are refused naming the kind (autonomy-policy/FR-007)"

# autonomy-policy/FR-007
head_ "Autonomy: ledger.sh questions prints each question's tag from the full sources — past its 40-line text view (HEF-61, D5)"
au_fail=0
au_spec HEF-76 -; for au_i in $(seq 1 44); do printf '%s q%s {kind: none}]\n' "$AU_NC" "$au_i"; done > "$AU_SD/spec.md"
printf '%s q45 {kind: 1}]\n' "$AU_NC" >> "$AU_SD/spec.md"; au_qentry HEF-76 human:clarify "$AU_SD" ""
au_o="$(au_lg questions HEF-76 2>&1)"
{ grep -qxF 'question 45: {kind: 1}' <<<"$au_o" && grep -qxF 'question 44: {kind: none}' <<<"$au_o" && ! grep -qF 'q45 {kind' <<<"$au_o"; } \
  || { bad "questions must print the 45th question's tag {kind: 1}, which lies past the 40-line view (D5, autonomy-policy/FR-007) — got: $(tail -3 <<<"$au_o")"; au_fail=1; }
grep -qxF 'question 1: unclassified' <<<"$(au_lg questions HEF-82 2>&1)" || { bad "questions must print an untagged question as unclassified (D5, autonomy-policy/FR-007)"; au_fail=1; }
grep -qxF 'question 1: {kind: billing}' <<<"$(au_lg questions HEF-86 2>&1)" || { bad "questions must print a granted added kind's tag (D5, autonomy-policy/FR-007)"; au_fail=1; }
au_ans 3 "kind 1: architecture/security" HEF-76
au_cfg "$AU_POL"
[ "$au_fail" -eq 0 ] && ok "questions prints every question's tag read from the full spec.md — a {kind: 1} past the 40-line view shown, an untagged one as unclassified — and the classifier reads the same (autonomy-policy/FR-007)"

# --- SC-006 (tasks.md T022): the orchestrator labels every form with its kind and asks no routine check-in; the planner
# commands carry the tag rule. Each line is one the text must keep — deleting it (or a table row's label) turns this red --
# autonomy-policy/FR-012 autonomy-policy/FR-013
head_ "Autonomy: the orchestrator text labels every form with its kind and asks no routine check-in; the planners carry the tag rule (HEF-61, SC-006)"
au_fail=0
# a row is <file>|<FR>|<line> ¦ <line> ¦ … — each a line the text must keep, verbatim
while IFS='|' read -r au_f au_fr au_txts; do
  while [ -n "$au_txts" ]; do
    au_txt="${au_txts%% ¦ *}"; if [ "$au_txt" = "$au_txts" ]; then au_txts=""; else au_txts="${au_txts#* ¦ }"; fi
    grep -qF -- "$au_txt" "$REPO/commands/$au_f" || { bad "commands/$au_f must keep: $au_txt (SC-006, autonomy-policy/$au_fr)"; au_fail=1; }
  done
done <<'EOF'
hef.orchestrate.md|FR-012|## Who decides (orchestrate.autonomy, HEF-61) ¦ Everything else you decide yourself and run with `--by orchestrator` — never ask it. ¦ **Every form names its kind.** Its header starts `kind <n> · <name>` ¦ `--decision-kind <n>` — except the commands that take none ¦ with no kind label is never asked.
hef.orchestrate.md|FR-012|**A refusal is a form of the kind it names.** ¦ **Escalate, never de-escalate.** ¦ **No routine check-ins.** Never ask "builder0 is free — next item?", "shall I dispatch?", "continue?" ¦ dispatch the next item by board order and priority ¦ **A channel action is sent, not asked.**
hef.spec.md|FR-013|Each `[NEEDS CLARIFICATION: …]` line carries **exactly one** tag `{kind: <v>}`, on the same line: ¦ - `{kind: 1}` — architecture or security: a choice between real alternatives with no best-practice answer ¦ Always raised as a question, never decided ¦ - `{kind: 2}` — task kind or priority: feature, bug, incident or vulnerability; what goes first; a scope cut. ¦ tags on one line, or any other value makes the question unclassified, so the person is asked anyway.
hef.clarify.md|FR-013|Each question carries **exactly one** kind tag `{kind: 1|2|3|4|<added>|none}` ¦ always asked and never decided for ¦ `2` task kind or priority ¦ one tag on the line; no tag, two tags or another value makes it unclassified, so it is asked.
hef.plan.md|FR-013|marker and every `Q<n>:` question line carries **exactly one** tag ¦ a new runtime dependency). **Never decided ¦ - `{kind: 2}` — task kind or priority: feature, bug, incident or vulnerability ¦ No tag, two tags on one line, or any other value makes the question unclassified ¦ its summary lists each question on its own line as `Q<n>: <question> {kind: <v>}`
EOF
au_unlabelled() { # au_unlabelled <orchestrate text> → "<rows> <rows whose Kind (form header) cell names no kind>" of the blocked-entry table
  local l c n=0 u=0
  while IFS= read -r l; do
    c="${l% |}"; c="${c##*| }"; n=$((n + 1))
    case "$c" in *'`kind '[1-4]' · '*|—) ;; *) u=$((u + 1)) ;; esac   # — : a stall with a reason, which is no form
  done < <(sed -n '/^   | Block | Show the person | Options → command | Kind (form header) |$/,/^$/p' "$1" | grep '^   | ' | sed '1d')   # the header row; the |---| row has no space after its bar
  echo "$n $u"
}
[ "$(au_unlabelled "$REPO/commands/hef.orchestrate.md")" = "8 0" ] \
  || { bad "every row of the orchestrator's blocked-entry table names its kind (\`kind <n> · <name>\`) — rows/unlabelled: $(au_unlabelled "$REPO/commands/hef.orchestrate.md") (SC-006, autonomy-policy/FR-012)"; au_fail=1; }
sed 's/| `kind 2 · priority` (more runs on this item) |/| (more runs on this item) |/' "$REPO/commands/hef.orchestrate.md" > "$au_t/orch-mut.md"
[ "$(au_unlabelled "$au_t/orch-mut.md")" = "8 1" ] || { bad "mutation survived: a table row's kind label deleted, yet the table check stayed green (SC-006, SC-007)"; au_fail=1; }
[ "$au_fail" -eq 0 ] && ok "the orchestrator text: Who decides, every form's kind label (8 table rows, a deleted label caught), --decision-kind, escalate never de-escalate, no routine check-ins; spec, clarify and plan: exactly one {kind: …} tag, {kind: 1} never decided, {kind: 2} for kind or priority (autonomy-policy/FR-012, FR-013, SC-006)"

# --- Phase A mutations (tasks.md T013, SC-007): each guard, mutated on a copy beside the real helpers, turns a row red ---
# autonomy-policy/FR-001 autonomy-policy/FR-002 autonomy-policy/FR-003 autonomy-policy/FR-004 autonomy-policy/FR-011
head_ "Autonomy: Phase A mutations — the decider-form refusals, the positive gate's two halves, the grant match, the worker refusal, ownership, the person-only refusals, the branch-model pin (HEF-61, SC-007)"
au_fail=0; au_mc=0; au_md="$au_t/mut"
au_mut() { # au_mut <file in hooks/> <sed program> → AU_LG: a ledger.sh whose part <file> is mutated, the rest the real helpers
  local f; rm -rf -- "${au_md:?}"; mkdir -p "$au_md"
  for f in "$REPO"/hooks/*.sh; do ln -s "$f" "$au_md/${f##*/}"; done
  rm -f "$au_md/$1"; sed "$2" "$REPO/hooks/$1" > "$au_md/$1"
  cmp -s "$REPO/hooks/$1" "$au_md/$1" && { bad "autonomy mutation did not apply ($1): $2"; au_fail=1; }
  AU_LG="$au_md/ledger.sh"
}
au_kill() { if [ "$1" = caught ]; then au_mc=$((au_mc + 1)); else bad "mutation survived: $2"; au_fail=1; fi; }
au_passes() { au_args "$1"; au_lg "${AU_ARGS[@]}" >/dev/null 2>&1 && echo caught; }   # the mutant let it through
au_unnamed() { au_args "$1"; grep -qF -- "$2" <<<"$(au_lg "${AU_ARGS[@]}" 2>&1)" || echo caught; }   # the row's text went missing
AU_LG=""; au_grant
for au_i in 40 41 42 43 44; do au_entry "HEF-$au_i" ".phase = \"plan-review\" | $(au_block human:plan-approval)"; done
for au_i in 45 46; do au_entry "HEF-$au_i" ".phase = \"plan\" | $(au_block human:clarify)"; done
au_entry OP-40 '.item_kind = "op" | .phase = "queued"'
jq --arg m "$AU_M" '.id = "HEF-47" | .phase = "merged" | .branch = "feat" | .pr = {url: null, merge_sha: $m}' "$AU_LD/HEF-12.json" > "$AU_LD/HEF-47.json"
AU_PO="drop HEF-43 --reason-file $RF|fold HEF-43 --into HEF-44 --reason-file $RF|supersede HEF-43 --with HEF-44 --reason-file $RF|reopen HEF-47 --reason-file $RF|record HEF-11 --body-from-board"
IFS='|' read -r -a au_po <<<"$AU_PO"
for au_l in "${au_po[@]}"; do [ -z "$(au_unnamed "$au_l --by orchestrator" 'kind 4')" ] || { bad "control: the real ledger must refuse '$au_l --by orchestrator' naming kind 4 (autonomy-policy/FR-001)"; au_fail=1; }; done
au_mut ledger-autonomy.sh '/^decider_gate() {/,/^}/s/^  \[ "\$RBY" = orchestrator \] || die/  true || die/'
au_kill "$(au_passes "revise HEF-40 --file $RF")" "the 'name the decider' refusal removed, yet neither form was still refused (FR-001)"
au_mut ledger-autonomy.sh '/^decider_gate() {/,/^}/s/^  \[ -z "\${DKIND:-}" \] || die/  true || die/'
au_kill "$(au_passes "revise HEF-41 --file $RF --by orchestrator --decision-kind 2")" "the delegated form's --decision-kind refusal removed, yet it was still refused (FR-001)"
au_mut ledger-autonomy.sh '/^decider_gate() {/,/^}/s/^  am_not_worker "\$2"; au_lane_ok "\$2"$/  au_lane_ok "$2"/'
au_kill "$(AU_ENV=HEFESTO_WORKER=1 au_passes "op close OP-40 --outcome-file $RF --by orchestrator")" "decider_gate's worker refusal removed, yet a worker's delegated op close was still refused (FR-011)"
au_mut ledger-autonomy.sh '/^au_classify_op()/,/^}/s/^  \[ "\$k" = op \] || {/  true || {/'
au_kill "$(au_passes "autonomy classify op close HEF-40 --outcome-file f")" "the owned-op check removed, yet an item still classified as kind 4 (FR-004)"
au_mut ledger-autonomy.sh '/^decider_gate_person_only()/,/^}/s/^  \[ "\$REVIEWED" = 1 \] || \[ "\$RBY" != orchestrator \] || die/  true || die/'
for au_l in "${au_po[@]:0:4}"; do au_kill "$(au_unnamed "$au_l --by orchestrator" 'kind 4')" "the person-only kind 4 refusal removed, yet '$au_l --by orchestrator' still named kind 4 (FR-001)"; done
au_mut ledger-lanes.sh 's/^  \[ "\$REVIEWED" = 1 \] || \[ "\$RBY" != orchestrator \] || \[ "\$kind\$body" = 00 \] \\$/  true \\/'
au_kill "$(au_unnamed "${au_po[4]} --by orchestrator" 'kind 4')" "record's person-only refusal removed, yet record --body-from-board --by orchestrator still named kind 4 (FR-001)"
# the positive gate's two halves (D2, NR-005), each alone: a classifier bug that exits 0 on a kind line is stopped by the
# regex, one that prints delegable with exit 3 by the exit-0 check — and with that half also removed, the bug leaks
au_mut ledger-autonomy.sh '/^au_line() {/s/case "\$1" in delegable:\*) return 0 ;; \*) return 3 ;; esac;/return 0;/'
[ -z "$(au_passes "answer HEF-45 --file $RF --by orchestrator")" ] || { bad "a classifier that exits 0 on a kind line must still be refused by the regex (autonomy-policy/FR-004)"; au_fail=1; }
au_mut ledger-autonomy.sh '/^au_line() {/s/case "\$1" in delegable:\*) return 0 ;; \*) return 3 ;; esac;/return 0;/; /^decider_gate() {/,/^}/s/ && \[\[ "\$c" =~ .*\$ \]\]//'
au_kill "$(au_passes "answer HEF-45 --file $RF --by orchestrator")" "the positive gate's regex removed, yet a kind line with exit 0 was still refused (FR-004)"
au_mut ledger-autonomy.sh "/^au_line() {/s/printf '%s\\\\n' \"\\\$1\";/printf 'delegable:bug\\\\n';/"
[ -z "$(au_passes "answer HEF-46 --file $RF --by orchestrator")" ] || { bad "a classifier that prints delegable with exit 3 must still be refused by the exit-0 check (autonomy-policy/FR-004)"; au_fail=1; }
au_mut ledger-autonomy.sh "/^au_line() {/s/printf '%s\\\\n' \"\\\$1\";/printf 'delegable:bug\\\\n';/; /^decider_gate() {/,/^}/s/\\[ \"\\\$rc\" -eq 0 \\] && \\[\\[/[[/"
au_kill "$(au_passes "answer HEF-46 --file $RF --by orchestrator")" "the positive gate's exit-0 check removed, yet a delegable line with exit 3 was still refused (FR-004)"
# the grant match (FR-003): no grant, and the mutant delegates anyway
AU_LG=""; au_ledger_ok "autonomy revoke --reviewed-by-human --by Ana" "the revoke before the grant-match mutant"
au_mut ledger-autonomy.sh '/^decider_gate() {/,/^}/s/^  au_grant_match "\$2" || exit 1$/  :/'
au_kill "$(au_passes "revise HEF-42 --file $RF --by orchestrator")" "the grant match removed, yet a delegated revise with no grant was still refused (FR-003)"
# the branch-model pin (FR-002): with branches dropped from the preview, a new environment no longer stales the grant
au_mut ledger-autonomy.sh 's/branches: \$b, excluded: \$x}/branches: {}, excluded: $x}/'
au_grant; au_cfg "$AU_POL" '{"integration": "dev", "environments": ["dev", "qa", "stg", "main"]}'
au_kill "$(grep -qF 'matches the current policy' <<<"$(au_lg autonomy show 2>&1)" && echo caught)" "branches dropped from the preview, yet a new environment still staled the grant (FR-002)"
AU_LG=""; au_cfg "$AU_POL"; rm -rf -- "${au_md:?}"
[ "$au_fail" -eq 0 ] && ok "Phase A: $au_mc mutations caught — neither form, --decision-kind on the delegated form, decider_gate's worker refusal, the owned-op check, the person-only kind 4 refusal on drop/fold/supersede/reopen and on record --body-from-board, each half of the positive gate (the other half holding alone), the grant match, the branch-model pin (autonomy-policy/FR-001 FR-002 FR-003 FR-004 FR-011, SC-007)"
