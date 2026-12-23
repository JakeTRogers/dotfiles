# if fzf is installed configure it
if command -v fzf &> /dev/null; then
  # The colors of every fzf picker: Tokyo Night in its "night" variant, which
  # bat and delta use too. They are the ones in folke/tokyonight.nvim's
  # extras/fzf/tokyonight_night.sh, plus its blue for the label on a border
  # and its orange of the header for the footer, where pickers list their keys.
  #
  # Each picker has fzf's full style inside a rounded frame: a line between the
  # input, the list, the header, the footer and the preview, the current line
  # highlighted across, and the count of matches on the input line. --style
  # comes first, as --border then replaces the line it sets for the frame.
  # The frame also keeps --tmux to a popup on tmux 3.7 and later, where fzf
  # would otherwise open a floating pane, which is not modal.
  () {
    local colors='--color=bg+:#283457,bg:#16161e,border:#27a1b9,fg:#c0caf5,footer:#ff9e64,gutter:#16161e'
    colors+=',header:#ff9e64,hl+:#2ac3de,hl:#2ac3de,info:#545c7e,label:#7aa2f7,marker:#ff007c'
    colors+=',pointer:#ff007c,prompt:#2ac3de,query:#c0caf5:regular,scrollbar:#27a1b9'
    colors+=',separator:#ff9e64,spinner:#ff007c'
    export FZF_DEFAULT_OPTS="--height 80% --tmux 100%,100% --layout reverse --style full:line --border rounded $colors"

    # fzf-tab, which runs Tab completion, does not read FZF_DEFAULT_OPTS, as
    # some options there would break it, so it gets the colors on their own. A
    # style for one command replaces the general one, so each repeats them.
    #
    # fzf-tab's context has no tag, only the completer, the command and the
    # argument, so the omz completers put the kind of list where the argument
    # goes: commits or pull-requests. Each kind has its styles here, and a
    # command whose completer lists one needs none of its own.
    #
    # Those lists keep the newest-first order their completers give them.
    # zsh's own menu keeps it already, but fzf-tab sorts a list unless the sort
    # style says not to, and fzf ranks the matches while filtering unless
    # --no-sort says not to, which each such list gets from the same style, in
    # unsorted. fzf-tab reads the sort style in its own context, which none of
    # zsh's own matches: there the completer comes after an empty field.
    zstyle ':completion:complete:*:(commits|pull-requests)' sort false
    local unsorted='zstyle -T ":completion:$_ftb_curcontext" sort || reply+=(--no-sort)'
    zstyle -e ':fzf-tab:complete:*:pull-requests' fzf-flags "reply=(${(q)colors}); $unsorted"

    # fzf-tab tells the groups of a list apart, such as the files and the
    # options, by their descriptions, and < and > move between them
    zstyle ':completion:*:descriptions' format '[%d]'
    zstyle ':fzf-tab:*' switch-group '<' '>'

    # A list previews what its highlighted entry names: a Git ref, a file or a
    # directory, a process, a systemd unit or an environment variable. The
    # preview is a flag rather than fzf-tab's fzf-preview style, which puts the
    # command line in the code it runs: fzf would fill in the {2} of `git diff
    # stash@{2}`, or the {} of `find -exec`, there with the entry, and a
    # branch's or a file's name would run. Here {2}, the entry's text, is the
    # only thing filled in, and fzf quotes it. The shell that fzf runs it in
    # has none of this one's functions, so it autoloads every omz function, as
    # the commands in omz/scripts do, and a preview can call any of them.
    local functions_dir="${(q)${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}}/functions"
    local load="autoload -Uz -- $functions_dir/*(.N)"
    local preview="--preview=$load && _git_ref_preview {2}"
    local tab_preview="--preview=$load && _tab_preview"
    # A preview opens below the list, at 60% of the picker's height, which
    # suits a terminal taller than it is wide. In tmux, a picker with a preview
    # opens in fzf's own popup over the whole window, as the fzf-git pickers
    # do, with the input at the top. fzf-tab's popup opens by the cursor, and
    # upside down when that is above it, which put the input between the list
    # and the preview. Outside tmux, where --tmux does nothing, fzf-tab sizes
    # the picker for its list alone, too small to hold a preview too, so a list
    # whose flags have a --preview= gets at least 40 rows, by fzf-min-height
    # below. CTRL-/ makes the preview larger, then hides it, then brings it
    # back, as in the fzf-git pickers, and the footer says so, as the other
    # pickers list their keys.
    local -a popup=(--tmux=100%,100% --style=full:line --border=rounded)
    local -a window=(--preview-window=down,60% '--bind=ctrl-/:change-preview-window(down,80%|hidden|)'
      '--footer=CTRL-/ (resize preview)' $popup)
    local context

    # Files and directories preview where all of them in the list are in one
    # directory, the realdir that fzf-tab records for each in _ftb_compcap,
    # which the flag then names, quoted so that fzf fills in nothing there.
    # in_dir puts the directories in dirs, and succeeds when there is one. The
    # current directory is empty, and (u) drops an empty string that repeats,
    # so each starts with an x until it is named. The entry is {s2}, not {2},
    # which would lose a space at either end of a name, as fzf trims a field.
    local in_dir='local -a dirs=("${(@u)${(@)${(@)${(@M)_ftb_compcap:#*[[:cntrl:]]realdir[[:cntrl:]]*}#*[[:cntrl:]]realdir[[:cntrl:]]}%%[[:cntrl:]]*}/#/x}"); (( $#dirs == 1 ))'
    local path_preview="reply+=(${(q)tab_preview}\" path {s2} \${(q)\${dirs[1]#x}}\" ${(@q)window})"
    zstyle -e ':fzf-tab:*' fzf-flags "reply=(${(q)colors}); $in_dir && $path_preview"
    zstyle -e ':fzf-tab:*' fzf-min-height 'local -a flags
      zstyle -a ":fzf-tab:$_ftb_curcontext" fzf-flags flags
      (( ${flags[(I)--preview=*]} )) && reply=(40)'

    # A process shows its whole command line and an environment variable its
    # value, each in a few rows below the list, and a systemd unit its status,
    # of the user's own units after --user. fzf-tab's tmux popup has the
    # environment of the tmux server rather than the shell's, so a list of
    # variables opens in the shell.
    local vars='(-parameter-|-brace-parameter-|export|unset)'
    zstyle ':fzf-tab:complete:kill:*' fzf-flags $colors "$tab_preview pid {2}" --preview-window=down,3,wrap $popup
    zstyle -e ':fzf-tab:complete:systemctl-*:*' fzf-flags \
      "reply=(${(q)colors} ${(q)tab_preview}\" unit {2}\${words[(r)--user]:+ --user}\" ${(@q)window})"
    zstyle ":fzf-tab:complete:$vars:*" fzf-flags $colors "$tab_preview var {2}" --preview-window=down,3,wrap
    zstyle ":fzf-tab:complete:$vars:*" fzf-command fzf

    # A list of commits previews them, and keeps its order as the sort style
    # says, as above. gwtland's list of branches previews them too.
    zstyle -e ':fzf-tab:complete:*:commits' fzf-flags "reply=(${(q)colors} ${(q)preview} ${(@q)window}); $unsorted"
    zstyle ':fzf-tab:complete:gwtland:*' fzf-flags $colors $preview $window
    # git's own commands complete files and options too, so look at the list
    # each time: a list with a ref previews the refs, and one of files previews
    # them, as above, and keeps its size; options alone get no preview. fzf-tab
    # keeps the list in _ftb_compcap, where a file has a realdir. An option
    # before the subcommand can name another repository (git -C), which the
    # preview would not see. Subcommands, remotes, hosts and settings look like
    # refs in the list, so no_ref matches the words before it, options aside,
    # that only those follow. The first context is the one of the completer that
    # comes with git, the second the one of zsh's.
    local no_ref='bisect|bundle|clone|fetch|gui|instaweb|maintenance|notes|pull|push|rerere|sparse-checkout|stash'
    no_ref+='|(remote|worktree)(| [^ ]##)|(config|help|submodule)(| *)'
    local has_ref='[[ $words[2] != -* && ${(j: :)${(@)words[2,CURRENT-1]:#-*}} != ('$no_ref')'
    has_ref+=' && -n ${_ftb_compcap:#(-*|*[[:cntrl:]]realdir[[:cntrl:]]*)} ]]'
    local has_files="[[ \$words[2] != -* ]] && { $in_dir; }"
    for context in 'git:argument-rest' 'git-*:*'; do
      zstyle -e ":fzf-tab:complete:$context" fzf-flags \
        "reply=(${(q)colors}); if $has_ref; then reply+=(${(q)preview} ${(@q)window}); elif $has_files; then $path_preview; fi"
    done

    # In tmux, the picker that the --tmux among its flags asks for, fzf's own
    # popup, and fzf-tab's by the cursor for any other. A list of variables
    # opens in the shell, as above.
    if [[ -n ${TMUX-} ]] && command -v ftb-tmux-popup >/dev/null 2>&1; then
      zstyle -e ':fzf-tab:*' fzf-command 'local -a flags
        zstyle -a ":fzf-tab:$_ftb_curcontext" fzf-flags flags
        if (( ${flags[(I)--tmux=*]} )); then reply=(fzf); else reply=(ftb-tmux-popup); fi'
    fi
  }
  # fd lists the files that fzf picks from where fzf's own walker would, but
  # leaves out what .gitignore names, such as build output. The walker skips
  # only .git and node_modules. Debian and Ubuntu name fd fdfind. Without
  # either, the walker lists them. CTRL-T lists files and directories, as the
  # walker does for it, and ALT-C directories alone.
  () {
    local fd=${${commands[fd]:+fd}:-${commands[fdfind]:+fdfind}}
    [[ -n $fd ]] || return 0
    local list="$fd --hidden --follow --exclude .git"
    export FZF_DEFAULT_COMMAND="$list --type file"
    export FZF_CTRL_T_COMMAND=$list
    export FZF_ALT_C_COMMAND="$list --type directory"
  }
  export FZF_CTRL_T_OPTS='--preview-window="bottom,70%,border-top" --preview "bat --color=always --style=header,grid --line-range :500 {}"'
  export FZF_ALT_C_OPTS="--preview 'tree -C {} | head -200'"
  # CTRL-R lists each entry as its history number and the command. The preview,
  # hidden until `?`, shows a long command in full: {2..} is the entry without
  # its number, where {} would hand bat the whole entry as a file name. printf
  # prints it as it is; zsh's echo would expand the backslashes in it.
  export FZF_CTRL_R_OPTS="--preview 'printf \"%s\\n\" {2..} | bat --color=always -pl zsh' --preview-window down:3:hidden:wrap --bind '?:toggle-preview'"

  # source fzf key bindings
  source <(fzf --zsh)

  # source fzf git integration
  source "${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/fzf-git.sh"

  # override fzf git integration defaults
  _fzf_git_fzf() {
    # The stash and reflog pickers list newest first, as the commit picker
    # does, and keep that order while filtering, which fzf-git.sh has only the
    # commit picker do. Each runs fzf through this function.
    local -a order
    case ${funcstack[2]-} in
      _fzf_git_stashes|_fzf_git_lreflogs) order=(--no-sort) ;;
    esac
    # --border alone would draw the line of the full style in FZF_DEFAULT_OPTS,
    # which also takes --tmux to a floating pane rather than a popup.
    #
    # fzf cuts off the long lines of a preview unless told to wrap them, and
    # cannot scroll it sideways. A picker's own --preview-window and CTRL-/
    # both keep the wrapping, as neither says anything of it.
    #
    # ALT-F in the commit picker opens another picker in a bash of its own,
    # where fzf-git.sh defines this function from __fzf_git_fzf, or else with
    # its own options. So the code here has to work in bash too.
    __fzf_git_fzf=$(declare -f _fzf_git_fzf) \
    fzf --height=80% --tmux 100%,100% \
        --layout=reverse --multi --min-height=20 --border=rounded \
        --border-label-pos=2 \
        --color='header:italic:underline' \
        --preview-window='bottom,70%,border-top,wrap-word' \
        --bind='alt-w:toggle-preview-wrap-word' \
        --footer='CTRL-/ (resize preview) ╱ ALT-W (wrap preview)' \
        --bind='ctrl-/:change-preview-window(down,50%,border-top|hidden|)' $order "$@"
  }

  # gcof, gaf, and gswt live in omz/functions/ alongside every other user
  # command, so they are autoloaded, completed, and covered by `cheat`.
fi
