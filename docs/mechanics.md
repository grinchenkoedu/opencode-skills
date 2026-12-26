# Mechanics & Guardrails

What runs around the model while it works, and why each part exists. "The bench" below is the [pi-dev-skills benchmark](https://github.com/matasarei/pi-dev-skills/blob/main/bench/space-city/results.md), where the shared scripts were measured with a local model. Nothing here has been benchmarked under OpenCode.

- [The guard](#the-guard): [refusals](#what-it-refuses), [repairs](#what-it-repairs), [loops](#loops), [hints](#hints-it-adds)
- [What you type](#what-you-type)
- [Tests](#tests): [verdict line](#one-verdict-line), [red first](#red-first), [open tests](#open-tests), [clean clone](#the-clean-clone-check)
- [Steps and branches](#steps-and-branches)
- [Checking the model's claims](#checking-the-models-claims)
- [Limits on what the model reads](#limits-on-what-the-model-reads)
- [How this toolkit is tested](#how-this-toolkit-is-tested)

## The guard

`lib/dev-guard.js` is an OpenCode plugin that sees every tool call before it runs. OpenCode has no per-skill hook, so it is on in every session, with or without a skill.

### What it refuses

| Refused | Details |
|---|---|
| **Risky git** | force pushes, amended commits, skipped hooks, pushes to `main`/`master` or the profile's base branch, commits on the base branch |
| **Losing uncommitted work** | `git checkout`, `restore`, `reset --hard`, `switch -f` or `clean`, but only when there is work to lose (`lib/discard.js` asks git first). `git clean -x` and `git stash drop` or `clear` are always refused |
| **Decisions a person makes** | `gh pr merge`, `gh pr review --approve`, `gh release` changes, `gh workflow run`, `enable` or `disable` |
| **`sed -i`** | it points to `edit` instead |
| **A `write` that changes nothing** | OpenCode would report success, and the model would take that for a fix it never made |
| **Reading a directory as a file** | it points to `glob` or `ls` |

**Why `sed -i`?** In the bench every one was an edit-sized change written as a pattern over the whole file. On macOS all 14 failed, because BSD sed reads the word after `-i` as a backup suffix.

### What it repairs

The argument mistakes local models make most:

- an unescaped backslash in a `grep` pattern
- a file passed to `glob` as its directory
- a shell timeout in seconds, where OpenCode wants milliseconds; anything under 30 seconds is raised to 30
- line endings that differ from the file

### Loops

Calls are counted per session, from the last thing you typed (`lib/loops.js`). The guard refuses:

- the same call three times in a row
- the same `edit` twice in a row
- a short cycle: 12 calls that are only two or three different ones taking turns

**The third such refusal within 40 calls ends the run**, and a notice says why. In the bench, refusing alone didn't always stop a loop. Type anything to go on.

### Hints it adds

| After | It adds | Source |
|---|---|---|
| a syntax error in a JS/TS file | which block never closes, and the line its close belongs before | `lib/brackets.js` |
| `tsc` errors | each line `tsc` names, as the file holds it now | `lib/tsc-lines.js` |
| an `edit` whose text wasn't found | which line stops matching, and what the file has there | `lib/edit-miss.js` |
| the fifth failing test run of a `/dev-implement` step | the offer of [`test-open.sh`](#open-tests) | `lib/failing-runs.js` |

**Why?** vitest reports `Unexpected end of file` at the file's last line, and the bench's model spent 30–40 calls looking for a missing `});`.

The missed-edit hint goes into the next request to the model, so you won't see it in the chat: OpenCode doesn't run a plugin's after-hook when a tool fails.

## What you type

OpenCode puts the text typed after a command into the skill's own command lines, and a shell runs the result. So each skill hands it over in a quoted heredoc through `lib/args.sh`, and an apostrophe, a `;` or a `$(…)` is only text. A path in quotes, `my\ plan.md` and `~/` work as in a terminal.

**One limit:** a backtick ends the command early, because that is where OpenCode ends it. The text is cut there and the rest stands below the output.

## Tests

### One verdict line

`lib/test.sh` picks `test` or `testScoped` from the profile, wraps it in `timeoutTool`, runs it, and prints one line with the runner's own summary:

| Verdict | Means |
|---|---|
| `TEST PASS \| OK (43 tests, 118 assertions)` | everything passed |
| `TEST FAIL \| …` | something failed |
| `TEST OPEN \| … \| open: <name>` | only recorded [open tests](#open-tests) fail |
| `TEST MISSING — …` | the project has no test command |
| `TEST TIMEOUT — …` | no result in time, which is a failure |

Below a failure come the runner's last 20 lines and, when they leave it out, what broke: up to five different errors, each under the name of the first test it broke. A null `timeoutTool` is declared in the verdict, not dropped silently.

**Why?** These decisions used to be prose in three separate skills, and a model that dropped one of them reported "tests pass" with nothing behind it.

### Red first

A test written after the code can pass either way, so a green line alone never proves it means anything. `lib/test.sh --red <name>` runs a step's test before its code exists, and says whether it failed as a test:

| Verdict | Means |
|---|---|
| `RED PROVEN \| …` | at least one test ran and failed |
| `RED NOT PROVEN — …` | it passed |
| `RED UNCLEAR \| …` | a parse, collection or build error, or an unrecognised runner |
| `RED UNCLEAR — no testScoped …` | the profile has no `testScoped` carrying `{name}` |

- **In the plan:** every step has a `Red:` line, the test that must fail first or `none — <reason>`. `plan-check.sh` refuses a step without it.
- **In the build:** `/dev-implement` writes that test before any production line.
- **In the review:** the verdict is kept in `.devskills/red-result`, and `/dev-review` (C11) and `/dev-pr` read it there, not from the model.

A red record counts only on the branch it was recorded on, with its commit at or behind HEAD. So run red after the step branch is cut, and don't rename the branch afterwards.

### Open tests

A model can write a test that can never pass and not see it, and a step that won't tick blocks every step after it. So `lib/test-open.sh` can record a failing test as open, **as long as the step added it**. A test that was there before can't be opened. The guard offers it to the model once per step, on the fifth failing run. You can also run it yourself.

An open test stays in and keeps failing. `test.sh` says `TEST OPEN`, the step can be committed and ticked, and `/dev-pr` still refuses until the test passes. Nothing can tell a wrong test from a real bug here, which is why it's flagged and not passed: a real bug can go on to the next step, named in its report.

### The clean-clone check

`lib/verify-clean.sh` clones HEAD somewhere empty and runs the profile's test command there. A suite then can't pass because of an uncommitted file, a stale install or a cached artefact. It needs no network, forge or remote.

It's slower than `test.sh` by a clone, so it never runs by itself. Run it before a pull request, or whenever the profile says `verification: local-only`.

## Steps and branches

**Ticking a step.** `lib/tick.sh <task-file> <n> "<what landed>"` rewrites `N. [ ] title` as `N. [x] title — what landed`. A step left unticked is a step the next run builds again, so it doesn't guess:

- a step written in any other shape is refused
- a second tick does nothing
- it answers `TICK refused` while anything but the task file is uncommitted, and names the files, so a ticked step is one the next step can start from
- it runs the type check, and answers `TICK refused` for errors in files the step changed. Errors in other files refuse it only when the step before ticked with clean types; otherwise they're listed, for the report. A check that can't run is said to be `not checked` and refuses nothing

**What a step is shown.** `lib/task-step.sh` prints the whole plan's criteria and one step, so it adds two things:

- **Not now:** the titles of the later steps. Without them the bench's model built step 3 during step 2 in 3 of 6 runs.
- **Commands:** the step's `Check:` and the type check (`typecheck` in the profile), as they run in the project's container. A `Check:` that is one scoped test is given as a `test.sh --scoped` call: handed the raw command, the bench's model never ran `test.sh`.

A profile written before this has no `typecheck`; `lib/profile.sh --reprofile` adds it.

**Stacked branches.** `lib/branch.sh <task-file> <n>` cuts `step/<slug>-<n>` from the previous step's branch when it exists, and from the base branch otherwise. That is what makes the pull requests stack: with the wrong base, a step's PR would show every earlier step's diff too. An existing branch is switched to, never cut again. A switch is refused while the tree is dirty, so half of one step can't follow into another step's PR.

## Checking the model's claims

- **Findings:** `lib/findings-check.sh` compares quoted code with the files on disk, and drops findings whose quote isn't there.
- **Routes:** `lib/http-check.sh` checks an HTTP response beyond its status code: connection failures, a redirect to a login page, empty pages, framework error screens (in English), missing expected content, and crash or traceback signatures for PHP, Python, Node, Java, Go, Ruby and SQL engines.
- **Security leads:** `lib/security-sweep.sh` greps the changed lines, or the whole repository with `--all`, for risky patterns. Its hits are leads for `/dev-review` and `/dev-audit` to check, not findings.

## Limits on what the model reads

- **The review queue:** `lib/changed.sh` collapses build and vendor output to a count and caps the queue at 200 entries (`DEV_SKILLS_QUEUE_CAP`), and says when it cut something. An un-ignored `build/` directory once took the queue from three lines to three hundred. It's ordered by risk, so what gets cut is the least risky.
- **The skills:** each `SKILL.md` is capped at 90 lines and `5,000 bytes`, enforced by `evals/skills/size.sh`.

## How this toolkit is tested

```bash
bash evals/run-all.sh             # every suite; exits non-zero if any failed
bash evals/lib/<script>.sh        # one suite
shellcheck --severity=warning lib/*.sh install.sh evals/*.sh evals/*/*.sh
```

| Part | Covered by |
|---|---|
| The guard's rules and hints | `evals/guard/cases.sh`, `evals/guard/discard.sh`, `evals/guard/session.sh` |
| What the model reads, typed text included | `evals/skills/injected.sh`, `evals/lib/args.sh` |
| The size of each skill | `evals/skills/size.sh` |

OpenCode runs the installed files, not the checkout, so run `./install.sh` after a change. Then `opencode debug skill` shows what loaded, and `opencode debug skill --print-logs` shows plugin errors.
