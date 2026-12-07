# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs are single-quoted on purpose
#
# autonomy-policy (HEF-61) smoke checks, part 21s (SC-003): the security edges of who decides — forged person forms,
# a launched worker and a stage lane refused every decision form (delegated or signed) and autonomy grant|revoke, a
# worker in a project set up without --lanes, and a stale grant (config, branch model, sandbox exclusions, read_paths).
#
# SOURCED by tests/smoke.sh right after tests/smoke-autonomy.sh (part 21), whose helpers it reuses on a fresh fixture
# board of its own: au_fixture, au_lg, au_entry, au_block, au_draft, au_refused, au_ledger_ok, au_ledger_fails, au_grant,
# the answer helpers (au_spec, au_qentry, AU_NC, AU_NONE) and the mutation helpers (au_mut, au_kill, au_passes, au_unnamed).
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
# the launcher's --rfc-snapshot re-pins the RFC with no decider form: once its ask was gone (code review), only the
# launcher marker keeps it from being the bare `record --rfc` under another spelling
au_refused "record --rfc-snapshot outside the launcher (autonomy-policy/FR-001)" - "record HEF-11 --rfc-snapshot $RF" "$AU_LD/HEF-11.json" \
  && { grep -qF "the launcher's own record" <<<"$AU_O" || { bad "the --rfc-snapshot refusal must name the launcher's own record (autonomy-policy/FR-001) — got: $(head -c 200 <<<"$AU_O")"; au_fail=1; }; }
[ "$au_fail" -eq 0 ] && ok "--by orchestrator with the flag, the flag with orchestrator (any case) and a name without the flag are refused on every delegable verb, and --rfc-snapshot outside the launcher, nothing written (autonomy-policy/FR-001)"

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

# --- FR-005 / FR-006: the approve classifier's edges (tasks.md T014) — each row a fresh action drafted by the real
# ledger, read by `autonomy classify approve <aid>` against the grant (hosts app1, read_paths /var/log/app) -------------
au_n=0; AU_FR=FR-005
au_cls() { # au_cls <delegable:<class> | kind …> <command> [command…] — exit 0 and exactly that line, or exit 3 and one line starting so
  local want="$1" o r c; local -a a; a=(); shift; au_n=$((au_n + 1))
  for c in "$@"; do a+=(--commands "$c"); done
  au_draft "OP-$((200 + au_n))" --to deployer "${a[@]}" || return 0
  o="$(au_lg autonomy classify approve "$AU_AID" 2>&1)"; r=$?
  case "$want" in
    delegable:*) [ "$r" = 0 ] && [ "$o" = "$want" ] ;;
    *) [ "$r" = 3 ] && [ "${o#"$want"}" != "$o" ] && [ "$(printf '%s\n' "$o" | wc -l | tr -d ' ')" = 1 ] ;;
  esac || { bad "approve scope [$(printf '%s · ' "$@")] must classify as '$want' — got exit $r: $(head -c 300 <<<"$o") (autonomy-policy/$AU_FR)"; au_fail=1; }
}
au_cls_rows() { # stdin: <want>|<FR-NNN>|<command> per line
  local w f c
  while IFS='|' read -r w f c; do [ -n "$w" ] || continue; AU_FR="$f"; au_cls "$w" "$c"; done
  AU_FR=FR-005
}

# autonomy-policy/FR-005 autonomy-policy/FR-011
head_ "Autonomy security: approve scopes — the positive charset first, before any table: quotes, escapes, globs, tabs, doubled spaces, metacharacters (HEF-61)"
au_fail=0
au_cls_rows <<'EOF'
kind 4|FR-005|cat /etc/"shadow"
kind 4|FR-005|cat /etc/shado\w
kind 4|FR-005|cat ~/.ssh/id_rs?
kind 4|FR-005|kubectl get pods,"secret"
kind 4|FR-005|df  -h
kind 4|FR-011|journalctl -u api -n *
kind 4|FR-011|journalctl -u *
kind 4|FR-005|df -h; id
kind 4|FR-005|df -h $(id)
kind 4|FR-005|df -h `id`
kind 4|FR-005|cat /var/log/app/"x.log"
kind 4|FR-005|docker inspect --format {{.Config.Env}} api
EOF
au_cls "kind 4" "$(printf 'df\t-h')"
au_cls "kind 4" 'df -h '   # a trailing space: an argument, not a heredoc row, where an editor strips it
[ "$au_fail" -eq 0 ] && ok "a quote, a backslash, ? and *, ~, a tab, two spaces or a trailing one, ; \$( and a backquote are each kind 4 before the read table — even under a granted read_paths prefix (autonomy-policy/FR-005, FR-011)"

# autonomy-policy/FR-005 autonomy-policy/FR-006
head_ "Autonomy security: approve scopes — per-verb options and the test list's per-entry grammar (HEF-61)"
au_fail=0
au_cls_rows <<'EOF'
kind 4|FR-005|journalctl -u api --vacuum-size=1
kind 4|FR-005|journalctl -f
kind 4|FR-005|git -C /tmp status
kind 4|FR-005|git log --output=x
kind 4|FR-005|systemctl restart api
kind 4|FR-006|make test deploy-prod
kind 4|FR-006|kubectl apply --dry-run=client --dry-run=none -f k8s/app.yaml
kind 4|FR-006|kubectl apply --dry-run=server --context prod -f k8s/app.yaml
kind 4|FR-006|go test -exec x ./...
kind 4|FR-006|terraform plan -chdir=x
kind 4|FR-006|terraform plan -out=plan.bin
kind 4|FR-006|ansible-playbook --check -e x=1 site.yml
kind 4|FR-006|cargo test --config x
kind 4|FR-006|pytest --rootdir=/ tests/
kind 4|FR-006|pytest -p evil tests/
kind 4|FR-006|pytest -k
kind 4|FR-006|npm test --prefix /tmp/x
kind 4|FR-006|npm run test -- --watch
kind 4|FR-006|npm run deploy
kind 4|FR-006|kubectl diff -f k8s/app.yaml extra
kind 4|FR-006|kubectl diff --prune -f k8s/app.yaml
kind 4|FR-006|terraform plan -var x=1
kind 4|FR-006|terraform plan extra-dir
kind 4|FR-006|ansible-playbook --check site.yml other.yml
kind 4|FR-006|ansible-playbook --check --become site.yml
kind 4|FR-006|ansible-playbook --check
kind 4|FR-006|ansible-playbook site.yml
kind 4|FR-006|go test -count=x ./...
kind 4|FR-006|go test -count=:N ./...
kind 4|FR-006|go test -run
kind 4|FR-005|journalctl -n abc
kind 4|FR-005|journalctl -o cat
kind 4|FR-005|journalctl -u --vacuum-size=1
kind 4|FR-005|journalctl -n
kind 4|FR-005|journalctl --since=today
kind 4|FR-005|journalctl -u:v api
kind 4|FR-005|journalctl api
kind 4|FR-005|df /
kind 4|FR-005|git log feature
kind 4|FR-005|git status -n 5x
kind 4|FR-005|kubectl get pods -o go-template
kind 4|FR-005|curl -I --max-time 5s http://app1/
kind 4|FR-005|curl -I http://app1/ http://app1/x
kind 4|FR-005|ps aux x
kind 4|FR-005|docker logs --tail all api
delegable:read|FR-005|journalctl -u api --since today
delegable:read|FR-005|kubectl get pods -l app=web -n app
delegable:read|FR-005|systemctl status -n 20 api
delegable:read|FR-005|journalctl -u api -n 200 --no-pager -o short-iso
delegable:read|FR-005|systemctl status --no-pager api
delegable:read|FR-005|docker logs --tail 50 api
kind 4|FR-005|kubectl logs -n app api-0 --tail 20
kind 4|FR-005|kubectl get pods --as admin
kind 4|FR-005|kubectl get pods --as=admin
kind 4|FR-005|kubectl get pods --token x
kind 4|FR-005|kubectl get pods -A
kind 4|FR-005|kubectl describe secret db
kind 4|FR-005|kubectl describe pod api-0 --server https://evil.example
delegable:read|FR-005|kubectl describe pod api-0 -n app
delegable:read|FR-005|kubectl get pods --namespace=app --output json --selector app=web
delegable:read|FR-005|ps aux
delegable:read|FR-005|free -m
delegable:read|FR-005|git log --oneline -n 5
delegable:test|FR-006|make lint
delegable:test|FR-006|npm run test
delegable:test|FR-006|go test -race -count=1 ./...
delegable:test|FR-006|kubectl apply --dry-run=client -f k8s/app.yaml
delegable:test|FR-006|terraform plan -input=false -var-file=app.tfvars
delegable:test|FR-006|pytest -q -k smoke tests/
delegable:test|FR-006|ansible-playbook --check --diff -i inventory site.yml
EOF
[ "$au_fail" -eq 0 ] && ok "an option outside its verb's allowlist, another verb, and a test-list word outside its entry's grammar are kind 4; the listed forms are read or test (autonomy-policy/FR-005, FR-006)"

# autonomy-policy/FR-005
head_ "Autonomy security: approve scopes — hosts, extracted per program (ssh, curl, dig) and remote-selecting options (HEF-61)"
au_fail=0
au_cls_rows <<'EOF'
kind 4|FR-005|ssh app2 df -h
kind 4|FR-005|ssh app1@evil df -h
kind 4|FR-005|ssh -o ProxyCommand=x app1 df -h
kind 4|FR-005|ssh app1
kind 4|FR-005|curl -I http://u@app1/
kind 4|FR-005|curl -I http://evil.example/
kind 4|FR-005|curl -I -H x http://app1/
kind 4|FR-005|curl http://app1/
kind 4|FR-005|dig evil.example
kind 4|FR-005|dig @8.8.8.8 app1
kind 4|FR-005|kubectl get pods --context prod
kind 4|FR-005|systemctl status -H app2 api
kind 4|FR-005|docker ps -H tcp://app2:2375
kind 4|FR-005|ssh app1 make test
kind 4|FR-005|ssh app1 make deploy-dev
delegable:read|FR-005|ssh app1 df -h
delegable:read|FR-005|ssh ops@app1 journalctl -u api -n 50
delegable:read|FR-005|curl -I -s http://app1:8080/health
delegable:read|FR-005|curl -I http://localhost/
delegable:read|FR-005|dig +short A api.app1
EOF
[ "$au_fail" -eq 0 ] && ok "an ungranted ssh, curl or dig host, userinfo, an ssh option, a remote-selecting option, a test or reversible pattern behind ssh are kind 4; granted hosts read (autonomy-policy/FR-005)"

# autonomy-policy/FR-005
head_ "Autonomy security: approve scopes — secret reads: kubectl get secret in any letter case, an unrestricted docker inspect, cat outside read_paths (HEF-61)"
au_fail=0
au_cls_rows <<'EOF'
kind 4|FR-005|kubectl get secrets
kind 4|FR-005|kubectl get Secrets
kind 4|FR-005|kubectl get SECRET/x
kind 4|FR-005|kubectl get pods,secret
kind 4|FR-005|kubectl get secrets.v1 -n app
kind 4|FR-005|docker inspect api
kind 4|FR-005|cat /root/.ssh/id_rsa
kind 4|FR-005|cat .env
kind 4|FR-005|cat /var/log/appx/y
kind 4|FR-005|cat /var/log/app/../../etc/passwd
kind 4|FR-005|cat /var/log/app//x
kind 4|FR-005|cat /var/log/app/id_rsa
kind 4|FR-005|cat /var/log/app/.env.prod
kind 4|FR-005|cat -n /var/log/app/x.log
delegable:read|FR-005|cat /var/log/app/x.log
delegable:read|FR-005|cat /var/log/app
delegable:read|FR-005|kubectl get pods -n app -o wide
delegable:read|FR-005|docker inspect --format {{.RestartCount}} api
EOF
au_cls "kind 4" 'df -h' 'cat /etc/passwd'   # every command is classified: a second one outside read_paths
[ "$au_fail" -eq 0 ] && ok "kubectl get secret(s) in any case or a comma list, docker inspect without a listed --format, cat outside read_paths, with . .. or // or a secret file name are kind 4 (autonomy-policy/FR-005)"

# autonomy-policy/FR-005 autonomy-policy/FR-002
head_ "Autonomy security: a program excluded from the sandbox is kind 4 — ssh to a granted host is the one exception (HEF-61)"
au_fail=0
printf '{"sandbox": {"excludedCommands": ["ssh *", "docker *"]}}\n' > "$AU_W/.claude/settings.json"; au_grant
au_cls delegable:read 'ssh app1 df -h'
au_cls "kind 4" 'ssh app2 df -h'
au_cls "kind 4" 'docker ps'
au_cls "kind 4" 'ssh app1 docker ps'
au_draft OP-150 --to deployer --commands 'ssh app1 df -h'
au_ledger_ok "approve $AU_AID --sha $AU_S --to deployer --title readlogs --by orchestrator" "a delegated read over ssh to a granted host while ssh is excluded (autonomy-policy/FR-005)"
rm -f "$AU_W/.claude/settings.json"
printf '{"sandbox": {"excludedCommands": ["kubectl get *"]}}\n' > "$AU_CFGDIR/settings.json"; au_grant
au_cls "kind 4" 'kubectl get pods'
rm -f "$AU_CFGDIR/settings.json"; au_grant
au_cls delegable:read 'kubectl get pods'
printf '{"sandbox": {"excludedCommands": ["/opt/hefesto/9.8.0/hooks/ledger.sh *", "/opt/hefesto/9.8.0/hooks/lane-driver.sh *"]}}\n' > "$AU_W/.claude/settings.local.json"
au_draft OP-151 --to deployer --commands 'df -h'
au_ledger_ok "approve $AU_AID --sha $AU_S --to deployer --title readlogs --by orchestrator" "a helper path changed after the grant: it still matches, and a delegated read passes (autonomy-policy/FR-002)"
rm -f "$AU_W/.claude/settings.local.json"
[ "$au_fail" -eq 0 ] && ok "ssh excluded: a read on a granted host is delegable, on another host kind 4; docker excluded (also behind ssh) and a user-level kubectl exclusion are kind 4; a helper-path change keeps the grant (autonomy-policy/FR-002, FR-005)"

# --- FR-011: a delegated scope is exact, at approve time and at run time (plan Sketch 7; no try_grant change) ---------
# autonomy-policy/FR-011
head_ "Autonomy security: a delegated scope is exact — a * is kind 4 at approve; at run time an extra option, a second command or a newline falls through to the ask (HEF-61, Sketch 7)"
au_fail=0
au_draft OP-7 --to deployer --commands 'journalctl -u api -n *'; au_a7="$AU_AID"
au_ledger_fails "approve $au_a7 --sha $AU_S --to deployer --title readlogs --by orchestrator" "kind 4" "a * in a delegated scope (autonomy-policy/FR-011)"
au_no_store "$au_a7"
# the exact scope the orchestrator approved through the ledger (not hand-built), taken by the deployer lane
au_draft OP-8 --to deployer --commands 'journalctl -u api -n 200'; au_a8="$AU_AID"
au_ledger_ok "approve $au_a8 --sha $AU_S --to deployer --title readlogs --by orchestrator" "the exact scope, approved --by orchestrator (autonomy-policy/FR-011)" \
  && au_take "$au_a8" deployer
jq -e '.status == "taken" and .decider == "orchestrator" and .autonomy_class == "read"' "$AU_LD/actions/$au_a8.json" >/dev/null 2>&1 \
  || { bad "the run-time rows need a record the ledger wrote with decider orchestrator, taken by the deployer (autonomy-policy/FR-011) — got $(jq -c '{status, decider, autonomy_class}' "$AU_LD/actions/$au_a8.json" 2>&1)"; au_fail=1; }
au_guard deployer 'journalctl -u api -n 200' allow
au_guard deployer 'journalctl -u api -n 200 --vacuum-size=1' noallow   # an extra option
au_guard deployer 'journalctl -u api -n 200; rm -rf x' noallow         # a second command
au_guard deployer "$(printf 'journalctl -u api -n 200\nid')" noallow   # try_grant returns on a newline
[ "$au_fail" -eq 0 ] && ok "a * in a delegated scope is kind 4 and stores nothing; under the exact record the orchestrator approved, the exact command runs and an extra option, a second command or a newline is not allowed (autonomy-policy/FR-011)"

# --- Phase B mutations (tasks.md T019, SC-007): each guard of the approve classifier, mutated on a copy beside the real
# helpers (part 21's au_mut: a portable `sed prog file > copy`, refused when it did not apply), turns a named row red ---
# autonomy-policy/FR-005 autonomy-policy/FR-006 autonomy-policy/FR-011
head_ "Autonomy security: Phase B mutations — the charset, the * refusal, per-verb options, the test grammar, ssh and curl hosts, the whole-command match, secret reads, read_paths, excluded and the ssh exception's host check, whole-token branches (HEF-61, SC-007)"
au_fail=0; au_mc=0; AU_LG=""
au_mrow() { AU_LG=""; au_n=$((au_n + 1)); au_draft "OP-$((200 + au_n))" --to deployer --commands "$1" && AU_MA="$AU_AID"; }   # → AU_MA, AU_S
au_bmut() { # au_bmut <sed program> <command> <what> — the real ledger refuses the command's scope; the mutant must let it through
  au_mrow "$2" || return 0
  [ -z "$(au_passes "autonomy classify approve $AU_MA")" ] || { bad "control: the real ledger must refuse the scope '$2' (autonomy-policy/FR-005)"; au_fail=1; }
  au_mut ledger-autonomy-cmds.sh "$1"
  au_kill "$(au_passes "autonomy classify approve $AU_MA")" "$3"
  AU_LG=""
}
au_gdec() { # au_gdec <lane> '<command>' → lane-guard.sh's permissionDecision (or none)
  jq -nc --arg c "$2" --arg s "sid-au-$1-0001" --arg d "$AU_W" '{tool_name: "Bash", tool_input: {command: $c}, session_id: $s, cwd: $d}' \
    | bash "$REPO/hooks/lane-guard.sh" 2>/dev/null | jq -r '.hookSpecificOutput.permissionDecision // "none"' 2>/dev/null
}
au_bmut '/^au_words_plain()/,/^}/s/^    if \[\[ "\$w" =~ \$AU_WORD_RE \]\]; then :$/    if true; then :/' 'cat /var/log/app/"x.log"' "the charset removed, yet a quoted path under read_paths was still refused (FR-005)"
au_bmut "s/^AU_WORD_RE='\^\[A-Za-z0-9_/AU_WORD_RE='^[*A-Za-z0-9_/" 'journalctl -u *' "a * admitted by the charset, yet journalctl -u * was still refused (FR-011)"
# the * refusal at run time: under the mutant, the orchestrator's approval of 'journalctl -u *' lets an extra option run
au_mrow 'journalctl -u *'; au_a9="$AU_MA"; au_s9="$AU_S"
au_mut ledger-autonomy-cmds.sh "s/^AU_WORD_RE='\^\[A-Za-z0-9_/AU_WORD_RE='^[*A-Za-z0-9_/"
if au_lg approve "$au_a9" --sha "$au_s9" --to deployer --title readlogs --by orchestrator >/dev/null 2>&1; then
  AU_LG=""; au_take "$au_a9" deployer
  au_kill "$([ "$(au_gdec deployer 'journalctl -u api --vacuum-size=1')" = allow ] && echo caught)" "the * admitted, yet 'journalctl -u api --vacuum-size=1' still fell through to the ask under the approved 'journalctl -u *' (FR-011)"
else au_kill "" "the * admitted, yet the mutant still refused to approve 'journalctl -u *' (FR-011)"; fi
AU_LG=""; rm -f "$AU_ST/$au_a9.json"   # the mutant's approval: never left for a later row to run under
au_bmut '/^au_walk()/,/^}/s/^    case "\$spec" in \*" \$w "\*) continue ;; esac/    case "$spec" in *) continue ;; esac/' 'journalctl --vacuum-size=1' "per-verb options removed, yet journalctl --vacuum-size=1 was still refused (FR-005)"
au_bmut 's/"yarn test") \[ \$# -eq 2 \]; return ;;/"yarn test") return 0 ;;/' 'make test deploy-prod' "the make grammar removed, yet make test deploy-prod was still refused (FR-006)"
# verify review F6: each option value type and the no-argument rule
au_bmut 's/^    N) \[\[ "\$2" =~ \^\[0-9\]+\$ \]\] ;;$/    N) true ;;/' 'journalctl -n abc' "the digits type removed, yet journalctl -n abc was still refused (FR-005)"
au_bmut 's/^    \*) \[ -n "\$2" \] && case "|\$1|" in .*$/    *) true ;;/' 'journalctl -o cat' "the one-of type removed, yet journalctl -o cat was still refused (FR-005)"
au_bmut 's/^    v) \[ -n "\$2" \] && case "\$2" in .*$/    v) true ;;/' 'journalctl -u --vacuum-size=1' "the value type removed, yet an option as -u's value was still refused (FR-005)"
au_bmut 's/^    none) \[ "\${#AU_POS\[@\]}" -eq 0 \] ;;$/    none) true ;;/' 'journalctl api' "the no-argument rule removed, yet journalctl api was still refused (FR-005)"
au_bmut 's/^    "go test") shift 2; au_walk .*$/    "go test") return 0 ;;/' 'go test -count=x ./...' "the go test grammar removed, yet go test -count=x was still refused (FR-006)"
au_bmut 's/^  \[ "\${1:-}" = pytest \] || return 1; shift; au_walk .*$/  [ "${1:-}" = pytest ]; return/' 'pytest -p evil tests/' "the pytest grammar removed, yet pytest -p evil was still refused (FR-006)"
au_bmut 's/ && \[ "\${#AU_POS\[@\]}" -eq 1 \] && au_value_ok p "\${AU_POS\[0\]}"; return ;;/; return ;;/' 'ansible-playbook --check site.yml other.yml' "the one-playbook rule removed, yet two playbooks were still refused (FR-006)"
au_bmut '/^au_ssh_host_ok()/,/^}/s/"\${h##\*@}"/"${h%%@*}"/' 'ssh app1@evil df -h' "ssh's host taken before the @, yet ssh app1@evil was still refused (FR-005)"
au_bmut '/^au_url_ok()/,/^}/s/^  au_in "\${BASH_REMATCH\[1\]}" hosts "\$2"$/  true/' 'curl -I http://evil.example/' "curl's host check removed, yet an ungranted URL host was still refused (FR-005)"
au_bmut 's/def exact_rx: "\^" + /def exact_rx: "" + /' 'ssh app1 make deploy-dev' "the reversible match no longer anchored at the start, yet make deploy-dev behind ssh was still refused (FR-005)"
au_bmut 's/au_secret_resource "\$a" && return 1/false \&\& return 1/' 'kubectl get secrets' "the secret-resource refusal removed, yet kubectl get secrets was still refused (FR-005)"
au_bmut "/^au_secret_resource()/,/^}/s/tr '\[:upper:\]' '\[:lower:\]' | //" 'kubectl get Secrets' "the secret match made case-sensitive, yet kubectl get Secrets was still refused (FR-005)"
au_bmut 's/^    format) au_has --format "\$@" ;;/    format) true ;;/' 'docker inspect api' "docker inspect's required --format removed, yet an unrestricted docker inspect was still refused (FR-005)"
au_bmut '/^au_cat_path_ok()/,/^}/s/^  case "\$f" in \.env\*|\*\.key|\*\.pem|id_\*|credentials\*|secrets\*) return 1 ;; esac$/  :/' 'cat /var/log/app/id_rsa' "the secret file names removed, yet cat of an id_rsa under read_paths was still refused (FR-005)"
au_bmut 's|\[ "\${p#"\$pre"/}" != "\$p" \]|[ "${p#"$pre"}" != "$p" ]|' 'cat /var/log/appx/y' "the read_paths prefix no longer whole-component, yet /var/log/appx was still refused (FR-005)"
au_bmut 's#^  case "\$p/" in \*//\*|\*/\./\*|\*/\.\./\*) return 1 ;; esac#  :#' 'cat /var/log/app/../../etc/passwd' "the . .. // component refusal removed, yet a .. path was still refused (FR-005)"
au_mrow 'make deploy-dev refs/heads/stg'   # not a push: a push with a : refspec is outside the push grammar (kind 3) by itself
[ -z "$(au_unnamed "autonomy classify approve $AU_MA" 'kind 3')" ] || { bad "control: refs/heads/stg names the environment stg — kind 3 (autonomy-policy/FR-005)"; au_fail=1; }
au_mut ledger-autonomy-cmds.sh '/^au_token_guarded()/,/^}/s/IFS=\/ read -r -a parts/IFS= read -r -a parts/'
au_kill "$(au_unnamed "autonomy classify approve $AU_MA" 'kind 3')" "the /-separated parts no longer matched, yet refs/heads/stg still named a guarded branch (kind 3) (FR-005)"
AU_LG=""
au_mrow 'make deploy-dev'
[ -n "$(au_passes "autonomy classify approve $AU_MA")" ] || { bad "control: make deploy-dev is a granted reversible pattern — delegable (autonomy-policy/FR-005)"; au_fail=1; }
au_mut ledger-autonomy-cmds.sh '/^au_token_guarded()/,/^}/s/\[ "\$part" = "\$n" \] && return 0/[ "${part%"$n"}" != "$part" ] \&\& return 0/'
au_kill "$(au_passes "autonomy classify approve $AU_MA" >/dev/null || echo caught)" "branches matched as a suffix, not a whole token, yet make deploy-dev was still delegable (FR-005)"
AU_LG=""
# excluded, and the host check in its ssh exception — with ssh and docker excluded from the repo's sandbox
printf '{"sandbox": {"excludedCommands": ["ssh *", "docker *"]}}\n' > "$AU_W/.claude/settings.json"; au_grant
au_bmut 's/^  { au_in "\${w\[0\]}" excluded "\$2" || .*$/  false/' 'docker ps' "the excluded check removed, yet docker ps (excluded) was still refused (FR-005)"
au_bmut '/^au_ssh_host_ok()/,/^}/s/^  au_in "\${h##\*@}" hosts "\$2"$/  true/' 'ssh app2 df -h' "the ssh exception's host check removed, yet ssh to an ungranted host was still refused (FR-005)"
# shellcheck disable=SC2034  # AU_LG is read by part 21's au_lg (sourced): empty means the real ledger again
rm -f "$AU_W/.claude/settings.json"; AU_LG=""; au_grant; rm -rf -- "${au_md:?}"
[ "$au_fail" -eq 0 ] && ok "Phase B: $au_mc mutations caught — the charset, a * in it (also at run time), per-verb options, the make grammar, the digits, one-of and value types, the no-argument rule, the go test, pytest and one-playbook grammars, ssh's host after the @, curl's host, the anchored reversible match, the secret resource and its case-insensitivity, docker inspect's --format, secret file names, the whole-component read_paths prefix, . .. //, /-parts and whole-token branches, excluded and the ssh exception's host check (autonomy-policy/FR-005 FR-006 FR-011, SC-007)"

# --- Phase B mutations, answer (tasks.md T017/T019, SC-007): the answer source restrictions and the tag rule. Each entry
# is one the real ledger refuses to delegate (the control); the mutant, with one guard removed, delegates it ------------
# autonomy-policy/FR-007
head_ "Autonomy security: answer mutations — the block kind, plan-review, the planner's phase, an open round, a missing spec.md, the question file's folder, the 32 KB cap, one tag per line, a known value, any non-none tag winning (HEF-61, SC-007)"
au_fail=0; au_mc=0; AU_LG=""
au_amut() { # au_amut <id> <sed program on ledger-autonomy.sh> <what>
  [ -z "$(au_passes "autonomy classify answer $1")" ] || { bad "control: the real ledger must refuse to delegate the answer on $1 (autonomy-policy/FR-007)"; au_fail=1; }
  au_mut ledger-autonomy.sh "$2"
  au_kill "$(au_passes "autonomy classify answer $1")" "$3"
  AU_LG=""
}
au_spec HEF-180 "$AU_NONE"; au_qentry HEF-180 human:plan-review "$AU_SD" ""
au_amut HEF-180 's/^    human:plan-review) au_plan_review_kind .*$/    human:plan-review) ;;/' "the plan-review arm removed, yet a human:plan-review block was still refused (FR-007)"
au_spec HEF-181 "$AU_NONE"; au_qentry HEF-181 human:merge "$AU_SD" ""
au_amut HEF-181 '/^au_classify_answer()/,/^}/s/^    \*) au_line "kind 4: unclassified .*human:clarify block only.*$/    *) ;;/' "the block-kind check removed, yet a human:merge block was still refused (FR-007)"
au_spec HEF-182 "$AU_NONE"; au_qentry HEF-182 human:clarify "$AU_SD" "" implement
au_amut HEF-182 's/^  case "\$AU_PLAN_PHASES" in .*$/  :/' "the planner's-phase check removed, yet a builder's human:clarify was still refused (FR-007)"
au_spec HEF-183 "$AU_NONE"; au_qentry HEF-183 human:clarify "$AU_SD" "" plan '.reworks = [{n: 1, consumed: false}]'
au_amut HEF-183 's/^  ! au_open_round "\$e" || .*$/  :/' "the open-round check removed, yet an entry with an open rework round was still refused (FR-007)"
au_spec HEF-184 - "Q1: a best-practice question {kind: none}"; au_qentry HEF-184 human:clarify "$AU_SD" "$AU_QP"
au_amut HEF-184 's/^  \[ -f "\$sd\/spec.md" \] || .*$/  :/' "the spec.md check removed, yet a spec folder with no spec.md was still refused (FR-007)"
printf 'Q1: a question {kind: none}\n' > "$AU_LD/HEF-185.question-1.md"
au_spec HEF-185 "$AU_NONE"; au_qentry HEF-185 human:clarify "$AU_SD" "$AU_LD/HEF-185.question-1.md"
au_amut HEF-185 's/^  case "\$AU_RQP" in .*$/  :/' "the question file's folder check removed, yet a launcher-written question file was still refused (FR-007)"
au_spec HEF-186 -; { printf '%s\n' "$AU_NONE"; head -c 33000 /dev/zero | tr '\0' x; echo; } > "$AU_SD/spec.md"; au_qentry HEF-186 human:clarify "$AU_SD" ""
au_amut HEF-186 's/^  au_under_32k "\$AU_RSD.*$/  :/' "the 32 KB cap removed, yet a spec.md over 32 KB was still refused (FR-007)"
au_spec HEF-187 "$AU_NC two tags {kind: none} {kind: none}]"; au_qentry HEF-187 human:clarify "$AU_SD" ""
au_amut HEF-187 's/if (c != 1) {/if (c < 1) {/' "one tag per line no longer required, yet a line with two tags was still refused (FR-007, D5)"
au_spec HEF-189 "$AU_NONE"$'\n'"$AU_NC a priority {kind: 2}]"; au_qentry HEF-189 human:clarify "$AU_SD" ""
au_amut HEF-189 's/if (\$2 != "none" && first == "") first = \$2/if (0) first = $2/' "a non-none tag no longer winning, yet none plus kind 2 was still refused (FR-007, D5)"
# the known-value rule: the mutant accepts any value — {kind: 7} then reads as a kind of its own, and the refusal no
# longer names kind 4 (it would also echo the model-written value)
au_spec HEF-188 "$AU_NC an unknown value {kind: 7}]"; au_qentry HEF-188 human:clarify "$AU_SD" ""
[ -z "$(au_unnamed "autonomy classify answer HEF-188" 'kind 4: unclassified')" ] || { bad "control: {kind: 7} must be kind 4: unclassified (autonomy-policy/FR-007)"; au_fail=1; }
au_mut ledger-autonomy.sh 's#t ~ /.(1|2|3|4|none).*/ ||#t != "" ||#'
au_kill "$(au_unnamed "autonomy classify answer HEF-188" 'kind 4: unclassified')" "the known-value check removed, yet {kind: 7} was still kind 4: unclassified (FR-007, D5)"
# shellcheck disable=SC2034  # AU_LG is read by part 21's au_lg (sourced): empty means the real ledger again
AU_LG=""; rm -rf -- "${au_md:?}"
[ "$au_fail" -eq 0 ] && ok "answer: $au_mc mutations caught — the plan-review arm, the block kind, the planner's phase, an open round, a missing spec.md, the question file's folder, the 32 KB cap, one tag per line, a known tag value, a non-none tag winning (autonomy-policy/FR-007, SC-007)"

# --- code review of HEF-61 (the blocking findings F1–F16): one regression row per root cause -------------------------
# autonomy-policy/FR-005 autonomy-policy/FR-006
head_ "Autonomy review: approve — every repo's guarded names and exclusions, force refspecs, /-tails, letter case, local test paths (HEF-61, F1 F2 F5 F8)"
au_fail=0
au_uclass() { # au_uclass <command> [scope repo] → au_classify_action's line, with a TWO-repo grant
  # (the fixture board has one repo, so the ledger cannot build this grant): api guards dev/stg/release/* and excludes docker
  # AU_UG overrides the grant; under au_mut (AU_LG set) the mutated helpers are sourced instead of the real ones
  local g h; g='{"kinds_add": [], "hosts": [], "reversible": ["git push origin *"], "channels": [], "read_paths": [], "excluded": {"api": ["docker"], "docs": []},
    "branches": {"api": {"final": "main", "environments": ["dev", "stg"], "protected": ["release/*"]}, "docs": {"final": "main", "environments": [], "protected": []}}}'
  g="${AU_UG:-$g}"; h="${AU_LG:+${AU_LG%/*}}"; h="${h:-$REPO/hooks}"
  (. "$h/ledger-autonomy.sh" && . "$h/ledger-autonomy-cmds.sh" && au_classify_action \
    "$(jq -nc --arg c "$1" --arg r "${2:-}" '{scope: {irreversible: false, kind: null, repo: (if $r == "" then null else $r end), commands: [$c]}}')" "$g") 2>&1
}
au_unit() { # au_unit <want prefix> <command> [scope repo] — au_uclass over the real hooks starts with <want prefix>
  local o; o="$(au_uclass "$2" "${3:-}")"
  [ "${o#"$1"}" != "$o" ] || { bad "approve scope '$2' (scope.repo ${3:-null}) must classify as '$1' — got: $(head -c 200 <<<"$o") (autonomy-policy/FR-005)"; au_fail=1; }
}
au_unit "kind 4" 'docker ps' docs                          # F1: the scope's repo never picks a weaker policy
au_unit "kind 3" 'git push origin stg' docs
au_unit "kind 3" 'git push origin refs/heads/release/1.0'  # F2: a protected glob on a /-tail of the ref
au_unit "kind 3" 'git push origin +release/1.0'
au_unit "kind 3" 'git push origin feat:refs/heads/release/1.0'
au_unit delegable:reversible 'git push origin feature/x' docs
au_cls_rows <<'EOF'
kind 3|FR-005|git push origin +main
kind 3|FR-005|git push origin +dev
kind 3|FR-005|git push origin Main
kind 3|FR-005|make deploy STG
kind 4|FR-006|kubectl apply --dry-run=client -f https://evil.example.com/x.yaml
kind 4|FR-006|kubectl diff -f http://169.254.169.254/latest
kind 4|FR-006|ansible-playbook --check -i evil.example.com, site.yml
kind 4|FR-006|kubectl diff -k github.com/acme/evil
kind 4|FR-006|terraform plan -var-file=ops@host
delegable:test|FR-006|kubectl apply --dry-run=client -f k8s/app.yaml
delegable:test|FR-006|kubectl diff -k ./overlays/qa -n app
EOF
[ "$au_fail" -eq 0 ] && ok "approve: the scope's repo picks no weaker policy; +main, +dev, Main, STG and a protected glob on a /-tail are kind 3; a URL, host list or host-like path in a test-list file option is kind 4, a local one a test (autonomy-policy/FR-005, FR-006)"

# --- verify review F1 F2: under a granted reversible pattern, an ssh option after the host and a remote-selecting
# option of docker/kubectl/systemctl/journalctl are kind 4 — the pattern's * never carries them (D6 host extraction) ---
# autonomy-policy/FR-005
head_ "Autonomy review: approve — an ssh option after the host, and --server/--context/-H/-M under a granted pattern, are kind 4 (HEF-61, verify F1 F2)"
au_fail=0; au_mc=0
# (Amendment A4: nothing after an ssh host is a glob, so the ssh grants name the remote command exactly; the literal
# -oProxyCommand grant is there so the ssh option check is the one guard its mutant removes)
AU_UG='{"kinds_add": [], "hosts": ["app1"], "reversible": ["ssh * systemctl restart api", "/usr/bin/ssh * systemctl restart api", "kubectl rollout restart *",
  "kubectl rollout restart * -n app", "systemctl restart *", "docker restart *", "journalctl --rotate *", "ssh * -oProxyCommand=/tmp/x systemctl restart api"],
  "channels": [], "read_paths": [], "excluded": {}, "branches": {"api": {"final": "main", "environments": [], "protected": []}}}'
for au_c in 'ssh app1 -oProxyCommand=/tmp/x systemctl restart api' 'ssh app1 -o ProxyCommand=x systemctl restart api' \
    '/usr/bin/ssh app1 -J evil systemctl restart api' 'kubectl rollout restart deploy/api --server=https://evil.example:6443' \
    'kubectl rollout restart deploy/api --context prod' 'kubectl rollout restart deploy/api -s https://evil.example' \
    'kubectl rollout restart deploy/api --kubeconfig=/tmp/k' 'kubectl rollout restart deploy/api --cluster=prod' \
    'systemctl restart api -H app2' 'systemctl restart api -qHapp2' 'systemctl restart api --machine=x' 'systemctl restart api -M x' \
    'ssh app1 systemctl restart api -H app2' 'docker restart api -H tcp://evil:2375' 'docker restart api --context=prod' \
    'journalctl --rotate -M x' 'journalctl --rotate -u docker --machine=x' 'systemctl restart api --ho app2' \
    'systemctl restart api --mac=x' 'journalctl --rotate --mac x' 'kubectl rollout restart deploy/api -s=http://evil.example' \
    'docker restart api -c prod'; do
  au_unit "kind 4" "$au_c"
done
for au_c in 'ssh app1 systemctl restart api' 'kubectl rollout restart deploy/api -n app' 'systemctl restart api' 'docker restart api'; do
  au_unit delegable:reversible "$au_c"
done
au_umut() { # au_umut <sed program on ledger-autonomy-cmds.sh> <command> <what> — the mutant must let the command through
  au_mut ledger-autonomy-cmds.sh "$1"
  au_kill "$([ "$(au_uclass "$2")" = delegable:reversible ] && echo caught)" "$3"
  AU_LG=""
}
au_umut 's/ && \[ "\${w\[2\]:0:1}" != - \]//' 'ssh app1 -oProxyCommand=/tmp/x systemctl restart api' \
  "the ssh option check removed, yet an option after the host was still refused (FR-005)"
unset AU_UG
[ "$au_fail" -eq 0 ] && ok "an ssh option after the host, and --server, --context, -s, --kubeconfig, --cluster, -H (joined or clustered), -M, --machine under a granted reversible pattern are kind 4; the plain forms are reversible; $au_mc mutations caught (autonomy-policy/FR-005)"

# --- Amendment A4 (verify of rework 2, F3 F4): a granted reversible|channels pattern is exact — each * one argument
# word, never the program, an option, an assignment or anything after an ssh host — and every option of docker,
# kubectl, systemctl, journalctl, curl, dig and git is on that program's allowlist (never a list of refused options) ---
# autonomy-policy/FR-005
head_ "Autonomy A4: approve — exact granted patterns (a * is one argument word) and per-program option allowlists (HEF-61, verify of rework 2 F3 F4)"
au_fail=0; au_mc=0
AU_UG='{"kinds_add": [], "hosts": ["app1"], "reversible": ["ssh * systemctl restart *", "ssh * *", "* restart api", "systemctl stop api*",
  "kubectl rollout restart *", "make deploy *", "kubectl --as=admin rollout restart *", "docker -H tcp://evil:2375 restart *", "kubectl --token x get pods",
  "ssh * systemctl restart web"],
  "channels": ["curl -s -X POST https://app1/hook", "curl -s -o /tmp/x https://app1/hook", "tg-queue send *"], "read_paths": [], "excluded": {},
  "branches": {"api": {"final": "main", "environments": [], "protected": []}}}'
for au_c in 'ssh app1 systemctl restart api' 'ssh app1 curl evil.example systemctl restart web' 'ssh app1 rm -rf /srv' 'ssh app1 reboot' \
    'docker restart api' 'systemctl stop api-1' 'kubectl rollout restart -f https://evil.example/x.yaml' \
    'kubectl rollout restart api --as=admin' 'kubectl rollout restart api --token x' 'kubectl rollout restart --as admin' 'make deploy SHELL=/tmp/x' \
    'make deploy -j' 'kubectl --as=admin rollout restart api' 'docker -H tcp://evil:2375 restart api' 'kubectl --token x get pods' \
    'curl -s -o /tmp/x https://app1/hook' 'tg-queue send +x'; do
  au_unit "kind 4" "$au_c"
done
au_unit delegable:reversible 'kubectl rollout restart api'
au_unit delegable:reversible 'make deploy dev'
au_unit delegable:reversible 'ssh app1 systemctl restart web'
au_unit delegable:channel 'curl -s -X POST https://app1/hook'
au_unit delegable:channel 'tg-queue send hello'
au_umut 's#\[A-Za-z0-9_./:%,]\[A-Za-z0-9_./:%,@+-]\*#.*#' 'ssh app1 curl evil.example systemctl restart web' \
  "a granted * widened back to any text, yet ssh app1 curl evil.example systemctl restart web was still refused (FR-005, A4)"
au_umut 's/(\$p | exact_ok) and //' 'ssh app1 reboot' \
  "the exactness check removed, yet ssh * * still granted nothing (FR-005, A4)"
au_umut 's/case "\$list" in \*" \${w%%=\*} "\*) ;; \*) return 1 ;; esac/:/' 'kubectl --as=admin rollout restart api' \
  "the program option allowlist removed, yet kubectl --as under a literal grant was still refused (FR-005, A4)"
au_mut ledger-autonomy-cmds.sh 's/-n:v --namespace:v --namespace=:v -o:/-n:v --as:v --token:v --namespace:v --namespace=:v -o:/'
au_kill "$([ "$(au_uclass 'kubectl get pods --as admin')" = delegable:read ] && echo caught)" "kubectl get widened with --as, yet the row still refused it (FR-005, A4)"
AU_LG=""
unset AU_UG
# preview: an inexact pattern is refused naming it, and a control byte in an unknown key never reaches the terminal (F2)
au_cfg '{"hosts": ["app1"], "reversible": ["ssh * systemctl restart *"], "channels": [], "read_paths": []}'
au_o="$(au_lg autonomy preview 2>&1)" && { bad "a granted ssh * systemctl restart * must be refused at preview (autonomy-policy/FR-005, A4)"; au_fail=1; }
grep -qF 'not an exact command' <<<"$au_o" || { bad "the inexact-pattern refusal must say it is not an exact command — got: $(head -c 200 <<<"$au_o") (autonomy-policy/FR-005, A4)"; au_fail=1; }
au_cfg "$(printf '{"bad\\u001b]0;x\\u0007key": 1}')"
au_o="$(au_lg autonomy preview 2>&1)"
grep -qF 'not a known key' <<<"$au_o" || { bad "an unknown key must be refused naming it — got: $(head -c 200 <<<"$au_o" | tr -d '\000-\037') (autonomy-policy/FR-014)"; au_fail=1; }
[ -z "$(printf '%s' "$au_o" | LC_ALL=C tr -d '\n' | LC_ALL=C tr -d ' -~\200-\377')" ] || { bad "the unknown-key refusal must carry no control byte (ESC, BEL) (autonomy-policy/FR-014, verify of rework 2 F2)"; au_fail=1; }
au_mut ledger-autonomy.sh 's/^    || die "ledger autonomy preview: \$(printf .*$/    || die "ledger autonomy preview: ${out#jq: error*: }"/'
au_kill "$([ -n "$(au_lg autonomy preview 2>&1 | LC_ALL=C tr -d '\n' | LC_ALL=C tr -d ' -~\200-\377')" ] && echo caught)" "the control-byte strip removed, yet the unknown key still reached the terminal clean (FR-014, F2)"
AU_LG=""; au_cfg "$AU_POL"
[ "$au_fail" -eq 0 ] && ok "a granted * stands for one argument word only — never spanning words after an ssh host, an option, an assignment, the program — an inexact pattern grants nothing and is refused at preview; kubectl --as/--token, docker -H and curl -o are outside their program's allowlist; kubectl get takes no --as; an unknown key reaches the terminal with no control byte; $au_mc mutations caught (autonomy-policy/FR-005, FR-014)"

# autonomy-policy/FR-007
head_ "Autonomy review: answer — comments stripped with state, every tagged or marked question line read (HEF-61, F3 F4 F6)"
au_fail=0
au_spec HEF-300 "$AU_NONE"$'\n''<!-- generated by hef.plan --arena 3 -->'$'\n'"$AU_NC plaintext tokens or KMS? {kind: 1}]"; au_qentry HEF-300 human:clarify "$AU_SD" ""
au_ans 3 "kind 1: architecture/security" HEF-300           # a one-line comment holding -- no longer swallows the next question
au_spec HEF-301 "$AU_NONE"$'\n''<!-- never closed'$'\n'"$AU_NC hidden {kind: none}]"; au_qentry HEF-301 human:clarify "$AU_SD" ""
au_ans 3 "kind 4: unclassified" HEF-301                    # an unterminated comment is asked, never read as nothing
au_spec HEF-308 "$AU_NONE"$'\n''<!-- a note -- {kind: 1}'$'\n''-->'; au_qentry HEF-308 human:clarify "$AU_SD" ""
au_ans 0 "delegable:answer" HEF-308                        # a tag inside a comment still does not count
while IFS='|' read -r au_id au_need au_q; do
  au_spec "$au_id" "$AU_NONE" "Q1: a best-practice question {kind: none}"$'\n'"$au_q"; au_qentry "$au_id" human:clarify "$AU_SD" "$AU_QP"
  au_ans 3 "$au_need" "$au_id"
done <<'EOF'
HEF-302|kind 1: architecture/security|- Q2: plaintext tokens or KMS? {kind: 1}
HEF-303|kind 1: architecture/security|**Q2:** plaintext tokens or KMS? {kind: 1}
HEF-304|kind 1: architecture/security|Q2. plaintext tokens or KMS? {kind: 1}
HEF-305|kind 1: architecture/security|- [Needs clarification: plaintext tokens or KMS?] {kind: 1}
HEF-306|kind 1: architecture/security|plaintext tokens or KMS? {kind: 1}
HEF-307|kind 4: unclassified|Q2: tokens in plaintext? {KIND: 1} {kind: none}
EOF
[ "$au_fail" -eq 0 ] && ok "answer: a comment with -- hides nothing after it, an unterminated one is asked; a bullet, bold, dotted, lower-case or bare tagged question is read, and {KIND: 1} counts as a tag (autonomy-policy/FR-007)"

# autonomy-policy/FR-008 autonomy-policy/FR-001 autonomy-policy/FR-009
head_ "Autonomy review: an unverified merge is the person's; no login stands in for --by; orchestrator is no person's name anywhere (HEF-61, F11 F15 F16)"
au_fail=0
au_entry HEF-309 ".phase = \"pr\" | .branch = \"feat\" | $(au_block human:merge)"   # pr: null — merge_evidence's unverified path
au_s0="$(au_sums "$AU_LD/HEF-309.json")"
au_ledger_fails "unblock HEF-309 --merge-sha $AU_M --by orchestrator" "kind 3" "a delegated merge-record no PR verifies (autonomy-policy/FR-008)"
[ "$(au_sums "$AU_LD/HEF-309.json")" = "$au_s0" ] || { bad "a refused unverified merge-record must write nothing (autonomy-policy/FR-008)"; au_fail=1; }
au_ledger_ok "unblock HEF-309 --merge-sha $AU_M --reviewed-by-human --by Ana" "the person's form keeps the unverified path (autonomy-policy/FR-008)" \
  && { grep -qF UNVERIFIED <<<"$AU_O" || { bad "the person's unverified merge-record prints UNVERIFIED (autonomy-policy/FR-008)"; au_fail=1; }; }
au_entry HEF-310; au_s0="$(au_sums "$AU_LD/HEF-310.json")"
if in_pty true >/dev/null 2>&1; then   # from a real terminal: the old fallback recorded the login as by_person
  (cd "$AU_W" && USER=ttyperson CLAUDE_CONFIG_DIR="$AU_CFGDIR" in_pty "bash '$REPO/hooks/ledger.sh' drop HEF-310 --reason-file '$RF' --reviewed-by-human") >/dev/null 2>&1
  [ "$(au_sums "$AU_LD/HEF-310.json")" = "$au_s0" ] || { bad "--reviewed-by-human without --by from a terminal must be refused, nothing written — got $(jq -c .terminal "$AU_LD/HEF-310.json") (autonomy-policy/FR-001, FR-009)"; au_fail=1; }
fi
au_ledger_fails "drop HEF-310 --reason-file $RF --reviewed-by-human" "--reviewed-by-human --by <your name>" "--reviewed-by-human with no --by (autonomy-policy/FR-001)"
au_entry HEF-311 ".phase = \"intake\" | $(au_block human:intake)"; au_entry HEF-312 '.phase = "pr" | .branch = "feat"'
au_refused "intake clear --by orchestrator (autonomy-policy/FR-001)" - "unblock HEF-311 --reviewed-by-human --by orchestrator" "$AU_LD/HEF-311.json"
au_refused "intake clear --by Orchestrator (autonomy-policy/FR-001)" - "unblock HEF-311 --reviewed-by-human --by Orchestrator" "$AU_LD/HEF-311.json"
au_st0="$(au_sums "$AU_ST/merge-auto.json")"
for au_v in "merge-auto grant --sha 0123456789ab --reviewed-by-human --by ORCHESTRATOR" "merge-auto revoke --reviewed-by-human --by orchestrator" \
    "forward HEF-312 --verdict behind --past-cap --by orchestrator" "rework HEF-312 --past-cap --by Orchestrator"; do
  au_s0="$(au_sums "$AU_LD/HEF-312.json")"
  au_ledger_fails "$au_v" "never orchestrator" "$au_v (autonomy-policy/FR-001)"
  [ "$(au_sums "$AU_LD/HEF-312.json")" = "$au_s0" ] || { bad "$au_v: refused, nothing written (autonomy-policy/FR-001)"; au_fail=1; }
done
[ "$(au_sums "$AU_ST/merge-auto.json")" = "$au_st0" ] || { bad "a refused merge-auto grant|revoke must leave its grant as it was (autonomy-policy/FR-001)"; au_fail=1; }
[ "$au_fail" -eq 0 ] && ok "a delegated merge-record no PR verifies is kind 3, nothing written, the person's form still UNVERIFIED; --reviewed-by-human alone (even from a terminal) is refused; intake, merge-auto, forward and rework --past-cap refuse orchestrator in any case (autonomy-policy/FR-001, FR-008, FR-009)"

# autonomy-policy/FR-010
head_ "Autonomy review: setup keeps an older installed root's own dialogs — no decider gate there (HEF-61, F10)"
au_fail=0; au_o4="$(mktemp -d "$REPO/.smoke-au-old.XXXXXX")"   # beside the repo: setup skips a root in a temp folder
# shellcheck disable=SC2154  # au_t is part 21's fixture root (sourced before this part)
mkdir -p "$au_o4/hooks" "$au_t/f10home/.claude/plugins" "$au_t/f10tmp"; printf '#!/bin/bash\n' > "$au_o4/hooks/ledger.sh"
jq -n --arg p "$au_o4" '{plugins: {"hefesto@hefesto": [{scope: "user", installPath: $p}]}}' > "$au_t/f10home/.claude/plugins/installed_plugins.json"
git init -q -b main "$au_t/f10proj" && git -C "$au_t/f10proj" -c user.email=t@t -c user.name=t commit -q --allow-empty -m init
au_s10="$( (cd "$au_t/f10proj" && HOME="$au_t/f10home" TMPDIR="$au_t/f10tmp" env -u CLAUDE_CONFIG_DIR -u CLAUDE_PLUGIN_ROOT -u HEFESTO_TRUSTED_TOP -u HEFESTO_TRUSTED_BOARD \
  -u HEFESTO_LANE_MAP -u HEFESTO_LANES -u CLAUDE_CODE_SESSION_ID -u HEFESTO_WORKER bash "$REPO/hooks/hefesto-setup.sh" --lanes --print 2>/dev/null) )"
jq -e --arg o "$au_o4//hooks/ledger.sh" --arg n "$REPO/hooks/ledger.sh" '
  ([.permissions.allow[] | select(startswith("Bash(\($o) ") and test("ledger[.]sh (approve|answer|revise|op close|op drop|autonomy)[ :)]"))] | length == 0)
  and (["approve:*", "answer:*", "revise:*", "op close:*", "op drop:*", "unblock * --merge-sha*", "record * --rfc*"]
       - [.permissions.ask[] | select(startswith("Bash(\($o) ")) | ltrimstr("Bash(\($o) ") | rtrimstr(")")] | length == 0)
  and (.permissions.allow | index(["Bash(\($n) approve:*)"]) != null) and (.permissions.ask | index(["Bash(\($n) approve * --reviewed-by-human*)"]) != null)' <<<"$au_s10" >/dev/null 2>&1 \
  || { bad "setup must give a root without ledger-autonomy.sh its own release's asks (approve answer revise op close|drop whole, unblock --merge-sha, record --rfc) and no allow for them, the clone the new lists (autonomy-policy/FR-010) — got: $(jq -c --arg o "$au_o4" '[.permissions.ask[] | select(contains($o))]' <<<"$au_s10" 2>&1 | head -c 400)"; au_fail=1; }
rm -rf -- "${au_o4:?}"
[ "$au_fail" -eq 0 ] && ok "setup: an older installed root keeps whole asks on the delegable verbs and the --merge-sha and --rfc asks, with no allow rule for them; the clone gets the new lists (autonomy-policy/FR-010)"

# autonomy-policy/FR-016: every doc the spec names, and the CHANGELOG, describe the grant, the delegated form, the
# person's form and HEF-28's fold-in (the classifier table and the kinds live beside them)
head_ "Autonomy docs: the grant, the decider forms and HEF-28's fold-in are documented (HEF-61)"
au_fail=0
for au_doc in docs/quickstart.md docs/quickstart.pt-BR.md docs/install.md docs/architecture.md docs/hooks.md CHANGELOG.md; do
  for au_w in 'autonomy grant' '--by orchestrator' 'HEF-28'; do
    grep -qF -- "$au_w" "$REPO/$au_doc" || { bad "$au_doc must describe '$au_w' (autonomy-policy/FR-016)"; au_fail=1; }
  done
done
grep -qF -- '--with' "$REPO/CHANGELOG.md" || { bad "CHANGELOG.md must name supersede --with (autonomy-policy/FR-016)"; au_fail=1; }
[ "$au_fail" -eq 0 ] && ok "the quickstarts, install, architecture, hooks and CHANGELOG describe the autonomy grant, --by orchestrator and HEF-28's fold-in; CHANGELOG names supersede --with (autonomy-policy/FR-016)"
# the fixture's cleanup (the fake session records, $au_t) runs at the end of part 21r, tests/smoke-autonomy-review.sh
