---
name: file-pr
description: File a concise pull request. Use when the user asks to file, open, or create a PR.
---

# File PR

Before filing, check whether a PR for this branch already exists. Review the
diff locally against the base branch (usually `origin/main`) to make sure its
contents match the goal.

## Title

PR titles become commit messages, so follow the repository's title
conventions. Look at recently merged PRs and Git history for examples. Prefer a
concise, human-readable title that explains why the change matters:

BAD

> ❌ perf(server): negotiate permessage-deflate on the websocket

GOOD

> ✅ perf(server): cut websocket frame size by 70%+ with gzipping

## Description

Open the description with a simple explanation of the problem based on the
user's original prompt, then briefly explain the solution. Do not lead with an
implementation inventory:

BAD

> ❌ Removed implicit workspace carry-over from every "new thread" entry point (cmd+n / cmd+shift+o, sidebar v1/v2 buttons, command palette). New threads inherit only the project from context; branch, worktree, and env mode always come from the configured defaults. Deleted buildContextualThreadOptions, startNewThreadInProjectFromContext, and the v1 sidebar's seed-context machinery.

GOOD

> ✅ My "new worktree" default was ignored when starting new threads on existing worktrees. Super unintuitive. Now your preferences always apply.

End the description with the public model name and harness that made the
changes, for example `Created with <model> in <harness>.` Include subagent
models that wrote part of the change. Use the model name the harness reports.
If model identity is unavailable, name the harness without guessing a model.

## Screenshots

Decide whether the diff changes how the UI looks: styles, classes, components,
design tokens, or CSS. If it does, the PR can't be filed without a
`Screenshots` section, even if no project rule asks for one. If the diff
doesn't change visuals, leave the section out rather than adding an empty
"N/A" one.

Show before (from the PR's base) and after pairs at desktop and mobile widths,
in each theme the change touches, with a short note on what changed in each
pair. If the repo has a screenshot skill, such as
`.agents/skills/ui-screenshots` with `ui-shots --base <PR base> --page <path>`,
use it; otherwise capture them by hand.

Upload images directly with `gh pr create --attach <file>` or
`gh pr edit --attach <file>` (repeatable; append `#<alt text>` to `<file>` for
alt text). Any matching `![alt](<file>)` reference in the body is automatically
rewritten to the uploaded GitHub asset URL, so place references inline in the
`Screenshots` section. Always try `--attach` first instead of assuming `gh`
can't upload images; only fall back to noting the upload failure in the section
and listing the local screenshot paths in your reply if `--attach` fails or
isn't supported in the installed `gh` version. Never leave the section out
silently.

## Artifacts

Use `gh pr-artifact` to attach supporting Markdown or HTML artifacts directly to
the PR when they help reviewers understand the change—for example:

- Visual comparisons (such as before/after screenshots or UI demos)
- Performance analysis
- Architecture diagrams
- Code tours

After opening the PR, publish an artifact with `gh pr-artifact publish <pr> <file>`
(or `--name <name> --body-file <file>`). For Markdown artifacts that reference
local images or videos, pass `--attach <file>` (repeatable) so matching local
references are rewritten to uploaded GitHub asset URLs:

```sh
gh pr-artifact publish <pr> --name <name> --body-file <file> --attach <asset>
```

Re-publishing with the same name updates the existing artifact rather than
creating a duplicate. Always try `gh pr-artifact` first; if the extension is not
installed (`gh extension install github/gh-pr-artifact`) or fails, note the
failure in your reply instead of skipping it silently.

## Submitting

Before submission, check the title, description, quotes, attachments, and
artifacts for secrets and private details.

Open a real PR rather than a draft so review bots run. If `gh pr create` fails
because the GraphQL rate limit is used up, open it through REST with
`gh api repos/<owner>/<repo>/pulls -f title=... -f head=... -f base=... -F body=@<file>`.
