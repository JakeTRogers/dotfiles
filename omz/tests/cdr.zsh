# covers: git/git-template/hooks/post-merge git/git-template/hooks/pre-push
#
# cdr lists the working trees under ~/gitrepos in fzf and goes to the one picked.
# Its preview runs in a shell that fzf starts, with none of this one's
# functions, so fzf is a stand-in that runs the preview that way too: for the
# line that ends in $pick, which it then picks. fd is a stand-in too.
local cdr_home="$sandbox/home" cdr_bin="$sandbox/bin" cdr_up="$sandbox/up.git" cdr_preview="$sandbox/preview"
local cdr_repo="$cdr_home/gitrepos/it's work"
mkdir -p "$cdr_bin"
_fd_stub "$cdr_bin/fd"
_fixture_git init -q --bare -b main "$cdr_up"
_fixture_git clone -q "$cdr_up" "$cdr_repo"
_fixture_identity "$cdr_repo"
_fixture_git -C "$cdr_repo" commit -q --allow-empty -m 'feat: first'
_fixture_git -C "$cdr_repo" push -q -u origin main
_fixture_git -C "$cdr_repo" worktree add -q -b topic "$cdr_home/gitrepos/linked" origin/main
_fixture_git -C "$cdr_repo" commit -q --allow-empty -m 'feat: second'
touch "$cdr_repo/new"

_cdr_run() {  # _cdr_run <pick>: cdr's output and status, then where it went
  : > "$cdr_preview"
  HOME="$cdr_home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null PATH="$cdr_bin:$PATH" _isolated '
    pick="$1" log="$2"
    fzf() {
      local line=$(grep -- "/$pick\$") arg
      [[ -n $line ]] || return 130
      for arg; do
        [[ $arg != --preview=* ]] || sh -c "${${arg#--preview=}//\{\}/${(qq)line}}" > "$log" 2>&1
      done
      print -r -- "$line"
    }
    cdr 2>&1
    print -r -- "rc=$? in ${PWD#$HOME/}"' "$1" "$cdr_preview"
}
_cdr_shown() {  # _cdr_shown: the preview, its commits without their colors, ids and dates
  sed -E 's/\x1b\[[0-9;]*m//g; s/^[0-9a-f]{7,} .* ago /<commit> /' "$cdr_preview"
}

expect "cdr goes to the repository picked, and prints nothing" "rc=0 in gitrepos/it's work" "$(_cdr_run "it's work")"
expect "cdr previews a repository's state and its latest commits" \
  $'it\'s work   main\n⚠️ 1 file\n🔵 1 unpushed\n🔵 1 unsigned\n🔵 1 worktree\n\n<commit> feat: second (HEAD -> main)
<commit> feat: first (origin/main, topic)' "$(_cdr_shown)"
# A shell started from a git hook or editor inherits git's GIT_DIR
local cdr_shown="$(_cdr_shown)"
GIT_DIR="$cdr_up" _cdr_run "it's work" > /dev/null
expect "cdr previews the highlighted repository, not an inherited GIT_DIR" "$cdr_shown" "$(_cdr_shown)"
expect "cdr previews in color, although fzf reads it through a pipe" 'yes' \
  "$(grep -q $'\e' "$cdr_preview" && print yes || print no)"
NO_COLOR=1 _cdr_run "it's work" > /dev/null
expect "cdr previews without color with NO_COLOR" 'no' \
  "$(grep -q $'\e' "$cdr_preview" && print yes || print no)"
expect "cdr goes to a linked worktree too" 'rc=0 in gitrepos/linked' "$(_cdr_run linked)"
expect "cdr previews a linked worktree by itself" \
  $'linked   topic\n✅ nothing to do\n\n<commit> feat: first (HEAD -> topic, origin/main)' "$(_cdr_shown)"
_fixture_git clone -q "$cdr_up" "$cdr_home/gitrepos/symlinked"
mv "$cdr_home/gitrepos/symlinked/.git" "$sandbox/git-dir"
ln -s "$sandbox/git-dir" "$cdr_home/gitrepos/symlinked/.git"
expect "cdr goes to a repository whose .git is a symlink" 'rc=0 in gitrepos/symlinked' "$(_cdr_run symlinked)"
mkdir -p "$cdr_repo/broken/.git"
_cdr_run broken > /dev/null
expect "cdr's preview says when git cannot read a repository, and shows no commits of the one around it" \
  $'it\'s work/broken\n🔴 git cannot read it' "$(_cdr_shown)"
expect "cdr prints nothing and returns 1 when the picker is cancelled" 'rc=1 in ' \
  "$(_cdr_run nothing | sed "s|in .*|in |")"
expect "cdr without fd names it, and opens no picker" $'🔴 cdr: fd is required, but not found.\nrc=1' \
  "$(HOME="$cdr_home" _isolated '
    command() { [[ $2 != fd* ]] && builtin command "$@" }
    fzf() { print "fzf ran" >&2 }
    { cdr; print "rc=$?" } 2>&1')"
# PWD changes on purpose: cdr cds the caller's shell
expect "cdr leaves no globals behind" '' \
  "$(HOME="$cdr_home" PATH="$cdr_bin:$PATH" _leak_diff 'fzf() { head -n 1 }; cdr' | grep -vx PWD)"
# cdr and repos run these in a process of their own, which hides what they leave
expect "_repo_dirs, _repo_preview and _repo_state leave no globals behind" '' \
  "$(HOME="$cdr_home" PATH="$cdr_bin:$PATH" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null \
     _leak_diff "_repo_dirs; _repo_preview ${(q)cdr_repo}; _repo_state ${(q)cdr_repo}; _repo_state ~/gitrepos/linked")"
