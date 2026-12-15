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

# The tests can run on a terminal of any size, as in a push, and zsh can take
# its width over the COLUMNS that it is started with, once it has rows as well
print -r -- 'expect "width" "80 44" "$(_isolated "print \$COLUMNS") $(COLUMNS=44 _isolated "print \$COLUMNS")"' \
  > "$harness_cases/width.zsh"
expect "a check runs at the width that COLUMNS says, whatever the terminal's is" '  ✅ width' \
  "$(SHELL=/bin/sh script -qec "stty cols 200 rows 50; unset LINES
      zsh -f ${(qq)repo}/omz/tests/harness.zsh ${(qq)harness_cases}/width.zsh" /dev/null < /dev/null | tr -d '\r' | tail -n +2)"
