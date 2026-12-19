# shellcheck shell=bash
# What the bash checks share. agents/test.sh, git/pre_push_test.sh,
# git/post_checkout_test.sh, bin/installer_test, bin/lint_ci_test,
# bin/pins_test and bin/configure_test source this file first, and so does
# each <tool>/configure_test.sh that bin/configure_test runs, through
# bin/configure_harness.sh. Each script of checks ends with finish_checks.
#
# This file runs the checks apart from the caller's terminal and environment,
# keeps git off the caller's config and off the network, and gives the checks:
#
#   ${work}      a throwaway directory, deleted when the script exits
#   pass NAME    reports a check that passed
#   fail REASON  reports one that failed, and counts it

# Start the script again with no terminal and only the variables named here, so
# that a check gives one result for an agent, in CI and in a commit from a
# terminal:
# - a git hook runs with GIT_DIR, GIT_INDEX_FILE and the like set for the repo
#   being committed to, and every git command in a check would act on that repo
# - an interactive zsh exports colour variables, which pprint prints
# - a program can ask a question on /dev/tty, whatever its stdin is. setsid,
#   which macOS lacks, leaves no terminal to ask on.
# Ctrl-C reaches only this first run, which passes it on to the checks. A script
# that isolated checks run, as bin/configure_test does, is not started again.
if [ -z "${CHECKS_ISOLATED-}" ]; then
  isolated=(env -i CHECKS_ISOLATED=1 HOME="${HOME}" PATH="${PATH}" TERM=dumb)
  for name in LANG LC_ALL TMPDIR; do
    [ -z "${!name-}" ] || isolated+=("${name}=${!name}")
  done
  ! command -v setsid > /dev/null || isolated=(setsid "${isolated[@]}")
  "${isolated[@]}" "${BASH}" "${0}" "$@" < /dev/null &
  checks=$!
  trap 'kill -TERM -- "-${checks}" 2> /dev/null || kill -TERM "${checks}"; exit 130' HUP INT TERM
  status=0
  wait "${checks}" || status=$?
  exit "${status}"
fi

work="$(mktemp -d)"
trap 'rm -rf -- "${work}"' EXIT
# Resolve symlinks such as macOS's /tmp so paths compare equal to git's
work="$(cd "${work}" && pwd -P)"

# Isolate git from the caller's config, hooks and templates, and let it read
# local repositories only, so no check can reach the network
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="${work}/gitconfig" GIT_ALLOW_PROTOCOL=file
git config --global user.name test
git config --global user.email test@example.invalid
git config --global init.defaultBranch main
git config --global commit.gpgsign false

failures=0
fail() { echo "🔴 ${1}"; failures=$((failures + 1)); }
pass() { echo "🟢 ${1}"; }

# finish_checks WHAT, the last line of a script, says whether all the WHAT
# checks passed, and exits 1 when one failed
finish_checks() {
  if [ "${failures}" -ne 0 ]; then
    echo "🔴 ${failures} ${1} check(s) failed"
    exit 1
  fi
  echo "🟢 all ${1} checks passed"
}
