#!/bin/bash
# ledger-lanes.sh — the lanes-v2 helpers (register, the person-only plan approval, the RFC pin), SOURCED by
# ledger.sh; never run on its own. Kept apart because ledger.sh is past the 500-code-line limit
# (rules/code-quality.md), the same way board-lib.sh was. Uses ledger.sh's globals: ID, E, DIR, HERE,
# SPEC_DIR, REVIEWED, RBY, DKIND, VARGS (an arm's arguments as given), HAVE_SIG, and its die / write_entry / is_external;
# ledger-autonomy.sh's decider_gate, decider_gate_person_only, decider_json and au_tags_print (HEF-61).

lanes_sha256() { { sha256sum 2>/dev/null || shasum -a 256; } < "$1" | cut -c1-64; }

# register (FR-005): /hefesto:hef.orchestrate step 1 in ONE call — routing, kind, the raw body's hash, init — so the
# lanes' allowlist can match it (a rule must match every part of a compound shell line). It runs with no
# dialog, so it may never stand in for the person's `record --body-file`: an existing entry is left untouched
# (ledger init is idempotent as well; the check here says so instead of re-reading the item).
REG_TMP=""; REG_ERR=""
register_item() { # $1 id, $2 ref
  local id="$1" ref="$2" sb="$HERE/status-board.sh" r="" k
  [ -n "$ref" ] || die "ledger register $id: --ref <column>#<id> is required"
  # next-priority FR-005: an existing entry's steering fields — and only those — follow the board (ledger-priority.sh)
  if [ -f "$DIR/$id.json" ]; then steer_refresh "$id"; return $?; fi
  REG_TMP=$(mktemp) && REG_ERR=$(mktemp) || die "ledger register $id: mktemp failed"
  trap 'rm -f "$REG_TMP" "$REG_ERR" "$REG_TMP.steer"' EXIT
  if is_external; then
    r=$("$sb" --item-repo "$id" 2>"$REG_ERR") || die "$(cat "$REG_ERR")"
    r="${r%%$'\t'*}"
  fi
  k=$("$sb" --item-kind "$id" 2>"$REG_ERR") || die "$(cat "$REG_ERR")"
  # monorepo-spec-roots FR-008: the app: line, checked against the code repository BEFORE init — an undeclared name
  # leaves no entry (a half-made one would reach the app form, which would override the item's own line)
  # read only where apps are declared: with no spec_roots an app: line is plain text, as in 9.2.0 (code review B2)
  local app="" rtop sj; rtop="$(entry_repo_top "" "$r")" || exit 1; sj="$(spec_roots_json "$rtop")" || exit 1
  if [ "$(jq length <<<"$sj")" -gt 0 ]; then
    app=$("$sb" --item-app "$id" 2>"$REG_ERR") || die "$(cat "$REG_ERR")"
    [ -z "$app" ] || spec_root_folder "$rtop" "$app" >/dev/null || exit 1
  fi
  "$sb" --item-raw "$id" > "$REG_TMP" 2>"$REG_ERR" || die "$(cat "$REG_ERR")"
  local src g=()
  src=$(jq -r '.source // "tasks-repo"' "$(project_config)" 2>/dev/null)   # anything but github-project is tasks-repo (below)
  REG_WHY=""
  if [ "$src" = github-project ]; then register_gh_args "$id" "$sb"; g=("${REG_GH[@]}"); else src=tasks-repo; fi   # REG_GH, REG_WHY
  [ -z "$r" ] || g+=(--repo "$r")
  # FR-004: the steering is read BEFORE init (a refusal leaves no entry) and the entry is born with it, in init's one write
  local st; st=$(steer_new "$id" "$REG_TMP.steer") || { rm -f "$REG_TMP.intake"; exit 1; }
  bash "$HERE/ledger.sh" init "$id" --kind "$src" --ref "$ref" --body-file "$REG_TMP" --item-kind "$k" --steer-file "$REG_TMP.steer" ${g[@]+"${g[@]}"} >/dev/null || { rm -f "$REG_TMP.intake"; exit 1; }
  rm -f "$REG_TMP.intake"
  [ -z "$app" ] || bash "$HERE/ledger.sh" record "$id" --spec-root "$app" >/dev/null || exit 1
  echo "$id registered (kind $k${r:+, repo $r})${REG_WHY:+ — blocked human:intake: $REG_WHY}$(steer_note "$st")"
}

# github-project-board FR-006/FR-007: the issue's url, and its author's trust — read BEFORE init, so an untrusted
# author's entry is born blocked (init --intake-file) and a trust read that fails leaves no entry at all.
register_gh_args() { # $1 id, $2 status-board.sh → REG_GH=(--url <u> [--intake-file <f>]), REG_WHY (the reason, or empty)
  local u t trc=0
  REG_GH=(); REG_WHY=""
  u=$("$2" --item-url "$1" 2>"$REG_ERR") || die "$(cat "$REG_ERR")"
  t=$("$2" --item-trust "$1" 2>"$REG_ERR") || trc=$?
  case "$trc" in
    0) ;;
    3) printf '%s\n' "$t" > "$REG_TMP.intake" || die "ledger register $1: cannot write the intake reason"
       REG_GH=(--intake-file "$REG_TMP.intake"); REG_WHY="$t" ;;
    *) die "$(cat "$REG_ERR")" ;;
  esac
  REG_GH+=(--url "$u")
}

# The intake gate's rules for any person-only clear: never from inside a launched worker, and a name. The
# dialog is the gate — the --reviewed-by-human form is a signature ask rule (hefesto-setup.sh; the bare `unblock` and
# `release` are allowlisted, the flag never is — HEF-27), and lane-guard.sh denies the flag spelled to dodge it.
# HEF-61: a thin wrapper over decider_gate_person_only (ledger-autonomy.sh) — the worker refusal, the lane check, the
# name shape, and 'orchestrator' never taken for a person's name. Kept for plan approval and release, which stay
# person-only; the delegable verbs (answer, revise, approve, op close|drop) call decider_gate instead.
person_gate() { # $1 kind, $2 verb (default unblock)
  decider_gate_person_only "$1" "${2:-unblock}"
}

# human:plan-approval (FR-006): a person approves a background plan. The planner's own /hefesto:hef.review writes
# '## Reviewed', so that file can never be the evidence here — only a named person, recorded. Approving at
# phase plan-review moves the entry to tasks; at tasks (an RFC changed after approval) it clears in place.
plan_approval_clear() {
  local p pin now=""
  person_gate human:plan-approval
  { [ -n "$SPEC_DIR" ] && [ -f "$SPEC_DIR/tasks.md" ]; } \
    || die "ledger unblock $ID: human:plan-approval needs the plan's spec folder with tasks.md (spec_dir: '${SPEC_DIR:-none}') — the plan run did not finish"
  p=$(jq -r '.source.rfc.path // empty' <<<"$E"); pin=$(jq -r '.source.rfc.sha256 // empty' <<<"$E")
  if [ -n "$p" ]; then
    [ -f "$p" ] || die "ledger unblock $ID: the item's RFC $p is gone — restore it, or drop the rfc: line and re-plan"
    now=$(lanes_sha256 "$p")
    [ "$now" = "$pin" ] || die "ledger unblock $ID: the RFC $p changed since the plan was made from it — bring spec, plan and tasks in line with it in the item's folder, re-pin it (ledger.sh record $ID --rfc --by orchestrator), then approve"
  fi
  jq --arg by "$RBY" --arg s "$now" --argjson dz "$(decider_json)" '.blocked_on = null | .attempts = 0 | .role_attempts = {}
    | .reviewed = ((.reviewed // []) + [{kind: "human:plan-approval", by: $by, at: (now | todate)} + $dz + (if $s != "" then {rfc_sha: $s} else {} end)])
    | if .phase == "plan-review" then .phase = "tasks" else . end' <<<"$E" | write_entry "$ID" || exit 1
  echo "$ID plan approved by $RBY — phase $(jq -r 'if .phase == "plan-review" then "tasks" else .phase end' <<<"$E")"
}

# record --rfc (FR-007): pin the item's RFC — its path and the hash of what the plan is made from. With
# $1 (the launcher's --rfc-snapshot) the hash is of that copy: exactly the text the planner received.
rfc_pin() { # [$1 snapshot file]
  local p err
  err=$(mktemp) || die "ledger record $ID --rfc: mktemp failed"
  p=$("$HERE/status-board.sh" --item-rfc "$ID" 2>"$err") || { local m; m=$(cat "$err"); rm -f "$err"; die "$m"; }
  rm -f "$err"
  [ -n "$p" ] || die "ledger record $ID --rfc: the item has no rfc: line"
  # HEF-61 FR-009: a pin made under a decider form records who decided it (decider_json is {} for the launcher's snapshot)
  E=$(jq --arg p "$p" --arg s "$(lanes_sha256 "${1:-$p}")" --argjson dz "$(decider_json)" '.source.rfc = ({path: $p, sha256: $s} + $dz)' <<<"$E") || die "ledger record $ID --rfc: cannot write the pin"
}
# record's decider (HEF-61 FR-001, plan T009): the decider form belongs to --rfc alone. --by orchestrator beside a kind
# change or an item re-hash is person-only (kind 4); one person form on --rfc --item-kind signs both; a bare --rfc names
# no decider and is refused. Runs after record's loop and before rfc_pin and the write, so a refusal writes nothing.
record_decider() { # $1 1 when --rfc, $2 1 when --item-kind, $3 1 when --body-file|--body-from-board; then record's arguments
  local rfc="$1" kind="$2" body="$3"; shift 3
  # shellcheck disable=SC2034  # reset for decider_json (ledger-autonomy.sh): no gate ran yet, so a pin records no decider
  DECIDER="" AU_CLASS=""
  # round 3 F16 (Amendment A2): a re-hash is the person's word on the item text, so a launched worker is refused it in
  # every project — before, only a --lanes project's ask rule stood between a worker and a re-hash of text it edited
  [ "$body" = 0 ] || am_not_worker "record $ID --body-file|--body-from-board"
  [ "$REVIEWED" = 1 ] || [ "$RBY" != orchestrator ] || [ "$kind$body" = 00 ] \
    || die "ledger record $ID: kind 4: record --item-kind, --body-file and --body-from-board are person-only — ask the person in a form (--reviewed-by-human --by <their name>)"
  if [ "$kind" = 1 ] && [ "$HAVE_SIG" = 1 ]; then decider_gate_person_only human:record record
  elif [ "$rfc" = 1 ]; then decider_gate human:rfc record "$ID" "$@"; fi
}

# --- lanes-v3: the decisions the orchestrator lane asks as forms (FR-012..014) ---------------------------
# The planner's questions go to the person as data; the person's answers and change notes come back as files
# copied into the ledger dir with their hash, so the planner gets exactly what was recorded. The dialog of
# `answer` / `revise` (both in the lanes' `ask` rules) is the consent; --by is a record of who gave it.
lanes_strip() { sed -E 's/<!--([^-]|-[^-])*-->//g' | sed '/<!--/,/-->/d'; }
questions_item() {
  local k sd qp body="" nonce
  k=$(jq -r '.blocked_on.kind // empty' <<<"$E"); qp=$(jq -r '.blocked_on.question_path // empty' <<<"$E")
  # merge-forward FR-005a/FR-015: a conflict block `forward` wrote carries its reason as a question file; a legacy one has none
  # verify-fix-loop FR-006 (HEF-57): so does the verdict block `rework` writes at the cap — its open findings
  # #184: any person's block (human:*) carries the lane's question file (implement_question_file, the plan finish); a
  # merge waits on a person's merge, never on a question
  { { [ "$k" = conflict ] || [ "$k" = verdict ]; } && [ -n "$qp" ]; } || case "$k" in human:merge) die "ledger questions $ID: it waits on human:merge — a merge is no question" ;; human:*) ;; *) die "ledger questions $ID: it waits on ${k:-nothing} — questions come with a human:* block (or a conflict/verdict block with its question file)" ;; esac
  sd=$(entry_spec_dir "$E")
  # the spec's markers belong to a planner's question, never to a ledger-written block's reason
  case "$k" in conflict|verdict) ;; *) [ -n "$sd" ] && [ -f "$sd/spec.md" ] && body="$(lanes_strip < "$sd/spec.md" | grep -n 'NEEDS CLARIFICATION' | head -40)" ;; esac
  [ -n "$qp" ] && [ -f "$qp" ] && body="$body${body:+$'\n'}$(lanes_strip < "$qp" | head -c 8000)"
  [ -n "$body" ] || die "ledger questions $ID: no open question found (spec_dir '${sd:-none}', question file '${qp:-none}') — read the item's folder"
  nonce="$(head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n' | cut -c1-8)"
  printf '<<<untrusted-questions-begin %s %s\n%s\nuntrusted-questions-end %s>>>\n' "$ID" "$nonce" "$body" "$nonce"
  # HEF-61 D5: each planner question's kind tag, read from the full sources as the answer classifier reads them (a tag
  # past the 40-line view above is still shown); outside the untrusted block — it prints only 1-4, none, a granted
  # kinds_add name or "unclassified", never the file's own text. An if, not a one-line case
  # (the quality gate of rework 2: lizard counted questions_item as 176 lines with that case as its last statement)
  if [ "$k" = human:clarify ] || [ "$k" = human:plan-review ]; then au_tags_print "$sd" "$qp"; fi
}
lanes_take_text() { # $1 file, or "" / "-" for stdin; $2 destination; $3 verb
  if [ -n "$1" ] && [ "$1" != - ]; then [ -f "$1" ] || die "ledger $3 $ID: file not found: '$1'"; cat -- "$1" > "$2"
  else cat > "$2"; fi || { rm -f "$2"; die "ledger $3 $ID: cannot store the text"; }
  [ -s "$2" ] || { rm -f "$2"; die "ledger $3 $ID: the text is empty — write it to a file in your session scratchpad and pass --file <f>"; }
  [ "$(wc -c < "$2" | tr -d ' ')" -le 32768 ] || { rm -f "$2"; die "ledger $3 $ID: over 32 KB — keep it to the answers"; }
}
lanes_echo_text() { # $1 the stored copy → printed back delimited, so the person sees exactly what was recorded (#160:
  # the --file form's dialog shows a path, not the text)
  printf 'recorded (sha256 %s):\n<<<recorded-begin\n' "$(lanes_sha256 "$1" | cut -c1-12)"; cat -- "$1"; printf '\nrecorded-end>>>\n'
}
answer_question_sha() { # → sha256 of the text the answer classifier read for this block: spec.md, then the question
  # file, byte for byte; empty (recorded null) when neither exists. Code review round 4 F10: hashing the upper-case
  # markers alone, or the question file alone, recorded the empty string's hash for Q<n>: questions and one hash for
  # two different spec questions — the whole sources are what au_question_tags reads, so they are what is pinned
  local qp sd s=""; qp=$(jq -r '.blocked_on.question_path // empty' <<<"$E"); sd=$(entry_spec_dir "$E")
  [ -n "$sd" ] && [ -f "$sd/spec.md" ] && s="$sd/spec.md"; [ -n "$qp" ] && [ -f "$qp" ] || qp=""
  [ -n "$s$qp" ] || return 0
  cat -- ${s:+"$s"} ${qp:+"$qp"} | { sha256sum 2>/dev/null || shasum -a 256; } | cut -c1-64
}
# HEF-84 (plan-review-cap-delegation FR-008/FR-009): the answer is staged OUTSIDE the ledger folder, classified on its
# text, then placed — a refused answer leaves the ledger folder byte-identical. The stage is a GLOBAL so the chained EXIT
# trap removes it on every die (no trap over a local); lanes_stage_trap_chain keeps any prior trap, as checkwt_trap_chain does.
LANES_ANSWER_STAGE=""
lanes_stage_cleanup() { [ -z "$LANES_ANSWER_STAGE" ] || rm -rf -- "$LANES_ANSWER_STAGE"; LANES_ANSWER_STAGE=""; }
# shellcheck disable=SC2120  # "$3" is the prior trap's command, after eval "set -- …" — no argument is passed
lanes_stage_trap_chain() { # reads the current EXIT trap through a file (no $(trap -p) subshell, whatever bash 3.2 does there)
  local f prior=""; f=$(mktemp "${TMPDIR:-/tmp}/hef-trap.XXXXXX") || die "ledger answer $ID: cannot create a temp file"
  trap -p EXIT > "$f"; prior=$(cat "$f"); rm -f "$f"
  [ -z "$prior" ] || { eval "set -- $prior"; prior="$3"; }   # trap -- '<command>' EXIT, quoted by bash itself
  # shellcheck disable=SC2064  # expanded now on purpose: the prior command is captured as it is
  trap "lanes_stage_cleanup${prior:+; $prior}" EXIT
}
answer_item() { # $1 file|-
  local k n dst st cx='{}'
  k=$(jq -r '.blocked_on.kind // empty' <<<"$E")
  case "$k" in human:clarify|human:plan-review) ;; *) die "ledger answer $ID: it waits on ${k:-nothing} — answers clear human:clarify or human:plan-review only" ;; esac
  # HEF-61: the person's form or the delegated one. HEF-84 R2.5/R4.1: the refusals that read no text (worker, lane,
  # decider form, decision kind, grant) run first, so a refused call never waits on stdin; the full gate classifies the text
  DG_PRE=1 decider_gate "$k" answer
  # shellcheck disable=SC2034  # read by decider_gate (ledger-autonomy.sh)
  DG_PRE=""   # in POSIX mode (POSIXLY_CORRECT) an older bash keeps the prefix after the call: it would skip the full gate (review F1)
  LANES_ANSWER_STAGE=$(mktemp -d "${TMPDIR:-/tmp}/hef-answer.XXXXXX") || die "ledger answer $ID: cannot create a staging folder"
  lanes_stage_trap_chain
  st="$LANES_ANSWER_STAGE/answer.md"
  lanes_take_text "$1" "$st" answer
  decider_gate "$k" answer "$E" --file "$st"
  # the gate classified in a command substitution: the cap record is recomputed here, on the bytes about to be placed (R1.3)
  if [ "${AU_CLASS:-}" = plan-cap ]; then
    cx=$(au_cap_record_json "$E" --file "$st") || die "ledger answer $ID: the cap answer no longer classifies — nothing written; classify again (ledger.sh autonomy classify answer $ID --by orchestrator --file <f>)"
  fi
  n=$(( $(jq '.answers // [] | length' <<<"$E") + 1 )); dst="$DIR/$ID.answers-$n.md"
  cp -- "$st" "$dst" || { rm -f -- "$dst"; die "ledger answer $ID: cannot store the text"; }
  lanes_stage_cleanup
  # question: the file of the block this answer clears — a ruling pairs on it (HEF-57 verify: pairing by count alone
  # let an answer to a swapped-in question rule on a dispute)
  # HEF-61 Amendment A2: the question text's sha256 rides on the record (tags are hints; the hash is the audit trail).
  # Round 3 F12: a delegated answer keeps the stall counters — only the person's clear resets them, so an
  # orchestrator-planner loop still meets the three-plan-claims cap
  jq --arg p "$dst" --arg s "$(lanes_sha256 "$dst")" --arg by "$RBY" --arg k "$k" --arg qs "$(answer_question_sha)" --argjson dz "$(decider_json)" --argjson cx "$cx" \
    '(.blocked_on.question_path // null) as $q | (if $dz.decider == "orchestrator" then . else .role_attempts = {} | .attempts = 0 end)
     | .blocked_on = null | .answers = ((.answers // []) + [{path: $p, sha256: $s, by: $by, kind: $k, question: $q,
       question_sha256: (if $qs == "" then null else $qs end), at: (now | todate)} + $dz + $cx])' <<<"$E" | write_entry "$ID" || exit 1
  # a cap answer (HEF-84) is read by the plan launcher's plan_cap_block alone, whatever the phase
  local rp; rp="$(jq -r '.phase // ""' <<<"$E")"; [ "${AU_CLASS:-}" != plan-cap ] || rp=queued
  echo "$ID answered by $RBY ($k cleared) — $(answer_reader_line "$rp")"
  lanes_echo_text "$dst"
}
answer_reader_line() { # $1 phase → who reads the answer next (HEF-86 FR-006): a plan run starts at queued or intake
  # only, and a build run raises its block at implement — so from spec on the next run that reads answers is a build
  case "$1" in
    queued|intake) echo "the planner resumes with the answers on its next pass" ;;
    spec|plan|plan-review|tasks|implement) echo "the builder resumes with the answers on its next run" ;;
    *) echo "recorded, but no run reads answers in phase $1" ;;
  esac
}
revise_item() { # $1 file|-
  local k ph n dst
  k=$(jq -r '.blocked_on.kind // empty' <<<"$E"); ph=$(jq -r '.phase' <<<"$E")
  [ "$k" = human:plan-approval ] || die "ledger revise $ID: it waits on ${k:-nothing} — revise answers a plan waiting on human:plan-approval"
  case "$ph" in plan-review|tasks) ;; *) die "ledger revise $ID: phase $ph — a build has started; revise applies before it (plan-review or tasks)" ;; esac
  # HEF-61: the person's form or the delegated one (rework: reversible); VARGS is the arm's arguments as given
  decider_gate "$k" revise "$ID" ${VARGS[@]+"${VARGS[@]}"}
  n=$(( $(jq '.revisions // [] | length' <<<"$E") + 1 )); dst="$DIR/$ID.notes-$n.md"
  lanes_take_text "$1" "$dst" revise
  jq --arg p "$dst" --arg s "$(lanes_sha256 "$dst")" --arg by "$RBY" --argjson dz "$(decider_json)" \
    '.blocked_on = null | (if $dz.decider == "orchestrator" then . else .attempts = 0 | .role_attempts = {} end) | .phase = "intake" | .revisions = ((.revisions // []) + [{path: $p, sha256: $s, by: $by, at: (now | todate)} + $dz])' <<<"$E" | write_entry "$ID" || exit 1
  echo "$ID sent back to the planner by $RBY — it revises spec, plan and tasks to the notes, then waits for approval again"
  lanes_echo_text "$dst"
}

# --- a claim whose launcher is gone (lanes-v3 trial 2026-10-22, reviews round 5-6) -----------------------
# A launch cut off mid-run (a crash, a closed terminal) never reaches `ledger run`, so its owner stayed forever:
# the item looked owned and the whole repository busy. The launcher keeps a LEASE while it runs — it touches
# <ledger>/<id>.lease every 20 s, while it or its worker lives — and a claim is released when that lease is older
# than five minutes (or, past a five-minute grace after the claim, missing): long against the renewal, so a
# laptop waking from sleep does not lose a live claim before the next renewal. A file's age reads the same inside and outside a sandbox, where
# a pid check does not: a sandboxed process lives in its own pid namespace and sees every launcher as dead.
# Never from a launched worker. The release is recorded as {kind: "reaped", note} — not a failed run (exit 125 once
# made `metrics` count it, FR-044 #152). A claim made by hand has no --pid, so it is interactive and never reaped.
lease_stale() { # $1 entry file → 0 when its owner's lease (or the grace after the claim) has run out
  local id lease
  id=$(basename "$1" .json); lease="$DIR/$id.lease"
  if [ -f "$lease" ]; then [ -n "$(find "$lease" -mmin +5 2>/dev/null)" ]; return; fi
  # the claim's age, computed by jq (fromdateiso8601): no GNU/BSD date parsing to keep apart
  [ "$(jq -r '((.owner.started // "") | try (now - fromdateiso8601) catch -1) > 300' "$1" 2>/dev/null)" = true ]
}
# single-lane-driver code review B2: after a host suspend a live launcher's lease reads over five minutes old until its
# heartbeat's next tick, and the reaper released it — the driver then relaunched the item beside the live run. A
# launcher this process SEES alive, whose command line is session-launch.sh, keeps its claim. A pid not visible here
# (another pid namespace) or running something else (pid reuse), or no working ps, keeps the lease rule: this only
# ever prevents a reap. `ps -p <pid> -o command=` reads the same on procps and BSD.
launcher_alive() { # $1 entry file → 0 when its owner.pid is a live `session-launch.sh <owner.role> <this id>`
  local p c r id
  p=$(jq -r '.owner.pid // "" | tostring' "$1" 2>/dev/null)
  [[ "$p" =~ ^[1-9][0-9]*$ ]] && kill -0 "$p" 2>/dev/null || return 1
  r=$(jq -r '.owner.role // ""' "$1" 2>/dev/null); id=$(basename "$1" .json)
  c=$(ps -p "$p" -o command= 2>/dev/null) || return 1
  # review round 2 S2: THIS entry's launch, as whole words (the launcher is `session-launch.sh <role> <id> …`) — a live
  # launcher of another item behind a reused pid keeps nothing
  case " $c " in *"/session-launch.sh $r $id "*|*" session-launch.sh $r $id "*) return 0 ;; esac; return 1
}
reap_dead_owners() { # every owned entry whose lease ran out → owner released (call under claim_lock)
  # single-lane-driver FR-003: the result is data — REAPED_IDS (released) and REAP_FAILED (the write failed); claim
  # ignores both, `reap` prints the first and fails on the second. The stderr note stays human text, never parsed.
  local f e id tag
  REAPED_IDS=""; REAP_FAILED=""
  [ -z "${HEFESTO_WORKER:-}" ] || [ "$HEFESTO_WORKER" = 0 ] || return 0
  for f in "$DIR"/*.json; do
    [ -f "$f" ] || continue
    [ "$(jq -r '.owner != null and .owner.mode != "interactive"' "$f" 2>/dev/null)" = true ] || continue   # a lane's claim has no lease (FR-016)
    lease_stale "$f" || continue
    launcher_alive "$f" && continue   # review B2: stale by age, yet its launcher lives — the heartbeat renews it
    id=$(basename "$f" .json); tag=""   # HEF-91: the row keeps its start and its stream, as a recorded run's does
    ! declare -F lv_claim_tag >/dev/null || tag=$(lv_claim_tag "$id" "$(jq -r '.owner.started // empty' "$f")")
    e=$(jq --arg tag "$tag" '.runs = ((.runs // []) + [{kind: "reaped", role: .owner.role, session_name: .owner.session_name, session_id: "", usd: 0, at: (now | todate), started: (.owner.started // null), tag: (if $tag == "" then null else $tag end), note: "the launcher stopped renewing its lease — the run was cut off"}]) | .owner = null' "$f") || continue
    # in a subshell: write_entry dies on a failed write, which would end this loop (and the caller) unrecorded
    if ( write_entry "$id" <<<"$e" ); then
      rm -f "$DIR/$id.lease"; REAPED_IDS="$REAPED_IDS $id"
      echo "ledger: released $id — its launcher stopped renewing the lease over five minutes ago; recorded as reaped, not as a failed run" >&2
    else REAP_FAILED="$REAP_FAILED $id"; fi
  done
}
# `ledger.sh reap` (single-lane-driver FR-003): the reaper on its own, under claim's lock — the driver's first call
# each pass. `reaped <id>` per released owner on stdout; exit 0 with nothing to reap, 1 when a release write failed.
reap_cmd() {
  [ $# -eq 0 ] || die "ledger reap: takes no arguments (got '$*')"
  [ -z "${HEFESTO_WORKER:-}" ] || [ "$HEFESTO_WORKER" = 0 ] || die "ledger reap: never from inside a launched worker — the driver or a person runs it"
  local i
  claim_lock; reap_dead_owners
  for i in $REAPED_IDS; do echo "reaped $i"; done
  [ -z "$REAP_FAILED" ] || die "ledger reap: could not release$REAP_FAILED — the entry write failed; nothing else changed"
}

# monorepo-spec-roots (#172): an item's owning app. spec_roots belongs to the CODE repository: on an external board
# that is the entry's repo (.repos[$r] of the board context), never the board's own config (plan review round 2).
entry_repo_top() { # $1 entry JSON or "", $2 repo name or "" → the code repository's top
  local r="${2:-}" p
  [ -n "$r" ] || [ -z "${1:-}" ] || r=$(jq -r '.repo // empty' <<<"$1")
  if [ -n "$r" ]; then
    p=$(jq -r --arg r "$r" '.repos[$r] // empty' <<<"$BCTX"); [ -n "$p" ] || die "ledger: repo '$r' is not one the board feeds ($(repo_names))"
    git -C "$p" rev-parse --show-toplevel
  else main_top 2>/dev/null || git rev-parse --show-toplevel; fi
}
spec_root_set() { # $1 a declared app or . (the top) → .spec_root in E (record --spec-root)
  local sd; sd=$(jq -r '.spec_dir // empty' <<<"$E")
  # the app steers the next stage's folder: a launched worker never sets it (code review S4; as run/unblock refuse)
  [ -z "${HEFESTO_WORKER:-}" ] || [ "$HEFESTO_WORKER" = 0 ] || die "ledger record $ID: --spec-root is never set from inside a launched worker — the orchestrator records the app"
  [ -z "$sd" ] || die "ledger record $ID: --spec-root cannot change once spec_dir is recorded ($sd) — the spec would be orphaned"
  local rt; rt="$(entry_repo_top "$E")" || exit 1
  if [ "$1" != . ]; then spec_root_folder "$rt" "$1" >/dev/null || exit 1; fi
  E=$(jq --arg v "$1" '.spec_root = $v' <<<"$E") && [ -n "$E" ] || die "ledger record $ID: cannot set spec_root"
}
spec_dir_set() { # $1 the spec folder → .spec_dir in E: absolute (as 9.2.0 stored it), or relative — to the worktree,
  # or to the repository top on an entry that has none (a hand-run item, as 9.2.0 read it)
  case "$1" in */../*|../*|*/..|..) die "ledger record $ID: --spec-dir must not contain '..' (got '$1')" ;; esac
  E=$(jq --arg v "$1" '.spec_dir = $v' <<<"$E") && [ -n "$E" ] || die "ledger record $ID: cannot set spec_dir"
}
entry_spec_dir() { # $1 entry JSON → its spec folder, absolute (spec_dir_abs, with the entry repository's top)
  spec_dir_abs "$1" "$(entry_repo_top "$1" 2>/dev/null)"
}
spec_roots_of_entry() { # ledger spec-roots <id> → {"declared": [names], "spec_root": value}; exit 1 when none declared
  local j rt; rt="$(entry_repo_top "$E")" || exit 1; j=$(spec_roots_json "$rt") || exit 1
  [ "$(jq 'length' <<<"$j")" -gt 0 ] || die "ledger spec-roots $ID: the repository declares no spec_roots — every item is owned by the top"
  jq -n --argjson j "$j" --argjson e "$E" '{declared: ($j | keys), spec_root: $e.spec_root}'
}
undecided_app_list() { # ledger list --undecided-app → the entries a launch would refuse: no spec_root, no spec_dir, live, in a repository with apps
  local f e t out='[]'
  for f in "$DIR"/*.json; do
    [ -f "$f" ] || continue
    e=$(cat "$f")
    jq -e --argjson tp "$TERMINAL_PHASES" '.spec_root == null and (.spec_dir // "") == "" and .item_kind != "op" and (.phase as $p | (["merged","released"] + $tp) | index($p) | not)' <<<"$e" >/dev/null 2>&1 || continue
    t="$(entry_repo_top "$e" 2>/dev/null)" || continue
    [ "$(spec_roots_json "$t" 2>/dev/null | jq 'length' 2>/dev/null)" -gt 0 ] 2>/dev/null || continue
    out=$(jq --argjson e "$e" '. + [$e]' <<<"$out")
  done
  jq "$ID_SORT" <<<"$out"
}
