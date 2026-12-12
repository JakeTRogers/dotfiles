#!/usr/bin/env bash

set -e

###
# Installation of packages, configurations, and dotfiles
###

# The one argument is the Install mode: full for Full mode on Workstations, or
# minimal, the same as no argument, for Minimal mode on Dev containers and Lab
# servers. Anything else is refused here, before the run changes the machine.
usage='usage: ./install.sh [minimal|full]'
if [ "$#" -gt 1 ]; then
  printf '%s\n' "🔴 too many arguments: $*" "${usage}" >&2
  exit 2
fi
case "${1:-}" in
  full)
    mode='full'
    ;;
  '' | minimal)
    mode='minimal'
    ;;
  *)
    printf '%s\n' "🔴 unknown argument: ${1}" "${usage}" >&2
    exit 2
    ;;
esac

# The Checkout is the directory this script is in, wherever the run is started
# from. CDPATH is emptied so that cd goes to that directory and prints nothing.
DOTFILES_LOCATION="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
export DOTFILES_LOCATION

# Each Tool's own scripts read INSTALL_MODE: 'full' in Full mode, and empty in
# Minimal mode
if [ "${mode}" = 'full' ]; then
  export INSTALL_MODE='full'
else
  export INSTALL_MODE=''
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
  "${DOTFILES_LOCATION}/bin/dotfiles" "${tool}"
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
