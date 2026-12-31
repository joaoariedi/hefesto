# Plan review log — not-run-checks
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-30 — cap 3

## Round 1 — 2026-12-30 — REVISE_PLAN
decision: no
required: 1,2,3,4
optional: 5,6,7
1. Sketch 4: drop `and .ran == []` from the "no run reported" test, so a head known only by `ran` still gives that sentence. Correct the "Why this shape" text. Add the case (a build with no report, tier 1 green, the verifier crashes) and its mutant.
2. Sketch 3: make `words` meet NR-002. Strip an assignment only when its value is unquoted, otherwise record `words` as null. Stop at any word that holds `@`. Keep only the program, plus a subcommand when it matches a row of `CHECK_COMMANDS`, so a bare argument is never stored. Add `TOKEN="a b c" cmd`, `curl u:p@h/r` and `redis-cli AUTH x` to the security cases.
3. Sketch 2: say what `run_checks` does with a `reason` over 200 characters: cut it, or count the list as no report as FR-003 does for a wrong shape. The ledger must then never refuse what the filter passes. Add the case through a background run, asserting that the row is recorded and the claim is freed.
4. Correct the fixture claim in the Research Notes and in `research.md`. Either add `forge-lib.sh` to the fixtures at `tests/smoke.sh:2901`, `:3513` and `:6674`, or read `${CHECK_NAMES:-}`. In the second case, define the answer without the list: `run --checks` refuses and names the missing file, and `show` still works. Test the choice.
5. [OPTIONAL] Write out the `mutants`, `coverage` and `graph` patterns and the wrapper list, which are elided in Sketch 3. Include `python -m pytest`, `bundle exec`, `./gradlew test` and `mvn test`, which are common and not named.
6. [OPTIONAL] Let `record_run` try once more without `--checks` when the ledger refuses it, with a line on stderr. This closes the risk row "`--checks` is refused by a defect of ours", where the claim would stay held.
7. [OPTIONAL] Sketch 5: when the note is "no run reported which checks it ran", "Run each check named there" points at nothing. Use a second fixed sentence that asks for every check on the list.

## Round 2 — 2026-12-30 — REVISE_PLAN
decision: no
required: 1,2
optional: 3,4,5
1. Sketch 3: make `CHECK_WRAP` remove an assignment only when its value is plain. Exclude `$`, a backtick, `(`, `)` and a backslash from the unquoted form, and command substitution (`$(` and a backtick) from the double-quoted form, so anything else stays in front and gives null. Correct the "Why this shape" text. Add `TOKEN=$(echo S3 | base64) cmd`, `` TOKEN=`echo S3` cmd ``, `TOKEN=a\ S3 cmd` and `T="$(echo " S3 ")" cmd` to the security cases, with a mutant that restores the wide class.
2. Sketch 5: do not record `tests` as run when the suite was killed by a signal (exit 128 plus a signal number, such as 137 or 143), as FR-009's "ran to its end" requires. Add the case and its mutant beside pass, fail, time out and cannot start.
3. [OPTIONAL] Sketch 2: treat a `structured_output` that is not an object as an empty outcome instead of ending the program, so the head and the refused calls are still recorded. Add a string and a list as `structured_output` to the odd-value cases.
4. [OPTIONAL] Sketch 3: for `orchestrate.tests`, drop redirections before splitting and match the first part that is not a `cd`, rather than the last part. Add a command ending in `2>&1` and one ending in `| tail -40`.
5. [OPTIONAL] Sketch 2: state that `not_run` is derived from all refused calls before the cut to 20, and make one of the 25-call cases a check that falls outside the 20 kept.

## Round 3 — 2026-12-30 — REVISE_PLAN
decision: no
required: 1
optional: 2,3
1. Sketch 3: apply one rule to everything taken off a command: it is removed only when it is plain text. (a) In the redirection strip of `parts`, exclude both quotes, `$`, a backtick, `(`, `)` and a backslash from the target class, so that any other target stays in place. (b) In `CHECK_WRAP`, replace every `\S` with plain classes: the path before a wrapper's name (for example `[A-Za-z0-9_./+-]*/`), the arguments of `timeout`, and the path and `-k` value of the two helper scripts. (c) Correct the "Why this shape" text. (d) Add `2>"my S3 log" cmd`, `> "a S3 b" cmd`, `T="x>$(echo " S3 ")" cmd`, `timeout "5 S3 x" cmd` and `PW="a$/env S3 b" cmd` to the security cases. Add one mutant that restores the wide class in the redirection strip and one that restores it in the wrappers.
2. [OPTIONAL] Sketch 2: state the bound of a denial's `tool` name, cut in the filter to what the ledger accepts, and add a very long and an empty `tool_name` to the odd-value cases.
3. [OPTIONAL] Sketch 2: when `run_checks` gives nothing because jq failed, print one fixed line on stderr after the run is recorded, so a filter that does not work on some jq version is noticed.

## Segment — person answer — 2026-12-31 — cap 3

## Round 1 — 2026-12-31 — APPROVE
decision: no
required: none
optional: 1,2,3,4
1. [OPTIONAL] Sketch 3: trim trailing blanks in `parts` as well, for example `sub("\\s+$"; "")` after `bare`. In the command table, add a refused plain `make verify` with `orchestrate.tests` set to `make verify | tail -40`.
2. [OPTIONAL] Sketch 4: write out the new `JQ_NO_SUMMARY` so that it tolerates rows without the field and hand-edited ones, for example `del(.runs | arrays | .[] | objects | (.summary, .denied, (.not_run | arrays | .[] | objects | .reason)))`.
3. [OPTIONAL] Affected Files: name `tests/smoke-ui-reads-live.sh:81` beside `:154`. Either update its expected arguments, or have `record_run` pass no `--checks` when the object is `{}`.
4. [OPTIONAL] Sketch 2: in `--finish`, print the FR-016 line also when `transcribe` ends the script, for example with an EXIT trap set just before `record_run`. Add that case to the "filter fails" row.
