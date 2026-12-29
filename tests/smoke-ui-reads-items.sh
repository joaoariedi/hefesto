# shellcheck shell=bash
# shellcheck disable=SC2016,SC2154  # jq programs and sed scripts are single-quoted on purpose; the ur_ and ul_ names are parts 27's and 27l's
#
# ui-live-reads (HEF-97, owner amendment A5) smoke checks: `ledger.sh branches --json` lists, per environment, the merged entries whose
# merge it holds, and names the ones nothing can place.
#
# SOURCED by tests/smoke.sh after tests/smoke-ui-reads-live.sh, whose helpers it uses, and before tests/smoke-ui-reads-security.sh, which
# removes the fixture.

if ! declare -F ul_g ul_lg ur_is ur_red ur_killed head_ ok bad >/dev/null || [ ! -d "${ul_t:-}" ]; then
  if declare -F bad >/dev/null; then bad "tests/smoke-ui-reads-items.sh: source it after tests/smoke-ui-reads-live.sh, before the security part (needs their fixture)"
  else echo "tests/smoke-ui-reads-items.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

# ui-live-reads/FR-019
head_ "ui live reads: ledger.sh branches --json, the merged items each environment holds (ui-live-reads FR-019, HEF-97)"
x_fail=0
um_kb="$ul_t/itemsboard"; um_c="$ul_t/itemsapp"
um_put() { # $1 id, $2 a jq filter → a merged entry of repository app
  jq -n --arg id "$1" '{id: $id, repo: "app", source: {kind: "tasks-repo", ref: "todo#x"}, item_kind: "feature", route: "light", phase: "merged", owner: null, blocked_on: null, runs: [], verdicts: [], budget: {usd_spent: 0}} | '"$2" > "$um_l/$1.json"
}
um_prs() { printf '.prs = [%s] | .pr = .prs[-1]' "$(printf '{number: 1, merge_sha: "%s"}\n' "$@" | paste -sd, -)"; }   # commits → an entry with a pull request for each
um_fx() { # app: a on main and dev, b and c on dev only; other: a repository of its own
  local r; mkdir -p "$um_kb/.claude"; git init -q -b main "$um_kb"
  for r in app other; do git init -q -b main "$ul_t/items$r"; ul_g "$ul_t/items$r" commit --allow-empty -m "a of $r"; mkdir -p "$ul_t/items$r/.claude"; printf '{"board": "../itemsboard"}\n' > "$ul_t/items$r/.claude/project-status.json"; done
  um_a="$(git -C "$um_c" rev-parse HEAD)"; ul_g "$um_c" checkout -b dev; ul_g "$um_c" commit --allow-empty -m b; um_b="$(git -C "$um_c" rev-parse HEAD)"
  ul_g "$um_c" commit --allow-empty -m c; um_d="$(git -C "$um_c" rev-parse HEAD)"; um_none="$(printf '%040d' 7)"
  jq -n '{source: "tasks-repo", root: ".", repos: {app: {path: "../itemsapp", branches: {integration: "dev", environments: ["dev", "gone", "main"]}}, other: "../itemsother"}}' > "$um_kb/.claude/project-status.json"
  um_l="$(UL_IN="$um_kb" ul_lg dir)"; mkdir -p "$um_l"
}
um_read() { UL_IN="$um_kb" ul_lg branches --json "$@"; }
UM_ENV='def env($r; $n): .repos[] | select(.name == $r) | .environments[] | select(.name == $n) | .items; def unknown($r): .repos[] | select(.name == $r) | .items_unknown;'
um_items() {
  local o; rm -f "$um_l"/*.json
  um_put M-1 "$(um_prs "$um_a")"; um_put M-2 "$(um_prs "$um_b")"
  um_put M-3 "$(um_prs "$um_a" "$um_d")"                                     # two pull requests: the second is on dev only
  um_put M-4 "$(um_prs "$um_b") | .deployments = {main: {commit: \"$um_a\"}}"  # a release recorded by hand, by another commit
  um_put M-5 ".branch = \"$um_a\""; um_put M-6 ".pr = {number: 3, merge_sha: \"$um_b\"}"
  um_put R-1 "$(um_prs "$um_a") | .phase = \"released\""; um_put P-1 "$(um_prs "$um_a") | .phase = \"pr\""; um_put O-1 "$(um_prs "$um_a") | .repo = \"other\""
  o="$(um_read)"
  ur_is "each environment lists the merged entries it holds whole (ui-live-reads/FR-019)" "$UM_ENV"' env("app"; "dev") == ["M-1", "M-2", "M-3", "M-4", "M-5", "M-6"] and env("app"; "main") == ["M-1", "M-4", "M-5"]' "$o"
  ur_is "a branch that is nowhere holds nobody knows what, and all are placed (ui-live-reads/FR-019)" "$UM_ENV"' env("app"; "gone") == null and unknown("app") == []' "$o"
  ur_is "an entry of another repository is in none of its lists (ui-live-reads/FR-019)" "$UM_ENV"' env("other"; "main") == [] and unknown("other") == ["O-1"]' "$o"
}
um_unknown() { # nothing to go by, a commit this clone has not, and texts that are no commit's whole id
  local o; rm -f "$um_l"/*.json; um_put M-1 "$(um_prs "$um_a")"
  um_put N-1 .; um_put N-2 "$(um_prs "$um_none")"; um_put N-3 '.branch = "main"'; um_put N-4 "$(um_prs "${um_a:0:12}")"; um_put N-5 '.prs = [{number: 1, merge_sha: null}]'
  um_put N-6 "$(um_prs "$um_a") | .prs += [{number: 2, merge_sha: null}]"; um_put N-7 "$(um_prs "$um_a" "$um_none")"
  o="$(um_read --repo app)"
  printf '{"id": "Z-1", "owner": 5, "phase": "merged"}\n' > "$um_l/Z-1.json"
  ur_is "an entry that cannot be read is named too (ui-live-reads/FR-019)" '[.problems[] | [.id, .repo]] == [["Z-1", null]] and ([.repos[].environments[].items[]?] | index("Z-1")) == null' "$(um_read)"
  ur_is "an entry nothing can place is named, and is in no list (ui-live-reads/FR-019)" "$UM_ENV"' unknown("app") == ["N-1", "N-2", "N-3", "N-4", "N-5", "N-6", "N-7"] and env("app"; "dev") == ["M-1"] and env("app"; "main") == ["M-1"]' "$o"
}
um_none_merged() { rm -f "$um_l"/*.json; ur_is "a ledger with no merged entry gives empty lists (ui-live-reads/FR-019)" "$UM_ENV"' env("app"; "dev") == [] and unknown("app") == []' "$(um_read)"; }
um_fx; um_items; um_unknown; um_none_merged
mut_run hooks/ledger-reads-live.sh "an item listed where one of its two merges is (ui-live-reads/FR-019)" ur_killed ledger-reads-live.sh 's/if (want\[i\] == "" || !seen\[want\[i\]\]) out/if (want[i] == "") out/' um_items
mut_run hooks/ledger-reads-live.sh "a recorded deployment not counted (ui-live-reads/FR-019)" ur_killed ledger-reads-live.sh 's/if \$d != \[\] then \$d elif/if/' um_items
mut_run hooks/ledger-reads-live.sh "the entries of every repository listed (ui-live-reads/FR-019)" ur_killed ledger-reads-live.sh 's/select((\.repo \/\/ "\.") == \$repo)/select(true)/' um_items
mut_run hooks/ledger-reads-live.sh "entries of any phase listed (ui-live-reads/FR-019)" ur_killed ledger-reads-live.sh 's/ | select(\.phase == "merged") | {id,/ | {id,/' um_items
mut_run hooks/ledger-reads-live.sh "a branch recorded as a commit not read (ui-live-reads/FR-019)" ur_killed ledger-reads-live.sh 's/then \$m else \[\.branch | sha\] end/then $m else [] end/' um_items
mut_run hooks/ledger-reads-live.sh "an entry with one pull request only on .pr not read (ui-live-reads/FR-019)" ur_killed ledger-reads-live.sh 's/((\.prs \/\/ \[\.pr\])\[\]?/((.prs \/\/ [])[]?/' um_items
mut_run hooks/ledger-reads-live.sh "an entry that cannot be read left out without a word (ui-live-reads/FR-019)" ur_killed ledger-reads-live.sh 's/ + \[\$c\[0\]\.faults\[\] | .*\])}/)}/' um_unknown
mut_run hooks/ledger-reads-live.sh "a pull request with no merge commit passed over (ui-live-reads/FR-019)" ur_killed ledger-reads-live.sh 's/ and all(\$m\[\]; \[sha\] != \[\]) then \$m/ then [$m[] | sha]/' um_unknown
mut_run hooks/ledger-reads-live.sh "a commit this clone has not taken for a known one (ui-live-reads/FR-019)" ur_killed ledger-reads-live.sh 's/ || \$2 in gone) { print/) { print/' um_unknown
mut_run hooks/ledger-reads-live.sh "a short commit id taken for a whole one (ui-live-reads/FR-019)" ur_killed ledger-reads-live.sh 's/\[0-9a-f\]{40}(\[0-9a-f\]{24})?/[0-9a-f]+/' um_unknown
[ "$x_fail" -eq 0 ] && ok "branches --json: each environment lists the merged entries whose every merge, or recorded deployment, it holds; one nothing can place is named and never counted as waiting (ui-live-reads/FR-019)"
