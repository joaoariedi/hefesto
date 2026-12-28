#!/bin/bash
# Scratch generator used while planning HEF-94: $1 an empty folder -> $1/w (a repository) and its ledger under $1/home.
set -eu
t="$(cd "$1" && pwd -P)"; export HOME="$t/home"; mkdir -p "$HOME" "$t/w"; cd "$t/w"
git init -q -b main . ; git -c user.email=t@t -c user.name=t commit -q --allow-empty -m init
mkdir -p .claude tasks .specify/specs/s1
printf '%s\n' '{"source":"tasks-repo","root":"tasks","orchestrate":{"decider":"Ana","autonomy":{"reversible":["make read-logs"],"hosts":["app1"],"read_paths":["/var/log"]},"lanes":{"orchestrator":"o","plan":"p","build":["b"],"deploy":"d"}}}' > .claude/project-status.json
for c in TODO DOING DONE BACKLOG; do printf '# %s\n' "$c" > "tasks/$c.md"; done
printf '# S\n\n## Overview\nA plan.\n\nNEEDS CLARIFICATION: which? {kind: 2}\n' > .specify/specs/s1/spec.md
d="$(bash "$2/ledger.sh" dir)"; mkdir -p "$d/actions"
jq -nc 'range(1; 801) | . as $n | {id: "HEF-\($n)", item_kind: "feature", phase: "merged", owner: null, worktree: null, branch: "b\($n)", spec_dir: ".specify/specs/s1",
  pr: {url: "https://github.com/acme/app/pull/\($n)"}, blocked_on: null, runs: [range(6) | {role: "implement", exit: 0, note: ("note " * 40)}],
  verdicts: [range(4) | {gate: "review", verdict: "PASS", evidence: ("ev " * 60)}], attempts: 0, budget: {usd_cap: null, usd_spent: 1}}
  | if $n <= 25 then .blocked_on = {kind: (["human:clarify", "human:plan-approval", "human:merge", "ci", "conflict"][$n % 5]), since: "2026-12-02T00:00:00Z", question_path: null} | .phase = "spec" else . end' \
  | while IFS= read -r l; do i="${l#*\"id\":\"}"; printf '%s\n' "$l" > "$d/${i%%\"*}.json"; done
jq -nc 'range(1; 901) | . as $n | {aid: "HEF-\($n % 800 + 1)-A\($n)", entry: "HEF-\($n % 800 + 1)", to: "d", author: "orchestrator", at: "2026-12-03T00:00:00Z", status: (if $n <= 20 then "pending" elif $n <= 25 then "stopped" else "done" end),
  steps_done: [], outcome: null, sha256: ("abcdef0123456789" * 4), scope: {title: "read", steps: [range(10) | "step text number \(.)"], heads: {}, stop_checks: ["x"], not_covered: [], irreversible: false, kind: null, repo: null, pr: null,
  commands: [range(if $n % 4 == 0 then 30 else 3 end) | {cmd: (["make read-logs", "ssh app1 journalctl -u web -n 50 --no-pager", "cat /var/log/app/x.log", "docker ps -a"][. % 4]), after_step: null}]}}' \
  | while IFS= read -r l; do i="${l#*\"aid\":\"}"; printf '%s\n' "$l" > "$d/actions/${i%%\"*}.json"; done
printf '%s\n' "$d"
