# Requirements Checklist: board-pause
<!-- Auto-generated from spec.md by /hefesto:hef.spec -->

| ID | Requirement (from FR) | Quality Check | Status |
|----|----------------------|---------------|--------|
| CHK001 | FR-001: what a pause records; a second one replaces it | [completeness] | [ ] |
| CHK002 | FR-002: the reason's length and form | [security] one line, no control character | [ ] |
| CHK003 | FR-003: the grammar of `--until` | [testability] malformed, impossible, past | [ ] |
| CHK004 | FR-004: `resume`, with and without a pause | [clarity] exit code of each | [ ] |
| CHK005 | FR-005: the log | [completeness] | [ ] |
| CHK006 | FR-006: claim refuses every role and mode | [testability] entry byte-identical, dead claims untouched | [ ] |
| CHK007 | FR-007: the claim lock | [testability] | [ ] |
| CHK008 | FR-008: the launcher writes nothing first | [completeness] deploy's merge steps included | [ ] |
| CHK009 | FR-009: running work is untouched | [regression] | [ ] |
| CHK010 | FR-010: the end time | [consistency] one rule for every reader | [ ] |
| CHK011 | FR-011: the three exit codes of `paused` | [clarity] | [ ] |
| CHK012 | FR-012: standard output unchanged | [regression] | [ ] |
| CHK013 | FR-013: both briefs, and the orchestrator's pass | [completeness] | [ ] |
| CHK014 | FR-014: the driver waits only for held work | [testability] | [ ] |
| CHK015 | FR-015: decider, class, grant | [consistency] with the other delegable commands | [ ] |
| CHK016 | FR-016: workers and lanes refused | [security] two gates | [ ] |
| CHK017 | FR-017: the dialog in both flag orders | [security] | [ ] |
| CHK018 | FR-018: documents | [completeness] | [ ] |
