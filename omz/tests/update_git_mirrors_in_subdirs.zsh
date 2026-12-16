# update_git_mirrors_in_subdirs mirrors the repositories that are subdirectories
# of the current directory, and must not take a directory inside a repository
# for one: git answers `rev-parse --git-dir` there too. $mir holds a bare mirror
# (mirror.git), an ordinary repository with two subdirectories (work), a linked
# worktree of it (wt) and a plain directory. The repositories push to the bare
# $mir_up, a local path, which has a branch `theirs` that work does not hold: a
# `push --mirror` from work would delete it.
local mir="$sandbox/parent" mir_up="$sandbox/origin.git" mir_out
mkdir -p "$mir/plain" "$mir/work/docs" "$mir/work/src"
_fixture_git init -q --bare -b main "$mir_up"
_fixture_git init -q -b main "$mir/work"
_fixture_identity "$mir/work"
print 1 > "$mir/work/docs/f"
print 1 > "$mir/work/src/f"
_fixture_git -C "$mir/work" add -A
_fixture_git -C "$mir/work" commit -qm C1
_fixture_git -C "$mir/work" remote add origin "$mir_up"
_fixture_git -C "$mir/work" push -q origin main main:theirs
_fixture_git -C "$mir/work" worktree add -q -b wt "$mir/wt"
_fixture_git clone -q --mirror "$mir_up" "$mir/mirror.git"
_mir_run() {  # _mir_run <directory> <args>: run there with no ambient git config; combined output
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="$1" \
    _isolated "update_git_mirrors_in_subdirs ${*:2}" 2>&1
}
_mir_origin_refs() { git -C "$mir_up" for-each-ref --format='%(refname)' | tr '\n' ' ' }

mir_out="$(_mir_run "$mir" --dry-run)"
expect "update_git_mirrors_in_subdirs lists the bare and the ordinary repository and the linked worktree, and nothing else" \
  'mirror.git work wt ' "$(print -r -- "$mir_out" | grep '^  ' | awk '{print $1}' | tr '\n' ' ')"
expect "update_git_mirrors_in_subdirs finds no repository in an ordinary repository's subdirectories" \
  "⚠️ No git repositories found in subdirectories of $mir/work" "$(_mir_run "$mir/work" --dry-run)"
expect "update_git_mirrors_in_subdirs finds no repository in a bare repository's directories" \
  "⚠️ No git repositories found in subdirectories of $mir/mirror.git" "$(_mir_run "$mir/mirror.git" --dry-run)"
_mir_run "$mir/work" --yes >/dev/null
expect "update_git_mirrors_in_subdirs --yes pushes nothing from inside an ordinary repository" \
  'refs/heads/main refs/heads/theirs ' "$(_mir_origin_refs)"
expect "update_git_mirrors_in_subdirs leaves no globals behind" '' \
  "$(GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="$mir" \
     _leak_diff 'update_git_mirrors_in_subdirs --dry-run')"
