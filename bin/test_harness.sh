# shellcheck shell=bash
# What the bash checks share: agents/test.sh, bin/configure_test,
# bin/installer_test and bin/pins_test source this file first, and end with
# finish_checks. It keeps git off the repo being committed to, off the
# caller's config and off the network, and gives the checks:
#
#   ${work}      a throwaway directory, deleted when the script exits
#   pass NAME    reports a check that passed
#   fail REASON  reports one that failed, and counts it

# A git hook runs with GIT_DIR, GIT_INDEX_FILE and the like set for the repo
# being committed to. Drop them, or every git command in a check acts on that
# repo.
# shellcheck disable=SC2046
unset $(git rev-parse --local-env-vars)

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
