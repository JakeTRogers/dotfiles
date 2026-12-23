#!/usr/bin/env bash

set -euo pipefail

# getRelease lives in ~/.local/bin, installed without sudo, on every machine.
# bin/dotfiles runs this only when getRelease is not on PATH, and configure.sh
# runs it to replace a getRelease that its history does not record, so it
# always installs the latest release.
#
# The script that release attaches downloads a binary for this machine, checks
# it against the release's checksums.txt, and runs it to install and record the
# same release. It gets the directory and the command for this run only, since
# one passed as its argument would be saved as installDir. Saving both settings
# is left to configure.sh, which does so once every binary has moved. Without
# the command, a saved one that runs sudo would leave root the owner of
# ~/.local/bin/getRelease.
readonly script_url='https://github.com/JakeTRogers/getRelease/releases/latest/download/install.sh'

# pipefail makes a failed download fail the pipe, as sh succeeds on no input
if ! curl -fsSL "${script_url}" |
  GETRELEASE_INSTALLDIR="${HOME}/.local/bin" GETRELEASE_INSTALLCOMMAND='install -m 755 {source} {target}' sh; then
  echo "🔴 getRelease install failed: could not run ${script_url}" >&2
  exit 1
fi

echo '🟢 getRelease installed'
