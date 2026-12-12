# Requirements Checklist: merge-auto-per-repo
<!-- Auto-generated from spec.md by /hefesto:hef.spec -->

| ID | Requirement (from FR) | Quality Check | Status |
|----|----------------------|---------------|--------|
| CHK001 | FR-001: preview pins eligible, lists person repos | [completeness] | [ ] |
| CHK002 | FR-001: preview shape asserted by jq in a fixture | [testability] | [ ] |
| CHK003 | FR-002: misconfigurations still refuse the preview | [negative case] | [ ] |
| CHK004 | FR-003: grant stores full preview, message lists person repos | [testability] | [ ] |
| CHK005 | FR-004: ungranted repo skips to human:merge, no gh merge | [negative case] | [ ] |
| CHK006 | FR-005: merge-by --entry resolves per repo | [testability] | [ ] |
| CHK007 | FR-006: launcher passes its entry to merge-by | [completeness] | [ ] |
| CHK008 | FR-007: eligible-set change invalidates; person-only change does not | [testability] | [ ] |
| CHK009 | FR-008: no eligible repo refuses, writes nothing | [negative case] | [ ] |
| CHK010 | FR-009: integration-branch rules unchanged | [regression] | [ ] |
| CHK011 | FR-010: orchestrator form, docs, CHANGELOG updated | [completeness] | [ ] |
| CHK012 | FR-011: one caught mutant per rule | [testability] | [ ] |
