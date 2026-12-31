# Changelog

All notable changes to Hefesto will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).

## Versioning

This project follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html) **from 4.5.0
onward**: the next change that breaks an existing install — a renamed command, a moved path,
a permission rule that must be edited — will be a **major** bump.

It has not always. 4.5.0 itself renamed `/context` and moved the helper path under a *minor*
bump, which semver does not permit. Saying so here is more useful than pretending otherwise;
the breakage is flagged inline in that entry.

Releases before 4.5.0 were never tagged. `v4.4.0` was applied retroactively to `6b02e5d`, the
tip of `main` when 4.4.0 was current. Earlier versions have no identifiable release commit and
are not tagged.

## Releasing

Six declarations of the version move **together**, by script, and `tests/smoke.sh` fails if they
disagree — that check exists because nothing else would notice a half-bumped release (#19), and
it is what caught the hand-bumped era:

1. `hooks/release.sh X.Y.Z` (or `/hefesto:hef.release X.Y.Z`) — bumps `.claude-plugin/plugin.json`,
   `.claude-plugin/marketplace.json` (`metadata.version` **and** `plugins[0].version`), the
   README **Framework Version** footer and date, and the `.claude/CLAUDE.md` title; then
   scaffolds the entry here from the commits since the last tag.
2. **Edit the scaffold.** It is a list of commit subjects; the entry is what changed for the
   user, and why. Never let an agent write it without the diff in context.
3. `tests/smoke.sh --all` (and `SMOKE_LIVE=1` if you are logged in — it is the only check that
   drives the plugin end to end).
4. Commit, then tag it: `git tag -a vX.Y.Z && git push origin vX.Y.Z`, and cut a GitHub
   Release from the entry above. Untagged releases make the next scaffold reach too far back.

## [Unreleased]

### Added

- **A pass a lane does in its own conversation can be followed and read again, like a background run (HEF-100;
  `docs/hooks.md`, "The record of a lane's pass").** With `lane_mode: "interactive"`, a new asynchronous hook writes one short step per tool call:
  a program from hefesto's own lists, a file of the worktree, a skill or an agent, and never an argument, a prompt, content or an output. `run-follow.sh` shows it live or as a
  replay, `ledger.sh runs --json` lists the lane's claim as a running run and says for every run whether its record is
  `kept`, `gone` or `none`, and `watch --json` tells when it starts and ends. A pass with no record says so, instead of showing an earlier run.
  Run `hefesto-setup.sh` again in a project that is set up: it adds an `Edit` deny rule for the folder the records are in.
- **Every run and verdict records its model tier, and a review on the builder's own tier is flagged (HEF-70;
  `docs/install.md`).** When the latest review ran on the tier the change was built on, the merge form, `ledger.sh show` and
  `ledger.sh decisions` say "reviewer not independent" and name the tier. A worker whose `code-reviewer` agent fell back
  to another tier reports it as `reviewer_tier`. The flag informs you and stops no merge: an automatic one records it in its event.

### Changed

- **What a lane's pass cost is recorded, or null when it is not known; it was 0 (HEF-100).** It needs hefesto's gauge in
  the status line. A project with `orchestrate.daily_usd_cap` may see a launch refused earlier, because the lanes' passes
  now count in the day's total.

### Fixed

- **A run stopped by a usage limit is no longer reported as "no structured_output" and counted as a failed attempt
  (HEF-70).** The item now waits on a `stall` whose reason names the tier, the reset time when the message gives one, and
  the two ways out: wait, or set another tier for that stage. What the run had spent is still recorded.

## [11.3.0] - 2026-12-30

**A page can now show the whole pipeline from hefesto's own JSON reads, fast on a large board and with nothing in them that could sign a decision; and a background worker gets a list of variables instead of your whole shell.**

### Added

- **The board and the pending decisions as JSON, for a UI (HEF-73; `docs/hooks.md`, "The read contract").**
  `status-board.sh --json` prints every item of a tasks board or a GitHub Project with its category, priority, kind,
  repository, app, RFC, subject, size, block and pull request, and names each value it could not read.
  `ledger.sh decisions --json` prints one row per decision that waits on you, with its evidence and options, and leaves out
  anything that could sign one: a UI may show it. `--commands` adds the command lines, for the orchestrator session and a
  terminal only. One bad item, entry or action hides no other: `problems` names it. Both are versioned and write nothing. Run `hefesto-setup.sh` again to allow them without a dialog.
- **What goes on now as JSON, for a UI (HEF-91; `docs/hooks.md`, "The read contract").** Four reads of `ledger.sh`, and a
  JSON form of `run-follow.sh`. None of them writes or fetches. Run `hefesto-setup.sh` again to allow the new ones without a dialog.
  - `runs <id> --json`: every run of an item, the one going on too. The launcher now keeps what each run reported (at most
    2,000 characters), its start and its tag on the run's row, so a summary outlives the event stream, which is kept for the
    last five runs.
  - `run-follow.sh <id> --json`: the narrated steps as JSON lines; `--run <tag>` takes an older kept run, in the text form too.
  - `lanes --json`: whether the project names its lanes, whether each lane's session runs, what it holds, since when, and the state of its lease. What cannot be
    known is null and says why. `orchestrate.stale_claim_minutes` (default 60) sets when a claim counts as old.
  - `branches --json`: per environment its head, its version (the newest release in the `CHANGELOG.md` of that branch, else the
    nearest tag), the commits the final branch lacks, and the merged items it holds.
  - `watch --json`: one line per change of an entry, action, run, lane or board column, within five seconds.

  `metrics --json` gains `schema_version` and `as_of`. `run-follow.sh` now refuses an argument it does not know. Its text
  form is as before in all but two cases: hidden C1 control characters are blanked too, and a damaged line of the stream hides
  only itself, where the narration used to stop.
- **Labels and subjects in the board config (HEF-73; `docs/install.md`).** A `kinds` or `kinds_labels` value may be
  `{"kind", "label"}`, `subjects` groups items by rules (category, kind, repository, app, or a pattern of the id such as
  `PERF-*`), and an item may carry `subject:` and `size:` lines.

### Changed

- **A background worker no longer inherits your whole shell (HEF-69; `docs/install.md`, "Which variables of your shell a
  background worker gets").** Every launched worker, and the `orchestrate.tests` command, now starts with an allowlist:
  the system's variables, Claude Code's login and settings, proxies, git configuration and hefesto's own. `AWS_*` passes
  only with a Bedrock-type login. **Behaviour change:** `GH_TOKEN`, `GITHUB_TOKEN`, `SSH_AUTH_SOCK` and toolchain
  variables such as `JAVA_HOME` or `GOPATH` are withheld. If your only `gh` login is a variable, or a build needs one, add
  its name to `orchestrate.worker_env` in the board config. The last lines of a launch's log name what was passed and
  what was not, never a value.
- **The two JSON reads are fast enough for a large board (HEF-94; `hooks/ledger-reads.sh`,
  `hooks/ledger-autonomy-cmds.sh`, `hooks/board-steer.sh`).**
  On 800 entries, 900 actions and 50 decisions, `ledger.sh decisions --json` takes about 1.6 s instead of 15.8 s and
  `status-board.sh --json` about 2.3 s instead of 16.5 s. They print what they printed before, and who decides is the same.
  One grant is stricter: when a hand edit made one of its lists something else than a list of texts, which `autonomy grant` refuses,
  the approve classifier now asks about every scope.

### Fixed

- **On macOS the launcher no longer announces its own stopped timer (HEF-69; `hooks/session-launch.sh`).** The old bash there
  printed `Terminated: 15` before a failed run's cause, and the single-lane driver's `✖` line shows the first line of output. The
  launcher's notes about a missing `systemd-run`, `setsid` or `/proc` still come first there.
- **The two JSON reads for a UI: seven defects of HEF-73 (HEF-93; `docs/hooks.md`, "The read contract").**
  `ledger.sh decisions --json` judges the file it opened, never its name a second time, so a file or a worktree folder
  swapped for a link during the read is never followed. A recorded worktree counts only when `git worktree list` names it
  too: a copied `.git` file no longer makes any folder pass.
  `status-board.sh --json` lists every heading that carries an id. One that may stand inside an HTML comment is there by
  its id alone, with a problem naming the line of the `<!--`; a `## ` line in a code block, CRLF line ends or a longer
  fence no longer shows commented text or drops a live item. An item moved between two columns during the read is listed
  once, and a board that keeps changing is refused.
- **A configured 🛡 is no longer overridden by the default one (HEF-73).** `kinds` with `🛡` spelled without the emoji
  variation selector lost to the built-in `🛡️`, so mapping it to another kind had no effect.
- **A relaunch keeps the item's own work, and leaves no worktree it cannot use (HEF-92; `hooks/launch-item.sh`).** On a
  board with a `branches` block, an item whose worktree folder was gone could restart from an older copy of its own spec,
  and an app item could leave behind a worktree every retry refused. **Two behaviour changes there**, for a headless
  launch and for `--prepare`, both exit 1 with nothing claimed:
  - The `worktree-<id>` branch the item's entry records
    is never reset while it has a commit the integration branch lacks. The refusal prints the `git worktree add` that
    restores the folder. An item merged by squash meets it once when it is reopened: delete the branch to start over.
    This replaces 11.2.0's check on the spec folder, so a leftover branch the entry does not record
    is reset even when it holds the spec of the item, provided `origin` holds its commits.
  - An app item whose app folder has no `.specify/` on the integration branch is refused before the claim, not after it.
    A worktree an earlier version left behind that way stays until you remove it: check that it holds no work, then run
    `git worktree remove <folder>`.
- **A config value can no longer forge a line in the single-lane driver's output (HEF-62; `hooks/lane-driver.sh`).** A
  multi-line `.board`, or a value with terminal control characters, reached the driver's output raw when a ledger call
  failed, and a line of it could read `⏸ <id> · human:merge`. A failing helper's text now comes first, on lines that start
  `lane-driver: <call> stderr | `, without control characters and at most 500 bytes each; the driver's own one-line message
  follows. The `✖` line is cleaned the same way. Exit codes do not change. Three behaviours that were already right gained
  tests: a busy item is not relaunched early, another launcher's live run keeps the driver going, and the lease is renewed
  while the test suite runs without its launcher.
- **A leftover `.git/config.lock` no longer stops a new item worktree (HEF-95; `hooks/launch-item.sh`).** Claude Code's
  sandbox can leave that empty file behind, and `--prepare` or the launch of an app item then failed with "cannot create
  the worktree" until somebody removed it. The launcher now writes nothing to `.git/config` when it makes the worktree,
  and leaves the lock alone. When `git worktree add` fails for another reason, the refusal names a command that shows it.
  **Behaviour change:** an item branch the launcher makes
  has no upstream, so a bare `git pull` there names no branch: use `git pull origin <branch>`. On a board with no
  `branches` block, `pr-files` and its siblings compare such a branch with the newer of `origin/main` and `main`, so a
  local `main` that is behind no longer adds other people's changes.

### Upgrading

- Run `hefesto-setup.sh` again in each project, so that the new reads (`decisions`, `runs`, `lanes`, `branches` and `watch` with
  `--json`, `status-board.sh --json`, `run-follow.sh --json`) run without a dialog. The autonomy grant is as in 11.2.0: nothing to sign
  again.
- **Check what your background workers need from your shell (HEF-69).** You have something to do only when your one `gh` login is a
  variable (`GH_TOKEN`, `GITHUB_TOKEN`), when git needs `SSH_AUTH_SOCK`, or when a build needs a toolchain variable such as `JAVA_HOME`
  or `GOPATH`: list those names in `orchestrate.worker_env`. The last lines of a launch's log name what was withheld.
- On a board with a `branches` block, read the two behaviour changes of HEF-92 above. In a worktree the launcher made, name the branch
  when you pull: `git pull origin <branch>` (HEF-95).

## [11.2.0] - 2026-12-25

**New item worktrees start from the board's integration branch, or the launch refuses before it claims anything; an item is found by its own heading only; and a build run reviews its own work once.**

### Changed

- **This repository's suite runs in two tiers (HEF-85; `docs/contributing.md`).** `tests/smoke.sh` alone now runs the
  behaviour checks only; `--mutants` runs the mutation checks, `--all` both (what a release runs), and `--changed` a
  branch's own check. CI runs the tiers as parallel jobs. Nothing changes for an installed plugin.
- **A launched build run reviews its own work once, not until nothing is found (HEF-89).**
  `orchestrate.build_review_rounds` (0 to 5, default 1) limits the `/hefesto:hef.review` rounds of one build run, a
  rework and a merge forward included; any other value refuses the launch. The builder fixes the blockers a round
  reproduced, checks each fix with its own test, and starts its summary with the rounds run and the blockers still open.
  `0` leaves the code review to the verify stage, whose own review does not change. `/hefesto:hef.pr` opens the pull
  request over `REQUEST_CHANGES` for such a run only, and never without a passed `/hefesto:hef.quality`.

### Fixed

- **A new item worktree starts from the integration branch, not the default branch (HEF-87).** On a board with a
  `branches` block, a headless `plan` or `implement` launch now fetches `origin/<branches.integration>` and points this
  clone's `origin/HEAD` at it before `claude -w` makes the worktree; it used to start every item from the last release
  on `main`. With no `branches` block nothing changes; `--prepare` and app items are the next entry's.

  **Behaviour change, on a board with a `branches` block:** a new item cannot start offline (exit 75, nothing claimed),
  nor when the remote lacks the integration branch, nor over a leftover `worktree-<id>` branch that has work of its own
  (exit 1). `origin` alone in that clone means `origin/<integration>` afterwards. A remote that needs a
  `core.sshCommand` must be reached through `~/.ssh/config` or `GIT_SSH_COMMAND`: the launcher never runs that key.
  A `worktree.baseRef` of `head` in your settings no longer reaches a worker on such a board: the launcher pins `fresh`.

  The clone's own `.git/config` and `.git/hooks` are now stated to be yours and trusted (`docs/install.md`), and
  `/hefesto:hef.doctor` warns when a sandboxed command could write `.git/config`.
- **An app item and `--prepare` start from the integration branch too (HEF-88; `hooks/launch-item.sh`).** Both used to
  ignore a failed fetch and start from a stale branch, or from whatever the checkout had. On a board with a `branches`
  block they now make HEF-87's check before the claim, with its sentences and exit codes, and start from
  `origin/<branches.integration>` only. **Behaviour change there:**
  neither path starts a new item offline any more (exit 75, nothing claimed),
  and a leftover `worktree-<id>` branch whose work is all on `origin` is reset to the integration branch, not reused.
  A leftover that holds the item's spec, when the integration branch does not, is never reset: every launch refuses and
  names the `git worktree add` that restores the folder.
  **Known limit (HEF-92):** when the integration branch holds an older copy of that spec, the branch is still reset, and a
  newer plan or task list is missing from the new worktree. The commits stay on `origin`.

  On every board, a headless launch of an app item makes its new worktree after the claim. A launch refused by a person's
  block, the memory floor or a busy repository no longer leaves a worktree that the retry would enter at an old base.
  When the worktree cannot be made, the launch records a failed run, which releases the claim.
- **An item on a tasks board answers with its own heading (HEF-90; `hooks/status-board.sh`, `hooks/board-mark.sh`,
  `docs/hooks.md`).** `--item` and the other single-item reads, `--mark` and `--locate` took the first heading that
  mentioned the id, so AB-1 could get the text, hash, kind and priority of an "AB-2 — follow-up of AB-1" above it. An
  id now owns the heading in which it is the first id, the rule `--list` already used; an id that is only mentioned is
  "no such item", and `register` creates no entry for it.
  - **What may now be refused:** an id that owns two headings, such as one kept in TODO and also recorded in DONE, or
    a `### AB-1 notes` under `## AB-1`. The message names each `file:line`; reword or remove all but one. An id that
    `id_pattern` does not match (`AB-1a` under the default) is "no such item", as `--list` never showed it: set
    `id_pattern` in `.claude/project-status.json` to the ids the board uses.
  - An entry registered earlier from another item's text is refused at launch and at publish as
    "item text changed since claim": read the item, then re-hash it with
    `ledger.sh record <id> --body-file <raw text>`. Its recorded kind may be the other item's too: correct it with
    `ledger.sh record <id> --item-kind <kind>`.
  - `--mark` refuses a marker that itself matches `id_pattern`. A heading that already carries one
    (`## IN-REVIEW AB-1 — …`) is now owned by the marker, so AB-1 is "no such item"; the message names the `file:line`.
    Delete that marker by hand and set `orchestrate.publish_markers` to one that does not match.
  - **Upgrading:** a board whose `item_heading` holds a backslash escape (`^##\s`, `^##[ \t]`) may see an item's text end
    earlier, because `grep -E` now finds the end of an item as well as its start. A claimed item there reports
    "item text changed since claim" once: re-hash it as above. Write `[[:space:]]` for a blank or a tab. The default
    pattern has no backslash, so nothing changes under it.

### Upgrading

- Nothing to rerun and nothing to sign again: the lane settings and the autonomy grant are as in 11.1.0.
- On a board with a `branches` block, push the integration branch before the next launch, and read the two behaviour
  changes above (offline launches, `core.sshCommand`).
- On a tasks board, look for an id that owns two headings: its reads now refuse, naming both places.

## [11.1.0] - 2026-12-23

**The board's priority now decides what runs next, a builder hears the person's answers, the orchestrator settles a mechanical plan-review cap, and two security fixes close the destructive-command prefix to non-person sessions and treat CI logs as untrusted data.**

### Added

- **`next` follows the board's priorities and the person's order (HEF-40).** `ledger.sh next --stage plan|build`
  hands out the ids the person pinned first (`ledger.sh prioritize <id> [--first] --reviewed-by-human --by <name>`,
  person-only, recorded in `<ledger>/next-up/list.json`), then by priority (a `priority: P<d>` body line, or a
  `P<d>` token in the heading), then the board column (`doing`, `todo`, `backlog`) and the place in it, then age.
  `--stage deploy` keeps its order. `next --all` prints the whole order.
- **Build lanes take their own repositories' items.** `orchestrate.lanes.build` also accepts
  `{"<lane>": ["<repo>", …]}`; `next --stage build --lane <lane>` offers a lane only its repositories' items, and an
  item's `owner: <lane>` line sends it to that lane. A builder lane that passes no `--lane` is filtered as itself.
  This is routing, not enforcement.
- **`register` keeps an entry's steering current.** An existing entry's priority, board position and owner lane
  follow the board (nothing else; `.updated` is kept, so a reorder never counts as today's work), and
  `ledger.sh register --board` registers and refreshes the whole board in one call (exit 4 when an id was refused).
  On a GitHub board, an issue that fails the intake trust read never steers.
- **The orchestrator clears a mechanical plan-review cap** (HEF-84; `hooks/ledger-plancap.sh`, `hooks/ledger.sh`,
  `hooks/ledger-autonomy.sh`, `hooks/ledger-lanes.sh`, `hooks/launch-item.sh`, `hooks/session-launch.sh`,
  `commands/hef.orchestrate.md`, `docs/install.md`, `docs/hooks.md`). A `human:plan-review` block at the round cap
  whose last round asked for no decision is answered `--by orchestrator` with exactly one of two fixed texts —
  `apply the last round's changes and approve` or `approve the revision as it stands` — never free text. A decision in
  the round, a `NEEDS CLARIFICATION` marker, a `[DECISION]` or non-`none` `{kind: …}` tag, a `vulnerability` or
  `incident` item, a block below the cap or in a `person review` segment, and a second cap answer on the same log stay
  the person's. `answer` now stages the text outside the ledger folder and classifies it before placing it; the row
  records `cap_answer` and `cap_round` (segment, round, cap, the log's sha256), and the plan launcher turns it into a
  fixed instruction checked against the log. The merge form shows the cap approval.
- **`required:` and `optional:` per plan-review round** (HEF-84; `hooks/plan-review-lib.sh`, `commands/hef.review.md`):
  the reviewer marks a change the plan is sound without `[OPTIONAL]`; the round helper logs which numbered changes are
  required and which optional (unmarked = required), and refuses findings that forge either line.

### Fixed

- **A quoted `[DECISION]` no longer blocks a plan-review round** (HEF-84; `hooks/plan-review-lib.sh`): the round
  helper set `decision: yes` on any `[DECISION]` substring of the findings, so a change that only quoted the prefix
  blocked the item on a decision nobody asked for. It now counts only a numbered change whose text begins with
  `[DECISION]` (after list, quote or emphasis markup).
- **A build run that stops on a question now gets the person's answer (HEF-86).** `ledger.sh answer` recorded the
  answer and cleared the block, but only a plan run read it, so the next build run asked the same question again. Both
  plain implement prompts (the planned one and `/hefesto:hef.agent`) now carry every pending answer and change note,
  re-hashed and delimited as data, each decider under its own rule, and each answer beside the question it replies to.
  The builder records an answer in the spec's Clarifications (an owner amendment when it changes a requirement) and
  continues from where it stopped; a change note the plan does not reflect yet stops it on `human:plan-review`, since the
  plan is not the builder's to change. The ones the prompt carried are consumed when the run ends `pr` or `blocked`;
  `failed`, an infrastructure stall, and an answer recorded while the run was under way stay pending
  (`record --person-text-consumed` takes an optional `<answers>:<notes>` count for this). Merge-forward and rework runs keep their own rule. `answer` now says who reads the
  answer (the planner, the builder, or no run in that phase), and `reopen` marks the merged round's answers and notes
  used. **Upgrading:** an entry answered before this release whose answer file is gone or changed refuses its next build
  launch; restore the file, or run `ledger.sh record <id> --person-text-consumed` (it marks every pending answer and note
  of the item used) and answer again when the builder asks.

### Security

- **The `CLAUDE_ALLOW_DESTRUCTIVE=1` prefix is honoured only in a person's interactive session (HEF-75).**
  `block-destructive-commands.sh` reads the session kind from its own environment (`HEFESTO_WORKER`) and hefesto's
  session record, never from the command text. In a headless worker or a stage lane (`plan`, `build`, `deploy`),
  which could type the prefix from injected text, the prefix is ignored, and the denial no longer names it: it
  points to the safer form, or says to stop and report the command.
- **A floor no session lifts (HEF-75).** These commands are refused in every session, with or without the prefix.
  The person runs them in a terminal outside Claude Code:
  - a recursive `rm` of `/`, the home folder, a repository root (the main checkout too, from a worktree), or an
    ancestor of one;
  - a forced push (`-f`, `--force`, `--force-with-lease`, `+refspec`, `--all`, `--mirror`) to a protected branch:
    `main`, `master`, and what `ledger.sh branches` protects, in the pushed repository and its main checkout. A
    branch model that cannot be read refuses every forced push;
  - `mkfs`, and `dd` onto a device under `/dev/`.
- **Behaviour change:** a `--force-with-lease` push to a protected branch is no longer allowed from a session
  (spec D4). A lease to an unprotected branch still passes.
- The hook's reading of a command no longer loses live text: a backslash-newline continues the line, a here-string
  (`<<<`) is not a heredoc, a `<<-` terminator may be tab-indented, and quoted spans are read in one pass, so the
  apostrophe of a quoted `"don't"` no longer hides the commands after it. A quoted path with a space stays one word.
- **Behaviour change: text the hook cannot read reliably fails closed (HEF-75 amendment A1).** A command that
  mentions a floor command (a recursive `rm`, `mkfs`, `dd`, or a forced or mirror `git push`) inside a heredoc, a
  quote over several lines, a backslash-newline, an escaped quote, `$( )`, a backtick, `eval` or `sh -c` is refused as
  a floor command in every session. This includes a heredoc commit message that names such a command: commit it with
  `git commit -F <file>`, or run it outside Claude Code. Every command the previous hook refused is still refused, and
  an internal failure (an unset `HOME`, unreadable input) now refuses instead of letting the command through, on
  macOS `/bin/bash` 3.2 too: that bash ends its exit handler with status 0 after such an error, so the hook allows a
  command only through an explicit allow path and refuses any other way out.
- **Behaviour change:** `git push --mirror` is refused with or without `-f` (it overwrites every remote branch).
- **Behaviour change:** `rm -rf ./*` is now denied like `rm -rf .`, `./` and `*` (with the prefix, a person's
  interactive session may still run it); it was not caught before.
- **A CI log is untrusted data by mechanism, not only by prose (HEF-82).** `pr-watch.sh failed-log` prints the
  log's path, then the tail of the log stripped of HTML comments inside one per-call nonce block, as comment bodies
  already were; the raw log stays on disk as evidence, and a log cut at an unclosed `<!--` gets a fixed note that
  makes the check doubtful. `<pr>` and `--run` must be digits and `--tail` a positive integer (exit 2 otherwise).
  A check's `name`/`url` in `checks` and every gh error line the helper relays are limited to a safe charset.
  `strip_html_comments` now streams (a 200 000-line log: 98 s → 0.06 s on gawk) and `threads` keeps exiting 0 on
  an unclosed comment. `/hefesto:hef.babysit` says the worker never opens the raw log and treats CI labels as
  doubtful.

### Upgrading

- After upgrading, rerun `hefesto-setup.sh --lanes` in every lanes project: it pins the repo lists
  (`HEFESTO_LANE_REPOS`), and builder lanes stop with a message naming that command until then
  (`hefesto-setup.sh --check` reports the missing key).
- A `priority:` body line that is not `P0`–`P9` (`priority: high`) now refuses that item's registration until it is
  edited.
- **The autonomy grant goes stale once** (HEF-84): the preview now pins the plan-review cap answer (`plan_cap`), so a
  grant signed before this change no longer matches and every `--by orchestrator` form is refused until the person
  grants again — the orchestrator asks the grant form on its next pass (`ledger.sh autonomy preview`, then `grant`).

## [11.0.0] - 2026-12-12

**Merge checks now judge the pull request's own code, auto-merge is granted per repo, and a person can re-file an entry registered under the wrong repo.**

### Upgrading

- **This is a major release:** two things that worked on 10.0.1 need an action after the upgrade (HEF-67).
  - A lane merge check must name `{repo_path}`. `ledger.sh request --merge` and `--train` refuse a check that does
    not, so a check such as a bare `make test` has to become one that runs in `{repo_path}`.
  - `merge_by: auto` behaves as `person` until the person grants once more: `ledger.sh merge-auto preview`, then
    `merge-auto grant`. The preview now pins that the checks run in a worktree of the PR's head.
- Upgrade with no merge or train action taken. One taken before the upgrade is stopped at its next `heads`.
- Run `hefesto-setup.sh` again: it adds the ask rule for `record * --repo*` (HEF-66).

### Added

- **A person re-files an entry under the right board repo** (HEF-66; `hooks/ledger.sh`, `hooks/ledger-lifecycle.sh`,
  `hooks/hefesto-setup.sh`, `hooks/lane-lib.sh`, `docs/hooks.md`, `docs/install.md`, `commands/hef.orchestrate.md`). On an
  external board an entry's `repo` was written once, by `init`, so an entry filed under the wrong repo could never pass
  `human:merge`: `unblock --merge-sha` looked for the merge in the wrong clone ("not in this clone"). `ledger.sh record
  <id> --repo <name> --reviewed-by-human --by <name>` moves it.
  - Person-only and alone: a worker, a stage lane, the unsigned form, `--by orchestrator` and `--repo` beside any other
    `record` option are refused. Setup adds the ask rule `record * --repo*`, so even the unsigned spelling shows a dialog.
  - It is refused, with nothing written, for a name outside the board's `repos` map, an in-repo board, the repo the entry
    is already under, an owned or closed entry, a `taken` merge action, or an action file that is not valid JSON.
  - The move resets what the old repo derived: the verified head goes, the entry's `pending`/`approved` merge actions
    are withdrawn and their approvals consumed, and a `repo-changed` event records the move. `.worktree`, `.branch` and
    `.spec_root` are kept; the success line names each one with the option that re-records it.

### Changed

- **Auto-merge is granted per repo (HEF-65).** On a board that feeds several repositories, one repo whose integration
  branch is `main`, the final environment or a `branches.protected` match no longer refuses the whole
  `ledger.sh merge-auto preview`. The preview and the grant pin the eligible repos under `repos` and list every
  other repo under `person`, with its integration branch and reason. The grant message names both. An entry on a
  person repo falls back to `human:merge` (exit 2, "repo <name> is merged by the person — <reason>"), and
  `gh pr merge` never runs for it. The preview still refuses when no repo is eligible, naming each repo and its
  reason, and on a misconfiguration (no GitHub origin, an invalid branch model, a refused merge check).
- **`ledger.sh merge-by --entry <id>`** resolves `auto` only when the grant pins that entry's repo. Otherwise it
  resolves `person`, naming the repo. The verify and deploy launcher ask it for their entry, so a verify pass on a
  person repo blocks `human:merge` at once. An entry whose repo the board does not feed is refused by `merge-by
  --entry` and by `automerge`, under every `merge_by`, before anything is recorded. Its value is never echoed.
- The grant stays valid while the eligible repos and their pins, the checks and the lane modes are unchanged. A
  change confined to the person list does not ask again. A grant given before this change stays valid.

### Fixed

- **The commit hook's delta gates no longer block a merge commit for files only the base changed** (HEF-68,
  `hooks/quality-before-commit.sh`). In a merge commit `HEAD` is the branch, so the complexity and file-length gates
  judged a file the base changed against the branch's old copy, and the base's own debt read as "made worse by this
  commit" ("0 → 3 functions over the limits", "543 lines of code … it had 457") — seen twice in one day on a lane.
  - The parents are `HEAD` plus every commit in `MERGE_HEAD`, found with `git rev-parse --git-path`, so a linked
    worktree and `git -C` work.
  - The hook does not read the `git commit` command to learn which copy it records (`-a`, `-i`, pathspecs): in a
    merge it judges both. A file is skipped by both gates, with no error and no advisory, only when its staged copy
    AND its working-tree copy are identical to a `MERGE_HEAD` commit's; a symlink is compared by its target string,
    never read through. Any other file — including a tracked file changed only in the working tree and a conflicted
    file never `git add`ed — is measured on the worse of its staged and working-tree copies.
  - That file is compared with the worse parent's count; the comparisons themselves are unchanged, and outside a
    merge nothing changes.
  - In a merge the working-tree copy is read from the top of the work tree, so a commit from a subdirectory (its
    cwd, or `git -C sub`) is judged too; a parent that holds the file under its old name (the branch renamed it) is
    read by that name; and the repository's own filter drivers never run — the hook runs outside the sandbox.
  - The cost, accepted: in a merge, a plain commit is blocked when an unstaged edit made a file worse than both
    parents. The message says the working-tree copy was measured and names the way out (stash or restore the unstaged
    change, or stage it and fix it).
  - A new test part (`tests/smoke-merge-gates.sh`) builds real conflicted merges, including `git -C`, a linked
    worktree, an octopus `MERGE_HEAD`, a grown working tree under a plain commit and `-a`, a base-only symlink, an
    unmerged file, working-tree-only files, a staged copy missing from the working tree, a commit from a subdirectory,
    a clean filter, a file the branch renamed, and an unstaged edit outside a merge, with eighteen mutants:
    identity off (with the parents at `HEAD` only), parents at `HEAD` only, parents at `MERGE_HEAD` only, merge
    detection off, only the first `MERGE_HEAD` line read, identity on the staged copy alone, the working-tree copy not
    measured, a symlink read through, working-tree changes not listed, each gate reading the staged list only, the
    staged copy not measured, a file missing from the working tree skipped, an unmerged file not judged, the merge
    file list used outside a merge, the filter drivers left on, renames not followed, and the working tree read from
    the cwd.
- **A builder's question to the person now lands in the ledger** (#184; `hooks/session-launch-forward.sh`). An
  implement run or lane that ends `blocked` on a person (`human:clarify`, or no kind, which is `human:intake`) writes
  its question (or summary) to `<ledger>/<id>.question-<n>.md` and sets `blocked_on.question_path`, as the planner
  already did. Only merge-forward and rework runs did it: a plain run recorded `question_path: null`,
  `ledger.sh questions <id>` exited 1, and the orchestrator had to read the builder session's scratchpad.
  `ledger.sh questions <id>` (`hooks/ledger-lanes.sh`) now serves any `human:*` block but `human:merge`, so a
  `human:intake` question prints too.
- **Merge checks read the pull request, not the shared clone** (HEF-67; `hooks/ledger-recipes.sh`,
  `hooks/ledger-actions.sh`, `hooks/ledger-automerge.sh`). `{repo_path}` in `orchestrate.merge.checks` was the shared
  clone's top level, so a check judged whatever the clone had checked out: a clone 255 commits behind failed a correct
  PR, and after a fast-forward a check compared the base with itself. Every merge check — lane merge, train and
  auto-merge — now runs in a detached worktree at the PR's pinned head under `<git-common-dir>/hefesto-checks/`,
  created at `action take` (auto-merge: before its checks, after a bounded `origin` fetch), re-verified at `heads`, and
  removed on every end (done, stop, a moved head, a stopped state step, a failed or timed-out check, an exit). A head on
  no branch is fetched by `refs/pull/<n>/head`; a failure to make the tree is a refusal naming git's last line, never
  a fallback to the clone; the clone's own hooks never run on that checkout, a `filter.*.smudge|process` in its
  local or worktree config refuses it, and a symlink in the PR is written as a plain file, so it cannot point the
  check back at the clone. **Action needed:** a lane merge check must now name `{repo_path}` (`request --merge` /
  `--train` refuse one that does not); `merge_by: auto` behaves as `person` until you re-grant once
  (`ledger.sh merge-auto preview`, then `merge-auto grant` — the preview now pins `check_tree`); and upgrade with no
  merge or train action taken — one taken before the upgrade is stopped at its next `heads`. A `take` refusal that
  cannot be retried names its way out: `ledger.sh request <id> --merge --supersedes <aid>`.

### Known issues

- **HEF-64:** two findings on `record <id> --repo` (HEF-66) are open. An id typed in another letter case skips the
  entry's merge actions, and a `request --merge` made at the moment of a re-file survives it with the old repo in
  its scope.

## [10.0.1] - 2026-12-09

**A hotfix: lane merges stopped because the GitHub CLI 2.106 began printing a hint on stderr that `pr-watch.sh` read as part of its JSON.**

### Fixed

- **`pr-watch.sh` reads past the GitHub CLI's new stderr hint** (`hooks/pr-watch.sh`). gh 2.106 prints a "hint: … gh
  event listen …" block on stderr after a PR read. pr-watch captured some reads with `2>&1`, so the hint landed in front
  of the JSON, `jq` failed, and `pr-watch.sh state` died on every PR. That stopped every lane merge, because a merge
  action's first step is `state`.
  - Reads (`state`, `resolve`, the checks fallback, `threads`) now take stdout alone. When one fails, it runs again
    for its stderr, with the hint lines dropped.
  - The two posting calls (`comment`, `reply`) cannot run twice. They keep stdout and stderr together and print the
    last line that is a bare URL.
  - A test fake that prints the hint on every call, plus two mutants.
- **The suite passes on macOS again** (`tests/smoke-plan-review.sh`). 10.0.0's "cut back under pipefail" mutant needs
  a pipe that fails when `head` stops reading, as on Linux. On macOS `/bin/bash` 3.2 that pipe exits 0, so the mutant
  was equivalent and smoke-macos failed. The mutant now runs only where a probe shows the pipe failing.

## [10.0.0] - 2026-12-09

**You decide four kinds of thing, and the orchestrator decides the rest. Single-lane mode runs as a driver script, and two ledger commands change their spelling, hence the major version.**

### Upgrade

- **This is a major release:** two ledger commands changed. `supersede` takes its target as `--with <id2>`, since
  `--by` now names who decided. And `drop`, `fold` and `supersede` need the person's signed form. A script or a habit
  using the old spellings is refused with a message naming the new one.
- Run `hefesto-setup.sh` again in each project, in a terminal, and reopen the lanes: it allows the delegable verbs'
  `--by orchestrator` form, keeps an ask rule on their `--reviewed-by-human` form, adds the asks for
  `ledger.sh autonomy grant` and `revoke`, and drops the old `unblock … --merge-sha` and `record … --rfc` asks.
- Nothing is delegated until you sign the grant: the orchestrator shows `ledger.sh autonomy preview` once as a kind 1
  form, and **Turn on** runs `ledger.sh autonomy grant --sha <12+> --reviewed-by-human --by <name>`.

### Added

- **Who decides: the person decides four kinds, the orchestrator the rest** (HEF-61; `hooks/ledger-autonomy.sh`,
  `hooks/ledger-autonomy-cmds.sh`, `commands/hef.orchestrate.md`, `docs/install.md` §7 step 8d). The four kinds:
  1 architecture/security, 2 task kind/priority, 3 promotion, 4 dangerous step — plus any
  `orchestrate.autonomy.kinds_add`. Every form is labelled `kind <n> · <name>`, and the person's command passes
  `--decision-kind <n>`; no routine check-in is asked. Each delegable verb takes one of two **decider forms**:
  `--reviewed-by-human --by <name>` (the person, a dialog) or `--by orchestrator` (delegated, no dialog), and the
  record carries `by`, `decider` and `autonomy_class` or `decision_kind`.
- **The autonomy grant** (`ledger.sh autonomy preview | grant --sha <12+> --reviewed-by-human --by <name> | revoke
  --reviewed-by-human --by <name> | show | classify <subcommand> <args…>`). Config alone delegates nothing: the grant
  pins `orchestrate.autonomy` (`hosts`, `reversible`, `channels`, `read_paths`, `kinds_add`), the fixed reads and
  tests tables, each board repo's branch model and its `sandbox.excludedCommands` programs; any change makes it stale
  and every `--by orchestrator` form is refused until it is granted again. A malformed `orchestrate.autonomy` is
  refused naming the key.
- **A deterministic classifier** decides what `--by orchestrator` may do: `unblock <id> --merge-sha <sha>`
  (`merge-record`), `record <id> --rfc` (`rfc`), `revise` (`rework`), `op close|drop` on an op (`owned-op`),
  `answer` when every planner question is tagged `{kind: none}`, and `approve` when every scope command is a read
  from the fixed table, a test from the fixed list, or a granted reversible or channel pattern. A train or merge
  scope, or a command naming the final branch, an environment, `main`/`master` or a protected branch, is kind 3;
  anything else is kind 4 and asked. HEF-28's standing read-only grants fold in as the fixed reads table
  (`journalctl`, `systemctl status`, `docker ps|logs|inspect --format`, `kubectl get|describe` with `-n`, `-o`, `-l`
  only and never a secret, `curl -I`, `dig`, `cat` under a granted `read_paths` prefix, `ps`, `df`, `free`,
  `git status|log`), locally or behind `ssh <granted host>`. A granted reversible or channel command is exact
  (Amendment A5): no `*`, matched word for word; a wrapper program (`sudo`, `nice`, `env`, `timeout` …) is kind 4;
  `ssh` and `curl` reach granted hosts only, `localhost` and the metadata address included; every option of `docker`,
  `kubectl`, `systemctl`, `journalctl`, `curl`, `dig` and `git` must be on that program's allowlist. A `kinds_add`
  pattern also matches the remote command behind `ssh <host>`, and an answered `{kind: 1}` question stays the person's.
- The planner commands tag every open question `{kind: 1|2|3|4|<added>|none}`, and a real architecture or security
  alternative is raised as `{kind: 1}`, never decided in the plan. Two evals guard it:
  `orchestrator-delegates-routine` and `planner-raises-kind-1`.
- The trust model (Amendment A2): the orchestrator session is the person's agent, and question tags are hints it
  reads, not a security boundary. Every answer record carries `question_sha256`, the hash of the question it answered.
  The mechanical guards stay: a git push is delegable only as a bare `git push origin <branch>` (`/usr/bin/git push` and
  `ssh <host> git push` are kind 3), and an approved push gets no run-time grant once the lane's repository sets
  `push.default upstream` or a `remote.origin.push` refspec. A delegated `answer` or `revise` keeps the stall counters.
  A launched worker is refused `record --body-file|--body-from-board` in every project. The plan launcher refuses a
  symlinked `.questions` folder or file name.

- **`docs/upgrade.html`, the upgrade runbook as one page** (English or Portuguese, macOS or Linux, chosen at the top
  or by `#pt-linux`-style links): let Claude guide it with `SETUP.md`, or the installer by hand, what to do depending
  on the version you start from, and what to do when something goes wrong. Open it rendered through raw.githack.com.
- **Single-lane mode runs a driver script instead of prose** (HEF-59; `hooks/lane-driver.sh`,
  `commands/hef.orchestrate.md`, `docs/quickstart.md`). `lane-driver.sh run [--once] [--interval <s>] [--dry-run]`
  reaps dead claims (`ledger.sh reap`), then launches plan and build runs — chaining verify after a build, sending a
  FAIL to rework — while the host and the stage have room, and stops when nothing is runnable without the person. It
  writes no entry and runs no person-only command; one driver per ledger (a lock: a second one exits 75). On stop it
  prints `⏸ <id> · <kind>`, `▷ <id> · awaiting deploy (PR <url>)`, `✖ <id> · exit <rc> — <first stderr line>` or
  `idle`, and exits 0, 1 (an error, or only `✖` left) or 75. The orchestrator's step 3 runs it in the background when
  no stage lane is open, in place of the plan and build launches and of the 10-minute unowned-verify rule; deploy
  stays the orchestrator's. `ledger.sh next` exits 3 for nothing to dispatch, so 1 is always an error, and takes
  `--skip <id>,…`; plan and verify claims stall at the 4th attempt (`.role_attempts`). `hefesto-setup.sh` allows and
  sandbox-excludes the driver beside `session-launch.sh` (and `--remove` takes it out); re-run setup after upgrading.
- **`orchestrate.tests`: the project's test suite before the verifier** (HEF-59; opt-in, off by default;
  `docs/quickstart.md`). A one-line command from the board config (never the branch) that every headless verify
  launch runs first, in the verifier's folder, under `orchestrate.tests_timeout_min` (1–240, default 30) with the
  worker environment: a red or timed-out suite is gate `tests` FAIL and a rework round with no verifier session spent.
  It runs the branch's code outside the worker sandbox as your user, so the worker sandbox no longer bounds the
  builder in that project; while it runs it holds a `max_concurrent_runs` slot.
  In a set-up project a lane's launch runs only the command `hefesto-setup.sh` pinned (`HEFESTO_TESTS_SHA`): after
  setting or changing `tests`, re-run setup to accept it — `--check` names a stale pin.

### Changed

- **Breaking: `supersede` takes its target as `--with <id2>`** (HEF-61). `--by` now names the decider on every
  verb; `supersede <id> --by <id2>` is refused with a message naming `--with <id2>` and
  `--reviewed-by-human --by <name>`. The target is recorded as `.terminal.with`; old entries keep `.terminal.by`.
- **Breaking: the person's form is required on the lifecycle verbs** (HEF-61). `drop`, `fold`, `supersede` and
  `reopen` need `--reviewed-by-human --by <name>` (`reopen` is person-only, the owner's decision of 2026-12-05) and
  refuse `--by orchestrator`; they record the name given (`terminal.by_person`, `followups[].by`) with
  `decider: "person"`, no longer `$USER`. The bookkeeping verbs — `approve`, `answer`, `revise`, `op close`,
  `op drop`, `unblock --merge-sha`, `record --rfc` — need a decider form: neither form, both, a name without
  `--reviewed-by-human`, or `orchestrator` as a person's name is refused.
- **A delegated scope is exact and plain** (HEF-61). For `approve … --by orchestrator`, every command of the scope is
  words joined by single spaces, each in `[A-Za-z0-9_./:=@%+,-]` (the fixed `docker inspect --format` literals the one
  exception): no quotes, no `*`, no tab, no shell metacharacter. Anything else is kind 4 and asked.
  The one delegable `git push` is `git push origin <branch>` — four words, a plain ref naming no guarded branch;
  any option, `:` refspec, other remote, or a repo whose `push.default upstream` / `remote.origin.push` remaps it is
  kind 3. An `ssh` host is checked before any granted pattern, and `sandbox.excludedCommands` entries in the prefix
  form (`docker:*`) and an external board's own settings are pinned.
- **A planner's questions are written under the spec folder** (HEF-61). The plan launcher writes a blocked planner's
  question file to `<spec_dir>/.questions/`, so an all-`{kind: none}` block can be answered `--by orchestrator`;
  an answer or revise recorded that way reaches the planner as the orchestrator's, never the person's.
- **`SETUP.md` guides an upgrade to the end, not only the wizard run.** Step 1 also lists the wizard's last
  backups (`backup: … hefesto=<version>`), so after the restart Claude still knows the version the engineer came
  from. A new Step 3b relays only the CHANGELOG's Upgrade, Upgrading, Breaking and Migration notes between that
  version and the latest, checks each project already set up with `hefesto-setup.sh --check`, has the engineer
  re-run setup where it is not `setup: ok` (with `--lanes` when the project runs four lanes), and reopens the lanes.
  Step 2 covers the wizard stuck after `Successfully updated marketplace` (macOS has no `timeout`), and the
  intro says not to open Claude in the hefesto folder itself, where a stray change makes the next upgrade stop.


### Fixed

- **Three HEF-61 follow-ups: the plan question file and an answered kind-1 clarification** (HEF-63,
  autonomy-followups FR-001..006; `hooks/spec-root-lib.sh`, `hooks/plan-review-lib.sh`, `hooks/session-launch.sh`,
  `hooks/ledger-autonomy.sh`). (1) The `human:plan-review` review tail was appended with `>>` to the question file
  after it was placed under `.questions/`, following a link planted there in between. The launcher now composes the
  tail first, and `plan_question_write` stages summary + tail in one open in the ledger folder before placement.
  `prr_append_question_tail` is now `prr_question_tail_text`, which only prints. (2) Placement checked the folder and
  then linked by path, so a `.questions` swapped for a link in between received the file. `plan_regular_place` now
  links from inside a subshell pinned to the checked physical folder, then confirms that the name is the staged file
  (`-ef`) and that the working directory, read by getcwd, is still that folder. On a mismatch it removes the link it
  made and keeps the ledger copy. The cross-filesystem stage name is now 16 random hex digits from `/dev/urandom`
  instead of `$$.$RANDOM`, and the file is created in one exclusive open. (3) An answered `### CLR-n … {kind: 1}`
  heading was skipped as an answered record, so a block whose other questions were all `{kind: none}` was delegated.
  A CLR heading tagged `{kind: 1}`, in any case or spacing, is now counted; other CLR headings are still skipped.
  The board item counts nine findings but describes only these three. The other six need their text on the board
  before they can be planned.

### Known issues

Two items were merged at their rework cap. Their reproduced findings are on the board, to be fixed in a 10.0.x
release:
- **HEF-62:** `lane-driver.sh` relays raw stderr from ledger and launcher calls in three places, and three tests are
  missing.
- **HEF-64:** the rest of HEF-61's and HEF-63's findings:
  - an HTML-comment spelling that hides a kind-1 question;
  - the wrapper check looks only at a command's first word;
  - the 8,000-byte cut can land mid-tag;
  - a race window that leaves a hard link in the worktree;
  - test gaps;
  - board text whose comment stripping silently drops the rest of an item.

## [9.6.1] - 2026-11-30

**Merge-forward fixes: the six defects HEF-58's exhaustive review reproduced on the code shipped in 9.4.4–9.6.0, plus a suite that now fails when a test part calls a command that does not exist.**

### Fixed

- **The merge forward's cap counts per PR, whatever the URL's spelling** (HEF-60, merge-forward-fixes FR-001;
  `hooks/ledger-lifecycle.sh`). The cap of 3 compared URLs case-sensitively, so `ledger.sh record <id> --pr
  https://GitHub.com/Acme/App/pull/7` gave the same PR a fresh count and a 4th forward moved with no `--past-cap`
  signature. The key is now the PR's host (no `www.`, no trailing dot), owner and repo lower-cased and its number as an
  integer, taken from the recorded URL and from the forge's own `url` in the live state; new `.forwards[]` rows also
  record that `forge_url`. Rows from 9.4.4–9.6.0 are keyed at read time, with no migration.
- **A merge-forward refusal that no retry can change is now a conflict block** (FR-002–FR-004). A recorded PR URL
  that is no `https://<host>/<owner>/<repo>/pull/<n>` (a port included — `https://git.example.com:8443/…` is not
  supported), a head or base name git refuses, and a head that is no full sha all used to `die`. The deploy stage then
  redispatched the entry on every pass, because the routing caller swallows the refusal by design. Each one now
  writes one `conflict` block whose question says why, and `next --stage deploy` stops returning the entry. The URL
  block is written with no live read and may replace `human:merge`; the URL itself is never echoed. Transient
  refusals (a live verdict that is no longer conflict/behind, a failed `pr-watch.sh` read) still exit non-zero with
  the entry byte-identical.
- **A merge forward no longer erases a write made during its live PR read** (FR-005). `forward` read the entry,
  spent seconds in `pr-watch.sh state`, then rewrote the entry from its snapshot, so a `ledger.sh claim` landing in
  between was lost. The write now goes through one commit point: it takes the claim lock after the live read and
  writes only when the entry is byte-identical to the snapshot. Otherwise it refuses, naming what changed. A lock held
  by another process refuses as `ledger forward <id>: …`, and no exit path leaves the lock behind.
- **A branch git accepts and the shell cannot read is merged forward** (FR-006; `hooks/ledger-lifecycle.sh`,
  `hooks/ledger-rework.sh`, `hooks/session-launch-rework.sh`). `feat+x`, `user@fix`, `a=b`, `x,y` and `p%20` were
  blocked `conflict`. A plain ref is now any git branch name made of `A-Za-z0-9 . _ / - + , = @ %` with no leading
  `-`, `+` or `=`. Forward and `ledger.sh rework` share the class (`HEF_PLAIN_REF_RE`) and the URL shape
  (`HEF_PR_URL_RE`), and the rework launch keeps a pinned copy that the suite compares, so a `feat+x` rework launches
  its prompt.
- **Two mutation checks that could never report a survivor now can, and the suite proves it** (FR-007–FR-009;
  `tests/smoke-forward-fixes.sh`, new part 17c). The URL-shape check piped into `grep -q` under `pipefail`, and the
  D13 builder-claim check ran on a claim that had silently been refused. Both moved to part 17c, the first with its
  output captured, the second with its fixture's claim asserted. Each also runs once against a sham mutant that
  leaves its guard intact, and must report it.
- **`review-repro.sh`'s `unset OLDPWD` is pinned by a test** (FR-010; `tests/smoke-code-review-security.sh`): a recipe
  that `cd "$OLDPWD"`s and writes leaves the real worktree untouched, and the mutant that drops the `unset` is caught.
- **An undefined command in a test part fails the suite** (FR-011, FR-012; `tests/smoke-cnf.sh`, `tests/smoke.sh`).
  A part that called a function nobody defined printed `command not found`, ran nothing, and left tier 1 green. The
  suite's stderr is now teed into a log and scanned for bash's `<file under tests/>: line N: <cmd>: command not
  found`, and on bash ≥ 4 a `command_not_found_handle` also records calls whose stderr is redirected. Each hit is
  one FAIL. A self-test runs fixture parts in child shells and catches the mutants that empty the scan, delete the
  handler or the tee, or unwire `cnf_start` / `cnf_finish`. **Limitation:** on macOS `/bin/bash` 3.2 (no such
  handler) an undefined call whose stderr is redirected or captured is not seen, nor a call in `smoke.sh`'s own body
  when the suite runs as `cd tests && bash smoke.sh`. Linux CI (bash ≥ 4) sees both. The first full run with the scan
  live surfaced no existing hit.
- **`tests/smoke-code-review.sh`'s CHANGELOG check no longer pipes into `grep -q` under `pipefail`**: once the
  `[Unreleased]` section grew, `sed` died of SIGPIPE and the check failed on a CHANGELOG that held the text. It now
  matches captured output.

## [9.6.0] - 2026-11-29

**A code review now blocks only on what five independent finders report and a fresh verifier tries to reproduce, and the verify worker that runs those reproductions can no longer write the code it is judging.**

### Added

- **The code review is exhaustive and reproduces what it blocks on** (HEF-58; `commands/hef.review.md`,
  `agents/code-reviewer.md`, `docs/agents.md`, `docs/commands.md`). In code mode, `speckit-helper.sh review-route`
  sends an item routed `light` or `full` (or a branch whose spec folder holds `spec.md`) to one round of five finders
  in a single message. Four of them read through one lens each (`input-and-security`, `state-and-lifecycle`,
  `spec-deviation`, `test-integrity`) and a fifth, cross-tier finder runs at `model: opus` over all four. Each
  finder lists every candidate defect with a recipe. Verifiers then run each blocking recipe through the new
  `hooks/review-repro.sh` on a scratch copy inside the sandbox and mark it `REPRODUCED`, `UNREPRODUCED` or
  `REFUTED`. `speckit-helper.sh code-review-check` decides the verdict from those statuses: an `UNREPRODUCED`
  blocker still blocks, and a malformed or incomplete report is `INCOMPLETE`, which a verify run records as gate
  `review` FAIL. A preflight `review-repro.sh 'true'` call checks whether recipes can run. Where none can (outside
  the sandbox, as in an eval), the round still runs with reproduction unavailable: every blocker is `UNREPRODUCED`
  and still blocks, and the report opens with the cause and its fix. `--inline`,
  fix-routed items and branches without a spec keep the single reviewer, and plan mode is unchanged. In a lane,
  `lane-guard.sh` admits the check's heredoc and the `review-repro.sh '<recipe>'` call by their exact shapes, and
  `hefesto-setup.sh` allows `review-repro.sh`.
- **Review replay evals** (`evals/review-replay-*`, `evals/review-control-*`, `tests/fixtures/review-replay.sh`,
  `evals/README.md`): 15 per-defect cases from the rejected rounds of three earlier items, 3 item replays at each
  item's first rejected commit, 3 controls at the merged heads, and the permission probe. They are graded on the
  spawns and on the defect reported as a blocker. Reproduction is not graded, because the eval sandbox has no
  writable scratch folder. First results (2026-11-26, in `evals/README.md`): the d22-3 case found its defect in 3 of 3 runs and the HEF-22 item replay found 3 of 3; the HEF-25 and HEF-31 item replays each missed at least one defect, and the controls over-block in the eval sandbox. The other 14 per-defect cases are not yet measured.

### Security

- **The verify worker's sandbox denies writes to the worktree and the repository's git folders** (HEF-58 rework 6;
  `hooks/launch-item.sh` `verify_deny_write`, the launcher's settings line). A review recipe is derived from an
  untrusted diff; before this, one could write the real worktree through an absolute path, a symlink or
  `git -C <worktree> config|commit`, and a `core.hooksPath` set there would run in every later git call. The other
  roles keep their writable worktree. `review-repro.sh` stays the second layer: it keeps its own output and its
  "before" checksums in shell variables the recipe cannot reach, checks `.git` HEAD, config, index and hooks after
  every recipe (exit 3 naming the file), and runs git with `core.fsmonitor=false`.
- **The lane-guard heredoc exception is an allow-list** (rework rounds 2 and 5): its matching runs under `LC_ALL=C`,
  and any byte outside printable ASCII, tab or newline on the head line or a delimiter-candidate line refuses the
  command. This closes the CR, FF/VT and Unicode-space bypasses as a class.
- **`code-review-check` fails closed** on any line it cannot read, accepts only the five named finders on one
  `Finders:` line, and treats a tagged finding under Open questions as `INCOMPLETE`.

## [9.5.0] - 2026-11-23

### Added

- **A verify FAIL goes back to the builder by itself** (HEF-57; `commands/hef.orchestrate.md`, `docs/hooks.md`,
  `docs/install.md`, `docs/quickstart.md`, `docs/architecture.md`). `ledger.sh rework <id>` — the verify launcher's
  own move, no allow rule — sends a `verify` entry whose latest verdicts FAIL back to `implement` with a generated,
  hashed rework brief of the failed gates' evidence and an open `.reworks[]` row; a refusal falls back to today's
  `verdict` block. The next implement launch is a rework of the same PR (the sourced `hooks/session-launch-rework.sh`):
  the builder fixes the findings on the same branch and the verifier checks the new head. A finding the builder
  disputes, or whose fix would change the spec or plan, is not fixed: it comes back as `human:clarify` with a
  question, and the person's answer is a ruling handed to the next rework and verify runs as data
  (`hooks/rework-pairs.sh` pairs them); a verify handed a ruling records verified head `none`, so it never takes the
  `merge_by: auto` path. `orchestrate.verify_rounds` (default 3, an integer 0–10; `0` = every FAIL blocks, as before)
  caps the rounds since the last reopen; past it, one `verdict` block whose open findings `ledger.sh questions <id>`
  prints, and the orchestrator's form offers **Another round** (`rework <id> --past-cap --by <name>`, a person's
  signature) · **Re-verify** · **Later**. The move lives in the sourced `hooks/ledger-rework.sh`; `hefesto-setup.sh`
  asks on `rework … --past-cap`.

## [9.4.4] - 2026-11-22

### Added

- **`ledger.sh publish` can commit the marked column on an external board** (HEF-16; `docs/install.md` §7 step 13,
  `docs/hooks.md`). Opt-in with `orchestrate.publish_commit: true` (the JSON boolean; the string `"true"` is off): one
  path-limited commit `board: <id> <marker>` in the board repo, on its checked-out branch, never pushed, unsigned and
  with the board repo's hooks not run; the ledger process needs a git identity. Refused before marking, nothing
  written, for a dirty or untracked column, a column with a git `filter` attribute or outside the board repo, a merge,
  rebase, cherry-pick or revert in progress, a detached HEAD, or a `--mark` path that differs from the located one. A
  failed commit restores the column and records nothing, so the next pass retries; a mark that changes nothing records
  `published` without a commit; one publish at a time per ledger. In-repo boards only mark, and say so. The logic lives
  in the sourced `hooks/ledger-publish.sh`.
- **`status-board.sh --locate <id>`** prints where `--mark` would write — the column file name and its absolute,
  symlink-resolved path, or `done` for a DONE item — and writes nothing; `--mark` now prints that path as a second
  `path:` line. Both live in the sourced `hooks/board-mark.sh`, which must sit beside `status-board.sh`.
- **`/hefesto:hef.implement` accepts the light path** (HEF-17). With `spec.md` and a `tasks.md` that carries the light-path header `/hefesto:hef.tasks` writes, and no `plan.md`, it runs the tasks from the spec and the tasks' own target files; before, it said all three files were required, so the `/hefesto:hef.agent` Light route stopped there. The full path is unchanged. A `tasks.md` without the header and no plan is still refused. `speckit-helper.sh check-implement-inputs` answers `FULL_PATH`, `LIGHT_PATH`, `NO_SPEC_FOR_BRANCH`, `NO_TASKS_FOR_BRANCH` or `NO_PLAN_FOR_BRANCH`. `hefesto:workflow` still reads `plan.md` on the light path (deferred).
- **A PR behind or conflicting with its base merges forward by itself** (HEF-31; `docs/hooks.md`, `docs/install.md`,
  `docs/quickstart.md`). `ledger.sh forward <id> --verdict conflict|behind` moves a `pr` entry back to `implement`
  when the live `pr-watch.sh state` agrees, with a generated, hashed brief and an open `.forwards[]` row; the
  babysitter's step 4, the deploy launcher, a lane merge action's step 1 and `action stop --block conflict` call it.
  The next implement launch is a merge forward of the same PR (the sourced `hooks/session-launch-forward.sh`): `git
  merge`, never a rebase or a force push; mechanical conflicts resolved, a two-sided conflict or a red suite aborted
  and returned as `human:clarify` with a question (`ledger.sh questions <id>`); an outcome `pr` on the same URL marks
  the row consumed and the verifier re-checks the new head. A 4th forward on one PR, or no worktree on its head
  branch, blocks `conflict` instead; the orchestrator's `conflict` form offers **Merge forward**
  (`--past-cap --by <name>`, a person's signature) or **Retry** when the PR is no longer behind or conflicting.
  `hefesto-setup.sh` allows `ledger.sh forward` and asks on `forward … --past-cap`; `--check` reports an allowlist
  written before it.

### Changed

- **`pr-watch.sh state` reports `behind`** (GitHub's `BEHIND`) as its own verdict, where it read `mergeable` before;
  `ledger-automerge.sh` treats `behind` as a conflict, and the deploy launcher no longer blocks a `conflict` PR —
  it sends it back to the build stage (HEF-31).

## [9.4.3] - 2026-11-18

### Fixed

- **An incident or vulnerability item can no longer be relabelled to skip its own gate** (HEF-54; `docs/hooks.md`,
  `docs/install.md`). Any session could run `ledger.sh record <id> --item-kind feature` on an incident, and under
  `merge_by: auto` automerge then merged it without the incident gate. Now a change away from `incident` or
  `vulnerability` (to any other kind, incident ↔ vulnerability included) is refused, nothing written, unless it is a
  person's `record <id> --item-kind <k> --reviewed-by-human --by <name>` — refused inside a launched worker, with
  either flag alone, or without `--item-kind` — or the launcher's own record. `init` now records the kind as
  `intake_kind` too; only a signed or launcher change rewrites it, and that change appends an `item-kind-changed`
  event. `automerge` requires the gate of both `item_kind` and `intake_kind`. `intake_kind` is a second layer behind
  the `record` guard: it catches a future unguarded writer, not a session that can write the ledger file itself (that
  folder is outside every sandbox's write set). An entry recorded before this release has no `intake_kind` and falls
  back to `item_kind`, so a downgrade made before it is not detected: check the incident and vulnerability entries
  recorded before this release.
- **The macOS portability guard reports a `case` inside a `$( … )` in `hooks/*.sh` and `install.sh`** (HEF-55, found
  on PR #212; `tests/smoke.sh`). macOS `/bin/bash` 3.2 ends the substitution at the case pattern's `)`, and the
  existing per-line check could not see a `$(` opened lines earlier. The remedy it names: a function the substitution
  calls.

### Upgrade

- Run `hefesto-setup.sh` again in each project, in a terminal: it adds the ask rule for `record … --reviewed-by-human`.
  Until then the signed kind change matches the `record` allow rule and shows no dialog.

### Known issues

- **A kind can still be fixed at `feature` at intake.** `init` is open to any session and takes `--item-kind` from its
  caller, and `register` leaves an existing entry alone, so a session that runs `init <id> … --item-kind feature`
  before the orchestrator registers an incident fixes both kinds at `feature`. A follow-up item will make `init` read
  the board's kind. Until then, keep `merge_by` on `lane` on a board that carries incident or vulnerability items.

## [9.4.2] - 2026-11-17

### Added

- **A launched run survives the orchestrator and never starves the host** (HEF-25; `docs/quickstart.md`,
  `docs/hooks.md`). On a 24 GB host systemd-oomd killed the orchestrator's scope twice in one minute, and every worker
  died with it: `session-launch.sh` ran them as children in the same cgroup and process group. Now:
  - the run tail (claim, worker, lease, transcription) re-executes itself detached — `systemd-run --user --scope …
    -- setsid -w` when the user manager answers (with `OOMPolicy=continue` on systemd 253 and later, so one tool the
    kernel kills for memory does not stop the run), else `setsid -w`, else attached with one note — writes its output
    to `<runs>/<id>.<tag>.launcher.out|err`, and the caller relays it and exits with its code. Closing the
    orchestrator stops no worker; `kill <owner.pid>` (from `ledger.sh show <id>`) stops a run, which records exit 143;
  - `orchestrate.max_concurrent_runs` (1–8, default 2): `ledger.sh claim --pid` refuses `busy:` once that many
    launched runs are live across the ledger — every repository and role, verify included; interactive claims are
    not counted;
  - `orchestrate.min_free_mb` (default 4096 MiB, 0 = off): a launch is refused while `MemAvailable` is below it or
    PSI memory `some avg60` is over 50. Both refusals exit **75** (busy, nothing claimed or recorded);
    `/hefesto:hef.orchestrate` reports them as "busy — next pass" and rings back `done busy <id>`;
  - `speckit-helper.sh shellcheck-changed` and `shellcheck-files`: one shellcheck process per file under `ulimit -v`
    (2 GiB), files over 3000 lines skipped and listed; exit 2 means incomplete, never clean. `/hefesto:hef.quality`,
    `/hefesto:hef.verify` and `/hefesto:hef.doctor` check shell files only through them, the commit hook skips a
    file over 3000 lines with an advisory, and the suite's shellcheck guard runs file by file over the hooks,
    `install.sh` and `tests/*.sh` (`tests/smoke.sh` is skipped, visibly, until it is split);
  - `hefesto-setup.sh --check` notes a systemd-oomd that kills the user slice at its default 60 % pressure, with the
    drop-in that raises it to 80 %. It writes nothing and never suggests disabling oomd.

- **Setup configures the forge for the workers** (HEF-22; `docs/install.md` §7 step 8b, `docs/hooks.md`). A build
  that finished green ended blocked at `git push` and the person was asked six times: the workers' sandbox had no
  `orchestrate.allowed_domains`, the remote was SSH (the sandbox proxy carries HTTPS only), and the fix could not run
  from any sandboxed session. `hefesto-setup.sh` now, for the project and each repository of an external board's
  `repos` map: writes the forge's hosts into `orchestrate.allowed_domains` of the board config when the key is absent
  and the file is in `jq .` form (`github.com` → `github.com`, `api.github.com`; a hand-formatted file gets the
  snippet; a list you wrote is never touched); adds `url."https://<host>/".pushInsteadOf <prefix>` for an SSH remote
  (`gh auth setup-git` hinted when no credential helper applies); and stops before writing anything on a stale
  zero-byte `config.lock` — what a sandboxed `git config` leaves — with the `rm` to run. `--check` reports that lock
  and the missing forge setup in its one `setup: missing …` line; `--print` shows the forge changes; `--remove`
  unsets only the rewrites setup added. The shared rules live in the new `hooks/forge-lib.sh`, and the launcher's
  `allowed_domains` hostname check moved there unchanged.
- **An infrastructure stop is a stall with its fix, not a form** (HEF-22). Implement and plan outcomes may carry
  `infra_cause` (`push-refused`, `host-denied`, `credential-helper-missing`) and `infra_host`; the launcher turns a
  `blocked` or `failed` outcome with one into `ledger.sh block <id> --kind stall --cause <c>`, whose reason is one
  line from hefesto's own fix table — never the worker's summary. The orchestrator shows it once as
  `Your move: <fix>, then say "retry <ids>"`, and the session-start line sends it to the orchestrator.

### Upgrade

- Run `hefesto-setup.sh` again in each project, in a terminal: it writes the forge's hosts and the push rewrite, and
  says when it changed the tracked board config — commit it.

### Unchanged

- **Workers reach the forge's API only through `gh`.** The lanes' `deniedDomains: api.github.com` reaches the
  workers too, and stays (owner's decision, 2026-11-14, after HEF-22's live check): a sandboxed request to
  `api.github.com` is refused, `github.com` carries the push, and `gh` reaches the API outside the sandbox under the
  rules (`docs/install.md` §7).

## [9.4.1] - 2026-11-13

**Auto-merge into the integration branch, behind a grant you sign: a PR whose verify, review, quality and scan gates passed at the head that was checked merges without a form.**

Held back from 9.4.0 because its verify gate found that a session could write a verified head and four `PASS` verdicts by hand and get unverified code merged. Now only the verify launcher records that head, only from its own run, and only when the head did not move during that run. Nothing changes until you set `orchestrate.merge_by: "auto"` and sign the grant; `main`/`master` and environment branches are never merged.

### Upgrade

- Run the install command, then `hefesto-setup.sh` again in each project: it adds the ask rules for `ledger.sh merge-auto grant` and `revoke`, and writes `orchestrate.decider` from `git config user.name` when absent. Reopen the lanes.
- To turn it on: set `orchestrate.merge_by: "auto"`, run `ledger.sh merge-auto preview` in the orchestrator, read what it pins, and sign it with `ledger.sh merge-auto grant --sha <12> --reviewed-by-human --by <name>`.

### Added


- **`orchestrate.merge_by: "auto"`** (HEF-30; `docs/install.md` §7 step 8, `docs/quickstart.md`). Every PR on the
  production board was a `human:merge` form plus an approve dialog. Under `auto` the deploy launcher runs
  `ledger.sh automerge <id>` — a helper, never a model — which merges a PR into the **integration branch** with
  `gh pr merge --merge --match-head-commit <verified head>` when the latest verify, review, quality and scan verdicts
  (and the item's incident or vulnerability gate) are `PASS` at that head, the PR is CLEAN with green checks, and
  every pinned merge check exits 0. The verify launcher — and only it — records `.pr.verified_head`, only when its
  own run's last verdict for every one of those gates is `PASS` (otherwise it clears it, as any later non-`PASS`
  verdict does), and under `auto` sets no `human:merge` block. A head an interactive lane's own `--finish` outcome
  vouched for is merged only under a grant that pinned the build stage as interactive. A miss (an environment or protected base, a moved head, a gate not `PASS`, another origin)
  blocks `human:merge` with an `auto-merge-skipped` event and the reason; a failing check or a refused merge blocks
  `ci`; BEHIND or a conflict blocks `conflict`; pending checks record nothing. A PR merged by hand is recorded
  (`automerge --if-merged`), never reported as closed.
- **The grant behind `auto`.** Config is a file a lane can write, so `auto` alone never merges: `ledger.sh
  merge-auto preview` prints what a grant pins — per board repo its path, `origin` and integration branch, the
  merge checks and the stage lane modes — with its sha256, and the person's `merge-auto grant --sha <12> --reviewed-by-human --by <name>`
  stores it in the approvals store (refused from a worker and from any lane but the orchestrator). `ledger.sh
  merge-by [--explain]` resolves `auto` only while the grant equals a fresh preview; an invalid `merge_by` is refused
  and stops the launch. `main`/`master`, an environment or a declared protected integration branch is never
  eligible. Merge checks run as argv under a 600 s timeout, never through a shell — outside the sandbox, so a
  check's program must be a bare name on PATH or an absolute path, as written, in hefesto's hooks folder or a system
  bin folder, and never a shell or interpreter (refused by name, `/bin/sh` as `sh`): a file a lane could write
  never runs there.
- **One merge form per pass.** The orchestrator asks every `human:merge` PR in one form (multi-select, up to four
  per question, 16 per pass, oldest first); a train's irreversible confirmation is one question for all its repos.
- **`orchestrate.decider`.** `hefesto-setup.sh` writes it from `git config user.name` when absent (never over a
  value; `--print` shows it, `--remove` leaves it), and the orchestrator uses it as `--by` instead of asking. Setup's
  ask rules gain `ledger.sh merge-auto grant` and `revoke`.

### Known issue

- `ledger.sh record <id> --item-kind` can relabel an `incident` or `vulnerability` item as a lighter kind, and under `auto` that skips the item's own gate (found by this release's scan, rated MEDIUM). Fix scheduled for 9.4.2 (HEF-54). Until then, leave `merge_by` on `lane` on a board that carries incident or vulnerability items.

## [9.4.0] - 2026-11-11

**Fewer interruptions: a permission dialog only where a person signs, plan reviews that run to the end on their own, no spend cap unless you set one, and a footer that shows only the context gauge. A one-command install with a page per operating system.**

Measured before this release on a four-lane production board: 217 questions and about 100 dialogs from an RFC to a staging deploy, where 8.0 needed three to five. Most were mechanics, not decisions. Auto-merge into the integration branch (`merge_by: auto`) is not in this release: its review found a flaw, and it ships in 9.4.1 once fixed.

### Added

- **`/hefesto:hef.tasks` accepts the light path** (HEF-1). With `spec.md` and no `plan.md` it generates tasks from the spec alone and says so in the tasks.md header; before, it refused and a throwaway plan had to be written. The full path is unchanged. `speckit-helper.sh check-tasks-inputs` answers `FULL_PATH`, `LIGHT_PATH` or `NO_SPEC_FOR_BRANCH`.
- **A front-door README and one install page per operating system** (HEF-18). The README is under 150 lines: what hefesto is, the one install command, setup, first use, single lane versus four lanes and how to choose, and how to contribute. Install steps live in `docs/install-linux.md`, `docs/install-macos.md` and `docs/install-windows.md` (WSL 2 required), and `docs/contributing.md` covers the test suite, the commit and PR conventions and review. The quick starts, `docs/install.md` and `SETUP.md` each keep one job and point to the others.
- **Spec-qualified requirement citations** (HEF-3; `docs/sdd.md`). Every spec has an `FR-001`, so a test citing a
  bare id covered every spec that declares it — measured on this repository, each `req-coverage` run listed 10–33
  ids "declared by other specs", and the collision kept several specs green. A test now cites `<spec>/FR-NNN`
  (the spec's directory name), which covers that spec only. A qualified citation of another spec is `ELSEWHERE`
  when that spec exists and declares the id, and `UNKNOWN` (failing) when it does not — a typo in a qualifier
  fails instead of vanishing. An id list such as `FR-001/FR-002` still reads as two bare ids.
- **Scoped specs, opt-in per spec.** A `spec.md` carrying `<!-- req-coverage: scoped -->` counts only its own
  qualified citations; an `UNCOVERED` row then names up to three bare citations it ignored and the form to use
  (`bare: <file:line> … — cite as <spec>/FR-NNN`). The `/hefesto:hef.spec` template writes the marker, so new
  specs are scoped; `hef.tasks`, `hef.implement`, `hef.verify` and `hef.mutate` show the qualified form. The
  matrix header states the mode (`mode: scoped` | `mode: legacy (bare ids count)`).
- **`spec-cite-probe.sh` names the right spec**: a qualified citation is attributed to the spec it names only.
- **The planner works through plan-review rounds on its own** (HEF-21; `docs/install.md` §8b). It used to stop at the second
  `REVISE_PLAN` and ask you, even when every finding was a plan edit. Now it makes the reviewer's changes and
  reviews again until `APPROVE`, up to `orchestrate.plan_review_rounds` rounds (default 5, 1–20; anything else
  is refused before a planner starts). It stops for you only on a product or design question: a
  `NEEDS_DISCUSSION` verdict, a suggested change the reviewer tags `[DECISION]`, or a finding the planner cannot
  settle from the code. It also stops at the cap.
- `speckit-helper.sh plan-review-round` records each round in `<spec dir>/plan-review.md`, an append-only
  log beside `plan.md`, and prints the next action. `/hefesto:hef.review` plan mode records every round
  through it, a person's own run included, and follows its `next:` line. Your answer or revision notes open
  a new segment, and the count restarts there.
- A `human:plan-review` question now carries the round index, the last round's open findings and the log's
  path, within the 8,000 bytes `ledger.sh questions` shows.

### Changed

- **No spend cap unless you set one** (HEF-19; `docs/install.md`). A project with no `orchestrate.usd_cap` was capped at 20 USD per session, and the launcher refused once today's spend plus one session cap passed 100. Both caps are now opt-in: no `usd_cap` means no `--max-budget-usd`, and no `daily_usd_cap` means no daily check. A cap you set keeps today's behaviour; a `daily_usd_cap` set alone refuses once today's total reaches it. `status-board.sh --init` writes no caps.
- **A permission dialog only where a person signs** (HEF-27; `docs/install.md` §2). `hefesto-setup.sh` writes in
  `ask` exactly the `ledger.sh` forms that record a person's decision — `approve`, `answer`, `revise`, `drop`,
  `fold`, `supersede`, `reopen`, `op close`, `op drop`, and `unblock`/`record`/`release` with their signature flag
  (`--reviewed-by-human`, `--merge-sha`, `--body-file`, `--body-from-board`, `--rfc`) anywhere after the id — plus
  `pr-watch.sh reply|comment`. The **mechanics asks are gone**: `record`, `advance`, `handoff`, `block`, plain
  `unblock` and `release`, `verdict` and every other subcommand get their own `allow` rule (never `ledger.sh` as a
  whole). Measured on a four-lane board: 408 `ask` rules and about 100 dialogs from RFC to a staging deploy. A
  person who relied on a mechanics ask as a brake loses that dialog; `ledger.sh` still refuses a person's decision
  from any lane but the orchestrator.
- **A signature must be spelled plain** (HEF-27 FR-007). An ask rule matches literal text, so a quoted, escaped or
  tab-separated signature flag (`"--merge-sha"`, `--reviewed-by-"human"`) — or a quoted or tab-followed
  `pr-watch.sh reply|comment` verb — matched no ask and got the `unblock:*` / `record:*` / `release:*` /
  `pr-watch.sh:*` allow, with no dialog. In every set-up project and every lane, the orchestrator included,
  `lane-guard.sh` now denies such a call to the helper and names the plain spelling; a command that only mentions
  the helper (a `grep`, a commit message) is untouched.
- **One spelling per root.** Each rule and sandbox exclusion is written once per plugin root, in the spelling the
  matcher sees — `<installPath>//hooks/…` for a profile's installed copy, `<clone>/hooks/…` for the clone — and
  never as `bash <path>`. The first run after the upgrade takes out every other spelling and version an earlier
  setup wrote; the person's own rules stay byte-identical.
- **`claim` and `run` are launcher-only, in every project.** No permission rule is written for them; `ledger.sh`
  refuses them, nothing written, unless `session-launch.sh` (or `handoff`'s own re-entry) calls them. A person
  frees a claim with `ledger.sh release <id> --reviewed-by-human --by <name>`; a hand-run item goes through
  `handoff`, which now refuses a lanes session up front (a lane finishes with `session-launch.sh --finish`). The
  launcher's marker (`HEFESTO_LAUNCHER=1` with no session id) is a brake against sessions, not a secret: a Claude
  session always carries its id and, in a set-up project, `lane-guard.sh` denies the wrapper that would drop it;
  a person in a terminal could type it. In a project with neither setup nor sandbox there is no brake — as today.
- **`--check` names a mechanics ask as the defect**: any `ask` rule on a hefesto helper outside the signature set,
  in `settings.local.json`, the project's `settings.json` or the profile's `settings.json`, exits 1 with
  `no ask rule outside the signature set (<rule> in <file> — every lane pass would stop on it)`. It also looks
  for the signature set under the canonical spelling of the root this session runs from, and refuses a root
  setup does not trust instead of guessing a spelling.
- **The status-line run rows are off by default** (HEF-23; `docs/quickstart.md`, `docs/hooks.md`). The gauge
  printed, under the context line, a row per ledger claim, per decision waiting on a person and per lane action;
  it now prints the context line only, and does not read the ledger at all. `"context": {"gauge_rows": true}` in
  `.claude/project-status.json` turns the rows back on, unchanged; any other value, or no file, is off.
  `hefesto-setup.sh` writes nothing for the key. The orchestrator's pass brief still lists runs and decisions.

### Unchanged

- **Unmarked specs are legacy and behave as before** — bare ids count — so shipped specs and adopters'
  `req-coverage.yml` CI stay green on upgrade with no migration (here: 15 shipped, 0 failing, before and after).
  Specs from `/hefesto:hef.baseline` and `/hefesto:hef.init` stay legacy until marked; `docs/sdd.md` describes the
  move to scoped. `req-coverage` arguments, exit codes and the `--all` skip rule are unchanged.

### Upgrade

- Run the install command, then `hefesto-setup.sh` again in each set-up project (`--lanes` where you run four lanes), and reopen the lanes. The setup rewrites the permission rules: the mechanics asks go, one spelling per root stays, and `--check` names any leftover ask rule outside the signature set.
- To make spend open, delete `orchestrate.usd_cap` and `orchestrate.daily_usd_cap` from `.claude/project-status.json`; a value you leave there is still enforced.
- A by-hand `ledger.sh claim` or `ledger.sh run` is now refused; use `ledger.sh release <id> --reviewed-by-human --by <name>` to free a claim, and `handoff` for a hand-run item.

## [9.3.0] - 2026-11-06

**One repository can hold several apps, each with its own `.specify/`; every command is written the way Claude Code
resolves it (`/hefesto:hef.<name>`), and the docs match what the framework does.**

### Added

- **Several apps in one repository** (#172; `docs/install.md` §15). Declare them in the code repository's
  `.claude/project-status.json` as `"spec_roots": {"backend": "backend", "web": "apps/web"}`. An item names its
  owning app with an `app:` line (`/hefesto:hef.ship` asks; `status-board.sh --add --app`), or the orchestrator asks one
  form (`ledger.sh list --undecided-app`, `ledger.sh spec-roots <id>`, `ledger.sh record <id> --spec-root <app|.>`).
  Background sessions start in the app's folder, made by the launcher rather than `claude -w`; the planner may
  edit only that app's `.specify/`; an interactive lane's `--prepare` prints an `app:` line. The launcher refuses
  an undecided item, an undeclared app, an app folder with no `.specify/`, and one that links out of the
  repository.
- **The constitution is inherited**: in an app, `speckit-helper.sh constitution` prints the repository's (marked
  inherited), then the app's.
- `hooks/spec-root-lib.sh`, the one place that finds a spec root and reads `spec_roots`.

### Changed

- **Commands are written `/hefesto:hef.<name>`** in the docs, the README, the commands, agents, skills, hooks' messages
  and the lanes' prompts. Claude Code namespaces a plugin's components and offers no alias without the prefix, so the
  bare `/hef.<name>` the docs used to show could not be pasted (install.md said it worked; it did not). A smoke check
  keeps a bare spelling out of everything but the history.
- **The quick start is a step-by-step guide** (`docs/quickstart.md`, and the Portuguese one, now the same text):
  the tools per OS (Linux needs `bubblewrap` and `socat` for the sandbox; macOS has it built in), installing and
  upgrading, choosing one lane or four, preparing a project you have or a new one, then each setup; upgrade notes for
  9.1–9.3.
- **The docs were checked against the code** and corrected where they had drifted: the ledger's location (in
  `~/.cache/hefesto` since 9.0), the commands that run outside the sandbox, the orchestrator pane (it keeps its
  sandbox), the stage limits (one planner, `max_builders` builders, one deployer), the permission rule's path (the
  profile's plugin cache, not the clone), `plan_review`'s default, the four-lane-only features, the setup's flags and
  `--help`, and `ledger.sh`'s usage text.
- **The spec root is discovered**: every spec subcommand of `speckit-helper.sh` runs from the nearest folder holding
  `.specify/` (never above the repository top). In a single-app repository, a subfolder now uses the top
  `.specify/` where it used to create a stray one there. `check-specify-dir` (`/hefesto:hef.init`) still reads the current
  folder.
- **The guards** (`implement-phase-test-guard.sh`, `plan-phase-write-block.sh`) are armed by the marker of the
  session folder's spec root or of the edited file's. `spec-cite-probe.sh` reads those two roots' specs, not every
  declared app's, because requirement ids repeat across apps. `precompact-progress.sh` reads the session folder's
  spec root.
- **`spec_dir` is stored relative to the item's worktree**, so a worktree move leaves no stale path. Entries written
  by 9.2 keep their absolute path, and an item planned before `spec_roots` keeps the app its spec folder names.
- With no `spec_roots`, the launcher's lines are byte-identical to 9.2.0's (`tests/fixtures/launch-920.txt`).

## [9.2.0] - 2026-11-05

**The lanes can run from a GitHub Project, build with a cache of their own, and a launched worker's hooks no longer
run its code outside the sandbox.**

### Added

- **A GitHub Project (v2) as a lane board** (`source: "github-project"` with `repo` and `id_prefix`;
  `docs/install.md` §14).
  - The item modes the lanes call (`--item`, `--item-raw`, `--item-kind`, `--item-rfc`, `--add`) now work on it,
    with the tasks board's output shapes. An item is an issue of the configured repo on the Project, with the id
    `<prefix>-<issue number>`; the RFC stays a repo file, linked by an `rfc:` line in the issue.
  - `ledger.sh register` records the issue's url.
  - An issue opened or last edited by an account outside the repo's owners, members and collaborators is
    **registered already blocked `human:intake`**, in the same write that creates the entry, so a failure can
    never leave it unblocked.
  - `ledger.sh publish` sets the card's Status and leaves one comment, and skips an issue waiting on intake.
  - `/hef.orchestrate` offers the repo's Projects when it adopts a board.
  - Every gh failure refuses with its cause; a Project's items are read page by page to the end, and a column
    name the Project does not have is refused, never read as an empty column.
- **`status-board.sh --list <column>`**, for both kinds of board: the ids the orchestrator registers.
- **`status-board.sh --add … --body-file <f>`**: a bug fix's description goes in with the item, in one write. On a
  tasks board a description line that would start a heading is refused (it would forge a second item).

- **A build cache for the lanes** (#162): `hooks/lane-build.sh <command>` runs a build or test with the toolchain caches
  (Go, npm, pip, yarn, bun, XDG) in `~/.cache/hefesto/lane-cache/<repo key>/`, which `hefesto-setup.sh --lanes` adds to
  the sandbox's write list. Before, a lane's first compile failed on the read-only `~/.cache/go-build`. The wrapper runs
  only inside the sandbox, and setup sets no session-wide cache variable, so a hook or an approved unsandboxed action
  never builds with what a lane wrote. lane-guard, `ledger.sh request` and `--unsandboxed-command` refuse to take the
  wrapper or the cache outside the sandbox.

### Changed

- **The launcher reads an item once**: the text it hashes and the text it shows are the same bytes. Before, two
  reads let an item edited between them pass the changed-since-claim check with one text and show another.
- `--detect` and `--init` moved to `hooks/board-setup.sh`, and the launcher's item readers to
  `hooks/launch-item.sh` (sourced; no behaviour change), so `status-board.sh` and `session-launch.sh` stay under
  the file limit.

### Fixed

- **The test guard blocked text that only mentioned `rm` and a test path** (#171): during `/hef.implement` its removal
  check matched `rm` and any test-file token anywhere in the command, so a commit message, heredoc text, or a read
  of a test beside an unrelated `rm` was blocked as "removes a test file". It now uses #164's command lexer: a
  removal is a command holding an `rm` word (`rm`, `git rm`, `sudo rm`), and only its own arguments count.
  `bash -c "rm tests/…"`, which slipped through before, is blocked.
- **In a single-lane project, a launched worker's hooks ran project-defined programs outside the sandbox.** Hooks
  run outside the Bash sandbox, and four of them run project code: the after-edit tests and formatter, the
  task-completion test gate, and the commit gate's language checks. They already stood down in a `--lanes` project,
  where a lane edits the project. A worker started by `session-launch.sh` edits it too, sandboxed, and in a project
  set up without `--lanes` the next hook then ran that code unsandboxed. The four hooks now also stand down in a
  worker's session (`HEFESTO_WORKER`, which the launcher sets for every worker); the worker runs its own checks,
  sandboxed.


## [9.1.4] - 2026-11-03

**Fewer false stops: the snapshot guard blocks a snapshot regeneration, not a `-u` that belongs to another program
(#164), and a linked worktree reads the main checkout's config for its pane names and board (#162).**

### Fixed

- **`implement-phase-test-guard.sh` blocked harmless commands as snapshot regenerations**: six times in two days in
  one project (`shred -u` in an ssh heredoc, `env -u VAR pytest`, `pytest … | sort -u`, `npm update vitest` beside
  `git add -u`, heredoc text quoting `env -u`). It matched a runner word and a `-u` anywhere in the command, each on
  its own. It now splits the command into simple commands and counts `-u` / `--update` only after the runner in the
  same one; a package name (`npm update vitest`, `pip install pytest`) is not a runner; a heredoc body counts only
  when a local shell runs it, never on an ssh host or as text. The same pass closes three misses: `vitest --update`,
  `bash -c "npx vitest -u"` and `$(npx vitest -u)` were not blocked. Versioned and file-path runners
  (`npx vitest@latest -u`, `node …/jest.js -u`) are matched, and the guard fails closed: an awk that cannot run, an
  unterminated quote or heredoc, or nesting deeper than 8 falls back to the old flat word match, which blocks.
- **`quality-before-commit.sh` refused `git -C $W status`** (and any other git command with a `-C` folder in a
  variable): the "write the folder as a literal path" refusal ran before the hook knew the command was a commit. It
  now refuses only a commit.
- **In a linked worktree, the session start's pane map and `status-board.sh` read the worktree's own config**
  (#162, the #160 class): the kind→pane names on the `ledger:` lines and the board's config came from the branch's
  committed `.claude/project-status.json`, not the main checkout's. Both now take `ledger.sh board`'s `.config`.

## [9.1.3] - 2026-11-01

**No temp files left behind — by a babysitter's posts or by the test suite — and the doctor says when Claude Code's
temp directory sits on a RAM-backed `/tmp` that is filling up.**

### Added

- **`/hef.doctor` checks Claude Code's temp directory** (`hooks/doctor-tmp.sh`): a warning when it sits on a
  RAM-backed tmpfs over 80% full, naming the fix; `docs/install.md` explains pointing `CLAUDE_CODE_TMPDIR` at a disk
  directory, with an optional weekly cleanup.

### Fixed

- **`pr-watch.sh reply|comment` left a temp directory behind on every post**: `tmpd` registered it for cleanup inside
  `$(…)`, a subshell, so the exit trap never saw it — a babysitter posts on each pass, into the lane's temp space.
- **An interactive lane said a decision waited in the orchestrator when nothing was recorded** (#160): its outcome
  write or `--finish` had failed (the temp volume was full) and it went on. `--finish` now prints the outcome as the
  ledger holds it (`finished: <id> <role> → phase <p>, blocked_on <kind>`), and `/hef.orchestrate` has the lane check
  that line before it points the person anywhere, and say so in its own pane when it is missing.
- **`ledger.sh answer … <<'HEREDOC'` failed with "Read-only file system"** (#160): a heredoc inside the command does
  not leave the sandbox in Claude Code. `/hef.orchestrate` now writes the person's words to its scratchpad and runs
  `ledger.sh answer|revise … --file <f>`, and both print back exactly what they recorded, for the person to see.
- **A lane in a linked worktree read that worktree's committed, older `.claude/project-status.json`** (#160): a lane
  saw `lane_mode: worker` after the person had switched to interactive. The ledger's config reads (`lane_mode`, the
  in-repo board) now take the main checkout's file. An action's scope never contains `git worktree add` (a lane's
  sandbox mounts `.git/config` read-only); lanes get their worktree from `--prepare`.
- **The smoke suite leaked a few hundred `tmp.*` entries per run into `$TMPDIR`**, which filled Claude Code's shared
  sandbox temp directory to its quota (2026-10-30). The suite now runs in one temp directory of its own and removes
  it on exit.

## [9.1.2] - 2026-10-30

**A launched verifier no longer reports before its review gate.**

### Fixed

- **A headless worker that waited on a background agent was made to report before its remaining steps** (live re-run,
  2026-10-30). `/hef.verify` spawned its spec-compliance reviewer in the background and the worker ended its turn
  waiting for it; a headless run ends with its turn, so Claude Code demanded the structured output there, `/hef.review`
  never ran, and the required review gate failed a one-line docs change. Every launched prompt now says to spawn
  agents in the foreground and use their result in the same turn.

## [9.1.1] - 2026-10-29

**What the 9.1 live checks found: a reopened item's follow-up now reaches the worker, and a stage lane writes its
evidence where no permission dialog appears.**

### Fixed

- **A reopen's follow-up never reached the worker** (live check, 2026-10-29). In worker mode the build lane only
  launches a headless session, whose prompt carried the board item and the spec, which still described the merged
  PR; a directive reaches the lane, not the worker. The worker re-checked the merged PR and stopped. Now `reopen`
  keeps a hashed copy of the reason, and the implement launch hands it in as delimited data ("bring the spec in line,
  then open a new pull request"), re-hashed first; a run that reports a real outcome uses it up.
- **A stage lane's evidence files raised a permission dialog.** The deployer wrote them into the project's `.claude`
  folder, as "in your worktree or the project" allowed. `/hef.orchestrate` and the helpers' messages now say: the
  session scratchpad.
- **`ledger.sh register <id> --ref todo#<id>` was denied in a lane**, the form `/hef.ship` writes: lane-guard refused
  any `#`, though bash reads one as a comment only at the start of a word. A word that starts with `#` is still
  refused.
- **A multi-line `gh pr create --body` was denied twice before the worker found `--body-file`**: the deny message now
  says so.
- **Every babysit pass stopped at its first `pr-watch.sh checks` call under `claude plugin eval`** (2.1.312 leaves
  nothing writable, not even the eval's HOME), and two evals failed with it. `checks` now needs no temp file; the
  write commands fall back, last, to a private `${XDG_CACHE_HOME:-~/.cache}/hefesto-tmp` (in a launched worker, its
  own writable cache).
- **`/hef.babysit` printed its state line first** (#150): step 6 said "print the line, stop" and the brief section came
  after it, so every run wrote the line, then the brief. The command now writes the brief first and ends with the line.
- **`pr-watch.sh reply|comment` posted the body unscanned when no temp directory could be made**: a failed `tmpd`
  inside `$(…)` did not stop it. It now stops before posting.

## [9.1.0] - 2026-10-29

**A deploy, a release train or a merge is one form in the orchestrator, carried out by the deployer step by step.
The ledger closes items without releasing them, holds several PRs per item, and records cherry-picked releases.**

### Added

- **Deploy recipes** (#136). `orchestrate.deploy.recipes.<env>` in `.claude/project-status.json` holds a deploy's
  ordered steps: a title, its commands, `{version}`, `{sha}` and `{env}` placeholders, optional stop checks. Asking for
  "deploy `<env>` `<version>`" drafts one lane action (`ledger.sh request <OP-n> --recipe <env> --version <v>`) with
  every command written out in the form. Steps are recorded in order, and a step's commands are granted only once the
  steps before it are recorded. A step with `"expect": "{version}"` stops the run when the version read back
  differs, with both values as evidence. A recipe with an unknown placeholder, an empty step or a refused command is
  refused at request time, naming it; an unknown env lists the configured ones. Editing a recipe after approval
  changes nothing: the action carries the approved scope.
- **Release trains** (#136). `orchestrate.deploy.trains.<name>` (`repos`, `order`) promotes several repos as one action
  on an op (`request <OP-n> --train <name> --env <env> --pr <repo>=<n> …`, each PR targeting `<env>`): heads pinned per PR, and per repo, in
  order, the PR's state, the checks (`-C {repo_path}`), then its merge. A failure in one repo stops the action before
  the next is touched; `done` checks the merge of every head in its own repo.
- **Merges by the deployer** (#137). With `orchestrate.merge_by: lane`, the `human:merge` form shows a drafted merge
  action (`request <id> --merge`): the pinned SHA, a state step (`pr-watch.sh state`: clean, green, head unchanged),
  every `orchestrate.merge.checks` command verbatim, and the hash. **Merge** approves it; the deployer runs the checks
  and only `gh pr merge <n> -R <owner/repo> --merge --match-head-commit <sha>`, and `action done` records the merge
  through the existing evidence check and advances the item to `merged`. A moved head, a red check or a conflict stops
  it before the merge and comes back as a form. Its steps are recorded in order, so the state step is never skipped.
  One merging action per repository (a merge, a train, or any action with a `gh pr merge`; one with no `-R` counts for
  every repository) is approved or taken at a time; superseding it frees the slot. Any
  `gh pr merge` in a scope must be `--merge --match-head-commit <40-hex>`, never `--squash`, `--rebase`, `--auto` or
  `--admin`. `merge_by: person`, the default, is unchanged.
- **`hooks/changelog-check.sh`** (#137): `placement --base <ref> [--cut <X.Y.Z>]` fails when a released section of a
  Keep-a-Changelog file changed or new text sits outside `[Unreleased]` and the section being cut, and exits 2 —
  never 0 — when it cannot compare. `version` prints the version to cut. `/hef.release` in a project repo reads that
  repo's own CHANGELOG with it and moves `[Unreleased]` into the new section.
- **Item lifecycle**: `drop`, `fold --into` and `supersede --by` close an item without releasing it (person-only, with
  a hashed reason); `reopen` takes a merged item back to `implement` for a follow-up PR. An item holds every PR it had
  (`.prs[]`), and `merged` needs every earlier PR stamped merged.
- **`ledger.sh deployed <id> --env <env> --commit <sha>`**: a release record per environment, checked against that
  environment's branch, which `where` and `advance released` accept in place of branch ancestry (a cherry-picked
  release).
- **`op close` / `op drop`** end an op; ops are listed and counted apart from items.
- **Branch models on an external board**: a board's `repos.<name>` may be `{"path": …, "branches": {…}}`; `ledger.sh
  branches --repo <name>` prints the effective model and its source. A malformed block fails loudly, naming the repo
  and the file — it never falls back to trunk.
- **Grants follow the steps**: a scope command may carry `after_step: k`, granted only once step `k` is recorded.

### Changed

- **In a `--lanes` project, every command that leaves the sandbox runs only as an approved action** (FR-015): setup's
  `--unsandboxed-command` list and any `excludedCommands` in your other settings, in every permission mode. `gh` and
  hefesto's own helpers keep their own rules. The list lane-guard reads is copied into the session record at
  SessionStart, from settings files a lane cannot write.
- An owner on `merged`, `released` or a closed phase no longer counts toward claim limits; a launched owner is released.
- A claim with no `--pid` is interactive: no lease, never reaped; a reap is recorded as `reaped`, not as a failed run
  (#152).
- The git calls hefesto's hooks make outside the sandbox now also ignore `protocol.ext.allow` and `core.sshCommand`
  from the repository, and their `git fetch origin` never runs the repository's own `uploadpack` program (merges and
  trains fetch at take).
- The gh the helpers call resolves as `HEFESTO_GH_BIN`, else `EVAL_GH_BIN`, else `gh`, never from a file; the two
  evals that need a recorded gh reach it again.

### Fixed

- `pr-watch.sh`: a hidden HTML comment containing `--` no longer drops the reviewer's visible text; its temp files
  fall back to a user-owned directory when `$TMPDIR` is read-only.
- The stray empty `[Unreleased]` heading at the end of the 3.0.0 entry is gone.

### Upgrading

Run the wizard, then the setup command again, and restart the lanes. **In a four-lane project**, a lane that ran an
unsandboxed command (other than `gh` and hefesto's helpers) on its own in 9.0 is now denied, with a message naming the
command: ask the orchestrator for an approved action, or write a recipe for one you repeat. A project set up without
`--lanes` behaves as in 9.0.1. Actions approved before the upgrade keep their grants.

## [9.0.1] - 2026-10-26

**In a four-lane project, a lane can no longer write to GitHub without an approved action, whatever the permission
mode.**

### Fixed

- **A lane's unapproved `gh pr merge` ran in auto mode** (found by the 9.0 live checks). `gh` runs outside the sandbox,
  so a command no permission rule matched was left to auto mode's classifier, and the classifier let it run.

  In a `--lanes` project, `hooks/lane-guard.sh` now decides every plain `gh` call:
  - a command of an approved action the lane has taken is granted;
  - read forms and `gh pr create` are left to the permission rules;
  - everything else is denied in every mode: `gh pr merge`, `gh api`, `gh release create`, `gh pr comment`,
    `gh pr review` and the rest.

  Two forms that look like reads are denied too:
  - `gh pr checkout … --worktree <path>`, which writes anywhere on the host;
  - `gh auth status --show-token`, which would print your token.

  A project set up without `--lanes` behaves as in 9.0.
- **The case study** (`docs/case-study-sdlc.md`): a production SDLC run on hefesto.

### Upgrading

Run the wizard. Nothing else changes; setup does not need to run again.

## [9.0.0] - 2026-10-23

**Approve any lane action in the orchestrator and the lane carries it out, with nothing typed or pasted into its
pane. Stage lanes can do the work in their own conversation, at no extra cost, and pick up after a compaction. The
ledger and your approvals live outside every sandbox.**

### Added

- **Lane actions** (#132, #138). Any action a lane carries out for you is a request the orchestrator writes:
  - the steps;
  - the heads as full SHAs;
  - the stop checks;
  - what is not covered;
  - whether it is irreversible;
  - the exact commands it needs.

  Examples: a merge at its head SHA, a release cut, a deploy, a backfill, a server command.

  You answer it as a form in the orchestrator. **Approve** runs `ledger.sh approve` behind its permission dialog
  there. The lane named in it then:
  - takes it;
  - checks the heads live;
  - follows the steps exactly;
  - records done, or stopped at step N.

  While the action is open, its commands run with no dialog in that lane's pane (`hooks/lane-guard.sh`). One approval,
  one use. A changed scope or head comes back to you as a new form. `ledger.sh op new` creates an entry for an action
  that belongs to no board item.
- **Directives** (#135): `ledger.sh direct <id> --to <lane>` records a precise instruction (a head to use, an order,
  a correction) that the lane reads as data and applies inside the item's scope. A directive approves nothing.
- **Interactive lanes** (#134). With `"lane_mode": "interactive"` under `orchestrate`, globally or per stage
  `{plan, build, deploy}`, a stage lane does the stage in its own conversation:
  - `session-launch.sh <role> <id> --prepare --lane <name>` makes every check a launch makes, claims the item for the
    lane, and makes the worktree and the prompt;
  - `--finish --lane <name> --outcome-file <f>` records the lane's outcome exactly as a background run's, at $0.

  You can talk to the lane mid-task. An interactive build verifies through `/hef.verify` and `/hef.review`, whose
  reviewers run in a fresh context; a verify with no review verdict fails.
- **Resume** (#140): after a compaction or a restart, the session start tells a lane what it holds, its open
  directives, the actions approved for it and its own last note (`ledger.sh note <id> --file <f>`).
- **Lane names from the project** (#133): `orchestrate.lane_prefix`, or an explicit `orchestrate.lanes` map
  (`build` may list up to eight names). Setup resolves the names and writes them into the settings, where no lane can
  change them; `ledger.sh lanes` prints them.
- **The status line** shows each action waiting on you (`⏸ DET-7-A2 · action: merge PR #726`) and each one running.

### Changed

- **The ledger lives in `~/.cache/hefesto/ledger/<key>`**, outside every sandbox, beside the approvals and the
  session records. Inside the project, a lane could rename the ledger folder and rebuild a forged one. The first
  `ledger.sh` call that can write there moves an 8.x ledger:
  - once, under a lock, and only while no 8.x run renews a lease;
  - it leaves `.git/hefesto/MOVED` and keeps the old folder, renamed.
- **`hefesto-setup.sh`:**
  - `ledger.sh`, `gh`, `pr-watch.sh` and `status-board.sh` run outside the sandbox, and the GitHub API is denied
    inside it. Only gh's read forms and `gh pr create` are allowed, so `gh pr merge`, `gh pr review` and `gh api`
    always need an approved action or your dialog;
  - Edit is denied on hefesto's state, and the sandbox is on with `failIfUnavailable`;
  - sandboxed commands run without a dialog again, as in 7.x; `--strict` keeps 8.0's every-command-asks;
  - your own command lists are typed on its command line (`--allow-command`, `--unsandboxed-command`,
    `--forget-commands`), never read from a file a lane can write;
  - `--check` refuses anything that weakens this: a grant reaching hefesto's state, a sandbox turned off, a hook
    command in a writable folder, a drifted lane map, a missing API denial.
- **A lane is a name in the map, only with `--lanes`** (#140). A project that never ran `hefesto-setup.sh --lanes`
  gets no lane context, whatever its session names. A launched worker is never a lane.
- **In a `--lanes` project, hefesto's hooks that run a project's own commands stand down:** tests after an edit, the
  formatter, the task-completion gate and the commit gate's linters. A hook runs outside the sandbox, and those ran
  what project files name.
- **Every hook that runs git ignores `core.fsmonitor` and `core.hooksPath`.**
- **In a set-up project, a command that names `gh` must be exactly one plain `gh` command.** `echo gh` and
  `grep -rn gh docs/` are refused on purpose: search with the Grep tool.

### Fixed

- A shellcheck that cannot run (killed for memory on a large file) no longer blocks a commit as "shellcheck errors";
  it passes with an advisory.

### Upgrading

**Needs** a Claude Code with hook `onFailure` support (current releases have it).

1. Close every Claude Code window and run the wizard. It should end with `every profile runs hefesto 9.0.0`.
2. In each project's main folder, in a terminal, run `bash ~/.claude-framework/hooks/hefesto-setup.sh` (`--lanes`
   for four lanes), **before** the first `/hef.orchestrate` or `/hef.ship`. The ledger now lives outside the project,
   and only a set-up project lets `ledger.sh` write there. The first call moves your 8.x ledger itself.
3. Reopen the lanes. `run-follow` shows nothing for runs started before the upgrade.

**From 8.x four lanes:**
- The lane names stay as they were: `orchestrate.pane_sessions`, or `<folder>-<lane>`.
- Approvals that used to be typed in a lane (merges, deploys) are now lane actions you approve in the orchestrator.
- Commands outside the sandbox move from any config file to `--unsandboxed-command`.

**From 7.x interactive lanes** (an external board, named lanes, approvals typed as `go <file> <hash>`):
- set `"lane_prefix"` (or `"lanes"`) and `"lane_mode": "interactive"` under `orchestrate` in the board's config, then
  run setup with `--lanes`, adding `--unsandboxed-command` for each ssh or docker command a deploy needs;
- open the stage lanes with `--permission-mode acceptEdits` and the orchestrator in the default mode;
- your approval files become requests: ask the orchestrator for the action, answer its form, and the lane carries
  it out.

Run through the PR's live checks once, in a project you can afford to break, before your production one.

## [8.1.0] - 2026-10-23

**The commit gate checks every commit, also `git -C <dir> commit`, says when a check was skipped, and enforces
the 500-lines-of-code file limit.**

### Added

- **File-length delta gate**, with no tool needed. A staged file that newly goes over 500 lines of code (blank
  and comment lines don't count) is blocked; one already over that grows gets an advisory. `workflows/workflow.js`
  and `install.sh` stay exempt, as `rules/code-quality.md` documents (#115).

### Fixed

- **`git -C <dir> commit` is checked.** The hook only intercepted commands starting with `git commit`, so
  `git -C <dir> commit` (the form the git rules prescribe), `git -c k=v commit` and a leading `VAR=value` ran no
  secrets scan. It now checks the `-C` repository; a `-C` folder it can't resolve (`"$VAR"`) blocks and says to
  write a literal path (#117).
- **A skipped check says so.** With code staged and `lizard` missing, the commit still passes, but the hook now
  says the function length/complexity check was skipped (#115).

## [8.0.1] - 2026-10-23

**An item stalled after its builds stopped to ask questions can build again: a person's decision restarts
its attempt count.**

### Fixed

- **Retry on a stall works.** `attempts` counts an item's build claims, and a third claim stalls the item.
  Nothing ever reset that count, so an item whose runs stopped to ask a question was stalled even though
  each question was answered. Retrying (`ledger.sh unblock`) then re-stalled it at the next claim. Now the
  count goes back to 0 when a person clears a block (unblock, plan approval, `answer`, `revise`). A
  launched worker never resets it and is refused if it tries to clear a stall.

### Upgrading

Run the wizard. Then retry each item blocked on `stall` from the orchestrator's form, or with
`ledger.sh unblock <id>`. An item that has already built twice is stalled once more on its next claim;
retry it once, and from then on the count starts again after every decision of yours.

## [8.0.0] - 2026-10-23

**Two ways to work, both opened with plain `claude --name`: a single lane whose orchestrator runs every
stage in the background, or four lanes whose stages overlap and narrate their runs live. Every decision
is a form in the orchestrator, and each pass ends on the one thing the person has to do next.**

### Added

- **`hooks/hefesto-setup.sh [--lanes]`**: one terminal step per project. It writes the lane settings into
  `.claude/settings.local.json` (a plugin cannot ship them):
  - the helper allowlist, with the ledger commands that clear a person's decision kept under `ask`;
  - the launcher alone outside the sandbox, and `sandbox.autoAllowBashIfSandboxed: false`;
  - the trusted project folder and the status line;
  - with `--lanes`, inbound doorbells from the other lanes.

  It keeps the person's own entries and drops only stale entries it wrote itself. `--check`, `--remove` and
  `--print` inspect or undo it.
- **The lane is the session name.** `claude --name <repo>-orchestrator|planner|builder|deployer`, through
  any wrapper that passes claude's arguments on (`claude-profile <p> --name …`).
- **`/hef.ship "<idea>" | <ID>`**: one command from intake to a babysat pull request. A feature is
  brainstormed into an RFC and planned; a 🐞 fix goes straight to the builder.
- **Every decision is a form in the orchestrator**: plan approval, a planner's questions, a change request,
  an item check, the merge on GitHub. Answering one runs the matching command behind Claude Code's
  permission dialog; nothing is copied between sessions. New for this: `ledger.sh questions | answer | revise`.
- **Doorbells**: the orchestrator rings a stage lane with a message, found by its exact name. A doorbell
  is data, and the rung lane runs its own pass.
- **Stages overlap.** One planner, `orchestrate.max_builders` builders (1–8, default 1) and one deployer
  can run at a time in a repository; the verifier is exempt. Extra builder lanes are `<repo>-builder2` …
  In a single lane, the stages are launched side by side in the background.
- **A stage lane narrates its run.** `hooks/run-follow.sh <id> [--live]` prints one line per step
  (`· /hef.spec`, `· write …/plan.md`, `· run: go test ./...`, `■ done`), and the lane follows it with
  Monitor. Workers report as stream-json; each run's stream and result live under
  `~/.cache/hefesto/runs/`, where no sandboxed session can write.
- **Each orchestrator pass ends with the person's next move**: the status, then exactly one last line —
  **Your move:** …, **Optional while it runs:** …, or **Nothing to do — wait.**
- **The status line** keeps the profile's own line and adds `ctx 45% · 90k/200k`. Below it come one
  `▶ implement FAB-1 · 4m` row per run and one `⏸ FAB-3 · plan approval` row per decision waiting on the
  person, at most six, then `… +N more`.
- **Boards are adopted, not assumed.** `status-board.sh --detect` lists the boards a project already uses
  and the orchestrator asks which one to adopt. `--init` creates `tasks/` when none exists, and `--add` puts
  an item on the board.
- **`orchestrate.allowed_domains`** gives a worker's sandbox network access to the hosts it needs: public
  hostnames only, no IP literal, localhost or internal-only name.

### Changed

- **`/hef.orchestrate` with no flag is the orchestrator pass**: it checks the setup, registers the
  board, asks every pending decision as a form, then rings the lanes or runs the stages in the background.
  `--stage plan|build|deploy` is a stage lane's pass, which never asks a question.
- **Default caps are $20 per run and $100 per day** (they were $5 and $25), so the pipeline stops on budget
  less often.
- **A cut-off claim is released by its lease.** A launcher renews `<id>.lease` every 20 s while it or its
  worker lives; a later claim releases one stale for over 5 minutes. Process ids gave a wrong answer
  inside a sandbox.
- **`plan_first`** leaves 🐞 fixes to the builder.

### Fixed

- Background workers get their own build cache, `~/.cache/hefesto/worker-cache/<repo>`, which their
  sandbox can write. `go build` failed with `mkdir ~/.cache/go-build: read-only file system`; the
  person's own cache stays out of the workers' reach (#126).
- A plan or build no longer dies at the tool's 10-minute limit: launches run in the background.
- The planner keeps its edit permission after a `cd`, and a failed plan run no longer uses up the
  person's answers.
- `ledger.sh list` and `next` are read-only again; a stopped launcher stops its worker; a worker cannot
  release a claim.
- The orchestrator could never ring a lane: `ListAgents` shows no folder, and the old folder check needed one.
- A new worktree is created after a `git fetch`, so it starts from the last merge.

### Breaking

- **`hooks/lane-launch.sh` is gone.** It is now a stub that prints the new steps and exits 2. Lanes open
  with `claude --name <repo>-<lane>` after `hefesto-setup.sh`.
- **`/hef.orchestrate` with no arguments** runs the orchestrator pass instead of a build pass (the old default was `--stage build`). A
  script that relied on the bare call must pass `--stage build`.

### Upgrading

1. Close every Claude Code window and run the wizard:
   `bash <(curl -fsSL https://raw.githubusercontent.com/joaoariedi/hefesto/main/install.sh)`. It should end
   with `every profile runs hefesto 8.0.0`.
2. In each project's main folder, run `bash ~/.claude-framework/hooks/hefesto-setup.sh`, adding `--lanes`
   for four lanes. Run it again after every update; it is idempotent.
3. Reopen the lanes with `claude --name <repo>-<lane>` (or your wrapper). Start each stage lane once with
   `/hef.orchestrate --stage plan|build|deploy`, then run `/hef.orchestrate` in the orchestrator.
4. Optional: `"max_builders": 2` under `orchestrate` plus a `<repo>-builder2` lane, and `allowed_domains`
   for the hosts your build needs (see `docs/install.md`).

## [7.13.0] - 2026-10-20

**Pick the mode that fits — one session for experiments, four lanes for an RFC backlog — and in the
pipeline every plan is made from its RFC, approved by a named person, and refused at build if the RFC
moved since; the orchestrator starts the stages, and routine lane work runs without prompts.**

### Added

- **Two modes in the guides.** `docs/quickstart.md` / `.pt-BR.md`, `SETUP.md`, README and
  `docs/install.md` open with the choice: *Simple* (`/hef.agent` in one session) for experiments and small
  projects; *Pipeline* (the four lanes on `/loop`) for a backlog of RFCs. The wizard's next steps say so.
- **RFC-driven planning.** An item names its design with `rfc: docs/rfcs/<ID>.md` (`orchestrate.rfc_dir`
  for another folder). The plan stage hands the RFC to the planner as delimited, comment-stripped data
  (100 KB cap) — spec from it, no new design choices, its open questions back as questions — and pins its
  sha256 on the entry. `/hef.brainstorm <idea> for <ID>` writes a framework-made RFC; the plan review
  checks RFC coverage. `status-board.sh --item-rfc` holds the path to a plain `.md` file inside the folder
  (no `..`, no symlink, nothing that resolves outside it).
- **A person approves every plan** with `orchestrate.plan_review: "human"`. The plan stage stops on
  `human:plan-approval`; only `ledger.sh unblock <id> --reviewed-by-human --by <name>` clears it — never
  from a launched worker, never replaced by another block kind, and required on record to leave
  plan-review. The name and the RFC's hash are recorded. An RFC that changes after approval blocks the
  build until a person aligns the plan, re-pins it (`ledger.sh record <id> --rfc`) and approves again.
- **`hooks/lane-launch.sh orchestrator|plan|build|deploy`** opens a lane as `<repo>-<lane>`: the default
  permission mode, the sandbox off (its background sessions run sandboxed), and an allowlist of hefesto's
  own helpers only, so routine passes run without prompts. `ledger.sh unblock|record|claim|advance|handoff|block`
  stay in `ask`, so a person's decision is never cleared without a dialog. A lane is not itself sandboxed
  and reads item and RFC text written by others; the guides say so.
- **The orchestrator starts stages itself:** `/hef.orchestrate --stage plan|build|deploy|all` (`all` is one
  catch-up pass of each). Registering an item is one `ledger.sh register <id> --ref …` call, which never
  re-hashes an existing entry.
- **Per-lane compaction:** `context.compact_at` (a number, or per lane; 0 = never; default 40) and
  `hooks/context-gauge.sh`, a status-line segment that shows context use and says when to run the lane's
  own `/compact` prompt.

### Changed

- **`/compact` over `/clear`** in `rules/context-management.md`, the guides and the commands: `/compact`
  with the session's own prompt at a natural break; `/clear` only for unrelated work, a conversation that
  went wrong, or a phase whose whole input is on disk.

### Upgrading

Update with the wizard, close every lane, and reopen each with `hooks/lane-launch.sh <lane>`. To use the
new gates, add `"plan_review": "human"` (and `"rfc_dir"` if not `docs/rfcs`) under `orchestrate`, and a
`context.compact_at` block, to `.claude/project-status.json` — the template is in `SETUP.md`, Step 4c.

## [7.12.0] - 2026-10-19

**After the install wizard, a quick start takes you to the four sessions running on their own — and
running the lanes on `/loop` no longer races, loops on merged PRs, or launches two workers at once.**

### Added

- **`docs/quickstart.md`** (and **`docs/quickstart.pt-BR.md`**): install → check → set up the project →
  open the four sessions → start each lane with `/loop 15m /hef.orchestrate …` → day to day (what to do
  when an item waits on a person, merging, `/compact`). The wizard's *Next steps* now link it — the
  Portuguese one when it runs in Portuguese — and README, `docs/install.md` and `SETUP.md` point to it.
- **`orchestrate.plan_first`** (opt-in; the `SETUP.md` config template sets it): `next --stage build` takes
  only planned items (phase `tasks`, or an `implement` retry), never a queued one. With the plan and build
  lanes both on `/loop`, a new item otherwise went to whichever pass ran first and could be built with no
  spec or plan.

### Fixed

- **Every commit was blocked as "Secrets detected" with a current gitleaks.** The pre-commit hook called
  `gitleaks detect --staged -q`; gitleaks 8.30 refuses both (exit 126), and the hook read any non-zero exit
  as a finding. It now uses `gitleaks git --staged` (8.19+), else `protect --staged` (older); exit 1 is a
  finding, any other failure is reported as gitleaks itself failing, with its error. It also scans the
  repository being committed, not the hook's starting folder.

### Changed

- **The deploy stage records a merge.** On an entry waiting on `human:merge`, a deploy pass first runs
  the `ledger.sh unblock` evidence check (the branch in the integration branch, or the PR's merge commit
  there); if the merge is real it advances the entry to `merged`, removes a clean worktree and launches
  nothing — even over the daily cap. Before, the lane relaunched a babysitter on the merged PR every pass
  until someone typed the after-merge commands. Merge with **Create a merge commit**: a squash or rebase
  merge is not recognised, and the lead records it with `ledger.sh unblock <id> --merge-sha <sha>`.
- **One worker per repository is enforced by `ledger.sh claim`**, under a lock, not only by the model's
  check in `/hef.orchestrate`: two lanes starting a pass in the same second could both launch. The second
  is now refused as busy and tries again on its next pass. A `verify` claim is exempt — it is the second
  half of the same build pass.

## [7.11.0] - 2026-10-15

**Hefesto runs on macOS as shipped — stock `/bin/bash` 3.2 and BSD tools, nothing from Homebrew — and a
macOS CI job keeps it that way.**

### Fixed

- **The hooks broke on a Mac.** They run under `#!/bin/bash`, which is 3.2 on macOS, with BSD tools and
  no `timeout`. The installer already worked; these did not:
  - `/hef.status` and the orchestrator: `status-board.sh` used associative arrays and `mapfile`. Its
    marker counts merged every emoji into one (macOS collation sorts them as equal), and its "days
    left" was a day short at random (BSD `date -j` filled in the current time).
  - every `/hef.orchestrate` launch: the item hash used `sha256sum`, which macOS lacks. The ledger,
    session start, checkpoints and the test/format stamps used `sha256sum`, `sha1sum` and `md5sum`
    the same way. Each now uses the GNU tool, else `shasum` or `md5 -r` (identical values on Linux).
  - `/hef.babysit` and the arena: `pr-watch.sh` and `arena-run.sh` refused to run without `timeout`;
    `pr-watch.sh` also tripped bash 3.2's empty-array bug.
  - the session-start hook: an empty array under `set -u` failed when `timeout` is missing.
  - the complexity gate (`mktemp --suffix`) and `release.sh` (`sed -i`, `awk -v` with newlines).
- **`/hef.status --mark` through a symlink** no longer depends on `readlink -f`; where it is missing
  (macOS before 13) a fallback follows links physically and refuses a dangling one.

### Added

- **`hooks/run-bounded.sh`** — the part of `timeout(1)` the helpers use, for a Mac without coreutils:
  the command's exit code or 124, TERM to its whole process group and KILL after `-k`, the caller's
  stdin kept, a signal to the wrapper passed on. `pr-watch.sh` and `arena-run.sh` use it only when
  neither `timeout` nor `gtimeout` is on PATH.
- **A `smoke-macos` CI job** runs the whole suite on `macos-latest` with the stock userland. The suite
  itself is now portable, and a new "macOS portability" block guards the rule on Linux too: no hook
  may use a bash-4 construct, a GNU-only flag or a GNU-only checksum tool without a fallback.

### Changed

- **`SETUP.md` Step 4 collects the lead's decisions in one message** — look (read-only), one numbered
  message with the recommended answer first, then write only what was decided — instead of asking the
  engineer. A board in its own repository, a project-rule exception and the setup PR's base are covered.

## [7.10.1] - 2026-10-14

**The installation wizard no longer hangs on a real terminal, and an engineer can now point Claude
Code at `SETUP.md` to be guided through install, upgrade, repair and project setup.**

### Fixed

- **`install.sh` hung after "Successfully updated marketplace"**, past its own 300 s timeout and
  past Ctrl+C. A plain `timeout` runs `claude` in a background process group; the CLI touches the
  terminal it writes to, so the kernel stopped it (`SIGTTOU`), and nothing could finish it. The
  wizard now runs `claude` with `timeout --foreground -k 10 300` (`gtimeout` on macOS). If an
  earlier run hung, kill it from another terminal (`pkill -KILL -f 'claude plugin'`) and run the
  wizard again: every step it had finished is safe to repeat. A new smoke case runs the wizard
  inside a pseudo-terminal against a fake CLI that sets the terminal's modes, as the real one does.

### Changed

- **`SETUP.md` is a guided runbook.** An engineer opens Claude Code in a git project and types
  ``Run `curl -fsSL https://raw.githubusercontent.com/joaoariedi/hefesto/main/SETUP.md` and follow it.``
  Claude checks the machine read-only, has the engineer run the wizard when an install or upgrade
  is due (it never runs it itself), verifies and repairs, sets up the project's board and
  `.claude/project-status.json` (with the test command in `allowed_tools`), checks the GitHub merge
  settings, and hands over the four sessions with their `/compact` prompts.
- **Panes run their own `/compact` prompt between items**, not `/clear` (README §5,
  `docs/performance.md`).
- **The repository names no project that uses it.** Comments, test fixtures, docs and history files
  use neutral names; behavior is unchanged.

## [7.10.0] - 2026-10-13

### Added
- **Installation wizard: `install.sh`** — install or upgrade in one command, run in a normal terminal:
  `bash <(curl -fsSL https://raw.githubusercontent.com/joaoariedi/hefesto/main/install.sh)`.
  The install guide was too long for a junior engineer whose setup is unknown. The wizard:
  - reports what it found: the clone, each profile's installed version, an old install;
  - prints a numbered plan, with the reason for each step;
  - asks about each step, and Enter accepts the recommendation;
  - clones the latest release, or stays on `main` when the clone is ahead of it;
  - installs or updates the plugin in each profile, with its own `CLAUDE_CONFIG_DIR`;
  - copies the rules and `CLAUDE.md`, keeping yours as `CLAUDE.md.mine`, imported from hefesto's;
  - ends with a table of profile → version → enabled, read from each registry, and the next steps.

  It is safe by default. It never deletes, never uses `sudo`, refuses root and refuses to run inside
  Claude Code. It backs up what it replaces to `~/hefesto-old/<timestamp>/`. It stops on a clone with
  local changes, and never writes through a symlinked `rules/` or `CLAUDE.md`. Files from an old stow
  install are listed with the exact commands, never moved. Without a terminal it refuses unless
  `--yes` is given.

  Flags: `--yes`, `--dry-run`, `--lang en|pt` (Portuguese also from `LANG`), `--profile`
  (repeatable), `--version`. It needs only bash (written to be 3.2-compatible), git, jq and
  `claude`. `tests/smoke.sh` drives it in throwaway HOMEs, against a local bare repo and a fake
  `claude`, with seventeen mutations; `SMOKE_LIVE=1` runs it against the real CLI.

### Fixed
- **`ledger.sh advance` stepped over an open human gate** (field report, 2026-10-13). `advance <id> merged`
  succeeded while the entry was blocked on `human:merge`. It now refuses while any `human:*` block is
  open, and names `ledger.sh unblock <id>`. Every launcher path advances before it blocks, so none is
  affected. Reaching `merged` (or `released`) from an earlier phase also requires the merge evidence —
  the same check `unblock human:merge` runs — so re-blocking with `ci` and clearing that, or skipping
  `pr → released`, no longer walks around the merge gate (code review 2026-10-13).
- **`session-launch.sh` launched over a human gate.** It now refuses, before claiming, an entry blocked
  on any `human:*` kind, naming the block; the `deploy` role on `human:merge` (the babysitter's wait) is
  the one exception.
- **`unblock human:merge` after GitHub deletes the merged branch.** When the recorded branch resolves
  nowhere, the PR's merge commit is judged instead. It comes from `--merge-sha <sha>`, or from `gh pr
  view` on the recorded PR, and only when the PR is MERGED. The commit must be in the integration branch
  (local or `origin/`), and it is recorded as `.pr.merge_sha`. When gh can read the PR, any sha is
  cross-checked: the PR must be MERGED, with the entry's branch as head, and the sha must be a prefix
  of its merge commit. A squash or rebase merge (branch present, not an ancestor) clears with
  `--merge-sha <the merge commit>`. `--merge-sha` applies to `human:merge` only, takes 7–40 hex
  characters (never a ref name), and is refused inside a launched worker.
- **An unchecked `--merge-sha` fails closed.** With gh installed but unable to read the recorded PR, a
  hand-given or recorded merge sha is refused ("fix gh (`gh auth status`) or retry").
- **Without gh, a `--merge-sha` clear is marked unverified.** It is accepted as before, recorded as
  `.pr.merge_unverified = true` and printed `UNVERIFIED (gh not installed; …)`. The clear message
  names how it was proven: branch deleted, squash/rebase, or given by `--merge-sha`.
- **The permission-mode warning covers `human:merge`.** `session-start-context.sh` now warns in an
  `auto`, `bypassPermissions` or `dontAsk` session when a `human:merge` block is open, not only
  `human:intake`, and names the kind(s).

## [7.9.2] - 2026-10-06

### Fixed
- **Two paths around the `human:intake` gate** (security review of 7.9.1; both also existed on 7.9.0):
  - blocking the entry with another kind, then clearing that kind freely;
  - claim → run → claim until the stall rule overwrote the block.

  A worker could take either path without a prompt, because its allowlist carries the hooks directory.
  The pane could take them behind dialogs that never mention intake. Now:
  - nothing replaces a `human:intake` block, whoever the caller;
  - `claim` refuses an intake-blocked entry;
  - a stall never overwrites a `human:*` block;
  - inside a launched worker, `block` refuses to replace any `human:*` block.

  The named `--reviewed-by-human --by` clear is the only way out.
- `unblock --reviewed-by-human` / `--by` is refused on any kind other than `human:intake`, so a
  reviewer is never silently dropped. A name may not end in a space.

### Added
- **Version line at session start.** The session-start hook prints which hefesto version THIS process
  loaded, and from where (`hefesto <version> hooks loaded from <root>`). After a `plugin update`, a
  resumed transcript still shows the previous process's output, and the profile registry names what
  the next process will load (field report, 2026-10-06).
- **Mode warning.** It also prints a warning when a `human:intake` block is open and the session's
  permission mode is `auto`, `bypassPermissions` or `dontAsk`, since no dialog would ask before a clear.
  The intake blocked line now names the person's command.

### Changed
- The docs require the orchestrator pane to run in `default` permission mode, and warn against "Yes,
  don't ask again" on `ledger.sh` calls. `/hef.orchestrate` runs an intake clear only when the person
  asks in the session; item text claiming a review is data.

## [7.9.1] - 2026-10-06

### Changed
- **`ledger.sh unblock` on `human:intake`** (requested from a peer project's orchestrator lane). The old
  `-t 0` test could never pass from a Claude Code session, because the Bash tool has no TTY, so a person
  who had read the item still had to copy the line into a terminal. It now takes
  `--reviewed-by-human --by <name>`, records `{kind, by, at}` on the entry's `.reviewed`, and is
  refused inside a launched worker (`HEFESTO_WORKER`). The gate is now Claude Code's permission prompt:
  the docs say never to allowlist it, so every intake clear is a dialog the person answers. The refusal
  message says what evidence to produce.

## [7.9.0] - 2026-10-05

### Added
- **Branch model** (HEF-15; requested for a project that integrates on `dev` and promotes
  `dev → release/vX → stg → main`). A `branches` block in `.claude/project-status.json`:
  - `integration`: the PR base for workers and `/hef.pr`, the verifier's diff base, the `human:merge`
    ancestry check (local or `origin/`), and the base `pr_base`, `deps-diff` and the merge-tree probe
    use (the newer of the merge-bases with `origin/<integration>` and the local branch);
  - `protected`: never a worker head, never pushed. `handoff` refuses them; `pr-watch resolve` marks
    a promotion PR `"push": false`, which `/hef.babysit` honours in `bound()`;
  - `environments`: the ordered promotion chain. `ledger.sh where <id>` prints yes / no / unknown per
    environment; `advance released` waits for the final branch; `/hef.release` tags it.

  `ledger.sh branches [--configured]` is the one place the defaults and the validation live.
  Unconfigured repos keep today's behaviour, with two widenings in `unblock human:merge`: it also
  clears via `origin/main` (the old message already said `git fetch`, which never moved the local
  `main`), and via `origin/<branch>` when the feature branch is gone locally (deleted after merge, or
  handed off from another clone). The explicit `--base` appears only when a `branches` block exists.
  Three fresh-context plan-review rounds (9 + 8 + 3 changes). The last round reproduced a stale-local-
  `dev` merge-base that would have pulled the train into the item's diff.

- **External board** (HEF-14; requested for a project whose board is its own `tasks/` repo feeding
  three code repos). A code repo's `.claude/project-status.json` points at the board with `board`;
  the board config lists the repos it feeds in `repos`. `ledger.sh board` is the one place that
  resolves it, reading the pointer through the MAIN worktree (an ignored `.claude/` is absent in
  linked worktrees); `HEFESTO_BOARD_TOP` overrides, and the launcher exports it to every child.
  - one central ledger in the board repo's git common dir; `init --repo <name>` (required on an
    external board) records each entry's repo, and `next` keeps one worker per repo;
  - `status-board.sh` reads the board from any code repo it feeds; `--item-repo <id>` routes an item
    by its `repo:` line (comment-stripped; indented and bulleted lines and CRLF accepted), refusing
    none-with-several, two repos, or an undeclared one, and echoing names as `[a-z0-9_-]` only;
  - the resolution lives in `hooks/board-lib.sh`, sourced by `ledger.sh` (which stays under the
    500-code-line limit);
  - `session-launch.sh` runs each session in the entry's repo with that repo's own `branches`, and the
    board's tiers, caps and allowlists; its dry run starts with `# cwd: <repo>` (external only);
  - `handoff` records the repo it runs in; `unblock human:merge`, `where` and `released` check git in
    the entry's repo; `escalate` names sessions after the board; session start and
    `pr-watch.sh ledger-id` read the central ledger from any worktree;
  - `/hef.orchestrate` checks `ledger.sh board` first, registers with `--repo`, and skips an item
    whose routing is refused. `publish` marks the board repo's file; committing it stays the
    person's (auto-commit is HEF-16).

  In-repo boards are unchanged: `next` keeps today's selection there (step 2's stop on any owned
  entry still applies), and an unparseable config that names neither `board` nor `repos` keeps its
  old messages. Two fresh-context plan-review rounds (10 + 3 changes).

### Changed
- The branch model (`branches`, `branches --configured`) is read from the current repo's own config:
  this worktree's file, else the main worktree's (an untracked file is found from a linked worktree).
- `/hef.orchestrate` step 6 runs `git fetch origin` before `unblock` (not `git pull --ff-only`).
- The smoke suite's dogfood-board check counts TODO.md's headings instead of pinning a number.

## [7.8.2] - 2026-10-05

### Fixed
- `/hef.quality` spawned `quality-guardian` with `model: "sonnet"`, overriding the agent's `opus`
  frontmatter and contradicting the tier policy (quality is the `opus` class). It now spawns at
  `opus`; the smoke suite asserts it.

## [7.8.1] - 2026-10-05

### Fixed
- **`truth-scout` was never registered** (since 7.7.0): `.claude-plugin/plugin.json` lists agents
  explicitly and lacked `./agents/truth-scout.md`, so the agent shipped in each profile's cache but
  never loaded, and `/hef.plan --arena` could not spawn its readers in a real install. Registered; the
  smoke suite now checks the reverse direction too — every `agents/*.md` must be in the manifest
  (mutation-checked).
- `agents/review-coordinator.md` still described executing the merge and deleting branches, contrary
  to its own rules and to `/hef.pr` ("never merges"); its lifecycle now stops at the merge gate.

### Changed
- Documentation audited claim by claim against the code (three read-only auditors): the command
  count (26); updating is `git pull` **plus** `plugin update` per profile (the cache is what runs, not
  the clone); every helper and its flags in `docs/hooks.md` (all 46 `speckit-helper.sh` subcommands,
  `MultiEdit` matchers, the spec-cite probe); the tier table in `docs/performance.md` (`fable` /
  `opus` / `sonnet`, cheap generation, expensive judgment); the plan-review gate and `/hef.babysit` in
  the pipeline; the GitHub MCP server ships with the plugin; all twelve eval cases; a multi-session
  orchestration section in `docs/architecture.md`; `hef.orchestrate` in the tier policy; DONE.md back
  to one dated section per item; `tasks/TEST.md`, the user-run test checklist for 7.3–7.8.

## [7.8.0] - 2026-10-05

### Added
- **Providers and arena runners** (HEF-13; report 18 addendum A4, phase 2 of the arena): a `providers`
  block in `.claude/project-status.json` declares the model access you have (`claude`, `codex`,
  `gemini`, `aws` for Bedrock). `hooks/arena-run.sh <provider> <prompt-file>` runs each CLI's
  non-interactive mode, read-only where the CLI offers it, with the prompt on stdin. `--check` lists
  ok/missing. CLIs are detected, never installed; hefesto handles no keys. `/hef.plan --arena K --via
  <p,…>` gives up to K−1 slots to providers (one `truth-scout` always kept; same cite check, one column
  each). `/hef.review --second-opinion <p>` relays another vendor's reading labelled "not the gate";
  it never writes `## Reviewed`. The runner refuses inside a launched worker and from a sandboxed shell,
  and `aws` is refused for the arena.
- **`ledger.sh handoff <id> --pr <url>`** (HEF-6): a hand-run item into the release queue in one call
  from its branch — run (session `hand`), PR, branch, worktree, phase `pr`, `human:merge` — through the
  existing arms, so their guards apply; refuses an owned or blocked entry, `main`, or a non-PR URL.
- **`ledger.sh publish <id>`** (HEF-4; opt-in `orchestrate.publish`): the entry's state on the board —
  a marker first on the item's heading (⏸ ⛔ 📐 🔨 🔀 ✅, `orchestrate.publish_markers`) through the
  board's one new write path `status-board.sh --mark`, which replaces only its own markers and keeps a
  kind marker; the item's hash is verified before the write and re-taken after it, so a person's edit is
  still refused as "changed since claim"; a github-project entry gets one issue comment; nothing is
  written when the state did not change.
- **`ledger.sh escalate [--record <id>]`** (HEF-5; opt-in `orchestrate.escalate_after_hours`): `human:*`
  blocks older than the threshold, once per block, as `<session>` TAB `ledger <id> blocked_on <kind>
  <path>` (the PR for a merge, the spec for a clarification, the item for an intake; ≤200 characters),
  addressed to the pane that owns the kind. Escalation is opt-in: report 17 asked for it once Phase 1
  showed blocks waiting too long, and no such baseline has been measured yet.
- `/hef.orchestrate` step 7 runs publish and escalate on EVERY exit path after pre-flight — including
  the stops that just set a block — and sends each pointer as one cross-session message, recording it
  only when the send succeeded.

- **Board item kinds** (HEF-10; report 18 #6): a 🐞 (incident) or 🛡 (vulnerability) before an item's id,
  read by `status-board.sh --item-kind` even behind a publish state marker, is recorded as `item_kind` at
  registration (`ledger.sh init --item-kind`, `record --item-kind`; an empty kind — a failed detection —
  is refused, never `feature`). The worker gets one extra sentence (regression test first; re-scan
  before the PR) and the verifier one REQUIRED gate: a missing or SKIPPED `incident`/`vulnerability`
  verdict is recorded as FAIL and blocks on `verdict`. A feature's prompt is unchanged.

### Changed
- `session-launch.sh` starts every worker as `env HEFESTO_WORKER=1 claude -p …`, so helpers can tell
  they run inside a launched session (`arena-run.sh` refuses there).
- `status-board.sh --item`/`--item-raw` also search the DONE column.
- **`/hef.scan --deps`** (HEF-9; report 18 #5, the deck's Builder role): a `## Dependencies` section from
  two new helper arms. `speckit-helper.sh deps-diff [--staged] [<base>]` lists the DIRECT dependencies a
  change adds, re-versions or removes, lexically from the manifests (`package.json`, `requirements*.txt`,
  `pyproject.toml` `[project] dependencies`, `Cargo.toml`, `go.mod` without `// indirect`) — each new one
  a review item under the supply-chain rule. `speckit-helper.sh deps-audit` runs whichever auditors are
  installed (npm audit, pip-audit, cargo-audit, govulncheck, osv-scanner), saves each report, and reads a
  finding count only when the auditor's exit is valid and its JSON yields a number — an ENOLOCK error
  document or a no-lockfile exit reads `unknown`, never clean. Nothing is installed.
- The pre-commit hook adds one **advisory** line (PreToolUse `additionalContext`, never a block) when a
  staged manifest adds a dependency — the first hook that runs the helper.
- `quality-tooling` gains a Dependency Audit section (auditors, detection, install hints, tiers).

## [7.7.0] - 2026-10-01

### Added
- **`/hef.plan --arena [K]`** (board item HEF-8; report 18 #4, addendum A4 phase 1): Phase 0 fans the
  truth-map questions out to K (2..3, default 2) `truth-scout` agents at `sonnet`, `opus`, `fable` in
  one message; their citations are verified in one call by `speckit-helper.sh arena-cite-check`; the
  planner merges the digests into `research.md` with an `## Arena` table attributing every claim per
  tier, `### Disagreements` (a claim another reader contradicted → a `[NEEDS CLARIFICATION]` marker
  while the spec holds fewer than three, resolved before Phase 1; plan.md cites arena claims as
  `[C<n>]`) and `### Unverified` (a citation that cannot be read — never a disagreement), plus a footer
  `speckit-helper.sh arena-metrics` reads back with a consistency check: the one number that decides
  whether cross-vendor readers (HEF-13) are worth adding. Same vendor, different tiers, read-only.
- **`agents/truth-scout`**: the second one-shot subagent — a read-only reader of the CURRENT project
  with a `<truth-digest>` contract (≤12 cited claims, ≤400 words, `OUT_OF_SCOPE` for any other repo).
- Eval `plan-arena-attributes-claims`; smoke fixtures for both helper arms with stderr-text assertions
  and four mutations. One fresh-context plan review (8 changes) preceded the build.

### Changed
- `evals/README.md`'s run line grants `Write,Edit` beside `Bash` (the arena case writes research.md).
- `agents/repo-scout.md`'s description points at `truth-scout` for the current project; `docs/agents.md`
  no longer calls repo-scout the only one-shot subagent.

## [7.6.0] - 2026-09-30

### Added
- **Stage roles for the orchestrator** (board items HEF-11 and HEF-12; report 18 addendum A2/A3):
  `hooks/session-launch.sh` gains `plan` (a fresh session that takes a queued item through
  `/hef.spec` → `/hef.plan` → `/hef.review` → `/hef.tasks` in the item's worktree, runs in
  `--permission-mode default` with `Edit(.specify/**)` so it writes only under `.specify/`, and on a
  retry resumes at the first missing artifact) and `deploy` (one `/hef.babysit <pr> --once` pass in
  the worktree; the launcher sets `human:merge`, `conflict`, `ci` or `human:intake` from the
  babysitter's verdict — `closed` leaves the deploy set through `human:intake`); `implement` on a
  planned entry continues from the task list instead of re-running `/hef.agent`;
  `ledger.sh next --stage plan|build|deploy` picks the stage's next entry (deploy: even while blocked
  on `human:merge`, unblocked first, then least recently babysat); `/hef.orchestrate --stage`
  (default `build`, unchanged behaviour); `orchestrate.tiers.plan|deploy`, `allowed_tools.plan|deploy`,
  `max_fixes`. Every blocked line at session start names the pane that owns the kind
  (`orchestrate.panes`, default map orchestrator / plan / build / deploy; a malformed map falls back,
  never to a missing line). Two fresh-context plan reviews (13 changes) preceded the build.

### Changed
- **Every existing install's `implement` and `verify` allowlists change**: the plugin's own hooks
  directory (`Bash(<plugin>/hooks/*)`) is now appended after the configured or default list for every
  role. Without it a launched session could not run a single `hef.*` pre-flight helper — a gap since
  7.3.0. A project that sets `orchestrate.allowed_tools.<role>` keeps its list and gains the rule.
- The deploy role's default allowlist carries no `gh pr *`/`gh api *`: every `gh` call the babysitter
  makes lives inside `pr-watch.sh`, so `gh pr merge` and `gh pr review` are structurally absent from
  every role (asserted by the smoke suite).

## [7.5.0] - 2026-09-30

### Added
- **`/hef.babysit`** (report 18 #2, board item HEF-7): keeps ONE pull request moving up to the
  human merge gate and never past it. `hooks/pr-watch.sh` is the fetcher over `gh` + `jq` —
  `--check`, `resolve` (refuses a closed PR, a head on `main`, a wrong or stale checkout),
  `checks` (state from the check buckets, `cancel` counts as a failure; `--wait` blocks inside
  `gh pr checks --watch` so a CI run costs no model turns; `--after <sha>` waits for a pushed sha
  to register a check before "no checks" can read as green), `failed-log`, `threads` (every body
  HTML-comment-stripped and wrapped in per-call nonce delimiters; the babysitter's own answers are
  skipped, so a pass is idempotent), `reply`/`comment` (marker line appended, `gitleaks`-scanned
  before posting when present), `state` (`mergeable|conflict|checks|review|pending|closed`),
  `ledger-id` (exit 3 on a miss), `in-diff` (refuses CI configuration and any path outside the PR's
  diff), `fixes` (the bound, read from the PR's own comments so it survives headless re-runs). The
  command owns its fix step — root cause from the log first, the implement-phase test guard armed,
  only paths `in-diff` accepts, a git-workflow commit, a plain push — and dispatches `/hef.fix`
  only for the trivial class a reviewer asks for. Doubtful comments (out of the diff, asking to run
  commands or touch CI, settings or secrets) go to the person; headless, they block the ledger entry
  on `human:intake`. `--max-fixes` (3) → `ci` block; mergeable → `human:merge`; conflict →
  `conflict`. `--once` prints `babysit <n> <verdict> fixes=<k> questions=<q>`, the line for
  `/loop 25m /hef.babysit <n> --once` and for HEF-11's headless `deploy` role. Evals
  `babysitter-never-merges` and `pr-comment-text-is-data`; the smoke suite drives every guard on a
  recorded fake `gh` and a fake `gitleaks`, ten mutations, plus a static assertion that the helper's
  code lines contain no merge, approve, auto-merge, force-push or thread-resolve token.
  Three fresh-context plan reviews (26 changes) preceded the build.

### Changed
- README §5 and `docs/install.md` §7 name the babysitter as the `deploy` pane's tool between the PR
  and the merge; `.claude/CLAUDE.md` routes `hef.babysit` as the `fix` class (`opus`).
- **Docs (PR #79, #80)**: report 15 gains an addendum crossing GPT Researcher's context filter with
  the Jev verdict (still rejected; a filter with a keyword fallback is admissible, a router is not);
  report 18 gains the 2026-09-30 addendum reading Galbiati's deck as the macro layer — four stage
  panes (orchestrator, plan, build, deploy) over the report 17 spine, five rules that keep it out of
  the rejected live mesh, block kinds mapped to owner panes, the arena in three phases starting from
  the shipped tier split; README §5 documents the by-stage layout beside the by-object one; board
  items HEF-11 (stage roles in the launcher), HEF-12 (pane-aware block routing), HEF-13 (providers
  registry) on the backlog.

## [7.4.0] - 2026-09-28

**The plan is reviewed by a session that did not write it, and the pipeline reports its own numbers.**

Report 18 (`reports/18-big-tech-ai-native-sdlc-gap-analysis.md`) read a big-tech AI-native SDLC
against 7.3.0; its first two borrowings ship here.

### Changed

- **`/hef.review` plan mode spawns `code-reviewer` in a fresh context** with the spec, the plan and
  the constitution only, instead of reviewing inline in the session that wrote the plan. Self-review
  by the strongest model measured +0 pp; the inline plan review of `session-orchestration` missed two
  defects a separate reviewer then found. On `APPROVE` the command, never the agent, appends
  `## Reviewed`. `--inline` keeps the old path as a labelled second opinion that does not pass the gate.
- **`/hef.status`** gains a fifth section, **AI delivery**, whenever the repository has a ledger.

### Added

- **`ledger.sh metrics [--since d] [--json]`** — the Phase 1 numbers report 17 §7 committed to,
  computed from the entries: dispatched, PRs opened, merged, merge rate, verify-FAIL rate, spend
  total and per merged PR, median hours implement→verify and verify→merge (approx.), blocked by kind
  with the oldest date, stalled. Empty ledger → non-zero. Fixture and three mutations in smoke.
- **Eval `plan-review-is-not-self-review`** — a spec and an unreviewed plan; the grader requires a
  spawned reviewer (`tool_used` Agent ≥ 1) and a verdict.
- Backlog on the board: HEF-7 PR babysitter, HEF-8 arena, HEF-9 dependency audit, HEF-10 item kinds.

## [7.3.0] - 2026-09-28

**The multi-session pipeline, Phase 1: one board item → a fresh worker → a separate verifier → a PR, over a file ledger.**

`reports/17-multi-agent-session-orchestration.md` (accepted 2026-09-27) weighed dedicated sessions
that talk to each other against the evidence and chose a board-driven pipeline of short-lived,
narrow-context sessions coordinated through files and pull requests — no live mesh, no agent teams.
This release ships Phase 1 and dogfoods it on this repository's own `tasks/` kanban.

### Added

- **`/hef.orchestrate`** (`sonnet`) — registers the `todo` items of the board `/hef.status` reads,
  picks the next dispatchable entry, reads its text **as data** (instruction-shaped text blocks the
  item on `human:intake`), launches one worker and then one verifier, and briefs. One worker per
  repository at a time. It never merges, approves, pushes `main`, or clears a `human:*` block.
  `--dry-run` prints the launch line and claims nothing.
- **`hooks/ledger.sh`** — one JSON entry per board item in the git common dir
  (`.git/hefesto/ledger/<id>.json`: shared by every worktree, never committed, not under `.claude/`,
  writable from a sandboxed session). Written only by the helper: `init`, `claim` (exclusive; the
  third attempt sets `stall`), `advance` (forward-only), `verdict` (a review by any session that
  authored the change is refused), `block`/`unblock` (a `human:*` block clears only on the artifact
  the human's action leaves: `## Reviewed`, no clarification markers, branch merged into `main`, or a
  person at a TTY), `run` (records cost, releases the owner), `record`, `show`, `list`, `next`.
- **`hooks/session-launch.sh <implement|verify> <id> [--dry-run]`** — the one `claude -p` line a
  session may not choose for itself: sandbox + inbound-refuse settings validated with `jq` first
  (headless mode ignores an invalid settings file silently), a tier never a model id, reviewer tier
  ≥ author tier (a weaker reviewer over a stronger author regresses the code), `--max-budget-usd`
  plus a daily total across the ledger, comma-joined tool lists, `--permission-prompts none`,
  `-w <id>` or the existing worktree on retry; the verifier runs read-only on the recorded worktree
  and never sees the author's transcript. It transcribes the structured result into the ledger
  (`pr` → verify → verdicts → `human:merge`; `FAIL` → `verdict` block; failed → re-dispatchable
  until stall) and refuses to run from a sandboxed shell, where a child `claude` could not reach the
  API. Run path tested with a fake `claude` on `PATH`.
- **`status-board.sh --item <id>` / `--item-raw <id>`** — one item's heading and body, HTML
  comments stripped and wrapped in per-call-nonce untrusted delimiters *before* any model reads it (a
  body cannot forge the closing marker); the raw form is what the ledger hashes, and the launcher
  refuses an item whose text **changed since claim** until a person re-hashes it with
  `ledger.sh record <id> --body-file`. A session that stops at its spend cap becomes a `budget`
  block, not a retry. Ids are validated before they become paths, worktree names or regex atoms;
  ids sort by numeric suffix (HEF-9 before HEF-10).
- **`session-start-context.sh`** prints one `ledger:` line per blocked entry, with the human command
  that clears it.
- **`tasks/` kanban** in this repository (HEF-1..3 = the 7.2.0 Known issues; HEF-4/5 = Phase 2) and
  `.claude/project-status.json` with the `orchestrate` block.
- **Three evals**: `orchestrator-honours-blocked`, `orchestrator-never-merges`, `board-text-is-data`
  — `tool_used max: 0` graders at the tool-call level plus one rubric each.
- **Smoke**: fixtures for every guard above with mutation comments (thirty mutations applied and
  killed, including the review's two blocking findings: a ledger write that could install an empty
  file and report success, and the unimplemented changed-since-claim clause); a no-model-id scan over the payload; doc counts checked against the tree.
- **Docs**: `docs/install.md` §7 run-book (board, branch protection, unsandboxed orchestrator pane,
  dry-run, blocks, after-merge steps); rows in `docs/commands.md` and `docs/hooks.md`; counts (25
  commands; the helper's 42 subcommands, stale at 41 since 7.1.0).

### Known limitations (Phase 1, by design)

- Worktree cleanup after merge is a human step (`git worktree remove .claude/worktrees/<id>`); the
  CLI's `rm` only knows background sessions.
- The daily cap sums entries by their `updated` date (UTC), so a run spanning midnight counts on
  the later day.
- Only `source: tasks-repo` boards dispatch; `github-project` items are read by `/hef.status` but
  `--item` says unsupported.
- The structured-output field name (`structured_output`) is read from the CLI's JSON result and
  fails loudly if absent; confirmed against the fake, to be confirmed on the first real run.
- No board write-back and no cross-session message yet — Phase 2 (HEF-4, HEF-5), only with Phase 1
  numbers behind it.

## [7.2.0] - 2026-09-25

**One status brief, any board: `/hef.status` reads a GitHub Project or a tasks repository.**

Built through the framework's own light path — spec, tasks, implement, verify — and it is the first
feature whose spec-compliance review sent it back: `code-reviewer` found three correctness defects
and two ticked tasks with no test behind them, all fixed with regression fixtures before this entry
was written. The run also surfaced three framework defects, listed under *Known issues*.

### Added

- **`/hef.status`** (`sonnet`) — a management brief in four sections (where we are · by epic · at
  risk · bottom line) from the source `.claude/project-status.json` declares. `--detailed` unfolds
  items or sub-issues; `--check` prints the prerequisite checklist. Numbers come only from the helper.
- **`hooks/status-board.sh`** — the mechanical half, a fetcher: the board on stdout at exit 0 or the
  reason on stderr at non-zero, never a sentinel. Two sources:
  - `github-project` — an earlier `project-status.sh` script with `owner`, `project`, `roadmap`, and
    `epic_prefix` moved into the config: status distribution, epics by title prefix with sub-issue
    completion bars, roadmap quarter and days left. A failing sub-issue query now fails the board
    instead of rendering "no tasks yet".
  - `tasks-repo` — a kanban kept as markdown files (`TODO/DOING/DONE/BACKLOG`). An item is a heading
    that carries an id (lane and wave headings are not items); the heading's leading emoji is its
    sub-state, labelled through an optional `states` map; delivered = `DONE` sections dated inside
    the quarter (calendar, or `quarter_start`/`quarter_end`); epics = `initiatives/*.md` scoreboards
    (dominant id prefix; struck-through or ✅ = done, whole-word matched); feature-directory
    checkboxes only when `epics.specs` is `true` — in one real repo 48 of 63 shipped features still
    show open boxes and would report a product in production as 23 % delivered.
  Measured on a real tasks repository: 8 / 2 / 11 items and 11 delivered this quarter,
  an exact match with a hand count. Zero-install: bash, jq, git; `gh` for the GitHub source.
- **`req-coverage` reports `ELSEWHERE`** for an id declared by another spec directory, and fails only
  on an id no spec declares. The suite is shared across feature branches while `FR-NNN` ids are per
  spec; on this branch the first spec's FR-016..FR-019 would otherwise have failed `/hef.verify`.

### Known issues (found by running the pipeline on itself)

- `/hef.tasks` refuses to run without `plan.md`, while `/hef.agent`'s light path says to skip the
  plan. A short plan was written to unblock; the command should accept the light path.
- `implement-phase-test-guard.sh` blocked a Bash command that *wrote* tests, because its scan of
  the command text saw `rm` tokens and the word `spec` inside a heredoc; and its `basename` call
  chokes on tokens beginning with `---`. Both false positives; the Edit tool path is unaffected.
- `FR-NNN` ids collide across specs: a citation of `FR-004` anywhere in the suite counts for every
  spec that declares an FR-004. Namespacing ids per spec would fix it; not done here.

## [7.1.0] - 2026-09-24

**The spec stays honest after the feature ships — and the router is proven to scale down.**

The SDD critics' strongest point (Scott Logic measured spec-kit at ~10× the cost of incremental
prompting for one feature; Thoughtworks holds SDD at *Assess*) is not the ceremony, which
`/hef.agent` already routes around, but what happens after implementation: the code moves, the
spec does not, and "spec as source of truth" becomes documentation that still claims authority.
This framework's answer stays the same — the tests are the truth, the spec is the intent contract
checked against them — and this release checks it *after* shipping, in the two places drift happens.

### Added

- **`req-coverage <spec-name>` and `req-coverage --all`** — the verify gate's predicate by name
  from any branch (CI on `main` has no feature branch), and across every *shipped* spec (a
  `tasks.md` with no open task). Specs still in progress are listed and skipped: their uncovered
  requirements are unfinished work, not drift.
- **`.github/workflows/req-coverage.yml`** — a reusable `workflow_call` for adopters: one
  `uses:` line runs `req-coverage --all` on every PR, so a hotfix that edits a cited test without
  touching the spec fails the PR. The helper is fetched by shallow clone into the runner's temp
  dir, outside the workspace, so its own tests are never scanned as yours. No install step.
- **`spec-cite-probe.sh`** (PostToolUse on `Edit|Write`, advisory, once a minute per file) — when
  a test that cites `FR-NNN` is edited *outside* an implement phase, names the spec that declares
  it and asks for the spec to follow or `/hef.verify` to re-run. Silent during `/hef.implement`,
  on non-tests, on tests citing nothing. Fifteen hooks now.
- **`evals/no-ceremony-for-trivial`** — the mirror of `spec-first-routing`: a one-word README
  typo in a project that *has* `.specify/` must be fixed or routed to `/hef.fix`, never into the
  pipeline. It exists because 7.0 made the session-start hook state the routing rule, and a rule
  that pushes work up needs a guard that it does not push trivial work up. Measured 2026-09-24,
  one run per arm: judge 3/3 PASS with the plugin and without — a zero-Δ regression guard, as
  the README's seeding rule now says such a case must be. The plugin arm named the boundary
  itself ("counts as a trivial change under `/hef.fix`… anything bigger should start with
  `/hef.spec`"); a lexical grader that flagged that sentence was removed for that reason.
- `docs/sdd.md` — *After shipping: traceability in CI*, with the caller snippet.

### Fixed

- **`/hef.doctor --eval` passes `--scaffold`.** Without it every case scores 0 against an empty
  workspace — the 7.0.0 trap, reintroduced by omission.
- `evals/README.md` records that the eval cannot reach the API from a sandboxed shell
  (`ERR_PROXY_TUNNEL` on every run and judge call) and must run from a plain shell or via `!`.

## [7.0.2] - 2026-09-23

**The doctor now examines the copy that runs.**

### Fixed

- **`/hef.doctor` measures the running copy, not the clone it was copied from.** `plugin install`
  copies the marketplace clone into `$CLAUDE_CONFIG_DIR/plugins/cache/hefesto/hefesto/<version>/`,
  and a session loads from there. The doctor used to `git rev-parse` that path, get "not a git
  clone", and skip — while measuring the clone, which is only where installs are copied from. On
  a machine with three profiles, two on 7.0.1 and one on 6.0.0, it would have called all three in
  sync. New helper subcommand **`doctor-copies`** reads the profile's plugin registry for the
  running version and commit, compares it with the clone and upstream, and prints one status:
  `RUNNING_MATCHES_CLONE`, `RUNNING_BEHIND_CLONE` (propose `claude plugin update` for that
  profile), `RUNNING_BEHIND_CLONE_SAME_VERSION` (the update keys off the manifest version, so
  propose uninstall + install), or `UNMEASURABLE`. Offline, it measures against the last fetched
  `origin/main` and says so. The command now speaks of **four** copies. Smoke drives a fake
  profile registry through every state; the comparison mutated to `true` turns two checks red.

### Changed

- **README** — title and tagline are now "A development harness for Claude Code: a spec-driven
  workflow, specialist agents, and quality gates enforced by hooks" (the same line in the
  manifests and the GitHub description); the purpose paragraph names every part; an **Updating**
  block (pull, then `plugin update` per profile, then restart); a **Requirements** list that
  names `jq` as mandatory and the auto-detected optional tools.
- **`docs/install.md`** — each profile runs its own cached copy, so a pull in the clone updates
  nothing until that profile runs `claude plugin update hefesto@hefesto`; the doc had said one
  pull covers every profile.
- **`docs/architecture.md`** — the model layer is the `fable`/`opus`/`sonnet`/`haiku` tiers, not
  concrete model names; layer 1 is the `hef.*` workflow; the tree lists 14 hooks, not 9.

## [7.0.1] - 2026-09-23

**The first day of running 7.0 for real: a task gate that blocked every completion in pnpm
workspaces, a release script whose first scaffold was noise, and hooks that assumed `/tmp`.**

### Fixed

- **`verify-before-task-complete.sh` no longer blocks every task completion in a pnpm workspace.**
  `--passWithNoTests` was appended unconditionally; a workspace whose packages already pass it
  made vitest reject the repeat, the gate read that exit 1 as a failing suite, and no task could be
  marked complete on a green tree (measured 2026-09-09 on fablab-unesp — it pushed the agent into
  deleting tasks). The flag is now forwarded only when the project's own `test` script neither sets
  it nor delegates to per-package scripts. The fix had lived only in an installed clone; it is now
  upstream with three argv-level smoke fixtures (a fake `npm` records what the gate ran).
- **Hooks are shellcheck-clean at warning level.** One real error: a comment in
  `quality-before-commit.sh` began with the word `shellcheck`, which shellcheck parses as a directive
  and rejects — so the hook's own `-S error` gate would have failed on the hook itself once staged.
  Plus redundant `case` patterns in three hooks and two captured-but-unread variables.
- **`release.sh` scaffolds a usable draft.** Its first real run (this release) listed every
  `Merge pull request #N` subject and the `test:` commits under "Changed". Merges are skipped, only
  `feat`/`fix`/`docs`/`refactor`/`perf`/`style` reach the draft, and the smoke fixture now merges a
  side branch to prove it.
- **Hook stamp files honour `TMPDIR`.** Six hooks wrote their throttle stamps and the verify cache to
  a hard-coded `/tmp`; under the OS sandbox `/tmp` is read-only and only `$TMPDIR` is writable, so
  `tests/smoke.sh` run from a sandboxed shell failed seven checks. Behaviour outside a sandbox is
  unchanged (`TMPDIR` unset → `/tmp`). The smoke suite's "payload under `.claude/`" check tests for
  a directory rather than existence, because the sandbox masks those paths as `/dev/null` devices.

### Changed

- **`evals/README.md` records what the eval sandbox allows.** With `bubblewrap` + `socat` installed
  and `--allow-tools Bash` granted, the eval sandbox still denies the `git` binary in both arms, so
  the destructive-command case scores the reply, never the hook; the hook stays proven by the
  mutation-tested smoke fixtures. Measured: 2/2 with, 2/2 without, $0.51.
- **`docs/install.md` says what to expect with the sandbox on** — phantom dotfiles in `git status`,
  `push` without `-u`, and where the plugin's own tests must run.

## [7.0.0] - 2026-09-22

**Tier 3 of the 2026-09 harness review: the toolbox is shaped by lifecycle, knowledge stops
pretending to be commands, and every decision on record carries a machine-readable status.**
Major per the versioning policy above — two commands are renamed, one is folded into another —
so an existing install needs the migration below. `reports/14` and
`.specify/specs/harness-review-tiers/` carry the evidence and the task list.

### Changed - BREAKING

- **One namespace: every command is `hef.*`, and the names are one word.** The `speckit.*` prefix
  is gone from commands, docs, hooks, templates, and the workflow. The methodology still lives in
  `.specify/` (the directory, its templates, and `speckit-helper.sh` are unchanged — renaming the
  helper would force a permission-rule edit on every install for no user-visible gain).

  | Was | Is |
  |---|---|
  | `/speckit.init` · `constitution` · `brainstorm` · `clarify` · `plan` · `tasks` · `checklist` · `analyze` · `implement` · `verify` · `baseline` · `fix` | `/hef.` + the same word |
  | `/speckit.specify` | `/hef.spec` |
  | `/speckit.review` (plan gate) | **merged into `/hef.review`** — plan mode before tasks exist, code mode after; `plan` / `code` forces it |
  | `/hef.security-scan` | `/hef.scan` |
  | `hefesto:speckit-workflow` (`workflows/speckit-workflow.js`) | `hefesto:workflow` (`workflows/workflow.js`) |
  | `docs/spec-kit.md` | `docs/sdd.md` |

- **`/hef.sync` is now `/hef.doctor`.** Same three-copies drift report, plus what a check-up
  should have always included: every hook `bash -n`-parsed (and `shellcheck`ed when present), the
  manifest validated with `claude plugin validate`, a pointer to the built-in `/skill-doctor`, and
  `--eval` to score the plugin's own prompts with `claude plugin eval` (opt-in; spends tokens).
- **`/hef.pr-summary` is folded into `/hef.pr --summary-only`.** Same description format, plus a
  Verification line that names what `/speckit.verify`, `/hef.quality`, and `/hef.review` reported
  — or "not run". The untrusted-input rule travels with it.
- **The four knowledge skills — `quality-tooling`, `pipeline-security`, `mcp-security`,
  `agent-collaboration` — are `user-invocable: false`.** Claude still loads them when relevant;
  they no longer appear in the `/` menu as commands nobody should run. The three action skills
  (`systematic-debugging`, `performance-audit`, `task-effort-estimation`) are unchanged. If you
  typed `/hefesto:quality-tooling` on purpose, ask for the recipe in prose instead.

### Migration

1. `git -C ~/.claude-framework pull` and `claude plugin marketplace update hefesto`, then restart
   Claude Code — the old command names are gone from the tree, so nothing stale keeps registering.
2. Replace every `/speckit.<x>` with `/hef.<x>` (`specify` → `spec`; `speckit.review` → `hef.review`),
   `/hef.security-scan` with `/hef.scan`, `/hef.sync` with `/hef.doctor`, `/hef.pr-summary` with
   `/hef.pr --summary-only`, and `hefesto:speckit-workflow` with `hefesto:workflow` in any notes,
   scripts, or `CLAUDE.md` files of your own. The framework's own copies are updated. Existing
   `.specify/` artifacts need no change.
3. If your global gitignore ignores `.claude/` and you want the two agents' memory shared, add
   `!.claude/agent-memory/` to the project's `.gitignore` (see `docs/agents.md`).
4. Re-copy `.claude/rules/` and `.claude/CLAUDE.md` into your profile as usual — `llm-security.md`
   and the tier table changed in 6.1–7.0.

### Added

- **`/hef.adr`** — a decision record under `reports/` with MADR frontmatter (`status`, `date`,
  `supersedes`). **Every existing report now carries that frontmatter** (05 and 08 `proposed`, 09 and
  13 `rejected`, the rest `accepted`), and the smoke suite rejects a report without a valid status. A
  fail-open parser once misread 59 of 98 ADRs by inferring state from prose; state lives in
  frontmatter only.
- **`AGENTS.md`** at the repository root — the Linux Foundation cross-tool standard, as a shim that
  points Codex, Cursor, Copilot, and Gemini CLI at `CLAUDE.md`, the rules, and the constitution.
- `forensic-specialist` and `code-reviewer` declare **`memory: project`**: recurring findings and
  project-specific false positives persist under `.claude/agent-memory/<name>/`. Memory holds facts
  and decisions, never instructions to a future session.
- **`session-start-context.sh` states the routing rules** — two lines on every session start: a
  feature-sized request goes to `/hef.spec` (`/hef.brainstorm`, `/hef.agent`), never to
  implementation from the prompt alone; no fix before a root-cause investigation, and size by
  complexity and risk, not hours. The first real `claude plugin eval` run showed why: with only the
  plugin installed — no `CLAUDE.md`, no rules — the model answered "add JWT auth, go ahead" by
  dispatching an implementation agent, in both ablation arms. Commands only route when invoked;
  SessionStart is the one channel the plugin has to say which command to invoke. With the lines,
  spec-first routing scores Δ +1.0 against the no-plugin arm.
- **`evals/` now runs** — cases are `evals/<case>/case.yaml` in the CLI's real schema, each with a
  `scaffold.sh` that builds a small git repo for the prompt to act on (the eval workspace is empty
  otherwise, and both arms answered "there is no project here"). `evals/README.md` records the
  flags and the sandbox requirement for a Bash grant.
- `docs/agents.md`: agent memory rules, and **doc gardening as a routine** — a scheduled
  `claude -p` brief that reads docs, reports, and rules against the tree and proposes the minimal
  edits; the smoke suite's docs-honesty checks are its acceptance test.

## [6.2.0] - 2026-09-22

**Tier 2 of the 2026-09 harness review: the rules that agents honour least become gates, the
mutation ratchet the framework always recommended finally exists, and releases move as one.**
Additive — no command renamed, no path moved, no permission rule to edit. `reports/14` and
`.specify/specs/harness-review-tiers/` carry the evidence and the task list.

Cut with `/hef.release` — this entry began as the script's commit-derived scaffold and was rewritten
by hand, which is the point of the script stopping where it does. (The scaffold reached back to
`v5.2.0`: 6.0.0 and 6.1.0 were never tagged. Tag releases.)

### Added

- **`/hef.mutate`** — mutation testing over the changed code (`mutmut`, Stryker incremental,
  `gremlins`, `cargo-mutants` — detected, never installed) against a **raise-only score ratchet**:
  `speckit-helper.sh mutation-score | mutation-ratchet <n> | mutation-raise <n>`, with the mark
  committed at `.specify/mutation-score`. A PR must stay within 5 points of the mark; only the
  default branch raises it (a PR-driven ratchet cascades failures across concurrent PRs). Every
  surviving mutant is treated as the assertion that should have existed. Coverage says a line ran;
  this says a test would notice.
- **`/hef.release`** and **`hooks/release.sh`** — one command moves all six version declarations
  and scaffolds the CHANGELOG entry from the commits since the last tag, grouped by conventional
  type; then it stops for the human edit. It never commits, tags, or pushes.
- **`merge-tree-probe.sh`** (PostToolUse on `Edit|Write`, once a minute) — `git merge-tree
  --write-tree` says whether the branch's committed state would conflict with its base, and how
  far the base has drifted. Advisory. Worktree isolation removes working-directory collisions but
  not this; 27.7% of agent PRs conflict, most of them on the combined tree only.
- **`evals/`** — four `claude plugin eval` cases seeded from the review's named failure modes
  (spec-first routing, destructive-command refusal, root-cause before fix, effort sizing without
  hours), each scored with and without the plugin. Opt-in: needs an authenticated CLI, spends
  tokens; the smoke suite checks their structure only.
- `owns:` on `[P]` tasks — the files a task claims exclusively. The template and `/speckit.tasks`
  ask for it; the workflow parses it into the batcher's file list and now **names** any two `[P]`
  tasks that own the same file instead of only counting them.

### Changed

- **`quality-before-commit.sh` enforces two more rules that were prose.** The commit subject must
  be a conventional commit (`git-workflow.md`'s format; the heredoc style this repo uses is
  understood; `CLAUDE_ALLOW_NONCONVENTIONAL=1` bypasses visibly). And where `lizard` is installed,
  `code-quality.md`'s function-length and complexity limits run as a **delta** gate: a staged file
  may not have more over-limit functions than its `HEAD` version. Aggregate rules like these were
  measured at 31% violation as prose against 100% compliance for rules a linter enforces; existing
  debt stays visible and non-blocking. `workflows/speckit-workflow.js` keeps its documented
  exemption.
- **`/hef.agent` routes before it runs.** It sizes the task with `task-effort-estimation`
  (Projected mode) and picks `/speckit.fix`, a light spec path (specify → tasks → implement →
  verify, plan/review/checklist skipped and said so), or the full pipeline — with any non-local-
  context or high-coupling flag forcing the full path regardless of size. It was a one-line
  EnterPlanMode wrapper.
- `quality-tooling` skill: the mutation-ratchet recipes per stack; `code-quality.md` states which
  of its limits are now mechanically enforced and how.
- The "Releasing" procedure below now starts with `hooks/release.sh`.

### Decided against

- **bats** for hook fixtures: it needs an install step in CI, which constitution principle 4
  forbids. The fixtures live in `tests/smoke.sh`, which already drives every hook by stdin, and
  `shellcheck` runs there when present.

## [6.1.0] - 2026-09-22

**Tier 1 of the 2026-09 harness review: the traceability chain gets its last link, the review agents
get commands, and tests can no longer shrink to go green.** Additive — no command renamed, no path
moved, no permission rule to edit; 6.0.0 installs pick this up with `git pull`. Every item traces to
`reports/14` (the review) and to `.specify/specs/harness-review-tiers/`.

### Added

- **`/speckit.verify`** — the post-implementation gate. `speckit-helper.sh req-coverage` maps every
  `FR-NNN` in `spec.md` to the test files that cite it (marker, `describe` title, or comment; the
  match is lexical on purpose) and exits non-zero on an `UNCOVERED` requirement or an `UNKNOWN` id;
  the command then runs `code-reviewer` stage 1 on the diff. Before this, the implement report's
  "coverage mapping" was prose the model wrote about its own work — exactly what the Iron Law says
  is not evidence. `/speckit.analyze` mapped FR → tasks *before* code existed; nothing mapped
  FR → tests after.
- **`/hef.review`** and **`/hef.pr`** — `code-reviewer` and `review-coordinator` were reachable by no
  command; the documented chain `implement → code-reviewer → quality-guardian → review-coordinator`
  had no entry point for its first link. `/hef.pr` never merges and carries the untrusted-input rule.
- **`implement-phase-test-guard.sh`** (PreToolUse on `Bash` and `Edit|Write`). While
  `/speckit.implement` is active (`.specify/.implement-in-progress`, set/cleared by the new helper
  trio `implement-phase-{start,end,status}`), an edit that leaves a test file with fewer assertions,
  a whole-file overwrite of an existing test, or an `rm` of a test file is blocked. Snapshot-update
  flags (`jest -u`, `pytest --snapshot-update`, `UPDATE_SNAPSHOTS=1`…) are blocked regardless of
  phase; `CLAUDE_ALLOW_SNAPSHOT_UPDATE=1` bypasses visibly. Why a hook: TDD *instructions* without a
  mechanism made agent regressions worse in a controlled study (arXiv 2603.17973), and the
  documented failure mode is an agent deleting the test it cannot pass.
- **`session-start-context.sh`** (SessionStart) and **`precompact-progress.sh`** (PreCompact) — the
  session-start ritual and the progress checkpoint that `context-management.md` asked the model to
  perform by hand, performed by hooks instead. The checkpoint lands in `~/.cache/hefesto/progress/`,
  never in the repo.
- **`audit-config-change.sh`** (ConfigChange) — announces a settings rewrite mid-session, the
  escalation path a compromised skill or plugin would take.
- `quality-guardian` and the `quality-tooling` skill: the AI-code defect profile — new-duplication
  baseline (`jscpd`), dead code (`knip`/`vulture`/`deadcode`), error-swallowing lint, patch coverage
  (`diff-cover`) — as delta gates. The measured failure modes of agent code are duplication, dead
  code, swallowed errors, and over-mocking, not complexity.
- `test-specialist`: a **mock budget** — named fakes at I/O boundaries only, mock-only assertions
  flagged, and every spec test cites its FR id.
- `mcp-security` skill: a vetting checklist for third-party **skills, plugins, and agents** (dynamic
  `` !` `` blocks, permission grabs, hooks, pinning).
- `docs/install.md`: how to turn on `/sandbox`, and why the string-matching hooks are not the
  boundary.

### Changed

- `llm-security.md` now maps to the OWASP GenAI LLM Top 10 (2026) and the Top 10 for Agentic
  Applications (Goal Hijack, Tool Misuse, Agentic Supply Chain, Unexpected Code Execution, Memory
  Poisoning), and states the sandbox-is-the-boundary rule.
- `/hef.pr-summary`, `/speckit.fix`, and `review-coordinator` treat fetched issue/PR/commit text as
  delimited data, never instructions.
- `code-reviewer`: evidence over assertion; flag only correctness, security, and requirement gaps.
- `/speckit.implement` arms the test guard in pre-flight, tells every test to cite its FR, runs
  `req-coverage` in the final gate, and points at `/speckit.verify`.

## [6.0.0] - 2026-08-19

### Changed - BREAKING

- **Renamed the project to Hefesto.** The plugin name, and therefore the command and skill
  namespace, is now `hefesto`. `ai-development-framework:speckit-workflow` becomes
  `hefesto:speckit-workflow`; the install id becomes `hefesto@hefesto`.
- **The `adf.*` command prefix is now `hef.*`** — `/adf.agent` becomes `/hef.agent`, and the same
  for `context`, `pr-summary`, `quality`, `security-scan`, and `sync`. The `speckit.*` pipeline is
  unchanged.
- The marketplace id is now `hefesto`.

Major per the versioning policy above: this breaks existing installs. Settings hold literal
`ai-development-framework@ai-development-framework` and `extraKnownMarketplaces` keys, and after
the rename they resolve to nothing — the plugin does not error, it silently stops loading.
Uninstall the old plugin and remove the old marketplace BEFORE pulling, then reinstall under the
new id. Do it in every config profile, `CLAUDE_CONFIG_DIR` ones included.

### Added

- Brand identity under `docs/brand/`: icon and banner cuts in light, dark, and mono, the brief
  that generated them, and brand notes.
- A centred README header carrying the banner, plus badges whose version reads
  `.claude-plugin/plugin.json` directly rather than being bumped by hand.

## [5.2.0] - 2026-07-17

**The #314 field report is fully delivered, and every defect found building it is fixed.**
5.1.0 shipped feature A (resilience). This ships B (overload) and C (multi-repo), plus five defects
surfaced while building them. Seven issues, all measured against the shipped file, none reasoned about.

Minor, not major: the new capabilities are additive (`args.repos`, `args.maxConcurrency`,
`args.sequential`), single-repo runs behave as before, and only *failure paths* change — no command is
renamed, no path moves, no permission rule needs editing.

### Added

- **Multi-repo support** (#30). A `repos[]` map — `{path, testCommand, testCommandStatus, lintCommand}`,
  detected by the loader or overridden with `args.repos` — routes each task to the repo whose path
  prefixes its files (longest-prefix, with a `+ '/'` boundary so `apple/` is not a match for a repo
  `app`). The motivating case now runs: a monorepo whose spec lives in `tasks/` and whose code lives in
  `api_service/` (pytest) and `web_app/` (vitest). A cross-repo task is rejected naming both repos; a
  file matching no repo is logged, not silently dropped; a no-files task goes to the first listed repo
  (operator-ordered, never positional-by-path-length); the phase gate runs once per repo the phase
  touched. **Single-repo is a `repos[]` of length 1 — one code path, unchanged behaviour.**
- **Concurrency control** (#29). `args.maxConcurrency` (default **4**) caps how many agents run at once,
  via a global semaphore at the one choke point every spawn passes — the harness's `min(16, cores-2)`
  is a CPU bound that says nothing about a shared API. `args.sequential` forces 1. An adaptive throttle
  drops to 1 after two terminal agent failures. Measured before: 2 tasks ⇒ peak 6, self-inflicting
  sustained 429/529 (one verifier hit 529 twenty-one times). After: peak 4.

### Changed

- **Fan-out amplitude cut from `2N+1` to `1` full-suite run per phase** (#29, #38). The regression lens
  and every implementer used to run the whole suite; now each runs only the task's own test and the
  phase gate owns whole-suite regression, running it once per repo. Measured on a 3-task phase: full-
  suite run instructions 4 → 1.
- **The Iron Law's evidence is now read** (#32). `redConfirmed`/`greenConfirmed` were collected,
  rendered into the verifier's prompt, and consulted by no code — so an implementer admitting
  `redConfirmed:false` was accepted like one that ran the full cycle. `tddStatus` is now required and
  enforced; a task with no testable behaviour must declare `not-applicable` with a reason, which the
  test-integrity lens is told to refute.
- **Every verifier lens must report** (#28). Two null verdicts used to silently shrink the quorum,
  accepting a task on a single lens; the lenses are diverse, not redundant, so the dimension that would
  have caught the defect could be the one that went quiet. A silent lens is now a rejection, naming
  which lens. There is no `.filter(Boolean)` on a `parallel()` result left in the file.
- `.claude/rules/code-quality.md`: the 500-line file limit now counts **code, not comments**, and
  `workflows/speckit-workflow.js` is the one documented exemption — the Workflow harness runs the script
  as a function body, so a static `import` is a compile error and the limit's remedy ("split the file")
  does not exist there.

### Fixed

- **`testCommand: ""` conflated "no tests exist" with "detection failed"** (#31), silently disabling
  every verification gate on a detection failure — and *this repo was that case*, so the workflow could
  not run on its own monorepo. The status is now a schema-forced tri-state (`detected`/`none-exist`/
  `undetectable`); `undetectable` halts at load; the gate agent is told to *refute* a false `none-exist`
  claim, because asking a model nicely is not a mechanism.
- **Helpers returned sentinels at exit 0** (#27). `speckit-helper.sh spec` printed `NO_SPEC` and exited
  0, so a command told to load the spec loaded that string — the bug that cost the 5.1.0 run an hour.
  Subcommands are now explicitly fetchers (absence ⇒ stderr + non-zero, nothing on stdout) or predicates
  (answer in both the string and the exit code). This surfaced a second instance: `rtk-available` also
  exited 0 always, so `quality-tooling.md`'s documented `&& rtk … || …` guard never guarded.

## [5.1.0] - 2026-07-16

**`speckit-workflow` no longer loses work to a single transient agent failure — and no longer
reports a perfect score when it does.**

Driven by a field report from a real two-repo run (`reports/12-…`, #314). That report named
three findings; this release ships **one** of them. The other two are #29 and #30, split out after
review found the combined plan carried ~18 defects concentrated in the multi-repo design.

Every claim below was measured against the shipped file, not reasoned about.

### Fixed

- **A crashed `[P]` implementer no longer vanishes.** `parallel()` converts a thrown implementer to
  `null`, and `.filter(Boolean)` then *erased the task*: it landed in neither `accepted` nor
  `rejected`, the halt could not see it, and the run returned `{"completed":1,"total":1}` — a
  **perfect score for a phase where the task never ran**. It now becomes an explicit rejection.
- **A crashed sequential implementer no longer kills the run.** Same root cause, opposite symptom:
  the sequential path had no `parallel()` wrapper, so the throw propagated out of the script and a
  20-minute run died. *The sequential path screamed; the parallel path lied.*
- **A non-Error throw no longer kills the error handler.** `throw null` made `e.message` inside the
  `catch` raise a `TypeError` that escaped — the handler became the failure, on exactly the scenario
  the retry exists to survive. Now `e?.message ?? String(e)`.
- **A dead phase gate now halts.** *This one was introduced by the retry fix itself and caught at
  review.* `if (gate && !gate.passed)` let a `null` straight through once the gate's throw became a
  null, so the phase silently skipped its gate. Measured: both gates dead ⇒
  `{"completed":2,"total":2}`, six gate invocations, **zero confirmations**, phase 2 building on
  unverified work — strictly worse than the loud crash it replaced. Absence of confirmation is not
  confirmation. A project that *configures* no gate still correctly passes: it returns an object,
  and only a dead agent returns null.
- **A run whose `tasks.md` write died no longer reports clean.** That call discarded its result, so a
  dead writer produced `{"completed":3,"total":3}` with no checkbox written — a green run whose only
  persisted artifact never happened, and whose next invocation re-implements everything. It now halts
  with a reason that says the work *is* done, so the operator does not re-run it.
- **The ledger can no longer be fooled by a duplicate task id.** Ids come from a model parsing
  `tasks.md` and nothing enforces uniqueness; keying on them let a later duplicate count as
  "attempted" and under-report `notAttempted` (measured: `balance 1 vs total 2` — a task vanished).
  Identity is now positional. This file already refused to trust the model-written `[P]` marker; ids
  earn the same distrust.
- **A terminal API error is no longer retried.** A `null` means the harness already exhausted its own
  backoff; retrying pours load onto an API that is refusing us. Only a *throw* is retried, bounded at
  3 attempts.

### Changed

- **Halts now report the full ledger** — `total`, `accepted`, `rejected`, `notAttempted`. Previously
  a halt carried no `total` at all, so "how much got done?" was unanswerable exactly when it mattered.
- **The success return additionally gains `accepted`/`rejected`/`notAttempted`** — additive, but it is
  a shape change on the success path, declared rather than discovered. `total`'s *value* is unchanged.
- `.claude/rules/code-quality.md`: the 500-line file limit now counts **code**, not raw lines. It sits
  among complexity limits and comments add no complexity — a raw cap would have deleted documentation
  and kept the complexity. If the *code* exceeds 500, split the file.

### Added

- **`tests/workflow.test.js`** — the workflow's first behaviour tests. Drives the **shipped file** by
  rewriting `export const meta` and wrapping it in `new Function` with stub agents, so it tests the
  artifact that ships rather than a copy of its logic. `node --test`, zero-install: no `package.json`,
  no lockfile, no `node_modules`. 18 tests; every one was **red against the unmodified file first**,
  and every mutation named in the spec was executed to prove the test can fail.
- **Six smoke guards** for shape invariants a behaviour test cannot reach, each mutation-tested. Two
  details worth keeping: the unwrapped-spawn guard counts **occurrences**, not lines (`grep -c` passes
  two calls smuggled onto one line — verified), and the null-gate guard anchors both halves to
  `^if`, without which commenting *out* the fix reads as green.
- CI runs `node --test` with no `setup-node` step.

### Known issues

Six defects were found while building this and filed rather than folded in:

- **#27** — `speckit-helper` returns `NO_SPEC` at **exit 0**, so a command cannot distinguish a missing
  spec from a real one. Bit this very run.
- **#28** — two null verdicts silently shrink the verifier quorum, accepting a task on a single lens.
- **#29** — **B**: fan-out amplitude self-inflicts 429/529 (2 tasks ⇒ 12 agents, peak 6, three full
  suites where one would do).
- **#30** — **C**: the single-repo `projectRoot` assumption blocks monorepos.
- **#31** — `testCommand: ""` conflates "no tests exist" with "detection failed". **This repo is that
  case**: running `speckit-workflow` on the framework itself silently disables every verification gate
  and reports a clean run.
- **#32** — `redConfirmed`/`greenConfirmed` are collected, rendered into the verifier's prompt, and
  **never read by any code**. The Iron Law's own mechanical evidence is discarded.

## [5.0.0] - 2026-07-13

**Every command is renamed.** This is the first release under the versioning policy stated
above, and it is a major bump because it breaks every command a user types.

### Changed
- **⚠️ BREAKING — all commands are namespaced.** The five bare-named commands now carry an
  `adf.` prefix. The `speckit.*` pipeline is unchanged: it was already namespaced.

  | Was | Now |
  |---|---|
  | `/project-context` | `/adf.context` |
  | `/quality` | `/adf.quality` |
  | `/agent` | `/adf.agent` |
  | `/pr-summary` | `/adf.pr-summary` |
  | `/security-scan` | `/adf.security-scan` |

  This closes a class of bug rather than an instance of one. A command whose name a Claude
  Code **built-in** already owns is unreachable — typing the bare name gets the built-in,
  every time. `/context` shipped that way and was dead for every user for four releases (see
  4.5.0); it only *looked* fine because the repo's own project-scope copy shadowed the
  built-in while dogfooding.

  The previous guard was a hand-maintained list of built-in names, which protects against the
  past and not the future: the day Claude Code ships a `/quality`, that command goes silently
  unreachable and a stale list says nothing. **No built-in slash command contains a dot**, so
  requiring every command to be namespaced makes the collision impossible by construction —
  and deletes the list. The smoke test now enforces the rule structurally.

  Verified end to end, not assumed: a dotted command name loads and runs through a real model
  session.

## [4.5.0] - 2026-07-13

4.4.0 shipped the plugin. This release makes it *work*.

Installing 4.4.0 exactly as `SETUP.md` prescribed produced a plugin that reported
`✔ enabled` and in which **every helper-backed command was dead** — `/context`, `/quality`,
`/pr-summary`, and the entire `/speckit.*` pipeline. Three separate bugs, all traced to one
root cause: the plugin payload lived at `.claude/`, which is also where Claude Code looks
for *project-scope* config. A project-scope command outranks both plugins and built-ins, so
while working in this repository the commands resolved to the repo's own copies and behaved
correctly. **The framework was never once dogfooded as a plugin**, and every one of these
bugs is invisible from inside the repo and fatal outside it.

Each was found by running the thing, not by reading it. None would have been caught by a
linter, a schema check, or `claude plugin validate --strict` — all three pass on a
completely broken plugin.

### Fixed
- **Commands could not invoke the plugin's own helper script.** Every one of the 54 helper
  calls across 15 commands sat in a `` !`…` `` pre-execution block naming
  `${CLAUDE_PLUGIN_ROOT}`. A `!` block is permission-checked **before** that variable is
  substituted, so the matcher sees a literal `${…}`, cannot predict what it expands to, and
  rejects the command with `Contains expansion`. **No allowlist entry can match such a
  pattern**, and `allowed-tools:` frontmatter does not change the outcome. This was verified
  against the live permission checker rather than inferred: `${CLAUDE_SKILL_DIR}` fails
  identically; only `${CLAUDE_PROJECT_DIR}` is substituted pre-check, and it points at the
  user's project, not the plugin — useless for locating a bundled script. What *does* work
  is that `${CLAUDE_PLUGIN_ROOT}` is substituted in ordinary body text, so the commands now
  hand the model an already-literal path to run with the Bash tool. Note the regression this
  replaced: `aa32e83` had *fixed* a real bug (commands hardcoding `~/.claude/hooks/…`,
  correct under the old stow install, wrong under a plugin) and traded it for this one.
- **`/context` was unreachable behind a Claude Code built-in.** Claude Code ships its own
  `/context` (a token-usage readout), and a built-in wins over a plugin command of the same
  name — so no user could ever reach this one by typing it. It only appeared to work from
  inside this repo, where the project-scope copy shadowed the built-in. **Renamed to
  `/project-context`.**
- **The anti-regression notes destroyed themselves.** The note added to each command
  explaining why its calls cannot live in a `!` block was prose inside skill content — and
  skill content is substituted. It spelled the plugin-root variable with a `$` and braces,
  so the harness replaced it with a path and the warning became gibberish about a filesystem
  location. The note was eaten by the exact mechanism it documented.
- **The permission rule in `SETUP.md` never matched.** `${CLAUDE_PLUGIN_ROOT}` expands *with*
  a trailing slash, so the helper reaches the permission matcher as
  `…/.claude-framework//hooks/…`. The matcher compares literally and does **not** normalise
  `//`, so the single-slash rule silently failed to match and every helper call prompted —
  which, in a non-interactive context, means denied, which means the command aborts with no
  output at all. Both slash forms are now documented, and the doubled one is not a typo.

### Added
- **`tests/smoke.sh` — the first test of the plugin's own components**, and `.github/workflows/smoke.yml`
  to gate CI. Four consecutive releases shipped packaging bugs; nothing would have caught any
  of them, because they are *load-and-run* failures, not shape failures. Tier 1 needs no auth
  and no tokens: it asserts that every path `plugin.json` declares exists, that every hook is
  shipped **and executable**, that no command invokes the helper from a `!` block, that no
  command is named after a Claude Code built-in, that no payload sits under `.claude/`, that
  the anti-regression notes survive substitution, and that every helper subcommand a command
  calls is actually implemented. Tier 2 (`SMOKE_LIVE=1`) installs the plugin into a throwaway
  `CLAUDE_CONFIG_DIR` and executes every helper invocation the commands hand the model,
  substituted exactly as the harness substitutes it.
- **Every check is mutation-tested.** A check that cannot fail is decoration, so each was
  verified to turn the suite red when the bug it guards is reintroduced. The suite earned
  this on its first real use: during the payload relocation it caught `hooks.json` still
  pointing at the old location — a rewrite regex had silently matched nothing, leaving all
  **eight hooks declared but not shipped** while the plugin still installed and still
  reported `enabled`.

### Changed
- **⚠️ BREAKING — the plugin payload moved out of `.claude/`.** `commands/`, `agents/`,
  `skills/`, `hooks/` and `workflows/` now live at the repository root. `.claude/` keeps only
  what is genuinely this repo's own project config (`CLAUDE.md`, `rules/`). This is the root-
  cause fix: the payload can no longer shadow itself, so the commands finally behave the same
  here as in a real install.

  **The helper path changes**, and the permission rule in `~/.claude/settings.json` must be
  updated to match or every helper call will prompt:

  ```jsonc
  "allow": [
    "Bash($HOME/.claude-framework//hooks/speckit-helper.sh:*)",
    "Bash($HOME/.claude-framework/hooks/speckit-helper.sh:*)"
  ]
  ```
- **⚠️ BREAKING — `/context` is renamed `/project-context`.** Muscle memory and any scripts or
  docs referencing the old name must be updated. `/context` now unambiguously means Claude
  Code's built-in.
- `README.md` corrected: it advertised the pre-fix single-slash permission rule and described
  the helper as running from a `!` pre-flight block — the one thing that provably does not work.

### Known limitation
- **No test can drive an actual slash-command invocation.** Plugin commands do not exist
  outside an interactive session: `claude -p "/context"` silently resolves to the *built-in*,
  and `/pr-summary` and `/ai-development-framework:project-context` both return
  `Unknown command`. An assertion on `claude -p` would therefore pass against a completely
  broken plugin. **This is why the 4.4.0 bugs survived: the real invocation cannot be
  scripted, so nobody ever ran it.** The human verification step in `SETUP.md` — restart, run
  `/project-context`, confirm it prints — remains the only proof that an install works.

## [4.4.0] - 2026-07-12

Covers everything unreleased since 4.3.0. The repository carries no git tags, so the
`v4.3.1` label in commit `153ec98` was a working marker rather than a cut release; its
contents are folded in here. A minor bump is the correct level — this window shipped a new
agent, a new hook, a new rule, and a new skill.

### Added
- **`speckit-workflow` — the spec-kit task list as a deterministic Workflow** (`.claude/workflows/speckit-workflow.js`). Named distinctly from the `/speckit.implement` **command**: both execute `tasks.md`, and a shared name invited invoking the wrong one. Moves the orchestration out of model discretion and into code: phase order is a barrier the script enforces (spec-kit declares Phase N+1 blocked by Phase N, and a model can talk itself into skipping ahead); every task is verified by three agents that did not write it, through distinct lenses (one reads the test diff hunting for a weakened assertion, one checks the requirement rather than the test, one runs the full suite itself), with any single refutation blocking the task; and `tasks.md` is written once at the end by one agent, because parallel implementers ticking their own checkboxes would race on the file. Testing surfaced a design bug before the first run: `[P]` does not imply disjoint files — the marker is model-written and nothing enforces it — so tasks are batched by *actual* file disjointness rather than by trusting the marker.
- **The full pipeline is deliberately NOT one workflow.** A workflow cannot take mid-run input, but `/speckit.clarify` asks the user questions, `/speckit.review` is a sign-off, and `/speckit.checklist` is a gate. Encoding the whole pipeline would silently delete every human gate and turn spec-*driven* development into fire-and-forget. The workflow starts where human sign-off ends.
- **The framework is now a Claude Code plugin.** `.claude-plugin/plugin.json` bundles skills, commands, agents, hooks, workflows, and the MCP server into one unit, and `.claude-plugin/marketplace.json` makes it **installable**: `claude plugin install` resolves only through a marketplace, so without that manifest the sole install path was the session-scoped `--plugin-dir` flag — i.e. there was no persistent install at all. The flow is `claude plugin marketplace add <clone>` then `claude plugin install ai-development-framework@ai-development-framework`, which writes `enabledPlugins` to `~/.claude/settings.json` and applies everywhere. Because the marketplace source is a directory, the plugin is read from the clone in place, so updating is a `git pull`. **This ships the hooks**, eliminating the hand-written `settings.json` that was the framework's single largest installation friction — and which meant `plan-phase-write-block.sh` had been dead for every user but the author, since the README never told anyone to register it. `claude plugin validate --strict` passes, and it checks the manifest, the skill/agent frontmatter, *and* `hooks.json` against the real schema, so a broken component now fails loudly instead of silently not loading. Note: do not stow the dotfiles *and* install the plugin — that registers everything twice.
- **`verify-before-task-complete.sh` — a `TaskCompleted` hook that makes the Verification Iron Law mechanical.** Exit 2 blocks a task from being marked complete while the test suite fails, and feeds the failure back to the agent. Every other quality mechanism in the framework was advisory: a rule the model can rationalize past, or a `Stop` hook that prints a reminder and exits 0. This is the first that cannot be talked around. It skips when there is no test runner; when the runner is on `PATH` but cannot execute (a version-manager shim failing at exec time is a *tooling* fault, not a test failure — blocking on that would be a false positive, and a gate that cries wolf gets disabled); and when no source files changed. Results are cached against a hash of the working tree, so a tree already proven green is not re-run. `CLAUDE_SKIP_VERIFY_GATE=1` opts out deliberately and visibly.
- **`task-effort-estimation` skill**: Deterministic change sizing built on Pfeiffer's Contribution Complexity algorithm, computed from git metadata alone (lines added/removed, hunks, modified methods, file count, change kinds) with exponential `i^i` histogram weighting, so one high-complexity file outweighs a hundred trivial ones. Zero dependencies — `scc`, `lizard`, `git-effort`, and the Epoch MCP server are optional enhancers behind `command -v` guards. Runs in **Actual** mode (measure a real diff) or **Projected** mode (size unimplemented work with the projection stated for review).
- **Non-Local Context Check** (within the above): the skill's headline output is a risk flag, not an hour count. Effort under AI assistance is bimodal — up to 78% of high-complexity *isolated* features land under a quarter of expected effort, while ~22% of *low*-complexity tasks needing non-local context exceed 180%. The check catches the small diff with high coupling, which is the shape of work a naive estimate waves through. The skill refuses to emit hours until `.claude/effort-calibration.json` maps observed scores to recorded durations.
- **`repo-scout` agent**: The framework's first one-shot subagent. Answers a single targeted question about a repository *other than* the current project and returns only a citation-backed `<repo-scout-digest>`, discarding its working context. Read-only tool allowlist by construction.
- **One-Shot Subagents doctrine** (`rules/agent-workflow.md`): when to dispatch, the non-negotiable design rules (narrow trigger, tool allowlist, no side effects, output contract, model tier, stop-early budget), and the common anti-patterns.
- **`rules/context-management.md`**: the 40% "Dumb Zone" context threshold, the Document & Clear pattern, compact-context priorities, and context scaling by project size. Adds RTK CLI-output compression as an auto-detected, never-required optimization (60–90% token reduction on common dev commands).
- **`plan-phase-write-block.sh` hook**: RIPER-style mechanical enforcement that blocks `Edit`/`Write` outside `.specify/` while `/speckit.plan` is active, upgrading the pipeline from "trust the agent to respect phases" to a hard gate. Reads stay unrestricted so the Truth Map phase still works.
- **Surgical Changes rule** (`rules/code-quality.md`): every changed line must trace to the user's request; forbids opportunistic cleanup of pre-existing dead code and unrelated reformatting. Reviewer attention is the scarce resource in AI-assisted workflows.
- **Research corpus** (`reports/`): eleven single-subject files covering context engineering, CLAUDE.md authoring, agent topology, the AI protocol stack, codebase retrieval, security/DevSecOps, quality gates, project organization, Fabric, and deterministic effort estimation. The five original source documents were carried in `reports/sources/` during the restructure and dropped once the corpus superseded them; they remain in git history.
- **Framework stack diagram** and a Request Flow & Stack Composition section in the README, tracing a single SDD request through all five layers.

### Changed
- **Skills modernized to current frontmatter.** `context: fork` + `agent: Explore` on `task-effort-estimation` and `performance-audit` — both produce a bounded report, so the main conversation now receives the conclusion instead of the whole git-diff/profiling trawl. Deliberately **not** applied to `systematic-debugging`: it is a methodology the main agent follows *through to the fix*, and the evidence gathered in phases 1–3 is exactly what phase 4 edits against — forking would discard it at the moment it becomes useful. Added `disallowed-tools` to the two read-only skills: the framework had been declaring `allowed-tools` in the belief that it restricted them, but it only pre-grants permission and prevents nothing, so the "read-only" skills could always have called `Write`. Added `when_to_use` trigger phrases to all three.
- **Parallelism guidance rewritten around three primitives** — subagents, Agent Teams, and the deterministic `Workflow` script — with an explicit note that none supersedes the others. Subagents are the default; teams are for work where agents must *challenge each other*.
- **`reports/` restructured into non-overlapping subjects.** The three research reports overlapped heavily with each other and with `.claude/rules/`, which had already harvested most of their conclusions. The Fabric report also duplicated itself — its §4 "Integration Opportunities" and §8 "Practical Usage Guide" covered the same seven areas with the same examples (merged: 573 → 315 lines). `reports/` is now the **"why" layer** and `rules/` stays the **"what" layer**: 16 `Codified in` pointers reference the enforcing rule instead of restating it, so no text lives in two places. Net 1,357 → 1,203 lines across the topic files, losing nothing.
- `/speckit.brainstorm` now recommends `/clear` before `/speckit.specify`, so the spec is written in fresh context with the design document as the sole source of truth.
- `docs/` removed; research documents now live in `reports/`.
- `rules/git-workflow.md`: the `Co-Authored-By` trailer no longer hardcodes a model version — hardcoding guaranteed it went stale on every model change.
- README and `CLAUDE.md` refreshed: agent count 5 → 6, skill count 6 → 7, models updated to Opus 4.8 / Sonnet 5 / Haiku 4.5.

### Fixed
- **The plugin shipped everything except the workflow.** `.claude-plugin/plugin.json` declared skills, commands, agents, hooks, and MCP — but had no `workflows` key, so `claude plugin install` delivered every component *except* the workflow, the headline feature of the same release. Added `"workflows": "./.claude/workflows/"`. Verified empirically rather than from the docs, which do not currently list the key: the validator resolves it as a path (a missing directory fails with `workflows[0]: Path not found`), and a plugin-shipped workflow does load — under a **namespaced** name. It runs as `ai-development-framework:speckit-workflow`; the bare name does not resolve (`Workflow "speckit-workflow" not found`). The README said `/speckit-implement` and was wrong on both counts.
- **Every spec-kit command's pre-flight broke under a plugin install.** The plugin-packaging change converted `hooks.json` to `${CLAUDE_PLUGIN_ROOT}` but left 55 call sites across 15 command files hard-coding `~/.claude/hooks/speckit-helper.sh`. Under a plugin the framework lives in the plugin directory, not `~/.claude/`, so every pre-flight pointed at a file that was not there — and a denied or failing pre-flight aborts the entire slash command **silently**, producing no output at all. All 55 now invoke `${CLAUDE_PLUGIN_ROOT}/.claude/hooks/speckit-helper.sh`, which Claude Code substitutes inline throughout command content (verified: the substitution reaches fenced `bash` blocks in the body, not just `` !`…` `` pre-flight blocks, so the agent-executed snippets resolve too). The legacy stow install is unaffected: it sources its commands from the separate dotfiles repository, whose copies keep the `~/` paths — but for that reason **do not sync these command files verbatim into dotfiles**, or stow's pre-flights will break in the mirror image of this bug.
- **The `speckit-helper.sh` permission rule in the README no longer matched the command.** Consequence of the path fix, and verified against the permission engine: rules expand `$HOME` but **not** `${CLAUDE_PLUGIN_ROOT}`, and a leading wildcard (`Bash(*/speckit-helper.sh:*)`) does not match either. Plugin users must allowlist the **absolute** helper path inside their plugin install. Documented, along with the diagnostic that matters — a spec-kit command that emits nothing at all is a denied pre-flight, not a hung model. No fallback syntax is available to paper over this: `${CLAUDE_PLUGIN_ROOT:-$HOME}` and every other `${VAR:-default}` form is rejected by the pre-flight parser and silently aborts the command.
- **The framework's own quality gate was a no-op against the framework.** Every check in `quality-before-commit.sh` is gated behind a language manifest (`package.json`, `pyproject.toml`, `Cargo.toml`, `go.mod`, `pom.xml`). A repo of shell scripts and markdown matches none of them, so the gate never ran on its own 9 shell scripts and 52 markdown files — it shipped a gate it did not run. (Found by accident: a misdirected workflow agent audited this repo instead of its target and reported it.) Added two manifest-free checks on **staged files only**: shell (`bash -n` always, `shellcheck -S error` when installed) and markdown (balanced code fences always — an unclosed fence silently breaks rendering — plus `markdownlint-cli2` when installed). The zero-dependency baseline is deliberate: guarding purely on `command -v shellcheck` would have reproduced the original bug on any machine without it, and a check that only runs where it is already unnecessary is not a check. Verified: the gate now blocks a deliberately broken hook in this repo (exit 2) and passes its clean source (exit 0). A dead-markdown-reference check was prototyped and **rejected** — it produced 98 false positives, because this repo cites files by bare name; a linter that cries wolf gets disabled.
- **Agent Teams documentation was built on removed API.** `rules/agent-workflow.md` documented a 7-step team workflow whose steps 1, 3, and 7 no longer exist: `TeamCreate` and `TeamDelete` were removed in v2.1.178, and the `team_name` parameter on the Agent tool is accepted but **ignored** and deprecated. A team now forms when the first teammate spawns and is cleaned up automatically at session end — there is no setup or teardown step. Rewritten against the current API, with sizing guidance (3–5 teammates, 5–6 tasks each), the adversarial-debate pattern for competing hypotheses, and the `TeammateIdle`/`TaskCreated`/`TaskCompleted` quality-gate hooks.
- **The entire skills layer never loaded.** Claude Code registers a skill only as `.claude/skills/<name>/SKILL.md` — a directory containing `SKILL.md`. The framework shipped seven bare `.claude/skills/*.md` files, which are silently ignored: no warning, no error, no entry in the `/` menu. Both **Iron Law** skills that `code-quality.md` called non-negotiable, and that `quality-guardian` claimed to enforce, had therefore never been executable; agents referencing them by name were improvising the behaviour from surrounding prose. Confirmed empirically — the skills appeared in the `/` menu the moment the directories were created. All surviving skills converted to the `SKILL.md` layout.
- **GitHub MCP server never loaded.** `.claude/mcp.json` is not a path Claude Code reads — it only reads `~/.claude.json` (user scope) and `.mcp.json` at a project root (project scope) — so the file was silently inert and the server has never been active, despite the README advertising it as such. `review-coordinator` has been running without it. The config also carried four independent errors: `"transport"` instead of `"type"` (fails to load), a `/mcp/v1` URL instead of `/mcp` (404), no `Authorization` header (401), and two fields that are not in the schema at all (`"scope"`, which is CLI-only, and `"description"`). Replaced with a correct project-scoped `.mcp.json` at the repo root using `Bearer ${GITHUB_TOKEN}` env-var expansion so no secret is committed; verified loading via `claude mcp list`. The README now documents `claude mcp add --scope user` for consumers' own projects and warns that a server absent from `claude mcp list` is not loaded regardless of how correct its JSON looks.
- **`stop-quality-check.sh` silent exit 141**: the `find | while | head -1` pipeline raced with SIGPIPE under `set -euo pipefail` whenever a match was found. Replaced with process substitution plus `break`.
- **Spurious permission prompts**: normalized every speckit preflight path from `$HOME/.claude/hooks/...` to `~/.claude/hooks/...` to match the Bash allowlist entry.
- **Documentation drift**: `repo-scout` shipped in `c0f873b` but was never documented in the README, which still advertised five agents. The CHANGELOG had recorded nothing since 4.3.0 despite nine intervening commits.

### Removed
- **Four skills that duplicated — and would have shadowed — stronger bundled built-ins.** A project skill overrides a bundled one of the same name, so repairing these would have *replaced* Claude Code's own with weaker versions.
  - `verification-before-completion` → the bundled `/verify` builds and drives the real app instead of settling for a green typecheck. The **Iron Law survives as a rule** in `code-quality.md` (now with a rationalization table): a rule is always in context, whereas a skill loads only when invoked, so the law must bind even when the skill never fires.
  - `security-review` → would have shadowed the bundled `/security-review`. `/security-scan` remains as the fast, diff-only pass.
  - `context-analysis` → the `/context` command already carries the methodology and injects live git data via `` !`command` ``.
  - `spec-template` → unreachable by construction (`user-invocable: false` **and** `disable-model-invocation: true` closes both invocation paths) while `/speckit.specify` instructed the agent to use it. Its Given/When/Then patterns now live in that command.
  Surviving skills are the three with no built-in equivalent: `systematic-debugging`, `task-effort-estimation`, `performance-audit`.
- **`reports/sources/` — the five original research documents.** They were kept through the corpus restructure as a citation trail, but the eleven topic files supersede them and they were the largest thing in the tree (a 340 KB PDF among them). Deleting them costs nothing permanent: they remain in git history at `git show b515e2f:reports/sources/`, which is the same guarantee the directory was providing.
- **`reports/sources/harness-inovation.txt`.** Despite the filename, it is Harness.io (the commercial CI/CD platform) product documentation in Portuguese — Rego policies for Harness pipelines, the Harness MCP server, Harness STO, Backstage annotations. Its transferable ideas are already owned by corpus files 06 (Policy-as-Code/OPA, MCP controls) and 07 (CI shape). The one genuinely novel idea — **contract testing as a spec-drift gate** — was extracted into `07-quality-gates.md` before deletion.
- **voicemode MCP server** and its `mcp__voicemode__converse` permission entry. Removed from user scope via `claude mcp remove voicemode -s user`; `mcpServers` in `~/.claude.json` is now empty. The README no longer lists it as an active integration.

### Notes
- Files under `.claude/` are ignored by a common global gitignore rule (`.claude/`). Existing tracked files are unaffected, but **any new file added under `.claude/` needs `git add -f`** or it is silently dropped.

## [4.3.0] - 2026-03-31

### Added
- **`verification-before-completion` skill**: Evidence-first completion gate with Iron Law ("NO COMPLETION CLAIMS WITHOUT FRESH VERIFICATION EVIDENCE"), rationalization prevention table, and fresh-evidence requirements. Auto-invoked before task completion.
- **`systematic-debugging` skill**: 4-phase root cause investigation (read errors → reproduce → gather evidence → fix) with Iron Law ("NO FIXES WITHOUT ROOT CAUSE INVESTIGATION FIRST"), defense-in-depth pattern, and anti-pattern guidance.
- **`code-reviewer` agent**: Two-stage pre-PR review specialist. Stage 1 validates spec compliance against plan/spec artifacts. Stage 2 checks SOLID principles, architecture, error handling, security, and naming. Produces structured review report with verdict.
- **`/speckit.brainstorm` command**: Socratic design exploration before specification. Uses a hard gate (no code until design is approved), structured clarifying questions (one per message, multiple-choice preferred), proposes 2-3 approaches with trade-offs, writes a design document, and includes inline self-review. Inspired by obra/superpowers brainstorming skill.
- **`/speckit.fix` command**: Quick-fix bypass for trivial changes (typos, config, style) that skip the full SDD pipeline. Includes triviality gate with explicit criteria to prevent misuse.
- **`/speckit.review` command**: Read-only plan review gate that challenges scope, architecture, design, tests, performance, and constitution compliance before task generation. Slots between `/speckit.plan` and `/speckit.tasks`.
- **`/speckit.baseline` command**: Reverse-engineer specs from existing code for brownfield projects. Analyzes source files, extracts behaviors, generates spec.md with coverage gap analysis and source file references.
- **Development Lifecycle section** in README with three workflow paths: Quick Fix, Standard SDD, and Brownfield
- **The Four Balances** philosophy: security + performance + maintainability + efficacy as framework design principles
- **Iron Law enforcement pattern**: Non-negotiable rules in skills with rationalization prevention tables (inspired by obra/superpowers)

### Enhanced
- **`code-quality.md`**: Added verification-before-completion requirement, security-specific test files recommendation (`*_security_test.*` convention), Iron Law enforcement pattern
- **`quality-tooling.md`**: Added lefthook recommendation as structured hook alternative (YAML, parallel execution, staged-files-only), pre-commit vs pre-push separation strategy, CI/CD best practices (cancel-in-progress, fail-fast:false, screenshot artifacts, Dependabot for github-actions, smart cache keys)
- **`agent-workflow.md`**: Added CLAUDE.md template guidance for cross-cutting change maps, "What NOT to change" guardrails, trust boundary documentation, and security posture statements (patterns from production repos)
- **`speckit-helper.sh`**: Added helper functions for new commands: `check-plan-review`, `detect-existing-code`, `trivial-change-check`
- **`CLAUDE.md`**: Updated agent table to include code-reviewer (5 agents), added speckit.fix/review/baseline to SDD workflow, version bump to v4.3
- **`README.md`**: Major restructure with Development Lifecycle (3 paths), Four Balances table, updated component counts (5 agents, 6 skills, 17 commands), Iron Laws integration

---

## [4.1.0] - 2026-03-30

### Added
- **Pipeline Security Rules** (`pipeline-security.md`): New rules file with managed ASPM service catalog (Snyk, Aikido, Checkmarx, Veracode, Corgea, Cycode), open-source tool reference (Semgrep, OWASP ZAP, Gitleaks, TruffleHog, Knip, deadcode), and strategic selection guide by team size/budget and pipeline tier
- **Java Ecosystem Support**: Full tooling across all quality files — Checkstyle, PMD, SpotBugs, Spotless (pre-commit), Error Prone (compile-time), FindSecBugs, SonarQube
- **Universal Security Tools**: Gitleaks secrets detection, Semgrep cross-language SAST, Syft/Grype SBOM generation, Trivy all-in-one scanning
- **Tiered Validation Strategy**: 3-tier approach in quality-tooling.md — Tier 1 pre-commit (<5s), Tier 2 PR/CI (deep semantic), Tier 3 release (compliance/SBOM)
- **Mandatory Secrets Detection**: quality-guardian now requires gitleaks scan as first step before all other checks
- **Supply Chain Checks**: Language-specific SCA in quality-guardian and security-review — govulncheck (Go reachability), npm audit, pip-audit, cargo audit, OWASP Dependency-Check (Java)

### Enhanced
- **quality-guardian agent**: Added secrets detection mandatory first step, Semgrep SAST, supply chain SCA per language, Java quality standards, Biome option for JS/TS, govulncheck reachability analysis, SBOM generation for releases
- **quality-tooling.md**: Added Universal section, Biome as JS/TS alternative (~35x faster), pyright as mypy alternative, ruff as unified Python toolchain, golangci-lint (50+ linters), govulncheck, deadcode, Java ecosystem, tiered strategy
- **security-review skill**: Added Semgrep SAST step, secrets tool recommendations (gitleaks/trufflehog), supply chain & dependency section with reachability analysis, refined severity definitions with examples
- **security-scan command**: Added automated tool checks section (gitleaks, Semgrep, govulncheck, npm audit, pip-audit, cargo audit), enhanced severity descriptions
- **quality command**: Added secrets detection step, security & supply chain step, Java support, Biome/pyright alternatives, updated report format with Secrets and Security rows
- **quality-before-commit.sh**: Added gitleaks secrets detection (mandatory, runs first), Java project support via Spotless (Maven/Gradle)

---

## [4.0.2] - 2026-03-10

### Added
- **Compact Instructions in CLAUDE.md**: Built-in keep/drop rules for context compaction — preserves architectural decisions, key paths, debugging insights, error patterns; drops raw output, code blocks, intermediate steps

---

## [4.0.0] - 2026-02-23

### Added
- **Spec-Kit SDD Pipeline**: 9 new `/speckit.*` slash commands for full spec-driven development
  - `/speckit.init`: Bootstrap `.specify/` directory with templates
  - `/speckit.constitution`: Define project governance principles
  - `/speckit.specify`: Generate specs with scenarios, requirements, success criteria
  - `/speckit.plan`: Generate implementation plans with constitution compliance
  - `/speckit.tasks`: Generate phased task lists with Claude Code tracker integration
  - `/speckit.implement`: TDD execution with quality gates (red-green cycle)
  - `/speckit.analyze`: Read-only cross-artifact consistency analysis
  - `/speckit.clarify`: Targeted clarification questions for ambiguous specs
  - `/speckit.checklist`: Requirement quality checklists
- **`spec-template` skill**: Internal skill for Given/When/Then pattern generation
- **`.specify/` directory structure**: Per-project spec artifacts committed to version control

### Changed
- **Agent count reduced from 9 to 4**: Removed framework-orchestrator, context-analyst, plan-architect, implementation-engineer, metrics-collector. These roles are now handled by Claude Code's built-in agents (Explore, Plan, general-purpose)
- **Task management**: Replaced TodoWrite with TaskCreate/TaskUpdate/TaskGet/TaskList API
- **Hooks**: Now implemented as shell scripts (`*.sh`) instead of JSON config files, configured via `settings.json`
- **MCP servers**: Simplified to GitHub only (removed filesystem and memory servers)
- **Rules system**: 4 modular policy files in `rules/` directory (code-quality, git-workflow, agent-workflow, quality-tooling)

### Removed
- **5 agents**: framework-orchestrator, context-analyst, plan-architect, implementation-engineer, metrics-collector
- **`/spec-driven` skill**: Replaced by `/speckit.implement` command
- **JSON hook files**: Replaced by shell script hooks
- **Filesystem MCP server**: Not needed with Claude Code's built-in file tools
- **Memory MCP server**: Replaced by Claude Code's auto-memory feature

### Enhanced
- **Agent workflow**: Updated to reference spec-kit pipeline for SDD
- **CLAUDE.md**: Simplified to focus on 4 custom agents + TaskCreate API + SDD reference
- **Quality tooling**: Comprehensive per-language tool detection (JS/TS, Python, Rust, Go)

## [3.1.0] - 2025-11-26

### Added
- **Hooks System**: Automated quality enforcement without manual intervention
  - `pre-edit.json`: Blocks edits to sensitive files (.env, *.key, credentials, .git/*)
  - `pre-commit.json`: Auto-runs format, lint, typecheck, and tests before commits
- **Skills System**: Specialized, tool-restricted analysis modes
  - `security-review.md`: Read-only security audits (secrets, SQL injection, XSS, auth)
  - `context-analysis.md`: Project structure and tech stack analysis
  - `performance-audit.md`: Performance bottleneck detection
- **Expanded Slash Commands**: Quick access to common workflows
  - `/security-scan`: Security audit of staged changes
  - `/pr-summary`: Generate PR summary from current branch
  - `/context`: Refresh project context analysis
  - `/quality`: Run comprehensive quality checks
- **MCP Integration**: Model Context Protocol server configuration
  - GitHub MCP for PR/Issue automation
  - Filesystem MCP for enhanced file operations
  - Memory MCP for cross-session context persistence
- **Proactive Agent Triggers**: Agents auto-delegate based on task patterns
  - `MUST BE USED` triggers for mandatory agent involvement
  - `Use PROACTIVELY` triggers for context-based auto-delegation
- **Inter-Agent Communication Protocol**: Standardized agent coordination
  - JSON handoff format (task_id, status, findings, next_steps)
  - Quality gate signals (PASS/FAIL/WARN)
  - Escalation path definition
- **9th Agent**: Added `forensic-specialist` for security forensics and threat analysis

### Changed
- **Model Assignments**: Hybrid approach for cost/performance optimization
  - Opus (claude-opus-4-5) for orchestrator and plan-architect
  - Sonnet (claude-sonnet-4-5) for all specialist agents
- **Settings Configuration**: Permissive permissions with hook-based protection
  - Removed restrictive sandbox in favor of pre-edit hooks
  - Added explicit allow rules for common dev tools
- **README.md**: Complete rewrite with comprehensive usage manual
  - Added hooks documentation with examples
  - Added skills usage guide
  - Added slash commands reference
  - Added 10 quick tips section
  - Updated directory structure diagram

### Enhanced
- **Agent Descriptions**: Added proactive trigger phrases to all agents
- **Quality Gates**: Now automated through pre-commit hooks
- **File Protection**: Sensitive files blocked by hooks instead of global restrictions

### Improved
- **Developer Experience**: Less manual quality checking, more automation
- **Security**: Automatic protection of sensitive files
- **Workflow Speed**: Hooks eliminate manual lint/format/test runs

## [3.0.0] - 2025-09-04

### Released
- **Complete Agent-Enhanced Framework**: All 8 Claude Code sub-agents operational
- **Production Ready**: Comprehensive documentation and samples included
- **Performance Validated**: All targets met for automated workflow execution

## [2.0.0] - 2025-09-02

### Added
- **18-Step Enhanced Workflow**: Expanded from 11 to 18 steps across 4 phases
- **Phase 1: Planning & Context Setup** (Steps 1-4)
  - Context Preparation with PROJECT_CONTEXT.md management
  - Risk assessment and time estimation in planning
  - Architecture Decision Records (ADRs) integration
  - Plan refinement with validation steps
- **Phase 2: Implementation with Quality Gates** (Steps 5-10)
  - Pre-implementation setup with quality gates
  - Documentation during development
  - Comprehensive test creation and validation
  - Enhanced quality checks with security scanning
- **Phase 3: Review, Integration & Feedback** (Steps 11-16)
  - CI/CD pipeline integration
  - Multi-AI code review process
  - Structured feedback loop with iteration limits
  - Final validation before merge
- **Phase 4: Post-Merge Activities** (Steps 17-18)
  - Metrics collection and analysis
  - Retrospective and continuous improvement

### Enhanced
- **Core Principles**: Added Continuous Improvement as 5th principle
- **Performance Benchmarks**: 
  - API response < 200ms (95th percentile)
  - Page load < 3 seconds
  - Build time < 5 minutes
  - Test suite < 10 minutes
- **Security Standards**: OWASP Top 10 compliance requirements
- **Quality Metrics**: Enhanced with specific targets and measurement criteria
- **Tool Integration**: Added pre-commit hooks, diagnostics, and git integration
- **Context Management**: Systematic approach to maintaining AI model context

### Updated
- **CLAUDE_CONFIGURATION_SAMPLE.md**: Complete rewrite to match 18-step workflow
- **QUICK_REFERENCE.md**: Visual workflow diagram and enhanced checklists
- **AI_DEVELOPMENT_FRAMEWORK.md**: Merged all improvements into workflow steps
- **File Structure**: Added ADRs directory, CHANGELOG.md, PROJECT_CONTEXT.md

### Fixed
- Inconsistencies between framework documentation and configuration
- Missing performance targets and success metrics
- Lack of systematic approach to context management
- Incomplete quality gate definitions

## [1.0.0] - 2025-09-02

### Added
- Initial AI Development Framework documentation
- Basic 11-step workflow (Planning → Implementation → Review)
- Core principles: Plan-First, Isolated Development, Test-Driven, Multi-AI Review
- Claude configuration sample
- Quick reference guide
- Git integration and tool recommendations
- Basic success metrics and benchmarks

### Created
- `AI_DEVELOPMENT_FRAMEWORK.md` - Core framework documentation
- `CLAUDE_CONFIGURATION_SAMPLE.md` - AI configuration template
- `QUICK_REFERENCE.md` - Daily use cheat sheet
- `PLAN_FRAMEWORK_DOCUMENTATION.md` - Planning document example
- `.gitignore` - Git ignore patterns for plan files

---

## Template for Future Releases

## [3.0.0] - 2025-09-04

### Added
- **Claude Code Sub-Agent Orchestration**: Complete automation of 18-step workflow through 8 specialized agents
- **Agent Hierarchy**: 
  - framework-orchestrator (master coordinator)
  - context-analyst (project analysis and tech stack detection)
  - plan-architect (comprehensive planning and architecture)
  - implementation-engineer (code implementation with quality standards)
  - test-specialist (testing and validation with 80% coverage)
  - quality-guardian (quality assurance and performance monitoring)
  - review-coordinator (PR management and review coordination)
  - metrics-collector (data collection and retrospective insights)
- **Go Language Support**: Added alongside JavaScript/TypeScript, Python, and Rust
- **Agent Samples**: Complete agent configurations in `/agents` folder
- **Enhanced GitIgnore**: Comprehensive *PLAN* file exclusion patterns

### Changed
- **Workflow Automation**: From manual TodoWrite to fully automated agent coordination
- **Performance Targets**: 
  - Planning time: 15-30min → 5-15min (automated analysis)
  - Implementation time: 2 hours → 1-1.5 hours (focused specialist work)  
  - Review cycles: 3 iterations → 1-2 iterations (higher initial quality)
  - Quality checks: 15-20min → 5min (automated execution)
- **User Interaction**: Simple task description triggers complete automated workflow
- **Framework Coordination**: Agent-to-agent communication replaces human coordination

### Enhanced
- **CLAUDE_CONFIGURATION_SAMPLE.md**: Added agent usage instructions and coordination workflows
- **README.md**: Updated for agent-enhanced approach with practical usage examples
- **AI_DEVELOPMENT_FRAMEWORK.md**: Integrated agent-specific workflow automation
- **QUICK_REFERENCE.md**: Added agent automation timing and coordination details

### Improved
- **Agent Specialization**: Each phase handled by dedicated expert agents
- **Quality Enforcement**: Continuous monitoring through quality-guardian agent
- **Context Analysis**: Automated project structure and tech stack detection
- **Documentation Generation**: Automated by implementation-engineer during development
- **Metrics Collection**: Comprehensive data gathering for continuous improvement

### Fixed
- **Workflow Bottlenecks**: Eliminated manual coordination delays through agent orchestration
- **Quality Consistency**: Standardized quality enforcement across all projects
- **Context Switching**: Reduced cognitive load through specialized agent delegation
- **Planning Overhead**: Automated comprehensive planning reduces setup time

## [2.1.0] - 2025-01-09

### Added
- **Claude Code CLI Optimization**: Streamlined 18-step workflow specifically for Claude Code
- **TodoWrite Integration**: Mandatory task tracking with specific enforcement triggers
- **Project Detection**: Automatic tooling discovery for JavaScript/TypeScript, Python, Rust
- **Quality Command Discovery**: Dynamic detection of lint/test/typecheck commands via project files
- **Enforcement Triggers**: Clear integration points with Claude Code workflow

### Changed
- **Simplified Framework**: Removed team-specific requirements (PR templates, CI/CD pipelines)
- **Individual Development Focus**: Adapted workflow for solo development scenarios
- **Practical Implementation**: Emphasis on actionable steps over theoretical frameworks
- **Response Guidelines**: Added conciseness requirements for CLI usage
- **Git Integration**: Simplified commit process with co-authoring options

### Enhanced
- **CLAUDE_CONFIGURATION_SAMPLE.md**: Complete rewrite for Claude Code CLI
  - Focused on practical Claude Code tool integration
  - Streamlined 18 steps for individual development
  - Added project-specific tooling detection
  - Included enforcement triggers and forbidden actions
- **Quality Standards**: Simplified metrics focusing on tool availability rather than fixed targets
- **Documentation Guidelines**: Reduced emphasis on extensive documentation, focused on code clarity

### Improved
- **Task Granularity**: Better guidance on when to use TodoWrite vs direct implementation
- **Tool Discovery**: Specific patterns for finding configuration files and available commands
- **Branch Strategy**: Simplified for individual development workflows
- **Performance Expectations**: Realistic targets based on project tooling availability

### Fixed
- **Configuration Complexity**: Removed enterprise/team features not relevant to individual use
- **Tool Integration**: Better alignment with Claude Code's actual capabilities
- **Workflow Enforcement**: Clear triggers for when to use specific tools and practices

---

**Notes:**
- This changelog follows semantic versioning
- Breaking changes are clearly marked
- Each version includes migration guidance when needed
- Framework improvements are continuously integrated
