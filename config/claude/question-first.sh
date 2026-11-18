#!/usr/bin/env bash
# A Claude Code `UserPromptSubmit` hook: when the prompt has a `?`,
# remind Claude to answer the question before doing anything else.
#
# The rule is already in `CLAUDE.md` ("Questions come first"),
# but it kept being broken mid-task: a subagent's report or more work arrived,
# and the answer never went out.
# A `?` alone doesn't make a question (it may be in pasted code or a URL),
# so the reminder leaves that judgment to Claude.
set -euo pipefail

prompt="$(jq -r '.prompt // ""')"
[[ $prompt == *'?'* ]] || exit 0

jq -n '{
  hookSpecificOutput: {
    hookEventName: "UserPromptSubmit",
    additionalContext: (
      "This message contains a \"?\". First decide whether the user actually asked a question you need to answer "
      + "(not a \"?\" inside pasted code, a URL, or quoted text). "
      + "If they did, answer it fully in your next reply, ending the turn with that answer, "
      + "before any other work: no more tool calls than the answer itself needs, "
      + "no reviewing subagent reports, committing, or starting the work the same message asks for. "
      + "Work the message also asks for can go to background agents, launched in the same turn. "
      + "If a subagent report or other event arrives while the question is still unanswered, answer the question first."
    )
  }
}'
