# _tab_preview shows what the highlighted entry of a Tab completion list names.
# Stand-ins for tree, bat, ps and systemctl print how they were run, so each
# check shows what the preview asks of them. A directory under $tp_path is the
# whole PATH, with zsh and ls, which the harness needs, head and printenv, and
# the stand-ins its name says: all, or none.
local tp_dir="$sandbox/tab dir {1}" tp_path="$sandbox/tp-path" tp_home="$sandbox/tp-home" tp_cmd
mkdir -p "$tp_dir/sub" "$tp_path"/{all,none} "$tp_home/.local/bin"
print 'one line' > "$tp_dir/a b.txt"
for tp_cmd in zsh ls head printenv; do
  ln -s "${commands[$tp_cmd]}" "$tp_path/all/"
  ln -s "${commands[$tp_cmd]}" "$tp_path/none/"
done
for tp_cmd in tree bat ps; do
  print -r -- '#!/bin/sh
echo "${0##*/} $*"' > "$tp_path/all/$tp_cmd"
  chmod +x "$tp_path/all/$tp_cmd"
done
print -r -- '#!/bin/sh
echo "SYSTEMD_COLORS=$SYSTEMD_COLORS systemctl $*"' > "$tp_path/all/systemctl"
chmod +x "$tp_path/all/systemctl"

_tp_run() {  # _tp_run <PATH directory> <home> <argument>...: what the preview prints, and its status
  PATH="$tp_path/$1" HOME="$2" _isolated '_tab_preview "$@" 2>&1; print -r -- "rc=$?"' "${@:3}"
}
_tp() { _tp_run all "$tp_home" "$@" }  # _tp <argument>...: _tp_run with every stand-in

expect "a file shows through bat, with line numbers" \
  "bat --color=always --style=numbers --decorations=always --line-range=:200 -- $tp_dir/a b.txt
rc=0" "$(_tp path 'a b.txt' "$tp_dir/")"
expect "a file named in zsh's quoting is found" \
  "bat --color=always --style=numbers --decorations=always --line-range=:200 -- $tp_dir/a b.txt
rc=0" "$(_tp path 'a\ b.txt' "$tp_dir/")"
expect "a directory shows as a tree two levels deep" \
  "tree -C -L 2 -- $tp_dir/sub
rc=0" "$(_tp path sub "$tp_dir/")"
expect "a file in the current directory is found" \
  "bat --color=always --style=numbers --decorations=always --line-range=:200 -- a b.txt
rc=0" "$(TESTCWD="$tp_dir" _tp path 'a b.txt' '')"
expect "with NO_COLOR, neither bat nor tree prints color" \
  "bat --color=never --style=numbers --decorations=always --line-range=:200 -- $tp_dir/a b.txt
rc=0
tree -n -L 2 -- $tp_dir/sub
rc=0" "$(export NO_COLOR=1; _tp path 'a b.txt' "$tp_dir/"; _tp path sub "$tp_dir/")"
expect "an entry that names no file shows nothing" 'rc=0' "$(_tp path --all "$tp_dir/")"

# fzf-tab's tmux popup has the PATH of the tmux server, which can lack
# ~/.local/bin, where getRelease installs bat
print -r -- '#!/bin/sh
echo "local bat $*"' > "$tp_home/.local/bin/bat"
chmod +x "$tp_home/.local/bin/bat"
expect "bat is found in ~/.local/bin when it is not on PATH" \
  "local bat --color=always --style=numbers --decorations=always --line-range=:200 -- $tp_dir/a b.txt
rc=0" "$(_tp_run none "$tp_home" path 'a b.txt' "$tp_dir/")"
expect "a file shows as it is where there is no bat" $'one line\nrc=0' \
  "$(_tp_run none "$sandbox" path 'a b.txt' "$tp_dir/")"

# A process is a line of ps that starts with its ID
expect "a process shows its whole command line" $'ps -ww -o pid,user,etime,args -p 4242\nrc=0' \
  "$(_tp pid '  4242 pts/1    00:00:00 zsh')"
expect "an entry that is no process, such as a job or a signal, shows nothing" $'rc=0\nrc=0' \
  "$(_tp pid '%1'; _tp pid 'HUP')"

expect "a systemd unit shows its status" \
  $'SYSTEMD_COLORS=1 systemctl status --no-pager -- ssh.service\nrc=0' "$(_tp unit ssh.service)"
expect "a user's own unit shows its status, without color under NO_COLOR" \
  $'SYSTEMD_COLORS=0 systemctl --user status --no-pager -- pipewire.service\nrc=0' \
  "$(NO_COLOR=1 _tp unit pipewire.service --user)"

expect "an environment variable shows its value" $'a value\nrc=0' \
  "$(TAB_PREVIEW_X='a value' _tp var TAB_PREVIEW_X)"
expect "an entry that is no variable's name shows nothing" $'rc=0\nrc=0' \
  "$(_tp var 'PATH=x'; _tp var '$(id)')"

expect "_tab_preview leaves no globals behind" '' \
  "$(PATH="$tp_path/all:$PATH" HOME="$tp_home" _leak_diff "_tab_preview path sub ${(q)tp_dir}/; _tab_preview pid 1; _tab_preview unit x; _tab_preview var HOME")"
