# Requirements Checklist: next-priority
<!-- Auto-generated from spec.md by /hefesto:hef.spec -->

| ID | Requirement (from FR) | Quality Check | Status |
|----|----------------------|---------------|--------|
| CHK001 | FR-001: `--item-priority` line beats heading token | [completeness] | [ ] |
| CHK002 | FR-001: malformed / conflicting priority refused | [testability] | [ ] |
| CHK003 | FR-002: `--item-position` column + index | [testability] | [ ] |
| CHK004 | FR-003: `--item-owner` comment-stripped line | [testability] | [ ] |
| CHK005 | FR-004: new entry records steering fields atomically | [completeness] | [ ] |
| CHK006 | FR-005: refresh rewrites only three fields | [testability] | [ ] |
| CHK007 | FR-006: non-lane owner ignored with a note | [clarity] | [ ] |
| CHK008 | FR-007: order pinned → priority → column → index → created → id | [testability] | [ ] |
| CHK009 | FR-007: deploy order unchanged | [testability] | [ ] |
| CHK010 | FR-008: prioritize list semantics (end / --first / no duplicates) | [testability] | [ ] |
| CHK011 | FR-009: prioritize person-only refusals | [testability] | [ ] |
| CHK012 | FR-010: finished ids leave the list | [completeness] | [ ] |
| CHK013 | FR-011: `lanes.build` map form validated | [testability] | [ ] |
| CHK014 | FR-012: lane eligibility rule incl. unmapped repo fallback | [testability] | [ ] |
| CHK015 | FR-013: `--lane` refusals (unknown, foreign repo, other lane's name) | [testability] | [ ] |
| CHK016 | FR-014: no `--lane` = no filter | [testability] | [ ] |
| CHK017 | FR-015: `--all` read-only, first line = `next` | [testability] | [ ] |
| CHK018 | FR-016: orchestrate/ship docs call `--lane`, `--all`, `prioritize` | [completeness] | [ ] |
| CHK019 | FR-017: prioritize person form is an ask rule, never allowlisted | [testability] | [ ] |
