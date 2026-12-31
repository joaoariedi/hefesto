# Requirements Checklist: lane-record
<!-- Auto-generated from spec.md by /hefesto:hef.spec -->

| ID | Requirement (from FR) | Quality Check | Status |
|----|----------------------|---------------|--------|
| CHK001 | FR-001: `--prepare` opens a record | [completeness] | [ ] |
| CHK002 | FR-002: one step per tool call | [testability] | [ ] |
| CHK003 | FR-003: text from closed shapes | [clarity: every fallback is named] | [ ] |
| CHK004 | FR-004: only the holder, only while it holds | [testability] | [ ] |
| CHK005 | FR-005: `--finish` closes the record | [completeness: the merge-forward case] | [ ] |
| CHK006 | FR-006: the record survives a new conversation | [clarity: which sessions] | [ ] |
| CHK007 | FR-007: `run-follow.sh` reads it | [consistency with a background run] | [ ] |
| CHK008 | FR-008: no record is said | [testability] | [ ] |
| CHK009 | FR-009, FR-010: `runs --json` | [consistency with the read contract] | [ ] |
| CHK010 | FR-011: `watch --json` | [testability] | [ ] |
| CHK011 | FR-012: the recorder's sign of life | [clarity: 10 minutes] | [ ] |
| CHK012 | FR-013, FR-014: size, number, age | [measurability] | [ ] |
| CHK013 | FR-015, FR-016: no wait, no stop | [testability] | [ ] |
| CHK014 | FR-017 to FR-019: the cost | [completeness: every unknown case] | [ ] |
| CHK015 | NR-001 to NR-005 | [testability: each has a mutant] | [ ] |
