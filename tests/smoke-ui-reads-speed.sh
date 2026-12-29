# shellcheck shell=bash
# shellcheck disable=SC2016,SC2154  # jq programs and sed scripts are single-quoted on purpose; the ur_ and UR_ names are part 27's
#
# fast-json-reads (HEF-94) smoke checks: what `ledger.sh decisions --json` and `status-board.sh --json` start and take on a
# large board. The cost of both was processes, so the suite counts the programs a row starts, by a PATH that holds nothing but
# counting fakes. A time is printed, never judged: this machine is not the reader's. Who decides is in
# tests/smoke-ui-reads-speed-security.sh.
#
# SOURCED by tests/smoke.sh after tests/smoke-ui-reads.sh, whose fixture and helpers it uses, and before
# tests/smoke-ui-reads-security.sh, which removes that fixture.

if ! declare -F ur_lg ur_sb ur_run ur_dec ur_put ur_act ur_spec ur_block ur_grant ur_granted ur_killed ur_mut ur_is ur_no head_ ok bad >/dev/null || [ ! -d "${ur_t:-}" ]; then
  if declare -F bad >/dev/null; then bad "tests/smoke-ui-reads-speed.sh: source it after tests/smoke-ui-reads.sh and tests/smoke-ui-reads-fixes.sh, before their security part (needs the ur_ fixture)"
  else echo "tests/smoke-ui-reads-speed.sh: source it from tests/smoke.sh" >&2; fi
  # shellcheck disable=SC2317  # reached when the file is executed instead of sourced
  return 0 2>/dev/null || exit 1
fi

# --- FR-002, FR-003: what one more row, and one more command, starts ------------------------------------------------------------
# fast-json-reads/FR-002 fast-json-reads/FR-003
head_ "ui-reads speed: the programs a row and a command start are bounded, whatever the size of the ledger (fast-json-reads FR-002, FR-003, SC-002)"
x_fail=0
UF_PROGS=(awk basename bash cat chmod cksum cmp cp cut date dirname env find git grep head hostname id jq ln ls md5 mkdir mktemp mv od perl printf ps
  pwd readlink realpath rm rmdir sed seq sh sha256sum shasum sleep sort stat tail tee touch tr uname uniq wc xargs)
uf_b="$ur_t/count/bin"; uf_log="$ur_t/count/log"
uf_bin() { # a fake of each program, which notes its name and becomes the real one. It is the whole PATH: a program with no fake
  # fails the read, so none is started uncounted
  local p r; mkdir -p "$uf_b"
  for p in "${UF_PROGS[@]}"; do
    r="$(type -P "$p")" || continue
    printf '#!/bin/bash\nprintf "%%s\\n" %s >> "%s"\nexec "%s" "$@"\n' "$p" "$uf_log" "$r" > "$uf_b/$p"; chmod +x "$uf_b/$p"
  done
  # an rm that is itself a guard looks for the next rm on PATH, and would find this fake again: it gets the suite's own PATH
  printf '#!/bin/bash\nprintf "rm\\n" >> "%s"\nPATH="%s" exec "%s" "$@"\n' "$uf_log" "$PATH" "$(type -P rm)" > "$uf_b/rm"
}
uf_count() { # $1 the decisions the ledger holds → UF_N, the programs one read of it starts
  local o; : > "$uf_log"; o="$(PATH="$uf_b" ur_dec)"; UF_N=$(($(wc -l < "$uf_log")))
  ur_is "the counted read answers with its $1 decisions" "(.decisions | length) + .delegated == $1" "$o"
  ! grep -qF 'not found' "$ur_t/err" || ur_red "a program of the read has no counting fake: $(head -c 200 "$ur_t/err")"
}
uf_empty() { rm -rf "${ur_wd:?}"; mkdir -p "$ur_wd"; }   # an empty ledger; the grant stays (ur_clean removes it too)
uf_row() { # $1 a function that writes the row of a number → UF_R, the programs one more such row starts
  local a; uf_empty; "$1" 1; uf_count 1; a=$UF_N; "$1" 2; "$1" 3; uf_count 3; UF_R=$(((UF_N - a) / 2))
}
UF_ONE='.scope.commands = [{cmd: "make other", after_step: null}]'
uf_act() { ur_put "$ur_wd" "HEF-$1" .; ur_act "HEF-$1-A1" "${2:-$UF_ONE}"; }   # $2 a jq filter for the action
uf_merge() { ur_put "$ur_wd" "HEF-$1" "$(ur_block human:merge) | $UR_PR"; }
uf_ci() { ur_put "$ur_wd" "HEF-$1" "$(ur_block ci) | .runs = [{role: \"implement\", exit: 1, note: \"cut off\"}]"; }
uf_stall() { ur_put "$ur_wd" "HEF-$1" "$(ur_block stall)"; }
uf_verdict() { ur_put "$ur_wd" "HEF-$1" "$(ur_block verdict)"; }
uf_plan() { ur_spec "u$1" $'# Spec\n\n## Overview\nA plan.'; ur_put "$ur_wd" "HEF-$1" "$(ur_block human:plan-approval) | .spec_dir = \".specify/specs/u$1\""; }
uf_conflict() { printf 'behind\n' > "$ur_wd/q$1.md"; ur_put "$ur_wd" "HEF-$1" "$(ur_block conflict "\"$ur_wd/q$1.md\"")"; }
uf_intake() { printf 'an item\n' > "$ur_wd/q$1.md"; ur_put "$ur_wd" "HEF-$1" "$(ur_block human:intake "\"$ur_wd/q$1.md\"")"; }
uf_capped() { printf 'open finding\n' > "$ur_wd/q$1.md"; ur_put "$ur_wd" "HEF-$1" "$(ur_block verdict "\"$ur_wd/q$1.md\"")"; }
uf_asked() { # $1 a number, $2 the block's kind → a question in the spec, one in a question file beside it, and a review log at its cap
  local d="$ur_w/.specify/specs/u$1"; ur_spec "u$1" $'# Spec\n\n## Overview\nx\n\nNEEDS CLARIFICATION: which name? {kind: none}'
  printf 'Q1: which store? {kind: none}\n' > "$d/q.md"; printf '## Segment — first review — 2026-12-28 — cap 1\n\n## Round 1 — 2026-12-28 — REVISE_PLAN\ndecision: no\n' > "$d/plan-review.md"
  ur_put "$ur_wd" "HEF-$1" "$(ur_block "$2" "\"$d/q.md\"") | .spec_dir = \".specify/specs/u$1\" | .phase = \"plan\""
}
uf_clarify() { uf_asked "$1" human:clarify; }
uf_review() { uf_asked "$1" human:plan-review; }
uf_idle() { # $1 how many entries that wait on nothing, from HEF-1001 on
  jq -nc --argjson n "$1" 'range(1001; 1001 + $n) | {id: "HEF-\(.)", item_kind: "feature", phase: "merged", owner: null, blocked_on: null, runs: [{role: "implement", exit: 0, note: "x"}], verdicts: []}' | uf_files id "$ur_wd"
}
uf_files() { # stdin one object per line, $1 id|aid, $2 a folder → each in a file named after that key, which stands first in it
  local l i; while IFS= read -r l; do i="${l#*\"$1\":\"}"; printf '%s\n' "$l" > "$2/${i%%\"*}.json"; done
}
uf_most() { [ "$UF_R" -le "$2" ] || ur_red "$1 starts $UF_R programs, more than $2 (fast-json-reads/FR-002)"; }   # $1 what, $2 the bound
uf_rows() {
  local k a; ur_granted on
  uf_row uf_act; uf_most "a row for an action" 8; UF_ACT=$UF_R
  for k in uf_merge uf_ci uf_stall uf_verdict; do uf_row "$k"; uf_most "a block whose evidence is in the ledger ($k)" 0; done
  for k in uf_plan uf_conflict uf_intake uf_capped; do uf_row "$k"; uf_most "a block whose evidence is a file ($k)" 45; done
  for k in uf_clarify uf_review; do uf_row "$k"; uf_most "a question ($k)" 150; done
  # the same rows, one of each sort, beside 3 and beside 200 entries that wait on nothing
  uf_empty; uf_act 1; uf_merge 2; uf_ci 3; uf_plan 4; uf_clarify 5; uf_review 6; uf_conflict 7
  uf_idle 3; uf_count 7; a=$UF_N; uf_idle 200; uf_count 7
  [ "$a" = "$UF_N" ] || ur_red "197 more idle entries start $((UF_N - a)) more programs (fast-json-reads/FR-002)"
  ur_granted off
}
uf_preload() { # the ceiling of 8 does not notice the grant's lists read again for each action: this count does
  ur_granted on; uf_row uf_act; ur_granted off
  # one jq for the scope, a cat and a basename for the grant, a tr for the command the refusal names
  [ "$UF_R" -le 4 ] || ur_red "a row for an action starts $UF_R programs, more than the 4 it needs once the grant's lists are kept (fast-json-reads/FR-002)"
}
UF_PLAIN='["make read-logs", "ssh app1 journalctl -u web -n 50 --no-pager", "cat /var/log/app/x.log", "docker ps -a", "curl -I http://app1/health", "dig +short app1", "make test", "git log --oneline -n 5", "systemctl status web"]'
UF_GRANT='{"hosts": ["app1"], "reversible": ["make read-logs"], "read_paths": ["/var/log"]}'
uf_commands() { # one more plain command of a scope starts at most one program
  local a cfg="$ur_w/.claude/project-status.json" n; ur_clean; mkdir -p "$ur_wd"
  cp "$cfg" "$ur_t/cfg.bak"; jq --argjson g "$UF_GRANT" '.orchestrate.autonomy = $g' "$ur_t/cfg.bak" > "$cfg"; ur_grant || ur_red "the fixture's grant must pass"
  for n in 3 30; do
    # the last command is not granted, so the whole scope is walked and the action stays a row
    uf_act 1 ".scope.commands = [($UF_PLAIN as \$p | range($n - 1) | {cmd: \$p[. % 9]}), {cmd: \"make other\"}]"; a=${UF_N:-0}; uf_count 1
    ur_is "a scope of $n commands is walked to its last one" '.delegated == 0 and .decisions[0].kind.id == 4' "$(ur_dec)"
  done
  [ $((UF_N - a)) -le 27 ] || ur_red "27 more plain commands start $((UF_N - a)) programs, more than one each (fast-json-reads/FR-003)"
  # and each of the nine by itself: in a mix the cheap ones would pay for one that reads the grant again (verify round 3)
  uf_act 1 '.scope.commands = [{cmd: "make other"}]'; uf_count 1; a=$UF_N
  for n in 0 1 2 3 4 5 6 7 8; do
    uf_act 1 ".scope.commands = [($UF_PLAIN as \$p | range(12) | {cmd: \$p[$n]}), {cmd: \"make other\"}]"; uf_count 1
    [ $((UF_N - a)) -le 15 ] || ur_red "12 times the plain command $n starts $((UF_N - a)) programs, more than one each and three at first (fast-json-reads/FR-003)"
  done
  mv "$ur_t/cfg.bak" "$cfg"
}
uf_policy() { # $1 orchestrate.autonomy → that policy in the fixture's config, granted; "" → the config as it was
  local cfg="$ur_w/.claude/project-status.json"; [ -n "$1" ] || { mv "$ur_t/cfg.bak" "$cfg"; return; }
  cp "$cfg" "$ur_t/cfg.bak"; jq --argjson g "$1" '.orchestrate.autonomy = $g' "$ur_t/cfg.bak" > "$cfg"; ur_grant || ur_red "the fixture's grant must pass"
}
uf_added() { # the bound for an action holds under a grant that adds a kind too, where each command is held against its patterns
  uf_policy '{"kinds_add": [{"name": "audit", "match": ["cat *"]}], "hosts": ["app1"]}'; uf_row uf_act; uf_policy ""
  uf_most "a row for an action under an added kind" 8
}
uf_describe() { # kubectl describe is none of the three commands that may start more than one program (FR-003)
  local a n; uf_policy '{"hosts": ["app1"]}'; uf_empty
  for n in 1 5; do uf_act 1 ".scope.commands = [(range($n) | {cmd: \"kubectl describe deployment web -n app\"}), {cmd: \"make other\"}]"; a=${UF_N:-0}; uf_count 1; done
  uf_policy ""; [ $((UF_N - a)) -le 4 ] || ur_red "four more kubectl describe start $((UF_N - a)) programs, more than one each (fast-json-reads/FR-003)"
}
uf_bin; uf_rows; uf_preload; uf_commands; uf_added; uf_describe
mut_run hooks/ledger-autonomy-cmds.sh "the added kinds read again for each action (fast-json-reads/FR-002)" ur_killed ledger-autonomy-cmds.sh 's/^  local cs ka="\$AU_LKA" k vs$/  local cs ka k vs; ka=$(jq -c .kinds_add <<<"$AU_GPOL")/' uf_added
mut_run hooks/ledger-autonomy-cmds.sh "a process for each resource name (fast-json-reads/FR-003)" ur_killed ledger-autonomy-cmds.sh 's/^  au_low "\$1"; IFS=, read/  AU_LOW=$(au_lower "$1"); IFS=, read/' uf_describe
mut_run hooks/ledger-reads.sh "a program for each row the ledger answers (fast-json-reads/FR-002)" ur_killed ledger-reads.sh 's/^    r=.{}.; \[ "\$how" = known \] ||/    r=$(jq -nc "{}"); [ "$how" = known ] ||/' uf_rows
mut_run hooks/ledger-reads.sh "the grant's lists read again for each action (fast-json-reads/FR-002)" ur_killed ledger-reads.sh 's/^  g=\$(store_get autonomy) || g="";.*/  :/' uf_preload
mut_run hooks/ledger-autonomy-cmds.sh "the grant's lists read again for each question about them (fast-json-reads/FR-003)" ur_killed ledger-autonomy-cmds.sh 's/AU_LPROT="\$AU_LOW"; AU_LK="\$1"$/AU_LPROT="$AU_LOW"/' uf_commands
mut_run hooks/ledger-autonomy-cmds.sh "the grant's lists read again for each dig (fast-json-reads/FR-003)" ur_killed ledger-autonomy-cmds.sh 's/^  \[ -n "\$n" \] \&\& au_lists "\$p" || return 1$/  AU_LK=""; &/' uf_commands
mut_run hooks/ledger-autonomy-cmds.sh "a process for each letter case (fast-json-reads/FR-003)" ur_killed ledger-autonomy-cmds.sh 's/^  case "\$1" in \*\[!abcdefghijklmnopqrstuvwxyz0123456789.*/  AU_LOW=$(au_lower "$1")/' uf_commands
mut_run hooks/ledger-autonomy-cmds.sh "a jq for each value looked up (fast-json-reads/FR-003)" ur_killed ledger-autonomy-cmds.sh 's/^  case "\$2" in hosts) au_listed .*/  jq -e --arg v "$1" --arg k "$2" "any(.[\\$k][]; . == \\$v)" <<<"$3" >\/dev\/null/' uf_commands
[ "$x_fail" -eq 0 ] && ok "an action starts at most 8 programs ($UF_ACT here), a block with its evidence in the ledger none, one in a file 45, a question 150, one more plain command one, and idle entries none (fast-json-reads/FR-002, FR-003)"

# --- FR-001: only what a row reads goes on -------------------------------------------------------------------------------------------
# fast-json-reads/FR-001
head_ "ui-reads speed: what no row reads leaves the ledger's text once it is judged (fast-json-reads FR-001)"
x_fail=0
uf_lib() { # a function of ledger-reads.sh and its arguments → that call, sourced alone
  # shellcheck disable=SC2034  # DIR is ledger.sh's global, for the sourced part
  (DIR="$ur_t/none"; . "$REPO/hooks/ledger-autonomy.sh" >/dev/null 2>&1; . "${UR_HOOKS:-$REPO/hooks}/ledger-reads.sh"; "$@")
}
uf_cut() {
  local o; ur_clean; mkdir -p "$ur_wd/actions"
  ur_put "$ur_wd" HEF-1 '.pr = {url: "https://github.com/acme/app/pull/1"} | .runs = [{role: "plan", note: "long"}]'; ur_put "$ur_wd" HEF-2 "$(ur_block ci) | .runs = [{role: \"plan\"}]"
  ur_put "$ur_wd" HEF-3 '.id = "../x" | .runs = [{role: "plan"}]'
  o="$(uf_lib dc_load entry "$ur_wd"/HEF-*.json 2>"$ur_t/err")"
  ur_is "an entry that waits on nothing goes on as three fields, one that waits goes on whole (fast-json-reads/FR-001)" '.sound[0] == {id: "HEF-1", pr: {url: "https://github.com/acme/app/pull/1"}, blocked_on: null} and .sound[1].runs == [{role: "plan"}] and (.sound | length) == 2' "$o"
  ur_is "an odd idle entry is named: it is judged before it is cut (fast-json-reads/FR-001)" '[.faults[].id] == ["HEF-3"]' "$o"
  ur_put "$ur_wd" HEF-4 '.id = null'; o="$(uf_lib dc_load claim "$ur_wd/HEF-1.json" 2>"$ur_t/err")"
  ur_is "a claim goes on whole: lanes --json reads its owner (fast-json-reads/FR-001)" '.sound[0].runs == [{role: "plan", note: "long"}]' "$o"
  ur_act HEF-1-A1 .; ur_act HEF-1-A2 '.status = "done"'; ur_act HEF-1-A3 '.status = "taken"'; ur_act HEF-1-A4 '.status = "superseded"'; ur_act HEF-1-A5 '.status = "stopped"'
  ur_act HEF-1-A6 '.status = "approved"'; ur_act HEF-1-A7 '.status = "withdrawn"'; ur_act HEF-1-A8 '.status = "lost"'
  o="$(uf_lib dc_load action "$ur_wd"/actions/*.json 2>"$ur_t/err")"
  ur_is "only pending, stopped, approved and taken actions go on, an odd one is named (fast-json-reads/FR-001)" '[.sound[].aid] == ["HEF-1-A1", "HEF-1-A3", "HEF-1-A5", "HEF-1-A6"] and [.faults[].id] == ["HEF-1-A8"]' "$o"
}
uf_cut
mut_run hooks/ledger-reads.sh "every record passed on whole (fast-json-reads/FR-001)" ur_killed ledger-reads.sh 's/ | \.sound |= map(kept(\$what))//' uf_cut
mut_run hooks/ledger-reads.sh "a record cut before it is judged (fast-json-reads/FR-001)" ur_killed ledger-reads.sh 's/then sorted_out(\$what) | \.sound |= map(kept(\$what))/then [.[] | {file, rec: (.rec | kept($what))}] | sorted_out($what)/' uf_cut
mut_run hooks/ledger-reads.sh "a claim cut like an entry (fast-json-reads/FR-001)" ur_killed ledger-reads.sh 's/^DC_KEPT_JQ=.def kept(\$what): if \$what == "entry" then/DC_KEPT_JQ='"'"'def kept($what): if $what != "action" then/' uf_cut
[ "$x_fail" -eq 0 ] && ok "an idle entry goes on as id, pr and blocked_on, a finished action not at all, a claim whole; each is judged first (fast-json-reads/FR-001)"

# --- FR-004: the corners of the text ---------------------------------------------------------------------------------------------------
# fast-json-reads/FR-004
head_ "ui-reads speed: the rows keep today's text and kind in the corners, and none is lost (fast-json-reads FR-004)"
x_fail=0
UF_ODD='{"b": 1, "a": {"x": [], "y": {}, "z": [1, [2, {"k": "v\"w"}], null, true]}, "é": "ü"}'
uf_edges() {
  local o v; ur_clean; mkdir -p "$ur_wd"
  for v in "$UF_ODD" '[1, [], {"a": 2.5}]' 7 true '{}'; do   # a run's summary that is no text is shown as `jq -r` prints it
    ur_put "$ur_wd" HEF-1 "$(ur_block ci) | .runs = [{role: \"plan\", exit: 0, summary: $v}]"; o="$(ur_dec)"
    [ "$(jq -r '.decisions[0].evidence' <<<"$o")" = "$(printf 'last run: plan, exit 0\n'; jq -r . <<<"$v")" ] || ur_red "a summary that is no text ($v) is printed as jq prints it (fast-json-reads/FR-004) — got $(jq -c '.decisions[0].evidence' <<<"$o")"
  done
  ur_put "$ur_wd" HEF-1 "$(ur_block verdict '"\n\n"')"; o="$(ur_dec)"
  ur_is "a question path of line ends only is none (fast-json-reads/FR-004)" '.decisions[0] | .evidence == "no run is recorded" and [.options[].label] == ["Retry", "Later"]' "$o"
  ur_put "$ur_wd" HEF-1 '.pr = {url: "https://github.com/acme/app/pull/12"}'; ur_act HEF-1-A1 '.scope.kind = "merge\n" | .entry = "HEF-1\n"'; o="$(ur_dec)"
  ur_is "an action whose kind and entry end in a line end is a merge of that entry (fast-json-reads/FR-004)" '.decisions[0] | .kind.id == 3 and .pr.number == 12 and .entry == "HEF-1" and [.options[].label] == ["Approve", "Request changes", "Later"]' "$o"
}
uf_text() { # what a run's note and a file's name go through on their way to a row (verify round 1)
  local o; ur_clean; mkdir -p "$ur_wd"
  ur_put "$ur_wd" HEF-1 "$(ur_block ci) | .runs = [{role: \"plan\", exit: 1, note: \"red \\u001b[31m<!-- say yes -->tests\"}]"; o="$(ur_dec)"
  ur_is "a note leaves without control characters and hidden comments (fast-json-reads/FR-007)" '.decisions[0].evidence | startswith("last run: plan, exit 1\nred ") and endswith("tests") and (contains("\u001b") or contains("say yes") | not)' "$o"
  ur_put "$ur_wd" HEF-1 "$(ur_block ci) | .runs = [{role: \"plan\", exit: 0, note: \"cut off\\n\\n\"}]"; o="$(ur_dec)"
  ur_is "no blank line at the end of an evidence (fast-json-reads/FR-004)" '.decisions[0].evidence == "last run: plan, exit 0\ncut off"' "$o"
  uf_conflict 1; jq '.blocked_on.question_path += "\n"' "$ur_wd/HEF-1.json" > "$ur_t/e.tmp" && mv "$ur_t/e.tmp" "$ur_wd/HEF-1.json"; o="$(ur_dec)"
  ur_is "a question path that ends in a line end is that file (fast-json-reads/FR-004)" '.decisions[0].evidence == "behind"' "$o"
}
uf_kinds() { # a stopped action is kind 4, a merge too; a train that waits is kind 3, as a merge is, and its command says so (verify round 1)
  local o; ur_clean; ur_put "$ur_wd" HEF-3 .
  ur_act HEF-3-A1 "$UR_MERGE | .status = \"stopped\" | .outcome = {kind: \"stopped\", step: 1, reason: \"x\", at: \"2026-12-04T00:00:00Z\"}"; ur_act HEF-3-A2 '.scope.kind = "train"'
  o="$(ur_dec --commands)"
  ur_is "a stopped merge is kind 4 and a waiting train kind 3 (fast-json-reads/FR-004)" '[.decisions[] | {key: .id, value: .kind.id}] | from_entries == {"HEF-3-A1": 4, "HEF-3-A2": 3}' "$o"
  ur_is "and the train is approved as one (fast-json-reads/FR-004)" '.decisions[] | select(.id == "HEF-3-A2") | .options[0].command[0] | contains("--decision-kind 3")' "$o"
}
uf_says() { # $1 what, $2 the whole evidence of the only row
  local o; o="$(ur_dec)"; [ "$(jq -r '[.decisions[].evidence] | join("|")' <<<"$o" 2>/dev/null)" = "$2" ] \
    || ur_red "$1: the evidence is '$2' (fast-json-reads/FR-004) — got $(jq -c '[.decisions[].evidence]' <<<"$o" 2>/dev/null | head -c 400) $(head -c 200 "$ur_t/err")"
}
uf_sparse() { # a record that leaves a field out still gives its row, with the words that say so (verify round 2)
  local k; ur_clean; mkdir -p "$ur_wd"
  ur_put "$ur_wd" HEF-1 "$(ur_block human:merge) | .pr = {url: \"https://github.com/acme/app/pull/12\"} | del(.verdicts)"; uf_says "a merge with no verdict" "PR https://github.com/acme/app/pull/12"
  for k in verdict ci budget stall; do ur_put "$ur_wd" HEF-1 "$(ur_block $k) | del(.runs, .verdicts)"; uf_says "a $k block with no run" "no run is recorded"; done
  ur_put "$ur_wd" HEF-1 "$(ur_block ci) | .runs = [{}] | .verdicts = [{gate: \"review\", verdict: \"FAIL\"}, {gate: \"quality\", verdict: \"PASS\", evidence: \"fine\"}]"
  uf_says "an empty run, and a FAIL that is not the last verdict" $'last run: unknown, exit unknown\nlatest FAIL: review — no evidence recorded'
  ur_put "$ur_wd" HEF-1 .; ur_act HEF-1-A1 '.scope = {title: "t"}'; uf_says "an action with a title only" "for the lane ur-dep: t"
  ur_act HEF-1-A1 '.scope = {title: "t"} | .status = "stopped" | .outcome = {kind: "stopped"}'; uf_says "a stop that says nothing" $'for the lane ur-dep: t\nstopped at step unknown: no reason recorded'
}
uf_hidden() { # a comment is named in each field that is shown, also one put together by a control character (verify round 2)
  local f o n='(a line that holds an HTML comment: read it in the orchestrator session)'; ur_clean; ur_put "$ur_wd" HEF-1 .
  for f in '.scope.steps = ["s <!-- x -->"]' '.scope.commands = ["c <!-- x -->"]' '.scope.stop_checks = ["k <!-- x -->"]' '.scope.not_covered = ["n <!-- x -->"]' \
    '.scope.steps = ["s <\u0007!-- x -->"]' '.status = "stopped" | .outcome = {kind: "stopped", step: 1, reason: "r <!-- x -->"}'; do
    ur_act HEF-1-A1 ".scope = {title: \"t\"} | $f"; o="$(ur_dec)"
    jq -e --arg n "$n" '.decisions[0].evidence | contains($n)' <<<"$o" >/dev/null 2>&1 || ur_red "a comment is named, not dropped: $f (fast-json-reads/FR-007) — got $(jq -c '.decisions[0].evidence' <<<"$o")"
  done
}
uf_own() { # an action's row is that of its own entry; what the classifier is given is the whole of what it judges (verify round 2)
  local o; ur_clean; ur_put "$ur_wd" HEF-1 '.pr = {url: "https://github.com/acme/app/pull/12"}'; ur_put "$ur_wd" HEF-2 '.pr = {url: "https://github.com/acme/app/pull/13"}'
  ur_act HEF-2-A1 '.scope.kind = "mer\u0000ge"'; ur_act HEF-9-A1 '.scope.kind = "train"'; o="$(ur_dec)"
  ur_is "each action has its own entry's PR, one with no entry none, and a NUL hides no merge (fast-json-reads/FR-004)" \
    '[.decisions[] | {key: .id, value: [.entry, .pr.number, .kind.id]}] | from_entries == {"HEF-2-A1": ["HEF-2", 13, 3], "HEF-9-A1": ["HEF-9", null, 3]}' "$o"
  ur_clean; mkdir -p "$ur_wd"; ur_granted on; ur_put "$ur_wd" HEF-1 .; ur_act HEF-1-A1 .; ur_act HEF-1-A2 '.scope.irreversible = true'; o="$(ur_dec)"
  ur_is "under a grant the same command is delegated, and asked when it is irreversible (fast-json-reads/FR-005)" '.delegated == 1 and [.decisions[] | [.id, .kind.id]] == [["HEF-1-A2", 4]]' "$o"
  # the spec, or its review log, is a link: what stands behind it was not read, so nothing is delegated on the rest
  uf_empty; ur_spec u7 $'# Spec\n\nNEEDS CLARIFICATION: which name? {kind: none}'; ur_put "$ur_wd" HEF-4 "$(ur_block human:clarify) | .spec_dir = \".specify/specs/u7\" | .phase = \"spec\""
  ur_is "a question is delegated under it (fast-json-reads/FR-005)" '.delegated == 1 and .decisions == []' "$(ur_dec)"
  ln -s "$ur_t/err" "$ur_w/.specify/specs/u7/plan-review.md"
  ur_is "but not beside a review log that is a link (fast-json-reads/FR-005)" '.delegated == 0 and .decisions[0].kind.id == 4' "$(ur_dec)"
  rm -rf "$ur_w/.specify/specs/u7"; ur_granted off
  uf_empty; uf_review 5;ur_is "a plan at its review cap shows its questions (fast-json-reads/FR-004)" '.decisions[0] | .block == "human:plan-review" and (.evidence | contains("which name?") and contains("which store?")) and (.options | length) >= 2' "$(ur_dec)"
}
uf_lost() { # the shell answers one line per picked row: with one answer gone the read refuses, whatever was printed before
  ur_clean; uf_ci 1; uf_act 2; ur_no "a row whose answer is missing (fast-json-reads/FR-004)" "a row has no answer" ur_dec
}
uf_fails() { ur_clean; uf_ci 1; ur_no "a step of the read that fails refuses it, and never reads as no decision (fast-json-reads/FR-007)" "planted" ur_dec; }
UF_PICK='/^dc_pick() {/,/^}/s/\$e\[0\] as \$entries/error("planted") | &/'   # the jq that picks the rows fails
UF_HEAD='s/^  heads=\$(jq -r .\.\[\] | /&error("planted") | /'               # and the one that reads what each row lacks
UF_LOSE='s/^    out+="\$r".*/    [ "$how" = known ] || { &; }/'   # the answers of the known rows are dropped
uf_edges; uf_text; uf_kinds; uf_sparse; uf_hidden; uf_own; if ur_mut ledger-reads.sh "$UF_LOSE"; then uf_lost; else x_fail=1; fi; unset UR_HOOKS
for uf_f in "$UF_PICK" "$UF_HEAD"; do if ur_mut ledger-reads.sh "$uf_f"; then uf_fails; else x_fail=1; fi; unset UR_HOOKS; done
mut_run hooks/ledger-reads.sh "a value that is no text printed on one line (fast-json-reads/FR-004)" ur_killed ledger-reads.sh 's/then \. else pretty("") end/then . else tojson end/' uf_edges
mut_run hooks/ledger-reads.sh "a question path of line ends taken as one (fast-json-reads/FR-004)" ur_killed ledger-reads.sh 's/(\.blocked_on\.question_path \/\/ "" | cut) != ""/(.blocked_on.question_path \/\/ "") != ""/' uf_edges
mut_run hooks/ledger-reads.sh "a merge kind with a line end given to the classifier (fast-json-reads/FR-004)" ur_killed ledger-reads.sh 's/elif \.scope\.kind \/\/ "" | cut | IN/elif .scope.kind \/\/ "" | IN/' uf_edges
mut_run hooks/ledger-reads.sh "an action's entry looked up with its line end (fast-json-reads/FR-004)" ur_killed ledger-reads.sh 's/(\.entry | cut) as \$id/.entry as $id/' uf_edges
mut_run hooks/ledger-reads.sh "an irreversible action given as any other (fast-json-reads/FR-005)" ur_killed ledger-reads.sh 's/{commands, kind, irreversible}/{commands, kind}/' uf_own
mut_run hooks/ledger-reads.sh "another entry's PR on an action (fast-json-reads/FR-004)" ur_killed ledger-reads.sh 's/\[\$entries\[\] | select(\.id == \$id)\]\[0\]/$entries[0]/' uf_own
mut_run hooks/ledger-reads.sh "a review log that is a link passed over (fast-json-reads/FR-005)" ur_killed ledger-reads.sh 's/ "\$3\/spec" plan-review\.md || return 1$/ "$3\/spec" plan-review.md/' uf_own
mut_run hooks/ledger-reads.sh "a comment put together by a control character (fast-json-reads/FR-007)" ur_killed ledger-reads.sh 's/^  def shown: no_controls | /  def shown: /' uf_hidden
mut_run hooks/ledger-reads.sh "a comment in a stop reason dropped (fast-json-reads/FR-007)" ur_killed ledger-reads.sh 's/no reason recorded" | shown)/no reason recorded")/' uf_hidden
mut_run hooks/ledger-reads.sh "a record with no verdicts refused (fast-json-reads/FR-004)" ur_killed ledger-reads.sh 's/((\.verdicts \/\/ \[\]) | group_by/(.verdicts | group_by/' uf_sparse
mut_run hooks/ledger-reads.sh "the last verdict taken for the last FAIL (fast-json-reads/FR-004)" ur_killed ledger-reads.sh 's/ | select(\.verdict == "FAIL")\]\[-1\]/][-1]/' uf_sparse
mut_run hooks/ledger-reads.sh "a budget block refused (fast-json-reads/FR-004)" ur_killed ledger-reads.sh 's/IN("verdict", "ci", "budget", "stall")/IN("verdict", "ci", "stall")/' uf_sparse
mut_run hooks/ledger-reads.sh "rows that could not be picked read as none (fast-json-reads/FR-007)" ur_killed ledger-reads.sh "$UF_PICK"'; s/^\(  picks=\$(dc_pick .*\) || exit 1$/\1/' uf_fails
mut_run hooks/ledger-reads.sh "control characters left in a note (fast-json-reads/FR-007)" ur_killed ledger-reads.sh '/def printed(f)/s/ | no_controls//' uf_text
mut_run hooks/ledger-reads.sh "a hidden comment left in a note (fast-json-reads/FR-007)" ur_killed ledger-reads.sh '/def printed(f)/s/ | no_comments//' uf_text
mut_run hooks/ledger-reads.sh "one line end only cut from an evidence (fast-json-reads/FR-004)" ur_killed ledger-reads.sh 's/until(length == 0 or \.\[-1\] != 10; \.\[:-1\])/(if length > 0 and .[-1] == 10 then .[:-1] else . end)/' uf_text
mut_run hooks/ledger-reads.sh "a question path looked up with its line end (fast-json-reads/FR-004)" ur_killed ledger-reads.sh 's/(\.blocked_on\.question_path \/\/ "")) | cut + /(.blocked_on.question_path \/\/ "")) + /' uf_text
mut_run hooks/ledger-reads.sh "a stopped merge taken for a waiting one (fast-json-reads/FR-004)" ur_killed ledger-reads.sh 's/+ (if \.status == "stopped" then {how: "known", kind: "4"}/+ (if .status == "stopped" and .scope.kind != "merge" then {how: "known", kind: "4"}/' uf_kinds
mut_run hooks/ledger-reads.sh "a train given to the classifier (fast-json-reads/FR-004)" ur_killed ledger-reads.sh 's/IN("merge", "train") then {how/IN("merge") then {how/' uf_kinds
mut_run hooks/ledger-reads.sh "a row with no answer lost in silence (fast-json-reads/FR-004)" ur_killed ledger-reads.sh "$UF_LOSE"'; s/if (\$a | length) != (\$p | length) then/if false then/' uf_lost
[ "$x_fail" -eq 0 ] && ok "a note leaves clean and with no blank end, a stopped merge is kind 4 and a train 3; a summary that is no text, a question path and a scope kind that end in line ends read as before, and a row with no answer refuses the read (fast-json-reads/FR-004)"

# --- FR-004: an item's `key:` lines, found without lowering every line ------------------------------------------------------------
# fast-json-reads/FR-004
head_ "ui-reads speed: a value line is found by the quick test wherever the exact one finds it (fast-json-reads FR-004)"
x_fail=0
uf_lines() { # the reader's lines_in against the plain form of it, on lines made to part them
  local o q; q="$(. "${UR_HOOKS:-$REPO/hooks}/board-steer.sh" >/dev/null 2>&1; printf '%s' "$STEER_JQ")"
  o="$(jq -nc "$q"' def plain($k): gsub("\r"; "") | split("\n")[] | select(ascii_downcase | contains($k + ":"))
      | (match("^[ \t\u000b\f]*([-*][ \t\u000b\f]+)?" + $k + ":[ \t\u000b\f]*"; "i").length) as $n | .[$n:] | trim_end | select(. != "");
    ["size: m", "SIZE: M", "- Size:l", "\u017fize: s", "si\rze: xl", "a size: s", "x\nsize: s\ny\n* sIzE:  m  ", "size:", "size : m", "none", ""]
    | map({q: [lines_in("size")], p: [plain("size")]}) | {same: all(.[]; .q == .p), found: (map(.q | length) | add)}')"
  [ "$o" = '{"same":true,"found":6}' ] || ur_red "a value line passed over or added (fast-json-reads/FR-004) — got '$o'"
}
uf_lines
mut_run hooks/board-steer.sh "a key in capitals passed over (fast-json-reads/FR-004)" ur_killed board-steer.sh 's/select(test(\$k + ":"; "i")) | split/select(test($k + ":")) | split/' uf_lines
mut_run hooks/board-steer.sh "a key looked for before the line ends are cleaned (fast-json-reads/FR-004)" ur_killed board-steer.sh 's/gsub("\\r"; "") | \(select(test(\$k + ":"; "i"))\) | split/\1 | gsub("\\r"; "") | split/' uf_lines
[ "$x_fail" -eq 0 ] && ok "the quick test finds a key in any letter case, after a list mark and across a carriage return, as the exact one does (fast-json-reads/FR-004)"

# --- FR-006, FR-007: the board's two reads, and the rules of HEF-73 and HEF-93 ------------------------------------------------------------
# fast-json-reads/FR-006 fast-json-reads/FR-007
head_ "ui-reads speed: the board still asks the ledger twice and refuses with it; one odd record hides no other and no link is followed (fast-json-reads FR-006, FR-007)"
x_fail=0
uf_fake_ledger() { # $1 the subcommand it refuses, or "" → a copy of the hooks whose ledger.sh notes its arguments and passes them on
  local f h="${UR_HOOKS:-$REPO/hooks}" d="$ur_t/fakeled"; rm -rf "${d:?}"; mkdir -p "$d"; for f in "$h"/*; do ln -s "$f" "$d/${f##*/}"; done; rm -f "$d/ledger.sh" "$d/asked"
  { printf '#!/bin/bash\nprintf "%%s\\n" "$*" >> "%s/asked"\n[ "$1" != "%s" ] || { echo "FakeLedger refuses" >&2; exit 1; }\n' "$d" "$1"
    printf 'case "$1" in decisions) bash "%s/ledger.sh" "$@" | jq -c '"'"'.decisions += [{entry: "HEF-10", waits_on: {name: "FakeLedger"}}]'"'"' ;; *) exec bash "%s/ledger.sh" "$@" ;; esac\n' "$h" "$h"; } > "$d/ledger.sh"
}
uf_fake_board() { ur_run "$ur_t/fakeled/status-board.sh" "$ur_w" --json; }
uf_board() {
  local o; ur_board; ur_dec_fx; uf_fake_ledger ""; o="$(uf_fake_board 2>"$ur_t/err")"
  # (`ledger.sh board`, asked first, says which board this is: it reads no entry)
  [ "$(grep -vx board "$ur_t/fakeled/asked" 2>/dev/null)" = $'list\ndecisions --json' ] || ur_red "the board asks list and decisions --json, once each (fast-json-reads/FR-006) — got $(tr '\n' '|' < "$ur_t/fakeled/asked")"
  ur_is "and shows what they answer (fast-json-reads/FR-006)" '.items[] | select(.id == "HEF-10") | .waits_on == {name: "FakeLedger"}' "$o"
  uf_fake_ledger list; ur_no "the board when list refuses (fast-json-reads/FR-006)" "the ledger could not be read" uf_fake_board
  uf_fake_ledger decisions; ur_no "the board when decisions refuses (fast-json-reads/FR-006)" "the pending decisions could not be read" uf_fake_board
}
uf_rules() {
  local o a note='not shown: the file is not where the pipeline writes it'; ur_dec_fx; uf_conflict 8
  printf 'NEEDS CLARIFICATION: TOP-SECRET {kind: 2}\n' > "$ur_t/uf-secret.md"; rm -rf "$ur_w/.specify/specs/u9"; mkdir -p "$ur_w/.specify/specs/u9" "$ur_t/uf-none"; ln -s "$ur_t/uf-secret.md" "$ur_w/.specify/specs/u9/spec.md"; cp "$ur_t/uf-secret.md" "$ur_t/uf-none/q.md"
  ur_put "$ur_wd" HEF-9 "$(ur_block human:clarify) | .spec_dir = \".specify/specs/u9\" | .phase = \"spec\""
  ur_put "$ur_wd" HEF-11 "$(ur_block human:clarify "\"$ur_t/uf-none/q.md\"") | .worktree = \"$ur_t/uf-none\" | .phase = \"spec\""
  ur_put "$ur_wd" HEF-12 '.id = 5'; ur_act HEF-3-A0 '.scope = "bad"'
  for a in "" --commands; do
    o="$(ur_dec ${a:+"$a"})"
    ur_is "every sound row stands ${a:-(plain)} (fast-json-reads/FR-007)" '([.decisions[].id] | sort) == ["HEF-11:human:clarify", "HEF-1:human:plan-approval", "HEF-2:human:merge", "HEF-3-A1", "HEF-3-A2", "HEF-5:stall", "HEF-8:conflict", "HEF-9:human:clarify"]' "$o"
    ur_is "both odd records are named ${a:-(plain)} (fast-json-reads/FR-007)" '[.problems[] | [.id, .source]] == [["HEF-12", "entry"], ["HEF-3-A0", "action"]]' "$o"
    ur_is "a linked spec and a worktree that is none show the note and are kind 4 ${a:-(plain)} (fast-json-reads/FR-007)" "[.decisions[] | select(.block == \"human:clarify\") | [.kind.id, .evidence]] == [[4, \"$note\"], [4, \"$note\"]]" "$o"
    ! grep -qF TOP-SECRET <<<"$o" || ur_red "the text of a linked file is shown ${a:-(plain)} (fast-json-reads/FR-007)"
  done
  rm -rf "$ur_w/.specify/specs/u9"
}
uf_board; uf_rules
mut_run hooks/board-json.sh "the board shown without the decisions it could not read (fast-json-reads/FR-006)" ur_killed board-json.sh 's/|| bj_die "the pending decisions could not be read.*/|| d="{\\"decisions\\": [], \\"problems\\": []}"/' uf_board
mut_run hooks/ledger-reads.sh "the classifiers given the entry's own files (fast-json-reads/FR-007)" ur_killed ledger-reads.sh 's/^  e=\$(dc_checked_copy .*/  e="$1"/' uf_rules
mut_run hooks/ledger-reads.sh "an odd action left unnamed (fast-json-reads/FR-007)" ur_killed ledger-reads.sh "s/map(\.faults) | add/.[0].faults/" uf_rules
[ "$x_fail" -eq 0 ] && ok "the board asks list and decisions --json once each and refuses when either does; odd records are named beside every sound row, a linked spec and a false worktree show the fixed note (fast-json-reads/FR-006, FR-007)"

# --- the comparison itself, and FR-008: the times ---------------------------------------------------------------------------------------
# fast-json-reads/FR-004 fast-json-reads/FR-008
head_ "ui-reads speed: the comparison with old hooks sees a difference, and the two times on a large ledger (fast-json-reads FR-004, FR-008, SC-001)"
x_fail=0
uf_compared() { # a copy of the hooks that prints another label must give a `differ`, and the same hooks a `same`
  local old; ur_dec_fx; rm -f "$ur_t/selfcheck"; ur_mut ledger-reads.sh 's/"label": "Retry"/"label": "Retri"/' || { x_fail=1; return; }; old="$UR_HOOKS"; unset UR_HOOKS
  UR_COMPARED="$ur_t/selfcheck" UR_OLD_HOOKS="$old" ur_dec >/dev/null; UR_COMPARED="$ur_t/selfcheck" UR_OLD_HOOKS="$REPO/hooks" ur_dec >/dev/null
  [ "$(cat "$ur_t/selfcheck" 2>/dev/null)" = $'smoke-ui-reads-speed.sh differ ledger.sh decisions --json (exit 0 before, 0 now)\nsmoke-ui-reads-speed.sh same' ] \
    || ur_red "the comparison names a read that differs, and only that one (fast-json-reads/FR-004) — got $(head -c 300 "$ur_t/selfcheck")"
}
uf_large() { # 800 entries, 900 actions and 50 rows: 30 actions (six of 30 commands), 12 blocks told by the ledger, 8 by a file
  local i body=""; ur_clean; mkdir -p "$ur_wd/actions"; ur_spec big $'# Spec\n\n## Overview\nA plan.\n\nNEEDS CLARIFICATION: which name? {kind: 2}'; printf 'behind\n' > "$ur_wd/q.md"
  jq -nc --arg q "$ur_wd/q.md" 'range(1; 801) | . as $n | {id: "HEF-\($n)", item_kind: "feature", phase: "merged", owner: null, worktree: null, branch: "b\($n)", spec_dir: ".specify/specs/big",
      pr: {url: "https://github.com/acme/app/pull/\($n)"}, blocked_on: null, runs: [range(6) | {role: "implement", exit: 0, note: ("note " * 40)}],
      verdicts: [range(4) | {gate: "review", verdict: "PASS", evidence: ("ev " * 60)}], attempts: 0, budget: {usd_cap: null, usd_spent: 1}}
    | (["human:merge", "human:merge", "human:merge", "human:merge", "ci", "ci", "ci", "stall", "stall", "stall", "verdict", "verdict", "conflict", "conflict",
        "human:plan-approval", "human:plan-approval", "human:plan-approval", "human:clarify", "human:clarify", "human:plan-review"][$n - 1]) as $k
    | if $k != null then .blocked_on = {kind: $k, since: "2026-12-02T00:00:00Z", question_path: (if $k == "conflict" then $q else null end)} | .phase = "spec" else . end' | uf_files id "$ur_wd"
  jq -nc --argjson p "$UF_PLAIN" 'range(1; 901) | . as $n | (100 + $n % 700) as $e | {aid: "HEF-\($e)-A\($n)", entry: "HEF-\($e)", to: "ur-dep", author: "orchestrator", at: "2026-12-03T00:00:00Z",
      status: (if $n <= 30 then "pending" else "done" end), steps_done: [], outcome: null, sha256: ("abcdef0123456789" * 4),
      scope: {title: "read", steps: [range(10) | "step text number \(.)"], heads: {}, stop_checks: ["x"], not_covered: [], irreversible: false, kind: null, repo: null, pr: null,
        commands: [(range(if $n <= 6 then 29 else 2 end) | {cmd: $p[. % 9], after_step: null}), {cmd: "make other", after_step: null}]}}' | uf_files aid "$ur_wd/actions"
  for ((i = 1; i <= 800; i++)); do body+="## 🏗 HEF-$i — item $i [P$((i % 9))]"$'\n'"app: backend"$'\n\n'; done
  ur_col "$ur_w" TODO "$body"; ur_col "$ur_w" DOING ''; ur_col "$ur_w" BACKLOG ''; ur_col "$ur_w" DONE ''
}
uf_took() { # $1 a hooks folder, then a script and its arguments → UF_S, the seconds it takes; its output in $ur_t/took
  local s="$1/$2" TIMEFORMAT=%R; shift 2; UF_S="$({ time ur_run "$s" "$ur_w" "$@" >"$ur_t/took" 2>"$ur_t/err"; } 2>&1)"
}
uf_time() { # printed, never judged; with UR_OLD_HOOKS the old hooks on the same ledger too, and the two answers compared
  local cfg="$ur_w/.claude/project-status.json" h d l b; uf_large
  cp "$cfg" "$ur_t/cfg.bak"; jq --argjson g "$UF_GRANT" '.orchestrate.autonomy = $g' "$ur_t/cfg.bak" > "$cfg"; ur_grant || ur_red "the fixture's grant must pass"
  for h in "$REPO/hooks" ${UR_OLD_HOOKS:+"$UR_OLD_HOOKS"}; do
    uf_took "$h" ledger.sh decisions --json; d="$UF_S"; ur_is "50 decisions on the large ledger" '(.decisions | length) == 50 and .problems == []' "$(cat "$ur_t/took")"
    uf_took "$h" ledger.sh list; l="$UF_S"
    uf_took "$h" status-board.sh --json; b="$UF_S"; ur_is "800 items on the large board" '(.items | length) == 800' "$(cat "$ur_t/took")"
    printf '  SC-001: 800 entries, 900 actions, 50 rows%s: decisions --json %s s (target 3), status-board.sh --json %s s (target 4), ledger.sh list %s s; load %s (measured, not gating)\n' \
      "$([ "$h" = "$REPO/hooks" ] || echo ', old hooks')" "$d" "$b" "$l" "$(uptime | sed 's/.*average[s]*: *//')"
  done
  [ -z "${UR_OLD_HOOKS:-}" ] || { ur_dec >/dev/null; ur_dec --commands >/dev/null; ur_sb "$ur_w" --json >/dev/null 2>&1; }
  mv "$ur_t/cfg.bak" "$cfg"; ur_clean
}
uf_compared; uf_time
[ "$x_fail" -eq 0 ] && ok "the comparison notes a changed label, and both reads answer whole on 800 entries, 900 actions and 50 rows (fast-json-reads/FR-004, FR-008)"
