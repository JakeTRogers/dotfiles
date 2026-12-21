# covers: omz/zshrc tmux/tmux.conf
#
# _tmux_label_dir stores the label of the shell's directory in its tmux pane's
# @dir_label, which tmux.conf names the window with. tmux is a stand-in that
# prints the command it is given. The repo has a linked worktree in each of the
# three places one is made: .worktrees/<name>, a sibling directory and
# .claude/worktrees/<name>.
local tld_home="$sandbox/home"
local tld_repo="$tld_home/gitrepos/go/depflow"
mkdir -p "$tld_home/plain dir"
_root_repo "$tld_repo" 1
mkdir -p "$tld_repo/cmd/sub"
_fixture_git -C "$tld_repo" worktree add -q -b fix-thing "$tld_repo/.worktrees/fix-thing" main
_fixture_git -C "$tld_repo" worktree add -q -b sibling "$tld_home/gitrepos/go/sibling" main
_fixture_git -C "$tld_repo" worktree add -q -b agent "$tld_repo/.claude/worktrees/agent" main

_tld_run() {  # _tld_run <dir> [snippet]: what the snippet, a prompt by default, asks of tmux in <dir>
  HOME="$tld_home" TMUX_PANE=%7 TESTCWD="$1" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null \
    _isolated 'tmux() { print -r -- "tmux $*" }; '"${2:-_tmux_label_dir}"
}

expect "_tmux_label_dir labels a repo with its name" \
  'tmux set-option -p -t %7 @dir_label depflow' "$(_tld_run "$tld_repo")"
expect "_tmux_label_dir labels a repo's subdirectory with the repo's name" \
  'tmux set-option -p -t %7 @dir_label depflow' "$(_tld_run "$tld_repo/cmd/sub")"
expect "_tmux_label_dir labels a worktree in .worktrees as repo/worktree" \
  'tmux set-option -p -t %7 @dir_label depflow/fix-thing' "$(_tld_run "$tld_repo/.worktrees/fix-thing")"
expect "_tmux_label_dir labels a sibling worktree as repo/worktree" \
  'tmux set-option -p -t %7 @dir_label depflow/sibling' "$(_tld_run "$tld_home/gitrepos/go/sibling")"
expect "_tmux_label_dir labels a worktree in .claude/worktrees as repo/worktree" \
  'tmux set-option -p -t %7 @dir_label depflow/agent' "$(_tld_run "$tld_repo/.claude/worktrees/agent")"
expect "_tmux_label_dir labels the home directory ~" \
  'tmux set-option -p -t %7 @dir_label ~' "$(_tld_run "$tld_home")"
expect "_tmux_label_dir labels a directory outside a repo with its name" \
  'tmux set-option -p -t %7 @dir_label plain dir' "$(_tld_run "$tld_home/plain dir")"
expect "_tmux_label_dir labels a pane only when the shell has moved since the last prompt" \
  $'tmux set-option -p -t %7 @dir_label depflow\ntmux set-option -p -t %7 @dir_label go' \
  "$(_tld_run "$tld_repo" '_tmux_label_dir; _tmux_label_dir; cd ..; _tmux_label_dir; _tmux_label_dir')"
expect "_tmux_label_dir asks nothing of tmux outside it" '' \
  "$(_tld_run "$tld_repo" 'unset TMUX_PANE; _tmux_label_dir')"
expect "_tmux_label_dir leaves only the directory it labelled behind" '_tmux_label_pwd' \
  "$(HOME="$tld_home" TMUX_PANE=%7 TESTCWD="$tld_repo" _leak_diff 'tmux() { : }; _tmux_label_dir')"
