# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs are single-quoted on purpose
# shellcheck disable=SC2154  # am_ld, am_t, am_h1, am_w: the merge-auto fixture of tests/smoke-automerge.sh, which sources this
# shellcheck disable=SC2034  # x_fail is read by the caller; AM_LG by am(), in the same subshell
#
# confirm-verify (HEF-76) FR-014 checks for part 13 — which kind of verify passed a head. SOURCED by
# tests/smoke-automerge.sh (it needs that part's merge-auto fixture: am, am_ld, am_t, am_h1, am_w, am_entry, am_pr,
# am_sha, am_case, am_g); it only defines the two functions that part calls at the matching points (smoke-automerge.sh
# sits at the 500-code-line limit).

if ! declare -F am am_entry am_case >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-automerge-vmode.sh: source it from tests/smoke-automerge.sh (needs its merge-auto fixture)"
  else echo "tests/smoke-automerge-vmode.sh: source it from tests/smoke-automerge.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

am_vmh() { # am_vmh <ledger.sh> <verify_rounds JSON> → HEF-1's .pr.verified_mode after record --verified-head
  jq --argjson r "$2" '.verify_rounds = $r' "$am_ld/HEF-1.json" > "$am_t/e.json" && mv "$am_t/e.json" "$am_ld/HEF-1.json"
  (AM_LG="$1"; AM_LAUNCHER=1 am record HEF-1 --verified-head "$am_h1" >/dev/null 2>&1); jq -r '.pr.verified_mode // "absent"' "$am_ld/HEF-1.json"
}

# D10: the head records the launcher's newest verify round's mode; a head with no round (verified before confirm-verify)
# reads full; `none` clears it with the head; M14 (verified_mode not written) must be caught
am_vm_record_check() {
  [ "$(am_vmh "$REPO/hooks/ledger.sh" '[{"mode":"full"},{"mode":"confirm"}]')" = confirm ] && jq -e '.prs[-1].verified_mode == "confirm"' "$am_ld/HEF-1.json" >/dev/null 2>&1 \
    || { bad "a head verified in a confirm round records verified_mode confirm on .pr and .prs[-1] (confirm-verify/FR-014)"; x_fail=1; }
  [ "$(am_vmh "$REPO/hooks/ledger.sh" 'null')" = full ] || { bad "a head with no verify round (pre-feature) records verified_mode full (confirm-verify/FR-014)"; x_fail=1; }
  AM_LAUNCHER=1 am record HEF-1 --verified-head none >/dev/null 2>&1; jq -e '.pr | has("verified_mode") | not' "$am_ld/HEF-1.json" >/dev/null 2>&1 \
    || { bad "--verified-head none clears verified_mode with the head (confirm-verify/FR-014)"; x_fail=1; }
  local f; rm -rf "$am_t/mut14"; mkdir -p "$am_t/mut14"; for f in "$REPO"/hooks/*; do ln -s "$f" "$am_t/mut14/$(basename "$f")"; done
  rm -f "$am_t/mut14/ledger-automerge.sh"; sed 's/, verified_mode: \$m}/}/' "$REPO/hooks/ledger-automerge.sh" > "$am_t/mut14/ledger-automerge.sh"
  if cmp -s "$REPO/hooks/ledger-automerge.sh" "$am_t/mut14/ledger-automerge.sh"; then bad "M14 did not apply to ledger-automerge.sh (confirm-verify/FR-014)"; x_fail=1
  elif [ "$(am_vmh "$am_t/mut14/ledger.sh" '[{"mode":"confirm"}]')" = confirm ]; then bad "mutation survived: M14 verified_mode not written, yet the head read confirm (confirm-verify/FR-014)"; x_fail=1; fi
  rm -rf "$am_t/mut14"; AM_LAUNCHER=1 am record HEF-1 --verified-head "$am_h1" >/dev/null 2>&1
  am_vm_clear_check
}

# review round 2, R9 (b): a non-PASS verdict clears verified_mode with the head (am_vh_clear_jq) — on a copy of HEF-1
am_vm_clear_case() { # am_vm_clear_case [ledger.sh] → 0 when a quality FAIL left HEF-1V with neither verified_head nor verified_mode
  jq '.id = "HEF-1V" | .pr.verified_mode = "confirm" | .prs[-1].verified_mode = "confirm"' "$am_ld/HEF-1.json" > "$am_ld/HEF-1V.json"
  (AM_LG="${1:-$REPO/hooks/ledger.sh}"; am verdict HEF-1V --gate quality --verdict FAIL --by q-1 >/dev/null 2>&1)
  jq -e '(.verdicts[-1] | .gate == "quality" and .verdict == "FAIL") and (.pr | has("verified_head") or has("verified_mode") | not)
    and (.prs[-1] | has("verified_mode") | not)' "$am_ld/HEF-1V.json" >/dev/null 2>&1
}
am_vm_clear_check() {
  am_vm_clear_case || { bad "R9: a quality FAIL clears verified_mode with verified_head on .pr and .prs[-1] (confirm-verify/FR-014) — got: $(jq -c .pr "$am_ld/HEF-1V.json")"; x_fail=1; }
  local f; rm -rf "$am_t/mutvc"; mkdir -p "$am_t/mutvc"; for f in "$REPO"/hooks/*; do ln -s "$f" "$am_t/mutvc/$(basename "$f")"; done
  rm -f "$am_t/mutvc/ledger-automerge.sh"; sed '/^am_vh_clear_jq()/s/del(.verified_head, .verified_in, .verified_mode)/del(.verified_head, .verified_in)/' "$REPO/hooks/ledger-automerge.sh" > "$am_t/mutvc/ledger-automerge.sh"
  if cmp -s "$REPO/hooks/ledger-automerge.sh" "$am_t/mutvc/ledger-automerge.sh"; then bad "R9 the am_vh_clear_jq mutant did not apply (confirm-verify/FR-014)"; x_fail=1
  elif am_vm_clear_case "$am_t/mutvc/ledger.sh"; then bad "mutation survived: R9 am_vh_clear_jq keeps verified_mode, yet a quality FAIL cleared it (confirm-verify/FR-014)"; x_fail=1; fi
  rm -rf "$am_t/mutvc"; rm -f "$am_ld/HEF-1V.json"
}

# the merged event says which verify passed the head — a pre-feature head (no verified_mode) is full, HEF-76's confirm
am_vm_merged_check() {
  jq -e 'any(.events[]; .kind == "auto-merged" and .verified_mode == "full" and (.note | endswith("verified: full")))' "$am_ld/HEF-12.json" >/dev/null 2>&1 \
    || { bad "the auto-merged event of a head verified before confirm-verify reads verified_mode full (confirm-verify/FR-014) — got $(jq -c '[.events[] | select(.kind == "auto-merged")]' "$am_ld/HEF-12.json")"; x_fail=1; }
  git -C "$am_w" checkout -q -b feat76 dev && am_g "$am_w" commit -q --allow-empty -m feat76 && git -C "$am_w" push -q origin feat76 2>/dev/null; git -C "$am_w" checkout -q dev
  am_entry HEF-76 76 feat76 '.pr.verified_mode = "confirm" | .prs[0].verified_mode = "confirm"'; am_pr 76 feat76 "$(am_sha feat76)"
  am_case "a confirm-verified head (confirm-verify/FR-014)" HEF-76 0 none "merged HEF-76"
  jq -e 'any(.events[]; .kind == "auto-merged" and .verified_mode == "confirm" and (.note | endswith("verified: confirm")))' "$am_ld/HEF-76.json" >/dev/null 2>&1 \
    || { bad "the auto-merged event of a confirm-verified head reads verified_mode confirm (confirm-verify/FR-014) — got $(jq -c '[.events[] | select(.kind == "auto-merged")]' "$am_ld/HEF-76.json")"; x_fail=1; }
}
