# covers: omz/tests/harness.zsh
#
# The harness must fail a test file that stops partway. zsh abandons a sourced
# file at some errors, such as a bad parameter flag or a bad math expression in
# an assignment, and goes on with the line after `source`: the checks after the
# error never run, so none of them can fail. Each case writes a three-line test
# file whose last check must fail, and runs it through a harness of its own.
local harness_cases="$sandbox/cases"
mkdir -p "$harness_cases"
_harness_run() {  # _harness_run <name> <second line>: the file's exit status, then its 🔴 lines
  local out rc
  print -r -- 'expect "first" a a'  > "$harness_cases/$1.zsh"
  print -r -- "$2"                 >> "$harness_cases/$1.zsh"
  print -r -- 'expect "last" a b'  >> "$harness_cases/$1.zsh"
  out="$(zsh -f "$repo/omz/tests/harness.zsh" "$harness_cases/$1.zsh" 2>/dev/null < /dev/null)"
  rc=$?
  print -r -- "$rc"
  print -r -- "$out" | grep '🔴'
}

expect "the harness fails a test file that stops at a bad parameter flag" \
  $'1\n  🔴 badflag.zsh stopped before its end, or its last command failed' \
  "$(_harness_run badflag 'print ${(Z)x}')"
expect "the harness fails a test file that stops at a bad assignment" \
  $'1\n  🔴 badassign.zsh stopped before its end, or its last command failed' \
  "$(_harness_run badassign 'local -i n=abc+')"
expect "the harness counts only the failed check in a test file that reaches its end" \
  $'1\n  🔴 last' \
  "$(_harness_run reaches-end 'print -r -- "a line that stops nothing" >/dev/null')"
