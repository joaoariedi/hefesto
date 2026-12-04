# Requirements Checklist: single-lane-driver
<!-- Auto-generated from spec.md by /hefesto:hef.spec -->

| ID | Requirement (from FR) | Quality Check | Status |
|----|----------------------|---------------|--------|
| CHK001 | FR-001: driver loop, --once, --interval, --dry-run | [completeness] | [ ] |
| CHK002 | FR-001: stop condition observable from the ledger | [testability] | [ ] |
| CHK003 | FR-002: reap first, every pass | [testability] | [ ] |
| CHK004 | FR-003: `ledger.sh reap` output and worker refusal | [completeness] | [ ] |
| CHK005 | FR-004: launch order and run cap | [consistency] | [ ] |
| CHK006 | FR-005: build chain implement → verify; no deploy | [testability] | [ ] |
| CHK007 | FR-006: exit 75 retried, never recorded | [testability] | [ ] |
| CHK008 | FR-007: other exits reported, retried until stall | [completeness] | [ ] |
| CHK009 | FR-008: plan/verify counts, stall on the 4th claim | [testability] | [ ] |
| CHK010 | FR-009: every `.attempts` reset also resets `.role_attempts` | [consistency] | [ ] |
| CHK011 | FR-010: single driver lock with takeover | [testability] | [ ] |
| CHK012 | FR-011: no person-only command, no merge | [security] | [ ] |
| CHK013 | FR-012: stop report lines | [clarity] | [ ] |
| CHK014 | FR-013: runs survive the driver | [testability] | [ ] |
| CHK015 | FR-014: tier-1 step, timeout, FAIL → rework | [testability] | [ ] |
| CHK016 | FR-014: opt-in trust note (branch code outside the sandbox) | [security] | [ ] |
| CHK017 | FR-015: `tests` gate accepted; bad config refused before claim | [completeness] | [ ] |
| CHK018 | FR-016: orchestrator single-lane step and setup lists | [consistency] | [ ] |
