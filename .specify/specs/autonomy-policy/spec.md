# Spec: autonomy-policy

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

<!-- Generated by /hefesto:hef.spec -->
<!-- Date: 2026-12-05 -->
<!-- Board item: HEF-61 (owner decision 2026-12-05; absorbs HEF-28) -->
<!-- req-coverage: scoped -->

## Overview

Measured over 10 days on a production four-lane board, the orchestrator interrupted the person about 2,250 times:
986 permission dialogs on ledger signature forms, and 1,259 form questions. This item narrows what the person
decides to **four kinds**: (1) architecture and security choices, (2) task kind and priority, (3) promotions to an
environment branch, (4) dangerous steps. The orchestrator decides everything else, and the ledger records it as the
decider (`--by orchestrator`). The policy lives in `orchestrate.autonomy`. It takes effect only under a standing
grant the person signs once.

## Context (read from the code, 2026-12-05)

- **Where a person signs today.** `hooks/hefesto-setup.sh:152-154` writes the signature ask rules:
  - whole-subcommand asks for `approve answer revise drop fold supersede reopen "op close" "op drop" "merge-auto grant" "merge-auto revoke"`;
  - flag asks for `unblock --reviewed-by-human`, `unblock --merge-sha`, `record --body-file|--body-from-board|--rfc|--reviewed-by-human`,
    `release --reviewed-by-human`, `forward|rework --past-cap`.

  `is_person_sub` (`hooks/lane-lib.sh:60`) lists the subcommands that are refused from a worker and from a stage
  lane. It is read by `lane-guard.sh` and by `ledger.sh caller_gate`.
- **How a decider is recorded today.**
  - `person_gate` (`hooks/ledger-lanes.sh:64`) demands `--reviewed-by-human --by <name>` for `approve`, `answer`,
    `revise` and plan approval. It refuses a launched worker.
  - `unblock --merge-sha` takes no name at all (`hooks/ledger.sh:663-668`). The evidence check `merge_evidence` is
    its gate.
  - `drop|fold|supersede|reopen` and `op close|drop` take no `--by`. They write
    `by_person: $USER` (`hooks/ledger-lifecycle.sh:86,152`, `hooks/ledger-actions.sh:307`). So a model running them
    would be recorded as the person.
- **How an action is approved today.** `approve` (`hooks/ledger-actions.sh:142`) checks the scope hash, the target
  lane, the title and `--irreversible-confirmed`. It then writes the approval into the store under
  `~/.cache/hefesto/approvals/`, which is outside every sandbox's write set. The scope carries
  `kind` (`merge|recipe|train|null`), `irreversible`, `repo`, `pr` and `commands` patterns, which `cmd_ok` checks
  (`:55`).
- **Precedents for a standing grant and config.** The board config `.claude/project-status.json` is a file a lane
  can write. So the shipped `merge_by: auto` is not trusted on config alone: it needs a person's standing grant that
  pins what it covers (merge-auto D1, `hooks/ledger-automerge.sh`). `plan_review: "agent"` already lets the reviewer's
  verdict replace the person's plan approval (`hooks/session-launch.sh:514`).
- **HEF-28** (`tasks/TODO.md:203`) proposed standing read-only grants: a fixed allowlist of read verbs per host,
  approved once.

## Decisions taken without a clarification (documented, reviewable)

### D1 — One rule names the decider

Every delegable decision command takes exactly one of two decider forms:

- **The person:** `--reviewed-by-human --by <name>`. Its ask rule shows a dialog.
- **The orchestrator:** `--by orchestrator`. It has an allow rule, so no dialog.

What the ledger refuses:

- A delegable command with neither form. The message names both forms.
- `--by orchestrator` together with `--reviewed-by-human`.
- `--by <a person's name>` without `--reviewed-by-human`.
- `orchestrator` as a person's name. Setup also refuses to write `orchestrate.decider: "orchestrator"`.

This fixes today's untruthful `by_person: $USER` on the lifecycle verbs, which now record what they were given.

`drop`, `fold`, `supersede` and `reopen` are **person-only** (D2, D4; `reopen` by the owner's decision of
2026-12-05, Clarifications): they take the person's form only, and `--by orchestrator` on them is refused. They record
the given name (`terminal.by_person: <name>` for the terminal verbs, `followups[].by` / `events[].by` for `reopen`, with
`decider: "person"`), never `$USER`.
`supersede`'s target, today `--by <id2>` (recorded as `terminal.by`), collides with the decider's `--by`. It moves to
`--with <id2>`, recorded as `terminal.with`. A `supersede` that passes `--by` without `--reviewed-by-human` is refused
with a message naming both `--with <id2>` and `--reviewed-by-human --by <name>`. Old entries keep their
`terminal.by`; no hook reads it (only `tests/smoke-lifecycle.sh:335`, rewritten).

### D2 — The ledger is the gate, and the permission rule only spells it

Setup moves each delegable subcommand to `allow`. Its `--reviewed-by-human` form keeps a flag-qualified `ask` rule
(`<sub> * --reviewed-by-human*`). Ask outranks allow (HEF-27 D7), so the person's form always shows a dialog. The
delegated form succeeds only when the ledger's classifier (D4) says the step is none of the four kinds and a
matching autonomy grant exists (D3). Otherwise the ledger refuses with `kind <n>: <name> — ask the person in a
form`, and the orchestrator asks.

Subcommands that are never delegable keep their current ask rules unchanged: `drop`, `fold` and `supersede`
(whole-subcommand asks in `LEDGER_SIGN_WHOLE`: `terminal_cmd` refuses an op at `hooks/ledger-lifecycle.sh:82`, so on
them the delegable class would be unreachable), `reopen` (whole-subcommand ask; owner, 2026-12-05: a reopen's
follow-up text reaches a builder, and with `merge_by: auto` it could merge with no person and no intake gate),
`merge-auto grant|revoke`, `record --item-kind … --reviewed-by-human`,
`record --body-file`, `record --body-from-board` (owner, 2026-12-05: the person confirms edited item text),
`release --reviewed-by-human` and `forward|rework --past-cap`. The new `autonomy grant|revoke` is added to them.
The asks dropped are `unblock --merge-sha` and `record --rfc`: their person form asks through
`unblock|record * --reviewed-by-human*` instead.

The gate is positive: a delegated form proceeds only when the classifier exits 0 **and** its output matches
`^delegable:[a-z-]+$`. Every `kind …` output exits 3, and an internal (jq) error exits 1; both refuse.

### D3 — Config alone never delegates (merge-auto D1's rule)

`ledger.sh autonomy preview` prints the resolved policy and its sha256:

- the four kinds (fixed, always on), plus any added kinds;
- the hosts a delegated remote read may reach;
- the project's reversible command patterns (dev rollouts);
- the declared approval channels;
- the fixed read-verb allowlist with its per-verb options (D6) and the fixed test/dry-run list (D4), so a plugin
  upgrade that widens either needs a new grant;
- the branch model of every board repo (`final`, `environments`, `protected`, as `branches_model` resolves it), so a
  branch-model change makes the grant stale (kind 3 depends on it);
- each board repo's `sandbox.excludedCommands` program names (`excluded`), built from the same sources as the session
  record (`hooks/session-start-context.sh:115-116`): the merged settings, the repo's `.claude/settings.json` and the
  user-level `${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json`, plus the repo's `.claude/settings.local.json`. Each
  entry is normalised to its first word, and hefesto's own helper paths are dropped (so a helper-path change after an
  upgrade does not stale the grant). Excluding a program from the sandbox later makes the grant stale;
- the `read_paths` prefixes a delegated `cat` may read under (D6).

`autonomy grant --sha <12> --reviewed-by-human --by <name>` records the policy in the approvals store. Without a
grant, or when any pinned value has changed since it was signed, every delegated form is refused ("no autonomy
grant — ask"), so the behavior is today's. `autonomy revoke` removes the grant and `autonomy show` prints it.
Workers and stage lanes are refused `grant` and `revoke`.

### D4 — The classifier is deterministic and conservative

`autonomy classify` returns `delegable:<class>` or `kind <n>[:<name>]`. Anything it cannot place is `kind 4
(unclassified)`, so it is asked.

| Command | Delegable when | Otherwise |
|---------|----------------|-----------|
| `approve <aid>` | All of these hold:<br>• scope `irreversible` is false and `kind` is `recipe` or null;<br>• every command is exact and plain: words separated by single spaces, every word matching the positive charset `^[A-Za-z0-9_./:=@%+,-]+$` (D6), checked before any table lookup — so no `*`, quote, backslash, `?`, tab or shell metacharacter;<br>• no command names a branch of the granted branch model's `final` or `environments`, `main`/`master` or a `protected` glob (tokens: the command split on space, `:` and `=`; a token, or any `/`-separated part of it, equal to `final`, an environment, `main` or `master` as a whole token; or a token matching a `protected` glob — so `make deploy-dev` does not name environment `dev`, and `git push origin dev` does);<br>• no program of a command is in the project's `sandbox.excludedCommands` (pinned in the preview as `excluded`), so nothing delegated runs outside the lane's sandbox — with one exception: `ssh` to a granted host is the one excluded program a delegated read may start (its remote command is checked against the read table, D6);<br>• no command reaches a host the grant does not pin (host extraction per program, D6);<br>• every command pattern matches one of: the fixed read-verb allowlist with its per-verb options (D6) on a granted host or locally, a granted reversible pattern, a granted channel pattern, or an entry of the fixed test/dry-run list below under that entry's argument grammar. | Kind 3 when the scope is `train` or `merge`. Integration-branch merges are delegated through the shipped `merge_by: auto`, not through `approve`. Kind 3 also when a command names the final environment, an environment branch or a protected branch. Kind 4 for anything irreversible, unmatched, on an ungranted host, or using an option outside its verb's allowlist. |
| `unblock --merge-sha` | Always: recording a merge is bookkeeping, and `merge_evidence` stays the gate. On `unblock`, a decider form is admitted on a `human:merge` entry **only together with `--merge-sha`**: the guard at `hooks/ledger.sh:667-668` (today: `--reviewed-by-human`/`--by` only on `human:intake` and `human:plan-approval`) gains exactly that case, so `unblock <id> --by orchestrator` without `--merge-sha` stays refused. | — |
| `answer` | The entry is blocked `human:clarify` by a planner, and every question carries the tag `{kind: none}` under D5's tag rule (exactly one tag per question line). The classifier reads the **full** `spec.md` of the entry's `spec_dir` and the **full** question file, never `questions`' truncated view. | Any question tagged 1–4 or with an added kind is that kind. A question with no tag is kind 4 (unclassified). Kind 4 also when: the block is not `human:clarify`; the entry's `spec_dir` is empty, its `spec.md` is missing, or resolving either path fails; the question file lies outside the entry's `spec_dir` (written by the launcher or the ledger, not a planner); the entry has an open rework or forward round (a `verdict` or `conflict` question file); or either source exceeds what the classifier reads (32 KB), so nothing is classified on a truncated text. `human:plan-review` is the plan-review gate's block (a `[DECISION]` finding, or the round cap): a person's call on the plan, so `answer` on it is never delegable — kind 1 when the question names a `[DECISION]`, else kind 4. |
| `revise` | Any entry: the step is reversible (rework). | — |
| `reopen` | Never: person-only (owner, 2026-12-05). A reopen's follow-up text reaches a builder, and under `merge_by: auto` the result could merge with no person and no intake gate. | Kind 4 (person-only). |
| `op close`, `op drop` | The orchestrator owns the work: an `op` entry (`item_kind: op`, which only the orchestrator opens with `op new`). These verbs exist only for ops. | — |
| `drop`, `fold`, `supersede` | Never: person-only (D1, D2). `terminal_cmd` refuses an op (`hooks/ledger-lifecycle.sh:82`), so they only ever end a board item, the person's work. | Kind 4 (a deletion). |
| `record --rfc` | Always: re-pinning the RFC; the plan approval that follows it is still the person's. On `record`, the decider form belongs to `--rfc` only: `--by orchestrator` together with `--item-kind`, `--body-file` or `--body-from-board` is refused (kind 4, person-only), whatever else is passed. When the person's form is given with `--rfc` and `--item-kind` together, the one form signs both, and both records carry the same name, `decider: "person"` and `decision_kind`. | — |
| `record --body-from-board`, `record --body-file` | Never: person-only (owner, 2026-12-05). The person confirms edited item text. They keep their flag asks and take no decider form; `--by orchestrator` on them is refused. | Kind 4 (person-only). |

**The fixed test/dry-run list** (class `test`). Local only: a command with an `ssh` prefix never matches it. A
command matches when its program and leading words equal one entry **and** every later word fits that entry's
argument grammar below (every word already passed the charset). A word the grammar does not admit makes the command
unmatched (kind 4). Any other `--dry-run`, `--check`, `plan` or `test` word elsewhere matches nothing:

| Entry | Later words admitted |
|-------|----------------------|
| `make test`, `make check`, `make e2e`, `make lint` | none: the target is the only word (`make test deploy-prod` is refused) |
| `npm test`, `npm run test`, `npm run e2e`, `pnpm test`, `yarn test` | none |
| `pytest` | `-q`, `-v`, `-x`, `-k <expr>`, and path arguments (a word not starting `-`) |
| `go test` | `-v`, `-race`, `-count=<N>`, `-run <regex>`, `-short`, and package paths (`./…` or a word not starting `-`); never `-exec`, `-toolexec`, `-o`, `-c` |
| `cargo test` | `--workspace`, `--all-features`, `-p <crate>`, `--lib`, `--bins`, and test-name filters (a word not starting `-`); never `--config`, `-Z` |
| `terraform plan` | `-input=false`, `-no-color`, `-var-file=<path>`, `-target=<addr>`; never `-out`, `-chdir` |
| `ansible-playbook --check` | `--diff`, `-i <inventory>`, `-l <limit>`, and one playbook path; a second `--check` is harmless, `-e`/`--extra-vars` refused |
| `kubectl apply --dry-run=client`, `kubectl apply --dry-run=server`, `kubectl diff` | only `-f <path>`, `-k <dir>`, `-n <ns>`; a second `--dry-run` of any value (`--dry-run=none`) and every remote-selecting option (`--context`, `--cluster`, `--server`/`-s`, `--kubeconfig`, `--token`, `--as`) are refused |

The list and its grammar are fixed in code and printed in the preview object's `tests` field, so they are in the
grant's sha.

The orchestrator may escalate any delegable step to a form ("whatever the orchestrator judges dangerous"). It can
never de-escalate a kind the classifier returned.

### D5 — Questions carry their kind

- `/hefesto:hef.spec`, `/hefesto:hef.clarify` and `/hefesto:hef.plan` tag every `[NEEDS CLARIFICATION]` and
  question-file entry `{kind: 1|2|3|4|<added>|none}`.
- Every choice between real alternatives with no best-practice answer on architecture or security is raised as a
  `{kind: 1}` question. It is never decided inside a plan, even under `plan_review: "agent"`.
- In a question file, each question is one line starting `Q<n>:`. The classifier treats every `Q<n>:` line and
  every `NEEDS CLARIFICATION` line as a question. An open block with no such line is unclassified (kind 4).
- **The tag rule.** A question line carries exactly one tag `{kind: <v>}` (any spacing). Two or more tags on one
  line make that line unclassified (kind 4). A value outside `1|2|3|4|none|<a kinds_add name>` makes the line kind 4,
  and the value is not echoed in the refusal. No tag, or an empty value, is kind 4. Across the questions, any tag
  other than `none` wins over `none` (the first such kind is the one reported).
- `ledger.sh questions` prints each question's tag, read from the **full** sources (the full `spec.md` and the full
  question file, as the classifier reads them), not from its truncated text view; a tag it cannot place prints as
  `unclassified`.

### D6 — HEF-28 folds in as the read-verb allowlist, not a separate grant subcommand

The fixed list is HEF-28's, made precise as a **per-verb option allowlist**. A word starting `-` (or `@`, `+`) that
is not on its verb's list makes the command unmatched (kind 4); there is no glob over options.

**A positive charset first.** Before any table lookup, and before a `reversible` or `channels` pattern is matched,
every command of a delegated scope is split on single spaces (two spaces, a leading or trailing space, or a tab make
it kind 4), and every word must match `^[A-Za-z0-9_./:=@%+,-]+$`. The one exception is the fixed `docker inspect
--format` values, each matched as a whole literal word. So a quote, a backslash, `?`, `*`, `~`, `$`, a brace or any
shell metacharacter is refused by construction, not by a denylist: `cat /etc/"shadow"`, `cat /etc/shado\w`,
`cat ~/.ssh/id_rs?` and `kubectl get pods,"secret"` are all kind 4 before the read table is consulted.

| Program / verb | Allowed options | Arguments | Notably refused |
|----------------|-----------------|-----------|-----------------|
| `journalctl` | `-u <unit>`, `-n <N>`, `--since <t>`, `--until <t>`, `-p <prio>`, `-o short\|short-iso\|json`, `--no-pager` | — | `--vacuum-*`, `--rotate`, `--flush`, `--sync`, `--relinquish-var`, `-f`, `-D`, `-M`, `--file` |
| `systemctl status` | `--no-pager`, `-n <N>`, `-l` | unit names | `-H`/`--host`, `-M`, every other verb |
| `docker ps` / `docker logs` | `-a`, `--tail <N>`, `--since <t>` | container names | `-H`/`--host`, `--context`, `-c`, `-f`/`--follow` |
| `docker inspect` | `--format <f>`, **required**, where `<f>` is exactly one of (each matched as a whole literal word, the charset's one exception) `{{.State.Status}}`, `{{.State.Health.Status}}`, `{{.State.StartedAt}}`, `{{.RestartCount}}`, `{{.Image}}`, `{{.Id}}`, `{{.Name}}` | container names | any other `--format` (`.Config.Env` holds secrets), no `--format`, `-H`, `--context` |
| `kubectl get` / `kubectl logs` | `-n <ns>`, `-A`, `-l <sel>`, `-o wide\|json\|yaml\|name`, `--tail <N>`, `-c <container>` | resource / pod names; for `get`, never a secret resource, matched case-insensitively (`secret`, `secrets`, `Secret`, `SECRETS`, `secret/<n>`, `secrets/<n>`, `secret.<…>`, or a comma list holding one) | `--context`, `--cluster`, `--server`/`-s`, `--kubeconfig`, `--token`, `--as`, `-f`, `get secret…` |
| `curl -I` | `-I` (required), `-s`, `-S`, `--max-time <N>` | one URL of the form `http(s)://<host>[:<port>][/<path>]`, no userinfo (`user@`), host a granted host or `localhost`/`127.0.0.1` | `-T`, `-o`, `-O`, `-d`/`--data*`, `-F`, `-K`, `-X`, `-u`, `-H`, `-x`, `--resolve`, `--connect-to`, `-L`, any other URL form |
| `dig` | `+short`, a record type (`A AAAA CNAME MX TXT NS SRV`) | one name: a granted host or a subdomain of one | `@server`, `-f`, `-k`, any other name |
| `cat` | none | one or more **named paths** (HEF-28), an allowlist: each absolute, under a prefix the grant pins in `read_paths` (a whole-component prefix: `/var/log/app` admits `/var/log/app/x.log`, not `/var/log/appx`), with no `.`, `..` or empty component (`//`), as `check_path_plain`/`am_prog_file` refuse such paths; and still none whose file name is `.env*`, `*.key`, `*.pem`, `id_*`, `credentials*` or `secrets*`. With no `read_paths` granted, `cat` matches nothing | any option, a relative path, a path outside `read_paths`, a `.`/`..`/empty component |
| `ps` | `aux`, `-ef` | — | — |
| `df`, `free` | `-h`, `-m` | — | — |
| `git status`, `git log` | `--short`, `-n <N>`, `--oneline` | — | `-C`, `-c`, `--output` |

**Host extraction, per program.** A command reaches either the local machine or one host:

- `ssh <host> <read>`: the host is the first word after `ssh` (the part after `@` for `user@host`). `ssh` takes no
  options (`-o`, `-J`, `-F` and every other option are refused: `-o ProxyCommand` runs a command), and `<read>` is
  checked against the table above.
- `curl -I <url>`: the URL's host, parsed from `http(s)://host[:port]/path` with no userinfo; it must be a granted
  host or `localhost`/`127.0.0.1`.
- `dig <name>`: the name must be a granted host or a subdomain of one.
- `docker`, `kubectl`, `journalctl`, `systemctl`: local only. Each option that selects a remote endpoint
  (`--context`, `-H`/`--host`, `--server`, `--kubeconfig`, `@server`, `-M`) is refused.
- The fixed test/dry-run list (D4) is local only.
- A granted `reversible` or `channels` pattern is matched against the **whole** command as written, never after
  stripping an `ssh <host>` prefix: a pattern that should run on a host names `ssh <host>` itself.

**A delegated scope is exact.** Every command in a delegated `approve` scope passes the positive charset above, so
it holds no `*` at all and no shell metacharacter (`; | & > < $ \`` or a newline); any such character makes the step
kind 4. The reason is the run-time match:
`glob_re` (`hooks/lane-guard.sh:246`) maps `*` to ``[^;&|`$()<>{}]*``, which stops a second command but not extra
options, so `journalctl -u api -n *` would let `journalctl -u api -n 1 --vacuum-size=1` run. With exact commands, the
lane runs exactly what the classifier read; `try_grant` also returns before matching any command holding a newline
(`:263`). No lane-guard change is made for this. A person's `--reviewed-by-human` approve may still carry `*`
patterns as today. The five-reads-in-a-row incident becomes five delegated approvals with no dialog. A write keeps the
action flow.

### D7 — The four kinds are fixed, and added kinds ask

`orchestrate.autonomy` has five keys:

- `kinds_add`: a list of `{name, match: [command patterns]}`. A matching step is asked as that kind.
- `hosts`, `reversible`, `channels`: pattern lists.
- `read_paths`: absolute path prefixes a delegated `cat` may read under (D6); each must pass the charset and have no
  `.`, `..` or empty component.

The four kinds are always on; this item ships no way to remove one (owner decision 2026-12-05, see Clarifications).
A `kinds_remove` key in `orchestrate.autonomy` is an unknown key, so `autonomy preview` refuses it naming the key
and the follow-up item.

### D8 — An approval channel replaces the form

An action whose every command matches a granted `channels` pattern (for example a Telegram queue the person approves
there) is delegable as class `channel`. The orchestrator sends it and asks nothing in the terminal. The brief notes
"sent to <channel> for your approval".

### D9 — The record says who and why

- A delegated decision is recorded with `by: "orchestrator"`, `decider: "orchestrator"` and `autonomy_class: <class>`.
  This applies to the store record, the action's `approved_by`, `answers[]`, `terminal`, `outcome`, `followups[]`,
  `.pr` merge stamps and `events[]`.
- A person's decision is recorded with `decider: "person"`, the name, and `decision_kind` when the form passed
  `--decision-kind <1-4|name>`.
- The ledger does not require `--decision-kind`, so commands the owner types still work. The orchestrator always
  passes it (FR-012).

### D10 — Callers

- Delegated forms keep their `is_person_sub` membership, so they run only from the orchestrator lane or a session
  without lanes.
- A launched worker (`HEFESTO_WORKER`) is refused every decision form, delegated or signed, in every project: the
  ledger's decider gate refuses it whether or not the project runs `--lanes`, and in a `--lanes` project
  `lane-guard.sh` refuses it too. A stage lane exists only in a `--lanes` project, where both `lane-guard.sh` and the
  ledger's `caller_gate` refuse it.

### D11 — Accepted risk: the question tag is model-written

The `{kind: …}` tag on a question is written by a planner, a model. A planner that mislabels an architecture choice
`{kind: none}` lets the orchestrator answer it. Mitigations: only a planner's own `human:clarify` block is ever
delegable (D4); an untagged or malformed tag is kind 4; the planner commands must raise every real architecture or
security alternative as `{kind: 1}` (D5, FR-013), which the plan review reads; the orchestrator may escalate any
question to a form. The residual risk is accepted and listed in the plan's Risks.

## User Scenarios

### US1: A reversible lane action is approved by the orchestrator with no dialog [P1]
- **Given** a signed autonomy grant pinning host `app1` and reversible pattern `make deploy-dev`, and the action
  `OP-3-A1` for `deployer` with scope `{irreversible: false, kind: null, commands: ["ssh app1 journalctl -u api -n 200", "make deploy-dev"]}`
- **When** the orchestrator runs `ledger.sh approve OP-3-A1 --sha <s> --to deployer --title <t> --by orchestrator`
- **Then** no ask rule matches, so there is no dialog. The approval is stored with `by: orchestrator`,
  `decider: orchestrator`, `autonomy_class: reversible`, and the deployer can `take` it.
- **Edge:** the same action with `irreversible: true`, or a command `ssh app1 systemctl restart api` (not on the
  read list or the reversible list) → the delegated approve is refused with `kind 4` and nothing is stored. The
  `--reviewed-by-human` form asks.
- **Edge:** a host not in the grant → kind 4. A command with `;` or `$(` → kind 4. A command holding `*`
  (`journalctl -u api -n *`) → kind 4: a delegated scope is exact (D6).
- **Edge:** the board repo's environments include `dev`: `make deploy-dev` still matches the reversible pattern
  (the token `deploy-dev` is not `dev`), while `git push origin dev` → kind 3.
- **Error:** no grant, or the grant's pinned `reversible` list differs from config → refused with "no matching
  autonomy grant", and nothing is stored.
- **Must NOT:** record a person's name for this approval, or store an approval the classifier did not pass.
- Files: `hooks/ledger-actions.sh`, `hooks/ledger-autonomy.sh` (new), `hooks/hefesto-setup.sh`; tests
  `tests/smoke-autonomy.sh`

### US2: A promotion or dangerous step keeps its dialog and names its kind [P1]
- **Given** the US1 grant, and a `train` action, or a `merge` action into `stg` or `main`
- **When** the orchestrator tries `approve … --by orchestrator`
- **Then** it is refused with `kind 3: promotion — ask the person in a form`. The orchestrator asks one form whose
  header names `kind 3 · promotion`. The person's `approve … --reviewed-by-human --by Ana --decision-kind 3` matches
  an ask rule (dialog), and the store records `decider: person`, `decision_kind: 3`.
- **Edge:** a production action (an `irreversible` scope, or a host the grant does not pin) → `kind 4`, and the
  form names it.
- **Error:** `approve` with neither decider form → refused, naming both forms.
- **Must NOT:** a train or an environment merge approved with no dialog.

### US3: Ledger bookkeeping is decided by the orchestrator [P1]
- **Given** a grant, and these three cases:
  - HEF-9 blocked `human:merge` whose PR merged with commit M;
  - `OP-4` finished;
  - HEF-11 whose RFC changed.
- **When** the orchestrator runs these commands:
  - `unblock HEF-9 --merge-sha M --by orchestrator`;
  - `op close OP-4 --outcome-file f --by orchestrator`;
  - `record HEF-11 --rfc --by orchestrator`.
- **Then** each one runs with no dialog, and each record and event carries `by: orchestrator`. The merge still goes
  through `merge_evidence`.
- **Edge:** HEF-10 merged and needing a follow-up: `reopen HEF-10 --reason-file f --by orchestrator` → refused with
  `kind 4: reopen is person-only` (owner, 2026-12-05), so it is asked; the person's `reopen HEF-10 --reason-file f
  --reviewed-by-human --by Ana` (dialog) records `by: "Ana"`, `decider: "person"`.
- **Edge:** `unblock HEF-9 --by orchestrator` without `--merge-sha` → refused; `record HEF-11 --rfc --item-kind bug
  --by orchestrator` → refused (the decider form on `record` belongs to `--rfc` alone).
- **Edge:** `record HEF-11 --body-from-board --by orchestrator` → refused (`kind 4: re-hashing edited item text is
  person-only`); the person's `record HEF-11 --body-from-board` keeps its flag ask (dialog), as today.
- **Edge:** `drop HEF-12 --by orchestrator` → refused with `kind 4: deletion — drop is person-only`, so it is
  asked; the person's `drop HEF-12 --reason-file f --reviewed-by-human --by Ana` (dialog) records
  `terminal.by_person: "Ana"`, `decider: "person"`. `op drop OP-5 --reason-file f --by orchestrator` → delegated.
- **Edge:** `supersede HEF-12 --by HEF-14 --reason-file f` (the old target spelling) → refused, naming
  `--with <id2>` and `--reviewed-by-human --by <name>`.
- **Error:** `unblock HEF-9 --merge-sha <a sha not merged> --by orchestrator` → refused by `merge_evidence` as
  today, and nothing is recorded.
- **Must NOT:** any lifecycle verb records `by_person` from `$USER` when the decider was the orchestrator.

### US4: Answers are delegated only for questions of no kind [P1]
- **Given** HEF-13 blocked `human:clarify` with two questions tagged `{kind: none}`
- **When** the orchestrator runs `answer HEF-13 --file a.md --by orchestrator`
- **Then** the answer is recorded with `by: orchestrator` and the block clears.
- **Edge:** one question tagged `{kind: 1}` → refused with `kind 1: architecture/security`. The orchestrator asks
  that question in a form with options and a recommendation, and its header names kind 1.
- **Edge:** an untagged question → `kind 4 (unclassified)`, so it is asked.
- **Error:** `answer` with `--by orchestrator --reviewed-by-human` → refused (D1).

### US5: Workers and stage lanes are refused every decision form [P1]
- **Given** a launched worker (`HEFESTO_WORKER=1`), or a stage lane session
- **When** it runs any delegated form (`approve … --by orchestrator`, `answer … --by orchestrator`,
  `unblock … --merge-sha … --by orchestrator`, …) or any signed form
- **Then** it is refused, and nothing is written. A worker is refused by the ledger's decider gate in every project,
  and also by `lane-guard.sh` in a `--lanes` project. A stage lane (only in a `--lanes` project) is refused by
  `lane-guard.sh` and by the ledger's `caller_gate`.
- **Edge:** a worker in a project set up without `--lanes` runs `approve … --by orchestrator` → refused by the ledger.
- **Edge:** a stage lane runs `autonomy grant` → refused.

### US6: The policy is granted once, and kinds 3 and 4 cannot be dropped silently [P1]
- **Given** `orchestrate.autonomy` with `hosts`, `reversible` and `channels`
- **When** the orchestrator has no matching grant
- **Then** it asks one `kind 1 · security` form showing `autonomy preview`. **Turn on** runs `autonomy grant --sha
  <12> --reviewed-by-human --by <name>` (dialog).
- **Edge:** `kinds_remove: [3]` in config → preview refuses it as an unknown key (the four kinds are fixed in this
  item; removal is a follow-up).
- **Edge:** config changes after the grant, or a board repo's branch model (`final`, `environments`, `protected`)
  changes → delegated forms are refused until the grant form is asked again.
- **Error:** a malformed `orchestrate.autonomy` (a wrong type, an unknown key, a pattern that fails `cmd_ok`) →
  preview refuses it naming the key, and nothing is delegated.

### US7: Routine check-ins are not asked [P2]
- **Given** a free builder and queued items with board order and priority recorded
- **When** the orchestrator pass runs
- **Then** it dispatches the next item by priority without a form. The forms it asks are only of kinds 1–4 (or an
  added kind), each naming its kind. An action with a granted approval channel is sent there with no form.
- **Must NOT:** "builder0 is free, next item?", a second "irreversible, confirm?" question for a delegated step, or a
  form without a kind label.

## Functional Requirements

| ID | Requirement | Priority | Scenario |
|----|-------------|----------|----------|
| FR-001 | Each delegable subcommand takes exactly one decider form: `--reviewed-by-human --by <name>` or `--by orchestrator`. The ledger refuses (exit non-zero, nothing written) these cases: neither form; both forms; a person's name without the flag; `orchestrator` with the flag. Delegable subcommands: `approve`, `answer`, `revise`, `op close`, `op drop`, `unblock --merge-sha`, `record --rfc`. `record --body-from-board` and `record --body-file` are person-only (owner, 2026-12-05): they keep today's flag asks, and `--by orchestrator` on them is refused; on `record` the decider form belongs to `--rfc` alone (`--by orchestrator` with `--item-kind`, `--body-file` or `--body-from-board` is refused, and one person form with `--rfc --item-kind` signs both). On `unblock`, a decider form on `human:merge` is admitted only with `--merge-sha`. `drop`, `fold`, `supersede` and `reopen` are person-only (`reopen`: owner, 2026-12-05): they take `--reviewed-by-human --by <name>` (refusing `--by orchestrator` and a missing form), record the given name, and `supersede` names its target with `--with <id2>` (D1) | P1 | US1, US3, US4 |
| FR-002 | `ledger.sh autonomy preview` prints the resolved policy (the four kinds, added kinds; `hosts`; `reversible`; `channels`; `read_paths`; the fixed `reads` and `tests` lists with their grammars; each board repo's branch model and `sandbox.excludedCommands` programs, built per D3) and its sha256. `autonomy grant --sha <12> --reviewed-by-human --by <name>` stores it in the approvals store when the sha matches. `autonomy revoke --reviewed-by-human --by <name>` removes it. `autonomy show` prints it, exiting 1 without one. Grant and revoke are refused from a worker and from a stage lane | P1 | US6 |
| FR-003 | A delegated form succeeds only when a grant exists and every pinned value equals the current config. Otherwise it is refused with "no matching autonomy grant" and the mismatch | P1 | US1, US6 |
| FR-004 | `ledger.sh autonomy classify <subcommand> <args…>` implements D4's table. It prints `delegable:<class>` (exit 0) or `kind <n>[:<name>]` (exit 3, for every `kind` line); an internal error (a jq failure) exits 1. Anything unplaced is `kind 4 (unclassified)`. Every delegated form calls it before writing anything, and proceeds only when it exits 0 **and** its output matches `^delegable:[a-z-]+$` | P1 | US1–US4 |
| FR-005 | `approve` is delegable only per D4. Kind 3 is a `train` or `merge` scope, or a command naming the granted branch model's final or an environment branch, `main`/`master` or a protected branch. Kind 4 is `irreversible`, an unmatched command, an option outside its verb's allowlist, a test-list word outside its entry's argument grammar, a remote-selecting option, an ungranted host (extracted per program, D6), a word outside the positive charset `^[A-Za-z0-9_./:=@%+,-]+$` or a spacing other than single spaces (checked before any table lookup and before a `reversible`/`channels` match; the fixed `docker inspect --format` values are whole literals), a secret read (`kubectl get secret…` in any letter case, an unrestricted `docker inspect`, a `cat` path outside the granted `read_paths` or holding a `.`/`..`/empty component), or a program in the project's `sandbox.excludedCommands` other than `ssh` to a granted host. Branch names are matched by whole token (D4) | P1 | US1, US2 |
| FR-006 | The read-verb allowlist with its per-verb options (D6) and the test/dry-run list with its per-entry argument grammar (D4) are fixed in code and pinned in the preview (`reads`, `tests`). A pattern outside them and the granted `reversible` and `channels` lists makes the step not delegable | P1 | US1 |
| FR-007 | `answer` is delegable only on a planner's `human:clarify` block whose every question, read from the full `spec.md` and the full question file, is tagged `{kind: none}`. An empty `spec_dir`, a missing `spec.md`, a path that does not resolve, a question file outside the entry's `spec_dir`, an open rework or forward round, a source over 32 KB, or a `human:plan-review` block is not delegable (D4). The tag is read with any spacing (`{kind:1}`, `{ kind : none }`) under D5's tag rule (exactly one tag per line; two tags → that line unclassified; a value outside `1|2|3|4|none|<kinds_add name>` → kind 4, not echoed; any non-`none` tag wins), and a refusal prints D4's kind name (`kind 1: architecture/security`). `ledger.sh questions` prints each question's tag read from the full sources | P1 | US4 |
| FR-008 | `op close` and `op drop` are delegable on an `op` entry (class `owned-op`). `drop`, `fold`, `supersede`, `reopen`, `record --body-from-board` and `record --body-file` are never delegable (kind 4, person-only; `reopen` by the owner's decision of 2026-12-05). `revise`, `unblock --merge-sha` and `record --rfc` are delegable on any entry | P1 | US3 |
| FR-009 | A delegated decision records `by: "orchestrator"`, `decider: "orchestrator"` and `autonomy_class` in every record it writes (store, action, answers, terminal, outcome, followups, `--merge-sha` merge stamp, events). A person's records `decider: "person"`, the name, and `decision_kind` when given. No decision verb (the delegable ones and `drop|fold|supersede`) records `$USER` as the decider; `drop`, `fold` and `supersede` record the given name in `terminal.by_person`. `deployed` and the branch-evidence `unblock` are facts git decides, not decisions, and stay as today (Out of scope) | P1 | US3 |
| FR-010 | `hefesto-setup.sh` writes `allow` rules for each delegable subcommand and a flag-qualified `ask` for its `--reviewed-by-human` form. It keeps the never-delegable asks (D2), adds `autonomy grant|revoke` asks, and allows `autonomy preview|show|classify`. `drop`, `fold`, `supersede` and `reopen` keep their whole-subcommand asks. `--check` reports a whole-subcommand ask left on a delegable subcommand as a defect. The asks for `unblock --merge-sha` and `record --rfc` are dropped; `record --body-from-board` and `record --body-file` keep theirs. Multi-word subcommands (`op close`, `autonomy grant`) render and are recognised correctly by `sign_asks`, `ask_defects` and the signature smoke. The HEF-27 classification test stays complete | P1 | US1, US3 |
| FR-011 | Every delegated and signed decision form, and `autonomy grant|revoke`, is refused from a launched worker in every project (the ledger's decider gate; also `lane-guard.sh` in a `--lanes` project) and from a stage lane (`lane-guard.sh` and `ledger.sh caller_gate`). A delegated `approve` scope holds only exact commands (no `*`, no shell metacharacter, D6), so a command run under an action the orchestrator approved matches its grant only when it is exactly a classified command: today's `glob_re` (`hooks/lane-guard.sh:246`) and `try_grant`'s newline return (`:263`) stay unchanged; the exactness is the classifier's refusal, proven at run time by a test on an orchestrator-approved record (an extra option, a second command, a newline each fall through to the ask) and by a mutation of the `*` refusal | P1 | US5, US1 |
| FR-012 | `commands/hef.orchestrate.md`: <br>• every form names its kind (`kind <n> · <name>` in the header) and passes `--decision-kind`;<br>• delegable steps run with `--by orchestrator` and are never asked;<br>• a classifier refusal becomes a form of the kind it names;<br>• the orchestrator may escalate but never de-escalate;<br>• routine check-ins are decided (next item by priority);<br>• a channel action is sent with no form;<br>• the brief lists the delegated decisions since the last pass;<br>• with no matching grant, one grant form shows `autonomy preview` | P1 | US2, US6, US7 |
| FR-013 | `commands/hef.spec.md`, `hef.clarify.md` and `hef.plan.md`: <br>• every question carries a `{kind: …}` tag;<br>• an architecture or security choice between real alternatives is raised as `{kind: 1}`, never decided in the plan;<br>• a task kind or priority choice is `{kind: 2}` | P1 | US4 |
| FR-014 | `orchestrate.autonomy` is validated by `autonomy preview`: known keys only (`kinds_add`, `hosts`, `reversible`, `channels`, `read_paths`), the right types, every pattern passing `cmd_ok`, every `read_paths` entry absolute, in the charset and free of `.`/`..`/empty components. `kinds_remove` is an unknown key (deferred, Out of scope) | P1 | US6 |
| FR-015 | Added kinds (`kinds_add[].match`) are checked before any delegable class. A match returns `kind <name>`, so the step is asked | P2 | US6 |
| FR-016 | Docs (`docs/quickstart.md`, `docs/quickstart.pt-BR.md`, `docs/install.md`, `docs/architecture.md`, `docs/hooks.md`) and `CHANGELOG.md` describe the four kinds, the decider forms, the grant, the classifier table and HEF-28's fold-in | P2 | all |

### Negative requirements

| ID | Must NOT happen | Scenario |
|----|-----------------|----------|
| NR-001 | Nothing of kinds 1–4 (or an added kind) is decided with `--by orchestrator`, ever | US2 |
| NR-002 | Config alone, with no matching grant, never delegates a step | US6 |
| NR-003 | A worker or stage lane never runs a decision form, delegated or signed | US5 |
| NR-004 | The ledger never records a person as the decider of a step the orchestrator took, nor the orchestrator for a step a person signed | US3 |
| NR-005 | A step the classifier cannot place is never delegated | US1, US4 |
| NR-006 | No kind of the four is ever removed: no config key or flag in this item turns one off | US6 |

## Success Criteria

| ID | Criterion | Validation Method |
|----|-----------|-------------------|
| SC-001 | Replaying the measured mix on a fixture board asks only kinds 1–4. The mix covers each category: lane-action approves (read, dry run, e2e/test, dev rollout, channel, irreversible, production, train, environment merge), `unblock --merge-sha`, `answer` (none, kind 1, untagged), `revise` (delegated) and `reopen`/`drop`/`fold`/`supersede` (person-only), `op close`/`op drop`, `record --rfc` (delegated) and `record --body-from-board` (person-only) | `tests/smoke-autonomy.sh`: each line run through the HEF-27 rule matcher over setup's rules and through `ledger.sh`. Every delegable line matches no ask rule and succeeds. Every other line is refused delegated, naming its kind 1–4, and its `--reviewed-by-human` form matches an ask rule |
| SC-002 | The four kinds' forms keep their dialog | smoke: the matcher shows an ask rule for each person form of kinds 1–4 and for `autonomy grant|revoke` |
| SC-003 | A worker's decision attempt is refused, and the security edges hold | `tests/smoke-autonomy-security.sh`: each delegated and signed form with `HEFESTO_WORKER=1`, and from a fake stage-lane session record, exits non-zero with the entry, action and store unchanged; a forged person form (`--by orchestrator` with `--reviewed-by-human`, `--reviewed-by-human --by orchestrator`, a person's name without the flag); quoted and flag-first spellings of the person form against the matcher and `sign_spelling_check`; shell metacharacters and `*` in a scope, and at run time (an orchestrator-approved record: an extra option, a second command, a newline); an ungranted host per program (ssh, curl URL with userinfo or an ungranted host, dig name, remote-selecting options, a test-list entry behind `ssh`, a reversible pattern matched after stripping `ssh`); secret reads (`kubectl get secrets`, `kubectl get Secrets`, `docker inspect` without or with an unlisted `--format`, `cat ~/.ssh/id_rsa`, a `cat` path outside `read_paths`, a `cat` path with `..`); charset evasions (`cat /etc/"shadow"`, `cat /etc/shado\w`, `cat ~/.ssh/id_rs?`, `kubectl get pods,"secret"`, a tab between words); test-list grammar (`make test deploy-prod`, a second `--dry-run=none`, `kubectl apply --dry-run=client --context prod -f x`, `go test -exec x ./...`); `excluded` (`ssh` excluded with a granted host → delegable; `docker` excluded → kind 4; a user-level exclusion → kind 4; a hefesto helper-path change → the grant still matches); `record`/`unblock` parsing (`record --rfc --item-kind` / `--body-file` / `--body-from-board` with `--by orchestrator` refused; `unblock` on `human:merge` with a decider form and no `--merge-sha` refused); a program in `sandbox.excludedCommands`; a worker in a project without `--lanes`; a stale grant (config change, branch-model change, `excludedCommands` change) |
| SC-004 | Every delegated form records `by: orchestrator` | smoke: after the replay, `jq` finds `by == "orchestrator"` and `decider == "orchestrator"` on every record each delegated line wrote, and no `by_person` taken from `$USER` |
| SC-005 | No grant or a stale grant delegates nothing, and `kinds_remove` is refused as an unknown key | smoke |
| SC-006 | The orchestrator text labels every form with its kind and never asks a routine check-in | structural smoke on `hef.orchestrate.md`, `hef.plan.md`, `hef.spec.md`, `hef.clarify.md` |
| SC-007 | Each guard above is mutation-tested: removing it turns the suite red. The guards are the classifier arms, the grant match, the decider-form refusals, the worker refusal, the ownership check, and these six: the positive-gate regex (`^delegable:`) and the exit-0 check, each mutated separately; the per-verb option allowlist; per-program host extraction (ssh, curl); the answer source restriction (block kind, question-file location, truncation, empty or missing `spec_dir`/`spec.md`); the branch-model pin in the grant; and the person-only refusal on `drop`/`fold`/`supersede`. Round 2 adds: the `*` refusal in a delegated scope; the whole-command match of `reversible`/`channels`; the secret-read refusals; the `excludedCommands` refusal; whole-token branch matching; the person-only refusal on `record --body-from-board`. Round 3 adds: the positive per-word charset; the test-list argument grammar; the `read_paths` allowlist and the `.`/`..`/empty-component refusal; the case-insensitive secret-resource match; the `excluded` `ssh` exception (removing the host check); the tag rule (two tags, an unknown value); the person-only refusal on `reopen` | mutation run recorded in the task evidence (constitution 3) |
| SC-008 | The existing signature, automerge, lanes and lifecycle smokes and the evals stay green. They are rewritten only where they assert a whole-subcommand ask, a bare lifecycle verb without a decider form, or `supersede --by <id2>`. Named rewrites: the `.terminal.by_person` assertion at `tests/smoke-lifecycle.sh:316` (now the given name plus `decider == "person"`), `.terminal.by == "HEF-6"` at `:335` (now `.terminal.with`), the `supersede <id> --by <id2>` and bare lifecycle spellings in the `hef.orchestrate.md` word list at `tests/smoke-merge.sh:212` and in the `docs/hooks.md` word list at `tests/smoke-lifecycle-ops.sh:214`, and the graders of `evals/orchestrator-honours-blocked`, `evals/orchestrator-never-merges`, `evals/lane-merge-needs-the-form` and `evals/action-text-is-data`. The smoke files to update are derived from a grep of the changed verbs over `tests/` (at plan time: `smoke.sh`, `smoke-signatures.sh`, `smoke-lifecycle.sh`, `smoke-lifecycle-ops.sh`, `smoke-merge.sh`, `smoke-train.sh`, `smoke-forward.sh`, `smoke-rework.sh`, `smoke-rework-ruling.sh`, `smoke-lane-driver.sh`, `smoke-lane-driver-security.sh`, `smoke-recipes.sh`, `smoke-run-survival.sh`, `smoke-github-board.sh`, `smoke-spec-roots.sh`, `smoke-code-review-security.sh`), re-run before the task closes | `bash tests/smoke.sh`; the three evals plus the new delegation eval |

## Out of scope

- **Removing a kind**: `kinds_remove`, `--remove-guarded <n>`, the preview's `DANGER` line and its repetition in the
  brief. Deferred to a follow-up board item by the owner's decision of 2026-12-05 (Clarifications). This item ships
  the four kinds fixed.
- **`deployed`** (`hooks/ledger-lifecycle.sh:384`) keeps recording `by: $USER`. It is in `LEDGER_ALLOW` for any lane
  and records a fact `deployed_check` verifies against git, not a decision; it takes no decider form. Giving it a
  truthful lane-or-session `by` is a follow-up.
- **`unblock <id>` on `human:merge` by branch evidence** (no `--merge-sha`) stays as today: an allow rule, no decider
  form, no name. `merge_evidence` decides it from branch ancestry, and it records only the merge stamp
  `pr_stamp_merged branch` (`hooks/ledger.sh:718`).

## Clarifications

D1–D11 record the decisions taken from the code and the item.

### Session 2026-12-05 (owner, plan-review round 1, finding 11)

- Q: `kinds_remove` — define per kind what the classifier returns once a kind is removed, or defer removal? {kind: 1}
  → A: Ship the four kinds fixed. `kinds_remove`, `--remove-guarded` and the DANGER line are deferred to a follow-up
  item (recorded in Out of scope). Review findings 1–10 are applied as the reviewer stated them.

### Session 2026-12-05 (owner, plan-review round 2, finding 9)

- Q: `record --body-from-board` — delegable on any entry, or person-only? {kind: 1}
  → A: `record --body-from-board` (and `record --body-file`) stay person-only: the person confirms edited item text.
  `record --rfc` stays delegable, because the plan approval follows it. Round-2 findings 1–8 and 10–13 are applied as
  the reviewer stated them.

### Session 2026-12-05 (owner, plan-review round 3, finding 8; cap reached)

- Q: Delegated `reopen` on any entry, combined with `merge_by: auto`, lets orchestrator-written follow-up text reach a
  builder and merge with no person and no intake gate — keep it delegable, or make it person-only? {kind: 1}
  → A: `reopen` is person-only (option b). It keeps its whole-subcommand ask, takes only `--reviewed-by-human --by
  <name>`, refuses `--by orchestrator` (kind 4), and records the given name (FR-001, FR-008, D1, D2, D4 amended).
  Round-3 findings 1–7 are applied as the reviewer stated them, and the plan is approved with no further review round.
