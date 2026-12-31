# Contributing

[← back to README](../README.md)

How to change hefesto itself: run the tests, make a change, commit it, open the pull request. Each line names the
file that makes it true.

## Run the tests

- **Tier 1** — the structural and regression checks CI runs. No login, no model, no tokens. Tier 1 runs as the
  behaviour tier or the mutation tier; Tier 2 adds live on top of whichever runs (`tests/smoke.sh`, header):
  - `tests/smoke.sh` — the **behaviour tier** (default): every behaviour check, no mutant applied.
  - `tests/smoke.sh --mutants` — the **mutation tier**: every fixture runs silently (its `ok` counted, a failure
    printed) and every registered mutation check runs. `--mutants --for <path>…` runs only the checks whose declared
    target is one of the paths (whole path, a leading `./` dropped); it still pays a silent behaviour pass, because a
    mutant runs inside its fixture.
  - `tests/smoke.sh --all` — both tiers in one pass: what the suite ran before the split, and what a release runs.
  - `tests/smoke.sh --changed [<ref>]` — a branch's own check: the behaviour tier, then the mutation checks whose
    target changed since `git merge-base <ref> HEAD` (default `origin/main`; uncommitted and untracked files count),
    or whose call site lies in a changed **section** of its test file (a section runs from one `head_` line to the
    next), so a branch that weakens a test re-runs that section's mutants. An unknown base exits 2 naming the fix.
    Limitation: a change to a test library a part sources (`tests/smoke-cnf.sh`, `tests/smoke-tiers.sh`) selects that
    file's own sections, not its callers'; the same holds for a helper defined above a part's first `head_` and for the
    fixture file `mut_fixture_of` names. Run `--mutants` after such a change.
  - `tests/smoke.sh --list` — the registered mutation checks, read from the source (target, call site, fixture,
    label); runs nothing.
- **Which command each actor runs** — in this repository the builder's in-session run, the verify stage and the
  orchestrator's own checks run `bash tests/smoke.sh --changed`; a release runs `tests/smoke.sh --all`
  (`commands/hef.release.md`, `hooks/release.sh`); CI runs the two tiers as separate jobs (below).
  In a read-only checkout (a verify worker has one) the suite runs to its end as well: what must stand outside every temp
  folder goes to `$SMOKE_BESIDE`, the checkout itself where it can be written, else `$XDG_CACHE_HOME`.
- **Tier 2** — `SMOKE_LIVE=1 tests/smoke.sh`: installs the plugin into a throwaway `CLAUDE_CONFIG_DIR` and runs a real
  command headlessly against a scratch repo. It needs a logged-in `claude` and spends tokens; without a login the
  end-to-end check prints `skip` and tier 1 still runs (`tests/smoke.sh`).
- **The Workflow script** — `node --test` from the repository root, bare: it finds the `*.test.js` files itself, and
  passing a directory makes node try to load it as a module and fail (the `Workflow behaviour tests` step of
  `.github/workflows/smoke.yml`).
- **macOS** — `/bin/bash tests/smoke.sh`, the stock bash 3.2 the hooks are written for (the `smoke-macos` job of
  `.github/workflows/smoke.yml`).

## Make a change

- **Branches:** `feature/<name>`, `fix/<name>`, `refactor/<name>` (`.claude/rules/git-workflow.md`, Branch Naming).
- **A feature** goes through the spec-driven pipeline — `/hefesto:hef.spec` → `/hefesto:hef.plan` →
  `/hefesto:hef.review` → `/hefesto:hef.tasks` → `/hefesto:hef.implement` ([`sdd.md`](sdd.md)); **a trivial change**
  (a typo, a config line) takes `/hefesto:hef.fix`.
- **A guard is mutation-tested:** reintroduce the bug it guards against and confirm the suite goes red
  (`.specify/memory/constitution.md`, principle 3). In `tests/smoke.sh` the check is a function of its input, run on
  the tree and then on mutated temporary copies.
- **Where a new mutation check goes:** right after the behaviour assertions it re-runs, in the same section (the
  section's `head_` is its fixture), registered literally with its one declared target — the repository-relative file
  whose guard it tests (`tests/smoke-tiers.sh`):
  - one statement: `mut_run hooks/pr-watch.sh "cancelled checks read as passing" pw_case …`;
  - several: `if mut_begin hooks/pr-watch.sh "<label>"; then …; mut_end; fi` — a restore of state the mutant
    disturbed goes inside the block, because the behaviour tier skips it;
  - re-running an earlier section's fixture: `mut_begin --fixture "<that head_ title>" <target> "<label>"`. A block
    in a section with no `ok` of its own and no `--fixture` is not run once any earlier fixture of the same file
    failed;
  - a whole section of mutants for another part's fixtures, or whose own `ok` covers only its controls:
    `mut_fixture_of <part>` right after its `head_` — any failed fixture of `tests/<part>` then marks them not run.

  Inside a block a `bad` is the mutant's verdict (it survived); a helper that judges by itself is declared with
  `mut_helper <name>`. Five results: **caught**, **survived**, **did not apply** (`mut_not_applied "<why>"`), **not
  run** (its fixture failed earlier in the run, or later in its own section after the block ran — the fixture's own
  FAIL is the cause; a block's result prints when its section closes), **skipped**
  (`mut_skip "<precondition>"`, a platform without it); only caught and skipped are green. The suite fails a block
  with no judge, a block left open (in a subshell too), a mutant result printed outside a block, a registration
  `--list` cannot read, a target that does not exist, is a folder or is not spelled as git prints it, and — in a full `--mutants`/`--all` run — a
  listed block never registered or registered twice.
- **Never name an adopting project** in this repository — examples, fixtures and docs use neutral names, as the
  [case study](case-study-sdlc.md) does ("one production adopter").

## Commit

- **Subject:** a conventional commit, `<type>(<scope>)?: <description>` with a type from `feat fix docs style refactor
  perf test chore ci build revert`. The commit hook blocks any other subject (`hooks/quality-before-commit.sh`,
  `CONVENTIONAL_RE`), and also runs secrets detection and linting.
- **Trailer:** `Co-Authored-By: Claude <model> <noreply@anthropic.com>` when Claude wrote it — a convention of
  `.claude/rules/git-workflow.md`, not checked by the hook.

## Pull request

- **CI:** four parallel jobs of `.github/workflows/smoke.yml` must pass — `smoke` (Linux behaviour tier, plus
  `node --test`), `smoke-mutants` (Linux mutation tier), `smoke-macos` and `smoke-macos-mutants` (the same on
  `/bin/bash` 3.2). Every PR still runs every mutation check.
- **Review:** `/hefesto:hef.verify` maps every requirement to the tests that cite it; `/hefesto:hef.review` in code
  mode runs `code-reviewer` in a fresh context, so the session that wrote the change never grades it
  ([`commands.md`](commands.md)).
- **Merge:** a person merges, with a **merge commit** — never squash or rebase. The `human:merge` gate is cleared by
  `git merge-base --is-ancestor <branch> main`, which a squash- or rebase-merged branch never satisfies
  ([`install.md`](install.md) §7, step 2).
