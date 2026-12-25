#!/usr/bin/env bash
# Cases for lib/args.sh — run them from anywhere:
#
#   bash evals/lib/args.sh
#
# What was typed after a command has to reach the script as typed, and never as
# shell code. So a stand-in script prints each argument it got, for a sentence
# with an apostrophe, a $(…), a ; and the rest, and for a path with its flags.
#
# Exits 0 when every case matches, 1 otherwise, naming each mismatch.

set -u

root="$(cd "$(dirname "$0")/../.." && pwd)"
[ -f "$root/lib/args.sh" ] || { printf 'no args.sh at %s\n' "$root/lib" >&2; exit 1; }

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT INT TERM

fails=0
note() { printf 'FAIL  %s\n' "$1"; fails=$((fails + 1)); }

# args.sh runs the scripts beside it, so it's copied next to stand-ins.
cp "$root/lib/args.sh" "$work/"
printf '%s\n' '[ $# -eq 0 ] || printf "<%s>" "$@"; echo; cat' > "$work/show.sh"
cp "$work/show.sh" "$work/plan-input.sh"
printf '%s\n' 'echo out; echo err >&2; exit 3' > "$work/fail.sh"

want() { # want <script> <typed> <printed>
  got="$(cd "$work" && printf '%s\n' "$2" | HOME=/home/me bash args.sh "$1" 2>&1)"
  [ "$got" = "$3" ] || note "$1 given [$2]: got $got, want $3"
}

# A script that takes a path and flags gets words.
want show.sh '.tasks/plan.md --step 2' '<.tasks/plan.md><--step><2>'
want show.sh '  a   b  ' '<a><b>'
want show.sh '"my plan.md" --step 2' '<my plan.md><--step><2>'
want show.sh "'my plan.md'" '<my plan.md>'
want show.sh 'my\ plan.md --next' '<my plan.md><--next>'
# shellcheck disable=SC2088 # typed, so not for this shell to expand
want show.sh '~/plan.md a~/b' '</home/me/plan.md><a~/b>'
want show.sh "don't stop" "<don't><stop>"
want show.sh '*.sh $HOME $(touch PWNED); touch PWNED & <x> | y' '<*.sh><$HOME><$(touch><PWNED);><touch><PWNED><&><<x>><|><y>'
want show.sh '' ''
want show.sh 'a
b' '<a><b>'
# plan-input.sh takes a sentence, whole.
want plan-input.sh "don't crash; touch PWNED \$(touch PWNED) \"q\" & <x>" "<don't crash; touch PWNED \$(touch PWNED) \"q\" & <x>>"
want plan-input.sh 'two
  lines' '<two
  lines>'
[ -e "$work/PWNED" ] && note 'typed text ran as a command'

# Fixed arguments come first, and a name that is no script here is a command.
got="$(printf '7\n' | bash "$work/args.sh" show.sh --json a,b 2>&1)"
[ "$got" = '<--json><a,b><7>' ] || note "fixed arguments: got $got"
got="$(printf '%s\n' "it's 7" | bash "$work/args.sh" printf '[%s]' 2>&1)"
[ "$got" = "[it's][7]" ] || note "a command: got $got"

# Both streams and the exit code are the script's.
got="$(printf 'x\n' | bash "$work/args.sh" fail.sh 2>/dev/null)"; rc=$?
[ "$rc" -eq 3 ] || note "exit code: $rc, want 3"
[ "$got" = 'out
err' ] || note "streams: got $got"
bash "$work/args.sh" </dev/null >/dev/null 2>&1; [ $? -eq 64 ] || note 'nothing to run: want exit 64'

if [ "$fails" -eq 0 ]; then
  printf 'args: what was typed arrives as typed, and none of it runs\n'
else
  printf 'args: %s case(s) failed\n' "$fails" >&2
fi
exit $((fails > 0))
