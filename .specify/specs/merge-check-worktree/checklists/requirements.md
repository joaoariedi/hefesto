# Requirements Checklist: merge-check-worktree
<!-- Auto-generated from spec.md by /hefesto:hef.spec -->

| ID | Requirement (from FR) | Quality Check | Status |
|----|----------------------|---------------|--------|
| CHK001 | FR-001: checks run in a worktree at the pinned head, all three paths | [completeness] | [ ] |
| CHK002 | FR-001: each path has a test that the check saw the PR's tree | [testability] | [ ] |
| CHK003 | FR-002: fetch of origin and of the PR ref before creation | [completeness] | [ ] |
| CHK004 | FR-003: worktree HEAD verified equal to the pinned SHA | [testability] | [ ] |
| CHK005 | FR-004: removal on every exit path, each enumerated | [completeness] | [ ] |
| CHK006 | FR-004: one assertion per exit path (SC-005) | [testability] | [ ] |
| CHK007 | FR-005: creation failure is a refusal with a sanitised reason, never a pass | [clarity] | [ ] |
| CHK008 | FR-006: deterministic path, outside the working tree, passes check_path_plain | [consistency] | [ ] |
| CHK009 | FR-007: stale sweep bounded to the hefesto-owned directory | [security] | [ ] |
| CHK010 | FR-008: shared clone unchanged (HEAD, index, working tree) | [testability] | [ ] |
| CHK011 | FR-009: no worktree when no checks are configured | [completeness] | [ ] |
| CHK012 | FR-010: existing merge-auto grant still matches | [consistency] | [ ] |
| CHK013 | FR-011: docs and orchestrator form describe the new {repo_path} | [completeness] | [ ] |
| CHK014 | FR-012: CHANGELOG [Unreleased] entry | [completeness] | [ ] |
| CHK015 | SC-008: one caught mutant per rule | [testability] | [ ] |
