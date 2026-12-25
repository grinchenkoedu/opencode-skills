#!/usr/bin/env bash
# Install the dev skills into OpenCode.
#
#   ./install.sh              install from this checkout
#   ./install.sh --project    install into ./.opencode instead of the global config
#
# Skills go to <config>/skills/dev-*/ and the shared scripts to <config>/dev-lib/.
# The scripts live outside the skill directories on purpose: shell injection in a
# SKILL.md runs from the *project* root, not the skill directory, so the skills
# reference the library by an absolute path that is the same on every machine.

set -e

SRC="$(cd "$(dirname "$0")" && pwd)"

if [ "${1:-}" = "--project" ]; then
  TARGET="$(pwd)/.opencode"
else
  TARGET="${XDG_CONFIG_HOME:-$HOME/.config}/opencode"
fi

[ -n "$TARGET" ] && [ "$TARGET" != "/" ] || { echo "invalid install target: '$TARGET'" >&2; exit 1; }

SKILLS="$TARGET/skills"
LIB="$TARGET/dev-lib"

echo "Installing to $TARGET"

mkdir -p "$SKILLS" "$LIB"

# Shared scripts. Clean up obsolete scripts first so deleted scripts do not linger.
for installed in "${LIB:?}"/*.sh "${LIB:?}"/*.awk; do
  [ -f "$installed" ] || continue
  fname="$(basename "$installed")"
  [ -n "$fname" ] && [ "$fname" != "." ] && [ "$fname" != ".." ] || continue
  if [ ! -f "$SRC/lib/$fname" ]; then
    rm -f "${LIB:?}/${fname:?}"
  fi
done
cp "$SRC"/lib/*.sh "$SRC"/lib/*.awk "$LIB/"
chmod +x "$LIB"/*.sh
for helper in "$SRC"/lib/*.js; do
  [ -f "$helper" ] || continue
  [ "$(basename "$helper")" = "dev-guard.js" ] && continue
  cp "$helper" "$LIB/"
done

# Skills. Clean up obsolete dev-* skills first so deleted skills do not linger.
for installed in "${SKILLS:?}"/dev-*/; do
  [ -d "$installed" ] || continue
  sname="$(basename "$installed")"
  [ -n "$sname" ] && [ "$sname" != "." ] && [ "$sname" != ".." ] || continue
  if [ ! -d "$SRC/skills/$sname" ]; then
    rm -rf "${SKILLS:?}/${sname:?}"
  fi
done
for dir in "${SRC:?}"/skills/*/; do
  [ -d "$dir" ] || continue
  name="$(basename "$dir")"
  [ -n "$name" ] && [ "$name" != "." ] && [ "$name" != ".." ] || continue
  rm -rf "${SKILLS:?}/${name:?}"
  cp -R "$dir" "${SKILLS:?}/${name:?}"
  echo "  $name"
done

# The guard is an OpenCode plugin, so it goes where OpenCode loads plugins from,
# not into dev-lib. It refuses the commands every skill's rules forbid — force
# pushes, --amend, --no-verify, a push to the base branch, gh pr merge — before
# they run. OpenCode has no per-skill hook, so it is on for every session.
mkdir -p "$TARGET/plugins"
cp "$SRC/lib/dev-guard.js" "$TARGET/plugins/dev-guard.js"

# Earlier versions installed agents/dev-check.md, which no skill ever used. Remove
# that one file so it does not linger; anything else in agents/ is not ours.
rm -f "${TARGET:?}/agents/dev-check.md"

# A version stamp: compare it with the checkout's HEAD to tell whether the installed
# copy is stale. Nothing reads it for you — there is no marketplace here and nothing
# will pull updates for you.
(cd "$SRC" && git rev-parse --short HEAD 2>/dev/null || echo "unknown") > "$LIB/.version"

echo
echo "Done. Type '/skills' in OpenCode to see and select installed skills:"
# In cycle order, not glob order: the hint teaches the sequence, which is worth
# more than a list that sorts itself. evals/skills/install-hint.sh fails when a
# skill is missing from it, so the order stays hand-written and the set cannot.
echo "  /dev-init /dev-audit /dev-research /dev-plan /dev-plan-manual /dev-implement /dev-review /dev-fix /dev-pr /dev-pr-resolve /dev-pr-review /dev-verify"
echo
echo "The guard is at $TARGET/plugins/dev-guard.js. It refuses, before they run:"
echo "  git push --force, git commit --amend, --no-verify, a push to the base branch,"
echo "  a git command that would throw uncommitted work away,"
echo "  gh pr merge, gh pr review --approve, gh release, gh workflow run."
echo
# The skills hard-code $HOME/.config/opencode/dev-lib as their fallback, because a
# SKILL.md cannot know where it was installed. Any other location — a --project
# install, or a non-default XDG_CONFIG_HOME — needs the override, or every skill
# calls a path that does not exist. Say so exactly when it applies.
if [ "$LIB" != "$HOME/.config/opencode/dev-lib" ]; then
  echo "This is not the default location, so the skills will not find the scripts"
  echo "unless you export the override:"
  echo
  echo "    export DEV_SKILLS_LIB=$LIB"
  echo
  echo "Put that in your shell profile."
  [ "${1:-}" = "--project" ] && echo "Or re-run without --project to install globally instead."
fi

# Non-zero context is a hard requirement for local models, and the single most common
# reason tool calls silently stop working. Worth saying once, at install time.
echo
echo "Local models: set the context window to 64k or higher. Below that, OpenCode's"
echo "tool calling degrades in ways that look like the skills being wrong."
