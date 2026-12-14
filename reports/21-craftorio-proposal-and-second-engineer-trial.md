---
status: accepted
date: 2026-12-14
---

# Craftorio's Proposal to Host Hefesto, and the Trial Chosen Instead

**What this is.** On 2026-12-13 Craftorio's author sent two documents: a report on running Hefesto's method inside
Craftorio in three stages, and an 850-line prompt for an AI to carry the migration out. This report analyses the
proposal, compares it with the options considered on 2026-12-11, and records the owner's decision of 2026-12-14.

**The two documents are not in this repository** (owner's decision). They were read as data. The prompt is written
to be executed by an agent, so it must never be pasted into a session that has the owner's access.

**How to read the claims.** *Proposal* is what the two documents say. *Checked* was verified on 2026-12-14 in
Craftorio's public documentation at commit `530d2b3` (v1.11.1) or in Hefesto's code. *Recorded* is an owner decision
on file. *Inference* is this report's own conclusion.

## 1. What was proposed

- **The direction.** Craftorio orchestrates; Hefesto becomes a method inside it: skills, the spec templates and the
  requirement-coverage check, run as one Craftorio YAML workflow. Hefesto's orchestrator, ledger, lanes and
  signatures take no part in any run. *Proposal.*
- **Three stages.**
  1. The core flow end to end (spec, gate, plan, review, gate, TDD, lint, requirement coverage, code review, suite,
     local merge). The developer agent runs un-isolated so Hefesto's hooks still fire.
  2. The rest of the method: a separate test writer, agent questions, secret and dependency checks, a test ratchet,
     mutation.
  3. The final form: every agent isolated, no Claude Code hook involved, every guard a Craftorio permission or step,
     the same for three vendors' CLIs.
- **Two paths.** Keep Hefesto's spec format and requirement ids, or use Craftorio's own document flow and lose the
  mechanical requirement coverage. *Proposal.*
- **Both documents state the direction as already decided.** *Proposal.* The decision on file said the opposite:
  Hefesto orchestrates, and gets its own UI built from Craftorio's permissively licensed parts. *Recorded,
  2026-12-11.*

## 2. What is good in it

- **The plan is careful.** It works on a copy, simulates each workflow before a paid run, caps a run at 5 USD, stops
  at every point where a person must look, and marks what it could not verify as a hypothesis.
- **A useful split of the hooks.** Hooks that prevent an action become an agent's permissions; hooks that check a
  result become verification steps. The split is sound whatever hosts it.
- **A guard's block is visible.** In Craftorio a refused turn is a named event on the run. A Hefesto hook's block is
  an error inside a worker's session that the orchestrator never sees as a guard. *Checked: no Hefesto hook records
  its own denials.*
- **A separate test writer.** One agent writes the acceptance tests for each requirement before the code, a check
  confirms they fail, and the builder cannot edit them. This is stronger than Hefesto's rule that tests may only
  grow.
- **A fair measurement.** The same item run three ways, compared on cost, working time against waiting time,
  decisions asked, rework rounds, requirements covered and guard blocks.

## 3. Where it conflicts with decisions on file

| Topic | The proposal | Hefesto and the owner's decisions |
|---|---|---|
| Who decides, and how often | A person approves the spec and the plan of every item | The person decides four kinds of thing only; plans are reviewed by an agent; merges are automatic under a signed grant (*recorded, 2026-12-05*) |
| Approval strength | A yes/no gate with an auto-approve switch (*checked in the gate documentation; no signed, scoped grant was found there*) | Person-only signatures kept where an agent cannot write, and grants pinned to repositories and checks |
| Priority | The work-item model has no priority field (*checked*) | Category and priority on every item are mandatory (*recorded, 2026-12-11*) |
| Scope | One repository, a local merge | A board over several repositories, with promotions between environments and approved host operations |
| Review | The reviewer's verdict is taken as given | A blocker counts only when a second agent reproduces it |

**Security of the final stage.** The proposal says the engine's permissions "apply equally" to the three vendors'
CLIs. Craftorio's own capability table says: *checked*
- command restrictions are "not enforceable" on one vendor's CLI and "not restricted" on another's;
- a protected file is detected after the turn, which is then refused; the write is not prevented;
- an agent allowed `node` "can still change the repo: read-only is a convention, not a sandbox".

The proposed builder is allowed `npm` and `node`, and an isolated agent loads no settings file, so the CLI's own OS
sandbox is not configured either. The final stage would replace hooks plus an OS sandbox with a tool allowlist, a
check after the turn and a disposable worktree. *Inference:* that is weaker for anything outside the worktree.

## 4. Against the options of 2026-12-11

| Option | Who orchestrates | Cost | What is lost |
|---|---|---|---|
| A UI of our own from lifted parts (chosen 2026-12-11) | Hefesto | Build the UI | Nothing |
| Adapt a fork to display Hefesto's state | Hefesto | About six edits in the fork's most-changed files, kept rebased | A priority field still has nowhere to go |
| A stand-in server behind Craftorio's UI | Hefesto | About 110 faked backend calls | The same |
| **The proposal: Craftorio hosts the method** | **Craftorio** | A three-stage migration, and a dependency on a fast-moving project with one author | The ledger, signatures, the autonomy grant, lanes, the multi-repository board, promotions |

*Inference:* the proposal is not a fourth way to give Hefesto a UI. It is a different product decision: retire
Hefesto's orchestration layer.

## 5. The decision (owner, 2026-12-14)

**Neither accept the direction nor run the three-stage port.** Compare the two systems whole, on real work:

1. **Craftorio works as a second engineer** on a production platform beside the Hefesto lanes, using its own
   workflows as designed.
2. **The Hefesto UI is built in parallel,** not after the queued fixes, so the two can be compared.
3. **What Craftorio does better goes into Hefesto; what Hefesto does better goes back to Craftorio's author.**

### The trial's design

| Choice | Decision |
|---|---|
| Machine | An existing VM other than the workstation the lanes run on, under a new OS user |
| Source control identity | Its own account, limited to the server and web-app repositories: it pushes branches and opens pull requests; it cannot merge or administer, and cannot see the infrastructure and security repositories |
| Model account | Its own seat, so its usage never takes from the lanes and its cost is measured apart |
| Work | Matched pairs: two board items of the same subject, priority and size, one to each system. Craftorio's item moves to the board's in-progress column under its name, so no lane claims it |
| Acceptance | Its pull requests target the integration branch, pass the same CI, and get the same Hefesto verify before the owner merges |

### The safety baseline for that user

- No administrator rights, and none of the owner's keys, logins, ledger or approvals on its disk.
- Craftorio from the owner's fork, pinned to one commit, run from source, with no automatic update.
- Its engine bound to loopback and reached through a tunnel.
- One vendor's CLI only. No second vendor sees the platform's code.
- No production or staging credentials; a test database only.
- Pull-request mode, one run at a time, a cost cap per run.
- The token's rights and branch protection are the boundary, because the agents have no OS sandbox of their own.

### What is measured, per item, for both systems

Cost; time from start to a pull request, and to merge; the person's interactions; the first verify's result and the
rework rounds; CI failures; the size of the change; defects found after the merge.

### When the trial stops

After six pairs or two weeks, whichever comes first. At once on an incident that touches production, a secret in a
commit, or a change outside the item's scope.

## 6. Still open

- How the verify stage takes a pull request that no Hefesto builder made. To settle on the first item.
- Whether the Hefesto plugin loads inside an isolated Craftorio agent. The proposal marks this as an untested
  hypothesis; it decides whether the two can ever be combined and not only compared.
- The three ideas of section 2 (a guard's block on the run, a separate test writer, waiting time as a metric) are
  not filed. They wait for the trial's results.
