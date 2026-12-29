# Requirements Checklist: fast-json-reads
<!-- Auto-generated from spec.md by /hefesto:hef.spec -->

| ID | Requirement (from FR) | Quality Check | Status |
|----|----------------------|---------------|--------|
| CHK001 | FR-001: picked once at load | [completeness] every field a later step reads is listed | [ ] |
| CHK002 | FR-001: picked once at load | [testability] checked on the loaded value, not on a time | [ ] |
| CHK003 | FR-002: processes per row bounded | [testability] a loaded machine cannot fail it | [ ] |
| CHK004 | FR-002: processes per row bounded | [clarity] the sort of row each bound is for | [ ] |
| CHK005 | FR-003: processes per command bounded | [completeness] the exceptions are named | [ ] |
| CHK006 | FR-004: same output | [testability] old and new compared, not described | [ ] |
| CHK007 | FR-005: same answers | [security] no path delegates more than today | [ ] |
| CHK008 | FR-006: the board still reads the ledger | [consistency] with ui-read-contract FR-009 | [ ] |
| CHK009 | FR-007: rules of HEF-73 and HEF-93 | [completeness] a mutant whose line moves is re-aimed, never dropped | [ ] |
| CHK010 | FR-008: times printed, not gating | [measurability] the ledger that is measured is defined | [ ] |
