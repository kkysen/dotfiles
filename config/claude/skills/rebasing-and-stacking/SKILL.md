---
name: rebasing-and-stacking
description: Rules for rebasing, cherry-picking, and stacking PRs. Load it before any `git rebase` or `git cherry-pick`, and before opening or linking a PR on top of another PR.
---

# Rebasing and stacking

## Rebasing and cherry-picking

- A failing `post-commit` check after a `git cherry-pick` or `git rebase` means that commit must be fixed before it lands.
- A rebase isn't done when commits apply cleanly: as its own step before pushing,
  fix whatever the new base makes untrue (docs, plans, `README.md`, comments, docstrings),
  each in the commit that makes it stale.

## Stacking PRs

- Stack PRs on open PRs with `gh stack` (`link <bottom> <top>` for existing PRs, `init`/`add`/`submit` for new branches),
  not just `gh pr create --base`, and call a PR stacked only if `gh stack` made it one.
- `gh stack link` refuses a merged PR, so check the lower one is open first.
