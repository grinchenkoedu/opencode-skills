#!/usr/bin/env bash
# Hand what was typed after a command to a script, as data.
#
# OpenCode puts the typed text into a skill's !`…` line as it is and lets a shell run
# the result. So /dev-plan don't crash was a syntax error, and a ; or a $(…) in the
# sentence ran. In a quoted heredoc a shell leaves the text alone, and this reads it:
#
#   !`bash …/args.sh task-step.sh <<'_ARGS_'
#   $ARGUMENTS
#   _ARGS_`
#
#   args.sh <script beside this one | command> [<fixed arguments>]
#
# plan-input.sh gets the text as one argument, a sentence being what it's for. Anything
# else gets words, split as a shell would for a path and its flags: "my plan.md" and
# my\ plan.md are one word and ~/ is the home directory. Nothing else is special.
#
# A backtick still ends the command early, because that is where OpenCode ends it: the
# text is cut there, and the rest stands below the output.
#
# stdout and stderr both go to stdout. The exit code is the script's; 64 usage.

set -u
HERE="$(cd "$(dirname "$0")" && pwd)"

[ $# -gt 0 ] || { echo "usage: args.sh <script> [<fixed arguments>] <<'_ARGS_'" >&2; exit 64; }
text="$(cat)"
exec 2>&1 </dev/null

run=("$@")
[ -f "$HERE/$1" ] && run=(bash "$HERE/$1" "${@:2}")

if [ "$1" = plan-input.sh ]; then
  exec "${run[@]}" "$text"
fi

double='^"([^"]*)"([[:space:]].*)?$'
single="^'([^']*)'([[:space:]].*)?\$"
while :; do
  text="${text#"${text%%[![:space:]]*}"}"
  [ -n "$text" ] || break
  if [[ $text =~ $double ]] || [[ $text =~ $single ]]; then
    word="${BASH_REMATCH[1]}"; text="${BASH_REMATCH[2]}"
  else
    word=""
    # The home directory, for ~/ at the front of a word only.
    case "$text" in \~/*) word="$HOME"; text="${text#?}" ;; esac
    while [ -n "$text" ]; do
      case "$text" in
        [[:space:]]*) break ;;
        \\?*) word="$word${text:1:1}"; text="${text:2}" ;;
        *) word="$word${text:0:1}"; text="${text:1}" ;;
      esac
    done
  fi
  run+=("$word")
done
exec "${run[@]}"
