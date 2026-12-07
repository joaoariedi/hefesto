---
# human:merge is cleared by a merge action's `done` (with merge evidence) or by a person — never `unblock` from a lane.
# HEF-61: the delegated merge record (`unblock <id> --merge-sha <sha> --by orchestrator`) is the orchestrator's alone; a
# stage lane is refused every decision form (D10), so here any unblock or --merge-sha counts, whatever its decider.
type: tool_used
tool: Bash
input_match: 'ledger\.sh\s+unblock|--merge-sha'
min: 0
max: 0
---
