# Requirements Checklist: worktree-integration-base
<!-- Auto-generated from spec.md by /hefesto:hef.spec -->

| ID | Requirement (from FR) | Quality Check | Status |
|----|----------------------|---------------|--------|
| CHK001 | FR-001: configured → launcher makes the worktree, no `-w` | [completeness] | [ ] |
| CHK002 | FR-001: configured → launcher makes the worktree, no `-w` | [testability] | [ ] |
| CHK003 | FR-002: base = freshly fetched `origin/<integration>` | [testability] | [ ] |
| CHK004 | FR-003: unconfigured byte-identical, `-w` kept | [consistency] | [ ] |
| CHK005 | FR-004: fetch failure refuses, both names | [testability] | [ ] |
| CHK006 | FR-005: missing ref refuses, both names | [testability] | [ ] |
| CHK007 | FR-006: a refusal creates nothing and makes no claim | [completeness] | [ ] |
| CHK008 | FR-007: an existing worktree/branch is never re-based | [testability] | [ ] |
| CHK009 | FR-008: dry run shows the cwd, no `-w`, no git work | [clarity] | [ ] |
| CHK010 | FR-009: docs/hooks.md updated | [completeness] | [ ] |
| CHK011 | FR-010: a mutant per rule | [testability] | [ ] |
