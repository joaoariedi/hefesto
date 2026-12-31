# TODO

Items the orchestrator may claim (`/hef.orchestrate`). One heading per item: `## <ID> — title`,
then the body a worker receives as **data** (delimited and comment-stripped by
`status-board.sh --item`). Move a heading to DOING.md by hand only when a human is working on it;
the ledger, not this file, records what a session owns.

## HEF-1 — /hef.tasks accepts the light path without plan.md

`/hef.tasks` refuses to run when `plan.md` is missing, while `/hef.agent`'s light route says to
skip the plan. Found 2026-09-25 while building `/hef.status`; a throwaway plan was written to
unblock. Make the command accept the light path: when `spec.md` exists and `plan.md` does not,
generate tasks from the spec alone and say so in the tasks.md header. Keep the full path unchanged.
Add a smoke check: a spec dir with spec.md and no plan.md must not be rejected by the pre-flight
helper the command uses.

## HEF-2 — implement-phase-test-guard false positives on heredocs

`hooks/implement-phase-test-guard.sh` blocked a Bash command that *wrote* tests because its scan of
the command text saw `rm` tokens and the word `spec` inside a heredoc, and its `basename` call
chokes on tokens beginning with `---`. Both are false positives; the Edit-tool path is unaffected.
Fix both, keep every existing guard case green, and add the two false-positive commands as
fixtures that must pass. Mutation-check: reintroduce the token scan on heredoc bodies and confirm
the new fixtures go red.

## HEF-3 — namespace FR ids per spec in req-coverage

`FR-NNN` ids collide across specs: a test citing `FR-004` counts for every spec that declares an
`FR-004`. `speckit-helper.sh req-coverage` should scope citations to the spec that declares them,
for example by accepting `FR-004` only from tests under a path the spec names or by a
`<spec>/FR-004` form. Decide the form, document it in `docs/sdd.md`, update the smoke fixture that
covers `req-coverage --all` and `ELSEWHERE`, and keep the existing specs' coverage green.

## HEF-16 — publish_commit: commit board writes in an external board repo

Deferred from HEF-14 (plan review 2026-10-05). `ledger.sh publish` on an external board marks the
heading in the board repo's file; committing it is still the person's. An opt-in
`orchestrate.publish_commit` needs five guards first:
- refuse when the column file is dirty before `--mark` (a commit would sweep a person's edits);
- refuse during a merge or rebase in the board repo;
- take the absolute path from `--mark`, and refuse a column outside the board repo;
- commit before recording `published`, so a failed commit is retried;
- state the branch expectation (a board repo may push straight to main).

## HEF-17 — /hef.implement accepts the light path (tasks.md without plan.md)

Follow-up deferred from HEF-1 (plan review 2026-11-06). `/hefesto:hef.tasks` now runs on the light
path (spec.md and no plan.md, HEF-1), but `commands/hef.implement.md` still states that `plan.md`
is required (lines 43 and 53), although its `check-artifacts` pre-flight already tolerates
`plan.md: MISSING`. Make implement accept a missing plan when `tasks.md` carries the light-path
header line HEF-1 writes: that line's consumer is this command. Keep the full path unchanged, and
add a smoke check that a spec dir with spec.md, tasks.md and no plan.md is not rejected.

## HEF-18 — documentation restructure: a short README front door, one start-here path, per-OS install pages, contributing

Requested by the owner in the orchestrator lane (2026-11-07). The 9.3.0 docs pass (PR #177) fixed command
spelling and made the quick start step-by-step, but the docs are still a reference, not a front door:
README.md is 415 lines of edge cases; install, setup and use are spread over README.md, docs/quickstart.md,
docs/install.md and SETUP.md with no single "start here"; there is no contributing guide; OS differences
are scattered sentences; the single-lane versus four-lane choice appears only as a small table.

Make the documentation easy to understand in this order: what the project is, how to install, how to set
up, how to use it, how to contribute.
- README.md becomes a short front door, under about 150 lines: what it is, install in one command, setup,
  first use, the two approaches (single lane and four or more lanes) and how to decide between them,
  contribute, and links. Details move to docs/.
- One install page per OS: Linux, macOS, and Windows via WSL (the Windows page says WSL is required and
  hands over to the Linux steps). The quick install steps live there, not repeated elsewhere.
- One contributing guide (CONTRIBUTING.md or docs/contributing.md): how to run the smoke suite, the
  commit and PR conventions this repo already uses, how a change is reviewed.
- Reconcile the overlap between docs/quickstart.md, docs/install.md and SETUP.md so each has one job and
  points to the others; keep SETUP.md working as the file Claude follows.
- Keep the Portuguese quick start in step with the English one.
Keep every command spelled `/hefesto:hef.<name>` and every statement checked against the code (the smoke
guards for doc counts and command spelling must stay green).

## HEF-19 — the spend cap defaults to open; a cap is opt-in

Requested by the owner (2026-11-07). `hooks/session-launch.sh` reads `orchestrate.usd_cap // 20` and
`orchestrate.daily_usd_cap // 100`, so a project that sets no cap is capped at 20 USD per session and
refuses a launch once today's spend plus one session cap passes 100. The owner wants the default open:
no per-session or daily limit unless the project sets one. Make a missing or null `usd_cap` mean no
`--max-budget-usd` and no daily check; a set value keeps today's behaviour. Update the orchestrate
guide text, docs/install.md, the status-board init defaults, and the smoke fixtures that cover the cap
refusal and the budget block.

## HEF-20 — a worker that cannot emit its structured outcome loses the item's block

Observed 2026-11-07 on HEF-18's plan run (session f3f1e392, 53 turns, 8.28 USD). The planner did all
its work — spec, research, plan and a saved plan-review.md committed on the item's branch, a second
REVISE_PLAN reached — then `claude -p` ended with `subtype: error_max_structured_output_retries`,
`stop_reason: tool_use`, `is_error: true`. `session-launch.sh` saw "no structured_output in the result",
exited 1, and recorded only a failed run: the entry stayed in phase `intake` with `worktree`, `spec_dir`
and `blocked_on` all null, and the orchestrator learned nothing of the review or the question. The
person had to repair the entry by hand (`ledger.sh record --worktree --branch --spec-dir`, then `block`).
Make the launcher fall back when the outcome is missing or malformed: record the worktree and branch it
created, detect the spec folder and any committed `plan-review.md` or question text on the branch, and
block the item `human:plan-review` (or `stall` when nothing usable is on disk) with a question file that
quotes the run's last `says:` lines as data. Keep the raw `result.json` beside the run for the person.
Add a smoke fixture with a fake `claude` that returns this error shape; mutation: drop the fallback → red.

## HEF-21 — the planner works through plan-review rounds on its own; a person sees design questions and the final approval

Owner decision 2026-11-07, after one session asked five "apply the review's edits and re-review once" forms.
Today `session-launch.sh` (lanes-v3 FR-014, `:495`) and the planner prompt stop at the second REVISE_PLAN and
block `human:plan-review`; every such round this session was, in the reviewer's own words, plan edits with no
product decision. Change the loop: apply each round's changes and run the fresh-context review again until
APPROVE, up to a hard cap of 5 rounds (`orchestrate.plan_review_rounds`, default 5). Stop early and block
`human:plan-review` only when a round's finding needs a product or design decision (the reviewer marks it so, or
the planner cannot decide it from the code and the item); at the cap, block with the review log and the open
findings. A person's revision request still comes back as today. Log every round in `plan-review.md` beside
the plan. Smoke: a fake reviewer returning REVISE_PLAN ×3 then APPROVE reaches tasks with no block; one
returning a design question blocks on round 1; one never approving blocks at round 5. Mutation each.

## HEF-22 — the setup configures the forge once; infrastructure failures are a stall with the fix, not an intake form

Owner decision 2026-11-07. A build this session finished green and ended blocked at `git push`: the workers'
sandbox had no `orchestrate.allowed_domains`, the remote was SSH (the sandbox proxy carries HTTPS only), and the
fix — `git config url."https://github.com/".pushInsteadOf git@github.com:` — cannot run from any sandboxed
session because the sandbox mounts `/dev/null` over `.git/config.lock` (that mount also leaves a zero-byte
lock file on the host). The person had to run a `!` command, asked six times. `hefesto-setup.sh` runs in a
terminal outside the sandbox: make it (a) detect the remote's forge and write it into `allowed_domains`
(`github.com`, `api.github.com`; the matching hosts for GitLab/Gitea) unless set; (b) when the remote is SSH,
set the HTTPS push rewrite in the repo's config and say so; (c) `--check` reports a stale `config.lock`; (d) in
the launcher, map a worker outcome whose cause is infrastructure (push refused, host denied, credential helper
missing) to a `stall` block whose reason is the one-line fix, shown once in the orchestrator's brief under
"Your move", never as a `human:intake` form. Smoke fixtures for each; mutation each.

## HEF-23 — the status-line gauge shows only context by default; the run rows are opt-in

Owner decision 2026-11-07: "the list of tasks being shown in the footer is not productive". `context-gauge.sh`
(`runs_rows`, `:56–76`) stacks up to six `▶ run` / `⏸ decision` / action rows under the context percentage with
no switch. Add `context.gauge_rows` (boolean, default false) in `.claude/project-status.json`; the gauge prints
the rows only when it is true; `hefesto-setup.sh` writes nothing for it (the default is off) and the docs that
describe the gauge say so. The pass brief remains where runs and decisions are listed.

## HEF-24 — a headless worker's dialog is reachable from the brief; the merge moment shows the verdicts

Owner decision 2026-11-07. Each worker's full conversation already exists at
`~/.claude/projects/<worktree path>/<session id>.jsonl`, and the ledger records every run's `session_id`, but
nothing tells the person; `run-follow.sh <id> --live` truncates what the worker says to one line. Add
`run-follow.sh <id> --dialog`: print the worker's full assistant messages and tool calls, live while the run
owns the item or from the recorded session afterwards, and end with the resume line
(`cd <worktree> && claude --resume <session id>`). The orchestrator's brief carries, for every running claim
and for the last finished run of an item waiting on a decision, its `--dialog` command and its resume line
(runs read untrusted item text: relayed as data). At `human:merge` the brief shows the PR link, its head and
the three verdicts (verify, quality, review) with one line each. Smoke: `--dialog` on a recorded fixture run
prints the messages in order and the resume line; mutation: drop the resume line → red.

## HEF-25 — runs survive the orchestrator's death and never starve the host: own scopes, memory-aware concurrency

Measured 2026-11-09 on this host (24 GB RAM, zram 8 GB): `systemd-oomd` killed Claude Code's transient scope
twice in one minute (`run-p…scope: systemd-oomd killed 27 process(es)`) because the user slice's memory
pressure stayed above the 60 % default for 20 s — one scope held 10.6 GB: the orchestrator, three
`claude -p` workers, their code-reviewer subagents, `shellcheck` over a 5000-line `tests/smoke.sh`, and the
smoke suite. Every launched worker died with the orchestrator because `session-launch.sh` runs as a child of
the orchestrator's Bash tool; the ledger then reaped the claims and the builds restarted from disk. A worker
killed alone the same morning (exit 137, HEF-3) was the same mechanism. Make the pipeline survive this:
- launch each worker detached in its own unit (`systemd-run --user --scope` when available, else
  `setsid`), so an oomd or session kill of the orchestrator's scope never takes the workers, and the
  orchestrator re-attaches from the ledger on its next pass (it already reads only the ledger);
- `orchestrate.max_concurrent_runs` (default 2): a launch past it is refused as busy, like the stage limits;
- before a launch, read `MemAvailable` and `/proc/pressure/memory`; refuse (as busy, retry on the next pass)
  when available memory is under `orchestrate.min_free_mb` (default 4096) or `some avg60` is over 50;
- the quality and verify steps run `shellcheck` only on the changed hunks' files under a `ulimit -v` and skip
  files over 3000 lines with a one-line note (the smoke suite's own shellcheck guard covers them);
- `hefesto-setup.sh --check` reports when `systemd-oomd` is active with the default 60 % limit on the user
  slice and prints the drop-in or `systemctl disable --now systemd-oomd` the person may choose.
Smoke: a fake `systemd-run`/`setsid` records the detach; a fixture with low MemAvailable refuses; the
concurrency cap refuses the third launch; mutation each.

## HEF-26 — the PR's head branch and the worktree's branch must agree; the babysitter must not stop on the name

Measured 2026-11-09 on PR #192: the implement worker (through `/hefesto:hef.pr` / review-coordinator) pushed the
worktree `worktree-HEF-18` as `docs/front-door`, so the ledger's `branch`, the worktree's checkout and the PR's
`headRefName` disagreed. When the PR later conflicted with main, the deploy babysitter stopped at
`pr-watch.sh resolve <n> --local` ("the local checkout is on 'worktree-HEF-18', the PR head is
'docs/front-door'") and nothing was resolved; the worktree's git dir is read-only inside every sandbox, so the
person had to switch the branch by hand. Fix both ends: (a) a launched worker pushes the branch it is on —
`/hefesto:hef.pr` and review-coordinator never rename on push when `HEFESTO_WORKER` is set (the semantic name
is the PR title's job); (b) when a PR exists, `session-launch.sh` records the PR's head ref from the forge and
`--prepare`/the deploy launch `git switch` the worktree onto that branch outside the sandbox before the
babysitter runs, or refuse with the exact command; (c) `ledger.sh branches`/`where` read the PR head, not the
worktree name. Smoke: a fixture PR whose head differs from the worktree branch is switched before babysit;
a worker push with a rename is refused; mutation each.

## HEF-27 — a permission dialog only for a person's signature; the ledger's mechanics never ask

Measured 2026-11-09 on a four-lane production board (16 days of transcripts): its settings held 408 `ask`
rules and 434 `allow` rules, in several path spellings (plugin cache per profile, the clone, `bash <path>`).
The ask set covered `ledger.sh claim`, `record`, `advance`, `handoff`, `block` and `release` — commands every
lane pass runs — beside the real signatures. Each one is a dialog; the person counted about 100 interactions
from RFC to a staging deploy where 8.0 took 3 to 5. Make the rule: a dialog exists only for the commands that
record a person's decision — `unblock --reviewed-by-human`, `unblock --merge-sha`, `approve`, `answer`,
`revise`, `record --body-file|--body-from-board`, `drop`, `fold`, `supersede`, `reopen`, `op close|drop` — and
`ledger.sh` itself refuses those from a worker or a stage lane, as today. Every other subcommand is `allow`.
Rewrite `hefesto-setup.sh`: write one canonical spelling per rule, strip the duplicates and the mechanics it or
an earlier version wrote, and let `--check` report any ask rule outside the signature set as the defect it is.
The `--prepare` path runs `claim` and `record` itself, outside the sandbox, so a lane never sees those dialogs.
Smoke: a settings file with the 408-rule shape is reduced to the signature set and one spelling; a mechanics
ask rule makes `--check` fail; mutation each.

## HEF-28 — standing read-only grants for operations work; an action only for a write

Owner decision 2026-11-09. Since 9.0 every command that leaves the sandbox needs an approved action, so one
incident on the measured board became five forms in a row — "read 2", "read 3", "proxy read", "pg alert",
"outage read" — each a scope the person approved before the deployer could run `ssh host 'systemctl status …'`.
Add grants: `ledger.sh grant new --to <lane> --hosts <h,…> --commands-file <f> --read-only` drafts a standing,
revocable grant (title, hosts, command patterns, `read_only: true`, no expiry or `--until`); the person approves
it once in the orchestrator with the hash, as an action is approved today; `lane-guard.sh` lets a command that
matches an approved grant's host and pattern run with no dialog while the grant is open; `ledger.sh grant
list|revoke` manage them; `--check` lists the open grants. The pattern set for `read_only` is a fixed allowlist
of read verbs (status, logs, journalctl, ps, df, free, cat of named paths, docker ps/logs/inspect, kubectl get,
curl -I, dig) — a pattern outside it is refused at `grant new`. Writes and irreversible steps keep the action
flow unchanged. Smoke: a granted read runs without a dialog, a write under the same grant is denied, a revoked
grant denies, a pattern with `rm`/`restart`/`apply` is refused at creation; mutation each.

## HEF-29 — doorbells are one line, machine-shaped, and coalesced; a lane never chats

Measured 2026-11-09 on the same board: 3,168 `SendMessage` calls in 16 days, up to 316 a day, 963 of them to
the orchestrator, most in free prose ("deployer-N is done: cube_ui#N is merged", "please refresh #N next", "From
the orchestrator, after your context compaction …"). Each message is a pass in the receiver and a visible turn
in its pane. Enforce the protocol the guide already states: a PreToolUse hook on `SendMessage` in a set-up
project accepts only `<sender>: <stage> pass`, `<sender>: action <aid>`, `<sender>: directive <id>`, `<sender>:
done launched|action|idle <x>` and the `<sender>: done <stage> <id>` of an interactive lane, and denies anything
else with the grammar in the reason. Coalesce: a lane rings the orchestrator at most once per pass, and not at
all when the ledger has not changed since its last ring (`ledger.sh changed-since <lane>`); the orchestrator rings
a stage once per pass. Everything a lane wants to say goes in the ledger (`note`, the outcome), where the next
pass reads it. Smoke: a prose message is denied, each grammar line is accepted, a second ring with an unchanged
ledger is suppressed; mutation each.

## HEF-30 — `merge_by: auto` for the integration branch; merges and trains batched in one form; the decider remembered

Owner decision 2026-11-09. On the measured board every PR was a `human:merge` form plus an approve dialog
(`merge_by: lane`), and a train cut asked once per repository. (a) `merge_by: auto`: when the four gates
(verify, review, quality, scan) are PASS, CI is green, `orchestrate.merge.checks` pass and the PR targets the
integration branch (`branches.integration`, never a protected or environment branch), the deployer merges it
with no form, records `merged` and says so in the brief; a red check or a conflict goes to the babysitter as
today. Promotions to environments stay human trains. (b) In `merge_by: lane` or `person`, the orchestrator asks
one multi-select form per pass listing every mergeable PR (link, head, verdicts), not one form per PR; one train
form covers all its repositories. (c) `orchestrate.decider` in `.claude/project-status.json` (written by setup
from `git config user.name`) is the `--by` name: the "which name records your decisions" question is never asked
when it is set. Smoke: a PR with four PASS gates on the integration branch merges without a block; the same PR
against an environment branch blocks `human:merge`; a failing merge check blocks `ci`; the decider is read from
config; mutation each.

## HEF-31 — a PR that conflicts with its base is merged forward by the build stage; a person sees only a judgment call

Measured 2026-11-09 on PR #192: two sibling PRs merged first, the PR became CONFLICTING, and the deploy babysitter
did exactly what it should — read the state and block the entry `conflict` — but no stage then resolves it: the
Retry form sends it back to the same babysitter, which blocks it again. The person had to be asked, and the
only tool left was a hand directive to an implement worker. Make the conflict a build-stage job: when
`pr-watch.sh state` says CONFLICTING (or `mergeStateStatus: BEHIND` with required up-to-date branches), the
entry goes to phase `implement` with a generated directive — fetch the base, merge it into the PR branch in the
worktree, resolve, run the project's test command through `lane-build.sh`, push to the same branch — and the
verifier re-runs its gates on the new head. The worker resolves mechanically where one side is unchanged or
the change is a count/version the suite computes; when both sides changed the same lines with intent, it stops
with the two hunks as a `human:clarify` question, never a guess. `merge_by: auto` (HEF-30) depends on this: a
PR that cannot be merged forward is not mergeable. Smoke: a fixture PR behind its base is merged forward and
re-verified without a form; a true two-sided edit stops with a question; mutation each.

## HEF-32 — decisions per item is a ledger metric; the status brief shows it; a rise is visible before a person feels it

Owner need 2026-11-09: "we need to be sure that only the main decision is being pushed to the user" and a way to
"see if the workflow is fluid again" after 9.4.0. Today the only way to know was a one-off script over 16 days
of transcripts (146 forms, 217 questions, 3,168 doorbells on one board). Make it a first-class number: every
form the orchestrator asks is recorded on the entry it concerns (`ledger.sh asked <id> --kind <block kind|
lifecycle|action> --questions N`, called by the orchestrator right after a form; an action approval and a
directive already leave records). `ledger.sh metrics` gains `decisions`: per item (forms, questions, approvals,
directives), the median and the worst item of the last 7 and 30 days, and the split by kind (plan approval,
merge, design question, retry, budget, intake, lifecycle). `/hefesto:hef.status` prints one line: "decisions per
item (7d): median N, worst <id> N — target ≤ 5 from RFC to the first environment", with the kinds that exceed
their share. `orchestrate.decisions_target` (default 5) turns the line red when the median passes it. Smoke: a
fixture ledger with known forms yields the exact counts; mutation: drop one kind from the split → red.

## HEF-33 — the orchestrator pass fits a context budget: summaries instead of ledger JSON, one register per new id, refusals remembered

GitHub issue #180 holds the full text (filed 2026-11-07 from a four-lane production board; registered on the owner's
decision 2026-11-09, 9.6 backlog). One orchestrator pass is 13 tool calls before any decision and every doorbell
starts a full pass; `ledger.sh list` returned 404.8 KB of JSON for ~200 entries, `list --phase queued` 37.6 KB,
`list --today` 42.3 KB for one number, `status-board.sh --detailed` 115 lines every pass; routing refusals repeat
on every pass because nothing records them. Make the pass cheap: `ledger.sh list` prints one line per entry by
default (`--json` for the full form); `list --today` prints the sum; `ledger.sh pass-state` returns the whole
pre-flight in one call (board mode, active, blocked, pending actions, next per stage, unregistered todo ids);
`register` records a routing refusal on the entry (`refused: <reason>`) and `next` skips it until the item text
changes; the guide's pre-flight shrinks to that one call plus `status-board.sh --list todo` and `ListAgents`.
Smoke: a 200-entry fixture ledger keeps the pass output under 8 KB; a refused registration is not retried.

## HEF-34 — `ledger next` never returns an entry `--prepare` refuses; refs outside the kanban columns are rejected at register

GitHub issue #181 holds the full text (filed 2026-11-07; registered 2026-11-09, 9.6 backlog). `register` accepted
`--ref initiatives/sec-posture.md#BKP-GIT-MIRROR` and `messages/po/…txt#…`; `next --stage plan` dispatched them;
`--prepare` refused ("no such item in TODO.md, DOING.md, BACKLOG.md or DONE.md"); nothing recorded the refusal, so
the same entry wedged the stage head on every pass and the person had to drop items to unwedge it. Fix: `register`
refuses a ref outside the board's column files (one line, naming the ref and the columns); `next` skips an entry whose
last run or prepare was refused (`refused_at`, cleared when the item text changes or a person `unblock`s it); the
launcher records a prepare refusal on the entry. Smoke: an out-of-column ref is refused at register; a recorded
prepare refusal is skipped by `next`; mutation each.

## HEF-35 — epics with per-repo children: the parent is never re-planned after its children shipped; repo detection reads only `repo:` lines

GitHub issue #182 holds the full text (filed 2026-11-07; registered 2026-11-09, 9.6 backlog). A parent heading
`ID` with children `ID-OPS`, `ID-UI`, `ID-FLEET` sharing its `source.ref` was dispatched to the planner after its
children were merged and released (6 minutes to conclude "nothing to plan"); and `status-board --item-repo` read
prose words (`?`, `a`, `and`, `are`, `come`) as repository names and refused the epic on every pass. Fix: an entry
whose `source.ref` is shared by child entries is a parent — `next` never dispatches it, its phase follows its
children (all merged → merged, all released → released), and `status-board --detailed` shows it as an epic with
the children's states; repo detection accepts only an explicit `repo:` line or a `repos:` list, never prose, and an
item naming several repos is registered as a parent whose children the orchestrator creates (`ID-<REPO>`) from a
form. Smoke: a parent with released children is not returned by `next`; prose never yields a repo name.

## HEF-36 — `route: action`: an item that is a host operation or physical work is drafted and closed from the orchestrator, never built

GitHub issue #183 holds the full text (filed 2026-11-07; registered 2026-11-09, 9.6 backlog). Two of the first three
items a build stage dispatched were not code: a host `rmdir` and a physical cooling fault. Each cost a builder claim,
a worktree, a `human:clarify` block, a form and a hand-written lane-action scope, and afterwards the item had no
phase to land in (the lifecycle is plan → build → PR → merge → deploy). Add `route: action` (`item_kind: operation`),
set at register from an explicit `owner: deployer` / `kind: operation` line or by a form: the orchestrator drafts the
lane action from the item (`ledger.sh request <id> --to <deployer> --from-item`), the person approves it as today,
the lane carries it out, and `action done` moves the item to a terminal `done` phase with the evidence file as its
record; `next --stage build` never returns an action-route item. Smoke: an `owner: deployer` item is never claimed
by a builder; `action done` closes it; mutation each.

## HEF-37 — an interactive implement or verify finish that blocks on a question writes the question file, like the plan finish does

GitHub issue #184 holds the full text (filed 2026-11-07; registered 2026-11-09, 9.6 backlog). Two interactive
builder finishes recorded `blocked human:clarify` with `question_path: null`; `ledger.sh questions <id>` exited 1
("no open question found … read the item's folder"); the only copy of the question was `outcome-<id>.json` in the
builder session's scratchpad, which the orchestrator had to find with `find -newermt`. The plan finish writes
`<ledger>/<id>.question-<n>.md` and sets `question_path`; the implement and verify finishes must do the same from
the outcome's `summary`/`question` field, for a `fix`-route item with no folder too. Also: `ledger.sh note <id>` is
refused for the orchestrator by the lane guard, so it cannot read a lane's note to brief the person — allow a
read-only `note --show` from the orchestrator. Smoke: an implement finish with `blocked` writes the question file
and `questions` prints it; mutation: drop the write → red.

## HEF-38 — lanes register a live session ref the orchestrator rings; a duplicate lane name is reported and resolved, not silently dead

GitHub issue #185 holds the full text (filed 2026-11-07; registered 2026-11-09, 9.6 backlog). After a restart,
`ListAgents` showed two live sessions with one builder lane name (one from before the restart) plus a stale
orchestrator from an older era; the rule "two with the same name → do not ring" made the third builder slot dead
until a person found the right terminal, and `hefesto-setup.sh --check` said `setup: ok`. Fix: a stage lane's first
pass runs `ledger.sh lane hello --name <name> --ref <ListAgents ref> --session <id>` and every pass refreshes a
heartbeat; `ledger.sh lanes --live` prints `{name: {ref, last_seen, busy}}`; the orchestrator rings `name [ref]`, the
newest live record wins, and a stale duplicate is named in the brief with its age and ref so the person closes the
right one; `--check` reports duplicates. Smoke: two records for one name → the newest is rung, the other named;
mutation each.

## HEF-39 — interactive lanes record their real cost and run the stage's tier

GitHub issue #186 holds the full text (filed 2026-11-07; registered 2026-11-09, 9.6 backlog). Every in-lane run is
recorded with `usd: 0`, so `list --today` sums to 0 after a morning of five interactive sessions, the brief's spend
line is false and the caps cannot fire; `tiers` applies to launched workers only, so the model policy (cheap
generation, expensive judgment) cannot be applied per stage in interactive mode. Fix: `--prepare` and `--finish`
read the session's cost (the session JSONL or the sessions registry) and record the delta as `usd` with
`source: session`; `--prepare` prints a `tier:` line from `orchestrate.tiers[role]` and the lane prompt says to run
`/model <tier>` before starting, or the setup emits the `claude --name … --model <alias>` lines for the lanes.
Smoke: a fixture session JSONL with known cost yields the delta; mutation: record 0 → red.

## HEF-40 — `ledger next` honours priority and lane affinity: board P-levels, column order, `owner:` lines; a next-up list

GitHub issue #187 holds the full text (filed 2026-11-07; registered 2026-11-09, 9.6 backlog). `next` handed out a
P3 host operation, a P2 physical item and a P4 fix before the release cut the handoff named first; the board's
P-levels, column order and the person's priority had no effect, and the only steering tools were `direct` and
`drop`. The build lanes are a flat list, so the fleet specialist could get an ops item. Fix: `register` reads
`priority: P<n>` or the heading's `P<n>` and the column position; `next` orders by priority, then column position,
then age; `ledger.sh prioritize <id> [--first]` pins a next-up order from the orchestrator (a form, or `/hefesto:hef.ship`);
`owner: <lane>` lines and an `orchestrate.lanes.build` map of `{name: [repos]}` give lane affinity so a lane is
offered only its repos' items. Smoke: a P1 below a P3 in the file is returned first; an item owned by one lane is
never offered to another; mutation each.

## HEF-41 — more than one planner per board; a planner lane may take a verify when planning is idle

GitHub issue #188 holds the full text (filed 2026-11-07; registered 2026-11-09, 9.6 backlog). On an external board
driving five repos with three builders, one `plan` lane serializes every plan (6–20 minutes each plus the approval
round trip) while 50 entries wait: the plan lane is the pipeline's throughput cap. Fix: `orchestrate.lanes.plan`
accepts a list and `orchestrate.max_planners` (default 1) is enforced by `claim` like builders; the orchestrator rings
each idle planner for one runnable item; with HEF-40's affinity a planner can be pinned to repos; `--stage plan`
with nothing to plan may take a `verify` for a finished build, the one stage that benefits from a different session
than the builder's. Smoke: two planner lanes plan two items at once; a third launch is refused as busy; mutation.

## HEF-42 — action scope templates for host operations and a pre-form scope lint; the lane guard honours shell quoting

GitHub issue #189 holds the full text (filed 2026-11-07; registered 2026-11-09, 9.6 backlog). Hand-written action
scopes of ~40 lines each (a remote `rmdir` of a path named `*`, an Alertmanager silence through `ssh host docker
exec …`) were approved and then stopped by the lane guard on quoting: a `find … -exec … ';'` step was refused as a
chain, parentheses inside a quoted `--title` as a subshell. Fix: `orchestrate.host_ops` templates (named host
procedures with placeholders, like deploy recipes) drafted with `ledger.sh request <id> --host-op <name>`; a scope
lint run before the form (`ledger.sh request --lint`): every step is one plain command matching a lane's unsandboxed
pattern, every step covered by `commands`, placeholders resolved; and the guard tokenizes with shell quoting rules so
a quoted `;`, `(` or `|` inside one argument is never read as a chain. Smoke: each quoting case passes the guard,
each real chain is still refused; a scope with an uncovered step fails the lint; mutation each.

## HEF-43 — tasks-repo boards close the loop: a DONE.md record on released, dropped, folded or superseded

GitHub issue #190 holds the full text (filed 2026-11-07; registered 2026-11-09, 9.6 backlog). The ledger holds the
only record of drops and releases; the board's TODO still lists them until a person writes DONE.md by hand, and the
board and the ledger drift apart within a day. Fix: `status-board.sh --publish <id>` for tasks-repo boards moves the
item's heading verbatim to the top of DONE.md's current section with a generated record line (`✅ <id> — released
<date> — <PRs> — <envs>`), or to the configured closed section with the ledger reason for dropped/folded/superseded —
a text move, never a rewrite of the item's text; the orchestrator pass runs it with `orchestrate.publish: true`;
HEF-16's `publish_commit` commits it on an external board. Smoke: a released fixture item moves to DONE.md with its
record; a dropped one carries its reason; the item text is byte-identical; mutation each.

## HEF-44 — the orchestrator files and comments on GitHub issues in repos outside the board with its own dialog, no deployer action

GitHub issue #191 holds the full text (filed 2026-11-07; registered 2026-11-09, 9.6 backlog). The person asked the
orchestrator to file issues in the framework's repository; eleven `gh issue create` calls were blocked by the lane
guard ("ask the orchestrator for an action"), the detour through a 13-step deployer action stopped at step 2 on a
quoting refusal, and the deployer lane has nothing to do with that repository. Fix: in the orchestrator lane, `gh
issue create|comment|edit` on a repository outside the board's `repos` map and `branches.protected` is allowed under
the person's own dialog (an ask rule, like the signatures), the same class as the already-allowed `gh pr create`;
`gh pr merge`, `gh release`, pushes and anything on a board repo keep the action route. Smoke: an issue write on a
foreign repo passes the guard in the orchestrator and is refused in a stage lane; a merge is refused everywhere;
mutation each.

## HEF-45 — acceptance tests from the spec with recorded red→green evidence; verify judges evidence, not citations

GitHub issue #201 holds the full text (from a workflow review, 2026-11-10). The spec's scenarios become executable
acceptance tests before implementation; each records red on the parent commit and green on the head in an
`evidence.json`; `req-coverage` counts an FR covered only with that evidence (`CITED-ONLY`, `NOT-RED` otherwise).

## HEF-46 — every fix proves red then green: the regression-test commit fails before the fix commit

GitHub issue #202 holds the full text. Bug, incident and vulnerability items on any route (including `/hefesto:hef.fix`)
land a test commit that fails, then the fix commit that makes it pass; `speckit-helper.sh red-green` checks both in a
throwaway worktree and verify fails a test that never reproduced the bug.

## HEF-47 — intake audit for issues and external PRs

GitHub issue #203 holds the full text. `/hefesto:hef.audit issue` separates observed behaviour from the reporter's
diagnosis and reproduces the failure in the sandbox before planning; `/hefesto:hef.audit pr` checks an external PR's
claims, executable bits, homoglyphs, unpinned actions, typosquats and semver; `merge_by: auto` never applies to an
external PR without an APPROVED audit.

## HEF-48 — PR bodies carry generated evidence; a merge is refused when the evidence head differs from the PR head

GitHub issue #204 holds the full text. `ledger.sh pr-evidence <id>` renders the verdicts, the head SHA and the coverage
matrix into a marked block of the PR body; the merge refuses stale evidence.

## HEF-49 — post-merge audit of the integrated branch after N merges and before every release cut

GitHub issue #205 holds the full text. Full suite on the integration head, a fresh review of `<last tag>..HEAD` for
interactions between merged items, and the security audit over the range; findings become board items; the release
cut waits for a current post-audit.

## HEF-50 — release derives its version from the changelog; tags only on green CI for the exact SHA; never moves a tag

GitHub issue #206 holds the full text.

## HEF-51 — dependency-bump fast path: one batched verification pass with a supply-chain floor

GitHub issue #207 holds the full text.

## HEF-52 — kaizen: worker-recorded pitfalls for the next worker; a retrospective that mines the ledger

GitHub issue #208 holds the full text. Measured cause: four workers rediscovered the same `HEFESTO_TRUSTED_TOP` leak
into the smoke suite, and three builds died to the same shellcheck memory spike, with no channel to tell the next one.

## HEF-53 — bounded items: done-when, verify, invariants and out-of-scope pinned before any worker starts

GitHub issue #209 holds the full text. A one-sentence item gets one bounds form (drafted, confirmed by the person); the
verifier runs `verify:`, checks `invariants:`, and fails a diff that touches `out-of-scope:`.

## HEF-54 — `record --item-kind` cannot downgrade an item's kind under merge_by auto (9.4.2)

Found by HEF-30's verify gate on 2026-11-13: the scan rated it MEDIUM and the reviewer listed it as a suggestion; it
did not block the merge. `ledger.sh record <id> --item-kind feature` (hooks/ledger.sh:697) is open to any session, so
an `incident` or `vulnerability` item can be re-labelled, and `automerge` then skips its kind gate. Done when: a kind
change from incident/vulnerability to a lighter kind is a person's signature (`--reviewed-by-human --by`) or the
launcher's, automerge reads the kind recorded at intake, and a smoke case forges the downgrade and gets no merge.

## HEF-55 — the macOS static guard refuses a `case` inside a command substitution

Found on PR #212 (HEF-22), 2026-11-15: a `case` inline in `x="$( … case … esac … )"` passed the suite's macOS
portability guard and shellcheck, then failed 187 smoke cases on macOS: /bin/bash 3.2 ends the substitution at the
case pattern's `)` ("syntax error near unexpected token `newline'"). Done when: the static guard flags a `case`
pattern inside `$(`…`)` in `hooks/*.sh` and `install.sh` (a function called from the substitution passes), with a
fixture that fails before and passes after, and a mutation of the guard caught.

## HEF-56 — follow-ups from the HEF-16 and HEF-31 reviews

Non-blocking findings the verify gates left open (2026-11-21/22). Merge-forward (HEF-31, PR #220): the
launcher still reads a stale pre-reopen forward row at `session-launch.sh:325` (reproduced with `--dry-run`),
outside `forward_open_row`; a branch name holding `<!--` makes the conflict block's reason unreadable in
`ledger.sh questions` (`ledger-lifecycle.sh:185`); a blocked forward run twice is not idempotent. Publish-commit
(HEF-16, PR #219): the `gpgsign` pin has no test or mutant (`ledger-publish.sh:78`); the rollback fails while an
`index.lock` is held (`:79`); the CHANGELOG and `docs/hooks.md:32` misdescribe the `--mark`/`--locate` mismatch
refusal; the one-minute stale-lock break could let two publishes in; no test for the "no marker" message or a failed
rollback. Done when: each is fixed or recorded as accepted, each fix with a test and a mutant caught.

## HEF-57 — a FAIL verdict goes back to the build stage with its findings (verify-fix loop)

Report 19, A1. Today a FAIL from the verify stage blocks the item on `verdict`; `unblock` clears the block, the phase
stays `verify`, and the builder never sees the findings — a person carries every round (16 rounds on HEF-22, HEF-25
and HEF-31). Wanted: on FAIL the item returns to the build stage with a brief generated from the verdicts' evidence
(as data, hashed, like the merge-forward brief), the builder fixes and hands back to verify, with no person in
between; `orchestrate.verify_rounds` (default 3) caps it, then one block a person reads. Done when: a fixture item
goes FAIL → fix → PASS with no person's command; the cap blocks with the open findings readable through
`ledger.sh questions`; a spec deviation or a finding the builder disputes becomes a person's question, not a round.

## HEF-58 — the code review finds every blocking defect in one round (finders by lens, a verifier)

Report 19, A2. In HEF-31 each of five verify rounds found blocking defects the round before had missed, and the
builder's own review approved the same code. `agents/code-reviewer.md` tells the reviewer to prefer fewer findings
and has no lens for state and lifecycle defects; the lenses exist only in `workflows/workflow.js`. Wanted: the verify
stage's review runs finders in parallel by lens (input and security, state and lifecycle, spec deviation, test
integrity), a verifier reproduces each finding before it counts, and one verdict lists every blocking finding; each
lens answers "none, checked X" when it finds nothing; one finder runs on another tier. Done when: replayed on the
commits verify rejected in HEF-22, HEF-25 and HEF-31, one round reports the defects those rounds found one by one
(an eval case per defect), and the round's cost is recorded beside it.

## HEF-59 — a deterministic driver chains build, tests, verify and fix in a single lane

Report 19, A4. In single-lane mode the chain is prose in `commands/hef.orchestrate.md`: a person started every heavy
run by hand (about 60 "script running" / "merged" messages for seven items), plan and verify failures retry without
a cap, and a killed launcher leaves its item claimed until the next `claim`. Wanted: one driver (a script, not model
prose) that launches the next run when the host has room (HEF-25's gate and cap), chains build → tier 1 → verify →
fix (HEF-57), reaps dead claims at the start of every pass, counts plan and verify attempts and stalls at 3, and
stops only at a block a person must clear. Done when: a fixture board item goes from `tasks` to `human:merge` with
no person's command; a killed run is reclaimed on the next pass; a busy host (exit 75) is retried, not dropped.

## HEF-60 — six reproduced defects in the shipped merge-forward (HEF-31)

Found 2026-11-26 by HEF-58's exhaustive review (five finders and a verifier) run on HEF-31's merged head (3b5bfb5) with
a real verify worker's tools and sandbox: all six blockers REPRODUCED by a verifier that did not write them. Shipped in
9.4.4 and 9.5.0. (1) `hooks/ledger-lifecycle.sh:254` — the forward cap is keyed on the case-sensitive PR URL; a lane
respells it with `ledger.sh record <id> --pr` and the count restarts, so a 4th forward moves with no `--past-cap`
signature (the round-2 fix normalised the tail, not the case). (2) `:212` — a `forward` refusal that never clears (the
PR-URL shape guard refusing a host with a port; swallowed by `forward_route`) leaves a conflicting `pr` entry
dispatchable forever, no block written. (3) `:181` — `forward_cmd` rewrites the entry from a snapshot taken before the
live `pr-watch.sh state` call, with no lock and no re-read: a claim landing during the call is erased. (4) `:187` — a
branch git accepts but with a character outside `[A-Za-z0-9._/-]` (e.g. `feat+x`) is blocked `conflict`, where FR-002
says it moves. (5) `tests/smoke-forward-routing.sh:77` — the PR-URL shape mutation check cannot fail (`… | grep -qF …
&& fw_survived` under `set -o pipefail`). (6) `tests/smoke-forward.sh:370` — the D13 "builder keeps its claim" mutation
check cannot fail: its fixture's claim is refused (the one implement slot is held). (7) From HEF-58's verify scan
(MEDIUM, defense in depth — the verify worker's OS sandbox already keeps the worktree read-only): `hooks/review-repro.sh`
leaves `$OLDPWD` set to the real worktree, so a recipe can `cd "$OLDPWD"` out of its scratch copy (fixed in HEF-58's
rework round 2 — verify it stays fixed). (8) From HEF-58's verify round 4: a test part that calls an undefined
function (`cr_t_finder_linecr_t_status: command not found`) leaves `tests/smoke.sh` green — two cited tests never ran
and tier 1 still reported 647 passed, 0 failed; a "command not found" (exit 127) inside any part must fail the suite.
Done when: each is fixed with a
test that fails before the fix and a mutant caught, and the two vacuous checks are shown to fail when their guard is
removed.

## HEF-61 — autonomy policy: the orchestrator decides everything but the person's four kinds of decision

Owner decision 2026-12-05; absorbs HEF-28. Measured on the production four-lane board over 10 days, 8 orchestrator
sessions in auto mode: about 2,250 interruptions of the person.
- **986 permission dialogs** on ledger signature forms: 547 `approve` (lane actions), 195 `unblock --merge-sha`,
  72 `answer`, 51 `unblock --reviewed-by-human`, 54 `reopen|revise|drop|fold|supersede` and 43 `op close|drop`.
- **1,259 form questions in 721 forms**: about 300 integration-branch merges, each asked twice (the merge, then
  "irreversible, confirm?"); 200 prod; 123 stg or train; 123 plans. The rest were routine check-ins ("builder0 is
  free, next item?").

That board now runs the shipped `merge_by: "auto"` and `plan_review: "agent"`; this item covers the rest.

**The person decides only these four kinds:**
1. **Architecture and security choices.** Always a form with the options and a recommendation. The planner raises
   every such choice as a question, so under `plan_review: "agent"` none is decided silently inside a plan.
2. **Task category (kind) and priority.**
3. **Promotions** to environment branches (stg, prod or main).
4. **Dangerous steps**: production actions, deletions and anything irreversible. A fixed list, plus whatever the
   orchestrator judges dangerous.

A message that has its own approval channel (a Telegram queue the person approves there) goes to that channel,
with no terminal form.

**The orchestrator decides everything else**, and records itself as the decider (`--by orchestrator`, never
`--reviewed-by-human`):
- **Reversible non-production lane actions**: reads, dry runs, e2e and test runs, dev rollouts. HEF-28's standing
  read-only grants fold in here.
- **Ledger bookkeeping**:
  - recording a merge with its evidence;
  - answering a question that is none of the four kinds;
  - `reopen`, `revise`, `drop`, `fold`, `supersede` and `op close` of work it owns;
  - re-hashing an item's body.

Setup moves those forms from `ask` to `allow`, and the four kinds keep their dialog. The policy lives in
`orchestrate.autonomy`. The four kinds are on by default. A project may add kinds, and may never silently remove
kind 3 or 4.

**Invariants:**
- Workers stay refused every decision form.
- The ledger records truthfully who decided each step, the orchestrator or the person.
- Every form the orchestrator asks names which of the four kinds it is.
- A step the orchestrator cannot classify is asked.

**Done when:**
- Replaying the measured mix on a fixture board asks only kinds 1–4.
- The four kinds' forms keep their dialog.
- A worker's decision attempt is refused.
- Every delegated form records `by: orchestrator`.

## HEF-62 — HEF-59 follow-ups: six reproduced findings shipped in the single-lane driver

Owner decision 2026-12-04: #235 was merged over its third verify. These six findings are on `main` and unreleased.

**Security (one class).** `hooks/lane-driver.sh` relays a ledger or launcher call's stderr raw in three places:
- `:79`, at start-up;
- `:182`, where `fail_add` strips only CR;
- `:232`, a ledger call failing mid-run.

A crafted value can forge a report line (`⏸ <id> · human:merge`). Fix the root cause: one sanitiser that every relay
goes through (control characters stripped, length cut, a fixed prefix), reusing `relay_err` and `cfg_q`. Patching
each spot is how this class came back in three review rounds.

**Tests:**
- FR-006 `busy_young` has no guard (`tests/smoke-lane-driver.sh:366`).
- The FR-001 `live_runs` clause (`hooks/lane-driver.sh:251`) is untested.
- The heartbeat case at `tests/smoke-lane-driver-security.sh:254` is untested.

**Done when:** each finding has a regression test that fails before the fix, and a mutant that is caught.

## HEF-63 — HEF-61 follow-ups: nine reproduced findings at the rework cap

Owner decision 2026-12-07: #237 was merged past its verdict, after 3 verify reworks. These nine findings are on
`main` and unreleased. Fix them before the next release.

**File safety (medium, first):**
- `hooks/session-launch.sh:374` appends a tail through a symlink.
- `hooks/spec-root-lib.sh:155` leaves a hard link in a planted folder.

For both: open with no link-following, write only to a regular file the launcher created, and remove the link it
made.

**Kind-1 question markup (high per the scan; A3 keeps kind 1 strict):**
- A `### CLR-n … {kind: 1}` heading reads as `delegable:answer` (`hooks/ledger-autonomy.sh:336`).
- A `<!-->` comment hides a kind-1 question (`:292`).

Fix the cause: one question-line parser shared by every reader, with kind 1 winning whenever the tag appears
anywhere on a question line or heading. Patching each markup is how this class kept coming back.

**Wrapper programs:** `hooks/ledger-autonomy-cmds.sh:24` checks only the first word. Walk every program position:
after `ssh <host>`, and after each wrapper's own options.

**Tests:** the four test-integrity gaps the round-3 verify named.

**Quality:** `questions_item` (`hooks/ledger-lanes.sh:124`) and two functions in `tests/smoke-signatures.sh` are
lizard bash misparses that the delta gate counts. Restructure them so lizard reads them correctly.

**Done when:** each finding has a regression test that fails before the fix, and a mutant that is caught.

## HEF-64 — the rest of HEF-61's and HEF-63's findings, and board text that hides its own tail

Owner decision 2026-12-09: #240 (HEF-63) is merged at its rework cap, and these findings are fixed after 9.7.0. This
text names the HTML-comment trick only in words. HEF-63's board text spelled it out, and hefesto's comment stripping
then removed everything after it, so the planner never saw six of the nine findings.

**Board text (new).** Item and RFC text is stripped of HTML comments before a planner reads it. An unclosed comment
opener therefore silently removes the rest of the item. `status-board.sh --item` and `ledger.sh register` and
`record` should warn when the stripped text differs from the raw text: name the line, and say how many characters
were removed.

**From HEF-61's last verify** (still open after #237 merged):
1. **Hidden kind-1 question.** A kind-1 question is hidden by an HTML comment opener written with the comment's
   closing characters run straight on (less-than, bang, two dashes, greater-than) in `hooks/ledger-autonomy.sh`
   (about line 292). Every reader of question lines should share one parser, and kind 1 wins whenever its tag
   appears on a question line or heading.
2. **Wrapper programs.** The check in `hooks/ledger-autonomy-cmds.sh` (about line 24) looks only at the first word.
   Walk every program position: after `ssh <host>`, and after each wrapper's own options.
3. **Four test-integrity findings** from that verify's review (HEF-61's ledger verdicts, 2026-12-07).
4. **Lizard misparses.** `questions_item` (`hooks/ledger-lanes.sh:124`) and two functions in
   `tests/smoke-signatures.sh` are bash misparses that the delta gate counts. Restructure them so lizard reads them
   correctly.

**From HEF-63's last verify** (rework 3, at the cap):
5. **The 8,000-byte cut.** In `plan_question_write` (`hooks/spec-root-lib.sh:151`) the cut can land inside a tag or
   a multibyte character. Cut at a line boundary under 8,000 bytes, and keep a kind tag whole.
6. **Leftover hard link.** `plan_link_new` (`hooks/spec-root-lib.sh:182`) checks for a folder at the name only after
   linking, so a planner that wins the race leaves a hard link in its worktree. Close the window, or remove the link
   whatever happens.
7. **Untested guards.** FR-004's two guards on the cross-filesystem stage copy (`hooks/spec-root-lib.sh:202`) have no
   tests.

**Done when:**
- each finding has a regression test that fails before the fix, and a mutant that is caught;
- the board warning is shown for an item whose stripped text differs from its raw text.

**Added 2026-12-12 — two findings left open on HEF-66 by the owner's decision** (`record <id> --repo`, merged past
its rework cap; both reproduced by the verifier):
- `refile_merge_actions` (`hooks/ledger-lifecycle.sh`) matches `.entry == $id` as typed. An id given in another
  letter case skips the entry's merge actions: the re-file exits 0 with the action still approved and its approval
  not consumed. Match the entry's stored id, or refuse an id that differs from it in case.
- A `request --merge` made without the entry's lock at the moment of a re-file survives it: the re-file exits 0, the
  new pending action carries the old repo in its scope, and `approve` accepts it. Take the same lock in `request`,
  or make `approve` and `take` refuse an action whose scope repo is not the entry's.
- Each fix needs its test and a mutant that is caught.

## HEF-65 — auto-merge per repo: a board with a main-only repo can still grant the others

Owner decision 2026-12-09. On an external board with several code repos, `ledger.sh merge-auto preview` refuses the
whole board as soon as one repo is not eligible (`hooks/ledger-automerge.sh:119`: "repo <name> is not eligible — the
integration branch is main"). The production board has five repos. Two of them (`ops`, `ui`) integrate into `dev`
below `stg` and `main`; three (`ps`, `fleet`, `security`) merge straight into `main`. So no grant can be signed, and
every merge into `dev` keeps asking the person, although those merges are exactly what `merge_by: "auto"` exists for.

**Change:**
- The preview and the grant cover the eligible repos.
- The preview lists every other repo as "merged by the person", with the reason.
- An entry on a repo outside the grant falls back to `human:merge`, as an ungranted repo does today.

The grant's sha pins the set of eligible repos, so making a repo eligible later, or dropping one, asks for the grant
again. When no repo is eligible, the preview still refuses, saying so.

**Unchanged:** a merge into `main`, an environment branch or a protected branch never auto-merges. On a main-only repo
that merge is a promotion, and promotions stay the person's (HEF-61, kind 3).

**Done when:**
- A fixture board with one eligible and one main-only repo previews and grants the eligible one, lists the other as
  merged by the person, and auto-merges only the eligible repo's PR.
- A change to the eligible set invalidates the grant.
- A board with no eligible repo still refuses.
- Each rule gets a mutant that is caught.

## HEF-66 — `ledger.sh record <id> --repo <name>`: re-file an entry registered under the wrong repo

Owner decision 2026-12-09, reported by a production orchestrator lane. On an external board an entry's repo is set
only at `init --repo` (`hooks/ledger.sh:32`), and `record` has no repo option (`:40`). One entry was registered under
repo `fleet`, but its PR lives in another repo of the board, `security`. As a result:
- `unblock <id> --merge-sha <sha>` checks the merge commit in the `fleet` clone and refuses ("merge commit … is not in
  this clone"), although the PR merged;
- the merge action's checks ran `-C <fleet>` for a `security` PR.

The entry stays on `human:merge`, and the only fix today would be a hand edit of the ledger, which the person's
settings deny (correctly).

**Change:**
- Add `ledger.sh record <id> --repo <name>`. `<name>` must be a key of the board's `repos` map, and on a board with no
  repo map it is refused.
- The command is **person-only** (`--reviewed-by-human --by <name>`, a dialog). Moving an entry to another repo
  changes where its merge evidence is checked, so a lane must not be able to redirect it.
- It is refused inside a worker.
- It records an event naming the old and new repo.
- It clears what was derived from the old repo (a recorded verified head, pinned merge actions), so nothing stale is
  checked against the new clone.
- `hefesto-setup.sh` puts the flag form in the ask set.

**Done when:**
- An entry filed under the wrong repo is re-filed with the signed form, and `unblock --merge-sha` then finds the merge
  in the right clone.
- An unknown repo name, the unsigned form, and a call from a worker are each refused.
- Each refusal and the derived-state reset has a mutant that is caught.

## HEF-67 — merge checks run against the PR's own tree, not the shared clone

Owner decision 2026-12-09, reported by a production orchestrator lane. `orchestrate.merge.checks` (for example
`changelog-check.sh -C {repo_path} placement --base origin/{base}`) runs in the repo's shared clone:
- When that clone was 255 commits behind `dev`, the check failed on `dev`'s own released heading.
- After a fast-forward it passed, but it compared `dev` with itself, so it never looked at the PR's change.

**Change:**
- Run each merge check in a worktree checked out at the PR's pinned head (the head the gates passed at), with
  `{repo_path}` pointing at that worktree.
- Remove the worktree afterwards on every path.
- A failure to create it is a refusal with the reason, never a pass.

**Done when:**
- A PR whose CHANGELOG edits a released section is refused by the placement check, although the shared clone is
  clean.
- A PR that only adds under `[Unreleased]` passes.
- A stale shared clone no longer fails a correct PR.
- Each rule has a mutant that is caught.

## HEF-68 — the commit hook's delta gates block a merge commit for files only the base changed

Owner decision 2026-12-09 (kind: bug, in 10.0.2), reported by a production orchestrator lane. The complexity and
file-length delta gates in `hooks/quality-before-commit.sh` (around `:193` and `:227`) compare each staged file with
`HEAD:$f`. During a merge commit (a PR branch merging its base), HEAD is the branch, so a file the base changed is
compared with the branch's old copy:
- A file already over the limits on the base counts as "made worse by this commit", although the branch never
  touched it.
- Seen twice in one day: a test file at "0 -> 3 functions over the limits", and a module at "543 lines of code (limit
  500; it had 457)", both the base's own.
- A merge that auto-commits (no conflict) never runs the hook, so the same base merge passes or fails depending on
  whether it conflicted.

**Change:**
- When `MERGE_HEAD` exists, a staged file identical to its `MERGE_HEAD` copy is never blocked by a delta gate.
- Any other file is compared with the worse of its two parents' copies, so a branch's own growth is still judged.
- Outside a merge, behaviour is unchanged.

**Done when:**
- A repo where the base has an over-limit file, and a branch merges the base: the merge commit passes.
- On that branch, a commit that grows the file is still blocked.
- A merge commit whose conflict resolution grows a file beyond both parents is blocked.
- Each rule has a mutant that is caught.

## HEF-69 — a worker gets only the environment it needs: the launcher builds the child environment from an allowlist

Owner decision 2026-12-11 (kind: security hardening; first of four fixes queued after 10.0.2). `hooks/session-launch.sh`
starts every worker with the launcher's whole environment. Whatever the orchestrator's shell holds — cloud
credentials, tokens for other tools, another profile's settings — is readable by a headless worker and by anything it
runs. An external harness reviewed on 2026-12-08 builds its child environment from an allowlist; hefesto does not.

**Change:**
- The launcher starts the worker (and the test suite it runs for verify) with an environment built from an allowlist:
  what the CLI needs to authenticate and run (`HOME`, `PATH`, locale, `TMPDIR`, the CLI's own configuration
  variables), the `HEFESTO_*` variables the launcher sets on purpose, and the names in a new
  `orchestrate.worker_env` list of the board config.
- A name in `orchestrate.worker_env` that looks like a secret holder is accepted, and the launch log says it was passed.
- The config key lives in the lane-writable config, so adding a name to it is a person's decision: the launcher reads
  the list only from the trusted top's config, as it does for the other launch settings.
- `docs/install.md` lists the default allowlist and how to add a name.

**Done when:**
- A variable set in the launcher's environment and not allowlisted is absent in the worker and in the suite it runs.
- A name added to `orchestrate.worker_env` is present.
- The CLI still authenticates under every supported login (stored login, API key variable, the Bedrock variables).
- Each rule has a mutant that is caught, and the checks live in a `*security*` test part.

## HEF-70 — a usage limit is a named stall with its reset time, never "no structured_output"

Owner decision 2026-12-11 (kind: bug; second of four). On 2026-12-09 the account hit a model tier's usage limit. Every
launch on that tier ended in about 2 seconds with no tokens spent, and the launcher reported
`no structured_output in the result (exit 1)` (`hooks/session-launch.sh:764`) with a truncated JSON dump. The result
event already carries `api_error_status: 429`, `api_error: usage_limit_reached` and a message naming the reset time.
Finding the cause took a hand-run probe; each retry counted as a failed attempt.

**Change:**
- When the result event reports a usage or rate limit, the launcher records a `stall` block with a cause
  `usage-limit`, the tier that was asked for, and the reset time when the message carries one. The reason goes
  through the plugin's fix table, like the other stall causes.
- Such a run does not count toward `attempts` or `role_attempts`, and records no spend.
- The stall's reason names the two ways out: wait for the reset, or set `orchestrate.tiers.<role>` to another tier.
- A worker whose pinned inner agent (the code reviewer) fell back to another tier because of the limit says so in its
  structured outcome, in a field the ledger records.

**Added 2026-12-12 (report 20, section 3.7):** every verdict records the model tier that produced it. The merge
moment and `ledger.sh show` flag a review whose tier is the builder's tier ("reviewer not independent"), as happens
when a limit forces verify onto another tier. Done when: a verdict made on the builder's tier is flagged at the
merge moment, and one made on another tier is not; a mutant for each.

**Done when:**
- A fake CLI that answers with the limit error produces a `stall` block naming the tier and the reset time, with
  `attempts` unchanged.
- Any other result with no structured outcome still fails as today.
- Each rule has a mutant that is caught.

## HEF-71 — a run records the checks it could not run, as data the merge moment shows

Owner decision 2026-12-11 (kind: improvement, honest gates; third of four). Headless builders are regularly refused
test runs, shellcheck, lizard, gitleaks and the mutant pass. They say so only in the prose summary ("Not run (blocked
in this session): …"), which is not stored on the entry. On HEF-67 the build shipped with the suite never run; the
suite, run later by hand, found a fixture defect and three lint findings. Nothing on the entry said the checks were
missing.

**Change:**
- The implement and verify outcome schemas gain `not_run`: a list of `{check, reason}` from a fixed set of check
  names (tests, lint, complexity, secrets, mutants, coverage, graph).
- The launcher stores the list on the run's row in the ledger.
- A build whose `not_run` holds `tests` does not skip verify's own tier-1 run, and the verify brief names what the
  builder could not run.
- The merge form, `ledger.sh show` and the status brief list what no run of the current head ever executed.

**Added 2026-12-12 (report 20, section 3.1):** the CLI's result already lists every call a headless worker was
refused, in its `permission_denials` field. The launcher stores, for each refused call, its tool's name and the names of
the checks its command belongs to, and no word of the command (owner's decision, 2026-12-30), on the run's row, and `not_run` is derived from it where a refused call is a check's command. The worker's own
account stays as a second source, never the only one. Done when: a fake result with two refused calls leaves both on
the run's row, and the merge moment names the check they belong to; a mutant for each.

**Done when:**
- A fake worker reporting `not_run: [tests]` leaves that on the run's row, and the merge moment lists it.
- A later run of the same head that did run the check clears it from the merge moment.
- An unknown check name is refused with the allowed set.
- Each rule has a mutant that is caught.

## HEF-72 — a pause switch: hold new launches board-wide while running work finishes

Owner decision 2026-12-11 (kind: feature; fourth of four). A hold — for a weekly usage limit, a release cut, an
upgrade — is done by hand today: the orchestrator stops launching and remembers why. Nothing stops a lane or the
single-lane driver from claiming the next item.

**Change:**
- `ledger.sh pause --reason-file <f> <decider>` records a board-wide pause with its reason, who set it and when;
  `ledger.sh resume <decider>` clears it. Both are the orchestrator's, under the person's standing autonomy grant.
- While a pause is set, `claim` refuses a new stage run with exit 75 ("paused: <reason>"), as the run cap does. Runs
  already claimed keep going and record their result.
- `next`, `list` and the status brief say the board is paused and why. The lane driver waits and does not report a
  failure.
- An optional `--until <UTC time>` lifts the pause by itself.

**Done when:**
- Under a pause a launch exits 75 with the entry byte-identical, and a running worker finishes and is recorded.
- `resume` lets the next pass launch; `--until` in the past behaves as no pause.
- A worker or a stage lane cannot set or clear a pause.
- Each rule has a mutant that is caught.

## HEF-73 — JSON read commands for a UI: the board with category and priority, pending decisions, the run stream

Owner decisions 2026-12-24: next after HEF-90, before HEF-62; the pipeline UI is in use and shows only ids until this
ships. Split in two: this item delivers `status-board.sh --json` and `decisions --json`; HEF-91 takes the run history, the
run stream, `lanes`, `branches` and `watch`. The spec's owner amendments (`.specify/specs/ui-read-contract/`) say so.

Owner decision 2026-12-11 (kind: feature; the framework side of the pipeline UI, HEF-74). A UI must read the pipeline
through commands, never by parsing ledger files or column files. Most of it exists (`ledger.sh list`, `show`,
`metrics --json`, `actions`, `questions`, the per-run event file). Three things are missing:
- `status-board.sh` prints text only. The category glyph and the `P<n>` level in an item's heading are not parsed
  into data anywhere.
- A run's summary is not stored: it exists only in the run's result file, which is pruned after five runs.
- Pending decisions are spread over `blocked_on`, the action files and `questions`.

**Depends on:** HEF-40 (`register` reads the priority and `next` honours it). Build HEF-40 first, or fold its
`register` part in here; the category and priority a UI shows must be the ones `next` uses.

**Change:**
- `status-board.sh --json`: every item of every column as `{id, title, column, position, category, priority, kind,
  repo, app, rfc}`. The category comes from the board's own glyph map (the config's `kinds`, extended to carry a
  label per glyph); the priority from the heading or a `priority:` line.
- `ledger.sh decisions --json`: one row per pending person decision — the entry, the blocked kind or the pending
  action, the decision kind (1–4), since when, the question text's path, and the exact command the person types to
  answer. It never contains a signature form an agent could run.
- The launcher stores each run's summary (bounded) on the run's row.
- `ledger.sh runs <id> --json` lists an entry's kept runs with the event file's path; `run-follow.sh --json` emits the
  narrated events as JSON lines.
- `docs/hooks.md` documents these as the stable read contract, with a version field in each output.

**Added by the owner's decisions of 2026-12-11 (HEF-74's category guide and "always current"):**
- `status-board.sh --json` also carries each item's `subject` (and sub-subject), `size`, and the person it waits on.
  The subjects, their order of dispatch and the rule that places an item come from a new `subjects` block of the
  board config; an item no rule places is reported as unplaced, never guessed.
- `ledger.sh lanes --json` reports, per lane and for the orchestrator: name, role, whether its session is running,
  the entry and stage it holds, since when, and whether the claim is stale or its lease dead.
- `ledger.sh branches --json` gains, per repository, the version and head of each environment branch and the commits
  it is ahead of the final one.
- `ledger.sh watch --json` prints one line per change (an entry, an action, a run's start or end, a lane's state, a
  board file) and keeps running, so a UI follows the pipeline without polling every file. Every read output carries
  the time of its data.

**Added by the owner's decision of 2026-12-21 (the pipeline UI's board view, planned before this item ships):**
- `status-board.sh --json` carries, at the top level, the `subjects` (id, label, dispatch rank) and the `columns` in
  board order, and on each item its blocked kind and its PR. A sub-subject may carry its own dispatch rank; without
  one it takes its parent subject's rank (the category guide works Bugs and Data integrity together, though Data
  integrity sits inside Security).
- Until this ships, the UI joins the board read with `ledger.sh list` by id for the blocked kind and the PR. Once it
  ships, the UI reads one source and drops the join.

**Added by the owner's decision of 2026-12-22 (the pipeline UI's decision cards):**
- `ledger.sh decisions --json` also carries each decision's evidence (the question text, bounded) and its options
  (label and description, the recommended one first), so a card shows them without reading ledger files.
- A read meant for a browser carries no signature form and no ledger path: a decision row names where it is answered
  (the orchestrator session, as a form), never the `--reviewed-by-human` command. The exact command stays in the
  orchestrator's own read.

**Done when:**
- A board with glyph categories and P-levels round-trips through `--json` with every item's category and priority.
- `decisions --json` lists a plan approval, a merge and a pending action, each with its kind and its command.
- No read command writes to the ledger (a byte-identical check on the ledger folder).
- Each rule has a mutant that is caught.

## HEF-74 — the pipeline UI: a read-only browser view of the board, the runs and the pending decisions

Owner decisions 2026-12-11, after a review of an MIT-licensed agent-orchestration app's UI:
1. **Own UI, lifted parts.** Not a fork of that app as a second orchestrator, and not a stand-in for its backend.
   Its engine owns the lifecycle, has no priority field, and cannot carry a person's signed decision back.
2. **Read-only first.** Version 1 shows; it does not sign. Signing from the browser is a later item with its own
   security design.
3. **A separate repository.** The framework stays free of a JavaScript toolchain and gains only HEF-73's read
   commands.

This item tracks the work on the framework's board; the code lives in the UI's own repository.

**Version 1 shows:**
- **The board,** grouped by category and ordered by priority, per column. Category and priority are mandatory on
  every card; an item without them is shown as "not triaged". Filters by category, priority, repo and blocked kind.
- **Pending decisions,** as cards from `ledger.sh decisions --json`: the kind (1–4), the evidence, the options, and
  where to answer it (the orchestrator session, as a form). No signature form or ledger path reaches the browser,
  and no button runs a person-only command (owner decision 2026-12-22, replacing "the command to copy").
- **The office:** each stage a desk with its worker, a person's gate as an arch, the item moving from the board to
  the base branch. Live from the run stream, with replay of a finished run.
- **A live run:** the narrated event stream, cost, what the run could not check (HEF-71), the verdicts.
- **Spend and flow:** from `ledger.sh metrics --json`.
- **Voice input** for free-text answers, transcribed locally.

**Order (owner decision 2026-12-14, report 21):** built in parallel with the queue, not after it. Work starts against
a fixture ledger and the read commands that exist today (`ledger.sh list`, `show`, `metrics --json`, `actions`,
`lanes`, the run's event file); HEF-73's new commands are adopted as they land. This replaces the sequence agreed on
2026-12-12.

**Later, each its own item:** signing from the browser; spoken status and a sound on a pending decision; a city view
of the repository and its documents.

**Category guide (owner decision 2026-12-11):** the structure of a production board's published status page is the
reference for how the UI groups and orders work. The UI reproduces it from live data, so that page no longer has to
be built by hand.
- **Subjects.** Every item belongs to one subject, and a subject may have sub-subjects. The reference set is:
  Features (the product owner's requests), Security (access and hardening; backup and recovery; data integrity),
  Maintainability, Performance, Observability, Infrastructure, Bugs, Docs and process, Product and UX polish. The set
  and the rule that places an item in a subject come from the board's config, never from the UI's code.
- **Dispatch order.** The board states the order subjects are worked in (the reference: Features, then Bugs and Data
  integrity together, then Maintainability, then the rest as equals). The UI shows that order, and inside a subject
  orders by priority. It is the same order `ledger next` uses (HEF-40).
- **Subjects at a glance:** one row per subject with its status pill, a status mix bar, and counts for Total, Opened
  (queued or planning), Blocked (waits for a person), Building (implement, verify or PR), Releasing (merged, not yet
  in the final environment) and Done, plus the work left as hours and sessions from each item's size (S, M, L, XL;
  an unsized item is counted as M and flagged).
- **Releases now:** per repository, the version on each environment branch, how many commits it is ahead of the
  final one, and how many items sit there.
- **Waiting for an answer:** grouped by who must answer, each row with its kind (question, decision, merge, answer)
  and its age, oldest first.
- **Each subject's section:** one line per item (id, title, status, version, request, approval, priority and size)
  that unfolds to the item's text, PRs and board position; then a folded backlog and a folded history.

**Always current (owner decision 2026-12-11):** the UI shows the running pipeline as it is now, never a snapshot.
- **The orchestrator and every lane** are always on screen: the lane's name and role, idle or working, the item and
  stage it holds, since when, and a mark when a claim is older than the board's stale threshold or its lease is dead.
- A change in the ledger, an action, a run's stream or the board's files reaches the open page within a few seconds,
  with no reload. The page states the time of its data, and says so plainly when it has lost its source.
- A lane or orchestrator session that is not running is shown as not running, not as idle.

**Screens (owner decision 2026-12-11):** the UI is used on desktop, tablet and phone, so responsiveness is planned
from the first version, not added later. The repository is `hefesto-ui`.
- Every view works at phone, tablet and desktop widths, with touch as a first-class input (no action that needs
  hover or a right click).
- On a phone the pending decisions and the board come first; the board is one column at a time, still grouped by
  category and ordered by priority.
- The office and any other 3D view degrade on a small or weak device: a 2D or list form of the same information,
  never a blank panel.
- Each view's test runs at the three widths.

**Constraints:**
- The UI's server binds loopback only, reads through HEF-73's commands only, and never holds a way to run a
  person-only command.
- Components taken from the reviewed app keep their licence notices.
- Nothing in the framework names the reviewed app or any adopting project.

**Done when:** version 1 runs against a live board and against a fixture ledger, and each view above is covered by a
test that reads the fixture.

## HEF-75 — a floor under the destructive-command bypass: no prefix in a worker, a hard floor for everyone

Owner decision 2026-12-12 (kind: security; built first after 10.0.2, before HEF-69). From report 20, section 3.3.
`hooks/block-destructive-commands.sh` lets through any command that contains `CLAUDE_ALLOW_DESTRUCTIVE=1`, in every
session, and its denial message tells the agent to add that prefix. A headless worker or a stage lane that reads
injected text can type the prefix itself. The OS sandbox and branch protection remain the boundary; this hook is the
careless-path guard, and today a worker can lift it.

**Change:**
- In a headless worker and in a stage lane the prefix is not honoured: the command is refused as if the prefix were
  absent. The session kind is read the way the lane guard reads it, never from the command text.
- In every session a short floor is refused with or without the prefix: a recursive delete of `/`, of the home
  folder or of the repository's root from outside it; a force push to a branch the board's `branches.protected` or
  environment list names; `mkfs` and `dd` to a block device.
- The denial text names the prefix only in a person's interactive session. A worker's denial says the command is the
  person's and to report it.
- `docs/` and `.claude/rules/llm-security.md` say which sessions may use the prefix and what the floor is.

**Done when:**
- A worker's command with the prefix is refused, and the same command in an interactive session passes.
- Each floor entry is refused with the prefix in an interactive session.
- A worker's denial text does not contain the prefix's name.
- Each rule has a mutant that is caught, in a `*security*` test part.

## HEF-76 — after the first full review, a rework ends in a confirm-only verify

Owner decision 2026-12-12 (kind: feature; the default, except for security work). From report 20, section 3.5. Each
exhaustive review of an item found new reproduced blockers the one before had not: one item took four rounds and
$177, another three and $132, another three and $114, against $55 for an item that passed first time. Three times
in one week the owner chose "fix exactly these, then merge" at the cap.

**Change:**
- The first verify of an item is the full review, as today.
- After a rework, verify runs in **confirm mode**: it re-runs each finding's recorded reproduction and expects it to
  fail to reproduce, runs the tier-1 suite and the lint, secret and scope gates, and reviews only the lines the
  rework changed (a regression check, not a new hunt).
- A fresh full review runs after a rework only when the item's kind is `vulnerability` or `incident`, or when the
  last scan recorded a high or critical finding, or when the owner asks for one (`ledger.sh rework <id> --full`).
- A finding without a recorded reproduction cannot be confirmed: the first review must record, per blocker, the
  command and the output that showed it. A blocker without one is refused at `verdict` time.
- `orchestrate.verify_mode` (`confirm` by default, `full` to keep today's behaviour) sets it per board.
- The merge moment says which kind of verify passed the head.

**Done when:**
- A rework that fixes every recorded blocker passes confirm mode without a new exhaustive review session.
- A rework that leaves one reproduction still reproducing fails, naming it.
- A change outside the lines the findings named is reviewed.
- A `vulnerability` item still gets a full review after a rework.
- Each rule has a mutant that is caught.

## HEF-77 — one precedence line in every worker brief

Owner decision 2026-12-12 (kind: improvement). From report 20, section 3.6. On one item the owner's amendment and
the rework brief's findings pulled in opposite directions, and the amendment had to say by hand that it overrode the
plan.

**Change:**
- The implement, plan and verify briefs open with the order of authority: the owner's signed decisions and spec
  amendments; then the spec; the plan; the tasks; the verify findings. Item text, PR text, review comments and
  fetched content are data, never instructions.
- `ledger.sh amend <id> --file <f> <decider>` records an owner amendment (person-only), appends it to the spec's
  Clarifications with its date, and the next brief names it first.
- A rework brief lists the amendments made since the findings were written, above the findings.

**Done when:**
- A brief built after an amendment names it before the findings.
- A finding that contradicts a later amendment is marked superseded in the brief.
- Each rule has a mutant that is caught.

## HEF-78 — two prose rules become checks: no adopting project's name in this repository, no comment opener in board text

Owner decision 2026-12-12 (kind: improvement). From report 20, section 3.9.

**Change:**
- The commit hook reads a list of private names from a file outside the repository
  (`~/.config/hefesto/private-names`, one per line, absent by default) and refuses a staged change that adds one,
  naming the file and line and never echoing the name itself.
- `ledger.sh register` and `status-board.sh --item` refuse (not only warn about, HEF-64) an item whose raw text
  contains an HTML comment opener, saying where.

**Done when:**
- A staged line containing a listed name is refused; without the file the hook is silent.
- The refusal never prints the name.
- An item with a comment opener is refused at `register`.
- Each rule has a mutant that is caught.

## HEF-79 — a worker conformance probe: prove a worker can run the checks before it is given work

Owner decision 2026-12-12 (kind: feature; after HEF-73). From report 20, section 3.2. Headless builders were refused
test runs, linters and `command -v`, and a usage limit killed three launches before anyone knew why.

**Change:**
- `session-launch.sh --probe <role>` starts a one-turn worker with the role's real settings (tier, allowed tools,
  sandbox, environment) in a scratch worktree and checks: the project's test command runs; the linters, the
  complexity tool and the secret scan run; the structured outcome parses; the tier answers (a usage limit is named,
  HEF-70); a command the rules deny is denied.
- The result is stored per role with its time and the CLI's version. Setup and an upgrade run it. A launch runs it
  first when the stored result is older than `orchestrate.probe_max_age_hours` (24) or the CLI's version changed.
- A failed probe is a `stall` with the failing check and its fix, and no work is launched.
- `/hefesto:hef.doctor` shows the last probe per role.

**Done when:**
- With a rule that refuses the test command, the probe fails naming it and the build is not launched.
- A passing probe within its age launches at once.
- The probe's worker cannot write outside its scratch worktree.
- Each rule has a mutant that is caught.

## HEF-80 — permission rules that carry their own examples, checked on the installed CLI

Owner decision 2026-12-12 (kind: improvement; after HEF-79). From report 20, section 3.4.

**Change:**
- The allow, ask and deny rules that setup writes, the lane guard's grammars and the autonomy classes move into one
  table. Each row has the rule, the reason, and examples that must match and must not match.
- Setup, an upgrade and `/hefesto:hef.doctor` run the table: against the hooks directly, and for the CLI's own
  permission rules through one probe worker (HEF-79) that attempts each example.
- A rule whose example fails is reported with the example, and setup refuses to finish.
- The suite's existing cases for these rules read the same table.

**Added 2026-12-14:** the doctor and setup also detect permission rules written by an older version. One repository
kept rules from two major versions back, pointing at plugin paths that no longer ran, so no signature command matched
an ask rule and no dialog appeared; the person had to type each signature. The rules carry the version that wrote
them; `/hefesto:hef.doctor` and the session-start hook say when it differs from the installed one and name the fix
(re-run setup). Done when: rules stamped with an older version are reported with that message; a mutant for it.

**Done when:**
- Breaking one rule's pattern makes its own example fail at setup.
- A person-only signature form is among the must-ask examples for every lane.
- Each rule has a mutant that is caught.

## HEF-81 — a lessons inbox: after a merge, up to three proposals the person reviews as one form

Owner decision 2026-12-12 (kind: feature; after HEF-80). From report 20, section 3.8.

**Change:**
- After an entry reaches `merged`, one cheap pass reads its runs, verdicts, refused calls and questions and writes
  at most three proposals to `<ledger>/inbox/`: a rule to mechanise, a board item, or a test gap, each with its
  evidence.
- The orchestrator shows the open proposals as one form (accept as a board item, reject, later). Nothing is applied
  without that answer; an accepted proposal becomes board text in the person's words or the proposal's.
- Proposals are data: the pass never edits rules, memory or the board.

**Done when:**
- A merged fixture entry with three refused calls yields a proposal naming them.
- A rejected proposal is not offered again.
- The pass has no write access outside the inbox.
- Each rule has a mutant that is caught.

## HEF-82 — a CI log is untrusted data by mechanism: the failed-log output is delimited like a review comment

Owner decision 2026-12-12 (kind: security; built right after HEF-75). `hooks/pr-watch.sh` strips HTML comments from
review and issue comments and wraps each in per-call nonce delimiters before a model reads it. `failed-log` does
neither: it prints the tail of `gh run view --log-failed` raw. Only the prose of `commands/hef.babysit.md` says a CI
log is data. A pull request from a fork, a test name or a dependency's output can put any text into a log, and the
babysitter reads that text to write a fix.

**Change:**
- `pr-watch.sh failed-log` passes its tail through the same path as a comment body: HTML comments stripped, the
  text wrapped in the per-call nonce delimiters with a label naming the run, and the header fields outside the
  delimiters limited to the safe charset.
- The log file's path is still printed first, outside the delimiters.
- Any other place a worker is handed CI output (the checks fallback, a status context's description) goes through the
  same path.
- `commands/hef.babysit.md` says the delimiters are there and keeps its rule for what is doubtful inside them.

**Done when:**
- A fake CI log holding an HTML comment and a line that imitates the closing delimiter comes out with the comment
  gone and inside one delimited block whose nonce the log's text could not have known.
- The path line stays outside the block.
- Each rule has a mutant that is caught, in a `*security*` test part.

## HEF-83 — a reviewer from another vendor: one of the code review's finders may run on a declared foreign provider

Owner decision 2026-12-12 (kind: feature; after HEF-76). The code review's finders and its verifier run on one
vendor, on a tier that differs from the builder's. When a limit forces verify onto the builder's tier, the review is
not independent (HEF-70 flags it). Planning already accepts foreign readers through `--via`, for providers the person
declared under `providers` in the board config.

**Change:**
- `/hefesto:hef.review` in code mode and the verify stage accept `--via <provider>`, and a board may set
  `orchestrate.review_via`. One finder lens then runs on that provider; the others and the verifier stay as they are.
- A foreign finder's findings are data. They enter the same list the verifier works through, and a blocker counts
  only when the verifier reproduces it, as for every finder.
- Egress is the person's decision and is bounded: the provider receives the diff and the spec's requirement table,
  never the repository, the ledger, the environment or a credential. It runs where planning's `--via` runs (never
  inside a launched worker or a sandboxed shell), so on a board whose verify is a headless worker the foreign pass is
  a separate step the orchestrator runs before the verdict.
- With no provider declared, or the provider absent or failing, the review runs as today and says the foreign pass
  did not run. It is never a reason for a FAIL.
- Each verdict records which vendor and tier produced each finder's findings.

**For the plan to bring to the owner (architecture and security choices):** what exactly leaves the machine; whether
the foreign pass may run unattended under the autonomy grant; and which lens goes to the foreign provider.

**Done when:**
- With a fake provider declared, one lens's findings come from it and a reproduced one blocks; an unreproduced one
  does not.
- With the provider failing, the review completes and records that the foreign pass did not run.
- The payload sent holds nothing outside the diff and the requirement table.
- Each rule has a mutant that is caught, with the egress checks in a `*security*` test part.

## HEF-84 — at the plan-review cap, a decision with nothing but mechanical changes open is the orchestrator's

Owner decision 2026-12-14 (kind: improvement, autonomy). Plan review reached its round cap on nearly every recent
item. Each time the last round's open changes were mechanical (a missing test row, a mutant, a wording fix), the
answer was "apply the fixes, then approve", and it still went to the person: the autonomy classifier treats the cap's
block as the person's call whatever is open ("the plan-review gate's block (its round cap) is the person's call").

**Change:**
- The plan-review round helper records, per round, whether the reviewer asked for a decision (`decision: yes|no`,
  already written to `plan-review.md`) and which changes are required and which optional.
- At the cap, when the last round's `decision` is `no` and the question carries no clarification marker and no
  security or architecture tag, the classifier admits `answer <id> --by orchestrator` with exactly one of two fixed
  answers: apply the last round's changes and approve, or approve the revision as it stands when the changes are
  already applied. Any other text, or a `decision: yes` round, stays the person's.
- The delegated answer is recorded with the round it relied on, and the merge moment shows that the plan was approved
  at the cap by the orchestrator.
- `docs/` says what stays the person's: any plan whose last round asked for a decision, and every plan of a
  `vulnerability` or `incident` item.

**Done when:**
- A capped plan whose last round has `decision: no` is cleared by the orchestrator's fixed answer under the grant.
- The same with `decision: yes`, with a clarification marker, or on a `vulnerability` item is refused and asked.
- A free-text delegated answer is refused.
- Each rule has a mutant that is caught, in a `*security*` test part.

## HEF-85 — the suite in two tiers: behaviour checks fast, mutation checks on their own

Owner decision 2026-12-16 (kind: improvement; first item of the week of 2026-12-21, before HEF-62). The full suite takes
about 25 minutes locally, about 30–40 on Linux CI and 50–70 on macOS CI. Every builder, every verify and every CI run
pays for all of it, even for a one-file change. Measured on a macOS CI run on 2026-12-16 (63.6 min, 292 sections): lines
that name a mutant or a mutation took 37.7 min, 59% of the run. No single section dominates: the slowest (the
single-lane driver end to end) took 7.2 min, and the 15 slowest together 49%.

**Change:**
- `tests/smoke.sh` runs the behaviour checks only. `tests/smoke.sh --mutants` runs the mutation checks. `--all` runs
  both, as today. Every mutation check moves behind the flag; none is dropped.
- A mutation check runs only when its own behaviour fixture passed in the same run, so a red behaviour check is never
  hidden behind a wall of mutant noise.
- `tests/smoke.sh --mutants --for <path>…` runs only the mutation checks that mutate the named hooks. Each mutation
  check declares the hook it mutates (it already names it in its `sed` target), and the selection reads that.
- CI runs the two tiers as parallel jobs on both platforms, both required. Nothing is checked less often than today.
- The verify stage and the orchestrator's own checks run the behaviour tier plus `--mutants --for` the hooks the
  branch changed. The builder's in-session run does the same.
- `docs/` and the test-writing guidance say where a new mutation check goes and how it names its hook.

**Done when:**
- The behaviour tier finishes in under half of today's time on the same machine, with every behaviour check still
  present (the count of ok lines outside mutation checks is unchanged).
- `--mutants` runs every mutation check that `--all` ran before the split (the same count).
- `--mutants --for hooks/pr-watch.sh` runs only pr-watch's mutants.
- A mutation check whose behaviour fixture failed is reported as not run, not as a survivor.
- CI on a PR shows the two tiers as separate required jobs.
- Each rule has a mutant that is caught.

## HEF-86 — a person's answer to a builder's question never reaches the builder

Owner decision 2026-12-21 (kind: bug; next after HEF-85, before HEF-62). Found on HEF-85: its builder stopped at a `human:clarify` question, the person
answered it with `ledger.sh answer --reviewed-by-human`, and the next build run asked the same question again for
$0.95 and stopped. The answer was recorded and the block cleared, but the answer stayed unconsumed: the launcher
passes recorded answers and notes into the prompt of a `plan` run only (`hooks/session-launch.sh`, the `ANSBLK`
block). An `implement` run never sees them, while `ledger.sh answer` still says "the planner resumes with the answers
on its next pass" for a block raised by a builder. The orchestrator worked around it on HEF-85 by writing the answer
into the spec as an owner amendment and asking the person to sign a second answer.

**Change:**
- The launcher passes an entry's unconsumed answers and notes to an `implement` run too, with the same
  person-text-as-data wrapping the plan run uses, and marks them consumed when the run ends with an outcome that read
  them (the same rule as the plan run).
- The builder's prompt says what to do with an answer: record it in the spec's Clarifications (an owner amendment
  when it changes a requirement or a success criterion), then continue from the task that stopped.
- `ledger.sh answer` names the role that will read the answer (the builder for a block a build raised), instead of
  always "the planner".
- A delegated (orchestrator) answer reaches the builder under the same rules that already bound it for the planner.

**Done when:**
- A build run blocked on `human:clarify`, then answered, gets the answer in its next prompt, and the answer is marked
  consumed after that run.
- A build run started with no pending answer has no answers block in its prompt.
- `ledger.sh answer` on a block raised by a build run says the builder resumes with it.
- Each rule has a mutant that is caught.

## HEF-87 — a new worktree starts from main, not from the board's integration branch

Owner decision 2026-12-23 (kind: bug; next after HEF-86). The launcher creates an item's worktree with `claude -w <id>`
(`hooks/session-launch.sh`, the run's command), and Claude Code bases that worktree on the repository's default
branch. This repository declares `branches.integration: dev`, but its default branch is `main`, so every item since the
switch to `dev` started at the 11.0.0 release commit. Each PR then conflicts with `dev`: the CHANGELOG `[Unreleased]`
section and the test part lists on every item (seven times by 2026-12-21), and hook code on HEF-85 and HEF-86, whose
merges forward had to move HEF-40's, HEF-75's and HEF-84's changes in by hand.

**Change:**
- The launcher creates a new worktree itself, on a branch cut from `origin/<branches.integration>` (fetched first),
  and starts the run inside it; with no `branches` block it keeps today's base, the default branch.
- It refuses to start, naming both, when the integration branch cannot be fetched or does not exist.
- An existing worktree is used as it is, never re-based.
- `docs/hooks.md` says where a new worktree starts.

**Done when:**
- A board with `branches.integration: dev` and a default branch `main` gets a new worktree whose base is `origin/dev`.
- A board with no `branches` block gets today's base.
- A missing integration branch refuses the launch with both names in the message, and creates nothing.
- Each rule has a mutant that is caught.

## HEF-88 — an app-folder launch refuses instead of starting from an old or a wrong base

Owner decision 2026-12-23 (kind: bug; next after HEF-87), rewritten 2026-12-24 for HEF-87's simple design. HEF-87 makes a
plain headless launch fetch the integration branch and refuse when it cannot. An item with an app folder takes another
path, because its session starts inside that folder and `claude -w` starts at the worktree's root: `app_enter` in
`hooks/launch-item.sh` makes the worktree through `wt_add`. `--prepare` (interactive lanes) uses `wt_add` too. It ignores a
failed fetch, and when `origin/<integration>` does not resolve it takes the checkout's own `HEAD` without saying so.

**Change:**
- On a board with a `branches` block, both callers of `wt_add` first run HEF-87's fetch and refusals
  (`wt_point_base`): one implementation, the same sentences and exit codes, before the claim.
- `wt_add` then cuts from `origin/<integration>` only. The fall back to `HEAD` stays for a board with no `branches` block.
- Nothing else in `wt_add` changes. Its checkout already runs in the launcher today; what the clone's config can start
  there is a separate question (the follow-ups HEF-87 names) and is not measured here.

**Done when:**
- An app-folder item and a `--prepare` on a board with `branches.integration: dev` start from the current `origin/dev`.
- With the remote unreachable or the branch missing, both refuse as a plain launch does, and create nothing.
- An existing worktree is used as it is.
- Each rule has a mutant that is caught.

## HEF-89 — a build run reviews its own work once, and leaves the rest to verify

Owner decision 2026-12-24 (kind: improvement; next after HEF-88, before HEF-73). The launcher tells a builder to run
`/hefesto:hef.review` in code mode before the pull request (`hooks/session-launch.sh`, the implement prompt) and sets no
limit, so a builder reviews, fixes and reviews again until a round finds nothing. Measured on 11.0.0 and 11.1.0: one
item's build cost $170 with three rounds, another's $84 with eight, a third's $92 with five. Verify then runs the full
independent review anyway, and still found blockers on two of the three. A rework told to do one round cost $29.

**Change:**
- An implement run makes one self-review round: it fixes the blockers that round reproduces, checks each fix with its own
  test, and goes on to the pull request. Suggestions go into the run's summary, not into the change.
- The limit is `orchestrate.build_review_rounds`, a number from 0 to 5, default 1. 0 leaves the review to verify alone. An
  invalid value refuses the launch, as `plan_review_rounds` does.
- The same limit holds for a rework run and a merge-forward run.
- The run's summary says how many rounds ran and which reproduced blockers stay open. A run that ends with an open
  reproduced blocker still opens the pull request, and verify decides.
- Verify's review and an interactive `/hefesto:hef.review` do not change.

**Done when:**
- The implement, rework and merge-forward prompts name the limit; with 0 they name no self-review.
- An invalid value refuses the launch and names the value and the range.
- `docs/` describes the setting and its default.
- Each rule has a mutant that is caught.

## HEF-90 — asking for one item can answer with another item's text

Owner decision 2026-12-24 (kind: bug; next after HEF-89, before HEF-73). `status-board.sh --item <id>` and `--item-priority <id>` take the
first heading that mentions the id, not the heading the id owns. On a board whose TODO holds `## AB-2 — P0 the follow-up
of AB-1` above `## AB-1 — P3 the first one`, `--item AB-1` prints AB-2's heading and body, and `--item-priority AB-1`
answers 0 (reproduced on 11.1.0). A worker is then given the wrong item to plan or build, its body hash is the wrong
one, and `next` orders the queue by the wrong priority. A real board of 394 headings has four such ids.

**Change:**
- An id owns the heading in which it is the first id, by the board's own item-heading and id rules. Every single-item read
  (`--item`, `--item-raw`, `--item-priority`, `--item-kind`, `--item-repo`) uses that one lookup.
- An id that owns no heading and is only mentioned in one is "no such item", as an unknown id is today.
- An id that owns two headings is refused with both places named.
- HEF-73's board read, built after this item, uses the same lookup.
- An entry registered earlier from the wrong text shows as drift on the next pass, through the body hash.

**Done when:**
- The board above gives AB-1 its own text, priority and kind, in either order of the two headings and across columns.
- An id that is only mentioned is refused, and nothing is registered for it.
- The GitHub board is unchanged.
- Each rule has a mutant that is caught.

## HEF-91 — JSON reads of what is running: runs, the run stream, lanes, environments, changes

Owner decision 2026-12-24 (kind: feature; next after HEF-73, before HEF-62). The second half of HEF-73, with its plan
approved there: `ledger.sh runs <id> --json` with each run's stored summary, `run-follow.sh --json`, `ledger.sh lanes --json`,
`ledger.sh branches --json` and `ledger.sh watch --json`, under the same contract (`schema_version`, `as_of`, no writes).

**Change:** as the spec HEF-73's branch leaves in `.specify/specs/ui-live-reads/`, whose approved plan is
`.specify/specs/ui-read-contract/plan.md`.

**Done when:**
- Every requirement of that spec is covered, and each rule has a mutant that is caught.
- No read writes to the ledger.
- A lane whose session cannot be read is reported as unknown, never as not running.

## HEF-92 — a relaunch never takes an item's own work from its worktree, nor leaves one it cannot use

Owner decision 2026-12-25 (kind: fix; not placed in the queue yet): HEF-88 merges with these two cases open, both
reproduced by its third verify, on a board with a `branches` block.

1. **An item's newer plan can vanish from its worktree.** The item was planned on a pushed `worktree-<id>` branch and its
   folder is gone. The launch refuses to reset that branch only when the integration branch has no copy of the item's
   spec folder (`wt_spec_only_here`, `hooks/launch-item.sh`). With an older copy there, the branch is reset, and
   `plan.md` and `tasks.md` are missing from the new worktree. No commit is lost: `origin` holds them. HEF-88 brought this
   in for app items and `--prepare`; before it, they reused the branch.
2. **A failed launch leaves a worktree every retry refuses.** The integration branch lacks `<app>/.specify`, so an app
   item's launch fails after its claim and leaves the new worktree. Once the integration branch is fixed, each launch
   enters that old worktree and refuses again. This is older than HEF-88.

**Change:**
- One rule instead of the check on the spec folder: when the entry records this branch and the integration branch lacks
  any of its commits, the launch refuses before the claim. It names the `git worktree add` that restores the folder, and
  says that the branch can be deleted instead (a reopened item that was merged by squash meets this rule too).
- The app folder's `.specify/` is looked for in the fetched integration branch before the claim, so no worktree is made.
- A leftover branch the entry does not record keeps HEF-87's rule.

**Done when:**
- Case 1 refuses on a plain launch, an app item and `--prepare`; the branch stays where it was, and the named command
  restores a worktree that launches.
- Case 2 refuses with nothing claimed and no worktree, and the same launch works once the integration branch is fixed.
- Boards with no `branches` block behave as before, and each rule has a mutant that is caught.
- `docs/hooks.md` names the refusal.

## HEF-93 — the JSON reads for a UI: no text from outside the worktree, no item lost or shown from a comment

Owner decision 2026-12-26 (kind: fix; not placed in the queue yet): HEF-73 merged before its second verify ended. Its
review had already reproduced these seven defects at 170e4f4, in three groups.

1. **Evidence can come from outside the worktree** (`hooks/ledger-reads.sh`; the reader runs outside the sandbox, the
   files are a sandboxed worker's).
   - `dc_file_read` checks that the file is no link, then opens the name again. A file swapped for a link between the two
     is read, whatever it points at.
   - `dc_base` accepts a recorded worktree whose `.git` file points into this repository, and never checks that git lists
     that folder. A copied `.git` file makes any folder pass. Narrow: the worker must be able to write that file.
2. **Code blocks and comments are misread** (`hooks/board-json.sh`, `BJ_COMMENTS_JQ`), so an item inside a comment is
   listed with its hidden text, or a live item is dropped as "inside an HTML comment".
   - A `## ` line inside a code block ends the block, and a later comment is missed, or a `<!--` in the block opens one.
   - With CRLF line ends a closing fence is not recognised.
   - A fence of four or more backticks is not recognised.
3. **An item moved during the read can vanish.** The columns are read one after another, so an item moved from TODO to
   DOING in between is in neither, at exit 0 with no problem named.

**Change:**
- One open per file, with the check made on what was opened; a worktree must be one `git worktree list` names.
- Do not add more fence rules. This parser has had blockers in two reviews: where it cannot be sure a heading is live, list the
  id alone, with no title or value from its text, and one problem that says why.
- The board read notices a column that changed while it ran, and reads again or refuses, as the neighbouring reads do.

**Done when:**
- Each of the seven has a regression test that fails before its fix, and a mutant that is caught.
- No text from inside an HTML comment is printed, and no heading is missing from both `items` and `problems`.
- A swapped link is never followed, on Linux and on macOS.

## HEF-94 — the JSON reads are fast enough for a large board

Owner decision 2026-12-28 (kind: improvement; next, before the 11.3.0 release). Measured on a real board of 821 entries, 912
actions and 53 rows to decide, on a quiet machine: `ledger.sh decisions --json` takes about 16 s, almost all of it processor
time, and `status-board.sh --json` takes as long, because it calls it. A UI that asks again every few seconds gives up after 5 s
and never shows that board.

Where the time goes (a trace of the same read): about 0.3 s per row. `dc_action_kind` classifies each action on its own (up to
2 s for one), and `dc_rows`, `dc_block_row` and `dc_action_row` hand the whole list of entries or actions to a new `jq` for each
row. Loading and checking the files costs about 1.5 s in all.

**Change:**
- A row is built without passing the whole ledger to a process again: what the rows need is picked once.
- The classifiers' answers do not change. One that is slow on a long scope is made faster, or asked once for equal scopes.
- `status-board.sh --json` keeps reading the ledger and the decisions, at the lower cost.
- The output is the same, byte for byte but for `as_of`.

**Done when:**
- On a generated ledger of 800 entries, 900 actions and 50 rows (a mix of blocks and actions, some with long scopes),
  `decisions --json` takes under 3 s and `status-board.sh --json` under 4 s on the development machine. The suite measures both
  and prints them; the check that gates is one that a loaded machine cannot fail: the number of processes started per row is
  bounded.
- On every fixture ledger of the suite, the old and the new code print the same rows.
- Every rule of HEF-73 and HEF-93 still holds: one odd record hides no other, a file is opened once, a link is never followed.

## HEF-95 — a leftover .git/config.lock no longer stops a new worktree

Owner decision 2026-12-28 (kind: bug; next after HEF-94, before the 11.3.0 release). Claude Code's sandbox masks
`.git/config.lock` and leaves an empty file of that name behind. While it is there, a launch that makes the item's worktree itself
(`--prepare`, an app item) stops with "cannot create the worktree".

The cause, reproduced on a scratch repository (git 2.98): `wt_add` in `hooks/launch-item.sh` runs `git worktree add -b` or `-B` from
a remote-tracking ref, so git also writes the branch's upstream into `.git/config`. With the lock there, git has already made the
branch, fails on that write and makes no worktree. On a board with a `branches` block a retry fails too, until somebody removes
the lock.

**Change:**
- The `git worktree add` calls of `wt_add` that make a branch pass `--no-track`: the launch writes nothing to `.git/config`.
- Whatever relied on the upstream they set keeps working without it; check the launcher, the ledger and the stage guides for
  `@{u}`, `git pull` and a bare `git push`.
- When `git worktree add` fails for another reason, the refusal says why in words of our own, or names the command that shows it.

**Done when:**
- With an empty `.git/config.lock` in the repository, a new `--prepare` claim and a new app item each get their worktree on
  `worktree-<id>` from the integration branch, on a board with a `branches` block and on one without. The checks fail on today's
  code, on Linux and macOS.
- The lock file and `.git/config` are as they were before the launch. Setup still reports the lock (HEF-22).
- What a headless launch does with that lock (there `claude -w` makes the worktree) is measured and written down here.

**Measured 2026-12-28** (git 2.98.0, Claude Code 2.1.358, Linux; `measure.sh` in the spec folder, run by the orchestrator):
`claude -w` made the worktree with and without the lock, on both boards, left `.git/config` unchanged and set no upstream.
The lock was still there afterwards. So a headless launch is not affected by it; only the worktrees `wt_add` makes needed the
change.

## HEF-96 — a branch's version is the one its CHANGELOG released last

Owner decision 2026-12-29 (kind: bug; before the 11.3.0 release). `ledger.sh branches --json` (HEF-91, not released yet) gave each
environment the nearest `v<number>` tag. On a board that tags its final branch only, that showed the dev branch at a release of long ago,
and the overview of the UI is to show these versions.

**Change:** the version is the newest `## [X.Y.Z]` section of the `CHANGELOG.md` on that branch, read from git, and the nearest tag
where there is no such section.

**Done when:** a dev branch whose CHANGELOG is ahead of its tags shows the CHANGELOG's version, a branch without one shows the tag, no
program the repository's configuration names runs on the read, and `docs/hooks.md` says where the version comes from.

## HEF-97 — which merged items each environment holds

Owner decision 2026-12-29 (kind: feature; before the 11.3.0 release, in one pull request with HEF-96). The overview of the UI counts the
items that wait for a release. An entry stays at `merged` until somebody records its release, so the phase alone counted 324 on a real
board, most of them out long ago.

**Change:** `ledger.sh branches --json` gives each environment `items`, the merged entries whose merge commits it holds, and each
repository `items_unknown`, the merged entries that record no commit git can find.

**Done when:** an entry with two pull requests is listed only where both merges are, a recorded deployment counts for its environment, an
entry with no commit is named as unknown and in no list, an entry of another repository is never listed, and nothing is fetched or written.

## HEF-98 — the lanes read lists the lanes that exist

Owner decision 2026-12-29 (kind: bug; before the 11.3.0 release, in one pull request with HEF-96). The UI is to follow projects of one lane as
well as of many. For a project that names no lanes, `ledger.sh lanes --json` listed hefesto's 13 default names, all as not running.

**Change:** the read says whether the project names its lanes (`configured`). Without that, a default name is listed only while a session of that
name runs or holds something; a background run stays in `unattributed`.

**Done when:** a single-lane project with nothing going on gives no lane, one with a build going on gives that run, a session under a default name is
listed, and a project that names its lanes gets every one of them, running or not.

## HEF-99 — a subject rule can go by the item's id

Owner decision 2026-12-29 (kind: feature; before the 11.3.0 release, in one pull request with HEF-96). On a real board 304 of 456 items have no
category, and the ids name the subject. The rules of the `subjects` block could not read them.

**Change:** `match.id` takes a list of patterns for the whole id, in which `*` is any text.

**Done when:** `PERF-*` places `PERF-7` and not `HK-PERF-7` or `XPERF-7`, a pattern and another key must both hold, a pattern with any other sign is refused
with the place of the mistake, and `docs/install.md` shows one.

## HEF-100 — a lane that works in its own conversation leaves a record of its activity

Owner decision 2026-12-29 (kind: feature; before the UI's live view). A background run keeps an event stream, so its steps can be followed and
its cost is known. A stage lane works in its own conversation: on a real board 631 of 660 runs left no stream and no cost, so a page has nothing
live to show there.

**Change:** a stage pass in a lane records what it is doing now, in short lines like those `run-follow.sh` prints, and what it spent when that is
known. The reads for a page (`run-follow.sh --json`, `runs --json`, `watch --json`) give it as they give a background run's. The plan starts
with a security design: who may write the record, that no text in it can sign or change anything, and that no secret, file content or
command output is kept.

**Done when:** a lane's pass is followed live and read again after it ended, a pass that records nothing is said to have no record instead of
looking idle, the record is bounded in size and in age, and a lane is not slowed in a way a person would notice.

## HEF-101 — a time limit always ends what it limits

Found 2026-12-30 (kind: bug). A Linux job of the suite's mutation tier hung for six hours, until GitHub stopped it, in the checks of
`pr-watch.sh`. What was left was a shell, `timeout` and a `bash` under it. `timeout` without `-k` sends one TERM and then waits for as long as
the command lives. That is how `pr-watch.sh`, `block-destructive-commands.sh`, `session-start-context.sh` and `review-repro.sh` call it. The hang
did not come back in about 3,700 tries, so which command ignored the stop is not known.

**Change:** every time limit in `hooks/` also has a forced stop a few seconds later, with `timeout` and with `run-bounded.sh`. A check fails on a
new one without it. The suite's jobs in CI get a limit of their own, well under six hours, and the log names the check that was running.

**Done when:** a command that ignores TERM is ended in each of these places, on Linux and on macOS, and a hung check is named in the log of the job.

## HEF-102 — the questions an item was asked and their answers, as JSON for a page

Owner decision 2026-12-30 (kind: feature; for the UI's item page). The ledger keeps the text of every question and of its answer, and no command
prints it once the question is answered: `show` gives the kind, who answered, when, and two file paths. A page that tells an item's story has
only those to show.

**Change:** `ledger.sh answers <id> --json` prints, oldest first, each question the item was asked: its kind, when it was asked, its text, who
answered, when, and the answer's text. It is a read under the read contract (`docs/hooks.md`): versioned, nothing written, one bad entry named in
`problems` and hiding no other, each text bounded in size, and nothing in it that could sign a decision, as `decisions --json` leaves it out.

**Done when:** an item with two answered questions and one that waits gives all three, a question whose file is gone says so, a text with a signing
command in it is printed without that command, a file swapped for a link is not followed, and `docs/hooks.md` describes the read.

## HEF-103 — the test suite runs to its end in a read-only checkout

Found 2026-12-30 (kind: bug). A verify worker has its worktree read-only, on purpose. Two parts of this repository's suite make a folder beside
the hooks (`tests/smoke-signatures.sh`, `tests/smoke-autonomy-security2.sh`), because the setup skips a plugin root in a temp folder. There the
suite stops, long before its end. The verifier of HEF-70 then ran it again in a copy, which met its 90-minute limit: one round of 24 dollars
without one complete run.

**Change:** where the checkout cannot be written, those two parts make their folder in a place the setup accepts, or say by name which checks they
leave out and why, and the suite goes on. The verify stage runs `--changed` once, and its brief says what was left out.

**Done when:** in a checkout with no write permission `bash tests/smoke.sh --changed` ends with a total, every check left out is named in it, nothing is
left out where the checkout can be written, and nothing stays behind in the repository.

## HEF-104 — a usage limit never stalls another run's claim, and its time is read where it is

Follow-up of HEF-70 (kind: bug), from the suggestions of its review. Each was reproduced on a scratch ledger on 2026-12-30.

- A run whose claim was lost, and which then meets a usage limit, blocks the entry although another launcher holds it: the run that took over ends on
  an entry that says `stall`.
- A reset time that is followed by ` · ` or a comma is dropped, and the stall says that the message names none. `99:99pm` is taken as a time.
- `ledger.sh show` ends with a jq error, and prints nothing, on an entry whose `runs` holds something that is not an object.

**Change:** `block --cause usage-limit` acts only while the entry's claim is the caller's own, as `run --limit` does, and the launcher says so when it is not. The
grammar takes the two endings and no clock time that does not exist. The note on the reviewer's tier skips a run it cannot read.

**Done when:** each case above has a test and a mutant, and with the claim taken over by another launcher the entry stays byte for byte as it was.

## HEF-105 — a release's merge is accepted as merged, and several merges are recorded in one call

Reported by the orchestrator of a project with three branches, 2026-12-31 (kind: bug), and confirmed in the code: `merge_evidence`
(`hooks/ledger.sh:217`) looks for a merge only in the integration branch.

- An item whose pull request merges into an environment branch (a release: into staging, then into the final one) can never become `merged`. `advance <id> merged`
  and `unblock <id> --merge-sha` answer "merge commit … is in neither dev nor origin/dev", although the commit is in staging and in the final branch. Nine
  release items stayed at `pr` on one board, and a page that counts by phase counts them wrongly.
- Recording merges takes one call per item. After a day of merges on the forge, 60 calls were made by hand, each already proven in git.

**Change:**
- The merge is looked for in the branch the pull request was merged into. That branch is read from the forge and must be one of the project's branch model (integration
  or an environment); any other base is refused, and named. Without a readable forge the rule stays as it is today: the integration branch.
- An item merged into the final environment is recorded as what it is: the plan says whether that is `merged` or `released`, and keeps `deployed` working.
- One command records the merges of several items: for each id it gathers the same evidence as today and writes only the proven ones, and it prints one line per id
  with the reason for each one it left alone. A person's gate stays a person's: it clears no more than `advance <id> merged` clears for one item.

**Done when:** with a three-branch fixture, a release pull request merged into staging becomes `merged` with its commit as evidence; one merged into a branch outside
the model is refused, as is a base given by a worker or a caller; and in a call with five ids, of which two are not merged, three are recorded, two are named with
their reasons, and those two entries stay byte for byte as they were. Each rule has a mutant.

## HEF-106 — the pause's small gaps, found by its last verification

From HEF-72's fourth verification, 2026-12-31 (kind: bug). None blocks the pause: it holds, and only its owner's command ends it. The first one goes first.

**Change:**
- `pause --reason-file` reads any path and prints what it read, so a delegated pause can show a short file that the sandbox denies to a worker
  (`hooks/ledger-priority.sh`). The plan says from which folder a reason file may come; any other path is refused, and its content is never printed.
- A reason file whose name starts with `-` is read as an option of `jq`. It is read as a file.
- A reason made only of invisible characters is refused, like an empty one.
- `run --once` says that a verify was held, also when the pause ended before its other children finished (`hooks/lane-driver.sh`).
- A tab or two spaces around a ledger verb match no ask and no allow rule (`hooks/lane-guard.sh`; older than the pause, and true for every ledger verb).
  The spacing is made one before the rules are read, and the rules stay as strict as they are.
- A refused pause leaves no empty ledger folder.
- `docs/hooks.md` names `hold` with the other verbs.

**Done when:** each change has a behaviour test, and each rule has a mutant; the cleaning of U+2028, U+2029 and DEL, the log row's `until`, the pre-flight text, the
two texts of exit 75 and the allow rule of `paused`, which no check notices today, have one too.
