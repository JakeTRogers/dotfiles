# shellcheck shell=bash
# What the Configure step checks share. A Tool's checks are in
# <tool>/configure_test.sh, a bash script that sources this file first and ends
# with finish_checks, as tmux/configure_test.sh does. bin/configure_test and the
# pre-commit hook find that file by its name, so a new one is listed nowhere.
#
# Every check runs a Tool's own configure.sh, or a copy of it in which a
# directory outside HOME is replaced by a throwaway one. HOME is in a throwaway
# directory too, a stand-in for $elevate records each command instead of
# running it, and stand-ins come before the real ones on PATH for the programs
# that would write outside HOME. The checks need awk, cmp from diffutils, stat
# and touch from GNU coreutils, git, and zsh, which runs the omz Configure step.

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=bin/test_harness.sh
source "${repo}/bin/test_harness.sh"

# The usual umask, so that a check gives one result whatever the caller's is.
# gpg's checks need it: a plain mkdir then gives a directory mode 755, not the
# 700 that the gpg Configure step asks for.
umask 022

home="${work}/home"
elevate_log="${work}/elevate.log"

# $elevate prefixes every command a Configure step runs as root, so this
# stand-in records each one and runs none
cat > "${work}/elevate" <<EOF
#!/bin/sh
echo "\$*" >> "${elevate_log}"
EOF
chmod +x "${work}/elevate"

# The stand-ins for programs go in ${bin}, first on PATH, and record what a
# check needs to know in ${command_log}
bin="${work}/bin"
command_log="${work}/command.log"
mkdir "${bin}"

# new_home empties HOME, as on a machine the Installer has never run on
new_home() {
  rm -rf -- "${home}"
  mkdir "${home}"
}

# configure TOOL runs the Configure step of TOOL from the Tool's directory, as
# bin/dotfiles does, in HOME as it is. Its output goes to ${work}/out and its
# exit status to ${status}. A variable set for the call changes that:
#
#   checkout       the Checkout the step is told it runs from, not this one
#   steps          the directory that holds the copy of TOOL's directory to run
#                  the step from, not this Checkout
#   path_first     what goes on PATH before the stand-ins: a directory, or
#                  several separated by colons
#   install_mode   its INSTALL_MODE, not Minimal mode's empty one
#   split_streams  leaves only stdout in ${work}/out, and puts stderr in
#                  ${work}/err
configure() {
  rm -f -- "${elevate_log}" "${command_log}"
  status=0
  (
    if [ -n "${split_streams:-}" ]; then
      exec 2> "${work}/err"
    fi
    cd "${steps:-${repo}}/${1}" &&
      env -u XDG_CONFIG_HOME -u XDG_CACHE_HOME -u ZSH_CUSTOM HOME="${home}" PATH="${path_first:+${path_first}:}${bin}:${PATH}" \
        DOTFILES_LOCATION="${checkout:-${repo}}" INSTALL_MODE="${install_mode:-}" elevate="${work}/elevate" ./configure.sh
  ) > "${work}/out" 2>&1 || status=$?
}

# check_file NAME FILE LINE... passes when the last Configure step exited 0
# and FILE holds exactly LINEs
check_file() {
  local name="${1}" file="${2}"
  shift 2
  if [ "${status}" -ne 0 ]; then
    fail "${name}: exit status ${status}: $(cat "${work}/out")"
  elif ! printf '%s\n' "$@" | cmp -s - "${file}"; then
    fail "${name}: ${file} holds $(cat "${file}" 2>&1)"
  else
    pass "${name}"
  fi
}

# check_output NAME OUTPUT passes when the last Configure step exited 0 and
# printed exactly OUTPUT, one line per entry, or nothing when it is empty
check_output() {
  local name="${1}" output="${2}"
  if [ "${status}" -ne 0 ]; then
    fail "${name}: exit status ${status}: $(cat "${work}/out")"
  elif [ "$(cat "${work}/out")" != "${output}" ]; then
    fail "${name}: printed $(cat "${work}/out")"
  else
    pass "${name}"
  fi
}

# check_kept NAME FILE WARNING passes when the last Configure step exited 0,
# left FILE as its copy in ${work}/before holds it, and printed a ⚠️ line
# that holds WARNING
check_kept() {
  local name="${1}" file="${2}" warning="${3}"
  if [ "${status}" -ne 0 ]; then
    fail "${name}: exit status ${status}: $(cat "${work}/out")"
  elif ! cmp -s "${work}/before" "${file}" 2> /dev/null; then
    fail "${name}: ${file} now holds $(cat "${file}" 2>&1)"
  elif ! grep '^⚠️ ' "${work}/out" | grep -qF -- "${warning}"; then
    fail "${name}: no ⚠️ line holds '${warning}': $(cat "${work}/out")"
  else
    pass "${name}"
  fi
}

# new_plugin_fixture makes ${plugin_fixture}, a local repository that stands in
# for a plugin's, with two commits: ${plugin_first} and ${plugin_second}
# shellcheck disable=SC2034  # the check files use the three variables
new_plugin_fixture() {
  plugin_fixture="${work}/plugin"
  git init -q --template= "${plugin_fixture}"
  git -C "${plugin_fixture}" commit -q --allow-empty -m first
  plugin_first="$(git -C "${plugin_fixture}" rev-parse HEAD)"
  git -C "${plugin_fixture}" commit -q --allow-empty -m second
  plugin_second="$(git -C "${plugin_fixture}" rev-parse HEAD)"
}
