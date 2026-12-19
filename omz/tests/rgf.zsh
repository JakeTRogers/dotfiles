# rgf, driven through a stand-in rg that logs every argument to $rgf_log, each in
# brackets, and a stand-in editor that logs what it is asked to open. fzf is a
# function that runs the command of its start:reload binding as fzf does, with
# {q} filled in from --query and quoted, then picks what --accept-nth prints
# for a match in dir/a:b.txt at line 12.
local rgf_bin="$sandbox/rgf-bin" rgf_log="$sandbox/rgf.log"
mkdir -p "$rgf_bin"
print -r -- '#!/bin/sh
{ printf rg; printf " [%s]" "$@"; echo; } >> "$RGF_LOG"' > "$rgf_bin/rg"
print -r -- '#!/bin/sh
echo "editor $*" >> "$RGF_LOG"' > "$rgf_bin/editor"
chmod +x "$rgf_bin/rg" "$rgf_bin/editor"
local rgf_fzf='fzf() {
  local query=${@[${@[(ie)--query]}+1]} reload=${${(M)@:#start:reload:*}#start:reload:}
  sh -c "${reload//\{q\}/${(qq)query}}"
  print -r -- "12:dir/a:b.txt"
}'

_rgf_run() {  # _rgf_run [rgf argument...]: its output and status, then the log
  : > "$rgf_log"
  PATH="$rgf_bin:$PATH" RGF_LOG="$rgf_log" EDITOR=editor \
    _isolated "$rgf_fzf"'; rgf "$@" 2>&1; print -r -- "status $?"' "$@"
  cat -- "$rgf_log"
}
_rgf_opened() {  # _rgf_opened <pattern>: what _rgf_run prints when rgf searches for it
  print -r -- "status 0
rg [--null] [--field-match-separator] [\\x00] [--line-number] [--no-heading] [--color=always] [--smart-case] [--] [$1]
editor +12 -- dir/a:b.txt"
}
expect "rgf opens the picked match at its line, in a file with a colon in its name" \
  "$(_rgf_opened match)" "$(_rgf_run match)"
expect "rgf has rg print no color with NO_COLOR" '[--color=never]' \
  "$(NO_COLOR=1 _rgf_run match | grep -o -e '\[--color=[a-z]*\]')"

# An empty query would match every line, so rg is left out until there is one
local rgf_empty=$'status 0\neditor +12 -- dir/a:b.txt'
expect "rgf with no pattern starts without searching" "$rgf_empty" "$(_rgf_run)"
expect "rgf with an empty pattern starts without searching" "$rgf_empty" "$(_rgf_run '')"

# rg reads a pattern that starts with `-` as its own option unless `--` comes
# first: -foo as -f oo, a file of patterns, and --files as a list of the files.
expect "rgf searches for a pattern that starts with -" "$(_rgf_opened -foo)" "$(_rgf_run -foo)"
expect "rgf searches for the text of an rg option" "$(_rgf_opened --files)" "$(_rgf_run --files)"
expect "rgf searches for a pattern that the shell would act on" "$(_rgf_opened "a'b\$(id)")" "$(_rgf_run "a'b\$(id)")"

# rgf's own `--` ends its options, so the argument after it is the pattern.
expect "rgf searches for the pattern after --" "$(_rgf_opened -foo)" "$(_rgf_run -- -foo)"
expect "rgf searches for -h after --" "$(_rgf_opened -h)" "$(_rgf_run -- -h)"
expect "rgf with nothing after -- starts without searching" "$rgf_empty" "$(_rgf_run --)"

_rgf_help() {  # _rgf_help <option>: how the help starts, its entry for --, the status and the log
  _rgf_run "$1" | grep -oE '^(Usage: rgf|  -- |status .*|rg .*|editor .*)'
}
local rgf_help=$'Usage: rgf\n  -- \nstatus 0'
expect "rgf -h shows the help, which lists --" "$rgf_help" "$(_rgf_help -h)"
expect "rgf --help shows the help, which lists --" "$rgf_help" "$(_rgf_help --help)"

# CTRL-T switches between rg mode and fzf mode, and gives each mode back the
# query it had. fzf runs the command of the ctrl-t:transform binding, with {q}
# filled in and the prompt in FZF_PROMPT, and reads the actions it prints. Here
# fzf switches three times, from rg mode with "foo", from fzf mode with "bar",
# and from rg mode again, printing the actions on stderr, as rgf reads its
# stdout, then cancels. The query files are gone afterwards.
local rgf_tmp="$sandbox/rgf-tmp"
mkdir -p "$rgf_tmp"
local rgf_toggle='fzf() {
  local toggle=${${(M)@:#ctrl-t:transform:*}#ctrl-t:transform:} prompt query
  for prompt query in "rg> " foo "fzf> " bar "rg> " baz; do
    { FZF_PROMPT=$prompt sh -c "${toggle//\{q\}/${(qq)query}}"; print } >&2
  done
  return 130
}'
expect "CTRL-T gives each mode back its own query, and the query files are removed" \
  "unbind(change)+change-prompt(fzf> )+change-ghost(Type to filter the matches)+enable-search+change-query:
rebind(change)+change-prompt(rg> )+change-ghost(Type a pattern for rg)+disable-search+change-query:foo
unbind(change)+change-prompt(fzf> )+change-ghost(Type to filter the matches)+enable-search+change-query:bar
status 130
files left: 0" \
  "$(PATH="$rgf_bin:$PATH" TMPDIR="$rgf_tmp" _isolated "$rgf_toggle"'; rgf foo 2>&1; print -r -- "status $?"'
     print -r -- "files left: ${#${(@f)$(ls -A -- "$rgf_tmp")}:#}")"

# fzf trims the spaces at either end of a field it fills in, unless the
# placeholder has the s flag, and a file's name can start or end with one
local rgf_preview='fzf() {
  print -r -- "${@[${@[(ie)--preview]}+1]}" >&2
  return 130
}'
expect "rgf's preview takes the line as {2} and the path as {s1}, which keeps its spaces" $'{2}\n{s1}' \
  "$(PATH="$rgf_bin:$PATH" _isolated "$rgf_preview"'; rgf foo 2>&1 >/dev/null' | grep -oE '\{[^}]*\}' | sort -u)"

expect "rgf leaves no globals behind" '' \
  "$(PATH="$rgf_bin:$PATH" RGF_LOG="$rgf_log" EDITOR=editor _leak_diff "$rgf_fzf; rgf match")"
