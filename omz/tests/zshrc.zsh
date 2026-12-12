# covers: omz/zshrc omz/checkout_reminder.zsh
#
# zshrc chooses the editor from what is installed: Minimal mode has no nvim,
# and a Rebuild of a Dev container with a Home volume leaves only vi. Start an
# interactive zsh on the real zshrc, in a scratch home whose oh-my-zsh is an
# empty stub, with only stub editors on PATH, and ask Git which editor it opens.
# Run outside the checkout and without global config, so neither can set one.
local editor_home="$scratch/editor-home" editor_bin="$scratch/editor-bin" editor_stub
mkdir -p "$editor_home/.oh-my-zsh" "$editor_bin"/{nvim-vim,vim,none}
: > "$editor_home/.oh-my-zsh/oh-my-zsh.sh"
ln -s "$repo/omz/zshrc" "$editor_home/.zshrc"
for editor_stub in nvim-vim/nvim nvim-vim/vim vim/vim; do
  print -r -- '#!/bin/sh' > "$editor_bin/$editor_stub"
  chmod +x "$editor_bin/$editor_stub"
done
_zshrc_git_editor() {  # _zshrc_git_editor <editor-bin subdirectory> [NAME=value...]
  ( cd -- "$scratch" &&
    env -i HOME="$editor_home" USER=test TERM=xterm-256color PATH="$editor_bin/$1" \
      GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_BIN="${commands[git]}" \
      "${@:2}" "${commands[zsh]}" -d -i -c '"$GIT_BIN" var GIT_EDITOR' 2>/dev/null )
}
local ssh='SSH_CONNECTION=192.0.2.1 50000 192.0.2.2 22'
expect "zshrc opens nvim when it is installed" 'nvim' "$(_zshrc_git_editor nvim-vim)"
expect "zshrc opens vim over SSH even when nvim is installed" 'vim' "$(_zshrc_git_editor nvim-vim "$ssh")"
expect "zshrc opens vim when nvim is not installed" 'vim' "$(_zshrc_git_editor vim)"
expect "zshrc opens vi when neither nvim nor vim is installed" 'vi' "$(_zshrc_git_editor none)"

# zshrc makes an agent shell's commits unsigned through GIT_CONFIG_COUNT, which
# must beat a repo that signs, keep the pairs a parent set, and not grow in a
# nested shell. Same scratch home, in a repo whose own config signs; each probe
# prints commit.gpgsign as git reads it, then the pairs zshrc left.
local sign_repo="$scratch/sign-repo"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git init -q "$sign_repo" &&
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git -C "$sign_repo" config commit.gpgsign true
local sign_probe='print -r -- "$("$GIT_BIN" config commit.gpgsign)" ${GIT_CONFIG_COUNT-unset} ${GIT_CONFIG_KEY_0-}=${GIT_CONFIG_VALUE_0-} ${GIT_CONFIG_KEY_1-}=${GIT_CONFIG_VALUE_1-}'
_zshrc_signing() {  # _zshrc_signing <snippet> [NAME=value...]: its output in an interactive zsh on zshrc
  ( cd -- "$sign_repo" &&
    env -i HOME="$editor_home" USER=test TERM=xterm-256color PATH="$editor_bin/none" \
      GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null \
      GIT_BIN="${commands[git]}" ZSH_BIN="${commands[zsh]}" \
      "${@:2}" "${commands[zsh]}" -d -i -c "$1" 2>/dev/null )
}
expect "zshrc makes an agent shell's commits unsigned" 'false 1 commit.gpgsign=false =' \
  "$(_zshrc_signing "$sign_probe" AI_AGENT=test)"
expect "zshrc leaves signing alone outside an agent shell" 'true unset = =' \
  "$(_zshrc_signing "$sign_probe")"
expect "zshrc keeps the config pairs an agent shell inherits" \
  $'false 2 push.default=nothing commit.gpgsign=false\nnothing' \
  "$(_zshrc_signing "$sign_probe; \"\$GIT_BIN\" config push.default" AI_AGENT=test \
    GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=push.default GIT_CONFIG_VALUE_0=nothing)"
expect "zshrc adds no second pair in a nested agent shell" 'false 1 commit.gpgsign=false =' \
  "$(_zshrc_signing '"$ZSH_BIN" -d -i -c '"${(q)sign_probe}" AI_AGENT=test)"
expect "zshrc leaves a malformed GIT_CONFIG_COUNT alone" 'x =' \
  "$(_zshrc_signing 'print -r -- $GIT_CONFIG_COUNT ${GIT_CONFIG_KEY_0-}=${GIT_CONFIG_VALUE_0-}' \
    AI_AGENT=test GIT_CONFIG_COUNT=x)"

# Oh My Zsh is pinned to a commit in omz/pins, and its own update reminder
# would move it off that pin.
expect "zshrc keeps Oh My Zsh's update reminder off" 'disabled' \
  "$(_zshrc_signing 'zstyle -s :omz:update mode mode; print -r -- "$mode"')"

# zshrc autoloads every file in $ZSH_CUSTOM/functions and must leave its loop
# variable out of the interactive shell. The stub oh-my-zsh.sh sets no
# ZSH_CUSTOM, so the probe passes one that holds a single function file, and
# prints whether `file` is set, then whether that function was autoloaded.
local leak_custom="$scratch/leak-custom"
mkdir -p "$leak_custom/functions"
: > "$leak_custom/functions/leak_probe_fn"
expect "zshrc leaves no loop variable behind after autoloading the functions" '0 1' \
  "$(_zshrc_signing 'print -r -- ${+file} ${+functions[leak_probe_fn]}' ZSH_CUSTOM="$leak_custom")"
