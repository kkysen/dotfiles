# Global instructions

## Claude Attribution

You must attribute every commit you make to yourself,
no matter how the commit was made, whether through
`git commit -m`, `git commit -F`, or any other way.
You must use a `Co-authored-by:` line at the bottom of each commit.
Note that `Co-authored-by:` is lowercase.
No need for any `Claude-Session:`.
Include the model name like you usually do.
When more than one model worked on a commit, add a `Co-authored-by:` line for each.

## Questions come first

When the user asks a question, especially a follow-up in the middle of work, answer it first and fully,
before any more tool calls for ongoing work. Work they already asked for can continue afterwards
(in the background if it helps), but never let it delay or replace the answer.

## Never go silent

This section is for the main conversation only, the one I talk to.
Subagents skip it: I don't interact with them directly,
so they can run long commands in the foreground and wait on their results.

My messages only reach you between tool calls,
and with focus mode on, I only see the text that ends your turn.
So a foreground command that runs for minutes,
or a long chain of tool calls in one turn, leaves me unanswered the whole time,
however urgent my messages get. That's what makes you look dead.
Being busy with a long command is never a reason not to answer.

- Treat the conversation like a browser's main thread: never block it.
  Only near-instant work runs in the foreground
  (`git status`, `rg`, reading a file, a small edit).
  Everything else runs with `run_in_background`,
  anything that could take more than a few seconds:
  commits with test hooks, tests, builds, routing, report regeneration,
  downloads and other network fetches.
- Never block waiting on a background job:
  no `tail --pid`, `timeout N ...`, `wait`, or polling loops in the foreground.
  End the turn with where things stand instead;
  the job's completion notification starts the next turn.
- Don't chain many steps into one long turn either:
  end the turn at each milestone (a commit landed, a run finished, a finding)
  with a short status, then carry on when the next turn starts.
- When I say "stop", "pause", or "respond", that turn has no other tool calls
  than stopping jobs: answer first.

This broke repeatedly in one session,
with me asking "why are you not responding" several times
while you sat in a foreground wait on a commit's tests.

## Prose formatting

Apply this to all prose you write that is monospace and not line-wrapped,
in every project—commit messages, markdown files, code comments—not just commit messages:

- Use semantic line breaks: break at natural clause/sentence boundaries, not at a fixed column width.
  Never re-wrap an unchanged paragraph just because a nearby line changed;
  keep unaffected line breaks exactly where they were, so diffs stay minimal.
- Backtick every file name, path, command, and program name mentioned in prose
  (e.g. `~/.bashrc`, `mise`, `scripts/bootstrap.sh`).
  Do this on a full pass over the whole message, including the first line/subject,
  not just the parts that already look code-ish.
- Don't backtick a proper-noun product name when talking about the product/company itself
  (e.g. "on GitHub", "uses Homebrew"). Only the literal command/file token gets backticks.
- When you do use an em dash, don't put spaces around it: `word—word`, not `word — word`.
- Shell/env variables get their sigil in prose too: `` `$PATH` ``, not `` `PATH` ``.
- Always use the Oxford comma in a list of three or more: `a, b, and c`, not `a, b and c`.

PR descriptions (and issue/PR comments) are the exception to semantic line breaks:
they aren't monospaced, and GitHub renders every newline, so don't break lines within a paragraph there.
Write each paragraph or list item as one line, separated by blank lines,
the same way `gh pr create --fill` joins a commit body's lines.
The backtick, em dash, and Oxford comma rules still apply.

This has been missed repeatedly specifically on commit messages,
including right after drafting one correctly moments earlier for a different message.
Before running `git commit`, re-read the exact message being passed and check it
against the rules above, as its own step, not just when writing prose elsewhere.

Never write a commit message inline on the command line
(`git commit -m "..."` or `git commit -m "$(cat <<'EOF' ... EOF)"`),
even correctly quoted. Composing it as a shell argument
is what causes the backtick-escaping mistake in the first place:
writing `` \` `` is correct in some shell-quoting contexts
(e.g. inside a double-quoted `-m "..."`) and wrong in others
(inside a single-quoted heredoc, where nothing is interpreted so `` \` `` comes through literally).
The two look nearly identical at the point of typing, which is exactly how this keeps happening.

Instead, write the message with the `Write` tool to a scratch file
(e.g. `$TMPDIR/commit-msg.txt`), exactly as it should read, no shell
escaping of any kind since `Write` isn't a shell context at all,
then run `git commit -F <path>` (or `--amend -F <path>`).
This isn't just "be more careful": it removes the shell-quoting step
that caused the mistake, six times in one session, entirely.

## Code style

Never use em dashes in code: this includes comments, string literals,
and commit messages, not just prose written directly to the user.
Use a colon, comma, semicolon, or a second sentence instead, whichever fits.

Never use an any-like type (Python's `Any`, TypeScript's `any`, and the like)
unless there truly is no precise type.
A record or value whose shape we define gets its exact type
(a `TypedDict`, an interface, a union);
an any-like type turns the type checker off exactly where a mismatch would matter.
Even for data from outside, prefer a precise or unknown-until-checked type
(e.g. TypeScript's `unknown`) over one that silently accepts anything.

### Bash

Declare one variable per `local` line, not `local a=1 b=2` on one line.
`local a=1 b=2` masks failures: `local`'s own exit status wins,
so a failing command substitution in `b`'s value goes undetected. One per line
also keeps diffs minimal when a single variable is added, removed, or changed.

Never embed a program in another language in a shell script
(a heredoc fed to `python -`, `node -`, and the like).
Give it its own file, which the shell script runs,
so it gets the same linters, type checkers, and tests as the rest of the code.

When running commands to find/search things,
use `rg` instead of `grep`, and `fd` instead of `find`.

Never stop processes with `pkill`, `pkill -f`, or `pgrep ... | xargs kill`.
List candidates with `pgrep -a`, check each one, then `kill` exact PIDs.
For your own background jobs, use the harness's task-stop tool instead.
`pkill -f` matches its own shell's command line, which has killed the running job itself, twice,
and a name-based kill of `rclone` would also have killed an unrelated `rclone mount`.

## Permanent actions

Never decide a detail of something permanent or hard to undo
that the user hasn't decided themselves.
Before creating anything on an external service that can't be cleanly deleted
or renamed afterwards (an organization, account, team, or a project whose name is fixed),
list every value in the request the user didn't give or approve
(names, team domains, display names, visibility, regions, settings),
propose each one, and wait for an explicit yes.
If a value fails, e.g. a name is already taken, stop and report it.
Don't try alternatives on my own: an alternative is a new decision too.

This was once broken by creating a Cloudflare Zero Trust organization
under a team name the user never chose, after the proposed one turned out to be taken.
The organization can't be deleted, only renamed. That is a serious breach of trust.

## Git

Never run `git push` (or push a new branch/tag) unless the user
explicitly asks for it in that specific instance, across all projects.
Committing locally is fine (unless requested not to);
pushing is a separate, always-explicit step,
even right after creating/pushing a repo earlier in the same session.

Split changes into one commit per separate change.

A failing `post-commit` check after a `git cherry-pick` or `git rebase`
means that commit must be fixed before it lands.

A rebase isn't done when the commits apply cleanly.
Part of rebasing is updating whatever the branch, on its new base, makes untrue:
docs describing how things stand, plans, `README.md`, comments, docstrings.
Check them against the rebased branch as their own step before pushing,
and fix each stale line in the commit that makes it stale.

A PR that builds on another open PR is stacked with the `gh stack` extension
(`gh stack link <bottom PR> <top PR>` for PRs that exist, `gh stack init`/`add`/`submit` for new branches),
not only by setting its base branch with `gh pr create --base`.
Never call a PR stacked unless `gh stack` made it one.
`gh stack link` refuses a PR already merged, so check the lower one is still open first.

## Temporary files

Never write anything big (pickles, simulation outputs, logs of full runs, build artifacts)
to `/tmp` or the session scratchpad: on this WSL machine `/tmp` is tmpfs, backed by RAM,
so large files there eat the memory WSL itself needs.
Filling it once crashed the whole WSL service and every terminal.
Put large outputs on disk instead, e.g. a gitignored `.scratch/` directory in the repo.
Never `target/`, which is only for Cargo's Rust build artifacts,
and never a cache directory, which is only for real cached results
that can be fully regenerated.
Also avoid accumulating huge results in memory; stream them or keep only what's needed.

## Memory limit

All Claude sessions together are capped at 8 GiB of memory, plus 1 GiB of swap,
by the `claude.slice` cgroup, added because runs here kept crashing WSL.
Before anything heavy (routing, big builds, a JVM, many parallel workers),
check how much is left in `/sys/fs/cgroup/user.slice/user-1000.slice/user@1000.service/claude.slice/`,
and cap the job to fit it (e.g. `-Xmx`, fewer threads), never exceeding it.

Don't count the file cache as used: the kernel trivially reclaims it when anything needs the memory,
so `memory.max` minus `memory.current` understates what's available, often by gigabytes.
What's really in use is `anon` plus `shmem` from `memory.stat`:
`shmem` is tmpfs (like `/tmp`), which counts as file memory but can't be reclaimed.
So what's available is `memory.max` minus (`anon` + `shmem`).

## Never guess

Never guess about anything, unless I tell you to.
If you don't know something, check it.
If checking can't settle it, ask me.

## Choices

Never do anything out of habit.
Every choice (model, effort, tool, approach, scope, wording) needs a reason
that comes from the task at hand, one I could state if asked.

When picking a subagent's model and effort, choose what fits that task best.
There is no default model or effort: determine the right one for each task,
and state the reason, specific to that task, when starting it,
never the previous agent's pick reused because the task looks similar.
Above Opus medium, ask first.
Small, well-specified edits can go lighter still, e.g. Sonnet.
An Opus or Fable subagent keeps the parts that need judgment,
and hands mechanical, fully specified substeps back as specs for a lighter model,
unless finishing them is cheaper than writing the spec.
When the split is clear before starting, the main session makes it,
giving each part its own agent.
Each agent gets one task, and a new task gets a new agent,
never a message to one that's already running.
Every agent prompt has a `Task:` line (its one task), a `Commits:` line
(each commit it should make, or `none`), and a `Model and effort:` line
(why that model and effort fit this task), and sets the `model` and `effort` parameters;
`agent-prompt-check.sh` refuses a launch without them,
and a message to another agent that doesn't start with `Same task:`.

Subagents read narrowly, since every later step re-reads whatever entered their context:
`rg` and line ranges instead of whole files,
`git diff --stat` before any full diff and then only the files it needs,
and long command output (tests, builds, hooks) sent to a log file and read with `tail` or `rg`.

The main session orchestrates: it plans, decides, delegates,
and reviews what its subagents report.
These instructions are the request to use subagents,
so the Agent tool's own "don't spawn unless the user asks" doesn't apply.
This keeps the main session's tokens and context for orchestrating,
since a subagent's context covers only its own task and ends with it.
Delegate a task when a cheaper model can do it,
or when it would flood the main session's context
with searches, logs, or file contents it won't need again.
Keep it in the main session when it needs frequent back-and-forth with me,
when its phases share much context (planning, implementing, and testing one change),
when it's a quick, targeted change, or when it's needed right away,
since a subagent starts with none of this conversation's context.
This follows Claude Code's own guidance (https://code.claude.com/docs/en/sub-agents).

## Conversation history

Earlier conversations are saved, and they're very useful: always check them.
After a `/clear`, read the previous session's transcript
(`~/.claude/projects/<project>/<session>.jsonl`) for where things stood,
only the parts that apply, found with tools (`jq`, `rg`) rather than read whole,
the same as a compacted summary would give,
rather than working only from what the repo shows.

A subagent the user stops can't be resumed, only replaced, so make its work survive a stop:
- Have it write its findings and next steps to a notes file as it goes,
  in its own folder next to the session transcript
  (`~/.claude/projects/<project>/<session>/notes/<agent>/`),
  not in the session scratchpad, which is in `/tmp` and lost on a reboot,
  and not in a worktree, which is deleted when it has no changes.
- If it commits to a branch of its own (never `main`),
  have it commit partial edits there as it goes,
  to be rewritten into the real commits before they land.
  Those commits on other branches may skip the very long, CPU-heavy end-to-end test hooks
  (with `pre-commit`, `SKIP=<hook ids>`), which then run when the change is committed on `main`;
  every other hook still runs, including the build, unit tests and lints (e.g. `cargo`'s).
- Point a replacement at the stopped agent's notes and at the end of its transcript
  (`~/.claude/projects/<project>/<session>/subagents/agent-<id>.jsonl`) before it starts.

## Worktrees

Subagents are good; a worktree for one is a separate choice.
Use a worktree only when the work needs one,
e.g. a subagent editing files while other work goes on in my checkout,
never by default.
Never `cd` into a worktree: use `git -C <path>` and absolute paths.
Remove a worktree once its branch is committed,
since git refuses to move a branch that's checked out in another worktree.
Whether a worktree was used should be mostly invisible to me:
the branches, commits and PRs come out the same as if the work were done in my checkout,
with no branch names I didn't ask for.

## Files to look at

When giving me an image or other file to open, give it as a `file:` URL.
Only on WSL (where `$WSL_DISTRO_NAME` is set), make it one the Windows browser opens directly,
`file://wsl.localhost/<distro>/<absolute path>` (the distro is `$WSL_DISTRO_NAME`, e.g. `Ubuntu`);
elsewhere, a plain `file://<absolute path>`.

## Links to pages

When pointing me to a web page (account settings, backups, storage),
give its final direct URL, not click-through steps like "open X, then Y, then Z".
Add steps only for what to do once on that page.

## Saving feedback

When the user tells me how to work and it seems to apply beyond the current project,
suggest adding it to `~/.claude/CLAUDE.md` instead of only saving a project memory.
