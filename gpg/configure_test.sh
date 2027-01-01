#!/usr/bin/env bash
# Check the gpg Configure step: the ~/.gnupg it creates, and the one it finds.
#
#   bin/configure_test gpg

set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=bin/configure_harness.sh
source "${here%/*}/bin/configure_harness.sh"

###
# gpg: the mode of ~/.gnupg
###
gnupg_dir="${home}/.gnupg"

# check_gnupg NAME MODE WARNING passes when the last Configure step exited 0,
# left ~/.gnupg with MODE and the link to this repo's gpg-agent.conf in it,
# and printed a ⚠️ line that holds WARNING, or no ⚠️ line when it is empty
check_gnupg() {
  local name="${1}" mode="${2}" warning="${3}"
  if [ "${status}" -ne 0 ]; then
    fail "${name}: exit status ${status}: $(cat "${work}/out")"
  elif [ "$(stat -c '%a' "${gnupg_dir}")" != "${mode}" ]; then
    fail "${name}: ~/.gnupg has mode $(stat -c '%a' "${gnupg_dir}"), not ${mode}"
  elif [ "$(readlink "${gnupg_dir}/gpg-agent.conf")" != "${repo}/gpg/gpg-agent.conf" ]; then
    fail "${name}: ~/.gnupg/gpg-agent.conf is not a link to this repo's: $(ls -la "${gnupg_dir}")"
  elif [ -z "${warning}" ] && grep -q '⚠️' "${work}/out"; then
    fail "${name}: warned: $(cat "${work}/out")"
  elif [ -n "${warning}" ] && ! grep '^⚠️ ' "${work}/out" | grep -F -- "${warning}" > /dev/null; then
    fail "${name}: no ⚠️ line holds '${warning}': $(cat "${work}/out")"
  else
    pass "${name}"
  fi
}

# gpg warns on every call about a home directory that others can enter
new_home
configure gpg
check_gnupg 'gpg creates ~/.gnupg with mode 700' 700 ''
configure gpg
check_gnupg 'gpg says nothing about a ~/.gnupg with mode 700 on a later run' 700 ''

# A directory that was already there is the user's: the step names the
# command and leaves the mode to them
for mode in 755 750 705; do
  new_home
  mkdir -m "${mode}" "${gnupg_dir}"
  configure gpg
  check_gnupg "gpg leaves a ~/.gnupg with mode ${mode} as it is and names the chmod to run" "${mode}" \
    "chmod 700 '${gnupg_dir}'"
done

finish_checks 'gpg Configure step'
