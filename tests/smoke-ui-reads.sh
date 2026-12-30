# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs and sed scripts are single-quoted on purpose
#
# ui-read-contract (HEF-73) smoke checks: the board as one JSON object (`status-board.sh --json`) and the pending
# decisions (`ledger.sh decisions --json`), each rule with its mutant. The browser filter, `--commands`' callers, the
# file containment and the no-write table are in tests/smoke-ui-reads-security.sh, which uses this part's fixture.
#
# SOURCED by tests/smoke.sh, never run on its own.

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] || ! declare -F ok bad head_ sld >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-ui-reads.sh: source it from tests/smoke.sh (needs REPO, SMOKE_HOME as HOME, ok, bad, head_, sld)"
  else echo "tests/smoke-ui-reads.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

# --- the fixture: an in-repo board (ur_w), an external one (ur_kb) feeding app and ops; runners; mutants --------------------
ur_t="$(cd "$(mktemp -d)" && pwd -P)"; ur_w="$ur_t/w"; ur_kb="$ur_t/kb"
ur_repo() { # $1 folder, $2 config → a repository with that config and four empty columns under tasks/
  git init -q -b main "$1" && git -C "$1" -c user.email=t@t -c user.name=t commit -q --allow-empty -m init && mkdir -p "$1/.claude" "$1/tasks"
  printf '%s\n' "$2" > "$1/.claude/project-status.json"
  local c; for c in TODO DOING DONE BACKLOG; do printf '# %s\n' "$c" > "$1/tasks/$c.md"; done
}
UR_KINDS='"kinds": {"🐞": "incident", "🛡": {"kind": "vulnerability", "label": "Security"}, "🏗": {"kind": "feature", "label": "Infrastructure"}}'
UR_SUBJECTS='"subjects": [
  {"id": "ops-work", "label": "Operations", "rank": 2, "match": {"category": ["Infrastructure"]}, "sub": [
    {"id": "ops-app", "label": "Operations of the app", "match": {"category": ["Infrastructure"], "app": ["backend"]}},
    {"id": "ops-urgent", "label": "Urgent", "rank": 1, "match": {"category": ["Infrastructure"], "app": ["web"]}}]},
  {"id": "safety", "label": "Safety", "rank": 4, "match": {"kind": ["vulnerability", "incident"]}},
  {"id": "by-hand", "label": "By hand"}]'
UR_LANES='"lanes": {"orchestrator": "ur-orch", "plan": "ur-plan", "build": ["ur-build"], "deploy": "ur-dep"}'
ur_cfg() { printf '{"source": "tasks-repo", "root": "tasks", %s, %s, "orchestrate": {"decider": "Ana", %s}}\n' "$UR_KINDS" "$UR_SUBJECTS" "$UR_LANES"; }
ur_repo "$ur_w" "$(ur_cfg)"
ur_repo "$ur_t/app" '{"board": "../kb"}'; ur_repo "$ur_t/ops" '{"board": "../kb"}'
ur_repo "$ur_kb" '{"source": "tasks-repo", "root": "tasks", "repos": {"app": "../app", "ops": "../ops"}}'
ur_wd="$(sld "$ur_w")"; ur_kd="$(sld "$ur_kb")"; ur_st="$HOME/.cache/hefesto/approvals/$(basename "$ur_wd")"
ur_col() { printf '# %s\n%s' "$2" "$3" > "$1/tasks/$2.md"; }   # $1 repository, $2 TODO|DOING|…, $3 the items
ur_env() { env -u CLAUDE_CODE_SESSION_ID -u HEFESTO_LAUNCHER -u HEFESTO_WORKER -u HEFESTO_LANES -u HEFESTO_LANE_MAP -u HEFESTO_LANE_REPOS "$@"; }
# fast-json-reads/FR-004 (HEF-94): with UR_OLD_HOOKS, a copy of hooks/ from before a change, each call of ur_dec and of
# `ur_sb --json` on unmutated hooks is made with both, and the two answers are compared. Both functions run inside $(…), where
# a `bad` is lost, so the result is a line of $ur_t/compared; uf_old (smoke-ui-reads-security.sh) judges them at the end
UR_PATH0="$PATH"
ur_run() { local s="$1" d="$2"; shift 2; (cd "$d" && ur_env bash "$s" "$@"); }   # $1 a script, $2 the folder to stand in, then its arguments
ur_read() { # $1 ledger.sh|status-board.sh, $2 the folder, then the arguments → that read, compared with the old one when there is one
  local s="$1" d="$2" o rc=0; shift 2
  if [ -z "${UR_OLD_HOOKS:-}" ] || [ -n "${UR_HOOKS:-}" ]; then ur_run "${UR_HOOKS:-$REPO/hooks}/$s" "$d" "$@"; return; fi
  o="$(ur_run "$REPO/hooks/$s" "$d" "$@")" || rc=$?
  [ -z "$o" ] || printf '%s\n' "$o"
  ur_compare "$s" "$d" "$o" "$rc" "$@"; return "$rc"
}
ur_same_form() { # $1 a read's output, $2 its hooks folder → the same without as_of and without that folder's path
  local t="$1"; [ -z "$t" ] || t="$(jq -c 'del(.as_of)' <<<"$t" 2>&1)"; printf '%s' "${t//"$2"/HOOKS}"
}
ur_compare() { # $1 the script, $2 the folder, $3 the new output, $4 its exit code, then the arguments → one line of $ur_t/compared
  local s="$1" d="$2" n="$3" rc="$4" o orc=0 f part="" out="${UR_COMPARED:-$ur_t/compared}"; shift 4
  for f in "${BASH_SOURCE[@]}"; do case "$f" in */tests/smoke-ui-reads*.sh) part="${f##*/}" ;; esac; done   # the outermost one: the calling check's
  [ "$PATH" = "$UR_PATH0" ] || { echo "$part skipped" >> "$out"; return 0; }   # a fake is on PATH: the call itself changed the files
  o="$(ur_run "$UR_OLD_HOOKS/$s" "$d" "$@" 2>/dev/null)" || orc=$?
  if [ "$rc" = "$orc" ] && [ "$(ur_same_form "$n" "$REPO/hooks")" = "$(ur_same_form "$o" "$UR_OLD_HOOKS")" ]; then echo "$part same" >> "$out"
  else echo "$part differ $s $* (exit $orc before, $rc now)" >> "$out"; fi
}
ur_sb() { # $1 the folder, then status-board.sh's arguments
  local d="$1"; shift
  case " $* " in *" --json "*) ur_read status-board.sh "$d" "$@" ;; *) ur_run "${UR_HOOKS:-$REPO/hooks}/status-board.sh" "$d" "$@" ;; esac
}
ur_lg() { ur_run "${UR_HOOKS:-$REPO/hooks}/ledger.sh" "$ur_w" "$@"; }
ur_red() { bad "$1"; x_fail=1; }
ur_put() { # $1 ledger folder, $2 id, $3 jq filter → an entry written as a file
  mkdir -p "$1"
  jq -n --arg id "$2" '{id: $id, item_kind: "feature", phase: "implement", owner: null, worktree: null, branch: null, spec_dir: null, pr: null, blocked_on: null,
    runs: [], verdicts: [], attempts: 0, budget: {usd_cap: null, usd_spent: 0}, created: "2026-12-01T00:00:00Z", updated: "2026-12-01T00:00:00Z"}' | jq "${3:-.}" > "$1/$2.json"
}
ur_act() { # $1 action id, $2 jq filter → an action written as a file (its hash is not read here)
  mkdir -p "$ur_wd/actions"
  jq -n --arg aid "$1" '{aid: $aid, entry: ($aid | sub("-A[0-9]+$"; "")), to: "ur-dep", author: "orchestrator", at: "2026-12-03T00:00:00Z", status: "pending",
    steps_done: [], outcome: null, sha256: ("abcdef0123456789" * 4), scope: {title: "read the logs", steps: ["read them"], heads: {}, stop_checks: [], not_covered: [],
      irreversible: false, kind: null, repo: null, pr: null, commands: [{cmd: "make read-logs", after_step: null}]}}' | jq "$2" > "$ur_wd/actions/$1.json"
}
ur_block() { printf '.blocked_on = {kind: "%s", since: "2026-12-02T00:00:00Z", question_path: %s}' "$1" "${2:-null}"; }   # a jq filter
ur_clean() { rm -rf "${ur_wd:?}" "${ur_kd:?}" "${ur_st:?}"; }
ur_is() { # $1 label, $2 jq test, $3 JSON
  jq -e "$2" <<<"$3" >/dev/null 2>&1 || ur_red "$1 — got $(jq -c '{items: [.items[]?], decisions: [.decisions[]?], delegated, unplaced, problems}' <<<"$3" 2>/dev/null | head -c 900) $(head -c 300 "$ur_t/err" 2>/dev/null)"
}
ur_no() { # $1 label, $2 a text the refusal holds, then the command → non-zero, nothing on stdout
  local l="$1" need="$2" o rc=0; shift 2
  o="$("$@" 2>"$ur_t/err")" || rc=$?
  { [ "$rc" -ne 0 ] && [ -z "$o" ] && grep -qF -- "$need" "$ur_t/err"; } || ur_red "$l: must refuse naming '$need' with an empty stdout — rc $rc '$(head -c 200 <<<"$o")' $(head -c 300 "$ur_t/err")"
}
ur_mut() { # <hook file> <sed script> → UR_HOOKS, a copy of hooks/ with that one file changed (0), or bad + 1
  rm -rf "${ur_t:?}/mut"; mkdir -p "$ur_t/mut"; local f; for f in "$REPO"/hooks/*; do ln -s "$f" "$ur_t/mut/$(basename "$f")"; done
  rm -f "$ur_t/mut/$1"; sed "$2" "$REPO/hooks/$1" > "$ur_t/mut/$1"; chmod +x "$ur_t/mut/$1"; UR_HOOKS="$ur_t/mut"
  cmp -s "$REPO/hooks/$1" "$ur_t/mut/$1" && { bad "ui-reads mutation did not apply to $1: $2"; return 1; }; return 0
}
ur_killed() { # <hook file> <sed script> <test fn> — the test must go red on the mutant
  local red; ur_mut "$1" "$2" || { unset UR_HOOKS; return 0; }
  red="$(mut_close_here; x_fail=0; "$3" >/dev/null 2>&1; echo "$x_fail")"; unset UR_HOOKS
  [ "$red" = 1 ] || bad "mutation survived: $3 stayed green on hooks/$1 mutated"
}
mut_helper ur_killed

# --- FR-001..FR-005, FR-008: the board --------------------------------------------------------------------------------------
# ui-read-contract/FR-001 ui-read-contract/FR-002 ui-read-contract/FR-003 ui-read-contract/FR-004 ui-read-contract/FR-005 ui-read-contract/FR-008
head_ "ui-reads: status-board.sh --json, every item with the values the single-item reads give (ui-read-contract FR-001..005, FR-008, SC-001)"
x_fail=0
ur_board() {
  ur_col "$ur_w" TODO $'## 🐞 HEF-1 — login fails [P1]\nbody\n\n## Notes with no id\ntext\n\n## ⏸ 🛡️ HEF-2 — patch the parser <!-- secret note -->\npriority: p3\nsize: xl\n- app: backend\nrfc: docs/rfcs/HEF-2.md\n<!--\npriority: P0\nsize: S -->\n\n## HEF-3 — P2 an idea 🐞 after the id\npriority: high\napp: Not_A_Name\nsize: huge\nrfc: ../x.md\n\n## HEF-10 — follow-up of HEF-1 [P5]\n'
  ur_col "$ur_w" DOING $'## 🏗 HEF-4 — build it\n'; ur_col "$ur_w" BACKLOG $'## HEF-5 — later\n<!-- when a > b -->\npriority: P4\n'; ur_col "$ur_w" DONE $'## 🐞 HEF-6 — fixed P0\n'
}
ur_reads() {
  local o i a b
  ur_clean; ur_board; o="$(ur_sb "$ur_w" --json 2>"$ur_t/err")"
  ur_is "one object with its version and time (ui-read-contract/FR-001)" '.schema_version == 1 and (.as_of | test("^20[0-9-]+T[0-9:]+Z$")) and .source == "tasks-repo" and .ledger == true' "$o"
  ur_is "every item of every column, in column then heading order (ui-read-contract/FR-002)" '[.items[] | "\(.column) \(.position) \(.id)"] == ["todo 1 HEF-1", "todo 2 HEF-2", "todo 3 HEF-3", "todo 4 HEF-10", "doing 1 HEF-4", "done 1 HEF-6", "backlog 1 HEF-5"]
    and .columns == [{key: "todo", label: "TODO"}, {key: "doing", label: "DOING"}, {key: "done", label: "DONE"}, {key: "backlog", label: "BACKLOG"}]' "$o"
  ur_is "titles without the id, the marks before it or a comment (ui-read-contract/FR-002)" '[.items[].title] == ["login fails [P1]", "patch the parser", "P2 an idea 🐞 after the id", "follow-up of HEF-1 [P5]", "build it", "fixed P0", "later"]' "$o"
  ur_is "the category is the mapped glyph before the id, never a publish marker or a later glyph (ui-read-contract/FR-003)" '[.items[].category] == [{glyph: "🐞", label: "Incident"}, {glyph: "🛡", label: "Security"}, null, null, {glyph: "🏗", label: "Infrastructure"}, {glyph: "🐞", label: "Incident"}, null]' "$o"
  ur_is "priorities as written (ui-read-contract/FR-004)" '[.items[].priority] == [1, 3, null, 5, null, 0, 4]' "$o"
  ur_is "kinds by the glyph rule, a done item too (ui-read-contract/FR-004)" '[.items[].kind] == ["incident", "vulnerability", "feature", "feature", "feature", "incident", "feature"]' "$o"
  ur_is "size, app and rfc from the lines outside comments (ui-read-contract/FR-002, FR-008)" '.items[1] | .size == "XL" and .app == "backend" and .rfc == "docs/rfcs/HEF-2.md" and .repo == null' "$o"
  ur_is "a bad value is null and named through the safe filter, the item stays whole (ui-read-contract/FR-005)" '(.items[2] | [.priority, .app, .size, .rfc] == [null, null, null, null] and .kind == "feature")
    and ([.problems[] | "\(.id) \(.field)"] | sort) == ["HEF-3 app", "HEF-3 priority", "HEF-3 rfc", "HEF-3 size"] and any(.problems[]; .why == "priority: high is not P0–P9") and any(.problems[]; .why == "app ?ot_?_?ame is not a name like backend")' "$o"
  ! grep -qF 'secret note' <<<"$o" || ur_red "text inside an HTML comment is never shown (ui-read-contract/FR-002)"
  # the same answer as the single-item reads, for every item they answer for
  for i in HEF-1 HEF-2 HEF-10 HEF-4 HEF-5 HEF-6; do
    a="$(ur_sb "$ur_w" --item-priority "$i" 2>/dev/null)"; b="$(jq -r --arg i "$i" '.items[] | select(.id == $i) | .priority // ""' <<<"$o" 2>/dev/null)"
    [ "$a" = "$b" ] || ur_red "$i: --json's priority is --item-priority's (ui-read-contract/FR-004) — '$b' and '$a'"
    [ "$i" = HEF-6 ] || { a="$(ur_sb "$ur_w" --item-kind "$i" 2>/dev/null)"; b="$(jq -r --arg i "$i" '.items[] | select(.id == $i) | .kind' <<<"$o" 2>/dev/null)"
      { [ -n "$a" ] && [ "$a" = "$b" ]; } || ur_red "$i: --json's kind is --item-kind's (ui-read-contract/FR-004) — '$b' and '$a'"; }
  done
}
ur_order() { # the config's own column order; a file under two keys counts once
  local o; ur_clean; ur_board
  jq '.columns = {done: "DONE.md", todo: "TODO.md"}' "$ur_w/.claude/project-status.json" > "$ur_t/c.json"; o="$(ur_sb "$ur_w" --json --config "$ur_t/c.json" 2>"$ur_t/err")"
  ur_is "columns in the config's order, the rest after them (ui-read-contract/FR-002)" '[.columns[].key] == ["done", "todo", "doing", "backlog"] and .items[0].id == "HEF-6"' "$o"
  jq '.columns = {backlog: "TODO.md"}' "$ur_w/.claude/project-status.json" > "$ur_t/c.json"; o="$(ur_sb "$ur_w" --json --config "$ur_t/c.json" 2>"$ur_t/err")"
  ur_is "one file under two column keys counts once (ui-read-contract/FR-002)" '([.items[].id] | length == (unique | length)) and .problems != null and all(.problems[]; .field != "column")' "$o"
}
ur_register() { # {kind, label} through register, and every bad kinds value refused by both readers
  local v; ur_clean; ur_board
  ur_lg register HEF-2 --ref todo#HEF-2 >/dev/null 2>"$ur_t/err"
  jq -e '.item_kind == "vulnerability"' "$ur_wd/HEF-2.json" >/dev/null 2>&1 || ur_red "register reads a {kind, label} value (ui-read-contract/FR-003) — $(head -c 300 "$ur_t/err")"
  for v in '{"🐞": "bug"}' '{"🐞": {"kind": "bug", "label": "x"}}' '{"🐞": {"kind": "incident"}}' '{"🐞": {"kind": "incident", "label": " "}}' '{"⏸": "incident"}' '[]'; do
    jq --argjson v "$v" '.kinds = $v' "$ur_w/.claude/project-status.json" > "$ur_t/c.json"
    ur_no "kinds $v (ui-read-contract/FR-003)" "status-board --item-kind: .kinds in" ur_sb "$ur_w" --item-kind HEF-1 --config "$ur_t/c.json"
    ur_no "kinds $v (ui-read-contract/FR-003)" "status-board --json: .kinds in" ur_sb "$ur_w" --json --config "$ur_t/c.json"
  done
}
ur_twice() { # an id that owns two headings: listed once, nothing read from a text the single-item reads refuse
  local o; ur_clean; ur_board
  ur_col "$ur_w" TODO $'## HEF-9 — other\n\n## 🐞 HEF-7 — in todo [P1]\n\n## HEF-8 — first\n\n## HEF-8 — second\n'; ur_col "$ur_w" DOING $'## HEF-7 — in doing [P2]\n'
  o="$(ur_sb "$ur_w" --json 2>"$ur_t/err")"
  ur_is "an id in two columns is one item, where --item-position looks first (ui-read-contract/FR-005)" '[.items[] | select(.id == "HEF-7")] | length == 1 and (.[0] | .column == "doing" and .position == 1 and .title == "in doing [P2]" and .priority == null and .kind == null)' "$o"
  ur_is "an id twice in one column is one item, the first (ui-read-contract/FR-005)" '[.items[] | select(.id == "HEF-8")] | length == 1 and (.[0] | .position == 3 and .title == "first")' "$o"
  ur_is "the other places are named (ui-read-contract/FR-005)" '[.problems[] | select(.field == "column") | "\(.id) \(.why)"] | any(startswith("HEF-7 2 headings have HEF-7 as their first id (doing 1, todo 2)")) and any(startswith("HEF-8 2 headings"))' "$o"
}
ur_ext() { # an external board: repo and app equal the single-item reads, for every item
  local o i a b
  ur_col "$ur_kb" TODO $'## HEF-1 — one\nrepo: app\napp: backend\n\n## HEF-2 — two\n- repo: `ops`\n<!-- repo: app -->\n\n## HEF-3 — none\n\n## HEF-4 — both\nrepo: app, ops\n\n## HEF-5 — unfed\nrepo: web\n\n## HEF-6 — a > in a comment\n<!-- when a > b -->\nrepo: ops\napp: backend\n'
  o="$(ur_sb "$ur_kb" --json 2>"$ur_t/err")"
  for i in HEF-1 HEF-2 HEF-3 HEF-4 HEF-5 HEF-6; do
    a="$(ur_sb "$ur_kb" --item-repo "$i" 2>/dev/null | cut -f1)"; b="$(jq -r --arg i "$i" '.items[] | select(.id == $i) | .repo // ""' <<<"$o" 2>/dev/null)"
    [ "$a" = "$b" ] || ur_red "$i: --json's repo is --item-repo's (ui-read-contract/FR-005) — '$b' and '$a'"
    a="$(ur_sb "$ur_kb" --item-app "$i" 2>/dev/null)"; b="$(jq -r --arg i "$i" '.items[] | select(.id == $i) | .app // ""' <<<"$o" 2>/dev/null)"
    [ "$a" = "$b" ] || ur_red "$i: --json's app is --item-app's (ui-read-contract/FR-005) — '$b' and '$a'"
  done
  ur_is "repos read, and the refused ones named (ui-read-contract/FR-005)" '[.items[].repo] == ["app", "ops", null, null, null, null] and [.problems[] | "\(.id) \(.field)"] == ["HEF-3 repo", "HEF-4 repo", "HEF-5 repo", "HEF-6 repo", "HEF-6 app"]' "$o"
}
ur_parked() { # a heading inside a comment that opened above it: a row by its id alone, and named (ui-reads-fixes/FR-005)
  local o; ur_clean; ur_board
  ur_col "$ur_w" TODO $'## HEF-1 — visible\nbody\n<!-- parked:\n## HEF-9 — secret plan P0\npriority: P0\n-->\n\n## HEF-2 — after it\n'
  o="$(ur_sb "$ur_w" --json 2>"$ur_t/err")"
  ur_is "an item inside a comment is listed by its id alone, the next one whole (ui-reads-fixes/FR-005)" '[.items[] | select(.column == "todo") | [.position, .id, .title, .priority]] == [[1, "HEF-1", "visible", null], [2, "HEF-9", "HEF-9", null], [3, "HEF-2", "after it", null]] and .items[1].kind == null and [.problems[] | "\(.id) \(.field)"] == ["HEF-9 column"]' "$o"
  ! grep -qF 'secret plan' <<<"$o" || ur_red "its title is not shown (ui-read-contract/FR-002)"
  # the comment closes on the heading's own line, and text that looks like a heading follows it; an id that is itself commented
  ur_col "$ur_w" TODO $'<!-- x\n## HEF-9 SECRET -->## \n\n## <!-- HEF-8 SECRET --> a note\n\n## HEF-2 — after it\n'; o="$(ur_sb "$ur_w" --json 2>"$ur_t/err")"
  ur_is "a heading whose comment ends on its line, or whose id is commented, is listed by its id alone (ui-reads-fixes/FR-005)" '[.items[] | select(.column == "todo") | [.id, .title]] == [["HEF-9", "HEF-9"], ["HEF-8", "HEF-8"], ["HEF-2", "after it"]] and [.problems[] | "\(.id) \(.field)"] == ["HEF-9 column", "HEF-8 column"]' "$o"
  ! grep -qF SECRET <<<"$o" || ur_red "its hidden text is no title (ui-read-contract/FR-002)"
  # a comment inside a parked item does not end the rule: the parked heading stands before the first -->
  ur_col "$ur_w" TODO $'<!-- parked\n## HEF-9 SECRET <!-- x -->\n\n## HEF-2 — after it\n'; o="$(ur_sb "$ur_w" --json 2>"$ur_t/err")"
  ur_is "a comment in a parked item leaves it parked (ui-reads-fixes/FR-005)" '[.items[] | select(.column == "todo") | [.id, .title]] == [["HEF-9", "HEF-9"], ["HEF-2", "after it"]] and [.problems[].id] == ["HEF-9"]' "$o"
  ! grep -qF SECRET <<<"$o" || ur_red "its text is not shown either (ui-reads-fixes/FR-005)"
}
ur_stray() { # a <!-- that nothing closes loses no item, and what it hides in its own is named
  local o a; ur_clean; ur_board
  ur_col "$ur_w" TODO $'## HEF-1 — drops a `<!--` mark\nthe parser drops a `<!--` mark\npriority: P1\nsize: M\n\n## HEF-2 — b\npriority: P2\n\n## HEF-3 — c\n<!-- note -->\npriority: P3\n\n## HEF-4 — d\n<!-- never closed\n\n## HEF-5 — e\npriority: P5\n'
  ur_col "$ur_w" DOING ''; ur_col "$ur_w" BACKLOG ''; o="$(ur_sb "$ur_w" --json 2>"$ur_t/err")"; a="$(ur_sb "$ur_w" --list todo 2>/dev/null | grep -oE 'HEF-[0-9]+' | sort -u | tr '\n' ' ')"
  ur_is "every item after a mark in a sentence has its values, one after a mark that starts its line is there by its id (ui-reads-fixes/FR-004, FR-005)" '[.items[] | select(.column == "todo") | [.id, .title, .priority]] == [["HEF-1", "drops a `", null], ["HEF-2", "b", 2], ["HEF-3", "c", 3], ["HEF-4", "d", null], ["HEF-5", "HEF-5", null]]' "$o"
  [ "$a" = "HEF-1 HEF-2 HEF-3 HEF-4 HEF-5 " ] || ur_red "the same items as --list (ui-read-contract/FR-002) — '$a'"
  ur_is "the lines it hides in its own item are named, an item that loses none has no problem (ui-read-contract/FR-005)" '[.problems[] | "\(.id) \(.field) \(.why)"] == ["HEF-1 text a <!-- in its text is not closed and hides its priority:, size: line — close it, or reword it", "HEF-5 column a <!-- on line 15 of the todo column may comment out its heading, so only its id is shown — close the comment above it, or reword the mark"]' "$o"
  # closed by an arrow or a note of a later item: in a sentence, and alone on a line of a code block. Which of these hide a
  # heading is a judgement the read does not make: each heading in between is there by its id alone
  ur_col "$ur_w" TODO $'## HEF-1 — a\nthe <!-- token is lost\n\n## HEF-2 — b\nA --> B\n\n## HEF-3 — c\n```html\n<!--\n```\n\n## HEF-4 — d\n~~~\n<!--\n\n## HEF-5 — e\n<!-- note -->\n\n<!-- parked\n## HEF-9 — SECRET\n-->\n'; o="$(ur_sb "$ur_w" --json 2>"$ur_t/err")"
  ur_is "a mark in a sentence or a code block loses no item, whatever closes it (ui-reads-fixes/FR-004, FR-006)" '[.items[] | select(.column == "todo") | [.id, .title]] == [["HEF-1", "a"], ["HEF-2", "HEF-2"], ["HEF-3", "c"], ["HEF-4", "HEF-4"], ["HEF-5", "HEF-5"], ["HEF-9", "HEF-9"]] and [.problems[] | "\(.id) \(.field)"] == ["HEF-2 column", "HEF-4 column", "HEF-5 column", "HEF-9 column"]' "$o"
}
ur_blanks() { # a line of blanks is read in time linear in its length: it refuses nothing, and no value is dropped
  local o b; ur_clean; ur_board; b="$(printf '%5000s' '')"
  ur_col "$ur_w" TODO "## HEF-1 — a${b}b${b}"$'\n'"size: a${b}b"$'\n'"priority: P2${b}"$'\n\n'"## HEF-2 — b"$'\n'"app:${b}backend${b}"$'\n'
  o="$(ur_sb "$ur_w" --json 2>"$ur_t/err")"
  ur_is "long runs of blanks: every item, its values trimmed, the bad one named (ui-read-contract/FR-005)" '[.items[0:2][] | [.id, .priority, .app, .size]] == [["HEF-1", 2, null, null], ["HEF-2", null, "backend", null]] and (.items[0].title | startswith("a ") and endswith(" b")) and [.problems[] | "\(.id) \(.field)"] == ["HEF-1 size"]' "$o"
  [ "$(ur_sb "$ur_w" --item-priority HEF-1 2>/dev/null)" = 2 ] || ur_red "--item-priority reads it too (ui-read-contract/FR-004)"
}
ur_badconf() { # a bad config, column or pattern refuses with nothing on stdout, naming the key
  local c='.claude/project-status.json' v; ur_clean; ur_board
  printf '{"source": "tasks-repo",\n' > "$ur_t/c.json"; ur_no "a config that is not JSON (ui-read-contract/FR-005)" "not valid JSON" ur_sb "$ur_w" --json --config "$ur_t/c.json"
  jq '.id_pattern = "HEF-[0-9+"' "$ur_w/$c" > "$ur_t/c.json"; ur_no "a pattern grep cannot read (ui-read-contract/FR-002)" "id_pattern" ur_sb "$ur_w" --json --config "$ur_t/c.json"
  for v in '{}|subjects must be a list' '[{"id": "A b", "label": "x"}]|subjects[0].id' '[{"id": "a"}]|subjects[0].label' '[{"id": "a", "label": "A", "rank": 0}]|subjects[0].rank' \
    '[{"id": "a", "label": "A", "match": {"title": ["x"]}}]|subjects[0].match' '[{"id": "a", "label": "A", "match": {"kind": ["bug"]}}]|subjects[0].match.kind' \
    '[{"id": "a", "label": "A", "order": 1}]|subjects[0] takes' '[{"id": "a", "label": "A", "match": {"app": []}}]|subjects[0].match' '[{"id": "a", "label": "A", "sub": [{"id": "a", "label": "B"}]}]|used twice' '[{"id": "a", "label": "A", "sub": [{"id": "b", "label": "B", "sub": []}]}]|subjects[0].sub[0]'; do
    jq --argjson v "${v%%|*}" '.subjects = $v' "$ur_w/$c" > "$ur_t/c.json"
    ur_no "subjects ${v%%|*} (ui-read-contract/FR-006)" "${v#*|}" ur_sb "$ur_w" --json --config "$ur_t/c.json"
  done
}
ur_unreadable() { # a column that cannot be read is never an empty column
  ur_clean; ur_board; chmod 000 "$ur_w/tasks/DONE.md"
  if [ -r "$ur_w/tasks/DONE.md" ]; then :; else ur_no "an unreadable column (ui-read-contract/FR-002)" "the done column" ur_sb "$ur_w" --json; fi
  chmod 644 "$ur_w/tasks/DONE.md"
}
ur_reads; ur_order; ur_register; ur_twice; ur_ext; ur_parked; ur_stray; ur_blanks; ur_badconf; ur_unreadable
mut_run hooks/status-board.sh "the category read after the id (ui-read-contract/FR-003)" ur_killed status-board.sh 's/| split(\$id)\[0\] \/\/ ""/| split($id) | join(" ")/' ur_reads
mut_run hooks/status-board.sh "a publish marker taken as category (ui-read-contract/FR-003)" ur_killed status-board.sh 's/elif (\$k | keys | any(novs as \$g | \$marks | index(\$g))) then/elif false then/' ur_register
mut_run hooks/status-board.sh "a configured glyph hidden by the default's other spelling (ui-read-contract/FR-003)" ur_killed status-board.sh 's/else \[\$d, \$k | with_entries(.key |= novs | .value |= kind_value)\] | add end/else $d + $k | with_entries(.key |= novs | .value |= kind_value) end/' ur_reads
mut_run hooks/status-board.sh "{kind, label} refused (ui-read-contract/FR-003)" ur_killed status-board.sh 's/elif type == "object" and keys == \["kind", "label"\]/elif false/' ur_register
mut_run hooks/board-json.sh "the text of an item inside a comment read (ui-reads-fixes/FR-005)" ur_killed board-json.sh 's/commented: (first(\$spans\[\] | select(.*) | .\[0\]) \/\/ (if/commented: ((if/' ur_parked
mut_run hooks/board-json.sh "the text of a heading whose id is commented read (ui-reads-fixes/FR-005)" ur_killed board-json.sh 's/ then null else \$n end)),$/ then null else null end)),/' ur_parked
mut_run hooks/board-json.sh "the title of a commented heading taken from its text (ui-reads-fixes/FR-005)" ur_killed board-json.sh 's/title: (if .commented != null then .id else/title: (if false then .id else/' ur_parked
mut_run hooks/board-json.sh "a <!-- named in a sentence hides the items after it (ui-reads-fixes/FR-004)" ur_killed board-json.sh 's/ and (\$p\[\$k - 1\] | in_words | not) then/ then/' ur_stray
mut_run hooks/board-json.sh "a comment that never closes ignored (ui-reads-fixes/FR-004)" ur_killed board-json.sh 's/if .from then .spans += \[\[.from, infinite\]\] else . end/./' ur_stray
# Retired with the code-fence reader they changed (HEF-93): "a <!-- in a code block hides the items after it" and "a code
# block left open hides a later comment from the read". tests/smoke-ui-reads-fixes.sh has the mutants of the rule in its place.
mut_run hooks/board-json.sh "what a stray <!-- hides not named (ui-read-contract/FR-005)" ur_killed board-json.sh 's/then .text | stray_problem(\$r.id) else/then empty else/' ur_stray
mut_run hooks/board-steer.sh "a line's end trimmed by a pattern that tries every blank again (ui-read-contract/FR-005)" ur_killed board-steer.sh 's/ | \.\[\$n:\] | trim_end | select/ | .[$n:] | capture("^(?<v>.*?)[ \\t]*$").v | select/' ur_blanks
mut_run hooks/board-json.sh "a line the single-item reads do not see shown (ui-read-contract/FR-005)" ur_killed board-json.sh 's/if \$n == \[lines_of(\$k)\] then \$n | f/if true then [lines_of($k)] | f/' ur_ext
mut_run hooks/board-steer.sh "priority read from a comment (ui-read-contract/FR-002)" ur_killed board-steer.sh 's/def lines_of(\$k): visible |/def lines_of($k):/' ur_reads
mut_run hooks/board-json.sh "a problem dropped (ui-read-contract/FR-005)" ur_killed board-json.sh 's/select(.value.bad != null)/select(false)/' ur_reads
mut_run hooks/board-json.sh "a bad value shown unfiltered (ui-read-contract/FR-005)" ur_killed board-json.sh 's/def safe: gsub(.*; "?") |/def safe:/' ur_reads
mut_run hooks/board-json.sh "a comment shown in the title (ui-read-contract/FR-002)" ur_killed board-json.sh 's/def title_of(\$id): (visible |/def title_of($id): (/' ur_reads
mut_run hooks/board-json.sh "the config's column order ignored (ui-read-contract/FR-002)" ur_killed board-json.sh 's/\[\$c | keys_unsorted\[\] | select(in(\$d))\]/[]/' ur_order
mut_run hooks/board-json.sh "a file under two keys read twice (ui-read-contract/FR-002)" ur_killed board-json.sh 's/ && continue 2; done/ \&\& :; done/' ur_order
mut_run hooks/board-json.sh "an id in two columns listed twice (ui-read-contract/FR-005)" ur_killed board-json.sh 's/(add \/\/ \[\] | once |/(add \/\/ [] |/' ur_twice
mut_run hooks/board-json.sh "values read from a text the single-item reads refuse (ui-read-contract/FR-005)" ur_killed board-json.sh 's/(.trusted and .places == null and /(.trusted and /' ur_twice
mut_run hooks/board-json.sh "an unfed repo shown (ui-read-contract/FR-005)" ur_killed board-json.sh 's/elif (\$repos | has(\$n\[0\])) then/elif true then/' ur_ext
mut_run hooks/board-json.sh "an unreadable pattern reads as an empty board (ui-read-contract/FR-002)" ur_killed board-json.sh 's/|| bj_die "id_pattern in/|| : "id_pattern in/' ur_badconf
if mut_begin hooks/board-json.sh "an unreadable column read as empty (ui-read-contract/FR-002)"; then
  chmod 000 "$ur_w/tasks/DONE.md"
  if [ -r "$ur_w/tasks/DONE.md" ]; then mut_skip "this user reads a file of mode 000"; chmod 644 "$ur_w/tasks/DONE.md"
  else chmod 644 "$ur_w/tasks/DONE.md"; ur_killed board-json.sh 's/|| bj_die "the \(\${BJ_COLS\[\$i\]}\) column/|| : "the \1 column/' ur_unreadable; fi
  mut_end; fi
[ "$x_fail" -eq 0 ] && ok "--json lists every item of every column with the priority, kind, repo and app of the single-item reads; a bad value is null and named, a bad config or column refuses (ui-read-contract/FR-001..005, FR-008)"

# --- FR-006, FR-007: subjects ---------------------------------------------------------------------------------------------------
# ui-read-contract/FR-006 ui-read-contract/FR-007
head_ "ui-reads: subjects place every item or say they do not (ui-read-contract FR-006, FR-007, SC-002)"
x_fail=0
ur_subjects() {
  local o; ur_clean; ur_board
  ur_col "$ur_w" TODO $'## 🏗 HEF-1 — parent only\n\n## 🏗 HEF-2 — a sub\napp: backend\n\n## 🏗 HEF-3 — the ranked sub\napp: web\n\n## 🐞 HEF-4 — by kind\n\n## 🏗 HEF-5 — said by hand\nsubject: by-hand\n\n## HEF-6 — a sub by hand\nsubject: ops-work/ops-app\n\n## 🐞 HEF-7 — an unknown id\nsubject: nowhere\n\n## HEF-8 — Operations, by its title only\n'
  ur_col "$ur_w" DOING ''; ur_col "$ur_w" BACKLOG ''; ur_col "$ur_w" DONE ''
  o="$(ur_sb "$ur_w" --json 2>"$ur_t/err")"
  ur_is "the first rule that holds, a sub before its parent (ui-read-contract/FR-006)" '[.items[0:4][].subject] == [{id: "ops-work", sub: null}, {id: "ops-work", sub: "ops-app"}, {id: "ops-work", sub: "ops-urgent"}, {id: "safety", sub: null}]' "$o"
  ur_is "a subject: line wins over the rules (ui-read-contract/FR-007)" '[.items[4:6][].subject] == [{id: "by-hand", sub: null}, {id: "ops-work", sub: "ops-app"}]' "$o"
  ur_is "an unknown id and an item no rule places are unplaced, the first one named (ui-read-contract/FR-007)" '[.items[6:8][].subject] == [null, null] and .unplaced == ["HEF-7", "HEF-8"] and [.problems[] | "\(.id) \(.field)"] == ["HEF-7 subject"]' "$o"
  ur_is "a sub's rank is its own or its parent's (ui-read-contract/FR-007)" '.subjects == [{id: "ops-work", label: "Operations", rank: 2, sub: [{id: "ops-app", label: "Operations of the app", rank: 2}, {id: "ops-urgent", label: "Urgent", rank: 1}]},
    {id: "safety", label: "Safety", rank: 4, sub: []}, {id: "by-hand", label: "By hand", rank: null, sub: []}]' "$o"
}
ur_subjects
mut_run hooks/board-json.sh "the parent tried before its subs (ui-read-contract/FR-006)" ur_killed board-json.sh 's/as \$s | (\$s.sub\[\] | select/as $s | ($s | select(.match as $m | $i | holds($m)) | {id, sub: null}), ($s.sub[] | select/' ur_subjects
mut_run hooks/board-json.sh "one key of a match is enough (ui-read-contract/FR-006)" ur_killed board-json.sh 's/| to_entries | all(. as \$e/| to_entries | any(. as $e/' ur_subjects
mut_run hooks/board-json.sh "a default subject (ui-read-contract/FR-007)" ur_killed board-json.sh 's/| {id, sub: null})) \/\/ null;/| {id, sub: null})) \/\/ {id: $subjects[0].id, sub: null};/' ur_subjects
mut_run hooks/board-json.sh "the parent's rank lost (ui-read-contract/FR-007)" ur_killed board-json.sh 's/.rank = (.rank \/\/ \$rank)/./' ur_subjects
mut_run hooks/board-json.sh "the subject: line losing to a rule (ui-read-contract/FR-007)" ur_killed board-json.sh 's/(if \$v.subject.value != null then \$v.subject.value elif/((\$f | place(\$c.subjects)) as \$pl | if \$pl != null then \$pl elif \$v.subject.value != null then \$v.subject.value elif/' ur_subjects
mut_run hooks/board-json.sh "an unknown subject id falls through to the rules (ui-read-contract/FR-007)" ur_killed board-json.sh 's/elif \$v.subject.bad != null or .places != null/elif .places != null/' ur_subjects
[ "$x_fail" -eq 0 ] && ok "subjects: subs before parents, every key of a match, a subject: line first, ranks inherited or own, no default (ui-read-contract/FR-006, FR-007)"

# --- FR-010, FR-011: the pending decisions ------------------------------------------------------------------------------------------
# ui-read-contract/FR-010 ui-read-contract/FR-011
head_ "ui-reads: ledger.sh decisions --json, one row per pending decision (ui-read-contract FR-010, FR-011, SC-003)"
x_fail=0
UR_PR='.phase = "pr" | .pr = {url: "https://github.com/acme/app/pull/12"} | .verdicts = [{gate: "review", verdict: "FAIL"}, {gate: "review", verdict: "PASS"}]'
UR_MERGE='.scope.kind = "merge" | .scope.title = "Merge acme/app#12" | .scope.pr = 12 | .scope.irreversible = true | .scope.heads = {"acme/app#12": ("a1b2c3d4e5" * 4)}'
ur_spec() { # $1 id, $2 the text of its spec.md → a spec folder in the project; spec_dir is relative to the top
  mkdir -p "$ur_w/.specify/specs/$1"; printf '%s\n' "$2" > "$ur_w/.specify/specs/$1/spec.md"
}
ur_dec() { ur_read ledger.sh "$ur_w" decisions --json "$@" 2>"$ur_t/err"; }
ur_dec_fx() {
  ur_clean
  ur_spec s1 $'# Spec\n\n## Overview\nA plan to export orders.\n<!-- hidden from the reader -->\n\n## Later\nnot this'
  ur_put "$ur_wd" HEF-1 "$(ur_block human:plan-approval) | .spec_dir = \".specify/specs/s1\" | .phase = \"tasks\""
  ur_put "$ur_wd" HEF-2 "$(ur_block human:merge) | $UR_PR"
  ur_put "$ur_wd" HEF-3 '.phase = "implement"'; ur_act HEF-3-A1 .
  ur_put "$ur_wd" HEF-4 '.blocked_on = {kind: "stall", since: "2026-12-02T00:00:00Z", question_path: null, cause: "push-refused", reason: "fix it"}'
  ur_put "$ur_wd" HEF-5 "$(ur_block stall) | .runs = [{role: \"plan\", exit: 0}, {role: \"implement\", exit: 1, note: \"cut off\"}] | .verdicts = [{gate: \"tests\", verdict: \"FAIL\", evidence: \"3 red\"}]"
  ur_act HEF-3-A2 '.status = "stopped" | .outcome = {kind: "stopped", step: 2, reason: "the disk is full", at: "2026-12-04T00:00:00Z"}'
  ur_act HEF-3-A3 '.status = "done"'
}
ur_rows() {
  local o; ur_dec_fx; o="$(ur_dec)"
  ur_is "one object with its version and time (ui-read-contract/FR-001)" '.schema_version == 1 and (.as_of | test("^20[0-9-]+T[0-9:]+Z$")) and .delegated == 0' "$o"
  ur_is "a row per block and per pending or stopped action, oldest first; an infrastructure stall and a done action are none (ui-read-contract/FR-010)" '[.decisions[].id] == ["HEF-1:human:plan-approval", "HEF-2:human:merge", "HEF-5:stall", "HEF-3-A1", "HEF-3-A2"]' "$o"
  ur_is "each row's kind (ui-read-contract/FR-011)" '[.decisions[].kind] == [{id: 1, name: "architecture/security"}, {id: 3, name: "promotion"}, {id: 2, name: "task kind/priority"}, {id: 4, name: "dangerous step"}, {id: 4, name: "dangerous step"}]' "$o"
  ur_is "the row's fields (ui-read-contract/FR-011)" '.decisions | (.[0] | .entry == "HEF-1" and .source == "block" and .block == "human:plan-approval" and .action == null and .since == "2026-12-02T00:00:00Z" and .waits_on == {name: "Ana"}
      and .answer_in == {session: "ur-orch", how: "form"} and .pr == null and .evidence_truncated == false and .evidence == "A plan to export orders.")
    and (.[1].pr == {number: 12, url: "https://github.com/acme/app/pull/12"}) and (.[3] | .source == "action" and .action == "HEF-3-A1" and .block == null and .since == "2026-12-03T00:00:00Z") and .[4].since == "2026-12-04T00:00:00Z"' "$o"
  ur_is "options: at least two, the recommended one first and only it (ui-read-contract/FR-011)" 'all(.decisions[].options; length >= 2 and .[0].recommended == true and all(.[1:][]; .recommended == false) and all(.[]; (.label | length) > 0 and (.description | length) > 0))
    and [.decisions[0].options[].label] == ["Approve", "Request changes", "Later"] and [.decisions[1].options[].label] == ["I merged it", "Later"] and [.decisions[4].options[].label] == ["Ask again", "Drop it", "Later"]' "$o"
  ur_is "evidence by source: the latest verdict per gate, the last run and FAIL, the scope, the stop reason (ui-read-contract/FR-011)" '[.decisions[].evidence] | (.[1] | contains("pull/12") and contains("review: PASS") and (contains("review: FAIL") | not)) and (.[2] | contains("last run: implement, exit 1") and contains("cut off") and contains("latest FAIL: tests — 3 red"))
    and (.[3] | contains("read the logs") and contains("command: make read-logs")) and (.[4] | contains("stopped at step 2: the disk is full"))' "$o"
}
ur_merge() { # one row for a merge that waits and its drafted action; the options follow merge_by
  local o f cfg="$ur_w/.claude/project-status.json"; ur_dec_fx; ur_act HEF-2-A1 "$UR_MERGE"; ur_act HEF-3-A4 "$UR_MERGE"
  o="$(ur_dec)"
  ur_is "a pending merge action joins its entry's human:merge row (ui-read-contract/FR-010)" '([.decisions[] | select(.entry == "HEF-2")] | length == 1 and .[0].action == "HEF-2-A1" and .[0].source == "block" and [.[0].options[].label] == ["I merged it", "Later"])
    and any(.decisions[]; .id == "HEF-3-A4" and .kind.id == 3 and [.options[].label] == ["Merge", "Later"])' "$o"
  cp "$cfg" "$ur_t/cfg.bak"; jq '.orchestrate.merge_by = "lane"' "$ur_t/cfg.bak" > "$cfg"
  o="$(ur_dec --commands)"; ur_is "the drafted merge has its approve command, signature and all, and its scope as evidence (ui-read-contract/FR-014, SC-003)" '.decisions[] | select(.entry == "HEF-2") | (.options[0].command | length == 1 and (.[0] | endswith("ledger.sh approve HEF-2-A1 --sha abcdef012345 --to ur-dep --title \u0027Merge acme/app#12\u0027 --reviewed-by-human --by <name> --decision-kind 3 --irreversible-confirmed")))
    and (.evidence | contains("review: PASS") and contains("command: make read-logs"))' "$o"
  for f in approved taken; do ur_act HEF-2-A1 "$UR_MERGE | .status = \"$f\""; o="$(ur_dec)"; ur_is "a merge already $f waits on nobody (ui-read-contract/FR-010)" '([.decisions[].entry] | index(["HEF-2"])) == null and (.decisions | length) == 5' "$o"; done
  ur_act HEF-2-A1 "$UR_MERGE"
  o="$(ur_dec)"; ur_is "merge_by lane: the drafted merge is the option, its pinned head in the text (ui-read-contract/FR-011)" '.decisions[] | select(.entry == "HEF-2") | [.options[].label] == ["Merge", "Later"] and (.options[0].description | contains("a1b2c3d4e5a1b2c3d4e5a1b2c3d4e5a1b2c3d4e5"))' "$o"
  rm -f "$ur_wd/actions/HEF-2-A1.json"; o="$(ur_dec)"; ur_is "merge_by lane, no draft: the orchestrator drafts it first (ui-read-contract/FR-011)" '.decisions[] | select(.entry == "HEF-2") | .action == null and (.options[0] | .label == "Merge" and (.description | contains("drafts the merge first")))' "$o"
  # a draft that merges another PR is not this decision: it keeps its own row, and this one offers nothing to approve
  for f in '.scope.pr = 7 | .scope.heads = {"acme/app#7": ("0" * 40)}' '.scope.pr = 7' '.scope.heads = {"acme/other#12": ("0" * 40)}' '.scope.pr = null | .scope.heads = {}'; do
    ur_act HEF-2-A1 "$UR_MERGE | $f"; o="$(ur_dec --commands)"
    ur_is "a draft for another PR ($f) never joins the merge row (ui-read-contract/FR-010)" '(.decisions[] | select(.id == "HEF-2:human:merge") | .action == null and all(.options[]; .command == [])) and any(.decisions[]; .id == "HEF-2-A1" and .source == "action")' "$o"
  done
  ur_act HEF-2-A1 "$UR_MERGE"; ur_act HEF-2-A2 "$UR_MERGE | .at = \"2026-12-05T00:00:00Z\""; o="$(ur_dec)"
  ur_is "two drafts for one PR: the later joins, the other keeps its row (ui-read-contract/FR-010)" '[.decisions[] | select(.entry == "HEF-2") | [.id, .action]] == [["HEF-2:human:merge", "HEF-2-A2"], ["HEF-2-A1", "HEF-2-A1"]]' "$o"
  jq '.orchestrate.merge_by = "robot"' "$ur_t/cfg.bak" > "$cfg"; ur_no "a merge_by that is no value (ui-read-contract/FR-011)" "merge_by must be" ur_dec
  mv "$ur_t/cfg.bak" "$cfg"
}
ur_kinds() { # the questions' tags, and the variants of verdict and conflict
  local o q; ur_clean; q="$ur_wd/q.md"
  ur_spec s2 $'# Spec\n\n## Overview\nx\n\nNEEDS CLARIFICATION: which store? {kind: 2}\nNEEDS CLARIFICATION: which name? {kind: none}'
  ur_put "$ur_wd" HEF-1 "$(ur_block human:clarify) | .spec_dir = \".specify/specs/s2\" | .phase = \"spec\""
  ur_spec s3 $'# Spec\n\n## Overview\nx\n\nNEEDS CLARIFICATION: untagged?'
  ur_put "$ur_wd" HEF-2 "$(ur_block human:clarify) | .spec_dir = \".specify/specs/s3\" | .phase = \"spec\""
  printf 'open finding 1\n' > "$q"
  ur_put "$ur_wd" HEF-3 "$(ur_block verdict "\"$q\"")"; ur_put "$ur_wd" HEF-4 "$(ur_block verdict)"; ur_put "$ur_wd" HEF-5 "$(ur_block conflict "\"$q\"")"; ur_put "$ur_wd" HEF-6 "$(ur_block human:intake "\"$q\"")"
  ur_put "$ur_wd" HEF-7 "$(ur_block human:plan-review "\"$ur_w/.specify/specs/s4/q.md\"") | .spec_dir = \".specify/specs/s4\" | .phase = \"plan\""
  ur_spec s4 $'# Spec\n\n## Overview\nx'; printf '[DECISION] which way?\n' > "$ur_w/.specify/specs/s4/q.md"
  o="$(ur_dec)"
  ur_is "a question's kind is the highest of its tags, an untagged one is 4, none found is the classifier's (ui-read-contract/FR-011)" '[.decisions[] | select(.entry | IN("HEF-1", "HEF-2", "HEF-7")) | .kind.id] == [2, 4, 1] and (.decisions[0].evidence | contains("which store?"))' "$o"
  ur_is "the verify cap's three options, a plain verdict's two, conflict's three, intake's two (ui-read-contract/FR-011)" '[.decisions[] | select(.entry | IN("HEF-3", "HEF-4", "HEF-5", "HEF-6")) | [.options[].label]] == [["Another round", "Re-verify", "Later"], ["Retry", "Later"], ["Merge forward", "Retry", "Later"], ["It is safe", "Leave it"]]
    and (.decisions[] | select(.entry == "HEF-3") | .evidence) == "open finding 1"' "$o"
  # a plan-review row has the cap classifier's kind, whatever its questions' tags say
  ur_spec s4 $'# Spec\n\nNEEDS CLARIFICATION: which store? {kind: 2}'; o="$(ur_dec --commands)"
  ur_is "a plan-review [DECISION] beside a {kind: 2} question is kind 1, its command too (ui-read-contract/FR-011)" '.decisions[] | select(.entry == "HEF-7") | .kind.id == 1 and (.options[0].command[0] | endswith("--decision-kind 1"))' "$o"
}
ur_grant() { local s; s="$(ur_lg autonomy preview 2>/dev/null | sed -n 's/^sha256: //p')"; ur_lg autonomy grant --sha "$s" --reviewed-by-human --by Ana >/dev/null 2>&1; }
ur_delegated() { # what the ledger would let the orchestrator decide is a count, only while a grant matches
  local o cfg="$ur_w/.claude/project-status.json"; ur_clean; mkdir -p "$ur_wd"
  cp "$cfg" "$ur_t/cfg.bak"; jq '.orchestrate.autonomy = {reversible: ["make read-logs"]}' "$ur_t/cfg.bak" > "$cfg"
  ur_put "$ur_wd" HEF-3 .; ur_act HEF-3-A1 .; ur_act HEF-3-A2 '.scope.commands = [{cmd: "make other", after_step: null}]'
  ur_spec s5 $'# Spec\n\n## Overview\nx\n\nNEEDS CLARIFICATION: which name? {kind: none}'
  ur_put "$ur_wd" HEF-4 "$(ur_block human:clarify) | .spec_dir = \".specify/specs/s5\" | .phase = \"spec\""
  o="$(ur_dec)"; ur_is "no grant: the person is asked, each is a row (ui-read-contract/FR-010)" '(.decisions | length) == 3 and .delegated == 0' "$o"
  ur_grant || ur_red "the fixture's grant must pass"
  o="$(ur_dec)"; ur_is "a matching grant: the delegated ones are counted, not listed (ui-read-contract/FR-010)" '[.decisions[].id] == ["HEF-3-A2"] and .delegated == 2' "$o"
  jq '.orchestrate.autonomy.hosts = ["app1"]' "$cfg" > "$ur_t/c2" && mv "$ur_t/c2" "$cfg"
  o="$(ur_dec)"; ur_is "a grant that no longer matches delegates nothing (ui-read-contract/FR-010)" '(.decisions | length) == 3 and .delegated == 0' "$o"
  mv "$ur_t/cfg.bak" "$cfg"
}
ur_broken() { # a file that is not JSON refuses, named; so does an empty one
  ur_dec_fx; printf '{"id":' > "$ur_wd/HEF-9.json"; ur_no "a broken entry (ui-read-contract/FR-010)" "HEF-9.json" ur_dec
  : > "$ur_wd/HEF-9.json"; ur_no "an empty entry (ui-read-contract/FR-010)" "HEF-9.json" ur_dec
  rm -f "$ur_wd/HEF-9.json"; printf 'x' > "$ur_wd/actions/HEF-3-A9.json"; ur_no "a broken action (ui-read-contract/FR-010)" "HEF-3-A9.json" ur_dec
}
ur_odd() { # a record that is JSON but holds a wrong value: named in both reads, and every other row stands
  local o f n=0; ur_board; ur_dec_fx; o="$(ur_dec)"; ur_is "sound records give no problem (ui-read-contract/FR-010)" '.problems == [] and (.decisions | length) == 5' "$o"
  for f in '.scope = "bad"' '.scope = null' '.scope.steps = "x"' '.scope.commands = [5]' '.scope.heads = {"a/b#1": {}}' '.scope.title = 5' '.scope.kind = {}' '.to = null' '.at = 5' '.status = "lost"' '.status = "stopped" | .outcome = "x"' 'del(.aid)'; do
    ur_act HEF-3-A0 "$f"; o="$(ur_dec)"; n=$((n + 1))
    ur_is "an action with $f is named and hides no row (ui-read-contract/FR-010)" '[.decisions[].id] == ["HEF-1:human:plan-approval", "HEF-2:human:merge", "HEF-5:stall", "HEF-3-A1", "HEF-3-A2"] and [.problems[] | [.id, .source]] == [["HEF-3-A0", "action"]] and (.problems[0].why | length) > 10' "$o"
  done
  o="$(ur_sb "$ur_w" --json 2>"$ur_t/err")"; ur_is "and named on the board (ui-read-contract/FR-009)" '[.problems[] | select(.field == "ledger") | .id] == ["HEF-3-A0"] and any(.items[]; .id == "HEF-1" and .waits_on == {name: "Ana"})' "$o"
  rm -f "$ur_wd/actions/HEF-3-A0.json"
  for f in '.blocked_on = "bad"' '.blocked_on = {kind: "moon"}' '.blocked_on = {kind: 5}' '.blocked_on = {kind: "ci", since: 5}' '.blocked_on = {kind: "ci"} | .runs = ["x"]' '.blocked_on = {kind: "ci"} | .verdicts = {}' '.id = 5' 'del(.id)'; do
    ur_put "$ur_wd" HEF-0 "$f"; o="$(ur_dec)"
    ur_is "an entry with $f is named and hides no row (ui-read-contract/FR-010)" '(.decisions | length) == 5 and [.problems[] | [.id, .source]] == [["HEF-0", "entry"]]' "$o"
    o="$(ur_sb "$ur_w" --json 2>"$ur_t/err")"; ur_is "nor does it refuse the board, $f (ui-read-contract/FR-009)" '(.items | length) == 7 and [.problems[] | select(.field == "ledger") | .id] == ["HEF-0"]' "$o"
  done
  ur_put "$ur_wd" HEF-0 '.pr = "x" | .runs = "x"'; o="$(ur_dec)"; ur_is "an entry that waits on nothing is judged by its id only (ui-read-contract/FR-010)" '.problems == []' "$o"
}
ur_rows; ur_merge; ur_kinds; ur_delegated; ur_broken; ur_odd
mut_run hooks/ledger-reads.sh "an odd record read as sound (ui-read-contract/FR-010)" ur_killed ledger-reads.sh 's/if \$what == "entry" then entry_fault elif \$what == "claim" then claim_fault else action_fault end/null/' ur_odd
mut_run hooks/ledger-reads.sh "an odd record dropped without a word (ui-read-contract/FR-010)" ur_killed ledger-reads.sh 's/problems: \$faults\[0\]}/problems: []}/' ur_odd
mut_run hooks/board-json.sh "a ledger problem not named on the board (ui-read-contract/FR-009)" ur_killed board-json.sh 's/ + (\$c.ledger.problems \/\/ \[\])//' ur_odd
mut_run hooks/ledger.sh "an entry with no text id refuses the whole list (ui-read-contract/FR-009)" ur_killed ledger.sh "s/^ID_SORT='sort_by(.id | tostring | /ID_SORT='sort_by(.id | /" ur_odd
mut_run hooks/ledger-reads.sh "the lane merge's command without its signature (SC-003)" ur_killed ledger-reads.sh 's/ --reviewed-by-human --by <name> --decision-kind 3 --irreversible-confirmed//' ur_merge
mut_run hooks/ledger-reads.sh "a joined draft's own commands not shown (ui-read-contract/FR-011)" ur_killed ledger-reads.sh 's/ + (if \$d == null then "" else \$d | printed(action_lines) end)//' ur_merge
mut_run hooks/ledger-reads.sh "an approved merge asked again (ui-read-contract/FR-010)" ur_killed ledger-reads.sh 's/ | select(merge_decided(\$open) | not)//' ur_merge
mut_run hooks/ledger-reads.sh "a draft for another PR number joined (ui-read-contract/FR-010)" ur_killed ledger-reads.sh 's/ and (.scope.pr == null or .scope.pr == \$k.n)//' ur_merge
mut_run hooks/ledger-reads.sh "a draft for another repository joined (ui-read-contract/FR-010)" ur_killed ledger-reads.sh 's/^    and (\$h == {} or any(\$h | keys\[\]; ascii_downcase == \$k.ref)));/    );/' ur_merge
mut_run hooks/ledger-reads.sh "a plan-review row ranked by its questions' tags (ui-read-contract/FR-011)" ur_killed ledger-reads.sh 's/^  t=""; \[ "\$k" != human:clarify \] || t=/  t=/' ur_kinds
mut_run hooks/ledger-reads.sh "delegated rows shown (ui-read-contract/FR-010)" ur_killed ledger-reads.sh 's/if \[ "\$DC_GRANT" = 1 \]/if false/' ur_delegated
mut_run hooks/ledger-reads.sh "delegated without a matching grant (ui-read-contract/FR-010)" ur_killed ledger-reads.sh 's/( au_grant_match decisions ) >\/dev\/null 2>&1 && DC_GRANT=1/DC_GRANT=1/' ur_delegated
mut_run hooks/ledger-reads.sh "a merge action as a second row (ui-read-contract/FR-010)" ur_killed ledger-reads.sh 's/(.aid as \$x | \$joined | index(\[\$x\]) == null)/true/' ur_merge
mut_run hooks/ledger-reads.sh "an infrastructure stall as a row (ui-read-contract/FR-010)" ur_killed ledger-reads.sh 's/ | select((.blocked_on.kind == "stall" and (.blocked_on.cause \/\/ "") != "") | not)//' ur_rows
mut_run hooks/ledger-reads.sh "the verify cap given the plain verdict's options (ui-read-contract/FR-011)" ur_killed ledger-reads.sh 's/filed("text"; "verdict-cap"; "2")/filed("text"; "retry"; "2")/' ur_kinds
mut_run hooks/ledger-reads.sh "an untagged question not counted as 4 (ui-read-contract/FR-011)" ur_killed ledger-reads.sh 's/t = (\$2 == "unclassified") ? 4 : \$2/t = $2/' ur_kinds
mut_run hooks/ledger-reads.sh "a broken file skipped (ui-read-contract/FR-010)" ur_killed ledger-reads.sh 's/^  if out=\$(jq -nc /  if out=$({ for f in "$@"; do jq -c . "$f" 2>\/dev\/null; done; :; } | jq -nc /; s/^\(        else error("not one object per file") end.\) "\$@" /\1 /; s/length == \$n and (map(.file) | unique | length) == \$n and //' ur_broken
mut_run hooks/ledger-reads.sh "an empty file not noticed (ui-read-contract/FR-010)" ur_killed ledger-reads.sh "s/length == \$n and (map(.file) | unique | length) == \$n and all/all/" ur_broken
[ "$x_fail" -eq 0 ] && ok "decisions --json: a row per block and pending or stopped action, a merge and its draft one row, delegated ones counted under a matching grant, kinds, variants and evidence by source; a broken file refuses (ui-read-contract/FR-010, FR-011)"

# --- FR-014: the commands, and SC-011: the constant against the orchestrator's own text ------------------------------------------------
# ui-read-contract/FR-011 ui-read-contract/FR-014
head_ "ui-reads: decisions --json --commands gives the exact command lines, those of hef.orchestrate.md (ui-read-contract FR-011, FR-014, SC-003, SC-011)"
x_fail=0
ur_cmd_of() { jq -c --arg e "$2" --arg l "$3" '.decisions[] | select(.id == $e) | .options[] | select(.label == $l) | .command' <<<"$1"; }
ur_cmds() {
  local o p="${UR_HOOKS:-$REPO/hooks}/ledger.sh" q t c a; ur_dec_fx; q="$ur_wd/q.md"; printf 'odd text\n' > "$q"
  ur_put "$ur_wd" HEF-6 "$(ur_block human:intake "\"$q\"")"; ur_put "$ur_wd" HEF-7 "$(ur_block conflict "\"$q\"")"
  t='Read "the" logs $(id) of Ana'"'"'s app'; ur_act HEF-3-A5 ".scope.title = $(jq -n --arg t "$t" '$t')"
  o="$(ur_dec --commands)"
  # each command starts with this ledger.sh's own absolute path, quoted only when it must be
  a="$(jq -nr --arg p "$p" '$p | if test("^[A-Za-z0-9_./+@-]+$") then . else @sh end')"
  [ "$(ur_cmd_of "$o" HEF-1:human:plan-approval Approve)" = "$(jq -nc --arg a "$a" '["\($a) unblock HEF-1 --reviewed-by-human --by <name> --decision-kind 1"]')" ] \
    || ur_red "a plan approval's command, the decider left as <name> (ui-read-contract/FR-014) — got $(ur_cmd_of "$o" HEF-1:human:plan-approval Approve) $(head -c 200 "$ur_t/err")"
  [ "$(ur_cmd_of "$o" HEF-6:human:intake "It is safe")" = "$(jq -nc --arg a "$a" '["\($a) record HEF-6 --body-from-board", "\($a) unblock HEF-6 --reviewed-by-human --by <name> --decision-kind 1"]')" ] \
    || ur_red "intake's two commands are two lines, run in order (ui-read-contract/FR-014) — got $(ur_cmd_of "$o" HEF-6:human:intake "It is safe")"
  [ "$(ur_cmd_of "$o" HEF-7:conflict "Merge forward")" = "$(jq -nc --arg a "$a" '["\($a) forward HEF-7 --verdict <verdict> --past-cap --by <name>"]')" ] || ur_red "the live verdict stays <verdict> (ui-read-contract/FR-014)"
  ur_is "command is a list for every option, empty when nothing runs; question_path beside it (ui-read-contract/FR-014)" 'all(.decisions[].options[]; .command | type == "array") and ([.decisions[].options[] | select(.label == "Later") | .command] | all(. == []))
    and (.decisions[] | select(.entry == "HEF-6") | .question_path | endswith("/q.md")) and all(.decisions[]; has("question_path"))' "$o"
  c="$(ur_cmd_of "$o" HEF-3-A5 Approve | jq -r '.[0]' 2>/dev/null)"; c="${c//<name>/Ana}"
  # a child shell splits the line: a title left unquoted is a syntax error, which would end this one before it is judged
  [ "$(bash -c "set -- $c"'; printf "%s|%s|%s" "$#" "$9" "$5"' 2>/dev/null)" = "14|$t|abcdef012345" ] || ur_red "a title with quotes and \$(…) stays one argument (ui-read-contract/FR-014) — got $c"
  ! grep -qF -- '--by Ana' <<<"$o" || ur_red "the decider's name is never filled in (ui-read-contract/FR-014)"
  ur_act HEF-3-A6 '.scope.irreversible = true'
  o="$(ur_dec --commands)"; ur_is "an irreversible scope: the flag is in the text, never in the command (ui-read-contract/FR-014)" '.decisions[] | select(.id == "HEF-3-A6") | .options[0] | (.description | contains("only then --irreversible-confirmed")) and (.command[0] | contains("irreversible") | not)' "$o"
  o="$(ur_dec)"; ur_is "the browser reads that it is irreversible, without the flag (ui-read-contract/FR-011)" '.decisions[] | select(.id == "HEF-3-A6") | .options[0].description | contains("it is irreversible") and (contains("--") | not)' "$o"
  ur_is "without --commands there is neither command nor question_path (ui-read-contract/FR-013)" 'all(.decisions[]; (has("question_path") | not) and all(.options[]; has("command") | not))' "$o"
}
# SC-011: both sides in one form — no folder, no quotes round a placeholder, one name per placeholder
ur_norm() { sed -e 's#\${CLAUDE_PLUGIN_ROOT}/hooks/##g' -e 's/"<name>"/<name>/g' -e "s/\"<the scope's title>\"/<title>/g" -e 's/<first 12 of its sha256>/<sha>/g' -e 's/<deployer>/<lane>/g' -e 's/--decision-kind <n>/--decision-kind <kind>/g' \
  -e 's/<f>/<file>/g' -e 's/--verdict <it>/--verdict <verdict>/g'; }
ur_table() { # every label and command of the constant is in the orchestrator's text
  local opts text l c hooks="${UR_HOOKS:-$REPO/hooks}"
  opts="$(sed -n "/^DC_OPTIONS='/,/}'\$/p" "$hooks/ledger-reads.sh" | sed -e "1s/^DC_OPTIONS='//" -e "\$s/'\$//")"
  text="$(ur_norm < "${UR_MD:-$REPO/commands/hef.orchestrate.md}")"
  [ "$(jq '[.[][]] | length' <<<"$opts" 2>/dev/null)" -ge 25 ] 2>/dev/null || { ur_red "the option constant could not be read from hooks/ledger-reads.sh (SC-011)"; return; }
  while IFS= read -r l; do grep -qF -- "**$l**" <<<"$text" || ur_red "the option '$l' is no option of commands/hef.orchestrate.md (ui-read-contract/FR-011, SC-011)"; done < <(jq -r '[.[][].label] | unique[]' <<<"$opts")
  while IFS= read -r c; do
    # the text elides a new scope's request: the parts around its … must be there
    case "$c" in "ledger.sh request "*) grep -qF -- 'request … --supersedes <aid>' <<<"$text" || ur_red "the request of a new scope is not in commands/hef.orchestrate.md (SC-011)"; continue ;; esac
    grep -qF -- "$c" <<<"$text" || ur_red "the command '$c' is not in commands/hef.orchestrate.md (ui-read-contract/FR-014, SC-011)"
  done < <(jq -r '[.[][].command[]] | unique[]' <<<"$opts" | sed -e 's/{to}/<lane>/g' -e 's/{\([a-z]*\)}/<\1>/g')
}
ur_docs() { # step 2 reads the rows, and the clarify row names its option
  local f="${UR_MD:-$REPO/commands/hef.orchestrate.md}"
  grep -qF 'ledger.sh decisions --json --commands' "$f" || ur_red "step 2 may read decisions --json --commands (ui-read-contract/FR-014)"
}
ur_cmds; ur_table; ur_docs
ur_md_mut() { # $1 sed → ur_table must notice a changed command file
  sed "$1" "$REPO/commands/hef.orchestrate.md" > "$ur_t/md"; cmp -s "$REPO/commands/hef.orchestrate.md" "$ur_t/md" && { bad "mutation did not apply: $1"; return; }
  local red; red="$(mut_close_here; x_fail=0; UR_MD="$ur_t/md" ur_table >/dev/null 2>&1; echo "$x_fail")"; [ "$red" = 1 ] || bad "mutation survived: ur_table stayed green on hef.orchestrate.md changed"
}
mut_helper ur_md_mut
mut_run hooks/ledger-reads.sh "<name> filled from orchestrate.decider (ui-read-contract/FR-014)" ur_killed ledger-reads.sh 's/^  def line_for(\$r): put("id"; \$r.entry | arg)/  def line_for($r): (split("<name>") | join($who)) | put("id"; $r.entry | arg)/' ur_cmds
mut_run hooks/ledger-reads.sh "the title unquoted (ui-read-contract/FR-014)" ur_killed ledger-reads.sh 's/put("title"; \$r.fill.title \/\/ "" | arg)/put("title"; $r.fill.title \/\/ "")/' ur_cmds
mut_run hooks/ledger-reads.sh "intake's two commands joined (ui-read-contract/FR-014)" ur_killed ledger-reads.sh 's/--body-from-board", "ledger.sh unblock/--body-from-board \&\& ledger.sh unblock/' ur_cmds
mut_run hooks/ledger-reads.sh "an option label the orchestrator does not offer (SC-011)" ur_killed ledger-reads.sh 's/"label": "Re-verify"/"label": "Verify again"/' ur_table
mut_run commands/hef.orchestrate.md "a command changed in the orchestrator's text only (SC-011)" ur_md_mut 's/rework <id> --past-cap/rework <id> --over-cap/g'
[ "$x_fail" -eq 0 ] && ok "--commands: absolute ledger.sh lines in a list per option, the name, verdict and file left to fill, a title one argument; every label and command is hef.orchestrate.md's (ui-read-contract/FR-011, FR-014)"

# --- FR-023: the contract is documented ------------------------------------------------------------------------------------------------
# ui-read-contract/FR-023
head_ "ui-reads: docs/hooks.md documents every field the reads print, docs/install.md the config keys (ui-read-contract FR-023)"
x_fail=0
ur_documented() { # each field name the two reads print is in the contract's section; so are its promises
  local s c k t; ur_board; ur_dec_fx
  s="$(sed -n '/^### The read contract/,/^### The framework lints itself/p' "${UR_DOC:-$REPO/docs/hooks.md}")"
  c="$(grep -oE '`[^`]+`' <<<"$s")"   # code spans only: `kind` as a word of the prose documents nothing
  while IFS= read -r k; do
    grep -qE "(^|[^a-z_])$k([^a-z_]|\$)" <<<"$c" || ur_red "docs/hooks.md does not document the field '$k' (ui-read-contract/FR-023)"
  done < <({ ur_sb "$ur_w" --json; ur_dec --commands; } 2>/dev/null | jq -r '[keys[], ((.items // [])[0] // {} | keys[]), ((.decisions // [])[0] // {} | keys[]), ((.decisions // [])[0].options[0]? // {} | keys[])] | .[]' | sort -u)
  for t in 'Within a' 'raises the version' 'The only form of `decisions` a browser may get' '**Untrusted text.**' 'titles in `status-board.sh --json` are not filtered'; do
    grep -qF -- "$t" <<<"$s" || ur_red "docs/hooks.md no longer says '$t' (ui-read-contract/FR-023)"
  done
  for t in '"subjects": [' '"label": "Infrastructure"' 'size: S|M|L|XL' 'subject: <id>/<sub>'; do
    grep -qF -- "$t" "$REPO/docs/install.md" || ur_red "docs/install.md does not document '$t' (ui-read-contract/FR-023)"
  done
}
ur_documented
ur_doc_mut() { # $1 sed on docs/hooks.md → ur_documented must notice
  sed "$1" "$REPO/docs/hooks.md" > "$ur_t/doc"; cmp -s "$REPO/docs/hooks.md" "$ur_t/doc" && { bad "mutation did not apply: $1"; return; }
  local red; red="$(mut_close_here; x_fail=0; UR_DOC="$ur_t/doc" ur_documented >/dev/null 2>&1; echo "$x_fail")"; [ "$red" = 1 ] || bad "mutation survived: ur_documented stayed green on docs/hooks.md changed"
}
mut_helper ur_doc_mut
mut_run docs/hooks.md "a field left out of the contract (ui-read-contract/FR-023)" ur_doc_mut 's/evidence_truncated/evidence_cut/'
[ "$x_fail" -eq 0 ] && ok "docs/hooks.md names every field of both reads and what the version, the browser and untrusted text mean; docs/install.md the config keys (ui-read-contract/FR-023)"

# --- FR-009: the ledger joined into the board ----------------------------------------------------------------------------------------
# ui-read-contract/FR-009
head_ "ui-reads: the board carries each item's block, PR and who it waits on (ui-read-contract FR-009, SC-010)"
x_fail=0
ur_join() {
  local o; ur_board; ur_dec_fx; o="$(ur_sb "$ur_w" --json 2>"$ur_t/err")"
  ur_is "blocked_kind, pr and waits_on from the ledger, null without an entry (ui-read-contract/FR-009)" '(.items | map({key: .id, value: {blocked_kind, pr, waits_on}}) | from_entries) as $i
    | $i["HEF-1"] == {blocked_kind: "human:plan-approval", pr: null, waits_on: {name: "Ana"}} and $i["HEF-2"] == {blocked_kind: "human:merge", pr: {number: 12, url: "https://github.com/acme/app/pull/12"}, waits_on: {name: "Ana"}}
    and $i["HEF-3"] == {blocked_kind: null, pr: null, waits_on: {name: "Ana"}} and $i["HEF-4"] == {blocked_kind: "stall", pr: null, waits_on: null} and $i["HEF-10"] == {blocked_kind: null, pr: null, waits_on: null}' "$o"
  jq 'del(.orchestrate.decider)' "$ur_w/.claude/project-status.json" > "$ur_t/c2"; cp "$ur_w/.claude/project-status.json" "$ur_t/cfg.bak"; mv "$ur_t/c2" "$ur_w/.claude/project-status.json"
  o="$(ur_sb "$ur_w" --json 2>"$ur_t/err")"; mv "$ur_t/cfg.bak" "$ur_w/.claude/project-status.json"
  ur_is "no decider set: it waits on somebody without a name (ui-read-contract/FR-009)" '.items[0].waits_on == {name: null} and (.items[] | select(.id == "HEF-10") | .waits_on) == null' "$o"
  printf 'x' > "$ur_wd/HEF-9.json"; ur_no "a ledger that cannot be read refuses the board (ui-read-contract/FR-009)" "status-board --json: the ledger could not be read" ur_sb "$ur_w" --json
  rm -f "$ur_wd/HEF-9.json"; printf 'x' > "$ur_wd/actions/HEF-3-A9.json"; ur_no "decisions that cannot be read refuse the board (ui-read-contract/FR-009)" "the pending decisions could not be read" ur_sb "$ur_w" --json
}
ur_noledger() { # a board outside any repository has no ledger: nulls, and it says so
  local d="$ur_t/plain" o c; mkdir -p "$d/.claude" "$d/tasks"; ur_cfg > "$d/.claude/project-status.json"
  for c in TODO DOING DONE BACKLOG; do printf '# %s\n## HEF-%s — x\n' "$c" "${#c}" > "$d/tasks/$c.md"; done; printf '# DONE\n' > "$d/tasks/DONE.md"
  o="$(ur_sb "$d" --json 2>"$ur_t/err")"; ur_is "no ledger: false, and null fields (ui-read-contract/FR-009)" '.ledger == false and (.items | length) == 3 and all(.items[]; .blocked_kind == null and .pr == null and .waits_on == null)' "$o"
}
ur_size() { # SC-010: the time of 300 items and 100 entries, printed, not judged
  local o i t0 body=""; ur_clean; for ((i = 1; i <= 300; i++)); do body+="## 🏗 HEF-$i — item $i [P$((i % 9))]"$'\n'"app: backend"$'\n\n'; done
  ur_col "$ur_w" TODO "$body"; ur_col "$ur_w" DOING ''; ur_col "$ur_w" BACKLOG ''; ur_col "$ur_w" DONE ''
  for ((i = 1; i <= 100; i++)); do ur_put "$ur_wd" "HEF-$i" "$([ $((i % 10)) -ne 0 ] || ur_block ci)"; done
  t0=$SECONDS; o="$(ur_sb "$ur_w" --json 2>"$ur_t/err")"; t0=$((SECONDS - t0))
  ur_is "300 items, 10 of them blocked (ui-read-contract/FR-002)" '(.items | length) == 300 and ([.items[] | select(.waits_on != null)] | length) == 10' "$o"
  if [ "$t0" -lt 5 ]; then ok "SC-010: --json on 300 items and 100 entries took ${t0} s (budget 5 s)"
  else printf '  \033[33mWARN\033[0m SC-010: --json on 300 items and 100 entries took %s s, over the 5 s budget (measured, not gating)\n' "$t0"; fi
}
ur_join; ur_noledger; ur_size
mut_run hooks/board-json.sh "a ledger that refuses read as no ledger (ui-read-contract/FR-009)" ur_killed board-json.sh 's/|| bj_die "the ledger could not be read.*/|| { echo null; return 0; }/' ur_join
mut_run hooks/board-json.sh "waits_on for a block that is no decision (ui-read-contract/FR-009)" ur_killed board-json.sh 's/waits: (\$d\[0\].decisions | map({key: .entry, value: .waits_on})/waits: ($l[0] | map({key: .id, value: {name: "Ana"}})/' ur_join
[ "$x_fail" -eq 0 ] && ok "the board read joins blocked_kind, pr and waits_on by id, refuses with the ledger, and says when there is none (ui-read-contract/FR-009)"
