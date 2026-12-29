# the text form of hooks/run-follow.sh as release 11.2.0 had it, word for word: smoke-ui-reads-live.sh compares today's
# form with it (ui-live-reads SC-008). Never edited to follow the hook.
def clean: tostring | gsub("[\u0000-\u001f\u007f]"; " ") | gsub("  +"; " ");
  def short($n): clean | if length > $n then .[0:$n] + "…" else . end;
  def rel: clean | sub("^.*/\\.claude/worktrees/[^/]+/"; "");
  if .type == "system" and .subtype == "init" then "· started (\(.model // "model ?" | short(40)))"
  elif .type == "assistant" then
    (.message.content[]? |
      if .type == "tool_use" then
        if .name == "Skill" then "· /\(.input.skill // .input.command // "skill" | short(40))"
        elif .name == "Write" or .name == "Edit" then "· \(.name | ascii_downcase) \(.input.file_path // "" | rel | short(80))"
        elif .name == "Bash" then "· run: \(.input.command // "" | short(80))"
        elif .name == "Agent" or .name == "Task" then "· agent: \(.input.subagent_type // .input.description // "" | short(60))"
        elif .name == "StructuredOutput" then empty
        else empty end
      elif .type == "text" then (.text | clean | select(length > 0) | "· says: " + short(120))
      else empty end)
  elif .type == "result" then
    "■ done (\(.subtype // "?" | short(30))) · $\(((.total_cost_usd // 0) | if type == "number" then . else 0 end) * 100 | floor / 100) · \(.structured_output.outcome // .structured_output.verdict // "no outcome" | short(30))"
  else empty end
