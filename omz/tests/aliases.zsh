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

# The gh aliases: a stand-in gh prints the arguments it was given, so each check
# shows what the alias passes on, the flags typed after it included
local aliases_bin="$sandbox/aliases-bin"
mkdir -p "$aliases_bin"
print -r -- '#!/bin/sh
echo "gh $*"' > "$aliases_bin/gh"
chmod +x "$aliases_bin/gh"
_alias_runs() {  # _alias_runs <command line>: what it runs, with the stand-ins first on PATH
  PATH="$aliases_bin:$PATH" _isolated 'source "$1"; eval "$2"' "$aliases_file" "$1" 2>&1
}
expect "ghil lists the open issues" 'gh issue list' "$(_alias_runs ghil)"
expect "ghil passes the flags typed after it" 'gh issue list -s all' "$(_alias_runs 'ghil -s all')"
expect "ghilnt lists the issues that need triage" 'gh issue list --label needs-triage' "$(_alias_runs ghilnt)"
expect "ghilnt passes a label typed after it" 'gh issue list --label needs-triage -l bug' "$(_alias_runs 'ghilnt -l bug')"
expect "ghm merges a pull request and deletes its branch" 'gh pr merge -d' "$(_alias_runs ghm)"
expect "ghm passes the flags and pull request typed after it" 'gh pr merge -d -m 42' "$(_alias_runs 'ghm -m 42')"
expect "ghrw watches a run" 'gh run watch' "$(_alias_runs ghrw)"
expect "ghrw passes the run typed after it" 'gh run watch 123' "$(_alias_runs 'ghrw 123')"

# An alias is expanded before a function is looked up, so an alias with the
# name of a function in functions/ would hide that function
local -a alias_names function_names
alias_names=(${(f)"$(_isolated 'source "$1"; print -rl -- ${(k)aliases}' "$aliases_file")"})
function_names=("$repo"/omz/functions/[^_]*(.N:t))
expect "aliases.zsh hides no function in functions/ behind an alias" '' \
  "${(j: :)${(@)alias_names:*function_names}}"
