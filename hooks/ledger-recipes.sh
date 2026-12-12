#!/bin/bash
# ledger-recipes.sh — a deploy request's scope built from config (lanes-parity, 9.1): a recipe
# (`orchestrate.deploy.recipes.<env>`), a train (`orchestrate.deploy.trains.<name>`) or a generated merge, for
# `request --recipe/--train/--merge`, with validation and placeholder substitution. SOURCED by ledger.sh behind
# `[ -f ] || die`; never run on its own. Uses ledger.sh's globals and helpers (DIR, ID, E, die, cfgp).
#
# ledger.sh is over the file limit, so the logic lives here and ledger.sh keeps only dispatch and call-site lines.

# --- request <OP-n> --recipe <env> --version <v> [--sha <s>] (US7, FR-014, FR-018; plan Sketch 7) -------------------
# Config only DRAFTS the scope: `.claude/project-status.json` is a file a lane can write, so what makes the run
# trustworthy is the person approving the drafted scope as shown, and the action carrying that scope and its hash —
# an edit to the recipe after approve changes nothing (NR-003). A recipe hangs on an op (note 9): a deploy is not an
# item's phase, and an op is what the orchestrator opens for work that is not an item.
RECIPE_PH_ALLOWED='["{version}", "{sha}", "{env}"]'
recipe_args_ok() { # $1 env, $2 version, $3 sha (may be empty) — they are substituted into commands, so they are narrow
  [[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$ ]] || die "ledger request --recipe: pass the environment name (--recipe <env>, got '$1')"
  [[ "$2" =~ ^[0-9A-Za-z][0-9A-Za-z._+-]{0,63}$ ]] || die "ledger request --recipe $1: --version must be a version like 1.4.2 (letters, digits, . _ + -; got '$2')"
  [ -z "$3" ] || [[ "$3" =~ ^[0-9a-f]{7,40}$ ]] || die "ledger request --recipe $1: --sha must be 7–40 lowercase hex (got '$3')"
}
recipe_get() { # $1 env → the recipe as one JSON line, or die listing the configured environments
  local all r
  all=$(cfgp -c '.orchestrate.deploy.recipes // {} | if type == "object" then . else {} end'); [ -n "$all" ] || all='{}'
  r=$(jq -ce --arg e "$1" '.[$e] // empty' <<<"$all") \
    || die "ledger request --recipe $1: no such recipe in orchestrate.deploy.recipes (configured: $(jq -r 'keys | if length == 0 then "none" else join(", ") end' <<<"$all"))"
  printf '%s\n' "$r"
}
recipe_validate() { # $1 env, $2 recipe JSON, $3 sha — dies naming the unknown placeholder or the empty step
  local bad
  bad=$(jq -r --argjson ok "$RECIPE_PH_ALLOWED" '[.. | strings | scan("\\{[A-Za-z_][A-Za-z0-9_-]*\\}")] - $ok | first // empty' <<<"$2")
  [ -z "$bad" ] || die "ledger request --recipe $1: unknown placeholder $bad (only {version}, {sha} and {env})"
  bad=$(jq -r 'if (.steps | type) != "array" or (.steps | length) == 0 then "the recipe has no steps"
    else .steps | to_entries | map(select((.value | type) != "object" or (.value.title | type) != "string" or (.value.title | length) == 0
      or (.value.commands | type) != "array" or (.value.commands | length) == 0 or (.value.commands | all(type == "string" and length > 0) | not)))
      | first | if . then "step \(.key + 1) (\(.value.title? // "untitled")) is an empty step" else empty end end' <<<"$2")
  [ -z "$bad" ] || die "ledger request --recipe $1: $bad — every step needs a title and at least one command"
  if [ -z "$3" ] && jq -e '[.. | strings | select(contains("{sha}"))] | length > 0' <<<"$2" >/dev/null; then
    die "ledger request --recipe $1: the recipe uses {sha} — pass --sha <commit>"
  fi
}
# A step's commands wait for every step before it (after_step = the previous step; step 1's run at take), so a failed
# version check (FR-017) stops what comes after it, not only the record of it.
recipe_scope() { # $1 env, $2 version, $3 sha → the drafted scope as one JSON line, or die naming the offending command
  local r out bad
  r=$(recipe_get "$1") || exit 1
  recipe_validate "$1" "$r" "$3"
  # shellcheck disable=SC2016  # a jq program: $v, $s and $e are jq variables
  out=$(jq -c --arg v "$2" --arg s "$3" --arg e "$1" 'def sub3: gsub("\\{version\\}"; $v) | gsub("\\{sha\\}"; $s) | gsub("\\{env\\}"; $e);
    {kind: "recipe", repo: null, pr: null, title: "deploy \($e) \($v)", heads: {}, not_covered: [], irreversible: (.irreversible // false),
     steps: [.steps[] | .title + (if .expect then " — expect " + (.expect | sub3) else "" end)],
     commands: [.steps | to_entries[] | .key as $i | .value.commands[] | {cmd: sub3, after_step: (if $i == 0 then null else $i end)}], expects: [.steps[] | if .expect then .expect | sub3 else null end],
     stop_checks: [.steps[] | (.stop_checks // [])[] | sub3]}' <<<"$r") || die "ledger request --recipe $1: the recipe is not valid JSON in the expected shape"
  # FR-018: name the command scope_check would reject, which its own message does not
  bad=$(jq -r "$SCOPE_JQ_DEFS"' .commands[].cmd | select((cmd_ok and merge_ok) | not)' <<<"$out" | head -1)
  [ -z "$bad" ] || die "ledger request --recipe $1: the command '$bad' is refused (no shell or interpreter wrapper, no -c, no hefesto helper, no * in the program name; a gh pr merge is --merge --match-head-commit only)"
  printf '%s\n' "$out"
}
request_recipe() { # globals: ID TO SCOPE RENV RVER RSHA — drafts the scope into a temp file, then the ordinary request
  [ -z "$SCOPE" ] || die "ledger request $ID: --recipe or --scope-file, not both"
  [ -n "$RENV" ] || die "ledger request $ID: --version and --sha go with --recipe <env>"
  [ -n "$RVER" ] || die "ledger request $ID --recipe $RENV: pass --version <v>"
  local e; e=$(entry "$ID") || exit 1
  [ "$(jq -r '.item_kind // empty' <<<"$e")" = op ] || die "ledger request $ID --recipe: a recipe run hangs on an op (ledger.sh op new --title …), and $ID is not an op"
  recipe_args_ok "$RENV" "$RVER" "$RSHA"
  local sc; sc=$(recipe_scope "$RENV" "$RVER" "$RSHA") || exit 1
  scope_tmp "$sc"; request_action
}
scope_tmp() { # $1 a drafted scope → SCOPE names a temp file holding it, removed on exit
  RECIPE_TMP=$(mktemp "${TMPDIR:-/tmp}/hef-recipe.XXXXXX") || die "ledger request $ID: cannot create a temp file"
  trap 'rm -f "$RECIPE_TMP" "${MERGE_STATE_TMP:-}"' EXIT
  printf '%s\n' "$1" > "$RECIPE_TMP"; SCOPE="$RECIPE_TMP"
}

# --- action step on a recipe: the version check (FR-017) ------------------------------------------------------------
# expects[n] set → one line of the evidence (whitespace and CR trimmed) must be exactly it; otherwise the action stops
# here, the approval is used up (so lane-guard grants nothing more), and both values are kept in the outcome.
recipe_expect_check() { # $1 action JSON, $2 step number, $3 evidence file → returns when the step may be recorded
  local want got
  want=$(jq -r --argjson n "$2" 'if .scope.kind == "recipe" and $n >= 1 then (.scope.expects // [])[$n - 1] // empty else empty end' <<<"$1")
  [ -n "$want" ] || return 0
  got=$(tr -d '\r' < "$3" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
  grep -qxF -- "$want" <<<"$got" && return 0
  got=$(grep -m1 -v '^$' <<<"$got" || true)
  jq --argjson n "$2" --arg w "$want" --arg g "$got" --rawfile t "$3" '.status = "stopped"
    | .outcome = {kind: "stopped", step: $n, reason: "step \($n) expected \($w), got \($g)", expected: $w, got: $g, evidence: $t, at: (now | todate)}' <<<"$1" \
    | action_put "$AID" || exit 1
  store_consume "$AID" "stopped at step $2 (expected $want)"
  die "ledger action step $AID $2: expected $want, got ${got:-nothing} — the action is stopped; the orchestrator asks the person again"
}

# --- request <id> --to <lane> --merge (US9, FR-020–FR-023, NR-004; plan Sketch 8, notes 4, 10, 11, 16) ----------------
# The person's **Merge** answer approves a drafted action, so a lane merges through the 9.0 grant path: step 1 is the
# state (read here, by `action step`, never the lane's word — note 11), the checks are granted only once it is
# recorded, and the one gh write is the merge pinned to the head read now, granted only after the last check. GitHub
# refuses `--match-head-commit` on a moved head; `action heads` and step 1 stop the action before it gets that far.
merge_pr_of() { # $1 entry JSON → "<owner/repo> <n> <url>" of the current PR, or die
  local url; url=$(jq -r '.pr.url // empty' <<<"$1")
  [[ "$url" =~ ^https://github\.com/([A-Za-z0-9._-]+/[A-Za-z0-9._-]+)/pull/([0-9]+)$ ]] \
    || die "ledger request $ID --merge: no GitHub PR is recorded (ledger.sh record $ID --pr <url>; got '${url:-none}')"
  printf '%s %s %s\n' "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" "$url"
}
# The caller's prefix names it in a refusal (merge-auto preview has no entry, so ${ID:-}: ledger.sh runs set -u).
merge_checks_get() { # [$1 message prefix] → orchestrate.merge.checks as one JSON line (default []), or die naming the bad entry
  local pre="${1:-ledger request ${ID:-} --merge}" ch bad; ch=$(cfgp -c '.orchestrate.merge.checks // []'); [ -n "$ch" ] || ch='[]'
  jq -e 'type == "array" and all(type == "string" and length > 0)' <<<"$ch" >/dev/null \
    || die "$pre: orchestrate.merge.checks must be a list of commands (got $(head -c 200 <<<"$ch"))"
  bad=$(jq -r '[.. | strings | scan("\\{[A-Za-z_][A-Za-z0-9_-]*\\}")] - ["{repo_path}", "{base}"] | first // empty' <<<"$ch")
  [ -z "$bad" ] || die "$pre: unknown placeholder $bad in orchestrate.merge.checks (only {repo_path} and {base})"
  printf '%s\n' "$ch"
}
merge_repo_ctx() { # $1 entry JSON, [$2 message prefix] → "<repo path>\t<integration branch>" of the entry's repo; a subshell keeps the cwd
  ( pre="${2:-ledger request ${ID:-} --merge}"; cd_entry_repo "$1" || exit 1
    p=$(main_top || git rev-parse --show-toplevel) || die "$pre: not in a git repository"
    p=$(cd "$p" && pwd -P) || die "$pre: cannot enter $p"
    b=$(branches_model | jq -r .integration) || exit 1
    printf '%s\t%s\n' "$p" "$b" )
}
merge_scope() { # $1 entry JSON → the drafted scope as one JSON line: state, checks after step 1, the pinned merge last
  local pr r n url sha ch ctx rp base out bad
  pr=$(merge_pr_of "$1") || exit 1; read -r r n url <<<"$pr"
  gh_present || die "ledger request $ID --merge: gh is not installed — the head cannot be pinned, so no merge is drafted"
  sha=$("$GH" pr view "$n" -R "$r" --json headRefOid -q .headRefOid 2>/dev/null) || die "ledger request $ID --merge: gh cannot read $r#$n — fails closed"
  [[ "$sha" =~ ^[0-9a-f]{40}$ ]] || die "ledger request $ID --merge: gh gave '$sha' as $r#$n's head, not a 40-hex sha"
  ch=$(merge_checks_get) || exit 1; ctx=$(merge_repo_ctx "$1") || exit 1; IFS=$'\t' read -r rp base <<<"$ctx"
  # HEF-67 FR-001, FR-009, FR-011: with checks, {repo_path} is the worktree at the pinned head, never the shared clone
  if [ "$(jq 'length' <<<"$ch")" -gt 0 ]; then merge_checks_name_repo_path "$ch" --merge; rp=$(checkwt_path "$rp" "$sha") || exit 1; fi
  check_path_plain "$rp" "--merge"
  # shellcheck disable=SC2016  # a jq program
  out=$(jq -nc --arg n "$n" --arg r "$r" --arg s "$sha" --arg rp "$rp" --arg b "$base" --arg repo "$(jq -r '.repo // empty' <<<"$1")" --argjson ch "$ch" '
    ($ch | map(gsub("\\{repo_path\\}"; $rp) | gsub("\\{base\\}"; $b))) as $c
    | {kind: "merge", repo: (if $repo == "" then null else $repo end), pr: ($n | tonumber), title: "merge \($r)#\($n)", heads: {"\($r)#\($n)": $s},
       steps: (["state: ledger.sh reads pr-watch.sh state \($n) — mergeable at \($s[0:12]), else the action stops (a conflict, or a branch behind its base, goes back to the build stage)"]
               + ($c | map("check: " + .)) + ["merge \($r)#\($n) with a merge commit pinned to \($s[0:12]), then ledger.sh action done"]),
       commands: (($c | map({cmd: ., after_step: 1})) + [{cmd: "gh pr merge \($n) -R \($r) --merge --match-head-commit \($s)", after_step: (($c | length) + 1)}]),
       expects: [], stop_checks: ["pr-watch.sh state is mergeable", "the head is still \($s)", "every check passes"],
       not_covered: ["any gh write but this merge", "a push"], irreversible: true}')
  bad=$(jq -r "$SCOPE_JQ_DEFS"' .commands[].cmd | select((cmd_ok and merge_ok) | not)' <<<"$out" | head -1)
  [ -z "$bad" ] || die "ledger request $ID --merge: the check '$bad' is refused (no shell or interpreter wrapper, no -c, no hefesto helper, no * in the program name)"
  printf '%s\n' "$out"
}
request_merge() { # globals: ID TO SCOPE RENV RVER RSHA — drafts the merge scope, then the ordinary request
  [ -z "$SCOPE$RENV$RVER$RSHA" ] || die "ledger request $ID: --merge drafts its own scope — not with --scope-file or --recipe"
  local e sc; e=$(entry "$ID") || exit 1
  [ "$(jq -r .phase <<<"$e")" = pr ] || die "ledger request $ID --merge: $ID is $(jq -r .phase <<<"$e") — a merge action is drafted for an entry at pr"
  sc=$(merge_scope "$e") || exit 1
  scope_tmp "$sc"; request_action
}

# FR-022: one merging action per repository, over approved and taken actions. A scope MERGES when it is a merge or a
# train, or carries any `gh pr merge` (a hand-written scope may, since merge_ok admits the pinned form — code review
# of PR B: keying on kind alone let one sit beside a kind-merge action on the same repo). Its repositories are its
# heads' owner/repo plus each merge command's -R/--repo; a merge command with neither names "*", every repository.
# Two pending drafts may exist; only one is ever approved — so the check runs at request and at approve.
# shellcheck disable=SC2016  # a jq program
# GitHub owner/repo names are case-insensitive, so the comparison is too.
MERGE_JQ_DEFS='def mcmds: [.commands[]? | if type == "object" then .cmd else . end | strings | select(startswith("gh pr merge "))];
  def merging: .kind == "merge" or .kind == "train" or (mcmds | length > 0);
  def repos: (((.heads // {}) | keys | map(sub("#[0-9]+$"; ""))) + [mcmds[] | (capture("(^| )(-R|--repo)[ =](?<r>[^ ]+)").r // "*")]) | map(ascii_downcase);
  def overlaps($a; $b): any($a[]; . as $x | any($b[]; . == $x or . == "*" or $x == "*"));'
merge_exclusive() { # $1 scope JSON, $2 own aid (or ""), $3 the command for the message → dies naming the open action
  jq -e "$MERGE_JQ_DEFS"' merging' <<<"$1" >/dev/null 2>&1 || return 0
  local sc="$1" own="$2" what="$3" hit
  set -- "$DIR"/actions/*.json; [ -f "$1" ] || return 0
  hit=$(jq -rs --argjson sc "$sc" --arg own "$own" "$MERGE_JQ_DEFS"' ($sc | repos) as $mine
    | map(select(.aid != $own and (.status == "approved" or .status == "taken") and (.scope | merging)
        and overlaps(.scope | repos; $mine)) | "\(.aid) (\(.status), \(.scope.title))") | join(", ")' "$@") \
    || die "ledger $what: an action in $DIR/actions is not valid JSON — repair or remove it"
  [ -z "$hit" ] || die "ledger $what: $hit is open on the same repository — one merge or train action per repository at a time (FR-022); it ends done or stopped first"
}
scope_fetch() { # $1 action JSON, $2 verb — kinds merge and train: git fetch --prune origin in each repo (note 10), fails closed
  case "$(jq -r '.scope.kind // empty' <<<"$1")" in
    merge) local e; e=$(entry "$(jq -r .entry <<<"$1")") || exit 1
           ( cd_entry_repo "$e" || exit 1; hef_fetch_origin >/dev/null 2>&1 ) \
             || die "ledger action $2 $AID: git fetch --prune origin failed in the entry's repo — the checks would see a stale base, so the action does not go on" ;;
    train) train_fetch "$1" "$2" ;;
  esac
}
# A train's repos are the board names its own steps start with ("<repo>: state — …", train_part): the hashed scope
# names them, so nothing the lane can write picks the repo. Its PATH is read from the board config's repos map, a file
# a lane can write — so the fetch runs as every hefesto git call does, with the program-running keys pinned
# (hef_git_neutral) and the repo's own upload-pack overridden (hef_fetch_origin). Each is fetched before any placement check reads
# origin/<base> (T022 verifier, 2026-10-27: without it a train compared against whatever the clone last fetched).
train_fetch() { # $1 action JSON, $2 verb
  local nm p
  while IFS= read -r nm; do
    p=$(jq -r --arg n "$nm" '.repos[$n] // empty' <<<"$BCTX")
    [ -n "$p" ] || die "ledger action $2 $AID: the train names repo '$nm', which the board does not feed ($(repo_names)) — the action does not go on"
    ( cd "$p" && hef_fetch_origin >/dev/null 2>&1 ) \
      || die "ledger action $2 $AID: git fetch --prune origin failed in $nm ($p) — its checks would see a stale base, so the action does not go on"
  done < <(checkwt_train_names "$1")   # one jq, shared with the merge check worktrees' not-fetched check (HEF-67 R10)
}
merge_stop() { # $1 action JSON, $2 step, $3 reason, $4 evidence — the action stops and its approval is used up
  jq --argjson n "$2" --arg r "$3" --arg t "$4" '.status = "stopped" | .outcome = {kind: "stopped", step: $n, reason: $r, evidence: $t, at: (now | todate)}' <<<"$1" \
    | action_put "$AID" || exit 1
  store_consume "$AID" "stopped at step $2 ($3)"
  checkwt_drop_action "$1"   # HEF-67 FR-004: a stopped merge keeps no check worktree
  merge_stop_event "$1" "$AID stopped at step $2: $3"
}
# FR-023: a stopped merge returns its entry to human:merge WITH the evidence — the entry, not only the action, says why
# ("head moved from <a> to <b>"), so the next form shows it.
merge_stop_event() { # $1 action JSON, $2 note — kind merge only
  [ "$(jq -r '.scope.kind // empty' <<<"$1")" = merge ] || return 0
  local id e; id=$(jq -r .entry <<<"$1"); e=$(entry "$id") || exit 1
  jq --arg n "${2:0:500}" '.events = ((.events // []) + [{kind: "merge-stopped", at: (now | todate), by: "ledger", note: $n}])' <<<"$e" \
    | write_entry "$id" || exit 1
}
merge_block_ok() { # $1 action JSON, $2 verb, $3 the --block value — only `action stop --block conflict` on a merge action
  [ -n "$3" ] || return 0
  [ "$2" = stop ] && [ "$3" = conflict ] && [ "$(jq -r '.scope.kind // empty' <<<"$1")" = merge ] \
    || die "ledger action $2 $AID: --block takes only conflict, on action stop of a merge action (got '$3')"
}
# Step 1 of a merge action is not the lane's report: this reads `pr-watch.sh state` and records only `mergeable` at
# the pinned head. `pending` (checks running) records nothing and leaves the action taken, for a later try.
merge_state_step() { # $1 action JSON, $2 step, $3 the lane's file — sets the caller's f (dynamic scope) to the state read
  [ "$2" -eq 1 ] && [ "$(jq -r '.scope.kind // empty' <<<"$1")" = merge ] || return 0
  local e url want st v head ms ck fw
  e=$(entry "$(jq -r .entry <<<"$1")") || exit 1; url=$(jq -r '.pr.url // empty' <<<"$e")
  want=$(jq -r '.scope.heads | to_entries[0].value // empty' <<<"$1")
  st=$(cd_entry_repo "$e" && bash "$HERE/pr-watch.sh" state "$url" 2>&1) || die "ledger action step $AID 1: pr-watch.sh state $url failed — nothing recorded: $(tail -1 <<<"$st")"
  v=$(jq -r '.verdict // empty' <<<"$st" 2>/dev/null); head=$(jq -r '.headRefOid // empty' <<<"$st" 2>/dev/null)
  if [ "$head" != "$want" ]; then
    merge_stop "$1" 1 "head moved from $want to ${head:-unknown}" "$st"
    die "ledger action step $AID 1: head moved from $want to ${head:-unknown} ($url) — the action is stopped before the merge"
  fi
  # FR-023: CLEAN (or HAS_HOOKS, CLEAN with hooks) and green. pr-watch.sh now reports BEHIND as its own verdict
  # `behind` (merge-forward FR-001); the BEHIND remap below stays for a mergeable read — behind its base is routed back
  # to the builder like a conflict (T021 verifier).
  ms=$(jq -r '.mergeStateStatus // empty' <<<"$st" 2>/dev/null); ck=$(jq -r '.checks // empty' <<<"$st" 2>/dev/null)
  if [ "$v" = mergeable ]; then
    case "$ms" in BEHIND) v=behind ;; CLEAN|HAS_HOOKS) [ "$ck" = pass ] || v="checks $ck" ;; *) v="state ${ms:-unknown}" ;; esac
  fi
  case "$v" in
    mergeable) MERGE_STATE_TMP=$(mktemp "${TMPDIR:-/tmp}/hef-state.XXXXXX") || die "ledger action step $AID 1: cannot create a temp file"
               trap 'rm -f "${RECIPE_TMP:-}" "$MERGE_STATE_TMP"' EXIT
               printf 'pr-watch.sh state: mergeable at %s\n%s\n' "$head" "$st" > "$MERGE_STATE_TMP"
               # shellcheck disable=SC2034  # f is action_cmd's local: the step records this file, not the lane's
               f="$MERGE_STATE_TMP" ;;
    pending) die "ledger action step $AID 1: $url is pending (checks running) — nothing recorded; try step 1 again later" ;;
    *) merge_stop "$1" 1 "pr-watch.sh state is ${v:-unreadable}, not mergeable" "$st"; fw=""
       # merge-forward FR-007: back to the build stage — after merge_stop (the stopped action no longer refuses it), in a
       # subshell so a refusal (forward_cmd dies) is a note in the stop message, never the verb's end (D14)
       case "$v" in conflict|behind) if fw=$( (forward_cmd "$(jq -r .entry <<<"$1")" --verdict "$v") 2>&1 ); then fw="; $fw"; else fw="; forward refused: $fw"; fi ;; esac
       die "ledger action step $AID 1: $url is ${v:-unreadable}, not mergeable — the action is stopped before the merge$fw" ;;
  esac
}
# FR-021, note 4: done records the merge through the ONE evidence check, with the PR's merge commit from gh, then
# clears human:merge and advances to merged (advance re-checks the evidence and the earlier PRs' stamps).
merge_done() { # $1 action JSON — returns when the merge is recorded; dies (the action stays taken) without evidence
  [ "$(jq -r '.scope.kind // empty' <<<"$1")" != train ] || { train_done "$1"; return 0; }   # US8: per head, no phase moves
  [ "$(jq -r '.scope.kind // empty' <<<"$1")" = merge ] || return 0
  local id e url bk fact st oid via sha
  id=$(jq -r .entry <<<"$1"); e=$(entry "$id") || exit 1; url=$(jq -r '.pr.url // empty' <<<"$e"); bk=$(jq -r '.blocked_on.kind // empty' <<<"$e")
  [ -z "$bk" ] || [ "$bk" = human:merge ] || die "ledger action done $AID: $id is blocked on $bk — not a merge to record"
  fact=$(gh_pr_fact "$url") || die "ledger action done $AID: gh cannot read $url — the merge is never recorded unchecked; retry"
  read -r st _ oid <<<"$fact"
  [ "$st" = MERGED ] && [ "$oid" != - ] || die "ledger action done $AID: $url is $st (merge commit $oid), not merged — the action stays taken"
  via=$(cd_entry_repo "$e" && { hef_fetch_origin >/dev/null 2>&1; merge_evidence "$e" "$oid" recorded; }) \
    || die "ledger action done $AID: no merge evidence for $url (see above) — the action stays taken"
  read -r _ sha _ <<<"$via"
  jq --arg m "$sha" '.blocked_on = null | .pr.merge_sha = $m | del(.pr.merge_unverified)' <<<"$e" | pr_stamp_merged commit "$sha" false | write_entry "$id" || exit 1
  bash "$0" advance "$id" merged >/dev/null || die "ledger action done $AID: $id is stamped and unblocked, but advance to merged failed (see above)"
}

# --- request <OP-n> --to <lane> --train <name> --env <env> --pr <repo>=<n> … (US8, FR-019; plan Sketch 13, 14) -------
# One action promotes several repos in the train's order. Per repo: a state step, one step per merge check
# ({repo_path} = the board's path, {base} = the env, checked against `branches --repo`), then the merge pinned to the
# head read now. Every command waits for its step (after_step), and a train's steps are recorded in order, so a
# repo's merge is never granted before every earlier repo's steps — an earlier failure stops the later repos.
# Each step's text starts with "<board repo>: ", which `done` reads back: the steps are covered by the action hash.
train_repos_get() { # $1 train name → the board repo names in order, one per line, or die listing the trains
  local all t
  all=$(cfgp -c '.orchestrate.deploy.trains // {} | if type == "object" then . else {} end'); [ -n "$all" ] || all='{}'
  t=$(jq -ce --arg n "$1" '.[$n] // empty' <<<"$all") \
    || die "ledger request $ID --train $1: no such train in orchestrate.deploy.trains (configured: $(jq -r 'keys | if length == 0 then "none" else join(", ") end' <<<"$all"))"
  jq -re '(.order // .repos) | if type == "array" and length > 0 and all(type == "string" and test("^[a-z0-9_-]+$")) then .[] else error("x") end' <<<"$t" 2>/dev/null \
    || die "ledger request $ID --train $1: .order (or .repos) must be a non-empty list of board repo names (got $(head -c 200 <<<"$t"))"
}
train_pr_for() { # $1 board repo, $2 the --pr list ("<repo>=<n> …") → the PR number, or die naming the repo
  local p; for p in $2; do [ "${p%%=*}" != "$1" ] || { printf '%s\n' "${p#*=}"; return 0; }; done
  die "ledger request $ID --train $RTRAIN: no PR for $1 — pass --pr $1=<n> for every repo of the train"
}
train_prs_ok() { # $1 the train's repos (lines), $2 the --pr list → dies on a malformed --pr, a repeated one, or one outside the train
  local p seen=""; for p in $2; do
    [[ "$p" =~ ^[a-z0-9_-]+=[1-9][0-9]*$ ]] || die "ledger request $ID --train $RTRAIN: --pr takes <repo>=<PR number> (got '$p')"
    grep -qxF -- "${p%%=*}" <<<"$1" || die "ledger request $ID --train $RTRAIN: --pr ${p%%=*} names a repo outside the train ($(paste -sd, - <<<"$1" | sed 's/,/, /g'))"
    case " $seen " in *" ${p%%=*} "*) die "ledger request $ID --train $RTRAIN: --pr ${p%%=*} is given twice — one PR per repo" ;; esac
    seen="$seen ${p%%=*}"
  done
}
train_repo_head() { # $1 board repo, $2 PR number, $3 env → "<path>\t<owner/repo>\t<head sha>", or die naming what is wrong
  local p bm fact url sha base r
  p=$(jq -r --arg n "$1" '.repos[$n] // empty' <<<"$BCTX")
  [ -n "$p" ] || die "ledger request $ID --train $RTRAIN: repo $1 is not in the board's repos ($(repo_names | sed 's/^$/none/'))"
  bm=$(branches_cli --repo "$1") || die "ledger request $ID --train $RTRAIN: ledger.sh branches --repo $1 failed (see above)"
  jq -e --arg e "$3" '.environments | index($e) != null' <<<"$bm" >/dev/null \
    || die "ledger request $ID --train $RTRAIN: --env $3 is not in $1's branch model ($(jq -r '.environments | join(", ")' <<<"$bm"))"
  fact=$(cd "$p" && "$GH" pr view "$2" --json url,headRefOid,baseRefName -q '"\(.url) \(.headRefOid) \(.baseRefName)"' 2>/dev/null) || die "ledger request $ID --train $RTRAIN: gh cannot read $1's PR #$2 — fails closed"
  read -r url sha base <<<"$fact"
  # the checks compare against origin/<env> and done accepts the merge in the PR's own base, so a PR into another
  # branch would be approved as a promotion to <env> and merged elsewhere (code review of PR B)
  [ "$base" = "$3" ] || die "ledger request $ID --train $RTRAIN: $1's PR #$2 targets '$base', not $3 — a train to $3 merges PRs into $3"
  [[ "$url" =~ ^https://github\.com/([A-Za-z0-9._-]+/[A-Za-z0-9._-]+)/pull/$2$ ]] || die "ledger request $ID --train $RTRAIN: gh gave '$url' for $1's PR #$2, not a GitHub PR URL"
  r="${BASH_REMATCH[1]}"
  [[ "$sha" =~ ^[0-9a-f]{40}$ ]] || die "ledger request $ID --train $RTRAIN: gh gave '$sha' as $1's PR #$2 head, not a 40-hex sha"
  printf '%s\t%s\t%s\n' "$p" "$r" "$sha"
}
# {repo_path} lands inside a granted command pattern, where a space would split it and a * would widen the grant
# (lane-guard's glob_re), so a path outside this class is refused at request, never escaped into a pattern.
check_path_plain() { # $1 repo path, $2 the request flag → returns, or dies naming the path
  [[ "$1" =~ ^[A-Za-z0-9._/~+@-]+$ ]] || die "ledger request $ID $2: the repo path '$1' has a character a granted command cannot carry (letters, digits, . _ / ~ + @ - only)"
}
train_part() { # $1 scope so far, $2 board repo, $3 PR n, $4 env, $5 checks JSON → the scope with this repo's steps appended
  local h p r sha; h=$(train_repo_head "$2" "$3" "$4") || exit 1; IFS=$'\t' read -r p r sha <<<"$h"
  check_path_plain "$p" "--train"
  [ "$(jq 'length' <<<"$5")" = 0 ] || { p=$(checkwt_path "$p" "$sha") || exit 1; check_path_plain "$p" "--train"; }   # HEF-67 FR-001
  # shellcheck disable=SC2016  # a jq program
  jq -c --arg nm "$2" --arg n "$3" --arg r "$r" --arg s "$sha" --arg rp "$p" --arg b "$4" --argjson ch "$5" '
    ($ch | map(gsub("\\{repo_path\\}"; $rp) | gsub("\\{base\\}"; $b))) as $c | (.steps | length + 1) as $st
    | .heads += {"\($r)#\($n)": $s}
    | .steps += ["\($nm): state — pr-watch.sh state https://github.com/\($r)/pull/\($n) is mergeable at \($s[0:12]), else stop the action"]
               + ($c | map("\($nm): check — " + .)) + ["\($nm): merge \($r)#\($n) with a merge commit pinned to \($s[0:12])"]
    | .commands += ($c | map({cmd: ., after_step: $st})) + [{cmd: "gh pr merge \($n) -R \($r) --merge --match-head-commit \($s)", after_step: ($st + ($c | length))}]' <<<"$1"
}
train_scope() { # $1 train, $2 env, $3 the --pr list → the drafted scope as one JSON line, or die naming the offender
  local repos ch out nm n bad
  repos=$(train_repos_get "$1") || exit 1; train_prs_ok "$repos" "$3"
  [[ "$2" =~ ^[A-Za-z0-9._][A-Za-z0-9._/-]{0,63}$ ]] || die "ledger request $ID --train $1: --env must be a branch name of the repos' model (got '$2')"
  gh_present || die "ledger request $ID --train $1: gh is not installed — the heads cannot be pinned, so no train is drafted"
  ch=$(merge_checks_get) || exit 1; merge_checks_name_repo_path "$ch" "--train $1"   # HEF-67 FR-011
  out=$(jq -nc --arg t "$1" --arg e "$2" '{kind: "train", repo: null, pr: null, title: "promote \($t) to \($e)", heads: {}, steps: [], commands: [], expects: [],
    stop_checks: ["each repo is mergeable before its own merge", "the heads are unchanged", "every check passes", "a failed repo stops the train before the next"],
    not_covered: ["any gh write but these merges", "a push", "an item phase: items reach released through deployed"], irreversible: true}')
  while IFS= read -r nm; do n=$(train_pr_for "$nm" "$3") || exit 1; out=$(train_part "$out" "$nm" "$n" "$2" "$ch") || exit 1; done <<<"$repos"
  bad=$(jq -r "$SCOPE_JQ_DEFS"' .commands[].cmd | select((cmd_ok and merge_ok) | not)' <<<"$out" | head -1)
  [ -z "$bad" ] || die "ledger request $ID --train $1: the check '$bad' is refused (no shell or interpreter wrapper, no -c, no hefesto helper, no * in the program name)"
  printf '%s\n' "$out"
}
request_train() { # globals: ID TO SCOPE RENV RVER RSHA RTRAIN RTENV RPRS — drafts the train scope, then the ordinary request
  [ -z "$SCOPE$RENV$RVER$RSHA" ] || die "ledger request $ID: --train drafts its own scope — not with --scope-file or --recipe"
  [ -n "$RTRAIN" ] && [ -n "$RTENV" ] || die "ledger request $ID: a train is --train <name> --env <env> --pr <repo>=<n> …"
  local e sc; e=$(entry "$ID") || exit 1
  [ "$(jq -r '.item_kind // empty' <<<"$e")" = op ] || die "ledger request $ID --train: a train hangs on an op (ledger.sh op new --title …), and $ID is not an op"
  sc=$(train_scope "$RTRAIN" "$RTENV" "$RPRS") || exit 1
  scope_tmp "$sc"; request_action
}

# action step on any action whose commands wait for a step (after_step: merge, train): steps are recorded in order
# (Sketch 13), which is what makes after_step an ordering. A merge recorded out of order would skip step 1, the
# ledger's own state read (FR-023), a recipe out of order would run past its version check (FR-017); a pre-9.1 action
# (bare strings) and a one-step recipe keep any order.
step_order() { # $1 action JSON, $2 step → returns when the step may be recorded, or dies naming the missing one
  jq -e '[.scope.commands[]? | objects | .after_step | numbers] | length > 0' <<<"$1" >/dev/null || return 0
  local kind; kind=$(jq -r '.scope.kind // "action"' <<<"$1")
  local miss; miss=$(jq -r --argjson n "$2" '[.steps_done[]?.n] as $d | if $n < 1 or $n > (.scope.steps | length) then "range"
    else [range(1; $n) | select(. as $k | $d | index($k) | not)] | first // empty end' <<<"$1")
  [ "$miss" != range ] || die "ledger action step $AID $2: the $kind has steps 1..$(jq -r '.scope.steps | length' <<<"$1")"
  [ -z "$miss" ] || die "ledger action step $AID $2: a $kind records its steps in order — step $miss is not recorded yet"
}

# done (kind train, note 19): every head, in its own repo after a fetch, through pr_merge_evidence. No unverified path
# and no item phase moves: items reach released through `deployed`, a fact about a commit, not about the train.
train_heads() { # $1 action JSON → "<board repo>\t<n>\t<owner/repo>\t<pinned sha>" per merge command, in order
  jq -re '.scope as $s | [$s.commands[] | if type == "string" then {cmd: ., after_step: null} else . end | select(.cmd | startswith("gh pr merge "))
    | (.cmd | capture("^gh pr merge (?<n>[0-9]+) -R (?<r>[^ ]+) --merge --match-head-commit (?<s>[0-9a-f]{40})$")) as $m
    | ($s.steps[.after_step] | capture("^(?<nm>[a-z0-9_-]+): merge ").nm) as $nm | "\($nm)\t\($m.n)\t\($m.r)\t\($m.s)"] | if length == 0 then error("none") else .[] end' <<<"$1" 2>/dev/null
}
pr_merge_evidence() { # $1 board repo, $2 owner/repo, $3 PR n, $4 pinned sha → prints the proof, or dies naming what is missing
  local p fact st head base oid rc
  p=$(jq -r --arg n "$1" '.repos[$n] // empty' <<<"$BCTX"); [ -n "$p" ] || die "ledger action done $AID: repo $1 is not in the board's repos ($(repo_names))"
  fact=$("$GH" pr view "$3" -R "$2" --json state,mergeCommit,baseRefName,headRefOid -q '"\(.state) \(.headRefOid) \(.baseRefName) \(.mergeCommit.oid // "-")"' 2>/dev/null) \
    || die "ledger action done $AID: gh cannot read $2#$3 — a train's merge is never recorded unchecked; retry"
  read -r st head base oid <<<"$fact"
  [ "$st" = MERGED ] || die "ledger action done $AID: $2#$3 is $st, not merged — the action stays taken"
  [ "$head" = "$4" ] || die "ledger action done $AID: $2#$3 merged head $head, the approval pinned $4 — the action stays taken"
  [[ "$oid" =~ ^[0-9a-f]{7,40}$ ]] && [[ "$base" =~ ^[A-Za-z0-9._][A-Za-z0-9._/-]*$ ]] || die "ledger action done $AID: $2#$3 reports no merge commit or base ('$oid', '$base')"
  ( cd "$p" && hef_fetch_origin ) >/dev/null 2>&1 || die "ledger action done $AID: git fetch --prune origin failed in $1 ($p) — the evidence would be stale"
  rc=$(cd "$p" && { in_branch "$oid" "$base" >/dev/null; echo $?; })
  case "$rc" in
    0) echo "$2#$3 merged into $base at ${oid:0:12} (head ${4:0:12})" ;;
    1) die "ledger action done $AID: $2#$3's merge commit $oid is not in its base $base (nor origin/$base) — the action stays taken" ;;
    3) die "ledger action done $AID: $2#$3's merge commit $oid is not in $1's clone after a fetch" ;;
    *) die "ledger action done $AID: $2#$3's base $base resolves nowhere in $1 (no $base, no origin/$base)" ;;
  esac
}
train_done() { # $1 action JSON — returns when every head is merged into its PR's base; dies otherwise (the action stays taken)
  gh_present || die "ledger action done $AID: gh is not installed — a train's merges cannot be checked, so done is refused (no unverified path)"
  local hs nm n r sha
  hs=$(train_heads "$1") || die "ledger action done $AID: the train's scope names no pinned merge — not a train this ledger drafted"
  while IFS=$'\t' read -r nm n r sha; do pr_merge_evidence "$nm" "$r" "$n" "$sha" || exit 1; done <<<"$hs"
}

# --- merge check worktrees (HEF-67) -----------------------------------------------------------------------------------
# A merge check reads {repo_path}. Bound to the shared clone, it judged whatever the clone had checked out, never the
# PR (a clone 255 commits behind failed a correct PR; after a fast-forward it compared the base with itself). So every
# merge check runs in a DETACHED worktree at the PR's pinned head, under <git-common-dir>/hefesto-checks/ — outside the
# clone's working tree, so its branch, index and files never change (FR-008). <sha40> for a lane merge or train (the
# path is bound at request, inside the hashed scope), auto-<sha40>-<pid> for auto-merge (bound at run time). Only that
# directory is ever removed from, and only entries named in those two shapes that are not links (plan fix 1).
checkwt_root() { # $1 repo dir → <common>/hefesto-checks (may not exist yet); rc 1 with the reason on stdout
  local c r; c=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) && c=$(cd "$c" && pwd -P) \
    || { echo "$1 is not a git repository"; return 1; }
  # a dangling link is not "absent": `[ -L ]` sends it to the refusal (mutant M13)
  r="$c/hefesto-checks"; [ -e "$r" ] || [ -L "$r" ] || { echo "$r"; return 0; }
  # $c is physical, so the physical-path comparison is the link refusal for a link to a folder (mutant M14); a
  # separate `[ ! -L ]` here could never be the guard that decides, so it is not kept (HEF-67 review round 4)
  [ -d "$r" ] && [ "$(cd "$r" && pwd -P)" = "$r" ] || { echo "$r is not hefesto's own directory (a link, or not a directory)"; return 1; }
  echo "$r"
}
checkwt_path() { # $1 repo dir, $2 sha40, [$3 auto] → the worktree path; dies naming the repo and why (never an empty path)
  local r; r=$(checkwt_root "$1") || die "merge check worktree: cannot place one in $1: $r"
  if [ "${3:-}" = auto ]; then echo "$r/auto-$2-$$"; else echo "$r/$2"; fi
}
checkwt_name_ok() { [[ "$1" =~ ^([0-9a-f]{40}|auto-[0-9a-f]{40}-[0-9]+)$ ]]; }
checkwt_re() { sed 's/[.+]/\\&/g' <<<"$1"; }   # a check_path_plain path, escaped for grep -E
# The ONE sanitiser for every git stderr this section relays (the HEF-59 round-3 lesson): last non-blank line, no
# control characters, at most 300 characters (FR-005, SC-022).
checkwt_reason_text() { local l; l=$(sed '/^[[:space:]]*$/d' <<<"$1" | tail -n 1 | tr -d '[:cntrl:]'); printf '%s\n' "${l:0:300}"; }
checkwt_bounded() { # $1 repo dir, $2 git subcommand, args… → one git call under the 300 s bound; prints the reason on failure
  local d="$1" out rc s; shift; s="$1"; [ "$s" != -c ] || s="$3"   # s: the subcommand, past one leading -c key=value
  out=$("$AM_TIMEOUT" 300 git -C "$d" "$@" 2>&1 >/dev/null); rc=$?
  [ "$rc" = 0 ] && return 0
  [ "$rc" = 124 ] && { echo "git $s timed out after 300 s"; return 1; }
  echo "${out:-git $s failed (exit $rc)}"; return 1                       # callers pass it through checkwt_reason_text
}
# FR-016: the checkout writes PR content outside the sandbox. Hooks are neutralised process-wide (ledger.sh runs
# hef_git_neutral); a filter driver cannot be pinned by key (its name is free), so one in the clone's LOCAL config,
# includes followed, refuses — the PR's .gitattributes could select it. The person's global config is left alone.
# The repository's WORKTREE scope counts as local: with extensions.worktreeConfig, `worktree add` copies the clone's
# config.worktree into the new tree, and `config --local` never reads it (HEF-67 review round 3: such a smudge ran).
checkwt_filters_found() { # $1 dir (the clone, or a check tree) → 0 when none; else prints the key (or the read error), rc 1
  local out rc k; out=$(git -C "$1" config --show-scope --includes --get-regexp '^filter\..*\.(smudge|process)$' 2>&1); rc=$?
  [ "$rc" -le 1 ] || { echo "cannot read the clone's config in $1: $(checkwt_reason_text "$out")"; return 1; }
  k=$(grep -E '^(local|worktree)[[:space:]]' <<<"$out" | head -n 1 | cut -f2 | cut -d' ' -f1); [ -z "$k" ] && return 0
  echo "the clone's local config defines $k — a PR's .gitattributes could run it outside the sandbox; move it to your global config or remove it"; return 1
}
checkwt_filters_refuse() { local w; w=$(checkwt_filters_found "$1") || die "$w"; }   # $1 repo dir → returns, or dies naming the key
checkwt_commit_ensure() { # $1 repo dir, $2 sha40, $3 PR n → 0 when the commit is local (fetching refs/pull/<n>/head if not)
  git -C "$1" cat-file -e "$2^{commit}" 2>/dev/null && return 0
  [[ "$3" =~ ^[0-9]+$ ]] || { echo "the PR number '$(checkwt_reason_text "$3")' is not a number — refs/pull/<n>/head is not fetched"; return 1; }
  checkwt_bounded "$1" fetch --upload-pack=git-upload-pack origin "refs/pull/$3/head" || return 1
  git -C "$1" cat-file -e "$2^{commit}" 2>/dev/null || { echo "the PR ref refs/pull/$3/head does not carry $2"; return 1; }
}
# The tree is registered with no checkout first: an [includeIf "gitdir:…"] matches the TREE's gitdir, never the
# clone's, so the clone-side filter read misses it (HEF-67 review F1: a smudge under gitdir:**/worktrees/** ran at
# `worktree add`). The filter read is repeated from inside the tree, then the files are written.
checkwt_add_verify() { # $1 repo dir, $2 sha40, $3 path → 0 when the worktree is at exactly the pinned sha (FR-003)
  checkwt_bounded "$1" worktree add --no-checkout --detach "$3" "$2" || return 1
  [ "$(git -C "$3" rev-parse HEAD 2>/dev/null)" = "$2" ] || { echo "the worktree's HEAD is not the pinned head $2"; return 1; }
  checkwt_filters_found "$3" || return 1
  # a PR's symlink is written as a plain file holding its target: a CHANGELOG.md -> ../../../CHANGELOG.md would
  # otherwise read the shared clone's file, which sits three levels up from the tree (HEF-67 review round 3)
  checkwt_bounded "$3" -c core.symlinks=false reset -q --hard "$2" || return 1
  # …and marked skip-worktree in the tree's own index, so a check's `git diff HEAD` or `git status` (which runs without
  # that -c) still sees the pinned head, not a typechange (HEF-67 review round 4: diff HEAD exited 1)
  checkwt_links_unchanged "$3"
}
checkwt_links_unchanged() { # $1 tree → every symlink entry of its index marked skip-worktree; prints the reason on failure
  local e l=(); while IFS= read -r -d '' e; do [ "${e%% *}" != 120000 ] || l+=("${e#*$'\t'}"); done < <(git -C "$1" ls-files -s -z)
  [ "${#l[@]}" -gt 0 ] || return 0
  printf '%s\0' "${l[@]}" | git -C "$1" update-index -z --skip-worktree --stdin >/dev/null 2>&1 || { echo "cannot mark the PR's symlinks in $1"; return 1; }
}
checkwt_make() { # $1 repo dir, $2 sha40, $3 PR n, $4 path → 0, or dies with the reason and nothing left behind (FR-005)
  local why r; r=$(checkwt_root "$1") || die "$(checkwt_reason_text "$r")"
  checkwt_filters_refuse "$1"
  # a leftover of the same head — also one whose folder is gone: its stale entry would refuse the add (review F6)
  checkwt_sweep "$1"; checkwt_drop "$1" "$4"
  [ ! -e "$4" ] && [ ! -L "$4" ] && [ "${4%/*}" = "$r" ] && mkdir -p "$r" || die "$4 exists and cannot be cleared"
  why=$(checkwt_commit_ensure "$1" "$2" "$3") && why=$(checkwt_add_verify "$1" "$2" "$4") && return 0
  checkwt_drop "$1" "$4"; die "$(checkwt_reason_text "$why")"
}
checkwt_drop() { # $1 repo dir, $2 path — cleanup: never fails the caller, never acts outside the root
  local r; r=$(checkwt_root "$1") || { echo "merge check worktree: refusing to remove $2: $r" >&2; return 0; }
  [ "${2%/*}" = "$r" ] && checkwt_name_ok "${2##*/}" && [ ! -L "$2" ] || { echo "merge check worktree: refusing to remove $2" >&2; return 0; }
  # a locked tree survives `remove --force`, and its stale entry refuses every later `worktree add` of the
  # same head — so it is unlocked first (HEF-67 review: two retries both died on a locked check tree)
  git -C "$1" worktree unlock "$2" >/dev/null 2>&1
  git -C "$1" worktree remove --force "$2" >/dev/null 2>&1; rm -rf -- "$2"; checkwt_forget "${r%/*}" "$2"; return 0
}
# `git worktree prune` is never run: it would also drop the entry of a person's worktree whose folder is on an
# unmounted disk (HEF-67 review round 3, FR-007) — only the entry whose gitdir points into this tree goes
checkwt_forget() { # $1 common dir, $2 check tree path
  local a; for a in "$1"/worktrees/*/gitdir; do [ -f "$a" ] && [ "$(cat "$a")" = "$2/.git" ] || continue
    a="${a%/gitdir}"; [ -L "$a" ] || rm -rf -- "$a"; done
}
checkwt_open_heads() { # → the pinned shas of approved and taken actions, one per line; non-zero when any action file is unreadable
  # EVERY board's ledger, not this one's: a clone in two boards' repos shares one hefesto-checks, and the other
  # board's taken tree is no orphan (HEF-67 review round 4)
  local a f=(); set -- "$(ledger_home)"/*/actions/*.json "$DIR"/actions/*.json
  for a in "$@"; do [ -f "$a" ] && f+=("$a"); done; [ "${#f[@]}" -gt 0 ] || return 0; set -- "${f[@]}"
  jq -rs '.[] | select(.status == "approved" or .status == "taken") | (.scope.heads // {})[]' "$@" 2>/dev/null
}
checkwt_sweep() { # $1 repo dir — FR-007: drops every check worktree no open action and no live auto-merge owns
  local r d n own; r=$(checkwt_root "$1") || return 0; [ -d "$r" ] || return 0
  # a failed owner read removes NOTHING: an empty list read as "no owners" would drop every open action's tree (SC-015)
  own=$(checkwt_open_heads) || { echo "merge check worktree: the open actions cannot be read — nothing swept" >&2; return 0; }
  for d in "$r"/*; do [ -e "$d" ] || [ -L "$d" ] || continue; n="${d##*/}"; checkwt_name_ok "$n" && [ ! -L "$d" ] || continue
    case "$n" in auto-*) kill -0 "${n##*-}" 2>/dev/null && continue ;; *) grep -qxF -- "$n" <<<"$own" && continue ;; esac
    checkwt_drop "$1" "$d"; done
}
checkwt_drop_list() { local d p; while IFS=$'\t' read -r d p; do [ -z "$p" ] || checkwt_drop "$d" "$p"; done <<<"$1"; }   # "dir\tpath" lines
# A train's repos are the board names its own steps start with — the jq train_fetch reads (one copy, R10).
checkwt_train_names() { jq -r '.scope.steps[] | capture("^(?<n>[a-z0-9_-]+): state — ").n' <<<"$1"; }
checkwt_train_match() { # $1 "owner/repo#n" → "<board name>\t<path>" of the ONE board repo whose origin matches, or dies (R10)
  local want n p hits="" c; want=$(tr '[:upper:]' '[:lower:]' <<<"${1%%#*}")
  while IFS=$'\t' read -r n p; do [ -n "$n" ] || continue
    [ "$(am_origin_of "$p" 2>/dev/null)" = "$want" ] && hits="$hits$n"$'\t'"$p"$'\n'
  done < <(jq -r '.repos // {} | to_entries[] | "\(.key)\t\(.value)"' <<<"$BCTX")
  c=$(grep -c . <<<"$hits"); [ "$c" = 1 ] || die "ledger action $AID: train head $1 matches $c board repos by origin (need exactly one; board: $(repo_names)) — $(checkwt_way_out "$CHECKWT_ACTION")"
  printf '%s' "$hits"
}
checkwt_repo_dir() { # $1 action, $2 "owner/repo#n" → the repo dir: a merge's entry repo (as merge_scope binds it), a train's match
  local m
  if [ "$(jq -r .scope.kind <<<"$1")" = train ]; then m=$(checkwt_train_match "$2") || exit 1; cut -f2 <<<"$m"; return 0; fi
  m=$(entry "$(jq -r .entry <<<"$1")") || exit 1; m=$(merge_repo_ctx "$m" "ledger action $AID") || exit 1; cut -f1 <<<"$m"
}
checkwt_fetched_ok() { # $1 action, $2 head → true for a merge; for a train, when train_fetch fetched that head's repo (R10)
  [ "$(jq -r .scope.kind <<<"$1")" = train ] || return 0
  local m; m=$(checkwt_train_match "$2") || exit 1; grep -qxF -- "$(cut -f1 <<<"$m")" <<<"$(checkwt_train_names "$1")"
}
checkwt_way_out() { # $1 action → the replacement-draft sentence of a take refusal that cannot be retried (R11)
  local id; id=$(jq -r .entry <<<"$1")
  if [ "$(jq -r .scope.kind <<<"$1")" = train ]; then echo "if it cannot be retried, draft a replacement: ledger.sh request $id --train <name> --env <env> --pr <repo>=<n> … --supersedes $AID"
  else echo "if it cannot be retried, draft a replacement: ledger.sh request $id --merge --supersedes $AID"; fi
}
checkwt_action_cmds() { jq -r '.scope.commands[]? | if type == "object" then .cmd else . end | strings | select(startswith("gh pr merge ") | not)' <<<"$1"; }
checkwt_word_ours() { # $1 a word naming /hefesto-checks/, $2 the derived paths → true when it is one of them (or under one)
  # one tree per word: `<own>/a:<other tree>` starts with an own path yet names another (HEF-67 review round 4, FR-013)
  [ "$(grep -o '/hefesto-checks/' <<<"$1" | grep -c .)" = 1 ] || return 1
  local p; while IFS= read -r p; do [ -n "$p" ] && grep -qE "(^|=)$(checkwt_re "$p")(/|$)" <<<"$1" && return 0; done <<<"$2"; return 1
}
checkwt_cmds_ok() { # $1 derived paths, $2 commands → 0, or prints why (FR-013: action-wide, no command attributed to a repo)
  local c p w hit ws cs
  while IFS= read -r c; do [ -n "$c" ] || continue; hit=0; cs=$(checkwt_reason_text "$c")   # cs: the text a refusal shows
    while IFS= read -r p; do [ -n "$p" ] && checkwt_named "$p" "$c" && hit=1; done <<<"$1"
    [ "$hit" = 1 ] || { echo "the check '$cs' names none of this action's merge check worktrees (a draft from before HEF-67, or a hand-written scope, would read the shared clone)"; return 1; }
    read -r -a ws <<<"$c"
    for w in "${ws[@]}"; do case "$w" in *"/hefesto-checks/"*) checkwt_word_ours "$w" "$1" || { echo "the check '$cs' names $(checkwt_reason_text "$w"), a merge check worktree this action does not own"; return 1; }
      # <tree>/../../.. is the shared clone again: a path under a check tree never climbs out of it (HEF-67 review)
      case "$w/" in */../*) echo "the check '$cs' names $(checkwt_reason_text "$w"), which leaves its merge check worktree through '..'"; return 1 ;; esac ;; esac; done
  done <<<"$2"
}
checkwt_heads_paths() { # $1 action → "<owner/repo#n>\t<sha>\t<repo dir>\t<path>" per pinned head, or dies naming the value
  local k sha dir p
  while IFS=$'\t' read -r k sha; do [ -n "$k" ] || continue; dir=$(checkwt_repo_dir "$1" "$k") || exit 1
    p=$(checkwt_path "$dir" "$sha") || exit 1; printf '%s\t%s\t%s\t%s\n' "$k" "$sha" "$dir" "$p"
  done < <(jq -r '.scope.heads // {} | to_entries[] | "\(.key)\t\(.value)"' <<<"$1")
}
checkwt_kind_ok() { case "$(jq -r '.scope.kind // empty' <<<"$1")" in merge|train) return 0 ;; *) return 1 ;; esac; }   # R9
checkwt_named() { grep -qE "(^|[ =])$(checkwt_re "$1")(/|$| )" <<<"$2"; }   # $1 path, $2 commands → some command carries it
checkwt_for_action() { # $1 action, $2 verb — take: one worktree per head a check names; all or nothing (FR-013)
  checkwt_kind_ok "$1" || return 0
  local hp cmds why made="" k sha dir p; CHECKWT_ACTION="$1"
  # FR-009 first: no checks, no head resolution — a train with no checks never meets the origin match (review finding)
  cmds=$(checkwt_action_cmds "$1"); [ -n "$cmds" ] || return 0; hp=$(checkwt_heads_paths "$1") || exit 1
  why=$(checkwt_cmds_ok "$(cut -f4 <<<"$hp")" "$cmds") \
    || die "ledger action $2 $AID: $why — every check must name one of: $(cut -f4 <<<"$hp" | tr '\n' ' ')(FR-013) — $(checkwt_way_out "$1")"
  while IFS=$'\t' read -r k sha dir p; do checkwt_named "$p" "$cmds" || continue
    ( checkwt_fetched_ok "$1" "$k" ) || { checkwt_drop_list "$made"; die "ledger action $2 $AID: $k's repo is not one this train's steps fetched — $(checkwt_way_out "$1")"; }
    why=$( (checkwt_make "$dir" "$sha" "${k##*#}" "$p") 2>&1 ) \
      || { checkwt_drop_list "$made"; die "ledger action $2 $AID: merge check worktree for $k at ${sha:0:12}: $(checkwt_reason_text "$why") — $(checkwt_way_out "$1")"; }
    made="$made$dir"$'\t'"$p"$'\n'
  done <<<"$hp"
}
checkwt_verify_fail() { # $1 action, $2 reason, $3 evidence — a merge stops (merge_stop), a train dies (FR-014)
  if [ "$(jq -r .scope.kind <<<"$1")" = merge ]; then merge_stop "$1" 0 "$2" "$3"; die "ledger action heads $AID: $2 — $3. The merge action is stopped"; fi
  die "ledger action heads $AID: $2 — $3. Stop: ledger.sh action stop $AID --step 0 --reason-file <file>"
}
# A plain folder under <common>/hefesto-checks sits inside the clone's .git, so `rev-parse HEAD` there answers with the
# CLONE's HEAD (review F7): the HEAD counts only from a registered worktree whose own top level is that path.
checkwt_head_at() { # $1 repo dir, $2 path → the worktree's HEAD, or nothing
  local top l; [ -d "$2" ] && [ ! -L "$2" ] || return 0
  top=$(git -C "$2" rev-parse --show-toplevel 2>/dev/null) && [ "$top" = "$2" ] || return 0
  l=$(git -C "$1" worktree list --porcelain 2>/dev/null); grep -qxF -- "worktree $2" <<<"$l" || return 0
  git -C "$2" rev-parse HEAD 2>/dev/null
}
checkwt_verify_action() { # $1 action — heads: the command rule again, then each named worktree exists at its pinned head
  checkwt_kind_ok "$1" || return 0
  local hp cmds why k sha dir p got; CHECKWT_ACTION="$1"
  cmds=$(checkwt_action_cmds "$1"); [ -n "$cmds" ] || return 0; hp=$(checkwt_heads_paths "$1") || exit 1
  why=$(checkwt_cmds_ok "$(cut -f4 <<<"$hp")" "$cmds") || checkwt_verify_fail "$1" "merge check worktree missing or moved" "$why"
  while IFS=$'\t' read -r k sha dir p; do checkwt_named "$p" "$cmds" || continue
    got=$(checkwt_head_at "$dir" "$p"); [ "$got" = "$sha" ] || checkwt_verify_fail "$1" "merge check worktree missing or moved" "$p: HEAD ${got:-missing}, pinned $sha"
  done <<<"$hp"
}
checkwt_drop_action() { # $1 action — done, stop, merge_stop: every derived worktree is removed; cleanup, never fails
  checkwt_kind_ok "$1" || return 0
  local hp k sha dir p; CHECKWT_ACTION="$1"; [ -n "$(checkwt_action_cmds "$1")" ] || return 0   # FR-009: no checks, no tree
  hp=$( (checkwt_heads_paths "$1") 2>/dev/null ) || return 0
  # a gone folder is dropped too: only checkwt_drop's checkwt_forget clears its `git worktree list` entry (review F6)
  while IFS=$'\t' read -r k sha dir p; do [ -z "$p" ] || checkwt_drop "$dir" "$p"; done <<<"$hp"
}
# auto-merge (FR-004): the tree's repo and path are GLOBALS (as RECIPE_TMP is), so the EXIT trap — chained before any
# trap already set, never replacing it — drops it on every am_block exit; the run drops it itself once the checks pass.
CHECKWT_AM_REPO=""; CHECKWT_AM_PATH=""; CHECKWT_ACTION=""
checkwt_am_cleanup() { [ -z "$CHECKWT_AM_PATH" ] || checkwt_drop "$CHECKWT_AM_REPO" "$CHECKWT_AM_PATH"; CHECKWT_AM_PATH=""; CHECKWT_AM_REPO=""; }
checkwt_trap_chain() { # reads the current EXIT trap through a file (no $(trap -p) subshell, whatever bash 3.2 does there)
  local f prior=""; f=$(mktemp "${TMPDIR:-/tmp}/hef-trap.XXXXXX") || die "merge check worktree: cannot create a temp file"
  trap -p EXIT > "$f"; prior=$(cat "$f"); rm -f "$f"
  [ -z "$prior" ] || { eval "set -- $prior"; prior="$3"; }   # trap -- '<command>' EXIT, quoted by bash itself
  # shellcheck disable=SC2064  # expanded now on purpose: the prior command is captured as it is
  trap "checkwt_am_cleanup${prior:+; $prior}" EXIT
}
merge_checks_name_repo_path() { # $1 checks JSON, $2 request flag → returns, or dies naming the first check without {repo_path} (FR-011)
  # named as take's rule reads it (checkwt_named, FR-013): at a word's start or after '=', then '/', a space or the end —
  # so `-C{repo_path}`, which take would refuse after the approval, is refused here instead (HEF-67 review)
  local bad; bad=$(jq -r '[.[] | select(test("(^|[ =])\\{repo_path\\}(/|$| )") | not)] | first // empty' <<<"$1")
  [ -z "$bad" ] || die "ledger request $ID $2: the merge check '$bad' does not name {repo_path} as a word of its own (at a word's start or after '=') — a lane runs it in its own folder, so it would read the shared clone, not the PR; write {repo_path} where the check takes its repo (FR-011)"
}
