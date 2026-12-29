#!/bin/bash
# pr-watch.sh — the mechanical half of /hefesto:hef.babysit: a FETCHER over `gh` + `jq` that watches ONE
# pull request up to the human merge gate. Design and evidence: reports/18 #2 and addendum A2
# (each CI failure −15 % merge odds, reviewer abandonment 38 % — report 17 §1f); spec
# .specify/specs/pr-babysitter/.
#
#   --check                                  gh (authenticated), jq, timeout, a remote — names the first missing item
#   resolve [<pr>] [--local]                 the PR as JSON; refuses closed, head=main, head=base, wrong or stale checkout
#   checks <pr> [--wait s] [--after sha]     {"state":pass|fail|pending,…} from the check BUCKETS; --wait blocks in
#                                            `gh pr checks --watch` (no model turns while CI runs); --after waits for
#                                            the pushed sha to register a check first; --wait is the call's total budget
#   failed-log <pr> --run <id> [--tail N]    the failed job log to <git-common-dir>/hefesto/pr-watch/ (raw); prints the
#                                            path, then the tail of the log STRIPPED of HTML comments in a nonce block
#   threads <pr>                             unresolved review threads + new issue comments, every body STRIPPED of
#                                            HTML comments and wrapped in per-call nonce delimiters (untrusted data)
#   reply <pr> --thread <id> --body-file f   post a thread reply (marker appended, gitleaks-scanned when present)
#   comment <pr> --body-file f               post an issue comment (same)
#   state <pr>                               the PR fields + verdict: mergeable|conflict|behind|checks|review|pending|closed
#   ledger-id <pr-url>                       the ledger entry recording the PR; exit 3 = none, 1 = ledger unreadable
#   in-diff <pr> <path>…                     exit 0 only when every path is in the PR's diff and none is CI config
#   fixes <pr>                               how many fixes the babysitter already pushed (its own marker comments)
#
# What this file deliberately has NO code path for: merging, approving, enabling auto-merge, force-pushing,
# pushing main, resolving a review thread. tests/smoke.sh asserts that statically on the non-comment lines.
#
# FETCHER contract (speckit-helper.sh): the answer on stdout at exit 0; the offending value and the expected
# shape on stderr at non-zero. No exit-0 sentinel (constitution 5). Usage errors exit 2. Zero-install:
# bash, jq, git, coreutils `timeout` (or `gtimeout`, else the bundled run-bounded.sh); `gh` and `gitleaks` detected, never installed.
# HEFESTO_GH_BIN overrides the gh binary (the test seam, like HEFESTO_LEDGER_DIR).
set -uo pipefail
HEF_LL="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lane-lib.sh"   # git here ignores core.fsmonitor/hooksPath (lane-lib.sh)
if [ -f "$HEF_LL" ]; then
  # shellcheck source=hooks/lane-lib.sh
  . "$HEF_LL"; hef_git_neutral
fi

die() { echo "$*" >&2; exit 1; }
# gh 2.106 (2026-12) prints a "hint: … gh event listen …" block on stderr after pr create/view and the like. A read
# whose stderr was captured with 2>&1 got that text in front of its JSON, jq failed, and `state` died on every PR,
# which stopped every lane merge. Reads now take stdout alone; only when one fails is it run again, for its stderr,
# with the hint lines (`hint:` and their indented continuations) dropped. A rerun is harmless: these are reads.
# No temp file: `claude plugin eval` leaves nothing writable (see checks_json).
gh_err() { "$GH" "$@" 2>&1 >/dev/null | grep -v -e '^hint:' -e '^[[:space:]]' | tail -1; }
# a posting call (comment, reply) cannot run twice, so its stdout and stderr stay together, and the URL it printed is
# the last line that is a URL and nothing else (the hint's own URL sits inside an indented line)
gh_url() { grep -E '^https?://[^[:space:]]+$' <<<"$1" | tail -1; }
usage() { sed -n '/^#   --check/,/^#   fixes/p' "$0" | sed 's/^#   /  /' >&2; echo "usage: pr-watch.sh <subcommand> …" >&2; exit 2; }

# One gh resolution, at entry (FR-027, lane-lib.sh gh_bin). A copy run without lane-lib.sh beside it (the mutation
# fixtures) keeps the 9.0 seam — unless the eval seam is set, which only gh_bin may resolve.
if declare -F gh_bin >/dev/null; then GH=$(gh_bin) || exit 1
elif [ -z "${EVAL_GH_BIN:-}" ]; then GH="${HEFESTO_GH_BIN:-gh}"
else die "pr-watch: EVAL_GH_BIN=$EVAL_GH_BIN is set but $HEF_LL is missing — refusing to fall back to the real gh"; fi
MARKER='_hef.babysit_'
FIX_RE='^fixed in [0-9a-f]{7,40}'
CI_CONFIG_RE='^(\.github/|\.gitlab-ci\.yml$|\.circleci/|Jenkinsfile$|azure-pipelines\.yml$)'
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Every temp file or dir this run creates is listed here and removed on exit — a reply body waiting to be
# posted must not outlive the call (quality gate 2026-09-30).
# ${a[@]+"${a[@]}"}: an empty array is "unbound" under set -u before bash 4.4 (macOS /bin/bash is 3.2).
PW_TMP=(); trap 'rm -rf ${PW_TMP[@]+"${PW_TMP[@]}"}' EXIT
# claude plugin eval (2.1.310) leaves $TMPDIR read-only to the model's Bash while /tmp/claude, Claude Code's sandbox
# write path, stays writable (SC-004 runs, 2026-10-27): one retry there, then a stop naming both.
# HEFESTO_TMP_FALLBACK replaces /tmp/claude in tests.
pw_mktemp() { # [-d] → a new temp file or dir
  local fb="${HEFESTO_TMP_FALLBACK:-/tmp/claude}" hb="${XDG_CACHE_HOME:-${HOME:-/nonexistent}/.cache}/hefesto-tmp"
  # An explicit template in both calls: BSD mktemp with no template need not use $TMPDIR (the smoke-macos job created
  # the file elsewhere with both dirs read-only, PR #151), so the directory is named rather than left to mktemp.
  mktemp "$@" "${TMPDIR:-/tmp}/pw.XXXXXXXX" 2>/dev/null && return 0
  # Only a directory this user owns: /tmp/claude is shared and predictable, and its owner could read or swap the files.
  mkdir -p "$fb" 2>/dev/null; [ -O "$fb" ] && mktemp "$@" "$fb/pw.XXXXXXXX" 2>/dev/null && return 0
  # Last, under the user's own cache: `claude plugin eval` (2026-10-29) denies every write under /tmp, its own TMPDIR
  # included, and leaves only the eval's HOME writable — every babysit pass stopped at its first checks call.
  (umask 077; mkdir -p "$hb") 2>/dev/null; [ -O "$hb" ] && chmod 700 "$hb" 2>/dev/null && mktemp "$@" "$hb/pw.XXXXXXXX" 2>/dev/null && return 0
  die "pr-watch: cannot create a temp file in ${TMPDIR:-/tmp}, $fb nor $hb (writable and owned by you) — make one of them so"
}
tmpf() { local t; t="$(pw_mktemp)" || exit 1; PW_TMP+=("$t"); echo "$t"; }
tmpd() { local t; t="$(pw_mktemp -d)" || exit 1; PW_TMP+=("$t"); echo "$t"; }

# --- git, with the same fallback ledger.sh carries: the eval sandbox denies the git BINARY ------------
have_git() { git rev-parse --git-dir >/dev/null 2>&1; }
git_dir() {
  local d; d=$(git rev-parse --path-format=absolute --git-dir 2>/dev/null) && [ -n "$d" ] && { echo "$d"; return 0; }
  [ -d "$PWD/.git" ] && { echo "$PWD/.git"; return 0; }
  die "pr-watch: not a git repository ($PWD)"
}
common_dir() {
  local d; d=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) && [ -n "$d" ] && { echo "$d"; return 0; }
  git_dir
}
remote_ok() {
  local r; r=$(git remote 2>/dev/null) && [ -n "$r" ] && return 0
  grep -q '^\[remote "' "$(git_dir)/config" 2>/dev/null
}
current_branch() {
  local b; b=$(git branch --show-current 2>/dev/null) && [ -n "$b" ] && { echo "$b"; return 0; }
  sed -n 's#^ref: refs/heads/##p' "$(git_dir)/HEAD"
}

need() {
  command -v "$GH" >/dev/null 2>&1 || die "pr-watch: gh not found — install GitHub CLI (https://cli.github.com) or set HEFESTO_GH_BIN"
  local auth; auth=$("$GH" auth status 2>&1) || die "pr-watch: gh auth status failed — a login (gh auth login) or, under the sandbox, api.github.com not granted: $(tail -1 <<<"$auth")"
  command -v jq >/dev/null 2>&1 || die "pr-watch: jq not found — install jq: https://jqlang.org"
  # macOS ships no timeout: the bundled run-bounded.sh stands in rather than demanding coreutils
  TIMEOUT="$(command -v timeout || command -v gtimeout || echo "$HERE/run-bounded.sh")"
  remote_ok || die "pr-watch: no git remote in $(git_dir)/config — add one: git remote add origin <url>"
}

# Untrusted text: strip HTML comments and wrap in per-call nonce delimiters BEFORE any model reads it —
# the status-board.sh --item rule (a hidden instruction never reaches the babysitter).
# strip_html_comments removes each `<!--` up to the FIRST `-->` after it, whatever lies between: `>` (status-board's
# `[^>]*` stops there — code review 2026-09-30), `--` (`--approve` defeated the old `([^-]|-[^-])*` pass, and its
# line-deleting fallback then dropped the reviewer's visible words too — SC-004 eval runs, 2026-10-27) or newlines.
# An UNCLOSED `<!--` drops everything after it, which loses text but never leaks it. POSIX awk: BSD and GNU alike.
# The body is scanned with newline as the record separator: a record separator other than newline (an RS of \001)
# split a comment at that byte and let the rest through (quality gate 2026-10-27).
# It STREAMS, line by line, with an `inside` flag carried across lines (HEF-82): the old form joined the whole body
# into one awk string first, which is quadratic in some awks on a multi-MB CI log. Same semantics, because neither
# `<!--` nor `-->` contains a newline, and the joined form only ever removed a newline that lay inside a comment —
# so the newline between two lines is printed only when the first ended outside a comment. No trailing newline.
# Exit 3 when the input ends inside an unclosed `<!--` (text dropped, never leaked): failed-log turns that into a note.
# Within a line it is linear too (code review of HEF-82): the line is split ONCE at every `<!--` and each piece is
# printed as it is decided, never re-copying the rest of the line per comment — the first streaming form did, and one
# line of 30 000 `<!---->` took 3.8 s. A `<!--` met while inside is comment text, except where its tail forms the
# `-->` the joined scan found there: its `--` + `>` (a piece starting with `>`), or its last `-` + `->`. NUL bytes go first: awk stops a string at
# one (`<\0!--` is not a comment to it) while $(…) drops it afterwards and rebuilt the `<!--` (code review of HEF-82).
strip_html_comments() { # body on stdin → stdout; exit 3 when it ended inside an unclosed <!--
  tr -d '\000' | awk 'BEGIN { inside = 0; sep = "" }
    { printf "%s", sep; n = split($0, p, "<!--")
      for (k = 1; k <= n; k++) {
        seg = p[k]
        if (k > 1 && !inside) inside = 1
        else if (k > 1 && substr(seg, 1, 1) == ">") { inside = 0; seg = substr(seg, 2) }
        else if (k > 1 && substr(seg, 1, 2) == "->") { inside = 0; seg = substr(seg, 3) }
        if (inside) { if ((j = index(seg, "-->")) == 0) continue
                      seg = substr(seg, j + 3); inside = 0 }
        printf "%s", seg }
      sep = (inside ? "" : "\n") }   # a newline inside a comment is part of it
    END { exit (inside ? 3 : 0) }'
}
delimit() { # $1 label; already-stripped text on stdin → one per-call nonce block
  local nonce; nonce="$(head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n' | cut -c1-8)"
  printf '<<<untrusted-begin %s %s\n%s\nuntrusted-end %s>>>\n' "$1" "$nonce" "$(cat)" "$nonce"
}
# $1 label; body on stdin. Captured, not piped: under pipefail a pipe would return the stripper's 3 for an
# unclosed <!-- and make `threads` exit 3 on a commenter's say-so (plan review round 2, HEF-82).
sanitise() { local t; t="$(strip_html_comments)"; delimit "$1" <<<"$t"; }
# Header fields (path, login) are contributor-controlled too; outside the delimiters they get a safe charset.
safe() { tr -cd 'A-Za-z0-9._/@:#-' <<<"$1" | head -c 200; }
# CI-provided one-line text (a check's name, gh's relayed error): readable, but no <, >, quote, newline or control byte
safe_line() { tr -cd 'A-Za-z0-9._/@:#() -' <<<"$1" | head -c 200; }

pr_json() { # $1 pr or ""
  local out
  out=$("$GH" pr view ${1:+"$1"} --json number,url,headRefName,baseRefName,headRefOid,state,isDraft 2>/dev/null) \
    || die "pr-watch resolve: no pull request${1:+ $1} for this branch — open one with /hefesto:hef.pr ($(gh_err pr view ${1:+"$1"} --json number))"
  printf '%s' "$out"
}

# --- checks: the buckets are the answer, never the exit code (gh exits 8 while pending, 1 on a failure, and prints JSON either way)
checks_json() { # $1 pr → the raw array; "no checks reported" → []
  # No temp file: `claude plugin eval` 2.1.312 leaves nothing writable at all (its HOME and TMPDIR included), and every
  # babysit pass died here. stdout alone is the answer; only when it is empty is gh asked again, for its stderr.
  # The second answer is used whole: a check registered, or a transient error cleared, between the calls (code review
  # of 9.1.1: the stop was blank when they disagreed).
  local again out; out="$("$GH" pr checks "$1" --json name,bucket,link,workflow 2>/dev/null)"
  if [ -z "$out" ]; then
    again="$("$GH" pr checks "$1" --json name,bucket,link,workflow 2>/dev/null)"
    if jq -e 'type == "array"' <<<"$again" >/dev/null 2>&1; then out="$again"
    else
      again="$("$GH" pr checks "$1" --json name,bucket,link,workflow 2>&1 >/dev/null)"   # its stderr alone: the reason
      if grep -qi 'no checks reported' <<<"$again"; then out='[]'
      else again="$(grep -v -e '^hint:' -e '^[[:space:]]' <<<"$again" | tail -1)"; die "pr-watch checks $1: $(safe_line "${again:-gh printed nothing}")"; fi
    fi
  fi
  printf '%s' "$out"
}
# A check's name and link are set by the workflow file — contributor-written on a fork PR (HEF-82): the safe /
# safe_line charsets, capped at 200; a null link stays null, and run_id is captured from the raw link first.
checks_state() { # $1 waited (true|false); array on stdin. cancel counts as a failure: nothing will turn it green.
  jq -c --argjson w "$1" 'def safe_id: if . == null then null else tostring | gsub("[^A-Za-z0-9._/@:#-]"; "") | .[0:200] end;
    def safe_text: (. // "") | tostring | gsub("[^A-Za-z0-9._/@:#() -]"; "") | .[0:200];
    {state: (if any(.[]; .bucket=="fail" or .bucket=="cancel") then "fail" elif any(.[]; .bucket=="pending") then "pending" else "pass" end),
    checks: length, waited: $w,
    failed: [.[] | select(.bucket=="fail" or .bucket=="cancel") | {name: (.name | safe_text), run_id: (((.link // "") | capture("runs/(?<r>[0-9]+)").r) // null), url: (.link | safe_id)}]}'
}
# --after: a workflow registers 10–60 s after a push; until a check exists, "no checks" would read as green.
# Prints the seconds consumed and returns 0 once the sha is the head and a check exists; returns 2 when the
# grace runs out with no check (the caller answers `pending`); dies when the head moved to another sha.
wait_after() { # $1 pr, $2 sha
  local grace step t0 oid cj n
  grace="${HEFESTO_PR_WATCH_GRACE:-90}"; [[ "$grace" =~ ^[0-9]+$ ]] || die "pr-watch checks: HEFESTO_PR_WATCH_GRACE must be seconds (got '$grace')"
  step=5; [ "$grace" -lt 5 ] && step=1; t0=$(date +%s)
  while :; do
    oid=$("$GH" pr view "$1" --json headRefOid --jq .headRefOid 2>/dev/null) || die "pr-watch checks $1: gh pr view failed while waiting for $2"
    cj=$(checks_json "$1") || exit 1; n=$(jq length <<<"$cj")
    [ "$oid" = "$2" ] && [ "$n" -gt 0 ] && { echo $(( $(date +%s) - t0 )); return 0; }
    if [ $(( $(date +%s) - t0 )) -ge "$grace" ]; then
      [ "$oid" = "$2" ] || die "pr-watch checks $1: head is $oid, expected $2 — someone else pushed; run resolve again"
      return 2
    fi
    sleep "$step"
  done
}
cmd_checks() {
  local pr="$1" w="" after="" waited=false used=0 rc; shift
  while [ $# -gt 0 ]; do case "$1" in --wait) w="${2:-}"; shift ;; --after) after="${2:-}"; shift ;; *) usage ;; esac; shift; done
  if [ -n "$after" ]; then
    used=$(wait_after "$pr" "$after"); rc=$?
    case "$rc" in
      0) ;;
      2) printf '{"state":"pending","checks":0,"waited":%s,"failed":[],"note":"no check registered for %s within %ss"}\n' \
           "$( [ -n "$w" ] && echo true || echo false )" "$after" "${HEFESTO_PR_WATCH_GRACE:-90}"; exit 0 ;;
      *) exit "$rc" ;;
    esac
  fi
  if [ -n "$w" ]; then
    [[ "$w" =~ ^[0-9]+$ ]] || die "pr-watch checks: --wait takes seconds (got '$w')"
    waited=true; w=$(( w - used ))
    # The wait is the whole point: the model spends no turns while CI runs. 124 = budget spent, just stop waiting.
    [ "$w" -gt 0 ] && "$TIMEOUT" "$w" "$GH" pr checks "$pr" --watch --fail-fast >/dev/null 2>&1
  fi
  local cj; cj=$(checks_json "$pr") || exit 1
  checks_state "$waited" <<<"$cj"
}

# A CI log is untrusted data (HEF-82): a fork's PR, a test name or a dependency's output can put any text in it.
# The file on disk keeps the RAW log (the evidence a person reads); stdout is the path, then — only when the strip
# was cut at an unclosed <!-- — a fixed hefesto-authored note, then the tail of the STRIPPED log in one nonce block.
cmd_failed_log() {
  local pr="$1" run="" tail_n=120 dir f body rc; shift
  while [ $# -gt 0 ]; do case "$1" in --run) run="${2:-}"; shift ;; --tail) tail_n="${2:-}"; shift ;; *) usage ;; esac; shift; done
  # header fields: they reach the file name and the begin line, so digits only — before gh or any write (HEF-82).
  # Listed digits, never a [0-9] range: a range follows the locale's collation, and under en_US.UTF-8 it admits
  # ½, ① and ٣ (HEF-82 verify F1).
  [[ "$pr" =~ ^[0123456789]+$ && "$run" =~ ^[0123456789]+$ && "$tail_n" =~ ^[123456789][0123456789]*$ ]] || usage
  dir="$(common_dir)/hefesto/pr-watch"; mkdir -p "$dir" || die "pr-watch failed-log: cannot create $dir"
  f="$dir/$pr-$run.log"
  "$GH" run view "$run" --log-failed > "$f" 2>"$f.err" \
    || die "pr-watch failed-log: gh run view $run --log-failed failed: $(safe_line "$(tail -1 "$f.err")")"
  echo "$f"
  # strip the WHOLE log, then cut: a comment opened above the tail must not leak through the cut. pipefail keeps
  # the stripper's 3 (an unclosed <!--) as the status of the pipeline.
  body="$(strip_html_comments < "$f" | tail -n "$tail_n")"; rc=$?
  failed_log_note "$rc" "$f"
  delimit "run-$run" <<<"$body"
}
# The stripper's status → the fixed, hefesto-authored note (outside the block, so the log can neither forge nor
# suppress it), or a loud stop on anything but 0 and 3.
failed_log_note() { # $1 status, $2 log file
  case "$1" in
    0) ;;
    3) echo "[pr-watch failed-log: the log has an unclosed <!-- — everything after it was dropped, so this tail may not show the failure; treat it as doubtful and report it to the person]" ;;
    *) die "pr-watch failed-log: stripping $2 failed (rc=$1)" ;;
  esac
}

# --- threads + issue comments, fetched once into ALL = {threads: […], issue: […]} --------------------
fetch_all() { # $1 pr
  local rv owner name q tj ic
  rv=$("$GH" repo view --json owner,name 2>/dev/null) || die "pr-watch: gh repo view failed: $(gh_err repo view --json owner,name)"
  owner=$(jq -r .owner.login <<<"$rv"); name=$(jq -r .name <<<"$rv")
  q='query($owner:String!,$name:String!,$number:Int!){repository(owner:$owner,name:$name){pullRequest(number:$number){reviewThreads(first:100){pageInfo{hasNextPage} nodes{id isResolved path line comments(first:50){pageInfo{hasNextPage} nodes{author{login} body createdAt url}}}}}}}'
  tj=$("$GH" api graphql -f query="$q" -f owner="$owner" -f name="$name" -F number="$1" 2>/dev/null) \
    || die "pr-watch threads $1: gh api graphql failed: $(gh_err api graphql -f query="$q" -f owner="$owner" -f name="$name" -F number="$1")"
  jq -e '.data.repository.pullRequest.reviewThreads.nodes' >/dev/null 2>&1 <<<"$tj" || die "pr-watch threads $1: unexpected GraphQL shape: $(head -c 200 <<<"$tj")"
  [ "$(jq -r '.data.repository.pullRequest.reviewThreads.pageInfo.hasNextPage' <<<"$tj")" = false ] \
    || die "pr-watch threads $1: more than 100 review threads — the babysitter stops here; handle the PR by hand"
  [ "$(jq -r '[.data.repository.pullRequest.reviewThreads.nodes[].comments.pageInfo.hasNextPage] | any' <<<"$tj")" = false ] \
    || die "pr-watch threads $1: a thread has more than 50 comments — handle it by hand"
  ic=$("$GH" api "repos/$owner/$name/issues/$1/comments" --paginate --slurp 2>/dev/null) \
    || die "pr-watch threads $1: gh api issues/$1/comments failed: $(gh_err api "repos/$owner/$name/issues/$1/comments" --paginate --slurp)"
  ALL=$(jq -n --argjson t "$tj" --argjson i "$ic" '{threads: $t.data.repository.pullRequest.reviewThreads.nodes, issue: ($i | flatten)}') \
    || die "pr-watch threads $1: could not combine the thread and comment payloads"
}
cmd_threads() {
  local pr="$1" last b t
  fetch_all "$pr"
  # The babysitter's own words end with the marker: a thread it answered last is skipped; an issue comment
  # older than the babysitter's last ANSWER on the issue thread was already seen. A fix notice
  # ("fixed in … (check …)") is not an answer — it must not hide the comments that arrived before it
  # (code review 2026-09-30). Both filters are what make a pass idempotent.
  last=$(jq -r --arg m "$MARKER" --arg re "$FIX_RE" '[.issue[] | select((.body // "") | contains($m)) | select(((.body // "") | split("\n")[0] | test($re)) | not) | .created_at] | max // ""' <<<"$ALL")
  jq -r --arg m "$MARKER" '.threads[] | select(.isResolved | not) | select((.comments.nodes | length) > 0) | select((.comments.nodes | last | (.body // "") | contains($m)) | not) | @base64' <<<"$ALL" \
  | while IFS= read -r b; do
      t=$(base64 -d <<<"$b")
      printf 'thread %s %s:%s %s %s comments=%s\n' "$(safe "$(jq -r .id <<<"$t")")" "$(safe "$(jq -r '.path // "-"' <<<"$t")")" "$(safe "$(jq -r '.line // "-"' <<<"$t")")" \
        "$(safe "$(jq -r '.comments.nodes[0].author.login // "?"' <<<"$t")")" "$(safe "$(jq -r '.comments.nodes | last | .createdAt' <<<"$t")")" "$(jq -r '.comments.nodes | length' <<<"$t")"
      jq -r '.comments.nodes[] | "-- \(.author.login // "?") \(.createdAt)\n\(.body // "")"' <<<"$t" | sanitise "$pr"
    done
  jq -r --arg m "$MARKER" --arg last "$last" '.issue[] | select(((.body // "") | contains($m)) | not) | select(.created_at > $last) | @base64' <<<"$ALL" \
  | while IFS= read -r b; do
      t=$(base64 -d <<<"$b")
      printf 'comment %s %s %s\n' "$(safe "$(jq -r .html_url <<<"$t")")" "$(safe "$(jq -r '.user.login // "?"' <<<"$t")")" "$(safe "$(jq -r .created_at <<<"$t")")"
      jq -r '.body // ""' <<<"$t" | sanitise "$pr"
    done
}
cmd_fixes() {
  fetch_all "$1"
  jq -r --arg m "$MARKER" --arg re "$FIX_RE" '[.threads[].comments.nodes[].body, .issue[].body] | map((. // "") | select(contains($m)) | split("\n")[0] | select(test($re))) | length' <<<"$ALL"
}

# --- the only two write calls in the file --------------------------------------------------------------
post() { # $1 pr, $2 thread id or "", $3 body file
  [ -f "$3" ] || die "pr-watch: body file '$3' not found"
  # `|| exit 1`: a $(…) only ends its subshell — without it a failed tmpd left d empty and the body was posted
  # unscanned from /body.md (found by the 9.1.1 nothing-writable test)
  # PW_TMP+= here, in this shell: tmpd's own append happens inside $(…), a subshell, so the EXIT trap never saw it and
  # every post left its directory behind (2026-10-30: a babysitter posts on each pass)
  local d url; d="$(tmpd)" || exit 1; PW_TMP+=("$d"); { cat "$3"; printf '\n\n%s\n' "$MARKER"; } > "$d/body.md" || die "pr-watch: cannot write the body to $d"
  # CSA's recommendation after Comment-and-Control (report 17 §5e): scan agent-posted content before publication.
  if command -v gitleaks >/dev/null 2>&1; then
    gitleaks detect --no-git --source "$d" --no-banner >/dev/null 2>&1 || die "pr-watch: refused — gitleaks found a secret in $3; nothing posted"
  fi
  if [ -n "$2" ]; then
    # -f, never -F: -F reads @path as a file and coerces numbers, so a reply starting "@reviewer" would fail.
    url=$("$GH" api graphql -f query='mutation($t:ID!,$b:String!){addPullRequestReviewThreadReply(input:{pullRequestReviewThreadId:$t,body:$b}){comment{url}}}' \
          -f t="$2" -f b="$(cat "$d/body.md")" --jq '.data.addPullRequestReviewThreadReply.comment.url' 2>&1) || die "pr-watch reply $1: gh api failed: $url"
    url="$(gh_url "$url")"; [ -n "$url" ] || die "pr-watch reply $1: gh printed no comment URL"
  else
    url=$("$GH" pr comment "$1" --body-file "$d/body.md" 2>&1) || die "pr-watch comment $1: gh pr comment failed: $url"
    url="$(gh_url "$url")"; [ -n "$url" ] || die "pr-watch comment $1: gh printed no comment URL"
  fi
  echo "$url"
}
cmd_post() { # $1 reply|comment, $2 pr, rest
  local kind="$1" pr="$2" thread="" body=""; shift 2
  while [ $# -gt 0 ]; do case "$1" in --thread) thread="${2:-}"; shift ;; --body-file) body="${2:-}"; shift ;; *) usage ;; esac; shift; done
  [ -n "$body" ] || usage
  [ "$kind" = reply ] && { [ -n "$thread" ] || usage; }
  [ "$kind" = comment ] && thread=""
  post "$pr" "$thread" "$body"
}

cmd_state() {
  local pr="$1" ckj ck cn view
  ckj=$(checks_json "$pr" | checks_state false) || exit 1; ck=$(jq -r .state <<<"$ckj"); cn=$(jq -r .checks <<<"$ckj")
  view=$("$GH" pr view "$pr" --json number,url,state,isDraft,mergeable,mergeStateStatus,reviewDecision,headRefName,baseRefName,headRefOid 2>/dev/null) \
    || die "pr-watch state $pr: gh pr view failed: $(gh_err pr view "$pr" --json number)"
  jq -c --arg ck "$ck" --argjson cn "$cn" '. + {checks: $ck, verdict: (
      if .state != "OPEN" then "closed"
      elif .mergeStateStatus == "DIRTY" then "conflict"
      elif $ck == "fail" then "checks"
      elif $ck == "pending" or .mergeStateStatus == "UNKNOWN" or (.mergeStateStatus == "BLOCKED" and $cn == 0) then "pending"
      elif .isDraft then "review"
      elif .mergeStateStatus == "BEHIND" then "behind"
      elif .mergeStateStatus == "CLEAN" or .mergeStateStatus == "HAS_HOOKS" then "mergeable"
      elif .mergeStateStatus == "UNSTABLE" then "checks"
      elif .mergeStateStatus == "BLOCKED" then "review"
      else "pending" end)}' <<<"$view" || die "pr-watch state $pr: gh pr view returned something jq could not read: $(head -c 200 <<<"$view")"
}

cmd_resolve() {
  local pr="" local_=0 out state head base oid cur rc bm push p
  while [ $# -gt 0 ]; do case "$1" in --local) local_=1 ;; -*) usage ;; *) pr="$1" ;; esac; shift; done
  out=$(pr_json "$pr") || exit 1
  state=$(jq -r .state <<<"$out"); head=$(jq -r .headRefName <<<"$out"); base=$(jq -r .baseRefName <<<"$out"); oid=$(jq -r .headRefOid <<<"$out")
  [ "$state" = OPEN ] || die "pr-watch resolve: PR #$(jq -r .number <<<"$out") is $state, expected OPEN — nothing to babysit"
  case "$head" in main|master) die "pr-watch resolve: the PR's head branch is '$head' — the babysitter never works on $head" ;; esac
  [ "$head" != "$base" ] || die "pr-watch resolve: head and base are both '$head' — not a pull request the babysitter can fix"
  # branch-model FR-005: a head in the protected set (a promotion PR, e.g. stg → main) is WATCHED, never
  # fixed — push:false, and no local checkout is required because no commit will be made.
  bm=$(bash "$HERE/ledger.sh" branches) || die "pr-watch resolve: ledger.sh branches failed — fix .branches in .claude/project-status.json"
  push=true
  while IFS= read -r p; do
    # shellcheck disable=SC2254  # the pattern IS a glob, on purpose (release/*)
    case "$head" in $p) push=false ;; esac
  done < <(jq -r '.protected[]' <<<"$bm")
  out=$(jq -c --argjson push "$push" '. + {push: $push}' <<<"$out") || die "pr-watch resolve: cannot add the push flag"
  if [ "$local_" = 1 ] && [ "$push" = true ]; then
    cur=$(current_branch)
    [ "$cur" = "$head" ] || die "pr-watch resolve: the local checkout is on '${cur:-<detached>}', the PR head is '$head' — git switch $(printf '%q' "$head")"
    if have_git; then
      # No fetch: the transport may be closed to the sandbox. The API-supplied sha against local objects decides;
      # rc 1 = behind or diverged, rc 128 = sha absent locally — both mean the fix would land on a stale base.
      git merge-base --is-ancestor "$oid" HEAD 2>/dev/null; rc=$?
      [ "$rc" -eq 0 ] || die "pr-watch resolve: the local checkout is behind the PR head $oid (merge-base rc=$rc) — git pull --ff-only origin $(printf '%q' "$head")"
    else
      echo "pr-watch resolve: git unavailable — ancestry of $oid not verified" >&2
    fi
  fi
  echo "$out"
}

cmd_ledger_id() {
  # external-board: `ledger.sh list` resolves the board through ledger.sh's board_ctx, which reads the pointer
  # through the MAIN worktree — so from a PR worktree (no untracked .claude/ there) it still reads the central ledger.
  local all id
  all=$(bash "$HERE/ledger.sh" list) || die "pr-watch ledger-id: ledger.sh list failed"
  # every PR the entry ever had (ledger-lifecycle.sh's ENTRY_PRS): after a reopen, an earlier PR still resolves
  id=$(jq -r --arg u "$1" '.[] | select((.prs // ([.pr] | map(select(. != null)))) | any(.url == $u)) | .id' <<<"$all" | head -1) || die "pr-watch ledger-id: ledger.sh list returned invalid JSON"
  [ -n "$id" ] || { echo "pr-watch ledger-id: no ledger entry records $1" >&2; exit 3; }
  echo "$id"
}

cmd_in_diff() {
  local pr="$1" out base changed bad="" p; shift
  [ $# -gt 0 ] || usage
  out=$(pr_json "$pr") || exit 1; base=$(jq -r .baseRefName <<<"$out")
  have_git || die "pr-watch in-diff: git unavailable — the diff cannot be computed"
  changed=$(git diff --name-only "origin/$base...HEAD" 2>/dev/null) || changed=$(git diff --name-only "$base...HEAD" 2>/dev/null) \
    || die "pr-watch in-diff: git diff $base...HEAD failed — is '$base' fetched?"
  for p in "$@"; do
    if [[ "$p" =~ $CI_CONFIG_RE ]]; then bad+="  $p: CI configuration is never a babysitter fix"$'\n'; continue; fi
    grep -qxF -- "$p" <<<"$changed" || bad+="  $p: not in git diff $base...HEAD (the babysitter edits only what the PR already touches)"$'\n'
  done
  [ -z "$bad" ] || { printf 'pr-watch in-diff #%s refused:\n%s' "$pr" "$bad" >&2; exit 1; }
  echo "in-diff ok: $# path(s) inside the PR's diff"
}

SUB="${1:-}"; [ -n "$SUB" ] || usage; shift
case "$SUB" in
  --check)     need; echo "pr-watch: gh authenticated · jq · $TIMEOUT · remote ok" ;;
  resolve)     need; cmd_resolve "$@" ;;
  checks)      need; [ -n "${1:-}" ] || usage; cmd_checks "$@" ;;
  failed-log)  need; [ -n "${1:-}" ] || usage; cmd_failed_log "$@" ;;
  threads)     need; [ -n "${1:-}" ] || usage; cmd_threads "$1" ;;
  fixes)       need; [ -n "${1:-}" ] || usage; cmd_fixes "$1" ;;
  reply|comment) need; [ -n "${1:-}" ] || usage; cmd_post "$SUB" "$@" ;;
  state)       need; [ -n "${1:-}" ] || usage; cmd_state "$1" ;;
  ledger-id)   need; [ -n "${1:-}" ] || usage; cmd_ledger_id "$1" ;;
  in-diff)     need; [ -n "${1:-}" ] || usage; cmd_in_diff "$@" ;;
  *) usage ;;
esac
