# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs and sed programs are single-quoted on purpose
#
# autonomy-policy (HEF-61) smoke checks, part 21r: the test-integrity blockers of the HEF-61 code review (F24–F27), and
# the HEAD refspec — each a row on the real ledger plus, where a guard is named, a mutation that turns that row red.
#
# SOURCED by tests/smoke.sh right after tests/smoke-autonomy-security.sh (part 21s), whose helpers it reuses on a fresh
# fixture board of its own: part 21's au_fixture, au_lg, au_entry, au_block, au_draft, au_refused, au_ledger_ok,
# au_grant, au_cfg, au_asks, au_mut, au_kill, au_passes, au_no_store, and part 21s's au_cls_rows, au_bmut, au_gdec.
# It also runs the shared fixture's cleanup (the fake session records and $au_t) at its end.

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] \
    || ! declare -F ok bad head_ sld au_fixture au_lg au_refused au_grant au_asks au_mut au_cls_rows au_bmut au_gdec >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-autonomy-review.sh: source it from tests/smoke.sh after tests/smoke-autonomy-security.sh (needs REPO, SMOKE_HOME as HOME, ok, bad, head_, sld and the au_* helpers of parts 21 and 21s)"
  else echo "tests/smoke-autonomy-review.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

au_fixture p16 || bad "the autonomy review fixture board could not be built (git)"
au_entry HEF-11; au_entry OP-4 '.item_kind = "op" | .phase = "queued"'
au_entry HEF-13 ".phase = \"plan-review\" | $(au_block human:plan-approval)"
au_entry HEF-28 ".phase = \"plan\" | $(au_block human:clarify)"
au_entry HEF-9 ".phase = \"pr\" | .branch = \"feat\" | $(au_block human:merge)"
au_fail=0; au_grant
au_draft OP-6 --to deployer --commands 'df -h'

# --- F24: the flag-first spellings of the delegable verbs' person forms ---------------------------------------------------
# HEF-27's documented limit: an ask glob (`revise * --reviewed-by-human*`) anchors on the verb then the id, so a person form
# with the flag BEFORE the id gets no dialog. The real protection is the ledger: it reads the id positionally and refuses
# the form, writing nothing. (a) the ask matcher and (b) lane-guard in the orchestrator lane are recorded in the ok line;
# lane-guard's sign_spelling_check denies only a quoted, escaped or tab-separated flag, so a plain flag-first gets no deny
# autonomy-policy/FR-001 autonomy-policy/FR-010
head_ "Autonomy review: a flag-first person form (--reviewed-by-human --by <name> before the id) is refused by the ledger, nothing written (HEF-61, F24)"
au_fail=0; AU_FF=""
au_flagfirst() { # au_flagfirst '<ledger args, the flag first>' <the entry file> — (a)+(b) recorded in AU_FF, (c) asserted
  local cmd a g; au_args "$1"; cmd="$REPO/hooks/ledger.sh ${AU_ARGS[*]}"
  if au_asks "$cmd"; then a=ask; else a=no-ask; fi
  g="$(au_gdec orchestrator "$cmd")"; g="${g:-none}"   # no output: lane-guard made no decision (the normal permission flow)
  [ "$g" != allow ] || { bad "lane-guard must never allow a person form, here '$1', in the orchestrator lane (autonomy-policy/FR-010)"; au_fail=1; }
  au_refused "$1: the ledger must refuse a flag-first person form, nothing written (autonomy-policy/FR-001)" - "$1" \
    "$2" "$AU_ST/autonomy.json" "$AU_LD/actions/$AU_AID.json" "$AU_ST/$AU_AID.json"
  AU_FF="$AU_FF${AU_FF:+, }${1%% --*}: $a/guard $g"
}
au_flagfirst "revise --reviewed-by-human --by Ana HEF-13 --file $RF" "$AU_LD/HEF-13.json"
au_flagfirst "answer --reviewed-by-human --by Ana HEF-28 --file $RF" "$AU_LD/HEF-28.json"
au_flagfirst "unblock --reviewed-by-human --by Ana HEF-9 --merge-sha $AU_M" "$AU_LD/HEF-9.json"
au_flagfirst "record --reviewed-by-human --by Ana HEF-11 --rfc" "$AU_LD/HEF-11.json"
au_flagfirst "op close --reviewed-by-human --by Ana OP-4 --outcome-file $RF" "$AU_LD/OP-4.json"
au_flagfirst "op drop --reviewed-by-human --by Ana OP-4 --reason-file $RF" "$AU_LD/OP-4.json"
au_flagfirst "approve --reviewed-by-human --by Ana $AU_AID --sha $AU_S --to deployer --title readlogs" "$AU_LD/OP-6.json"
[ "$au_fail" -eq 0 ] && ok "flag-first person forms of revise, answer, unblock --merge-sha, record --rfc, op close|drop and approve: the ledger refuses each, nothing written; matcher/lane-guard gave [$AU_FF] (autonomy-policy/FR-001, FR-010)"

# --- F25: curl takes one URL, dig one name -------------------------------------------------------------------------------
# autonomy-policy/FR-005
head_ "Autonomy review: approve scopes — curl with a second URL and dig with a second name are kind 4 (HEF-61, F25)"
au_fail=0; au_mc=0; AU_LG=""
au_cls_rows <<'EOF'
kind 4|FR-005|curl -I http://app1/ http://evil.example/
kind 4|FR-005|dig evil.example app1
kind 4|FR-005|dig app1 app1
delegable:read|FR-005|curl -I http://app1/
delegable:read|FR-005|dig app1
EOF
au_bmut 's/ && \[ "\${#AU_POS\[@\]}" -eq 1 \] && au_url_ok/ \&\& au_url_ok/' 'curl -I http://app1/ http://evil.example/' "curl's one-URL check removed, yet a second URL (evil.example) was still refused (FR-005)"
au_bmut 's/\*) \[ -z "\$n" \] || return 1; n="\$a" ;;/*) n="$a" ;;/' 'dig evil.example app1' "dig's one-name check removed, yet a second name (evil.example before app1) was still refused (FR-005)"
AU_LG=""
[ "$au_fail" -eq 0 ] && ok "curl -I with two URLs and dig with two names (an ungranted first, or the same twice) are kind 4, one granted target reads; $au_mc mutations caught — curl's one-URL and dig's one-name checks (autonomy-policy/FR-005)"

# --- F26 and HEAD: main/master always guarded, protected globs, and HEAD (the current branch) -----------------------------
# A branch model whose environments are dev and stg (final stg), protected release/*: main is guarded only as main/master
# (and branches_model's own protected list), release/1.2 only by the glob. The grant makes `make deploy *` and
# `git push origin *` reversible, so a row that is not kind 3 would be delegated.
# autonomy-policy/FR-005
head_ "Autonomy review: approve scopes — main/master, a protected glob and HEAD are kind 3 under a granted reversible push (HEF-61, F26)"
au_fail=0; au_mc=0; AU_LG=""
au_cfg '{"hosts": ["app1"], "reversible": ["make deploy *", "git push origin *"], "channels": [], "read_paths": []}' \
  '{"integration": "dev", "environments": ["dev", "stg"], "protected": ["release/*"]}'
au_grant
au_cls_rows <<'EOF'
kind 3|FR-005|make deploy release/1.2
kind 3|FR-005|git push origin refs/heads/release/1.0
kind 3|FR-005|make deploy origin/master
kind 3|FR-005|git push origin main
kind 3|FR-005|git push origin HEAD
kind 3|FR-005|git push origin +HEAD
kind 3|FR-005|git push origin head
kind 3|FR-005|git push origin HEAD:feature/x
kind 3|FR-005|git push origin @
kind 3|FR-005|git push origin +@
kind 3|FR-005|git push origin @:feature/x
kind 3|FR-005|git push origin --force
kind 3|FR-005|git push origin -f
kind 3|FR-005|git push origin --all
kind 3|FR-005|git push origin --mirror
kind 3|FR-005|git push origin -o ci.skip
kind 3|FR-005|git push origin --all feature/x
delegable:reversible|FR-005|git push origin feature/x
delegable:reversible|FR-005|git push origin --force feature/x
delegable:reversible|FR-005|git push origin -o ci.skip feature/x
delegable:reversible|FR-005|make deploy qa
EOF
AU_PLOOP='/^au_token_guarded()/,/^}/s/^    while IFS= read -r g; do .*$/    :/'
AU_PMAIN='s/ + \["main", "master"\]//'
au_bmut "$AU_PLOOP" 'make deploy release/1.2' "the protected-glob loop removed, yet make deploy release/1.2 was still kind 3 (FR-005)"
au_bmut "$AU_PLOOP; $AU_PMAIN" 'make deploy origin/master' "the protected globs and the main/master names removed, yet origin/master was still kind 3 (FR-005)"
au_bmut "$AU_PLOOP; $AU_PMAIN" 'git push origin main' "the protected globs and the main/master names removed, yet git push origin main was still kind 3 (FR-005)"
AU_PHEAD='/^au_token_guarded()/,/^}/s/^  case "\$(au_lower "\${1#+}")" in head|@) return 0 ;; esac/  :/'
au_bmut "$AU_PHEAD" 'git push origin HEAD' "HEAD no longer guarded, yet git push origin HEAD was still kind 3 (FR-005)"
au_bmut "$AU_PHEAD" 'git push origin +HEAD' "HEAD no longer guarded, yet git push origin +HEAD was still kind 3 (FR-005)"
au_bmut "$AU_PHEAD" 'git push origin @' "HEAD and @ no longer guarded, yet git push origin @ was still kind 3 (FR-005)"
AU_PIMPL='s/^  au_push_implicit "\$1" && return 0$/  :/'
au_bmut "$AU_PIMPL" 'git push origin --force' "the no-refspec push check removed, yet git push origin --force was still kind 3 (FR-005)"
au_bmut "$AU_PIMPL" 'git push origin --all' "the no-refspec push check removed, yet git push origin --all was still kind 3 (FR-005)"
au_bmut '/^au_push_implicit()/,/^}/s/^      --all|--mirror) return 0 ;;$/      --all|--mirror) ;;/' 'git push origin --all feature/x' "--all/--mirror no longer guarded, yet git push origin --all feature/x was still kind 3 (FR-005)"
au_bmut '/^au_push_implicit()/,/^}/s/ skip=1 ;;/ ;;/' 'git push origin -o ci.skip' "the option-value skip removed, yet git push origin -o ci.skip was still kind 3 (FR-005)"
AU_LG=""; au_cfg "$AU_POL"; au_grant
[ "$au_fail" -eq 0 ] && ok "release/1.2 and refs/heads/release/1.0 under protected release/*, origin/master and main (no environment), HEAD, +HEAD, head, HEAD:<x>, @, +@, @:<x>, a push naming no branch (--force, -f, -o <v>) and --all/--mirror are kind 3; feature/x (forced or with -o) and qa stay reversible; $au_mc mutations caught — the protected-glob loop, the main/master names (with the loop: branches_model protects main too), HEAD and @, the no-refspec check, --all/--mirror, the option-value skip (autonomy-policy/FR-005)"

# --- F27: the grant's --sha is 12 to 64 hex digits of the preview's sha256 --------------------------------------------
# autonomy-policy/FR-002
head_ "Autonomy review: autonomy grant refuses no --sha, an empty one, an 11-digit prefix and a non-hex one — no grant stored (HEF-61, F27)"
au_fail=0; au_mc=0; AU_LG=""
au_ledger_ok "autonomy revoke --reviewed-by-human --by Ana" "the revoke before the --sha rows"
AU_O="$(au_lg autonomy preview 2>&1)"; au_s="$(sed -n 's/^sha256: //p' <<<"$AU_O")"
[ "${#au_s}" = 64 ] || { bad "autonomy preview must print a 64-digit sha256 for the --sha rows — got '$au_s' (autonomy-policy/FR-002)"; au_fail=1; }
au_sl=("autonomy grant --reviewed-by-human --by Ana" 'autonomy grant --sha "" --reviewed-by-human --by Ana'
  "autonomy grant --sha ${au_s:0:11} --reviewed-by-human --by Ana" "autonomy grant --sha zzzzzzzzzzzz --reviewed-by-human --by Ana")
for au_l in "${au_sl[@]}"; do au_refused "$au_l (autonomy-policy/FR-002)" - "$au_l" "$AU_ST/autonomy.json"; au_no_store autonomy; done
au_mut ledger-autonomy.sh 's/\^\[0-9a-f\]{12,64}\$/^[0-9a-f]{0,64}$/'
au_kill "$(au_passes "${au_sl[0]}")" "the --sha pattern relaxed to {0,64}, yet a grant with no --sha was still refused (FR-002)"
au_kill "$(au_passes "${au_sl[1]}")" "the --sha pattern relaxed to {0,64}, yet a grant with an empty --sha was still refused (FR-002)"
au_kill "$(au_passes "${au_sl[2]}")" "the --sha pattern relaxed to {0,64}, yet a grant with an 11-digit prefix was still refused (FR-002)"
# shellcheck disable=SC2034  # AU_LG is read by part 21's au_lg (sourced): empty means the real ledger again
AU_LG=""; rm -rf -- "${au_md:?}"
au_ledger_ok "autonomy revoke --reviewed-by-human --by Ana" "the revoke of the mutant's grant"
[ "$au_fail" -eq 0 ] && ok "autonomy grant with no --sha, an empty --sha, an 11-digit prefix or a non-hex --sha is refused and stores nothing; $au_mc mutations caught — the {12,64} pattern (autonomy-policy/FR-002)"

rm -f "$HOME/.cache/hefesto/sessions/sid-au-deployer-0001.json" "$HOME/.cache/hefesto/sessions/sid-au-orchestrator-0001.json"
rm -rf -- "${au_t:?}"
