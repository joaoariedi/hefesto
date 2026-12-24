# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs and sed scripts are single-quoted on purpose
#
# next-priority (HEF-40) smoke checks: the board's steering read by status-board.sh (FR-001..003), register's refresh and
# the entry born with it (FR-004..006), `register --board` (FR-016), the hand-out order (FR-007), the next-up list
# (FR-008, FR-010), the lane map's {name: [repos]} form and the lane filter (FR-011, FR-012), `next --all` (FR-015) and
# the command text (FR-016). Each guard has its mutant. The person-only and lane-pinning checks are in
# tests/smoke-next-priority-security.sh.
#
# SOURCED by tests/smoke.sh, never run on its own.

if [ -z "${REPO:-}" ] || [ -z "${SMOKE_HOME:-}" ] || [ "$HOME" != "$SMOKE_HOME" ] || ! declare -F ok bad head_ sld >/dev/null; then
  if declare -F bad >/dev/null; then bad "tests/smoke-next-priority.sh: source it from tests/smoke.sh (needs REPO, SMOKE_HOME as HOME, ok, bad, head_, sld)"
  else echo "tests/smoke-next-priority.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

# --- the fixture: an in-repo tasks board (np_w), an external board (np_kb) feeding app, ops and web; runners; mutants ---
np_t="$(cd "$(mktemp -d)" && pwd -P)"; np_w="$np_t/w"; np_kb="$np_t/kb"
np_g() { git -C "$1" -c user.email=t@t -c user.name=t "${@:2}"; }
np_repo() { git init -q -b main "$1" && np_g "$1" commit -q --allow-empty -m init && mkdir -p "$1/.claude" && printf '%s\n' "$2" > "$1/.claude/project-status.json"; }
NP_LANES='"lanes": {"orchestrator": "np-orch", "plan": "np-plan", "build": ["np-b1", "np-b2"], "deploy": "np-dep"}'
np_repo "$np_w" "{\"source\": \"tasks-repo\", \"root\": \"tasks\", \"orchestrate\": {$NP_LANES}}"; mkdir -p "$np_w/tasks"
np_repo "$np_kb" '{"source": "tasks-repo", "root": "tasks", "repos": {"app": "../app", "ops": "../ops", "web": "../web"},
  "orchestrate": {"lanes": {"orchestrator": "np-orch", "plan": "np-plan", "build": {"np-b1": ["app"], "np-b2": ["ops"]}, "deploy": "np-dep"}}}'
mkdir -p "$np_kb/tasks"; for np_r in app ops web; do np_repo "$np_t/$np_r" '{"board": "../kb"}'; done
np_wd="$(sld "$np_w")"; np_kd="$(sld "$np_kb")"; mkdir -p "$np_wd" "$np_kd"
np_cols() { # the in-repo board's four columns, from the variables below
  printf '# TODO\n%s' "${NP_TODO:-}" > "$np_w/tasks/TODO.md"; printf '# DOING\n%s' "${NP_DOING:-}" > "$np_w/tasks/DOING.md"
  printf '# BACKLOG\n%s' "${NP_BACKLOG:-}" > "$np_w/tasks/BACKLOG.md"; printf '# DONE\n%s' "${NP_DONE:-}" > "$np_w/tasks/DONE.md"
}
np_run() { local d="$1"; shift   # a person in a terminal: no session, no lanes env
  (cd "$d" && env -u CLAUDE_CODE_SESSION_ID -u HEFESTO_LAUNCHER -u HEFESTO_WORKER -u HEFESTO_LANES -u HEFESTO_LANE_MAP -u HEFESTO_LANE_REPOS \
    bash "${NP_LG:-$REPO/hooks/ledger.sh}" "$@")
}
np_sb() { (cd "$np_w" && bash "${NP_SB:-$REPO/hooks/status-board.sh}" "$@"); }
np_put() { # np_put <ledger dir> <id> [jq filter] → a fresh queued entry
  jq -n --arg id "$2" '{id: $id, item_kind: "feature", phase: "queued", owner: null, blocked_on: null, attempts: 0, runs: [], verdicts: [],
    budget: {usd_cap: null, usd_spent: 0}, created: "2026-11-01T00:00:00Z", updated: "2026-11-01T00:00:00Z"}' | jq "${3:-.}" > "$1/$2.json"
}
np_set() { jq "$3" "$1/$2.json" > "$np_t/e.tmp" && mv "$np_t/e.tmp" "$1/$2.json"; }
np_sha() { { sha256sum 2>/dev/null || shasum -a 256; } < "$1" | cut -c1-64; }
np_dirsha() { (cd "$1" && find . -type f | LC_ALL=C sort | while IFS= read -r f; do printf '%s %s\n' "$f" "$(np_sha "$f")"; done) | { sha256sum 2>/dev/null || shasum -a 256; } | cut -c1-64; }
np_mut() { # np_mut <hook file> <sed script> → NP_LG / NP_SB run a scratch copy with that one file mutated (0), or bad + 1
  rm -rf "$np_t/mut"; mkdir -p "$np_t/mut"; local f; for f in "$REPO"/hooks/*; do ln -s "$f" "$np_t/mut/$(basename "$f")"; done
  rm -f "$np_t/mut/$1"; sed "$2" "$REPO/hooks/$1" > "$np_t/mut/$1"; chmod +x "$np_t/mut/$1"
  NP_LG="$np_t/mut/ledger.sh"; NP_SB="$np_t/mut/status-board.sh"
  cmp -s "$REPO/hooks/$1" "$np_t/mut/$1" && { bad "next-priority mutation did not apply to $1: $2"; return 1; }; return 0
}
np_unmut() { unset NP_LG NP_SB; }
np_killed() { # np_killed <hook file> <sed script> <test fn> — the test must go red on the mutant (in a mutation block, which names it)
  local red; np_mut "$1" "$2" || { np_unmut; return 0; }
  # the block closed inside the subshell: the test's own bad calls are its red, never this block's verdict (suite-tiers D13)
  red="$(mut_close_here; x_fail=0; "$3" >/dev/null 2>&1; echo "$x_fail")"; np_unmut
  [ "$red" = 1 ] || bad "mutation survived: $3 stayed green on hooks/$1 mutated"
}
mut_helper np_killed

# --- FR-001..003: status-board.sh reads an item's priority, position and owner -------------------------------------------
# next-priority/FR-001 next-priority/FR-002 next-priority/FR-003
head_ "next-priority: the board's priority, position and owner lines (next-priority FR-001, FR-002, FR-003)"
x_fail=0
NP_TODO=$'## HEF-3 — export [P3]\nbody\n\n## HEF-2 — nothing\n- owner: np-b2\n<!-- owner: x -->\n\n## HEF-1 — thing\npriority: p1\nPriority: P1\n\n## P12-3 — an id like a P-level\n\n## P1-2 — an id that starts like one\n\n## HEF-8 — bad\npriority: high\n\n## HEF-9 — two owners\nowner: a\nowner: b\n\n## HEF-6 — two priorities\npriority: P1\npriority: P2\n\n## HEF-31 — hidden lines\nvisible\n<!-- note\n--> <!--\nowner: np-b1\npriority: P0\n-->\n\n## HEF-32 — a > in a comment\n<!-- when a > b -->\npriority: P4\nowner: np-b1\n'
NP_DOING=$'## HEF-5 — doing it\n'; NP_BACKLOG=$'## HEF-30 — later\n'; NP_DONE=$'## HEF-7 — finished P2\n'; np_cols
np_reads() {
  local o rc
  [ "$(np_sb --item-priority HEF-3)" = 3 ] || { bad "the heading's [P3] token is the priority (next-priority/FR-001)"; x_fail=1; }
  [ "$(np_sb --item-priority HEF-1)" = 1 ] || { bad "priority: p1 and Priority: P1 are one value, 1 (next-priority/FR-001)"; x_fail=1; }
  o="$(np_sb --item-priority HEF-2)"; rc=$?; [ "$rc" = 0 ] && [ -z "$o" ] || { bad "no P-level → empty at exit 0 (next-priority/FR-001) — rc $rc '$o'"; x_fail=1; }
  o="$(np_sb --item-priority P12-3)"; [ -z "$o" ] || { bad "the item's own id P12-3 is never a P-level (next-priority/FR-001) — got '$o'"; x_fail=1; }
  o="$(np_sb --item-priority P1-2)"; [ -z "$o" ] || { bad "the item's own id P1-2 is removed before the token is read (next-priority/FR-001) — got '$o'"; x_fail=1; }
  o="$(np_sb --item-steer HEF-8 2>"$np_t/err")"; rc=$?
  { [ "$rc" -ne 0 ] && [ -z "$o" ] && grep -qF "'high' is not P0–P9" "$np_t/err"; } || { bad "priority: high refuses with no JSON, naming the value and P0–P9 (next-priority/FR-001) — rc $rc '$o' $(head -c 200 "$np_t/err")"; x_fail=1; }
  o="$(np_sb --item-steer HEF-6 2>"$np_t/err")"; rc=$?; { [ "$rc" -ne 0 ] && [ -z "$o" ]; } || { bad "two different priority: lines refuse (next-priority/FR-001)"; x_fail=1; }
  [ "$(np_sb --item-owner HEF-2)" = np-b2 ] || { bad "a bulleted owner: line counts, one inside a comment does not (next-priority/FR-003)"; x_fail=1; }
  o="$(np_sb --item-owner HEF-9 2>"$np_t/err")"; rc=$?
  { [ "$rc" -ne 0 ] && [ -z "$o" ] && grep -qF 'keep one owner: line' "$np_t/err"; } || { bad "--item-owner: two different owner: lines exit non-zero (next-priority/FR-003) — rc $rc"; x_fail=1; }
  o="$(np_sb --item-steer HEF-9 2>"$np_t/err")"; rc=$?   # which of them are lanes is register's question (review F13)
  { [ "$rc" = 0 ] && jq -e '.owner == null and .owners == ["a", "b"]' <<<"$o" >/dev/null 2>&1; } || { bad "--item-steer lists both owner: values, no refusal (next-priority/FR-006) — rc $rc '$o'"; x_fail=1; }
  # a comment opened on the line that closes the previous one hides its lines; a > inside a one-line comment hides nothing after it
  o="$(np_sb --item-steer HEF-31)"; jq -e '.priority == null and .owners == []' <<<"$o" >/dev/null 2>&1 || { bad "lines inside an HTML comment never count (next-priority/FR-001, FR-003) — '$o'"; x_fail=1; }
  o="$(np_sb --item-steer HEF-32)"; jq -e '.priority == 4 and .owner == "np-b1"' <<<"$o" >/dev/null 2>&1 || { bad "a > inside a one-line comment hides no later visible line (next-priority/FR-001, FR-003) — '$o'"; x_fail=1; }
  [ "$(np_sb --item-position HEF-1)" = "$(printf 'todo\t3')" ] || { bad "HEF-1 is todo, 3rd (next-priority/FR-002) — got '$(np_sb --item-position HEF-1)'"; x_fail=1; }
  [ "$(np_sb --item-position HEF-5)" = "$(printf 'doing\t1')" ] || { bad "HEF-5 is doing, 1st (next-priority/FR-002)"; x_fail=1; }
  o="$(np_sb --item-position HEF-7)"; rc=$?; [ "$rc" = 0 ] && [ -z "$o" ] || { bad "an item only in done has no position, exit 0 (next-priority/FR-002) — rc $rc '$o'"; x_fail=1; }
  [ "$(np_sb --item-steer HEF-1)" = '{"priority":1,"column":"todo","index":3,"owner":null,"owners":[],"trusted":true,"why":""}' ] \
    || { bad "--item-steer is one JSON line from one read (next-priority/FR-001) — got $(np_sb --item-steer HEF-1)"; x_fail=1; }
}
np_reads
mut_run hooks/board-steer.sh "the lower-casing before sort -u dropped (next-priority/FR-001)" np_killed board-steer.sh "s/ | tr 'A-Z' 'a-z' | sed/ | sed/" np_reads
mut_run hooks/board-steer.sh "the item's own id kept in the heading (next-priority/FR-001)" np_killed board-steer.sh 's/h="\${h\/\/"\$1"\/ }"/:/' np_reads
mut_run hooks/board-steer.sh "steer_position searches done (next-priority/FR-002)" np_killed board-steer.sh 's/for c in doing todo backlog; do/for c in done doing todo backlog; do/' np_reads
mut_run hooks/board-steer.sh "the steer parsers inlined into jq (a refusal's exit lost) (next-priority/FR-001)" np_killed board-steer.sh 's/p="\$(steer_priority "\$1" "\$t")" || exit 1/p="$(steer_priority "$1" "$t")"/' np_reads
mut_run hooks/board-steer.sh "every || true dropped (status-board runs under pipefail) (next-priority/FR-001)" np_killed board-steer.sh 's/ || true//g' np_reads
mut_run hooks/board-steer.sh "status-board's strip_comments used for priority: (review F2) (next-priority/FR-001)" np_killed board-steer.sh 's/v="\$(steer_uncomment <<<"\$2" | key_lines priority/v="$(strip_comments <<<"$2" | key_lines priority/' np_reads
mut_run hooks/board-steer.sh "status-board's strip_comments used for owner: (review F2) (next-priority/FR-003)" np_killed board-steer.sh 's/{ steer_uncomment <<<"\$1" | key_lines owner/{ strip_comments <<<"$1" | key_lines owner/' np_reads
mut_run hooks/board-steer.sh "--item-owner no longer refuses two values (next-priority/FR-003)" np_killed board-steer.sh 's/\[ "\$n" -le 1 \] || die "status-board --item-owner/true || die "status-board --item-owner/' np_reads
[ "$x_fail" -eq 0 ] && ok "status-board reads priority (body line over heading token, case-folded, own id ignored), position (doing/todo/backlog, none for done) and owner (comment-stripped, --item-owner one line) (next-priority/FR-001..003)"

# --- FR-004..006: register — a new entry is born with its steering; an existing one's steering follows the board ---------
# next-priority/FR-004 next-priority/FR-005 next-priority/FR-006
head_ "next-priority: register records and refreshes only the steering fields (next-priority FR-004, FR-005, FR-006, SC-006, SC-011)"
x_fail=0
np_reg_fx() { rm -f "$np_wd"/*.json "$np_wd"/.*.json* 2>/dev/null; rm -rf "$np_wd/.claim.lock"
  NP_TODO=$'## HEF-1 — thing\npriority: P1\nowner: np-b2\n\n## HEF-2 — person owner\nowner: alice\n\n## HEF-8 — bad\npriority: high\n'
  NP_TODO+=$'\n## HEF-3 — two people\nowner: alice\nowner: bob\n\n## HEF-4 — two lanes\nowner: np-b1\nowner: np-b2\n\n## HEF-5 — a person and a lane\nowner: alice\nowner: np-b1\n'
  NP_DOING=""; NP_BACKLOG=""; NP_DONE=""; np_cols; }
np_reg() {
  local o rc s1 s2
  np_reg_fx
  o="$(np_run "$np_w" register HEF-1 --ref todo#HEF-1 2>&1)"
  jq -e '.priority == 1 and .board_pos == {column: "todo", index: 1} and .lane_affinity == "np-b2"' "$np_wd/HEF-1.json" >/dev/null 2>&1 \
    || { bad "a new entry is born with priority, board_pos and lane_affinity (next-priority/FR-004) — $o / $(head -c 300 "$np_wd/HEF-1.json" 2>/dev/null)"; x_fail=1; }
  o="$(np_run "$np_w" register HEF-2 --ref todo#HEF-2 2>&1)"
  { jq -e '.lane_affinity == null' "$np_wd/HEF-2.json" >/dev/null 2>&1 && grep -qF "owner: 'alice' is not a build lane — ignored" <<<"$o"; } \
    || { bad "an owner: that is no build lane records null and says so (next-priority/FR-006) — $o"; x_fail=1; }
  o="$(np_run "$np_w" register HEF-8 --ref todo#HEF-8 2>&1)"; rc=$?
  { [ "$rc" -ne 0 ] && [ ! -e "$np_wd/HEF-8.json" ] && grep -qF 'is not P0–P9' <<<"$o"; } || { bad "a malformed priority: leaves no entry (next-priority/FR-004) — rc $rc $o"; x_fail=1; }
  # review F13: owner: lines naming people are ignored, never refused; only two BUILD lanes refuse (US4)
  o="$(np_run "$np_w" register HEF-3 --ref todo#HEF-3 2>&1)"; rc=$?
  { [ "$rc" = 0 ] && jq -e '.lane_affinity == null' "$np_wd/HEF-3.json" >/dev/null 2>&1 && grep -qF "owner: 'alice' is not a build lane — ignored" <<<"$o" && grep -qF "owner: 'bob' is not a build lane — ignored" <<<"$o"; } \
    || { bad "two owner: lines naming people register with no affinity, both named as ignored (next-priority/FR-006) — rc $rc $o"; x_fail=1; }
  o="$(np_run "$np_w" register HEF-4 --ref todo#HEF-4 2>&1)"; rc=$?
  { [ "$rc" -ne 0 ] && [ ! -e "$np_wd/HEF-4.json" ] && grep -qF 'names 2 lanes (np-b1 and np-b2) — keep one owner: line' <<<"$o"; } \
    || { bad "two owner: lines naming different build lanes refuse, no entry (next-priority/FR-004, US4) — rc $rc $o"; x_fail=1; }
  o="$(np_run "$np_w" register HEF-5 --ref todo#HEF-5 2>&1)"; rc=$?
  { [ "$rc" = 0 ] && jq -e '.lane_affinity == "np-b1"' "$np_wd/HEF-5.json" >/dev/null 2>&1 && grep -qF "owner: 'alice' is not a build lane — ignored" <<<"$o"; } \
    || { bad "a person and a build lane: the lane is the affinity, the person ignored (next-priority/FR-006) — rc $rc $o"; x_fail=1; }
  [ -z "$(find "$np_wd" -maxdepth 1 \( -name '.claim.lock*' -o -name '.HEF-*' \) -print)" ] || { bad "register leaves no temp file and no .claim.lock (next-priority/FR-004): $(ls -A "$np_wd" | tr '\n' ' ')"; x_fail=1; }
  # the person edits the board: HEF-1 drops to P3 and moves below HEF-2; the entry was last updated yesterday with spend
  np_set "$np_wd" HEF-1 '.updated = "2026-01-01T00:00:00Z" | .budget.usd_spent = 4'
  NP_TODO=$'## HEF-2 — person owner\nowner: alice\n\n## HEF-1 — thing\npriority: P3\nowner: np-b2\n'; np_cols
  cp "$np_wd/HEF-1.json" "$np_t/before.json"
  o="$(np_run "$np_w" register HEF-1 --ref todo#HEF-1 2>&1)"
  { grep -qF 'HEF-1 already registered (steering refreshed: priority P1→P3, position todo#1→todo#2)' <<<"$o" \
    && jq -e --slurpfile b "$np_t/before.json" '(del(.priority, .board_pos, .lane_affinity, .steer_at)) == ($b[0] | del(.priority, .board_pos, .lane_affinity, .steer_at)) and .priority == 3 and (.steer_at | startswith(now | todate | .[0:10]))' "$np_wd/HEF-1.json" >/dev/null 2>&1; } \
    || { bad "a refresh rewrites only priority/board_pos/lane_affinity and stamps .steer_at, .updated kept (next-priority/FR-005, SC-006) — $o / $(head -c 400 "$np_wd/HEF-1.json")"; x_fail=1; }
  jq -e --arg d "$(date -u +%Y-%m-%d)" 'map(.id) | index("HEF-1") | not' <<<"$(np_run "$np_w" list --today 2>/dev/null)" >/dev/null 2>&1 \
    || { bad "a refreshed entry with spend, updated yesterday, is not in list --today (next-priority/FR-005, SC-006)"; x_fail=1; }
  s1="$(np_sha "$np_wd/HEF-1.json")"; o="$(np_run "$np_w" register HEF-1 --ref todo#HEF-1 2>&1)"; s2="$(np_sha "$np_wd/HEF-1.json")"
  { [ "$s1" = "$s2" ] && grep -qF '(left untouched)' <<<"$o"; } || { bad "an unchanged item leaves the entry sha256-identical (next-priority/FR-005, SC-011) — $o"; x_fail=1; }
  NP_TODO=$'## HEF-1 — thing\npriority: P3\n'; np_cols            # the person removes the owner: line (US4, review F20)
  o="$(np_run "$np_w" register HEF-1 --ref todo#HEF-1 2>&1)"
  { grep -qF 'lane np-b2→none' <<<"$o" && jq -e '.lane_affinity == null and .priority == 3' "$np_wd/HEF-1.json" >/dev/null 2>&1; } \
    || { bad "removing the owner: line clears the lane affinity at the next register (next-priority/FR-005, SC-006) — $o / $(head -c 300 "$np_wd/HEF-1.json")"; x_fail=1; }
  s1="$(np_sha "$np_wd/HEF-1.json")"
  NP_TODO=$'## HEF-1 — thing\npriority: urgent\n'; np_cols
  o="$(np_run "$np_w" register HEF-1 --ref todo#HEF-1 2>&1)"; rc=$?
  { [ "$rc" -ne 0 ] && [ "$s1" = "$(np_sha "$np_wd/HEF-1.json")" ]; } || { bad "a malformed priority: on an existing entry refuses, entry byte-identical (next-priority/FR-005, SC-006) — rc $rc"; x_fail=1; }
}
np_skip() { # owned, blocked, in-flight and done entries are not read: the board no longer holds them, and they are untouched
  local id o rc s
  np_reg_fx; NP_TODO=""; np_cols
  np_put "$np_wd" HEF-11 '.owner = {session_name: "impl", role: "implement", started: (now | todate), pid: 4242}'
  np_put "$np_wd" HEF-12 '.blocked_on = {kind: "ci", since: "2026-11-01T00:00:00Z"}'
  np_put "$np_wd" HEF-13 '.phase = "verify"'; np_put "$np_wd" HEF-14 '.phase = "pr"'; np_put "$np_wd" HEF-15 '.phase = "merged"'
  for id in HEF-11 HEF-12 HEF-13 HEF-14 HEF-15; do
    s="$(np_sha "$np_wd/$id.json")"; o="$(np_run "$np_w" register "$id" --ref "todo#$id" 2>&1)"; rc=$?
    { [ "$rc" = 0 ] && grep -qF "$id already registered (left untouched)" <<<"$o" && [ "$s" = "$(np_sha "$np_wd/$id.json")" ]; } \
      || { bad "$id (owned/blocked/verify/pr/merged) is not read from the board and left untouched (next-priority/FR-005, SC-011) — rc $rc $o"; x_fail=1; }
  done
}
np_race() { # an owner claims the entry while register reads the board: the in-lock re-check leaves it untouched (T007)
  local src d="$np_t/race" f o
  src="$(dirname "${NP_LG:-$REPO/hooks/ledger.sh}")"      # the hooks (or np_killed's mutant copy) under test
  rm -rf "$d"; mkdir -p "$d"; for f in "$src"/*; do ln -s "$f" "$d/$(basename "$f")"; done
  rm -f "$d/status-board.sh"                               # FakeRacingBoard: answers, then a claim lands before the lock
  cat > "$d/status-board.sh" <<EOF
#!/bin/bash
o=\$(bash "$src/status-board.sh" "\$@"); rc=\$?
if [ "\$1" = --item-steer ]; then
  jq '.owner = {session_name: "racer", role: "implement", started: (now | todate), pid: 4242}' "$np_wd/HEF-1.json" > "$np_t/race.tmp" && mv "$np_t/race.tmp" "$np_wd/HEF-1.json"
fi
printf '%s\n' "\$o"; exit \$rc
EOF
  chmod +x "$d/status-board.sh"
  np_reg_fx; np_run "$np_w" register HEF-1 --ref todo#HEF-1 >/dev/null 2>&1
  NP_TODO=$'## HEF-1 — thing\npriority: P3\n'; np_cols
  o="$(NP_LG="$d/ledger.sh" np_run "$np_w" register HEF-1 --ref todo#HEF-1 2>&1)"
  { grep -qF 'HEF-1 already registered (left untouched)' <<<"$o" \
    && jq -e '.owner.session_name == "racer" and .priority == 1 and .lane_affinity == "np-b2"' "$np_wd/HEF-1.json" >/dev/null 2>&1; } \
    || { bad "an entry claimed during the board read is left untouched by the refresh (next-priority/FR-005) — $o / $(head -c 300 "$np_wd/HEF-1.json")"; x_fail=1; }
  [ ! -e "$np_wd/.claim.lock" ] || { bad "the refresh releases the claim lock (next-priority/FR-005)"; x_fail=1; }
}
np_steerfile() { # init --steer-file: validated before the one write; a refusal names the field and leaves no entry (T008, review F17)
  local f="$np_t/steer.json" o rc c
  np_reg_fx
  for c in '[1]|is not a JSON object' '{"priority": 12}|priority must be an integer 0–9' '{"priority": 1.5}|priority must be an integer 0–9' \
    '{"board_pos": {"column": "done", "index": 1}}|board_pos must be null or' '{"board_pos": {"column": "todo", "index": 0}}|board_pos must be null or' \
    "{\"lane_affinity\": \"alice\"}|lane_affinity 'alice' is not a build lane" "{\"lane_affinity\": \"np-plan\"}|lane_affinity 'np-plan' is not a build lane"; do
    printf '%s\n' "${c%%|*}" > "$f"
    o="$(np_run "$np_w" init HEF-60 --kind tasks-repo --ref todo#HEF-60 --steer-file "$f" 2>&1)"; rc=$?
    { [ "$rc" -ne 0 ] && [ ! -e "$np_wd/HEF-60.json" ] && grep -qF -- "${c#*|}" <<<"$o"; } \
      || { bad "init --steer-file ${c%%|*} refused naming the field, no entry (next-priority/FR-004) — rc $rc $o"; x_fail=1; }
  done
  printf '%s\n' '{"priority": 2, "board_pos": {"column": "backlog", "index": 3}, "lane_affinity": "np-b1", "phase": "merged"}' > "$f"
  np_run "$np_w" init HEF-61 --kind tasks-repo --ref todo#HEF-61 --steer-file "$f" >/dev/null 2>&1
  jq -e '.priority == 2 and .board_pos == {column: "backlog", index: 3} and .lane_affinity == "np-b1" and .phase == "queued"' "$np_wd/HEF-61.json" >/dev/null 2>&1 \
    || { bad "init --steer-file: born with the three fields only, nothing else from the file (next-priority/FR-004) — $(head -c 300 "$np_wd/HEF-61.json" 2>/dev/null)"; x_fail=1; }
}
np_nolanes() { # no lane config and a folder name that is no session name ("my app"): register works as before (review F1)
  local p="$np_t/my app" pd o rc c
  [ -d "$p" ] || { np_repo "$p" '{"source": "tasks-repo", "root": "tasks"}'; mkdir -p "$p/tasks"; }
  printf '# TODO\n## HEF-1 — a thing\nbody\n\n## HEF-2 — a person owns it\nowner: alice\n' > "$p/tasks/TODO.md"
  for c in DOING BACKLOG DONE; do printf '# %s\n' "$c" > "$p/tasks/$c.md"; done
  pd="$(sld "$p")"; rm -rf "$pd"; mkdir -p "$pd"
  o="$(np_run "$p" register HEF-1 --ref todo#HEF-1 2>&1)"; rc=$?
  { [ "$rc" = 0 ] && [ -f "$pd/HEF-1.json" ]; } || { bad "an item with no owner: registers in a project whose folder is no session name (next-priority/FR-004) — rc $rc $o"; x_fail=1; }
  o="$(np_run "$p" register --board 2>&1)"; rc=$?
  { [ "$rc" = 0 ] && jq -e '.lane_affinity == null' "$pd/HEF-2.json" >/dev/null 2>&1 && grep -qF "owner: 'alice' is not a build lane — ignored" <<<"$o"; } \
    || { bad "an owner: line there is ignored (no lanes), never a refusal (next-priority/FR-006) — rc $rc $o"; x_fail=1; }
  rm -rf "$pd"
}
np_reg; np_skip; np_race; np_steerfile; np_nolanes
mut_run hooks/ledger-priority.sh "the refresh stamps .updated (write_entry instead of write_entry_steer) (next-priority/FR-005)" np_killed ledger-priority.sh 's/| write_entry_steer "\$1" || exit 1/| write_entry "$1" || exit 1/' np_reg
mut_run hooks/ledger-priority.sh "the skip test dropped (owned/blocked/in-flight read) (next-priority/FR-005)" np_killed ledger-priority.sh 's/^steer_skip() { jq -e /steer_skip() { false \&\& jq -e /' np_skip
mut_run hooks/ledger-priority.sh "any owner value taken as the lane affinity (next-priority/FR-006)" np_killed ledger-priority.sh 's/select(\$lm\[.\] == "build")\]\[0\]/select(true)][0]/' np_reg
mut_run hooks/ledger-priority.sh "two build lanes in owner: lines no longer refused (next-priority/FR-004, US4)" np_killed ledger-priority.sh 's/\[ "\${b%% \*}" -le 1 \] || die/true || die/' np_reg
mut_run hooks/ledger-priority.sh "the lane map read for every item (review F1) (next-priority/FR-004)" np_killed ledger-priority.sh 's/if jq -e '"'"'(.owners \/\/ \[\]) | length > 0'"'"' <<<"\$j" >\/dev\/null 2>&1; then lm=\$(steer_lane_map) || exit 1; fi/lm=$(lane_map) || exit 1/' np_nolanes
mut_run hooks/ledger-priority.sh "an unresolvable default lane map refuses (review F1) (next-priority/FR-006)" np_killed ledger-priority.sh 's/2>\/dev\/null || echo "\$EMPTY_OBJ"$/|| exit 1/' np_nolanes
mut_run hooks/ledger-priority.sh "the refresh never writes .lane_affinity (review F20) (next-priority/FR-005)" np_killed ledger-priority.sh 's/ | \.lane_affinity = \$s\.lane_affinity'"'"' <<<"\$e" | write_entry_steer/'"'"' <<<"$e" | write_entry_steer/' np_reg
mut_run hooks/ledger.sh "init writes no --steer-file fields (next-priority/FR-004)" np_killed ledger.sh 's/ + \$sj. | write_entry/'"'"' | write_entry/' np_reg
mut_run hooks/ledger-priority.sh "the in-lock re-check dropped (next-priority/FR-005, T007)" np_killed ledger-priority.sh '/# claimed meanwhile (review 2 #5)/d' np_race
mut_run hooks/ledger.sh "init --steer-file not validated (review F17) (next-priority/FR-004)" np_killed ledger.sh 's/SJ=\$(steer_file_check "\$STEER")/SJ=$(cat "$STEER")/' np_steerfile
mut_run hooks/ledger-priority.sh "the --steer-file affinity check dropped (next-priority/FR-004, T008)" np_killed ledger-priority.sh "s/|| die \"ledger init \$ID: --steer-file lane_affinity/|| true \"ledger init \$ID: --steer-file lane_affinity/" np_steerfile
[ "$x_fail" -eq 0 ] && ok "register: born with its steering in one write, a refusal leaves no entry; owner: people ignored, two build lanes refused; a refresh rewrites only the three fields with .updated kept, a removed owner: clears the lane; unchanged → byte-identical; owned/blocked/in-flight/done not read, a claim during the read honoured; init --steer-file validated; no lanes, no refusal (next-priority/FR-004..006)"

# --- FR-016: register --board ---------------------------------------------------------------------------------------------
# next-priority/FR-016
head_ "next-priority: register --board — one call registers, refreshes, refuses by id and reports orphans (next-priority FR-016)"
x_fail=0
np_board() {
  local o rc s
  np_reg_fx
  NP_TODO=$'## HEF-1 — thing\npriority: P1\n\n## HEF-8 — bad\npriority: high\n\n## HEF-2 — new\n'
  np_cols; np_run "$np_w" register HEF-1 --ref todo#HEF-1 >/dev/null 2>&1
  np_put "$np_wd" HEF-20                                         # a queued entry no column holds: an orphan
  np_put "$np_wd" HEF-30 '.source = {ref: "backlog#HEF-30"}'      # registered from the backlog: refreshed, never an orphan
  NP_TODO=$'## HEF-8 — bad\npriority: high\n\n## HEF-2 — new\n'; NP_DOING=$'## HEF-1 — thing\npriority: P1\n\n## HEF-5 — doing, no entry\n'
  NP_BACKLOG=$'## HEF-30 — later [P4]\n'; np_cols
  s="$(np_sha "$np_wd/HEF-20.json")"
  o="$(np_run "$np_w" register --board 2>&1)"; rc=$?
  { [ "$rc" = 4 ] && grep -qF 'HEF-8 refused:' <<<"$o" && [ -f "$np_wd/HEF-2.json" ] && [ ! -e "$np_wd/HEF-8.json" ] && [ ! -e "$np_wd/HEF-5.json" ]; } \
    || { bad "--board: a refusal among good ids → exit 4, the refused id named, the others registered, no entry for a doing id (next-priority/FR-016) — rc $rc $o"; x_fail=1; }
  jq -e '.board_pos == {column: "doing", index: 1}' "$np_wd/HEF-1.json" >/dev/null 2>&1 || { bad "an item moved to doing gets column doing (next-priority/FR-016) — $(head -c 300 "$np_wd/HEF-1.json")"; x_fail=1; }
  { grep -qF 'HEF-20 orphaned: no longer on the board' <<<"$o" && [ "$s" = "$(np_sha "$np_wd/HEF-20.json")" ] && ! grep -qF 'HEF-30 orphaned' <<<"$o" \
    && jq -e '.priority == 4 and .board_pos.column == "backlog"' "$np_wd/HEF-30.json" >/dev/null 2>&1; } \
    || { bad "an entry off the board is reported orphaned and left byte-identical; a backlog entry is refreshed, not orphaned (next-priority/FR-016) — $o"; x_fail=1; }
  grep -qE '^register --board: 1 registered, [0-9]+ refreshed, 1 refused, 1 orphaned, [0-9]+ unchanged$' <<<"$o" || { bad "one final count line (next-priority/FR-016) — $o"; x_fail=1; }
  [ -z "$(find "$np_wd" -maxdepth 1 \( -name '.claim.lock*' -o -name '.HEF-*' \) -print)" ] || { bad "--board leaves no temp file and no .claim.lock (next-priority/FR-016): $(ls -A "$np_wd" | tr '\n' ' ')"; x_fail=1; }
  rm -f "$np_w/tasks/DOING.md"; s="$(np_dirsha "$np_wd")"
  o="$(np_run "$np_w" register --board 2>&1)"; rc=$?
  { [ "$rc" = 1 ] && [ "$s" = "$(np_dirsha "$np_wd")" ]; } || { bad "a column that cannot be listed → exit 1, nothing written (next-priority/FR-016) — rc $rc $o"; x_fail=1; }
  np_cols
}
np_board
mut_run hooks/ledger-priority.sh "exit 0 after a refusal (next-priority/FR-016)" np_killed ledger-priority.sh 's/\[ "\$k" -eq 0 \] || exit 4/:/' np_board
mut_run hooks/ledger-priority.sh "the orphan scan dropped (next-priority/FR-016)" np_killed ledger-priority.sh 's/o=\$(board_orphans "\$(cut -f2 <<<"\$listing")")/o=""/' np_board
mut_run hooks/ledger-priority.sh "the backlog listing dropped (next-priority/FR-016)" np_killed ledger-priority.sh 's/then echo backlog; fi/then :; fi/' np_board
mut_run hooks/ledger-priority.sh "entries created for doing ids (next-priority/FR-016)" np_killed ledger-priority.sh 's/elif \[ "\$col" = todo \]; then/elif true; then/' np_board
[ "$x_fail" -eq 0 ] && ok "register --board: registers todo ids, refreshes every listed entry (a todo→doing move included), exit 4 after processing every id, orphans reported and kept, exit 1 on an unlisted column (next-priority/FR-016)"

# --- FR-007, FR-010, FR-015: the hand-out order, in-repo and external; deploy unchanged; --all -----------------------------
# next-priority/FR-007 next-priority/FR-010 next-priority/FR-015
head_ "next-priority: next hands out pinned, then priority, column, index, age, id (next-priority FR-007, FR-010, FR-015, SC-001, SC-002, SC-007, SC-008)"
x_fail=0
np_order_fx() { # $1 ledger dir, $2 repo field ("" in-repo)
  rm -rf "${1:?}"/*.json "$1/next-up"
  local r=''; [ -z "$2" ] || r="| .repo = \"$2\""
  np_put "$1" HEF-3 ".priority = 3 | .board_pos = {column: \"todo\", index: 1} $r"
  np_put "$1" HEF-2 ".board_pos = {column: \"todo\", index: 2} $r"
  np_put "$1" HEF-1 ".priority = 1 | .board_pos = {column: \"todo\", index: 3} $r"
  np_put "$1" HEF-4 ".priority = 2 | .board_pos = {column: \"backlog\", index: 1} $r"
  np_put "$1" HEF-5 ".priority = 2 | .board_pos = {column: \"todo\", index: 9} $r"
  np_put "$1" HEF-6 ".priority = 2 | .board_pos = {column: \"todo\", index: 4} $r"
  np_put "$1" HEF-10 ".created = \"2026-10-01T00:00:00Z\" $r"   # no priority, no position, older than HEF-2's twin below
  np_put "$1" HEF-9 ".created = \"2026-10-02T00:00:00Z\" $r"
  np_put "$1" HEF-40 ".phase = \"pr\" | .pr = {url: \"https://github.com/acme/app/pull/4\"} $r"
}
NP_WANT=$'HEF-1\nHEF-6\nHEF-5\nHEF-4\nHEF-3\nHEF-2\nHEF-10\nHEF-9'
np_order() {
  local o first d
  for d in in-repo external; do
    if [ "$d" = in-repo ]; then np_order_fx "$np_wd" ""; o="$(np_run "$np_w" next --stage build --all 2>&1)"; first="$(np_run "$np_w" next --stage build 2>&1)"
    else np_order_fx "$np_kd" app; o="$(np_run "$np_kb" next --stage build --all 2>&1)"; first="$(np_run "$np_kb" next --stage build 2>&1)"; fi
    [ "$o" = "$NP_WANT" ] || { bad "$d: P1 below P3 first, then P2 by column (todo before backlog) and index, unranked after P9 by age (next-priority/FR-007, SC-001, SC-002) — got $(tr '\n' ' ' <<<"$o")"; x_fail=1; }
    [ "$first" = "$(head -n 1 <<<"$o")" ] || { bad "$d: --all's first line is what next prints (next-priority/FR-015, SC-008) — $first vs $(head -n 1 <<<"$o")"; x_fail=1; }
  done
  np_order_fx "$np_wd" ""; o="$(np_run "$np_w" next --stage plan --all 2>&1)"    # review F19: the plan stage too
  [ "$o" = "$NP_WANT" ] || { bad "next --stage plan hands out in the same order (next-priority/FR-007) — got $(tr '\n' ' ' <<<"$o")"; x_fail=1; }
  mkdir -p "$np_wd/next-up"; echo 'not json' > "$np_wd/next-up/list.json"
  o="$(np_run "$np_w" next --stage deploy 2>&1)"; [ "$o" = HEF-40 ] || { bad "an invalid next-up list never touches next --stage deploy (next-priority/FR-007, SC-007) — got $o"; x_fail=1; }
  np_run "$np_w" next --stage build >/dev/null 2>&1 && { bad "an invalid next-up list makes next --stage build exit 1, never 'no pins' (next-priority/FR-010)"; x_fail=1; }
  rm -rf "$np_wd/next-up"
  local s; s="$(np_dirsha "$np_wd")"; np_run "$np_w" next --stage build --all >/dev/null 2>&1; [ "$s" = "$(np_dirsha "$np_wd")" ] || { bad "next --all is read-only (next-priority/FR-015)"; x_fail=1; }
}
np_order
mut_run hooks/ledger.sh "ORDER back to ID_SORT (next-priority/FR-007, SC-001)" np_killed ledger.sh 's/ORDER="\$NEXT_ORDER"/ORDER="$ID_SORT"/g' np_order
mut_run hooks/ledger.sh "the plan stage's ORDER back to ID_SORT (review F19) (next-priority/FR-007)" np_killed ledger.sh '/^      plan) /s/ORDER="\$NEXT_ORDER"/ORDER="$ID_SORT"/' np_order
mut_run hooks/ledger-priority.sh "the column key dropped (next-priority/FR-007, SC-002)" np_killed ledger-priority.sh 's/({"doing": 0, "todo": 1, "backlog": 2}\[.board_pos.column \/\/ ""\] \/\/ 3),//' np_order
mut_run hooks/ledger.sh "deploy reads the next-up list (next-priority/FR-007)" np_killed ledger.sh 's/\[ "\$STAGE" = deploy \] || PINJ=/PINJ=/' np_order
mut_run hooks/ledger.sh "--all prints the reversed order (next-priority/FR-015)" np_killed ledger.sh "s/|| PICK='.\[\].id'/|| PICK='reverse | .[].id'/" np_order
[ "$x_fail" -eq 0 ] && ok "next: priority, column rank, index, age, id — plan and build, in-repo and external; deploy unchanged by an invalid list; --all = the order, read-only (next-priority/FR-007, FR-010, FR-015)"

# --- FR-008, FR-010: the next-up list --------------------------------------------------------------------------------------
# next-priority/FR-008 next-priority/FR-010
head_ "next-priority: prioritize pins the next-up order (next-priority FR-008, FR-010, SC-005)"
x_fail=0
np_pin() {
  local o
  rm -rf "$np_wd"/*.json "$np_wd/next-up"
  np_put "$np_wd" HEF-5 '.priority = 3'; np_put "$np_wd" HEF-6 '.priority = 1'; np_put "$np_wd" HEF-7 '.priority = 2'
  np_run "$np_w" prioritize HEF-5 --reviewed-by-human --by Ana >/dev/null 2>"$np_t/err" || { bad "prioritize HEF-5 failed: $(head -c 300 "$np_t/err")"; x_fail=1; }
  o="$(np_run "$np_w" prioritize HEF-7 --first --reviewed-by-human --by Ana 2>&1)"
  [ "$o" = $'HEF-7\nHEF-5' ] || { bad "the list is HEF-7, HEF-5 after --first (next-priority/FR-008) — got $o"; x_fail=1; }
  o="$(np_run "$np_w" next --stage build --all 2>&1)"
  [ "$o" = $'HEF-7\nHEF-5\nHEF-6' ] || { bad "pinned ids first, list order, then the unpinned by priority (next-priority/FR-008, SC-005) — got $(tr '\n' ' ' <<<"$o")"; x_fail=1; }
  o="$(np_run "$np_w" prioritize HEF-5 --first --reviewed-by-human --by Ana 2>&1)"
  [ "$o" = $'HEF-5\nHEF-7' ] || { bad "a re-pin moves the id, never lists it twice (next-priority/FR-008) — got $o"; x_fail=1; }
  jq -e '(.pins | length) == 3 and all(.pins[]; .by == "Ana" and .decider == "person") and .pins[1].first == true' "$np_wd/next-up/list.json" >/dev/null 2>&1 \
    || { bad "every pin is logged with its decider in the list file (next-priority/FR-008) — $(head -c 400 "$np_wd/next-up/list.json" 2>/dev/null)"; x_fail=1; }
  np_set "$np_wd" HEF-5 '.phase = "merged"'
  o="$(np_run "$np_w" prioritize HEF-6 --reviewed-by-human --by Ana 2>&1)"
  [ "$o" = $'HEF-7\nHEF-6' ] || { bad "writing the list drops a merged id (next-priority/FR-010) — got $o"; x_fail=1; }
  np_run "$np_w" list >/dev/null 2>&1 && np_run "$np_w" next --stage build >/dev/null 2>&1 || { bad "list and next work with a pin present (the list is no entry) (next-priority/FR-008)"; x_fail=1; }
}
np_pin
mut_run hooks/ledger-priority.sh "the prune on write dropped (next-priority/FR-010)" np_killed ledger-priority.sh 's/j=\$(nextup_prune <<<"\$1")/j="$1"/' np_pin
[ "$x_fail" -eq 0 ] && ok "prioritize: end or --first, moved never duplicated, each pin logged with the person, a merged id pruned, next honours the list (next-priority/FR-008, FR-010)"

# --- FR-011, FR-012: the {name: [repos]} map and the lane filter --------------------------------------------------------------
# next-priority/FR-011 next-priority/FR-012
head_ "next-priority: orchestrate.lanes.build {name: [repos]} and next --lane (next-priority FR-011, FR-012, SC-003, SC-004)"
x_fail=0
np_map() { # resolve_lane_map's object form, read through lane-lib.sh itself
  local c="$np_t/map.json" o
  # shellcheck source=hooks/lane-lib.sh
  np_rlm() { printf '%s\n' "$1" > "$c"; (. "${NP_LL:-$REPO/hooks/lane-lib.sh}"; resolve_lane_map "$c" "$np_t/x" 2>&1); }
  o="$(np_rlm '{"orchestrate": {"lanes": {"build": {"np-b1": ["app"], "np-b2": ["ops", "web"]}}}}')"
  jq -e '.["np-b1"] == "build" and .["np-b2"] == "build"' <<<"$o" >/dev/null 2>&1 || { bad "the map form gives every key role build (next-priority/FR-011) — $o"; x_fail=1; }
  o="$(np_rlm '{"orchestrate": {"lanes": {"build": {"np-b1": []}}}}')"; grep -qF 'orchestrate.lanes.build.np-b1:' <<<"$o" || { bad "an empty list is refused naming the key (next-priority/FR-011) — $o"; x_fail=1; }
  o="$(np_rlm '{"orchestrate": {"lanes": {"build": {"np-b1": "app"}}}}')"; grep -qF 'orchestrate.lanes.build.np-b1:' <<<"$o" || { bad "a value that is no list is refused naming the key (next-priority/FR-011) — $o"; x_fail=1; }
  o="$(np_rlm '{"orchestrate": {"lanes": {"build": {"np b!": ["app"]}}}}')"; grep -qF 'orchestrate.lanes.build.np?b?:' <<<"$o" || { bad "a key that is no session name is refused, named through the filter (next-priority/FR-011) — $o"; x_fail=1; }
  o="$(np_rlm '{"orchestrate": {"lanes": {"build": {"np-b1": ["a b"]}}}}')"; grep -qF 'orchestrate.lanes.build.np-b1:' <<<"$o" || { bad "a repo name outside the name shape is refused (next-priority/FR-011) — $o"; x_fail=1; }
  o="$(np_rlm "{\"orchestrate\": {\"lanes\": {\"build\": $(jq -nc '[range(9) | {key: "b\(.)", value: ["app"]}] | from_entries')}}}")"
  grep -qF '9 lanes — at most 8' <<<"$o" || { bad "more than 8 keys refused (next-priority/FR-011) — $o"; x_fail=1; }
  o="$(np_rlm '{"orchestrate": {"lanes": {"build": ["np-b1", "np-b2"]}}}')"; jq -e '.["np-b2"] == "build"' <<<"$o" >/dev/null 2>&1 || { bad "the list form keeps working (next-priority/FR-011)"; x_fail=1; }
}
np_mapmut() { # $1 sed — lane-lib.sh is sourced directly here, so its mutant is NP_LL
  sed "$1" "$REPO/hooks/lane-lib.sh" > "$np_t/ll.sh"; cmp -s "$REPO/hooks/lane-lib.sh" "$np_t/ll.sh" && { bad "mutation did not apply: $1"; return; }
  local red; red="$(mut_close_here; x_fail=0; NP_LL="$np_t/ll.sh" np_map >/dev/null 2>&1; echo "$x_fail")"; [ "$red" = 1 ] || bad "mutation survived: np_map stayed green on hooks/lane-lib.sh mutated"
}
mut_helper np_mapmut
np_map
mut_run hooks/lane-lib.sh "any value accepted (next-priority/FR-011)" np_mapmut 's/or (.value | type != "array" or length == 0 or (all(nm) | not))//'
mut_run hooks/lane-lib.sh "the key count check dropped (next-priority/FR-011)" np_mapmut 's/if length > 8 then error/if false then error/'
mut_run hooks/lane-lib.sh "the key name check dropped (next-priority/FR-011)" np_mapmut 's/select((.key | nm | not) or /select(/'
np_lane() { # the external board: np-b1 ← app, np-b2 ← ops; web is in no list
  local o rc
  rm -rf "$np_kd"/*.json "$np_kd/next-up"
  np_put "$np_kd" HEF-1 '.repo = "app"'; np_put "$np_kd" HEF-2 '.repo = "ops"'; np_put "$np_kd" HEF-3 '.repo = "web"'
  np_put "$np_kd" HEF-4 '.repo = "app" | .lane_affinity = "np-b2"'
  o="$(np_run "$np_kb" next --stage build --lane np-b2 --all 2>&1)"
  [ "$o" = $'HEF-2\nHEF-3\nHEF-4' ] || { bad "np-b2 gets its repo, the unmapped repo and the item whose owner: names it — never another lane's repo (next-priority/FR-012, SC-003, SC-004) — got $(tr '\n' ' ' <<<"$o")"; x_fail=1; }
  o="$(np_run "$np_kb" next --stage build --lane np-b1 --all 2>&1)"
  [ "$o" = $'HEF-1\nHEF-3' ] || { bad "np-b1 never gets HEF-4 (owner: np-b2) though its repo is in np-b1's list (next-priority/FR-012, SC-003) — got $(tr '\n' ' ' <<<"$o")"; x_fail=1; }
  o="$(np_run "$np_kb" next --stage build --all 2>&1)"; [ "$(grep -c . <<<"$o")" = 4 ] || { bad "next without --lane filters nothing (next-priority/FR-014)"; x_fail=1; }
  rm -f "$np_kd/HEF-2.json" "$np_kd/HEF-3.json" "$np_kd/HEF-4.json"
  o="$(np_run "$np_kb" next --stage build --lane np-b2 2>&1)"; rc=$?
  { [ "$rc" = 3 ] && grep -qF 'nothing for lane np-b2 (repos: ops)' <<<"$o"; } || { bad "the only candidate is another lane's: exit 3 naming the lane and its repos (next-priority/FR-012, SC-004) — rc $rc $o"; x_fail=1; }
  np_put "$np_kd" HEF-5 '.repo = "app" | .owner = {session_name: "impl", role: "implement", started: (now | todate), pid: 4242}'
  o="$(np_run "$np_kb" next --stage build --lane np-b1 2>&1)"; rc=$?
  { [ "$rc" = 3 ] && grep -qF 'nothing for lane np-b1 (repos: app)' <<<"$o" && grep -qF 'every candidate' <<<"$o"; } || { bad "the busy-repo exit 3 names the lane too (next-priority/FR-012) — rc $rc $o"; x_fail=1; }
  # an in-repo board takes a repo map, and next --lane says the lists have no effect there (T014)
  cp "$np_w/.claude/project-status.json" "$np_t/cfg.bak"
  jq '.orchestrate.lanes.build = {"np-b1": ["app"], "np-b2": ["ops"]}' "$np_t/cfg.bak" > "$np_w/.claude/project-status.json"
  o="$(np_run "$np_w" next --stage build --lane np-b1 2>&1)"; rc=$?; mv "$np_t/cfg.bak" "$np_w/.claude/project-status.json"
  { { [ "$rc" = 0 ] || [ "$rc" = 3 ]; } && grep -qF 'repo lists have no effect on an in-repo board (lane np-b1 takes every item)' <<<"$o"; } \
    || { bad "an in-repo board takes --lane with a repo map and notes the lists have no effect (next-priority/FR-011) — rc $rc $o"; x_fail=1; }
}
np_lane
mut_run hooks/ledger-priority.sh "the affinity clause dropped (next-priority/FR-012, SC-003)" np_killed ledger-priority.sh 's/if (.lane_affinity \/\/ null) != null then .lane_affinity == \$lane/if false then true/' np_lane
mut_run hooks/ledger-priority.sh "the repo clause dropped (next-priority/FR-012, SC-004)" np_killed ledger-priority.sh 's/(\$lrep | index(\[\$r\])) != null or //' np_lane
mut_run hooks/ledger.sh "the lane left out of the external exit-3 messages (next-priority/FR-012)" np_killed ledger.sh 's/\[ -z "\${LANE:-}" \] || lane_why >&2/:/g' np_lane
mut_run hooks/ledger-priority.sh "the in-repo repo-list note dropped (next-priority/FR-011)" np_killed ledger-priority.sh 's/echo "ledger next: note: repo lists have no effect/: "ledger next: note: repo lists have no effect/' np_lane
[ "$x_fail" -eq 0 ] && ok "lanes.build {name: [repos]}: validated, named on error; next --lane: owner: wins, then the lane's repos, unmapped repos to all, exit 3 names the lane, the in-repo note (next-priority/FR-011, FR-012)"

# --- FR-016: the command text ----------------------------------------------------------------------------------------------
# next-priority/FR-016
head_ "next-priority: the orchestrator and /hefesto:hef.ship text (next-priority FR-016)"
x_fail=0
np_or="$REPO/commands/hef.orchestrate.md"; np_sh="$REPO/commands/hef.ship.md"
grep -qF 'hooks/ledger.sh register --board' "$np_or" || { bad "step 1 is one register --board call (next-priority/FR-016)"; x_fail=1; }
grep -qF 'For every id with no ledger entry, run (one call per id)' "$np_or" && { bad "step 1 no longer registers one call per id (next-priority/FR-016)"; x_fail=1; }
grep -qF 'only its steering' "$np_or" || { bad "an existing entry: only its steering fields follow the board (next-priority/FR-016)"; x_fail=1; }
grep -qF 'next --stage <stage> --lane <your name>' "$np_or" || { bad "the stage pass runs next --lane <your name> (next-priority/FR-016)"; x_fail=1; }
grep -A2 -F 'next --stage <stage> --lane <your name>' "$np_or" | grep -qF 'run it without `--lane`' \
  || { bad "under --stage all the orchestrator's pass runs next without --lane — it is no build lane (review F12) (next-priority/FR-013)"; x_fail=1; }
grep -qF 'next --stage build --lane <that lane>' "$np_or" || { bad "a builder lane is rung only when next --lane names an item (next-priority/FR-016)"; x_fail=1; }
grep -qF 'next --stage build --all' "$np_or" || { bad "the brief shows next --stage build --all (next-priority/FR-016)"; x_fail=1; }
grep -qF 'prioritize <id> [--first] --reviewed-by-human --by' "$np_or" || { bad "a person's priority form runs prioritize (next-priority/FR-016)"; x_fail=1; }
grep -qF 'prioritize <id> --first --reviewed-by-human --by' "$np_sh" || { bad "hef.ship.md pins an item already on the board with --first (next-priority/FR-016)"; x_fail=1; }
[ "$x_fail" -eq 0 ] && ok "hef.orchestrate.md: register --board, steering only, --lane in the stage pass and the ring rule, --all in the brief, prioritize on the person's form; hef.ship.md: prioritize --first (next-priority/FR-016)"

# item-heading-owner (HEF-90): the single-item lookup, on this part's boards, runners and mutant helper
# shellcheck source=tests/smoke-item-lookup.sh
. "$REPO/tests/smoke-item-lookup.sh"

rm -rf -- "${np_t:?}" "${np_wd:?}" "${np_kd:?}"
