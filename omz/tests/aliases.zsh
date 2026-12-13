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

# grsw throws a staged change away: the index and the work tree are both back
# at HEAD, here under a further unstaged edit, and other paths are left alone
_fixture_git init -q -b main "$sandbox/restore"
_fixture_identity "$sandbox/restore"
print 1 > "$sandbox/restore/f"; print 1 > "$sandbox/restore/g"
_fixture_git -C "$sandbox/restore" add f g
_fixture_git -C "$sandbox/restore" commit -qm C1
print 2 > "$sandbox/restore/f"; print 2 > "$sandbox/restore/g"
_fixture_git -C "$sandbox/restore" add f g
print 3 > "$sandbox/restore/f"
expect "grsw unstages and discards the changes to the paths given, and only those" \
  $'M  g\n1' \
  "$(TESTCWD="$sandbox/restore" _isolated 'source "$1"; eval "grsw f"; git status --short; cat f' "$aliases_file" 2>&1)"
