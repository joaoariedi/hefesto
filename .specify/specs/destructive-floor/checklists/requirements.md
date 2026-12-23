# Requirements Checklist: destructive-floor
<!-- Auto-generated from spec.md by /hefesto:hef.spec -->

| ID | Requirement (from FR) | Quality Check | Status |
|----|----------------------|---------------|--------|
| CHK001 | FR-001: kind from env + session record, never command text | [completeness] | [ ] |
| CHK002 | FR-001: forged HEFESTO_WORKER=0 / CLAUDE_CODE_SESSION_ID in command has no effect | [testability] | [ ] |
| CHK003 | FR-002: prefix ignored in worker and stage lane | [testability] | [ ] |
| CHK004 | FR-003: prefix still honoured interactively for non-floor | [testability] | [ ] |
| CHK005 | FR-004: rm -r of / and home in every spelling listed | [completeness] | [ ] |
| CHK006 | FR-005: rm -r of repo root (worktree top + main checkout) by path | [testability] | [ ] |
| CHK007 | FR-006: forced push to protected branch incl. globs, lease, +refspec, no refspec, --all/--mirror | [completeness] | [ ] |
| CHK008 | FR-007: mkfs and dd to a non-safe /dev path | [testability] | [ ] |
| CHK009 | FR-008: floor checked before prefix | [testability] | [ ] |
| CHK010 | FR-009: worker/lane denial text lacks the prefix name | [testability] | [ ] |
| CHK011 | FR-010: interactive non-floor names prefix; floor denial never offers it | [clarity] | [ ] |
| CHK012 | FR-011: missing/bad record → interactive, exit only 0 or 2 | [edge-case] | [ ] |
| CHK013 | FR-012: docs + llm-security.md updated | [completeness] | [ ] |
| CHK014 | FR-013: one caught mutant per rule in a *security* part | [testability] | [ ] |
| CHK015 | FR-014: today's allowed cases stay allowed | [regression] | [ ] |
