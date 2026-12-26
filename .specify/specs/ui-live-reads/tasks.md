# Tasks: ui-live-reads
<!-- Split from ui-read-contract (owner amendment A2, 2026-12-24); the tasks and their ids are unchanged -->
<!-- Board item: HEF-91 -->

The approved plan is `.specify/specs/ui-read-contract/plan.md`, with `research.md` beside it ("Step N" and "Sketch N" are
that plan's). Tests cite this spec's name; a shared rule is cited with `ui-read-contract`.

## The rest of four shared tasks (ui-read-contract built the board and decisions part)

- [ ] T004 [FR-001] [FR-021] The dispatch arms `runs` and `watch`, `hooks/ledger-reads-live.sh`, the no-mkdir list, and
  `schema_version` + `as_of` on `metrics --json`. `hooks/ledger.sh`, `hooks/ledger-reads-live.sh`
- [ ] T018 [FR-022] `runs watch` in `LEDGER_ALLOW`. `hooks/hefesto-setup.sh`
- [ ] T023 [FR-001] [FR-021] The rows of this item's reads in the two tables. `tests/smoke-ui-reads-security.sh`
- [ ] T024 [FR-023] This item's reads documented. `docs/hooks.md`, `docs/install.md`, `CHANGELOG.md`

## The tasks of its own

- [ ] T015 [US5] [FR-015] `ledger.sh run --tag --summary-stdin` and `record_run` (step 8, Sketch 6): summary, `started`
  and `tag` on the row; `--finish` stores the summary; the stop trap and prepare undo never read stdin; the tier 1
  failure order with `$OUT.sum`. Mutants: the summary uncut; the summary read in the stop trap; an unreadable summary,
  or an unwritable `$OUT.sum`, stopping the run record. `hooks/launch-item.sh`, `hooks/session-launch.sh`,
  `hooks/session-launch-tests.sh`, `hooks/ledger.sh`, `tests/smoke-ui-reads-live.sh`
- [ ] T016 [US5] [FR-016] `ledger.sh runs <id> --json` (Sketch 9): rows, the running one, `events` by tag only; six runs
  leave six summaries and five streams (SC-007). Mutants: a pruned stream still given a path; a running run left out.
  `hooks/ledger-reads-live.sh`, `tests/smoke-ui-reads-live.sh`
- [ ] T017 [US6] [FR-001] [FR-017] `run-follow.sh --json` and `--run <tag>`: same events as the text form, replay marked
  with the file's time (step 12); the text output byte-identical (SC-008). Security cases with mutants: a tag with a
  slash or `..`, a stream outside the runs folder. Mutant: a narrated event missing from `--json`.
  `hooks/run-follow.sh`, `tests/smoke-ui-reads-live.sh`, `tests/smoke-ui-reads-security.sh`
- [ ] T019 [US7] [FR-018] `ledger.sh lanes --json` against the measured shape in research.md (step 9; do not measure
  again): `running`, `holds`, `unattributed`, `sessions`. The fake `claude agents --json` prints the measured fields,
  neutral names. Mutants: `running: false` for an unreadable list; an unattributed run assigned.
  `hooks/ledger-reads-live.sh`, `hooks/ledger-notes.sh`, `tests/smoke-ui-reads-live.sh`
- [ ] T020 [US8] [FR-019] `ledger.sh branches --json [--repo]` (step 10); no fetch, and the plain form's output
  unchanged. Mutants: `ahead` counted the other way; a fetch added. `hooks/ledger-reads-live.sh`,
  `hooks/board-lib.sh`, `tests/smoke-ui-reads-live.sh`
- [ ] T021 [US9] [FR-020] `ledger.sh watch --json` (step 11, Sketch 7): the five change types, `ready`, heartbeat, retry
  on a file caught mid-write, exit when the reader closes, `HEFESTO_WATCH_TICK` and `HEFESTO_WATCH_BEAT`; one check at
  the default tick holds the five-second bound, one runs on a board with no column files (SC-009). Mutants: a watch
  that never notices its reader is gone; the heartbeat dropped. `hooks/ledger-reads-live.sh`,
  `tests/smoke-ui-reads-live.sh`
