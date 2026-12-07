# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs are single-quoted on purpose
#
# autonomy-policy (HEF-61) smoke checks, part 21s2: the code-review and verify regression rows of the security edges,
# split from tests/smoke-autonomy-security.sh (part 21s) to keep each file under 500 code lines. SOURCED by
# tests/smoke.sh right after part 21s, whose fixture board and helpers it reuses; the fixture's cleanup runs at the end
# of part 21r, tests/smoke-autonomy-review.sh.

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
