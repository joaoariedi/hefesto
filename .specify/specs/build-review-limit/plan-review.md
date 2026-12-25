# Plan review log — build-review-limit
<!-- appended by speckit-helper.sh plan-review-round; never edit by hand -->

## Segment — first review — 2026-12-24 — cap 3

## Round 1 — 2026-12-24 — REVISE_PLAN
decision: no
required: 1,2,3,4,5,6,7
optional: 8,9
1. Make the rule text fail loudly. Have `build_review_rounds_check` (or one call beside it in the rework file) set the four texts as globals, and let the prompts expand plain variables instead of `$(build_review_rule …)`. An unset one then ends the launch under `set -u` (`session-launch.sh:44`), with no new launcher lines. Otherwise assign each call with `|| exit 1` before the heredoc or string. Correct the Constitution 5 line to match.
2. Close the limit 2–5 dead end in FR-009, Sketch 2 and Sketch 6. Key the `hef.pr` exception and the prompt sentence to "the run may start no further round under its SELF-REVIEW LIMIT" (limit reached, or the last round reproduced nothing), not to "that many rounds have run". Amend the spec's FR-009 and US5 wording to match, and add a dry-run assertion and a mutant for the sentence.
3. Give the closing sentence per run kind. Planned and routed: "open or update the pull request". Rework and forward: "does not stop the push to the same pull request". No prompt should then hold both "open … it" and "never open a new pull request".
4. Resolve the forward contradiction in favour of US4. On a merge forward, an optional round's reproduced blocker is fixed only when the fix is one of step (4)'s mechanical classes; otherwise it is reported in the summary line, or as the `human:clarify` question that step (5) already uses. The common "Fix the blockers a round reproduced" sentence must not follow the forward opening unqualified.
5. Fix the recipe step in Sketch 4. Either drop it and work from the evidence alone, or state that the summary holds each recipe's first line only (at most 150 characters, possibly cut), and that a first line that does not reproduce is no evidence the finding is wrong and never grounds a dispute. Name this under Trade-offs.
6. Keep the new rework step text free of apostrophes, as Sketch 2 already does, or pin only apostrophe-free spans in `br_case_text`. Say which in Sketch 7.
7. Complete the mutant table for FR-012 with the rules listed under Tests: the run-kind argument per call site, the `again` sentence, the two remaining `hef.pr.md` sentences, the `docs/hooks.md` and `CHANGELOG.md` mentions, and the refusal message's value and range. Add the absent-key case to `br_case_limit`.
8. [OPTIONAL] Add an eval under `evals/` for FR-009: a launched-prompt run at its limit with `REQUEST_CHANGES` reaches `gh pr create`, and a run without the launcher's sentence does not. That is the tool-call-level check Constitution 3 prefers over a grep of `hef.pr.md`.
9. [OPTIONAL] At 0, reword "start none in this run" so it cannot be read as skipping `/hefesto:hef.verify`, which the planned chain keeps and which spawns a spec-compliance reviewer. For example: "…is left to the verify stage: run no code-review command in this run; the other steps stay."

## Round 2 — 2026-12-24 — APPROVE
decision: no
required: none
optional: 1,2,3,4
1. [OPTIONAL] Add 5 to `br_case_limit`'s values (or one implement dry run at 5 in `br_case_refuse`) and a mutant `[0-5]` → `[0-4]`, so both ends of FR-001's range are pinned as US3's edge states.
2. [OPTIONAL] Bound the summary line in Sketch 2, for example "file:line and a few words on each; if they do not fit, the count and the first three", so the 2000-character `summary` cannot overflow.
3. [OPTIONAL] Say in Sketch 2 what the summary line reports after a round that ended `INCOMPLETE`, for example add "last verdict: <verdict>" to the line, so "none" is not read as a clean review.
4. [OPTIONAL] Note under the mutant table that the mutants on untouched targets (`commands/hef.review.md`) run under `--all` or `--mutants`, not `--changed`, and have the builder run that one once by name.
