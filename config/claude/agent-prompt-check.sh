#!/usr/bin/env bash
# A Claude Code `PreToolUse` hook on `Agent` and `SendMessage`:
# refuse an agent launch whose prompt is missing the parts `CLAUDE.md` requires,
# and refuse a message to a running agent that doesn't say it's about that agent's own task.
#
# The rules were already in `CLAUDE.md` ("Choices") and were still broken,
# because nothing checked them at the moment a prompt was written:
# one agent got a whole commit split that had been laid out in parts,
# and new tasks were sent to agents already running, so their contexts kept growing.
# The labels this checks for don't prove the prompt is good,
# but writing each one forces the decision it names to be made on purpose.
set -euo pipefail

input="$(cat)"
tool="$(jq -r '.tool_name' <<<"$input")"

deny() {
    jq -n --arg reason "$1" '{
        hookSpecificOutput: {
            hookEventName: "PreToolUse",
            permissionDecision: "deny",
            permissionDecisionReason: $reason
        }
    }'
    exit 0
}

case "$tool" in
Agent | Task)
    type="$(jq -r '.tool_input.subagent_type // ""' <<<"$input")"
    # `web-fetch` stands in for the WebFetch tool; it's a page read, not delegated work.
    [[ $type == web-fetch ]] && exit 0
    prompt="$(jq -r '.tool_input.prompt // ""' <<<"$input")"
    missing=()
    for label in 'Task:' 'Commits:' 'Model and effort:'; do
        if ! rg -q --fixed-strings --regexp="$label" <<<"$prompt"; then
            missing+=("\`$label\`")
        fi
    done
    # A fork always runs on the main session's model and effort, so it can't set either.
    if [[ $type != fork ]]; then
        for param in model effort; do
            if [[ -z "$(jq -r ".tool_input.$param // \"\"" <<<"$input")" ]]; then
                missing+=("the \`$param\` parameter")
            fi
        done
    fi
    ((${#missing[@]} == 0)) && exit 0
    list="$(printf '%s, ' "${missing[@]}")"
    deny "This agent launch is missing: ${list%, }.
Every agent prompt needs these lines (see \"Choices\" in \`~/.claude/CLAUDE.md\`):
- \`Task:\` the one task this agent does. If the work splits into parts known now, each part gets its own agent.
- \`Commits:\` each commit it should make, one per separate change, or \`none\`.
- \`Model and effort:\` why this model and this effort fit this task specifically (above Opus medium, ask the user first).
Except for a fork, also set the \`model\` and \`effort\` parameters explicitly."
    ;;
SendMessage)
    to="$(jq -r '.tool_input.to // ""' <<<"$input")"
    message="$(jq -r '.tool_input.message // ""' <<<"$input")"
    # A subagent reporting to the main session, or a pure idle subscription, assigns nothing.
    [[ $to == main || -z $message ]] && exit 0
    [[ $message == 'Same task:'* ]] && exit 0
    deny "A message to another agent must start with \`Same task:\`,
saying it's about the task that agent was started for (an answer, a correction, a follow-up on a page it read).
A new task goes to a new agent, never to one already running (see \"Choices\" in \`~/.claude/CLAUDE.md\`)."
    ;;
esac
