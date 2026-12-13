#!/usr/bin/env bash

set -euo pipefail

# gpg expects a home directory that only its owner can enter, and warns on
# every call about one that others can. A new one gets that mode whatever the
# umask is. One that was already there is the user's, so its mode is left to
# them, with the command that tightens it.
gnupg_dir="${HOME}/.gnupg"
if [ -d "${gnupg_dir}" ]; then
  mode="$(stat -L -c '%a' "${gnupg_dir}")"
  if ((8#${mode} & 8#077)); then
    echo "⚠️ ${gnupg_dir} has mode ${mode}, which lets other accounts into it; gpg expects 700, so run: chmod 700 '${gnupg_dir}'"
  fi
else
  mkdir -m 700 "${gnupg_dir}"
fi
ln -sf "${DOTFILES_LOCATION}/gpg/gpg-agent.conf" "${gnupg_dir}/gpg-agent.conf"
