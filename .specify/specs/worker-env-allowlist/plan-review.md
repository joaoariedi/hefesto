# Plan review log — worker-env-allowlist
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-26 — cap 3

## Round 1 — 2026-12-26 — REVISE_PLAN
decision: no
required: 1,2,3,4
optional: 5,6,7,8
1. Stop the `worker_env` refusal from echoing raw config. Name the JSON type when it is not a list. For a bad element, name its position and only the leading `[A-Za-z0-9_]*` part, never anything after it and never an object's values. Amend FR-004's "naming the value" to match, so it agrees with FR-003 and NR-001. Add checks with a canary in `["GH_TOKEN=<canary>"]` and `{"GH_TOKEN": "<canary>"}`, for a run and a dry run, plus a mutant that restores the raw `tojson`.
2. State the `settings.json` `env` limit in the spec's "Out of scope" and in `docs/install.md`: a variable kept there reaches every worker through the CLI itself, whatever the launcher withholds. Reword the FR-007 line so it claims only what the launcher did, for example "not passed on from this shell: …".
3. Resolve `PWD`: take it out of the "removed" sentence at `plan.md:129`, since the allowlist passes it. Write the exemption for the shell's and gawk's own names (`OLDPWD`, `SHLVL`, `_`, `AWKPATH`, `AWKLIBPATH`) into FR-007, with a check.
4. Sketch `worker_env_log`, and decide "set" or "not set" from the `ENVIRON` name list, never from `${!n}`. Add a check that lists an unexported launcher global such as `TIER` and expects "not set here", with its mutant.
5. [OPTIONAL] For a listed name that the launcher itself assigns, either capture the value before it is overwritten, or say in `docs/install.md` that such names do not carry the person's value.
6. [OPTIONAL] Sort the names (`LC_ALL=C sort`) before the 40-name cut, so the line is stable between runs.
7. [OPTIONAL] Add one sentence to `docs/mcp.md:23`: a background worker gets `GITHUB_TOKEN` only when `orchestrate.worker_env` lists it.
8. [OPTIONAL] Note under D5 and in `docs/install.md` that `GIT_CONFIG_VALUE_*` can itself hold a credential (an `http.extraHeader`) and is passed by default.

## Round 2 — 2026-12-26 — REVISE_PLAN
decision: no
required: 1,2
optional: 3,4
1. Separate deciding from logging. Keep the enumeration, the refusal and the filling of `WENV_DROP` before the claim (end of `:721`). On a run, print the FR-006 and FR-007 lines only after the claim succeeds, joined to an existing line after `:728`. The dry run prints its FR-006 line at `:700` as planned. Update Approach step 2, Sketch 4 and Sketch 5.
2. Add a behaviour check and a mutant for change 1. With a withheld variable set, a launch refused by `wt_point_base` or by the claim must have its refusal as the first stderr line, so that `lane-driver.sh` shows it after `✖`. The mutant moves the logging back before the claim. Add `hooks/lane-driver.sh:197` to the risks table as a reader of the launcher's stderr.
3. [OPTIONAL] Name `XDG_CACHE_HOME`, `GOCACHE` and `npm_config_cache` in `docs/install.md` as variables the launcher always sets for a worker, so listing them has no effect. Consider leaving them out of the FR-007 line.
4. [OPTIONAL] Run `awk` without the `LC_ALL=C` prefix, since only `sort` needs it. Treat `AWKPATH` and `AWKLIBPATH` as not set when only gawk supplied them.

## Round 3 — 2026-12-26 — APPROVE
decision: no
required: none
optional: 1,2,3
1. [OPTIONAL] In Sketch 4, make a failing `sort` refuse too. The launcher already sets `pipefail` (`hooks/session-launch.sh:44`), so piping `awk` into `sort` inside the same checked substitution covers both.
2. [OPTIONAL] Add a risk row for `SSH_AUTH_SOCK` and `claude -w` on an SSH remote, and make the person's live `plan` launch one that creates a new worktree from such a remote.
3. [OPTIONAL] In Implementation Approach step 2, say that the lines print on every exit after the trap is set (`:759`), rather than on every exit but a SIGKILL.
