# Installing & Configuring

[← back to README](../README.md)

This is the install and configuration **reference**: the wizard's full behaviour, the manual install, profiles,
optional configuration, the sandbox, updating, what the plugin cannot ship, and the orchestrator (§7). To install
quickly, use your OS's page — [Linux](install-linux.md) · [macOS](install-macos.md) ·
[Windows (WSL)](install-windows.md); to set a project up after that, the [quick start](quickstart.md); to have Claude
walk you through it, [`SETUP.md`](../SETUP.md).

### 1️⃣ Install as a Plugin (recommended)

The framework is a Claude Code plugin. **The hooks ship with it** — you no longer hand-write `settings.json`, which is where every previous version leaked its most-reported friction.

**The quick way: the installation wizard.** The install command, its pinned-release and clone-first forms, and the
tools it needs are on the per-OS pages ([Linux](install-linux.md) · [macOS](install-macos.md) ·
[Windows (WSL)](install-windows.md)); what follows is everything the wizard does.

It does every step in this section, *Updating* (§5) and §6 for each profile it finds: it reports
the clone, each profile's installed version and any old install, prints the numbered plan with the
reason for each step, and asks about each one (Enter accepts the recommendation; `--yes` accepts all
of them, `--dry-run` changes nothing; `--version <tag|main>` installs that release instead of the latest,
`--profile <dir>` adds a profile, and `HEFESTO_CLONE_DIR` puts the clone somewhere other than
`~/.claude-framework`). It never deletes files or uses `sudo` (the one removal: with your yes, it
uninstalls the old `ai-development-framework` plugin); a file it replaces is backed
up to `~/hefesto-old/<timestamp>/` first; it stops on a clone with local changes; and it leaves
symlinked `rules/` or `CLAUDE.md` (dotfiles) alone. Files from an old stow install are listed with
the exact commands to move them, never moved for you. It ends with a table of profile → version →
enabled, read from each profile's plugin registry. The manual steps follow.

**Next:** [`quickstart.md`](quickstart.md) (in Portuguese, [`quickstart.pt-BR.md`](quickstart.pt-BR.md))
takes you from the install to a project with its four sessions running.

It runs on Linux and on macOS as shipped: `/bin/bash` 3.2 and the BSD tools, no Homebrew bash or
coreutils. The hooks keep to the same rule, and a `smoke-macos` CI job runs the whole suite on macOS.

A plugin is installed **from a marketplace**, so the framework ships one (`.claude-plugin/marketplace.json`) that lists exactly one plugin: itself. Clone once, then point the marketplace at the clone:

```bash
git clone https://github.com/joaoariedi/hefesto.git ~/.claude-framework

claude plugin marketplace add ~/.claude-framework
claude plugin install hefesto@hefesto
```

That is a **persistent, user-scoped** install: it writes `enabledPlugins` to `~/.claude/settings.json` and applies to every project, in every session, with no flags. (`~/.claude` is the *default* config directory — if you run more than one, see *Installing into more than one profile* below.) Confirm it:

```bash
claude plugin list          # → hefesto@hefesto  ✔ enabled
```

Because the marketplace source is a **directory**, `plugin install` copies your clone into this profile's plugin cache (`$CLAUDE_CONFIG_DIR/plugins/cache/hefesto/hefesto/<version>/`), and that copy is what sessions load. **Updating is a `git pull` in the clone plus `claude plugin update hefesto@hefesto` in each profile** (see *Updating* below).

<details>
<summary><b>Alternative: try it for a single session, without installing</b></summary>

```bash
claude --plugin-dir ~/.claude-framework      # this session only; nothing is written to settings
claude plugin validate ~/.claude-framework   # check the manifest without loading it
```

</details>

The plugin bundles **skills, commands, agents, hooks, workflows, and the MCP server** in one unit.

> **⚠️ Do not stow the dotfiles *and* install the plugin.** Every component would register twice. If `~/.claude/agents/` or `~/.claude/commands/` already contains these files from the legacy stow install, remove them (`stow -D claude`) before installing the plugin.

#### What the plugin is called once installed

Every plugin component is **namespaced by the plugin's name**: Claude Code turns `commands/<file>.md` into
`/<plugin>:<file>` and offers no alias without the prefix
([plugins reference](https://code.claude.com/docs/en/plugins/components.md)). So every command in these docs is
written the way you type it, `/hefesto:hef.<name>`; typing `/hefesto:` in the prompt lists them all.

| Component | How you invoke it |
|---|---|
| **Commands** | `/hefesto:hef.context`, `/hefesto:hef.plan`, `/hefesto:hef.quality` — always with the `hefesto:` prefix. Without the `hefesto:` prefix the name does not resolve. |
| **Agents** | Dispatched by Claude, or by name — they appear as `hefesto:code-reviewer`. |
| **The workflow** | **Must be namespaced**: `hefesto:workflow`. A bare `workflow` **does not resolve**. |

#### Installing into more than one profile

`~/.claude` is the **default** config directory, not the only one. Claude Code keys everything it stores to `CLAUDE_CONFIG_DIR`: installed plugins, registered marketplaces, `settings.json`, `.claude.json`, sessions and memory all live *inside* it. So pointing that variable somewhere else — to run a second account, or to keep client work separate from personal — hands you a profile with **no plugin installed**. As in step 3, the absence is silent: the `/` menu simply comes up short.

Install once per profile:

```bash
export CLAUDE_CONFIG_DIR=~/.claude-work            # whatever that profile uses

claude plugin marketplace add ~/.claude-framework
claude plugin install hefesto@hefesto
claude plugin list                                 # → hefesto@hefesto  ✔ enabled
```

**The clone is shared; the running copy is per profile.** The marketplace source is a *directory*, but `plugin install` copies it into that profile's cache — `$CLAUDE_CONFIG_DIR/plugins/cache/hefesto/hefesto/<version>/` — and the hooks, commands, and skills a session loads come from *there*, not from the clone (measured 2026-09-23: three profiles, three caches, two of them a version apart). So a `git pull` in the clone changes nothing a session sees until each profile runs `claude plugin update hefesto@hefesto`, which re-copies the clone when its manifest version is newer. What each profile needs is its own one-time `marketplace add` + `install`, and its own `plugin update` after every release.

The gap in step 6 is per profile too. `rules/` and `CLAUDE.md` are copied *into a config directory*, so each profile needs its own copy — and its own re-copy after an upgrade.

### 2️⃣ Optional Configuration

Two things the plugin cannot ship, because they are machine-local by design:

```jsonc
// In ~/.claude/settings.json — only if you want these:
{
  "env": { "CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS": "1" },   // Agent Teams (experimental)
  "permissions": {
    "allow": [
      // ← your REAL home dir, this profile, the installed version
      "Bash(/home/you/.claude/plugins/cache/hefesto/hefesto/X.Y.Z//hooks/speckit-helper.sh:*)"
    ]
  }
}
```

> ⚠️ The `speckit-helper.sh` permission avoids a prompt on every hef command. The commands run the helper with the Bash tool; they cannot pre-execute it in a `` !`…` `` block, because a `!` block is permission-checked *before* `${CLAUDE_PLUGIN_ROOT}` is substituted and is rejected outright as `Contains expansion`.
>
> **The rule names the profile's plugin cache, not the clone.** `${CLAUDE_PLUGIN_ROOT}` is the copy the session loaded, `<profile>/plugins/cache/hefesto/hefesto/<version>/` (`jq -r '.plugins["hefesto@hefesto"][].installPath' <profile>/plugins/installed_plugins.json` prints it), so the path changes with every release: re-write the rule after each update. In a project, `hooks/hefesto-setup.sh` (§7, step 8b) writes these rules for the clone and every profile's installed copy, and drops those of versions no longer installed — run it again after each update instead.
>
> **The rule must mirror the command byte for byte. The matcher does no expansion and no normalisation.** Tested against the live matcher:
>
> | Rule | Result |
> |---|---|
> | `Bash(/home/you/…/hefesto/X.Y.Z//hooks/speckit-helper.sh:*)` | ✅ matches |
> | same, but one slash before `hooks` | ❌ blocked |
> | `Bash($HOME/…)` | ❌ blocked — **`$HOME` is not expanded** |
> | `Bash(~/…)` | ❌ blocked — **`~` is not expanded** |
> | leading wildcard | ❌ blocked |
>
> **Write your home directory out literally** (`echo $HOME`). The doubled slash is not a typo and is the entry that works: `${CLAUDE_PLUGIN_ROOT}` expands *with* a trailing slash, so the helper reaches the matcher as `…/X.Y.Z//hooks/…`. **One spelling per root:** a profile's installed copy is written `<installPath>//hooks/…`; the clone loaded with `--plugin-dir` (or run from a terminal) is written `<clone>/hooks/…` — with or without a trailing `/` on `--plugin-dir`, the helper arrives with one slash. `hefesto-setup.sh` writes exactly that one form per root — for the rules and the sandbox exclusions — and takes out the other spellings (and the `bash <path>` form) an earlier version wrote. A call in a spelling with no rule fails closed: it is not excluded from the sandbox, so a ledger write fails loudly instead of running unasked, and `--check` at session start names the set that is missing under this session's root.
>
> **This is the single most common failure.** Without the rule, every helper call shows a permission prompt; a prompt you deny stops the command. If a hef command asks on every call, or stops at its first step, this rule is the first thing to check.
>
> The same applies to the other helpers the commands call — `status-board.sh` (`/hefesto:hef.status`), `ledger.sh` and `session-launch.sh` (`/hefesto:hef.orchestrate`), `pr-watch.sh` (`/hefesto:hef.babysit`), `arena-run.sh` (`--arena --via`, `--second-opinion`), `release.sh` (`/hefesto:hef.release`): they prompt on first use; allow them in the same form if you use those commands — never `ledger.sh` as a whole, and never `pr-watch.sh reply` or `comment`, which `hefesto-setup.sh` keeps in `ask`.
>
> **A dialog only where a person signs.** `hefesto-setup.sh` puts in `ask` exactly the `ledger.sh` forms that record a person's decision — the whole of `drop`, `fold`, `supersede`, `reopen`, `merge-auto grant`, `merge-auto revoke`, `autonomy grant` and `autonomy revoke`; the person's form of the delegable verbs, `approve … --reviewed-by-human`, `answer … --reviewed-by-human`, `revise … --reviewed-by-human`, `op close … --reviewed-by-human`, `op drop … --reviewed-by-human` (their `--by orchestrator` form is allowed, and the ledger classifies it — §7, step 8d); and `unblock … --reviewed-by-human` (which also covers `--merge-sha` and the plan approval), `record … --body-file`, `record … --body-from-board`, `record … --reviewed-by-human` (`--rfc`, or a signed kind change away from incident or vulnerability), `release … --reviewed-by-human`, `forward … --past-cap` (a person's merge forward past the cap), `rework … --past-cap` (the flag anywhere after the id) — plus `pr-watch.sh reply` and `comment`. Every other `ledger.sh` subcommand gets its own `allow` rule, one by one (a new subcommand is neither allowed nor asked until it is classified). `claim` and `run` get no rule at all: they are the launcher's own record, and `ledger.sh` refuses them unless `session-launch.sh` calls them — a person frees a claim with `ledger.sh release <id> --reviewed-by-human --by <name>`. `hefesto-setup.sh --check` reports any `ask` rule on a hefesto helper outside that set, in `settings.local.json`, the project's `settings.json` or the profile's `settings.json`, as `no ask rule outside the signature set (<rule> in <file> …)`: every lane pass would stop on it.

Export `GITHUB_TOKEN` if you want the bundled GitHub MCP server to connect.

**Optional tools** — auto-detected, silent when absent: `gitleaks` (the secrets gate), `lizard` (the
function complexity gate — the commit says when it was skipped), `shellcheck`, `rtk` (CLI output compression),
`graphify` (knowledge graph), `GITHUB_TOKEN` (the bundled GitHub MCP server), and on Linux `bubblewrap` + `socat`
for the OS sandbox below, the boundary the hooks cannot be.

#### Turn on the sandbox

`block-destructive-commands.sh` has a bypass, the `CLAUDE_ALLOW_DESTRUCTIVE=1` prefix, honoured only in a person's interactive session, never a headless worker or a stage lane.
A worker could type it from injected text, so there the prefix is ignored, and the denial does not mention it.
The floor is refused in every session, with or without the prefix: `rm -rf /`, the home folder, a
repository root or an ancestor of one; a forced push (lease included) to a protected branch; `mkfs`; and `dd `
onto a device. The person runs those in a terminal outside Claude Code.

The hooks are string matchers. `block-destructive-commands.sh` denies `git push --force` in every
spelling it can see — but Claude Code's own documentation says a Bash deny rule *"isn't a security
boundary"*: `sh -c "git push --force"` and `/usr/bin/git reset --hard` compose around any pattern.
The hook's header says the same. The boundary is the OS sandbox:

```
/sandbox            # inside a session — enables filesystem + network isolation for shell tools
```

or set it in project settings so every session gets it. With the sandbox on, the hooks catch the
careless path and the sandbox catches the determined one. Without it, the hooks are a very good
seatbelt in a car with no doors.

```json
{ "sandbox": { "enabled": true, "failIfUnavailable": true } }
```

in `.claude/settings.json` (or `settings.local.json`) is the project-settings form. On Linux it needs
`bubblewrap` and `socat` installed; `failIfUnavailable` makes a missing backend refuse to run rather
than run unconfined.

**What to expect once it is on** (measured 2026-09-23 on this repository):

- `git status` from a sandboxed shell lists phantom entries — `.bashrc`, `.gitconfig`, `.idea`,
  `.gitmodules` — in the repository root. They are `/dev/null` masks the sandbox places over
  sensitive dotfile names, not files; outside the sandbox they do not exist. Do not `rm` them.
- `.git/config.lock` is masked the same way, so anything that writes `.git/config` fails with
  *could not lock config file*: `git push -u`, `git remote add`, `git branch --set-upstream-to`.
  Commits, `git push` without `-u`, tags, and branch deletes work. Push without `-u`.
- hefesto relies on that: **the clone's own git configuration (`.git/config`, `.git/hooks`) is yours, and trusted.** The
  launcher runs git outside the sandbox, where git starts the programs that configuration names (your login helper, a
  configured hook). A sandboxed command can write neither, so what stands there came from you. `/hefesto:hef.doctor`, run
  in a sandboxed session, warns when `.git/config` is writable there; then add its absolute path to
  `sandbox.filesystem.denyWrite`.
- Only `$TMPDIR` is writable under `/tmp`. The plugin's hooks honour it, so `tests/smoke.sh` runs
  clean from a sandboxed shell; a script of your own that hard-codes `/tmp` will not.
- Writes outside the working directory are denied (`Read-only file system`), which is the point —
  updating the installed plugin clone or a dotfiles checkout from inside a session needs the `!`
  prefix, which runs the command outside the sandbox.

#### Claude Code's temp directory on a RAM-backed `/tmp`

Claude Code keeps every session's scratch files, background-task output and the sandbox's `TMPDIR` under one
directory: `CLAUDE_CODE_TMPDIR`, else `/tmp/claude-<uid>`. Where `/tmp` is a tmpfs (RAM, often with a per-user
quota), a day of sessions and test runs can fill it, and from then on every command's output is lost (`EDQUOT`) and
commits fail. Point it at a disk directory instead, in your shell's startup file, then restart the sessions:

```bash
mkdir -p ~/.cache/claude-tmp && chmod 700 ~/.cache/claude-tmp
echo 'export CLAUDE_CODE_TMPDIR="$HOME/.cache/claude-tmp"' >> ~/.zshenv   # or ~/.bashrc / ~/.profile
```

Optional, on systemd: clear entries untouched for a week with a user tmpfiles rule,
`~/.config/user-tmpfiles.d/claude.conf` holding `d %h/.cache/claude-tmp 0700 - - 7d`, and
`systemctl --user enable --now systemd-tmpfiles-clean.timer`. `/hefesto:hef.doctor` warns when the temp directory sits on a
tmpfs over 80% full (`HEFESTO_TMP_WARN_PCT`).

### 3️⃣ Verify the Installation

```bash
cd ~/any-project && claude
```

Three checks, in increasing strength:

1. **`claude plugin list`** — the plugin is `✔ enabled`. If it is not here, nothing else matters.
2. **The `/` menu** — every command should be listed. **A component that does not appear is not loaded**, and its absence is silent. This is the only reliable test.
3. **Run one** — `/hefesto:hef.context` should print a tech-stack summary. If it asks permission for `speckit-helper.sh`, the rule in step 2 is missing or names another path (see the warning above); approve it, or the command stops there.

> ⚠️ `claude plugin details hefesto` prints a component inventory, but it reports **`Agents (0)`** for this plugin even though all seven agents load correctly. That is a quirk of the inventory display, not a fault in your install — confirmed by dispatching the agents in a live session. Do not chase it.

### 4️⃣ Your First Feature (the 60-second tour)

The framework's core loop is **spec first, then code, then a gate you cannot talk your way past.**

```bash
/hefesto:hef.init                    # once per project — bootstraps .specify/
/hefesto:hef.spec  add user login # → a spec: scenarios, requirements, success criteria
/hefesto:hef.plan                    # → an implementation plan (writes are blocked outside .specify/)
/hefesto:hef.review                  # → plan mode: a fresh code-reviewer gates the plan; APPROVE writes "## Reviewed"
/hefesto:hef.tasks                   # → a phased, dependency-ordered task list
/hefesto:hef.implement               # → TDD execution, red-green, one task at a time (tests may grow, not shrink)
/hefesto:hef.verify                  # → every FR mapped to the tests that cite it, then spec-compliance review
/hefesto:hef.quality                         # → lint, types, secrets, SOLID — before you commit
/hefesto:hef.review                          # → two-stage code review
/hefesto:hef.pr                              # → the pull request, with the evidence attached
```

For a **large** task list, swap the implementation step for the workflow, which runs independent tasks in parallel and has every task adversarially verified by agents that did not write it:

```
hefesto:workflow
```

Not every change deserves a spec. For a typo or a config tweak, `/hefesto:hef.fix` skips the pipeline. For an existing codebase with no specs, `/hefesto:hef.baseline` reverse-engineers them.

**What happens without you asking:** on every edit, formatters run and tests fire; on every `git commit`, secrets detection and linting must pass or the commit is blocked; and a task cannot be marked complete while the test suite fails. You do not opt into these — they ship with the plugin.

### 5️⃣ Updating

Updating is two steps: refresh the clone, then re-copy it into each profile's cache:

```bash
git -C ~/.claude-framework pull
claude plugin marketplace update hefesto   # re-read the manifest
```

Restart Claude Code to pick up the new components. To check what changed first, read `CHANGELOG.md` in the clone.

One pull refreshes the clone, but **each profile runs its own cached copy**, so the update is per profile, and only for profiles you actually run:

```bash
claude plugin update hefesto@hefesto                                   # default profile
CLAUDE_CONFIG_DIR=~/.claude-work claude plugin update hefesto@hefesto  # each other profile
```

`plugin update` compares manifest versions, not commits: a pull that did not bump `plugin.json` reports "already at the latest version" and leaves the cache as it was. Releases always bump it; between releases, `plugin uninstall` + `install` is the way to pick up an unreleased commit.

**In each project you set up** (§7, step 8b), run the setup again from the project's main folder — its rules name the installed version's folder — then restart that project's sessions:

```bash
bash ~/.claude-framework/hooks/hefesto-setup.sh            # add --lanes if the project runs four lanes
```

**Rolling a release out to a team** — the message to send, with `X.Y.Z` filled in:

```bash
# Hefesto X.Y.Z is out. Upgrade (about a minute):
git -C ~/.claude-framework pull --ff-only
claude plugin marketplace update hefesto
claude plugin update hefesto@hefesto                     # once per profile: CLAUDE_CONFIG_DIR=~/.claude-<profile> claude plugin update hefesto@hefesto
cp ~/.claude-framework/.claude/rules/*.md ~/.claude/rules/
diff ~/.claude-framework/.claude/CLAUDE.md ~/.claude/CLAUDE.md        # merge by hand if you customised it
# In each set-up project's main folder: bash ~/.claude-framework/hooks/hefesto-setup.sh (add --lanes if used)
# Restart Claude Code, then /hefesto:hef.doctor must report RUNNING_MATCHES_CLONE at X.Y.Z.
```

Upgrade with no merge or train action taken (the orchestrator's `ledger.sh actions --status taken` is empty). Since
merge checks run in a worktree of the PR's pinned head, an action taken before the upgrade names the shared clone in
its checks, and its next `ledger.sh action heads` stops it — the lane must pass `heads` within the 1800 s window
before any granted command runs, so it never reaches the checks; the person then approves a fresh draft.

### 6️⃣ The two things the plugin cannot ship

`plugin.json` ships **skills, commands, agents, hooks, workflows, and the MCP server**. There is no plugin component for **`rules/`** or **`CLAUDE.md`** — so installing the plugin does *not* give you the framework's global rules (code quality, git workflow, the Iron Laws, security, context management). If you want those to apply everywhere, copy them into `~/.claude/` yourself:

```bash
mkdir -p ~/.claude/rules && cp ~/.claude-framework/.claude/rules/*.md ~/.claude/rules/
# keep your own CLAUDE.md, as the wizard does: move it aside and import it from hefesto's
[ -e ~/.claude/CLAUDE.md ] && mv ~/.claude/CLAUDE.md ~/.claude/CLAUDE.md.mine
cp ~/.claude-framework/.claude/CLAUDE.md ~/.claude/CLAUDE.md
[ -e ~/.claude/CLAUDE.md.mine ] && printf '\n@CLAUDE.md.mine\n' >> ~/.claude/CLAUDE.md
```

(On a re-copy, skip the `mv` when `~/.claude/CLAUDE.md` is a previous hefesto copy, or your `.mine` is overwritten.)

> ⚠️ **These drift.** Nothing keeps them in sync — a `git pull` updates the plugin's components but not your copies. Re-copy them after an upgrade, and read `CHANGELOG.md` to see whether they changed. This is the one genuine gap in the plugin install, and it is a limitation of what a Claude Code plugin can contain, not an oversight.

<details>
<summary><b>Historical: the old dotfiles + stow install</b></summary>

Before 4.4.0 the framework was installed by symlinking a dotfiles package into `~/.claude/` with GNU Stow. **That path is gone.** As of 4.5.0 the plugin payload lives at the repository root, not under `.claude/`, and the dotfiles package no longer carries `agents/`, `commands/`, `hooks/`, or `skills/` — following the old instructions today produces a half-install with none of them.

If you have a legacy stow install, retire it before installing the plugin, or every component registers **twice**:

```bash
cd ~/dotfiles && stow -D claude    # then install the plugin as above
```

Keep `CLAUDE.md` and `rules/` if your dotfiles carry them — as above, the plugin cannot ship those.

</details>

---

### 7️⃣ Running the orchestrator (the multi-session pipeline, Phase 1)

`/hefesto:hef.orchestrate` dispatches **one** board item at a time to a fresh headless worker and then a
separate verifier, through a ledger outside every sandbox: `~/.cache/hefesto/ledger/<key>/<id>.json`, one
folder per board (`<key>` is a hash of the board repository's git common dir; `hooks/ledger.sh dir` prints it).
The design and the evidence behind it are `reports/17-multi-agent-session-orchestration.md`.
For the short path — install, one lane or four, a new or a running project — see [`quickstart.md`](quickstart.md).

1. **Declare the board** in `.claude/project-status.json` (the same file `/hefesto:hef.status` reads;
   `source: tasks-repo` or `github-project` (step 14) is dispatchable) and add the `orchestrate` block:
   `{"tiers": {"implement": "opus", "verify": "fable"}}` — tiers, never model ids; the reviewer tier must
   rank at or above the author's. Spend caps (`usd_cap`, `daily_usd_cap`) are optional; none by default.
2. **Protect `main`**: require a pull request before merging (0 approvals is enough on a solo repo,
   include administrators). No launched session can then push `main`, whatever its prompt says.
   Merge with **merge commits**, not squash or rebase: the `human:merge` gate is cleared by
   `git merge-base --is-ancestor <branch> main`, which a squash- or rebase-merged branch never satisfies.
3. **Set the project up once, then open the orchestrator pane normally**, in the main checkout, on the
   always-on host that holds GitHub access and nothing else: run `bash ~/.claude-framework/hooks/hefesto-setup.sh`
   in a terminal (step 8b), then `claude --name <repo>-orchestrator`, sandbox on. The launcher spawns `claude -p`,
   which a sandboxed shell cannot; setup lists it (with `ledger.sh`, `pr-watch.sh`, `status-board.sh` and `gh`)
   in `sandbox.excludedCommands`, so those run outside the sandbox while the pane keeps its own. Call them as
   the commands write them — a bare command, no `cd`, redirect or `$(…)` — or they stay sandboxed and
   `session-launch.sh` refuses. The workers it starts are sandboxed by the settings it passes them.
4. **Dry-run first**: `/hefesto:hef.orchestrate --stage build --dry-run` prints the exact `claude -p` line for the next
   item and claims nothing. Then `/hefesto:hef.orchestrate` for real: one item, a PR, verdicts in the ledger,
   the entry blocked on `human:merge`.
5. **Watch for blocks**: every session opened in the checkout prints `ledger: <id> blocked_on <kind>`
   at start; `herdr agent wait --until blocked` and `claude agents --json` show the pane. A `human:*`
   block is cleared only by the artifact the human command leaves behind (`/hefesto:hef.clarify`,
   `/hefesto:hef.review`, the merge itself — the branch in the integration branch or, once GitHub deletes it,
   the PR's merge commit there), or — for `human:intake` only — by a person who read the item
   text (`status-board.sh --item <id>`) running
   `hooks/ledger.sh unblock <id> --reviewed-by-human --by <name>`. That clear works from any session,
   and the name and time are recorded on the entry (`.reviewed`). The gate is Claude Code's
   **permission prompt**: never add `--reviewed-by-human` (or a blanket `ledger.sh` rule) to any
   allowlist, so every intake clear is a dialog you answer. Keep the pane in **`default` permission
   mode**: under `dontAsk` every person-only clear is refused; under `auto` and `bypassPermissions`
   hefesto's `ask` rules still show their dialog, but a command no rule matches runs without one (the
   session-start hook says so in every lane, and warns when an intake or a `human:merge` block is open). Never answer "Yes, don't ask again" on a
   `ledger.sh` call in the orchestrator pane either: the saved prefix rule would admit the clear
   silently. The command is refused inside a launched worker. Nothing replaces an intake block, and nothing claims
   an intake-blocked entry: the named clear is the only way out. A worker cannot replace any other
   person's block either.
6. **After you merge**: with a deploy stage running (`/hefesto:hef.orchestrate --stage deploy`), its next pass on
   the item does this for you — it fetches, runs the same `unblock` evidence check and `advance … merged`,
   removes a clean worktree, and launches nothing. Without one: `git fetch --prune origin` (and `git pull --ff-only`), then
   `hooks/ledger.sh unblock <id>` and `hooks/ledger.sh advance <id> merged`. The unblock accepts the
   branch inside the integration branch or, once the branch is deleted, the recorded PR's merge commit
   (read through `gh`, which must say MERGED from that branch); it records that commit as
   `.pr.merge_sha`, which `advance … merged` re-checks. For a squash or rebase merge whose branch still
   exists, pass the merge commit yourself: `hooks/ledger.sh unblock <id> --merge-sha <sha> --reviewed-by-human --by <name>`
   (the orchestrator records one it read with `--by orchestrator` instead, step 8d; refused inside a launched worker). With gh installed the sha is checked against the PR, and a gh that
   cannot read it refuses (fail closed — fix `gh auth status` or retry); without gh it is accepted but
   printed `UNVERIFIED` and recorded as `.pr.merge_unverified`. Remove the worktree with
   `git worktree remove .claude/worktrees/<id>`.
7. **Between the PR and the merge, let the babysitter watch it**: from the checkout of the PR's
   branch, `/hefesto:hef.babysit` (or `/loop 25m /hefesto:hef.babysit <n> --once` while a review is pending). It
   waits on CI inside one helper call — that Bash call runs with the tool timeout raised to
   600 000 ms — fixes a red check inside the PR's own diff, answers pertinent review comments with
   the commit hash, asks you about doubtful ones, and stops at mergeable with the ledger blocked
   on `human:merge`. Under the sandbox, `gh` needs `api.github.com` granted; the push uses the
   remote's transport (ssh on most checkouts), so when the sandbox refuses it the command prints
   the exact `git push origin <branch>` line for you to run with the `!` prefix and ends the
   pass. It never merges, approves, force-pushes, or edits CI configuration — a fix that would
   need any of those becomes a question for you. A PR `behind` or in `conflict` with its base is not
   its fix either: it runs `ledger.sh forward <id> --verdict <v>`, and the item goes back to the build
   stage, whose worker merges the base forward on the same branch (never a rebase) and the verifier
   re-checks it; a two-sided conflict or a red suite comes back to you as a question, and after three
   forwards on one PR the orchestrator asks before another (`--past-cap --by <name>`, a signature).
8. **Running the by-stage layout** ([Pane layouts](#pane-layouts), below): `/hefesto:hef.orchestrate --stage plan` plans the next
   queued item in a fresh session that writes only under `.specify/`; `--stage build` builds it;
   `--stage deploy` runs one babysitter pass on the next PR; `--stage all` runs the three in a row in this
   session, a catch-up. With no `--stage` it is the orchestrator pass. Two settings matter: every role's
   allowlist gets the plugin's own hooks directory appended automatically, so put the **project's
   test command** in `orchestrate.allowed_tools.<role>` (this repository: `Bash(bash tests/smoke.sh*)`
   and `Bash(node --test*)` for `implement` and `verify`) without fear of losing the helpers — but the
   configured list *replaces* the role's default list (only the hooks rule is appended), so copy the
   defaults from `session-launch.sh` and add the test command to them; and every launch is one Bash
   call that can block for many minutes (a deploy pass waits on CI inside the babysitter), so the
   command makes it with the tool timeout raised to 600 000 ms. `orchestrate.panes` maps block
   kinds to your pane names; the session-start line then says whose block it is.
   With a plan lane and a build lane open (the four-lane setup in [`quickstart.md`](quickstart.md); each
   waits for the orchestrator's doorbell), set `orchestrate.plan_first: true`: the build stage then takes
   only planned items (phase `tasks`, or an `implement` retry), never a queued one — except a queued 🐞
   incident fix, which is built without a plan — so a new item cannot be built before it is planned.
   Without it, build also takes queued items, as before.
   Other `orchestrate` keys: `max_builders` (default 1, at most 8) builders at once per repository, beside
   one planner and one deployer (the verifier does not count); `max_fixes` (default 3) the babysitter's fix
   budget per PR; `merge_by` — `person` (the default: you merge on GitHub), `lane` (the orchestrator drafts a
   merge action for the deploy lane, approved by you as a form) or `auto` (the deploy stage merges a green PR into
   the integration branch itself, through `ledger.sh automerge`, once you granted it: `ledger.sh merge-auto preview`
   shows what a grant pins — per eligible repo its path, `origin` and integration branch, the merge checks, and
   `check_tree` (the checks run in a worktree of the PR's pinned head; a grant from before that no longer matches —
   re-grant once) — and
   `ledger.sh merge-auto grant --sha <12> --reviewed-by-human --by <name>` records it outside every sandbox; any
   pinned value that changes makes `ledger.sh merge-by` resolve `person` again until you re-grant, and
   `ledger.sh merge-auto revoke --reviewed-by-human --by <name>` turns it off; `main`/`master`,
   an environment or a protected integration branch is never eligible — on a board that feeds several repos such a
   repo is listed under `person` with its reason and its PRs stay yours to merge (`ledger.sh merge-by --entry <id>`
   says which way an entry goes), and the preview refuses only when no repo is eligible; any other value is
   refused, and stops the launch); every PR waiting on you is asked in one merge form per pass; `merge.checks`, the commands a lane merge
   or an auto-merge runs first (`{repo_path}` and `{base}` placeholders; `{repo_path}` is a temporary worktree of the
   PR at its pinned head, never the shared clone, so a lane merge check must name it — a request with one that does
   not is refused; split on whitespace and run without a
   shell — under `auto` outside the sandbox, in that worktree, so a check's program must be a bare name on PATH or
   an absolute path, as written, in hefesto's hooks folder or a system bin folder; a shell or interpreter (`sh`,
   `env`, `python` …) is refused by name wherever it lives, as are tabs and a leading blank; a bare `npm`/`make`
   reads the PR's own files, as does a lane check whose program was added with `--unsandboxed-command`); `decider`, the name your decisions are recorded with (setup writes it from `git config user.name` when
   absent, never over yours; the orchestrator then never asks your name); `deploy.recipes.<env>` and `deploy.trains.<name>`, the
   deploy and release-train scopes a request is built from (8c); `plan_review_rounds` (default 5, an integer
   from 1 to 20) the plan-review rounds the planner works through on its own before it asks you — a product or
   design question still stops it on the round it appears;
   `build_review_rounds` (default 1, an integer from 0 to 5) the self-review rounds one build run makes before its
   pull request, a rework and a merge forward included — it fixes what a round reproduced and opens the pull request
   even with a blocker still open, named in its summary; `0` leaves the code review to the verify stage;
   `verify_rounds` (default 3, an integer from 0 to 10)
   the rework rounds a verify FAIL gets on its own — the item goes back to the builder with a hashed brief of the
   failed gates' findings (`ledger.sh rework`), and past the cap one `verdict` block whose findings
   `ledger.sh questions <id>` shows, with **Another round** (`--past-cap --by <name>`, a signature) · **Re-verify** ·
   **Later**; `0` blocks every FAIL as before. A disputed finding comes to you as a question; your answer is the
   ruling the next rework and verify runs are handed, and a ruled verify never merges under `merge_by: auto`.

8b. **RFCs, plan approval and the lanes** (lanes v2; [`quickstart.md`](quickstart.md) steps 5–8). An
   item names its RFC with a line `rfc: docs/rfcs/<ID>.md` (folder: `orchestrate.rfc_dir`); the plan stage
   hands the RFC to the planner as comment-stripped, delimited data, pins its path and sha256 on the entry,
   and the planner specs from it, citing it. With `orchestrate.plan_review: "human"` (`"agent"` = the
   reviewer's verdict suffices; anything else is refused) a finished plan stops at phase `plan-review` on
   `human:plan-approval`: only `ledger.sh unblock <id> --reviewed-by-human --by <name>` clears it (refused in a
   launched worker; recorded with the RFC's hash), nothing replaces that block, and leaving `plan-review`
   needs the approval on record. Every plan-review round is logged in `plan-review.md` beside `plan.md` (round,
   verdict, whether it needs a decision, a `required:` and an `optional:` line listing the numbered changes —
   `[OPTIONAL]` ones optional, every unmarked one required — and the reviewer's suggested changes); a round needs a
   decision only for a change that begins with `[DECISION]`, never one that quotes it mid-line; a `human:plan-review` question
   carries its round index and open findings, and your answer or revision notes restart the round count. An RFC that changes after approval stops the build and re-blocks the item
   until a person aligns the plan, re-pins (`ledger.sh record <id> --rfc --by orchestrator`, delegated, step 8d) and approves again. Set the
   project up once with `hooks/hefesto-setup.sh` (`--lanes` for four lanes), in a terminal. It writes
   `.claude/settings.local.json`:
   - hefesto's helper allowlist;
   - a person's decisions in `ask` (`drop`, `fold`, `supersede`, `reopen`, the grants, and the `--reviewed-by-human`
     form of `approve`, `unblock`, `record`, `answer`, `revise`, `op close|drop`, `release`, …), while the
     `--by orchestrator` form of the delegable ones is allowed (step 8d);
   - outside the sandbox (`sandbox.excludedCommands`): the launcher, `ledger.sh` (hefesto 9 keeps the ledger outside
     the project), `pr-watch.sh` and `status-board.sh` (they call the GitHub API) and `gh` (so a merge is decided by
     the permission rules, never by the sandbox). Only gh's read
     forms and `gh pr create` are allowed; `gh pr merge`, `gh pr review` and `gh api` need an approved action
     (with `--lanes`) or your dialog (a single lane);
   - `Edit` denied on hefesto's own state (`~/.cache/hefesto/{ledger,approvals,sessions}`);
   - the sandbox on (`enabled`, `failIfUnavailable`), and sandboxed commands running without a dialog
     (`--strict` keeps 8.0's every-command-asks);
   - the trusted project folder, the context gauge;
   - with `--lanes`: `crossSessionInbound: "accept"`, `HEFESTO_LANES` and the lane map (`HEFESTO_LANE_MAP`, from
     `orchestrate.lanes`, `orchestrate.lane_prefix` or the folder name), and the build lanes' repo lists
     (`HEFESTO_LANE_REPOS`). `orchestrate.lanes.build` is a name, a list of up to 8 names, or a map of up to 8
     names to the repositories each one builds — `{"proj-builder": ["app"], "proj-ops": ["ops"]}` — on an external
     board; a repository in no list goes to every build lane. The lanes read the pinned copy, never the config:
     run the setup again after editing the names or the lists (`--check` reports a change since setup).

   **The forge, for the workers.** `hefesto-setup.sh` also sets the HTTPS push rewrite and the forge's hosts, for the
   project and each repository of an external board's `repos` map — a terminal is the one place outside the sandbox
   that can:
   - `orchestrate.allowed_domains` in the board config gets the forge's hosts (`github.com` → `"github.com",
     "api.github.com"`; `gitlab.com`, `codeberg.org` or a self-hosted forge → that host) — only when the key is
     absent: a list you wrote is never touched (setup names the forge hosts it lacks), and a board config that is
     not in `jq .` form is left byte-identical with the exact snippet printed. The board config is tracked: setup
     says it changed it, and you commit it. A remote on an IP address, `localhost` or an internal name is refused.
   - an SSH remote (`git@<host>:…` or `ssh://git@<host>/…`) gets `url."https://<host>/".pushInsteadOf <prefix>` in
     the repository's own config, so a worker's push goes over HTTPS (the sandbox proxy carries nothing else); setup
     prints `gh auth setup-git` when no credential helper applies to `https://<host>/`. An `ssh://` remote with a
     port, or a user other than `git`, is noted and left for you. `--remove` unsets only the rewrites setup added.
   - a zero-byte `.git/config.lock` older than a minute — what a sandboxed `git config` leaves, since the sandbox
     mounts `/dev/null` over it — stops a due rewrite before anything is written, with the `rm` to run.
     `hefesto-setup.sh --check` reports such a lock inside its one `setup: missing …` line; the lock check needs an
     unsandboxed caller (a terminal, or the session-start hook) — a sandboxed shell cannot see the lock.

   A worker that stops on infrastructure (`git push` refused, a host denied, no credential helper) reports a cause
   from a closed list; the launcher turns it into a `stall` whose reason is one fix line from hefesto's own table
   (never the worker's words), shown once as **Your move** in the orchestrator's brief — not asked as a form. Run the
   fix in a terminal and say "retry".

   A run that a usage limit or a rate limit stopped is such a `stall` too (cause `usage-limit`), recorded by the launcher
   itself. Its reason names the model tier and the reset time, when the message gives one, and the two ways out: wait for
   the reset and say "retry", or, when the limit is that tier's own, set `orchestrate.tiers.<stage>` to another tier and
   say "retry". The run does not count as a failed attempt; what it had spent does count. Another tier for `verify` may not rank below `orchestrate.tiers.implement`:
   the launcher refuses a reviewer weaker than the author.

   Each run and each verdict records its tier (`ledger.sh show <id>`). For `verify` and `review` that is the
   `code-reviewer` agent's: the tier the worker reports it fell back to, else the one the agent is pinned to. The report is
   not checked. When the latest review ran on the tier the change was built on, the merge form, `ledger.sh show` and
   `ledger.sh decisions` say "reviewer not independent" and name the tier. This informs you and blocks nothing: with
   `merge_by: auto` the merge goes through and its event records the sentence.

   Each run also records the checks it did not run, on the commit it worked on. There are seven: `tests`, `lint`,
   `complexity`, `secrets`, `mutants`, `coverage` and `graph`. Two sources say so: the worker's report (`not_run` in its
   outcome) and Claude Code's own list of the calls it was refused (`permission_denials` in the result), which outweighs the
   report. Of a refused call the ledger keeps the tool's name and the checks its command belongs to, and no word of the
   command. When no run of the current commit ran a check, the merge form, `ledger.sh show` and `ledger.sh decisions` say so:
   "not run on head 5f3c0a9b1c2d: tests (refused), lint (reported)". A later run of the same commit that ran the check clears
   it, and so does `orchestrate.tests` for `tests`. The sentence blocks nothing, an automatic merge neither: its event records
   it. A report is the worker's word: nothing proves that a check it does not name was run.

   Its other flags: `--check` (read-only: `setup: ok`, or what is missing; exit 1), `--print` (show the merged file,
   write nothing), `--remove` (take out every entry it wrote, for any version), `--keep-statusline` (never touch
   `statusLine`), `--strict`, and the command lists below (`--allow-command`, `--unsandboxed-command`,
   `--forget-commands`). Run it again after every hefesto update: its rules name each installed version's folder.

   Lanes open with `claude --name <a name in the map>`; the name is the lane, and a session whose name is not in the
   map is no lane. In the orchestrator, `/hefesto:hef.orchestrate` asks every decision as a form and rings the stage lanes;
   `/hefesto:hef.ship` starts new work. `context.compact_at` sets each lane's compaction nudge; `context.gauge_rows: true` adds the
   run and decision rows under the status line (off by default).
   **What a background worker can reach.** Its sandbox writes only its worktree and a cache of its own
   (`~/.cache/hefesto/worker-cache/<repo>`, which `XDG_CACHE_HOME`, `GOCACHE` and npm's cache point at — never
   your own `~/.cache/go-build`, which your unsandboxed builds share). Go's module cache (`~/go/pkg/mod`) stays
   read-only: modules already there work, a task that adds one cannot download it. The network: only
   `orchestrate.allowed_domains` (public hostnames). A worker cannot push over SSH (the sandbox proxy carries
   HTTPS only); `hefesto-setup.sh` writes the forge's hosts there and the HTTPS push rewrite into the repository
   (above, "The forge, for the workers") — pushes then go over HTTPS with the `gh` credential helper. Add any other
   host a build needs (a package registry) to the list yourself.

   **Which variables of your shell a background worker gets.** Only the names below; the same list holds for the
   `orchestrate.tests` command. Everything else in the shell that launched it is withheld, so a deploy token there does
   not reach a session that reads untrusted text. `*` ends a prefix.

   <!-- worker-env:begin -->
   | For | Names |
   |-----|-------|
   | The system | `HOME` `PATH` `PWD` `USER` `LOGNAME` `SHELL` `TERM` `TZ` `LANG` `LANGUAGE` `LC_*` `TMPDIR` `TMP` `TEMP` |
   | Stored logins (gh, the CLI) | `XDG_CONFIG_HOME` `XDG_DATA_HOME` `XDG_STATE_HOME` `XDG_RUNTIME_DIR` `DBUS_SESSION_BUS_ADDRESS` |
   | The network | `HTTP_PROXY` `HTTPS_PROXY` `ALL_PROXY` `NO_PROXY` `http_proxy` `https_proxy` `all_proxy` `no_proxy` `NODE_EXTRA_CA_CERTS` `SSL_CERT_FILE` `SSL_CERT_DIR` |
   | Claude Code's login and settings | `ANTHROPIC_*` `CLAUDE_CODE_*` `CLAUDE_CONFIG_DIR` `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE` `CLAUDE_STREAM_IDLE_TIMEOUT_MS` `API_TIMEOUT_MS` `API_FORCE_IDLE_TIMEOUT` `BASH_DEFAULT_TIMEOUT_MS` `BASH_MAX_TIMEOUT_MS` `BASH_MAX_OUTPUT_LENGTH` `MAX_THINKING_TOKENS` `MAX_MCP_OUTPUT_TOKENS` `MAX_STRUCTURED_OUTPUT_RETRIES` `MCP_TIMEOUT` `MCP_TOOL_TIMEOUT` `MCP_CONNECT_TIMEOUT_MS` `MCP_CONNECTION_NONBLOCKING` `DISABLE_TELEMETRY` `DISABLE_ERROR_REPORTING` `DISABLE_AUTOUPDATER` `DISABLE_UPDATES` `DISABLE_AUTO_COMPACT` `DISABLE_COMPACT` `DISABLE_GROWTHBOOK` `DISABLE_INTERLEAVED_THINKING` `DISABLE_PROMPT_CACHING` `DISABLE_PROMPT_CACHING_FABLE` `DISABLE_PROMPT_CACHING_OPUS` `DISABLE_PROMPT_CACHING_SONNET` `DISABLE_PROMPT_CACHING_HAIKU` `ENABLE_PROMPT_CACHING_1H` `ENABLE_PROMPT_CACHING_1H_BEDROCK` `FORCE_PROMPT_CACHING_5M` `ENABLE_TOOL_SEARCH` `ENABLE_CLAUDEAI_MCP_SERVERS` `DO_NOT_TRACK` `USE_BUILTIN_RIPGREP` `SLASH_COMMAND_TOOL_CHAR_BUDGET` |
   | git configuration | `GIT_CONFIG_COUNT` `GIT_CONFIG_KEY_*` `GIT_CONFIG_VALUE_*` |
   | hefesto | `HEFESTO_WORKER` `HEFESTO_BOARD_TOP` `HEFESTO_TRUSTED_TOP` `HEFESTO_TRUSTED_BOARD` `HEFESTO_LANES` `HEFESTO_LANE_MAP` `HEFESTO_LANE_REPOS` `HEFESTO_LANE_CACHE` `HEFESTO_GH_BIN` |
   <!-- worker-env:end -->

   - **AWS.** `AWS_*` passes only when `CLAUDE_CODE_USE_BEDROCK`, `CLAUDE_CODE_USE_MANTLE` or
     `CLAUDE_CODE_USE_ANTHROPIC_AWS` is on (not empty, `0` or `false`), in the shell or in the `env` block of the
     `settings.json` in Claude Code's config folder.
   - **To pass one more variable**, list its name in the board config, `.claude/project-status.json`:
     `"orchestrate": {"worker_env": ["GH_TOKEN", "JAVA_HOME"]}`. Names only: no value, no pattern. A list of another shape
     refuses the launch. The launch log names what the list passed, marks a name that looks like a secret, and names what
     it withheld.
   - **You need to** when your only `gh` login is `GH_TOKEN` or `GITHUB_TOKEN` (a login stored by `gh auth login` keeps
     working), when git needs `SSH_AUTH_SOCK`, when a build needs a toolchain variable (`JAVA_HOME`, `GOPATH`), and on
     Vertex or Foundry, for the credentials that login reads outside the prefixes above.
   - **Never passed, listed or not:** `HEFESTO_LAUNCHER`, `HEFESTO_RUN_DETACHED`, `HEFESTO_VERIFIED_IN`,
     `HEFESTO_LEDGER_DIR`, and what describes the session that launched the worker: `CLAUDE_CODE_SESSION_ID`,
     `CLAUDE_CODE_MESSAGING_TOKEN`, `CLAUDE_CODE_MESSAGING_SOCKET`, `CLAUDE_CODE_CHILD_SESSION`,
     `CLAUDE_CODE_CHILD_NOTES_DIR`, `CLAUDE_CODE_SESSION_ATTENDED`, nor hefesto's
     bypass switches `CLAUDE_SKIP_VERIFY_GATE` and `CLAUDE_ALLOW_DESTRUCTIVE`. Listing one, or `HEFESTO_WORKER`, refuses the launch.
   - **What this does not cover.** A variable in the `env` block of a Claude Code settings file still reaches every
     worker: its CLI reads that file itself. `GIT_CONFIG_VALUE_*` passes and can hold a credential (an
     `http.extraHeader`). `XDG_CACHE_HOME`, `GOCACHE` and `npm_config_cache` are always the launcher's own, and a listed
     name the launcher also uses for itself (`NAME`, `BRANCH`, `CONFIG`, `TOP`) carries the launcher's value, not yours. The
     line a `--dry-run` prints does not show what is withheld: pasted into a terminal, it runs with that terminal's whole
     environment. A worker can still read files your user can read, such as `~/.aws`.

   **What a worker reaches of the forge, and what fences it.** The lanes keep `api.github.com` in
   `sandbox.network.deniedDomains` (they run `gh` unsandboxed, under the permission rules), and **that deny reaches
   the workers too, by design** (owner's decision, 2026-11-14): a worker reaches the API only through `gh`, which runs
   outside the sandbox under the rules, never through `curl` or another command inside it. Live check (HEF-22,
   2026-11-14, a launched worker): a sandboxed `git ls-remote https://api.github.com/…` was refused ("host is on the
   deny list"), `git ls-remote https://github.com/<o>/<r>` was reached, and `gh pr view` reached the API. So
   `github.com` carries the push, `gh` carries the PR, and `api.github.com` in `allowed_domains` does not open the API
   to a worker's sandboxed commands. What
   fences a worker is not only the network: its tool allowlist (the default `allowed_tools.implement` — file tools, `Bash(git *)`,
   `Bash(gh pr create *)`, `Bash(gh pr view *)` — with every other command denied; it fences tools, not code:
   `git` can run a shell), lane-guard (it denies any command naming `gh` that is not a read or PR-opening form) and
   the ledger (a worker cannot clear a stall or a person's block). A merge on GitHub is stopped by **branch
   protection** — the same thing that stops a worker's `git push origin HEAD:main`. Protect the integration branch.
   **Widening `orchestrate.allowed_tools.implement`** (say, with `Bash(curl *)`) widens what reaches the forge's API
   through an unsandboxed or allowed tool.

8c. **Lane actions, and what protects them** (hefesto 9; [`quickstart.md`](quickstart.md), "Lane actions"). Any
   action a stage lane carries out for you — a merge with its head SHA, a release cut, a deploy, a backfill, a
   server command — is a **request** the orchestrator writes (`ledger.sh request <id> --to <lane> --scope-file <f>`;
   `ledger.sh op new` for one that belongs to no item):
   - the steps;
   - the heads as full SHAs;
   - the stop checks;
   - what is not covered;
   - whether it is irreversible;
   - the exact commands it needs.

   You answer it as a form in the orchestrator. **Approve** runs `ledger.sh approve <aid> --sha <s> --to <lane>
   --title <t> --reviewed-by-human --by <name>` behind its permission dialog there, naming the hash, the lane and the
   title. An action whose every command is a read, a test, a granted reversible pattern or a granted channel is
   approved `--by orchestrator` with no form, under your autonomy grant (step 8d). The lane then takes it, checks the heads live, follows the steps,
   and records done or stopped-at-step-N. While the action is open, its commands run without a dialog in the lane's
   pane (`hooks/lane-guard.sh`). One approval, one use; a changed scope or head stops the lane and comes back as a
   new form. Directives (`ledger.sh direct`) route a precise instruction to a lane inside an item's scope; they
   approve nothing.

   The trust model:
   - **The approval store, the ledger and the session records** live in `~/.cache/hefesto/`, outside every
     sandbox's write set. Only hefesto's helpers write them; file edits there are denied, through a symlink too.
   - **The lane** is the session's name, recorded by the session-start hook outside the sandbox.
   - **A person's decision is recorded only from the orchestrator lane**: lane-guard and `ledger.sh` both check.
   - **A command hefesto runs outside the sandbox** must be one plain word list: no pipe, redirect or chain. A command
     that merely names one (`echo gh`, `grep -rn gh docs/`) is refused too, on purpose: use the Grep tool to search.
   - **A command that stays inside the sandbox runs without approval.** The sandbox's network allowlist is part of the
     trust model: keep it to what the lanes need.
   - **Hefesto's hooks that run a project's own commands** (tests after an edit, the formatter, the task-completion
     gate, the commit gate's linters) stand down in a `--lanes` project, and in a launched worker's session
     (`HEFESTO_WORKER`, pinned in the worker's `--settings`). A hook runs outside the sandbox, so those would be a
     way out of it.
   - **The lanes' build cache** (#162). The sandbox makes `~/.cache/go-build`, the npm cache and the like read-only,
     so a lane builds through `hooks/lane-build.sh <command>`, which points those caches at
     `~/.cache/hefesto/lane-cache/<repo key>/` (in the sandbox's `allowWrite`) for that one command:
     - it refuses unless it runs inside the sandbox: a write into `~/.cache/hefesto/lane-cache-probe/`, never in
       `allowWrite`, must fail;
     - setup never sets a cache variable in the settings `env`, because that reaches hooks and approved unsandboxed
       actions too, and an unsandboxed build would link what a sandboxed lane planted;
     - nothing that runs outside the sandbox may name the wrapper or the cache: lane-guard denies it, `request` and
       `--unsandboxed-command` refuse it, and no allow rule names the wrapper (under `--strict` every wrapper call
       asks);
     - launched workers keep their own cache (#126): they run in linked worktrees, which carry no
       `.claude/settings.local.json`, so they have neither `HEFESTO_LANE_CACHE` nor the lane cache in `allowWrite`.
       `--remove` leaves the folder and says where it is.
   - **In auto mode** a command no rule matches is the classifier's call, with no dialog; every lane says so at start.
   - **In a `--lanes` project, a `gh` command that writes to GitHub runs only as an approved action.** lane-guard
     denies `gh pr merge`, `gh api`, `gh release create` and every other form that is not a read (`gh pr view`, `list`,
     `checks`, `diff`, `gh run view`, …) or `gh pr create`, in every permission mode. In auto mode a command no rule
     matches is otherwise the classifier's call.
   - **The GitHub API is denied to the sandbox** (`sandbox.network.deniedDomains`). Only the unsandboxed `gh` and
     `pr-watch.sh` reach it, each called as one plain command and decided by the permission rules. `git push` over
     HTTPS (github.com) still works.
   - **Your own command lists** are typed on setup's command line, never read from a file a lane can write. Setup
     keeps them in `settings.local.json`; a later run keeps them, and `--forget-commands` drops them:
     - `--allow-command "<pattern>"` adds an allow rule (for `gh`, only its view, list, checks and diff forms);
     - `--unsandboxed-command "<absolute path …>"` runs a command outside the sandbox, e.g. `/usr/bin/ssh
       debian@vm-apps *` for the steps an approved scope needs. Each still needs the grant or your dialog.

     A shell or interpreter (by basename: `/bin/sh` too), a wrapper, `-c`/`-e` or a shell operator is refused.

   **Interactive lanes** (`orchestrate.lane_mode`: `"worker"`, the default, or `"interactive"`, for all stages or per
   stage `{plan, build, deploy}`). A stage lane takes its item with `session-launch.sh <role> <id> --prepare --lane
   <its name>`. That makes every check a launch makes, claims the item for the lane (no lease: it ends with
   `--finish`, or `ledger.sh release` by a person) and makes the worktree and the prompt. The lane then does the stage
   with the `/hefesto:hef.*` commands in its own conversation. `--finish --lane <name> --outcome-file <f>` checks its outcome
   against the role's schema and records it exactly as a background run's ($0, `note: in-lane`). An interactive build
   verifies through `/hefesto:hef.verify` and `/hefesto:hef.review`, whose reviewers run in a fresh context; their verdicts are
   recorded as `<lane>:code-reviewer`. That name is the lane's claim, not proof: keep `"build": "worker"` when you
   want the separate verifier session. On an external board the lanes work in the code repos' worktrees, which
   `setup --lanes` grants as `additionalDirectories`.

   **The ledger moved.** Hefesto 9 keeps it in `~/.cache/hefesto/ledger/<key>`. The first `ledger.sh` call that can
   write there moves an 8.x ledger itself:
   - once, under a lock, only while no 8.x run renews a lease;
   - it leaves `.git/hefesto/MOVED` and keeps the old folder, renamed.

   A sandboxed session without setup cannot write there: run `hefesto-setup.sh` before the first `/hefesto:hef.orchestrate`
   or `/hefesto:hef.ship`. `run-follow.sh` shows nothing for runs started before the upgrade.

8d. **Who decides** (HEF-61, `orchestrate.autonomy`; `hooks/ledger-autonomy.sh`). You decide four kinds, and the
   orchestrator decides the rest:
   - **kind 1** architecture and security choices; **kind 2** task kind and priority; **kind 3** promotions (to an
     environment branch, the final branch, `main`/`master` or a protected one); **kind 4** dangerous steps
     (irreversible, a deletion, anything the ledger cannot place). `orchestrate.autonomy.kinds_add`
     (`[{"name": "billing", "match": ["<command pattern>"]}]`) adds kinds you want asked; the four cannot be removed.
   - **Two decider forms.** Every delegable verb takes exactly one: `--reviewed-by-human --by <name>
     [--decision-kind <1-4|name>]` (yours; its ask rule shows a dialog) or `--by orchestrator` (delegated; allowed,
     with no dialog, and classified by the ledger before it writes). Neither, both, a name without
     `--reviewed-by-human`, or `orchestrator` as a person's name is refused, and so is any decision outside the
     orchestrator lane. The records carry `by`, `decider`, and `autonomy_class` or `decision_kind`.
   - **Person-only**, `--by orchestrator` refused: `drop <id> --reason-file <f>`, `fold <id> --into <id2> --reason-file
     <f>`, `supersede <id> --with <id2> --reason-file <f>` and `reopen <id> --reason-file <f>`, each with
     `--reviewed-by-human --by <name>`; `record --body-file|--body-from-board|--item-kind|--repo`; the plan approval and the
     intake clear; `forward|rework --past-cap`; `merge-auto grant|revoke` and `autonomy grant|revoke`.
   - **The grant.** Config alone delegates nothing. `ledger.sh autonomy preview` prints what a grant pins, with its
     sha256: the kinds, `hosts`, the `reversible` and `channels` command patterns, `read_paths`, the fixed reads and
     tests tables (so a plugin upgrade that widens either needs a new grant), each board repo's branch model
     (`final`, `environments`, `protected`) and its `sandbox.excludedCommands` programs. The orchestrator shows it to
     you as one kind 1 form; **Turn on** runs `ledger.sh autonomy grant --sha <first 12+ of the sha256>
     --reviewed-by-human --by <name>`. A change to any pinned value makes it stale and every `--by orchestrator` is
     refused until you grant again; `ledger.sh autonomy revoke --reviewed-by-human --by <name>` turns it off;
     `autonomy show` prints it. Example config:
     `"autonomy": {"hosts": ["app1"], "read_paths": ["/var/log/app"], "reversible": ["make deploy-preview"], "channels": []}`.
   - **What is delegated** (`ledger.sh autonomy classify <subcommand> <args…>` prints `delegable:<class>` or
     `kind <n> — <why>`): `unblock <id> --merge-sha <sha>` (`merge-record`; the merge evidence check stays the
     gate), `record <id> --rfc` (`rfc`), `revise` (`rework`), `op close|drop` on an op the orchestrator opened
     (`owned-op`), `answer` when every planner question is tagged `{kind: none}` (`answer`), and `approve` when
     every command of the scope is a `read`, a `test`, a granted `reversible` pattern or a granted `channel`.
     A train or merge scope, or a command that names the final branch, an environment, `main`/`master` or a
     protected branch, is kind 3; an irreversible scope or a command outside those tables is kind 4.
     **The plan-review cap answer** (`plan-cap`, HEF-84): a `human:plan-review` block at the review's round cap whose
     last round asked for no decision, answered with exactly one of two fixed texts, never other text:
     `apply the last round's changes and approve` (`apply-and-approve`), or
     `approve the revision as it stands` (`approve-as-is`, only when every required change is already in `plan.md`). The answer row records the answer's id and the
     round it relied on (`cap_round`: segment, round, cap, the log's sha256); the planner then applies the round's
     changes (for `apply-and-approve`), appends `## Reviewed <date> — approved at the plan-review cap by the
     orchestrator (round N)` and goes on to the tasks, with no further review round. `plan_review: "human"` still asks
     your plan approval, and the merge form shows the cap approval. Under `merge_by: auto` there is no merge form:
     the cap approval is then in the entry's `answers[]` row (`ledger.sh show <id>`) and in the orchestrator's brief.
     The grant pins this delegation (`plan_cap` in the preview), so a grant signed before it is stale once: the
     orchestrator asks the grant form again.
   - **What stays yours** at the plan-review cap: a plan whose last round asked for a decision (`decision: yes`,
     `NEEDS_DISCUSSION`, or a `[DECISION]` in its findings); every plan of a `vulnerability` or `incident` item;
     every capped plan whose question or `spec.md` carries a `NEEDS CLARIFICATION` marker, a `[DECISION]` or a
     `{kind: …}` tag other than `none`; and a block that is not the cap's (below the cap, a `person review` segment,
     a builder's block).
   - **HEF-28's standing read-only grants are this.** A read is a row of the fixed table, with its own options only:
     `journalctl`, `systemctl status`, `docker ps|logs`, `docker inspect --format` with a fixed literal, `kubectl
     get|describe` with `-n`, `-o`, `-l` only (never a secret), `curl -I` to a granted host, `dig` of a
     granted host, `cat` of a path under a granted `read_paths` prefix (never a secret file name), `ps`, `df`, `free`,
     `git status|log` — locally, or behind `ssh <granted host>`. Tests are a fixed list under each entry's grammar
     (`make test`, `npm test`, `pytest`, `go test`, `cargo test`, `terraform plan`, `ansible-playbook --check`,
     `kubectl apply --dry-run=…`, `kubectl diff`). A program in `sandbox.excludedCommands` is never delegated, except
     `ssh` to a granted host.
   - **Granted `reversible` and `channels` commands are exact**: no `*` at all — list each command once, as it will
     run (`ssh app1 systemctl restart api`); a delegated command matches one only when the two are equal word for word,
     and a pattern with a `*` is refused at preview. A command that starts with a program running another one (`sudo`,
     `nice`, `env`, `timeout`, `xargs`, `nohup` …), also behind `ssh <host>`, is kind 4 whatever the grant lists. `ssh`
     and `curl` inside a granted command reach granted hosts only — a loopback, link-local or metadata address
     (`localhost`, `127.0.0.1`, `169.254.169.254`) is kind 4 unless `hosts` names it. Every option of `docker`,
     `kubectl`, `systemctl`, `journalctl`, `curl`, `dig` and `git` in such a command must be on that program's
     allowlist (`kubectl`: `-n`, `-o`, `-l` and their long forms); anything else is kind 4. A `kinds_add` pattern is
     matched against the whole command and against the remote command behind `ssh <host>`.
   - **A delegated scope is exact and plain**: words joined by single spaces, each made of `A-Z a-z 0-9 _ . / : = @
     % + , -` — no quotes, no `*`, no `~`, `$`, `;`, `|`, `&`, `<`, `>`, tab or second space. Anything else is
     kind 4 and asked.

9. **Hand-run items, the board and escalation** (all optional): a person who ran an item by hand runs
   `hooks/ledger.sh handoff <id> --pr <url>` on its branch — one call instead of four. Set
   `orchestrate.publish: true` and every orchestrator pass writes the item's state as the first token
   of its board heading (⏸ waits on a person, ⛔ blocked otherwise, 📐 planning, 🔨 building, 🔀 PR, ✅
   merged); add those glyphs to the board's `states` map so `/hefesto:hef.status` labels them, and override
   them with `orchestrate.publish_markers`. Set `orchestrate.escalate_after_hours: <n>` and a `human:*`
   block older than `<n>` hours is sent once, as one line, to the session that owns it
   (`orchestrate.pane_sessions.<pane>`, default `<name>-<pane>`, where `<name>` is `name` in the config,
   else the board's folder name). That receiving pane must accept
   cross-session messages (`crossSessionInbound: accept` in its settings, with `isolatePeerMachines:
   true`), or every pointer fails and is retried next pass; no other pane needs inbound. Escalation is
   opt-in because report 17 asked for it only once Phase 1 showed blocks waiting too long — no such
   baseline has been measured yet.
10. **Incidents and vulnerabilities on the board**: put 🐞 before an item's id for an incident fix, 🛡 for
    a vulnerability (`## 🐞 HEF-21 — login fails after refresh`; `kinds` in the config maps your own
    glyphs to `feature`, `incident` or `vulnerability`, never to a publish marker). The glyph must come
    before the id — one after it is title text — and 🛡 and 🛡️ (with or without the emoji variation
    selector) are the same glyph. The orchestrator records the kind; the worker is told to write a regression test that
    cites the id first (incident) or to re-scan before the PR (vulnerability); the verifier must
    report that gate, and a missing or SKIPPED one blocks the entry on `verdict`. `/hefesto:hef.status` reads
    a heading's first token as its sub-state, so add the kind glyphs to `states` if you want them
    labelled.
    - **Labels and subjects for a UI** (optional, HEF-73; read by `status-board.sh --json`, see
      [`hooks.md`](hooks.md#the-read-contract-json-for-a-ui)). A `kinds` value may also be `{"kind", "label"}`; the label
      is the item's category, and a plain kind is its own label. `subjects` groups the items:

      ```json
      { "kinds": { "🐞": "incident", "🏗": { "kind": "feature", "label": "Infrastructure" } },
        "subjects": [
          { "id": "operations", "label": "Operations", "rank": 1, "match": { "category": ["Infrastructure"] },
            "sub": [ { "id": "backend-ops", "label": "Backend", "match": { "category": ["Infrastructure"], "app": ["backend"] } } ] },
          { "id": "speed", "label": "Performance", "rank": 3, "match": { "id": ["PERF-*", "*-PERF-*"] } },
          { "id": "safety", "label": "Safety", "rank": 2, "match": { "kind": ["incident", "vulnerability"] } } ] }
      ```

      `match` takes lists under `category` (labels), `kind`, `repo`, `app` and `id`, and every key given must hold. An `id` entry is a
      pattern for the whole id, in which `*` stands for any text (`PERF-*`, `*-BACKUP-*`); letters count as written. Subjects are
      tried in order, each one's `sub` before itself, and the first that holds places the item. Ids are `a-z`, `0-9` and
      `-`, each used once. `rank` is a whole number from 1, and a sub without one takes its parent's.
    - **Body lines of an item**: `subject: <id>` or `subject: <id>/<sub>` places it by hand, before any rule;
      `size: S|M|L|XL` gives its size.
    - **Old claims** (optional, HEF-91): `orchestrate.stale_claim_minutes`, a whole number of minutes (default 60), is the
      age at which `ledger.sh lanes --json` marks what a lane holds as `stale`. It releases nothing. Run `hefesto-setup.sh`
      again after the upgrade, so that `ledger.sh runs` and `ledger.sh watch` need no dialog.
11. **Providers: other vendors as arena readers and as a second opinion** (optional, HEF-13). Declare
    the model access you already have in `.claude/project-status.json`:

    ```json
    {
      "providers": {
        "codex":  {"via": "codex"},
        "gemini": {"via": "gemini", "model": "<your gemini model>"},
        "bedrock_llama": {"via": "aws", "model": "<your Bedrock model id>", "region": "us-east-1", "max_tokens": 4096}
      }
    }
    ```

    (`providers` is a top-level key in `.claude/project-status.json`, beside `orchestrate`.)

    Names are `[a-z0-9_]+` (they become Arena columns) and may not be a Claude tier (`sonnet`, `opus`,
    `fable`, `haiku`). `model` and `region` must look like ids (no leading `-`, no `://`: the AWS CLI
    would read a `file://` value from disk), and `max_tokens` must be a positive integer. `via` is one of four runners, each the CLI's own
    non-interactive mode, detected with `command -v`, never installed by hefesto: `claude` (`claude -p
    --permission-mode plan`), `codex` (`codex exec --sandbox read-only`), `gemini` (`gemini -p`, with no
    approval flags; its headless mode has no read-only switch), `aws` (`aws bedrock-runtime converse`).
    **Authentication is each CLI's own**: hefesto reads, stores and passes no key. A concrete model id
    belongs here, in your config, never in the framework's files. Then `hooks/arena-run.sh --check`
    prints one line per provider (`ok`, `missing (<install hint>)`, `ok (second-opinion only)` for
    `aws`).

    They are used in two places only: `/hefesto:hef.plan --arena K --via <p,…>` gives up to K−1 arena slots
    to providers (one `truth-scout` is always kept), and `/hefesto:hef.review --second-opinion <p>` relays
    another vendor's reading under "Second opinion (<p>) — not the gate". It never writes
    `## Reviewed`, and a foreign model is never the verifier of record. `aws` is a message API that
    cannot read the repository, so it is second-opinion only. **Sending the spec, the plan or the diff
    to a provider is egress to that vendor:** `arena-run.sh` runs only from an unsandboxed pane. It
    refuses inside a launched worker (`HEFESTO_WORKER=1`, which `session-launch.sh` exports) and from a
    sandboxed shell (`$HOME` not writable).
12. **A branch model other than trunk-on-`main`** (optional, HEF-15). If changes integrate on
    another branch and promote through environments, declare it in `.claude/project-status.json`:

    ```json
    {
      "branches": {
        "integration": "dev",
        "protected": ["release/*"],
        "environments": ["dev", "stg", "main"]
      }
    }
    ```

    `hooks/ledger.sh branches` prints the resolved model. Unconfigured, it is `main` everywhere,
    exactly as before. What it changes:
    - **Integration branch:**
      - workers open PRs against it (`gh pr create --base dev`), and so does `/hefesto:hef.pr` when you name
        no base;
      - the verifier's diff base, `pr-files` and `deps-diff` compare against it, using the newer of
        the merge-bases with `origin/dev` and the local `dev`;
      - the merge-tree probe bases on it;
      - `ledger.sh unblock` clears `human:merge` once the branch is in `dev` or `origin/dev`.
    - **Protected set:** `main`, `master`, the integration branch, every environment and your
      `protected` globs. These are never a worker's head and never pushed: `ledger.sh handoff`
      refuses them, and `pr-watch.sh resolve` marks a promotion PR (`stg → main`) `"push": false`, so
      `/hefesto:hef.babysit` reports its red checks without ever fixing them.
    - **Environments, in order:** the last is the **final** branch.
      - `ledger.sh where <id>` shows how far a merged branch has travelled (`yes`, `no`, or `unknown`
        when that branch exists neither locally nor on `origin`; `yes (deployed <sha12>)` when a
        recorded deployment is still in that environment).
      - `ledger.sh advance <id> released` waits for the final branch.
      - `ledger.sh deployed <id> --env <env> --commit <sha>` records what a deployment actually
        shipped (hefesto 9.1). The commit must be in `<env>` or `origin/<env>`. Recording the final
        environment on a `merged` item advances it to `released`, so a release built from cherry-picked
        commits, where the item's branch is not an ancestor of the final branch, is still released.
      - `/hefesto:hef.release` tags the final branch's commit.

    A config file that is not valid JSON is an error, never "unconfigured". Without a `branches`
    block, PRs keep the repository's default branch as their base. Every promotion is still a
    person's merge. The remote is assumed to be named `origin`, and
    `where` and the `released` check assume merge commits: a squash promotion defeats the ancestry
    test (`deployed` is the way around it: the recorded commit is checked, not the item's branch).
    On an external board (step 13), the block can live on the board instead.
13. **External board** (optional, HEF-14). If the board is its own git repository and feeds several
    code repositories, keep two configs:

    ```jsonc
    // <code repo>/.claude/project-status.json — a pointer, plus that repo's own branch model (step 12)
    { "board": "../tasks", "branches": { "integration": "dev" } }

    // <board repo>/.claude/project-status.json — the board config as in step 1, plus the repos it feeds
    { "source": "tasks-repo", "root": ".", "orchestrate": { … },
      "repos": { "ops": "../api_service", "ui": "../web_app" } }
    ```

    `hooks/ledger.sh board` prints the resolved board (`mode` `in-repo` or `external`, the board top,
    its config, the ledger dir, `repos` as absolute paths, and the current repo's name). Without a
    `board` pointer and without `repos`, everything is in-repo, exactly as before.
    - **Which config holds what.** `board` is a path relative to the code repo's top, or absolute;
      `repos` maps a name (`[a-z0-9_-]+`) to a path relative to the board's top, or absolute. The
      board config holds the board fields, `orchestrate` (tiers, caps, allowlists, publish, escalate,
      panes) and `kinds`. Each code repo keeps its own `branches`, so ops can integrate on `dev`
      while ui stays on trunk. A config with both `board` and `repos`, a pointer to a board that
      itself has a `board`, or a config that does not parse when it names `board` or `repos` is
      refused, naming the value (an unparseable config that names neither stays in-repo, where the
      branch model and `/hefesto:hef.status` report it as before). Every `repos` path must exist on this
      machine, or every call refuses naming it. Only a `source: tasks-repo` board can be external:
      routing (`--item-repo`) reads item bodies, which a `github-project` board does not have here.
    - **A branch model on the board** (hefesto 9.1). A `repos` value can be an object instead of a
      path, so a code repo with no `.claude/project-status.json` of its own still gets a branch model:

      ```json
      { "repos": { "ops": { "path": "../api_service",
                            "branches": { "integration": "dev", "environments": ["dev", "stg", "main"] } },
                   "ui": "../web_app" } }
      ```

      The repo's own `branches` block, when present, wins; then the board's; then trunk on `main`.
      `hooks/ledger.sh branches --repo ops` prints the effective model and its `source` (`repo file`,
      `board` or `default`), and `branches --configured` answers 0 for a board block exactly as for a
      repo-file one. An object without `path`, a key other than `path` and `branches`, or an invalid
      `branches` block is refused, naming the repo and the board config; nothing falls back to trunk
      silently. A plain string value works as before.
    - **The pointer is read through the main worktree.** If `.claude/` is ignored (globally, as some
      teams do), the pointer file is untracked and a linked worktree has none; `ledger.sh` reads it
      from `$(dirname "$(git rev-parse --git-common-dir)")`. Submodules and `--separate-git-dir`
      checkouts are out of scope. External mode needs git; the launcher exports
      `HEFESTO_BOARD_TOP` so every child call, the worker included, resolves the same board.
    - **Routing.** An item names its repo on a body line `repo: <name>`, which may be indented and
      bulleted (`  - repo: ops`, `* repo: ops`) and may end in CRLF; a bold `**repo:**` is **not** a
      repo line. The line must sit **above any `###` sub-heading** on a `^#{2,3}` board, because a
      sub-heading ends the item's body. A `repo:` inside an HTML comment does not count. A refusal
      shows names only as `[a-z0-9_-]` (anything else as `?`, at most 32 characters, five names). With no `repo:` line, the item goes to the
      board's only repo; with several repos it is refused ("names no repo"), as is an item naming
      two repos ("split it into one item per repo") or an undeclared one.
      `status-board.sh --item-repo <id>` prints `<name>` TAB `<path>`; `/hefesto:hef.orchestrate` reports a
      refusal and skips the item, writing nothing.
    - **One central ledger** for the board (`~/.cache/hefesto/ledger/<key>/`, keyed by the board repo's git
      common dir; `ledger.sh dir` prints it). Each entry records `repo`, so `list`, `metrics` and escalation
      see every repo, and `claim` keeps **one planner, `max_builders` builders and one deployer per
      repository** (an `ops` builder and a `ui` builder run side by side; the verifier is exempt). A repo you
      switch to external starts from the central ledger; its old entries stay in its own ledger folder. `daily_usd_cap` sums today's spend across every repo the board feeds.
    - **Where sessions run.** The planner, the worker, the verifier and the babysitter run in the
      entry's repo (`<repo>/.claude/worktrees/<id>`); start the launcher from the board repo or any
      code repo it feeds. `ledger.sh handoff` records the repo you run it in, and `unblock`,
      `where` and `advance … released` check git in the entry's repo.
    - **Publish** marks the item in the board repo's file. Commit it yourself, or set
      `orchestrate.publish_commit: true` in the board config (the JSON boolean; the string `"true"` is off,
      and it acts only with `orchestrate.publish` on) and `ledger.sh publish` commits that one file:
      - **Where it lands.** One commit, `board: <id> <marker>`, on whatever branch the board repo has
        checked out — commonly `main`. It never switches or creates a branch and never pushes; pushing
        stays yours. The output names the branch (`committed <sha> on main, not pushed`).
      - **Path-limited.** Only the column file is committed; anything else you have staged in the board
        repo stays staged, and other dirty files are left alone.
      - **Unsigned, hooks not run.** `ledger.sh` runs outside the lane sandbox and keeps the board repo's
        program-running git config pinned off, so the board repo's hooks do not run and the commit is not
        signed. A board repo that requires signed commits leaves `publish_commit` off.
      - **A git identity is needed** for the process that runs `ledger.sh` (`user.name`/`user.email` in the
        board repo or globally). Without one the commit fails; the mark is rolled back and nothing is
        recorded, so the next pass retries once it is set.
      - **Refusals** — non-zero, naming the file or state, nothing written: the column has uncommitted
        changes (staged or not) or is untracked; it carries a git `filter` attribute (a filter runs a
        program on commit — remove the attribute or leave `publish_commit` off; `-filter` is accepted); it
        resolves outside the board repo (a column symlinked into another repository); a merge, rebase,
        cherry-pick or revert is in progress; HEAD is detached.
      - Needs git 2.31 or newer (stock macOS git qualifies). On an in-repo board the flag only marks, and
        says it did not commit — there the column lives in the repo you work in.
14. **A GitHub Project as the lane board** (optional, hefesto 9.2). The lanes can run from a GitHub Project (v2)
    instead of a `tasks/` folder. Each item is an issue of one repo on the Project, and its Status is the column:

    ```json
    { "source": "github-project", "owner": "acme", "project": 7, "repo": "acme/app", "id_prefix": "BC",
      "columns": { "todo": "Todo", "doing": "In Progress", "review": "In Review", "done": "Done", "backlog": "Backlog" },
      "status_field": "Status", "kinds_labels": { "bug": "incident", "security": "vulnerability" },
      "orchestrate": { "rfc_dir": "docs/rfcs", "publish": true } }
    ```

    - **Ids** are `<id_prefix>-<issue number>` (issue #42 is `BC-42`). Only `repo`'s issues are items. Draft
      items, pull requests and other repos' issues on the same Project are ignored. One repo per board, and the
      board is in-repo only.
    - **Columns** map the keys hefesto uses to the Project's Status options. A name the Project does not have is
      refused, with the options it has, so a typo never reads as an empty column. `review` is optional: without
      it, an item with an open PR stays in `doing`.
    - **The RFC** is still a file in the repo, linked from the issue body by an `rfc: docs/rfcs/<ID>.md` line.
      `/hefesto:hef.ship` writes that line.
    - **Kinds** come from labels (`kinds_labels`; by default `bug` and `incident` → incident, `security` →
      vulnerability). A value may also be `{"kind", "label"}`, as in `kinds` (step 10).
    - **Author trust.** An issue opened by an account that is not an owner, member or collaborator of the repo,
      or last edited by someone other than its author who is not a collaborator, is registered already blocked
      `human:intake`. You read it before any stage takes it. Widen the set with
      `orchestrate.trusted_associations` (for example adding `CONTRIBUTOR`); `NONE` is never accepted.
    - **Card moves.** With `orchestrate.publish`, each state change sets the card's Status (plan and build →
      `doing`, PR → `review`, merged → `done`) and posts one short comment on the issue. An issue waiting on
      your intake read is left alone.
    - **Scopes.** Reads need gh's `read:project` scope; `/hefesto:hef.ship`'s add and publish need `project`
      (`gh auth refresh -s project`). `status-board.sh --check` says which is missing.
    - **Every gh failure refuses** with its cause; nothing reads an error as "no items".

15. **Several apps in one repository** (optional, hefesto 9.3, #172). A monorepo can keep a `.specify/` per app
    (`backend/.specify/`, `apps/web/.specify/`), each with its own constitution and specs, under one board.
    - **Discovery.** Every spec command and guard uses the nearest folder holding `.specify/`, the way git finds
      `.git`, and never looks above the repository top. Run the commands from the app's folder, or any folder
      under it. `/hefesto:hef.init` in an app folder creates that app's `.specify/`. A single-app repository behaves as
      before, and a subfolder of it now uses the top `.specify/` instead of creating a stray one.
    - **Declare the apps** in the code repository's own `.claude/project-status.json`:
      `"spec_roots": {"backend": "backend", "web": "apps/web"}`. A name is lower case (`a-z`, `0-9`, `-`); a
      folder is a plain path from the repository top (no `.`, `..` or `.claude`). On an external board the code
      repository declares them, not the board.
    - **Each item has one owning app.** It names the app with an `app: backend` line in its body
      (`/hefesto:hef.ship` asks and writes it). An item without the line gets one form in the orchestrator ("Which app
      owns it?", or the repository root). The launcher refuses to plan an undecided item, and refuses an app
      folder with no `.specify/` or one that is a link out of the repository. An item planned before the apps
      were declared keeps the app its spec folder names.
    - **Where the work runs.** Background sessions start in `<worktree>/<app folder>`. An interactive lane's
      `--prepare` prints an extra `app:` line, and the lane works from that folder. The planner may write only that
      app's `.specify/` (an interactive plan lane is held to any `.specify/` by the plan write-block, as before).
      A file in another app is allowed; the plan and the tasks name it, so the review sees the reach.
    - **The constitution is inherited.** A top `.specify/memory/constitution.md` applies under every app's own,
      as `CLAUDE.md` files nest; `speckit-helper.sh constitution` prints both, the top one marked inherited.
    - **Checks.** Tests, lint and types run in the app folder with that app's commands. Secrets, `.github/`
      workflows and a root `Makefile` are checked once from the top. `req-coverage` and `spec-cite-probe` read the
      owning app's specs (requirement ids repeat across apps).
    - **The ledger** stores `spec_dir` relative to the item's worktree. Entries written by 9.2 keep their absolute
      path. `ledger.sh spec-roots <id>` and `ledger.sh list --undecided-app` show what the app form asks.
    - **The board's epics** (`epics.specs`) list each app's features as `<app>/<feature>`. On an external board
      they stay the board's own, as before.

Spend: open by default — neither cap is set unless you add it, and each is opt-in on its own.
`orchestrate.usd_cap` becomes `--max-budget-usd` on each session (no key → no flag). With
`daily_usd_cap` set, the launcher refuses when today's total across the ledger plus the next session's
cap would exceed it; with `daily_usd_cap` but no `usd_cap`, it refuses once today's total has reached
the daily cap. Cost per merged PR comes from the `runs[]` on each entry.

**Two hosts, if you run the by-stage layout** ([Pane layouts](#pane-layouts), below): the `deploy` pane splits along the
trust boundary in `docs/architecture.md` — CI, the PR and the babysitter on the always-on
workstation that holds GitHub access only; environment transitions and the production release on
the laptop that holds the credentials. The ledger is per machine (`~/.cache/hefesto/`), so the laptop's
`hooks/ledger.sh list --phase merged` does not see the workstation's entries: board write-back (HEF-4, opt-in
`orchestrate.publish: true`) and the pull requests themselves are what make that queue visible across both
machines without a message.

#### Pane layouts

The way the harness is meant to be run once a project is live: **one long-lived pane per
responsibility, short-lived workers for the code**, and one shared truth nobody has to repeat to
anybody. The evidence for that shape — and against a mesh of sessions that talk to each other — is
[`reports/17-multi-agent-session-orchestration.md`](../reports/17-multi-agent-session-orchestration.md).

| Pane (start it with `claude --name <repo>-<role>`) | Responsibility | Runs | Owns |
|---|---|---|---|
| 📋 `<repo>-project` | the board and the documents: intake, specs, tasks, status | `/hefesto:hef.status`, `/hefesto:hef.brainstorm` → `/hefesto:hef.spec` → `/hefesto:hef.clarify` → `/hefesto:hef.plan` → `/hefesto:hef.review` → `/hefesto:hef.tasks`, `/hefesto:hef.adr`, and `/hefesto:hef.orchestrate` to dispatch workers | `tasks/`, `.specify/`, `docs/`, the ledger |
| ✨ `<repo>-feature` | one feature at a time, by hand, in its own worktree | `/hefesto:hef.implement` or `hefesto:workflow`, `/hefesto:hef.verify`, `/hefesto:hef.quality`, `/hefesto:hef.review`, `/hefesto:hef.pr` | one branch |
| 🔧 `<repo>-chore` | general tasks, fixes, merges, releases | `/hefesto:hef.fix`, `/hefesto:hef.doctor`, `/hefesto:hef.release`; the merges themselves | `main` |
| 🤖 workers (headless, launched by `/hefesto:hef.orchestrate`) | one board item each, then they exit | the size-routed pipeline, then a separate read-only verifier | one worktree under `.claude/worktrees/<id>` |

That is the layout **by object** — the documents, one feature, `main` — a convention for panes you run by
hand, **not the lanes layout**: no hefesto code knows these names, and `hefesto-setup.sh --lanes` maps only
the four stage lanes below. The same spine also runs
**by stage**, the layout of Galbiati's deck (`reports/18-…`, addendum A2): one pane per stage,
each launching headless sessions for its stage's work and holding that stage's human gates.
A repository that integrates on a branch other than `main` (say `dev → stg → main`) declares it
under `branches` in `.claude/project-status.json` — PR base, verifier diff base, merge check,
protected heads and the promotion chain all follow (step 12 above).
Each long-lived pane has a `/compact` prompt shaped to what it owns — orchestrator, planner, builder,
deployer — in [Performance → Compact prompts per pane](performance.md#-compact-prompts-per-pane).
Set a project up once with `hooks/hefesto-setup.sh` (`--lanes` for four), then open each lane with plain
`claude --name <repo>-<lane>` — any wrapper that passes claude's arguments on works. `/hefesto:hef.ship "<idea>"` in
the orchestrator takes work to a PR; every decision is a form there, and the orchestrator rings the stage
lanes (or, in a single lane, runs the stages itself) — the [quick start](quickstart.md) has both flows.
A board kept in its own repository can feed several code repos — a `board` pointer in each, a
`repos` map in the board, one central ledger, and per repo one planner, `orchestrate.max_builders` builders
(default 1) and one deployer at a time (step 13 above).

| Pane | Owns (ledger phases) | Human gates | Launches / runs |
|---|---|---|---|
| 🎛 `<repo>-orchestrator` | the board's state, `queued` → claim | every `human:*` gate — intake, clarify, plan review, plan approval, merge | `/hefesto:hef.ship` (new work), `/hefesto:hef.orchestrate` (asks each decision as a form and runs its command, then rings each stage lane — or runs the stage itself when no lane is open), `/hefesto:hef.status` ([quick start](quickstart.md)) |
| 📐 `<repo>-plan` | `intake` → `spec` → `plan` → `plan-review` → `tasks` | — (its questions go to the orchestrator) | `/hefesto:hef.orchestrate --stage plan` (a fresh planner: spec from the item's RFC → plan → fresh-context review → tasks, writes only under `.specify/`; with `plan_review: "human"` it then waits on `human:plan-approval`), or by hand `/hefesto:hef.brainstorm` → `/hefesto:hef.spec` → `/hefesto:hef.clarify` → `/hefesto:hef.plan` → `/hefesto:hef.review` → `/hefesto:hef.tasks` |
| 🔨 `<repo>-build` | `implement` → `verify` → `quality` → `security` → `pr` | `verdict`, `stall`, `budget`, `conflict` | `/hefesto:hef.orchestrate --stage build` (the implement worker — continuing from the planner's tasks when there are any — then the separate verifier) |
| 🚀 `<repo>-deploy` | `pr` → `merged` → `released` | `ci`, tag/deploy | `/hefesto:hef.orchestrate --stage deploy` (one headless `/hefesto:hef.babysit --once` pass on the next PR), or by hand `/hefesto:hef.babysit` (`/loop 25m /hefesto:hef.babysit <n> --once` while a review is pending); `/hefesto:hef.release`; the merge itself, by a person |

Choose by object when one person runs the repository and a feature should stay in one pane end to
end; by stage when more than one person attends, when the panes sit on different hosts (CI and the
PR on the workstation, the production release on the laptop), or when each stage should own its own
clarifications. Either way a pane never does a stage's work in its own context: it launches a fresh
session per item, or does the human step by hand, then runs its own `/compact` prompt before the
next item ([Performance → Compact prompts per pane](performance.md#-compact-prompts-per-pane)).
The ledger does not know which layout is in use.

**The shared truth is three things, none of them a conversation:** the board (`tasks/` or the
GitHub Project), the ledger (`~/.cache/hefesto/ledger/<key>/<id>.json` — one folder per board, outside
every sandbox, never committed; `hooks/ledger.sh dir` prints it), and the pull requests. Every pane opened in the checkout is told at start which entries
are blocked, on what, and whose they are (`ledger: HEF-7 blocked_on human:merge … → orchestrator pane`), so
nothing has to be announced; `orchestrate.panes` in `.claude/project-status.json` renames the panes.

**A message is a pointer, never a payload.** Panes can message each other (Claude Code's
cross-session messaging; `claude agents --json` lists them by the name you gave). Keep it to one
line — an id, a phase, a path: `ledger HEF-7 pr https://…/pull/7 — merge?` — never a diff, a review
or a transcript. Each inbound message costs the receiver a full-context turn, and the ledger already
holds everything the line points at.

**Aligning a release across the panes** is a sequence the ledger makes visible, not a meeting:

1. `project` dispatches or the `feature` lane takes an item (`hooks/session-launch.sh implement HEF-7
   --prepare --lane <repo>-feature`, which claims it — `ledger.sh claim` is the launcher's alone) —
   the orchestrator then leaves it alone.
2. The PR lands the item in `pr`, blocked on `human:merge`. That block is the release queue.
3. `chore` merges (a person, with a merge commit), then `git pull --ff-only`,
   `hooks/ledger.sh unblock HEF-7`, `hooks/ledger.sh advance HEF-7 merged`, and removes the worktree.
4. When `hooks/ledger.sh list --phase merged` is the release, `chore` runs `/hefesto:hef.release X.Y.Z`,
   tags, and sends `project` one line: `release X.Y.Z tagged — HEF-7 HEF-8`.
5. `project` moves the items to `DONE.md`; `/hefesto:hef.status` shows the quarter delivered.

A hand-run item in `feature` reaches the same release queue in one call from its branch:
`hooks/ledger.sh handoff <id> --pr <url>` (step 9 above). Two rules keep the panes honest: every person-only
command runs in the orchestrator behind its permission dialog (`hefesto-setup.sh` keeps them in `ask`; a sandboxed
command runs without a dialog, and `--strict` makes every unlisted command ask too); and no pane ever merges, approves
or pushes `main` for a worker — branch protection on `main` is the backstop, not the prompt.
