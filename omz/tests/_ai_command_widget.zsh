# covers: omz/zshrc omz/functions/ccm omz/functions/_cheat_data
#
# CTRL-X CTRL-A, pressed at the prompt of an interactive zsh on the real zshrc
# (_prompt_zsh). Nothing leaves the machine: each directory under $key_bin is a
# whole PATH, so that no claude or copilot of the machine is found, and holds
# only the stand-ins its name says (_ai_stub).
#
# The home's oh-my-zsh binds CTRL-X CTRL-B to write what is on the line to a
# file and leave the shell, so that a check reads the line without running it.
# It also writes the names of the shell's parameters, as the shell does when
# the line editor is ready, for the check that the key leaves none behind.
local key_home="$sandbox/key-home" key_bin="$sandbox/key-bin" key_log="$sandbox/key-log"
local key_ready="$sandbox/key-ready" key_line="$sandbox/key-line" key_screen="$sandbox/key-screen"
local key_ran="$sandbox/key-ran" key_after="$sandbox/key-after"
mkdir -p "$key_bin"/{both,copilot,none}
_prompt_home "$key_home" \
  '_key_line() { print -rl -- ${(ok)parameters} > "$KEY_AFTER"; print -r -- "$BUFFER" > "$KEY_LINE"; exit }' \
  'zle -N _key_line' 'bindkey -M emacs "^X^B" _key_line'
_ai_stub "$key_bin"/both/{claude,copilot} "$key_bin/copilot/copilot"

# _key_press <PATH directory> <typed text> [NAME=value]...: type the text and
# press the key, then print the line it leaves. KEY_WAIT is text to wait for on
# the screen before the line is read, such as a message: the line editor draws
# nothing while more keys wait.
_key_press() {
  rm -f -- "$key_ready" "$key_line" "$key_log" "$key_ran" "$key_screen"
  {
    local i
    _wait_for "$key_ready"
    print -rn -- "$2"$'\x18\x01'
    if [[ -n ${KEY_WAIT-} ]]; then
      for i in {1..200}; do grep -qF -- "$KEY_WAIT" "$key_screen" 2>/dev/null && break; sleep 0.05; done
    fi
    print -rn -- $'\x18\x02'
    _wait_for "$key_line"
  } | _prompt_zsh "$key_home" "$key_bin/$1" PROMPT_READY="$key_ready" KEY_LINE="$key_line" \
        KEY_AFTER="$key_after" AI_LOG="$key_log" "${@:3}" > "$key_screen"
  cat -- "$key_line" 2>/dev/null
}
_key_screen() {  # _key_screen <text>: that text, if the screen showed it
  grep -oF -m 1 -- "$1" "$key_screen"
}

# The answer is a command that would leave a file behind if it ran
expect "CTRL-X CTRL-A replaces the words on the line with the command" "touch $key_ran" \
  "$(_key_press both 'make the marker file' AI_ANSWER="touch $key_ran")"
expect "CTRL-X CTRL-A runs nothing" 'no file' "$([[ -e $key_ran ]] && print ran || print 'no file')"
expect "CTRL-X CTRL-A leaves no globals behind" '' "$(comm -13 <(sort -- "$key_ready") <(sort -- "$key_after"))"
expect "CTRL-X CTRL-A sends the words with a request for one shell command" \
  "Request: make the marker file" "$(grep -e '^Request: ' -- "$key_log")"

# The line gets the command alone, whatever the program puts around it
expect "CTRL-X CTRL-A takes the command out of a code fence" 'ls -la' \
  "$(_key_press both 'list files' AI_ANSWER=$'```zsh\nls -la\n```')"
expect "CTRL-X CTRL-A takes the command out of a code fence below a blank line" 'ls -la' \
  "$(_key_press both 'list files' AI_ANSWER=$'\n```zsh\nls -la\n```')"
expect "CTRL-X CTRL-A takes the command out of a code fence with spaces after it" 'ls -la' \
  "$(_key_press both 'list files' AI_ANSWER=$'```zsh  \nls -la\n```  ')"
expect "CTRL-X CTRL-A leaves out the explanation around a code fence" 'ls -la' \
  "$(_key_press both 'list files' AI_ANSWER=$'Here is the command:\n\n```zsh\nls -la\n```\nIt lists every file.')"
expect "CTRL-X CTRL-A takes the command out of a code fence on one line" 'ls -la' \
  "$(_key_press both 'list files' AI_ANSWER='```ls -la```')"
expect "CTRL-X CTRL-A takes the command out of backticks" 'ls -la' \
  "$(_key_press both 'list files' AI_ANSWER=$'\n`ls -la`\n')"
expect "CTRL-X CTRL-A keeps the backticks inside a command" 'echo `date` and `id`' \
  "$(_key_press both 'print date and id' AI_ANSWER='echo `date` and `id`')"
# A command can take several lines, as a loop does, and nothing runs until
# Enter, so an answer of several lines goes on the line whole
expect "CTRL-X CTRL-A puts every line of an answer of several lines on the line" \
  $'for f in *.log; do\n  gzip $f\ndone' \
  "$(_key_press both 'gzip the logs' AI_ANSWER=$'```zsh\nfor f in *.log; do\n  gzip $f\ndone\n```')"

# The line stays as typed when no command came, and a message says why
expect "CTRL-X CTRL-A leaves the line as typed when the program fails" 'list files' \
  "$(KEY_WAIT='failed with status 3.' _key_press both 'list files' AI_ANSWER='partial' AI_RC=3)"
expect "CTRL-X CTRL-A says that the program failed" 'CTRL-X CTRL-A: claude failed with status 3.' \
  "$(_key_screen 'CTRL-X CTRL-A: claude failed with status 3.')"
expect "CTRL-X CTRL-A leaves the line as typed when the program answers nothing" 'list files' \
  "$(KEY_WAIT='answered nothing.' _key_press both 'list files' AI_ANSWER=$'```\n```')"
expect "CTRL-X CTRL-A says that the program answered nothing" 'CTRL-X CTRL-A: claude answered nothing.' \
  "$(_key_screen 'CTRL-X CTRL-A: claude answered nothing.')"
expect "CTRL-X CTRL-A with no word typed leaves the line as it is" '  ' "$(_key_press both '  ' AI_ANSWER='ls')"
expect "CTRL-X CTRL-A with no word typed asks no program" ' ' "$(_ai_asked "$key_log")"

# claude when it is installed, otherwise copilot, each asked for its small
# model. copilot's is the one that ccm asks it for.
_key_press both 'list files' AI_ANSWER='ls' >/dev/null
expect "CTRL-X CTRL-A asks claude for haiku when copilot is installed too" 'claude haiku' "$(_ai_asked "$key_log")"
expect "CTRL-X CTRL-A with only copilot installed puts copilot's command on the line" 'ls -la' \
  "$(_key_press copilot 'list files' AI_ANSWER='ls -la')"
expect "CTRL-X CTRL-A asks copilot for the model that ccm asks it for" \
  "copilot $(_ccm_model)" "$(_ai_asked "$key_log")"
expect "CTRL-X CTRL-A with neither program installed leaves the line as typed" 'list files' \
  "$(KEY_WAIT='is required, but not found.' _key_press none 'list files')"
expect "CTRL-X CTRL-A says that neither program is installed" \
  'CTRL-X CTRL-A: claude or copilot is required, but not found.' \
  "$(_key_screen 'CTRL-X CTRL-A: claude or copilot is required, but not found.')"

expect "cheat lists CTRL-X CTRL-A with the key bindings" \
  $'keys\tkey\tCTRL-X CTRL-A\tTurn the words on the command line into a shell command' \
  "$(ZSH_CUSTOM="$repo/omz" _isolated '_cheat_data' | grep $'\tCTRL-X CTRL-A\t' | cut -f 1-4)"
