# Plan review log — builder-answers
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-22 — cap 3

## Round 1 — 2026-12-22 — REVISE_PLAN
decision: no
1. Rewrite both builder note rules so a builder never acts as the planner on a change note. If spec, plan and tasks do not already reflect the note, the run ends `blocked` on `human:plan-review` with the note quoted; the builder does not edit the plan and build. Say in the rule that this is why "Do not re-spec or re-plan" still stands. Add a check and a mutant for it.
2. Deal with `tests/smoke-lifecycle.sh` being at 500 code lines: put the FR-009 check and its mutant in another part (for example `tests/smoke-lane-questions.sh`, which has 74), and add the file to the risk table.
3. Make the question and its answer pairable. Either print each pending answer with its question directly above it, or number the answers inside the block and use the same number in the question header. Add a check with two pending answers.
4. Correct `answer_reader_line`: `spec`, `plan` and `plan-review` are not read by a plan run, so they must not say "the planner resumes". State in the plan that `tasks` is where a delegated answer can reach a builder, and put the FR-007 fixture at that phase. If FR-006's list stays as the spec has it, record the reason in the spec's Clarifications.
5. Add the missing checks, each with a mutant: the orchestrator block carries no "approved by the person" clause; a delegated note comes under `orchestrator-revisions-begin` with its own rule; the question is cut at 8,000 bytes; a forged end delimiter inside a question file does not close the block.
6. In the `tests/smoke.sh` fixture, reset the answer to pending before the person-block step, or drop "consumes both" from that row and say which check covers it.
7. Extend the upgrade risk row: for a pending answer whose file is gone, name a remedy that works without a block (or give the builder's refusal its own fix line), and add a check on that message.

## Round 2 — 2026-12-22 — REVISE_PLAN
decision: no
1. FR-011 path: say in the plan when a pending note can reach a plain build run (a hand-run implement launch at `intake`). State what happens after the builder's `human:plan-review` stop: the note is consumed, the question file is the only copy, and the person's `answer` is what the next run acts on. Add the Risks row and one check in smoke-lane-questions.sh that pins it: note pending, finish `blocked human:plan-review`, note consumed, question file quotes it. If the note should stay pending on that stop instead, that changes FR-004 and needs a spec amendment first.
2. Add a merge-forward check for FR-005: a forward run with a pending answer that ends `blocked` keeps it pending. Give it its own mutant, `FWR` dropped from the guard in `implement_text_consume`, in tests/smoke-forward.sh.
3. Add a positive assertion that the person's answer block carries the "approved by the person" clause, with a mutant removing it, next to the existing "continue" and "owner amendment" mutants.
4. Add a Risks row for a builder's `human:plan-review` block at the round cap: only an approving answer clears it, because the builder's rule opens no new review segment. Add one sentence to BUILDER_ANSWER_RULE: if the round helper refuses, stop `blocked` on `human:plan-review` quoting it, rather than retrying.
5. Make the FR-012 refusal text say that `--person-text-consumed` marks every pending answer and note of the item used, not only the damaged one.
6. Align the spec's `Files:` lines with the plan (US2: smoke-rework-ruling.sh; US4: smoke-autonomy-review.sh; US6: smoke-lane-questions.sh), and correct the research.md citation to hooks/ledger-autonomy.sh:391.

## Round 3 — 2026-12-22 — APPROVE
decision: no
Non-blocking, carried into tasks.md:
- Rule wording: "the step that stopped", and name the recorded spec folder, for a run that stopped before a tasks.md existed.
- The question header says "the recorded question", since other writers use the same file shape.
- The FR-011 check's quoting clause cannot fail (the fixture writes the summary); the real assertions are "consumed" and "the notes file still exists".
- About 27 mutants: one small case per mutant, and a dry run for prompt-text mutants.
