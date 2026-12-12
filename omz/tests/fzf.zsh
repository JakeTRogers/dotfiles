# covers: fzf/fzf.zsh
#
# fzf.zsh sets the preview that CTRL-R opens with `?`, there to show a long
# history entry in full. fzf's widget lists each entry as its history number
# and the command, and the preview must print the command: handed to bat whole,
# the entry is taken for a file name. Source fzf.zsh with a stub fzf, take the
# --preview command out of FZF_CTRL_R_OPTS, fill in fzf's placeholders as fzf
# does, each in single quotes ({} is the entry, {2..} the entry from its second
# field on), and run it with a stub bat that copies its standard input, as bat
# does when it is given no file.
local fzf_bin="$sandbox/bin" fzf_custom="$sandbox/custom" fzf_opts fzf_preview
local -a fzf_words
mkdir -p "$fzf_bin" "$fzf_custom"
print -r -- '#!/bin/sh' > "$fzf_bin/fzf"
print -r -- '#!/bin/sh
cat' > "$fzf_bin/bat"
chmod +x "$fzf_bin/fzf" "$fzf_bin/bat"
: > "$fzf_custom/fzf-git.sh"
fzf_opts="$(PATH="$fzf_bin:$PATH" ZSH_CUSTOM="$fzf_custom" \
  zsh -f -c 'source "$1"; print -r -- "$FZF_CTRL_R_OPTS"' zsh "$repo/fzf/fzf.zsh" 2>&1)"
fzf_words=("${(@Q)${(z)fzf_opts}}")
fzf_preview="${fzf_words[${fzf_words[(Ie)--preview]} + 1]}"
_fzf_history_preview() {  # _fzf_history_preview <entry> <shell> [argument...]: what the preview prints, run by that shell
  local entry="$1" rest cmd="$fzf_preview"
  rest="${entry#"${entry%%[^[:blank:]]*}"}"   # fzf's fields are split at blanks:
  rest="${rest#*[[:blank:]]}"                 # drop the first one,
  rest="${rest#"${rest%%[^[:blank:]]*}"}"     # and the blanks after it
  cmd="${cmd//\{2..\}/${(qq)rest}}"
  cmd="${cmd//\{\}/${(qq)entry}}"
  PATH="$fzf_bin:$PATH" "${@:2}" -c "$cmd" < /dev/null 2>&1
}

expect "the CTRL-R preview prints the command of an entry, not the entry as a file" \
  'git status --short' "$(_fzf_history_preview $'141\tgit status --short' zsh -f)"
expect "the CTRL-R preview prints the command when a shell other than zsh runs it" \
  'git status --short' "$(_fzf_history_preview $'141\tgit status --short' sh)"
expect "the CTRL-R preview prints the command of an entry listed without perl" \
  'git status --short' "$(_fzf_history_preview '  141* git status --short' zsh -f)"
expect "the CTRL-R preview leaves the backslashes in a command as they are" \
  "printf 'a\\nb' | tr a-z A-Z" "$(_fzf_history_preview $'141\tprintf \'a\\nb\' | tr a-z A-Z' zsh -f)"
