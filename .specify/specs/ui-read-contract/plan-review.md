# Plan review log — ui-read-contract
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-24 — cap 3

## Round 1 — 2026-12-24 — REVISE_PLAN
decision: no
required: 1,2,3,4,5,6,7,8,9,10,11
optional: 12,13
1. Add the design of `runs`: the running row from `.owner` and `<id>.current`, `events` from the tag, null when the file is gone or the row has no tag. State that the stop-trap record at `session-launch.sh:750` passes `--tag` only and never reads stdin, and that `--finish` at :447 takes the summary from the outcome file.
2. Say how options are chosen where the orchestrate table is not a constant: `human:merge` by `merge_by` (person, lane, auto), and `conflict` without a network read (from the verdict recorded on the block, or both options with the condition in the description). Name the clarify and plan-review cases that are delegated and so give no row.
3. Fix Sketch 5: bind the state roots once, and replace then search for the same set — the ledger folder, `hef_cache`, the runs folder under `XDG_CACHE_HOME`, and the approval store. State the plan's reading of US3's "any command" (an action's own commands are evidence; answer commands and signature flags are not), and align the spec's US3 wording with FR-013.
4. Add a containment rule for every evidence file read from a worktree: a regular file, not a symlink, whose resolved path is under the entry's worktree, else no evidence and a fixed note. Add a case and a mutant for it in `tests/smoke-ui-reads-security.sh`.
5. Define `as_of` per read, and for a replayed stream in particular (for example the file's time, with the replay marked as such).
6. State what `kind` is for an item in the done column (the same glyph rule, or null with a `problems` row), and amend FR-004 or FR-005 to match.
7. Lanes: state the fallback if the measurement shows `claude agents --json` cannot tell a lane's session (`running` stays null and FR-018 is amended, not guessed), require the fake's output to be the recorded real shape, and state that the watch's lane digest never calls the session list.
8. In `bj_column`, refuse a column file that is missing or unreadable before the pipeline runs, naming it; add a mutant.
9. Complete the Test Plan's mutant list with the guards named under Tests, with the `--run` tag shape and path containment in the security part. Name the seam that shortens the watch's tick and heartbeat in tests, with the five-second bound still checked at the default tick.
10. GitHub board: keep the collaborator answer per login for the whole read, and say that a failed check refuses the read as `ghb_trust` does.
11. Add `hooks/hefesto-setup.sh` (493 code lines by the reviewer's count) to the size risk row, with where its new rule goes if it would cross 500.
12. [OPTIONAL] Extend SC-011's check from option labels to the command strings of `--commands`, so the constant cannot drift from `commands/hef.orchestrate.md:223-229`.
13. [OPTIONAL] In Sketch 3's `glyph_of`, split the heading prefix on any whitespace, as `item_kind` does today (status-board.sh:250), not on a single space.

## Round 2 — 2026-12-24 — REVISE_PLAN
decision: no
required: 1,2,3,4,5
optional: 6,7,8
1. Plan FR-005's several-columns rule: where the dedupe happens, which column wins (doing, todo, backlog, then done, as `steer_position`), and which copy's text supplies priority, kind and the body lines so FR-004's equality with `--item-priority` and `--item-kind` still holds (they read todo first, `hooks/status-board.sh:202`, `:245`). Cover the same id twice in one column, and add the case and its mutant.
2. In step 5, name the third variant of the decision constant: `verdict` with and without a `question_path` (`commands/hef.orchestrate.md:227-228`). Name the field that marks an infrastructure stall (`blocked_on.reason` / `cause`, `:230`). Add a fixture row for the verify-cap block that checks its three options.
3. State what the build does when its session cannot run `claude agents --json`: who records the output, and that the rest of the build does not wait for it (the measurement ordered with the P2 lanes work, `running: null` and the FR-018 amendment as the fallback).
4. In step 8, state the order at `hooks/session-launch-tests.sh:66-69`: the run record still releases the claim when the synthesized outcome cannot be produced, and how the summary reaches `record_run`, which takes a file.
5. Add the six missing mutants to the Test Plan, as listed under Tests: FR-005 several columns; FR-004 untrusted GitHub body values (in the security part); FR-007 `subject:` line and unknown id; FR-003 `{kind, label}` through `--item-kind` and `register`; SC-008 text/JSON parity in `run-follow`; FR-015 unreadable summary.
6. [OPTIONAL] Make Sketch 5's `.cache/hefesto` test and root comparison case-insensitive, matching step 7's "in any spelling".
7. [OPTIONAL] In Sketch 8, read evidence from the resolved path through `head -c 32768` instead of a size check followed by a later read.
8. [OPTIONAL] State what `status-board.sh --json` answers when `ledger.sh` cannot resolve a ledger (a tasks board read from outside a repository): refuse naming the reason, or answer with the ledger fields null.

## Round 3 — 2026-12-24 — REVISE_PLAN
decision: no
required: 1,2
optional: 3,4,5,6,7
1. Remove step 3's "deliberate difference". The board read takes an id's text (priority, kind, body lines) from the first heading, in todo, doing, backlog, done order, that mentions the id, as `item_body` and `item_kind` do, and adds a `problems` row naming that heading. Add a fixture with a heading that mentions another item's id, and a mutant that takes the item's own heading instead. Report the single-item behaviour to the owner as a separate item, since `next` uses it today.
2. Fix the contract of `options[].command` in step 5 and the API table. State the path form printed (the absolute path of the running `ledger.sh`), how `{id}`, `<name>` and `<verdict>` appear, and how SC-011's check normalises the `${CLAUDE_PLUGIN_ROOT}/hooks/` prefix and `<id>` of the table. State the shape for an option of two commands (intake's **It is safe**) and for one that takes the person's text (**Request changes**, the clarify answer): a list, or a string with a named placeholder, one rule for all.
3. [OPTIONAL] Guard the empty `WT_COLS` expansion in Sketch 7 for bash 3.2 (`${WT_COLS[@]+"${WT_COLS[@]}"}`), and run one watch check on a board with no column files.
4. [OPTIONAL] Add a check that fails on jq 1.6 if the zero-width `splits`, the `walk` key order or the named-capture `gsub` behave differently, or replace the lookahead split with a `gsub` over path-shaped tokens.
5. [OPTIONAL] In `docs/hooks.md` (FR-023), say that only `decisions` without `--commands` is filtered, and that `runs` summaries and `run-follow` text may carry commands and state paths.
6. [OPTIONAL] Add `session_name: .owner.session_name` to Sketch 9's running row.
7. [OPTIONAL] Add to the `ledger.sh` risk row that each new arm is one dispatch line into the two new parts.
