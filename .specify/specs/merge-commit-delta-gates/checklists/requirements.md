# Requirements Checklist: merge-commit-delta-gates
<!-- Auto-generated from spec.md by /hefesto:hef.spec -->

| ID | Requirement (from FR) | Quality Check | Status |
|----|----------------------|---------------|--------|
| CHK001 | FR-001: parent list = HEAD + every MERGE_HEAD commit, via git-path | [completeness] | [ ] |
| CHK002 | FR-001: linked worktree and `git -C` covered | [testability] | [ ] |
| CHK003 | FR-002: index blob identical to a MERGE_HEAD blob → skipped by both gates | [clarity] | [ ] |
| CHK004 | FR-002: no advisory either for the identical file | [testability] | [ ] |
| CHK005 | FR-003: worst parent measurement is `before`; absent parent = 0 | [completeness] | [ ] |
| CHK006 | FR-004: gate comparisons unchanged (block/advise thresholds) | [consistency] | [ ] |
| CHK007 | FR-005: existing gate cases pass unmodified outside a merge | [testability] | [ ] |
| CHK008 | FR-006: one shared helper; bash 3.2 portable | [consistency] | [ ] |
| CHK009 | FR-007: real conflicted merges in a new sourced smoke part | [testability] | [ ] |
| CHK010 | FR-008: four mutants, each applied and caught | [testability] | [ ] |
| CHK011 | FR-009: rule doc, hook comments, CHANGELOG [Unreleased] | [completeness] | [ ] |
