# Configuration

[`opencode.jsonc`](../opencode.jsonc) is a complete configuration. This page says what each part does and why.

## Choosing a model

A cloud model needs only its ID in `"model"`, because OpenCode knows the rest. The IDs for the [recommended models](../README.md#recommended-models) are in the comments at the top of the file. A local model also needs an entry under `"provider"`, like the ones for LM Studio.

## Local models

These are the entries in `opencode.jsonc`:

| Model | Window (`context`) | Output limit (`output`) |
|---|---|---|
| Inkling 2 Mini | 128k | 16k |
| Prism Bonsai 27B | 128k | 16k |

One of them in full:

```jsonc
"models": {
  "prism-ml/bonsai-27b": {
    "name": "Prism Bonsai 27B",
    "attachment": true,
    "reasoning": true,
    "tool_call": true,
    "limit": {
      "context": 131072,  // 128k context window
      "output": 16384     // 16k output ceiling
    },
    "options": {
      "reasoning_effort": "none"  // Disables thinking tokens by default
    },
    "variants": {
      "low": { "disabled": true },
      "medium": { "disabled": true },
      "high": { "disabled": true },
      "off": { "reasoning_effort": "none" },
      "on":  { "reasoning_effort": "medium" }
    }
  }
}
```

### Window

Set `context` to the context length your server is actually configured with. Every step is sized against it: see [What each window buys](step-cycle.md#what-each-window-buys).

### Output limit

16k leaves room for large diffs and plans, and ends a reply that has started repeating itself. On 8–12 GB of VRAM with a 9B model, use an 8k output limit and a 32k window; there is no ready entry for that.

### Reasoning off

In agent loops local models spend 30–90 seconds on `<think>` tokens before every single tool call, often simulating tool output instead of calling the tool. `"reasoning_effort": "none"` turns that off by default, and latency drops to 1–3 seconds.

`"reasoning": true` only tells OpenCode that the model can reason. With it, the `variants` block lets you turn reasoning `on` for a hard plan, through `/variant` or `Ctrl+M` / `Cmd+M`. The built-in `low`, `medium` and `high` are disabled to keep the picker short.

## Temperature 0

Both agents run at `temperature: 0`, which is what the skills are built and tested with. OpenCode's own default for Qwen models is 0.55.

## Agents and permissions

| Agent | What the file sets | Why |
|---|---|---|
| `plan` | may edit `*.md`, `.tasks/**` and `plans/**` | OpenCode's plan agent blocks edits, and the planning skills write a task file |
| `plan` | can't run `/dev-implement`, `/dev-fix`, `/dev-pr` or `/dev-pr-resolve` | those change code or push |
| `build` | asks before `/dev-plan`, `/dev-plan-manual`, `/dev-research` or `/dev-audit` | planning belongs in `plan` mode |

Switch between the two with `Tab`.

**Scratch files:** OpenCode asks before touching anything outside the project. `/tmp/**` and `/private/tmp/**` are allowed, so a run doesn't stall on a temporary script, and everything else outside the project still asks.

## Where it installs

`./install.sh` copies the skills, the scripts and the guard to `~/.config/opencode`. `./install.sh --project` copies them to `./.opencode`, and prints the `DEV_SKILLS_LIB` line you then need in your shell profile. Run it again after every `git pull`: OpenCode runs the copy, not the checkout.
