# Troubleshooting

* **Skills not showing up on `/`**: In OpenCode, skills are accessed via the **`/skills`** picker, not root `/` command autocomplete. Type `/skills` in OpenCode to select a skill. If `/skills` is empty, check `ls ~/.config/opencode/skills/` and verify each directory has a valid `SKILL.md`.
* **Tool calls truncate or loop**: Server context window is below 64k. Increase context length in LM Studio or set `OLLAMA_CONTEXT_LENGTH=65536`.
* **"dev-guard ended this run"**: The model kept repeating the same calls after two refusals. Type what it should do differently, or start over with `/new`.
* **Model stuck in a retry loop or context bloated**: Repeated failed tool calls (e.g. failing edits or syntax errors) can fill the context with identical failure traces, trapping `temperature: 0` models in repetitive retry loops:
  * **Fresh Session (`--continue`)**: Exit OpenCode and start a fresh session, then run `/dev-implement .tasks/<task>.md --continue`. Progress is tracked on disk in `.tasks/` and git branch commits, instantly clearing out thousands of poisoned context tokens.
  * **`/compact`**: If staying in the active session, run `/compact` to prune verbose tool error outputs while retaining high-level instructions and decisions, then resume with `/dev-implement .tasks/<task>.md --continue`.
* **Plan mode refuses to write to `.tasks/`**: Ensure `agent.plan.permission.edit` allows `.tasks/**` in `opencode.jsonc`.
* **Guard blocked a command**: The guard refused a destructive git command (force-push, commit amend, base branch push, or one that throws uncommitted work away). Commit changes normally and use `/dev-pr`. To really discard work, run the git command yourself.
* **Findings dropped as unverifiable**: The model quoted code that did not exist in the file. Set `temperature: 0` as in [Configuration](configuration.md#temperature-0).
* **The skills act on old behaviour**: OpenCode runs the installed copy. Run `./install.sh` again after a `git pull`.
