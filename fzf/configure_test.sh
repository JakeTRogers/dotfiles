#!/usr/bin/env bash
# Check the fzf Configure step: where it puts fzf-git.sh, which fzf.zsh
# sources, and what it says of its pin.
#
#   bin/configure_test fzf

set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=bin/configure_harness.sh
source "${here%/*}/bin/configure_harness.sh"

# The step runs from a stand-in Checkout whose pin is the plugin fixture, in a
# HOME where the omz Install step has made ZSH_CUSTOM, which fzf needs.
new_plugin_fixture
fzf_checkout="${work}/fzf_checkout"
mkdir -p "${fzf_checkout}/fzf" "${fzf_checkout}/bin"
: > "${fzf_checkout}/fzf/fzf.zsh"
cp "${repo}/bin/pin_checkout" "${fzf_checkout}/bin/"
zsh_custom="${home}/.oh-my-zsh/custom"
fzf_git_dir="${home}/.local/share/fzf-git.sh"

# check_link NAME LINK TARGET passes when the last Configure step exited 0 and
# LINK is a symlink to TARGET
check_link() {
  local name="${1}" link="${2}" target="${3}"
  if [ "${status}" -ne 0 ]; then
    fail "${name}: exit status ${status}: $(cat "${work}/out")"
  elif [ ! -L "${link}" ] || [ "$(readlink "${link}")" != "${target}" ]; then
    fail "${name}: ${link} is $(ls -l "${link}" 2>&1)"
  else
    pass "${name}"
  fi
}

###
# fzf: fzf-git.sh, from its pinned commit
###
echo "fzf-git.sh ${plugin_fixture} ${plugin_first}" > "${fzf_checkout}/fzf/pins"
new_home
mkdir -p "${zsh_custom}"
checkout="${fzf_checkout}" configure fzf
check_output 'fzf says it brought fzf-git.sh to its pin on a first run' "🟢 fzf-git.sh is now at its pin, ${plugin_first:0:7}"
if [ "$(git -C "${fzf_git_dir}" rev-parse HEAD 2>&1)" = "${plugin_first}" ]; then
  pass 'fzf checks fzf-git.sh out at its pin'
else
  fail "fzf checks fzf-git.sh out at $(git -C "${fzf_git_dir}" rev-parse HEAD 2>&1), not ${plugin_first}"
fi
check_link 'fzf links fzf-git.sh in ZSH_CUSTOM to the pinned checkout' \
  "${zsh_custom}/fzf-git.sh" "${fzf_git_dir}/fzf-git.sh"
check_link 'fzf links fzf.zsh in ZSH_CUSTOM to the Checkout' \
  "${zsh_custom}/fzf.zsh" "${fzf_checkout}/fzf/fzf.zsh"

checkout="${fzf_checkout}" configure fzf
check_output 'fzf says nothing of fzf-git.sh already at its pin' ''
echo "fzf-git.sh ${plugin_fixture} ${plugin_second}" > "${fzf_checkout}/fzf/pins"
checkout="${fzf_checkout}" configure fzf
check_output 'fzf says it brought fzf-git.sh to a pin that moved' "🟢 fzf-git.sh is now at its pin, ${plugin_second:0:7}"

# Before the pin, the Checkout held its own copy of fzf-git.sh, and the link
# in ZSH_CUSTOM led there. That copy is gone, so the link must not stay.
new_home
mkdir -p "${zsh_custom}"
ln -s "${fzf_checkout}/fzf/fzf-git.sh" "${zsh_custom}/fzf-git.sh"
checkout="${fzf_checkout}" configure fzf
check_link 'fzf moves the link to the Checkout'"'"'s old copy of fzf-git.sh to the pinned checkout' \
  "${zsh_custom}/fzf-git.sh" "${fzf_git_dir}/fzf-git.sh"

finish_checks 'fzf Configure step'
