# shellcheck shell=bash
# shellcheck disable=SC2016  # jq programs are single-quoted on purpose
#
# merge-auto-per-repo (HEF-65) smoke checks — part 13c. On an external board the merge-auto preview and grant pin the
# ELIGIBLE repos only; every other repo is listed under `person` with its reason, and its entries fall back to
# human:merge. `merge-by --entry <id>` narrows auto to the entry's repo, and the verify/deploy launcher asks it so.
#
# SOURCED by tests/smoke-automerge.sh right before its cleanup, never run on its own: it reuses that file's `am`,
# `am_g`, `am_grant`, `am_cfg`, `am_t`, `am_ld` and the fake claude (`am_cb`), and builds its OWN external board under
# $am_t/xb — a board repo feeding code repos ops (integration dev) and ps (trunk on main), each with a bare origin
# rewritten from github.com/acme/<repo> — and its own named fake gh, FakeGhPrRepos (one PR file per repo; `pr merge`
# merges and pushes in that repo's own clone of its own origin). Every merge assertion is on the fake's log.

if ! declare -F am am_g am_grant am_cfg >/dev/null || [ -z "${am_t:-}" ] || [ -z "${am_ld:-}" ] || [ -z "${am_cb:-}" ]; then
  if declare -F bad >/dev/null; then bad "tests/smoke-automerge-repos.sh: source it from tests/smoke-automerge.sh (needs its merge-auto fixture)"
  else echo "tests/smoke-automerge-repos.sh: source it from tests/smoke-automerge.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

# --- the fixture: an external board and its code repos ----------------------------------------------------------------
amx_x="$am_t/xb"; amx_b="$amx_x/board"; amx_md="$amx_x/mut"; mkdir -p "$amx_x/bin" "$amx_b/.claude"
git init -q -b main "$amx_b" && am_g "$amx_b" commit -q --allow-empty -m init
AMX_BR='{"integration": "dev", "environments": ["dev", "stg", "main"]}'
AMX_OP='{"ops": "../ops", "ps": "../ps"}'
amx_br() { # amx_br <repo> [branches JSON] — the repo's own branches block; none = trunk on main
  if [ -n "${2:-}" ]; then jq -n --argjson b "$2" '{branches: $b}' > "$amx_x/$1/.claude/project-status.json"; else rm -f "$amx_x/$1/.claude/project-status.json"; fi
}
amx_repo() { # amx_repo <name> <base> <feature branches…> — a code repo beside the board; origin acme/<name> rewritten to its bare repo
  local d="$amx_x/$1" b base="$2"; shift 2
  git init -q --bare -b main "$d.git" && git init -q -b main "$d" && am_g "$d" commit -q --allow-empty -m init \
    && git -C "$d" remote add origin "https://github.com/acme/${d##*/}.git" \
    && git -C "$d" config "url.$d.git.insteadOf" "https://github.com/acme/${d##*/}.git" && mkdir -p "$d/.claude" \
    && git -C "$d" push -q origin main 2>/dev/null
  [ "$base" = main ] || for b in dev stg; do git -C "$d" branch "$b" main && git -C "$d" push -q origin "$b" 2>/dev/null; done
  for b in "$@"; do git -C "$d" checkout -q -b "$b" "$base" && am_g "$d" commit -q --allow-empty -m "$b" && git -C "$d" push -q origin "$b" 2>/dev/null; done
  git -C "$d" checkout -q "$base"; git clone -q "$d.git" "$amx_x/up-${d##*/}" 2>/dev/null   # the clone FakeGhPrRepos merges in
}
amx_repo ops dev o1 o2 o3 o4 o5 o6; amx_br ops "$AMX_BR"
amx_repo ps main p1 p2 p3 p4 p5
amx_repo api dev a1; amx_br api "$AMX_BR"
amx_repo ps2 main
# FakeGhPrRepos: the FakeGhPr shape (tests/smoke-automerge.sh) with one PR file per repo, $amx_x/pr-<repo>.json, keyed
# by -R owner/repo or the PR URL; `pr merge` refuses a moved head, else merges and pushes in $amx_x/up-<repo> only
printf '#!/bin/bash\nX=%q\n' "$amx_x" > "$amx_x/bin/gh"
cat >> "$amx_x/bin/gh" <<'EOF'
echo "$*" >> "$X/gh.log"
r=""; p=""
for a in "$@"; do
  case "$a" in https://github.com/*/pull/*) r="${a#https://github.com/}"; r="${r%%/pull/*}" ;; esac
  [ "$p" != -R ] || r="$a"; p="$a"
done
r="${r#acme/}"; f="$X/pr-$r.json"
case "$1 $2" in
  "auth status") exit 0 ;;
  "pr checks") echo '[]' ;;
  "pr view") [ -f "$f" ] || { echo "FakeGhPrRepos: no PR for '$r'" >&2; exit 1; }
             q=""; while [ $# -gt 0 ]; do case "$1" in -q|--jq) q="$2"; shift ;; esac; shift; done
             if [ -n "$q" ]; then jq -r "$q" "$f"; else cat "$f"; fi ;;
  "pr merge") [ -f "$f" ] || exit 1; n="$3"; want=""
              while [ $# -gt 0 ]; do [ "$1" != --match-head-commit ] || want="$2"; shift; done
              [ "$want" = "$(jq -r .headRefOid "$f")" ] || { echo "Head branch was modified" >&2; exit 1; }
              u="$X/up-$r"; b="$(jq -r .baseRefName "$f")"; h="$(jq -r .headRefName "$f")"
              git -C "$u" fetch -q origin && git -C "$u" checkout -q -B "$b" "origin/$b" \
                && git -C "$u" -c user.email=t@t -c user.name=t merge -q --no-ff -m "Merge pull request #$n" "origin/$h" \
                && git -C "$u" push -q origin "$b" 2>/dev/null || exit 1
              jq --arg m "$(git -C "$u" rev-parse HEAD)" '.state = "MERGED" | .mergeCommit = {oid: $m}' "$f" > "$f.tmp" && mv "$f.tmp" "$f" ;;
  *) echo "FakeGhPrRepos: unexpected gh $*" >&2; exit 1 ;;
esac
EOF
chmod +x "$amx_x/bin/gh"
amx_cfg() { # amx_cfg <repos JSON> [merge_by] [checks JSON] → the board config (the shape of tests/smoke-autonomy-review.sh)
  local c="${3:-}"; [ -n "$c" ] || c='["true"]'
  jq -n --argjson r "$1" --arg m "${2:-auto}" --argjson c "$c" '{source: "tasks-repo", root: "tasks", name: "b", repos: $r, orchestrate: {merge_by: $m, merge: {checks: $c}}}' > "$amx_b/.claude/project-status.json"
}
amx_cfg "$AMX_OP"
amx() { (cd "$amx_b" && HEFESTO_GH_BIN="$amx_x/bin/gh" bash "${AM_LG:-$REPO/hooks/ledger.sh}" "$@"); }
amxl() { (cd "$amx_b" && PATH="$am_cb:$PATH" CLAUDE_CONFIG_DIR="$am_t/ccfg" HEFESTO_GH_BIN="$amx_x/bin/gh" bash "${AM_SL:-$REPO/hooks/session-launch.sh}" "$@"); }
amx_ld="$(sld "$amx_b")"; mkdir -p "$amx_ld"
amx_gf="$HOME/.cache/hefesto/approvals/${amx_ld##*/}/merge-auto.json"
amx_grant() { # the person's Turn on, on the board: the preview's sha, then grant
  local o s; o="$(amx merge-auto preview 2>&1)" || { echo "$o"; return 1; }
  s="$(sed -n 's/^sha256: //p' <<<"$o")"; amx merge-auto grant --sha "${s:0:12}" --reviewed-by-human --by Ana </dev/null 2>&1
}
amx_revoke() { amx merge-auto revoke --reviewed-by-human --by Ana >/dev/null 2>&1; }
amx_entry() { # amx_entry <id> <PR n> <branch> <repo> [jq filter] — at pr on <repo>, the four gates PASS, verified at the branch head
  local h u; h="$(git -C "$amx_x/$4" rev-parse "$3")"; u="https://github.com/acme/$4/pull/$2"
  jq -n --arg id "$1" --arg b "$3" --argjson n "$2" --arg h "$h" --arg r "$4" --arg u "$u" '{id: $id, repo: $r, item_kind: "feature", phase: "pr", owner: null, branch: $b, worktree: null,
    pr: {url: $u, number: $n, verified_head: $h, verified_in: "worker"}, prs: [{url: $u, number: $n, verified_head: $h, verified_in: "worker"}],
    verdicts: ([("verify", "review", "quality", "scan") | {gate: ., verdict: "PASS", by: "verify-\($id)", at: "2026-12-09T00:00:00Z", evidence: null}]),
    blocked_on: null, events: [], runs: [], attempts: 0}' | jq "${5:-.}" > "$amx_ld/$1.json"
}
amx_pr() { # amx_pr <repo> <n> <branch> [base] → the repo's fake PR (OPEN) at the branch head
  jq -n --argjson n "$2" --arg b "$3" --arg h "$(git -C "$amx_x/$1" rev-parse "$3")" --arg base "${4:-dev}" --arg r "$1" \
    '{number: $n, url: "https://github.com/acme/\($r)/pull/\($n)", state: "OPEN", isDraft: false, mergeable: "MERGEABLE", mergeStateStatus: "CLEAN",
      reviewDecision: "", headRefName: $b, baseRefName: $base, headRefOid: $h, mergeCommit: null}' > "$amx_x/pr-$1.json"
}
amx_merged() { grep -q '^pr merge' "$amx_x/gh.log" 2>/dev/null; }
amx_case() { # amx_case <label> <id> <exit> <block kind|none> <text the output names> — and no `gh pr merge` unless exit 0
  local l="$1" id="$2" o rc; : > "$amx_x/gh.log"
  o="$(amx automerge "$id" 2>&1 </dev/null)"; rc=$?
  [ "$rc" = "$3" ] || { bad "$l: automerge $id must exit $3 — got $rc: $(head -c 300 <<<"$o")"; x_fail=1; }
  [ "$(jq -r '.blocked_on.kind // "none"' "$amx_ld/$id.json")" = "$4" ] || { bad "$l: $id must be blocked on $4 — got $(jq -c .blocked_on "$amx_ld/$id.json")"; x_fail=1; }
  grep -qF -- "$5" <<<"$o" || { bad "$l: automerge's output must name '$5' — got: $(head -c 300 <<<"$o")"; x_fail=1; }
  [ "$3" = 0 ] || ! amx_merged || { bad "$l: gh pr merge must never be invoked ($(grep '^pr merge' "$amx_x/gh.log"))"; x_fail=1; }
}
amx_refused() { # amx_refused <label> <text the refusal names> <id> <ledger args…> — exit 1, the entry byte-identical, nothing written
  local l="$1" need="$2" id="$3" o; shift 3
  cp "$amx_ld/$id.json" "$amx_x/before.json"
  o="$(amx "$@" 2>&1 </dev/null)" && { bad "$l must be refused"; x_fail=1; }
  grep -qF -- "$need" <<<"$o" || { bad "$l: the refusal must name '$need' — got: $(head -c 300 <<<"$o")"; x_fail=1; }
  ! grep -qF -e INJ -e evil -e SPOOF <<<"$o" || { bad "$l: the entry's repo value and its .id must never be echoed — got: $(head -c 300 <<<"$o")"; x_fail=1; }
  cmp -s "$amx_x/before.json" "$amx_ld/$id.json" || { bad "$l: a refused call must leave the entry byte-identical (events, blocked_on)"; x_fail=1; }
}

# --- FR-001, FR-003: the preview pins the eligible repos, lists the others; the grant says so --------------------------
head_ "merge-auto-per-repo: preview pins the eligible repos and lists the person's; the grant names both (HEF-65 FR-001 FR-003 SC-001)"
x_fail=0
# merge-auto-per-repo/FR-001 (T1)
amx_o="$(amx merge-auto preview 2>/dev/null)"; amx_rc=$?
{ [ "$amx_rc" = 0 ] && jq -e '(.repos | keys) == ["ops"] and .repos.ops.integration == "dev" and .repos.ops.origin == "acme/ops"
    and .person.ps == {integration: "main", reason: "the integration branch is main"}' <<<"$(sed '/^sha256: /d' <<<"$amx_o")" >/dev/null 2>&1 \
  && grep -qE '^sha256: [0-9a-f]{64}$' <<<"$amx_o"; } \
  || { bad "preview on ops+ps must exit 0, pin ops only and list ps as the person's with its reason, plus the sha256 (FR-001) — rc $amx_rc: $(head -c 400 <<<"$amx_o")"; x_fail=1; }
# merge-auto-per-repo/FR-003 (T2)
amx_o="$(amx_grant)" || { bad "the grant on ops+ps must pass (FR-003) — got: $(head -c 300 <<<"$amx_o")"; x_fail=1; }
{ grep -qF "into dev (ops)" <<<"$amx_o" && grep -qF "merged by the person: ps (the integration branch is main)" <<<"$amx_o"; } \
  || { bad "the grant message must name dev, ops and ps as merged by the person (FR-003) — got: $(head -c 300 <<<"$amx_o")"; x_fail=1; }
jq -e '.person.ps.integration == "main" and (.repos | keys) == ["ops"] and (.sha256 | length) == 64' <<<"$(amx merge-auto show 2>/dev/null)" >/dev/null 2>&1 \
  || { bad "merge-auto show must hold the full preview — person.ps included (FR-003)"; x_fail=1; }
[ "$(amx merge-by 2>/dev/null)" = auto ] || { bad "merge-by must resolve auto right after the per-repo grant (FR-003, FR-007) — got '$(amx merge-by 2>&1)'"; x_fail=1; }
[ "$x_fail" -eq 0 ] && ok "preview on ops (dev) + ps (main): exit 0, repos = {ops}, person.ps = the integration branch is main, sha256; grant stored with person, message names dev (ops) and ps, merge-by auto (merge-auto-per-repo/FR-001 merge-auto-per-repo/FR-003)"

# --- FR-004, SC-002: only the granted repo's PR merges ---------------------------------------------------------------
head_ "merge-auto-per-repo: automerge merges the ops PR into ops's own origin; the ps PR skips to human:merge (HEF-65 FR-004 FR-009 SC-002)"
x_fail=0
# merge-auto-per-repo/FR-004 merge-auto-per-repo/FR-009 (T3, T4)
amx_ps0="$(git -C "$amx_x/ps.git" for-each-ref)"
amx_entry XB-1 1 o1 ops; amx_pr ops 1 o1
amx_case "the ops entry (SC-002)" XB-1 0 none "merged XB-1"
{ [ "$(grep -c '^pr merge' "$amx_x/gh.log")" = 1 ] && grep -q '^pr merge 1 -R acme/ops ' "$amx_x/gh.log" && ! grep -qF acme/ps "$amx_x/gh.log"; } \
  || { bad "the log must hold exactly one pr merge, for acme/ops (SC-002) — got: $(tr '\n' '|' < "$amx_x/gh.log")"; x_fail=1; }
[ "$(git -C "$amx_x/ops.git" rev-parse dev)" = "$(jq -r .mergeCommit.oid "$amx_x/pr-ops.json")" ] && jq -e '.phase == "merged"' "$amx_ld/XB-1.json" >/dev/null 2>&1 \
  || { bad "ops's own origin dev must hold the merge commit and XB-1 be merged (SC-002)"; x_fail=1; }
amx_entry XB-2 2 p1 ps; amx_pr ps 2 p1 main
amx_case "the ps entry (FR-004)" XB-2 2 human:merge "repo ps is merged by the person — the integration branch is main"
jq -e '[.events[] | select(.kind == "auto-merge-skipped")][-1].note | contains("repo ps is merged by the person — the integration branch is main")' "$amx_ld/XB-2.json" >/dev/null 2>&1 \
  || { bad "the ps skip must record the reason in its auto-merge-skipped note (FR-004)"; x_fail=1; }
[ "$(git -C "$amx_x/ps.git" for-each-ref)" = "$amx_ps0" ] || { bad "ps's origin must be untouched (SC-002)"; x_fail=1; }
[ "$x_fail" -eq 0 ] && ok "automerge: the ops entry merges (one pr merge -R acme/ops, ops origin dev holds it); the ps entry exits 2, human:merge, 'repo ps is merged by the person — the integration branch is main', no pr merge, ps origin untouched (merge-auto-per-repo/FR-004 merge-auto-per-repo/FR-009)"

# --- FR-005 (D4b): merge-by --entry narrows auto; an unfed repo is refused first, under every merge_by -------------------
head_ "merge-auto-per-repo: merge-by --entry narrows auto to the entry's repo; an unfed repo is refused before anything (HEF-65 FR-005)"
x_fail=0
# merge-auto-per-repo/FR-005 (T5)
amx_entry XB-3 3 o2 ops; amx_entry XB-4 4 p2 ps
[ "$(amx merge-by --entry XB-3 2>/dev/null)" = auto ] || { bad "merge-by --entry <ops> must be auto (FR-005) — got '$(amx merge-by --entry XB-3 2>&1)'"; x_fail=1; }
[ "$(amx merge-by --entry XB-4 2>/dev/null)" = person ] || { bad "merge-by --entry <ps> must be person (FR-005) — got '$(amx merge-by --entry XB-4 2>&1)'"; x_fail=1; }
jq -e '.configured == "auto" and .effective == "person" and (.reason | contains("repo ps is merged by the person"))' <<<"$(amx merge-by --explain --entry XB-4 2>/dev/null)" >/dev/null 2>&1 \
  || { bad "merge-by --explain --entry <ps> must name ps in its reason (FR-005) — got $(amx merge-by --explain --entry XB-4 2>&1 | head -c 200)"; x_fail=1; }
# .id differs from the file name: the refusal names the validated id ARGUMENT, never the entry's own .id field
amx_entry XB-5 5 o2 ops '.repo = "evil" | .id = "SPOOF-5"'; amx_entry XB-6 6 o2 ops '.repo = "INJ\nops" | .id = "SPOOF-6"'
# the in-repo board: an entry recording any repo at all is refused the same way
am_entry HEF-60 60 feat1 '.repo = "evil" | .id = "SPOOF-60"'; cp "$am_ld/HEF-60.json" "$amx_x/before.json"
for amx_a in "merge-by --entry HEF-60" "automerge HEF-60"; do
  # shellcheck disable=SC2086  # the arguments split on purpose
  amx_o="$(am $amx_a 2>&1 </dev/null)" && { bad "in-repo $amx_a on repo evil must be refused (D4b)"; x_fail=1; }
  { grep -qF "entry HEF-60 records a repo the board does not feed" <<<"$amx_o" && ! grep -qF -e evil -e SPOOF <<<"$amx_o"; } \
    || { bad "in-repo $amx_a: the refusal must name HEF-60 and never the value or .id (D4b) — got: $(head -c 300 <<<"$amx_o")"; x_fail=1; }
done
cmp -s "$amx_x/before.json" "$am_ld/HEF-60.json" || { bad "an in-repo refused call must leave the entry byte-identical (D4b)"; x_fail=1; }
amx_refused "merge-by --entry on an unfed repo" "entry XB-5 records a repo the board does not feed (ops, ps)" XB-5 merge-by --entry XB-5
for amx_a in "merge-by --entry XB-6" "automerge XB-6" "automerge XB-6 --if-merged"; do
  # shellcheck disable=SC2086  # the arguments split on purpose
  amx_refused "$amx_a on a two-line repo" "entry XB-6 records a repo the board does not feed" XB-6 $amx_a
done
amx merge-by --entry NOPE-1 >/dev/null 2>&1 && { bad "merge-by --entry on no such entry must exit 1 (FR-005)"; x_fail=1; }
for amx_m in person nogrant; do
  if [ "$amx_m" = person ]; then amx_cfg "$AMX_OP" person; else amx_cfg "$AMX_OP"; amx_revoke; fi
  amx_refused "merge-by --entry on an unfed repo ($amx_m)" "does not feed" XB-5 merge-by --entry XB-5
  amx_refused "automerge on an unfed repo ($amx_m)" "does not feed" XB-5 automerge XB-5
done
amx_grant >/dev/null || { bad "the grant restored after T5 must pass"; x_fail=1; }
[ "$x_fail" -eq 0 ] && ok "merge-by --entry: ops → auto, ps → person (--explain names ps); a repo the board does not feed, or a two-line one, is refused naming the id and ops, ps — never the value — for merge-by, automerge and --if-merged, the entry byte-identical, under auto, person and no grant; an unknown id exits 1 (merge-auto-per-repo/FR-005)"

# --- FR-006: the launcher resolves merge-by for its entry ---------------------------------------------------------------
head_ "merge-auto-per-repo: session-launch verify on an external board blocks human:merge for a person repo only (HEF-65 FR-006)"
x_fail=0
# merge-auto-per-repo/FR-006 (T6)
printf '{"session_id":"x1","total_cost_usd":0,"structured_output":{"summary":"ok","verdicts":[%s]}}\n' \
  '{"gate":"verify","verdict":"PASS"},{"gate":"review","verdict":"PASS"},{"gate":"quality","verdict":"PASS"},{"gate":"scan","verdict":"PASS"}' > "$am_t/result.json"
amx_vmk() { # amx_vmk <id> <n> <branch> <repo> — at verify in its own worktree of <repo>, no verdicts
  git -C "$amx_x/$4" worktree add -q "$amx_x/$4/.claude/worktrees/$1" "$3" 2>/dev/null
  amx_entry "$1" "$2" "$3" "$4" '.phase = "verify" | .verdicts = [] | .route = "fix" | del(.pr.verified_head) | del(.prs[0].verified_head)'
  jq --arg wt "$amx_x/$4/.claude/worktrees/$1" '.worktree = $wt' "$amx_ld/$1.json" > "$amx_x/e.json" && mv "$amx_x/e.json" "$amx_ld/$1.json"
}
amx_vmk XB-7 7 p3 ps; amx_vmk XB-8 8 o3 ops
amx_o="$(amxl verify XB-7 2>&1)" || { bad "session-launch verify on the ps entry must pass — got: $(tail -c 300 <<<"$amx_o")"; x_fail=1; }
jq -e '.phase == "pr" and .blocked_on.kind == "human:merge"' "$amx_ld/XB-7.json" >/dev/null 2>&1 \
  || { bad "verify on a person repo's entry must block human:merge under a live grant (FR-006) — got $(jq -c '{phase, blocked_on}' "$amx_ld/XB-7.json")"; x_fail=1; }
amx_o="$(amxl verify XB-8 2>&1)" || { bad "session-launch verify on the ops entry must pass — got: $(tail -c 300 <<<"$amx_o")"; x_fail=1; }
jq -e '.phase == "pr" and .blocked_on == null' "$amx_ld/XB-8.json" >/dev/null 2>&1 \
  || { bad "verify on a granted repo's entry must leave it at pr unblocked (FR-006) — got $(jq -c '{phase, blocked_on}' "$amx_ld/XB-8.json")"; x_fail=1; }
# deploy: an entry left at pr UNBLOCKED (verified while its repo was pinned) whose repo is now the person's, and whose PR
# a person merged by hand, is recorded merged — no babysitter launched over a merged PR (code review F3)
amx_dmk() { # amx_dmk <id> <n> <branch> — at pr on ps, unblocked, its PR merged by hand into ps's origin main
  amx_vmk "$1" "$2" "$3" ps; jq '.phase = "pr"' "$amx_ld/$1.json" > "$amx_x/e.json" && mv "$amx_x/e.json" "$amx_ld/$1.json"
  git -C "$amx_x/up-ps" fetch -q origin && git -C "$amx_x/up-ps" checkout -q -B main origin/main \
    && am_g "$amx_x/up-ps" merge -q --no-ff -m "Merge pull request #$2" "origin/$3" && git -C "$amx_x/up-ps" push -q origin main 2>/dev/null
  amx_pr ps "$2" "$3" main; jq --arg m "$(git -C "$amx_x/up-ps" rev-parse HEAD)" '.state = "MERGED" | .mergeCommit = {oid: $m}' "$amx_x/pr-ps.json" > "$amx_x/p.json" && mv "$amx_x/p.json" "$amx_x/pr-ps.json"
  : > "$am_t/claude.log"
}
amx_dmk XB-12 12 p4
amx_o="$(amxl deploy XB-12 2>&1)" || { bad "session-launch deploy on a hand-merged person-repo entry must pass — got: $(tail -c 300 <<<"$amx_o")"; x_fail=1; }
{ jq -e '.phase == "merged"' "$amx_ld/XB-12.json" >/dev/null 2>&1 && [ ! -s "$am_t/claude.log" ]; } \
  || { bad "deploy must record a person's hand merge of an unblocked person-repo entry, launching no babysitter (FR-006) — entry $(jq -c '{phase, blocked_on}' "$amx_ld/XB-12.json"), claude calls: $(wc -l < "$am_t/claude.log")"; x_fail=1; }
[ "$x_fail" -eq 0 ] && ok "session-launch verify from the board: the ps entry → pr, blocked human:merge; the ops entry → pr, unblocked; deploy records a hand merge of an unblocked ps entry with no babysitter (merge-auto-per-repo/FR-006)"

# --- FR-001, FR-002, FR-009: a protected glob, and the misconfigurations that still refuse the whole preview -------------
head_ "merge-auto-per-repo: a protected glob moves a repo to the person list; a misconfiguration refuses the preview (HEF-65 FR-001 FR-002 FR-009)"
x_fail=0
# merge-auto-per-repo/FR-001 merge-auto-per-repo/FR-009 (T7)
amx_cfg '{"ops": "../ops", "ps": "../ps", "api": "../api"}'; amx_br ops '{"integration": "dev", "environments": ["dev", "stg", "main"], "protected": ["dev"]}'
amx_o="$(amx merge-auto preview 2>/dev/null | sed '/^sha256: /d')"
jq -e '(.repos | keys) == ["api"] and (.person.ops.reason | contains("matches branches.protected")) and .person.ps.integration == "main"' <<<"$amx_o" >/dev/null 2>&1 \
  || { bad "a protected glob over ops's integration branch must list ops under person, api pinned (FR-009) — got: $(head -c 300 <<<"$amx_o")"; x_fail=1; }
amx_cfg "$AMX_OP"; amx_o="$(amx merge-auto preview 2>&1)" && { bad "ops protected + ps main-only must refuse the preview (FR-008)"; x_fail=1; }
{ grep -qF "no repo is eligible for auto-merge — " <<<"$amx_o" && grep -qF "ops: the integration branch dev matches" <<<"$amx_o" && grep -qF "ps: the integration branch is main" <<<"$amx_o"; } \
  || { bad "the no-eligible refusal must name ops and ps with their reasons (FR-008) — got: $(head -c 300 <<<"$amx_o")"; x_fail=1; }
amx_br ops "$AMX_BR"
# merge-auto-per-repo/FR-002 (T8)
amx_mis() { # amx_mis <label> <text the refusal names> — the preview refuses, nothing on stdout
  local o rc; o="$(amx merge-auto preview 2>/dev/null)"; rc=$?
  { [ "$rc" = 1 ] && [ -z "$o" ]; } || { bad "$1 must refuse the whole preview, no JSON (FR-002) — rc $rc: $(head -c 200 <<<"$o")"; x_fail=1; }
  grep -qF -- "$2" <<<"$(amx merge-auto preview 2>&1)" || { bad "$1: the refusal must name '$2' — got: $(amx merge-auto preview 2>&1 | head -c 300)"; x_fail=1; }
}
for amx_r in ps ops; do
  git -C "$amx_x/$amx_r" remote remove origin; amx_mis "no origin on $amx_r" "repo $amx_r ("
  git -C "$amx_x/$amx_r" remote add origin "https://github.com/acme/$amx_r.git"
done
printf '{not json\n' > "$amx_x/ps/.claude/project-status.json"; amx_mis "ps's config not valid JSON" "not valid JSON"
amx_br ps '{"integration": "dev", "environments": ["stg"]}'; amx_mis "a branches block branches_model rejects" "branches.environments"
amx_br ps; amx_cfg "$AMX_OP" auto '["bash x"]'; amx_mis "the check bash x" "shell or interpreter"
amx_cfg "$AMX_OP"
[ "$x_fail" -eq 0 ] && ok "a protected glob over ops's dev lists ops under person (api pinned); none eligible refuses naming ops and ps; no origin on ps or ops, a config that is not JSON, a rejected branches block and the check 'bash x' each refuse the whole preview (merge-auto-per-repo/FR-001 merge-auto-per-repo/FR-002 merge-auto-per-repo/FR-009)"

# --- FR-007, SC-003: a change to the eligible set re-asks; a change confined to the person list does not ------------------
head_ "merge-auto-per-repo: merge-by turns person when the eligible set changes, not when the person list does (HEF-65 FR-007 SC-003)"
x_fail=0
# merge-auto-per-repo/FR-007 (T9, T10)
amx_mb() { # amx_mb <label> <want> [text on stderr]
  local o; o="$(amx merge-by 2>&1 >/dev/null)"
  [ "$(amx merge-by 2>/dev/null)" = "$2" ] && { [ -z "${3:-}" ] || grep -qF -- "$3" <<<"$o"; } \
    || { bad "$1: merge-by must be $2${3:+ naming '$3'} (FR-007) — got '$(amx merge-by 2>/dev/null)': $o"; x_fail=1; }
}
amx_cfg "$AMX_OP"; amx_grant >/dev/null; amx_br ps '{"integration": "dev", "environments": ["dev", "stg", "main"]}'
amx_mb "(a) ps turned eligible" person "no longer matches"
amx_entry XB-9 9 o4 ops; amx_pr ops 9 o4
amx_case "(a) the ops entry while the grant does not match" XB-9 2 human:merge "no longer matches"
amx_br ps
amx_cfg '{"ops": "../ops", "ps": "../ps", "api": "../api"}'; amx_grant >/dev/null; amx_cfg '{"ps": "../ps", "api": "../api"}'
amx_mb "(b) an eligible repo left the board" person "no longer matches"
amx_cfg "$AMX_OP"; amx_grant >/dev/null; amx_cfg '{"ps": "../ps"}'
amx_mb "(b′) the only eligible repo left the board" person "preview refuses now"
amx_cfg "$AMX_OP"; amx_grant >/dev/null; amx_cfg '{"ops": "../ops", "ps": "../ps", "ps2": "../ps2"}'
amx_mb "(c) a main-only repo added" auto
amx_cfg "$AMX_OP"; amx_grant >/dev/null; amx_br ops '{"integration": "main"}'
amx_mb "(d) ops turned main-only" person
amx_entry XB-9 9 o4 ops; amx_case "(d) the ops entry after ops turned main-only" XB-9 2 human:merge "merge_by is auto"
amx_br ops "$AMX_BR"; amx_grant >/dev/null
am_cfg auto; am_grant >/dev/null; am_gf="$HOME/.cache/hefesto/approvals/${am_ld##*/}/merge-auto.json"
jq -e '.person == {}' "$am_gf" >/dev/null 2>&1 || { bad "an in-repo grant must carry person {} (D2)"; x_fail=1; }
am_cfg auto; amx_o="$(am_grant)"
{ grep -qF "into dev" <<<"$amx_o" && ! grep -qF -e "(.)" -e "merged by the person" <<<"$amx_o"; } \
  || { bad "an in-repo grant message names dev with no repo list and no person clause (FR-003) — got: $(head -c 300 <<<"$amx_o")"; x_fail=1; }
jq 'del(.person)' "$am_gf" > "$amx_x/g.json" && mv "$amx_x/g.json" "$am_gf"
[ "$(am merge-by 2>/dev/null)" = auto ] || { bad "a grant given before HEF-65 (no person key) must still resolve auto in-repo (D3, FR-007) — got '$(am merge-by 2>&1)'"; x_fail=1; }
[ "$x_fail" -eq 0 ] && ok "merge-by → person when ps turns eligible or an eligible repo leaves (no longer matches; preview refuses now when none is left) or ops turns main-only — automerge then skips with no pr merge; a new main-only repo keeps auto; a pre-HEF-65 grant with no person key stays auto (merge-auto-per-repo/FR-007)"

# --- FR-008, SC-004: no eligible repo refuses, writing nothing ------------------------------------------------------------
head_ "merge-auto-per-repo: a board with no eligible repo refuses preview and grant, no grant written (HEF-65 FR-008 SC-004)"
x_fail=0
# merge-auto-per-repo/FR-008 (T11)
amx_revoke; amx_cfg '{"ps": "../ps"}'
amx_o="$(amx merge-auto preview 2>/dev/null)" && { bad "preview on a ps-only board must exit 1 (FR-008)"; x_fail=1; }
[ -z "$amx_o" ] || { bad "a refused preview must print nothing on stdout (FR-008) — got: $(head -c 200 <<<"$amx_o")"; x_fail=1; }
grep -qF "no repo is eligible for auto-merge — ps: the integration branch is main" <<<"$(amx merge-auto preview 2>&1)" || { bad "the refusal must name ps and its reason (FR-008)"; x_fail=1; }
amx_o="$(amx merge-auto grant --sha 0123456789ab --reviewed-by-human --by Ana 2>&1 </dev/null)" && { bad "grant on a ps-only board must exit 1 (FR-008)"; x_fail=1; }
grep -qF "no repo is eligible" <<<"$amx_o" && [ ! -e "$amx_gf" ] || { bad "a refused grant must name no repo eligible and write no grant file (SC-004) — got: $(head -c 200 <<<"$amx_o")"; x_fail=1; }
amx_cfg "$AMX_OP"
[ "$x_fail" -eq 0 ] && ok "a ps-only board: preview and grant exit 1 naming 'no repo is eligible — ps: the integration branch is main', nothing on stdout, no grant file (merge-auto-per-repo/FR-008)"

# --- FR-010: the orchestrator form, the docs, the hook header and the CHANGELOG describe the per-repo grant -----------------
head_ "merge-auto-per-repo: the grant form, docs, hook header and CHANGELOG describe the per-repo grant and merge-by --entry (HEF-65 FR-010)"
x_fail=0
# merge-auto-per-repo/FR-010
amx_doc() { grep -qF -- "$2" "$REPO/$1" || { bad "$1 must say: $2 (merge-auto-per-repo/FR-010)"; x_fail=1; }; }
amx_doc commands/hef.orchestrate.md 'ledger.sh merge-by --entry <id>'; amx_doc commands/hef.orchestrate.md 'merged by the person'
amx_doc commands/hef.orchestrate.md 'refuses only when no repo'
amx_doc docs/install.md 'ledger.sh merge-by --entry <id>'; amx_doc docs/install.md 'listed under `person`'
amx_doc docs/hooks.md 'merge-by [--entry <id>]'; amx_doc docs/quickstart.md 'lists the others as merged by you'
amx_doc docs/quickstart.pt-BR.md 'lista os outros como merge seu'; amx_doc hooks/ledger-automerge.sh '# Per repo (HEF-65)'
# the whole file, not [Unreleased] alone: the entry moves under its release when one is cut, and must not fail it
amx_doc CHANGELOG.md 'Auto-merge is granted per repo (HEF-65)'; amx_doc CHANGELOG.md 'ledger.sh merge-by --entry <id>'
[ "$x_fail" -eq 0 ] && ok "the orchestrator's grant form (merge-by --entry per entry, the person list, refusal only with no eligible repo), install, hooks, quickstart (en, pt-BR), the hook header and CHANGELOG [Unreleased] describe the per-repo grant (merge-auto-per-repo/FR-010)"

# --- FR-011, SC-005: each rule, mutated on a copy beside the real helpers, turns its case red ----------------------------
head_ "merge-auto-per-repo mutations: the person row, the skip reason, the --entry narrowing and its validation, the launcher, the validity projection, the no-eligible guard, the check vetting (HEF-65 FR-011 SC-005)"
mut_fixture_of smoke-automerge-repos.sh
x_fail=0
# merge-auto-per-repo/FR-011 merge-auto-per-repo/FR-001 merge-auto-per-repo/FR-004 merge-auto-per-repo/FR-005 merge-auto-per-repo/FR-006 merge-auto-per-repo/FR-007 merge-auto-per-repo/FR-008
# suite-tiers: each of the 15 mutants is its own registered block (D12: no aggregate count); amx_mut and amx_kill run
# only inside blocks, so a did-not-apply or a survivor is that block's verdict, never x_fail
amx_mut() { # amx_mut <file in hooks/> <sed program> → a hooks copy in $amx_md: <file> mutated, every other helper the real one (as au_mut)
  local f; rm -rf -- "${amx_md:?}"; mkdir -p "$amx_md"
  for f in "$REPO"/hooks/*; do ln -s "$f" "$amx_md/${f##*/}"; done
  rm -f "$amx_md/$1"; sed "$2" "$REPO/hooks/$1" > "$amx_md/$1"
  cmp -s "$REPO/hooks/$1" "$amx_md/$1" && bad "merge-auto-per-repo mutation did not apply ($1): $2"
}
amx_kill() { # amx_kill <label> <predicate…> — the predicate holds only under the mutant: caught
  local l="$1"; shift
  "$@" || bad "mutation survived ($l)"
}
mut_helper amx_kill
amxm() { AM_LG="$amx_md/ledger.sh" amx "$@"; }
amx_cfg "$AMX_OP"; amx_grant >/dev/null
amx_ps_pinned() { jq -e '.repos | has("ps")' <<<"$(amxm merge-auto preview 2>/dev/null | sed '/^sha256: /d')" >/dev/null 2>&1; }
if mut_begin hooks/ledger-automerge.sh "person row forced off (FR-001)"; then
  amx_mut ledger-automerge.sh 's/^  if \[ -n "\$why" \]; then jq -nc /  if false; then jq -nc /'
  amx_kill "FR-001: the person row never taken — ps pinned" amx_ps_pinned
  mut_end; fi
if mut_begin hooks/ledger-automerge.sh "person row replaced by the old refusal (FR-001)"; then
  amx_mut ledger-automerge.sh 's/^  if \[ -n "\$why" \]; then jq -nc .*$/  [ -z "$why" ] || die "repo $1 is not eligible — $why"/'
  amx_kill "FR-001: the person row replaced by the old refusal — preview exits 1" eval '! amxm merge-auto preview >/dev/null 2>&1'
  mut_end; fi
amx_entry XB-10 10 p1 ps; amx_pr ps 10 p1 main   # the fixture, outside the block: the behaviour tier builds the same board
if mut_begin hooks/ledger-automerge.sh "the skip reason replaced (FR-004)"; then
  amx_mut ledger-automerge.sh 's/am_skip "\$(am_person_why "\$AM_NM" "\$AM_GRANT")"/am_skip "the grant pins no repo $AM_NM"/'
  amx_kill "FR-004: the person reason replaced — the note lacks it" eval '! grep -qF "merged by the person" <<<"$(amxm automerge XB-10 2>&1 </dev/null)"'
  mut_end; fi
if mut_begin hooks/ledger-automerge.sh "the --entry narrowing skipped (FR-005)"; then
  amx_mut ledger-automerge.sh 's/^  \[ -z "\$eid" \] || merge_by_narrow "\$eid"$/  :/'
  amx_kill "FR-005: the --entry narrowing skipped — ps resolves auto" eval '[ "$(amxm merge-by --entry XB-4 2>/dev/null)" = auto ]'
  mut_end; fi
if mut_begin hooks/ledger-automerge.sh "membership by grep -x (D4b)"; then
  amx_mut ledger-automerge.sh 's/^  if is_external; then jq -e --arg n "\$nm" .*; fi \\$/  am_repo_names | grep -qxF -- "$nm" \\/'
  amx_kill "FR-005 (D4b): membership by grep -x — the two-line repo passes" eval 'amx_o="$(amxm merge-by --entry XB-6 2>&1)" || grep -qF INJ <<<"$amx_o"'
  mut_end; fi
if mut_begin hooks/ledger-automerge.sh "membership check removed (D4b)"; then
  amx_mut ledger-automerge.sh 's/^  if is_external; then jq -e --arg n "\$nm" .*; fi \\$/  true \\/'
  amx_kill "FR-005 (D4b): the membership check removed — evil passes" eval 'amxm merge-by --entry XB-5 >/dev/null 2>&1'
  mut_end; fi
if mut_begin hooks/ledger-automerge.sh "validation behind the merge_by short-circuit"; then
  amx_mut ledger-automerge.sh 's/^  e=\$(entry "\$1") || exit 1; nm=\$(am_entry_repo "\$e" "\$1") || exit 1$/  [ "$MB_EFF" = auto ] || return 0; &/'
  amx_cfg "$AMX_OP" person
  amx_kill "FR-005 (D4b): validation behind the merge_by short-circuit — evil passes under person" eval 'amxm merge-by --entry XB-5 >/dev/null 2>&1'
  amx_cfg "$AMX_OP"
  mut_end; fi
if mut_begin hooks/ledger-automerge.sh "fresh preview compared whole (FR-007)"; then
  amx_mut ledger-automerge.sh '/then MB_EFF=auto/s/{repos, checks, lane_modes, check_tree}/./2'
  amx_kill "FR-007: the fresh preview compared whole — person right after the grant" eval '[ "$(amxm merge-by 2>/dev/null)" = person ]'
  mut_end; fi
if mut_begin hooks/ledger-automerge.sh "repos dropped from the compare (FR-007)"; then
  amx_mut ledger-automerge.sh '/then MB_EFF=auto/s/{repos, checks, lane_modes, check_tree}/{checks, lane_modes, check_tree}/g'
  amx_br ps '{"integration": "dev", "environments": ["dev", "stg", "main"]}'
  amx_kill "FR-007: repos dropped from the compare — still auto after ps turned eligible" eval '[ "$(amxm merge-by 2>/dev/null)" = auto ]'
  amx_br ps
  mut_end; fi
if mut_begin hooks/ledger-automerge.sh "no-eligible guard removed (FR-008)"; then
  amx_mut ledger-automerge.sh '/^  \[ -n "\$el" \] || die/d'
  amx_cfg '{"ps": "../ps"}'
  amx_kill "FR-008: the no-eligible guard removed — a ps-only preview passes" eval 'amxm merge-auto preview >/dev/null 2>&1'
  amx_cfg "$AMX_OP"   # suite-tiers D11: the ps-only board restored inside the block (it used to stand until the next mutant's config)
  mut_end; fi
if mut_begin hooks/ledger-automerge.sh "checks vetted against no pin (FR-002)"; then
  amx_mut ledger-automerge.sh 's/am_checks_prog_ok "\$ch" "\$el"/am_checks_prog_ok "$ch" ""/'
  amx_cfg "$AMX_OP" auto '["bash x"]'
  amx_kill "FR-002: checks vetted against no pin — bash x passes" eval 'amxm merge-auto preview >/dev/null 2>&1'
  amx_cfg "$AMX_OP"
  mut_end; fi
amx_vmk XB-11 11 p2 ps
if mut_begin hooks/session-launch.sh "launcher drops --entry (FR-006)"; then
  amx_mut session-launch.sh 's/merge-by --entry "\$ID"/merge-by/'
  AM_SL="$amx_md/session-launch.sh" amxl verify XB-11 >/dev/null 2>&1
  amx_kill "FR-006: --entry dropped at the launcher — the ps entry left unblocked" eval 'jq -e ".phase == \"pr\" and .blocked_on == null" "$amx_ld/XB-11.json" >/dev/null 2>&1'
  mut_end; fi
amx_dmk XB-13 13 p5
if mut_begin hooks/session-launch.sh "deploy hand-merge record removed (FR-006)"; then
  amx_mut session-launch.sh 's/^    if \[ "\$MBY" != auto \] && \[ "\$DRY" != 1 \] && /    if false \&\& /'
  AM_SL="$amx_md/session-launch.sh" amxl deploy XB-13 >/dev/null 2>&1
  amx_kill "FR-006: the deploy's hand-merge record removed — a babysitter launched over the merged PR" eval '[ -s "$am_t/claude.log" ]'
  mut_end; fi
if mut_begin hooks/ledger-automerge.sh "in-repo membership test removed (D4b)"; then
  amx_mut ledger-automerge.sh 's/else \[ "\$nm" = . \]; fi \\$/else true; fi \\/'
  amx_kill "FR-005 (D4b): the in-repo membership test removed — repo evil passes in-repo" eval 'AM_LG="$amx_md/ledger.sh" am merge-by --entry HEF-60 >/dev/null 2>&1'
  mut_end; fi
if mut_begin hooks/ledger-automerge.sh "refusal echoes entry .id (D4b)"; then
  amx_mut ledger-automerge.sh 's/entry \$2 records/entry $(jq -r .id <<<"$1") records/'
  amx_kill "FR-005 (D4b): the refusal echoes the entry .id — SPOOF reaches the output" eval 'grep -qF SPOOF-5 <<<"$(amxm merge-by --entry XB-5 2>&1)"'   # captured: under pipefail the refusal's exit 1 would mask the match
  mut_end; fi
# green restored: the real helpers on the same cases
[ "$(amx merge-by --entry XB-4 2>/dev/null)" = person ] && ! amx merge-by --entry XB-5 >/dev/null 2>&1 && [ "$(amx merge-by 2>/dev/null)" = auto ] \
  || { bad "the real helpers must be green again after the mutants"; x_fail=1; }
for amx_r in ops ps; do git -C "$amx_x/$amx_r" worktree prune 2>/dev/null; done
[ "$x_fail" -eq 0 ] && ok "merge-auto-per-repo: the real helpers are green on the mutants' cases — merge-by --entry XB-4 is person, --entry XB-5 refused, merge-by auto (merge-auto-per-repo/FR-011)"
