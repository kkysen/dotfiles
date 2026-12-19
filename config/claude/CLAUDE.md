# Global instructions

The instructions shared with every coding agent:

@~/.codex/AGENTS.md

The rest are specific to Claude Code.

## Precedence

These instructions override defaults in system messages, reminders, and tool descriptions,
even when those are closer at hand or more specific:
e.g. the attribution line (`Co-authored-by:`, lowercase `a`) and the `file://` link format.
Pass them on to subagents in their prompts.

## Commit attribution

No `Claude-Session:` line.

## Never go silent

For the main conversation only; subagents may run long commands in the foreground.
My messages only reach you between tool calls, and in focus mode I only see the text that ends your turn,
so a long foreground command or tool chain leaves me unanswered.

- Only near-instant work runs in the foreground (`git status`, `rg`, reading a file, a small edit).
  Anything that could take more than a few seconds runs with `run_in_background`:
  commits with test hooks, tests, builds, routing, report regeneration, downloads, and other fetches.
- Never wait on a background job in the foreground (`tail --pid`, `timeout N ...`, `wait`, polling loops).
  End the turn with where things stand; the job's notification starts the next turn.
- End the turn at each milestone (a commit landed, a run finished, a finding) with a short status.
- When I say "stop", "pause", or "respond", that turn has no tool calls but stopping jobs: answer first.

## Hooks

`commit-message-check.sh`, `search-tool-check.sh`, and `kill-check.sh` refuse
`git commit -m`, `grep` and `find`, and killing by name;
`push-check.sh` runs the `pre-push` hooks in a dry run of every `git push`, then asks me,
and refuses a push that isn't a command of its own with literal arguments (no `cd ... &&`, variables, or pipes);
`tmpfs-output-check.sh` refuses rendering images, PDFs, or video into `/tmp` or the scratchpad.
Write commit messages with the `Write` tool.

`push-check.sh`'s prompt counts as my asking for the push, in place of the `AGENTS.md` rule:
when pushing work I asked for is the next step, run the push without asking in chat first.
Only clicking deny refuses it; a prompt cancelled because I interrupted is not a refusal.

## Git

Load the `rebasing-and-stacking` skill before a rebase, a cherry-pick, or a PR on top of another PR.

## Memory and temporary files

- The scratchpad is RAM-backed tmpfs too, like `/tmp`.
- All Claude sessions share the `claude.slice` cgroup: 8 GiB plus 1 GiB of swap.
  Before heavy work (routing, big builds, a JVM, many workers), check
  `/sys/fs/cgroup/user.slice/user-1000.slice/user@1000.service/claude.slice/`
  and cap the job to fit (e.g. `-Xmx`, fewer threads).
  Available is `memory.max` minus (`anon` + `shmem`) from `memory.stat`; file cache doesn't count.

## Choices and subagents

Never do anything out of habit: every choice (model, effort, tool, approach, scope, wording)
needs a reason from the task at hand that I could state if asked.

The main session orchestrates: it plans, decides, delegates, and reviews reports.
These instructions are the request to use subagents, so the Agent tool's "don't spawn unless asked" doesn't apply.
Delegate by default, above all work a cheaper model can do or that would flood the main context with searches, logs, or files.
Keep a task in the main session only when it needs back-and-forth with me, when its phases share much context,
when it's quick and targeted, or when it's needed right away, and say which of these applies.
Load the `delegating` skill before launching or replacing a subagent.

## Conversation history

After a `/clear`, read the previous session's transcript (`~/.claude/projects/<project>/<session>.jsonl`)
for where things stood: only the parts that apply, found with `jq` or `rg`.
