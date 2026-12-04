#!/bin/sh

input=$(cat)
runs_in_background=$(printf '%s' "$input" | jq -r '.tool_input.run_in_background // false')
command=$(printf '%s' "$input" | jq -r '.tool_input.command // ""')

without_heredoc_bodies_and_quotes() {
    awk '
        skip { if ($0 ~ "^[[:space:]]*" tag "[[:space:]]*$") skip = 0; next }
        { print }
        match($0, /<<-?[[:space:]]*["\047]?[A-Za-z_][A-Za-z0-9_]*/) {
            tag = substr($0, RSTART, RLENGTH); sub(/<<-?[[:space:]]*["\047]?/, "", tag); skip = 1
        }' | sed -E "s/'[^']*'//g; s/\"[^\"]*\"//g"
}

detaches_a_process() {
    printf '%s\n' "$1" | without_heredoc_bodies_and_quotes |
        grep -Eq '(^[[:space:]]*|[;&|(][[:space:]]*)(nohup|disown|setsid)([[:space:]]|$)|(^|[^&>|<])&([[:space:]]|$)'
}

if [ "$runs_in_background" = "true" ]; then
    reason="Background shells are off."
elif detaches_a_process "$command"; then
    reason="Backgrounding with &, nohup, disown or setsid is off."
else
    exit 0
fi

jq -n --arg r "$reason Start long-running processes in Rex: rex run -s <project> --label <name> --focus=false -- <cmd>, then read them with rex capture -b <block> --trim. Finite commands (tests, builds) run inline without backgrounding. See ~/.dotfiles/agents/processes.md." \
  '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$r}}'
