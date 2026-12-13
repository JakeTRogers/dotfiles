#!/usr/bin/env bash

set -euo pipefail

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

# bat finds this repo's theme only in its cache, so build the cache when it is
# out of date: when it is missing, when another bat version built it, which
# bat refuses and a Tool upgrade of bat leaves behind, or when a file of this
# repo's settings changed after it was built. The two questions to bat keep
# quiet: a bat built for a newer glibc warns on every call, as on
# rockylinux:9, and one that cannot answer leaves the cache out of date, so
# the build shows what is wrong.
if command -v bat &> /dev/null; then
  bat_cache_dir="$(bat --cache-dir 2> /dev/null || true)"
  bat_version="$(bat --version 2> /dev/null || true)"
  bat_version="${bat_version#bat }"
  bat_version="${bat_version%% *}"
  if [ -f "${bat_cache_dir}/themes.bin" ] &&
    grep -qxF "bat_version: ${bat_version}" "${bat_cache_dir}/metadata.yaml" 2> /dev/null &&
    [ -z "$(find "${DOTFILES_LOCATION}/bat/config" -newer "${bat_cache_dir}/themes.bin" -print -quit)" ]; then
    echo "🟢 bat's theme cache is current"
  else
    bat cache --build
    echo "🟢 bat's theme cache was rebuilt"
  fi
fi
