# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs are single-quoted on purpose
#
# autonomy-policy (HEF-61) smoke checks, part 21s (SC-003): the security edges of who decides — forged person forms,
# a launched worker and a stage lane refused every decision form (delegated or signed) and autonomy grant|revoke, a
# worker in a project set up without --lanes, and a stale grant (config, branch model, sandbox exclusions, read_paths).
#
# SOURCED by tests/smoke.sh right after tests/smoke-autonomy.sh (part 21), whose helpers it reuses on a fresh fixture
# board of its own: au_fixture, au_lg, au_entry, au_block, au_draft, au_refused, au_ledger_ok, au_ledger_fails, au_grant.
# Blocks marked "call sites" stay red until T006–T009 wire the decider gate into the verbs (tasks.md).

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] || ! declare -F ok bad head_ sld au_fixture au_lg au_refused au_grant >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-autonomy-security.sh: source it from tests/smoke.sh after tests/smoke-autonomy.sh (needs REPO, SMOKE_HOME as HOME, ok, bad, head_, sld and part 21's au_* helpers)"
  else echo "tests/smoke-autonomy-security.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

au_fixture p15 || bad "the autonomy security fixture board could not be built (git)"
au_entry HEF-12; au_entry HEF-14; au_entry HEF-11
au_entry HEF-13 ".phase = \"plan-review\" | $(au_block human:plan-approval)"
au_entry HEF-28 ".phase = \"plan\" | $(au_block human:clarify)"
au_entry HEF-9 ".phase = \"pr\" | .branch = \"feat\" | $(au_block human:merge)"
au_entry OP-4 '.item_kind = "op" | .phase = "queued"'
jq -n --arg m "$AU_M" '{id: "HEF-10", item_kind: "feature", phase: "merged", owner: null, branch: "feat", worktree: null,
  pr: {url: null, merge_sha: $m}, prs: [{url: null, merge_sha: $m}], verdicts: [], blocked_on: null, events: [], runs: [], attempts: 0,
  source: {kind: "tasks-repo", ref: "TODO#HEF-10", url: null, body_sha256: null}}' > "$AU_LD/HEF-10.json"
au_fail=0; au_grant
au_draft OP-6 --to deployer --commands 'df -h'
# Every decision form, delegated and signed, with the file it would write. A row is <ledger args>|<entry id>.
au_forms() {
  cat <<EOF
revise HEF-13 --file $RF --by orchestrator|HEF-13
revise HEF-13 --file $RF --reviewed-by-human --by Ana|HEF-13
answer HEF-28 --file $RF --by orchestrator|HEF-28
answer HEF-28 --file $RF --reviewed-by-human --by Ana|HEF-28
op close OP-4 --outcome-file $RF --by orchestrator|OP-4
op drop OP-4 --reason-file $RF --reviewed-by-human --by Ana|OP-4
unblock HEF-9 --merge-sha $AU_M --by orchestrator|HEF-9
unblock HEF-9 --merge-sha $AU_M --reviewed-by-human --by Ana|HEF-9
record HEF-11 --rfc --by orchestrator|HEF-11
record HEF-11 --rfc --reviewed-by-human --by Ana|HEF-11
approve $AU_AID --sha $AU_S --to deployer --title readlogs --by orchestrator|OP-6
approve $AU_AID --sha $AU_S --to deployer --title readlogs --reviewed-by-human --by Ana|OP-6
drop HEF-12 --reason-file $RF --reviewed-by-human --by Ana|HEF-12
fold HEF-12 --into HEF-14 --reason-file $RF --reviewed-by-human --by Ana|HEF-12
supersede HEF-12 --with HEF-14 --reason-file $RF --reviewed-by-human --by Ana|HEF-12
reopen HEF-10 --reason-file $RF --reviewed-by-human --by Ana|HEF-10
autonomy grant --sha $AU_S12 --reviewed-by-human --by Ana|-
autonomy revoke --reviewed-by-human --by Ana|-
EOF
}
au_callers() { # au_callers <label> <env words> — every form refused, the entry, the action and the store unchanged (SC-003)
  local l="$1" ev="$2" line id
  while IFS='|' read -r line id; do
    if [ "$id" = - ]; then au_refused "$l: $line" "$ev" "$line" "$AU_ST/autonomy.json"
    else au_refused "$l: $line" "$ev" "$line" "$AU_LD/$id.json" "$AU_ST/autonomy.json" "$AU_LD/actions/$AU_AID.json" "$AU_ST/$AU_AID.json"; fi
  done < <(au_forms)
}

# --- FR-011 / NR-003: workers and stage lanes ---------------------------------------------------------------------------
# autonomy-policy/FR-011 autonomy-policy/FR-002
head_ "Autonomy security: a launched worker is refused every decision form and autonomy grant|revoke — this project runs without --lanes (HEF-61)"
au_fail=0
au_callers "a worker in a project without --lanes (autonomy-policy/FR-011)" "HEFESTO_WORKER=1"
grep -qF 'worker' <<<"$(AU_ENV="HEFESTO_WORKER=1" au_lg autonomy grant --sha "$AU_S12" --reviewed-by-human --by Ana 2>&1)" \
  || { bad "a worker's autonomy grant must be refused naming the worker (autonomy-policy/FR-011)"; au_fail=1; }
[ "$au_fail" -eq 0 ] && ok "HEFESTO_WORKER=1: every delegated and signed decision form and autonomy grant|revoke refused, nothing written, with no lane-guard in the way (autonomy-policy/FR-011, NR-003)"

# autonomy-policy/FR-011 autonomy-policy/FR-002
head_ "Autonomy security: a stage lane is refused every decision form and autonomy grant|revoke (HEF-61)"
au_fail=0
au_callers "the deployer stage lane (autonomy-policy/FR-011)" "CLAUDE_CODE_SESSION_ID=sid-au-deployer-0001"
# caller_gate refuses first ("runs only in the orchestrator lane (this session is 'deployer')"); decider_gate_person_only's
# au_lane_ok, behind it, says the same lane — either way the refusal names where a decision runs
grep -qF 'only in the orchestrator lane' <<<"$(AU_ENV="CLAUDE_CODE_SESSION_ID=sid-au-deployer-0001" au_lg autonomy revoke --reviewed-by-human --by Ana 2>&1)" \
  || { bad "a stage lane's autonomy revoke must be refused naming the lane (autonomy-policy/FR-011)"; au_fail=1; }
[ -f "$AU_ST/autonomy.json" ] || { bad "the grant must survive every refused revoke (autonomy-policy/FR-002)"; au_fail=1; }
AU_O="$(AU_ENV="CLAUDE_CODE_SESSION_ID=sid-au-orchestrator-0001" au_lg autonomy show 2>&1)" || { bad "the orchestrator lane may read the grant (autonomy-policy/FR-002) — got: $(head -c 200 <<<"$AU_O")"; au_fail=1; }
[ "$au_fail" -eq 0 ] && ok "a stage lane: every decision form and autonomy grant|revoke refused, nothing written; the orchestrator lane reads the grant (autonomy-policy/FR-011)"

# --- FR-001: forged person forms --------------------------------------------------------------------------------------
# autonomy-policy/FR-001
head_ "Autonomy security: a forged person form writes nothing (HEF-61, call sites: revise --reviewed-by-human --by orchestrator passes person_gate until T006)"
au_fail=0
for au_v in "op close OP-4 --outcome-file $RF|OP-4" "unblock HEF-9 --merge-sha $AU_M|HEF-9" "record HEF-11 --rfc|HEF-11" "revise HEF-13 --file $RF|HEF-13"; do
  au_id="${au_v##*|}"; au_v="${au_v%|*}"
  au_refused "$au_v --by orchestrator --reviewed-by-human (autonomy-policy/FR-001)" - "$au_v --by orchestrator --reviewed-by-human" "$AU_LD/$au_id.json"
  au_refused "$au_v --reviewed-by-human --by orchestrator (autonomy-policy/FR-001)" - "$au_v --reviewed-by-human --by orchestrator" "$AU_LD/$au_id.json"
  au_refused "$au_v --by Ana, no flag (autonomy-policy/FR-001)" - "$au_v --by Ana" "$AU_LD/$au_id.json"
  au_refused "$au_v --reviewed-by-human --by Orchestrator (autonomy-policy/FR-001)" - "$au_v --reviewed-by-human --by Orchestrator" "$AU_LD/$au_id.json"
done
au_refused "autonomy grant --reviewed-by-human --by ORCHESTRATOR (autonomy-policy/FR-001)" - "autonomy grant --sha $AU_S12 --reviewed-by-human --by ORCHESTRATOR" "$AU_ST/autonomy.json"
[ "$au_fail" -eq 0 ] && ok "--by orchestrator with the flag, the flag with orchestrator (any case) and a name without the flag are refused on every delegable verb, nothing written (autonomy-policy/FR-001)"

# --- FR-003 / FR-002: a stale grant ------------------------------------------------------------------------------------
# autonomy-policy/FR-003 autonomy-policy/FR-002
head_ "Autonomy security: a grant goes stale when the config, a branch model, a sandbox exclusion or read_paths changes (HEF-61)"
au_fail=0
au_stale() { # au_stale <label> <the key the mismatch names> — autonomy show says the grant no longer matches, naming the key
  local o; o="$(au_lg autonomy show 2>&1)"
  { grep -qF 'no longer matches' <<<"$o" && grep -qF -- "$2" <<<"$o"; } || { bad "$1: autonomy show must say the grant no longer matches, naming $2 (autonomy-policy/FR-003) — got: $(tail -2 <<<"$o")"; au_fail=1; }
}
au_fresh() { # au_fresh <label> — the grant matches again
  grep -qF 'matches the current policy' <<<"$(au_lg autonomy show 2>&1)" || { bad "$1: the grant must match again (autonomy-policy/FR-003)"; au_fail=1; }
}
au_fresh "the grant as given"
au_cfg '{"hosts": ["app1", "app2"], "reversible": ["make deploy-dev"], "channels": ["tg-queue send *"], "read_paths": ["/var/log/app"]}'
au_stale "a host added to orchestrate.autonomy" hosts; au_cfg "$AU_POL"; au_fresh "the config restored"
au_cfg "$AU_POL" '{"integration": "dev", "environments": ["dev", "qa", "stg", "main"]}'
au_stale "an environment added to the branch model" branches; au_cfg "$AU_POL"; au_fresh "the branch model restored"
au_cfg '{"hosts": ["app1"], "reversible": ["make deploy-dev"], "channels": ["tg-queue send *"], "read_paths": ["/var/log/app", "/srv/logs"]}'
au_stale "a read_paths prefix added" read_paths; au_cfg "$AU_POL"; au_fresh "read_paths restored"
printf '{"sandbox": {"excludedCommands": ["docker *"]}}\n' > "$AU_W/.claude/settings.json"
au_stale "docker newly excluded from the sandbox in the repo's settings" excluded
jq -e '.excluded["."] == ["docker"]' <<<"$(au_lg autonomy preview 2>/dev/null | sed '/^sha256: /d')" >/dev/null 2>&1 \
  || { bad "the preview pins each excluded program by its first word (autonomy-policy/FR-002)"; au_fail=1; }
rm -f "$AU_W/.claude/settings.json"; au_fresh "the repo exclusion removed"
printf '{"sandbox": {"excludedCommands": ["kubectl get *"]}}\n' > "$AU_CFGDIR/settings.json"
au_stale "kubectl excluded in the user-level settings" excluded; rm -f "$AU_CFGDIR/settings.json"; au_fresh "the user-level exclusion removed"
printf '{"sandbox": {"excludedCommands": ["%s/hooks/ledger.sh *", "/opt/hefesto/9.6.0/hooks/session-launch.sh *"]}}\n' "$REPO" > "$AU_W/.claude/settings.local.json"
au_fresh "hefesto's own helper paths in settings.local.json (dropped from excluded)"
printf '{"sandbox": {"excludedCommands": ["/opt/hefesto/9.7.0/hooks/session-launch.sh *", "/opt/hefesto/9.7.0/hooks/ledger.sh *"]}}\n' > "$AU_W/.claude/settings.local.json"
au_fresh "a helper path changed by an upgrade"
rm -f "$AU_W/.claude/settings.local.json"
[ "$au_fail" -eq 0 ] && ok "the grant goes stale on a config, branch-model, repo or user-level exclusion and read_paths change, and matches again when restored; hefesto's helper paths never stale it (autonomy-policy/FR-002, FR-003)"

# autonomy-policy/FR-003
head_ "Autonomy security: a stale grant delegates nothing (HEF-61, call sites)"
au_fail=0
au_entry OP-30 '.item_kind = "op" | .phase = "queued"'
au_cfg '{"hosts": ["app1", "app2"], "reversible": ["make deploy-dev"], "channels": ["tg-queue send *"], "read_paths": ["/var/log/app"]}'
au_s0="$(au_sums "$AU_LD/OP-30.json")"
au_ledger_fails "op close OP-30 --outcome-file $RF --by orchestrator" "no matching autonomy grant" "a delegated op close under a stale grant (autonomy-policy/FR-003)" \
  && { grep -qF hosts <<<"$AU_O" || { bad "the stale-grant refusal names the mismatch (hosts) (autonomy-policy/FR-003)"; au_fail=1; }; }
[ "$(au_sums "$AU_LD/OP-30.json")" = "$au_s0" ] || { bad "a refused delegated op close must write nothing (autonomy-policy/FR-003)"; au_fail=1; }
au_cfg "$AU_POL"
au_ledger_ok "op close OP-30 --outcome-file $RF --by orchestrator" "the same op close once the grant matches again (autonomy-policy/FR-003)"
[ "$au_fail" -eq 0 ] && ok "under a stale grant a delegated form is refused naming the mismatch, nothing written; it passes once the grant matches (autonomy-policy/FR-003)"

rm -f "$HOME/.cache/hefesto/sessions/sid-au-deployer-0001.json" "$HOME/.cache/hefesto/sessions/sid-au-orchestrator-0001.json"
rm -rf -- "${au_t:?}"
