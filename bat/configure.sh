#!/usr/bin/env bash

set -e

# bat reads its settings and themes from ~/.config/bat, which is linked to
# this repo's. In a ~/.config/bat that is a directory of the user's own, ln
# would put the link inside it, over a config file there, and bat would find
# neither the settings nor the theme. So that one is left as it is.
bat_config_dir="${HOME}/.config/bat"
if [ -e "${bat_config_dir}" ] && [ ! -L "${bat_config_dir}" ]; then
  echo "⚠️ ${bat_config_dir} exists and is not a symlink, so the bat settings and theme were not applied; remove it and run the Installer again"
  exit 0
fi
mkdir -p "${bat_config_dir%/*}"
ln -snf "${DOTFILES_LOCATION}/bat/config" "${bat_config_dir}"

# Build bat theme cache so custom themes are available
if command -v bat &>/dev/null; then
  bat cache --build
fi
