#!/usr/bin/env bash

set -euo pipefail

# Copy the one instruction file to each agent's user-level instruction file,
# so every repo and Dev container gets the same rules. Copy rather than link: a
# Dev container may bind mount the Host's ~/.claude and ~/.copilot, and a link to
# a Checkout on one side dangles on the other.
#
# Claude Code reads ~/.claude/CLAUDE.md:
#   https://code.claude.com/docs/en/memory
# Copilot CLI reads $COPILOT_HOME/copilot-instructions.md, where COPILOT_HOME
# defaults to ~/.copilot:
#   https://docs.github.com/en/copilot/how-tos/copilot-cli/add-custom-instructions
#   https://docs.github.com/en/copilot/reference/copilot-cli-reference/cli-config-dir-reference
# VS Code Copilot reads ~/.copilot/copilot-instructions.md too, and
# ~/.claude/CLAUDE.md when chat.useClaudeMdFile is on:
#   https://code.visualstudio.com/docs/copilot/customization/custom-instructions
instructions="${DOTFILES_LOCATION}/agents/instructions.md"
copilot_home="${COPILOT_HOME:-${HOME}/.copilot}"
targets=(
  "${HOME}/.claude/CLAUDE.md"
  "${copilot_home}/copilot-instructions.md"
)

# A file with the marker, the first line of the instruction file, is a copy from
# an earlier run and is updated. A symlink to an agents/instructions.md, dangling
# or not, is ours from when this step made links, and is replaced by a copy.
# Anything else already at a target, another symlink included, is the user's
# own and is kept, even a dangling one, such as a link into an unmounted share
marker='<!-- Managed by dotfiles:'
for target in "${targets[@]}"; do
  if [ -L "${target}" ]; then
    current="$(readlink "${target}")"
    if [[ "${current}" != */agents/instructions.md ]]; then
      echo "⚠️ ${target} links to ${current}, which is not ours; leaving it alone"
      continue
    fi
    rm -- "${target}"
  elif [ -e "${target}" ] && ! head -n 1 "${target}" | grep -F -- "${marker}" > /dev/null; then
    echo "⚠️ ${target} exists and was not written by this repo; leaving it alone"
    continue
  fi
  mkdir -p "${target%/*}"
  cp -- "${instructions}" "${target}"
done

# Give Copilot the hook that refuses `gh issue view` and `gh pr view` with
# --comments, the same script Claude Code gets below. Copilot CLI and VS Code's
# Copilot sessions run every *.json file in this directory, so ours is a file of
# its own, and needs no jq to merge it:
#   https://docs.github.com/en/copilot/reference/hooks-reference
#   https://code.visualstudio.com/docs/agent-customization/hooks
# Copilot refuses every shell command when the hook itself fails, so the
# registered command checks that the script is there first. It finds the script
# through the same variables as above, as COPILOT_HOOK_DIR is not set in every
# Copilot CLI version.
mkdir -p "${copilot_home}/hooks/dotfiles"
install -m 755 "${DOTFILES_LOCATION}/agents/hooks/gh_view_comments.sh" "${copilot_home}/hooks/dotfiles"
install -m 644 "${DOTFILES_LOCATION}/agents/copilot_hooks.json" "${copilot_home}/hooks/dotfiles.json"

# Give Claude Code a /pr command that runs the pr skill of the jtr plugin. A
# plugin's skill answers to its bare name too, unless another command has that
# name:
#   https://code.claude.com/docs/en/skills
# For pr one seems to, though it is switched off, so /pr is unknown without this
# file. The other skills need none. A file without the marker, or any link, is
# the user's own and is kept
pr_command="${HOME}/.claude/commands/pr.md"
if [ -L "${pr_command}" ] || { [ -e "${pr_command}" ] && ! grep -qF -- '# Managed by dotfiles:' "${pr_command}"; }; then
  echo "⚠️ ${pr_command} was not written by this repo; leaving it alone"
else
  mkdir -p "${pr_command%/*}"
  install -m 644 "${DOTFILES_LOCATION}/agents/commands/pr.md" "${pr_command}"
fi

# Make Claude Code create its worktrees at <repo root>/.worktrees/<name>, on a
# new branch from the current HEAD. No setting moves them out of
# .claude/worktrees/, so WorktreeCreate and WorktreeRemove hooks replace its
# git logic; with a create hook, worktree.baseRef has no effect:
#   https://code.claude.com/docs/en/worktrees
#   https://code.claude.com/docs/en/hooks#worktreecreate
# Also merge in agents/claude_settings.json, the settings every machine shares:
#   https://code.claude.com/docs/en/settings-reference
# Its values replace the machine's, so a change made there with /model, /effort
# or /config lasts until the next run. Only env and permissions.allow differ: a
# variable env already sets is kept, and missing rules are added to the user's.
# Notes on its values, as JSON holds no comments:
# - attribution: the session link has a key of its own, and stays on when only
#   commit and pr are blank
# - env.GOFLAGS: -trimpath lets the worktrees of a Go repo share the build cache
# - modelSettings: Claude Code ignores a top-level effortLevel in user settings
#   for these models, so each new model needs an entry here
# - permissions.allow: leaves out gh pr merge and close, and gh api, which can do
#   both
# And make Claude Code's commits unsigned, for the maintainer's gresign to sign
# later.
# Its Bash tool sources a snapshot of the shell that keeps PATH but not the
# variables zsh/agent_shell.sh exports for an Agent shell, so the settings' env
# carries commit.gpgsign=false as a GIT_CONFIG_COUNT pair. Like
# zsh/agent_shell.sh, the pair is appended after any GIT_CONFIG_* pairs already
# in env, and env is left alone when one of them is a commit.gpgsign key or
# the count is not a number.
# A SessionStart hook puts the omz functions back on fpath, which the same
# snapshot drops, so omz functions such as gwtland run in the Bash tool:
#   https://code.claude.com/docs/en/hooks#persist-environment-variables
# A PreToolUse hook for the Bash tool refuses `gh issue view` and `gh pr view`
# with --comments, which leave out the title and body there:
#   https://code.claude.com/docs/en/hooks#pretooluse
# Claude Code writes to its user settings too, so merge into the file and keep
# every other key, rather than link it.
settings="${HOME}/.claude/settings.json"
if ! command -v jq > /dev/null; then
  echo "⚠️ jq is missing; not merging the hooks and settings into ${settings}"
  exit 0
fi
if [ ! -s "${settings}" ]; then
  echo '{}' > "${settings}"
fi
if ! current="$(jq . "${settings}" 2> /dev/null)"; then
  echo "⚠️ ${settings} is not valid JSON; leaving it alone"
  exit 0
fi
# The hook scripts are copied next to the settings, and the shell that runs a
# hook expands $HOME, so both work on the Host and in a Dev container that bind
# mounts ~/.claude.
hooks_dir="${HOME}/.claude/hooks/dotfiles"
mkdir -p "${hooks_dir}"
install -m 755 "${DOTFILES_LOCATION}"/agents/hooks/*.sh "${hooks_dir}"
# ours has a line for each hook: its event, the matcher its entry needs, and its
# script in agents/hooks, without .sh. Each hook is replaced by its own entry,
# matched by script path, which covers the Checkout paths that earlier runs
# wrote. Other hooks are kept, even those that share an entry with a stale
# command; an entry left empty is dropped.
# shellcheck disable=SC2016
merged="$(jq --slurpfile shared "${DOTFILES_LOCATION}/agents/claude_settings.json" '
  def merge_shared: $shared[0] as $shared
    | (.env // {}) as $env
    | (.permissions.allow // []) as $allow
    | . * $shared
    | .env = ($env | if type == "object" then $shared.env + . else . end)
    | .permissions.allow = $allow + ($shared.permissions.allow - $allow);
  def ours:
    ["WorktreeCreate", null, "worktree_create"],
    ["WorktreeRemove", null, "worktree_remove"],
    ["SessionStart", null, "session_start"],
    ["PreToolUse", "Bash", "gh_view_comments"];
  def is_ours: test("/(agents/hooks|hooks/dotfiles)/(" + ([ours[2]] | join("|")) + ")\\.sh\\b");
  def add_hook($event; $matcher; $script): .hooks[$event] = [
    (.hooks[$event] // [])[]
    | if .hooks then .hooks |= map(select(.command // "" | is_ours | not)) else . end
    | select(.hooks != [])
  ] + [
    (if $matcher then {$matcher} else {} end)
    + {hooks: [{type: "command", command: "\"$HOME\"/.claude/hooks/dotfiles/\($script).sh"}]}
  ];
  def unsigned: (.GIT_CONFIG_COUNT // "0" | tostring) as $count
    | if ($count | test("^[0-9]+$") | not) then .
      elif any(range(0; $count | tonumber) as $i
          | .["GIT_CONFIG_KEY_\($i)"] // "" | tostring | ascii_downcase; . == "commit.gpgsign") then .
      else ($count | tonumber) as $n
        | . + {GIT_CONFIG_COUNT: "\($n + 1)",
               "GIT_CONFIG_KEY_\($n)": "commit.gpgsign",
               "GIT_CONFIG_VALUE_\($n)": "false"}
      end;
  merge_shared
  | reduce ours as [$event, $matcher, $script] (.; add_hook($event; $matcher; $script))
  | .env = (.env | if type == "object" then unsigned else . end)
  ' <<< "${current}")"
if [ "${merged}" != "${current}" ]; then
  # Write in place so a settings file that is itself a link stays one
  printf '%s\n' "${merged}" > "${settings}"
fi
