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

# fd lists the files that fzf picks from, leaving out what .gitignore names,
# under its own name or fdfind, Debian's; with neither, fzf's own walker lists
# them. Each directory under $fzf_fd is the whole PATH: the stub fzf and the
# program its name says, if any. A shell that runs the checks may have exported
# what fzf.zsh sets, so each starts without it.
local fzf_fd="$sandbox/fd-path" fzf_fd_name
for fzf_fd_name in none fd fdfind; do
  mkdir -p "$fzf_fd/$fzf_fd_name"
  ln -s "$fzf_bin/fzf" "$fzf_fd/$fzf_fd_name/fzf"
  [[ $fzf_fd_name == none ]] || ln -s "$fzf_bin/fzf" "$fzf_fd/$fzf_fd_name/$fzf_fd_name"
done
_fzf_lists() {  # _fzf_lists <PATH directory>: what lists the files for fzf, CTRL-T and ALT-C, - for fzf's walker
  PATH="$1" ZSH_CUSTOM="$fzf_custom" "${commands[zsh]}" -f -c '
    unset FZF_DEFAULT_COMMAND FZF_CTRL_T_COMMAND FZF_ALT_C_COMMAND
    source "$1"
    print -rl -- "${FZF_DEFAULT_COMMAND:--}" "${FZF_CTRL_T_COMMAND:--}" "${FZF_ALT_C_COMMAND:--}"' \
    zsh "$repo/fzf/fzf.zsh" 2>&1
}
for fzf_fd_name in fd fdfind; do
  expect "$fzf_fd_name lists the files for fzf, the files and directories for CTRL-T, and the directories for ALT-C" \
    "$fzf_fd_name --hidden --follow --exclude .git --type file
$fzf_fd_name --hidden --follow --exclude .git
$fzf_fd_name --hidden --follow --exclude .git --type directory" "$(_fzf_lists "$fzf_fd/$fzf_fd_name")"
done
expect "fzf's own walker lists the files where there is no fd" $'-\n-\n-' "$(_fzf_lists "$fzf_fd/none")"

# The stash and reflog pickers keep git's newest-first order while filtering,
# as fzf-git.sh has only its commit picker do. Its pickers run fzf through
# _fzf_git_fzf, which fzf.zsh redefines: stand-ins for three of them call it as
# theirs do, in the middle of a pipeline, and a stand-in fzf says whether it
# was told not to sort.
_fzf_git_order() {  # _fzf_git_order <picker>: kept or sorted
  PATH="$fzf_bin:$PATH" ZSH_CUSTOM="$fzf_custom" zsh -f -c '
    source "$1"
    fzf() { (( ${argv[(Ie)--no-sort]} )) && print kept || print sorted }
    _fzf_git_stashes() { print "stash@{0}: WIP" | _fzf_git_fzf --border-label Stashes "$@" | cut -d: -f1 }
    _fzf_git_lreflogs() { print "HEAD@{0} abc1234" | _fzf_git_fzf --ansi --border-label Reflogs "$@" | cat }
    _fzf_git_files() { print "a.txt" | _fzf_git_fzf -m --border-label Files "$@" | cat }
    $2' zsh "$repo/fzf/fzf.zsh" "$1" 2>&1
}
local fzf_picker
for fzf_picker in _fzf_git_stashes _fzf_git_lreflogs; do
  expect "$fzf_picker keeps git's newest-first order while filtering" 'kept' "$(_fzf_git_order $fzf_picker)"
done
expect "_fzf_git_files sorts by the best match while filtering" 'sorted' "$(_fzf_git_order _fzf_git_files)"
# A bare --border would take the line that --style full:line sets
expect "the fzf-git pickers keep the rounded frame" '--border=rounded' \
  "$(PATH="$fzf_bin:$PATH" ZSH_CUSTOM="$fzf_custom" zsh -f -c '
    source "$1"; fzf() { print -r -- ${(M)@:#--border(|=*)} }; _fzf_git_fzf --border-label Files' zsh "$repo/fzf/fzf.zsh" 2>&1)"
# fzf cuts off the lines of a preview that are too long, and cannot scroll it
# sideways, so these pickers wrap them, and ALT-W shows them cut off again. No
# picker of fzf-git.sh names these keys, so the footer does.
expect "the fzf-git pickers wrap the preview, ALT-W toggles that, and the footer lists the keys" \
  "--preview-window=bottom,70%,border-top,wrap-word
--bind=alt-w:toggle-preview-wrap-word
--footer=CTRL-/ (resize preview) ╱ ALT-W (wrap preview)" \
  "$(PATH="$fzf_bin:$PATH" ZSH_CUSTOM="$fzf_custom" zsh -f -c '
    source "$1"; fzf() { print -rl -- ${(M)@:#--(preview-window=|bind=alt-w:|footer=)*} }
    _fzf_git_fzf --border-label Files' zsh "$repo/fzf/fzf.zsh" 2>&1)"
# ALT-F in the commit picker opens the files of a commit in a picker that
# fzf-git.sh runs in a bash of its own, which takes _fzf_git_fzf from the
# environment, as the code of the function. The stand-in fzf starts such a
# bash, whose own stand-in says how it was run.
expect "a picker that an fzf-git picker opens in bash has the same options" \
  "--preview-window=bottom,70%,border-top,wrap-word
--footer=CTRL-/ (resize preview) ╱ ALT-W (wrap preview)
--border-label=Files in a commit" \
  "$(PATH="$fzf_bin:$PATH" ZSH_CUSTOM="$fzf_custom" zsh -f -c '
    source "$1"
    fzf() {
      bash --norc -c "fzf() { printf \"%s\\n\" \"\$@\" | grep -E \"^--(preview-window|footer|border-label)=\"; }
        eval \"\$__fzf_git_fzf\"; _fzf_git_fzf \"--border-label=Files in a commit\""
    }
    _fzf_git_fzf --border-label Hashes' zsh "$repo/fzf/fzf.zsh" 2>&1)"

# Every picker gets the Tokyo Night colors from FZF_DEFAULT_OPTS, but fzf-tab
# does not read it, so Tab completion gets them from its fzf-flags style. A
# style set for one command replaces the general one, so the commit completions,
# which must also keep their newest-first order while filtering, need both.
# _fzf_tab_style prints the values fzf-tab would read from one of its styles,
# one per line, for a completion context, the command line before the word that
# is completed, and the entries in its list, each as fzf-tab records it: the
# text, \2, then NUL-separated keys and values, where only a file has a realdir.
# Set fzf_tmux to read the styles as a shell in tmux does, where fzf-tab has its
# tmux popup, ftb-tmux-popup.
_fzf_tab_style() {  # _fzf_tab_style <style> <context> <command line> [entry...]
  TMUX="${fzf_tmux:+/tmp/tmux-test/default,1,0}" PATH="$fzf_bin:$PATH" ZSH_CUSTOM="$fzf_custom" zsh -f -c '
    ftb-tmux-popup() { : }
    source "$1"
    style=$2 context=$3 words=(${(z)4} "") CURRENT=$#words _ftb_compcap=("${(@Q)@[5,-1]}")
    _ftb_curcontext=$context
    () { emulate -L zsh -o extended_glob; zstyle -a ":fzf-tab:$context" $style values }
    print -rl -- $values' zsh "$repo/fzf/fzf.zsh" "$1" "$2" "$3" "${(@qqqq)@[4,-1]}" 2>&1
}
_fzf_tab_flags() { _fzf_tab_style fzf-flags "$@" }
local fzf_ref=$'main\2<\0>\0word\0main' fzf_file=$'a.py\2<\0>\0realdir\0\0word\0a.py' fzf_option=$'--all\2<\0>\0word\0--all'
local fzf_name=$'origin\2<\0>\0word\0origin'
local fzf_colors fzf_context
fzf_opts="$(PATH="$fzf_bin:$PATH" ZSH_CUSTOM="$fzf_custom" \
  zsh -f -c 'source "$1"; print -r -- "$FZF_DEFAULT_OPTS"' zsh "$repo/fzf/fzf.zsh" 2>&1)"
fzf_words=(${(z)fzf_opts})
fzf_colors=${fzf_words[(r)--color=*]}
expect "every picker gets the night variant's colors" 'bg+:#283457 bg:#16161e fg:#c0caf5' \
  "${(j: :)${(@M)${(@s:,:)fzf_colors#--color=}:#(bg|bg+|fg):*}}"
# --style sets a line for the frame too, so the rounded frame comes after it.
# The frame also keeps --tmux to a popup, rather than a floating pane.
expect "every picker has fzf's full style, with lines, inside a rounded frame" '--style full:line --border rounded' \
  "$(print -r -- "$fzf_opts" | grep -oE -- '--(style|border) [^ ]+' | paste -sd ' ' -)"
expect "a footer, where pickers list their keys, has the color of a header" 'footer:#ff9e64 header:#ff9e64' \
  "${(j: :)${(@M)${(@s:,:)fzf_colors#--color=}:#(footer|header):*}}"
for fzf_context in 'complete:cd:' 'complete:ghdr:pull-requests' 'complete:gciaf:commits' 'complete:git-switch:argument-1'; do
  expect "Tab completion gets the same colors in $fzf_context" "$fzf_colors" \
    "$(_fzf_tab_flags "$fzf_context" 'x ' "$fzf_ref" | grep -e '^--color')"
done
# The omz completers put the kind of list where the argument goes in the
# context, and each kind gets its styles whatever the command: new stands for
# a command whose completer is yet to be written. A list that keeps its order
# is not sorted by fzf-tab, which reads the sort style, nor ranked by fzf,
# which --no-sort tells.
_fzf_tab_order() {  # _fzf_tab_order <context> <command line> [entry...]: kept or sorted, by fzf-tab and by fzf
  print -rn -- "$(PATH="$fzf_bin:$PATH" ZSH_CUSTOM="$fzf_custom" zsh -f -c '
    source "$1"; zstyle -T ":completion:$2" sort && print sorted || print kept' zsh "$repo/fzf/fzf.zsh" "$1") "
  _fzf_tab_flags "$@" | grep -qxe '--no-sort' && print kept || print sorted
}
for fzf_context in 'gciaf:commits|gciaf' 'new:commits|new' 'ghdr:pull-requests|ghdr' 'new:pull-requests|new'; do
  expect "a list of ${${fzf_context%%|*}#*:} keeps its order while filtering: ${fzf_context#*|}" 'kept kept' \
    "$(_fzf_tab_order "complete:${fzf_context%%|*}" "${fzf_context#*|} " "$fzf_ref")"
done
for fzf_context in 'cd:|cd' 'gwtland:argument-1|gwtland' 'git-switch:argument-1|git switch' 'gcfuh:argument-rest|gcfuh' \
  'gresign:argument-1|gresign'; do
  expect "any other list is sorted: ${fzf_context#*|}" 'sorted sorted' \
    "$(_fzf_tab_order "complete:${fzf_context%%|*}" "${fzf_context#*|} " "$fzf_ref")"
done

# The lists that can hold a Git ref preview it, git's own commands and the omz
# functions alike. git is completed by zsh's completer or by the one that comes
# with git, which names no subcommand in its context.
_fzf_tab_preview() {  # _fzf_tab_preview <context> <command line> [entry...]: yes or no
  _fzf_tab_flags "$@" | grep -q '^--preview=' && print yes || print no
}
for fzf_context in 'git-switch:argument-1|git switch' 'git-rebase:options-argument-1|git rebase' \
  'git-commit:option--fixup-1|git commit --fixup=' 'git:argument-rest|git switch' 'gciaf:commits|gciaf' \
  'new:commits|new' 'gwtland:argument-1|gwtland'; do
  expect "completing a ref previews it: ${fzf_context#*|} (${${fzf_context%%|*}#*:})" 'yes' \
    "$(_fzf_tab_preview "complete:${fzf_context%%|*}" "${fzf_context#*|} " "$fzf_file" "$fzf_ref")"
done
for fzf_context in 'cd:|cd' 'ghdr:pull-requests|ghdr' 'gcfuh:argument-rest|gcfuh' 'gresign:argument-1|gresign'; do
  expect "completing anything else previews nothing: ${fzf_context#*|} (${${fzf_context%%|*}#*:})" 'no' \
    "$(_fzf_tab_preview "complete:${fzf_context%%|*}" "${fzf_context#*|} " "$fzf_ref")"
done
expect "completing in another repository (git -C) gets no preview" 'no no' \
  "$(_fzf_tab_preview complete:git-switch:argument-1 'git -C ../other switch ' "$fzf_ref") $(
    _fzf_tab_preview complete:git-add:argument-rest 'git -C ../other add ' "$fzf_file")"

# A list of files and directories previews them through _tab_preview, where
# they are all in one directory, which the flag names, git's own lists without
# a ref included. So does a list of processes, of systemd units, of the user's
# own units after --user, or of environment variables.
_fzf_tab_previewer() {  # _fzf_tab_previewer <context> <command line> [entry...]: ref, or the arguments of _tab_preview; none without a preview
  local preview
  preview="$(_fzf_tab_flags "$@" | sed -n 's/^--preview=//p')"
  case $preview in
    '') print none ;;
    *_git_ref_preview*) print ref ;;
    *) print -r -- "${preview#*&& _tab_preview }" ;;
  esac
}
local fzf_dir="$sandbox/tab {1} dir {}/"
local fzf_in_dir=$'b.py\2<\0>\0realdir\0'$fzf_dir$'\0args\0-f\0word\0b.py'
# The current directory is an empty realdir, which each file repeats
local fzf_file2=$'b.py\2<\0>\0realdir\0\0word\0b.py'
for fzf_context in 'vim:argument-rest|vim' 'cd:|cd' 'git-add:argument-rest|git add' 'git:argument-rest|git add'; do
  expect "a list of files in the current directory previews them: ${fzf_context#*|} (${fzf_context%%:*})" "path {s2} ''" \
    "$(_fzf_tab_previewer "complete:${fzf_context%%|*}" "${fzf_context#*|} " "$fzf_file" "$fzf_file2" "$fzf_option")"
done
expect "a list of files in another directory previews them, and names it" "path {s2} ${(q)fzf_dir}" \
  "$(_fzf_tab_previewer complete:vim:argument-rest 'vim ' "$fzf_in_dir")"
expect "a list of files in two directories previews nothing" 'none' \
  "$(_fzf_tab_previewer complete:vim:argument-rest 'vim ' "$fzf_file" "$fzf_in_dir")"
expect "a list of processes previews them" 'pid {2}' \
  "$(_fzf_tab_previewer complete:kill:argument-rest 'kill ' $'4242 zsh\2<\0>\0word\04242')"
expect "a list of systemd units previews them" 'unit {2}' \
  "$(_fzf_tab_previewer complete:systemctl-status:argument-rest 'systemctl status ' "$fzf_name")"
expect "a list of the user's own systemd units previews them" 'unit {2} --user' \
  "$(_fzf_tab_previewer complete:systemctl-status:argument-rest 'systemctl --user status ' "$fzf_name")"
for fzf_context in '-parameter-:|echo $' '-brace-parameter-:|echo ${' 'export:|export' 'unset:|unset'; do
  expect "a list of variables previews them: ${fzf_context#*|}" 'var {2}' \
    "$(_fzf_tab_previewer "complete:${fzf_context%%|*}" "${fzf_context#*|} " "$fzf_name")"
done
# fzf-tab's tmux popup has the environment of the tmux server, not the shell's
expect "a list of variables opens in the shell, not in fzf-tab's tmux popup" 'fzf' \
  "$(fzf_tmux=1 _fzf_tab_style fzf-command complete:export: 'export ' "$fzf_name")"

# fzf-tab tells the groups of a list apart by their descriptions
expect "the groups of a list are described, and < and > move between them" $'[%d]\n<\n>' \
  "$(PATH="$fzf_bin:$PATH" ZSH_CUSTOM="$fzf_custom" zsh -f -c '
    source "$1"; zstyle -s :completion:complete:cd::descriptions format f; print -r -- "$f"' zsh "$repo/fzf/fzf.zsh"
  )
$(_fzf_tab_style switch-group complete:cd: 'cd ' "$fzf_file")"

# A preview opens below the list, which suits a terminal taller than it is wide:
# a Git ref, a file or a systemd unit fills most of the picker, a process or a
# variable a few rows.
_fzf_tab_window() {  # _fzf_tab_window <context> <command line> [entry...]: where the preview opens; none without a preview
  local flags
  flags="$(_fzf_tab_flags "$@")"
  [[ $flags == *--preview=* ]] || { print none; return }
  print -r -- "${(@)${(@M)${(@f)flags}:#--preview-window=*}#--preview-window=}"
}
for fzf_context in 'git-switch:argument-1|git switch' 'git:argument-rest|git switch' 'gshp:commits|gshp' \
  'new:commits|new' 'gwtland:argument-1|gwtland'; do
  expect "a ref's preview opens below the list: ${fzf_context#*|} (${fzf_context%%:*})" 'down,60%' \
    "$(_fzf_tab_window "complete:${fzf_context%%|*}" "${fzf_context#*|} " "$fzf_ref")"
done
for fzf_context in 'vim:argument-rest|vim' 'git-add:argument-rest|git add' 'git:argument-rest|git add'; do
  expect "a file's preview opens below the list: ${fzf_context#*|} (${fzf_context%%:*})" 'down,60%' \
    "$(_fzf_tab_window "complete:${fzf_context%%|*}" "${fzf_context#*|} " "$fzf_file" "$fzf_option")"
done
expect "a systemd unit's preview opens below the list" 'down,60%' \
  "$(_fzf_tab_window complete:systemctl-status:argument-rest 'systemctl --user status ' "$fzf_name")"
for fzf_context in 'kill:argument-rest|kill' 'export:|export'; do
  expect "a ${${fzf_context#*|}%% *} entry's preview takes a few rows below the list" 'down,3,wrap' \
    "$(_fzf_tab_window "complete:${fzf_context%%|*}" "${fzf_context#*|} " "$fzf_name")"
done

# CTRL-/ makes a preview below the list larger, then hides it, then brings it
# back, as in the fzf-git pickers, and the footer names the key
_fzf_tab_resize() {  # _fzf_tab_resize <context> <command line> [entry...]: the CTRL-/ binding and the footer
  _fzf_tab_flags "$@" | grep -E -- '^--(bind=ctrl-/|footer)' | paste -sd ' ' -
}
local fzf_resize='--bind=ctrl-/:change-preview-window(down,80%|hidden|) --footer=CTRL-/ (resize preview)'
for fzf_context in 'git-switch:argument-1|git switch' 'git:argument-rest|git switch' 'gshp:commits|gshp'; do
  expect "CTRL-/ resizes a ref's preview: ${fzf_context#*|} (${fzf_context%%:*})" "$fzf_resize" \
    "$(_fzf_tab_resize "complete:${fzf_context%%|*}" "${fzf_context#*|} " "$fzf_ref")"
done
for fzf_context in 'vim:argument-rest|vim' 'git:argument-rest|git add'; do
  expect "CTRL-/ resizes a file's preview: ${fzf_context#*|} (${fzf_context%%:*})" "$fzf_resize" \
    "$(_fzf_tab_resize "complete:${fzf_context%%|*}" "${fzf_context#*|} " "$fzf_file" "$fzf_option")"
done
expect "CTRL-/ resizes a systemd unit's preview" "$fzf_resize" \
  "$(_fzf_tab_resize complete:systemctl-status:argument-rest 'systemctl status ' "$fzf_name")"

# In tmux, a list with a preview opens in fzf's own popup over the whole window,
# framed as the fzf-git pickers are, with the input at the top, which fzf-tab's
# --layout=reverse puts there. fzf-tab's popup opens by the cursor, upside down
# when that is above it, which put the input between the list and the preview,
# so it is left the lists without a preview. Outside tmux, every list opens in
# the shell, as fzf-tab does when no fzf-command is set.
_fzf_tab_command() {  # _fzf_tab_command <context> <command line> [entry...]: what fzf-tab runs in tmux
  fzf_tmux=1 _fzf_tab_style fzf-command "$@"
}
for fzf_context in 'git-switch:argument-1|git switch' 'git:argument-rest|git switch' 'gshp:commits|gshp' \
  'new:commits|new' 'gwtland:argument-1|gwtland'; do
  expect "a list of refs opens in fzf's own popup in tmux: ${fzf_context#*|} (${fzf_context%%:*})" 'fzf' \
    "$(_fzf_tab_command "complete:${fzf_context%%|*}" "${fzf_context#*|} " "$fzf_ref")"
done
for fzf_context in 'vim:argument-rest|vim' 'git:argument-rest|git add'; do
  expect "a list of files opens in fzf's own popup in tmux: ${fzf_context#*|} (${fzf_context%%:*})" 'fzf' \
    "$(_fzf_tab_command "complete:${fzf_context%%|*}" "${fzf_context#*|} " "$fzf_file" "$fzf_option")"
done
for fzf_context in 'kill:argument-rest|kill' 'systemctl-status:argument-rest|systemctl status'; do
  expect "a list of ${${fzf_context#*|}%% *} entries opens in fzf's own popup in tmux" 'fzf' \
    "$(_fzf_tab_command "complete:${fzf_context%%|*}" "${fzf_context#*|} " "$fzf_name")"
done
for fzf_context in 'ghdr:pull-requests|ghdr' 'git:argument-rest|git stash' 'cd:|cd'; do
  expect "a list without a preview opens in fzf-tab's popup by the cursor in tmux: ${fzf_context#*|}" 'ftb-tmux-popup' \
    "$(_fzf_tab_command "complete:${fzf_context%%|*}" "${fzf_context#*|} " "$fzf_name" "$fzf_option")"
done
expect "fzf's own popup covers the whole window, in a rounded frame with fzf's full style" \
  '--tmux=100%,100% --style=full:line --border=rounded' \
  "$(_fzf_tab_flags complete:gshp:commits 'gshp ' "$fzf_ref" | grep -E -- '^--(tmux|style|border)=' | paste -sd ' ' -)"
expect "outside tmux a list with a preview opens in the shell" '' \
  "$(_fzf_tab_style fzf-command complete:gshp:commits 'gshp ' "$fzf_ref")"

# Outside tmux, fzf-tab sizes a picker for its list alone, which leaves the
# preview below it a few rows. A list with a preview gets at least 40 rows.
_fzf_tab_size() {  # _fzf_tab_size <context> <command line> [entry...]: least rows; - if unset
  local rows
  rows="$(_fzf_tab_style fzf-min-height "$@")"
  print -r -- "${rows:--}"
}
for fzf_context in 'git-switch:argument-1|git switch' 'git:argument-rest|git switch' 'gciaf:commits|gciaf' \
  'new:commits|new' 'gwtland:argument-1|gwtland'; do
  expect "a list with a preview has room for it: ${fzf_context#*|} (${fzf_context%%:*})" '40' \
    "$(_fzf_tab_size "complete:${fzf_context%%|*}" "${fzf_context#*|} " "$fzf_file" "$fzf_ref")"
done
for fzf_context in 'cd:|cd' 'ghdr:pull-requests|ghdr' 'gcfuh:argument-rest|gcfuh' 'git-switch:argument-1|git -C ../other switch'; do
  expect "a list without a preview keeps its size: ${fzf_context#*|}" '-' \
    "$(_fzf_tab_size "complete:${fzf_context%%|*}" "${fzf_context#*|} " "$fzf_ref")"
done
for fzf_context in 'git-add:argument-rest|git add' 'git:argument-rest|git add' 'vim:argument-rest|vim' 'cd:|cd'; do
  expect "a list of files has room for their preview: ${fzf_context#*|} (${fzf_context%%:*})" '40' \
    "$(_fzf_tab_size "complete:${fzf_context%%|*}" "${fzf_context#*|} " "$fzf_file" "$fzf_option")"
done
for fzf_context in 'kill:argument-rest|kill' 'systemctl-status:argument-rest|systemctl status' 'export:|export'; do
  expect "a list of ${${fzf_context#*|}%% *} entries has room for their preview" '40' \
    "$(_fzf_tab_size "complete:${fzf_context%%|*}" "${fzf_context#*|} " "$fzf_name")"
done
expect "a list of files in two directories keeps its size" '-' \
  "$(_fzf_tab_size complete:vim:argument-rest 'vim ' "$fzf_file" "$fzf_in_dir")"
expect "a list whose flags give it a preview has room for it with no height of its own" '40 -' \
  "$(PATH="$fzf_bin:$PATH" ZSH_CUSTOM="$fzf_custom" zsh -f -c '
    source "$1"
    zstyle ":fzf-tab:complete:new:*" fzf-flags --preview=true
    zstyle ":fzf-tab:complete:old:*" fzf-flags --no-sort
    for _ftb_curcontext in complete:new:argument-1 complete:old:argument-1; do
      rows=()
      zstyle -a ":fzf-tab:$_ftb_curcontext" fzf-min-height rows
      print -rn -- "${rows:--} "
    done' zsh "$repo/fzf/fzf.zsh" 2>&1 | sed 's/ $//')"

# Subcommands, remotes, hosts and settings look like refs in the list, and the
# same commands complete refs further on
for fzf_context in 'git stash' 'git bisect' 'git worktree' 'git worktree remove' 'git remote' 'git remote remove' \
  'git fetch' 'git fetch --prune' 'git pull' 'git push' 'git push -u' 'git clone' 'git config' 'git config --get' \
  'git help' 'git submodule update'; do
  expect "a list that holds no ref gets no preview, and keeps its size: $fzf_context" 'no no -' \
    "$(_fzf_tab_preview complete:git:argument-rest "$fzf_context " "$fzf_name") $(
      _fzf_tab_preview "complete:git-${${(z)fzf_context}[2]}:argument-1" "$fzf_context " "$fzf_name") $(
      _fzf_tab_size complete:git:argument-rest "$fzf_context " "$fzf_name")"
done
for fzf_context in 'git stash drop' 'git bisect start' 'git worktree add -b topic ../topic' \
  'git remote set-branches origin' 'git fetch origin' 'git push -u origin' 'git push origin --delete'; do
  expect "completing a ref further on previews it: $fzf_context" 'yes' \
    "$(_fzf_tab_preview complete:git:argument-rest "$fzf_context " "$fzf_ref")"
done

# The preview as fzf runs it: {2}, the entry's text between the NULs that
# fzf-tab puts around it, is all that fzf fills in, in single quotes.
local fzf_repo="$sandbox/ref-repo" fzf_ref_preview
_root_repo "$fzf_repo" 1
ln -s "$functions_dir" "$fzf_custom/functions"
fzf_ref_preview="$(_fzf_tab_flags complete:git-switch:argument-1 'git switch ' "$fzf_ref" | sed -n 's/^--preview=//p')"
expect "the preview takes nothing but the entry's text from fzf" '{2}' \
  "$(print -r -- "$fzf_ref_preview" | grep -oE '\{[^}]*\}' | sort -u)"
local fzf_branch
for fzf_branch in 'feat/a&b' 'x$(id>ran)' "x';id>ran;'"; do
  _fixture_git -C "$fzf_repo" branch "$fzf_branch"
  expect "the preview shows the commits of the branch $fzf_branch" '1' \
    "$(cd -- "$fzf_repo" && GIT_CONFIG_GLOBAL=/dev/null zsh -f -c "${fzf_ref_preview//\{2\}/${(qq)fzf_branch}}" 2>&1 | grep -c ' R1$')"
done
expect "the preview is in color as fzf runs it, and without it with NO_COLOR" 'yes no' \
  "$(cd -- "$fzf_repo" && export GIT_CONFIG_GLOBAL=/dev/null
     for NO_COLOR in '' 1; do
       export NO_COLOR
       zsh -f -c "${fzf_ref_preview//\{2\}/HEAD}" 2>&1 | grep -q $'\e' && print -n 'yes ' || print -n no
     done)"
expect "no branch's name was run by the preview" 'no' "$([[ -e "$fzf_repo/ran" ]] && print yes || print no)"

# The file preview as fzf runs it. The directory it names holds braces that
# fzf would fill in, were they not quoted: fzf takes a placeholder after a
# backslash as text, and this checks for placeholders as fzf finds them. {s2},
# the entry's text with any spaces at either end of it, is all that fzf fills
# in, and a file's name runs nothing.
local fzf_path_preview fzf_name_file
mkdir -p "$fzf_dir"
fzf_path_preview="$(_fzf_tab_flags complete:vim:argument-rest 'vim ' "$fzf_in_dir" | sed -n 's/^--preview=//p')"
expect "the file preview takes nothing but the entry's text from fzf" '{s2}' \
  "$(print -r -- "$fzf_path_preview" |
     grep -oE '\\?\{[+*sfr]*[0-9,.-]*\}|\\?\{q(:s?[0-9,.-]+)?\}|\\?\{fzf:(query|action|prompt)\}|\\?\{[+*]?f?nf?\}' |
     grep -v '^\\' | sort -u)"
for fzf_name_file in 'a b.py' ' c.py ' 'x$(id>ran).py' "x';id>ran;'.py"; do
  print -r -- 'print("one")' > "$fzf_dir$fzf_name_file"
  expect "the file preview shows the file $fzf_name_file" '1' \
    "$(cd -- "$sandbox" && NO_COLOR=1 zsh -f -c "${fzf_path_preview//\{s2\}/${(qq)fzf_name_file}}" 2>&1 |
       grep -c 'print("one")')"
done
expect "no file's name was run by the file preview" 'no' \
  "$([[ -e $sandbox/ran || -e $fzf_dir/ran ]] && print yes || print no)"

# The previews of a process, a systemd unit and a variable as fzf runs them,
# with stand-ins for ps and systemctl that print how they were run. {2}, the
# entry's text, is all that fzf fills in.
local fzf_stand_ins="$sandbox/stand-ins" fzf_cmd
mkdir -p "$fzf_stand_ins"
for fzf_cmd in ps systemctl; do
  print -r -- '#!/bin/sh
echo "${0##*/} $*"' > "$fzf_stand_ins/$fzf_cmd"
  chmod +x "$fzf_stand_ins/$fzf_cmd"
done
_fzf_tab_run() {  # _fzf_tab_run <context> <command line> <entry's text>: the preview fzf-tab's flags give, as fzf runs it
  local run
  run="$(_fzf_tab_flags "$1" "$2" "$fzf_name" | sed -n 's/^--preview=//p')"
  [[ $run == *'{2}'* ]] || { print -r -- "no {2} in: $run"; return 1; }
  ( cd -- "$sandbox" && PATH="$fzf_stand_ins:$PATH" NO_COLOR=1 FZF_TEST_VAR='a value' \
      zsh -f -c "${run//\{2\}/${(qq)3}}" 2>&1 )
}
expect "the process preview shows its whole command line as fzf runs it" 'ps -ww -o pid,user,etime,args -p 4242' \
  "$(_fzf_tab_run complete:kill:argument-rest 'kill ' '  4242 pts/1    00:00:00 zsh')"
expect "the systemd unit preview shows a user's own unit after --user as fzf runs it" \
  'systemctl --user status --no-pager -- a.service' \
  "$(_fzf_tab_run complete:systemctl-status:argument-rest 'systemctl --user status ' a.service)"
expect "the variable preview shows its value as fzf runs it" 'a value' \
  "$(_fzf_tab_run complete:export: 'export ' FZF_TEST_VAR)"
