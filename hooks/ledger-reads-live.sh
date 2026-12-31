# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs are single-quoted on purpose
# ledger-reads-live.sh — what is going on now, as JSON for a UI: `ledger.sh runs <id> --json`, `lanes --json`,
# `branches --json [--repo <name>]` and `watch --json` (ui-live-reads FR-016, FR-018..FR-020; docs/hooks.md documents the
# fields). SOURCED by ledger.sh when present, after ledger-reads.sh; never run on its own. Uses ledger.sh's globals and
# helpers (DIR, HERE, BCTX, die, usage, entry, cfgp, branches_model, trusted_check), the board's (branches_block, is_external,
# repo_names), dc_load, steer_lane_map, steer_safe, au_repos, AM_TIMEOUT, lease_stale and launcher_alive.
#
# It writes nothing: no file in the ledger folder or the approval store, no temp file, no fetch (ui-read-contract FR-021).
# A record that holds a wrong value hides no other one: it is named in `problems`. Every text a worker or git recorded
# leaves without control characters.

LV_TEXT_JQ='def plain: explode | map(if . == 9 then 32 else . end | select(. == 10 or (. >= 32 and (. < 127 or . > 159)))) | implode;
  def text: if type == "string" then plain else null end;'

# --- the runs of an entry (FR-016) ---------------------------------------------------------------------------------------
lv_runs_dir() { # → the folder session-launch.sh keeps this ledger's run files in
  printf '%s/hefesto/runs/%s' "${XDG_CACHE_HOME:-$HOME/.cache}" "$(printf '%s' "$DIR" | cksum | cut -d' ' -f1)"
}
lv_kept_streams() { # $1 the runs folder, $2 id → the names of the entry's event streams still there, as a JSON list
  local f; for f in "$1/$2".*.events.jsonl; do   # never through a link, the folder's own included (lane-record NR-005)
    [ -L "$1" ] || [ ! -f "$f" ] || [ -L "$f" ] || printf '%s\n' "${f##*/}"
  done | jq -Rsc 'split("\n") | map(select(. != ""))'
}
lv_claim_tag() { # $1 id, $2 when its claim started → the tag of the run that claim launched, or nothing. For the reaper, whose dead
  # launcher records nothing itself: <id>.current names a claim's stream together with that claim's start
  jq -r --arg p "$1." --arg s "$2" 'select($s != "" and .started == $s) | .file | select(startswith($p) and endswith(".events.jsonl"))
    | ltrimstr($p) | rtrimstr(".events.jsonl") | select(test("\\A[A-Za-z0-9]+(\\.[A-Za-z0-9]+)*\\z"))' "$(lv_runs_dir)/$1.current" 2>/dev/null || true
}
# A row is tied to its stream by its tag alone: a row written before tags existed is matched to nothing by guess. The name
# must be one of the kept files, so a tag that holds a path never makes one.
LV_RUNS_JQ='def run_fault: if type != "object" then "is not an object"
    elif ([.role, .session_name, .started, .at, .summary, .note, .tag] | all(type | IN("string", "null")) | not) then "holds a value that should be text and is not"
    elif ([.exit, .usd] | all(type | IN("number", "null")) | not) then "holds an exit or usd that is not a number"
    else null end;
  def stream: "\($id).\(.tag).events.jsonl" as $f | if .tag != null and ($kept | index([$f])) then "\($rd)/\($f)" else null end;
  # lane-record (HEF-100): a claim of a lane or a person has no pid, and is a run too. Its record is `none` when nothing names one
  # for it; null is a launch that has its claim and not yet its stream
  def record: if stream != null then "kept" elif .tag != null then "gone" elif .state == "running" and .pid != null then null else "none" end;
  # before HEF-100 an in-lane run and a released claim were recorded at 0, which was no cost anybody knew
  def cost: if .usd == 0 and .tag == null and ((.note // "") | . == "in-lane" or startswith("released by ")) then null else .usd end;
  def running: .owner as $o | if ($o | type) != "object" then empty
    else {state: "running", pid: $o.pid, role: $o.role, session_name: $o.session_name, started: $o.started,
      tag: (if ($cur | type) == "object" and $o.started != null and $cur.started == $o.started and ($cur.file | type) == "string"
          and ($cur.file | startswith("\($id).") and endswith(".events.jsonl"))
        then ($cur.file | ltrimstr("\($id).") | rtrimstr(".events.jsonl")) else null end)} end;
  def shown: {role: (.role | text), session_name: (.session_name | text), state, exit, usd: cost, started: (.started | text), at: (.at | text),
    summary: (.summary | text), note: (.note | text), tag: (.tag | text), events: stream, record: record};
  (.runs // []) as $r | (if ($r | type) == "array" then $r else [] end | to_entries | map({n: (.key + 1), run: .value, why: (.value | run_fault)})) as $rows
  | [running | {n: null, run: ., why: run_fault}] as $now
  | {schema_version: 1, as_of: (now | todate), id: $id,
     runs: ([$rows[] | select(.why == null) | {state: "ended"} + .run | shown] + [$now[] | select(.why == null) | .run | shown]),
     problems: ((if ($r | type) == "array" then [] else [{run: null, why: "its runs are not a list"}] end)
       + [($rows + $now)[] | select(.why != null) | {run: .n, why: "\(if .n then "its run \(.n)" else "its running claim" end) \(.why)"}])}'
runs_cmd() { # <id> --json, in either order
  [ $# -eq 2 ] || usage
  case "$1" in --json) runs_json "$2" ;; *) [ "$2" = --json ] || usage; runs_json "$1" ;; esac
}
runs_json() { # $1 id → the object
  local id="$1" e rd kept cur
  e=$(entry "$id") || exit 1
  jq -se 'length == 1 and (.[0] | type) == "object"' <<<"$e" >/dev/null 2>&1 || die "ledger runs $id: its entry file is not one JSON object — repair it"
  rd=$(lv_runs_dir); kept=$(lv_kept_streams "$rd" "$id") || exit 1
  cur=$(jq -c . "$rd/$id.current" 2>/dev/null) && [ -n "$cur" ] || cur=null   # absent, or caught half-written: no tag yet
  jq -c --arg id "$id" --arg rd "$rd" --argjson kept "$kept" --argjson cur "$cur" "$LV_TEXT_JQ$LV_RUNS_JQ" <<<"$e" \
    || die "ledger runs $id: the runs could not be assembled"
}

# --- the lanes (FR-018) ----------------------------------------------------------------------------------------------------
# Which lane an owner belongs to, or null. $live: the names of the sessions that run, or null when that is not known. A lane's
# own claim carries its name. A background run has a session of its own, so it is a lane's only when no other lane could have
# started it: one lane of its stage in the map, or one that runs. Never a guess
LV_LANE_JQ='def lane_role: {plan: "plan", implement: "build", verify: "build", deploy: "deploy"}[.];
  def lane_of($map; $live): . as $o | if ($map | has($o.session_name)) then $o.session_name elif $o.pid == null then null
    else [$map | to_entries[] | select(.value == ($o.role | lane_role)) | .key] as $all
      | if ($all | length) == 1 then $all[0] else [$all[] | select(. as $n | $live // [] | index([$n]))] | if length == 1 then .[0] else null end end end;'
lv_no_sessions() { jq -nc --arg w "$1" '{read: false, why: $w, names: null}'; }   # $1 why, in words of our own
lv_sessions() { # → {read, why, names}: the sessions alive now, from one bounded `claude agents --json` (its shape is measured:
  # .specify/specs/ui-read-contract/research.md). Without --all, which would add finished ones. Anything but the known shape is
  # unknown, never "not running", and its text is never repeated. The bundled run-bounded.sh, never a PATH lookup (AM_TIMEOUT)
  local o rc=0 names
  command -v claude >/dev/null 2>&1 || { lv_no_sessions "claude is not on the PATH of this shell"; return 0; }
  o=$("$AM_TIMEOUT" -k 1 5 claude agents --json </dev/null 2>/dev/null) || rc=$?
  [ "$rc" != 124 ] || { lv_no_sessions "claude agents --json did not answer in 5 seconds"; return 0; }
  [ "$rc" = 0 ] || { lv_no_sessions "claude agents --json failed (exit $rc) — it may be refused in a sandbox"; return 0; }
  names=$(jq -sce 'if length == 1 and (.[0] | type) == "array" and all(.[0][]; type == "object" and (.name | type) == "string")
    then .[0] | map(.name) | unique else error("shape") end' <<<"$o" 2>/dev/null) \
    || { lv_no_sessions "claude agents --json answered in a shape this version does not know"; return 0; }
  jq -nc --argjson n "$names" '{read: true, why: null, names: $n}'
}
lv_leases() { # stdin the claims' ids → {id: "live"|"dead"}. A launched run only: a lane's own claim has no lease
  local id s
  while IFS= read -r id; do
    [ -n "$id" ] || continue
    s=live; if lease_stale "$DIR/$id.json" && ! launcher_alive "$DIR/$id.json"; then s=dead; fi
    printf '%s\t%s\n' "$id" "$s"
  done | jq -Rsc 'split("\n") | map(select(. != "") | split("\t") | {key: .[0], value: .[1]}) | from_entries'
}
lv_stale_minutes() { # → orchestrate.stale_claim_minutes, 60 without one, or a refusal
  local m; m=$(cfgp '.orchestrate.stale_claim_minutes | if . == null then 60 elif type == "number" and . == floor and . >= 1 and . <= 525600 then . else "bad" end') || m=""
  [ -n "$m" ] || m=60
  [[ "$m" =~ ^[0-9]+$ ]] || die "ledger lanes: orchestrate.stale_claim_minutes must be a whole number of minutes from 1 to 525600"
  printf '%s' "$m"
}
LV_LANES_JQ='def claim: .owner as $o | {entry: .id, stage: $o.role, since: ($o.started // null),
    stale: (if $o.started == null then null else (now - ($o.started | fromdate)) > ($minutes * 60) end), lease: ($leases[.id] // "none")};
  $claims[0] as $c | $sessions.names as $live | [$c.sound[] | select(.owner != null) | {lane: (.owner | lane_of($map; $live)), claim: claim}]
  | sort_by([.claim.since, .claim.entry]) as $held
  | {schema_version: 1, as_of: (now | todate), configured: $own, sessions: ($sessions | {read, why}),
     lanes: [$map | to_entries[] | .key as $n | [$held[] | select(.lane == $n) | .claim] as $h
       | {name: $n, role: .value, running: (if $live == null then null else ($live | index([$n])) != null end), holds: ($h[0] // null), holds_more: $h[1:]}
       # nobody named these lanes: a default name is a lane only while a session of that name runs or holds something
       | select($own or .running == true or .holds != null)],
     unattributed: [$held[] | select(.lane == null) | .claim], problems: $c.faults}'
lv_lanes_set_up() { # → true when this project names its lanes, or was set up for several; else false: the map then holds hefesto's default names
  local c; c=$(project_config 2>/dev/null) || c=""
  if [ "${HEFESTO_LANES:-}" = 1 ] || jq -e '.orchestrate | has("lanes") or has("lane_prefix") or has("pane_sessions")' "$c" >/dev/null 2>&1; then echo true; else echo false; fi
}
lanes_json() { # `ledger.sh lanes --json`: each lane of the map, whether its session runs, and what it holds
  local map minutes claims leases sessions ef own
  declare -F dc_load >/dev/null || die "ledger lanes --json: $HERE/ledger-reads.sh not found — the plugin install is incomplete (reinstall it)"
  minutes=$(lv_stale_minutes) || exit 1; map=$(steer_lane_map) || exit 1; own=$(lv_lanes_set_up)
  shopt -s nullglob; ef=("$DIR"/*.json); shopt -u nullglob
  claims=$(dc_load claim ${ef[@]+"${ef[@]}"}) || exit 1
  leases=$(jq -r '.sound[] | select(.owner.pid != null) | .id' <<<"$claims" | lv_leases) && [ -n "$leases" ] || die "ledger lanes: the leases could not be read"
  sessions=$(lv_sessions) && [ -n "$sessions" ] || exit 1
  jq -nc --slurpfile claims <(printf '%s' "$claims") --argjson leases "$leases" --argjson sessions "$sessions" --argjson map "$map" --argjson minutes "$minutes" --argjson own "$own" \
    "$LV_LANE_JQ$LV_LANES_JQ" || die "ledger lanes: the lanes could not be assembled"
}

# --- the environments (FR-019) -------------------------------------------------------------------------------------------
lv_mtime() { stat -c %Y -- "$1" 2>/dev/null || stat -f %m -- "$1" 2>/dev/null; }   # GNU, then BSD
lv_ref() { # $1 a branch → the ref to show and its commit: the remote's, where a promotion lands, else the local one; 1 for none
  # full ref names: a tag called like the branch must not answer for it
  local h
  if h=$(git rev-parse -q --verify "refs/remotes/origin/$1^{commit}" 2>/dev/null); then printf 'origin/%s\t%s\n' "$1" "$h"
  elif h=$(git rev-parse -q --verify "refs/heads/$1^{commit}" 2>/dev/null); then printf '%s\t%s\n' "$1" "$h"
  else return 1; fi
}
lv_changelog_version() { # $1 a commit → v<X.Y.Z>, the newest released section of its CHANGELOG.md (changelog-check.sh's headings), or nothing
  # the blob's own bytes, never `git show`: that runs a textconv the repository's configuration names. awk reads to the end: one
  # that stopped at the first match would end git with SIGPIPE
  git cat-file blob "$1:CHANGELOG.md" 2>/dev/null | LC_ALL=C awk '!v && match($0, /^## \[[0-9]+\.[0-9]+\.[0-9]+\]/) { v = substr($0, 5, RLENGTH - 5) } END { if (v != "") print "v" v }'
}
lv_env_row() { # $1 a branch, $2 the final branch's commit or "", $3 its merged entries (lv_merged_rows) → its row; a value git cannot give is null, and named when odd
  local r ref="" head="" v="" ahead="" why="" items=null
  if r=$(lv_ref "$1"); then
    ref="${r%%$'\t'*}"; head="${r#*$'\t'}"
    # the CHANGELOG first: where only the final branch is tagged, the tag nearest to another one is of a release long ago (HEF-96)
    v=$(lv_changelog_version "$head") && [ -n "$v" ] && [ "${#v}" -le 64 ] || v=$(git describe --tags --abbrev=0 --match 'v[0-9]*' "$head" 2>/dev/null) || v=""
    # a tag's name is anybody's text: only a plain one is repeated
    [ -z "$v" ] || [[ "$v" =~ ^v[0-9][A-Za-z0-9.+_-]{0,63}$ ]] || { v=""; why="the name of its nearest release tag is not a plain one"; }
    if [ -n "$2" ]; then ahead=$(git rev-list --count "$2..$head" 2>/dev/null) || { ahead=""; why="git could not count its commits"; }; fi
    items=$(lv_items_in "$head" "$3") && [ -n "$items" ] || { items=null; why="git could not read its history"; }
  fi
  jq -nc --arg n "$1" --arg ref "$ref" --arg h "$head" --arg v "$v" --arg a "$ahead" --arg w "$why" --argjson items "$items" 'def some: if . == "" then null else . end;
    {name: $n, ref: ($ref | some), head: ($h | some), version: ($v | some), ahead: ($a | some | if . then tonumber else null end), items: $items, why: ($w | some)}'
}
# The merged entries of a repository (branches_json keeps no other phase) and the commits that say where each stands (HEF-97): what `deployed` recorded for that
# environment, else the merge commit of every pull request it had, else a branch recorded as a commit. Only whole ids: a short one, or
# any other text, could name another commit. `released` entries are not here: that phase says it already
LV_MERGED_JQ='def sha: strings | select(test("\\A[0-9a-f]{40}([0-9a-f]{24})?\\z"));
  def commits($env): [.deployments[$env]?.commit? | sha] as $d | [((.prs // [.pr])[]? | .merge_sha?)] as $m
    | if $d != [] then $d elif $m != [] and all($m[]; [sha] != []) then $m else [.branch | sha] end;
  [.sound[] | select((.repo // ".") == $repo)]'
lv_merged_rows() { # $1 the claims, $2 repository name, $3 environment → "<id>\t<commit>" per commit; an entry with none has an empty one
  jq -r --arg repo "$2" --arg env "$3" "$LV_MERGED_JQ"' | .[] | .id as $id | commits($env) | if . == [] then [""] else . end | .[] | "\($id)\t\(.)"' <<<"$1"
}
lv_items_in() { # $1 a commit, $2 the rows → the ids whose commits are all in its history, as a JSON list
  # the history is streamed past the few commits looked for, never held whole
  [ -n "$2" ] || { echo '[]'; return; }
  { printf '%s\n' "$2"; echo "--"; git rev-list "$1" 2>/dev/null || echo BROKEN; } | LC_ALL=C awk -F'\t' '
    !past && $0 == "--" { past = 1; next } !past { id[++n] = $1; want[n] = $2; if ($2 != "") seen[$2] = 0; next }
    $0 == "BROKEN" { broken = 1 } $0 in seen { seen[$0] = 1 }
    END { if (broken) exit 1; for (i = 1; i <= n; i++) if (want[i] == "" || !seen[want[i]]) out[id[i]] = 1; for (i = 1; i <= n; i++) if (!(id[i] in out)) print id[i] }' | jq -Rsc 'split("\n") | map(select(. != "")) | unique'
}
lv_items_unknown() { # $1 the rows → the ids nothing can place: no commit recorded, or one this clone does not hold
  local gone; gone=$(cut -f2 <<<"$1" | grep . | git cat-file --batch-check 2>/dev/null | sed -n 's/ missing$//p') || gone=""
  { printf '%s\n' "$gone"; echo "--"; printf '%s\n' "$1"; } | LC_ALL=C awk -F'\t' '!past && $0 == "--" { past = 1; next } !past { gone[$0] = 1; next } $1 != "" && ($2 == "" || $2 in gone) { print $1 }' \
    | jq -Rsc 'split("\n") | map(select(. != "")) | unique'
}
lv_fetched() { # $1 the common git folder → the time of the last fetch, or nothing. Each worktree has a FETCH_HEAD of its own and
  # they share the refs, so the newest one counts (review of HEF-91). An empty one is a fetch that failed: git empties the
  # file first, so when the fetch before it ran is no longer known there (verify round 1)
  local f t last=""
  for f in "$1/FETCH_HEAD" "$1"/worktrees/*/FETCH_HEAD; do
    [ -s "$f" ] && t=$(lv_mtime "$f") && [ "$t" -gt "${last:-0}" ] && last="$t"
  done
  printf '%s' "$last"
}
lv_repo_branches() { # $1 repository name, $2 its folder, $3 the claims → its object. Runs in a subshell: it changes folder
  local blk rc=0 bm final="" common at="" rows="" b m unknown
  cd "$2" 2>/dev/null || die "ledger branches: cannot enter the folder of repo $1"
  blk=$(branches_block) || rc=$?; [ "$rc" -ne 2 ] || return 1
  bm=$(branches_model "$blk") || return 1
  ! b=$(lv_ref "$(jq -r .final <<<"$bm")") || final="${b#*$'\t'}"
  while IFS= read -r b; do
    m=$(lv_merged_rows "$3" "$1" "$b") || return 1
    rows+="$(lv_env_row "$b" "$final" "$m")"$'\n' || return 1
  done <<<"$(jq -r '.environments[]' <<<"$bm")"
  unknown=$(lv_items_unknown "$(lv_merged_rows "$3" "$1" "")") && [ -n "$unknown" ] || return 1
  common=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) && at=$(lv_fetched "$common") || at=""
  jq -sc --arg n "$1" --argjson m "$bm" --arg at "$at" --argjson u "$unknown" '. as $r | {name: $n, integration: $m.integration, final: $m.final, source: $m.source,
      fetched_at: (if $at == "" then null else ($at | tonumber | todate) end), environments: map(del(.why)), items_unknown: $u,
      problems: [$r[] | select(.why != null) | {repo: $n, branch: .name, why}]}' <<<"$rows"
}
branches_json() { # $1 a repository's name, or "" for all → `ledger.sh branches --json`. BCTX is set; it runs no fetch
  local list name path one out="" claims ef DIR
  declare -F dc_load >/dev/null || die "ledger branches --json: $HERE/ledger-reads.sh not found — the plugin install is incomplete (reinstall it)"
  trusted_check; export GIT_NO_LAZY_FETCH=1   # in a partial clone, git would fetch a missing commit by itself
  list=$(au_repos 2>/dev/null) && [ -n "$list" ] || die "ledger branches: not inside a git repository, and no board names one"
  if [ -n "$1" ]; then
    list=$(awk -F'\t' -v n="$1" '$1 == n' <<<"$list")
    [ -n "$list" ] || die "ledger branches --repo $(steer_safe "$1"): the board does not feed that repo ($(repo_names))"
  fi
  DIR=$(ledger_dir) || exit 1   # computed, never created: this subcommand is answered before the ledger folder is looked up
  shopt -s nullglob; ef=("$DIR"/*.json); shopt -u nullglob
  # only what places a merged entry goes on: a large ledger is megabytes, and each environment of each repository reads it
  claims=$(dc_load claim ${ef[@]+"${ef[@]}"}) && claims=$(jq -c '{faults, sound: [.sound[] | select(.phase == "merged") | {id, repo, phase, pr, prs, branch, deployments}]}' <<<"$claims") || exit 1
  while IFS=$'\t' read -r name path; do
    [ -n "$name" ] || continue
    one=$(lv_repo_branches "$name" "$path" "$claims") && [ -n "$one" ] || one=$(lv_unread_repo "$name" "$list") || exit 1
    out+="$one"$'\n'
  done <<<"$list"
  jq -sc --slurpfile c <(printf '%s' "$claims") '{schema_version: 1, as_of: (now | todate), repos: map(select(.name) | del(.problems)),
    problems: ((map(.problems) | add // []) + [$c[0].faults[] | {repo: null, branch: null, id, why: "its entry could not be read, so no list says where it is: \(.why)"}])}' <<<"$out"
}
lv_unread_repo() { # $1 a repository that could not be read (its reason is on stderr), $2 the ones asked for → its problem alone, so
  # that it hides no other; a refusal when it is the only one, for then there is no answer
  case "$2" in *$'\n'*) ;; *) die "ledger branches: repo $1 could not be read (the reason is above, or its folder is no git repository)" ;; esac
  jq -nc --arg n "$1" '{problems: [{repo: $n, branch: null, why: "its branch model or its folder could not be read — ledger.sh branches --repo \($n) says why"}]}'
}

# --- following changes (FR-020) ----------------------------------------------------------------------------------------------
# Every tick takes the checksums of the entry and action files and the times of the column files, and reads only the entries
# and actions whose checksum moved. What was
# seen last is held in shell variables. A file that does not parse keeps its old state and is read again at the next tick, so
# the others go on meanwhile; at the second failure in a row it is named once (`unreadable`).
WT_TICK=2; WT_BEAT=30; WT_COL_KEYS=(); WT_COL_FILES=()
wt_seconds() { # $1 the variable's name, $2 its default → whole seconds from 1 to 60, or a refusal
  local v="${!1:-$2}"
  [[ "$v" =~ ^([1-9]|[1-5][0-9]|60)$ ]] || die "ledger watch: $1 must be whole seconds from 1 to 60"
  printf '%s' "$v"
}
wt_columns() { # → WT_COL_KEYS and WT_COL_FILES: the column files of a tasks board, as status-board.sh resolves them; none on a GitHub board
  local c root top; c=$(project_config) && [ -n "$c" ] || return 0
  jq -e '.source == "tasks-repo"' "$c" >/dev/null 2>&1 || return 0
  if is_external; then top=$(jq -r .board_top <<<"$BCTX"); else top=$(git rev-parse --show-toplevel 2>/dev/null) || top="$PWD"; fi
  root=$(jq -r '.root // "."' "$c")
  while IFS=$'\t' read -r c root; do WT_COL_KEYS+=("$c"); WT_COL_FILES+=("$top/$root"); done < <(jq -r --arg r "$root" '
    {todo: "TODO.md", doing: "DOING.md", done: "DONE.md", backlog: "BACKLOG.md"} as $d | .columns as $c
    | $d | keys_unsorted[] | "\(.)\t\($r)/\($c[.] // $d[.])"' "$c")
}
wt_sums() { # → cksum's line for each entry and action file that is there
  local files=(); shopt -s nullglob; files=("$DIR"/*.json "$DIR"/actions/*.json); shopt -u nullglob
  [ "${#files[@]}" -eq 0 ] || cksum "${files[@]}" 2>/dev/null
}
wt_stamp() { # $1 a column file → its inode, size and times, or 1. Never opened: it is in the repository, where a sandboxed
  # session writes, and a pipe or a sparse file of terabytes put there would hang the whole watch (review of HEF-91)
  [ -f "$1" ] || return 1
  stat -L -c '%i %s %y %z' -- "$1" 2>/dev/null || stat -L -f '%i %z %Fm %Fc' -- "$1" 2>/dev/null   # GNU, then BSD
}
wt_listing() { # → one line per file: "<checksum and size, or a column's stamp>\t<entry|action|board>\t<id>\t<path>"
  local sum size path id i
  wt_sums | while read -r sum size path; do
    id="${path##*/}"; id="${id%.json}"   # no process per file: this runs at every tick
    case "$path" in
      "$DIR"/actions/*) printf '%s %s\taction\t%s\t%s\n' "$sum" "$size" "$id" "$path" ;;
      *) printf '%s %s\tentry\t%s\t%s\n' "$sum" "$size" "$id" "$path" ;;
    esac
  done
  for i in ${WT_COL_FILES[@]+"${!WT_COL_FILES[@]}"}; do
    sum=$(wt_stamp "${WT_COL_FILES[$i]}") || continue
    printf '%s\tboard\t%s\t%s\n' "$sum" "${WT_COL_KEYS[$i]}" "${WT_COL_FILES[$i]}"
  done
}
WT_SEEN_JQ='def word: if type == "string" then plain | .[0:200] else null end;
  def seen: {phase: (.phase | word), blocked: (if (.blocked_on | type) == "object" then .blocked_on.kind | word else null end), status: (.status | word),
    owner: (.owner | if type == "object" and (.session_name | type) == "string" and (.role | IN("plan", "implement", "verify", "deploy")) then {session_name, role, started: (.started | word), pid} else null end),
    runs: [.runs | if type == "array" then .[] else empty end | if type == "object" then {role: (.role | word), exit: (.exit | if type == "number" then . else null end), tag: (.tag | word)} else {} end]};'
wt_read() { # $@ files → one line per file: {path, seen}, `seen` null for one that is not one JSON object now
  [ $# -gt 0 ] || return 0
  local o f
  if o=$(jq -nc "$LV_TEXT_JQ$WT_SEEN_JQ"' [inputs | {path: input_filename, seen: (if type == "object" then seen else null end)}]' "$@" 2>/dev/null) \
    && jq -e --argjson n $# 'length == $n and (map(.path) | unique | length) == $n' <<<"$o" >/dev/null 2>&1; then jq -c '.[]' <<<"$o"; return; fi
  for f in "$@"; do
    o=$(jq -sc --arg p "$f" "$LV_TEXT_JQ$WT_SEEN_JQ"' if length == 1 and (.[0] | type) == "object" then {path: $p, seen: (.[0] | seen)} else error("shape") end' "$f" 2>/dev/null) \
      || o=$(jq -nc --arg p "$f" '{path: $p, seen: null}')
    printf '%s\n' "$o"
  done
}
# stdin the listing; $old the files as last seen, by path; $reads the files read now. First the new state, then one line per change
WT_STEP_JQ='def stamp: {schema_version: 1, as_of: (now | todate)} + .;
  def holds($files): [$files[] | select(.src == "entry" and .seen.owner != null) | {lane: (.seen.owner | lane_of($map; null)), entry: .id, stage: .seen.owner.role, since: .seen.owner.started}]
    | map(select(.lane != null)) | group_by(.lane) | map({key: .[0].lane, value: (sort_by([.since, .entry]) | map({entry, stage, since}))}) | from_entries;
  def entry_lines($o): .id as $id | (if $o == null then "added" elif .gone then "removed" elif $o.seen == null then "updated" elif .seen.phase != $o.seen.phase then "phase"
        elif .seen.blocked != $o.seen.blocked then "blocked" else "updated" end) as $c
    | {event: "entry", id: $id, change: $c, phase: .seen.phase, blocked: .seen.blocked},
      (if .gone or $o.seen == null then empty else .seen.runs[($o.seen.runs | length):][] | {event: "run", id: $id, change: "ended", role, exit, tag} end),
      (if .gone or .seen.owner == null or [.seen.owner.pid, .seen.owner.started] == [$o.seen.owner.pid, $o.seen.owner.started] then empty
        else {event: "run", id: $id, change: "started", role: .seen.owner.role, exit: null, tag: null} end);
  def lines($o): if .src == "entry" then entry_lines($o)
    else (if $o == null then "added" elif .gone then "removed" else "updated" end) as $c
      | if .src == "action" then {event: "action", id, change: $c, status: .seen.status} else {event: "board", name: .id, change: $c} end end;
  ($old[0] // {}) as $old | ($reads | map({key: .path, value: .}) | from_entries) as $read
  | [split("\n")[] | select(. != "") | split("\t") | {key: (.[2] + "\t" + .[3]), value: {sum: .[0], src: .[1], id: (.[2] | gsub("[^A-Za-z0-9_-]"; "?")), path: .[3]}}] | from_entries as $now
  | ($now | with_entries(.key as $k | $old[$k] as $o | .value |= (. as $f
      | if $o != null and $o.sum == .sum and ($o.failed // 0) == 0 then $o
        elif .src == "board" then . + {seen: {}}
        elif $read[.path].seen != null then . + {seen: $read[.path].seen}
        else ($o // {src, id, path, seen: null}) + {sum: null, failed: (($o.failed // 0) + 1)} end))) as $new
  | $new, (if $first then empty else
      ([($new | to_entries[] | $old[.key] as $o | .value | if (.failed // 0) > 0 then (if .failed == 2 then {event: .src, id, change: "unreadable"} else empty end)
          elif $o == null or $o.sum != .sum then lines($o) else empty end),
        ($old | to_entries[] | select($new[.key] == null) | .value as $o | $o + {gone: true} | lines($o))] | .[] | stamp),
      (holds($old) as $a | holds($new) as $b | [$a, $b | keys[]] | unique[] | select($a[.] != $b[.]) | ($b[.] // []) as $h
        | {event: "lane", name: ., change: (if $h == [] then "free" else "holds" end), holds: ($h[0] // null), holds_more: $h[1:]} | stamp) end)'
wt_step() { # $1 the state, $2 the listing, $3 the listing's lines already seen, $4 true for the first look → the new state, then the lines
  # by the line's own second field, never by a text found in it: a column's path is the config's, and a tab in it would name
  # another file to open (review of HEF-91)
  local src path paths=()
  while IFS=$'\t' read -r _ src _ path; do case "$src" in entry|action) paths+=("$path") ;; esac; done < <(grep -vxF -f <(printf '%s\n' "${3:--}") <<<"$2")   # never an empty pattern: some greps take it for every line
  jq -Rsc --slurpfile old <(printf '%s' "$1") --slurpfile reads <(wt_read ${paths[@]+"${paths[@]}"}) --argjson first "$4" --argjson map "$WT_MAP" \
    "$LV_TEXT_JQ$LV_LANE_JQ$WT_STEP_JQ" <<<"$2"
}
wt_settled() { # $1 the state, $2 the listing → the lines of the files that were read; a failed one's is marked, never left out: it differs
  # from the file's next line, so the next tick reads it again, and from no line, so a file removed meanwhile is told
  local failed; failed=$(jq -r '.[] | select((.failed // 0) > 0) | .path' <<<"$1")
  if [ -z "$failed" ]; then printf '%s\n' "$2"; else awk -F'\t' 'NR == FNR { bad[$0] = 1; next } { print ($4 in bad ? "unread\t" $4 : $0) }' <(printf '%s\n' "$failed") <(printf '%s\n' "$2"); fi
}
wt_emit() { printf '%s\n' "$1" 2>/dev/null; }   # 1 when nobody reads any more
wt_mark() { jq -nc --arg e "$1" --argjson n "${#WT_COL_FILES[@]}" '{schema_version: 1, as_of: (now | todate), event: $e} + (if $e == "ready" then {board_watched: ($n > 0)} else {} end)'; }
wt_changes() { # one look, on watch_cmd's own st and seen → the lines of what changed; 1 when nobody reads
  local now out new; now=$(wt_listing)
  [ "$now" != "$seen" ] || return 0
  # head and tail, never "${out#*$'\n'}": in a UTF-8 locale bash takes a time that grows with the square of the state, and
  # 120 entries went past FR-020's five seconds (review of HEF-91)
  out=$(wt_step "$st" "$now" "$seen" false) && new=$(head -n 1 <<<"$out") && [ -n "$new" ] || return 0   # tried again at the next tick
  st="$new"; seen=$(wt_settled "$st" "$now"); out=$(tail -n +2 <<<"$out")
  [ -z "$out" ] || wt_emit "$out"
}
wt_prepare() { # → the intervals, the lane map and the column files, each read once per watch; or a refusal
  WT_TICK=$(wt_seconds HEFESTO_WATCH_TICK 2) || exit 1
  WT_BEAT=$(wt_seconds HEFESTO_WATCH_BEAT 30) || exit 1
  WT_MAP=$(steer_lane_map) || exit 1
  wt_columns
}
watch_cmd() { # --json: a `ready` line, then a line per change and a heartbeat, until nobody reads
  local st now seen beat
  [ "$*" = --json ] || usage
  # a write to a closed pipe must answer 1, whatever this shell inherited, and end the loop: the exit code is then 0
  wt_prepare; trap '' PIPE
  now=$(wt_listing); st=$(wt_step '{}' "$now" "" true) || die "ledger watch: the ledger could not be read"
  seen=$(wt_settled "$st" "$now"); wt_emit "$(wt_mark ready)" || exit 0; beat=$SECONDS
  while sleep "$WT_TICK"; do
    wt_changes || exit 0
    [ $((SECONDS - beat)) -ge "$WT_BEAT" ] || continue
    wt_emit "$(wt_mark heartbeat)" || exit 0; beat=$SECONDS
  done
}
