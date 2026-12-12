#!/usr/bin/env bash

set -e

###
# Installation of packages, configurations, and dotfiles
###

# DOTFILES repo path
DOTFILES_LOCATION="$(pwd)"
export DOTFILES_LOCATION

# INSTALL_MODE == 'full' for Full mode on Workstations, else Minimal mode on
# Dev containers and Lab servers
export INSTALL_MODE="${1}"
if [ "${INSTALL_MODE}" = 'full' ]; then
  mode='full'
else
  mode='minimal'
fi

# create elevate variable to use sudo if needed
if [ "$EUID" -eq 0 ]; then
  elevate=''
else
  elevate='sudo'
fi
export elevate

# Some Tools install into ~/.local/bin, which may not be on PATH until zsh
# runs, so add it for this run's post-install checks
export PATH="${HOME}/.local/bin:${PATH}"

###
# Run each Tool the Install mode includes, in the order the Tool list,
# tools.list, names them
###
source "${DOTFILES_LOCATION}/bin/tool_list.sh"
read_tool_list "${DOTFILES_LOCATION}/tools.list"
mapfile -t tools < <(list_tools "${mode}")
for tool in "${tools[@]}"; do
  ./bin/dotfiles "${tool}"
done

###
# Record what this run applied. omz/checkout_reminder.zsh compares it with the
# Checkout at shell start, and names the command to run again.
###
if commit="$(git -C "${DOTFILES_LOCATION}" rev-parse HEAD 2> /dev/null)"; then
  state_dir="${XDG_STATE_HOME:-${HOME}/.local/state}/dotfiles"
  mkdir -p "${state_dir}"
  printf 'commit=%s\nmode=%s\n' "${commit}" "${mode}" > "${state_dir}/installed"
fi

echo "🟢 dotfiles setup complete"
