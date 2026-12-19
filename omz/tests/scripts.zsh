# covers: omz/scripts/gresign omz/scripts/gwtland omz/functions/gresign omz/functions/gwtland omz/variables.zsh omz/zshrc
#
# omz/scripts/gresign and omz/scripts/gwtland, which the Configure step links
# into ~/bin, run the zsh functions of the same name from bash, where Copilot
# runs every command. Each check runs bash with an environment that holds only
# HOME, TERM and a PATH of the system directories and a directory with links to
# the two scripts, as ~/bin has them. HOME holds a .zshrc that says when it
# runs, which a command must not start. What the function itself prints comes
# from a zsh with the same environment, started with no startup files.
local cmd_bin="$scratch/cmd-bin" cmd_home="$scratch/cmd-home"
local cmd_path="/usr/local/bin:/usr/bin:/bin"
mkdir -p "$cmd_bin" "$cmd_home"
ln -s "$repo/omz/scripts/gresign" "$repo/omz/scripts/gwtland" "$cmd_bin/"
print -r -- 'print -r -- "zshrc ran"' > "$cmd_home/.zshrc"
_cmd_bash() {  # _cmd_bash <dir> <command> [arg]...: its combined output, then rc=<status>
  ( cd -- "$1" &&
    env -i HOME="$cmd_home" TERM=xterm-256color PATH="$cmd_path:$cmd_bin" \
      "${commands[bash]}" -c "$2" bash "${@:3}" 2>&1 < /dev/null
    print -r -- "rc=$?" )
}
_cmd_function() {  # _cmd_function <dir> <call>: the same for the function, run in zsh
  ( cd -- "$1" &&
    env -i HOME="$cmd_home" TERM=xterm-256color PATH="$cmd_path" \
      "${commands[zsh]}" -f -c 'fpath=("$1" $fpath); autoload -Uz -- "$1"/*(.:t); eval "$2"' \
      zsh "$functions_dir" "$2" 2>&1 < /dev/null
    print -r -- "rc=$?" )
}

local cmd_out
cmd_out="$(_cmd_bash "$scratch" 'gresign -h')"
expect "gresign -h from bash prints the function's help" "$(_cmd_function "$scratch" 'gresign -h')" "$cmd_out"
expect "gresign -h from bash starts with the function's usage line" 'Usage: gresign [--dry-run] [--no-squash] [<ref>]' \
  "${${(f)cmd_out}[1]}"

# gresign --dry-run in a repo on a feature branch, feat, off main (R1): first
# with a fixup that folds, then on nofold, which adds a fixup with no target
local cmd_repo="$sandbox/gresign" cmd_before
_root_repo "$cmd_repo" 1
_fixture_git -C "$cmd_repo" switch -q -c feat
print a > "$cmd_repo/a"
_fixture_git -C "$cmd_repo" add a
_fixture_git -C "$cmd_repo" commit -qm 'feat: add a'
print b >> "$cmd_repo/a"
_fixture_git -C "$cmd_repo" commit -qam 'fixup! feat: add a'
_cmd_repo_state() {  # every ref and what HEAD is, and the files git status lists
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git -C "$cmd_repo" for-each-ref --format='%(refname) %(objectname)'
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git -C "$cmd_repo" symbolic-ref HEAD
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git -C "$cmd_repo" status --porcelain --untracked-files=all
}
cmd_before="$(_cmd_repo_state)"
cmd_out="$(_cmd_bash "$cmd_repo" 'gresign --dry-run')"
expect "gresign --dry-run from bash prints the function's report, and nothing else, when a fixup folds" \
  "$(_cmd_function "$cmd_repo" 'gresign --dry-run')" "$cmd_out"
expect "gresign --dry-run from bash says the fixup folds, and exits 0" \
  $'✅ Every fixup folds, and the files stay the same as they are on the branch.\nrc=0' \
  "$(print -r -- "$cmd_out" | tail -n 2)"
expect "gresign --dry-run from bash leaves the repo as it was" "$cmd_before" "$(_cmd_repo_state)"

_fixture_git -C "$cmd_repo" switch -q -c nofold
print c >> "$cmd_repo/a"
_fixture_git -C "$cmd_repo" commit -qam 'fixup! no such commit'
cmd_out="$(_cmd_bash "$cmd_repo" 'gresign --dry-run')"
expect "gresign --dry-run from bash prints the function's report, and nothing else, when a fixup does not fold" \
  "$(_cmd_function "$cmd_repo" 'gresign --dry-run')" "$cmd_out"
expect "gresign --dry-run from bash names the fixup that does not fold, and exits 1" \
  '1 rc=1' "$(print -r -- "$cmd_out" | grep -c '^🔴 gresign: fixup! no such commit (.*) has no target') ${${(f)cmd_out}[-1]}"

cmd_out="$(_cmd_bash "$scratch" 'gwtland -h')"
expect "gwtland -h from bash prints the function's help" "$(_cmd_function "$scratch" 'gwtland -h')" "$cmd_out"
expect "gwtland -h from bash starts with the function's usage line" 'Usage: gwtland [--dry-run] [<start branch>]' \
  "${${(f)cmd_out}[1]}"

# gwtland lands a worktree on branch wt, which started from main (R1) in the
# main checkout and holds W1. The worktree is gone after it, and the shell that
# ran the command is still there: the command names where to continue.
local cmd_main="$sandbox/gwtland/m" cmd_wt cmd_tip
_root_repo "$cmd_main" 1
cmd_main=${cmd_main:A} cmd_wt="${cmd_main:A}/.worktrees/wt"
_fixture_git -C "$cmd_main" worktree add -q -b wt --track "$cmd_wt" main
print w > "$cmd_wt/w"
_fixture_git -C "$cmd_wt" add w
_fixture_git -C "$cmd_wt" commit -qm W1
cmd_tip="$(git -C "$cmd_wt" rev-parse HEAD)"
cmd_out="$(_cmd_bash "$cmd_main" 'cd "$1" && gwtland main' "$cmd_wt")"
expect "gwtland <start branch> from bash lands the worktree, and exits 0" \
  "$cmd_tip  0 rc=0" \
  "$(git -C "$cmd_main" rev-parse main) $([[ -e $cmd_wt ]] && print kept) $(git -C "$cmd_main" branch --list wt | grep -c .) ${${(f)cmd_out}[-1]}"
expect "gwtland from bash prints the function's success line" 1 \
  "$(print -r -- "$cmd_out" | grep -cxF "✅ Landed 1 commit from wt on main, removed $cmd_wt and deleted wt. Now in $cmd_main.")"
expect "gwtland from bash ends on a line that names where to continue" \
  "🔵 The worktree $cmd_wt that gwtland ran in is gone: a shell or agent session that was in it must continue from $cmd_main" \
  "${${(f)cmd_out}[-2]}"

# A worktree whose branch has no upstream has no start branch to land on
_fixture_git -C "$cmd_main" worktree add -q -b loose "$cmd_wt" main
cmd_out="$(_cmd_bash "$cmd_main" 'cd "$1" && gwtland' "$cmd_wt")"
expect "gwtland from bash on a branch with no upstream prints the function's message, and exits 1" \
  $'🔴 gwtland: loose has no upstream, so its start branch is unknown; run gwtland <start branch>, or record it once with git branch --set-upstream-to=<start branch>\nrc=1' \
  "$cmd_out"

# A dry run keeps the worktree, so there is nowhere else to continue from
expect "gwtland --dry-run from bash prints the function's plan, and nothing else" \
  "$(_cmd_function "$cmd_wt" 'gwtland --dry-run main')" "$(_cmd_bash "$cmd_wt" 'gwtland --dry-run main')"

# A failure after the worktree is removed, here a branch that git cannot
# delete, as a reference-transaction hook refuses it, still leaves the shell
# in a directory that is gone, so the command names where to continue too
local cmd_kept_main="$sandbox/gwtland/k" cmd_kept_wt
_root_repo "$cmd_kept_main" 1
cmd_kept_main=${cmd_kept_main:A} cmd_kept_wt="${cmd_kept_main:A}/.worktrees/kept"
_fixture_git -C "$cmd_kept_main" worktree add -q -b kept --track "$cmd_kept_wt" main
_fixture_git -C "$cmd_kept_wt" commit -q --allow-empty -m K1
print -r -- '#!/bin/sh
[ "$1" = prepared ] || exit 0
while read -r old new ref; do
  case $new in *[!0]*) ;; *) [ "$ref" = refs/heads/kept ] && exit 1 ;; esac
done
exit 0' > "$cmd_kept_main/.git/hooks/reference-transaction"
chmod +x "$cmd_kept_main/.git/hooks/reference-transaction"
cmd_out="$(_cmd_bash "$cmd_kept_main" 'cd "$1" && gwtland main' "$cmd_kept_wt")"
expect "gwtland from bash that removes the worktree but keeps the branch exits 1" \
  "gone 1 rc=1" \
  "$([[ -e $cmd_kept_wt ]] && print kept || print gone) $(git -C "$cmd_kept_main" branch --list kept | grep -c .) ${${(f)cmd_out}[-1]}"
expect "gwtland from bash that fails once the worktree is gone still names where to continue" \
  "🔵 The worktree $cmd_kept_wt that gwtland ran in is gone: a shell or agent session that was in it must continue from $cmd_kept_main" \
  "${${(f)cmd_out}[-2]}"

# On a terminal, as the colour variables in variables.zsh let pprint and
# _print_help style it, and still with nothing from zsh's startup before it
cmd_out="$(cd -- "$scratch" && env -i HOME="$cmd_home" TERM=xterm-256color PATH="$cmd_path:$cmd_bin" SHELL=/bin/sh \
  script -qec "${(q)commands[bash]} -c 'gwtland -h'" /dev/null < /dev/null)"
local cmd_bold_usage=$'\e[1m''Usage: gwtland [--dry-run] [<start branch>]'
expect "gwtland -h from bash on a terminal starts with the function's usage line, in bold" \
  "$cmd_bold_usage" "${${(f)cmd_out}[1][1,${#cmd_bold_usage}]}"

# In zsh the functions still run: a function comes before a command. An
# interactive zsh starts on the real zshrc, in a home whose oh-my-zsh is an
# empty stub, whose ~/bin, which zshrc puts on PATH, holds the links, and
# whose ZSH_CUSTOM holds the functions, which zshrc autoloads. It prints what
# each name is, then the command each would be without the function.
local cmd_zsh_home="$scratch/cmd-zsh-home"
mkdir -p "$cmd_zsh_home/.oh-my-zsh" "$cmd_zsh_home/custom"
: > "$cmd_zsh_home/.oh-my-zsh/oh-my-zsh.sh"
ln -s "$repo/omz/zshrc" "$cmd_zsh_home/.zshrc"
ln -s "$cmd_bin" "$cmd_zsh_home/bin"
ln -s "$functions_dir" "$cmd_zsh_home/custom/functions"
expect "an interactive zsh runs the gresign and gwtland functions, not the commands on PATH" \
  "gresign: function
gwtland: function
$cmd_zsh_home/bin/gresign
$cmd_zsh_home/bin/gwtland" \
  "$( cd -- "$scratch" &&
    env -i HOME="$cmd_zsh_home" USER=test TERM=xterm-256color PATH="$cmd_path" ZSH_CUSTOM="$cmd_zsh_home/custom" \
      GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null \
      "${commands[zsh]}" -d -i -c 'whence -w gresign gwtland; whence -p gresign gwtland' 2>/dev/null < /dev/null )"
