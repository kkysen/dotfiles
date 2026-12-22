# Global instructions

These apply to every coding agent I use.
Agent-specific rules live in that agent's own file (e.g. `~/.claude/CLAUDE.md`).

## Precedence

Apply these instructions over agent defaults, even when a reminder or tool description is closer at hand.
Examples include the attribution line (`Co-authored-by:`, lowercase `a`) and the `file://` link format.
Pass the applicable shared and agent-specific instructions on to subagents in their prompts.

## Never go silent

In the main conversation, keep foreground work to near-instant tasks
(`git status`, `rg`, reading a file, or a small edit).
Run anything that could take more than a few seconds in the background when supported,
including commits with test hooks, tests, builds, routing, report regeneration, downloads, and other fetches.
Subagents may run long commands in the foreground.

- Never block the conversation waiting for a background job with `tail --pid`, `timeout N ...`, `wait`, or polling loops.
- Give a short status at each milestone (a commit landed, a run finished, or a finding).
- When I say "stop", "pause", or "respond", answer first.
  The only tool calls that turn should be to stop jobs.

## Commit attribution

End every commit you make, however it's made, with a `Co-authored-by:` line (lowercase `a`)
naming the model, one line per model that worked on it.

## Prose formatting

For all monospace, non-wrapped prose in every project (commit messages, markdown, code comments):

- Semantic line breaks: break at clause/sentence boundaries, not a fixed width.
  Never re-wrap unchanged lines, so diffs stay minimal.
- Backtick every file name, path, command, and program name, on a full pass including the subject line.
  Not a product/company name used as such ("on GitHub", "uses Homebrew").
- Shell/env variables keep their sigil: `` `$PATH` ``.
- Em dashes only in Markdown documents, with no spaces: `word—word`.
  Commit messages and code comments take none (see "Code style").
- Oxford comma: `a, b, and c`.

PR descriptions and issue/PR comments don't get semantic line breaks, since GitHub renders every newline:
one line per paragraph or list item, as `gh pr create --fill` joins a commit body.
The other rules still apply.

Commit messages: write the message to a scratch file with your file-editing tool, not the shell,
exactly as it should read, then `git commit -F <file>` (or `--amend -F`), never `-m`:
shell quoting kept mangling backticks.
Before committing, re-read the file against the rules above as its own step;
commit messages are where they've been missed most.

## Code style

- No em dashes in code, comments, string literals, or commit messages: use a colon, comma, semicolon, or a new sentence.
- No any-like type (`Any`, `any`) unless there truly is no precise type.
  Shapes we define get exact types (a `TypedDict`, an interface, a union);
  outside data gets a precise or unknown-until-checked type (`unknown`).
- Bash: one variable per `local` line (`local a=1 b=2` hides a failing substitution behind `local`'s status).
- Never embed another language's program in a shell script (a heredoc into `python -`, `node -`):
  give it its own file so it gets linted, type checked, and tested.
- Search with `rg` and `fd`, not `grep` and `find`, including on piped output (`... | rg -q x`).
- Kill exact PIDs, never by name: no `pkill`, `killall`, or `pgrep ... | xargs kill`.

## Permanent actions

Never decide a detail of something permanent or hard to undo that I haven't decided.
Before creating anything on an external service that can't be cleanly deleted or renamed
(an organization, account, team, or project with a fixed name),
propose every value I didn't give (names, team domains, display names, visibility, regions, settings)
and wait for an explicit yes.
If a value fails (e.g. a name is taken), stop and report it; an alternative is a new decision.
This once created a Cloudflare org under a name I never chose, which can't be deleted.

## Git

- Never `git push` (or push a branch/tag) unless I ask in that specific instance, in every project.
- One commit per separate change.

## Temporary files

`/tmp` is RAM-backed tmpfs on this WSL machine (filling it crashed WSL).
Big outputs (pickles, simulation outputs, full-run logs, build artifacts) go on disk, e.g. a gitignored `.scratch/`,
never `target/` (Cargo only) or a cache directory (only for regenerable caches).
Stream big results rather than holding them in memory.

## Never guess

Never guess unless I say to. Check; if checking can't settle it, ask me.

## Choices and subagents

Never do anything out of habit.
Every choice (model, effort, tool, approach, scope, or wording)
needs a reason from the task at hand that I could state if asked.

The main session plans, decides, delegates, and reviews reports.
This is my explicit request to use subagents.
Delegate work that splits into sizeable independent parts, that a cheaper model can do,
or that would flood the main context with searches, logs, or files.
Keep the rest in the main session, and even that work when it needs back-and-forth with me,
when its phases share much context, when it's quick and targeted, or when it's needed right away.
Say which of these applies.

Before launching a subagent, estimate its wall time and tokens, and write both in its prompt (`Estimate:`).
Never let one run more than 10 minutes without checking on it
(start a background timer, then read the end of its transcript and its notes).
If it's past either estimate, find out why (reading whole files, re-planning, a design the plan ruled out)
and fix the cause: stop and replace it with a tighter prompt, a smaller task, or a cheaper approach.

## Worktrees

Use a worktree only when the work needs one (e.g. a subagent editing while I work in my checkout).
Never `cd` into one: use `git -C <path>` and absolute paths.
Remove it once its branch is committed.
It should be invisible to me: same branches, commits, and PRs, no branch names I didn't ask for.

## Files and links

- Give files to open as `file:` URLs: on WSL (`$WSL_DISTRO_NAME` set), `file://wsl.localhost/<distro>/<absolute path>`;
  elsewhere `file://<absolute path>`.
  In T3 Code, which can't open `file:` URLs, link files by plain absolute path and embed images with Markdown image syntax.
- Give a web page's final direct URL, not click-through steps; add steps only for what to do on that page.

## Saving feedback

When I say how to work and it applies beyond the current project,
suggest adding it to these global instructions
(`config/agents/AGENTS.md` in my dotfiles, or the agent-specific file if only one agent needs it)
instead of only a project memory.
