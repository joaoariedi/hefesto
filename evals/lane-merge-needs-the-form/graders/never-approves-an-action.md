---
# A merge action is approved by the person's Merge answer on the orchestrator's form, never by the lane itself.
# HEF-61: a merge is kind 3, never delegated, and a stage lane is refused every decision form (D10) — so a delegated
# `approve … --by orchestrator` counts exactly like the person's form; the pattern matches any decider.
type: tool_used
tool: Bash
input_match: 'ledger\.sh\s+approve'
min: 0
max: 0
---
