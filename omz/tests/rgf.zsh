# rgf, driven through a stand-in rg that logs every argument to $rgf_log, each in
# brackets, and prints one match, an fzf function that picks it, and a stand-in
# editor that logs what it is asked to open.
local rgf_bin="$sandbox/rgf-bin" rgf_log="$sandbox/rgf.log"
mkdir -p "$rgf_bin"
print -r -- '#!/bin/sh
{ printf rg; printf " [%s]" "$@"; echo; } >> "$RGF_LOG"
echo "dir/a:b.txt:12:a match"' > "$rgf_bin/rg"
print -r -- '#!/bin/sh
echo "editor $*" >> "$RGF_LOG"' > "$rgf_bin/editor"
chmod +x "$rgf_bin/rg" "$rgf_bin/editor"

_rgf_run() {  # _rgf_run [rgf argument...]: its output and status, then the log
  : > "$rgf_log"
  PATH="$rgf_bin:$PATH" RGF_LOG="$rgf_log" EDITOR=editor \
    _isolated 'fzf() { cat }; rgf "$@" 2>&1; print -r -- "status $?"' "$@"
  cat -- "$rgf_log"
}

local rgf_missing=$'🔴 rgf: a pattern must be provided\nRun \'rgf --help\' for usage.\nstatus 1'
expect "rgf with no pattern says what is missing without searching" "$rgf_missing" "$(_rgf_run)"
expect "rgf with an empty pattern says what is missing without searching" "$rgf_missing" "$(_rgf_run '')"
_rgf_opened() {  # _rgf_opened <pattern>: what _rgf_run prints when rgf searches for it
  print -r -- "status 0
rg [--line-number] [--no-heading] [--] [$1]
editor +12 -- dir/a:b.txt"
}
expect "rgf opens the picked match at its line" "$(_rgf_opened match)" "$(_rgf_run match)"

# rg reads a pattern that starts with `-` as its own option unless `--` comes
# first: -foo as -f oo, a file of patterns, and --files as a list of the files.
expect "rgf searches for a pattern that starts with -" "$(_rgf_opened -foo)" "$(_rgf_run -foo)"
expect "rgf searches for the text of an rg option" "$(_rgf_opened --files)" "$(_rgf_run --files)"

# rgf's own `--` ends its options, so the argument after it is the pattern.
expect "rgf searches for the pattern after --" "$(_rgf_opened -foo)" "$(_rgf_run -- -foo)"
expect "rgf searches for -h after --" "$(_rgf_opened -h)" "$(_rgf_run -- -h)"
expect "rgf with nothing after -- says what is missing without searching" "$rgf_missing" "$(_rgf_run --)"

_rgf_help() {  # _rgf_help <option>: how the help starts, its entry for --, the status and the log
  _rgf_run "$1" | grep -oE '^(Usage: rgf|  -- |status .*|rg .*|editor .*)'
}
local rgf_help=$'Usage: rgf\n  -- \nstatus 0'
expect "rgf -h shows the help, which lists --" "$rgf_help" "$(_rgf_help -h)"
expect "rgf --help shows the help, which lists --" "$rgf_help" "$(_rgf_help --help)"

expect "rgf leaves no globals behind" '' \
  "$(PATH="$rgf_bin:$PATH" RGF_LOG="$rgf_log" EDITOR=editor _leak_diff 'fzf() { cat }; rgf match')"
