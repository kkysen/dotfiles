# Global instructions

The instructions shared with every coding agent:

@~/.codex/AGENTS.md

The rest are specific to Claude Code.

## Commit attribution

No `Claude-Session:` line.

## Never go silent

My messages only reach you between tool calls, and in focus mode I only see the text that ends your turn,
so a long foreground command or tool chain leaves me unanswered.

Use `run_in_background` for long commands in the main conversation.
End the turn at each milestone with a short status.
When a background job is running, its notification starts the next turn.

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

## Subagents

Load the `delegating` skill before launching or replacing a subagent.

## Conversation history

After a `/clear`, read the previous session's transcript (`~/.claude/projects/<project>/<session>.jsonl`)
for where things stood: only the parts that apply, found with `jq` or `rg`.
