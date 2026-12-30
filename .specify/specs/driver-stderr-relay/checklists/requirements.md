# Requirements Checklist: driver-stderr-relay
<!-- Auto-generated from spec.md by /hefesto:hef.spec -->

| ID | Requirement (from FR) | Quality Check | Status |
|----|----------------------|---------------|--------|
| CHK001 | FR-001: one cleaning function | [completeness] every user of the rule is named | [ ] |
| CHK002 | FR-001: one cleaning function | [testability] the removed bytes and the cut are numbers | [ ] |
| CHK003 | FR-002: start-up relay | [completeness] failure, warning on success, config path, exit codes | [ ] |
| CHK004 | FR-003: mid-run relay | [completeness] reap, list and next, in a pass and in the report | [ ] |
| CHK005 | FR-004: ✖ line | [testability] checked on stdout, not on stderr | [ ] |
| CHK006 | FR-005: static check | [testability] fails on an empty or missing file | [ ] |
| CHK007 | FR-006: busy item left alone | [testability] the early pass is proven to have happened | [ ] |
| CHK008 | FR-007: live run holds the driver | [testability] both the second pass and the final stop are checked | [ ] |
| CHK009 | FR-008: heartbeat over the suite | [testability] renewal and its end are both checked | [ ] |
