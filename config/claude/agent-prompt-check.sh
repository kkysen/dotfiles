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
# `Done when:`, `Budget:`, and `Why not Sonnet:` came after an open-ended Opus agent,
# bundling four fixes and told to match a PDF "as closely as possible",
# spent 280k tokens on details nobody could see.
# `Model and effort:` became separate `Model:` and `Effort:` lines
# after prompts justified only the model and set effort to the highest level allowed without asking.
# `Estimate:` (wall time and tokens) came after an Opus agent read whole files and re-planned for 24 minutes
# with nothing to compare its use against, so nobody noticed until it was stopped.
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
    model="$(jq -r '.tool_input.model // ""' <<<"$input")"
    missing=()
    labels=('Task:' 'Commits:' 'Done when:' 'Budget:' 'Estimate:')
    # A fork runs on the main session's model and effort, so it has neither choice to justify.
    if [[ $type != fork ]]; then
        labels+=('Model:' 'Effort:')
        # Sonnet is the default; a pricier model has to say why Sonnet won't do.
        if [[ $model =~ opus|fable ]]; then
            labels+=('Why not Sonnet:')
        fi
    fi
    for label in "${labels[@]}"; do
        if ! rg -q --fixed-strings --regexp="$label" <<<"$prompt"; then
            missing+=("\`$label\`")
        fi
    done
    # One task per agent: a second `Task:` line, or a `Task:` line that points to a list
    # ("fix the differences listed below", "do the following:"),
    # means several tasks were bundled into one agent.
    task_lines="$(rg --count '^\s*\**Task:' <<<"$prompt" || true)"
    if [[ ${task_lines:-0} -gt 1 ]] ||
        rg -q -i '^\s*\**Task:(.*:\s*$|.*\b(below|following)\b)' <<<"$prompt"; then
        missing+=("a single \`Task:\` (this prompt bundles several tasks; give each its own agent)")
    fi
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
Every agent prompt needs these lines (see the \`delegating\` skill):
- \`Task:\` the one task this agent does, on one line. If the work splits into parts known now, each part gets its own agent.
- \`Commits:\` each commit it should make, one per separate change, or \`none\`.
- \`Model:\` why this model fits this task specifically.
- \`Effort:\` why this effort fits this task, and what the level below it would get wrong (for \`low\`, why it's enough); above Opus medium, ask the user first.
- \`Done when:\` the concrete point to stop at, e.g. \"matches at normal zoom\" or \"tests pass\", not \"as close as possible\".
- \`Budget:\` a cap on tool calls (and on image reads, for visual work), and what to do on hitting it: stop and report.
- \`Estimate:\` its expected wall time and tokens, to check it against every 10 minutes.
- \`Why not Sonnet:\` (only for an Opus or Fable \`model\`) what in this task needs more than Sonnet.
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
A new task goes to a new agent, never to one already running (see the \`delegating\` skill)."
    ;;
esac
