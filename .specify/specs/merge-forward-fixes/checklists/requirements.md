# Requirements Checklist: merge-forward-fixes
<!-- Auto-generated from spec.md by /hefesto:hef.spec -->

| ID | Requirement (from FR) | Quality Check | Status |
|----|----------------------|---------------|--------|
| CHK001 | FR-001: cap keyed on case-folded host/owner/repo + integer number | [completeness] | [ ] |
| CHK002 | FR-001: respelt URL hits the cap | [testability] | [ ] |
| CHK003 | FR-002: port admitted in the URL shape | [testability] | [ ] |
| CHK004 | FR-003: permanent refusals write one conflict block, not dispatchable | [completeness] | [ ] |
| CHK005 | FR-004: transient refusals leave the entry byte-identical | [testability] | [ ] |
| CHK006 | FR-005: compare-and-write under the claim lock, no lock during the live call | [completeness] | [ ] |
| CHK007 | FR-005: a claim during the live call survives | [testability] | [ ] |
| CHK008 | FR-006: shell-inert git-valid branch names move | [testability] | [ ] |
| CHK009 | FR-007: URL-shape mutation check captures before grep | [testability] | [ ] |
| CHK010 | FR-008: D13 fixture claim asserted to succeed | [testability] | [ ] |
| CHK011 | FR-009: sham mutants reported survived | [testability] | [ ] |
| CHK012 | FR-010: $OLDPWD escape test and its mutant | [testability] | [ ] |
| CHK013 | FR-011: command not found fails the suite on bash ≥4 and 3.2 | [completeness] | [ ] |
| CHK014 | FR-012: fixture part + mechanism-removed mutant | [testability] | [ ] |
| CHK015 | FR-013: each defect's pre-fix line restored goes red | [testability] | [ ] |
