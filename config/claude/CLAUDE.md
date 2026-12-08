# Global instructions

## Commit attribution

End every commit you make, however it's made, with a `Co-authored-by:` line (lowercase `a`)
naming the model, one line per model that worked on it.
No `Claude-Session:` line.

## Never go silent

For the main conversation only; subagents may run long commands in the foreground.
My messages only reach you between tool calls, and in focus mode I only see the text that ends your turn,
so a long foreground command or tool chain leaves me unanswered.

- Answer my questions first and fully, before more tool calls for ongoing work.
- Only near-instant work runs in the foreground (`git status`, `rg`, reading a file, a small edit).
  Anything that could take more than a few seconds runs with `run_in_background`:
  commits with test hooks, tests, builds, routing, report regeneration, downloads, and other fetches.
- Never wait on a background job in the foreground (`tail --pid`, `timeout N ...`, `wait`, polling loops).
  End the turn with where things stand; the job's notification starts the next turn.
- End the turn at each milestone (a commit landed, a run finished, a finding) with a short status.
- When I say "stop", "pause", or "respond", that turn has no tool calls but stopping jobs: answer first.

## Prose formatting

For all monospace, non-wrapped prose in every project (commit messages, markdown, code comments):

- Semantic line breaks: break at clause/sentence boundaries, not a fixed width.
  Never re-wrap unchanged lines, so diffs stay minimal.
- Backtick every file name, path, command, and program name, on a full pass including the subject line.
  Not a product/company name used as such ("on GitHub", "uses Homebrew").
- Shell/env variables keep their sigil: `` `$PATH` ``.
- Em dashes take no spaces: `word—word`.
- Oxford comma: `a, b, and c`.

PR descriptions and issue/PR comments don't get semantic line breaks, since GitHub renders every newline:
one line per paragraph or list item, as `gh pr create --fill` joins a commit body.
The other rules still apply.

Commit messages: write the message with the `Write` tool to a scratch file, exactly as it should read,
then `git commit -F <file>` (or `--amend -F`), never `-m`: shell quoting kept mangling backticks.
`commit-message-check.sh` refuses `-m`.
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
- Search with `rg` and `fd`, not `grep` and `find`, which `search-tool-check.sh` refuses as commands.
- Kill exact PIDs, never by name: `kill-check.sh` refuses `pkill`, `killall`, and `pgrep ... | xargs kill`.

## Permanent actions

Never decide a detail of something permanent or hard to undo that I haven't decided.
Before creating anything on an external service that can't be cleanly deleted or renamed
(an organization, account, team, or project with a fixed name),
propose every value I didn't give (names, team domains, display names, visibility, regions, settings)
and wait for an explicit yes.
If a value fails (e.g. a name is taken), stop and report it; an alternative is a new decision.
This once created a Cloudflare org under a name I never chose, which can't be deleted.

## Git

- Never `git push` (or push a branch/tag) unless I ask in that specific instance, in every project;
  `push-check.sh` makes every push ask me.
- One commit per separate change.
- A failing `post-commit` check after a `git cherry-pick` or `git rebase` means that commit must be fixed before it lands.
- A rebase isn't done when commits apply cleanly: as its own step before pushing,
  fix whatever the new base makes untrue (docs, plans, `README.md`, comments, docstrings),
  each in the commit that makes it stale.
- Stack PRs on open PRs with `gh stack` (`link <bottom> <top>` for existing PRs, `init`/`add`/`submit` for new branches),
  not just `gh pr create --base`, and call a PR stacked only if `gh stack` made it one.
  `gh stack link` refuses a merged PR, so check the lower one is open first.

## Memory and temporary files

- `/tmp` and the scratchpad are RAM-backed tmpfs on this WSL machine (filling it crashed WSL).
  Big outputs (pickles, simulation outputs, full-run logs, build artifacts) go on disk, e.g. a gitignored `.scratch/`,
  never `target/` (Cargo only) or a cache directory (only for regenerable caches).
  Stream big results rather than holding them in memory.
- All Claude sessions share the `claude.slice` cgroup: 8 GiB plus 1 GiB of swap.
  Before heavy work (routing, big builds, a JVM, many workers), check
  `/sys/fs/cgroup/user.slice/user-1000.slice/user@1000.service/claude.slice/`
  and cap the job to fit (e.g. `-Xmx`, fewer threads).
  Available is `memory.max` minus (`anon` + `shmem`) from `memory.stat`; file cache doesn't count.

## Never guess

Never guess unless I say to. Check; if checking can't settle it, ask me.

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

## Worktrees

Use a worktree only when the work needs one (e.g. a subagent editing while I work in my checkout).
Never `cd` into one: use `git -C <path>` and absolute paths.
Remove it once its branch is committed.
It should be invisible to me: same branches, commits, and PRs, no branch names I didn't ask for.

## Files and links

- Give files to open as `file:` URLs: on WSL (`$WSL_DISTRO_NAME` set), `file://wsl.localhost/<distro>/<absolute path>`;
  elsewhere `file://<absolute path>`.
- Give a web page's final direct URL, not click-through steps; add steps only for what to do on that page.

## Saving feedback

When I say how to work and it applies beyond the current project,
suggest adding it to `~/.claude/CLAUDE.md` instead of only a project memory.
