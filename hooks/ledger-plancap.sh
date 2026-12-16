# shellcheck shell=bash
# ledger-plancap.sh — the plan-review cap answer (HEF-84, spec plan-review-cap-delegation FR-003..FR-010). SOURCED by
# ledger.sh behind `[ -f ] || die`, right after ledger-autonomy-cmds.sh; never run on its own. Uses ledger.sh's and
# ledger-autonomy.sh's globals and helpers (HERE, au_line, au_open_round, au_answer_sources, au_under_32k,
# au_strip_comments, au_question_tags, au_tags_verdict, au_kinds_added, AU_PLAN_PHASES, AU_RSD, AU_RQP, AU_WHY).
#
# A human:plan-review block at the review's round cap, whose last round asked for no decision, may be cleared by the
# orchestrator with exactly one of two fixed answers — never free text. Every other plan-review block stays the
# person's: a decision (in the round, the question file or spec.md), a NEEDS CLARIFICATION marker, a non-none
# {kind: …} tag, a vulnerability or incident item, a block that is not the cap's, a builder's block. Each check below
# refuses with one au_line (rc 3), so the decider gate's two halves hold on this arm too; delegable only when all pass.
#
# The fixed answers. hef.orchestrate.md and docs/install.md quote them byte for byte (a smoke row compares them).
AU_CAP_A1="apply the last round's changes and approve"
AU_CAP_A2="approve the revision as it stands"
AU_CAP_K4="kind 4: unclassified — the plan-review gate's block (its round cap) is the person's call on the plan"
AU_CAP_FREE="kind 4: unclassified — at the plan-review cap the orchestrator answers only with one of the two fixed answers"
AU_CAP_DEC="kind 1: architecture/security — the last plan-review round asked for a decision: the plan is the person's call"
AU_CAP_ANSWER=""; AU_CAP_STATE=""; AU_CAP_SHA=""

au_cap_sha() { { sha256sum 2>/dev/null || shasum -a 256; } < "$1" | cut -c1-64; }
au_cap_decision_file() { # $1 entry — the question file read raw, before the sources check: today's kind 1 line
  local qp; qp=$(jq -r '.blocked_on.question_path // empty' <<<"$1" 2>/dev/null) || qp=""
  if [ -n "$qp" ] && [ -f "$qp" ] && grep -qF '[DECISION]' "$qp" 2>/dev/null; then
    au_line "kind 1: architecture/security — a plan-review [DECISION] is the person's call on the plan"; return
  fi
}
au_cap_item_kind() { # $1 entry — FR-007: a vulnerability or incident item's plan is the person's (absent = feature)
  local k; k=$(jq -r '[.item_kind, .intake_kind] | map(select(. == "vulnerability" or . == "incident")) | first // empty' <<<"$1") || return 1
  [ -z "$k" ] || { au_line "kind 4: unclassified — the item is of kind $k: its plan is the person's call at the plan-review cap"; return; }
}
au_cap_planner_block() { # $1 entry — FR-004: a planner's block, as the clarify arm requires (only the plan launcher prints the cap block)
  local ph; ph=$(jq -r '.phase // empty' <<<"$1") || return 1
  case "$AU_PLAN_PHASES" in *" $ph "*) ;; *) au_line "kind 4: unclassified — a human:plan-review block at phase ${ph:-none} is not a planner's"; return ;; esac
  ! au_open_round "$1" || { au_line "kind 4: unclassified — an open rework or merge-forward round: its question is not a planner's"; return; }
}
au_cap_log_read() { # $1 the log — in a subshell that sourced plan-review-lib.sh → "<segment kind>\t<round>\t<cap>" (0),
  # a reason (4), or 5 when the last round asked for a decision
  local cap kind n
  cap=$(prr_segment_cap "$1"); kind=$(prr_segment_kind "$1")
  [ -n "$cap" ] && [ -n "$kind" ] || { echo "its last segment line does not parse"; return 4; }
  [ "$kind" != "person review" ] || { echo "a person review segment"; return 4; }
  n=$(prr_rounds_in_segment "$1")
  [ "$n" = "$cap" ] || { echo "round $n of cap $cap: the cap is not reached"; return 4; }
  au_cap_last_round "$1" || return
  printf '%s\t%s\t%s\n' "$kind" "$n" "$cap"
}
au_cap_last_round() { # $1 the log → 0 when the open segment's last round is REVISE_PLAN, one `decision: no`, no [DECISION];
  # else a reason (4) or 5 (a decision). Split from au_cap_log_read to keep each under the complexity limit
  local blk v
  # the open segment's last round, up to the next round or segment line (findings cannot forge either; a findings
  # heading such as `## Suggested Changes` stays inside the round, so a [DECISION] after it is still read)
  blk=$(awk '/^## Segment /{b=""; next} /^## Round /{b=""} {b=b $0 "\n"} END{printf "%s", b}' "$1")
  v=$(head -1 <<<"$blk" | awk '{print $NF}')
  [ "$v" != NEEDS_DISCUSSION ] || return 5
  ! grep -qx 'decision: yes' <<<"$blk" || return 5
  [ "$(grep -c '^decision:' <<<"$blk")" = 1 ] && grep -qx 'decision: no' <<<"$blk" || { echo "the last round has no single decision: line"; return 4; }
  [ "$v" = REVISE_PLAN ] || { echo "the last round's verdict is not REVISE_PLAN"; return 4; }
  # R4.2: the log is the helper's, the question file the planner's — the round's own findings decide, as a substring
  ! grep -qF '[DECISION]' <<<"$blk" || return 5
}
au_cap_log_plain() { # $1 the log — FR-004; runs BEFORE au_under_32k: `wc -c` on a FIFO, or on a link to /dev/zero, never
  # returns (review of HEF-84: classify and answer hung). -f is false for a FIFO or a device, -L refuses any link
  [ -f "$1" ] && [ ! -L "$1" ] || { au_line "$AU_CAP_K4 (no plain plan-review.md in the spec folder)"; return; }
}
au_cap_log_state() { # $1 the log, already au_cap_log_plain's → AU_CAP_STATE; FR-004/FR-005 — a parser that cannot be loaded refuses, never reads as a state
  local lib="$HERE/plan-review-lib.sh" st r
  AU_CAP_STATE=""
  # shellcheck source=hooks/plan-review-lib.sh
  st=$( { . "$lib"; } 2>/dev/null || exit 9; au_cap_log_read "$1" ); r=$?
  case "$r" in
    0) AU_CAP_STATE="$st" ;;
    5) au_line "$AU_CAP_DEC" ;;
    9) au_line "kind 4: unclassified — the plan-review log parser $lib cannot be loaded — the install is incomplete" ;;
    *) au_line "$AU_CAP_K4 (${st:-the review log does not parse})" ;;
  esac
}
au_cap_once() { # $1 entry, $2 the log → AU_CAP_SHA; one cap answer per round (R3.1): a re-block on the same log is the person's
  AU_CAP_SHA=$(au_cap_sha "$2") && [ -n "$AU_CAP_SHA" ] || return 1
  [ "$(jq --arg h "$AU_CAP_SHA" 'any((.answers // [])[]; .autonomy_class == "plan-cap" and .cap_round.log_sha256 == $h)' <<<"$1")" = false ] \
    || { au_line "kind 4: unclassified — the cap answer for this round was already given — the planner's new block is the person's"; return; }
}
au_cap_markers() { # $1 spec.md, $2 the question file or "" — FR-006; a source with no question line at all passes
  local f t n
  for f in "$1" "$2"; do
    [ -n "$f" ] && [ -f "$f" ] || continue
    t=$(au_strip_comments "$f") || return 1
    # a fixed name, never the file's: a question file's name may carry ESC or BEL to the orchestrator's terminal (review of HEF-84)
    n="the question file"; [ "$f" != "$1" ] || n=spec.md
    ! grep -qi 'needs clarification' <<<"$t" || { au_line "kind 4: unclassified — $n holds a NEEDS CLARIFICATION marker: the person answers it"; return; }
    ! grep -qF '[DECISION]' <<<"$t" || { au_line "kind 1: architecture/security — a plan-review [DECISION] is the person's call on the plan"; return; }
  done
  t=$(au_question_tags "$1" "$2" "$(au_kinds_added)" | awk '$2 != "none"') || return 1
  [ -z "$t" ] || { au_line "$(au_tags_verdict <<<"$t")"; return; }
}
au_cap_answer_id() { # flags… (--file <f> in any position, R1.4) → AU_CAP_ANSWER, or the US4 line (FR-008)
  local f="" t
  while [ $# -gt 0 ]; do case "$1" in --file) f="${2:-}"; shift ;; --by|--decision-kind) shift ;; esac; [ $# -eq 0 ] || shift; done
  # a symlink, over 1 KB, or a NUL byte ($(<f) would drop it and compare equal) is refused before the text is read
  [ -n "$f" ] && [ -f "$f" ] && [ ! -L "$f" ] && [ "$(wc -c < "$f" | tr -d ' ')" -le 1024 ] \
    && [ "$(tr -d '\000' < "$f" | wc -c | tr -d ' ')" = "$(wc -c < "$f" | tr -d ' ')" ] || { au_line "$AU_CAP_FREE"; return; }
  t=$(<"$f"); t="${t%"${t##*[![:space:]]}"}"   # trailing whitespace only: nothing else is normalised
  if [ "$t" = "$AU_CAP_A1" ]; then AU_CAP_ANSWER=apply-and-approve
  elif [ "$t" = "$AU_CAP_A2" ]; then AU_CAP_ANSWER=approve-as-is
  else au_line "$AU_CAP_FREE"; return; fi
}
au_classify_plan_cap() { # <entry JSON> [flags…: --file f, --by x, any order] → delegable:plan-cap | a kind line (Sketch 2)
  local e="$1"; shift
  AU_CAP_ANSWER=""; AU_CAP_STATE=""; AU_CAP_SHA=""
  au_cap_decision_file "$e" || return
  au_cap_item_kind "$e" || return
  au_cap_planner_block "$e" || return
  au_answer_sources "$e" || { au_line "$AU_WHY"; return; }
  au_cap_log_plain "$AU_RSD/plan-review.md" || return
  au_under_32k "$AU_RSD/spec.md" "$AU_RQP" "$AU_RSD/plan-review.md" \
    || { au_line "kind 4: unclassified — spec.md, the question file or plan-review.md is over 32 KB: nothing is classified on a text not fully read"; return; }
  au_cap_log_state "$AU_RSD/plan-review.md" || return
  au_cap_once "$e" "$AU_RSD/plan-review.md" || return
  au_cap_markers "$AU_RSD/spec.md" "$AU_RQP" || return
  au_cap_answer_id "$@" || return
  au_line delegable:plan-cap
}
au_cap_record_json() { # <entry JSON> [flags…] → {cap_answer, cap_round} (FR-010); re-runs the arm itself, never trusting the
  # gate's line (the gate classifies in a command substitution, R1.3), so 1 on anything but delegable (R3.4)
  local seg rd cap
  au_classify_plan_cap "$@" >/dev/null || return 1
  IFS=$'\t' read -r seg rd cap <<<"$AU_CAP_STATE"
  jq -nc --arg a "$AU_CAP_ANSWER" --arg s "$seg" --arg r "$rd" --arg c "$cap" --arg h "$AU_CAP_SHA" \
    '{cap_answer: $a, cap_round: {segment: $s, round: ($r | tonumber? // null), cap: ($c | tonumber? // null), log_sha256: $h}}'
}
