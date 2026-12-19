#!/usr/bin/env bash
# Check the git Configure step: the shared hooks it installs.
#
#   bin/configure_test git

set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=bin/configure_harness.sh
source "${here%/*}/bin/configure_harness.sh"

###
# git: the shared hooks
###
# check_hooks NAME passes when the last Configure step exited 0 and left each
# shared hook in the directory core.hooksPath names as an executable copy of
# this repo's, not a link to it. It goes over every hook in this repo's
# directory, and names post-checkout too, so it fails when this repo has none.
check_hooks() {
  local name="${1}" source hook target
  if [ "${status}" -ne 0 ]; then
    fail "${name}: exit status ${status}: $(cat "${work}/out")"
    return
  fi
  for source in "${repo}/git/git-template/hooks/post-checkout" "${repo}"/git/git-template/hooks/*; do
    hook="${source##*/}"
    target="${home}/.git-template/hooks/${hook}"
    if [ -L "${target}" ] || [ ! -f "${target}" ] || [ ! -x "${target}" ] ||
      ! cmp -s "${source}" "${target}"; then
      fail "${name}: ${hook} is not an executable copy of this repo's: $(ls -la "${home}/.git-template/hooks" 2>&1)"
      return
    fi
  done
  pass "${name}"
}

new_home
configure git
check_hooks 'git installs every shared hook, post-checkout included, as an executable copy'

finish_checks 'git Configure step'
