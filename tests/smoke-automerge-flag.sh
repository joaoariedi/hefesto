# shellcheck shell=bash
# shellcheck disable=SC2154  # the am_ names are smoke-automerge.sh's
#
# usage-limit-stall (HEF-70) smoke check, part 13d: an automatic merge is not stopped by a review made on the builder's
# own model tier, and its event says so. The rule itself is checked in tests/smoke-usage-limit.sh.
#
# SOURCED by tests/smoke-automerge.sh right before its cleanup, never run on its own: it reuses that file's fixture
# (`am`, am_entry, am_pr, am_case, am_grant, am_cfg) and its fake GitHub.

if ! declare -F am am_g am_entry am_pr am_case am_grant am_cfg am_sha >/dev/null || [ -z "${am_ld:-}" ] || [ -z "${am_w:-}" ] || [ -z "${am_t:-}" ]; then
  if declare -F bad >/dev/null; then bad "tests/smoke-automerge-flag.sh: source it from tests/smoke-automerge.sh (needs its merge-auto fixture)"
  else echo "tests/smoke-automerge-flag.sh: source it from tests/smoke-automerge.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

# usage-limit-stall/FR-012
head_ "merge-auto: an automatic merge records in its event that the review ran on the builder's tier (usage-limit-stall FR-012)"
x_fail=0; am_cfg auto; am_grant >/dev/null
am_flag() { # <id> <PR n> <the review's tier> <the note's end> — usage-limit-stall/FR-012
  git -C "$am_w" branch -f "feat-$1" origin/dev 2>/dev/null; git -C "$am_w" checkout -q "feat-$1" && am_g "$am_w" commit -q --allow-empty -m "$1" && git -C "$am_w" push -q -f origin "feat-$1" 2>/dev/null; git -C "$am_w" checkout -q dev
  am_entry "$1" "$2" "feat-$1" ".runs = [{role: \"implement\", session_name: \"b\", exit: 0, usd: 0, tier: \"opus\"}] | .verdicts |= map(if .gate == \"review\" then .tier = \"$3\" else . end)"
  am_pr "$2" "feat-$1" "$(am_sha "feat-$1")"; am_case "a review on $3" "$1" 0 none "merged $1"
  # shellcheck disable=SC2016  # a jq program
  jq -e --arg n "$4" '[.events[] | select(.kind == "auto-merged")] | length == 1 and (.[0].note | endswith($n))' "$am_ld/$1.json" >/dev/null 2>&1 \
    || { bad "a review on $3 over a build on opus: the merge event must end with '$4' (usage-limit-stall/FR-012) — got $(jq -c .events "$am_ld/$1.json" | head -c 400)"; x_fail=1; }
}
am_flag HEF-70 70 opus "; reviewer not independent: the review and the build both ran on the opus tier"
am_flag HEF-71 71 fable ")"
am_flag_mut() { # the event's flag dropped must turn the first case red
  local md="$am_t/flagmut" f red; mkdir -p "$md"; for f in "$REPO"/hooks/*; do ln -sf "$f" "$md/$(basename "$f")"; done
  # shellcheck disable=SC2016  # a sed script
  rm "$md/ledger-automerge.sh"; sed 's/\${flag:+; \$flag}//' "$REPO/hooks/ledger-automerge.sh" > "$md/ledger-automerge.sh"
  if cmp -s "$REPO/hooks/ledger-automerge.sh" "$md/ledger-automerge.sh"; then mut_not_applied "the event's flag is not in ledger-automerge.sh"; return 0; fi
  red="$(mut_close_here; x_fail=0; AM_LG="$md/ledger.sh" am_flag HEF-72 72 opus "both ran on the opus tier" >/dev/null 2>&1; echo "$x_fail")"
  [ "$red" = 1 ] || bad "am_flag stayed green with no flag in the merge's event"
}
mut_helper am_flag_mut
mut_run hooks/ledger-automerge.sh "usage-limit-stall/FR-012 the merge's event without the flag" am_flag_mut
[ "$x_fail" -eq 0 ] && ok "an automatic merge goes through with a review on the builder's tier, and its event ends with the flag; on another tier the event is as before (usage-limit-stall/FR-012)"

# not-run-checks/FR-013
head_ "merge-auto: an automatic merge records in its event the checks no run of the head ran (not-run-checks FR-013)"
x_fail=0; am_cfg auto; am_grant >/dev/null
am_missing() { # <id> <PR n> <the build's tier> <the note's end> — not-run-checks/FR-013: merged, and the event says what is missing
  git -C "$am_w" branch -f "feat-$1" origin/dev 2>/dev/null; git -C "$am_w" checkout -q "feat-$1" && am_g "$am_w" commit -q --allow-empty -m "$1" && git -C "$am_w" push -q -f origin "feat-$1" 2>/dev/null; git -C "$am_w" checkout -q dev
  local h; h="$(am_sha "feat-$1")"
  am_entry "$1" "$2" "feat-$1" ".runs = [{role: \"implement\", session_name: \"b\", exit: 0, usd: 0, tier: \"$3\", head: \"$h\", checks_reported: true, not_run: [{check: \"tests\", source: \"refused\", reason: \"R3ASON\"}]}] | .verdicts |= map(if .gate == \"review\" then .tier = \"opus\" else . end)"
  am_pr "$2" "feat-$1" "$h"; am_case "a missing check" "$1" 0 none "merged $1"
  # shellcheck disable=SC2016  # a jq program
  jq -e --arg n "$4not run on head ${h:0:12}: tests (refused)" '[.events[] | select(.kind == "auto-merged")] | length == 1 and (.[0].note | endswith($n) and (contains("R3ASON") | not))' "$am_ld/$1.json" >/dev/null 2>&1 \
    || { bad "the merge event must end with '$4not run on head …: tests (refused)', without the reason (not-run-checks/FR-013 not-run-checks/NR-001) — got $(jq -c .events "$am_ld/$1.json" | head -c 400)"; x_fail=1; }
}
am_missing HEF-73 73 sonnet "); "
am_missing HEF-74 74 opus "; reviewer not independent: the review and the build both ran on the opus tier; "
am_missing_mut() { # the sentence dropped from the event must turn the first case red
  local md="$am_t/missmut" f red; mkdir -p "$md"; for f in "$REPO"/hooks/*; do ln -sf "$f" "$md/$(basename "$f")"; done
  rm "$md/ledger-automerge.sh"; sed 's/\[same_tier_review, checks_note\]/[same_tier_review]/' "$REPO/hooks/ledger-automerge.sh" > "$md/ledger-automerge.sh"
  if cmp -s "$REPO/hooks/ledger-automerge.sh" "$md/ledger-automerge.sh"; then mut_not_applied "the event's sentence is not in ledger-automerge.sh"; return 0; fi
  red="$(mut_close_here; x_fail=0; AM_LG="$md/ledger.sh" am_missing HEF-75 75 sonnet "); " >/dev/null 2>&1; echo "$x_fail")"
  [ "$red" = 1 ] || bad "am_missing stayed green with no sentence in the merge's event"
}
mut_helper am_missing_mut
mut_run hooks/ledger-automerge.sh "not-run-checks/FR-013 the merge's event without the missing checks" am_missing_mut
[ "$x_fail" -eq 0 ] && ok "an automatic merge is not stopped by a check no run ran, and its event ends with the sentence, after the reviewer's flag when there is one (not-run-checks/FR-013)"
