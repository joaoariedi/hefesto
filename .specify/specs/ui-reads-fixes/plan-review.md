# Plan review log — ui-reads-fixes
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-26 — cap 3

## Round 1 — 2026-12-26 — REVISE_PLAN
decision: no
required: 1,2
optional: 3,4,5,6
## Suggested Changes

1. Replace D1 case (a) with a fake `head` that swaps `q.md` for the link and then runs the real `head`. Today's code opens the name inside `head`, so the check is red there. The fixed code reads descriptor 9, so expect the plain text and exit 0. This also catches the "`head` given the name" mutant. Keep "exit non-zero" for cases (b) and (c) only.
2. Say what happens to the mutant at `tests/smoke-ui-reads-security.sh:86`. Retire it, because the `-L` test is now only an early exit backed by the identity test, and record that reason in the code comment. Run the "identity test dropped" mutant against `us_file_swap`, not `us_files`, where the `-L` test would hide it.
3. [OPTIONAL] Make Sketch 4 match FR-004 for two marks on one line by judging the whole line before the mark with closed comments removed, and add that fixture. Otherwise, narrow FR-004 to what the sketch does.
4. [OPTIONAL] State which problem an id gets when all of its several headings are commented: add the `<!--` line to the `places` text, or note the exception in FR-005.
5. [OPTIONAL] Decide the test split now. If the new part is used, add `tests/smoke-ui-reads-fixes.sh` and `tests/smoke.sh` to Affected Files.
6. [OPTIONAL] Add the mutants at `tests/smoke-ui-reads.sh:210` and `:241` to the list of those to update.

## Round 2 — 2026-12-26 — REVISE_PLAN
decision: no
required: 1,2,3
optional: 4
## Suggested Changes

1. Resolve the containment root once. Have `dc_base` always print a resolved path, including the repository top when the entry has no worktree. Have `dc_file_read` compare `env pwd -P` with that string as given, without `au_realpath` on `$2` again; `$DIR` may still be resolved there. Add a check to the security part: approve a base with `dc_base`, swap that folder for a link to a folder holding a secret, then call `dc_file_read`, expecting nothing printed and a non-zero exit. Add the mutant "the base resolved again at the read". Narrow the spec's out-of-scope line so it no longer excuses this swap.
2. Add a check for FR-006's later-item case: an item with an open `<!--`, then a `priority:` line, closed only by an arrow in the next item's text. Expect the value null and one `text` problem naming `priority:`. Add the mutant that restores the `parks` condition.
3. Add a check that cites `ui-reads-fixes/FR-008`: `docs/hooks.md` holds the new sentences (evidence, headings that may be commented, a board that changes) and no longer holds the old ones, with one deletion mutant. `ur_documented` and `ur_doc_mut` in `tests/smoke-ui-reads.sh` are the pattern.
4. [OPTIONAL] Add a fixture where an id has several headings and all of them are commented. Expect one row with the id as its title and the single `places` problem, which Sketch 5 describes but no check covers.

## Round 3 — 2026-12-26 — REVISE_PLAN
decision: no
required: 1
optional: 2,3
## Suggested Changes

1. Sketch 5 / FR-006: when the `.parks` condition goes, narrow `stray_problem` to the lines hidden by a `<!--` that does not close before the next one or the item's end, not by every comment of the item. For example, look for the keys only in the `split("<!--")` pieces after the first that hold no `-->`. Add a check: an item with a closed comment holding `priority: P0`, a visible `priority: P3`, then a `<!-- parked` line and a parked heading gives priority 3 and no `text` problem for that item. Add the mutant that puts the whole-text comparison back.
2. [OPTIONAL] Sketch 3: replace "at a path no worker can write" with what holds: a private folder with a random name under the reader's own TMPDIR, where at worst a kind could change and no text is shown.
3. [OPTIONAL] Quick Start: say that `.specify/measure.jq` is removed or left out of the commit.

## Segment — person answer — 2026-12-26 — cap 3
