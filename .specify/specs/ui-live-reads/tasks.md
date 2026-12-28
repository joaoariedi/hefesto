# Tasks: ui-live-reads
<!-- Split from ui-read-contract (owner amendment A2, 2026-12-24); the tasks and their ids are unchanged -->
<!-- Board item: HEF-91 -->

The approved plan is `.specify/specs/ui-read-contract/plan.md`, with `research.md` beside it ("Step N" and "Sketch N" are
that plan's). Tests cite this spec's name; a shared rule is cited with `ui-read-contract`.

## The rest of four shared tasks (ui-read-contract built the board and decisions part)

- [x] T004 [FR-001] [FR-021] The dispatch arms `runs` and `watch`, `hooks/ledger-reads-live.sh`, the no-mkdir list, and
  `schema_version` + `as_of` on `metrics --json`. `hooks/ledger.sh`, `hooks/ledger-reads-live.sh`
- [x] T018 [FR-022] `runs watch` in `LEDGER_ALLOW`. `hooks/hefesto-setup.sh`
- [x] T023 [FR-001] [FR-021] The rows of this item's reads in the two tables. `tests/smoke-ui-reads-security.sh`
- [x] T024 [FR-023] This item's reads documented. `docs/hooks.md`, `docs/install.md`, `CHANGELOG.md`

## The tasks of its own

- [x] T015 [US5] [FR-015] `ledger.sh run --tag --summary-stdin` and `record_run` (step 8, Sketch 6): summary, `started`
  and `tag` on the row; `--finish` stores the summary; the stop trap and prepare undo never read stdin; the tier 1
  failure order with `$OUT.sum`. Mutants: the summary uncut; the summary read in the stop trap; an unreadable summary,
  or an unwritable `$OUT.sum`, stopping the run record. `hooks/launch-item.sh`, `hooks/session-launch.sh`,
  `hooks/session-launch-tests.sh`, `hooks/ledger.sh`, `tests/smoke-ui-reads-live.sh`
- [x] T016 [US5] [FR-016] `ledger.sh runs <id> --json` (Sketch 9): rows, the running one, `events` by tag only; six runs
  leave six summaries and five streams (SC-007). Mutants: a pruned stream still given a path; a running run left out.
  `hooks/ledger-reads-live.sh`, `tests/smoke-ui-reads-live.sh`
- [x] T017 [US6] [FR-001] [FR-017] `run-follow.sh --json` and `--run <tag>`: same events as the text form, replay marked
  with the file's time (step 12); the text output byte-identical (SC-008). Security cases with mutants: a tag with a
  slash or `..`, a stream outside the runs folder. Mutant: a narrated event missing from `--json`.
  `hooks/run-follow.sh`, `tests/smoke-ui-reads-live.sh`, `tests/smoke-ui-reads-security.sh`
- [x] T019 [US7] [FR-018] `ledger.sh lanes --json` against the measured shape in research.md (step 9; do not measure
  again): `running`, `holds`, `unattributed`, `sessions`. The fake `claude agents --json` prints the measured fields,
  neutral names. Mutants: `running: false` for an unreadable list; an unattributed run assigned.
  `hooks/ledger-reads-live.sh`, `hooks/ledger-notes.sh`, `tests/smoke-ui-reads-live.sh`
- [x] T020 [US8] [FR-019] `ledger.sh branches --json [--repo]` (step 10); no fetch, and the plain form's output
  unchanged. Mutants: `ahead` counted the other way; a fetch added. `hooks/ledger-reads-live.sh`,
  `hooks/board-lib.sh`, `tests/smoke-ui-reads-live.sh`
- [x] T021 [US9] [FR-020] `ledger.sh watch --json` (step 11, Sketch 7): the five change types, `ready`, heartbeat, retry
  on a file caught mid-write, exit when the reader closes, `HEFESTO_WATCH_TICK` and `HEFESTO_WATCH_BEAT`; one check at
  the default tick holds the five-second bound, one runs on a board with no column files (SC-009). Mutants: a watch
  that never notices its reader is gone; the heartbeat dropped. `hooks/ledger-reads-live.sh`,
  `tests/smoke-ui-reads-live.sh`

## Orchestrator note: one self-review round

- Run ONE self-review round after the tasks (owner decision 2026-12-24): fix only the blockers it reproduces, each with its
  own check, list its suggestions in the summary, then push and open the PR against `dev`. Verify runs the full review.
- Every mutation check goes into a registered block (`docs/contributing.md`). The final run is
  `tests/smoke.sh --changed origin/dev`: 0 failed, 0 survived, 0 not run. You may run `lizard`.
- The 11.1.0 guard refuses a command line whose heredoc or multi-line quote names a destructive command, even as text.
  Write such text with the Write tool.
- The branch holds HEF-69 (#297, in verify): it and T015 change the same lines of the launcher. It is no part of this item's
  scope. `hooks/session-launch.sh` is at 500 of 500 code lines and `hooks/hefesto-setup.sh` at 493: a line you add to the first
  needs one taken out, so put new code in `hooks/launch-item.sh`. `usage` in `hooks/ledger.sh` is at 50 of 50 lines.
- The plan's line numbers are from before HEF-73, 88, 92, 93 and 69: find the code by its text.
- Measure each function you add or change alone (extract it to its own file): lizard misreads these files as a whole. Limits:
  50 lines, complexity 10.
- HEF-93 changed `hooks/ledger-reads.sh` since the plan. Reuse its helpers (`dc_load_all`, `dc_open_read`, `dc_write_new`) and keep
  its rules here: one odd record neither hides nor refuses the others, and is named; nothing is dropped at exit 0 without
  a word; a file a sandboxed session can write is opened once and judged by what was opened, never by its name; bytes go
  through a pipe, not a shell variable; a text that git or a worker recorded is never printed raw.
- Timing checks run on a loaded machine: wait up to 30 s for a start and stop as soon as it is there. Only the five-second
  bound of FR-020 is asserted, in one check.

## Orchestrator note for the verifier (2026-12-28)

The worktree is read-only for a verify session, so the suite cannot run in it: its fixtures write beside the repository
(31 failures in round 2, none of them the branch's). Run it in a writable clone of HEAD. The whole `--changed` run is close
to the 60-minute limit of a background command: start it early, and run the ui-reads parts and their mutants first.
