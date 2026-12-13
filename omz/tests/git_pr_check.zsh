# git_pr_check runs `gh pr list` in each repository that is a subdirectory, and
# must not take a directory inside a repository for one: git answers
# `rev-parse --git-dir` there too. $prc holds a bare repository (mirror.git), an
# ordinary one with two subdirectories (work), a linked worktree of it (wt) and
# a plain directory; both repositories name a GitHub origin, which nothing
# contacts. The stub gh prints its arguments and the directory it was run in.
local prc="$sandbox/parent" prc_bin="$sandbox/bin"
mkdir -p "$prc/plain" "$prc/work/docs" "$prc/work/src" "$prc_bin"
print -r -- '#!/bin/sh
printf "gh %s (in %s)\n" "$*" "${PWD##*/}"' > "$prc_bin/gh"
chmod +x "$prc_bin/gh"
_fixture_git init -q --bare -b main "$prc/mirror.git"
_fixture_git -C "$prc/mirror.git" remote add origin https://github.com/example/mirror.git
_fixture_git init -q -b main "$prc/work"
_fixture_git -C "$prc/work" remote add origin https://github.com/example/work.git
_fixture_identity "$prc/work"
_fixture_git -C "$prc/work" commit -q --allow-empty -m C1
_fixture_git -C "$prc/work" worktree add -q -b wt "$prc/wt"
_prc_run() {  # _prc_run <directory> [args]: run there with the stub gh; output without blank lines
  PATH="$prc_bin:$PATH" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="$1" \
    _isolated "git_pr_check ${*:2}" 2>&1 | grep -v '^$'
}

expect "git_pr_check lists pull requests for the bare repository, the ordinary one and its worktree only" \
  $'✅ ./mirror.git\ngh pr list (in mirror.git)\n⏭️ ./plain, not a git repo\n✅ ./work\ngh pr list (in work)\n✅ ./wt\ngh pr list (in wt)' \
  "$(_prc_run "$prc")"
expect "git_pr_check takes no subdirectory of an ordinary repository for a repository" \
  $'⏭️ ./docs, not a git repo\n⏭️ ./src, not a git repo' "$(_prc_run "$prc/work")"
expect "git_pr_check does the same for the directory it is given" \
  $'⏭️ work/docs, not a git repo\n⏭️ work/src, not a git repo' "$(_prc_run "$prc" work)"
_fixture_git init -q -b main "$sandbox/elsewhere/lab"
_fixture_git -C "$sandbox/elsewhere/lab" remote add origin https://gitlab.com/example/lab.git
expect "git_pr_check leaves out a repository that is not on GitHub" \
  '⏭️ ./lab, not using GitHub' "$(_prc_run "$sandbox/elsewhere")"
expect "git_pr_check takes no directory of a bare repository for a repository" \
  '0' "$(_prc_run "$prc/mirror.git" | grep -c -e '^gh ' -e '✅')"
expect "git_pr_check leaves no globals behind" '' \
  "$(PATH="$prc_bin:$PATH" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="$prc" \
     _leak_diff 'git_pr_check')"
