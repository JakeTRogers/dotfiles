#!/usr/bin/env bash

set -euo pipefail

user=$(whoami)

# get users current shell directly from /etc/passwd (avoids depending on getent,
# which is missing on some minimal images) and stays consistent with the
# /etc/passwd check used below to decide whether to run chsh
current_shell=$(basename "$(grep "^${user}:" /etc/passwd | cut -d: -f7)")
if [ "${current_shell}" = "$(basename "$(command -v zsh)")" ]; then
  echo "🟢 the login shell is already zsh"
else
  # chsh is missing on minimal RHEL-family images (util-linux-user) and pointless in containers
  if command -v chsh &> /dev/null; then
    # skip chsh if the current user is not in /etc/passwd (e.g. ldap user)
    if grep -q "^${user}:" /etc/passwd; then
      # shellcheck disable=SC2086,SC2154  # $elevate is exported by install.sh and must word-split
      if ${elevate:-} chsh -s "$(command -v zsh)" "${user}"; then
        echo "🟢 changed the login shell to zsh for ${user}"
      else
        echo "⚠️ unable to change login shell to zsh"
      fi
    else
      echo "⚠️ user ${user} not found in /etc/passwd, skipping login shell change"
    fi
  else
    echo "⚠️ chsh not available, skipping login shell change"
  fi
fi

# The hand-off to zsh, for a login that still starts another shell, where chsh
# is missing or could not change the login shell. It goes between two marker
# lines into the file a login shell reads, so that a Re-run replaces only
# those lines and every other line of the file stays the user's.
#
# sh and bash read that file, never zsh, and sh is dash on Debian and Ubuntu,
# so the hand-off is written in POSIX sh. Only login shells read the file, so
# zsh starts as a login shell too, and only an interactive shell hands off: a
# session script that reads the file stays the shell it is.
readonly handoff_start='# >>> dotfiles zsh >>>'
readonly handoff_end='# <<< dotfiles zsh <<<'
mapfile -t handoff << 'HANDOFF'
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
# ~/.profile, whichever file bash read
mapfile -t unmarked_handoff << 'UNMARKED'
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

# update_handoff FILE ACTION brings the marked block in FILE up to date. The
# ACTION put writes the hand-off: in place of the block an earlier run wrote,
# or after the last line of a file that has none, which is created when it is
# missing. The ACTION drop takes the block out, and creates no file. Either
# way the unmarked lines an earlier Checkout wrote at the top of FILE go, or
# they would run before the block. Every other line stays as it is, and FILE
# is written in place, so it keeps its mode and a symlink stays one. A FILE
# whose marker lines do not pair up does not say which lines are the block's,
# so it is left alone.
update_handoff() {
  local file="${1}" action="${2}" line state=before
  local -a lines=() rest=() kept=() block=()
  # "${array[*]}" joins the lines with newlines, to compare them as one string
  local IFS=$'\n'

  if [ -f "${file}" ]; then
    mapfile -t lines < "${file}"
  elif [ "${action}" = drop ]; then
    return
  fi
  if [ "${action}" = put ]; then
    block=("${handoff_start}" "${handoff[@]}" "${handoff_end}")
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
      kept+=("${block[@]}")
    elif [ "${line}" = "${handoff_start}" ] || [ "${line}" = "${handoff_end}" ]; then
      state=unpaired
      break
    elif [ "${state}" != inside ]; then
      kept+=("${line}")
    fi
  done

  if [ "${state}" = inside ] || [ "${state}" = unpaired ]; then
    echo "⚠️ ${file} has '${handoff_start}' and '${handoff_end}' lines that do not pair up, so it was left as it is; remove those lines and run the Installer again"
    return
  fi
  if [ "${state}" = before ] && [ "${action}" = put ]; then
    # an empty line sets the block off from the lines above it
    if [ "${#kept[@]}" -gt 0 ] && [ -n "${kept[${#kept[@]} - 1]}" ]; then
      kept+=('')
    fi
    kept+=("${block[@]}")
  fi

  # a file that already holds all of this is not written again
  if [ ! -f "${file}" ] || [ "${kept[*]}" != "${lines[*]}" ]; then
    if [ "${#kept[@]}" -eq 0 ]; then
      : > "${file}"
    else
      printf '%s\n' "${kept[@]}" > "${file}"
    fi
  fi
}

# A bash login shell reads only the first of these files that it finds, so
# the hand-off goes into that one: ~/.bash_profile on the RHEL family, which
# gives every account one, and ~/.profile on Debian and Ubuntu, which give
# neither of the other two. The block an earlier run left in another of them
# is taken out, so the one copy is the one a Re-run keeps up to date. Two of
# the names may be one file, through a link, which then keeps its block.
login_files=("${HOME}/.bash_profile" "${HOME}/.bash_login" "${HOME}/.profile")
handoff_file="${HOME}/.profile"
for login_file in "${login_files[@]}"; do
  if [ -f "${login_file}" ]; then
    handoff_file="${login_file}"
    break
  fi
done
update_handoff "${handoff_file}" put
for login_file in "${login_files[@]}"; do
  if [ ! "${login_file}" -ef "${handoff_file}" ]; then
    update_handoff "${login_file}" drop
  fi
done
