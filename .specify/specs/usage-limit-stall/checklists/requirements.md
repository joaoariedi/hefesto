# Requirements Checklist: usage-limit-stall
<!-- Auto-generated from spec.md by /hefesto:hef.spec -->

| ID | Requirement (from FR) | Quality Check | Status |
|----|----------------------|---------------|--------|
| CHK001 | FR-001: what counts as a limit stop | [completeness] every accepted value is listed | [ ] |
| CHK002 | FR-002: the stall's fields; an existing block stays | [testability] | [ ] |
| CHK003 | FR-003: the reason comes from the fix table | [consistency] with the other stall causes | [ ] |
| CHK004 | FR-004: the reset time's grammar | [security] no other text of the message passes | [ ] |
| CHK005 | FR-005: attempts unchanged | [testability] for `attempts` and `role_attempts` | [ ] |
| CHK006 | FR-006: cost and `limit: true` on the run | [clarity] D1 states the reading of "no spend" | [ ] |
| CHK007 | FR-007: exit 1, the limit named first | [testability] | [ ] |
| CHK008 | FR-008: other failures unchanged | [regression] | [ ] |
| CHK009 | FR-009: `reviewer_tier` in three schemas | [completeness] schema, prompt, ledger | [ ] |
| CHK010 | FR-010: a tier on every verdict | [clarity] which tier for which gate, and when none | [ ] |
| CHK011 | FR-011: the flag's rule | [testability] same tier, other tier, unknown tier | [ ] |
| CHK012 | FR-012: the merge form and the automatic merge | [consistency] with D2 | [ ] |
| CHK013 | FR-013: documents | [completeness] | [ ] |
