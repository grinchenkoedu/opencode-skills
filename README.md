# opencode-skills

<p>
  <a href="https://opencode.ai"><img src="https://img.shields.io/badge/OpenCode-1B1B1B?style=for-the-badge" alt="OpenCode" /></a>
  <img src="https://img.shields.io/badge/Cloud_%26_Local-6E56CF?style=for-the-badge" alt="Cloud & Local" />
  <img src="https://img.shields.io/badge/Docker-2496ED?style=for-the-badge&logo=docker&logoColor=white" alt="Docker" />
  <a href="https://github.com/grinchenkoedu/opencode-skills/actions/workflows/checks.yml"><img src="https://img.shields.io/github/actions/workflow/status/grinchenkoedu/opencode-skills/checks.yml?style=for-the-badge&label=Checks" alt="Checks" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-3DA639?style=for-the-badge" alt="License: MIT" /></a>
</p>

Development skills for [OpenCode](https://opencode.ai) built for **any cloud or local model**.

Instead of relying on fragile multi-variable reasoning and prompt guesswork, these skills compute facts before prompts run, replace subjective scoring with binary yes/no checks, verify code quotes mechanically, and advance work one discrete step at a time.

---

## Why a Harness

A small local model can write the code. What it's bad at is finishing: it repeats a failing command, ticks work it hasn't committed, or says "tests pass" with nothing behind it. So scripts decide what scripts can decide, and the model does one step at a time.

**Measured on the sister project, not here.** [pi-dev-skills](https://github.com/matasarei/pi-dev-skills#why-a-harness) shares most of these scripts, and has a benchmark: the same three-step task on a local model (Bonsai 27B), three runs with the skills and three with the plain agent.

| Pi with Bonsai 27B, 3 runs each | Plain Pi | With pi-dev-skills |
|---|---|---|
| Runs fully finished | 1 of 3 | **3 of 3** |
| Average time for the whole task | 63 min | **36 min** |
| Commits made, one asked for per step | 1 of 9 | **9 of 9** |

Both sides passed all the hidden tests, so the difference is in finishing, not in the code. Part of it comes from Pi extensions that OpenCode has no equivalent for, and a stronger cloud model may need the harness less. **Nobody has run this comparison on OpenCode yet.**

---

## Recommended Models

`opencode-skills` works with any model OpenCode can use. These are good starting points, and none of them is benchmarked here.

| Cloud model | ID in `opencode.jsonc` | Good for |
|---|---|---|
| **DeepSeek V4.1 Flash** | `deepseek/deepseek-flash` | low cost, fast tool calling |
| **Gemini 4 Hydrogen** | `google/gemini-4-hydrogen` | large window, reliable edits; the default in the file |
| **Claude Haiku 5.5** | `anthropic/claude-haiku-5-5` | low cost, dependable instruction following |
| **Qwen3 Coder** | `openrouter/qwen/qwen3-coder` | code generation and diff analysis |

**Local models** work too, though for a local-first setup we recommend [pi-dev-skills](https://github.com/matasarei/pi-dev-skills):

| Local model | ID in `opencode.jsonc` | Good for |
|---|---|---|
| **Inkling 2 Mini** | `lmstudio/thinkingmachines/inkling-2-mini` | first choice when the hardware fits it (32–48 GB) |
| **[Prism Bonsai 27B](https://lmstudio.ai/models/prism-ml/bonsai-27b)** | `lmstudio/prism-ml/bonsai-27b` | a lighter fallback |

> **Running locally?** Set your model server's context window to **64k or 128k**. Tool calling degrades or loops at the default 4k or 8k. See [What each window buys](docs/step-cycle.md#what-each-window-buys).

---

## Installation & Setup

```bash
git clone https://github.com/grinchenkoedu/opencode-skills.git
cd opencode-skills

# Install globally (to ~/.config/opencode)
./install.sh

# Or install for current project only (to ./.opencode)
./install.sh --project
```

### Requirements
* **OpenCode** with skills support.
* **Git** and **Bash** (macOS, Linux, or WSL on Windows. Native Windows Git Bash is unsupported).
* **GitHub CLI (`gh`)** for pull request skills (`gh auth login`).
* **Docker** (recommended — skills run tests inside project containers by default).

> **Invoking skills**: open the **`/skills`** picker. They don't autocomplete on `/`, which OpenCode keeps for custom commands.

---

## Configuration

Copy [**`opencode.jsonc`**](opencode.jsonc) to `~/.config/opencode/opencode.jsonc`, or to your project's `.opencode/opencode.jsonc`, and set `"model"` to the one you use:

```jsonc
"model": "google/gemini-4-hydrogen"
```

The file also has entries for two local models, temperature 0, and permissions for the `plan` and `build` agents. [Configuration](docs/configuration.md) explains each part.

---

## The Skills & The Step Cycle

| Command | Purpose | Code Modified? |
|---|---|---|
| `/dev-init` | Detects project stack and writes repo conventions to `AGENTS.md` | Yes (`AGENTS.md`) |
| `/dev-audit` | Audits the whole repo for security, quality, and agent readiness into `.tasks/` | No |
| `/dev-research <query>` | Investigates repo + upstream docs/issues; outputs TL;DR or `.tasks/*.md` | No |
| `/dev-plan <request>` | Investigates code, sizes steps against budget, writes `.tasks/*.md` | No |
| `/dev-plan-manual <request>` | Plans work **you** write by hand, one walkthrough at a time as you reach it | No |
| `/dev-implement <task>` | Builds one discrete step from the task file, commits it, ticks it off, and stops | Yes |
| `/dev-review` | Runs 12 yes/no checks on changed files with mechanical quote verification | No |
| `/dev-fix [<issue>\|<file>]` | Plans verified bug fixes into `.tasks/`, or applies post-review findings | Yes |
| `/dev-pr` | Pushes the step branch, opens stacked PR with `Depends on #` | No |
| `/dev-pr-resolve [<pr>]` | Triages review comments on your own PR, fixes, pushes, and replies | Yes |
| `/dev-verify` | Runs test suites and exercises runtime behaviour inside Docker containers | No |
| `/dev-pr-review <pr>` | Reviews an external PR against a structured checklist | No |

### The Step Cycle

```
   /dev-init ──▶ /dev-plan ──▶ /dev-implement ──▶ /dev-review ──────────────▶ /dev-pr
(once per repo)                       ▲                 │                         │
                                      │        (unfixed findings)                 │
     /dev-fix ────────────────────────┤                 ▼                         │
(bug/issue plan)                      │             /dev-fix                      │
                                      │             (apply)                       │
                                      │                 │                         │
                                      └─────────────────┴── (next: --continue) ───┘
                                                            (pre-step: /compact or /new)

   /dev-plan-manual ──▶ you write the code ──▶ /dev-review ──▶ you fix it by hand
        ▲                 (you commit it)                          │
        └──────────────── (next: --continue) ──────────────────────┘
```

1. **Initialize** once per repository: `/dev-init` writes the project's commands and conventions to `AGENTS.md`.
2. **Plan**: `/dev-plan` checks the request against the code and splits it into steps that fit the model's window.
3. **Build**: `/dev-implement` does exactly one step on its own branch, commits it, ticks it and stops.
4. **Review**: `/dev-review` runs its checks. If something is left to fix, `/dev-fix` applies it.
5. **Open the PR**: `/dev-pr` pushes the branch and stacks the PR on the previous step's. `/dev-pr-resolve` answers its review comments.
6. **Next step**: `/dev-implement <task-file> --continue`, after `/compact` or in a fresh session with `/new`.

To write the code yourself, use `/dev-plan-manual`: it plans the same way and walks you through one step at a time. [The Step Cycle](docs/step-cycle.md) has the details.

---

## What Keeps the Model on Track

* **The guard** blocks risky git commands and anything that would throw away uncommitted work, repairs common argument mistakes, and stops a model that goes round in circles.
* **Tests give one verdict line**, a failure shows what broke, and a new test has to fail before the code is written.
* **A step is ticked only when it's committed**, and each step gets its own stacked branch.
* **Review findings are checked against the files**, and dropped when the quoted code isn't there.
* **What you type is data**: an apostrophe or a `;` in a request never reaches a shell as code.

[Mechanics & Guardrails](docs/mechanics.md) says how each one works and what it's based on.

---

## Documentation

| Page | What's in it |
|---|---|
| [Configuration](docs/configuration.md) | models, output limits, reasoning, agents and permissions, where it installs |
| [The Step Cycle](docs/step-cycle.md) | each stage in detail, and what a 128k, 64k or 32k window buys |
| [Stacks, CI and Forges](docs/stacks.md) | supported languages, adding one, working without CI or without GitHub |
| [Mechanics & Guardrails](docs/mechanics.md) | the guard, typed text, test verdicts, branches |
| [Troubleshooting](docs/troubleshooting.md) | missing skills, loops, blocked commands |
| [Contributing](CONTRIBUTING.md) | how to test and submit a change |

---

## License

[MIT](LICENSE)
