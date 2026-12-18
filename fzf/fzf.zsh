# if fzf is installed configure it
if command -v fzf &> /dev/null; then
  # The colors of every fzf picker: Tokyo Night in its "night" variant, which
  # bat and delta use too. They are the ones in folke/tokyonight.nvim's
  # extras/fzf/tokyonight_night.sh, plus its blue for the label on a border.
  () {
    local colors='--color=bg+:#283457,bg:#16161e,border:#27a1b9,fg:#c0caf5,gutter:#16161e'
    colors+=',header:#ff9e64,hl+:#2ac3de,hl:#2ac3de,info:#545c7e,label:#7aa2f7,marker:#ff007c'
    colors+=',pointer:#ff007c,prompt:#2ac3de,query:#c0caf5:regular,scrollbar:#27a1b9'
    colors+=',separator:#ff9e64,spinner:#ff007c'
    export FZF_DEFAULT_OPTS="--height 80% --tmux 100%,100% --layout reverse --border rounded $colors"

    # fzf-tab, which runs Tab completion, does not read FZF_DEFAULT_OPTS, as
    # some options there would break it, so it gets the colors on their own. A
    # style for one command replaces the general one, so each repeats them.
    zstyle ':fzf-tab:*' fzf-flags $colors
    # --no-sort keeps the commits and the Dependabot pull requests newest-first
    # while filtering. omz/zshrc turns off the sort of the whole list.
    zstyle ':fzf-tab:complete:ghdr:*' fzf-flags $colors --no-sort

    # A list that can hold a Git ref previews it. The preview is a flag rather
    # than fzf-tab's fzf-preview style, which puts the command line in the code
    # it runs: fzf would fill in the {2} of `git diff stash@{2}` there with the
    # entry, and a branch's name would run. Here {2}, the entry's text, is the
    # only thing filled in, and fzf quotes it.
    local functions_dir="${(q)${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}}/functions"
    local preview="--preview=autoload -Uz $functions_dir/_git_ref_preview $functions_dir/_use_color && _git_ref_preview {2}"
    # fzf-tab sizes a picker for its list alone, too small for a preview beside
    # it. Give one with a preview at least 20 rows, and in tmux, where fzf-tab
    # opens a popup, 120 columns by 24 rows, as far as the window has room.
    # --no-sort is for the lists of commits, as above.
    local context order
    for context order in \
      '(gciaf|gcif|ghist):*' --no-sort \
      'git_tag_semver:argument-[12]' --no-sort \
      '(grias|gresign|gwtland):*' '' \
      'gcfuh:option-*' ''; do
      zstyle ":fzf-tab:complete:$context" fzf-flags $colors $order $preview
      zstyle ":fzf-tab:complete:$context" fzf-min-height 20
      zstyle ":fzf-tab:complete:$context" popup-min-size 120 24
    done
    # git's own commands complete files and options too, so look at the list
    # each time: one of those alone gets no preview, and keeps its size. fzf-tab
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
    for context in 'git:argument-rest' 'git-*:*'; do
      zstyle -e ":fzf-tab:complete:$context" fzf-flags \
        "reply=(${(q)colors}); $has_ref && reply+=(${(q)preview})"
      zstyle -e ":fzf-tab:complete:$context" fzf-min-height "$has_ref && reply=(20)"
      zstyle -e ":fzf-tab:complete:$context" popup-min-size "$has_ref && reply=(120 24)"
    done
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
    fzf --height=80% --tmux 100%,100% \
        --layout=reverse --multi --min-height=20 --border \
        --border-label-pos=2 \
        --color='header:italic:underline' \
        --preview-window='bottom,70%,border-top' \
        --bind='ctrl-/:change-preview-window(down,50%,border-top|hidden|)' $order "$@"
  }

  # gcof, gaf, and gswt live in omz/functions/ alongside every other user
  # command, so they are autoloaded, completed, and covered by `cheat`.
fi
