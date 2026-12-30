# shellcheck shell=bash
# shellcheck disable=SC2016,SC2154  # jq programs and sed scripts are single-quoted on purpose; the ur_ and ul_ names are parts 27's and 27l's
#
# ui-live-reads (HEF-97 and HEF-98, owner amendments A5 and A6) and ui-read-contract (HEF-99, A4) smoke checks: `ledger.sh branches --json`
# lists, per environment, the merged entries whose merge it holds, and names the ones nothing can place; `lanes --json` lists the lanes
# that exist; a subject may go by the item's id.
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

# --- FR-018: the lanes of a project that names none (HEF-98) ------------------------------------------------------------------------------
# ui-live-reads/FR-018
head_ "ui live reads: ledger.sh lanes --json, the lanes that exist in a project of one lane (ui-live-reads FR-018, HEF-98)"
x_fail=0
um_one() { # the fixture's project with no lane in its config: the default names come from its folder
  local o b; ur_clean; mkdir -p "$ur_wd"; b="$(basename "$(cd "$ur_w" && pwd -P)")"; ul_conf 'del(.orchestrate.lanes, .orchestrate.lane_prefix, .orchestrate.pane_sessions)'
  ul_agents other; ur_is "nobody named a lane and nothing goes on: no lane (ui-live-reads/FR-018)" '.configured == false and .lanes == [] and .unattributed == []' "$(ul_lg lanes --json)"
  ul_owner HEF-1 plan-HEF-1 plan 999999 1; : > "$ur_wd/HEF-1.lease"
  ur_is "a background run stands apart (ui-live-reads/FR-018)" '.configured == false and .lanes == [] and [.unattributed[] | [.entry, .stage]] == [["HEF-1", "plan"]]' "$(ul_lg lanes --json)"
  ul_agents "$b-orchestrator"; ul_owner HEF-2 "$b-builder2" implement null 5; o="$(ul_lg lanes --json)"
  ur_is "a default name is a lane while its session runs, or while it holds something (ui-live-reads/FR-018)" "[.lanes[] | [.name, .running, .holds.entry]] | sort == ([[\"$b-builder2\", false, \"HEF-2\"], [\"$b-orchestrator\", true, null]] | sort)" "$o"
  ul_conf; ul_agents other; ur_clean; ur_is "a project that names its lanes gets each, running or not (ui-live-reads/FR-018)" '.configured == true and (.lanes | length) == 4 and all(.lanes[]; .running == false)' "$(ul_lg lanes --json)"
}
um_one
mut_run hooks/ledger-reads-live.sh "default names listed as lanes (ui-live-reads/FR-018)" ur_killed ledger-reads-live.sh 's/^       | select(\$own or \.running == true or \.holds != null)\],/],/' um_one
mut_run hooks/ledger-reads-live.sh "a lane that is not running left out where it was named (ui-live-reads/FR-018)" ur_killed ledger-reads-live.sh 's/select(\$own or \.running == true/select(.running == true/' um_one
mut_run hooks/ledger-reads-live.sh "a default lane that runs left out (ui-live-reads/FR-018)" ur_killed ledger-reads-live.sh 's/select(\$own or \.running == true or /select($own or /' um_one
mut_run hooks/ledger-reads-live.sh "a default lane that holds something left out (ui-live-reads/FR-018)" ur_killed ledger-reads-live.sh 's/ or \.holds != null)\],/)],/' um_one
[ "$x_fail" -eq 0 ] && ok "lanes --json: a project that names no lane has only the ones that run or hold something, and its background runs apart; one that names them has each (ui-live-reads/FR-018)"

# --- FR-006: a subject by the id (HEF-99) -------------------------------------------------------------------------------------------------
# ui-read-contract/FR-006
head_ "ui-reads: a subject rule may go by the item's id (ui-read-contract FR-006, HEF-99)"
x_fail=0
um_subject() {
  local o v c="$ur_t/idrules.json"; ur_clean
  ur_col "$ur_w" TODO $'## HEF-1 — a\n\n## HEF-12 — b\n\n## 🐞 HEF-21 — c\n\n## HEF-31 — d\nsubject: twos\n'; ur_col "$ur_w" DOING ''; ur_col "$ur_w" BACKLOG ''; ur_col "$ur_w" DONE ''
  um_rules() { jq --argjson s "$1" '.subjects = $s' "$ur_w/.claude/project-status.json" > "$c"; ur_sb "$ur_w" --json --config "$c" 2>"$ur_t/err"; }
  o="$(um_rules '[{"id": "ones", "label": "Ones", "match": {"id": ["HEF-1"]}}, {"id": "bugs", "label": "Bugs", "match": {"id": ["*-2*"], "kind": ["incident"]}}, {"id": "twos", "label": "Twos", "match": {"id": ["XX-*", "HEF-*2"]}}]')"
  ur_is "a pattern holds the whole id, * is any text, a line wins (ui-read-contract/FR-006)" '[.items[] | [.id, .subject.id]] == [["HEF-1", "ones"], ["HEF-12", "twos"], ["HEF-21", "bugs"], ["HEF-31", "twos"]] and .unplaced == []' "$o"
  o="$(um_rules '[{"id": "a", "label": "A", "match": {"id": ["EF-*", "HEF", "H.F-1", "hef-1"]}}, {"id": "b", "label": "B", "match": {"id": ["HEF-21"], "kind": ["feature"]}}]')"
  ur_is "no part of an id, no other letter case, a dot is a dot, every key must hold (ui-read-contract/FR-006)" '[.items[0:3][].subject] == [null, null, null]' "$o"
  for v in '["HEF-[0-9]"]' '["(a"]' '[""]' '[5]' '"HEF-*"'; do
    jq --argjson v "$v" '.subjects = [{id: "a", label: "A", match: {id: $v}}]' "$ur_w/.claude/project-status.json" > "$c"
    ur_no "match.id $v (ui-read-contract/FR-006)" "subjects[0].match" ur_sb "$ur_w" --json --config "$c"
  done
}
um_subject
mut_run hooks/board-json.sh "a pattern that holds a part of an id (ui-read-contract/FR-006)" ur_killed board-json.sh 's/test("^" + (\$p | gsub/test("" + ($p | gsub/' um_subject
mut_run hooks/board-json.sh "a dot that is any character (ui-read-contract/FR-006)" ur_killed board-json.sh 's/(\$p | gsub("\\\\\."; "\\\\\.") | /($p | /' um_subject
mut_run hooks/board-json.sh "a pattern with any sign taken (ui-read-contract/FR-006)" ur_killed board-json.sh '/match\.id takes patterns/d' um_subject
[ "$x_fail" -eq 0 ] && ok "subjects: match.id places an item by its whole id, with * for any text, beside the other keys; a bad pattern refuses with its place (ui-read-contract/FR-006)"
