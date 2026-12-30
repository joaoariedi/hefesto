# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs are single-quoted on purpose
# board-json.sh — `status-board.sh --json`: the whole board as one JSON object, for a UI and any other reader
# (ui-read-contract FR-001..009, FR-024; docs/hooks.md documents every field). Sourced by status-board.sh, functions
# only (that file is at its size limit). Uses its SOURCE, CONFIG, TROOT, BCTX, HERE, die, cfg, col, need_fn,
# column_headings, kinds_map and KIND_JQ, and board-steer.sh's STEER_JQ; board-github.sh's ghb_json_rows feeds the
# github source.
#
# - One rule, two readers: an item's heading, priority and kind come from the definitions the single-item reads use, so
#   `--json` and `--item-priority` / `--item-kind` cannot disagree.
# - A bad ITEM never blanks the board: its value is null and `problems` names it. A bad CONFIG, column file, page or
#   ledger refuses, with nothing on stdout (constitution 5).
# - Titles are untrusted text. Text inside an HTML comment is never shown.
# - Large JSON travels on stdin or as a file, never as an argument: one argument over 128 KB fails on Linux.

bj_die() { die "status-board --json: $*"; }

# The `subjects` block (FR-006), normalised: every key checked, a sub's missing rank taken from its parent (FR-007). An
# error names the place by its index, never by the config's own text.
BJ_SUBJECTS_JQ='def one_line: type == "string" and test("^[^[:cntrl:]]{1,80}\\z") and test("[^ ]");
  def match_ok($at): if . == null then {}
    elif type != "object" then error("\($at).match must be an object")
    elif (keys - ["app", "category", "id", "kind", "repo"]) != [] then error("\($at).match takes category, kind, repo, app and id only")
    elif any(.[]; type != "array" or length == 0 or any(.[]; type != "string" or . == "")) then error("\($at).match: every value must be a non-empty list of strings")
    elif ((.kind // []) - ["feature", "incident", "vulnerability"]) != [] then error("\($at).match.kind takes feature, incident or vulnerability")
    elif ((.id // []) | all(test("^[A-Za-z0-9._*-]{1,64}\\z")) | not) then error("\($at).match.id takes patterns of letters, digits, . _ - and * (any text), like PERF-*")
    else . end;
  # never a parameter named $keys: jq would define a filter `keys` with it, which hides the builtin
  def subject_ok($at; $allowed): if type != "object" then error("\($at) must be an object")
    elif (keys - $allowed) != [] then error("\($at) takes \($allowed | join(", ")) only")
    elif (.id | type != "string" or (test("^[a-z0-9-]{1,64}\\z") | not)) then error("\($at).id must be a name of a-z, 0-9 and -")
    elif (.label | one_line | not) then error("\($at).label must be one line of at most 80 characters")
    elif (.rank | . != null and (type != "number" or . < 1 or . != floor)) then error("\($at).rank must be a whole number from 1")
    else {id, label, rank, match: (.match | match_ok($at))} end;
  def subs_of($at; $rank): (.sub // []) | if type != "array" then error("\($at).sub must be a list") else . end
    | [range(length) as $j | .[$j] | subject_ok("\($at).sub[\($j)]"; ["id", "label", "rank", "match"]) | .rank = (.rank // $rank)];
  def subjects: (.subjects // []) | if type != "array" then error("subjects must be a list") else . end
    | [range(length) as $i | "subjects[\($i)]" as $at | .[$i]
       | subject_ok($at; ["id", "label", "rank", "match", "sub"]) as $s | $s + {sub: subs_of($at; $s.rank)}]
    | if ([.[] | .id, .sub[].id] | length != (unique | length)) then error("subjects: an id is used twice (ids are unique across subjects and subs)") else . end;'

# An item's values. Each `<x>_of` reads the raw text and answers {value} or {bad: why}; `why` shows board text through
# `safe` only, the filter of safe_name.
BJ_VALUES_JQ='def safe: gsub("[^a-z0-9_-]"; "?") | .[0:32];
  def safe_list: map(safe) | (.[0:5] | join(", ")) + (if length > 5 then ", +\(length - 5) more" else "" end);
  def board_priority($id): priority_of($id) | if .why == "several" then {bad: "\(.bad | length) different priority: lines (\(.bad | safe_list)) — keep one, P0–P9"}
    elif .why == "shape" then {bad: "priority: \(.bad[0] | safe) is not P0–P9"} else . end;
  # repo:, app: and rfc: are read as --item-repo, --item-app and --item-rfc read them. Where a comment makes that text
  # differ from the visible one, neither is shown: one value would be another than the single-item read gives, or hidden text
  def routed($k; f): [stripped | lines_in($k)] as $n
    | if $n == [lines_of($k)] then $n | f else {bad: "an HTML comment changes how its \($k): line is read — move the comment, or take the > out of it"} end;
  def repo_of($repos): if $repos == null then {value: null} else routed("repo";
    ([.[] | gsub("[,`\t]"; " ") | split(" ")[] | select(. != "")] | unique) as $n
    | if ($n | length) == 0 then (if ($repos | length) == 1 then {value: ($repos | keys_unsorted[0])} else {bad: "names no repo"} end)
      elif ($n | length) > 1 then {bad: "targets \($n | length) repos (\($n | safe_list)) — split it into one item per repo"}
      elif ($repos | has($n[0])) then {value: $n[0]} else {bad: "names repo \($n[0] | safe), which the board does not feed"} end) end;
  def app_of: routed("app"; . as $n
    | if ($n | length) == 0 then {value: null} elif ($n | length) > 1 then {bad: "names \($n | length) apps — one item, one owning app"}
      elif ($n[0] | test("^[a-z0-9][a-z0-9-]{0,31}\\z")) then {value: $n[0]} else {bad: "app \($n[0] | safe) is not a name like backend"} end);
  def rfc_of($dir): routed("rfc"; . as $n | ($n[0] // "" | ltrimstr("./")) as $p
    | if ($n | length) == 0 then {value: null} elif ($n | length) > 1 then {bad: "names \($n | length) RFCs — one item, one RFC"}
      elif ($p | test("^[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)*\\z") and endswith(".md") and startswith($dir + "/") and (split("/") | index([".."]) == null))
      then {value: $p} else {bad: "the rfc: line must name a .md file inside \($dir)/ (got \($p | safe))"} end);
  def size_of: values_of("size") as $n
    | if ($n | length) == 0 then {value: null} elif ($n | length) > 1 then {bad: "\($n | length) different size: lines (\($n | safe_list)) — keep one"}
      elif ($n[0] | IN("s", "m", "l", "xl")) then {value: ($n[0] | ascii_upcase)} else {bad: "size \($n[0] | safe) is not S, M, L or XL"} end;
  def subject_line($subjects): ([lines_of("subject")] | unique) as $n
    | if ($n | length) == 0 then {value: null} elif ($n | length) > 1 then {bad: "\($n | length) different subject: lines (\($n | safe_list)) — keep one"}
      else ($n[0] | split("/")) as $p | first($subjects[] | select(.id == $p[0])) // null
        | if . != null and ($p | length) == 1 then {value: {id, sub: null}}
          elif . != null and ($p | length) == 2 and any(.sub[]; .id == $p[1]) then {value: {id, sub: $p[1]}}
          else {bad: "subject \($n[0] | safe) is not in the subjects block"} end end;
  # an id is held by a pattern whole, never a part of it: `*` is any text, every other character itself
  def id_like($id): any(.[]; . as $p | $id | test("^" + ($p | gsub("\\."; "\\.") | gsub("\\*+"; ".*")) + "\\z"));
  def holds($m): . as $i | $m != {} and ($m | to_entries | all(. as $e | if $e.key == "id" then $e.value | id_like($i.id) else $e.value | index([$i[$e.key]]) != null end));
  def place($subjects): . as $i | first($subjects[] as $s | ($s.sub[] | select(.match as $m | $i | holds($m)) | {id: $s.id, sub: .id}),
    ($s | select(.match as $m | $i | holds($m)) | {id, sub: null})) // null;
  def title_of($id): (visible | split("\n")[0] // "" | sub("^#+[ \t]*"; "")) as $h | ($h | split($id)) as $p
    | (if ($p | length) > 1 then ($p[1:] | join($id)) else $h end) | gsub("[[:cntrl:]]"; " ")
    | sub("^[ )\\]—–:|*_~-]+"; "") | trim_end | if . == "" then $id else . end;'

# The lines of a column file that a comment may cover, as [line of the <!--, line of the -->]: the heading at line n may be
# commented when .[0] < n <= .[1]. Code fences are not read (HEF-93): the reader that did lost items and showed hidden text
# in four ways (a `## ` line in a block, CRLF ends, longer fences), and whether a mark in a block is one is a judgement this
# read cannot make safely. So every <!-- counts, up to the first -->, and an unsure heading is listed by its id alone. One
# exception: a mark with a letter or a backtick before it on its line is a word of a sentence when no --> follows it before
# the next <!--; Markdown ends such a comment with its paragraph, so it reaches no heading. in_words looks back only to the
# last --> of the line: what stands before a closed comment is not before this mark.
BJ_COMMENTS_JQ='def nl: explode | map(select(. == 10)) | length;
  def in_words: split("-->") | last // "" | split("\n") | last // "" | test("[[:alpha:]`]");
  def comment_spans: (. + "\n" | split("<!--")) as $p
    | reduce range(1; $p | length) as $k ({line: (1 + ($p[0] | nl)), from: null, spans: []};
        ($p[$k] | split("-->")) as $c
        | (if ($c | length) > 1 then .spans += [[(.from // .line), (.line + ($c[0] | nl))]] | .from = null
           elif .from == null and ($p[$k - 1] | in_words | not) then .from = .line else . end)
        | .line += ($p[$k] | nl))
    | if .from then .spans += [[.from, infinite]] else . end | .spans;
  # A <!-- in an item that is not closed before the next one, or at all, hides lines of the item itself. --item-priority does
  # not see them either, so the values are as it gives them, but never silently. Only what follows such a mark is searched: a
  # value in a closed comment is hidden on purpose. The mark goes back in front, so a key on its own line is no value line
  def stray_problem($id): [split("<!--")[1:][] | select(contains("-->") | not) | "<!--" + .] as $lost
    | [("priority", "size", "subject", "repo", "app", "rfc") as $k | select(any($lost[]; [lines_in($k)] != [])) | $k + ":"]
    | if . == [] then empty else {id: $id, field: "text", why: "a <!-- in its text is not closed and hides its \(join(", ")) line — close it, or reword it"} end;'

# One row {column, position, id, text, trusted, …} → {item, problems}. `places` marks an id that owns several headings:
# every single-item read refuses it (HEF-90), so nothing is read from its text.
# `commented` marks a heading a comment may cover, or whose id is inside one: the line of the <!--. It is listed, so no item
# is ever lost, but by its id alone: none of its text is read or shown.
BJ_ITEM_JQ='def item_of($c): . as $r | (.trusted and .places == null and .commented == null) as $readable
    | (if $readable then .text | {priority: board_priority($r.id), repo: repo_of($c.repos), app: app_of, rfc: rfc_of($c.rfc_dir),
         size: size_of, subject: subject_line($c.subjects)} else {} end) as $v
    | (if .places != null or .commented != null then {} elif has("kind") then {kind, category} else (.text | glyph_of($c.kinds; $r.id)) as $g
         | {kind: ($c.kinds[$g // ""].kind // "feature"), category: (if $g then {glyph: $g, label: $c.kinds[$g].label} else null end)} end) as $k
    | {category: $k.category.label, kind: $k.kind, repo: $v.repo.value, app: $v.app.value, id: $r.id} as $f
    | (if $v.subject.value != null then $v.subject.value elif $v.subject.bad != null or .places != null or .commented != null then null else $f | place($c.subjects) end) as $s
    | {item: {id, title: (if .commented != null then .id else (.text | title_of($r.id)) end), column, position, category: $k.category, priority: $v.priority.value, kind: $k.kind,
         repo: $v.repo.value, app: $v.app.value, rfc: $v.rfc.value, subject: $s, size: $v.size.value,
         blocked_kind: $c.ledger.entries[$r.id].blocked_kind, pr: $c.ledger.entries[$r.id].pr, waits_on: $c.ledger.waits[$r.id], trusted},
       problems: ([if .places then {id, field: "column", why: .places}
           elif .commented != null then {id, field: "column", why: "a <!-- on line \(.commented) of the \(.column) column may comment out its heading, so only its id is shown — close the comment above it, or reword the mark"} else empty end]
         + [if $readable then .text | stray_problem($r.id) else empty end] + [$v | to_entries[] | select(.value.bad != null) | {id: $r.id, field: .key, why: .value.bad}])};
  # an id in several headings is listed once, where --item-position looks first (a commented heading last)
  def once: group_by(.id) | map(sort_by([(.commented != null), (.column as $x | ["doing", "todo", "backlog"] | index([$x]) // 3), .position])
    | if length == 1 then .[0] else (length) as $n | (map("\(.column) \(.position)") | .[0:5] | join(", ")) as $w
        | .[0] + {places: "\($n) headings have \(.[0].id) as their first id (\($w)\(if $n > 5 then ", +\($n - 5) more" else "" end)) — only one may; reword the others"} end);'

bj_tasks_columns() { # → [{key, label}] in the order the config lists its columns; the label is the file's name without .md
  jq -c '(.columns // {}) as $c | {todo: "TODO.md", doing: "DOING.md", done: "DONE.md", backlog: "BACKLOG.md"} as $d
    | [$c | keys_unsorted[] | select(in($d))] | . + (($d | keys_unsorted) - .)
    | map({key: ., label: ($c[.] // $d[.] | split("/") | last | rtrimstr(".md"))})' "$CONFIG"
}
bj_tasks_config_ok() { # a pattern grep cannot read would find no heading, and the board would look empty
  grep -qE -- "$ITEM_HEADING" </dev/null 2>/dev/null; [ $? -le 1 ] || bj_die "item_heading in $CONFIG is not a valid grep -E pattern"
  grep -qE -- "$ID_PATTERN" </dev/null 2>/dev/null; [ $? -le 1 ] || bj_die "id_pattern in $CONFIG is not a valid grep -E pattern"
}
bj_column_rows() { # $1 column key, $2 its text → one row per item heading, as one JSON array
  # Its headings and its bodies are the same text, whatever is written meanwhile. An item runs from its own heading to the
  # next one that matches item_heading, as item_body has it; its position is its rank among the headings that carry an id,
  # as steer_position has it.
  # `shown` is the same reading with each line's own comments taken out: a heading whose id is another there has it in a comment
  local txt="$2"
  jq -Rsc --arg c "$1" --rawfile shown <(jq -Rsr "$STEER_JQ"' split("\n") | map(visible) | join("\n")' <<<"$txt" | column_headings - | cut -f1,2) --rawfile own <(column_headings - <<<"$txt" | cut -f1,2) --rawfile heads <(grep -naE -- "$ITEM_HEADING" <<<"$txt" | cut -d: -f1) "$STEER_JQ$BJ_COMMENTS_JQ"'
    split("\n") as $l | ($heads | split("\n") | map(select(. != "") | tonumber)) as $h
    | ([range($h | length) as $k | {key: ($h[$k] | tostring), value: ($h[$k + 1] // (($l | length) + 1))}] | from_entries) as $end
    | ($shown | split("\n") | map(select(. != "") | split("\t") | {key: .[0], value: .[1]}) | from_entries) as $shown
    | ($l | join("\n") | comment_spans) as $spans | [$own | split("\n")[] | select(. != "") | split("\t")] | to_entries
    | map((.value[0] | tonumber) as $n | .value[1] as $id | $end[.value[0]] as $stop | {column: $c, position: (.key + 1), id: $id, trusted: true,
        commented: (first($spans[] | select(.[0] < $n and $n <= .[1]) | .[0]) // (if $shown[$n | tostring] == $id then null else $n end)),
        text: ($l[$n - 1:$stop - 1] | join("\n"))})' <<<"$txt"
}
bj_tasks_files() { # → BJ_COLS and BJ_FILES: each column key and its file; a file under two keys counts once, as owned_heading has it
  local c f s; BJ_COLS=(); BJ_FILES=()
  for c in doing todo backlog 'done'; do
    f="$TROOT/$(col "$c")"
    for s in ${BJ_FILES[@]+"${BJ_FILES[@]}"}; do [ "$f" -ef "$s" ] && continue 2; done
    BJ_COLS+=("$c"); BJ_FILES+=("$f")
  done
}
bj_tasks_texts() { # → BJ_TEXTS: the text of each file of BJ_FILES, all as they stood at one moment. Read one after another, an
  # item moved meanwhile was in neither column at exit 0 (HEF-93): two passes in a row must agree. Not the files' times, which
  # can stay the same across an edit
  local i t same pass=0; BJ_TEXTS=()
  while [ "$pass" -lt 4 ]; do
    same=$pass   # the first pass has nothing to compare with
    for i in "${!BJ_FILES[@]}"; do
      { [ -f "${BJ_FILES[$i]}" ] && t="$(cat -- "${BJ_FILES[$i]}" 2>/dev/null && printf x)"; } || bj_die "the ${BJ_COLS[$i]} column ${BJ_FILES[$i]} is missing or unreadable"
      [ "$t" = "${BJ_TEXTS[$i]:-}" ] || same=0
      BJ_TEXTS[$i]="$t"
    done
    [ "$same" = 0 ] || return 0
    pass=$((pass + 1))
  done
  bj_die "the board changed during the read; run it again"
}
bj_tasks_rows() { # → every row of the four columns
  local i r all=""; bj_tasks_files; bj_tasks_texts
  for i in "${!BJ_COLS[@]}"; do
    r="$(bj_column_rows "${BJ_COLS[$i]}" "${BJ_TEXTS[$i]%x}")" && [ -n "$r" ] || exit 1
    all+="$r"$'\n'
  done
  printf '%s' "$all"
}

# an entry's PR as a link a reader may show. A worker can record any string as the URL, so only an https URL of plain
# characters passes: javascript: would run in a UI that links it. ledger-reads.sh holds the same line (the suite compares them)
PR_LINK_JQ='def pr_link: ((.pr | objects | .url | strings) // "") | if test("^https://[A-Za-z0-9.-]+(:[0-9]+)?/[A-Za-z0-9._~/%?#=&+-]*\\z") then {number: ([capture("/(pull|merge_requests)/(?<n>[0-9]+)").n | tonumber][0]), url: .} else null end;'
bj_ledger() { # → {entries: {id: {blocked_kind, pr}}, waits: {id: {name}}, problems: […]}, or null when the board has no
  # ledger (FR-009). A record that decisions could not read is a problem here too: it never refuses the board
  local l d
  { [ -f "$HERE/ledger.sh" ] && [ -n "$BCTX" ] && [ "$(jq -r '.ledger_dir // empty' <<<"$BCTX")" != "" ]; } || { echo null; return 0; }
  l="$(bash "$HERE/ledger.sh" list)" || bj_die "the ledger could not be read (its reason is above)"
  d="$(bash "$HERE/ledger.sh" decisions --json)" || bj_die "the pending decisions could not be read (the reason is above)"
  jq -nc --slurpfile l <(printf '%s' "$l") --slurpfile d <(printf '%s' "$d") "$PR_LINK_JQ"'
    {entries: ($l[0] | map(select(.id | type == "string") | {key: .id, value: {blocked_kind: ((.blocked_on | objects | .kind | strings) // null), pr: pr_link}}) | from_entries),
     waits: ($d[0].decisions | map({key: .entry, value: .waits_on}) | from_entries),
     problems: ($d[0].problems | map({id, field: "ledger", why: "its ledger \(.source) could not be read: \(.why)"}))}'
}
bj_rfc_dir() { # → orchestrate.rfc_dir, held to item_rfc's shape
  local d re='^[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)*$'
  d="$(cfg '.orchestrate.rfc_dir // "docs/rfcs"')"; d="${d%/}"
  { [[ "$d" =~ $re ]] && [[ "/$d/" != */../* ]] && [[ "/$d/" != */./* ]]; } || bj_die "orchestrate.rfc_dir in $CONFIG must be a relative folder like docs/rfcs, with no '..'"
  printf '%s' "$d"
}
bj_subjects() { # → the normalised subjects block, or a refusal naming the key
  local out
  out="$(jq -c "$BJ_SUBJECTS_JQ"' subjects' "$CONFIG" 2>&1)" || bj_die "the subjects block in $CONFIG is not valid: ${out#jq: error*: }"
  printf '%s' "$out"
}

bj_tasks_read() { # a tasks board → board_json’s own columns, kinds, repos and rows (its locals), or the refusal
  bj_tasks_config_ok; kinds="$(kinds_map --json)" || exit 1; columns="$(bj_tasks_columns)" && [ -n "$columns" ] || bj_die "columns in $CONFIG must map column names to file names"
  [ -z "$BCTX" ] || repos="$(jq -c '.repos // null' <<<"$BCTX")"
  rows="$(bj_tasks_rows)" || exit 1
}
board_json() { # the board as one object on stdout (FR-001, FR-002), or nothing there and the reason on stderr
  local columns kinds='{}' repos=null subjects rfc rows ledger conf
  [ -n "${STEER_JQ:-}" ] || bj_die "hooks/board-steer.sh must sit beside status-board.sh"
  subjects="$(bj_subjects)" || exit 1; rfc="$(bj_rfc_dir)" || exit 1
  if [ "$SOURCE" = github-project ]; then
    columns="$(ghb_json_columns)" || exit 1; rows="$(ghb_json_rows "$columns")" || exit 1
  else
    bj_tasks_read
  fi
  ledger="$(bj_ledger)" && [ -n "$ledger" ] || exit 1
  conf="$(jq -nc --argjson k "$kinds" --argjson r "$repos" --argjson s "$subjects" --arg d "$rfc" '{kinds: $k, repos: $r, subjects: $s, rfc_dir: $d}')" || exit 1
  jq -sc --argjson conf "$conf" --argjson columns "$columns" --slurpfile ledger <(printf '%s' "$ledger") --arg source "$SOURCE" \
    "$STEER_JQ$KIND_JQ$BJ_VALUES_JQ$BJ_COMMENTS_JQ$BJ_ITEM_JQ"'
    ($conf + {ledger: $ledger[0]}) as $c | ($columns | map(.key)) as $order
    | (add // [] | once | sort_by([(.column as $x | $order | index([$x])), .position]) | map(item_of($c))) as $rows | [$rows[].item] as $items
    | {schema_version: 1, as_of: (now | todate), source: $source, ledger: ($c.ledger != null), columns: $columns,
       subjects: ($c.subjects | map({id, label, rank, sub: (.sub | map({id, label, rank}))})),
       items: $items, unplaced: [$items[] | select(.subject == null) | .id], problems: ([$rows[].problems[]] + ($c.ledger.problems // []))}' <<<"$rows" \
    || bj_die "the board could not be assembled"
}
