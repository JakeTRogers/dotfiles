# covers: omz/aliases.zsh
#
# aliases.zsh is sourced after Oh My Zsh's plugins, so an alias it defines
# replaces any a plugin defines under the same name. Each check sources it in a
# fresh zsh, over a plugin's alias where one matters, and asks what a name runs.
local aliases_file="$repo/omz/aliases.zsh"

# The tmux plugin's wrapper attaches to a running session, and starts one only
# when none is running
expect "aliases.zsh leaves tmux to the tmux plugin's wrapper" 'tmux=_zsh_tmux_plugin_run' \
  "$(_isolated 'alias tmux=_zsh_tmux_plugin_run; source "$1"; alias tmux' "$aliases_file")"
