# rgf, driven through a stand-in rg that logs the pattern to $rgf_log and prints
# one match, an fzf function that picks it, and a stand-in editor that logs what
# it is asked to open.
local rgf_bin="$sandbox/rgf-bin" rgf_log="$sandbox/rgf.log"
mkdir -p "$rgf_bin"
print -r -- '#!/bin/sh
for arg; do :; done
echo "rg $arg" >> "$RGF_LOG"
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
expect "rgf opens the picked match at its line" \
  $'status 0\nrg match\neditor +12 -- dir/a:b.txt' "$(_rgf_run match)"
expect "rgf leaves no globals behind" '' \
  "$(PATH="$rgf_bin:$PATH" RGF_LOG="$rgf_log" EDITOR=editor _leak_diff 'fzf() { cat }; rgf match')"
