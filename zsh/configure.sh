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

: "${DOTFILES_LOCATION:?DOTFILES_LOCATION must be set to the path of the Checkout}"

# Two blocks go into the file a login shell reads, each between two marker
# lines of its own, so that a Re-run replaces only those lines and every other
# line of the file stays the user's. sh and bash read that file, never zsh,
# and sh is dash on Debian and Ubuntu, so the blocks are written in POSIX sh.
#
# The hand-off to zsh, for a login that still starts another shell, where chsh
# is missing or could not change the login shell. Only login shells read the
# file, so zsh starts as a login shell too, and only an interactive shell hands
# off: a session script that reads the file stays the shell it is.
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

# The Agent shell's settings, for a coding agent that runs its commands in bash
# or sh. VS Code Copilot starts one bash login shell, which is not
# interactive, and adds what it exports to every command. The settings are in
# zsh/agent_shell.sh, which zshrc sources too. The block sources it from the
# Checkout, in single quotes, with each ' in the path written as '\'', and
# does nothing where the file is missing, as after the Checkout moved.
readonly agent_shell_start='# >>> dotfiles agent shell >>>'
readonly agent_shell_end='# <<< dotfiles agent shell <<<'
# shellcheck disable=SC2001  # how ${var//...} treats ' and \ in its replacement has changed between bash versions
agent_shell_file="'$(sed "s/'/'\\\\''/g" <<< "${DOTFILES_LOCATION}/zsh/agent_shell.sh")'"
agent_shell=(
  '# the Agent shell settings, which zshrc sources too'
  "if [ -r ${agent_shell_file} ]; then"
  "  . ${agent_shell_file}"
  'fi'
)

# The blocks, in the order they go into a file that has none
readonly blocks=(handoff agent_shell)

# block_lines NAME sets the array block of the function that calls it to the
# lines of block NAME, its marker lines first and last
block_lines() {
  case "${1}" in
    handoff) block=("${handoff_start}" "${handoff[@]}" "${handoff_end}") ;;
    agent_shell) block=("${agent_shell_start}" "${agent_shell[@]}" "${agent_shell_end}") ;;
  esac
}

# update_blocks FILE ACTION brings the marked blocks in FILE up to date. The
# ACTION put writes each block: in place of the one an earlier run wrote, or
# after the last line of a file that has none, which is created when it is
# missing. The ACTION drop takes the blocks out, and creates no file. Either
# way the unmarked lines an earlier Checkout wrote at the top of FILE go, or
# they would run before the hand-off. Every other line stays as it is, and
# FILE is written in place, so it keeps its mode and a symlink stays one. A
# FILE whose marker lines do not pair up does not say which lines are a
# block's, so it is left alone.
update_blocks() {
  local file="${1}" action="${2}" line name marker open=''
  local -a lines=() rest=() kept=() block=()
  local -A written=()
  # "${array[*]}" joins the lines with newlines, to compare them as one string
  local IFS=$'\n'

  if [ -f "${file}" ]; then
    mapfile -t lines < "${file}"
  elif [ "${action}" = drop ]; then
    return
  fi
  rest=("${lines[@]}")
  if [ "${lines[*]:0:${#unmarked_handoff[@]}}" = "${unmarked_handoff[*]}" ]; then
    rest=("${lines[@]:${#unmarked_handoff[@]}}")
  fi

  # open names the block whose start marker came last, until its end marker,
  # or the block of a marker line out of place
  for line in "${rest[@]}"; do
    marker=''
    for name in "${blocks[@]}"; do
      block_lines "${name}"
      if [ "${line}" = "${block[0]}" ]; then
        marker="start ${name}"
      elif [ "${line}" = "${block[${#block[@]} - 1]}" ]; then
        marker="end ${name}"
      fi
    done
    if [ -z "${marker}" ]; then
      [ -n "${open}" ] || kept+=("${line}")
    elif [ -z "${open}" ] && [ "${marker% *}" = start ] && [ -z "${written[${marker#* }]:-}" ]; then
      open="${marker#* }"
    elif [ "${marker}" = "end ${open}" ]; then
      if [ "${action}" = put ]; then
        block_lines "${open}"
        kept+=("${block[@]}")
      fi
      written[${open}]=yes
      open=''
    else
      # a marker out of place: the warning names its block
      open="${marker#* }"
      break
    fi
  done

  if [ -n "${open}" ]; then
    block_lines "${open}"
    echo "⚠️ ${file} has '${block[0]}' and '${block[${#block[@]} - 1]}' lines that do not pair up, so it was left as it is; remove those lines and run the Installer again"
    return
  fi
  if [ "${action}" = put ]; then
    for name in "${blocks[@]}"; do
      [ -z "${written[${name}]:-}" ] || continue
      # an empty line sets the block off from the lines above it
      if [ "${#kept[@]}" -gt 0 ] && [ -n "${kept[${#kept[@]} - 1]}" ]; then
        kept+=('')
      fi
      block_lines "${name}"
      kept+=("${block[@]}")
    done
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
# the blocks go into that one: ~/.bash_profile on the RHEL family, which gives
# every account one, and ~/.profile on Debian and Ubuntu, which give neither
# of the other two. The blocks an earlier run left in another of them are
# taken out, so the one copy is the one a Re-run keeps up to date. Two of the
# names may be one file, through a link, which then keeps its blocks.
login_files=("${HOME}/.bash_profile" "${HOME}/.bash_login" "${HOME}/.profile")
blocks_file="${HOME}/.profile"
for login_file in "${login_files[@]}"; do
  if [ -f "${login_file}" ]; then
    blocks_file="${login_file}"
    break
  fi
done
update_blocks "${blocks_file}" put
for login_file in "${login_files[@]}"; do
  if [ ! "${login_file}" -ef "${blocks_file}" ]; then
    update_blocks "${login_file}" drop
  fi
done
