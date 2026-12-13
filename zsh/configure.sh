#!/usr/bin/env bash

set -e

user=$(whoami)

# get users current shell directly from /etc/passwd (avoids depending on getent,
# which is missing on some minimal images) and stays consistent with the
# /etc/passwd check used below to decide whether to run chsh
current_shell=$(basename "$(grep "^$user:" /etc/passwd | cut -d: -f7)")
if [ "$current_shell" = "$(basename "$(command -v zsh)")" ]; then
  echo "Login shell is already zsh, skipping chsh"
else
  # chsh is missing on minimal RHEL-family images (util-linux-user) and pointless in containers
  if command -v chsh &> /dev/null; then
    # skip chsh if the current user is not in /etc/passwd (e.g. ldap user)
    if grep -q "^$user:" /etc/passwd; then
      echo "Changing login shell to zsh for user $user"
      # shellcheck disable=SC2086,SC2154  # $elevate is exported by install.sh and must word-split
      $elevate chsh -s "$(command -v zsh)" "$user" || echo "⚠️ unable to change login shell to zsh"
    else
      echo "⚠️ user $user not found in /etc/passwd, skipping login shell change"
    fi
  else
    echo "⚠️ chsh not available, skipping login shell change"
  fi
fi

# The hand-off to zsh, for a login that still starts another shell, where chsh
# is missing or could not change the login shell. It goes into ~/.profile
# between two marker lines, so that a Re-run replaces only those lines and
# every other line of the file stays the user's.
#
# sh and bash read ~/.profile, never zsh, and sh is dash on Debian and Ubuntu,
# so the hand-off is written in POSIX sh. Only login shells read the file, so
# zsh starts as a login shell too, and only an interactive shell hands off: a
# session script that reads the file stays the shell it is.
readonly handoff_start='# >>> dotfiles zsh >>>'
readonly handoff_end='# <<< dotfiles zsh <<<'
mapfile -t handoff <<'HANDOFF'
# override shell assignment
case $- in
  *i*)
    if [ -z "${NOZSH:-}" ] && command -v zsh > /dev/null 2>&1; then
      case "${TERM:-}" in
        xterm | xterm-256color | screen)
          SHELL=$(command -v zsh)
          export SHELL
          exec zsh -l
          ;;
      esac
    fi
    ;;
esac
HANDOFF
# Before the hand-off had markers, every run wrote these lines as the whole of
# ~/.profile
mapfile -t unmarked_handoff <<'UNMARKED'
# override shell assignment
if [ -z "${NOZSH}" ] && [ $TERM = "xterm" -o $TERM = "xterm-256color" -o $TERM = "screen" ] && type zsh &> /dev/null; then
  export SHELL=$(which zsh)
  if [[ -o login ]]; then
    exec zsh -l
  else
    exec zsh
  fi
fi
UNMARKED

# write_handoff FILE puts the hand-off into FILE as a marked block: in place
# of the block an earlier run wrote, or after the last line of a file that has
# none, which is created when it is missing. The unmarked lines an earlier
# Checkout wrote at the top of FILE are dropped, or they would run before the
# block. Every other line stays as it is, and FILE is written in place, so it
# keeps its mode and a symlink stays one. A FILE whose marker lines do not
# pair up does not say which lines are the block's, so it is left alone.
write_handoff() {
  local file="${1}" line state=before
  local -a lines=() rest=() kept=()
  # "${array[*]}" joins the lines with newlines, to compare them as one string
  local IFS=$'\n'

  if [ -f "${file}" ]; then
    mapfile -t lines < "${file}"
  fi
  rest=("${lines[@]}")
  if [ "${lines[*]:0:${#unmarked_handoff[@]}}" = "${unmarked_handoff[*]}" ]; then
    rest=("${lines[@]:${#unmarked_handoff[@]}}")
  fi

  for line in "${rest[@]}"; do
    if [ "${line}" = "${handoff_start}" ] && [ "${state}" = before ]; then
      state=inside
    elif [ "${line}" = "${handoff_end}" ] && [ "${state}" = inside ]; then
      state=after
      kept+=("${handoff_start}" "${handoff[@]}" "${handoff_end}")
    elif [ "${line}" = "${handoff_start}" ] || [ "${line}" = "${handoff_end}" ]; then
      state=unpaired
      break
    elif [ "${state}" != inside ]; then
      kept+=("${line}")
    fi
  done

  case "${state}" in
    inside | unpaired)
      echo "⚠️ ${file} has '${handoff_start}' and '${handoff_end}' lines that do not pair up, so the hand-off to zsh was not written there; remove those lines and run the Installer again"
      return
      ;;
    before)
      # an empty line sets the block off from the lines above it
      if [ "${#kept[@]}" -gt 0 ] && [ -n "${kept[${#kept[@]} - 1]}" ]; then
        kept+=('')
      fi
      kept+=("${handoff_start}" "${handoff[@]}" "${handoff_end}")
      ;;
  esac

  # a file that already holds all of this is not written again
  if [ ! -f "${file}" ] || [ "${kept[*]}" != "${lines[*]}" ]; then
    printf '%s\n' "${kept[@]}" > "${file}"
  fi
}

write_handoff "${HOME}/.profile"
