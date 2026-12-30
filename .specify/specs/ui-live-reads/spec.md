# Spec: ui-live-reads
<!-- Split from ui-read-contract (owner amendment A2, 2026-12-24); every scenario, requirement and criterion is unchanged -->
<!-- Date: 2026-12-24 -->
<!-- req-coverage: scoped -->
<!-- Board item: HEF-91 -->

Its approved plan is `.specify/specs/ui-read-contract/plan.md`, with `research.md` beside it: do not re-plan. The ids are
those of `ui-read-contract`. Its shared rules (its FR-001, FR-021, FR-022 and FR-023, cited with that spec's name) hold
for the reads of this item too: each one prints `schema_version` and `as_of`, writes nothing in the ledger folder or the
approval store, is allowed by setup, and is documented in `docs/hooks.md`.

## User Scenarios

### US5: What a run did stays readable [P1]
- **Given** an implement run that ends with a structured outcome
- **When** the launcher records it, and later `ledger.sh runs <id> --json` runs
- **Then** the run's row has its summary (at most 2,000 characters), start time and run tag, and `runs` lists every row
  with the event file's path while that file is kept
- **Edge:** a sixth run prunes the first one's stream → its row keeps the summary, `events: null`
- **Edge:** a run in progress is listed with `state: "running"`
- **Edge:** a row written before this release has `summary: null` and `tag: null`
- **Edge:** a run with no structured output → `summary: null`; the run is still recorded and its claim released
- **Error:** an unknown id → non-zero, empty stdout

### US6: The run stream as JSON lines [P1]
- **Given** a kept event stream
- **When** `run-follow.sh <id> --json [--run <tag>] [--live]` runs
- **Then** it prints one JSON object per narrated event, the same events the text form narrates
- **Edge:** `--run <tag>` replays that run, not the last one
- **Error:** a tag that is not a tag's shape, or whose stream is gone → non-zero, the tag named
- **Must NOT:** change the text form's output; read a file outside the runs folder

### US7: Lanes as they are now [P2]
- **Given** a project with lanes, one holding an item, one closed
- **When** `ledger.sh lanes --json` runs
- **Then** each lane and the orchestrator have a row: name, role, whether its session runs, the entry and stage it
  holds, since when, whether the claim is stale and its lease state
- **Edge:** the session list cannot be read → `running: null` with the reason in `sessions`, never `false`
- **Edge:** a background run whose role several lanes share → in `unattributed`, never assigned by guess

### US8: What each environment holds [P2]
- **Given** a repository with environments `dev` and `main`
- **When** `ledger.sh branches --json` runs
- **Then** each repository has, per environment branch, its head, its version and how many commits it is ahead of the
  final branch, and the time of the last fetch
- **Edge:** a branch that resolves nowhere → `head: null`, `ahead: null`; a head with no release tag → `version: null`
- **Must NOT:** fetch, or change what `ledger.sh branches` without `--json` prints

### US9: Follow changes without polling every file [P2]
- **Given** `ledger.sh watch --json` is running
- **When** an entry, an action, a run, a lane or a board column changes
- **Then** one JSON line names what changed within five seconds, and the command keeps running
- **Edge:** nothing changes → a heartbeat line every 30 seconds
- **Edge:** a file caught half-written or removed mid-read → retried on the next tick; the watch never ends for it
- **Error:** the reader closes the pipe → the watch exits by itself, no process left

## Functional Requirements

| ID | Requirement | Priority | Scenario |
|----|-------------|----------|----------|
| FR-015 | The launcher stores on each run's row `summary` (from the structured outcome, control characters removed, cut at 2,000 characters), `started` and `tag` (the event stream's name without its suffix); an interactive `--finish` stores the summary; a missing summary never stops the run from being recorded | P1 | US5 |
| FR-016 | `ledger.sh runs <id> --json` lists the entry's runs, oldest first, with `role`, `session_name`, `state` (`running` or `ended`), `exit`, `usd`, `started`, `at`, `summary`, `note`, `tag`, and `events`: the stream's path while the file exists, else null | P1 | US5 |
| FR-017 | `run-follow.sh <id> --json` prints each narrated event as one JSON line `{event, text, …}`; `--run <tag>` selects a kept run; `--live` follows as today. Without `--json` the output is unchanged, but for the two exceptions of amendment A3 | P1 | US6 |
| FR-018 | `ledger.sh lanes --json` prints a row per lane of the lane map: `name`, `role`, `running` (true, false, or null when unknown), `holds` (`{entry, stage, since, stale, lease}` or null), `lease` being `live`, `dead` or `none`, `stale` when the claim is older than `orchestrate.stale_claim_minutes` (default 60); a claim no single lane can own is in `unattributed` | P2 | US7 |
| FR-019 | `ledger.sh branches --json [--repo <name>]` prints per repository its model and per environment `{name, ref, head, version, ahead}`, plus `fetched_at`; it runs no fetch. `version` as amendment A4 says, `items` and `items_unknown` as A5 | P2 | US8 |
| FR-020 | `ledger.sh watch --json` prints a `ready` line, then one line per change of an entry, action, run (start, end), lane (what it holds; whether its session runs is read with `lanes --json`) or board column, within five seconds, and a heartbeat every 30 seconds; it ends when its output closes | P2 | US9 |

## Success Criteria

| ID | Criterion | Validation Method |
|----|-----------|-------------------|
| SC-007 | A launcher run with a fake `claude` leaves summary, started and tag on its row; six runs leave six summaries and five streams | smoke fixture + mutants |
| SC-008 | `run-follow.sh` text output is byte-identical to release 11.2.0's, but for the two exceptions of amendment A3; `--json` yields one valid object per narrated line | smoke fixture + mutant |
| SC-009 | `watch` reports each of the five change types within five seconds and exits after its reader closes | smoke fixture + mutants |

## Owner amendment A3 (2026-12-28, answered on a form)

The text form of `run-follow.sh` differs from release 11.2.0's in two cases, both kept because they are safer:
- a C1 control character (U+0080 to U+009F) in a worker's text leaves as a blank, as the other control characters did already;
- a line of the stream that is no JSON hides only itself; the narration used to stop there without a word.

## Owner amendment A4 (2026-12-29, answered on a form; HEF-96)

`version` is the newest released section of the branch's own `CHANGELOG.md`, and the nearest tag only where there is none. With the
tag alone, a board that tags its final branch only showed its dev branch at a version of a year ago.

## Owner amendment A5 (2026-12-29, answered on a form; HEF-97)

Each environment lists the merged entries whose merge it holds (`items`), and each repository the ones nothing can place
(`items_unknown`). The phase alone cannot say it: on a real board 324 entries stand at `merged`, and most of them reached the final
branch long ago. An entry that records no merge commit is named as unknown, never counted as waiting for a release.

## Owner amendment A6 (2026-12-29, answered on a form; HEF-98)

The page follows projects of many lanes and of one. `ledger.sh lanes --json` says whether the project names its lanes (`configured`), and
without that lists a default name only while a session of that name runs or holds something. It used to list 13 lanes nobody had set up.
