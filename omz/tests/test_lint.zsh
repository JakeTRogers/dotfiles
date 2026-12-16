# covers: bin/zsh_function_test
#
# The lint must keep each function's help going through _print_help, from the
# quoted heredoc that cheat's preview reads it from. Each case writes one
# function to a Checkout of its own and lints it there.
local lint_dir="$sandbox/checkout"
mkdir -p "$lint_dir"/{bin,omz/{functions,tests}}
cp -- "$repo/bin/zsh_function_test" "$lint_dir/bin/"
: > "$lint_dir/omz/tests/harness.zsh"
_lint_run() {  # _lint_run <name> <body>: its exit status, then its 🔴 lines
  local out rc file="$lint_dir/omz/functions/$1"
  print -r -- "emulate -L zsh
$2" > "$file"
  out="$(zsh "$lint_dir/bin/zsh_function_test" "$file" 2>&1)"; rc=$?
  print -r -- "$rc"
  print -r -- "$out" | grep '^  🔴'
}
local lint_guard='if [[ $1 == "--help" || $1 == "-h" ]]; then' lint_end=$'Usage: fine\nEOF\nfi'
local lint_helper="prints its help without _print_help <<'EOF', which wraps it and which cheat's preview reads it from"

expect "the lint passes a function that prints its help through _print_help" 0 \
  "$(_lint_run fine "$lint_guard"$'\n  _print_help <<\'EOF\'\n'"$lint_end")"
expect "the lint passes an fp helper, whose help is in _fp_command_help" 0 \
  "$(_lint_run fpx $'if _fp_wants_help "$@"; then\n  _fp_command_help fpx\nfi')"
expect "the lint fails a function that wraps its own help" \
  $'1\n  🔴 wraps'" $lint_helper"$'\n  🔴 wraps:3 wraps its own text: only _print_help does, for the help of every function' \
  "$(_lint_run wraps "$lint_guard"$'\n  fold -w "$(tput cols 2>/dev/null || print 80)" -s <<\'EOF\'\n'"$lint_end")"
expect "the lint fails a helper that wraps its own help" \
  $'1\n  🔴 _wraps:2 wraps its own text: only _print_help does, for the help of every function' \
  "$(_lint_run _wraps 'print -r -- "$usage" | fmt -w 80')"
expect "the lint fails a function that prints its help unwrapped" $'1\n  🔴 prints'" $lint_helper" \
  "$(_lint_run prints "$lint_guard"$'\n  print -r -- "Usage: prints"\nfi')"
expect "the lint fails help in a heredoc that is not quoted" $'1\n  🔴 unquoted'" $lint_helper" \
  "$(_lint_run unquoted "$lint_guard"$'\n  _print_help <<EOF\n'"$lint_end")"
expect "the lint lets a message name a fold" 0 \
  "$(_lint_run _names_fold 'pprint "🔵 $caller: would fold 2 fixups" "$fgBlue"')"
