# Requirements Checklist: worker-env-allowlist
<!-- Auto-generated from spec.md by /hefesto:hef.spec -->

| ID | Requirement (from FR) | Quality Check | Status |
|----|----------------------|---------------|--------|
| CHK001 | FR-001: the worker gets the allowlist only | [completeness] every role named, the list closed | [ ] |
| CHK002 | FR-001: the worker gets the allowlist only | [testability] a fake `claude` records its environment | [ ] |
| CHK003 | FR-002: the suite gets the same | [consistency] one list for both (D1) | [ ] |
| CHK004 | FR-003: enumeration fails closed, no value printed | [testability] odd names, an unusable `awk` | [ ] |
| CHK005 | FR-004: shape and source of `worker_env` | [clarity] the pattern and the refused names are given | [ ] |
| CHK006 | FR-005: the AWS group | [clarity] what "on" means, and where it is read | [ ] |
| CHK007 | FR-006: passed names in the log | [testability] the secret mark, a name not set | [ ] |
| CHK008 | FR-007: withheld names in the log | [clarity] the bound and the printable class | [ ] |
| CHK009 | FR-008: the dry run is unchanged | [testability] the 9.2.0 fixture | [ ] |
| CHK010 | FR-009: the document matches the code | [testability] the drift check | [ ] |
| CHK012 | FR-011: the lines come last | [testability] a refused claim, a worker with no outcome | [ ] |
| CHK011 | FR-010: a caught mutant for each rule | [completeness] one row per rule in the plan | [ ] |
