# ff hands fzf the options of CTRL-T after the defaults, as the CTRL-T widget
# does, so that it previews the highlighted file as CTRL-T does. fzf is a
# function that prints the options it got on stderr and picks a file, and a
# stand-in editor logs what it is asked to open.
local ff_bin="$sandbox/ff-bin"
mkdir -p "$ff_bin"
print -r -- '#!/bin/sh
echo "editor $*"' > "$ff_bin/editor"
chmod +x "$ff_bin/editor"
local ff_fzf='fzf() { print -r -- "opts: $FZF_DEFAULT_OPTS" >&2; print -r -- "-a file.txt" }'

_ff_run() {  # _ff_run: what ff prints, and its status
  PATH="$ff_bin:$PATH" EDITOR=editor _isolated "$ff_fzf"'; ff 2>&1; print -r -- "status $?"'
}
expect "ff gives fzf the options of CTRL-T after the defaults, and opens the pick" \
  $'opts: --height 80% --preview \'bat {}\'\neditor -- -a file.txt\nstatus 0' \
  "$(FZF_DEFAULT_OPTS='--height 80%' FZF_CTRL_T_OPTS="--preview 'bat {}'" _ff_run)"
expect "ff runs fzf without either set" $'opts:  \neditor -- -a file.txt\nstatus 0' \
  "$(unset FZF_DEFAULT_OPTS FZF_CTRL_T_OPTS; _ff_run)"
expect "ff leaves no globals behind" '' \
  "$(PATH="$ff_bin:$PATH" EDITOR=editor _leak_diff "$ff_fzf; ff")"
