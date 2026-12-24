# Requirements Checklist: suite-tiers
<!-- Auto-generated from spec.md by /hefesto:hef.spec -->

| ID | Requirement (from FR) | Quality Check | Status |
|----|----------------------|---------------|--------|
| CHK001 | FR-001: no flag = behaviour tier only | [testability] | [ ] |
| CHK002 | FR-002: `--mutants` = every mutation check + needed fixtures | [completeness] | [ ] |
| CHK003 | FR-003: `--all` = both, same set as pre-split | [testability] | [ ] |
| CHK004 | FR-004: no mutation check dropped; folded ones become their own | [completeness] | [ ] |
| CHK005 | FR-005: mutation check gated on its fixture in the same run | [testability] | [ ] |
| CHK006 | FR-006: failed fixture → "not run", never survived/caught | [negative case] | [ ] |
| CHK007 | FR-007: declared target at registration | [clarity] | [ ] |
| CHK008 | FR-008: `--for` whole-path equality, `./` normalised | [negative case] | [ ] |
| CHK009 | FR-009: usage errors exit 2, nothing runs | [error path] | [ ] |
| CHK010 | FR-010: `--changed [ref]` = behaviour + mutants of changed files | [testability] | [ ] |
| CHK011 | FR-011: unresolvable base exits 2, no silent fallback | [error path] | [ ] |
| CHK012 | FR-012: `--mutants --list` without running | [testability] | [ ] |
| CHK013 | FR-013: target missing/nonexistent is a FAIL | [negative case] | [ ] |
| CHK014 | FR-014: per-tier summary | [clarity] | [ ] |
| CHK015 | FR-015: four parallel CI jobs, behaviour names kept | [completeness] | [ ] |
| CHK016 | FR-016: builder/verify/orchestrator run `--changed`; documented | [completeness] | [ ] |
| CHK017 | FR-017: contributing docs + header guidance | [completeness] | [ ] |
| CHK018 | FR-018: a caught mutant per tier rule | [testability] | [ ] |
| CHK019 | FR-019: live tier, cleanup, hermetic gh, cnf hold in every tier | [regression] | [ ] |
