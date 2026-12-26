# opencode-skills

Development skills for OpenCode, built for cloud and local models (for local-first setups, `pi-dev-skills` is recommended). These scripts compute facts before prompts run and advance work one discrete step at a time.

## Commands

| What | Command |
|---|---|
| Install | `./install.sh` or `./install.sh --project` |
| Test | `bash evals/run-all.sh` |
| Test Scoped | `bash evals/lib/<script>.sh` (e.g. `bash evals/lib/http-check.sh`) |
| Lint | `shellcheck --severity=warning lib/*.sh install.sh evals/*.sh evals/*/*.sh` |
| Size Check | `bash evals/skills/size.sh` |
| Verify Loaded | `opencode debug skill` (or `opencode debug skill --print-logs`) |
| Build | none — no build system; just shell scripts and SKILL.md files |
| Run | none — not a runtime application; skills load via OpenCode |

Commands run on the host system (no container). Ensure you have `gh`, `node` (the guard suite loads the plugin), `shellcheck`, and OpenCode (with a cloud model, or a local model server at 64k or 128k); Docker is not needed here.

`profile.sh` reads the window from `opencode.jsonc` and `step-budget.sh` sizes each step against it: 1,572 lines at 128k, 786 at 64k, 393 at 32k. A 32k window does not carry implement → review → fix → pr in one context — see **What each window buys** in `docs/step-cycle.md`.

## Skill Development & Testing Workflow

When developing, updating, or debugging skills in this repository:

1. **Prompt & Script Edits**:
   - Skills live in `skills/<skill-name>/SKILL.md`.
   - Reusable scripts live in `lib/<script>.sh`, plugin in `lib/dev-guard.js` with its helpers beside it (`discard.js`, `brackets.js`, `tsc-lines.js`, `edit-miss.js`, `loops.js`, `failing-runs.js`), templates in `skills/dev-init/templates/`.
2. **Invariants to Check**:
   - **Size cap**: Run `bash evals/skills/size.sh` — every `SKILL.md` must remain under 90 lines and 5,000 bytes (description under 200 chars).
   - **Lint**: Run `shellcheck --severity=warning lib/*.sh install.sh evals/*.sh evals/*/*.sh` — 0 warnings allowed.
   - **Cycles & Frontmatter**: Run `bash evals/skills/cycle.sh` and `bash evals/skills/frontmatter.sh` to confirm skill handoffs hold.
   - **The assembled block**: Run `bash evals/skills/injected.sh` — it runs every skill's `!` injections in a throwaway project and asserts what the model reads: no usage line, an absolute `**Task file:**` line with the step, the project root for `/dev-plan`.
3. **Evals**:
   - Every file under `lib/` must have test cases in `evals/lib/`: `<script>.sh` for a shell script, and `steps.sh` for `steps.awk`. The plugin has `evals/guard/`.
   - A skill takes what was typed only through `args.sh` and a quoted heredoc, never as a bare `$ARGUMENTS` in a command.
   - Run the target test during iteration (`bash evals/lib/<script>.sh`), then run the full suite: `bash evals/run-all.sh` (every suite must pass; it prints the count itself).
4. **Sync Local Installation (Dogfooding)**:
   - **Crucial step**: Always run `./install.sh` after editing skills or scripts so `~/.config/opencode/` is updated. OpenCode executes installed files, not the working repo directly.
5. **Verify Loaded in OpenCode CLI**:
   - Testing is not only running evals — verify that OpenCode actually boots, parses, and loads the skill.
   - Run `opencode debug skill` to confirm the skill parses cleanly and appears in the catalog (`opencode debug skill | grep '"name": "<skill-name>"'`).
   - Run `opencode debug skill --print-logs` to confirm plugins (`lib/dev-guard.js`) and configs bootstrap with 0 runtime errors (`level=ERROR`).
6. **PR & Guard Rules**:
   - The guard (`lib/dev-guard.js`) forbids `git push --force`, `git commit --amend`, `--no-verify`, and pushing to `main`/`master`. Make new commits instead.
   - Clean up any generated files (`.tasks/`, `plans/`, stray `.md` files) before creating or updating PRs.
   - Always open PRs as draft (`--draft`) using `/dev-pr` or `gh pr create --draft`.

## Adding support for a stack

`lib/profile.sh` decides every command the skills run. CI wins, then the manifest table, then the language branch, then `null` — and `null` is a real answer, never replaced by a guess. A new stack needs a branch in the manifest block, a `manifest_case` fixture in `evals/lib/profile.sh`, and its extensions in `lib/lint.sh` if the linter is per-file. See **Supported Stacks** in `docs/stacks.md`.

## This project specifically

- **Skills picker**: In OpenCode, skills load via the `/skills` picker (not the root slash autocomplete).
- **Step cycle:** `/dev-init` → `/dev-plan` → `/dev-implement` → `/dev-review` → `/dev-pr`. Each step runs on a stacked branch (`step/<slug>-<n>`).
- **Manual cycle:** `/dev-plan-manual` → you write the code and commit it → `/dev-review` → you fix it by hand. The plan carries `**Mode:** manual`; `/dev-implement` refuses one.
- **Learned facts** persist across sessions in `.devskills/learned.md`.
- **Model config:** `opencode.jsonc` sets reasoning OFF by default (`reasoning_effort: none`) to avoid local model latency in agent loops. Toggle via `/variant on`.
