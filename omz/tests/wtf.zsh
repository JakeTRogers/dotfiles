# covers: omz/zshrc omz/functions/ccm omz/functions/_cheat_data omz/completions/_no_args
#
# wtf: what it sends about the last failure, and to which program. Nothing
# leaves the machine: each directory under $wtf_bin is a whole PATH, so that no
# claude, copilot or tmux of the machine is found. It holds what the harness
# and its leak check need, what the stand-ins run, and the stand-ins its name
# says (_ai_stub).
local wtf_bin="$sandbox/wtf-bin" wtf_log="$sandbox/wtf-log" wtf_panes="$sandbox/wtf-panes"
local wtf_tool wtf_dir wtf_out
mkdir -p "$wtf_bin"/{both,claude,copilot,none}
for wtf_dir in "$wtf_bin"/*; do
  for wtf_tool in zsh ls cat tail sort comm sed awk grep; do
    ln -s "${commands[$wtf_tool]}" "$wtf_dir/"
  done
done
_ai_stub "$wtf_bin"/both/{claude,copilot} "$wtf_bin/claude/claude" "$wtf_bin/copilot/copilot"

# A stand-in tmux, in every PATH. It prints a pane as capture-pane -p does: the
# lines on screen, after the last N lines of its history with -S -N, or all of
# them with -S -. The pane is the one -t names, or else the active one.
print -r -- '#!/bin/sh
[ "$1" = capture-pane ] || { echo "stub tmux: unexpected command: $1" >&2; exit 1; }
shift
target=active start=0 print=0
while [ $# -gt 0 ]; do
  case $1 in
    -p) print=1 ;;
    -t) target=$2; shift ;;
    -S) start=${2#-}; shift ;;
  esac
  shift
done
[ "$print" = 1 ] || exit 0
[ -d "$WTF_PANES/$target" ] || { echo "stub tmux: can'"'"'t find pane: $target" >&2; exit 1; }
case $start in
  "") cat "$WTF_PANES/$target/history" ;;
  0) ;;
  *) tail -n "$start" "$WTF_PANES/$target/history" ;;
esac
cat "$WTF_PANES/$target/screen"' > "$wtf_bin/both/tmux"
chmod +x "$wtf_bin/both/tmux"
for wtf_dir in claude copilot none; do
  cp "$wtf_bin/both/tmux" "$wtf_bin/$wtf_dir/tmux"
done

# Pane %7, the one wtf runs in, has 200 lines of history and 30 on a screen of
# 50, with a blank line among them. The rest of the screen is blank, and one of
# its lines holds spaces, as capture-pane -J prints a line that was cleared
# with them. The active pane is another.
mkdir -p "$wtf_panes"/{%7,active}
print -rl -- "history "{1..200} > "$wtf_panes/%7/history"
{ print -rl -- "screen "{1..15} '' "screen "{16..30} '' '   '; repeat 17 print } > "$wtf_panes/%7/screen"
print -r -- 'the wrong pane' > "$wtf_panes/active/history"
print -r -- 'the wrong pane' > "$wtf_panes/active/screen"

# _wtf_run <PATH directory> [wtf argument]...: what wtf prints and returns
# after `make build --fast` returned 2, in tmux pane %7. WTF_TMUX= runs it
# outside tmux and WTF_PANE names another pane. WTF_BEFORE is what runs before
# it in place of that: _wtf_record with each line, as zsh calls it at a prompt
# before the line runs, then what leaves the status.
_wtf_run() {
  rm -f -- "$wtf_log"
  PATH="$wtf_bin/$1" AI_LOG="$wtf_log" WTF_PANES="$wtf_panes" \
    TMUX="${WTF_TMUX-/tmp/tmux-1000/default,1,0}" TMUX_PANE="${WTF_PANE-%7}" _isolated '
      [[ -n $TMUX ]] || unset TMUX TMUX_PANE
      eval "${WTF_BEFORE-_wtf_record \"make build --fast\"; _wtf_record wtf; (exit 2)}"
      wtf "$@" 2>&1
      print -r -- "rc=$?"' "${@:2}"
}
_wtf_sent() {  # the command and the status in what the program was sent
  grep -e '^Command: ' -e '^Exit status: ' -- "$wtf_log" 2>/dev/null
}

# The shell keeps no command's output, so outside tmux there is nothing to send
expect "wtf outside tmux refuses, and points to copipe" \
  "🔴 wtf: not inside tmux, which is where it reads the last command's output. Run the command again as: cmd |& copipe --preset fix
rc=1" "$(WTF_TMUX= _wtf_run both)"
expect "wtf outside tmux asks no program" '' "$(head -n 1 -- "$wtf_log" 2>/dev/null)"

# In tmux it sends the last command, its status and the end of the pane: its
# last 100 lines, not counting the blank ones below the last line with text.
# Here that is 69 of the history and 31 of the screen, the blank one among them.
wtf_out="$(AI_ANSWER='Use make build.' _wtf_run claude)"
expect "wtf says what it asks and prints the answer" \
  "🔄 Asking claude about: make build --fast (status 2)
Use make build.
rc=0" "$wtf_out"
expect "wtf sends the last command and its status" \
  "Command: make build --fast
Exit status: 2" "$(_wtf_sent)"
_wtf_sent_pane() {  # the lines of the pane in what the program was sent
  sed -n '/^<<<WTF_SCROLLBACK$/,/^WTF_SCROLLBACK>>>$/p' -- "$wtf_log" | sed '1d;$d'
}
expect "wtf sends the last 100 lines of the pane it runs in, up to the last one with text" \
  "100 lines, from history 132 to screen 30: 69 of the history, 30 of the screen and 1 blank" \
  "$(print -r -- "$(_wtf_sent_pane | wc -l) lines, from $(_wtf_sent_pane | head -n 1) to $(_wtf_sent_pane | tail -n 1): $(_wtf_sent_pane | grep -c '^history ') of the history, $(_wtf_sent_pane | grep -c '^screen ') of the screen and $(_wtf_sent_pane | grep -c '^$') blank")"

# The status is sent whatever it was: a command can fail and return 0
WTF_BEFORE='_wtf_record "kubectl get pods"; _wtf_record wtf; true' _wtf_run claude >/dev/null
expect "wtf sends a status of 0 too" \
  "Command: kubectl get pods
Exit status: 0" "$(_wtf_sent)"

# A command before wtf on the same line returned the status, so it is the last
# command: the line, without the wtf it ends in
WTF_BEFORE='_wtf_record "make test"; _wtf_record "make build --fast || wtf"; (exit 2)' _wtf_run claude >/dev/null
expect "wtf at the end of a line sends the command before it on that line, not the line before" \
  "Command: make build --fast
Exit status: 2" "$(_wtf_sent)"
WTF_BEFORE='_wtf_record "make build --fast || { wtf; print asked }"; (exit 2)' _wtf_run claude >/dev/null
expect "wtf in the middle of a line sends the whole line" \
  "Command: make build --fast || { wtf; print asked }
Exit status: 2" "$(_wtf_sent)"
# zsh has no typed line to give the hook when the history has let go of it
WTF_BEFORE='_wtf_record "" "make ..." "make build --fast"; _wtf_record wtf; (exit 2)' _wtf_run claude >/dev/null
expect "wtf sends the text that ran when zsh had no typed line for it" \
  "Command: make build --fast
Exit status: 2" "$(_wtf_sent)"
# pprint expands escapes, and the command is printed as it was typed
expect "wtf prints a command with a backslash in it as it was typed" \
  '🔄 Asking claude about: grep "a\tb\c" notes (status 1)' \
  "$(WTF_BEFORE='_wtf_record "grep \"a\\tb\\c\" notes"; _wtf_record wtf; (exit 1)' _wtf_run claude | head -n 1)"

# claude when it is installed, otherwise copilot, each asked for its small
# model. copilot's is the one that ccm asks it for.
expect "wtf asks claude for haiku" 'claude haiku' "$(_ai_asked "$wtf_log")"
_wtf_run both >/dev/null
expect "wtf asks claude when copilot is installed too" 'claude haiku' "$(_ai_asked "$wtf_log")"
expect "wtf gives claude no tool to act on the scrollback with" '--tools,,--strict-mcp-config' \
  "$(grep -x -A 2 -e --tools -- "$wtf_log" | paste -sd, -)"
expect "wtf with only copilot installed asks copilot" \
  "🔄 Asking copilot about: make build --fast (status 2)
Try make build.
rc=0" "$(AI_ANSWER='Try make build.' _wtf_run copilot)"
expect "wtf asks copilot for the model that ccm asks it for" \
  "copilot $(_ccm_model)" "$(_ai_asked "$wtf_log")"
expect "wtf allows copilot no tool" '' "$(grep -e '^--allow' -e '^--yolo' -- "$wtf_log")"
expect "wtf with neither program installed says so" \
  "🔴 wtf: claude or copilot is required, but not found.
rc=1" "$(_wtf_run none)"

expect "wtf fails with the program's status when the program fails" \
  "🔄 Asking claude about: make build --fast (status 2)
🔴 wtf: claude failed with status 3.
rc=3" "$(AI_RC=3 _wtf_run claude)"
expect "wtf refuses when tmux cannot print the pane" \
  "stub tmux: can't find pane: %9
🔴 wtf: tmux could not print the pane.
rc=1" "$(WTF_PANE=%9 _wtf_run claude)"
expect "wtf asks no program when tmux cannot print the pane" '' "$(head -n 1 -- "$wtf_log" 2>/dev/null)"
expect "wtf refuses when no line ran before its own" \
  "🔴 wtf: no command has run in this shell yet.
rc=1" "$(WTF_BEFORE='_wtf_record wtf' _wtf_run claude)"
expect "wtf asks no program when no line ran before its own" '' "$(head -n 1 -- "$wtf_log" 2>/dev/null)"
expect "wtf refuses an argument" \
  "🔴 wtf: unexpected argument: why
Run 'wtf --help' for usage.
rc=1" "$(_wtf_run claude why)"
expect "wtf asks no program when it refuses an argument" '' "$(head -n 1 -- "$wtf_log" 2>/dev/null)"

expect "wtf leaves no globals behind, and _wtf_record only the lines it keeps" '_wtf_typed' \
  "$(PATH="$wtf_bin/both" AI_LOG="$wtf_log" WTF_PANES="$wtf_panes" TMUX=/tmp/tmux-1000/default,1,0 TMUX_PANE=%7 \
     _leak_diff '_wtf_record "make build --fast"; _wtf_record wtf; (exit 2); wtf')"
expect "wtf got as far as the program in that check" 'claude haiku' "$(_ai_asked "$wtf_log")"

# At a prompt, the last command and its status are the shell's own: the line
# that ran before wtf, and the status zsh holds when wtf starts. Type the lines
# into an interactive zsh on the real zshrc (_prompt_zsh). Its home's oh-my-zsh
# keeps a line that starts with a space out of the history and reads the
# history file, as the real one does, and says when the shell has left.
local wtf_home="$sandbox/wtf-home" wtf_ready="$sandbox/wtf-ready" wtf_done="$sandbox/wtf-done"
_prompt_home "$wtf_home" 'setopt hist_ignore_space' 'HISTFILE=$HOME/.zsh_history' \
  'zshexit() { : > "$WTF_DONE" }'
# _wtf_at_prompt <line>...: type the lines at its prompt, in tmux pane %7, then
# leave it, and print what it drew
_wtf_at_prompt() {
  rm -f -- "$wtf_log" "$wtf_ready" "$wtf_done"
  {
    _wait_for "$wtf_ready"
    print -rl -- "$@" exit
    _wait_for "$wtf_done"
  } | _prompt_zsh "$wtf_home" "$wtf_bin/claude" PROMPT_READY="$wtf_ready" WTF_DONE="$wtf_done" \
        AI_LOG="$wtf_log" WTF_PANES="$wtf_panes" TMUX=/tmp/tmux-1000/default,1,0 TMUX_PANE=%7
}
# Without a history file there is no line before the first one
expect "wtf as the first line typed in a shell without history refuses" \
  '🔴 wtf: no command has run in this shell yet.' \
  "$(_wtf_at_prompt wtf | grep -oF -m 1 '🔴 wtf: no command has run in this shell yet.')"
expect "wtf as the first line typed in a shell without history asks no program" '' "$(_wtf_sent)"
_wtf_at_prompt 'no-such-command --flag' wtf >/dev/null
expect "wtf at a prompt sends the line typed before it, and the status that line returned" \
  "Command: no-such-command --flag
Exit status: 127" "$(_wtf_sent)"
# The history drops a line that starts with a space, but it ran
_wtf_at_prompt '(exit 42)' ' no-such-command --quiet' wtf >/dev/null
expect "wtf sends the line that ran before it when the history leaves that line out" \
  "Command: no-such-command --quiet
Exit status: 127" "$(_wtf_sent)"
_wtf_at_prompt 'no-such-command --flag' '(exit 42); wtf' >/dev/null
expect "wtf at a prompt, after a command on the same line, sends that command and its status" \
  "Command: (exit 42)
Exit status: 42" "$(_wtf_sent)"
# The lines above are in the history file now, and a new shell reads them. They
# ran in another shell, and the status in this one is not theirs.
expect "wtf as the first line typed in a shell that read a history file refuses" \
  '🔴 wtf: no command has run in this shell yet.' \
  "$(_wtf_at_prompt wtf 'fc -ln 1 > ~/history-read' | grep -oF -m 1 '🔴 wtf: no command has run in this shell yet.')"
expect "wtf as the first line typed in a shell that read a history file asks no program" '' "$(_wtf_sent)"
expect "that shell had read the history file" 'no-such-command --flag' \
  "$(grep -oF -m 1 'no-such-command --flag' -- "$wtf_home/history-read")"

expect "cheat lists wtf with the AI functions" \
  $'ai\tfn\twtf\tAsk an AI program how to fix the last command, from its output in the tmux pane\tfn:wtf' \
  "$(ZSH_CUSTOM="$repo/omz" _isolated '_cheat_data' | grep $'\twtf\t')"
# It takes no arguments, so it shares the completion that offers none
expect "the no-arguments completion covers wtf" '1' \
  "$(sed -n '1s/^#compdef //p' "$repo/omz/completions/_no_args" | tr ' ' '\n' | grep -cx wtf)"
