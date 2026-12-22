---
name: delegating
description: How to split work into subagents and write their prompts. Load it before launching any subagent (Agent tool), and before replacing one that was stopped.
---

# Delegating to subagents

## Picking model and effort

There is no default model: choose what fits each task,
and state the reason, specific to that task, in the prompt.
Start Opus 5.6 at `low`; go higher only when `low` has fallen short on that kind of task.
Never reuse the previous agent's pick because the task looks similar.
Effort is its own choice, not a rider on the model's reason:
pick the lowest level the task works at,
and a higher one only for something in the task that the level below would get wrong.
What the prompt already spells out is not such a thing.
"It's the highest allowed without asking" is not a reason.
Above Opus medium, ask the user first.
Small, well-specified edits can go lighter, e.g. Sonnet.
An Opus or Fable subagent keeps the parts that need judgment,
and hands mechanical, fully specified substeps back as specs for a lighter model,
unless finishing them is cheaper than writing the spec.

## Splitting the work

When the split is clear before starting, the main session makes it,
giving each part its own agent.
Each agent gets one task; a new task gets a new agent,
never a message to one already running.

Every prompt has:
- `Task:` its one task, on one line, not pointing to a list of tasks.
- `Commits:` each commit it should make, one per separate change, or `none`.
- `Model:` why that model fits this task.
- `Effort:` why that effort fits this task, and what the level below it would get wrong.
  For `low`, why it's enough.
- `Done when:` the concrete point to stop at, e.g. "matches at normal zoom" or "tests pass".
  Never "as close as possible": an open-ended goal kept one agent polishing
  sub-point details nobody would see, for 280k tokens.
- `Budget:` a cap on tool calls (and image reads, for visual work),
  and to stop and report on hitting it rather than push on.
- `Estimate:` its expected wall time and tokens, checked against at least every 10 minutes while it runs.
- `Why not Sonnet:` for an Opus or Fable `model`, what in this task needs more.

It also sets the `model` and `effort` parameters (except for a fork).
`agent-prompt-check.sh` refuses a launch without these,
a prompt whose `Task:` bundles several tasks,
and a message to another agent that doesn't start with `Same task:`.

## Checking work cheaply

Have subagents check their work the cheapest way that settles it:
a text diff, a page count, or a test before an image.
Images cost far more tokens than text, so a visual check reads few of them,
on disk, not in tmpfs.
A goal finer than the user can see ("pixel-perfect", "within a point")
needs the user's say-so before it goes in a prompt.

## Reading narrowly

Tell subagents to read narrowly, since every later step re-reads whatever entered their context:
`rg` and line ranges instead of whole files,
`git diff --stat` before any full diff and then only the files needed,
and long command output (tests, builds, hooks) sent to a log file and read with `tail` or `rg`.

## Surviving a stop

A subagent the user stops can't be resumed, only replaced, so make its work survive a stop:
- It writes its findings and next steps to a notes file as it goes,
  in `~/.claude/projects/<project>/<session>/notes/<agent>/`,
  not the session scratchpad (in `/tmp`, lost on a reboot)
  and not a worktree (deleted when it has no changes).
- If it commits to a branch of its own (never `main`),
  it commits partial edits there as it goes,
  to be rewritten into the real commits before they land.
  Those commits may skip the very long, CPU-heavy end-to-end test hooks
  (with `pre-commit`, `SKIP=<hook ids>`), which then run when the change is committed on `main`;
  every other hook still runs, including the build, unit tests, and lints.
- A replacement is pointed at the stopped agent's notes
  and the end of its transcript (`~/.claude/projects/<project>/<session>/subagents/agent-<id>.jsonl`)
  before it starts.
