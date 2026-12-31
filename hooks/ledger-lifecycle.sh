#!/bin/bash
# ledger-lifecycle.sh — an item's lifecycle past the happy path (lanes-parity, 9.1): the terminal phases
# (drop / fold --into / supersede --with), the PR list `.prs[]` (entry_prs, reopen), `deployed`, the owner release on
# done phases and the `.events` append. SOURCED by ledger.sh behind `[ -f ] || die`; never run on its own. Uses
# ledger.sh's globals and helpers (DIR, ID, E, die, entry, write_entry).
#
# ledger.sh is over the file limit, so the logic lives here and ledger.sh keeps only dispatch and call-site lines.

# --- Done phases and the owner release (FR-009, FR-010, FR-002; plan Sketch 4) -------------------------------------
# An owner on a done phase is stale: it blocks no claim and no `next` (#139.4 — a launched owner never released on a
# merged entry held its repository's one worker slot forever). The terminal phases are listed before they exist so
# every reader filters them from the day they do.
DONE_PHASES='["merged","released","dropped","folded","superseded"]'
# A jq def for the programs that count owners: prepend it ("$JQ_LIVE_OWNER …"); `live_owner` is false on a stale owner.
# shellcheck disable=SC2034  # used by ledger.sh, which sources this part
JQ_LIVE_OWNER="def live_owner: .owner != null and ((.phase // \"\") as \$p | $DONE_PHASES | any(. == \$p) | not);"
# list --active: each owner gains a computed `.owner.stale` (shown, never written). Needs JQ_LIVE_OWNER and list's $a.
# shellcheck disable=SC2034,SC2016  # used by ledger.sh; a jq program, single-quoted on purpose
JQ_LIST_STALE='if $a == 1 then map(if .owner != null then .owner.stale = (live_owner | not) else . end) else . end'
# show and list: an entry without its runs' summaries. Every launch ends with `show`, so a lane would read a worker's own
# words, a command in them too, as the launcher's output (forge-setup SC-004; HEF-91). `runs <id> --json` is their reader
# Also without the reasons a worker gave for a check it did not run, and without the refused calls (HEF-71 NR-001). Total: a
# row without these fields, or one edited by hand, is no error
# shellcheck disable=SC2034,SC2016
JQ_NO_SUMMARY='del(.runs | arrays | .[] | objects | (.summary, .denied, (.not_run | arrays | .[] | objects | .reason)))'
# The flag of a review made on the builder's own tier (HEF-70 FR-011), one rule for show, decisions and the automatic merge:
# a sentence, or null. A tier that is not recorded is not guessed: no flag. The builder is the last build run that worked:
# not one a usage limit stopped, nor one whose session never started
# shellcheck disable=SC2034,SC2016
JQ_SAME_TIER='def same_tier_review:
    ([(.runs // [])[] | select(.role == "implement" and .limit != true and (.note | IN("launch failed", "prepare failed") | not))] | last | .tier) as $b
  | ([(.verdicts // [])[] | select(.gate == "review")] | last | .tier) as $r
  | if $r != null and $r == $b then "reviewer not independent: the review and the build both ran on the \($r) tier" else null end;'

# --- The checks a run did not run (not-run-checks, HEF-71) ----------------------------------------------------------
# The names of forge-lib.sh as a JSON list, empty in a copy that runs without that file: every read still answers then
CHECKS_SEP='","'; CHECKS_JSON='[]'; [ -z "${CHECK_NAMES:-}" ] || CHECKS_JSON="[\"${CHECK_NAMES// /$CHECKS_SEP}\"]"
# What no run of the current head ran, one rule for show, decisions, the automatic merge and, through show, the verify brief:
# a sentence, or null. The current head is that of the newest row that has one. A row ran a check when its worker reported
# (checks_reported) and did not name it, or when the launcher ran it itself (ran). Only fixed words, names of the list and hex
# digits leave it, whatever a row holds (NR-001), and every access is filtered by type, so an odd row hides nothing
# shellcheck disable=SC2034,SC2016
JQ_CHECKS_NOTE='def checks_note: '"$CHECKS_JSON"' as $names
  | [.runs | arrays | .[] | objects | select(.head | strings | test("\\A[0-9a-f]{40}([0-9a-f]{24})?\\z"))] as $h
  | if $h == [] then null else ($h[-1].head) as $c
    | [$h[] | select(.head == $c) | {rep: (.checks_reported == true), ran: [.ran | arrays | .[]], not: [.not_run | arrays | .[] | objects]}] as $r
    | any($r[]; .rep) as $told
    | [$names[] as $n | select(any($r[]; .not | any(.check == $n)))
        | select(any($r[]; (.ran | index([$n])) != null or (.rep and (.not | any(.check == $n) | not))) | not)
        | "\($n) (\(if any($r[]; .not | any(.check == $n and .source == "refused")) then "refused" else "reported" end))"] as $miss
    | if $names == [] then "the checks of head \($c[:12]) cannot be listed: hooks/forge-lib.sh is missing"
      elif $miss != [] then "not run on head \($c[:12]): \($miss | join(", "))" + (if $told then "" else "; no run reported its other checks" end)
      elif $told then null else "no run reported which checks it ran on head \($c[:12])" end end;'
# What `run --checks` may add to a row, and nothing else at any level. `why` is null, or fixed words, the names of the list and
# the name of a known field: never a word of the argument, for a refused command may have held a secret (NR-002)
# shellcheck disable=SC2016
JQ_CHECKS_ROW='def only($k): type == "object" and (keys - $k) == [];
  def is_check: type == "string" and IN($all[]);
  def check_list: type == "array" and all(.[]; is_check) and (unique | length) == length;
  def whole: type == "number" and . == floor and . >= 1;
  def not_run_row: only(["check", "source", "reason"]) and (.check | is_check) and (.source | IN("refused", "reported"))
    and ((has("reason") | not) or (.reason | type == "string" and length <= 200));
  def denied_row: only(["tool", "checks", "count"]) and (.count | whole) and (.tool | type == "string" and test("\\A[A-Za-z0-9_.:-]{1,128}\\z"))
    and ((has("checks") | not) or (.checks | check_list));
  def fits($k): if $k == "head" then type == "string" and test("\\A[0-9a-f]{40}([0-9a-f]{24})?\\z")
    elif $k == "checks_reported" then . == true
    elif $k == "not_run" then type == "array" and all(.[]; not_run_row) and (map(.check) | check_list)
    elif $k == "ran" then check_list
    elif $k == "denied" then type == "array" and length <= 20 and all(.[]; denied_row)
    else whole end;
  def names_unknown: [(.not_run | arrays | .[] | objects | .check), (.ran | arrays | .[]), (.denied | arrays | .[] | objects | .checks | arrays | .[])]
    | any(.[]; type == "string" and (is_check | not));
  def why: ["head", "checks_reported", "not_run", "ran", "denied", "denied_total"] as $fields
    | if type != "object" then "wrong shape: one JSON object is expected"
      elif names_unknown then "a check name outside the list — expected one of: \($all | join(", "))"
      elif only($fields) | not then "wrong shape: a field that is not one of \($fields | join(", "))"
      else [to_entries[] | .key as $k | select(.value | fits($k) | not) | "wrong shape in \($k)"][0] end;'
checks_row() { # $1 --checks → the row's fields as JSON, or 1 with the reason on stdout
  local out why
  [ -n "${CHECK_NAMES:-}" ] || { echo "hooks/forge-lib.sh is missing, so the names of the checks are not known (reinstall the plugin)"; return 1; }
  # jq's own error text is dropped: it can quote its input
  out="$(jq -Rsc "$CHECKS_JSON"' as $all | '"$JQ_CHECKS_ROW"' [fromjson?] | .[0] | {why: why, row: .}' <<<"$1" 2>/dev/null)" && [ -n "$out" ] \
    || { echo "wrong shape: one JSON object is expected"; return 1; }
  why="$(jq -r '.why // empty' <<<"$out")"
  [ -z "$why" ] || { printf '%s\n' "$why"; return 1; }
  jq -c .row <<<"$out"
}

is_done_phase() { jq -e --arg p "$1" "$DONE_PHASES | any(. == \$p)" <<<'null' >/dev/null; }   # is_done_phase <phase>

# claim_refuse_done <id> <entry JSON>: a done or terminal entry is never claimed (note 5) — no stage has work there.
claim_refuse_done() {
  local ph; ph=$(jq -r '.phase // empty' <<<"$2")
  if is_done_phase "$ph" || [ "$(jq -r '.terminal != null' <<<"$2")" = true ]; then
    die "ledger claim $1: the entry is $ph — a done entry is never claimed (reopen it first if the work is not done)"
  fi
}

# owner_release_on <phase>: stdin entry → stdout. Reaching a done phase releases a LAUNCHED owner, recorded as a
# non-run release (exit 125, as the lease reaper's, note 12) plus an owner-released event. An interactive owner stays:
# its lane's `session-launch.sh --finish` checks it still holds the entry (:441-443) after the lane's own merge.
owner_release_on() {
  is_done_phase "$1" || { cat; return; }
  jq --arg p "$1" 'if .owner == null or .owner.mode == "interactive" then . else
    .runs = ((.runs // []) + [{role: .owner.role, session_name: .owner.session_name, exit: 125, usd: 0, note: "released-on-\($p)", at: (now | todate)}])
    | .events = ((.events // []) + [{kind: "owner-released", at: (now | todate), by: "ledger", note: $p}]) | .owner = null end'
}
# lease_drop_unowned <id>: the caller removes a released owner's lease, as `run` does.
lease_drop_unowned() { [ "$(jq -r '.owner == null' "$DIR/$1.json" 2>/dev/null)" = true ] && rm -f "$DIR/$1.lease"; return 0; }

# --- Terminal phases: drop / fold --into / supersede --with (FR-001, FR-002, FR-003; plan Sketch 1) -------------------
# Outside PHASES on purpose: `advance` can neither reach nor leave them, only these verbs do. Person-only through
# is_person_sub (lane-guard and caller_gate) and the ask rules setup writes — the dialog is the person's signature.
# shellcheck disable=SC2034  # read by ledger.sh's metrics
TERMINAL_PHASES='["dropped","folded","superseded"]'
# refuse_closed <verb> <id> <entry JSON>: a dropped/folded/superseded entry takes no new PR and no new block — drop
# cleared both, and metrics would count a block put back (code review 2026-10-27).
refuse_closed() { ! is_terminal_entry "$3" || die "ledger $1 $2: the entry is $(jq -r .phase <<<"$3") — a closed item takes no new $1"; }
is_terminal_entry() { jq -e "(.phase // \"\") as \$p | .terminal != null or ($TERMINAL_PHASES | index([\$p]) != null)" <<<"$1" >/dev/null; }   # <entry JSON>
terminal_phase() { case "$1" in drop) echo dropped ;; fold) echo folded ;; supersede) echo superseded ;; esac; }

# reason_ok <verb> <id> <file>: the reason is a file that exists, is not empty and is at most 8 KB (action stop's rule).
reason_ok() {
  [ -n "$3" ] || die "ledger $1 $2: pass the reason as a file (--reason-file <f>, written with the Write tool in your session scratchpad)"
  [ -f "$3" ] || die "ledger $1 $2: the reason file $3 does not exist"
  [ -s "$3" ] || die "ledger $1 $2: the reason file $3 is empty — say why the item ends here"
  [ "$(wc -c < "$3" | tr -d ' ')" -le 8192 ] || die "ledger $1 $2: the reason file $3 is over 8 KB — keep it to the reason"
}

# terminal_target <verb> <id> <other>: fold/supersede need another entry that exists and is not terminal (FR-003).
terminal_target() {
  [ "$3" != "$2" ] || die "ledger $1 $2: cannot $1 an entry into itself"
  local o; o=$(entry "$3") || exit 1
  [ "$(jq -r '.item_kind // empty' <<<"$o")" != op ] || die "ledger $1 $2: $3 is an op — an item is never $(terminal_phase "$1") into an op (code review 2026-10-27)"
  is_terminal_entry "$o" && die "ledger $1 $2: $3 is itself $(jq -r .phase <<<"$o") — $1 into an entry that is still open"
  return 0
}

# terminal_cmd <drop|fold|supersede> <id> [--into|--with <id2>] --reason-file <f> --reviewed-by-human --by <name>
# HEF-61 (Sketch 5): person-only — decider_gate_person_only refuses --by orchestrator (kind 4) and a missing form, and
# the record carries the name given, never $USER. supersede's target moved from --by to --with: --by is the decider's.
terminal_cmd() {
  local verb="$1" id="${2:-}" flag="" other="" rfile="" e ph dz
  case "$verb" in fold) flag=--into ;; supersede) flag=--with ;; esac
  [ -n "$id" ] || usage; shift 2
  REVIEWED=0; RBY=""
  # shellcheck disable=SC2034  # DKIND and ID are read by decider_gate_person_only and decider_json (ledger-autonomy.sh)
  DKIND="" ID="$id"
  # shellcheck disable=SC2034  # DKIND, as above
  while [ $# -gt 0 ]; do case "$1" in --reason-file) rfile="${2:-}"; shift ;;
    --into|--with) [ "$1" = "$flag" ] || die "ledger $verb $id: unexpected $1 (${flag:-drop takes no target}${flag:+ names the target})"; other="${2:-}"; shift ;;
    --reviewed-by-human) REVIEWED=1 ;; --by) au_by "${2:-}"; shift ;; --decision-kind) DKIND="${2:-}"; shift ;;
    *) die "ledger $verb $id: unexpected '$1'" ;; esac; shift; done
  # the old target spelling is a --by with neither --with nor the flag; `--with X --by orchestrator` is the delegated
  # form, refused below as kind 4 by the person-only gate (a --by beside --with named the target twice otherwise)
  [ "$verb" != supersede ] || [ "$REVIEWED" = 1 ] || [ -z "$RBY" ] || [ -n "$other" ] \
    || die "ledger supersede $id: the target is --with <id2> now (--by is the decider's) — ledger.sh supersede $id --with <id2> --reason-file <f> --reviewed-by-human --by <your name>"
  e=$(entry "$id") || exit 1; ph=$(jq -r '.phase // ""' <<<"$e")
  # An op has its own end, which refuses while an action is approved or taken (ledger-actions.sh op_end); ending it
  # here would step around that guard and strand a taken action (quality gate 2026-10-27).
  [ "$(jq -r '.item_kind // empty' <<<"$e")" != op ] || die "ledger $verb $id: $id is an op — it ends with ledger.sh op close $id --outcome-file <f> or op drop $id --reason-file <f>"
  { [ "$ph" = released ] || is_terminal_entry "$e"; } && die "ledger $verb $id: the entry is already $ph — a $ph entry is never $(terminal_phase "$verb")"
  if [ -n "$flag" ]; then [ -n "$other" ] || die "ledger $verb $id: $flag <id> names the entry it goes to"; terminal_target "$verb" "$id" "$other"; fi
  reason_ok "$verb" "$id" "$rfile"
  decider_gate_person_only human:terminal "$verb"   # after the entry's own checks (their messages stay), before the write
  dz=$(decider_json); ph=$(terminal_phase "$verb")   # {by: <the name given>, decider: "person"[, decision_kind]}
  jq --arg p "$ph" --arg k "${flag#--}" --arg o "$other" --arg h "$(hef_sha256 < "$rfile")" --argjson dz "$dz" '
    .phase = $p | .blocked_on = null
    | .terminal = ({kind: $p, reason_sha256: $h, by_person: $dz.by, at: (now | todate)} + ($dz | del(.by)) + (if $k == "" then {} else {($k): $o} end))
    | .events = ((.events // []) + [{kind: "terminal", at: (now | todate), note: $p} + $dz])' <<<"$e" \
    | owner_release_on "$ph" | write_entry "$id" || exit 1
  lease_drop_unowned "$id"; echo "$id $ph"
}

# --- Several PRs on one entry: .prs[] (FR-004, FR-006; plan Sketch 2, notes 2 and 23) ------------------------------
# `.prs[]` is the list and `.pr` stays the current PR (always prs[-1]), so 9.0's readers of `.pr.*` are untouched. A
# 9.0 entry (a single `.pr`, no `.prs`) reads as a one-element list (SC-007).
ENTRY_PRS='(.prs // ([.pr] | map(select(. != null))))'
entry_prs() { jq -c "$ENTRY_PRS" <<<"$1"; }   # entry_prs <entry JSON> → the PR list

# pr_append <url>: stdin entry → stdout (record --pr). A URL already listed is the same PR. Otherwise the current PR
# is REPLACED while unmerged (a split, a re-created PR) and APPENDED after when merged — a merged PR is never replaced.
# "Merged" is a stamp, or the 9.0 fields (note 2): a recorded `.pr.merge_sha`, or a phase at or past merged.
pr_append() {
  jq --arg u "$1" "$ENTRY_PRS as \$l | ((\$u | capture(\"/(?<n>[0-9]+)\$\").n | tonumber)? // null) as \$n
    | ((\$l[-1] // {}) as \$c | \$c.merged != null or \$c.merge_sha != null or (.pr.merge_sha // null) != null
       or ((.phase // \"\") as \$ph | [\"merged\", \"released\"] | index(\$ph) != null)) as \$m
    | (if (\$l | map(.url) | index(\$u)) != null then \$l elif \$m or (\$l | length) == 0 then \$l + [{url: \$u, number: \$n}]
       else \$l[0:-1] + [{url: \$u, number: \$n}] end) as \$l2
    | .prs = \$l2 | .pr = \$l2[-1]"
}

# pr_stamp_merged <via> [merge sha] [unverified true|false]: stdin entry → stdout. Stamps the current PR merged where
# the gate clears (unblock human:merge, a merge action's done). It never moves the phase (note 23): FR-006's check and
# the owner release stay in `advance`. `.pr` is the base, so a merge_sha written just before is kept in the stamp.
# [decider JSON] (HEF-61 FR-009): unblock --merge-sha's decider_json, merged into the stamp ({} or absent: none); with a
# decider an event records it too, so an entry with no PR on record still says who recorded the merge.
pr_stamp_merged() {
  local dz="${4:-}"; [ -n "$dz" ] || dz='{}'
  jq --arg via "$1" --arg sha "${2:-}" --argjson unv "${3:-false}" --argjson dz "$dz" "$ENTRY_PRS as \$l | (if .pr == null then . else
    (\$l[0:-1] + [.pr + {merged: ({via: \$via, merge_sha: (if \$sha == \"\" then null else \$sha end), unverified: \$unv, at: (now | todate)} + \$dz)}]) as \$n
    | .prs = \$n | .pr = \$n[-1] end)
    | if \$dz == {} then . else .events = ((.events // []) + [{kind: \"merge-recorded\", at: (now | todate), note: \"via \(\$via)\"} + \$dz]) end"
}

# prs_unstamped <entry JSON>: prints the first earlier PR (prs[0:-1]) with no merged stamp; empty when every one has one.
# advance merged (FR-006) needs none, plus merge_evidence for the current PR.
prs_unstamped() { jq -r "$ENTRY_PRS | .[0:-1] | map(select(.merged == null)) | .[0].url // empty" <<<"$1"; }

# --- reopen: a merged item takes a follow-up PR (FR-005; plan Sketch 2, notes 1 and 18) ---------------------------
# The only way back from merged — a person's decision, taken in the orchestrator (person-only through is_person_sub
# and setup's ask rule). It stamps the closing PR from FRESH evidence first: earlier PRs carry no branch of their
# own (`record --branch` overwrites the entry's), so a stamp is the only proof that survives the reopen; it also
# covers a 9.0 entry that reached merged by the branch path with no stamp and no merge_sha. The recorded
# `.pr.merge_sha` is passed (note 18): a squash merge whose branch GitHub deleted is evidenced by it alone.
# Landing at implement, unowned, means the 9.0 build path runs unchanged; `record --pr` then appends.
# HEF-61: person-only (owner, 2026-12-05) — a reopen's follow-up text reaches a builder, and under merge_by: auto its
# result could merge with no person; the record carries the name given, never $USER.
reopen_cmd() {   # reopen <id> --reason-file <f> --reviewed-by-human --by <name> [--decision-kind <k>]
  local id="${1:-}" rfile="" e ph via sha="" ver="" dz
  [ -n "$id" ] || usage; shift
  REVIEWED=0; RBY=""
  # shellcheck disable=SC2034  # DKIND and ID are read by decider_gate_person_only and decider_json (ledger-autonomy.sh)
  DKIND="" ID="$id"
  # shellcheck disable=SC2034  # DKIND, as above
  while [ $# -gt 0 ]; do case "$1" in --reason-file) rfile="${2:-}"; shift ;;
    --reviewed-by-human) REVIEWED=1 ;; --by) au_by "${2:-}"; shift ;; --decision-kind) DKIND="${2:-}"; shift ;;
    *) die "ledger reopen $id: unexpected '$1'" ;; esac; shift; done
  e=$(entry "$id") || exit 1; ph=$(jq -r '.phase // ""' <<<"$e")
  { [ "$ph" = merged ] && ! is_terminal_entry "$e"; } \
    || die "ledger reopen $id: only a merged item reopens (it is $ph) — a follow-up after released is a new item"
  reason_ok reopen "$id" "$rfile"
  # In a subshell: merge_evidence dies on a refusal, and its cd_entry_repo must not move this process.
  via=$(cd_entry_repo "$e" && { hef_fetch_origin >/dev/null 2>&1; merge_evidence "$e" "$(jq -r '.pr.merge_sha // empty' <<<"$e")" recorded; }) \
    || die "ledger reopen $id: no merge evidence for the current PR (see above) — it cannot be closed out, so it is not reopened"
  case "$via" in "commit "*) read -r _ sha ver _ <<<"$via" ;; esac
  decider_gate_person_only human:reopen reopen   # after the entry's own checks (their messages stay), before any write
  dz=$(decider_json)   # {by: <the name given>, decider: "person"[, decision_kind]}
  # The reason is the follow-up's only description: the board item and the spec still describe the merged PR, and a
  # directive reaches the build LANE, never the worker it launches (live check 2026-10-29: the worker re-checked the
  # merged PR and stopped). So it is copied beside the entry, hashed, and the implement launch hands it in as data.
  local n dst; n=$(( $(jq '.followups // [] | length' <<<"$e") + 1 )); dst="$DIR/$id.followup-$n.md"
  rm -f -- "$dst"; cp "$rfile" "$dst" || die "ledger reopen $id: cannot copy the reason to $dst"   # never through a link
  pr_stamp_merged "${via%% *}" "$sha" "$([ "$ver" = unverified ] && echo true || echo false)" <<<"$e" \
    | jq --argjson dz "$dz" --arg h "$(hef_sha256 < "$dst")" '.phase = "implement" | .owner = null | .attempts = 0 | .role_attempts = {} | .blocked_on = null
      | .followups = ((.followups // []) + [{sha256: $h, at: (now | todate)} + $dz])
      # an answer or note of the merged round never steers the follow-up, now that a build run reads them (HEF-86 FR-009)
      | (if .answers then .answers |= map(.consumed = true) else . end) | (if .revisions then .revisions |= map(.consumed = true) else . end)
      | .events = ((.events // []) + [{kind: "reopen", at: (now | todate), note: "for a follow-up PR", reason_sha256: $h} + $dz])' \
    | write_entry "$id" || exit 1
  rm -f "$DIR/$id.lease"; echo "$id merged → implement (reopened; the closing PR is stamped ${via%% *})"
}

# handoff_refuse_merged <id> <entry JSON>: a hand-run follow-up on a merged item goes through reopen first (FR-005).
handoff_refuse_merged() {
  [ "$(jq -r '.phase // ""' <<<"$2")" != merged ] \
    || die "ledger handoff $1: merged — ask the orchestrator to reopen it first (ledger.sh reopen $1 --reason-file <f> --reviewed-by-human --by <name>: the person's form)"
}

# --- record <id> --repo <name>: re-file an entry under another board repo (HEF-66) ---------------------------------
# On an external board init writes .repo once; an entry filed under the wrong repo never passes human:merge, because
# merge_evidence (cd_entry_repo) and a drafted merge action's {repo_path} look in the wrong clone. A person's decision
# (is_person_sub, setup's ask rule `record * --repo*`), standalone, refused while owned or while a merge action is
# taken. It clears what the old repo derived — the verified head, the entry's pending/approved merge actions and their
# approvals — and keeps .branch/.worktree/.spec_root/.prs[]: recorded facts, named in the success line to re-record.
# Every refusal comes before the first write. With set -uo pipefail and no -e, a die inside $(…) ends only the
# subshell: every call site assigns, then `|| exit 1`, then tests the value (forward_merge_action_refuse's shape).
refile_args_ok() { # record's arguments → dies unless they are one --repo and the person's form only (pairs: a value is never an option)
  local n=0
  while [ $# -gt 0 ]; do case "$1" in
    --repo) n=$((n + 1)); [ "$n" = 1 ] || die "ledger record $ID: --repo given twice — a re-file names one repo"
      case "${2:-}" in --*) ;; *) shift ;; esac ;;   # as record's parse: an option after --repo is not its value
    --by|--decision-kind) shift ;; --reviewed-by-human) ;;
    *) die "ledger record $ID: --repo stands alone — a re-file is one signed decision (got $1)" ;; esac; [ $# -eq 0 ] || shift; done
}
refile_dir_ok() { # $1 id, $2 a folder → rc 1 (the message on stderr) when it exists but is no folder it can list and
  # enter; an absent folder holds nothing. Its contents read as missing otherwise (constitution 5).
  [ -e "$2" ] || [ -L "$2" ] || return 0
  [ -d "$2" ] && [ -r "$2" ] && [ -x "$2" ] && return 0
  echo "ledger record $1: $2 is not a folder this user can read — repair its permissions" >&2; return 1
}
refile_merge_actions() { # $1 id, $2 a jq status filter → the aids of the entry's merge actions in that status, one per
  # line; rc 1 (the message on stderr) on an unreadable or empty action file, or one whose .aid is not its own file name — never
  # read as "none found" (constitution 5). The writes go to the file the .aid names, so the whole list is checked here,
  # before the caller's first write (HEF-66 review: a per-aid check inside the write loop refused after a write)
  # a folder it cannot list leaves the glob unmatched: refused, never read as "no actions" (HEF-66 verify round 3, F1)
  refile_dir_ok "$1" "$DIR/actions" || return 1
  set -- "$1" "$2" "$DIR"/actions/*.json
  # no match leaves the pattern itself, which names nothing; a first match that is a directory or a broken link is
  # refused below, never read as "no actions" (HEF-66 verify round 2, F1: `[ -f "$3" ] || return 0` skipped them all)
  [ -e "$3" ] || [ -L "$3" ] || return 0
  local id="$1" st="$2" rows f m a; shift 2
  for f in "$@"; do [ -f "$f" ] || { echo "ledger record $id: $f is not a regular file (a directory or a broken link) — repair or remove it" >&2; return 1; }; done
  # by .entry, never the file glob <id>-A*: that also matches an entry X-1-A7's actions (plan round 1, finding 2).
  # One row per JSON value read, matched or not: an empty or whitespace-only file yields none and exit 0 from jq, so a
  # file with no row is refused below — never read as "no actions" (HEF-66 verify round 1, US3 #10 / FR-005)
  rows=$(jq -r --arg id "$id" '[input_filename, (if .entry == $id and .scope.kind == "merge" and ('"$st"') then "1" else "0" end),
    (.aid | tostring)] | @tsv' "$@") \
    || { echo "ledger record $id: an action in $DIR/actions is not valid JSON — repair or remove it" >&2; return 1; }
  f=$(LC_ALL=C comm -23 <(printf '%s\n' "$@" | LC_ALL=C sort) <(cut -f1 <<<"$rows" | LC_ALL=C sort -u) | head -n 1)
  [ -z "$f" ] || { echo "ledger record $id: $f holds no action (empty) — repair or remove it" >&2; return 1; }
  while IFS=$'\t' read -r f m a; do
    [ "$m" = 1 ] || continue
    { [ "$a" = "$(basename "$f" .json)" ] && [[ "$a" =~ ^[A-Za-z][A-Za-z0-9_-]*-A[0-9]+$ ]]; } || { echo "ledger record $id: $f holds .aid '$a', not its own name — repair or remove it" >&2; return 1; }
    printf '%s\n' "$a"
  done <<<"$rows"
}
refile_preconditions() { # $1 entry JSON, $2 from, $3 to — the refusals the locked entry decides (FR-004)
  local t
  [ "$(jq -r '.owner == null' <<<"$1")" = true ] || die "ledger record $ID: it is owned ($(jq -r '.owner.session_name // "?"' <<<"$1")) — release the claim first (ledger.sh release $ID --reviewed-by-human --by <name>)"
  [ "$2" != "$3" ] || die "ledger record $ID: already filed under $3 — nothing to re-file"
  t=$(refile_merge_actions "$ID" '.status == "taken"') || exit 1
  [ -z "$t" ] || die "ledger record $ID: the merge action ${t//$'\n'/, } is taken — stop it first (ledger.sh action stop <aid> …): it runs its checks in the $2 clone"
  # the entry is built once here, before any write: a malformed .pr/.prs/.events refused after the withdrawal had
  # already withdrawn actions and consumed approvals (HEF-66 verify round 3, F1 / FR-005). The real build after the
  # withdrawal differs only in its note, a string.
  refile_entry_build "$1" "$2" "$3" "" >/dev/null 2>&1 \
    || die "ledger record $ID: cannot build the re-filed entry (its .pr, .prs or .events is malformed) — nothing written"
}
refile_entry_build() { # $1 entry JSON, $2 from, $3 to, $4 the event's note → the re-filed entry (FR-006, FR-007)
  jq --arg f "$2" --arg t "$3" --arg n "$4" --argjson dz "$(decider_json)" \
    "$(am_vh_clear_jq)"' | .repo = $t | .events = ((.events // []) + [{kind: "repo-changed", at: (now | todate), from: $f, to: $t, note: $n} + $dz])' <<<"$1"
}
refile_approvals_ok() { # $1 id, $2 aids one per line → rc 1 (the message on stderr) when an approval record the withdrawal
  # would consume is unreadable or not one JSON object: store_consume dies on it, so a later aid's bad record refused
  # after an earlier aid was withdrawn (HEF-66 verify round 2, F2 / FR-005). Every record is checked before the first
  # write; an absent one is no approval, an unreadable one is never read as none (constitution 5).
  local a p d
  [ -n "$2" ] || return 0
  # a store (or its parent) it cannot enter hides every record: refused, never read as none (verify round 3, F2)
  d=$(store_dir); refile_dir_ok "$1" "$(dirname "$d")" && refile_dir_ok "$1" "$d" || return 1
  while IFS= read -r a; do
    [ -n "$a" ] || continue; p="$(store_dir)/$a.json"
    [ -e "$p" ] || [ -L "$p" ] || continue
    { [ -f "$p" ] && [ -r "$p" ] && jq -se 'length == 1 and (.[0] | type == "object")' "$p" >/dev/null 2>&1; } \
      || { echo "ledger record $1: the approval of $a ($p) is unreadable or not one JSON object — repair or remove it" >&2; return 1; }
  done <<<"$2"
}
refile_writable_ok() { # $1 id, $2 aids one per line → rc 1 (the message on stderr) when a folder the withdrawal writes in
  # — the actions folder, the approval store — is not writable: store_consume came before action_put's refusal there, so
  # a refused re-file consumed the approval (HEF-66 verify round 3 review, B1 / FR-005). An absent store holds no approval.
  local d
  [ -n "$2" ] || return 0
  for d in "$DIR/actions" "$(store_dir)"; do
    [ -e "$d" ] || [ -L "$d" ] || continue
    [ -w "$d" ] || { echo "ledger record $1: $d is not a folder this user can write — repair its permissions" >&2; return 1; }
  done
}
refile_withdraw_merges() { # $1 id, $2 reason → withdraws the entry's pending/approved merge actions and consumes each
  # approval (op_withdraw_pending's shape); prints their aids, comma-separated
  local aids a j out=""
  aids=$(refile_merge_actions "$1" '.status == "pending" or .status == "approved"') || exit 1
  refile_approvals_ok "$1" "$aids" || exit 1
  refile_writable_ok "$1" "$aids" || exit 1
  # one aid per line, never word-split; each is its own file's name (checked by refile_merge_actions, before this write)
  while IFS= read -r a; do
    [ -n "$a" ] || continue
    store_consume "$a" "$2" || exit 1   # the bound of an unlocked take racing the move (plan Risks): no grant without it
    # the status is read again: an unlocked take that wrote `taken` since the listing is left for the post-write re-read
    j=$(jq --arg by "$RBY" --arg why "$2" --argjson d "$(decider_json)" 'if .status == "pending" or .status == "approved"
      then .status = "withdrawn" | .withdrawn = ({by: $by} + $d + {at: (now | todate), reason: $why}) else empty end' "$(action_file "$a")") || exit 1
    [ -n "$j" ] || continue
    action_put "$a" <<<"$j" || exit 1
    out="${out:+$out, }$a"
  done <<<"$aids"
  printf '%s\n' "$out"
}
refile_cleared() { # $1 entry JSON before the reset, $2 the withdrawn aids → the cleared list, or "nothing to clear"
  local c; c=$(jq -r 'if (.pr.verified_head // .pr.verified_in // null) != null then "verified head" else "" end' <<<"$1")
  c="${c}${2:+${c:+, }withdrew $2}"; printf '%s\n' "${c:-nothing to clear}"
}
refile_kept() { # $1 entry JSON → "; kept: …" for each recorded .worktree/.branch/.spec_root with its re-record option
  local k
  k=$(jq -r --arg id "$ID" '[(if .worktree then "worktree (re-record: ledger.sh record \($id) --worktree <w>)" else empty end),
    (if .branch then "branch (--branch <b>)" else empty end),
    (if .spec_root then "spec_root (--spec-root <app|.>, only until spec_dir is recorded)" else empty end)] | join(", ")' <<<"$1") || return 0
  [ -z "$k" ] || printf '; kept: %s' "$k"
}
repo_refile() { # $1 the new repo name, then record's arguments (HEF-66) — person-only; refusals before any write
  local to="$1" from e w cleared t; shift
  refile_args_ok "$@"
  decider_gate_person_only human:repo record   # a worker, a stage lane, the unsigned form, --by orchestrator
  is_external || die "ledger record $ID: --repo given, but the board is in-repo (no repos map in $(project_config || echo .claude/project-status.json)) — nothing to re-file"
  [ -n "$to" ] || die "ledger record $ID: --repo is empty — expected one of: $(repo_names) (status-board.sh --item-repo $ID names it)"
  jq -e --arg r "$to" '.repos | has($r)' <<<"$BCTX" >/dev/null || die "ledger record $ID: --repo '$to' is not a repo the board feeds ($(repo_names))"
  claim_lock "record $ID --repo"; e=$(entry "$ID") || exit 1; refuse_closed record "$ID" "$e"   # atomic against claim
  from=$(jq -r '.repo // ""' <<<"$e"); refile_preconditions "$e" "$from" "$to"
  # actions before the entry: a failed entry write then leaves only withdrawn actions (re-drafted, never run)
  w=$(refile_withdraw_merges "$ID" "entry re-filed $from → $to") || exit 1
  cleared=$(refile_cleared "$e" "$w")
  e=$(refile_entry_build "$e" "$from" "$to" "cleared: $cleared") \
    || die "ledger record $ID: cannot build the re-filed entry — withdrew ${w:-nothing}; the entry is unchanged"
  write_entry "$ID" <<<"$e" || exit 1; forward_unlock
  # action take holds no lock: a take that wrote meanwhile is named here (a later one finds its approval consumed)
  t=$(refile_merge_actions "$ID" '.status == "taken"') || exit 1
  [ -z "$t" ] || die "ledger record $ID: re-filed to $to, but ${t//$'\n'/, } was taken meanwhile and runs in the $from clone — stop it: ledger.sh action stop <aid> …"
  echo "$ID re-filed: $from → $to (cleared: $cleared)$(refile_kept "$e")"
}

# --- forward: a PR behind or conflicting with its base goes back to the build stage (merge-forward, HEF-31) --------
# The second backward move beside reopen, and a mechanical one: git decides, not the caller (the `deployed` precedent)
# — pr-watch.sh state is read again here and only a live conflict/behind moves the entry, so no caller can pull a
# CLEAN PR off a person's human:merge gate. Every refusal comes before the first write (constitution 5). The outcomes
# that are not a move — a refusal the PR's own data decides (an unusable recorded URL, a port included; an invalid or
# non-plain ref; a head that is no full sha), no usable worktree, the cap — are each one written conflict block whose
# reason `ledger.sh questions` serves (a question file, as `block` has no --reason), exit 0, so a routing caller never
# loops (HEF-60 D3). The URL-shape block is written with no live read — the URL is never handed to pr-watch unchecked —
# and may replace human:merge: a person reads the reason and unblocks. Every write goes through forward_commit: under
# the claim lock, and only when the entry is byte-identical to the snapshot the live read was made for (HEF-60 D5).
FORWARD_CAP=3
# One URL shape and one plain-ref class for forward and rework (HEF-60 D4, FR-006): both reach a worker's words
# unquoted. A plain ref is shell-inert, with no leading - + or = (`+` is git's refspec force marker; `=cmd` is zsh's
# command-path expansion); session-launch-rework.sh pins a copy of the class (SL_PLAIN_REF_RE), compared by part 17c.
HEF_PR_URL_RE='^https://[A-Za-z0-9.-]+/[A-Za-z0-9._-]+/[A-Za-z0-9._-]+/pull/[0-9]+(/[A-Za-z0-9._-]+)*$'
HEF_PLAIN_REF_RE='^[A-Za-z0-9._/,@%][A-Za-z0-9._/+,=@%-]*$'
# One key per PR whatever its spelling (HEF-60 D1): host without www. or a trailing dot, owner, repo lower-cased, the
# number as an integer, the tail dropped; an unparseable URL has no key ("") and matches nothing.
# shellcheck disable=SC2016  # a jq program, single-quoted on purpose
# The whole URL is lower-cased first, so `WWW.` folds as `www.` does (HEF-60 review F1).
JQ_PRKEY='def prkey: (. // "") | ascii_downcase | (capture("^https://(?:www\\.)?(?<h>[^/]+?)\\.?/(?<o>[^/]+)/(?<r>[^/]+)/pull/(?<n>[0-9]+)") // null)
  | if . == null then "" else "\(.h)/\(.o)/\(.r)/\(.n | tonumber)" end;'
forward_cmd() {   # forward <id> --verdict conflict|behind [--past-cap --by <name>]
  local id="${1:-}" v="" past=0 by="" e st hb wt why
  [ -n "$id" ] || usage; shift
  while [ $# -gt 0 ]; do case "$1" in --verdict) v="${2:-}"; shift ;; --past-cap) past=1 ;; --by) by="${2:-}"; shift ;;
    *) die "ledger forward $id: unexpected '$1'" ;; esac; shift; done
  case "$v" in conflict|behind) ;; *) die "ledger forward $id: --verdict must be conflict or behind (got '${v:-<none>}')" ;; esac
  [ -z "${HEFESTO_WORKER:-}" ] || [ "$HEFESTO_WORKER" = 0 ] \
    || die "ledger forward $id: never from inside a launched worker — the launcher forwards from the worker's structured output"
  forward_by_ok "$id" "$past" "$by"
  e=$(entry "$id") || exit 1; forward_guards "$id" "$e"                 # transient: die, nothing written (FR-004)
  why=$(forward_url_why "$e"); [ -z "$why" ] || { forward_commit "$id" "$e" forward_block_reason "$why"; return; }
  st=$(forward_live_state "$id" "$e" "$v") || exit 1                   # the live verdict only; transient
  why=$(forward_refs_why "$st"); [ -z "$why" ] || { forward_commit "$id" "$e" forward_block_reason "$why"; return; }
  hb=$(jq -r .headRefName <<<"$st")
  # the implement launch's own path (session-launch.sh: <top>/.claude/worktrees/<id>), never .worktree, which a
  # handoff may record elsewhere — a launch there would make a fresh branch with `claude -w` (FR-005a)
  wt="$(entry_repo_top "$e")/.claude/worktrees/$id" || exit 1
  forward_worktree_ok "$wt" "$hb" || { forward_commit "$id" "$e" forward_block_reason "no worktree on $hb to merge forward in: '$wt' — restore it (git worktree add $wt $hb), then merge forward again"; return; }
  if [ "$past" = 0 ] && forward_cap_reached "$e" "$st"; then
    forward_commit "$id" "$e" forward_block_reason "merge forward cap $FORWARD_CAP reached for $(jq -r .pr.url <<<"$e") — a person decides (forward $id --verdict <v> --past-cap --by <name>)"; return
  fi
  forward_commit "$id" "$e" forward_write "$st" "$by"
}

# forward_commit <id> <snapshot JSON> <writer> <its args…> — the only place forward writes (HEF-60 FR-005). The live
# pr-watch call is made before it, lock-free; here the claim lock is taken, the entry re-read and compared byte for
# byte with the snapshot (every write stamps .updated, so any write in between shows), then the writer runs in a
# subshell, so its die/exit still reaches the unlock. A writer that skips claim_lock (record, block) can still land
# between the compare and the mv — the window is one jq and one mv, no longer a network call.
forward_commit() {
  local id="$1" snap="$2" fn="$3" now rc; shift 3
  claim_lock "forward $id"
  now=$(cat "$DIR/$id.json" 2>/dev/null) || { forward_unlock; die "ledger forward $id: the entry vanished — nothing changed"; }
  [ "$now" = "$snap" ] || { forward_unlock; die "ledger forward $id: the entry changed while its PR was read ($(forward_changed "$snap" "$now")) — nothing changed; run it again"; }
  ( "$fn" "$id" "$snap" "$@" ); rc=$?; forward_unlock; return "$rc"
}
forward_unlock() { rmdir "$DIR/.claim.lock" 2>/dev/null; trap - EXIT; }
forward_changed() { # $1 snapshot JSON, $2 current JSON → the fields that moved, for the refusal's message only
  jq -rn --argjson a "$1" --argjson b "$2" '[["phase", "owner", "blocked_on", "pr"][] as $k | select($a[$k] != $b[$k]) | $k]
    + (if ($a.forwards // [] | length) != ($b.forwards // [] | length) then ["forwards"] else [] end)
    | if length == 0 then "updated" else join(", ") end' 2>/dev/null || echo "unreadable"
}

forward_url_why() { # $1 entry JSON → a reason on stdout when the recorded URL is no forge PR URL; nothing when it is
  local u; u=$(jq -r .pr.url <<<"$1"); [[ "$u" =~ $HEF_PR_URL_RE ]] && return 0
  # the value is never echoed: record --pr takes any string and this reason reaches a question file a lane reads
  # (HEF-31 verify r3, scan) — the person reads .pr.url from `ledger.sh show <id>`
  if [[ "$u" =~ ^https://[A-Za-z0-9.-]+:[0-9]+/ ]]; then
    echo "the recorded PR URL names a port — a merge forward does not support one; merge it forward by hand (ledger.sh show $(jq -r .id <<<"$1") has the URL)"
  else echo "the recorded PR URL is not https://<host>/<owner>/<repo>/pull/<n>[/<path>] — record the right one (ledger.sh record <id> --pr <url>), then merge forward again"; fi
}

forward_by_ok() { # $1 id, $2 past-cap 0|1, $3 by — --past-cap is a person's decision and names them (FR-005)
  if [ "$2" = 0 ]; then [ -z "$3" ] || die "ledger forward $1: --by goes with --past-cap only (a routine forward records no person)"; return 0; fi
  au_person_name_ok "$3" \
    || die "ledger forward $1: --past-cap is a person's decision and needs --by <your name>, never orchestrator (got '${3:-<none>}')"
}

forward_guards() { # $1 id, $2 entry JSON — the refusals the entry alone decides (FR-003); nothing is written
  local ph bk
  ! is_terminal_entry "$2" || die "ledger forward $1: the entry is $(jq -r .phase <<<"$2") — a closed item is never merged forward"
  ph=$(jq -r '.phase // ""' <<<"$2")
  [ "$ph" = pr ] || die "ledger forward $1: phase is '$ph', not pr — only an entry waiting on its PR is merged forward"
  [ -n "$(jq -r '.pr.url // empty' <<<"$2")" ] || die "ledger forward $1: no PR URL is recorded — nothing to merge forward"
  # the URL's shape (it reaches the worker's merge-forward instruction) is a permanent refusal: forward_url_why, a block
  # D12: what a merge forward may clear — no block, the merge gate (re-earned through the verifier) or conflict
  bk=$(jq -r '.blocked_on.kind // empty' <<<"$2")
  case "$bk" in ""|human:merge|conflict) ;;
    *) die "ledger forward $1: blocked on $bk — a person or another gate clears that (a merge forward clears only none, human:merge or conflict)" ;; esac
  # a lane's interactive claim has no pid and is allowed: the lane babysit forwards while it holds the entry
  [ -z "$(jq -r '.owner.pid // empty' <<<"$2")" ] \
    || die "ledger forward $1: held by a live headless run ($(jq -r '.owner.session_name // "?"' <<<"$2"), pid $(jq -r .owner.pid <<<"$2")) — its launcher forwards from the run's output"
  forward_merge_action_refuse "$1"
}

forward_merge_action_refuse() { # $1 id — a merge action approved or taken for the entry is a person's open decision
  local id="$1" open
  set -- "$DIR"/actions/*.json; [ -f "${1:-}" ] || return 0
  open=$(jq -rs --arg id "$id" 'map(select(.entry == $id and .scope.kind == "merge" and (.status == "approved" or .status == "taken"))
    | "\(.aid) (\(.status))") | join(", ")' "$@") || die "ledger forward $id: an action in $DIR/actions is not valid JSON — repair or remove it"
  [ -z "$open" ] || die "ledger forward $id: the merge action $open is open on it — it is stopped first (ledger.sh action stop …)"
}

forward_live_state() { # $1 id, $2 entry JSON, $3 the caller's verdict → the pr-watch.sh state JSON (live conflict|behind)
  local url st live
  url=$(jq -r .pr.url <<<"$2")
  # In a subshell: cd_entry_repo must not move this process (an external board's entry is read in ITS repo)
  st=$(cd_entry_repo "$2" && bash "$HERE/pr-watch.sh" state "$url" 2>&1) \
    || die "ledger forward $1: pr-watch.sh state $url failed — nothing changed: $(tail -1 <<<"$st")"
  live=$(jq -r '.verdict // empty' <<<"$st" 2>/dev/null)
  # either live verdict is accepted and the live one recorded: a DIRTY↔BEHIND flip between two reads is no refusal (D3)
  case "$live" in conflict|behind) ;;
    *) die "ledger forward $1: $url is '${live:-unreadable}' now, not conflict or behind (the caller saw '$3') — nothing changed" ;; esac
  printf '%s\n' "$st"
}

forward_ref_ok() { # $1 a branch name → 0 when git takes it as a branch name unchanged (no leading -, no @{-n})
  case "$1" in ""|-*) return 1 ;; esac
  [ "$(git check-ref-format --branch "$1" 2>/dev/null)" = "$1" ]
}
forward_refs_why() { # $1 state JSON → a reason on stdout when a ref is unusable; nothing when both are fine (HEF-60 D3)
  local h b o r
  h=$(jq -r '.headRefName // empty' <<<"$1"); b=$(jq -r '.baseRefName // empty' <<<"$1"); o=$(jq -r '.headRefOid // empty' <<<"$1")
  forward_ref_ok "$h" || { echo "the PR's head branch '$h' is not a valid branch name — merge it forward by hand"; return; }
  forward_ref_ok "$b" || { echo "the PR's base branch '$b' is not a valid branch name — merge it forward by hand"; return; }
  [[ "$o" =~ ^[0-9a-f]{40}([0-9a-f]{24})?$ ]] || { echo "the PR's head commit '$o' is not a full sha — merge it forward by hand"; return; }
  # both refs reach the worker's `git fetch` / `git push` words unquoted: a name git accepts can still carry $( ; | `
  # (HEF-31 verify, scan 2026-11-22) — only a plain ref is merged forward; anything else is a person's, by hand
  for r in "$h" "$b"; do [[ "$r" =~ $HEF_PLAIN_REF_RE ]] \
    || { echo "the pull request's branch '$r' is not a plain ref (letters, digits, . _ / - + , = @ %; no leading - + or =) — merge it forward by hand"; return; }; done
}

forward_worktree_ok() { # $1 the launch's worktree path, $2 the PR's head branch → 0 when a worktree is checked out on it there
  local top
  [ -d "$1" ] || return 1
  top=$(git -C "$1" rev-parse --show-toplevel 2>/dev/null) || return 1
  [ "$(cd -P "$top" && pwd -P)" = "$(cd -P "$1" && pwd -P)" ] || return 1   # a plain folder in the main checkout is none
  [ "$(git -C "$1" rev-parse --abbrev-ref HEAD 2>/dev/null)" = "$2" ]
}

forward_cap_reached() { # $1 entry JSON, $2 live state JSON → 0 when FORWARD_CAP forwards already went to this PR (HEF-60 FR-001)
  # one PR whatever its spelling: the current PR is known by the key of the recorded .pr.url and that of the forge's own
  # url; a row counts when the key of its pr_url or forge_url (rows before 9.7 carry pr_url only) is either
  [ "$(jq --argjson c "$FORWARD_CAP" --argjson st "$2" "$JQ_PRKEY"'([(.pr.url | prkey), ($st.url | prkey)] - [""]) as $k
    | [(.forwards // [])[] | select(([(.pr_url | prkey), (.forge_url | prkey)] - [""]) | any(. as $x | $k | any(. == $x)))] | length >= $c' <<<"$1")" = true ]
}

forward_block_reason() { # $1 id, $2 entry JSON, $3 reason → one conflict block whose question file holds the reason
  local q; q="$DIR/$1.question-$(date +%s).md"
  rm -f -- "$q"; printf 'Merge forward of %s did not move it: %s\n' "$1" "$3" > "$q" || die "ledger forward $1: cannot write $q"
  jq --arg q "$q" --arg r "$3" '.blocked_on = {kind: "conflict", since: (now | todate), question_path: $q}
    | .events = ((.events // []) + [{kind: "forward-blocked", at: (now | todate), by: "ledger", note: $r}])' <<<"$2" \
    | write_entry "$1" || exit 1
  echo "$1 blocked_on conflict ($3)"
}

forward_brief() { # $1 id, $2 n, $3 entry JSON, $4 state JSON → the fixed template (FR-004): generated, never a person's text
  jq -r --arg id "$1" --argjson n "$2" --argjson st "$4" '"# Merge forward #\($n) — \($id)

- Pull request: #\($st.number // "?") \(.pr.url)
- Head branch: \($st.headRefName) at \($st.headRefOid)
- Base branch: \($st.baseRefName)
- Verdict: \($st.verdict) (\(if $st.verdict == "behind" then "the base moved on and the branch must be brought up to date" else "the branch conflicts with its base" end))

Merge origin/\($st.baseRefName) into \($st.headRefName) in this worktree — never a rebase — and push the same branch."' <<<"$3"
}

forward_write() { # $1 id, $2 entry JSON, $3 state JSON, $4 by → the brief, its hash and the move in one rewrite (FR-002)
  local n dst h
  n=$(( $(jq '.forwards // [] | length' <<<"$2") + 1 )); dst="$DIR/$1.forward-$n.md"
  rm -f -- "$dst"; forward_brief "$1" "$n" "$2" "$3" > "$dst" || die "ledger forward $1: cannot write the brief $dst"   # never through a link
  h=$(hef_sha256 < "$dst")
  # an answer to an earlier question never steers a merge forward: every recorded answer is consumed here
  jq --argjson st "$3" --argjson n "$n" --arg h "$h" --arg by "$4" '(if $by == "" then null else $by end) as $b
    | .phase = "implement" | .owner = null | .attempts = 0 | .role_attempts = {} | .blocked_on = null
    | (if .answers then .answers |= map(.consumed = true) else . end)
    | .forwards = ((.forwards // []) + [{n: $n, pr_url: .pr.url, forge_url: $st.url, head_sha: $st.headRefOid, head_branch: $st.headRefName,
        base: $st.baseRefName, verdict: $st.verdict, sha256: $h, at: (now | todate), by: $b, consumed: false}])
    | .events = ((.events // []) + [{kind: "forward", at: (now | todate), verdict: $st.verdict, pr_url: .pr.url, head_sha: $st.headRefOid, by: $b}])' <<<"$2" \
    | write_entry "$1" || exit 1
  rm -f "$DIR/$1.lease"; echo "$1 pr → implement (merge forward #$n, $(jq -r .verdict <<<"$3"))"
}

# --- deployed: a release proven by its own commit (FR-007, FR-008; plan Sketch 3, note 17) -------------------------
# A cherry-picked release carries the item's change as a NEW commit, so the item's branch is never an ancestor of
# the environment branch. The proof is the deployed commit itself inside that environment (in_branch, 0/1/3/4).
# Allow-listed for every lane: git decides, not the caller. It refuses an open human:* block because with the final
# environment it performs an advance (note 17), and the human gate is never stepped over.
deployed_check() {   # deployed_check <id> <env> <sha> → the full sha; needs cwd in the entry's repo
  local bm full rc
  bm=$(branches_model) || exit 1
  jq -e --arg e "$2" '.environments | index($e) != null' <<<"$bm" >/dev/null \
    || die "ledger deployed $1: --env $2 is not in the branch model ($(jq -r '.environments | join(", ")' <<<"$bm"))"
  [[ "$3" =~ ^[0-9a-fA-F]{4,40}$ ]] && full=$(git rev-parse --verify -q "$3^{commit}" 2>/dev/null) \
    || die "ledger deployed $1: $3 is not a commit here (git fetch origin first if it was pushed elsewhere)"
  in_branch "$full" "$2" >/dev/null; rc=$?
  case "$rc" in 0) ;; 1) die "ledger deployed $1: commit $full is in neither $2 nor origin/$2 — it is not deployed there" ;;
    *) die "ledger deployed $1: the environment branch '$2' resolves nowhere (no $2, no origin/$2) — git fetch first" ;; esac
  echo "$full"
}

deployed_cmd() {   # deployed <id> --env <env> --commit <sha>
  local id="${1:-}" env="" sha="" e bk full fin ph by to=""
  [ -n "$id" ] || usage; shift
  while [ $# -gt 0 ]; do case "$1" in --env) env="${2:-}"; shift ;; --commit) sha="${2:-}"; shift ;;
    *) die "ledger deployed $id: unexpected '$1'" ;; esac; shift; done
  [ -n "$env" ] && [ -n "$sha" ] || die "ledger deployed $id: both --env <env> and --commit <sha> are required"
  e=$(entry "$id") || exit 1
  [ "$(jq -r '.item_kind // empty' <<<"$e")" != op ] || die "ledger deployed $id: $id is an op — an op has no branch to deploy (code review 2026-10-27)"
  bk=$(jq -r '.blocked_on.kind // empty' <<<"$e")
  [[ "$bk" != human:* ]] || die "ledger deployed $id: blocked on $bk — a person clears it first (ledger.sh unblock $id)"
  is_terminal_entry "$e" && die "ledger deployed $id: the entry is $(jq -r .phase <<<"$e") — a closed item is never deployed"
  cd_entry_repo "$e" || exit 1   # external-board: the entry's repo, its own model and branches
  hef_fetch_origin >/dev/null 2>&1   # no origin (a local repo) is fine: the local branches still answer
  full=$(deployed_check "$id" "$env" "$sha") || exit 1
  fin=$(branches_model | jq -r .final) || exit 1; ph=$(jq -r '.phase // ""' <<<"$e")
  [ "$env" = "$fin" ] && [ "$ph" = merged ] && to=released
  by="${USER:-$(id -un 2>/dev/null)}"
  # A re-recorded env keeps the commit it replaces, in full, on its event (US3 Edge).
  jq --arg e "$env" --arg c "$full" --arg by "${by:-person}" --arg to "$to" '(.deployments[$e].commit // null) as $old
    | .deployments = ((.deployments // {}) + {($e): {commit: $c, at: (now | todate), by: $by}})
    | .events = ((.events // []) + [{kind: "deployed", at: (now | todate), by: $by, note: "\($e) \($c[0:12])", replaces: $old}])
    | if $to == "" then . else .phase = $to end' <<<"$e" | owner_release_on "${to:-none}" | write_entry "$id" || exit 1
  lease_drop_unowned "$id"; echo "$id deployed to $env at ${full:0:12}${to:+ (merged → released)}"
}

# released_by_record <entry JSON> <final env>: 0 when the final env's recorded deployment is still inside it — then
# `advance released` needs no branch ancestry (FR-008: a cherry-picked release carries the change as a new commit).
# Needs cwd in the entry's repo (advance has run cd_entry_repo).
released_by_record() {
  local c; c=$(jq -r --arg e "$2" '.deployments[$e].commit // empty' <<<"$1"); [ -n "$c" ] || return 1
  in_branch "$c" "$2" >/dev/null
}

# where_deployed <entry JSON> <env>: prints "<env>: yes (deployed <sha12>)" when the env's recorded deployment is
# still inside it; non-zero otherwise (the caller falls back to the branch ancestry check).
where_deployed() {
  local c; c=$(jq -r --arg e "$2" '.deployments[$e].commit // empty' <<<"$1"); [ -n "$c" ] || return 1
  in_branch "$c" "$2" >/dev/null || return 1
  echo "$2: yes (deployed ${c:0:12})"
}
