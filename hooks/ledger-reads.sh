# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs are single-quoted on purpose
# ledger-reads.sh — `ledger.sh decisions --json [--commands]`: every decision that waits on the person, one row each
# (ui-read-contract FR-010..FR-014; docs/hooks.md documents the fields). SOURCED by ledger.sh when present; never run on
# its own. Uses ledger.sh's globals and helpers (DIR, HERE, BCTX, die, usage, cfgp, entry_repo_top, spec_dir_abs),
# the store (store_get, store_dir, hef_cache), the caller checks (am_not_worker, am_lane_role), merge_by_resolve and the
# classifiers (au_*). It writes nothing in the ledger folder or the approval store (FR-021).
#
# Two forms. The plain one is safe for a browser: no command, no signature flag, no path into hefesto's state, whatever
# the texts it quotes hold. `--commands` is the orchestrator's and a person's in a terminal: the exact command lines too.
#
# This helper runs OUTSIDE the sandbox, and the texts it quotes are written INSIDE it, by a session that read untrusted
# text. So each read of a file is one open by dc_open_read, judged on what was opened (HEF-93): the worktree's .git file, the
# evidence, and the files the classifiers judge, which get a private copy and never open the worktree's names. A question
# row reads its files twice, for the kind and for the evidence: each read is safe, the two may see different texts.

DC_NOT_SHOWN="not shown: the file is not where the pipeline writes it"
DC_HIDDEN="[not shown here: read it in the orchestrator session]"
DC_EVIDENCE_MAX=4000
DC_KIND_NAMES='{"1": "architecture/security", "2": "task kind/priority", "3": "promotion", "4": "dangerous step"}'
# What each decision offers, the recommended option first: step 2's tables of commands/hef.orchestrate.md as data. The
# suite holds every label and command to that text (SC-011), so change both together. A command starts at `ledger.sh`;
# {…} is filled from the ledger, <…> is left for the caller, and no shell runs it as it stands (FR-014).
DC_OPTIONS='{
 "plan-approval": [
  {"label": "Approve", "description": "The plan is built as written", "command": ["ledger.sh unblock {id} --reviewed-by-human --by <name> --decision-kind 1"]},
  {"label": "Request changes", "description": "The plan goes back to the planner with your notes; <file> holds them", "command": ["ledger.sh revise {id} --reviewed-by-human --by <name> --notes-file <file> --decision-kind 1"]},
  {"label": "Later", "description": "Nothing changes", "command": []}],
 "questions": [
  {"label": "Answer", "description": "Your answers go to the session that asked; <file> holds them", "command": ["ledger.sh answer {id} --reviewed-by-human --by <name> --file <file> --decision-kind {kind}"]},
  {"label": "Later", "description": "Nothing changes", "command": []}],
 "intake": [
  {"label": "It is safe", "description": "You read the item text: it is recorded as read, and the item enters the pipeline", "command": ["ledger.sh record {id} --body-from-board", "ledger.sh unblock {id} --reviewed-by-human --by <name> --decision-kind 1"]},
  {"label": "Leave it", "description": "The item stays blocked", "command": []}],
 "merge-person": [
  {"label": "I merged it", "description": "Merge it on GitHub with a merge commit; the deploy stage then records it", "command": []},
  {"label": "Later", "description": "Nothing changes", "command": []}],
 "merge-lane": [
  {"label": "Merge", "description": "Irreversible: the deploy lane merges the pinned head {head}", "command": ["ledger.sh approve {aid} --sha {sha} --to {to} --title {title} --reviewed-by-human --by <name> --decision-kind 3 --irreversible-confirmed"]},
  {"label": "Later", "description": "Nothing changes; the draft stays pending", "command": []}],
 "merge-undrafted": [
  {"label": "Merge", "description": "The orchestrator drafts the merge first, so the head you see is the head that is pinned", "command": []},
  {"label": "Later", "description": "Nothing changes", "command": []}],
 "retry": [
  {"label": "Retry", "description": "The stage runs again (a budget block: split the item or raise the cap first)", "command": ["ledger.sh unblock {id}"]},
  {"label": "Later", "description": "Nothing changes", "command": []}],
 "verdict-cap": [
  {"label": "Another round", "description": "Back to the build stage with the open findings", "command": ["ledger.sh rework {id} --past-cap --by <name>"]},
  {"label": "Re-verify", "description": "The verifier runs again on the same head", "command": ["ledger.sh unblock {id}"]},
  {"label": "Later", "description": "Nothing changes", "command": []}],
 "conflict": [
  {"label": "Merge forward", "description": "When the PR now reads conflict or behind; <verdict> is which", "command": ["ledger.sh forward {id} --verdict <verdict> --past-cap --by <name>"]},
  {"label": "Retry", "description": "When the PR now reads anything else", "command": ["ledger.sh unblock {id}"]},
  {"label": "Later", "description": "Nothing changes", "command": []}],
 "action-pending": [
  {"label": "Approve", "description": "The lane {to} carries out exactly this scope{irreversible}", "command": ["ledger.sh approve {aid} --sha {sha} --to {to} --title {title} --reviewed-by-human --by <name> --decision-kind {kind}"]},
  {"label": "Request changes", "description": "The orchestrator writes a new scope from your words, <file>, and asks again", "command": ["ledger.sh request {id} --to {to} --scope-file <file> --supersedes {aid}"]},
  {"label": "Later", "description": "Nothing changes", "command": []}],
 "action-stopped": [
  {"label": "Ask again", "description": "The orchestrator writes a new scope, <file>, and asks again", "command": ["ledger.sh request {id} --to {to} --scope-file <file> --supersedes {aid}"]},
  {"label": "Drop it", "description": "Nothing more is done", "command": []},
  {"label": "Later", "description": "Nothing changes", "command": []}]}'

# --- reading (FR-012) ---------------------------------------------------------------------------------------------------
# What a record must hold for its row to be built: `entry_fault` and `action_fault` answer null, or why not, in fixed words.
# A record that is one JSON object with a wrong value inside (a `scope` that is a string) neither hides nor refuses the
# others (rework 1 of HEF-73, F1: one such action dropped other decisions at exit 0): it is no row, and `problems` names it.
# An entry that waits on nothing is judged by its id only. The kinds are DC_PICK_JQ's, the statuses ledger-actions.sh's.
DC_FAULT_JQ='def texts: all(type | IN("string", "null"));
  def list_of(f): . == null or (type == "array" and all(f));
  def entry_fault: if (.id | type != "string" or (test("^[A-Za-z][A-Za-z0-9_-]*\\z") | not)) then "its id is not a name like HEF-12"
    elif .blocked_on == null then null
    elif (.blocked_on | type) != "object" then "its blocked_on is not an object"
    elif (.blocked_on.kind | IN("human:clarify", "human:plan-review", "human:plan-approval", "human:merge", "human:intake", "ci", "conflict", "budget", "stall", "verdict") | not)
      then "it waits on a block kind this version does not know — update hefesto"
    elif ([.blocked_on.since, .blocked_on.question_path, .blocked_on.cause, .worktree, .spec_dir] | texts | not) then "a field of its block, its worktree or its spec_dir is not text"
    elif ([.runs, .verdicts] | all(list_of(type == "object")) | not) then "its runs or verdicts are not a list of objects"
    else null end;
  def scope_fault: if type != "object" then "its scope is not an object"
    elif (.title | type) != "string" or ([.kind] | texts | not) then "the title or kind of its scope is not text"
    elif ([.steps, .stop_checks, .not_covered] | all(list_of(type == "string")) | not) then "the steps, stop_checks or not_covered of its scope are not a list of texts"
    elif (.commands | list_of(type == "string" or (type == "object" and (.cmd | type) == "string")) | not) then "the commands of its scope are not a list of commands"
    elif (.heads | . == null or (type == "object" and all(.[]; type == "string")) | not) then "the heads of its scope are not texts by name"
    else null end;
  def action_fault: if (.aid | type != "string" or (test("^[A-Za-z][A-Za-z0-9_-]*-A[0-9]+\\z") | not)) then "its aid is not a name like HEF-12-A1"
    elif (.status | IN("pending", "approved", "taken", "done", "stopped", "superseded", "withdrawn") | not) then "its status is none this version knows — update hefesto"
    elif (.status | IN("pending", "stopped", "approved", "taken") | not) then null
    elif (.entry | type) != "string" or (.to | type) != "string" or ([.at, .sha256] | texts | not) then "its entry, lane, time or hash is not text"
    elif (.outcome | . == null or (type == "object" and ([.reason, .at] | texts)) | not) then "its outcome is not an object with texts"
    else .scope | scope_fault end;
  # what `lanes --json` reads of an entry: an odd block is no reason to hide who holds it (HEF-91)
  def claim_fault: if (.id | type != "string" or (test("^[A-Za-z][A-Za-z0-9_-]*\\z") | not)) then "its id is not a name like HEF-12"
    elif .owner == null then null
    elif (.owner | type) != "object" then "its owner is not an object"
    elif (.owner.session_name | type) != "string" or (.owner.role | IN("plan", "implement", "verify", "deploy") | not) then "its owner names no session, or no stage this version knows"
    elif (.owner.pid | type | IN("number", "null") | not) or (.owner.started | . != null and (try (fromdate | false) catch true)) then "the pid or start time of its owner is not one"
    else null end;
  def sorted_out($what): map(. + {fault: (.rec | if $what == "entry" then entry_fault elif $what == "claim" then claim_fault else action_fault end)})
    | {sound: map(select(.fault == null) | .rec), faults: map(select(.fault != null)
        | {id: (.file | split("/") | last | rtrimstr(".json") | gsub("[^A-Za-z0-9_-]"; "?") | .[0:64]), source: (if $what == "claim" then "entry" else $what end), why: .fault})};'
# What a row reads of a sound record (HEF-94): of an entry that waits on nothing its id, its pr and that it waits on nothing; of
# the actions those that ask or that a person approved. The rest leaves here, after the judgement, so that no later process
# parses it: on a board of 800 items that is 6 MB each time. A claim stays whole: `lanes --json` reads its owner
DC_KEPT_JQ='def kept($what): if $what == "entry" then (if .blocked_on == null then {id, pr, blocked_on} else . end)
    elif $what == "action" then select(.status | IN("pending", "stopped", "approved", "taken")) else . end;'
dc_load() { # $1 entry|action|claim (an entry, judged by its owner only), then the files → {sound: [what a row reads], faults: [{id, source, why}]}; a file that is not one object refuses, naming it
  local what="$1" f out; shift
  [ $# -gt 0 ] || { echo '{"sound": [], "faults": []}'; return 0; }
  # the count: an empty file is valid input to jq and would only make the list one short
  if out=$(jq -nc --argjson n $# --arg what "$what" "$DC_FAULT_JQ$DC_KEPT_JQ"' [inputs | {file: input_filename, rec: .}]
      | if length == $n and (map(.file) | unique | length) == $n and all(.rec | type == "object") then sorted_out($what) | .sound |= map(kept($what))
        else error("not one object per file") end' "$@" 2>/dev/null) && [ -n "$out" ]; then
    printf '%s\n' "$out"; return
  fi
  for f in "$@"; do
    jq -se 'length == 1 and (.[0] | type) == "object"' "$f" >/dev/null 2>&1 \
      || die "ledger ${SUB:-decisions}: the ${what/claim/entry} file ${f##*/} is not valid JSON — repair or remove it"
  done
  die "ledger ${SUB:-decisions}: the ledger changed during the read — run it again"
}
dc_open_read() { # $1 a name in the current folder, $2 the most bytes → its text, or 1. The name is opened once, on descriptor 9;
  # the size, the type and the text are that open file's. Neither stat of the name follows a link, so a link at the moment of
  # the open gives another inode than the name has, also when the plain file is back right after (HEF-93). GNU stat, then BSD
  local o n id size type
  { o=$(export LC_ALL=C; stat -c '%d:%i %s %F' - <&9 2>/dev/null || stat -f '%d:%i %z %HT' <&9 2>/dev/null) \
      && n=$(stat -c %d:%i "./$1" 2>/dev/null || stat -f %d:%i "./$1" 2>/dev/null) || return 1
    read -r id size type <<<"$o"
    [ -n "$n" ] && [ "$id" = "$n" ] && [ "$size" -le "$2" ] || return 1
    case "$type" in [Rr]egular*) head -c "$2" <&9 ;; *) return 1 ;; esac
  } 2>/dev/null 9< "./$1"
}
dc_file_read() { # $1 a file, $2 dc_base's answer → its text, or 1 when it may not be read. A link, a big file, or a path that
  # resolves elsewhere is refused: a sandboxed session could have planted it (plan Sketch 8). $2 is already resolved and is
  # compared as it is: resolved again here, a folder swapped for a link since would pass on both sides (HEF-93)
  # The folder is entered first, then judged and read from inside: a parent swapped for a link between the check and the
  # read changes nothing. `env pwd`, not the builtin: that one answers from the path given to cd, not from where cd landed.
  local f="./${1##*/}" d r p roots=()
  case "$1" in */*) d="${1%/*}/" ;; *) d=./ ;; esac
  [ -z "$2" ] || roots+=("$2"); ! r=$(au_realpath "$DIR") || roots+=("$r")
  # -f and -L only keep a pipe or a link at rest from being opened; dc_open_read decides, and refuses a link too
  (cd -P -- "$d" 2>/dev/null && [ -f "$f" ] && [ ! -L "$f" ] && p=$(env pwd -P) || exit 1
    for r in ${roots[@]+"${roots[@]}"}; do
      case "$p/" in "$r"/*) dc_open_read "${1##*/}" 32768; exit ;; esac
    done
    exit 1)
}
dc_there() { [ -e "$1" ] || [ -L "$1" ]; }   # a dangling link is there too, and is refused
dc_git_pointer() { # $1 a resolved folder → the resolved path its own .git file names, or 1 (a link and a .git folder are none)
  local g
  g=$(cd -P -- "$1" 2>/dev/null && [ -f .git ] && [ ! -L .git ] && dc_open_read .git 4096) || return 1
  g="${g#gitdir: }"; case "$g" in /*) ;; *) g="$1/$g" ;; esac
  au_realpath "$g"
}
dc_is_worktree() { # $1 the repository's top, $2 a resolved folder → 0 when git lists it there and its own .git points back.
  # Both are needed: the list is writable by a worker for its own entry, and a .git file is copied into any folder (HEF-93).
  # git runs in the repository's top only, never in $2: its config would be the worker's
  # grep reads a line break in $2 as a second pattern, and a listed path before it would match; no real worktree has one
  local l c g
  case "$2" in *$'\n'*) return 1 ;; esac
  l=$(git -C "$1" worktree list --porcelain 2>/dev/null) && grep -qxF -- "worktree $2" <<<"$l" || return 1
  c=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) && c=$(au_realpath "$c") || return 1
  g=$(dc_git_pointer "$2") && [ "${g%/*}" = "$c/worktrees" ]
}
dc_base() { # $1 entry → the folder its files must lie in, resolved once, here: its worktree, or its repository's top when it
  # has none; nothing when the recorded worktree is not one of that repository. A worker records any path
  # (`record --worktree`), so it would choose its own boundary
  local w top
  top=$(entry_repo_top "$1" 2>/dev/null) && top=$(au_realpath "$top") || top=""
  w=$(jq -r '.worktree // empty' <<<"$1"); [ -n "$w" ] || { printf '%s' "$top"; return 0; }
  [ -n "$top" ] && w=$(au_realpath "$w") && [ -n "$w" ] || return 0
  [ "$w" != "$(au_realpath "$top")" ] || { printf '%s' "$w"; return 0; }
  ! dc_is_worktree "$top" "$w" || printf '%s' "$w"
}
# Not au_strip_comments: that one keeps a comment that opens after text and closes on a later line, so the classifier
# misses no question; here it would show hidden text (review of HEF-73). A comment runs from <!-- to the first -->.
# Control characters go first (a tab reads as a space), or one inside a flag or a comment mark would split it.
# shellcheck disable=SC2016  # a jq program
DC_PLAIN_JQ='def no_controls: explode | map(if . == 9 then 32 else . end | select(. == 10 or (. >= 32 and (. < 127 or . > 159)))) | implode;
  def no_comments: split("<!--") as $p | reduce $p[1:][] as $q ({out: ($p[0] // ""), open: false};
      ($q | split("-->")) as $c | if ($c | length) > 1 then {out: (.out + ($c[1:] | join("-->"))), open: false} else .open = true end)
    | .out + (if .open then "\n[a comment that never ends hides the rest]\n" else "" end);'
dc_plain() { # stdin a text → the same without control characters and HTML comments
  jq -Rsj "$DC_PLAIN_JQ"' no_controls | no_comments'
}
# an entry's PR as a link a reader may show, or null. A worker can record any string as the URL, so only an https URL of
# plain characters passes. board-json.sh holds the same line (the suite compares them)
PR_LINK_JQ='def pr_link: ((.pr | objects | .url | strings) // "") | if test("^https://[A-Za-z0-9.-]+(:[0-9]+)?/[A-Za-z0-9._~/%?#=&+-]*\\z") then {number: ([capture("/(pull|merge_requests)/(?<n>[0-9]+)").n | tonumber][0]), url: .} else null end;'
dc_shown() { # $1 a file, $2 base → its text without comments, or the fixed note
  local t; if t=$(dc_file_read "$1" "$2"); then dc_plain <<<"$t"; else printf '%s\n' "$DC_NOT_SHOWN"; fi
}

# --- evidence by source ---------------------------------------------------------------------------------------------------
dc_question_lines() { # stdin spec.md's text → its question lines, as au_question_tags finds them: the row's kind comes from those.
  # The note of an open comment stays: what it hides may be the question, and "no reason is recorded" would be false
  grep -iE -e '^\[a comment that never ends hides the rest\]$' -e 'needs clarification' -e '^[[:space:]]*(([-*>#|]+|[0-9]+[.)])[[:space:]]*)*q[0-9]+[*]*[:.)]' -e '[{][[:space:]]*kind[[:space:]]*:' -e "^$DC_NOT_SHOWN\$"
}
dc_fields() { # $1 entry → DC_K, DC_W, DC_QP, DC_TOP and DC_SD, which the functions below read: its block's kind, its worktree and
  # its question file as recorded, its repository's top and its spec folder. Names only, from a record that does not change
  # during the row; every file behind one is still judged when it is opened. Each was looked up again wherever it was used (HEF-94)
  { IFS= read -r -d '' DC_K && IFS= read -r -d '' DC_W && IFS= read -r -d '' DC_QP; } < <(jq -j "$DC_CUT_JQ"'
    (.blocked_on.kind, (.worktree // ""), (.blocked_on.question_path // "")) | cut + "\u0000"' <<<"$1") || return 1
  DC_TOP=$(entry_repo_top "$1" 2>/dev/null) || DC_TOP=""
  DC_SD=$(spec_dir_abs "$1" "$DC_TOP" 2>/dev/null) || DC_SD=""
}
dc_question_text() { # $1 base, after dc_fields → the open questions: spec.md's markers (a planner's block), then the question file
  local t
  case "$DC_K" in human:clarify|human:plan-review)
    if [ -n "$DC_SD" ] && dc_there "$DC_SD/spec.md"; then t=$(dc_shown "$DC_SD/spec.md" "$1"); dc_question_lines <<<"$t"; fi ;;
  esac
  [ -z "$DC_QP" ] || dc_shown "$DC_QP" "$1"
}
dc_overview_text() { # $1 base, after dc_fields → the spec's Overview section
  local t
  [ -n "$DC_SD" ] && dc_there "$DC_SD/spec.md" || { echo "the entry records no spec to read"; return 0; }
  t=$(dc_file_read "$DC_SD/spec.md" "$1") || { printf '%s\n' "$DC_NOT_SHOWN"; return 0; }
  t=$(dc_plain <<<"$t" | awk '/^\[a comment that never ends hides the rest\]$/ { if (f || !seen) print; next }
    /^## /{ f = ($0 ~ /^## Overview/); if (f) seen = 1; next } f')
  printf '%s\n' "${t:-the spec has no Overview section}"
}
# The evidence the ledger itself holds, as lines: DC_PICK_JQ prints them. merge_lines: the PR, the latest verdict of each
# gate, the checks no run of the head ran (JQ_CHECKS_NOTE) and whether the review ran on the builder's tier (JQ_SAME_TIER), both in ledger-lifecycle.sh. run_lines: what the last run left, and the latest FAIL. action_lines: an action's scope — its commands are what the
# person is asked to allow, so they are evidence. A comment is stripped as anywhere else, so a command that holds one is named
# instead of shown shorter than it is
DC_LINES_JQ='def merge_lines: "PR \(pr_link.url // "not recorded as an https link")", ((.verdicts // []) | group_by(.gate) | .[] | last | "\(.gate): \(.verdict)"), (checks_note | select(. != null)), (same_tier_review | select(. != null));
  def run_lines: ((.runs // [])[-1] | if . == null then "no run is recorded" else "last run: \(.role // "unknown"), exit \(.exit // "unknown")", (.summary // empty), (.note // empty) end),
    ([(.verdicts // [])[] | select(.verdict == "FAIL")][-1] | if . == null then empty else "latest FAIL: \(.gate) — \(.evidence // "no evidence recorded")" end);
  def shown: no_controls | if contains("<!--") then "(a line that holds an HTML comment: read it in the orchestrator session)" else . end;
  def action_lines: .scope as $s | "for the lane \(.to): \($s.title | shown)", ($s.steps // [] | to_entries[] | "\(.key + 1). \(.value | shown)"),
    ($s.commands // [] | .[] | "command: \((if type == "string" then . else .cmd end) | shown)"), ($s.heads // {} | to_entries[] | "head: \(.key) \(.value)"),
    ($s.stop_checks // [] | .[] | "stop if: \(shown)"), ($s.not_covered // [] | .[] | "not covered: \(shown)"),
    (if .status == "stopped" then "stopped at step \(.outcome.step // "unknown"): \(.outcome.reason // "no reason recorded" | shown)" else empty end);'

# --- the kind of a decision, and what the ledger delegates (FR-010, FR-011) --------------------------------------------------
DC_GRANT=0; DC_TMP=""; DC_CAP_FILE=""; DC_MERGE_BY=""
DC_K=""; DC_W=""; DC_QP=""; DC_TOP=""; DC_SD=""   # dc_fields' answers, set here so that none is the environment's
DC_CUT_JQ='def cut: explode | map(select(. != 0)) | implode | sub("\n+\\z"; "");'   # a text as `$(…)` keeps it: no NUL, no line end at its end
dc_line_kind() { # $1 a classifier's line → 1-4 or an added kind's name; 4 for anything else
  local n='^kind ([1-4])[: ]' a='^kind ([a-z][a-z0-9_-]{0,31}) '
  if [[ "$1" =~ $n ]] || [[ "$1" =~ $a ]]; then echo "${BASH_REMATCH[1]}"; else echo 4; fi
}
dc_top_tag() { # stdin au_question_tags' lines → the highest kind among them (an untagged question counts as 4), or nothing
  awk '{ t = ($2 == "unclassified") ? 4 : $2 } t ~ /^[1-4]$/ { if (t + 0 > n) n = t + 0; next } t != "none" && added == "" { added = t }
    END { if (n) print n; else if (added != "") print added }'
}
dc_write_new() { # $1 a resolved folder, $2 a name; stdin → a new file there, or 1. The folder may stand where a sandboxed session
  # can write too, so it is entered, judged from inside, and noclobber never opens what stands at the name, a link included
  (cd -P -- "$1" 2>/dev/null && [ "$(env pwd -P)" = "$1" ] && set -C && cat > "./$2") 2>/dev/null
}
dc_copy_file() { # $1 a file, $2 base, $3 the folder and $4 the name of the copy; an absent file stays absent
  [ -n "$1" ] && dc_there "$1" || return 0
  # through a pipe, never a variable: that one drops NULs and end lines, and the plan-review cap compares the log's hash
  dc_file_read "$1" "$2" | dc_write_new "$3" "$4"; [ "${PIPESTATUS[*]}" = "0 0" ]
}
dc_in_spec() { # $1 a question file, $2 the spec folder, both as recorded, $3 entry (its names in DC_W and DC_TOP), $4 base → the folder it must really be read
  # from; 1 when its name is outside the spec folder. Names only: a path resolved here could be a link for just that moment, and
  # an outside question would be taken for a planner's own and left out of the person's rows (HEF-93, verify round 3)
  # No base is a worktree dc_base refused: joined to the names it would be a path of the whole disk (verify round 4)
  local r s="${2%/}"; [ -n "$s" ] && [ -n "$4" ] || return 1
  case "$1" in "${2%/}"/*) ;; *) return 1 ;; esac
  r="${DC_W:-$DC_TOP}"; [ -n "$r" ] || return 1
  case "$s" in "${r%/}"/*) printf '%s%s' "$4" "${s#"${r%/}"}" ;; *) return 1 ;; esac
}
dc_checked_copy() { # $1 entry, $2 base, $3 an empty folder → the entry pointing at copies of its files; 1 when one may not be read
  local sd="$DC_SD" qp="$DC_QP" b q="$3"
  mkdir "$3/spec" || return 1
  # inside or outside the spec folder is part of what the classifier judges (au_answer_sources), so the copy keeps it
  dc_copy_file "${sd:+$sd/spec.md}" "$2" "$3/spec" spec.md && dc_copy_file "${sd:+$sd/plan-review.md}" "$2" "$3/spec" plan-review.md || return 1
  if b=$(dc_in_spec "$qp" "$sd" "$1" "$2"); then
    q="$3/spec"   # read from that very folder or not at all; the ledger folder, an outside place, does not count (DIR)
    (DIR="$3/none"; dc_copy_file "$qp" "$b" "$q" question.md) || return 1
  else dc_copy_file "$qp" "$2" "$q" question.md || return 1; fi
  jq -c --arg s "${sd:+$3/spec}" --arg q "${qp:+$q/question.md}" '(if $s != "" then .spec_dir = $s else . end) | (if $q != "" then .blocked_on.question_path = $q else . end)' <<<"$1"
}
dc_question_kind() { # $1 entry, $2 base → "delegated", or the row's kind. The classifiers open files by name, so they get a private
  # copy of the checked text: a worktree's file swapped for a link after its check would change the kind (HEF-93)
  local k d e q l rc t
  d=$(mktemp -d "$DC_TMP/q.XXXXXX") || die "ledger decisions: cannot create a temp folder"
  e=$(dc_checked_copy "$1" "$2" "$d") || { echo 4; return 0; }
  k="$DC_K"; q=$(jq -r '.blocked_on.question_path // empty' <<<"$e")
  if [ "$k" = human:clarify ]; then l=$(au_classify_answer "$e" 2>/dev/null); rc=$?
  else l=$(au_classify_plan_cap "$e" --file "$DC_CAP_FILE" 2>/dev/null); rc=$?; fi
  if [ "$DC_GRANT" = 1 ] && [ "$rc" = 0 ] && [[ "$l" =~ ^delegable:[a-z-]+$ ]]; then echo delegated; return 0; fi
  # the tags rank a clarify row only: a plan-review row has the kind of the line the cap's classifier printed (the table of
  # commands/hef.orchestrate.md), so a {kind: 2} question never hides that the round asked for a decision, kind 1
  t=""; [ "$k" != human:clarify ] || t=$(au_question_tags "$d/spec/spec.md" "$q" "$(au_kinds_added)" | dc_top_tag)
  if [ -n "$t" ]; then echo "$t"; else dc_line_kind "$l"; fi
}
dc_action_kind() { # $1 a pending action that is no merge and no train (DC_PICK_JQ answers those) → "delegated", or the row's kind
  local l rc
  l=$(au_classify_approve "$1" 2>/dev/null); rc=$?
  if [ "$DC_GRANT" = 1 ] && [ "$rc" = 0 ] && [[ "$l" =~ ^delegable:[a-z-]+$ ]]; then echo delegated; else dc_line_kind "$l"; fi
}

# --- the drafted merge of an entry -------------------------------------------------------------------------------------------
# A pending merge action is the entry's own decision (FR-010) only when it merges the PR the entry records: its number and
# its `<owner>/<repo>#<n>` head, each checked when given, at least one given. Joined by the entry's id alone, a stale draft
# offered the approval of another PR's head under this one's evidence (rework 1 of HEF-73, F2). Any other pending merge
# action, a second draft for the same PR too, keeps a row of its own.
DC_DRAFT_JQ="$PR_LINK_JQ"'
  def pr_key: pr_link | if . == null or .number == null then null
    else {n: .number, ref: ([.url | capture("^https://[^/]+/(?<s>.+?)/(-/)?(pull|merge_requests)/(?<n>[0-9]+)") | "\(.s)#\(.n)" | ascii_downcase][0])} end;
  def merges($k): $k != null and ((.scope.heads // {}) as $h | (.scope.pr != null or $h != {}) and (.scope.pr == null or .scope.pr == $k.n)
    and ($h == {} or any($h | keys[]; ascii_downcase == $k.ref)));
  def draft_in($actions): . as $e | pr_key as $k | if .blocked_on.kind != "human:merge" then null
    else [$actions[] | select(.entry == $e.id and .status == "pending" and .scope.kind == "merge") | select(merges($k))] | sort_by(.at) | last end;
  # the person approved this merge and the deploy lane has not finished it: nothing is pending
  def merge_decided($actions): . as $e | pr_key as $k | .blocked_on.kind == "human:merge"
    and any($actions[]; .entry == $e.id and (.status | IN("approved", "taken")) and .scope.kind == "merge" and merges($k));'

# --- rows -------------------------------------------------------------------------------------------------------------------
# One jq picks every row of the ledger, whole but for what only the shell can tell (HEF-94: a row started ten programs of
# its own, and thirty for an action). `how` says what is missing: nothing (known), the kind the approve classifier gives (classify), or the text of a
# file (overview, text), with its kind from a classifier too (question). `rec` is what the shell needs for that, else null.
# pretty: a value that is no text as `jq -r` prints it. printed: lines as they were read back through dc_plain.
DC_PICK_JQ='def pretty($i): if type == "object" and length > 0 then "{\n" + (to_entries | map($i + "  " + (.key | tojson) + ": " + (.value | pretty($i + "  "))) | join(",\n")) + "\n" + $i + "}"
    elif type == "array" and length > 0 then "[\n" + (map($i + "  " + pretty($i + "  ")) | join(",\n")) + "\n" + $i + "]" else tojson end;
  def printed(f): [f | if type == "string" then . else pretty("") end | . + "\n"] | add // "" | no_controls | no_comments;
  def has_question: (.blocked_on.question_path // "" | cut) != "";
  def row_of($e; $a; $src; $set): {source: $src, set: $set, entry: ($e.id // $a.entry), block: (if $src == "block" then $e.blocked_on.kind else null end), action: $a.aid,
    since: (if $src == "block" then $e.blocked_on.since elif $a.status == "stopped" then ($a.outcome.at // $a.at) else $a.at end),
    pr: ($e | pr_link),
    question_path: $e.blocked_on.question_path,
    fill: {aid: $a.aid, to: $a.to, sha: ($a.sha256 // "" | .[0:12]), title: $a.scope.title, head: ([$a.scope.heads // {} | .[]][0] // "of the PR"),
      irreversible: ($a.scope.irreversible == true)}};
  def filed($how; $set; $kind): {how: $how, kind: $kind, rec: ., row: row_of(.; null; "block"; $set)};
  # the text of a joined draft has its own steps and commands too: the option approves exactly them
  def merge_pick($all; $by): draft_in($all) as $d | (if $by != "lane" then "merge-person" elif $d == null then "merge-undrafted" else "merge-lane" end) as $set
    | {how: "known", kind: "3", text: (printed(merge_lines) + (if $d == null then "" else $d | printed(action_lines) end)), row: row_of(.; $d; "block"; $set)};
  def block_pick($all; $by): .blocked_on.kind as $k
    | if $k == "human:plan-approval" then filed("overview"; "plan-approval"; "1")
      elif $k | IN("human:clarify", "human:plan-review") then filed("question"; "questions"; null)
      elif $k == "human:intake" then filed("text"; "intake"; "1")
      elif $k == "human:merge" then merge_pick($all; $by)
      elif $k == "conflict" then filed("text"; "conflict"; "2")
      elif $k == "verdict" and has_question then filed("text"; "verdict-cap"; "2")
      elif $k | IN("verdict", "ci", "budget", "stall") then {how: "known", kind: "2", text: printed(run_lines), row: row_of(.; null; "block"; "retry")}
      else error("entry \(.id) waits on a block kind this version does not know — update hefesto") end;
  # a stopped action is kind 4 whatever it is; a merge or a train is kind 3, never delegated, grant or not
  def action_pick($entries): . as $a | (.entry | cut) as $id | ([$entries[] | select(.id == $id)][0] // {}) as $e
    | (if .status == "stopped" then "action-stopped" elif .scope.kind == "merge" then "merge-lane" else "action-pending" end) as $set
    | {text: printed(action_lines), row: row_of($e; $a; "action"; $set)}
      + (if .status == "stopped" then {how: "known", kind: "4"} elif .scope.kind // "" | cut | IN("merge", "train") then {how: "known", kind: "3"}
         else {how: "classify", rec: {scope: (.scope | {commands, kind, irreversible})}} end);'
dc_pick() { # $1 entries, $2 actions → one list: every decision that waits, the entries' first; an infrastructure stall is a fix to run, not a decision
  jq -nc --slurpfile e <(printf '%s' "$1") --slurpfile a <(printf '%s' "$2") --arg by "$DC_MERGE_BY" "$DC_CUT_JQ$DC_PLAIN_JQ$DC_DRAFT_JQ$JQ_SAME_TIER$JQ_CHECKS_NOTE$DC_LINES_JQ$DC_PICK_JQ"'
    $e[0] as $entries | $a[0] as $all | ($all | map(select(.status | IN("approved", "taken")))) as $open | [$entries[] | select(.blocked_on != null)] as $blocked
    | [$blocked[] | draft_in($all) | select(. != null) | .aid] as $joined
    | [($blocked[] | select(merge_decided($open) | not)
          | select((.blocked_on.kind == "stall" and (.blocked_on.cause // "") != "") | not) | block_pick($all; $by)),
       ($all[] | select(.status == "stopped" or (.status == "pending" and (.aid as $x | $joined | index([$x]) == null))) | action_pick($entries))]'
}
dc_file_row() { # $1 overview|question|text, $2 entry → what the shell adds to that pick: {text}, {kind, text}, or {"kind": "delegated"}
  local base k=""
  dc_fields "$2" || exit 1; base=$(dc_base "$2")
  if [ "$1" = question ]; then
    k=$(dc_question_kind "$2" "$base") || exit 1
    [ "$k" != delegated ] || { echo '{"kind": "delegated"}'; return 0; }
  fi
  { if [ "$1" = overview ]; then dc_overview_text "$base"; else dc_question_text "$base"; fi; } \
    | jq -Rsc --arg k "$k" '{text: .} + (if $k != "" then {kind: $k} else {} end)'
}
dc_answer() { # $1 how, $2 rec → what the shell adds to one pick, as one line of JSON; an added kind's name is [a-z0-9_-] only
  local k; [ "$1" = classify ] || { dc_file_row "$1" "$2"; return; }
  k=$(dc_action_kind "$2") && [ -n "$k" ] && printf '{"kind": "%s"}\n' "$k"
}
dc_rows() { # $1 entries, $2 actions → the raw rows, one per line; dies on anything it cannot answer
  local picks heads how rec r out=""
  picks=$(dc_pick "$1" "$2") && [ -n "$picks" ] || exit 1
  # into a variable first: a jq that fails inside `done < <(…)` ends the loop early, and its rows are gone at exit 0
  heads=$(jq -r '.[] | "\(.how) \(.rec // null | tojson)"' <<<"$picks") || exit 1
  while IFS=' ' read -r how rec; do
    [ -n "$how" ] || continue
    r='{}'; [ "$how" = known ] || r=$(dc_answer "$how" "$rec") && [ -n "$r" ] || exit 1
    out+="$r"$'\n'
  done <<<"$heads"
  # one answer per pick, in order: a missing one refuses the read
  jq -sc --slurpfile p <(printf '%s' "$picks") '. as $a | $p[0] as $p | if ($a | length) != ($p | length) then error("a row has no answer") else range($p | length) as $i
    | $p[$i] as $x | $a[$i] as $y | if $y.kind == "delegated" then {delegated: true} else $x.row + {kind: ($y.kind // $x.kind), evidence: ($y.text // $x.text
      | explode | until(length == 0 or .[-1] != 10; .[:-1]) | implode | if . == "" then "no reason is recorded" else . end)} end end' <<<"$out"
}

# --- assembly, and the browser's filter -----------------------------------------------------------------------------------------
# one spelling per value: quoted for a shell when it holds anything but plain characters (a title is a model's text)
DC_ASSEMBLE='def arg: tostring | if test("^[A-Za-z0-9_./+@-]+\\z") then . else @sh end;
  def put($k; $v): split("{" + $k + "}") | join($v);
  def line_for($r): put("id"; $r.entry | arg) | put("aid"; $r.fill.aid // "" | arg) | put("to"; $r.fill.to // "" | arg) | put("sha"; $r.fill.sha | arg)
    | put("kind"; $r.kind | arg) | put("title"; $r.fill.title // "" | arg) | ($ledger | arg) + .[("ledger.sh" | length):];
  def irreversible_note($r): if $r.fill.irreversible | not then "" else "; it is irreversible: the person confirms each irreversible step"
    + (if $cmds then ", and only then --irreversible-confirmed is added" else "" end) end;
  def option_for($r; $first): {label, description: (.description | put("head"; $r.fill.head) | put("to"; $r.fill.to // "") | put("irreversible"; irreversible_note($r))), recommended: $first}
    + (if $cmds then {command: [.command[] | line_for($r)]} else {} end);
  def row: . as $r | {id: (if .source == "action" then .action else "\(.entry):\(.block)" end), entry, source, block, action,
      kind: {id: (.kind | tonumber? // .), name: ($names[.kind] // .kind)}, since, waits_on: {name: $who}, answer_in: {session: $session, how: "form"},
      evidence, evidence_truncated: false, pr, options: [$options[.set] | to_entries[] | .key as $n | .value | option_for($r; $n == 0)]}
    + (if $cmds then {question_path} else {} end);
  {schema_version: 1, as_of: (now | todate), decisions: (map(select(.delegated | not)) | sort_by([.since, .entry]) | map(row)), delegated: (map(select(.delegated)) | length), problems: $faults[0]}'
# FR-013, owner amendment A1: one list of the forms hefesto writes (they hold as written and inside simple quotes) and one
# of its folders, any letter case. A line that holds one is dropped whole. What only a shell decodes is out of scope.
DC_WORDS='["--reviewed-by-human", "--past-cap", "ledger.sh"]'
DC_SAFE='def hidden: ascii_downcase as $s | any(($words + $roots)[]; . as $w | $s | contains($w));'
dc_roots() { # → hefesto's state folders as a JSON list, lower-cased, each as spelled and as resolved
  local r p
  for r in "$DIR" "$(store_dir)" "$(hef_cache)" "${XDG_CACHE_HOME:-$HOME/.cache}/hefesto" .cache/hefesto; do
    printf '%s\n' "$r"; case "$r" in /*) if p=$(au_realpath "$r"); then printf '%s\n' "$p"; fi ;; esac
  done | jq -Rsc 'split("\n") | map(select(. != "") | ascii_downcase) | unique'
}
dc_browser_safe() { # stdin the object → the same with every matching line replaced; dies when one is left (a defect here)
  local o roots; roots=$(dc_roots) && [ -n "$roots" ] || return 1
  o=$(jq -c --argjson roots "$roots" --argjson words "$DC_WORDS" --arg note "$DC_HIDDEN" "$DC_SAFE"'
    walk(if type == "string" then split("\n") | map(if hidden then $note else . end) | join("\n") else . end)') || return 1
  jq -e --argjson roots "$roots" --argjson words "$DC_WORDS" "$DC_SAFE"' [.. | strings | select(hidden)] == []' <<<"$o" >/dev/null \
    || die "ledger decisions: a signature form or a state path was left in the output — nothing printed"
  printf '%s\n' "$o"
}
dc_cut() { # stdin the object → its evidence at most DC_EVIDENCE_MAX characters. Last of all: cut before the filter, a line
  # that lost the end of a flag no longer matched, and the flag's beginning was shown (scan gate, rework 1 of HEF-73)
  jq -c --argjson max "$DC_EVIDENCE_MAX" '.decisions |= map(if (.evidence | length) > $max then .evidence |= .[0:$max] | .evidence_truncated = true else . end)'
}

dc_commands_allowed() { # FR-014: the commands are for the session that asks the person, and for the person
  local role
  am_not_worker "decisions --commands"
  role=$(am_lane_role)
  [ -z "$role" ] || [ "$role" = orchestrator ] || die "ledger decisions --commands: only the orchestrator lane asks the person (this session is a $role lane) — read decisions --json"
}
dc_decider() { # → orchestrate.decider when it is a person's name, else nothing
  local n; n=$(cfgp '.orchestrate.decider // empty | strings') || n=""
  ! au_person_name_ok "$n" || printf '%s' "$n"
}
dc_prepare() { # $1 entries → DC_GRANT, DC_MERGE_BY, DC_TMP and DC_CAP_FILE, each settled once per call
  local g
  DC_GRANT=0; ( au_grant_match decisions ) >/dev/null 2>&1 && DC_GRANT=1
  # each action is classified in a subshell, which keeps nothing: the grant's lists are read here, once, for all of them. When
  # they cannot be read, each classifier tries again and asks
  g=$(store_get autonomy) || g=""; [ -z "$g" ] || { au_grant_policy "$g" && au_lists "$AU_GPOL"; } 2>/dev/null || :
  if jq -e 'any(.[]; .blocked_on.kind == "human:merge")' <<<"$1" >/dev/null; then
    DC_MERGE_BY=$(merge_by_resolve >/dev/null; printf '%s' "$MB_EFF") && [ -n "$DC_MERGE_BY" ] || exit 1
  fi
  # a private folder, outside the ledger folder, for the copies the question classifiers judge. The plan-review cap's
  # classifier also wants an answer to judge: one of its own two. Made only when an entry waits on such a question, so a
  # read that needs no temp file never fails for want of one
  jq -e 'any(.[]; .blocked_on.kind | IN("human:clarify", "human:plan-review"))' <<<"$1" >/dev/null || return 0
  DC_TMP=$(mktemp -d "${TMPDIR:-/tmp}/hef-decisions.XXXXXX") && DC_TMP=$(au_realpath "$DC_TMP") || die "ledger decisions: cannot create a temp folder"
  trap 'rm -rf -- "${DC_TMP:?}"' EXIT
  DC_CAP_FILE="$DC_TMP/cap"; dc_write_new "$DC_TMP" cap <<<"$AU_CAP_A2" || die "ledger decisions: cannot write in its temp folder"
}
dc_assemble() { # $1 true with --commands, $2 the lane map, $3 the raw rows, $4 the faults → the object the UI reads
  jq -sc --argjson cmds "$1" --slurpfile faults <(printf '%s' "$4") --argjson names "$DC_KIND_NAMES" --argjson options "$DC_OPTIONS" --arg ledger "$HERE/ledger.sh" \
    --argjson who "$(dc_decider | jq -Rsc 'if . == "" then null else . end')" \
    --argjson session "$(jq -c 'to_entries | map(select(.value == "orchestrator") | .key) | .[0]' <<<"$2")" "$DC_ASSEMBLE" <<<"$3"
}
dc_load_all() { # every entry and action of the ledger → decisions_cmd’s own entries, actions and faults (its locals)
  local ef af e a
  shopt -s nullglob; ef=("$DIR"/*.json); af=("$DIR"/actions/*.json); shopt -u nullglob
  e=$(dc_load entry ${ef[@]+"${ef[@]}"}) || exit 1
  a=$(dc_load action ${af[@]+"${af[@]}"}) || exit 1
  entries=$(jq -c .sound <<<"$e") && actions=$(jq -c .sound <<<"$a") && faults=$(jq -sc 'map(.faults) | add' <<<"$e"$'\n'"$a") || exit 1
}
decisions_cmd() { # --json [--commands]
  local json=0 cmds=false entries actions faults rows out lm
  while [ $# -gt 0 ]; do case "$1" in --json) json=1 ;; --commands) cmds=true ;; *) usage ;; esac; shift; done
  [ "$json" = 1 ] || usage
  [ "$cmds" = false ] || dc_commands_allowed
  dc_load_all
  dc_prepare "$entries"
  lm=$(steer_lane_map) || exit 1
  rows=$(dc_rows "$entries" "$actions") || exit 1
  # every row is complete before anything is printed, so a refusal leaves stdout empty (constitution 5)
  out=$(dc_assemble "$cmds" "$lm" "$rows" "$faults") && [ -n "$out" ] || die "ledger decisions: the rows could not be assembled"
  if [ "$cmds" = false ]; then out=$(dc_browser_safe <<<"$out") && [ -n "$out" ] || exit 1; fi
  dc_cut <<<"$out"
}
