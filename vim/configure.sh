#!/usr/bin/env bash

set -euo pipefail

if [ "${INSTALL_MODE:-}" = 'full' ]; then
  mkdir -p "${HOME}/.vim/autoload" "${HOME}/.vim/bundle" "${HOME}/.vim/ftdetect"
  ln -sf "${DOTFILES_LOCATION}/vim/vimrc" "${HOME}/.vimrc"

  # pathogen and the vim plugins are each pinned to a commit in vim/pins, one
  # `name url commit` line each, to reduce supply chain risk from a compromised
  # upstream branch. `just pins` lists the pins that are behind
  plugin_names=()
  while read -r plugin_name repo commit; do
    # pathogen is one file from its pinned commit, not a plugin directory. The
    # commit of the last download that succeeded is recorded beside it, so a
    # Re-run downloads it again, and needs the network, only when the pin moved
    # or the file is missing. The download takes the file's place once it is
    # whole, so one that breaks off leaves the file that the record names
    if [ "${plugin_name}" = 'vim-pathogen' ]; then
      pathogen="${HOME}/.vim/autoload/pathogen.vim"
      if [ ! -f "${pathogen}" ] || [ "$(cat "${HOME}/.vim/autoload/.pathogen-pin" 2> /dev/null)" != "${commit}" ]; then
        curl -fLSso "${pathogen}.download" "https://raw.githubusercontent.com/tpope/vim-pathogen/${commit}/autoload/pathogen.vim"
        mv -f "${pathogen}.download" "${pathogen}"
        echo "${commit}" > "${HOME}/.vim/autoload/.pathogen-pin"
      fi
      continue
    fi
    plugin_dir="${HOME}/.vim/bundle/${plugin_name}"
    plugin_names+=("${plugin_name}")

    before="$(git --git-dir="${plugin_dir}/.git" rev-parse --verify --quiet HEAD 2> /dev/null || true)"
    "${DOTFILES_LOCATION}/bin/pin_checkout" "${repo}" "${commit}" "${plugin_dir}"
    if [ "${before}" != "${commit}" ]; then
      echo "🟢 ${plugin_name} is now at its pin, ${commit:0:7}"
    fi
  done < "${DOTFILES_LOCATION}/vim/pins"

  # remove any previously installed plugins that are no longer listed in vim/pins
  for plugin_dir in "${HOME}/.vim/bundle"/*; do
    [ -d "${plugin_dir}" ] || continue
    plugin_name="$(basename "${plugin_dir}")"

    keep=false
    for name in "${plugin_names[@]}"; do
      if [ "${name}" = "${plugin_name}" ]; then
        keep=true
        break
      fi
    done

    if [ "${keep}" = false ]; then
      rm -rf "${plugin_dir}"
      echo "🟢 removed ${plugin_name}, which vim/pins no longer names"
    fi
  done
fi
