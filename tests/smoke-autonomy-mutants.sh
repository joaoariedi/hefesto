# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs are single-quoted on purpose
# shellcheck disable=SC2154  # au_* fixture paths and helpers are part 21's (tests/smoke-autonomy.sh), sourced just before
# shellcheck disable=SC2034  # AU_LG is read by part 21's helpers (au_lg), defined in tests/smoke-autonomy.sh
#
# autonomy-policy (HEF-61) smoke checks, part 21m: the Phase A mutations, split out of part 21 (tests/smoke-autonomy.sh)
# to keep each file under the 500-code-line limit (suite-tiers, HEF-85). SOURCED by tests/smoke.sh right after part 21,
# whose fixture and helpers it uses; never run on its own.

# --- Phase A mutations (tasks.md T013, SC-007): each guard, mutated on a copy beside the real helpers, turns a row red ---
# autonomy-policy/FR-001 autonomy-policy/FR-002 autonomy-policy/FR-003 autonomy-policy/FR-004 autonomy-policy/FR-011
head_ "Autonomy: Phase A mutations — the decider-form refusals, the positive gate's two halves, the grant match, the worker refusal, ownership, the person-only refusals, the branch-model pin (HEF-61, SC-007)"
mut_fixture_of smoke-autonomy.sh
au_fail=0; au_md="$au_t/mut"
# suite-tiers: au_mut and au_kill run only inside registered mutation blocks — a did-not-apply or a survivor is the
# block's own verdict (no au_fail, no au_mc: the per-block results are the count, D12)
au_mut() { # au_mut <file in hooks/> <sed program> → AU_LG: a ledger.sh whose part <file> is mutated, the rest the real helpers
  local f; rm -rf -- "${au_md:?}"; mkdir -p "$au_md"
  for f in "$REPO"/hooks/*.sh; do ln -s "$f" "$au_md/${f##*/}"; done
  rm -f "$au_md/$1"; sed "$2" "$REPO/hooks/$1" > "$au_md/$1"
  cmp -s "$REPO/hooks/$1" "$au_md/$1" && bad "autonomy mutation did not apply ($1): $2"
  AU_LG="$au_md/ledger.sh"
}
au_kill() { [ "$1" = caught ] || bad "mutation survived: $2"; }
mut_helper au_kill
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
if mut_begin hooks/ledger-autonomy.sh "the name-the-decider refusal removed"; then
  au_mut ledger-autonomy.sh '/^decider_gate() {/,/^}/s/^  \[ "\$RBY" = orchestrator \] || die/  true || die/'
  au_kill "$(au_passes "revise HEF-40 --file $RF")" "the 'name the decider' refusal removed, yet neither form was still refused (FR-001)"
  mut_end; fi
if mut_begin hooks/ledger-autonomy.sh "the delegated form's --decision-kind refusal removed"; then
  au_mut ledger-autonomy.sh '/^decider_gate() {/,/^}/s/^  \[ -z "\${DKIND:-}" \] || die/  true || die/'
  au_kill "$(au_passes "revise HEF-41 --file $RF --by orchestrator --decision-kind 2")" "the delegated form's --decision-kind refusal removed, yet it was still refused (FR-001)"
  mut_end; fi
if mut_begin hooks/ledger-autonomy.sh "decider_gate's worker refusal removed"; then
  au_mut ledger-autonomy.sh '/^decider_gate() {/,/^}/s/^  am_not_worker "\$2"; au_lane_ok "\$2"$/  au_lane_ok "$2"/'
  au_kill "$(AU_ENV=HEFESTO_WORKER=1 au_passes "op close OP-40 --outcome-file $RF --by orchestrator")" "decider_gate's worker refusal removed, yet a worker's delegated op close was still refused (FR-011)"
  mut_end; fi
if mut_begin hooks/ledger-autonomy.sh "the owned-op check removed"; then
  au_mut ledger-autonomy.sh '/^au_classify_op()/,/^}/s/^  \[ "\$k" = op \] || {/  true || {/'
  au_kill "$(au_passes "autonomy classify op close HEF-40 --outcome-file f")" "the owned-op check removed, yet an item still classified as kind 4 (FR-004)"
  mut_end; fi
if mut_begin hooks/ledger-autonomy.sh "the person-only kind 4 refusal removed"; then
  au_mut ledger-autonomy.sh '/^decider_gate_person_only()/,/^}/s/^  \[ "\$REVIEWED" = 1 \] || \[ "\$RBY" != orchestrator \] || die/  true || die/'
  for au_l in "${au_po[@]:0:4}"; do au_kill "$(au_unnamed "$au_l --by orchestrator" 'kind 4')" "the person-only kind 4 refusal removed, yet '$au_l --by orchestrator' still named kind 4 (FR-001)"; done
  mut_end; fi
if mut_begin hooks/ledger-lanes.sh "record's person-only refusal removed"; then
  au_mut ledger-lanes.sh 's/^  \[ "\$REVIEWED" = 1 \] || \[ "\$RBY" != orchestrator \] || \[ "\$kind\$body" = 00 \] \\$/  true \\/'
  au_kill "$(au_unnamed "${au_po[4]} --by orchestrator" 'kind 4')" "record's person-only refusal removed, yet record --body-from-board --by orchestrator still named kind 4 (FR-001)"
  mut_end; fi
# the positive gate's two halves (D2, NR-005), each alone: a classifier bug that exits 0 on a kind line is stopped by the
# regex, one that prints delegable with exit 3 by the exit-0 check — and with that half also removed, the bug leaks
if mut_begin hooks/ledger-autonomy.sh "half-gate: au_line exits 0 on any line, the regex must still refuse"; then
  au_mut ledger-autonomy.sh '/^au_line() {/s/case "\$1" in delegable:\*) return 0 ;; \*) return 3 ;; esac;/return 0;/'
  [ -z "$(au_passes "answer HEF-45 --file $RF --by orchestrator")" ] || bad "a classifier that exits 0 on a kind line must still be refused by the regex (autonomy-policy/FR-004)"
  mut_end; fi
if mut_begin hooks/ledger-autonomy.sh "the positive gate's regex removed (with the exit-0 half)"; then
  au_mut ledger-autonomy.sh '/^au_line() {/s/case "\$1" in delegable:\*) return 0 ;; \*) return 3 ;; esac;/return 0;/; /^decider_gate() {/,/^}/s/ && \[\[ "\$c" =~ .*\$ \]\]//'
  au_kill "$(au_passes "answer HEF-45 --file $RF --by orchestrator")" "the positive gate's regex removed, yet a kind line with exit 0 was still refused (FR-004)"
  mut_end; fi
if mut_begin hooks/ledger-autonomy.sh "half-gate: delegable printed with exit 3, the exit-0 check must still refuse"; then
  au_mut ledger-autonomy.sh "/^au_line() {/s/printf '%s\\\\n' \"\\\$1\";/printf 'delegable:bug\\\\n';/"
  [ -z "$(au_passes "answer HEF-46 --file $RF --by orchestrator")" ] || bad "a classifier that prints delegable with exit 3 must still be refused by the exit-0 check (autonomy-policy/FR-004)"
  mut_end; fi
if mut_begin hooks/ledger-autonomy.sh "the positive gate's exit-0 check removed"; then
  au_mut ledger-autonomy.sh "/^au_line() {/s/printf '%s\\\\n' \"\\\$1\";/printf 'delegable:bug\\\\n';/; /^decider_gate() {/,/^}/s/\\[ \"\\\$rc\" -eq 0 \\] && \\[\\[/[[/"
  au_kill "$(au_passes "answer HEF-46 --file $RF --by orchestrator")" "the positive gate's exit-0 check removed, yet a delegable line with exit 3 was still refused (FR-004)"
  mut_end; fi
# the grant match (FR-003): no grant, and the mutant delegates anyway
AU_LG=""; au_ledger_ok "autonomy revoke --reviewed-by-human --by Ana" "the revoke before the grant-match mutant"
if mut_begin hooks/ledger-autonomy.sh "the grant match removed"; then
  au_mut ledger-autonomy.sh '/^decider_gate() {/,/^}/s/^  au_grant_match "\$2" || exit 1$/  :/'
  au_kill "$(au_passes "revise HEF-42 --file $RF --by orchestrator")" "the grant match removed, yet a delegated revise with no grant was still refused (FR-003)"
  AU_LG=""; mut_end; fi
# the branch-model pin (FR-002): with branches dropped from the preview, a new environment no longer stales the grant
if mut_begin hooks/ledger-autonomy.sh "branches dropped from the preview"; then
  au_mut ledger-autonomy.sh 's/branches: \$b, excluded: \$x}/branches: {}, excluded: $x}/'
  au_grant; au_cfg "$AU_POL" '{"integration": "dev", "environments": ["dev", "qa", "stg", "main"]}'
  au_kill "$(grep -qF 'matches the current policy' <<<"$(au_lg autonomy show 2>&1)" && echo caught)" "branches dropped from the preview, yet a new environment still staled the grant (FR-002)"
  AU_LG=""; au_cfg "$AU_POL"; mut_end; fi
AU_LG=""; au_cfg "$AU_POL"; rm -rf -- "${au_md:?}"
[ "$au_fail" -eq 0 ] && ok "Phase A controls: the real ledger refuses drop/fold/supersede/reopen and record --body-from-board --by orchestrator naming kind 4, and the person's revoke passes (autonomy-policy/FR-001 FR-003, SC-007)"
