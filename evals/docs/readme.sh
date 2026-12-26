#!/usr/bin/env bash
# The README and docs/ against the mechanics they describe — run it from anywhere:
#
#   bash evals/docs/readme.sh
#
# Rationale lives in the README and docs/, not in the prompts, so a mechanism they
# do not mention is one a reader does not know exists. Each token below is a thing
# the skills rely on; one of the pages has to name it. Links between the pages have
# to lead somewhere, down to the heading.
#
# Exits 0 when it does, 1 otherwise, naming each gap.

set -u

root="$(cd "$(dirname "$0")/../.." && pwd)"
readme="$root/README.md"
[ -f "$readme" ] || { printf 'no README.md at %s\n' "$readme" >&2; exit 1; }

# Every page as one text: a token may be on any of them.
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
pages="$work/pages.md"
cat "$readme" "$root"/docs/*.md > "$pages" || exit 1

fails=0
note() { printf 'FAIL  %s\n' "$1"; fails=$((fails + 1)); }

for token in \
  '/dev-fix' \
  '/dev-pr' \
  '/dev-plan-manual' \
  '**Mode:** manual' \
  'contextTokens' \
  'DEV_SKILLS_CONTEXT' \
  'step-budget.sh' \
  'plan-check.sh' \
  'task-step.sh' \
  'plan-input.sh' \
  'steps.awk' \
  'dev-guard.js' \
  'evals/run-all.sh' \
  'evals/guard/cases.sh' \
  'evals/skills/size.sh' \
  'learned.md' \
  '/new' \
  'step/<slug>-<n>' \
  'Depends on #' \
  'http-check.sh' \
  'test.sh' \
  'TEST PASS' \
  'test-open.sh' \
  'TEST OPEN' \
  'test.sh --red' \
  'RED PROVEN' \
  'only on the branch it was recorded on' \
  'tick.sh' \
  'branch.sh' \
  'step-start.sh' \
  'DEV_SKILLS_QUEUE_CAP' \
  'Supported Stacks' \
  'Adding a stack' \
  'go.mod' \
  'Cargo.toml' \
  'What each window buys' \
  'limit.context' \
  'verify-clean.sh' \
  'Without CI, or without GitHub' \
  'ci+container' \
  'compare-url' \
  'discard.js' \
  'loops.js' \
  'failing-runs.js' \
  'args.sh' \
  'security-sweep.sh' \
  'opencode.jsonc' \
  '/dev-research' \
  '/dev-audit' \
  '/dev-pr-resolve' \
  '5,000 bytes'
do
  grep -qF -- "$token" "$pages" || note "neither README nor docs/ mentions $token"
done

# Claims that are no longer true must be gone.
# A hard-coded suite count goes stale on the next pull request that adds one,
# and it goes stale silently: two branches that both say "20" merge without a
# conflict while the real number is 22. run-all.sh prints the count; the docs
# should not also claim it.
grep -qE '(all|execute all) [0-9]+ (test )?suites' "$pages" && note 'README or docs/ hard-codes a suite count; run-all.sh prints it'
agents="$root/AGENTS.md"
[ -f "$agents" ] && grep -qE 'all [0-9]+ suites' "$agents" && note 'AGENTS.md hard-codes a suite count'
grep -q 'seven `dev-` commands' "$pages" && note 'README still counts seven commands'
grep -q 'Six of the eight skills' "$pages" && note 'README still counts eight skills; dev-plan-manual makes nine'
grep -q 'REVIEW.md' "$pages" && note 'README still names REVIEW.md at the root'

# The pages name the models opencode.jsonc offers: its default, the IDs in its comments, and
# each local model with the window and the output limit it has there.
model_problems() {
  node - "$pages" "$root/opencode.jsonc" <<'JS'
const fs = require("fs")
const [pages, raw] = process.argv.slice(2).map((f) => fs.readFileSync(f, "utf8"))
const config = JSON.parse(raw.replace(/^\s*\/\/.*$/gm, ""))
const section = pages.split("## Recommended Models")[1]?.split("\n## ")[0] ?? ""
const shown = [...section.matchAll(/^\| .*?\| `([^`]+)` \|/gm)].map((m) => m[1]).filter((id) => id !== "opencode.jsonc")
const offered = [...raw.matchAll(/^\s*\/\/\s+"([^"]+)"/gm)].map((m) => m[1])
for (const [key, provider] of Object.entries(config.provider)) for (const [id, m] of Object.entries(provider.models)) {
  offered.push(`${key}/${id}`)
  const row = `| ${m.name} | ${m.limit.context / 1024}k | ${m.limit.output / 1024}k |`
  if (!pages.includes(row)) console.log(`docs/configuration.md has no row "${row}", as opencode.jsonc has it`)
}
if (shown.join() !== offered.join()) console.log(`README recommends ${shown.join(", ")}; opencode.jsonc offers ${offered.join(", ")}`)
if (!pages.includes(`"model": "${config.model}"`)) console.log(`README's example does not show the default model, ${config.model}`)
if (!new RegExp(`${config.model}\` \\|[^|]*the default`).test(section)) console.log(`README does not mark ${config.model} as the default`)
JS
}
problems="$(model_problems)" || note 'the model checks did not run to the end'
while IFS= read -r problem; do [ -z "$problem" ] || note "$problem"; done <<EOF
$problems
EOF

# .tasks/ is git-ignored, so a file named in it is one no reader has. csv-export.md is the
# example a reader types.
dead="$(grep -oE '\.tasks/[a-z0-9-]+\.md' "$pages" | grep -vxF '.tasks/csv-export.md' | sort -u | tr '\n' ' ')"
[ -z "$dead" ] || note "README or docs/ points at git-ignored files: $dead"

# Relative links, and the headings they name, by GitHub's rule for a heading's anchor.
broken_links() {
  node - "$root" <<'JS'
const fs = require("fs"), path = require("path")
const root = process.argv[2]
const text = (f) => fs.readFileSync(f, "utf8").replace(/```[\s\S]*?```/g, "")
const anchors = (f) => [...text(f).matchAll(/^#+ (.+)$/gm)].map((m) => m[1].toLowerCase().replace(/[^\p{L}\p{N} _-]/gu, "").replace(/ /g, "-"))
const pages = ["README.md", "CONTRIBUTING.md", ...fs.readdirSync(path.join(root, "docs")).filter((f) => f.endsWith(".md")).map((f) => `docs/${f}`)]
for (const page of pages) {
  const from = path.join(root, page)
  for (const [, link] of text(from).matchAll(/\]\(([^)\s]+)\)/g)) {
    if (/^[a-z]+:/.test(link)) continue
    const [file, anchor] = link.split("#")
    const to = file ? path.resolve(path.dirname(from), file) : from
    if (!fs.existsSync(to)) console.log(`${page} links to ${link}, which is not there`)
    else if (anchor && !anchors(to).includes(anchor)) console.log(`${page} links to ${link}, and there is no such heading`)
  }
}
JS
}
problems="$(broken_links)" || note 'the link check did not run to the end'
while IFS= read -r problem; do [ -z "$problem" ] || note "$problem"; done <<EOF
$problems
EOF

if [ "$fails" -eq 0 ]; then
  printf 'readme: describes every mechanic the skills rely on\n'
else
  printf 'readme: %s gap(s)\n' "$fails" >&2
fi
exit $((fails > 0))
