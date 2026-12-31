# shellcheck shell=bash
# shellcheck disable=SC2016,SC2034  # jq programs are single-quoted on purpose; LR_STEP_JQ, RUNTAG and LR_USD are read by who sources it
# lane-record-lib.sh — the record of a pass a stage lane does in its own conversation (lane-record, HEF-100).
# SOURCED by launch-item.sh (for session-launch.sh), lane-record.sh and session-start-context.sh; never run.
#
# A pass goes from `session-launch.sh <role> <id> --prepare --lane <name>` to its `--finish`. Its record is
# <runs>/<id>.<role>.<time>.lane<pid>.events.jsonl, beside the streams of the background runs: one JSON line per step, which
# run-follow.sh prints. <id>.current names it with the start of the claim it belongs to, as for a launched run.
#
# No text of a command is ever copied into a record: a step shows only words of the lists below that the command matched
# (NR-001). A filter over the command's own text would have to know every secret. Nothing that decides reads a record (NR-002).
#
# It sources nothing, because session-launch.sh does not source lane-lib.sh on purpose: lr_sid_ok and lr_sessions are its own
# copies of valid_sid and session_file, and the suite compares the answers.
#
# A failure here never stops a tool call, a --prepare or a --finish (FR-016): every function the launcher calls returns 0.

LR_STEPS_MAX=507904   # 512 KB less 16 KB: room for the steps of 38 hooks that all read the size at the same moment, then `full` and `done`
LR_FILE_RE='[A-Za-z][A-Za-z0-9_-]*\.(plan|implement|verify|deploy)\.[0-9TZ]+\.lane[0-9]+\.events\.jsonl'

lr_sid_ok() { [[ "${1:-}" =~ ^[A-Za-z0-9_-]{8,80}$ ]]; }
lr_sessions() { printf '%s\n' "$HOME/.cache/hefesto/sessions"; }   # $HOME, never XDG: where the session start writes
lr_runs_base() { printf '%s\n' "${XDG_CACHE_HOME:-$HOME/.cache}/hefesto/runs"; }
lr_runs_dir() { printf '%s/%s\n' "$(lr_runs_base)" "$(printf '%s' "$1" | cksum | cut -d' ' -f1)"; }   # $1 the ledger folder; session-launch.sh's RUNDIR

# --- what a step may say (FR-003) ------------------------------------------------------------------------------------------
# `listed` gives back the LIST's word, never the command's, so a `run` step can only join words of these lists, `bash` and ` …`.
# A program is added here, with a row in the table of tests/smoke-lane-record.sh. A program whose second word is an argument (make,
# python, npx, yarn, lane-build.sh) has no list of subcommands: it reads `make …`.
# \A and \z, never ^ and $: in some regex modes those match at every line, and the second line of a quoted value would pass
# for a program. An assignment is passed over only when its value is plain: in `TOKEN="a git b" curl` a split on spaces takes git.
LR_STEP_JQ='def programs: {
    git: "add am apply bisect blame branch checkout cherry-pick clean clone commit config describe diff fetch grep init log ls-files merge mv pull push rebase remote reset restore rev-list rev-parse revert rm show stash status submodule switch tag worktree",
    gh: "api auth issue label pr project release repo run search workflow",
    npm: "audit ci exec install pack run start test version view",
    cargo: "add audit bench build check clean clippy doc fmt run test update",
    go: "build env fmt generate get install list mod run test tool vet version",
    docker: "build compose exec images inspect logs ps pull push rm run stop tag",
    kubectl: "apply describe diff exec get logs rollout",
    uv: "add build lock pip run sync tool venv", pip: "check install list show", ruff: "check format", playwright: "install test",
    "ledger.sh": "actions advance block decisions list next note questions record runs show verdict watch where",
    "session-launch.sh": "deploy implement plan verify",
    "pr-watch.sh": "checks comment failed-log fixes in-diff ledger-id reply resolve state threads",
    "speckit-helper.sh": "check-artifacts check-plan-review clarifications deps-audit deps-diff detect-stack mutation-ratchet plan-review-round req-coverage shellcheck-changed trivial-change-check"
  } | map_values(split(" "));
  def scripts: "ledger.sh session-launch.sh pr-watch.sh speckit-helper.sh lane-build.sh run-follow.sh status-board.sh changelog-check.sh run-bounded.sh smoke.sh" | split(" ");
  def tools: scripts + (programs | keys_unsorted) + ("awk basename black cat cd chmod cmake cp curl cut date diff dirname du echo eslint file find gitleaks gofmt golangci-lint gosec gradle graphify grep head java javac jest jq lizard ln ls make mkdir mktemp mocha mv mvn mypy node npx pnpm prettier printf pwd pyright pytest python python3 realpath rg rm rtk rustc sed semgrep shellcheck sort stat tail tar tee touch tr tree tsc uniq vite vitest wc xargs yarn" | split(" "));
  def listed($l): . as $x | first($l[] | select(. == $x)) // null;
  def base: split("/") | last // "";
  def word: capture("\\A[ \t]*(?<w>[A-Za-z0-9_./+-]+)(?<r>[ \t\n;|&][\\s\\S]*)?\\z") // {w: "", r: ""} | .r //= "";
  def shown: . as $c | ($c.w | base | listed(tools)) as $p | if $p == null then null else ($c.r | word) as $n
    | (if $c.r | test("\\A[ \t]") then $n.w | listed(programs[$p] // []) else null end) as $s
    | $p + (if $s then " " + $s else "" end) + (if (if $s then $n.r else $c.r end) | test("[^ \t\n]") then " …" else "" end) end;
  def command_text: if type != "string" then "a command" else .[0:4096]
    | capture("\\A[ \t]*(?:[A-Za-z_][A-Za-z0-9_]*=[A-Za-z0-9_./:@%+,-]*[ \t]+)*(?<c>[\\s\\S]*)\\z").c | word
    | if (.w | base) == "bash" then (.r | word | if .w | base | listed(scripts) then "bash " + shown else null end) else shown end // "a command" end;
  def plain: explode | map(if . < 32 or (. >= 127 and . < 160) then 32 else . end) | implode;
  def file_text($wt): if type == "string" and ($wt // "") != "" and startswith($wt + "/") and (split("/") | index([".."]) | not)
    then ltrimstr($wt + "/") | plain | .[0:80] else "a file outside the worktree" end;
  def named($pre; $else): if type == "string" and test("\\A[A-Za-z0-9][A-Za-z0-9_.:-]{0,59}\\z") then $pre + . else $else end;
  def step($e; $t): {type: "step", at: (now | todate), event: $e, text: $t};
  .tool_name as $n | (.tool_input | if type == "object" then . else {} end) as $i
  | if $n == "Bash" then step("run"; "run: " + ($i.command | command_text))
    elif $n == "Write" then step("write"; "write " + ($i.file_path | file_text($wt)))
    elif $n == "Edit" then step("edit"; "edit " + ($i.file_path | file_text($wt)))
    elif $n == "NotebookEdit" then step("edit"; "edit " + ($i.notebook_path // $i.file_path | file_text($wt)))
    elif $n == "Skill" then step("skill"; $i.skill | named("/"; "a skill"))
    elif $n == "Agent" or $n == "Task" then step("agent"; $i.subagent_type | named("agent: "; "an agent"))
    else empty end'

lr_step() { # $1 event, $2 a text of our own → its line.  lr_step started "started (repo-builder)"
  jq -nc --arg e "$1" --arg t "$2" '{type: "step", at: (now | todate), event: $e, text: $t}'
}

# --- the size limit (FR-013) -------------------------------------------------------------------------------------------------
# The check and the write are two moments, and a lock would make hooks wait on each other: the room above LR_STEPS_MAX is for
# the calls that read the size at the same moment. noclobber lets one hook alone create <record>.full, so there is one `full` step.
lr_append() { # $1 the record, $2 a line of at most 400 bytes. One printf, so two hooks never mix their lines
  local size LC_ALL=C; [ ! -e "${1%.events.jsonl}.full" ] || return 0   # full is for good: a shorter step that would still fit is not added either
  size=$(wc -c 2>/dev/null < "$1") || return 0
  if [ "$((size + ${#2} + 1))" -le "$LR_STEPS_MAX" ]; then printf '%s\n' "$2" 2>/dev/null >> "$1"
  elif ( set -C; : > "${1%.events.jsonl}.full" ) 2>/dev/null; then lr_step full "the record is full — later steps are not kept" 2>/dev/null >> "$1"; fi
  return 0
}

# --- the passes of a session ---------------------------------------------------------------------------------------------------
# sessions/<sid>.<id>.pass.json: {id, stage, started, entry, dir, file, at, usd0}, one per item, for a session may hold several
# claims. `stage`, not `role`: prune_session_records (lane-lib.sh) keeps a file with a role for ever.
lr_pass_file() { printf '%s/%s.%s.pass.json\n' "$(lr_sessions)" "$1" "$2"; }   # $1 session id, $2 item
lr_put() { # $1 a file; stdin its new content → written whole or not at all, mode 600
  local t="${1%.json}.$$.json"   # a leftover in the sessions folder ends in .json, so the 30 days apply to it
  { ( umask 077; cat > "$t" ) && [ -s "$t" ] && mv -f "$t" "$1"; } 2>/dev/null || { rm -f "$t" 2>/dev/null; return 1; }
}
lr_session_passes() { # $1 session id → its pass files, the pass prepared last first. The newer file wins between two of one second
  local f at
  # shellcheck disable=SC2012  # names of our own making: a session id, an item id
  ls -1t "$(lr_sessions)/$1".*.pass.json 2>/dev/null | while IFS= read -r f; do
    at="$(jq -r '.at | strings' "$f" 2>/dev/null)" && [ -n "$at" ] && printf '%s\t%s\n' "$at" "$f"
  done | sort -s -r -k1,1 | cut -f2-
}
lr_record_ok() { # $1 a path → 0 for a plain file <runs>/<digits>/<a lane's record>, by no link and no `..` (NR-005)
  local base rest; base="$(lr_runs_base)"; rest="${1#"$base"/}"
  [ "$rest" != "$1" ] && [[ "$rest" =~ ^[0-9]+/${LR_FILE_RE}$ ]] && [ ! -L "$base/${rest%%/*}" ] && [ -f "$1" ] && [ ! -L "$1" ]
}
lr_event_file() { # $1 a pass file → the path of its record, or 1
  local f; f="$(jq -r 'select((.dir | type) == "string" and (.file | type) == "string") | "\(.dir)/\(.file)"' "$1" 2>/dev/null)"
  lr_record_ok "$f" && printf '%s\n' "$f"
}
lr_entry_of() { jq -r '.entry | strings' "$1" 2>/dev/null; }   # $1 a pass file → the path of its ledger entry
lr_claim_holds() { # $1 a pass file → 0 while the entry's claim is that pass's: the same start, a lane's and no launcher's (FR-004)
  local s; s="$(jq -r '.started | strings' "$1" 2>/dev/null)"; [ -n "$s" ] || return 1
  jq -e --arg s "$s" '.owner | type == "object" and .started == $s and .mode == "interactive" and .pid == null' "$(lr_entry_of "$1")" >/dev/null 2>&1
}
lr_worktree() { jq -r '.worktree | strings' "$(lr_entry_of "$1")" 2>/dev/null; }   # $1 a pass file → its item's worktree, or nothing
lr_forget_cost() { # $1 session id → the cost at the start of its passes is not known any more (FR-018)
  local f
  for f in "$(lr_sessions)/$1".*.pass.json; do
    [ -f "$f" ] || continue
    jq -c '.usd0 = null' "$f" 2>/dev/null | lr_put "$f"
  done
  return 0
}

# --- the start of a pass (session-launch.sh --prepare) -------------------------------------------------------------------------
lr_alive() { # $1 session id → 0 when the recorder gave a sign of life in the last 10 minutes; the hook of this very call may still write it
  local i=0 f; f="$(lr_sessions)/$1.alive.json"
  while [ -z "$(find "$f" -mmin -10 2>/dev/null)" ]; do [ "$i" -lt 9 ] || return 1; sleep 0.1; i=$((i + 1)); done
}
lr_begin() { # globals ID ROLE LANE CALLER_SID LEDGER RUNTAG → LR_EV and LR_PASS made, .current moved last; or 1, with LR_WHY
  local usd0
  LR_WHY="this session is not known"; lr_sid_ok "${CALLER_SID:-}" || return 1
  lr_forget_cost "$CALLER_SID"   # the session's other passes would hold this one's cost too, also when this one gets no record
  LR_WHY="the claim could not be read"; LR_LD="$("$LEDGER" dir 2>/dev/null)" && LR_AT="$(jq -r '.owner.started | strings' "$LR_LD/$ID.json" 2>/dev/null)" && [ -n "$LR_AT" ] || return 1
  LR_WHY="the recorder gave no sign of life in this session in the last 10 minutes"; lr_alive "$CALLER_SID" || return 1
  LR_WHY="the record could not be written"; LR_RD="$(lr_runs_dir "$LR_LD")"
  [ ! -L "$LR_RD" ] && { mkdir -p "$LR_RD" && chmod 700 "$LR_RD"; } 2>/dev/null || return 1   # the link first: chmod follows it (NR-005)
  LR_EV="$LR_RD/$ID.$RUNTAG.events.jsonl"
  ( umask 077; set -C; lr_step started "started ($LANE)" > "$LR_EV" ) 2>/dev/null && lr_record_ok "$LR_EV" || return 1
  LR_PASS="$(lr_pass_file "$CALLER_SID" "$ID")"
  usd0="$(jq -c '.usd | numbers' "$(lr_sessions)/$CALLER_SID.cost.json" 2>/dev/null)"
  lr_pass_json "$ID" "$ROLE" "$LR_AT" "$LR_LD" "$LR_RD" "${LR_EV##*/}" "${usd0:-null}" | lr_put "$LR_PASS" || return 1
  jq -nc --arg f "${LR_EV##*/}" --arg s "$LR_AT" --arg r "$ROLE" '{file: $f, started: $s, role: $r}' | lr_put "$LR_RD/$ID.current" || return 1
  lr_prune_item "$LR_RD" "$ID"
}
lr_pass_json() { # $1 id, $2 stage, $3 the claim's start, $4 ledger folder, $5 runs folder, $6 the record's name or "", $7 usd0 or null
  jq -nc --arg id "$1" --arg st "$2" --arg s "$3" --arg e "$4/$1.json" --arg d "$5" --arg f "$6" --argjson u "$7" \
    '{id: $id, stage: $st, started: $s, entry: $e, dir: $d, file: (if $f == "" then null else $f end), at: $s, usd0: $u}'   # at: the claim's own start, so the order survives /clear
}
lr_mark_unrecorded() { # a pass with no record has a pass file too, which names none: else its steps would go to an earlier pass of the session (FR-004)
  [ -n "$LR_AT" ] || return 0
  LR_PASS="$(lr_pass_file "$CALLER_SID" "$ID")"; lr_pass_json "$ID" "$ROLE" "$LR_AT" "$LR_LD" "" "" null | lr_put "$LR_PASS" || LR_PASS=""
}
lr_open() { # the pass's record, once the claim is held → RUNTAG names it, or is empty and LR_WHY says why. Always 0 (FR-001, FR-012)
  LR_EV=""; LR_PASS=""; LR_WHY=""; LR_AT=""; RUNTAG="$ROLE.$(date -u +%Y%m%dT%H%M%SZ).lane$$"
  lr_begin || { rm -f ${LR_EV:+"$LR_EV"} ${LR_PASS:+"$LR_PASS"} 2>/dev/null; LR_EV=""; LR_PASS=""; RUNTAG=""; lr_mark_unrecorded; }
  return 0
}
lr_note() { if [ -n "${RUNTAG:-}" ]; then echo "record: $RUNTAG"; else echo "record: none (${LR_WHY:-no record was opened})"; fi; }

# --- the end of a pass (session-launch.sh --finish) ------------------------------------------------------------------------------
# lr_end changes no file: when the run cannot be recorded the claim stays held, and a second --finish finds everything as it was.
lr_cost() { # $1 pass file, $2 cost file → the pass's cost, or "unknown": never a wrong number (FR-017, FR-018)
  jq -rn --slurpfile p "$1" --slurpfile c "$2" '$p[0] as $p | $c[0] as $c
    | if ($p.usd0 | type) == "number" and ($c.usd | type) == "number" and $c.at >= $p.at and $c.usd >= $p.usd0
      then (($c.usd - $p.usd0) * 10000 | round) / 10000 else "unknown" end' 2>/dev/null || echo unknown
}
lr_end() { # $1 <id>.prepare → RUNTAG (its tag, or empty), LR_EV, LR_PASS and LR_USD (a number or "unknown"). Always 0
  local ev; LR_EV=""; LR_PASS=""; LR_USD=unknown
  RUNTAG="$(jq -r '.tag | strings' "$1" 2>/dev/null)"
  ! lr_sid_ok "${CALLER_SID:-}" || LR_PASS="$(lr_pass_file "$CALLER_SID" "$ID")"
  [[ "$RUNTAG" =~ ^[A-Za-z0-9]+(\.[A-Za-z0-9]+)*$ ]] || { RUNTAG=""; jq -e 'has("file") and .file == null' "$LR_PASS" >/dev/null 2>&1 || LR_PASS=""; return 0; }
  ev="$(lr_runs_dir "${1%/*}")/$ID.$RUNTAG.events.jsonl"; ! lr_record_ok "$ev" || LR_EV="$ev"
  [ -n "$LR_PASS" ] || return 0
  # one tag, one pass. The claim cannot serve for this: a forwarded pass has lost it before --finish
  if [ "$(jq -r '.file | strings' "$LR_PASS" 2>/dev/null)" = "$ID.$RUNTAG.events.jsonl" ]; then LR_USD="$(lr_cost "$LR_PASS" "$(lr_sessions)/$CALLER_SID.cost.json")"
  else LR_PASS=""; fi
  return 0
}
lr_close() { # $1 the outcome, $2 the cost or "unknown" → the `done` step, over the size limit too, and the pass file gone. Always 0 (FR-005)
  [ ! -f "${LR_EV:-}" ] || jq -nc --arg o "$1" --arg u "${2:-unknown}" '($o | .[0:30]) as $o | ($u | tonumber? // null) as $u
    | {type: "step", at: (now | todate), event: "done", text: "done · \(if $u then "$\($u * 100 | floor / 100)" else "cost unknown" end) · \(if $o == "" then "no outcome" else $o end)",
       usd: $u, outcome: (if $o == "" then null else $o end)}' 2>/dev/null >> "$LR_EV"
  [ -z "${LR_PASS:-}" ] || rm -f "$LR_PASS" 2>/dev/null
  return 0
}

# --- a new conversation (session-start-context.sh) --------------------------------------------------------------------------------
lr_relink() { # $1 session id, $2 the lane's name, $3 the ledger folder → a pass file for each claim the lane holds, which names its record or none (FR-006)
  local f id s stage rd file pf
  rd="$(lr_runs_dir "$3")"
  for f in "$3"/*.json; do
    [ -f "$f" ] || continue
    IFS=$'\t' read -r id stage s < <(jq -r --arg n "$2" 'select((.owner | type) == "object" and .owner.session_name == $n and .owner.mode == "interactive" and .owner.pid == null)
      | [.id, .owner.role, .owner.started] | select(all(type == "string")) | @tsv' "$f" 2>/dev/null) || continue
    [ "$id.json" = "${f##*/}" ] || continue
    file="$(jq -r --arg s "$s" 'select(.started == $s) | .file | strings' "$rd/$id.current" 2>/dev/null)"
    [ -n "$file" ] && [ "${file%%.*}" = "$id" ] && lr_record_ok "$rd/$file" || file=""
    pf="$(lr_pass_file "$1" "$id")"
    [ "$(jq -r '"\(.started) \(.file // "")"' "$pf" 2>/dev/null)" = "$s $file" ] || lr_pass_json "$id" "$stage" "$s" "$3" "$rd" "$file" null | lr_put "$pf"
  done
  return 0
}

# --- what is kept (FR-014) -----------------------------------------------------------------------------------------------------------
lr_prune_item() { # $1 the runs folder, $2 id → the item's five newest streams and records together, with what belongs to each
  local old
  # shellcheck disable=SC2012  # names of our own making
  ls -1t "$1/$2".*.events.jsonl 2>/dev/null | sed -n '6,$p' | while IFS= read -r old; do
    rm -f "$old" "${old%.events.jsonl}.result.json" "${old%.events.jsonl}.result.json.err" "${old%.events.jsonl}.full"
  done
  return 0
}
lr_prune_old() { # every ledger's lane records 30 days after their last step, by name: a background run's stream keeps its own rule
  local f
  find "$(lr_runs_base)/" -mindepth 2 -maxdepth 2 -type f -name '*.lane*.events.jsonl' -mmin +43200 2>/dev/null | while IFS= read -r f; do
    [[ "${f##*/}" =~ ^${LR_FILE_RE}$ ]] && rm -f "$f" "${f%.events.jsonl}.full"
  done
  return 0
}
