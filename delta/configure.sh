#!/usr/bin/env bash

set -euo pipefail

# git/gitconfig includes delta.gitconfig from the directory of the XDG git
# config, and git skips a missing include. This link is what turns delta on, so
# a machine without this Tool keeps the pager git/gitconfig sets.
git_xdg_dir="${XDG_CONFIG_HOME:-${HOME}/.config}/git"
mkdir -p "${git_xdg_dir}"
ln -sf "${DOTFILES_LOCATION}/delta/gitconfig" "${git_xdg_dir}/delta.gitconfig"
