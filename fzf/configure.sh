#!/usr/bin/env bash

set -euo pipefail

zsh_custom="${ZSH_CUSTOM:-${HOME}/.oh-my-zsh/custom}"

# symlink the fzf config file
ln -sf "${DOTFILES_LOCATION}/fzf/fzf.zsh" "${zsh_custom}/fzf.zsh"

# fzf-git.sh, the CTRL-G pickers, is pinned to a commit in fzf/pins, its one
# `name url commit` line, to reduce supply chain risk from a compromised
# upstream branch. `just pins` lists the pin when it is behind. fzf.zsh sources
# it through the link in ZSH_CUSTOM, which before the pin led to a copy in the
# Checkout; ln -sf moves an old link along.
read -r _ url commit < "${DOTFILES_LOCATION}/fzf/pins"
fzf_git_dir="${HOME}/.local/share/fzf-git.sh"
"${DOTFILES_LOCATION}/bin/pin_checkout" "${url}" "${commit}" "${fzf_git_dir}"
ln -sf "${fzf_git_dir}/fzf-git.sh" "${zsh_custom}/fzf-git.sh"
