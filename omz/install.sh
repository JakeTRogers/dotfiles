#!/usr/bin/env zsh

set -euo pipefail
: "${DOTFILES_LOCATION:?DOTFILES_LOCATION must be set to the dotfiles repo path}"

# Oh My Zsh is pinned to a commit in omz/pins, to reduce supply chain risk from
# a compromised upstream branch. Its own installer is not used: it checks out
# the tip of master, and all it adds is a ~/.zshrc that the Configure step
# replaces. bin/dotfiles finds no `omz` command, so this Install step runs on
# a first run and on every Re-run, and brings a missing ~/.oh-my-zsh and an
# older one to the pin alike.
omz_dir="${HOME}/.oh-my-zsh"
url='' commit=''
while read -r name pin_url pin_commit; do
  if [[ "${name}" == ohmyzsh ]]; then
    url="${pin_url}" commit="${pin_commit}"
  fi
done < "${DOTFILES_LOCATION}/omz/pins"
if [[ -z "${commit}" ]]; then
  echo "🔴 omz/pins has no ohmyzsh line" >&2
  exit 1
fi

before="$(git --git-dir="${omz_dir}/.git" rev-parse --verify --quiet HEAD 2> /dev/null || true)"
# As Oh My Zsh's installer does: zsh's compinit refuses completion directories
# that a umask such as 002 leaves group-writable
umask g-w,o-w
"${DOTFILES_LOCATION}/bin/pin_checkout" "${url}" "${commit}" "${omz_dir}"
if [[ "${before}" == "${commit}" ]]; then
  echo "🟢 oh-my-zsh is already installed"
else
  echo "🟢 oh-my-zsh is now at its pin, ${commit[1,7]}"
fi
