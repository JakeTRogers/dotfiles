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

# Every picker gets the Tokyo Night colors from FZF_DEFAULT_OPTS, but fzf-tab
# does not read it, so Tab completion gets them from its fzf-flags style. A
# style set for one command replaces the general one, so the commit completions,
# which must also keep their newest-first order while filtering, need both.
# _fzf_tab_flags prints the flags fzf-tab would give fzf, one per line, for a
# completion context and the entries in its list, each as fzf-tab records it:
# the text, \2, then NUL-separated keys and values, where only a file has a
# realdir.
_fzf_tab_flags() {  # _fzf_tab_flags <context> <command line> [entry...]
  PATH="$fzf_bin:$PATH" ZSH_CUSTOM="$fzf_custom" zsh -f -c '
    source "$1"
    context=$2 words=(${(z)3}) _ftb_compcap=("${(@Q)@[4,-1]}")
    () { emulate -L zsh -o extended_glob; zstyle -a ":fzf-tab:$context" fzf-flags flags }
    print -rl -- $flags' zsh "$repo/fzf/fzf.zsh" "$1" "$2" "${(@qqqq)@[3,-1]}" 2>&1
}
local fzf_ref=$'main\2<\0>\0word\0main' fzf_file=$'a.py\2<\0>\0realdir\0\0word\0a.py' fzf_option=$'--all\2<\0>\0word\0--all'
local fzf_colors fzf_context
fzf_opts="$(PATH="$fzf_bin:$PATH" ZSH_CUSTOM="$fzf_custom" \
  zsh -f -c 'source "$1"; print -r -- "$FZF_DEFAULT_OPTS"' zsh "$repo/fzf/fzf.zsh" 2>&1)"
fzf_words=(${(z)fzf_opts})
fzf_colors=${fzf_words[(r)--color=*]}
expect "every picker gets the night variant's colors" 'bg+:#283457 bg:#16161e fg:#c0caf5' \
  "${(j: :)${(@M)${(@s:,:)fzf_colors#--color=}:#(bg|bg+|fg):*}}"
for fzf_context in 'complete:cd:' 'complete:ghdr:argument-1' 'complete:gciaf:argument-1' 'complete:git-switch:argument-1'; do
  expect "Tab completion gets the same colors in $fzf_context" "$fzf_colors" \
    "$(_fzf_tab_flags "$fzf_context" 'x ' "$fzf_ref" | grep -e '^--color')"
done
for fzf_context in gciaf:argument-1 gcif:argument-1 ghist: ghdr:argument-1 git_tag_semver:argument-1 git_tag_semver:argument-2; do
  expect "${fzf_context%:*} keeps its order while filtering" '--no-sort' \
    "$(_fzf_tab_flags "complete:$fzf_context" "${fzf_context%:*} " "$fzf_ref" | grep -xe '--no-sort')"
done
