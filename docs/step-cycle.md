# The Step Cycle

How the commands hand work to each other, one step at a time, and how big a step can be.

The [README](../README.md#the-step-cycle) has the diagram.

## The stages

### Initialize

`/dev-init`, once per repository, inspects the project and writes its build, test and lint commands and its conventions to `AGENTS.md`.

### Look first, when you need to

- **`/dev-research <question>`** reads this repository and the web, and answers in the chat or writes a plan when code has to change.
- **`/dev-audit`** checks the whole repository for security, data safety and agent readiness, and writes its plan to `.tasks/`.

### Plan

`/dev-plan` writes a task file in `.tasks/`. Scripts do the parts code can decide:

- `plan-input.sh` works out what you passed: a sentence, a file or an issue
- `plan-check.sh` checks that the paths the plan names are real
- `step-budget.sh` sizes each step against `contextTokens`, the selected model's window
- `steps.awk` is the one parser all of them share

For a bug, `/dev-fix <issue>` finds the root cause and writes the plan to `.tasks/fix-<slug>.md`.

### Or plan it for yourself

`/dev-plan-manual` is for a repository that doesn't accept generated code, and for learning a codebase by changing it. It writes the same task file, marked `**Mode:** manual`, then one step's walkthrough at a time as you reach it: where to work, which pattern in the repository to follow, and why, but never code you could paste.

- `/dev-implement` refuses a plan with that marker.
- `/dev-review` reads your code as usual, and hands its findings to you, not to `/dev-fix`.
- `branch.sh` refuses the next step until you have committed the last one yourself.

### Build

`/dev-implement` gives the model exactly one step, through `task-step.sh`, on a stacked branch named `step/<slug>-<n>`. Before the model reads anything, `step-start.sh` cuts the branch and checks the budget. When the branch is refused it prints a `STOP` line, and the skill tells the model to quote it and stop.

### Review

`/dev-review` runs 12 checks against the changed files. If it's clean, go on to `/dev-pr`. If blockers or warnings are left, `/dev-fix` applies the verified findings, one commit per finding.

### Open the pull request

`/dev-pr` pushes the branch and opens the PR, with `Depends on #` when it is stacked on another.

### Answer the review

`/dev-pr-resolve` works through the comments on your own pull request: a verdict for each before any edit, one commit per fix, then a push and a reply. It never merges.

### Next step

`/dev-implement <task-file> --continue`. Before it, choose what happens to the context:

- **`/compact`**, or just stay in the session, to keep the conversation while pruning raw tool output.
- **`/new`** for a fresh session, when the context has grown past about 60k–80k tokens.

What a step learned about the repository is kept between sessions in `.devskills/learned.md`.

## Finding the commands

OpenCode lists skills in its **`/skills`** picker, and the model can load them as tools. The `/` autocomplete is for custom commands, so they don't show up there.

## What each window buys

One step's whole cycle — `/dev-implement` → `/dev-review` → `/dev-fix` → `/dev-pr` in a single
context — measured on this repository at ~9 tokens per line of source, with the four skills'
prompts and their injected facts summing to ~21k:

| Server window | Step cap | One cycle | Verdict |
|---|---|---|---|
| **128k** | 1,572 lines | ~35k tokens (26%) | Comfortable. The whole cycle, with room for retries. |
| **64k** | 786 lines | ~28k tokens (42%) | Fits, with about half the window free. |
| **32k** | 393 lines | ~24.5k tokens (74%) | **Not the full cycle.** Run one skill per session, clearing between them. |

`profile.sh` reads the window from your `opencode.jsonc`: the selected model's `limit.context`. `step-budget.sh` sizes every step against it.

- **A cloud model has no entry there,** because OpenCode knows it already, so the default of 100,000 applies. That's smaller than most cloud windows, and it keeps steps reviewable.
- **`DEV_SKILLS_CONTEXT`** overrides both, for a server configured differently from your config file.

**A step sized for a window you don't have still runs, it just degrades.** At 32k, `/dev-plan`, `/dev-review` and `/dev-pr` work one at a time, not the cycle in one context.
