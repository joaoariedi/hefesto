# Requirements Checklist: ledger-repo-refile
<!-- Auto-generated from spec.md by /hefesto:hef.spec -->

| ID | Requirement (from FR) | Quality Check | Status |
|----|----------------------|---------------|--------|
| CHK001 | FR-001: `record --repo` sets `.repo` | [completeness] | [ ] |
| CHK002 | FR-001: `record --repo` sets `.repo` | [testability] | [ ] |
| CHK003 | FR-002: name must be a `repos` key; empty / unknown / in-repo refused | [completeness] | [ ] |
| CHK004 | FR-002: name must be a `repos` key | [testability] | [ ] |
| CHK005 | FR-003: person-only gate (worker, stage lane, unsigned, orchestrator refused) | [completeness] | [ ] |
| CHK006 | FR-003: person-only gate | [testability] | [ ] |
| CHK007 | FR-004: standalone, same repo, owned, closed, taken merge action refused | [completeness] | [ ] |
| CHK008 | FR-004: the five structural refusals | [testability] | [ ] |
| CHK009 | FR-005: a refusal writes nothing | [testability] | [ ] |
| CHK010 | FR-006: `repo-changed` event with from/to/decider | [completeness] | [ ] |
| CHK011 | FR-006: event shape | [testability] | [ ] |
| CHK012 | FR-007: verified head cleared on `.pr` and `.prs[-1]` | [testability] | [ ] |
| CHK013 | FR-008: pending/approved merge actions withdrawn, approval consumed, others untouched | [completeness] | [ ] |
| CHK014 | FR-008: action withdrawal | [testability] | [ ] |
| CHK015 | FR-009: `unblock --merge-sha` checks the new clone after the move | [testability] | [ ] |
| CHK016 | FR-010: ask rule `record * --repo*` for new roots only; `--check` clean | [completeness] | [ ] |
| CHK017 | FR-010: ask rule | [testability] | [ ] |
| CHK018 | FR-011: mutants for each refusal and the reset go red | [testability] | [ ] |
| CHK019 | FR-012: CHANGELOG + docs name the form | [completeness] | [ ] |
