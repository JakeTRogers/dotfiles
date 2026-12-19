# shellcheck shell=sh
# The Agent shell's settings, for a shell started with AI_AGENT set, as Claude
# Code and VS Code Copilot set it. zshrc sources this file, and so does a block
# that the zsh Configure step writes into the file bash and sh read at login:
# VS Code Copilot runs its commands in bash, and adds to each one what a bash
# login shell exports. Only exported variables reach those commands, so this
# file sets nothing else, and unsets the variables it uses on the way. It is
# POSIX sh, which zsh and bash also run, since dash reads ~/.profile on Debian
# and Ubuntu.
#
# A pager waits for a key no agent presses. GIT_PAGER overrides core.pager,
# which is delta.
#
# Agent commits are also unsigned: the maintainer signs them later with
# gresign. Config from GIT_CONFIG_COUNT/KEY/VALUE beats the Shared Git config's
# commit.gpgsign = true and any repo config, but -S and --gpg-sign on the
# command line still win, so gresign keeps signing. The pair is appended
# after any the parent set; a nested shell finds it and adds no second one, and
# a malformed count, which git rejects, is left as it is.
if [ -n "${AI_AGENT-}" ]; then
  export GIT_PAGER=cat GH_PAGER=cat
  agent_shell_count="${GIT_CONFIG_COUNT:-0}"
  case "${agent_shell_count}" in
    *[!0-9]*) ;;
    *)
      # Read as decimal, as git does, so a count of 01 appends at index 1. sh
      # arithmetic reads a number with a leading 0 as octal, so the zeros go.
      agent_shell_count="${agent_shell_count#"${agent_shell_count%%[!0]*}"}"
      agent_shell_count="${agent_shell_count:-0}"
      agent_shell_index=0
      while [ "${agent_shell_index}" -lt "${agent_shell_count}" ]; do
        eval "agent_shell_key=\"\${GIT_CONFIG_KEY_${agent_shell_index}-}\""
        # shellcheck disable=SC2154  # the eval above sets it
        case "${agent_shell_key}" in
          [Cc][Oo][Mm][Mm][Ii][Tt].[Gg][Pp][Gg][Ss][Ii][Gg][Nn]) break ;;
        esac
        agent_shell_index=$((agent_shell_index + 1))
      done
      if [ "${agent_shell_index}" -eq "${agent_shell_count}" ]; then
        export "GIT_CONFIG_KEY_${agent_shell_count}=commit.gpgsign" "GIT_CONFIG_VALUE_${agent_shell_count}=false"
        export GIT_CONFIG_COUNT="$((agent_shell_count + 1))"
      fi
      ;;
  esac
  unset agent_shell_count agent_shell_index agent_shell_key
fi
