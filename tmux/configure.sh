#!/usr/bin/env bash

set -euo pipefail

ln -sf "${DOTFILES_LOCATION}/tmux/tmux.conf" "${HOME}/.tmux.conf"

# tpm and the plugins tmux.conf names are each pinned to a commit in
# tmux/pins, one `name url commit` line each, to reduce supply chain risk from
# a compromised upstream branch. The name is the directory under
# ~/.tmux/plugins that tpm loads the plugin from when tmux starts, so tpm finds
# every plugin in place and fetches none: it could only take the tip of a
# default branch. `just pins` lists the pins that are behind. A plugin is
# named only when this run brought it to a new pin, as the omz Configure step
# does.
while read -r plugin_name repo commit; do
  plugin_dir="${HOME}/.tmux/plugins/${plugin_name}"
  before="$(git --git-dir="${plugin_dir}/.git" rev-parse --verify --quiet HEAD 2> /dev/null || true)"
  "${DOTFILES_LOCATION}/bin/pin_checkout" "${repo}" "${commit}" "${plugin_dir}"
  # A directory that tpm fetched, before the pins, keeps the remote that
  # tpm's prefix + U merges from, which would move the plugin off its pin.
  # Without a remote, prefix + U fails, as it does in a directory made here
  for remote in $(git -C "${plugin_dir}" remote); do
    git -C "${plugin_dir}" remote remove "${remote}"
  done
  if [ "${before}" != "${commit}" ]; then
    echo "🟢 ${plugin_name} is now at its pin, ${commit:0:7}"
  fi
done < "${DOTFILES_LOCATION}/tmux/pins"
