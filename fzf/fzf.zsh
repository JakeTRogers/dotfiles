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
    zstyle ':fzf-tab:complete:(gciaf|gcif|ghdr|ghist):*' fzf-flags $colors --no-sort
    zstyle ':fzf-tab:complete:git_tag_semver:argument-[12]' fzf-flags $colors --no-sort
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
    fzf --height=80% --tmux 100%,100% \
        --layout=reverse --multi --min-height=20 --border \
        --border-label-pos=2 \
        --color='header:italic:underline' \
        --preview-window='bottom,70%,border-top' \
        --bind='ctrl-/:change-preview-window(down,50%,border-top|hidden|)' "$@"
  }

  # gcof, gaf, and gswt live in omz/functions/ alongside every other user
  # command, so they are autoloaded, completed, and covered by `cheat`.
fi
