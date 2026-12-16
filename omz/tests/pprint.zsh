# pprint styles its text only where what it prints is seen in a terminal that
# shows color, and prints the same text anywhere else.
_pprint_run() {  # _pprint_run <isolated runner> <snippet>: its output, the styles named
  "$1" "$with_colours$2" | _name_styles
}
local pprint_lines='pprint "🔵 a\tb" "$fgBlue" "$txBold"; pprint -n "no newline" "$fgRed"; pprint "; no style"'
expect "pprint styles its text in a terminal" \
  $'<blue><bold>🔵 a\tb<reset>\n<red>no newline<reset>; no style<reset>' \
  "$(_pprint_run _isolated_terminal "$pprint_lines")"
expect "pprint prints the same text without a style into a pipe" \
  $'🔵 a\tb\nno newline; no style' "$(_pprint_run _isolated "$pprint_lines")"
expect "pprint prints the same text without a style with NO_COLOR" \
  $'🔵 a\tb\nno newline; no style' "$(NO_COLOR=1 _pprint_run _isolated_terminal "$pprint_lines")"
# A 🔴 line goes to stderr, often while stdout is a pipe or the other way around
expect "pprint styles what goes to a terminal through stderr" '<red>🔴 a<reset>' \
  "$(_pprint_run _isolated_terminal '{ pprint "🔴 a" "$fgRed" >&2 } | cat')"
expect "pprint does not style what goes to a file through stderr" '🔴 a' \
  "$(_pprint_run _isolated_terminal '{ pprint "🔴 a" "$fgRed" >&2 } 2> err; cat err; rm err')"
expect "pprint leaves no globals behind" '' "$(_leak_diff 'pprint -n a "$fgRed"; pprint a')"
