# _cheat_fzf binds ctrl-y to copy the name only when a clipboard program is
# installed, and its header must name the key only then: no Install mode
# installs one, so a Dev container or a Lab server has neither. Each directory
# under $cheat_bin is a whole PATH: zsh and ls, which the harness needs, what
# _cheat_fzf runs, and the clipboard program its name says, if any. fzf is a
# function that records its arguments, one per line, and picks nothing.
local cheat_bin="$sandbox/bin" cheat_log="$sandbox/fzf-args" cheat_tool
local cheat_row=$'git\tfn\tgcof\tSwitch to a ref\tfn:gcof'
mkdir -p "$cheat_bin"/{none,wl-copy,xclip}
for cheat_tool in zsh ls mktemp cat chmod rm; do
  ln -s "${commands[$cheat_tool]}" "$cheat_bin/none/"
  ln -s "${commands[$cheat_tool]}" "$cheat_bin/wl-copy/"
  ln -s "${commands[$cheat_tool]}" "$cheat_bin/xclip/"
done
print -r -- '#!/bin/sh' > "$cheat_bin/wl-copy/wl-copy"
print -r -- '#!/bin/sh' > "$cheat_bin/xclip/xclip"
chmod +x "$cheat_bin/wl-copy/wl-copy" "$cheat_bin/xclip/xclip"
_cheat_fzf_args() {  # _cheat_fzf_args <PATH directory>: the header's first line and the ctrl-y binding
  : > "$cheat_log"
  PATH="$cheat_bin/$1" _isolated '
    log="$1"
    fzf() { print -rl -- "$@" > "$log" }
    print -r -- "$2" | _cheat_fzf' "$cheat_log" "$cheat_row" >/dev/null 2>&1
  grep -e '^--header=' -e '^ctrl-y:' -- "$cheat_log"
}

expect "_cheat_fzf's header leaves ctrl-y out when no clipboard program is installed" \
  '--header=enter insert  ·  alt-a omz aliases' "$(_cheat_fzf_args none)"
expect "_cheat_fzf names ctrl-y in the header and binds it when wl-copy is installed" \
  $'--header=enter insert  ·  ctrl-y copy  ·  alt-a omz aliases\nctrl-y:execute-silent(printf \'%s\' {3} | wl-copy)' \
  "$(_cheat_fzf_args wl-copy)"
expect "_cheat_fzf names ctrl-y in the header and binds it when xclip is installed" \
  $'--header=enter insert  ·  ctrl-y copy  ·  alt-a omz aliases\nctrl-y:execute-silent(printf \'%s\' {3} | xclip -selection clipboard)' \
  "$(_cheat_fzf_args xclip)"
expect "_cheat_fzf leaves no globals behind" '' \
  "$(_leak_diff "fzf() { : }; print -r -- ${(q)cheat_row} | _cheat_fzf")"
