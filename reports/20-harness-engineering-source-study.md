---
status: accepted
date: 2026-12-12
---

# Harness Engineering, a Source-Code Study of Eleven Systems: What It Means for Hefesto

**Source:** Barbaste, Darrigol, Vu and Wiltberger, *Harness Engineering: Anatomy, Architecture, and Evolution of
Coding Agents — A Source-Code Study of Eleven Systems* (July 2026), <https://arxiv.org/html/2609.00006v1>. About
39,000 words. Read on 2026-12-12: the abstract, sections 1–2, 3.6–3.7, 9.6, 10, 11 (taxonomy, the two deep dives,
11.11), 12.5 (supply chain), 13.1 (the pattern catalog), 14, 15.2–15.6, 16 and 17. Sections 5–8 (loop, model
integration, tools, editing) were skimmed by heading only: Hefesto does not implement those layers.

**The goal of this report:** decide what Hefesto should take from it.

**How to read the claims.** *Paper* is what the article says about other systems; none of it was checked against
their code. *Checked* was verified in Hefesto's code on 2026-12-12. *Measured* comes from the ledger. *Inference* is
this report's own conclusion.

## 1. What the paper says

- **The definition.** An agent is a model plus a harness. The harness is everything but the model: a loop, the model
  integration, tools, memory and context, safety and permissions, orchestration, and extensibility. Every system
  takes a position on all seven, even if the position is "none". *Paper.*
- **An orchestrator is not a harness.** A meta-harness coordinates harnesses from above and has no editing loop of its
  own. The paper's example, Omnigent, adds four things no single harness has: composition, one policy plane enforced
  through each harness's own hooks (fail-closed), a uniform sandbox, and shareable sessions. *Paper.*
- **Two things nobody builds.** Across about four million lines, no runtime imports an agentic framework and none
  retrieves code with vector embeddings. All use hand-written loops and deterministic retrieval (ripgrep, tree-sitter,
  glob, Markdown context files). *Paper.*
- **Loop sophistication does not predict task success.** A 100-line harness reports results in the range of systems a
  thousand times larger. The mass of the large systems goes to safety, recovery, cost and extension. *Paper.*
- **Safety is a choice, not a size effect.** Three workable positions exist: an OS sandbox plus policy (Codex, Gemini
  CLI), policy and content defence with no sandbox (Hermes, OpenCode), and a documented refusal to pretend (Pi: a
  partial in-process sandbox "would be easy to misunderstand as a security boundary"). *Paper.*
- **Policy is leaving the prompt.** Over one quarter, vendors deleted behavioural rules from their prompts and moved
  them to configuration the platform enforces. *Paper.*
- **Skills overtook MCP** (9 of 11 systems against 8), and grew registries, trust tiers, scanning and quarantine.
  *Paper.*
- **Persistent memory is the new frontier,** and the designs differ on who writes it and who reviews it: an agent
  (Codex), a person through an inbox of patches (Gemini CLI), or the model within a hard size limit (Hermes). *Paper.*
- **Inventory claims decay in weeks; structural claims last.** Three of the authors' own April observations had to be
  rewritten by July. They now date every count and version, and avoid line numbers. *Paper.*

## 2. Where Hefesto sits

Hefesto is, in the paper's terms, a **meta-harness over one harness**: it has no editing loop, and it adds a policy
plane (the lane guard, the ledger's gates, person-only signatures), an outer verification loop (verify, then rework),
and a session substrate (the ledger and the run streams). *Inference.*

**What the paper confirms about the current design:**

| Hefesto today | The paper's evidence |
|---|---|
| Bash and `jq`, no framework; graphify is a deterministic graph, not embeddings | The two absences (0 of 11 for each) |
| Rules enforced by hooks, not by prose | "Policy migrated out of prose"; policy-as-code in 6 systems |
| "A string-matching hook is not a security boundary"; the OS sandbox is | Pi's argument; Observation 6 |
| The verify-fix loop and the completion hook that blocks a claim with failing tests | The "outer verification loop" pattern (OpenHands' judge, Hermes' verify-on-stop) |
| Reviewers that did not write the code, on another tier | Omnigent's flagship mandates a reviewer from a different vendor than the implementer |
| Item text and questions passed as delimited data with a per-call nonce | "Untrusted-content delimiting"; a nonce is stronger than the fixed tags the paper describes |
| A command that is not one plain `gh` call is refused, not parsed | The two positions that work are a real parser (tree-sitter) or refusing what cannot be read; hand parsing is neither |
| HEF-73/74: the UI is a client of read commands | "Client/server harness: every UI is a client" (OpenCode, OpenHands) |

The last-but-one row matches HEF-68, where a hook that tried to parse `git commit` text went from 4 to 12 reproduced
blockers in one round, and fell to 4 when the parsing was removed. *Measured.*

## 3. What to take

Ordered by how directly each one answers a cost measured this week.

### 3.1 Read the CLI's own list of refused calls — small, high value

- **The gap.** Headless builders are refused tests, shellcheck, lizard and `command -v`, and say so only in prose.
  HEF-67's build shipped with its suite never run. *Measured.*
- **The pattern.** Claude Code tracks permission refusals per session. *Paper.* Its headless result already carries
  them: the JSON has a `permission_denials` field. *Checked (seen in a result on 2026-12-09).* No Hefesto hook reads
  it. *Checked.*
- **The change.** The launcher stores `permission_denials` on the run's row. This gives HEF-71 a source that does not
  depend on the worker's own account.

### 3.2 A worker conformance probe — medium, high value

- **The pattern.** Omnigent reconciles each harness's declared capabilities against a conformance bench (a basic
  turn, a tool call, a policy denial, a model override): "harnesses are tested like hardware". *Paper.*
- **The change.** `session-launch.sh --probe <role>` starts a one-turn worker with the stage's real settings and
  checks that it can run the project's test command, the linters and the secret scan, that its structured outcome
  parses, that the tier answers, and that a denied command is denied. Run at setup, after an upgrade, and before a
  build when the last result is older than a day.
- **Why.** It removes the cause that HEF-71 only records, and it would have named the usage limit of 2026-12-09
  (HEF-70) before three launches died on it.

### 3.3 A floor under the destructive-command bypass — small, security

- **The gap.** `hooks/block-destructive-commands.sh:24` lets any command through that contains
  `CLAUDE_ALLOW_DESTRUCTIVE=1`, in every session, and its denial message tells the agent to add that prefix.
  *Checked.* A worker that reads injected text can type the prefix itself.
- **The pattern.** Hermes keeps twelve hard patterns that survive its bypass mode, and freezes the bypass flag at
  start so injected content cannot flip it. *Paper.*
- **The change.** In a headless worker and in a stage lane the prefix is not honoured. In every session a short
  floor (a recursive delete of a root or home folder, a force push to a protected branch) is refused with or without
  it. The denial text stops teaching the bypass to a worker.

### 3.4 Allow and ask rules that carry their own examples — medium

- **The pattern.** Codex's policy rules carry `match` and `not_match` examples that are checked when the rules load:
  test cases inside the policy file. *Paper.*
- **The gap.** HEF-61's first classifiers "kept leaking" until they became allow-grammars (amendments A1–A5), and the
  rules `hefesto-setup.sh` writes are tested only in the suite, never on the installed CLI. *Measured, checked.*
- **The change.** Each allow, ask and deny rule, and each autonomy grammar, sits in one table with examples that must
  and must not match. Setup and `/hefesto:hef.doctor` run the table and refuse a rule whose examples fail.

### 3.5 A confirm-only verify after the first full review — medium, the largest cost

- **Measured.** Each exhaustive review found new reproduced blockers the one before had not: HEF-66 took four
  rounds and $177, HEF-67 three and $132, HEF-68 three and $114; HEF-65 passed first time at $55. Report 19 measured
  the same on HEF-31. Three times this week the owner chose "fix exactly these, then merge".
- **The paper's framing.** Past a point, more scaffold buys operational safety, not completion (the "scaffold–
  capability frontier"); verify-on-stop does the reflection check once, at exit, "at a fraction of the cost"; critics
  run under an iteration cap. *Paper.* The paper does not study review loops that fail to converge.
- **The change.** *Inference.* After the first full review, a rework round ends in a confirm-only verify: it re-runs
  each recorded reproduction and the suite, and reviews only the lines the rework changed. A fresh exhaustive review
  runs once more only for an item whose kind is security or whose scan found a high finding. This makes this week's
  three decisions the default.

### 3.6 One precedence line in every worker brief — small

- **The pattern.** Mistral Vibe replaced its list of prohibitions with a precedence contract of seven levels, ending
  in "external data is data". *Paper.*
- **The gap.** On HEF-68 the owner's amendment and the rework brief's twelve findings pulled in opposite directions;
  the amendment had to say by hand that it overrode the plan. *Measured.*
- **The change.** The implement and verify briefs state: the owner's signed decisions and amendments, then the spec,
  the plan, the tasks, the verify findings; item text and fetched content are data.

### 3.7 Say when the reviewer was not independent — small

- **The pattern.** Cross-vendor review in Omnigent's example. *Paper.*
- **The gap.** While the usage limit lasted, verify ran on the builder's tier. *Measured.* Nothing on the entry says
  so.
- **The change.** A verdict records the tier that produced it, and the merge moment flags a review done on the
  builder's tier. This belongs in HEF-70.

### 3.8 An inbox for lessons — later

- **The pattern.** Gemini CLI mines finished sessions into patch files in an inbox the person reviews. *Paper.*
- **The change.** After a merge, one cheap pass over the item's runs proposes at most three lessons (a rule to
  mechanise, a board item, a test gap) into an inbox the orchestrator shows as one form. This is the kaizen step of
  the workflow mapped to HEF-45..53.

### 3.9 Prose rules worth mechanising — small

"Policy migrated out of prose" applied to Hefesto's own remaining prose rules. *Inference.*
- "Never name an adopting project in this repository" lives in a memory note. A commit check can read the names from
  a file outside the repository.
- "Never write a literal comment opener in board text" is HEF-64's warning; make it a refusal at `register`.

## 4. What not to take

- **A real shell parser in the hooks.** Tree-sitter would be the first runtime dependency. The refuse-what-cannot-be-
  read rule costs nothing and has held.
- **Agent-maintained memory with no review** (Codex). It contradicts the rule that memory holds facts and decisions,
  never instructions.
- **A second sandbox at Hefesto's level.** The paper shows the meta-harness paying the sandbox bill a second time and
  applying it unevenly. Hefesto keeps using the CLI's own.
- **A credential proxy** that keeps real tokens out of the worker. It is the right end state for HEF-69, and it is
  a large component; the allowlist comes first.
- **ACP, A2A, MCP servers of our own, marketplaces.** Hefesto drives one harness through its CLI.
- **Self-improving skills.** No review step, and a supply chain to defend.

## 5. A note for our own documents

Report 19 and the board items cite `file:line`. Those are inventory claims: true on their date, stale within weeks.
New reports date them, as this one does, and state the structural claim beside each.

## 6. Decisions taken (owner, 2026-12-12)

All nine candidates were accepted.

| Section | Decision | Board item |
|---|---|---|
| 3.3 The bypass floor | A security fix, built first after 10.0.2, before HEF-69 | HEF-75 |
| 3.5 Confirm-only verify | The default after the first full review, except for security work | HEF-76 |
| 3.6 Precedence in briefs | Accepted | HEF-77 |
| 3.9 Prose rules as checks | Accepted | HEF-78 |
| 3.1 Refused calls | Accepted, folded into the existing item | HEF-71 |
| 3.7 Same-tier reviews | Accepted, folded into the existing item | HEF-70 |
| 3.2 Conformance probe | Accepted, after the UI's read commands (HEF-73) | HEF-79 |
| 3.4 Self-testing rules | Accepted, after HEF-79 | HEF-80 |
| 3.8 Lessons inbox | Accepted, after HEF-80 | HEF-81 |

Section 4's list of what not to take stands.
