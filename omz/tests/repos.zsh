# covers: git/git-template/hooks/post-merge git/git-template/hooks/pre-push
#
# repos prints a row for each repository under ~/gitrepos that needs attention,
# from what _repo_state says of it. Every check runs in a throwaway HOME of its
# own, $sandbox/<home>, whose repositories are clones of the bare $up, all of
# whose commits are someone else's. fd is a stand-in, since the Lint workflow's
# runner has none.
local up="$sandbox/up.git" repos_bin="$sandbox/bin"
mkdir -p "$repos_bin"
print -r -- '#!/bin/sh
# Lists the .git directories, with a slash, and the .git files, as fd does
for root; do :; done
exec find "$root" -name .git \( -type d -printf "%p/\n" -o -type f -print \)' > "$repos_bin/fd"
chmod +x "$repos_bin/fd"

_repos_commit() {  # _repos_commit <dir> [<git commit option>...]: an empty commit there
  _fixture_git -C "$1" commit -q --allow-empty -m C "${@:2}"
}
_repos_clone() {  # _repos_clone <home>/<repository>: a clone of $up, ready to commit in
  local dir="$sandbox/${1%%/*}/gitrepos/${1#*/}"
  _fixture_git clone -q "$up" "$dir"
  _fixture_identity "$dir"
}
_repos_run() {  # _repos_run <home> [<snippet>]: the output of repos, stderr included
  HOME="$sandbox/$1" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null \
    PATH="$repos_bin:$PATH" _isolated "{ ${2:-repos} } 2>&1"
}

_fixture_git init -q --bare -b main "$up"
_fixture_git init -q -b main "$sandbox/seed"
_fixture_identity "$sandbox/seed"
_repos_commit "$sandbox/seed" --author 'other <other@example.invalid>'
_fixture_git -C "$sandbox/seed" push -q "$up" main

_repos_clone first/dotfiles
_repos_commit "$sandbox/first/gitrepos/dotfiles"
_repos_commit "$sandbox/first/gitrepos/dotfiles" --author 'other <other@example.invalid>'
_repos_clone first/clean
expect "repos counts the commits that no remote has, and which of those are mine and unsigned" \
  $'🔵 dotfiles   main   2 unpushed, 1 unsigned\n✅ 1 repository with nothing to do' \
  "$(_repos_run first)"

# --- Each reason ---
_fixture_git init -q -b main "$sandbox/reasons/gitrepos/tools/scratch"
touch "$sandbox/reasons/gitrepos/tools/scratch"/{a,b}
_repos_clone reasons/files
local files_repo="$sandbox/reasons/gitrepos/files"
print 1 > "$files_repo/staged"
_fixture_git -C "$files_repo" add staged
mkdir "$files_repo/new"
touch "$files_repo/new"/{a,b}
_repos_clone reasons/no-upstream
_fixture_git -C "$sandbox/reasons/gitrepos/no-upstream" switch -qc fix/paths
# As after the pull request is merged and its branch deleted
_repos_clone reasons/gone
_fixture_git -C "$sandbox/reasons/gitrepos/gone" switch -qc topic
_fixture_git -C "$sandbox/reasons/gitrepos/gone" config branch.topic.remote origin
_fixture_git -C "$sandbox/reasons/gitrepos/gone" config branch.topic.merge refs/heads/topic
expect "repos shows the reasons of a repository with no commits, changed files, and a branch with no upstream" \
  $'🔴 tools/scratch   no commits, no remote, 2 files
⚠️ files           main        3 files
⚠️ gone            topic       no upstream
⚠️ no-upstream     fix/paths   no upstream' "$(_repos_run reasons)"

# Behind by a commit that it fetched and did not merge
_repos_clone states/behind
_repos_commit "$sandbox/seed" --author 'other <other@example.invalid>'
_fixture_git -C "$sandbox/seed" push -q "$up" main
_fixture_git -C "$sandbox/states/gitrepos/behind" fetch -q
_repos_clone states/detached
_fixture_git -C "$sandbox/states/gitrepos/detached" switch -q --detach
_repos_clone states/local
_fixture_git -C "$sandbox/states/gitrepos/local" remote remove origin
expect "repos shows a branch that is behind, every reason of a repository that has several, and none for a detached HEAD" \
  $'🔴 local    main   no remote, no upstream, 2 unpushed
⚠️ behind   main   1 behind
✅ 1 repository with nothing to do' "$(_repos_run states)"
_repos_clone detached/work
_fixture_git -C "$sandbox/detached/gitrepos/work" switch -q --detach
_repos_commit "$sandbox/detached/gitrepos/work"
expect "repos counts the commits of a detached HEAD, and names it in place of the branch" \
  '🔵 work   (detached HEAD)   1 unpushed, 1 unsigned' "$(_repos_run detached)"

# --- Commits of other branches ---
_repos_clone branches/leftover
local leftover_repo="$sandbox/branches/gitrepos/leftover"
_fixture_git -C "$leftover_repo" switch -qc fix/old
_repos_commit "$leftover_repo"
_repos_commit "$leftover_repo" --author 'other <other@example.invalid>'
_fixture_git -C "$leftover_repo" switch -q main
expect "repos names the other branch that commits are on, so that they do not read as the checked-out one's" \
  '🔵 leftover   main   2 unpushed on fix/old, 1 unsigned' "$(_repos_run branches)"

# main has a commit of its own, first has two, and second those two and one more.
# done holds only what main has, and old only what the remote has.
_repos_clone shared/work
local shared_repo="$sandbox/shared/gitrepos/work"
_fixture_git -C "$shared_repo" branch old
_repos_commit "$shared_repo" -m 'on main'
_fixture_git -C "$shared_repo" branch done
_fixture_git -C "$shared_repo" switch -qc first origin/main
_repos_commit "$shared_repo"
_repos_commit "$shared_repo"
_fixture_git -C "$shared_repo" switch -qc second
_repos_commit "$shared_repo"
_fixture_git -C "$shared_repo" switch -q main
expect "repos counts the other branches that hold commits, and a commit that several hold once" \
  '🔵 work   main   1 unpushed, 3 unpushed on 2 other branches, 4 unsigned' "$(_repos_run shared)"

# --- Linked worktrees ---
# work has one inside it, with a file and a commit on no branch, and one beside it
_repos_clone worktrees/work
local work_repo="$sandbox/worktrees/gitrepos/work"
_fixture_git -C "$work_repo" worktree add -q --detach "$work_repo/wt/inside"
touch "$work_repo/wt/inside/new"
_fixture_identity "$work_repo/wt/inside"
_repos_commit "$work_repo/wt/inside"
_fixture_git -C "$work_repo" worktree add -q -b topic "$sandbox/worktrees/gitrepos/beside" origin/main
# One whose directory is gone, as after rm -r
_fixture_git -C "$work_repo" worktree add -q -b gone "$sandbox/worktrees/gitrepos/gone"
rm -r "$sandbox/worktrees/gitrepos/gone"
# The main worktree of this one is elsewhere
_repos_clone elsewhere/main
_fixture_git -C "$sandbox/elsewhere/gitrepos/main" worktree add -q "$sandbox/worktrees/gitrepos/visitor"
expect "repos counts linked worktrees, their files and their commits under their repository alone" \
  '⚠️ work   main   1 file, 1 unpushed in a worktree, 1 unsigned, 2 worktrees' "$(_repos_run worktrees)"

# branch has a worktree on a branch of its own. mixed has one too, with another
# at the same commit but on no branch, and two whose commits no branch has.
_repos_clone holders/branch
_fixture_git -C "$sandbox/holders/gitrepos/branch" worktree add -q -b topic "$sandbox/holders/topic"
_repos_commit "$sandbox/holders/topic"
_repos_clone holders/mixed
local mixed_repo="$sandbox/holders/gitrepos/mixed"
_fixture_git -C "$mixed_repo" worktree add -q -b topic "$sandbox/holders/mixed-topic"
_repos_commit "$sandbox/holders/mixed-topic"
_fixture_git -C "$mixed_repo" worktree add -q --detach "$sandbox/holders/mixed-same" topic
for n in 1 2; do
  _fixture_git -C "$mixed_repo" worktree add -q --detach "$sandbox/holders/mixed-$n"
  _repos_commit "$sandbox/holders/mixed-$n" -m "$n"
done
expect "repos names the branch of a worktree, and counts those whose commits are on no branch" \
  $'🔵 branch   main   1 unpushed on topic, 1 unsigned, 1 worktree
🔵 mixed    main   3 unpushed on topic and in 2 worktrees, 3 unsigned, 4 worktrees' "$(_repos_run holders)"

# --- Bare repositories ---
# tracking fetches as any clone does, so what its remote has is known. The main
# of no-remote has the two commits of $up, and topic one more.
_fixture_git clone -q --bare "$up" "$sandbox/bare-commits/gitrepos/tracking.git"
_fixture_git -C "$sandbox/bare-commits/gitrepos/tracking.git" config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'
_fixture_git -C "$sandbox/bare-commits/gitrepos/tracking.git" fetch -q
_fixture_git clone -q --bare "$up" "$sandbox/bare-commits/gitrepos/no-remote.git"
_fixture_git -C "$sandbox/bare-commits/gitrepos/no-remote.git" remote remove origin
for n in tracking no-remote; do
  _fixture_identity "$sandbox/bare-commits/gitrepos/$n.git"
  _fixture_git -C "$sandbox/bare-commits/gitrepos/$n.git" worktree add -q -b topic "$sandbox/bare-commits/gitrepos/$n" main
  _repos_commit "$sandbox/bare-commits/gitrepos/$n"
done
expect "repos says which branches of a bare repository commits are on, none of which is checked out there" \
  $'🔴 no-remote.git   (bare)   no remote, 3 unpushed on 2 branches, 1 unsigned, 1 worktree
🔵 tracking.git    (bare)   1 unpushed on topic, 1 unsigned, 1 worktree' "$(_repos_run bare-commits)"

# As it was cloned, a bare clone has no remote-tracking branches
_fixture_git clone -q --bare "$up" "$sandbox/bare/gitrepos/clone/.git"
_fixture_git init -q --bare -b main "$sandbox/bare/gitrepos/empty/.git"
_fixture_git clone -q --bare "$up" "$sandbox/bare/gitrepos/project.git"
_fixture_git -C "$sandbox/bare/gitrepos/project.git" worktree add -q "$sandbox/bare/gitrepos/project" main
touch "$sandbox/bare/gitrepos/project/new"
_fixture_git clone -q --bare "$up" "$sandbox/bare/gitrepos/layout/.bare"
print 'gitdir: ./.bare' > "$sandbox/bare/gitrepos/layout/.git"
_fixture_git -C "$sandbox/bare/gitrepos/layout" worktree add -q main
expect "repos shows a bare repository with its worktrees, and does not guess what its remote has" \
  $'🔴 empty         no commits, no remote
⚠️ project.git   (bare)   1 file, 1 worktree
🔵 layout        (bare)   1 worktree
✅ 1 repository with nothing to do' "$(_repos_run bare)"

# --- Versions with no tag ---
# Each holds a version that its default branch, main, brought in as v1.4.0
_repos_version() {  # _repos_version <dir> <version>: commit it there, as someone else
  print -rl -- 'commitizen:' "  version: $2" '  tag_format: v$version' > "$1/.cz.yaml"
  _fixture_git -C "$1" add .cz.yaml
  _fixture_git -C "$1" commit -qm "bump: version $2" --author 'other <other@example.invalid>'
}
_repos_version "$sandbox/seed" 1.4.0
_fixture_git -C "$sandbox/seed" push -q "$up" main
local tags_dir="$sandbox/tags/gitrepos"
_repos_clone tags/forgotten
_repos_clone tags/on-a-branch
_fixture_git -C "$tags_dir/on-a-branch" switch -qc topic
# The tag is still to come once the pull request is merged, so it is not missing
_repos_clone tags/pull-request
_fixture_git -C "$tags_dir/pull-request" tag v1.4.0
_fixture_git -C "$tags_dir/pull-request" switch -qc topic
_repos_version "$tags_dir/pull-request" 1.5.0
_repos_clone tags/tagged
_fixture_git -C "$tags_dir/tagged" tag v1.4.0
# Both fetched the version on another branch: the main of fetched is behind it,
# and no-main has none
for n in fetched no-main; do
  _repos_clone tags/$n
  _fixture_git -C "$tags_dir/$n" switch -qc topic --track origin/main
  _fixture_git -C "$tags_dir/$n" branch -f main origin/main~1
done
_fixture_git -C "$tags_dir/no-main" branch -D main
expect "repos names the version on the default branch that has no tag, whichever branch is checked out" \
  $'⚠️ on-a-branch    topic   no upstream, v1.4.0 not tagged
⚠️ pull-request   topic   no upstream, 1 unpushed
🏷️ fetched        topic   v1.4.0 not tagged
🏷️ forgotten      main    v1.4.0 not tagged
🏷️ no-main        topic   v1.4.0 not tagged
✅ 1 repository with nothing to do' "$(_repos_run tags)"

# --- What it leaves alone ---
# git status would write the index of stale, whose file looks changed and is not,
# and reading the version of partial would fetch it from the remote
_repos_clone untouched/stale
_fixture_git -C "$sandbox/untouched/gitrepos/stale" tag v1.4.0
touch -d '2001-01-01' "$sandbox/untouched/gitrepos/stale/.cz.yaml"
_fixture_git -C "$up" config uploadpack.allowFilter true
_fixture_git clone -q --filter=blob:none --no-checkout "file://$up" "$sandbox/untouched/gitrepos/partial"
_repos_snapshot() { find "$sandbox/untouched" -printf '%p %T@ %s\n' | sort }
local repos_before="$(_repos_snapshot)" repos_out
repos_out="$(_repos_run untouched)"
expect "repos writes nothing in a repository, and fetches nothing that a partial clone lacks" \
  "$repos_before"$'\n⚠️ partial   main   1 file\n✅ 1 repository with nothing to do' \
  "$(_repos_snapshot)"$'\n'"$repos_out"

# --- The table, whatever is in it ---
mkdir -p "$sandbox/none/gitrepos/folder/.git"
expect "repos names no folder that is not in a repository, and says when there is no repository" \
  "🔵 No git repositories under $sandbox/none/gitrepos" "$(_repos_run none)"
# A shell started from a git hook or editor inherits git's GIT_DIR
expect "repos reads each repository, not an inherited GIT_DIR" "$(_repos_run first)" \
  "$(GIT_DIR="$sandbox/seed/.git" _repos_run first)"
_repos_clone broken/work
print 'ref: ' > "$sandbox/broken/gitrepos/work/.git/HEAD"
expect "repos does not count a repository that git cannot read as one with nothing to do" \
  '🔴 work   git cannot read it' "$(_repos_run broken)"
expect "repos refuses an argument it does not know" \
  $'🔴 repos: unknown argument: --github\nRun \'repos --help\' for usage.\nrc=1' \
  "$(_repos_run first 'repos --github; print rc=$?')"
expect "repos without fd names it, and prints no table" $'🔴 repos: fd is required, but not found.\nrc=1' \
  "$(_repos_run first 'command() { [[ $2 != fd* ]] && builtin command "$@" }; repos; print rc=$?')"
expect "repos --help prints the usage line first" 'Usage: repos' \
  "${${(f)"$(_repos_run first 'repos --help')"}[1]}"

# With its color variables set, on a terminal and not
_repos_colored() {  # _repos_colored <command>: its output with a ~ for each escape
  _repos_run first '
    fgBlue=$'"'\e[34m'"' fgCyan=$'"'\e[36m'"' fgGreen=$'"'\e[32m'"' txBold=$'"'\e[1m'"' txReset=$'"'\e[0m'"'
    zmodload zsh/zpty
    '"$1"'' | tr -d '\r' | tr '\033' '~'
}
local repos_on_terminal='TERM=xterm-256color; zpty table repos; while zpty -r table; do :; done'
expect "repos colors its table on a terminal" \
  $'🔵 ~[1mdotfiles~[0m   ~[36mmain~[0m   ~[34m2 unpushed~[0m, ~[34m1 unsigned~[0m
✅ ~[32m1 repository with nothing to do~[0m' "$(NO_COLOR= _repos_colored "$repos_on_terminal")"
expect "repos colors the line that there is no repository as omz colors any 🔵 line" \
  "~[34m🔵 No git repositories under $sandbox/none/gitrepos~[0m" \
  "$(_repos_colored "HOME=${(q)sandbox}/none; $repos_on_terminal")"
local repos_plain="$(_repos_run first)"
expect "repos prints the same text without color when it is piped" "$repos_plain" "$(_repos_colored repos)"
expect "and on a terminal with NO_COLOR" "$repos_plain" \
  "$(NO_COLOR=1 _repos_colored "$repos_on_terminal")"
expect "and in a dumb terminal" "$repos_plain" "$(_repos_colored "${repos_on_terminal/xterm-256color/dumb}")"

expect "repos leaves no globals behind" '' \
  "$(HOME="$sandbox/worktrees" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null \
     PATH="$repos_bin:$PATH" _leak_diff repos)"
