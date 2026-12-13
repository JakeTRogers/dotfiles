# covers: omz/completions/_wd
#
# wd stands in for Oh My Zsh's wd plugin, which zshrc leaves out of plugins
# because the plugin runs its whole script at every shell start. The first wd
# sources the plugin, which defines the real wd, and runs that with the same
# arguments; later calls reach the real wd directly. The plugin here is a fake
# under a scratch $ZSH that logs each time it is sourced.
local wd_zsh="$sandbox/omz" wd_log="$sandbox/wd.log"
mkdir -p "$wd_zsh/plugins/wd"
cat > "$wd_zsh/plugins/wd/wd.plugin.zsh" <<'ZSH'
print -r -- sourced >> "$WD_LOG"
wd() { print -r -- "real wd: $*" }
ZSH
cat > "$wd_zsh/plugins/wd/_wd.sh" <<'ZSH'
#compdef wd
_wd() { print -r -- "real _wd: $*" }
_wd "$@"
ZSH

expect "wd loads the plugin and runs the real wd with its arguments" \
  $'real wd: list\nreal wd: add here\nsourced' \
  "$(: > "$wd_log"; ZSH="$wd_zsh" WD_LOG="$wd_log" _isolated 'wd list; wd add here; cat -- "$WD_LOG"' 2>&1)"
expect "wd says so and fails when the plugin is not there" \
  $'🔴 wd: Oh My Zsh\'s wd plugin is needed, but '"$sandbox"$'/none/plugins/wd/wd.plugin.zsh is missing.\n1' \
  "$(ZSH="$sandbox/none" _isolated 'wd list; print -r -- $?' 2>&1)"
expect "wd leaves no globals behind" '' \
  "$(ZSH="$wd_zsh" WD_LOG="$wd_log" _leak_diff 'wd list')"

# Its completion is the one the plugin ships, loaded the same way.
expect "_wd completes through the plugin's own completion" 'real _wd: ' \
  "$(ZSH="$wd_zsh" _isolated 'fpath=("${fdir:h}/completions" $fpath); autoload -Uz _wd; _wd' 2>&1)"
