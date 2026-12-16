#!/usr/bin/env zsh

set -euo pipefail
: "${DOTFILES_LOCATION:?DOTFILES_LOCATION must be set to the Checkout's path}"

zsh_custom="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}"

# powerlevel10k and the plugins Oh My Zsh does not ship are each pinned to a
# commit in omz/pins, one `name url commit` line each, to reduce supply chain
# risk from a compromised upstream branch. `just pins` lists the pins that are
# behind. Oh My Zsh's own line is the Install step's.
p10k_dir="${zsh_custom}/themes/powerlevel10k"
p10k_moved=false
while read -r name url commit; do
  case "${name}" in
    ohmyzsh) continue ;;
    powerlevel10k) pin_dir="${p10k_dir}" ;;
    *) pin_dir="${zsh_custom}/plugins/${name}" ;;
  esac
  # pin_checkout prints a line only when it moved the directory
  moved="$("${DOTFILES_LOCATION}/bin/pin_checkout" "${url}" "${commit}" "${pin_dir}")"
  [[ -n "${moved}" ]] || continue
  echo "${moved}"
  if [[ "${name}" == powerlevel10k ]]; then
    p10k_moved=true
  fi
done < "${DOTFILES_LOCATION}/omz/pins"

# patched gitstatusd: powerlevel10k's own gitstatusd cannot read repos with
# relative worktrees. zshrc points powerlevel10k at this copy when its
# version matches the gitstatus powerlevel10k bundles. See omz/gitstatusd/README.md.
# Each case that leaves the prompt with powerlevel10k's own sets p10k_own.
p10k_own=true
source "${DOTFILES_LOCATION}/omz/gitstatusd/gitstatusd.env"
# empty when powerlevel10k has no build.info, which the version check below reports
p10k_gitstatus_version="$( (. "${p10k_dir}/gitstatus/build.info" && print -r -- "${gitstatus_version:-}") 2> /dev/null || true)"
gitstatusd_version="${${release_tag#gitstatusd-}%-*}"
gitstatusd_path="${HOME}/.local/share/gitstatusd/${gitstatusd_version}/gitstatusd"
if [[ -z "${release_tag}" ]]; then
  echo "⚠️ no patched gitstatusd release is pinned, so the prompt uses powerlevel10k's own gitstatusd"
elif [[ "$(uname -m)" != x86_64 ]]; then
  echo "⚠️ patched gitstatusd is built for x86_64 only, so the prompt uses powerlevel10k's own gitstatusd"
elif [[ "${gitstatusd_version}" != "${p10k_gitstatus_version}" ]]; then
  echo "⚠️ patched gitstatusd ${release_tag} does not match powerlevel10k's gitstatus ${p10k_gitstatus_version:-(unknown)}, so the prompt uses powerlevel10k's own gitstatusd"
elif [[ -x "${gitstatusd_path}" ]] && echo "${release_sha256}  ${gitstatusd_path}" | sha256sum --check --status 2> /dev/null; then
  echo "🟢 patched gitstatusd ${release_tag} is already installed"
  p10k_own=false
else
  gitstatusd_download="$(mktemp)"
  if curl -fsSL -o "${gitstatusd_download}" \
      "https://github.com/${release_repo}/releases/download/${release_tag}/gitstatusd-linux-x86_64" &&
    echo "${release_sha256}  ${gitstatusd_download}" | sha256sum --check --status 2> /dev/null; then
    mkdir -p "${gitstatusd_path:h}"
    install -m 755 "${gitstatusd_download}" "${gitstatusd_path}"
    echo "🟢 patched gitstatusd ${release_tag} installed"
    p10k_own=false
  else
    echo "⚠️ patched gitstatusd ${release_tag} failed to download or verify, so the prompt uses powerlevel10k's own gitstatusd"
  fi
  rm -f "${gitstatusd_download}"
fi

# powerlevel10k names the gitstatusd it needs, with its sha256, in its own
# gitstatus/install.info. When the prompt uses that one, fetch it once this run
# brought powerlevel10k to a new commit, so the first prompt does not have to;
# gitstatus/install leaves a gitstatusd that is already there alone. When the
# patched one is installed the prompt never runs powerlevel10k's own, so it is
# not fetched.
if [[ "${p10k_moved}" == true && "${p10k_own}" == true ]]; then
  "${p10k_dir}/gitstatus/install"
fi

ln -sf "${DOTFILES_LOCATION}/omz/aliases.zsh" "${zsh_custom}/aliases.zsh"
ln -sf --no-dereference "${DOTFILES_LOCATION}/omz/functions" "${zsh_custom}/functions"
ln -sf "${DOTFILES_LOCATION}/omz/variables.zsh" "${zsh_custom}/variables.zsh"
ln -sf "${DOTFILES_LOCATION}/omz/zshrc" "${HOME}/.zshrc"
ln -sf "${DOTFILES_LOCATION}/omz/p10k.zsh" "${HOME}/.p10k.zsh"

# remove_dead_links DIR deletes each symlink directly in DIR that points into
# the Checkout at a file the Checkout no longer has. Any other dangling link
# is the user's own and is kept, such as one into a share that is not mounted
# during the run. -xtype l is true only for a link whose target is missing.
# (b) quotes what -lname would read as a pattern in the Checkout's path.
remove_dead_links() {
  find "${1}" -maxdepth 1 -xtype l -lname "${(b)DOTFILES_LOCATION}/*" -delete
}

# remove this repo's dead symlinks from the zsh custom directory
if [ -e "${zsh_custom}" ]; then
  remove_dead_links "${zsh_custom}"
fi

# remove this repo's dead symlinks from the custom completions directory or create it if it doesn't exist
if [ -e "${zsh_custom}/completions" ]; then
  remove_dead_links "${zsh_custom}/completions"
else
  mkdir -p "${zsh_custom}/completions"
fi

# link every completion that is not linked yet, in one ln. A link that is there
# is left alone, so that the directory's date is when its links last changed.
unlinked=()
for completion in "${DOTFILES_LOCATION}/omz/completions"/*; do
  if [[ ! "${zsh_custom}/completions/${completion:t}" -ef "${completion}" ]]; then
    unlinked+=("${completion}")
  fi
done
if (( ${#unlinked} )); then
  ln -sf -t "${zsh_custom}/completions" "${unlinked[@]}"
fi

# delete zsh's dump of the completions when a completion or a link to one is
# newer, or either directory, whose date says when a file last came or went.
# compinit reads only the dump while the number of files it would read, the zsh
# version and Oh My Zsh's commit stay the same, so it would miss a completion
# that took another's place or has a new #compdef line. Oh My Zsh keeps the dump
# in its own cache directory or, when it cannot write there, in the user's, as
# .zcompdump-<host>-<zsh version>, with a compiled copy in .zwc. The next shell
# writes a new one.
dumps_deleted=false
for dump in "${HOME}/.oh-my-zsh/cache"/.zcompdump-*(N.) "${XDG_CACHE_HOME:-${HOME}/.cache}/oh-my-zsh"/.zcompdump-*(N.); do
  if [[ -n "$(find "${DOTFILES_LOCATION}/omz/completions" "${zsh_custom}/completions" -newer "${dump}" -print -quit)" ]]; then
    rm -f -- "${dump}"
    dumps_deleted=true
  fi
done
if [[ "${dumps_deleted}" == true ]]; then
  echo "🟢 deleted zsh's cache of the completions, which changed: the next shell makes a new one"
fi

# link the omz scripts into ~/bin
# remove this repo's dead symlinks from the custom scripts directory or create it if it doesn't exist
if [ -e "${HOME}/bin" ]; then
  remove_dead_links "${HOME}/bin"
else
  mkdir -p "${HOME}/bin"
fi

# link every custom script, in one ln
ln -sf -t "${HOME}/bin" "${DOTFILES_LOCATION}/omz/scripts"/*
