#!/bin/bash
# context-gauge.sh — a status-line segment: this session's context use, and a /compact nudge past the lane's
# threshold (lanes-v2 FR-003). Claude Code lets no plugin set where the main conversation auto-compacts or what
# that summary keeps, and only a status-line script sees context usage — so the configurable part is WHEN the
# person is told to run the lane's own /compact prompt.
#
#   stdin: Claude Code's status-line JSON (context_window.used_percentage, workspace.current_dir)
#   threshold: .context.compact_at in <current_dir>/.claude/project-status.json — a number, or an object of
#     lane → number (orchestrator, plan, build, deploy, general); 0 = never nudge; missing or invalid → 40
#   lane: HEFESTO_LANE when set; else the session name's suffix (session_name: `claude --name <repo>-<lane>` or
#     /rename) — orchestrator, plan|planner, build|builder, deploy|deployer; anything else → "general"
#
# A status line runs on every refresh and must never fail: bad input, no usage yet, or no jq → no output, exit 0.
# No board-lib or git call, for the same reason; the ledger is read only with context.gauge_rows: true (below).
# Not a hook — a helper.
#   tokens: `ctx 45% · 90k/200k` — context_window.total_input_tokens over context_window_size, when both are there
#   --with-user: first run the status line the session's own profile defines (statusLine.command in
#     ${CLAUDE_CONFIG_DIR:-~/.claude}/settings.json — a profile wrapper sets CLAUDE_CONFIG_DIR, and the status
#     line inherits it) with the same input, and print the gauge after it: `<yours> · ctx …`. hefesto-setup.sh
#     writes the gauge this way, so a project-level status line never hides a profile's own (live trial
#     2026-10-23). A command that is itself this gauge is skipped.
#   runs: opt-in (HEF-23) — only when .context.gauge_rows in <project_dir>/.claude/project-status.json is the JSON
#     boolean true (default false; anything else, or no file, and the ledger is not read at all). Then
#     one row each, stacked below the first — `▶ implement FAB-1 · 4m` for every claim in the project's ledger
#     (stage, item, time since the claim), `⏸ FAB-3 · plan approval` for every decision waiting on a person — at
#     most six rows, then `… +N more`: a background run is named, not counted.
#     The ledger is read straight from its files (<git common dir>/hefesto/ledger), found from the project folder
#     — through a worktree's .git file, or an external board's `board` pointer — with no git call.
WITH_USER=0; [ "${1:-}" = --with-user ] && WITH_USER=1
command -v jq >/dev/null 2>&1 || exit 0
in="$(cat)"
user_line() { # the profile's own status line, first line only; nothing on any failure
  local cmd
  cmd="$(jq -r 'if (.statusLine.type // "command") == "command" then (.statusLine.command // empty) else empty end' \
    "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json" 2>/dev/null)" || return 0
  [ -n "$cmd" ] || return 0
  case "$cmd" in *context-gauge.sh*) return 0 ;; esac
  printf '%s' "$in" | bash -c "$cmd" 2>/dev/null | head -1
}
keep_cost() { # the session's cost, for lane-record-lib.sh (HEF-100); only a set-up session's; silent on every failure
  local s v d="$HOME/.cache/hefesto/sessions"
  read -r s v < <(jq -r 'select((.session_id | type) == "string" and (.cost.total_cost_usd | type) == "number") | "\(.session_id) \(.cost.total_cost_usd)"' <<<"$in" 2>/dev/null) || return 0
  [[ "$s" =~ ^[A-Za-z0-9_-]{8,80}$ ]] && [ -f "$d/$s.json" ] || return 0
  # moved whole, for --finish may read it now. A leftover ends in .json, so the sessions folder's 30 days apply to it
  { jq -nc --argjson v "$v" '{usd: $v, at: (now | todate)}' > "$d/$s.cost.$$.json" && mv -f "$d/$s.cost.$$.json" "$d/$s.cost.json"; } 2>/dev/null
  return 0
}
keep_cost   # before the person's own line, which may be slow: Claude Code cancels a status line when the next update comes
U=""; [ "$WITH_USER" = 1 ] && U="$(user_line)"
ledger_dir() { # $1 project folder → its ledger folder, or nothing — git-free (the status line must stay fast)
  # The key is board-lib's ledger_key: the sha256 of the board's physical git common dir (hefesto 9 keeps the
  # ledger in ~/.cache/hefesto/ledger/<key>). Kept in step with board-lib.sh by a smoke equality check.
  local d="$1" g c="" b
  if [ -f "$d/.claude/project-status.json" ]; then   # an external board: the board's own ledger
    b="$(jq -r '.board // empty' "$d/.claude/project-status.json" 2>/dev/null)"
    if [ -n "$b" ]; then case "$b" in /*) ;; *) b="$d/$b" ;; esac; [ -d "$b/.git" ] && c="$b/.git"; fi
  fi
  if [ -z "$c" ] && [ -d "$d/.git" ]; then c="$d/.git"
  elif [ -z "$c" ] && [ -f "$d/.git" ]; then          # a linked worktree: .git names its admin dir, commondir the rest
    g="$(sed -n 's/^gitdir: //p' "$d/.git" | head -1)"; [ -n "$g" ] || return 0
    c="$(head -1 "$g/commondir" 2>/dev/null)"; [ -n "$c" ] || return 0
    case "$c" in /*) ;; *) c="$g/$c" ;; esac
  fi
  [ -n "$c" ] || return 0
  c="$(cd -P "$c" 2>/dev/null && pwd -P)" || return 0
  printf '%s\n' "$HOME/.cache/hefesto/ledger/$(printf '%s' "$c" | { sha256sum 2>/dev/null || shasum -a 256; } | cut -c1-32)"
}
runs_rows() { # $1 project folder → one row per run, per decision waiting on a person and per lane action, or nothing
  local ld rows acts
  ld="$(ledger_dir "$1")"; [ -n "$ld" ] && [ -d "$ld" ] || return 0
  set -- "$ld"/*.json
  if [ -f "$1" ]; then
    rows="$(jq -rs 'def age: (try (now - (.owner.started | fromdateiso8601)) catch 0) / 60 | floor
             | if . >= 60 then "\(. / 60 | floor)h\(. % 60 | tostring | if length < 2 then "0" + . else . end)m" else "\(.)m" end;
          def what: {"human:plan-approval": "plan approval", "human:clarify": "questions", "human:plan-review": "plan question",
                     "human:intake": "item check", "human:merge": "merge on GitHub"}[.] // .;
          [.[] | objects | select(.owner != null) | "▶ \(.owner.role // "run") \(.id) · \(age)"][],
          [.[] | objects | select((.blocked_on.kind? // "") | startswith("human:")) | "⏸ \(.id) · \(.blocked_on.kind | what)"][]' "$@" 2>/dev/null)"
  fi
  # lanes-interactive FR-027: an action being carried out, and one waiting on the person (to approve, or stopped)
  set -- "$ld"/actions/*.json
  if [ -f "$1" ]; then
    acts="$(jq -rs 'def t: (.scope.title // "" | gsub("[\u0000-\u001f]"; " ") | if length > 40 then .[0:40] + "…" else . end);
          [.[] | objects | select(.status == "taken") | "▶ \(.to) \(.aid) · action"][],
          [.[] | objects | select(.status == "pending") | "⏸ \(.aid) · action: \(t)"][],
          [.[] | objects | select(.status == "stopped") | "⏸ \(.aid) · action stopped at step \(.outcome.step // "?")"][]' "$@" 2>/dev/null)"
  fi
  printf '%s\n%s\n' "${rows:-}" "${acts:-}" | awk 'NF { n++; if (n <= 6) print } END { if (n > 6) printf "… +%d more\n", n - 6 }'
}
rows_on() { # $1 project folder → 0 only when .context.gauge_rows is the boolean true (HEF-23; default off)
  # `== true` is false for "true", 1, null and absent; an unreadable or invalid file makes jq fail → off, silently
  [ -f "$1/.claude/project-status.json" ] || return 1
  [ "$(jq -r '.context.gauge_rows == true' "$1/.claude/project-status.json" 2>/dev/null)" = true ]
}
emit() { if [ -n "$U" ]; then printf '%s \033[2m·\033[0m %s\n' "$U" "$1"; else printf '%s\n' "$1"; fi; }
pct="$(jq -r '.context_window.used_percentage // empty | if type == "number" then floor else empty end' <<<"$in" 2>/dev/null)"
[[ "$pct" =~ ^[0-9]{1,5}$ ]] || { [ -n "$U" ] && printf '%s\n' "$U"; exit 0; }   # bounded: [ -ge ] errors on a number past 2^63
# tokens in the context over the window, in thousands (k) or millions (M): "90k/200k", "1.2M/1M"
tok="$(jq -r '.context_window | ((.total_input_tokens // empty) | if type == "number" and . > 0 then . else empty end) as $u
  | ((.context_window_size // empty) | if type == "number" and . > 0 then . else empty end) as $w
  | def h: if . >= 1000000 then ((. / 100000 | floor) / 10 | tostring) + "M" else ((. / 1000 | floor) | tostring) + "k" end;
    "\($u | h)/\($w | h)"' <<<"$in" 2>/dev/null)"
[[ "$tok" =~ ^[0-9.]+[kM]/[0-9.]+[kM]$ ]] && tok=" · $tok" || tok=""
name="$(jq -r '.session_name // empty' <<<"$in" 2>/dev/null)"
case "${name##*-}" in orchestrator) nl=orchestrator ;; plan|planner) nl=plan ;; build|builder|builder[2-8]) nl=build ;; deploy|deployer) nl=deploy ;; *) nl=general ;; esac
lane="${HEFESTO_LANE:-$nl}"
dir="$(jq -r '.workspace.current_dir // .cwd // empty' <<<"$in" 2>/dev/null)"
pdir="$(jq -r '.workspace.project_dir // .workspace.current_dir // .cwd // empty' <<<"$in" 2>/dev/null)"
at=""
if [ -n "$dir" ] && [ -f "$dir/.claude/project-status.json" ]; then
  at="$(jq -r --arg l "$lane" '.context.compact_at // empty
    | if type == "number" then . elif type == "object" then (.[$l] // .general // empty) else empty end
    | if type == "number" and . >= 0 then floor else empty end' "$dir/.claude/project-status.json" 2>/dev/null)"
fi
[[ "$at" =~ ^[0-9]{1,5}$ ]] || at=40
if [ "$at" -gt 0 ] && [ "$pct" -ge "$at" ]; then emit "ctx ${pct}%${tok} · /compact (${lane})"; else emit "ctx ${pct}%${tok}"; fi
[ -n "$pdir" ] && rows_on "$pdir" && runs_rows "$pdir"
exit 0
