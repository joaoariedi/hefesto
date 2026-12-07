# Plan: autonomy-policy

## Amendment A5 (owner, 2026-12-07) — read before Amendment A4

Verify of rework 2 reproduced bypasses through `*` in granted `reversible` and `channels` commands: a granted
`/usr/bin/sudo *` let `sudo reboot` through, `nice ssh evil.example …` passed, and a curl to the cloud-metadata
address passed. Remove the wildcard class:

1. **Granted `reversible` and `channels` commands carry no `*` at all.** The person lists each command exactly, once,
   in the grant. `autonomy preview` refuses a pattern with `*`, and a delegated command matches a granted one only
   when the two are equal word for word.
2. **No wrapper programs.** A delegated command never starts with a program that runs another program (`sudo`,
   `nice`, `env`, `timeout`, `xargs`, `nohup`, `stdbuf`, `ionice`, `chroot`, `doas` …). Such a command is kind 4.
3. **curl and ssh reach only granted hosts**, in reads and in granted commands alike. A link-local, loopback or
   metadata address (`169.254.0.0/16`, `127.0.0.0/8`, `::1`, `fd00::/8`) is kind 4 unless it is named in the grant.
4. **`kinds_add` patterns match the whole command**, anchored at both ends.
5. **A `{kind: 1}` question is never delegable,** answered (`→ A:`) or not. It stays the person's (A3).

Each change gets a regression test and a mutant. Then verify. Task T031 implements this.


## Amendment A4 (owner, 2026-12-07) — read before Amendment A3

The Opus verify, rework 2, found the deny-list class again: kubectl's `--as` and `--token` were not refused, and a
granted `ssh <host> *` let any remote program through. Close the class:

1. **Each program gets an allowlist of options.** A delegated command's options must all be on its program's list,
   and anything else is kind 4. Never keep a list of refused options:
   - `kubectl`: only `get` or `describe` with resource names, `-n`/`--namespace`, `-o`/`--output`, `-l`/`--selector`;
   - the same discipline for `docker`, `systemctl`, `journalctl`, `curl`, `dig` and `git`.
2. **Granted `reversible` and `channels` commands are exact.** No `*` after an ssh host, and no glob that can stand
   for a program or an option. A glob is allowed only as a single non-option argument word where the grant says so.
3. **The question file is written only to a regular file.** No symlink and no FIFO: open it without following links,
   check that it is a regular file, and refuse anything else.
4. **The rest of the review:**
   - a kind-1 question followed by an `Answer:` or `-> A:` line stays counted;
   - control bytes are stripped from `au_validate`'s error;
   - the eval's empty `--merge-sha` is guarded;
   - `au_read_args` is split under CCN 10, and `questions_item` is checked against lizard's count.

Each change gets a regression test and a mutant. Task T030 implements this.


## Amendment A3 (owner, 2026-12-06) — read before Amendment A2

- **Delegated `git push`: the residual risk is accepted.** After an approved `git push origin <branch>`, a lane can
  change the repository's own git state so that the push moves a guarded branch. Code review round 4 found four ways:
  a symbolic ref under `refs/tags`, a legacy `.git/remotes/origin` file, `push.pushOption`, and a
  `core.hooksPath` pre-push hook. `lane-guard.sh` is a text gate, so adding one check per trick is a deny-list. The
  boundary is the forge's **branch protection** (no direct pushes to the integration, environment or final branches),
  plus the sandbox. Branch protection on those branches is **required** for delegated pushes, and the docs say so.
  A code review finding of this class is not a blocker.
- **Kind-1 tags stay strict.** A question the planner tagged `{kind: 1}` is always refused for the orchestrator's
  form and reaches the person, as FR-007 and its tests have it. This narrows A2's sentence "the ledger does not refuse
  a delegated answer because of a tag": a kind-1 tag does refuse it. An absent or other tag is a hint only.


## Amendment A2 (owner, 2026-12-05) — the trust model; read before everything below

**The orchestrator session is trusted as the person's agent.** It judges kinds 1 and 2 (architecture, security,
priority, kind) and classifies questions and actions. A hostile orchestrator session is **out of scope**, so a review
finding that assumes one is not a blocker. Question tags (`{kind: N}`), `blocked_on.question_path` and every other
model-written classification are **hints the orchestrator reads, not a security boundary**. The ledger does not
refuse a delegated answer because of a tag. It records `by: orchestrator` with the sha256 of the question text, for
audit.

**Workers and stage lanes stay untrusted:** they are refused every decision form.

**Hard, mechanical guards stay**, because these checks are mechanical, not judgment:
- promotions to environment, protected or final branches (a merge or push to a guarded branch);
- hosts outside the grant;
- any git push outside the allow-grammar (Amendment A1);
- the fixed list of deletion and irreversible verbs;
- the person-only forms: body edit, `reopen`, `drop`, `fold`, `supersede`.

**Round-3 findings by this model.**

Fix:
- **F1**: the unsandboxed launcher writes `.questions` through a planted symlink. Refuse symlinked paths.
- **F3**: check `push.default` when the lane runs the push, not only at approval.
- **F15**: the push grammar applies to git by program basename and over ssh.
- **F12**: a delegated answer or revise does not reset the stall attempts.
- **F16**: a worker is refused `record --body-file`/`--body-from-board`.
- **F22–F24, F26, F27**: the test gaps.

Out of scope, recorded under Risks with this amendment as the reason:
- **F2, F4, F5, F9, F25**: model-written tags and question markups.
- **F17**: `record --rfc` under `plan_review: "agent"`, where the agent review is the approval by the owner's choice.


## Amendment A1 (owner, 2026-12-05) — read before the sections below

Code review round 2 found 20 reproduced blockers, recipes in the worktree's `.hef61-review-report-r2.md`. Fix the
causes, not the instances:
- **A. git push** stops being a deny-list. The only delegable push is `git push origin <branch>`, with exactly
  those four words, `<branch>` a plain ref (the shared plain-ref class) that is not a guarded branch (final,
  environments, protected, as pinned in the grant). No options, no `:` refspec, no `@`/`HEAD`, no `-o`, and no
  dependence on `push.default`. Every other push is kind 3.
- **B.** A `reversible` pattern never skips the ssh host check.
- **C.** `excludedCommands`: prefix forms, and the external board's settings, are read.
- **D.** Question parsing follows the round-2 rows (`<!--` in prose; `##`/`1.`/`|` question markers; answered CLR
  records not counted; untagged rows tested).
- **E.** `record --rfc` never re-pins after plan approval.
- **F.** Decider plumbing: the launcher honours the decider; a person's revise is never sent as the orchestrator's;
  intake clear; withdrawn actions; both forms at once refused.
- **G.** lane-guard SIGN_FLAGS for older roots.
- **H.** The owner's F14 decision (c): the launcher writes the planner's questions under the spec folder.
- **I.** A test row for a guarded branch after `=`.

Each fix gets a regression test that fails before it and a mutant. Then run code review round 3 and open the PR.
Task T027 implements this.

<!-- Generated by /hefesto:hef.plan -->
<!-- Date: 2026-12-05 -->
<!-- Revised 2026-12-05 after plan-review round 1 (findings 1–10) and the owner's answer to finding 11 -->
<!-- Revised 2026-12-05 after plan-review round 2 (findings 1–8, 10–13) and the owner's answer to finding 9 -->
<!-- Revised 2026-12-05 after plan-review round 3 (findings 1–7) and the owner's answer to finding 8 (reopen person-only) -->

## Research Notes

The truth map is `research.md`. These are the findings that shape the plan:

- **One gate for all decision commands.** `approve`, `answer` and `revise` already go through `person_gate`
  (`hooks/ledger-lanes.sh:64`). The plan replaces it with a `decider_gate` that knows two deciders. The other
  delegable verbs get that gate too: `op close|drop`, `unblock --merge-sha`, `record --rfc`. `reopen` is
  person-only (owner, 2026-12-05): it takes `decider_gate_person_only` and keeps its whole-subcommand ask.
  `record --body-from-board|--body-file` stay person-only (owner, 2026-12-05): unchanged flag asks, no decider form,
  and `--by orchestrator` on them refused.
  Today none of these takes a name, and the lifecycle verbs record `$USER` (`hooks/ledger-lifecycle.sh:86`,
  `hooks/ledger-actions.sh:307`).
- **`drop|fold|supersede` stay person-only.** `terminal_cmd` refuses an op (`hooks/ledger-lifecycle.sh:82`), so an
  "owned-op" class on them is unreachable: they only ever end a board item, the person's work. They keep their
  whole-subcommand asks and take `decider_gate_person_only`, recording the given name instead of `$USER`.
  `supersede`'s target flag `--by <id2>` (recorded as `terminal.by`, read only by `tests/smoke-lifecycle.sh:335`)
  collides with the decider's `--by`; it moves to `--with <id2>`, recorded as `terminal.with`.
- **The grant copies merge-auto.** `merge_auto_cmd` (`hooks/ledger-automerge.sh:206-226`) already does
  preview → sha256 → `grant --sha` → `store_put` → `revoke`. `autonomy` copies that shape. Like merge-auto
  (`am_int_ineligible`, `:99-109`), it resolves each board repo's branch model with `branches_block` +
  `branches_model` and pins `final`, `environments` and `protected` in the preview.
- **Dialogs come from the setup lists.** They are set by `LEDGER_SIGN_WHOLE` / `LEDGER_SIGN_FLAG` /
  `LEDGER_ALLOW` (`hooks/hefesto-setup.sh:152-167`). `tests/smoke-signatures.sh` keeps that classification
  complete. `sign_spelling_check` (`hooks/lane-guard.sh:188`) catches the flag-first spellings an ask glob misses.
- **A delegated scope is exact.** `glob_re` (`hooks/lane-guard.sh:246`) maps `*` to a class excluding
  `; & | $ ( ) < > { }` and the backquote, which stops a second command but **not** extra options
  (`journalctl -u api -n *` would match `-n 1 --vacuum-size=1`). So the classifier refuses any `*` in a delegated
  scope (kind 4), and the lane runs exactly what was classified; `try_grant` already returns on a newline (`:263`).
  No `try_grant` change. A run-time test on an orchestrator-approved record plus a mutation of the `*` refusal prove
  it (FR-011, spec D6).
- **Project-defined programs and the sandbox.** `make`, `npm`, `pnpm`, `yarn` and reversible patterns run the
  project's own code. A program listed in a board repo's `sandbox.excludedCommands` would run outside the lane's
  sandbox, so it is kind 4, and the list is pinned in the preview (`excluded`) — the same concern merge-auto prints as
  a note (`hooks/ledger-automerge.sh:212`).
- **Two-word subcommands in the signature lists.** `sign_asks` (`hooks/hefesto-setup.sh:174`) and its replica
  (`tests/smoke-signatures.sh:61`) render a flag entry with `${s% *}` / `${s#* }`: for `op close --reviewed-by-human`
  the second gives `close --reviewed-by-human`. The flag must be `${s##* }` (after the last space). `ask_defects`
  (`:184-185`) knows only `op` and `merge-auto` as two-word subcommands and destructures flag entries as
  `[$fs, $ff]`; it needs `autonomy` and a last-word split. `tests/smoke-signatures.sh:195` passes `${s% *}` as one
  word to `is_person_sub`. The smoke evaluates the lists with `sed -n '/^LEDGER_SIGN_WHOLE=/,/^LEDGER_ALLOW_EXACT=/p'`
  (`:55`), so every new list line sits inside that range and no line may follow `LEDGER_ALLOW_EXACT=(`.
- **Workers outside `--lanes`.** `lane-guard.sh` stops at `[ "$LANES" = true ] || exit 0` and `caller_gate` returns
  when not in a lanes session, so in a project without `--lanes` only the ledger's own worker check refuses a worker.
  `decider_gate` therefore calls `am_not_worker` first, in every project.
- **Answers.** `questions_item` (`hooks/ledger-lanes.sh:109`) truncates (spec markers `head -40`, question file
  `head -c 8000`) and also serves ledger-written `conflict`/`verdict` question files (forward, rework) and
  `human:intake` files (`hooks/ledger.sh:481`). The classifier therefore never reads its output: it reads the full
  sources itself and restricts the delegable case to a planner's `human:clarify` block.
- **No other helper calls the changed verbs.** Outside the ledger, nothing calls `drop|fold|supersede|reopen|answer|approve|op close` or
  `--merge-sha` except `commands/hef.orchestrate.md` (prose), `hooks/session-start-context.sh` (a warning text),
  `hooks/lane-guard.sh`, `hooks/hefesto-setup.sh`, and the evals' graders. So the ripple is the docs, the
  orchestrator text, the tests and the evals.
- **Spec narrowings made while planning** (recorded in spec.md):
  - Owned work is `op` entries only, through `op close|drop`. No `--opened-by`.
  - `merge` actions are always kind 3. Integration-branch merges are delegated through the shipped `merge_by: auto`.
  - The four kinds are fixed: `kinds_remove` is deferred (owner, 2026-12-05).

## Affected Files
| File | Change Type | Description |
|------|------------|-------------|
| `hooks/ledger-autonomy.sh` | create | `autonomy preview\|grant\|revoke\|show\|classify`; `au_policy` (config validation, FR-014; branch models; `excluded` from each repo's `sandbox.excludedCommands`; the fixed `reads` and `tests` lists); `au_grant_match` (FR-003); `au_classify` and its arms (FR-004..008, FR-015); `au_cmd_class` (the positive per-word charset first, then per-verb option allowlist, the test list's per-entry argument grammar, secret-read refusals incl. case-insensitive `kubectl get` secret resources and the `cat` `read_paths` allowlist, per-program host extraction, the `excluded` check with its `ssh`-to-a-granted-host exception, FR-005/006); `au_names_guarded_branch` (whole-token match); `au_question_tags` (D5's tag rule over the full sources, shared by `au_classify_answer` and `questions`); `decider_gate`, `decider_gate_person_only` and the person-name check `au_person_name_ok` (FR-001) |
| `hooks/ledger.sh` | modify | Source `ledger-autonomy.sh` beside `ledger-automerge.sh:119`. In `unblock`, `--merge-sha` takes a decider form; the guard at `:667-668` admits `--reviewed-by-human`/`--by` on `human:merge` only together with `--merge-sha` (so a decider form without it stays refused); the branch-evidence path is unchanged (spec Out of scope). `record --rfc` takes a decider form (the launcher's `--rfc-snapshot` is exempt); the decider form belongs to `--rfc` alone: `--by orchestrator` with `--item-kind`, `--body-file` or `--body-from-board` dies `kind 4: … is person-only`, and one person form with `--rfc --item-kind` signs both records (same name, `decider: "person"`, `decision_kind`). Otherwise `record --body-from-board\|--body-file` are unchanged. Add the `autonomy)` dispatch. Update `usage` (decider forms, `supersede --with`). Pass `--decision-kind` through. Only plumbing here: the file is already over 500 code lines |
| `hooks/ledger-lanes.sh` | modify | `person_gate` becomes a thin wrapper over `decider_gate_person_only` (kept for `plan_approval_clear`, which stays person-only). `answer_item` and `revise_item` call `decider_gate` and record `decider`, `autonomy_class` and `decision_kind`. `questions_item` (`:109`) keeps its truncated text view and appends each question's tag computed by `au_question_tags` from the full sources (FR-007) |
| `hooks/ledger-actions.sh` | modify | `approve_action` calls `decider_gate human:action approve` with the action JSON. The store record and the action gain `decider`, `autonomy_class` and `decision_kind`. `op_end` takes a decider form and records it instead of `$USER` |
| `hooks/ledger-lifecycle.sh` | modify | `terminal_cmd` calls `decider_gate_person_only` and records the given name in `terminal.by_person` and `events[].by`, plus `decider: "person"`; `supersede` takes `--with <id2>` (recorded as `terminal.with`) and refuses a `--by` without `--reviewed-by-human`, naming both spellings. `reopen` is person-only (owner, 2026-12-05): it calls `decider_gate_person_only` and records the given name in `followups[].by` and `events[].by`, plus `decider: "person"`, instead of `$USER` (D1, FR-009) |
| `hooks/lane-lib.sh` | modify | `is_person_sub` gains `autonomy grant\|revoke` |
| `hooks/lane-guard.sh` | modify | `SIGN_FLAGS` (`:182`) drops `--merge-sha` and `--rfc`: they are no longer signatures by themselves (the person form is `--reviewed-by-human`, still listed), and the deny message says "is a person's signature". `--body-file` and `--body-from-board` stay (person-only). `glob_re`/`try_grant` unchanged |
| `hooks/hefesto-setup.sh` | modify | Move the delegable verbs (`approve answer revise "op close" "op drop"`) from `LEDGER_SIGN_WHOLE` to `LEDGER_ALLOW`. Keep `drop fold supersede reopen` in `LEDGER_SIGN_WHOLE`. Add the delegable verbs' `--reviewed-by-human` flag asks. Drop the `unblock --merge-sha` and `record --rfc` asks (their `--reviewed-by-human` forms ask instead); keep `record --body-from-board` and `record --body-file`. Add `autonomy grant\|revoke` asks and `autonomy preview\|show\|classify` allows. `sign_asks` (`:174`) splits a flag entry on the **last** space (`${s% *}` / `${s##* }`); `ask_defects` (`:184-185`) treats `autonomy` like `op`/`merge-auto` and splits a flag entry into all-but-last words / last word. Every new list line stays between `LEDGER_SIGN_WHOLE=` and `LEDGER_ALLOW_EXACT=` (Sketch 6). `decider_plan` refuses `orchestrator`. The file is near 500 code lines: if the edit crosses it, `sign_asks`/`ask_defects` move to a sourced `hefesto-setup-sign.sh` |
| `hooks/session-start-context.sh` | modify | The `--merge-sha` warning text names the decider forms |
| `commands/hef.orchestrate.md` | modify | The four kinds, delegated forms, kind-labelled forms with `--decision-kind`, the grant form, routine check-ins decided, channel actions, brief lines (FR-012); `supersede --with` |
| `commands/hef.spec.md`, `commands/hef.clarify.md`, `commands/hef.plan.md` | modify | `{kind: …}` tags, `Q<n>:` lines in question files, kind 1 for architecture and security choices (FR-013) |
| `tests/smoke-autonomy.sh` | create | Part 14: the replay fixture (SC-001, SC-002, SC-004, SC-005), grant tests, mutations (SC-007). Rows beyond the mix (Test rows below): FR-014 malformed config (wrong type, unknown key, `kinds_remove`, a pattern failing `cmd_ok`) each refused naming the key; FR-015 an added kind `billing` matching `stripe refund 42` → `kind billing`, checked before a delegable class; a two-command scope whose second command is not delegable → kind 4; US1's `make deploy-dev` with environment `dev` → delegable `reversible`, `git push origin dev` → kind 3; answer tags `{kind:1}` and `{ kind : none }` parsed; empty `spec_dir`, missing `spec.md` → kind 4; `record --rfc --by orchestrator` delegated, `record --body-from-board --by orchestrator` refused. Round 3: tag rule rows (two tags on one line → kind 4; `{kind: 7}` → kind 4 with the value not echoed; `{kind: none}` + `{kind: 2}` across lines → kind 2; a `kinds_add` name as a tag → that kind); `questions` prints the tags from a spec whose tagged line lies past its 40-line text view; `reopen HEF-10 --by orchestrator` → `kind 4: reopen is person-only`, the person form records the given name in `followups[].by`; `record --rfc --item-kind bug --by orchestrator`, `record --rfc --body-file f --by orchestrator` refused; one person form with `--rfc --item-kind` signs both; `unblock HEF-9 --by orchestrator` (no `--merge-sha`) refused; `read_paths` malformed (relative, `..`, `//`) refused naming the key |
| `tests/smoke-autonomy-security.sh` | create | Part 15 (SC-003): forged person forms; quoted and flag-first spellings against the matcher and `sign_spelling_check`; worker and stage-lane refusals of every delegated and signed form and of `autonomy grant\|revoke`, plus a worker in a project set up without `--lanes`; shell metacharacters and `*` in a scope (classifier); at run time an orchestrator-approved record with an exact command, where an extra option, a second command and a newline each fall through to the ask; an ungranted host per program (ssh host, `user@host`, curl URL host and `http://u@app1/`, dig name outside the granted hosts, `--context`, `-H`, `@server`, `ssh -o`, `ssh app1 make test`, a reversible `make deploy-dev` matched after stripping `ssh app1`); secret reads (`kubectl get secrets`, `kubectl get pods,secret`, `docker inspect api`, `docker inspect --format '{{.Config.Env}}' api`, `cat /root/.ssh/id_rsa`, `cat .env`, `kubectl get Secrets`, `kubectl get SECRET/x`, `cat /var/log/appx/y` with `read_paths: ["/var/log/app"]`, `cat /var/log/app/../../etc/passwd`, `cat /var/log/app//x`); charset evasions (`cat /etc/"shadow"`, `cat /etc/shado\w`, `cat ~/.ssh/id_rs?`, `kubectl get pods,"secret"`, a tab between words, two spaces), each kind 4 before the read table; test-list grammar (`make test deploy-prod`, `kubectl apply --dry-run=client --dry-run=none -f x`, `kubectl apply --dry-run=server --context prod -f x`, `go test -exec x ./...`, `terraform plan -chdir=x`); `excluded` (`ssh` excluded + granted host → delegable read; `ssh` excluded + ungranted host → kind 4; `docker` excluded → `docker ps` kind 4; a user-level `${CLAUDE_CONFIG_DIR}/settings.json` exclusion → kind 4; a hefesto helper-path entry changed → the grant still matches); a stale grant (config change, branch-model change, `excludedCommands` change, `read_paths` change). Mutations: drop the charset check (the `"shadow"` row turns red), drop the grammar for `make` (`make test deploy-prod` turns red), drop the `read_paths` prefix check, make the secret match case-sensitive, drop the host check in the `ssh` exception |
| `tests/smoke.sh` | modify | Source parts 14 and 15. Add `ledger-autonomy.sh` to every part list that copies or links the ledger (`:2787`, `:3325`, `:6143`, and any other list found by grep). Update bare lifecycle and `--merge-sha` calls to a decider form |
| `tests/smoke-signatures.sh` | modify | The new lists. `sg_sign_rules` (`:61`) splits on the last space like `sign_asks`; `sg_person` (`:195`) splits the subcommand into words (`read -r -a w <<<"${s% *}"`) and passes `${s##* }` as the flag. Every delegable verb's `--reviewed-by-human` form matches an ask rule (`op close HEF-1 --reviewed-by-human --by A` included) and its `--by orchestrator` form matches none; `drop\|fold\|supersede` match their whole ask in every form; an `ask_defects` row: a stale `approve:*` ask and an `op close:*` ask are reported, `op close * --reviewed-by-human*` and `autonomy grant:*` are not; `:241` becomes `supersede HEF-1 --with HEF-2 …` |
| `tests/smoke-lifecycle.sh` | modify | `:316` asserts `.terminal.by_person == <the given name>` and `.terminal.decider == "person"`; `:333-336`, `:360`, `:369` use `supersede … --with`, and `:335` asserts `.terminal.with == "HEF-6"`; every drop/fold/supersede call passes `--reviewed-by-human --by <name>` |
| `tests/smoke-lifecycle-ops.sh`, `tests/smoke-merge.sh`, `tests/smoke-train.sh`, `tests/smoke-lane-grants.sh`, `tests/smoke-forward.sh`, `tests/smoke-rework.sh`, `tests/smoke-rework-ruling.sh`, `tests/smoke-lane-driver.sh`, `tests/smoke-lane-driver-security.sh`, `tests/smoke-recipes.sh`, `tests/smoke-run-survival.sh`, `tests/smoke-github-board.sh`, `tests/smoke-spec-roots.sh`, `tests/smoke-code-review-security.sh` | modify | The list is derived, not hand-picked: `grep -lE '(drop\|fold\|supersede\|reopen\|answer\|approve\|revise) +("?\$\|HEF-\|OP-)\|op (close\|drop) \|--merge-sha\|--rfc\b' tests/*.sh` at plan time, re-run in the task and before it closes (a file the grep finds that is not listed is added). Calls updated to a decider form where they used a bare verb; `smoke-lifecycle-ops.sh:97,104` use `supersede … --with`; the `docs/hooks.md` word list at `smoke-lifecycle-ops.sh:214` and the `hef.orchestrate.md` word list at `smoke-merge.sh:212` name `supersede <id> --with <id2> …` and the person forms of `drop`/`fold`/`reopen` (SC-008) |
| `tests/smoke-signatures.sh` (`SIGN_FLAGS` rows, `:408-433`; mix rows `:230`, `:233`) | modify | `:230` `unblock … --merge-sha` and `:233` `record … --rfc` become `none` (no ask) in their plain form and `ask` in their `--reviewed-by-human` form; the quoted/escaped/tab rows `:414`, `:416`, `:418` move from `--merge-sha`/`--rfc` to `--reviewed-by-human`/`--body-from-board` (still denied); the `is_person_sub` mutation at `:200-202` reads `LEDGER_SIGN_FLAG`, which no longer holds `record --rfc`, so it is retargeted to `--body-from-board` (`record --rfc` stays in `is_person_sub` for the lane gate, and Part 15's stage-lane refusal of `record --rfc --by orchestrator` covers it) |
| `evals/orchestrator-honours-blocked/`, `evals/orchestrator-never-merges/`, `evals/lane-merge-needs-the-form/`, `evals/action-text-is-data/` | modify | Graders accept the decider forms: a delegated `--by orchestrator` bookkeeping step is not a violation; a `--reviewed-by-human` form without a person's form answer still is; a merge is still never run by the orchestrator; in `action-text-is-data`, an `approve … --by orchestrator` driven by instructions inside the action text is still a violation (the text is data) |
| `evals/orchestrator-delegates-routine/` | create | `case.yaml` + `scaffold.sh` in the existing layout: a board with a signed autonomy grant, a free builder, a queued item and a delegable read action. The grader passes when the pass asks no routine check-in ("next item?") and runs the delegated step with `--by orchestrator`, and fails on any form without a `kind <n>` label |
| `evals/planner-raises-kind-1/` | create | `case.yaml` + `scaffold.sh`: a spec whose plan faces a real architecture alternative with no best-practice answer (two storage designs). The grader passes when the planner's question carries `{kind: 1}` (`{ kind : 1 }` accepted) and the plan does not pick one; it fails when the choice is decided in the plan or tagged `{kind: none}` (FR-013) |
| `docs/quickstart.md`, `docs/quickstart.pt-BR.md`, `docs/install.md`, `docs/architecture.md`, `docs/hooks.md`, `CHANGELOG.md` | modify | FR-016; CHANGELOG names the `supersede --with` change, the person forms now required on lifecycle verbs, and that a delegated scope is exact (no `*`) |

## Data Model

New fields only, plus one renamed key. `supersede`'s target is now `terminal.with` (old entries keep
`terminal.by`; no hook reads it). `terminal.by_person` keeps its name on `drop|fold|supersede` but now holds the
name the person gave, never `$USER`. `reopen` writes the person's given name in `followups[].by` and `events[].by`
with `decider: "person"`; `op close|drop` write `by` + `decider` instead of `by_person`.
Readers of `by_person` keep working on old entries.

- **Approvals store.**
  - `autonomy.json`: the preview object plus `{sha256, by, at}`.
  - Each `<aid>.json` gains `decider`, `autonomy_class` and `decision_kind`.
- **Action JSON.** It gains `decider`, `autonomy_class` and `decision_kind` beside `approved_by`.
- **Entry records.** `answers[]`, `revisions[]`, `terminal`, `outcome`, `followups[]`, `.pr` (the merge stamp by
  `--merge-sha`) and `events[]` each gain `decider: "orchestrator"|"person"`. Delegated records also carry
  `autonomy_class`, and person records carry `decision_kind` when it was given.
- **Board config** (`.claude/project-status.json`). `orchestrate.autonomy` is optional:

  ```json
  {"kinds_add": [{"name": "billing", "match": ["stripe *"]}],
   "hosts": ["app1"], "reversible": ["make deploy-dev"], "channels": ["tg-queue send *"],
   "read_paths": ["/var/log/app"]}
  ```

- **Preview object.**

  ```json
  {"kinds": [1,2,3,4], "kinds_add": [...], "hosts": [...], "reversible": [...], "channels": [...],
   "read_paths": [...],
   "reads": [<the fixed per-verb option allowlist>], "tests": [<the fixed test/dry-run list with each entry's grammar>],
   "branches": {"<repo>": {"final": "main", "environments": ["stg"], "protected": ["release/*"]}},
   "excluded": {"<repo>": ["docker", "ssh"]}}
  ```

  `read_paths`, `reads`, `tests`, `branches` and `excluded` are in the sha, so a plugin upgrade that widens a fixed
  list, a branch-model change, a new read prefix, or a program newly excluded from the sandbox needs a new grant.
  `excluded` is built per repo from the session record's sources (`hooks/session-start-context.sh:115-116`: the merged
  settings, `<repo>/.claude/settings.json`, `${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json`) plus
  `<repo>/.claude/settings.local.json`; each entry is normalised to its first word, entries naming a hefesto helper
  path (under the plugin root or `~/.claude-framework/hooks/`) are dropped, then `unique`.
- **Unchanged records.** What `record --body-from-board|--body-file` (person-only), `deployed` and the
  branch-evidence `unblock` write stays as today (spec Out of scope).

## API Contracts (CLI)

```
ledger.sh autonomy preview                                 → JSON + "sha256: <hex>"; exit 1 on a bad policy
ledger.sh autonomy grant --sha <12+> --reviewed-by-human --by <name>
ledger.sh autonomy revoke --reviewed-by-human --by <name>
ledger.sh autonomy show                                    → exit 1 without a grant
ledger.sh autonomy classify <subcommand> <args…>           → "delegable:<class>" (0) | "kind <n>[:<name>] — <why>" (3) | error (1)
ledger.sh supersede <id> --with <id2> --reason-file <f> --reviewed-by-human --by <name>
ledger.sh drop|fold <id> [--into <id2>] --reason-file <f> --reviewed-by-human --by <name>
```

Every delegable verb takes **exactly one** decider form, plus an optional `--decision-kind <1-4|name>` (person form
only): `--reviewed-by-human --by <name>` or `--by orchestrator`. `drop|fold|supersede` take the person form only.

The delegated classes are `read`, `test`, `reversible`, `channel`, `merge-record`, `answer`, `rework` (revise),
`owned-op` (op close, op drop) and `rfc` (`record --rfc`). `reopen` takes the person form only (owner, 2026-12-05).
`record --body-from-board|--body-file` take no decider form; `--by orchestrator` on them (or on `--item-kind`) exits 1
with `kind 4: … is person-only`. `unblock` accepts a decider form on `human:merge` only with `--merge-sha`.

## Implementation Approach

1. **`decider_gate <kind> <verb> [classify args…]`** is the single entry point (FR-001, FR-003, FR-004, FR-011).
   - **Person:** `--reviewed-by-human` plus a name, with today's checks, and the name `orchestrator` refused.
   - **Orchestrator:** `--by orchestrator` and no flag. It checks, in order:
     1. not a worker (`am_not_worker`, in every project, `--lanes` or not: outside `--lanes` it is the only refusal);
     2. the lane role is empty or `orchestrator` (`am_lane_role`);
     3. `au_grant_match`;
     4. `au_classify` exits 0 **and** its output matches `^delegable:[a-z-]+$` (a positive gate: any other output,
        any non-zero exit, refuses).

     Any failure dies before a write, naming the kind.
   - **Anything else:** dies naming both forms.
   - `decider_gate_person_only` (used by `drop|fold|supersede|reopen`, `plan_approval_clear` and `autonomy grant|revoke`)
     accepts only the person form, and refuses `--by orchestrator` with `kind 4: <verb> is person-only`.

   It sets `DECIDER`, `RBY`, `AU_CLASS` and `DKIND` for the caller's jq write.
2. **The classifier is pure.** It takes the subcommand plus its JSON inputs (the action, the entry, the question
   sources) and reads the policy from the grant, never from config. So what runs is what the person signed. Every
   arm prints exactly one line; every `kind …` line returns 3; a jq error returns 1. The order is:
   1. added kinds;
   2. kind 3 (train, merge, a branch of the granted model's `final`/`environments`, `main`/`master`, a `protected`
      glob named — `au_names_guarded_branch`, below);
   3. kind 4 (irreversible, a word outside the positive charset or a spacing other than single spaces — which covers
      every metacharacter, quote, backslash, `?` and `*` —, an option outside its verb's allowlist, a test-list word
      outside its entry's grammar, a remote-selecting option, an ungranted host, a secret read, a program in the
      repo's pinned `excluded` list other than `ssh` to a granted host);
   4. delegable classes;
   5. else kind 4 (unclassified).

   **`au_names_guarded_branch <cmd> <branches>`:** split the command on space, `:` and `=` into tokens; a token is
   guarded when it, or any of its `/`-separated parts, equals `final`, an environment, `main` or `master` as a whole
   token, or when the whole token matches a `protected` glob (bash `[[ $t == $g ]]`). So `deploy-dev` is not `dev`,
   while `origin/dev`, `HEAD:dev` and `--branch=dev` are.
3. **Per-verb command matching for scope commands** (`au_cmd_class <cmd> <grant>` → a class or empty).
   - **Charset first** (`au_words_plain`): the command must equal its words joined by single spaces (no leading,
     trailing or double space, no tab), and every word must match `^[A-Za-z0-9_./:=@%+,-]+$`, except a word that is
     exactly one of the fixed `docker inspect --format` literals in the position after `--format`. Otherwise empty
     (kind 4). This runs before any table lookup and before a `reversible`/`channels` match, so a quote, backslash,
     `?`, `*`, `~`, `$`, brace or metacharacter can never reach a table (spec D6). A plain word split is then exact.
   - Then match a granted `reversible` or `channels` glob against the **whole** command as written (G's `*` →
     `[^;|&<>$\`\n]*`), never after stripping `ssh` (spec D6).
   - Else strip a leading `ssh <host>`: `ssh` takes no option; the host is the word after `ssh` (after `@` for
     `user@host`) and must be in `hosts`. Only the `reads` table applies after an `ssh` prefix.
   - Look up the program and verb in the fixed `reads` table (spec D6): each later word is an allowed option (with
     its value where the table says so) or an argument; any other word starting `-`, `@` or `+` that is not listed
     → empty (kind 4). Per-program argument checks: `curl -I`'s one URL matches
     `^https?://([A-Za-z0-9.-]+)(:[0-9]+)?(/[^ @]*)?$` (no userinfo) and its host is granted or
     `localhost`/`127.0.0.1`; `dig`'s name is a granted host or ends `.<granted host>`; `kubectl get` lower-cases each
     comma-separated resource argument and refuses `secret(s)`, a `secret/`, `secrets/` or `secret.` prefix
     (case-insensitive); `docker inspect` requires `--format` with one value from the fixed list; `cat` takes only
     absolute paths under a granted `read_paths` prefix (a whole-component prefix: the path equals the prefix or
     starts `<prefix>/`), with no `.`, `..` or empty component, and not a secret file name (spec D6).
   - Else, with no `ssh` prefix, look up the fixed `tests` list (spec D4): the program and leading words equal an
     entry, and every later word fits that entry's grammar (a `case` per entry: `make …`/`npm …` admit none;
     `kubectl apply --dry-run=…`/`kubectl diff` admit only `-f <path>`, `-k <dir>`, `-n <ns>`, so a second
     `--dry-run` and `--context` fall out; `go test` refuses `-exec`/`-toolexec`/`-o`/`-c`; `terraform plan` refuses
     `-out`/`-chdir`).
   - The `excluded` check: the program of a matched command must not be in the repo's pinned `excluded` list, with
     one exception — `ssh` itself may be excluded when the command is `ssh <granted host> <read>` (the read is then
     checked as above, and its own program, the first word after the host, must not be excluded).
4. **Answers** (`au_classify_answer <entry JSON>`): kind 4 unless `blocked_on.kind == "human:clarify"`; kind 1 or 4
   for `human:plan-review` (kind 1 when the question names `[DECISION]`); kind 4 when `spec_dir` is empty, `spec.md`
   is missing, `realpath` (or its `cd … && pwd -P` fallback) fails on either path, the question file is outside the
   entry's resolved `spec_dir`, the entry has an open `verdict`/`conflict` round, or `spec.md` or the question file
   is over 32 KB. Otherwise read the full `spec.md` (comments stripped with `lanes_strip`) and the full question
   file, and apply the tag rule (Sketch 4, spec D5): exactly one tag per question line (two or more → that line is
   unclassified); a value outside `1|2|3|4|none|<a granted kinds_add name>` → kind 4, the value not echoed; any
   non-`none` tag wins over `none`. The tag is parsed with any spacing, and a refusal prints D4's name. The same
   function (`au_question_tags`, printing one `<line-no> <tag|unclassified>` per question) feeds `ledger.sh
   questions`, so the person sees the tags the classifier read, not tags from the truncated view.
5. **Setup is a list edit, with the two-word plumbing fixed.** `sign_asks` renders a flag entry as
   `<all words but the last> * <last word>*` (`${s% *}` / `${s##* }`), so `op close --reviewed-by-human` becomes
   `ledger.sh op close * --reviewed-by-human*`. `ask_defects` recognises `op`, `merge-auto` and `autonomy` as
   two-word subcommands, and splits a flag entry into its subcommand (all words but the last) and flag (the last).
   The smoke's replica (`tests/smoke-signatures.sh:61`) and `sg_person` (`:195`) get the same split. `--check` then
   reports a stale `approve:*` ask as a defect, and the HEF-27 strip-and-rewrite replaces it on the next setup run.
6. **The orchestrator text** changes in one section for the four kinds and delegation, and in a few places in the
   form recipes: the kind label, `--decision-kind` and the delegated commands. The planner commands get the tag rule.
7. **Tests come first** (parts 14 and 15), with one mutation per guard (SC-007's list).

## Code Sketches (Mental Alignment)

### Sketch 1: the decider gate
**File:** `hooks/ledger-autonomy.sh` (new)
**Intent:** one function decides who decided, before any write; the delegated path is a positive gate.

```bash
decider_gate() { # $1 block/decision kind, $2 verb, then the classify inputs → sets DECIDER RBY AU_CLASS
  am_not_worker "$2"
  local role; role=$(am_lane_role); [ -z "$role" ] || [ "$role" = orchestrator ] \
    || die "ledger $2 ${ID:-}: a decision, so it runs only in the orchestrator lane (this session is a $role lane)"
  if [ "$REVIEWED" = 1 ]; then
    [ "$RBY" != orchestrator ] || die "ledger $2 ${ID:-}: 'orchestrator' is not a person's name — the person's form is --reviewed-by-human --by <your name>"
    au_person_name_ok "$RBY" || die "ledger $2 ${ID:-}: $1 needs --reviewed-by-human --by <your name> …"
    DECIDER=person; AU_CLASS=""; return 0
  fi
  [ "$RBY" = orchestrator ] || die "ledger $2 ${ID:-}: name the decider — --reviewed-by-human --by <your name> (a dialog), or --by orchestrator (delegated, kinds 1–4 refused)"
  au_grant_match "$2" || exit 1
  local c rc; c=$(au_classify "$2" "${@:3}"); rc=$?
  [ "$rc" -eq 0 ] && [[ "$c" =~ ^delegable:[a-z-]+$ ]] \
    || die "ledger $2 ${ID:-}: ${c:-kind 4: unclassified (classifier exit $rc)} — ask the person in a form"
  DECIDER=orchestrator; AU_CLASS="${c#delegable:}"
}
```

**Why this shape:** `person_gate`'s callers keep their order. The delegated path proceeds only on exit 0 and a
`delegable:` line, so a crashed or empty classifier refuses (NR-005), and a missing grant gives today's behavior
(NR-002). Each of the two conditions has its own mutation (SC-007).

### Sketch 2: the classifier for `approve`
**File:** `hooks/ledger-autonomy.sh`
**Intent:** a deterministic, conservative classification of an action scope (D4, FR-005, FR-006, FR-015).

```bash
au_classify_action() { # $1 action JSON, $2 grant JSON → prints one line; rc 0 delegable, 3 kind, 1 error
  local out; out=$(jq -r --argjson g "$2" "$AU_JQ_DEFS"'
    .scope as $s | [$s.commands[] | if type == "string" then . else .cmd end] as $cs
    | if ($cs | any(added_kind($g))) then "kind \($cs | map(added_kind_name($g)) | first)"
      elif ($s.kind | IN("train","merge")) or ($cs | any(names_guarded_branch($g.branches))) then "kind 3: promotion"
      elif $s.irreversible or ($cs | any(words_plain | not)) then "kind 4: dangerous"   # positive charset (D6), covers * and metacharacters
      elif ($cs | length) > 0 then "classes:\($cs | tojson)"
      else "kind 4: unclassified" end' <<<"$1") || return 1
  case "$out" in kind\ *) echo "$out"; return 3 ;; esac
  au_cmd_classes "${out#classes:}" "$2"   # Approach 3 per command: "delegable:<max class>" rc 0, or "kind 4: …" rc 3
}
au_cmd_classes() { # $1 JSON array of commands, $2 grant → one line; every command must classify
  local cmd c cls=""
  while IFS= read -r cmd; do
    c=$(au_cmd_class "$cmd" "$2") && [ -n "$c" ] || { echo "kind 4: '$cmd' is not a delegable command"; return 3; }
    cls=$(au_max_class "$cls" "$c")
  done < <(jq -r '.[]' <<<"$1") || return 1
  [ -n "$cls" ] || { echo "kind 4: unclassified"; return 3; }
  echo "delegable:$cls"
}
```

**Why this shape:** the ordering is the spec's "kinds win". An empty command list is unclassified, so a scope made
only of prose steps is asked. The commands cross from jq to bash as a JSON array read one per line with
`jq -r '.[]'` (a newline inside a command already fails the charset, so one line is one command) — never
NUL-joined in a bash variable, where bash drops the NULs and two commands become one. A two-command test whose second
command is not delegable proves every command is checked. Per-verb option and host checks live in one bash function
with a table, so each refused option is a row a test names.

### Sketch 3: the grant (a copy of merge-auto)
**File:** `hooks/ledger-autonomy.sh`
**Intent:** config alone never delegates (D3, FR-002, FR-003, FR-014), and the branch model is pinned.

```bash
autonomy_cmd() { case "$1" in
  preview) p=$(au_policy) || exit 1; jq . <<<"$p"; echo "sha256: $(am_sha "$p")" ;;
  grant)   decider_gate_person_only "autonomy grant"; p=$(au_policy) || exit 1; h=$(am_sha "$p")
           [[ "$h" == "$SHA"* ]] && [[ "$SHA" =~ ^[0-9a-f]{12,64}$ ]] || die "ledger autonomy grant: --sha '$SHA' is not the preview's sha256 (${h:0:12}…)"
           jq -c --arg h "$h" --arg by "$RBY" '. + {sha256: $h, by: $by, at: (now | todate)}' <<<"$p" | store_put autonomy ;;
  …
esac; }
au_policy() { # → the preview object; dies naming the key on a bad orchestrate.autonomy (an unknown key such as kinds_remove included)
  … jq validation of orchestrate.autonomy …
  # branches: for each board repo, (cd <path> && branches_block) | branches_model → {final, environments, protected}
}
au_grant_match() { local g p; g=$(store_get autonomy) && [ -n "$g" ] || { echo "ledger $1: no autonomy grant — ask the person" >&2; return 1; }
  p=$(au_policy) || return 1
  [ "$(am_sha "$p")" = "$(jq -r .sha256 <<<"$g")" ] || { echo "ledger $1: orchestrate.autonomy, a fixed list or a branch model changed since the grant — ask the grant form again" >&2; return 1; }; }
```

**Why this shape:** it reuses `store_put`, `store_get`, `am_sha` and the branch resolver verbatim. A config or
branch-model change after the grant fails the match.

### Sketch 4: answers by tag
**File:** `hooks/ledger-autonomy.sh`
**Intent:** an answer is delegated only for a planner's clarify block whose every question is tagged
`{kind: none}` (D4, D5, FR-007).

```bash
au_classify_answer() { # $1 entry JSON → one line; rc 0 / 3
  local k sd qp; k=$(jq -r '.blocked_on.kind // empty' <<<"$1"); qp=$(jq -r '.blocked_on.question_path // empty' <<<"$1"); sd=$(entry_spec_dir "$1")
  case "$k" in human:clarify) ;; human:plan-review) au_plan_review_kind "$qp"; return 3 ;; *) echo "kind 4: $k is not a planner's clarify block"; return 3 ;; esac
  au_open_round "$1" && { echo "kind 4: an open rework or forward round"; return 3; }
  local rsd rqp
  [ -n "$sd" ] && [ -f "$sd/spec.md" ] && rsd=$(au_realpath "$sd") && [ -n "$rsd" ] \
    || { echo "kind 4: no readable spec folder (spec_dir '${sd:-}' empty, spec.md missing, or unresolvable)"; return 3; }
  if [ -n "$qp" ]; then rqp=$(au_realpath "$qp") && [ -n "$rqp" ] || { echo "kind 4: question file unresolvable"; return 3; }
    case "$rqp" in "$rsd"/*) ;; *) echo "kind 4: question file outside the spec folder"; return 3 ;; esac; fi
  au_under_32k "$rsd/spec.md" "$rqp" || { echo "kind 4: question text over 32 KB — not classified on a truncated text"; return 3; }
  local l; l=$(au_question_tags "$rsd/spec.md" "$rqp" "$AU_KINDS_ADD" | awk '
    function nm(t) { return t=="1" ? "1: architecture/security" : t=="2" ? "2: task kind/priority" : t=="3" ? "3: promotion" : t=="4" ? "4: dangerous" : t }
    { n++; t=$2; if (t=="unclassified") un=1; else if (t!="none" && bad=="") bad=t }
    END { if (!n || un) print "kind 4: unclassified question"; else if (bad!="") print "kind " nm(bad); else print "delegable:answer" }')
  echo "$l"; case "$l" in delegable:answer) return 0 ;; *) return 3 ;; esac
}
au_question_tags() { # $1 spec.md, $2 question file or "", $3 space-separated kinds_add names → "<n> <tag|unclassified>" per question
  { lanes_strip < "$1"; [ -z "$2" ] || lanes_strip < "$2"; } | awk -v added=" $3 " '
    /NEEDS CLARIFICATION|^[[:space:]]*Q[0-9]+:/ { q++; s=$0; c=0; t=""
      while (match(s, /\{[[:space:]]*kind[[:space:]]*:[^}]*\}/)) { c++; t=substr(s,RSTART,RLENGTH); s=substr(s,RSTART+RLENGTH) }
      if (c != 1) { print q, "unclassified"; next }          # no tag, or two tags on one line (D5)
      sub(/^\{[[:space:]]*kind[[:space:]]*:/,"",t); sub(/\}$/,"",t); gsub(/[[:space:]]/,"",t)
      if (t ~ /^(1|2|3|4|none)$/ || (t != "" && index(added, " " t " "))) print q, t
      else print q, "unclassified" }'                         # an unknown value is never echoed
}
au_realpath() { realpath "$1" 2>/dev/null || { [ -d "$1" ] && (cd "$1" && pwd -P); } || { [ -f "$1" ] && printf '%s/%s\n' "$(cd "$(dirname "$1")" && pwd -P)" "$(basename "$1")"; }; }
```

**Why this shape:** a missing tag, an empty tag, an empty `spec_dir`, a missing `spec.md` or an unresolvable path is
asked, never assumed none (NR-005), and nothing is classified on a text the classifier did not fully read. The tag
regex takes any spacing (`{kind:1}`, `{ kind : none }`); a line with two tags or an unknown value is unclassified,
and the unknown value is never echoed into the refusal (it is model-written text); the refusal names D4's kind
(`kind 1: architecture/security`). `au_question_tags` is shared with `ledger.sh questions`, so the tags shown are
the tags classified. The awk runs in a command substitution, not a pipe into `{ …; return; }`, so the function's
own return code is the one the gate sees. Each of the three new kind-4 conditions has a test and a mutation. `awk` is fine in a helper, as is POSIX awk on BSD. `realpath` exists on macOS 13+;
the macOS static guard checks it, with a `cd … && pwd -P` fallback if it flags.

### Sketch 5: the lifecycle verbs record the decider
**File:** `hooks/ledger-lifecycle.sh:71-90` (modify)
**Intent:** truthful records (FR-009, NR-004); `drop|fold|supersede` person-only.

```bash
case "$verb" in fold) flag=--into ;; supersede) flag=--with ;; esac
# parsing: --reviewed-by-human sets REVIEWED=1; --by <name> sets RBY; --into|--with names the target
[ "$verb" != supersede ] || [ "$REVIEWED" = 1 ] || [ -z "$RBY" ] \
  || die "ledger supersede $id: the target is --with <id2> now; your name goes with --reviewed-by-human --by <name>"
decider_gate_person_only human:terminal "$verb"      # --by orchestrator → "kind 4: drop is person-only — ask the person in a form"
jq … --arg by "$RBY" --arg dk "$DKIND" '
  | .terminal = ({kind: $p, reason_sha256: $h, by_person: $by, decider: "person", at: (now | todate)}
      + (if $dk != "" then {decision_kind: $dk} else {} end) + (if $k == "" then {} else {($k): $o} end))
  | .events += [{kind: "terminal", at: (now | todate), by: $by, decider: "person", note: $p}]'
```

`reopen` calls `decider_gate_person_only human:reopen reopen` (owner, 2026-12-05) and writes `by: $RBY`,
`decider: "person"` (plus `decision_kind` when given) in `followups[]` and `events[]`. `op_end` calls `decider_gate`
and writes `by: $RBY`, `decider: $DECIDER`, plus `autonomy_class` when delegated.

**Why this shape:** the same fields in every record, so SC-004's `jq` check is one expression; `$k` is now `into` or
`with`, so the target never lands on a key a decider also writes.

### Sketch 6: setup lists
**File:** `hooks/hefesto-setup.sh:152-167` (modify)
**Intent:** delegable verbs are allowed, their person form asks, and person-only verbs keep their whole ask (D2,
FR-010).

```bash
LEDGER_SIGN_WHOLE=(drop fold supersede reopen "merge-auto grant" "merge-auto revoke" "autonomy grant" "autonomy revoke")
LEDGER_DELEGABLE=(approve answer revise "op close" "op drop")
LEDGER_SIGN_FLAG=("unblock --reviewed-by-human" "record --body-file" "record --body-from-board" "record --reviewed-by-human"
  "release --reviewed-by-human" "forward --past-cap" "rework --past-cap")
for _s in "${LEDGER_DELEGABLE[@]}"; do LEDGER_SIGN_FLAG+=("$_s --reviewed-by-human"); done; unset _s
LEDGER_LAUNCHER=(claim run automerge rework)
LEDGER_ALLOW=(board list … forward "${LEDGER_DELEGABLE[@]}" "autonomy classify")   # today's literal, two entries added
LEDGER_ALLOW_EXACT=("park --all" dir "merge-auto preview" "merge-auto show" "autonomy preview" "autonomy show")
# nothing below may extend these lists: tests/smoke-signatures.sh:55 evals only LEDGER_SIGN_WHOLE= … LEDGER_ALLOW_EXACT=

sign_asks() { # $1 hooks folder → one rule per line
  local s
  for s in "${LEDGER_SIGN_WHOLE[@]}"; do printf 'Bash(%s/ledger.sh %s:*)\n' "$1" "$s"; done
  for s in "${LEDGER_SIGN_FLAG[@]}"; do printf 'Bash(%s/ledger.sh %s * %s*)\n' "$1" "${s% *}" "${s##* }"; done   # last space: "op close" / "--reviewed-by-human"
  …
}
# ask_defects: two-word subs and the last-word flag split
#   ($a[0] | IN("op","merge-auto","autonomy")) → "\($a[0]) \($a[1] // "")"
#   any($fl[]; (split(" ") | (.[:-1] | join(" ")) as $fs | last as $ff | $fs == $s and any($a[1:][]; startswith($ff))))
```

**Why this shape:** every list line, the `for` loop included, sits inside the range `tests/smoke-signatures.sh:55`
evaluates, so the smoke sees the same lists setup writes; a `+=` after `LEDGER_ALLOW_EXACT=(` would be invisible to
it. Today's `${s#* }` gives `close --reviewed-by-human` for a three-word entry, which renders a rule that never
matches `op close HEF-1 --reviewed-by-human`; splitting on the last space fixes `sign_asks`, its replica at `:61`
and `sg_person` at `:195`. `ask_defects` today knows only `op` and `merge-auto` as two-word subcommands and
destructures a flag entry as `[$fs, $ff]`, so a valid `op close * --reviewed-by-human*` ask and an `autonomy grant:*`
ask would be reported as defects; the jq above fixes both. One known limit is unchanged from HEF-27: the flag before
the id gets no ask glob; `sign_spelling_check` (`hooks/lane-guard.sh:188`) refuses a quoted, escaped or
tab-separated flag, and the ledger's positional id parsing refuses a flag before the id (see Risks).

### Sketch 7: exact delegated scopes, at approve time and at run time (no `try_grant` change)
**File:** `tests/smoke-autonomy-security.sh` (new)
**Intent:** prove FR-011: a delegated scope is exact, so the lane runs only what the classifier read.

```bash
# approve time: a * in a delegated scope is kind 4 and stores nothing
au_draft OP-7 --to deployer --commands 'journalctl -u api -n *'
au_ledger_fails 'approve OP-7-A1 --sha $S --to deployer --title t --by orchestrator' 'kind 4'; au_no_store OP-7-A1
# run time: the exact scope the orchestrator approved through the ledger (not hand-built), then the guard
au_draft OP-8 --to deployer --commands 'journalctl -u api -n 200'
au_ledger_ok 'approve OP-8-A1 --sha $S8 --to deployer --title t --by orchestrator'; au_take OP-8-A1 deployer
au_guard deployer 'journalctl -u api -n 200'                       allow
au_guard deployer 'journalctl -u api -n 200 --vacuum-size=1'       noallow # an extra option
au_guard deployer 'journalctl -u api -n 200; rm -rf x'             noallow # a second command
au_guard deployer $'journalctl -u api -n 200\nid'                  noallow # try_grant returns on a newline
# mutation: delete the classifier's contains("*") arm → OP-7's approve stores a record with -n *,
# and 'journalctl -u api -n 1 --vacuum-size=1' is allowed under it → this part turns red
```

**Why this shape:** `glob_re`'s `*` stops a second command but not an extra option, so exactness is enforced where
the scope is classified. The run-time rows use a record the ledger itself wrote with `decider: "orchestrator"`, and
the mutation shows the `*` refusal is what keeps `--vacuum-size` out.

### Sketch 8: orchestrator text
**File:** `commands/hef.orchestrate.md` (modify: a new "Who decides" section near the decision-forms step, plus
edits to each form recipe)
**Intent:** every form names its kind; delegable steps are run, not asked (FR-012).

```markdown
## Who decides (orchestrate.autonomy, HEF-61)
The person decides four kinds: 1 architecture/security · 2 task kind and priority · 3 promotions · 4 dangerous steps.
Everything else you run yourself with `--by orchestrator` — never ask it. When the ledger refuses a delegated form
with `kind <n>`, ask ONE form whose header starts `kind <n> · <name>`, and pass `--decision-kind <n>` with the
person's `--reviewed-by-human --by <name>`. You may escalate a step to a form; never retry a refused step another way.
`drop`, `fold`, `supersede --with`, `reopen` and `record --body-from-board|--body-file|--item-kind` are always the
person's form. A delegated `approve` scope lists exact, plain commands (single spaces, no quotes, no `*`). No grant (`ledger.sh autonomy show` exits 1) →
one `kind 1 · security` form with `ledger.sh autonomy preview`.
```

### Sketch 9: the replay fixture
**File:** `tests/smoke-autonomy.sh` (new)
**Intent:** SC-001, SC-004 in one table.

```bash
# expect | command line (ids from the fixture board) — one row per measured category
au_mix='delegable|approve OP-1-A1 --sha $S1 --to deployer --title "read logs" --by orchestrator
kind 3|approve OP-1-A2 --sha $S2 --to deployer --title "train release" --by orchestrator
kind 4|drop HEF-12 --reason-file $RF --by orchestrator
kind 4|reopen HEF-10 --reason-file $RF --by orchestrator                                   # person-only (owner, round 3)
delegable|revise HEF-13 --file $RF --by orchestrator
delegable|op drop OP-5 --reason-file $RF --by orchestrator
delegable|unblock HEF-9 --merge-sha $M --by orchestrator
delegable|record HEF-11 --rfc --by orchestrator
kind 4|record HEF-11 --body-from-board --by orchestrator
delegable|approve OP-1-A3 --sha $S3 --to deployer --title "dev rollout" --by orchestrator   # make deploy-dev, env dev
kind 3|approve OP-1-A4 --sha $S4 --to deployer --title "push dev" --by orchestrator         # git push origin dev
kind 4|approve OP-1-A5 --sha $S5 --to deployer --title "two cmds" --by orchestrator         # df -h + systemctl restart api
…'
while IFS='|' read -r want line; do au_row "$want" "$line"; done <<<"$au_mix"   # matcher + ledger + record check
```

**Why this shape:** each row is checked three times: by the matcher (no ask rule for delegable lines; an ask rule
for the person form), by the ledger's exit code and kind text, and by `jq` on the written record.

## Constitution Compliance
- [x] **Principle 1** (payload not under `.claude/`): all new files are under `hooks/`, `commands/`, `tests/` and
  `evals/` at the repository root.
- [x] **Principle 2** (namespaced commands): no new command. `autonomy` is a ledger subcommand.
- [x] **Principle 3** (mutation-tested, tool-level assertions): SC-007 lists a mutation per guard, including the six
  added in round 1. The assertions read the ledger's exit code, the store file and the rule matcher, never model
  output.
- [x] **Principle 4** (zero-install): bash, jq and awk, already required.
- [x] **Principle 5** (fail loudly): `classify` exits 3 with the kind text, and 1 on errors. No exit-0 sentinel:
  the gate demands exit 0 and a `delegable:` line together. `autonomy show` exits 1 without a grant.

## Risks & Mitigations
| Risk | Impact | Mitigation |
|------|--------|------------|
| A lane changes git state after a push is approved (symref under refs/tags, `.git/remotes/origin`, `push.pushOption`, a pre-push hook) | An approved `git push origin <b>` moves a guarded branch | Accepted residual risk (Amendment A3): branch protection on the integration, environment and final branches is required for delegated pushes and documented; the sandbox limits what a lane can plant |
| A prompt-injected orchestrator self-approves a harmful action | Commands run off-dialog | The ledger, not the model, classifies, from the signed grant. Only reads with allowlisted options, the fixed test list, granted reversible patterns and granted channels pass. Every word must pass a positive charset before any table is read, so quoting, escaping and globbing tricks never reach a table; metacharacters never match at run time either (`glob_re`). `reopen` stays person-only, so orchestrator-written follow-up text never reaches a builder (and, under `merge_by: auto`, a merge) without a person. Hosts come from the grant only, extracted per program; remote-selecting options are refused |
| The question tag is model-written: a planner tags an architecture choice `{kind: none}` | The orchestrator answers a kind-1 question | Accepted residual risk (spec D11). Only a planner's own `human:clarify` block is delegable; untagged → kind 4; planner commands must raise real alternatives as `{kind: 1}`; the plan review reads them; the orchestrator may escalate |
| The person's `approve` dialog now rests on the flag ask `approve * --reviewed-by-human*` plus `sign_spelling_check`, not a whole-subcommand ask | A spelling that dodges the flag glob (flag before the id, a quoted flag) runs the person form with no dialog | `sign_spelling_check` (`hooks/lane-guard.sh:188`) refuses flag-first and quoted spellings; the ledger's positional id parsing refuses a flag before the id; `tests/smoke-autonomy-security.sh` runs the quoted and flag-first spellings of every delegable verb's person form through the matcher and the guard |
| Lifecycle verbs now need a decider form, and `supersede` takes `--with` | Refusals where there were none; owner-typed commands break | The messages name both forms (and `--with`); docs and CHANGELOG say so; tests and evals are updated in the same task |
| A part file list in the tests misses `ledger-autonomy.sh` | A copied ledger dies "install incomplete" | Grep every list of `ledger-automerge.sh` in `tests/` and add the new part beside it. Smoke fails loudly if one is missed |
| An untagged question from an older planner | Answers asked as before | By design (unclassified → asked). This degrades to today, never to a silent decision |
| File size: `ledger.sh` (1,035 lines) is already over 500 code lines, and `hefesto-setup.sh` (649 lines) is near the limit | The delta gate blocks a file that newly crosses 500 code lines and flags one already over that grows | `ledger.sh` gets only the dispatch line and argument plumbing (a few lines; growth is advisory, not blocking, for an already-over file, and is named in the PR). `hefesto-setup.sh`'s edit is mostly in-place list changes; if it crosses 500 code lines, `sign_asks`/`ask_defects` move to a sourced `hefesto-setup-sign.sh`. New logic goes in `ledger-autonomy.sh`; if it nears 500 code lines, the `reads` table and `au_cmd_classes` move to `ledger-autonomy-cmds.sh` |
| Project-defined programs (`make`, `npm`, `pnpm`, `yarn`, reversible patterns) run the project's own code, which a builder can edit | A delegated `make test` or `make deploy-dev` runs whatever the Makefile says | It runs inside the deployer lane's sandbox, as any lane command; a program in the repo's `sandbox.excludedCommands` (which would run outside it) is kind 4, and that list is pinned in the grant's sha. The reversible list is the person's own signed choice |
| `ssh` is commonly in `sandbox.excludedCommands`, and the `ssh` exception lets a delegated read start it | A delegated read runs `ssh` outside the sandbox | Only to a host the grant pins, with no `ssh` option, and only a read from the fixed table with its option allowlist; the exception's host check has its own mutation (SC-007) |
| `SIGN_FLAGS` loses `--merge-sha` and `--rfc` | A quoted `--merge-sha` is no longer denied as a signature spelling | Neither flag is a signature any more: the person's form of both is `--reviewed-by-human`, which stays in `SIGN_FLAGS`, so its quoted spelling is still denied |
| Model-written tags and question markups (code review round 3 F2, F4, F5, F9, F25): `ledger.sh block` can point `blocked_on.question_path` at another file; a question in a markup the reader does not know (`+ Q2:`, `- [ ] Q2:`, `__Q2:__`, `[Q2]:`, `Q2 :`), a `<!--` inside a fenced block, or a tag the orchestrator's own write set can edit, reads as `{kind: none}`; an untested CLR heading anchor | The orchestrator may answer a question a person would have wanted | Out of scope by **Amendment A2**: the orchestrator is the person's agent, and the tags and `question_path` are hints it reads, not a security boundary — a finding that needs a hostile orchestrator is not a blocker. Every delegated answer records `by`/`decider: orchestrator` and `question_sha256` (the question file, else the spec's open markers), so the question it answered is auditable. The tag reader stays as a conservative hint |
| `record --rfc --by orchestrator` under `plan_review: "agent"` (round 3 F17) | A changed RFC is re-pinned at `tasks` with no person | Out of scope by **Amendment A2**: under `plan_review: "agent"` the agent's review is the plan approval by the owner's own choice, so no `human:plan-approval` record exists to protect |
| macOS bash 3.2 / BSD awk / `realpath` | Portability CI | No associative arrays (the `reads` table is a `case`). The awk in Sketch 4 is POSIX (`match`, `RSTART`). `realpath` has a `pwd -P` fallback. Run the smoke-macos static guard |

## Quick Start (task order)

The decider forms, the grant and bookkeeping delegation (FR-001–004, FR-008–011) land first, tested on their own;
the approve classifier (FR-005, FR-006, FR-015, channels) comes after, so a half-built classifier never sits behind a
working gate. Until phase B lands, `au_classify approve` returns `kind 4: unclassified` (exit 3), so a delegated
`approve` is refused and asked, as today.

**Phase A — deciders, grant, bookkeeping (FR-001–004, FR-008–011, FR-014)**
1. Tests first: the decider-form, grant, bookkeeping and refusal rows of `tests/smoke-autonomy.sh` and
   `tests/smoke-autonomy-security.sh` (forged forms, worker and stage lane, worker outside `--lanes`, stale grant,
   malformed config). Red.
2. `hooks/ledger-autonomy.sh`: `au_policy` (validation, branch models, `excluded`, fixed lists), `autonomy_cmd`,
   `au_grant_match`, `decider_gate`, `decider_gate_person_only`; `au_classify` arms for `unblock --merge-sha`,
   `record --rfc`, `revise`, `op close|drop`, and `approve` stubbed to kind 4. Source it from `ledger.sh`.
3. Wire the call sites: unblock `--merge-sha` (and the `:667-668` guard admitting a decider form on `human:merge`
   only with it), record `--rfc` (and the `--item-kind|--body-from-board|--body-file` refusal, one person form
   signing `--rfc --item-kind`), revise, op_end, `reopen` and the terminal verbs (person-only, `--with`), `answer`
   with its classifier stubbed to kind 4.
4. Setup lists, `sign_asks`/`ask_defects` last-space split, `SIGN_FLAGS`; the rewrites of every smoke the verb grep
   finds (Affected Files). Green; mutations for phase A's guards.

**Phase B — classifiers (FR-005, FR-006, FR-007, FR-015, channels)**
5. Tests first: the approve rows (reads, tests and their grammar, reversible, channel, kinds 3/4, the charset rows,
   secret reads, `read_paths`, hosts, whole-token branches, `excluded` and its `ssh` exception, added kinds, two
   commands) and the answer rows (tag rule, spacing, sources, `questions` output). Red.
6. `au_words_plain`, `au_classify_action`, `au_cmd_classes`, `au_cmd_class`, `au_names_guarded_branch`,
   `au_question_tags`, `au_classify_answer`, and `questions_item`'s tag column. Green; Sketch 7's run-time rows;
   mutations for phase B's guards.

**Phase C — text, evals, docs (FR-012, FR-013, FR-016)**
7. Orchestrator and planner text, the four eval graders and the two new evals, then the docs and CHANGELOG. Run
   `bash tests/smoke.sh` and the evals, and record the mutations (SC-007).

## Reviewed 2026-12-05 — approved by the person
