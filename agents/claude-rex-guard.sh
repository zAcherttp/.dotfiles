#!/bin/sh
# Claude Code PreToolUse hook (Bash): refuse to background a process outside
# Rex. Long-running processes belong in a Rex pane; see agents/processes.md.
input=$(cat)
bg=$(printf '%s' "$input" | jq -r '.tool_input.run_in_background // false')
cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // ""')
# Check only what the shell runs: drop heredoc bodies (commit messages, file
# contents) and quoted strings, which may mention & or nohup as plain text.
cmd=$(printf '%s\n' "$cmd" | awk '
    skip { if ($0 ~ "^[[:space:]]*" tag "[[:space:]]*$") skip = 0; next }
    { print }
    match($0, /<<-?[[:space:]]*["\047]?[A-Za-z_][A-Za-z0-9_]*/) {
        tag = substr($0, RSTART, RLENGTH); sub(/<<-?[[:space:]]*["\047]?/, "", tag); skip = 1
    }' | sed -E "s/'[^']*'//g; s/\"[^\"]*\"//g")
reason=""
if [ "$bg" = "true" ]; then
    reason="Background shells are off."
elif printf '%s' "$cmd" | grep -Eq '(^[[:space:]]*|[;&|(][[:space:]]*)(nohup|disown|setsid)([[:space:]]|$)|(^|[^&>|<])&([[:space:]]|$)'; then
    reason="Backgrounding with &, nohup, disown or setsid is off."
fi
[ -z "$reason" ] && exit 0
jq -n --arg r "$reason Start long-running processes in Rex: rex run -s <project> --label <name> --focus=false -- <cmd>, then read them with rex capture -b <block> --trim. Finite commands (tests, builds) run inline without backgrounding. See ~/.dotfiles/agents/processes.md." \
  '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$r}}'
