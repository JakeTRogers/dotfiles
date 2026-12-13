#!/usr/bin/env bash
# Check the vim Configure step: the pathogen.vim it downloads, and what it says
# of the plugins it brings to their pins.
#
#   bin/configure_test vim

set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=bin/configure_harness.sh
source "${here%/*}/bin/configure_harness.sh"

###
# vim: pathogen, the one file it downloads
###
# In Full mode the step downloads pathogen.vim from its pinned commit. It
# runs from a stand-in Checkout that pins pathogen and no plugin, with a
# stand-in curl that writes the commit it was asked for into the file. It fails
# as with no network while ${work}/curl.fails exists, and as when the transfer
# breaks off while ${work}/curl.breaks_off does.
vim_checkout="${work}/vim_checkout"
mkdir -p "${vim_checkout}/vim"
: > "${vim_checkout}/vim/vimrc"
pathogen="${home}/.vim/autoload/pathogen.vim"
pathogen_url='https://raw.githubusercontent.com/tpope/vim-pathogen'
first_pin='1111111111111111111111111111111111111111'
second_pin='2222222222222222222222222222222222222222'
cat > "${bin}/curl" <<EOF
#!/bin/sh
echo "curl \$*" >> "${command_log}"
if [ -e "${work}/curl.fails" ]; then
  echo "curl: (7) Failed to connect to raw.githubusercontent.com port 443" >&2
  exit 7
fi
if [ -e "${work}/curl.breaks_off" ]; then
  echo "pathogen fr" > "\${2}"
  echo "curl: (18) end of response with 12426 bytes missing" >&2
  exit 18
fi
url="\${3#${pathogen_url}/}"
echo "pathogen from \${url%%/*}" > "\${2}"
EOF
chmod +x "${bin}/curl"

# pin_pathogen COMMIT pins pathogen to COMMIT in the stand-in Checkout
pin_pathogen() {
  echo "vim-pathogen https://github.com/tpope/vim-pathogen.git ${1}" > "${vim_checkout}/vim/pins"
}

# check_pathogen NAME COMMIT DOWNLOADED passes when the last Configure step
# exited 0, left pathogen.vim as downloaded from COMMIT, and called curl when
# DOWNLOADED is yes, or did not when it is no
check_pathogen() {
  local name="${1}" commit="${2}" downloaded="${3}" called=no
  if [ -e "${command_log}" ]; then
    called=yes
  fi
  if [ "${status}" -ne 0 ]; then
    fail "${name}: exit status ${status}: $(cat "${work}/out")"
  elif [ "$(cat "${pathogen}" 2>&1)" != "pathogen from ${commit}" ]; then
    fail "${name}: pathogen.vim holds $(cat "${pathogen}" 2>&1)"
  elif [ "${called}" != "${downloaded}" ]; then
    fail "${name}: called curl: ${called}: $(cat "${command_log}" 2> /dev/null)"
  else
    pass "${name}"
  fi
}

pin_pathogen "${first_pin}"
new_home
checkout="${vim_checkout}" install_mode=full configure vim
check_pathogen 'vim downloads pathogen from its pin in Full mode' "${first_pin}" yes

# A Re-run needs no network: before, it downloaded pathogen every time, and
# stopped the Installer when it could not
touch "${work}/curl.fails"
touch -d '2001-01-01 00:00:00' "${pathogen}"
checkout="${vim_checkout}" install_mode=full configure vim
check_pathogen 'vim downloads nothing on a Re-run with no network when the pin has not moved' "${first_pin}" no
if [ "$(stat -c '%Y' "${pathogen}")" = "$(date -d '2001-01-01 00:00:00' +%s)" ]; then
  pass 'vim leaves pathogen.vim untouched when the pin has not moved'
else
  fail 'vim wrote pathogen.vim when the pin had not moved'
fi

# A pin that moved with no network fails the step, and the next run tries again
pin_pathogen "${second_pin}"
checkout="${vim_checkout}" install_mode=full configure vim
if [ "${status}" -ne 0 ] && grep -qF 'Failed to connect' "${work}/out"; then
  pass 'vim fails when pathogen cannot be downloaded from its moved pin'
else
  fail "vim did not fail when pathogen could not be downloaded: exit status ${status}: $(cat "${work}/out")"
fi
rm -f -- "${work}/curl.fails"
checkout="${vim_checkout}" install_mode=full configure vim
check_pathogen 'vim downloads pathogen again once the pin has moved' "${second_pin}" yes

# curl writes the file as it downloads, so a transfer that breaks off leaves
# part of one. The record still names the commit of the last whole download, so
# a pin that moves back to it downloads nothing: the old file has to be there.
touch "${work}/curl.breaks_off"
pin_pathogen "${first_pin}"
checkout="${vim_checkout}" install_mode=full configure vim
if [ "${status}" -eq 18 ] && [ "$(cat "${pathogen}")" = "pathogen from ${second_pin}" ]; then
  pass 'vim fails and keeps the old pathogen.vim when its download breaks off'
else
  fail "vim did not fail and keep pathogen.vim when its download broke off: exit status ${status}: $(cat "${pathogen}" "${work}/out")"
fi
pin_pathogen "${second_pin}"
checkout="${vim_checkout}" install_mode=full configure vim
check_pathogen 'vim has the old pathogen.vim when the pin moves back after that' "${second_pin}" no
rm -f -- "${work}/curl.breaks_off"

rm "${pathogen}"
checkout="${vim_checkout}" install_mode=full configure vim
check_pathogen 'vim downloads pathogen again when pathogen.vim is missing' "${second_pin}" yes

# Each plugin is named when the run brings it to a new pin, as tmux's are, and
# when the run removes it because vim/pins no longer names it
mkdir -p "${vim_checkout}/bin"
cp "${repo}/bin/pin_checkout" "${vim_checkout}/bin/"
new_plugin_fixture
echo "example ${plugin_fixture} ${plugin_first}" >> "${vim_checkout}/vim/pins"
checkout="${vim_checkout}" install_mode=full configure vim
check_output 'vim says it brought a plugin to its pin' "🟢 example is now at its pin, ${plugin_first:0:7}"
checkout="${vim_checkout}" install_mode=full configure vim
check_output 'vim says nothing of a plugin already at its pin' ''
pin_pathogen "${second_pin}"
checkout="${vim_checkout}" install_mode=full configure vim
check_output 'vim says it removed a plugin that vim/pins no longer names' '🟢 removed example, which vim/pins no longer names'

new_home
configure vim
if [ "${status}" -ne 0 ] || [ -e "${command_log}" ] || [ -e "${home}/.vim" ]; then
  fail "vim did more than nothing in Minimal mode: exit status ${status}: $(cat "${work}/out" "${command_log}" 2> /dev/null)"
else
  pass 'vim downloads nothing in Minimal mode'
fi

finish_checks 'vim Configure step'
