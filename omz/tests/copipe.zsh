expect "copipe leaves no globals behind" '' \
  "$(_leak_diff 'print x | copipe --preset explain --allow-tool shell --show-prompt')"

# A stand-in copilot that prints the prompt it is given, after its -p, so that a
# run with --show-prompt should print the same as one without.
local copipe_bin="$sandbox/copipe-bin" copipe_sent
mkdir -p "$copipe_bin"
print -r -- $'#!/bin/sh\nprintf "%s\\n" "$2"' > "$copipe_bin/copilot"
chmod +x "$copipe_bin/copilot"
_copipe_run() {  # _copipe_run <input> [copipe argument]...: its output and status with that input piped in
  PATH="$copipe_bin:$PATH" _isolated '
    input=$1; shift
    print -r -- "$input" | copipe "$@" 2>&1
    print -r -- "status $?"' "$@"
}

local escapes='printf "a\tb\n" C:\new\0101 end\cLOST TEXT'
copipe_sent="$(_copipe_run "$escapes"$'\nlast line' --prompt 'why?')"
expect "copipe sends copilot the escapes in its input as they are" "why?

--- Terminal input ---
<<<COPIPE_STDIN
$escapes
last line
COPIPE_STDIN>>>
status 0" "${copipe_sent#*$'\n--- User request ---\n'}"
expect "copipe --show-prompt prints the prompt copilot gets for input with escapes" \
  "$copipe_sent" "$(_copipe_run "$escapes"$'\nlast line' --show-prompt --prompt 'why?')"

copipe_sent="$(_copipe_run 'some input' --prompt "$escapes")"
expect "copipe sends copilot the escapes in --prompt as they are" "$escapes

--- Terminal input ---
<<<COPIPE_STDIN
some input
COPIPE_STDIN>>>
status 0" "${copipe_sent#*$'\n--- User request ---\n'}"
expect "copipe --show-prompt prints the prompt copilot gets for --prompt text with escapes" \
  "$copipe_sent" "$(_copipe_run 'some input' --show-prompt --prompt "$escapes")"
