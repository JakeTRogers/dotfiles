#!/usr/bin/env bash
# Claude Code SessionStart hook: put the omz functions directory on fpath for
# every command the Bash tool runs, and have zsh take commands written for bash.
#
# The Bash tool sources a snapshot of the user's shell that keeps each omz
# function as an autoload stub and keeps PATH, but not fpath, so every stub
# fails with "function definition file not found". Claude Code runs the file
# named by CLAUDE_ENV_FILE in the same shell before each Bash command, and
# SessionStart hooks may append to it; other hooks write there too, so append:
#   https://code.claude.com/docs/en/hooks#persist-environment-variables
#
# The snapshot keeps the aliases and zsh's nomatch option too. An agent's helper
# function named like a one-letter alias, such as g, is then a parse error, and a
# glob that matches nothing stops its command, so the line drops those aliases
# and that option.
#
# zsh does not split an unquoted variable into words. A command kept in one is
# then looked up as one long name, which can read like a check that found
# nothing, and a loop over one runs once for the whole text, with no error. So
# the line turns on sh_word_split, which also splits an unquoted path that has a
# space in it, as bash does.
#
# The directory is the one omz/configure.sh links to the Checkout's
# omz/functions, resolved here so a Dev container that bind mounts ~/.claude
# gets its own. Without it, or without a writable CLAUDE_ENV_FILE, nothing is
# written. SessionStart stdout goes into Claude's context, so the hook prints
# nothing, and it always exits 0 so a session never fails to start.

dir="${ZSH_CUSTOM:-${ZSH:-${HOME}/.oh-my-zsh}/custom}/functions"
env_file="${CLAUDE_ENV_FILE-}"
{ [ -n "${env_file}" ] && [ -d "${dir}" ]; } || exit 0

# The line must parse in bash and sh too, so it changes fpath through the
# FPATH scalar zsh ties to it, only in zsh, and only when the directory is not
# on it yet. Single-quote the directory, so no character in it is expanded. The
# case comes last, for its status of 0: unalias fails when it matches no alias.
quoted="'${dir//\'/\'\\\'\'}'"
line="[ -z \"\${ZSH_VERSION-}\" ] || { unalias -m '?'; setopt no_nomatch sh_word_split; case \":\${FPATH-}:\" in *:${quoted}:*) ;; *) FPATH=${quoted}\${FPATH:+\":\${FPATH}\"} ;; esac; }"

# A resume or compaction may run the hook again on the same file
grep -qxF -- "${line}" "${env_file}" 2>/dev/null && exit 0
{ printf '%s\n' "${line}" >>"${env_file}"; } 2>/dev/null
exit 0
